extends PanelContainer
## Panel de la Curia Papal (PapacyPanel):
## Muestra al Controlador Papal actual, los 15 Cardenales activos (diocesis, controlador, edad)
## y permite sobornar/influir cardenales segun las reglas del juego base de EU3.

signal closed

var ctl_flag: TextureRect
var ctl_name_lbl: Label
var bonuses_lbl: Label
var feedback_lbl: Label
var cardinals_box: VBoxContainer


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -450
	offset_right = 450
	offset_top = -275
	offset_bottom = 275

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Cabecera oscura con insignia catolica/papal original
	var hdr := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.14, 0.08, 0.08, 0.95)
	hsb.border_width_left = 2; hsb.border_width_top = 2; hsb.border_width_right = 2; hsb.border_width_bottom = 2
	hsb.border_color = Color(0.84, 0.68, 0.28, 0.96)
	hsb.corner_radius_top_left = 5; hsb.corner_radius_top_right = 5; hsb.corner_radius_bottom_left = 5; hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 10; hsb.content_margin_right = 10; hsb.content_margin_top = 6; hsb.content_margin_bottom = 6
	hdr.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hdr.add_child(hrow)

	hrow.add_child(UIAssets.make_icon_rect(UIAssets.auth_tex("icon_papacy.png"), Vector2(36, 40)))
	var title := Label.new()
	title.text = "La Santa Sede · Curia Papal"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_heading(title, 22, UIAssets.COLOR_GOLD_TEXT)
	hrow.add_child(title)

	hrow.add_child(UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 40.0))

	# Controlador Papal actual
	var ctl_card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.93, 0.87, 0.74, 0.92)
	csb.border_width_left = 1; csb.border_width_top = 1; csb.border_width_right = 1; csb.border_width_bottom = 1
	csb.border_color = Color(0.66, 0.50, 0.24, 0.86)
	csb.corner_radius_top_left = 5; csb.corner_radius_top_right = 5; csb.corner_radius_bottom_left = 5; csb.corner_radius_bottom_right = 5
	csb.content_margin_left = 10; csb.content_margin_right = 10; csb.content_margin_top = 6; csb.content_margin_bottom = 6
	ctl_card.add_theme_stylebox_override("panel", csb)
	root.add_child(ctl_card)

	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 12)
	ctl_card.add_child(crow)

	var sh := UIAssets.create_shield(Vector2(54, 54), false)
	crow.add_child(sh["root"])
	ctl_flag = sh["flag_rect"]

	var cinfo := VBoxContainer.new()
	cinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cinfo.add_theme_constant_override("separation", 2)
	crow.add_child(cinfo)

	ctl_name_lbl = Label.new()
	UIAssets.style_ink_label(ctl_name_lbl, 18, UIAssets.COLOR_INK_DARK, true)
	cinfo.add_child(ctl_name_lbl)

	bonuses_lbl = Label.new()
	bonuses_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	UIAssets.style_ink_label(bonuses_lbl, 12, Color(0.14, 0.36, 0.14), false)
	cinfo.add_child(bonuses_lbl)

	feedback_lbl = Label.new()
	UIAssets.style_ink_label(feedback_lbl, 13, Color(0.56, 0.14, 0.10), false)
	root.add_child(feedback_lbl)

	# Lista de Cardenales del Colegio Cardenalicio
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	cardinals_box = VBoxContainer.new()
	cardinals_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cardinals_box.add_theme_constant_override("separation", 5)
	scroll.add_child(cardinals_box)

	GameState.papacy_changed.connect(func():
		if visible:
			refresh()
	)
	visible = false


func show_panel() -> void:
	feedback_lbl.text = ""
	refresh()
	visible = true


func hide_panel() -> void:
	visible = false


func refresh() -> void:
	if GameState.authenticity_sys == null:
		return
	var snap: Dictionary = GameState.authenticity_sys.get_papacy_snapshot(GameState)
	var ctl := str(snap.get("controller", "PAP"))
	var counts: Dictionary = snap.get("counts", {})
	var ctl_n := int(counts.get(ctl, 0))
	ctl_flag.texture = UIAssets.load_flag_tex(ctl)
	ctl_name_lbl.text = "Controlador Papal: %s (%d cardenales)" % [str(snap.get("controller_name", "")), ctl_n]

	var defs: Dictionary = snap.get("defines", {})
	var cd_days := int(snap.get("player_cooldown_days", 0))
	var cd_txt := " · Espera soborno: %dd" % cd_days if cd_days > 0 else " · Listo para influir"
	bonuses_lbl.text = "Controlador Curia: +%d Dip/año · +%.1f%% Prestigio · %.0f%% Coste Estabilidad | Por cardenal: +%.1f%% Prestigio, %.1f Infamia%s" % [
		int(defs.get("controller_diplomats", 1)),
		float(defs.get("controller_prestige", 0.01)) * 100.0,
		float(defs.get("controller_stability_cost_mod", -0.05)) * 100.0,
		float(defs.get("per_cardinal_prestige", 0.002)) * 100.0,
		float(defs.get("per_cardinal_badboy", -0.1)),
		cd_txt,
	]

	for ch: Node in cardinals_box.get_children():
		cardinals_box.remove_child(ch)
		ch.queue_free()

	var ptag := GameState.player_tag
	var is_cath := (ptag != "" and str(GameState.countries.get(ptag, {}).get("religion", "")) == "catholic")
	var cards: Array = snap.get("cardinals", [])
	for i in cards.size():
		var c: Dictionary = cards[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var ctl_t := str(c.get("controller_tag", ""))
		var home_t := str(c.get("home_tag", ""))
		var pid := int(c.get("province_id", -1))
		var pname := str(GameData.provinces.get(pid, {}).get("name", ""))

		row.add_child(UIAssets.make_icon_rect(UIAssets.load_flag_tex(ctl_t), Vector2(24, 24)))
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s (%s · %s, %d años) — Lealtad: %s" % [
			str(c.get("name", "Cardenal")), pname, GameData.country_name(home_t), int(c.get("age", 55)), GameData.country_name(ctl_t)
		]
		UIAssets.style_ink_label(lbl, 13, UIAssets.COLOR_INK_DARK, false)
		row.add_child(lbl)

		var btn := Button.new()
		var cost := GameState.authenticity_sys.get_cardinal_bribe_cost(GameState, ptag, i)
		btn.custom_minimum_size = Vector2(146, 32)
		btn.add_theme_font_size_override("font_size", 12)
		if ctl_t == ptag:
			btn.text = "Leal a tu corona"
			btn.disabled = true
			UIAssets.style_dark_btn(btn)
		else:
			btn.text = "Sobornar (%d d.)" % cost
			btn.disabled = (not is_cath) or cd_days > 0
			UIAssets.style_gold_btn(btn)
			var idx := i
			btn.pressed.connect(func():
				AudioSystem.play_sfx("click")
				var res := GameState.authenticity_sys.bribe_cardinal(GameState, ptag, idx)
				feedback_lbl.text = str(res.get("msg", res.get("reason", "")))
				refresh()
			)
		row.add_child(btn)
		cardinals_box.add_child(row)
