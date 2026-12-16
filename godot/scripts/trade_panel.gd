extends PanelContainer
## Panel clasico de Centro de Comercio (CoT) EU3 PC: pintura renacentista del mercader (cot_bg.dds),
## escudo del dueno, pestanas rapidas, iconos de ducados/mercaderes y boton Enviar Mercader.

signal closed

var _cot_pid: int = -1
var owner_flag_rect: TextureRect
var title_label: Label
var info_label: Label
var cot_tabs: HFlowContainer
var members_label: Label
var status_label: Label
var send_btn: Button


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 325)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	add_child(outer)

	# Ilustracion renacentista original del mercader de cot_bg.dds en marco dorado
	var art_frame := PanelContainer.new()
	var afsb := StyleBoxFlat.new()
	afsb.bg_color = Color(0.08, 0.09, 0.07, 0.92)
	afsb.border_width_left = 2
	afsb.border_width_top = 2
	afsb.border_width_right = 2
	afsb.border_width_bottom = 2
	afsb.border_color = Color(0.76, 0.60, 0.24, 0.92)
	afsb.content_margin_left = 3
	afsb.content_margin_right = 3
	afsb.content_margin_top = 3
	afsb.content_margin_bottom = 3
	art_frame.add_theme_stylebox_override("panel", afsb)
	art_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	outer.add_child(art_frame)
	art_frame.add_child(UIAssets.make_icon_rect(UIAssets.ui_tex("cot_merchant_art.png"), Vector2(150, 165)))

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 8)
	outer.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)

	var shield_d := UIAssets.create_shield(Vector2(48, 48), false)
	header.add_child(shield_d["root"])
	owner_flag_rect = shield_d["flag_rect"]

	title_label = Label.new()
	UIAssets.style_heading(title_label, 22, UIAssets.COLOR_GOLD_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)

	var close := UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 44.0)
	header.add_child(close)

	cot_tabs = HFlowContainer.new()
	cot_tabs.add_theme_constant_override("h_separation", 6)
	cot_tabs.add_theme_constant_override("v_separation", 4)
	root.add_child(cot_tabs)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 8)
	root.add_child(info_row)
	info_row.add_child(UIAssets.make_icon_rect(UIAssets.icon("gold"), Vector2(24, 24)))
	info_label = _make_label(16, UIAssets.COLOR_IVORY_TEXT)
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_row.add_child(info_label)

	members_label = _make_label(14, UIAssets.COLOR_MUTED_GOLD)
	members_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(members_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)

	footer.add_child(UIAssets.make_icon_rect(UIAssets.icon("merchant"), Vector2(26, 26)))
	status_label = _make_label(15, Color(0.70, 0.95, 0.76))
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(status_label)

	send_btn = Button.new()
	send_btn.text = "Enviar Mercader"
	UIAssets.set_btn_icon(send_btn, UIAssets.icon("merchant"), 24)
	send_btn.custom_minimum_size = Vector2(300, 50)
	send_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	send_btn.add_theme_font_size_override("font_size", 16)
	UIAssets.style_gold_btn(send_btn)
	send_btn.pressed.connect(_on_send_merchant)
	footer.add_child(send_btn)

	GameState.trade_changed.connect(func():
		if visible and _cot_pid > 0:
			_refresh()
	)
	visible = false


func _make_label(sz: int, col: Color = UIAssets.COLOR_IVORY_TEXT) -> Label:
	var l := Label.new()
	UIAssets.style_light_label(l, sz, col)
	return l


func show_cot(cot_pid: int) -> void:
	if not GameState.cots.has(cot_pid):
		var keys: Array = GameState.cots.keys()
		if keys.is_empty():
			return
		cot_pid = int(keys[0])
	_cot_pid = cot_pid
	_refresh()
	visible = true


func hide_panel() -> void:
	_cot_pid = -1
	visible = false


func _refresh() -> void:
	if not GameState.cots.has(_cot_pid):
		hide_panel()
		return
	var ptag := GameState.player_tag
	var ts := GameState.trade_sys
	var cot: Dictionary = GameState.cots[_cot_pid]
	var own := str(cot.get("owner", ""))
	var val := float(cot.get("value", 0.0))
	var occ := ts.get_total_merchants_in_cot(cot)
	var my_m := int((cot.get("merchants", {}) as Dictionary).get(ptag, 0))
	var my_ann := ts.get_country_cot_annual_income(GameState, ptag, _cot_pid)
	var chance := ts.get_effective_chance_display(GameState, ptag, _cot_pid) * 100.0

	owner_flag_rect.texture = UIAssets.load_flag_tex(own)
	title_label.text = "Centro de Comercio: %s (%s)" % [str(cot["name"]), GameData.country_name(own)]
	info_label.text = "Valor: %.0f ducados · Plazas: %d/20 · Tus mercaderes: %d · Ingreso: %.1f/año · Éxito: %d%%" % [
		val, occ, my_m, my_ann, int(round(chance))
	]

	for ch: Node in cot_tabs.get_children():
		cot_tabs.remove_child(ch)
		ch.queue_free()
	var shown := 0
	for cid_v in GameState.cots:
		var cid := int(cid_v)
		if ptag != "" and not GameState.colonial_sys.is_discovered(GameState, ptag, cid):
			continue
		var cb := Button.new()
		cb.text = str(GameState.cots[cid]["name"])
		cb.custom_minimum_size = Vector2(96, 34)
		cb.add_theme_font_size_override("font_size", 13)
		if cid == _cot_pid:
			UIAssets.style_gold_btn(cb)
		else:
			UIAssets.style_dark_btn(cb)
		var cap_c := cid
		cb.pressed.connect(func(): show_cot(cap_c))
		cot_tabs.add_child(cb)
		shown += 1
		if shown >= 8:
			break

	var mdict: Dictionary = cot.get("merchants", {})
	var parts: Array[String] = []
	for t_v in mdict:
		var t := str(t_v)
		var cnt := int(mdict[t])
		if cnt > 0:
			parts.append("%s: %d" % [GameData.country_name(t), cnt])
	members_label.text = "Países presentes: " + (", ".join(parts) if not parts.is_empty() else "Ninguno")

	var in_transit := 0
	for tr in GameState.merchant_transit:
		if str(tr["owner"]) == ptag and int(tr["cot_pid"]) == _cot_pid:
			in_transit += 1

	var chk := ts.can_send_merchant(GameState, ptag, _cot_pid)
	send_btn.tooltip_text = "Viaje de %d días" % int(chk["days"]) if bool(chk["ok"]) else str(chk.get("reason", ""))
	send_btn.disabled = not bool(chk["ok"])
	if bool(chk["ok"]):
		send_btn.text = "Enviar Mercader (Sin costo)"
		status_label.text = "Mercaderes disponibles: %s" % GameState.get_merchants_display(ptag) + (" · En camino: %d" % in_transit if in_transit > 0 else "")
	else:
		send_btn.text = str(chk.get("reason", "No disponible"))
		status_label.text = "Mercaderes disponibles: %s" % GameState.get_merchants_display(ptag)


func _on_send_merchant() -> void:
	if _cot_pid <= 0:
		return
	var r := GameState.trade_sys.send_merchant(GameState, GameState.player_tag, _cot_pid)
	if bool(r["ok"]):
		status_label.text = "Mercader enviado (llega en %d días)" % int(r["days"])
	_refresh()
