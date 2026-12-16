extends PanelContainer
## Panel clasico de Tratado de Paz y Guerra EU3 PC (pergamino historico con marco dorado,
## warscore, provincias ocupadas, vasallaje, liberar vasallo, ducados y paz blanca).

signal closed

var _war_id: int = -1
var _selected_provs: Array[int] = []
var _white_peace: bool = false
var _force_vassal: bool = false
var _annul_treaties: bool = false
var _release_vassal_tag: String = ""
var _demand_ducats: int = 0
var _offer_ducats: int = 0

var title_label: Label
var ws_label: Label
var sides_label: Label
var terms_row: HFlowContainer
var eval_label: Label
var send_peace_btn: Button
var white_btn: Button
var vassal_btn: Button
var release_vassal_btn: Button
var annul_btn: Button
var ducats_btn: Button
var offer_ducats_btn: Button


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 320)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Cabecera oscura estilo tratado diplomatico con oro y sello
	var hdr_bar := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.22, 0.08, 0.07, 0.92)
	hsb.border_width_left = 2
	hsb.border_width_top = 2
	hsb.border_width_right = 2
	hsb.border_width_bottom = 2
	hsb.border_color = Color(0.78, 0.62, 0.26, 0.92)
	hsb.corner_radius_top_left = 5
	hsb.corner_radius_top_right = 5
	hsb.corner_radius_bottom_left = 5
	hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 10
	hsb.content_margin_right = 10
	hsb.content_margin_top = 5
	hsb.content_margin_bottom = 5
	hdr_bar.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr_bar)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	hdr_bar.add_child(header)

	header.add_child(UIAssets.make_icon_rect(UIAssets.icon("war_swords"), Vector2(30, 30)))
	title_label = Label.new()
	UIAssets.style_heading(title_label, 21, UIAssets.COLOR_GOLD_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(title_label)

	ws_label = Label.new()
	UIAssets.style_heading(ws_label, 21, Color(1.0, 0.90, 0.42))
	header.add_child(ws_label)

	var close := UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 44.0)
	header.add_child(close)

	sides_label = _make_ink(15, UIAssets.COLOR_INK_MUTED)
	sides_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(sides_label)

	var opt_row: HFlowContainer = HFlowContainer.new()
	opt_row.add_theme_constant_override("h_separation", 6)
	root.add_child(opt_row)

	white_btn = _make_btn("Paz Blanca (0%)", func():
		_white_peace = not _white_peace
		if _white_peace:
			_selected_provs.clear()
			_force_vassal = false
			_annul_treaties = false
			_release_vassal_tag = ""
			_demand_ducats = 0
			_offer_ducats = 0
		_refresh()
	, UIAssets.icon("truce"))
	vassal_btn = _make_btn("Vasallizar", func():
		_white_peace = false
		_force_vassal = not _force_vassal
		_refresh()
	, UIAssets.icon("relations"))
	release_vassal_btn = _make_btn("Liberar vasallo", func():
		_white_peace = false
		if _release_vassal_tag != "":
			_release_vassal_tag = ""
		else:
			var war := _find_war()
			if not war.is_empty():
				var enemy_l := _enemy_leader_for(war, GameState.player_tag)
				var evs: Array[String] = GameState.diplomacy_sys.get_vassals_of(GameState, enemy_l)
				if not evs.is_empty():
					_release_vassal_tag = evs[0]
		_refresh()
	, UIAssets.icon("diplomat"))
	annul_btn = _make_btn("Anular tratados", func():
		_white_peace = false
		_annul_treaties = not _annul_treaties
		_refresh()
	)
	ducats_btn = _make_btn("+25 Exigir", func():
		_white_peace = false
		_offer_ducats = 0
		_demand_ducats = (_demand_ducats + 25) % 125
		_refresh()
	, UIAssets.icon("gold"))
	offer_ducats_btn = _make_btn("Ofrecer oro", func():
		_white_peace = false
		_demand_ducats = 0
		_offer_ducats = (_offer_ducats + 25) % 125
		_refresh()
	, UIAssets.icon("gold"))
	for b in [white_btn, vassal_btn, release_vassal_btn, annul_btn, ducats_btn, offer_ducats_btn]:
		opt_row.add_child(b)

	terms_row = HFlowContainer.new()
	terms_row.add_theme_constant_override("h_separation", 6)
	terms_row.add_theme_constant_override("v_separation", 6)
	var terms_scroll: ScrollContainer = ScrollContainer.new()
	terms_scroll.custom_minimum_size.y = 88.0
	terms_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	terms_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(terms_scroll)
	terms_scroll.add_child(terms_row)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)

	eval_label = _make_ink(17, UIAssets.COLOR_INK_DARK, true)
	eval_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(eval_label)

	send_peace_btn = Button.new()
	send_peace_btn.text = "Enviar oferta de paz"
	UIAssets.set_btn_icon(send_peace_btn, UIAssets.icon("truce"), 22)
	send_peace_btn.custom_minimum_size = Vector2(228, 50)
	send_peace_btn.add_theme_font_size_override("font_size", 17)
	UIAssets.style_gold_btn(send_peace_btn)
	send_peace_btn.pressed.connect(_on_send_peace)
	footer.add_child(send_peace_btn)

	GameState.wars_changed.connect(func():
		if visible and _war_id > 0:
			_refresh()
	)
	visible = false


func _make_ink(size: int, col: Color, serif: bool = false) -> Label:
	var l := Label.new()
	UIAssets.style_ink_label(l, size, col, serif)
	return l


