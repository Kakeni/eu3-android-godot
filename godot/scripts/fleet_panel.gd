extends PanelContainer
## Panel clasico de Flota EU3 PC: marmol/oro, iconos navales reales, explorar y embarcar/desembarcar.

signal closed

var _fleet_id: int = -1
var title_label: Label
var detail_label: Label
var explore_btn: Button
var embark_btn: Button
var disembark_btn: Button


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 148)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)

	header.add_child(UIAssets.make_icon_rect(UIAssets.icon("unit_big_ship"), Vector2(30, 30)))
	title_label = Label.new()
	UIAssets.style_heading(title_label, 21, UIAssets.COLOR_GOLD_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)

	var close := UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 44.0)
	header.add_child(close)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	root.add_child(row)

	detail_label = _make_label(17, UIAssets.COLOR_IVORY_TEXT)
	detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(detail_label)

	explore_btn = Button.new()
	UIAssets.set_btn_icon(explore_btn, UIAssets.icon("colonist"), 22)
	explore_btn.custom_minimum_size = Vector2(165, 48)
	explore_btn.add_theme_font_size_override("font_size", 16)
	explore_btn.pressed.connect(func():
		if _fleet_id > 0:
			GameState.naval_sys.toggle_exploring(GameState, _fleet_id)
	)
	row.add_child(explore_btn)

	embark_btn = Button.new()
	embark_btn.text = "Embarcar"
	UIAssets.set_btn_icon(embark_btn, UIAssets.icon("unit_transport"), 22)
	embark_btn.custom_minimum_size = Vector2(142, 48)
	embark_btn.add_theme_font_size_override("font_size", 16)
	UIAssets.style_gold_btn(embark_btn)
	embark_btn.pressed.connect(_on_embark)
	row.add_child(embark_btn)

	disembark_btn = Button.new()
	disembark_btn.text = "Desembarcar"
	UIAssets.set_btn_icon(disembark_btn, UIAssets.icon("unit_infantry"), 22)
	disembark_btn.custom_minimum_size = Vector2(158, 48)
	disembark_btn.add_theme_font_size_override("font_size", 16)
	UIAssets.style_gold_btn(disembark_btn)
	disembark_btn.pressed.connect(_on_disembark)
	row.add_child(disembark_btn)

	GameState.fleets_changed.connect(func():
		if _fleet_id > 0:
			_refresh()
	)
	visible = false


func _make_label(size: int, col: Color) -> Label:
	var l := Label.new()
	UIAssets.style_light_label(l, size, col)
	return l


func show_fleet(fid: int) -> void:
	_fleet_id = fid
	_refresh()


func hide_panel() -> void:
	_fleet_id = -1
	visible = false


func _find_embarkable_army(fl: Dictionary) -> int:
	var tag := str(fl["owner"])
	var docked := int(fl["docked_province"])
	var fsea := int(fl["province_id"])
	var cap := int(fl["transport_capacity"]) - GameState.naval_sys.get_embarked_regiment_count(GameState, fl)
	if cap <= 0 or not GameState.naval_sys.can_transfer(fl):
		return -1
	for aid in GameState.armies:
		var a: Dictionary = GameState.armies[aid]
		if str(a["owner"]) != tag or bool(a.get("retreating", false)) or int(a.get("embarked_fleet_id", -1)) > 0 or int(a.get("in_battle_province", -1)) > 0:
			continue
		if (a["regiments"] as Array).size() > cap:
			continue
		var apid := int(a["province_id"])
		if docked == apid or (docked <= 0 and GameData.is_sea_neighbor(apid, fsea)):
			return int(aid)
	return -1


func _find_disembark_coast(fl: Dictionary) -> int:
	if not GameState.naval_sys.can_transfer(fl):
		return -1
	var docked: int = int(fl["docked_province"])
	if docked > 0 and GameData.is_coastal(docked):
		return docked
	var nbs := GameData.get_land_neighbors(int(fl["province_id"]))
	for pid: int in nbs:
		if GameData.is_coastal(pid) and GameState.is_visually_discovered(GameState.player_tag, pid):
			return pid
	return -1


func _on_embark() -> void:
	if not GameState.fleets.has(_fleet_id):
		return
	var aid := _find_embarkable_army(GameState.fleets[_fleet_id])
	if aid > 0:
		GameState.naval_sys.embark_army(GameState, aid, _fleet_id)


func _on_disembark() -> void:
	if not GameState.fleets.has(_fleet_id):
		return
	var lpid := _find_disembark_coast(GameState.fleets[_fleet_id])
	if lpid > 0:
		GameState.naval_sys.disembark_armies(GameState, _fleet_id, lpid)


func _refresh() -> void:
	if not GameState.fleets.has(_fleet_id):
		hide_panel()
		return
	var fl: Dictionary = GameState.fleets[_fleet_id]
	var loc_pid := int(fl["docked_province"]) if int(fl["docked_province"]) > 0 else int(fl["province_id"])
	var loc_name := str(GameData.provinces.get(loc_pid, {}).get("name", "Mar %d" % loc_pid))
	var dock_txt := " (En puerto)" if int(fl["docked_province"]) > 0 else " (En mar)"
	title_label.text = "Flota de %s · %s%s" % [GameData.country_name(str(fl["owner"])), loc_name, dock_txt]

	var emb := GameState.naval_sys.get_embarked_regiment_count(GameState, fl)
	var cap := int(fl["transport_capacity"])
	var attr_txt := " · Desgaste -%d%%" % int(round(float(fl["attrition_pct"]))) if float(fl["attrition_pct"]) > 0.0 else ""
	detail_label.text = "Barcos: %d · Transportes: %d/%d reg.%s" % [int(fl["ship_count"]), emb, cap, attr_txt]

	var exp_on := bool(fl.get("exploring", false))
	explore_btn.text = "Dejar de explorar" if exp_on else "Explorar"
	if exp_on:
		UIAssets.style_gold_btn(explore_btn)
	else:
		UIAssets.style_dark_btn(explore_btn)

	embark_btn.visible = _find_embarkable_army(fl) > 0
	disembark_btn.visible = (not (fl["carried_armies"] as Array).is_empty()) and _find_disembark_coast(fl) > 0
	visible = true