func _make_btn(txt: String, cb: Callable, ic: Texture2D = null) -> Button:
	var b := Button.new()
	b.text = txt
	if ic != null:
		UIAssets.set_btn_icon(b, ic, 20)
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 14)
	UIAssets.style_dark_btn(b)
	b.pressed.connect(cb)
	return b


func show_war(war_id: int) -> void:
	_war_id = war_id
	_selected_provs.clear()
	_white_peace = false
	_force_vassal = false
	_annul_treaties = false
	_release_vassal_tag = ""
	_demand_ducats = 0
	_offer_ducats = 0
	_refresh()


func _enemy_leader_for(war: Dictionary, tag: String) -> String:
	var atks: Array = war.get("attackers", [])
	var defs: Array = war.get("defenders", [])
	if tag in atks and not defs.is_empty():
		return str(defs[0])
	if not atks.is_empty():
		return str(atks[0])
	return ""


func hide_panel() -> void:
	_war_id = -1
	visible = false


func _find_war() -> Dictionary:
	for w in GameState.wars:
		if int(w.get("id", -1)) == _war_id:
			return w
	return {}


func _current_terms() -> Dictionary:
	var rel_v: Array = []
	if _release_vassal_tag != "":
		rel_v.append(_release_vassal_tag)
	return {
		"white_peace": _white_peace,
		"demand_provinces": _selected_provs.duplicate(),
		"force_vassalize": _force_vassal,
		"release_vassals": rel_v,
		"annul_treaties": _annul_treaties,
		"demand_ducats": _demand_ducats,
		"offer_ducats": _offer_ducats,
	}


func _style_toggle(b: Button, active: bool) -> void:
	if active:
		UIAssets.style_gold_btn(b)
	else:
		UIAssets.style_dark_btn(b)


func _refresh() -> void:
	var war := _find_war()
	if war.is_empty():
		hide_panel()
		return
	var ptag := GameState.player_tag
	var dip := GameState.diplomacy_sys
	dip.recalc_warscore(GameState, war)
	var ws := dip.get_warscore_for(war, ptag)
	title_label.text = "%s (%s)" % [dip.war_title(war), dip.war_cause(war)]
	ws_label.text = "Puntuación: %+d%%" % ws
	sides_label.text = "Atacantes: %s · Defensores: %s · Batallas: %d" % [
		GameData.country_names(war["attackers"]), GameData.country_names(war["defenders"]), (war["battles_log"] as Array).size()
	]

	_style_toggle(white_btn, _white_peace)
	_style_toggle(vassal_btn, _force_vassal)
	var enemy_l := _enemy_leader_for(war, ptag)
	var enemy_vassals: Array[String] = dip.get_vassals_of(GameState, enemy_l)
	release_vassal_btn.disabled = enemy_vassals.is_empty()
	release_vassal_btn.text = "Liberar a %s" % GameData.country_name(_release_vassal_tag) if _release_vassal_tag != "" else "Liberar vasallo"
	_style_toggle(release_vassal_btn, _release_vassal_tag != "")
	_style_toggle(annul_btn, _annul_treaties)
	ducats_btn.text = "Exigir: %d" % _demand_ducats if _demand_ducats > 0 else "+25 Exigir"
	_style_toggle(ducats_btn, _demand_ducats > 0)
	offer_ducats_btn.text = "Ofrecer: %d (∞)" % _offer_ducats if _offer_ducats > 0 else "Ofrecer oro"
	_style_toggle(offer_ducats_btn, _offer_ducats > 0)

	for ch: Node in terms_row.get_children():
		terms_row.remove_child(ch)
		ch.queue_free()
	var occ := dip.get_occupied_enemy_provinces(GameState, war, ptag)
	if occ.is_empty():
		var nl := _make_ink(15, UIAssets.COLOR_INK_MUTED)
		nl.text = "Sin provincias enemigas ocupadas para exigir."
		terms_row.add_child(nl)
	else:
		for pid in occ:
			var pcost := dip.province_peace_cost(GameState, pid)
			var pname := str(GameData.provinces.get(pid, {}).get("name", "Prov %d" % pid))
			var pb := Button.new()
			pb.text = "%s (%d%%)" % [pname, pcost]
			pb.custom_minimum_size = Vector2(148, 40)
			pb.add_theme_font_size_override("font_size", 14)
			_style_toggle(pb, pid in _selected_provs)
			var cap_pid := pid
			pb.pressed.connect(func():
				_white_peace = false
				if cap_pid in _selected_provs:
					_selected_provs.erase(cap_pid)
				else:
					_selected_provs.append(cap_pid)
				_refresh()
			)
			terms_row.add_child(pb)

	var terms := _current_terms()
	var eval := dip.will_ai_accept_peace(GameState, war, ptag, terms)
	eval_label.text = "Coste: %d%% · %s" % [int(eval["cost"]), str(eval["reason"])]
	eval_label.add_theme_color_override("font_color", UIAssets.COLOR_INK_GREEN if bool(eval["accept"]) else UIAssets.COLOR_INK_RED)
	var has_dip := float(GameState.countries.get(ptag, {}).get("diplomats", 0.0)) >= 1.0
	send_peace_btn.disabled = (not has_dip) or (not bool(eval["accept"]))
	visible = true


func _on_send_peace() -> void:
	var r := GameState.diplomacy_sys.propose_peace(GameState, _war_id, GameState.player_tag, _current_terms())
	if bool(r["ok"]):
		AudioSystem.play_sfx("peace_signed")
		hide_panel()
	else:
		eval_label.text = str(r["reason"])
