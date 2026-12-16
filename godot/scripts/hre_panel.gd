extends PanelContainer
## Panel del Sacro Imperio Romano (HREPanel):
## Muestra al Emperador actual, los 7 Principes Electores y sus votos,
## el conteo/lista de estados miembros y las bonificaciones imperiales del juego base.

signal closed
signal focus_province_requested(pid: int)

var emp_flag: TextureRect
var emp_name_lbl: Label
var emp_monarch_lbl: Label
var stats_lbl: Label
var electors_box: VBoxContainer
var members_box: HFlowContainer
var bonuses_lbl: Label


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

	# Cabecera oscura con aguila bicefala original (shield_hre.png)
	var hdr := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.12, 0.10, 0.06, 0.95)
	hsb.border_width_left = 2; hsb.border_width_top = 2; hsb.border_width_right = 2; hsb.border_width_bottom = 2
	hsb.border_color = Color(0.82, 0.66, 0.26, 0.96)
	hsb.corner_radius_top_left = 5; hsb.corner_radius_top_right = 5; hsb.corner_radius_bottom_left = 5; hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 10; hsb.content_margin_right = 10; hsb.content_margin_top = 6; hsb.content_margin_bottom = 6
	hdr.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hdr.add_child(hrow)

	hrow.add_child(UIAssets.make_icon_rect(UIAssets.auth_tex("shield_hre.png"), Vector2(40, 40)))
	var title := Label.new()
	title.text = "Sacro Imperio Romano Germánico"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_heading(title, 22, UIAssets.COLOR_GOLD_TEXT)
	hrow.add_child(title)

	stats_lbl = Label.new()
	UIAssets.style_light_label(stats_lbl, 14, UIAssets.COLOR_IVORY_TEXT)
	hrow.add_child(stats_lbl)

	hrow.add_child(UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 40.0))

	# Bloque del Emperador actual + bonificaciones imperiales
	var emp_card := PanelContainer.new()
	var esb := StyleBoxFlat.new()
	esb.bg_color = Color(0.92, 0.86, 0.72, 0.92)
	esb.border_width_left = 1; esb.border_width_top = 1; esb.border_width_right = 1; esb.border_width_bottom = 1
	esb.border_color = Color(0.62, 0.48, 0.22, 0.85)
	esb.corner_radius_top_left = 5; esb.corner_radius_top_right = 5; esb.corner_radius_bottom_left = 5; esb.corner_radius_bottom_right = 5
	esb.content_margin_left = 10; esb.content_margin_right = 10; esb.content_margin_top = 6; esb.content_margin_bottom = 6
	emp_card.add_theme_stylebox_override("panel", esb)
	root.add_child(emp_card)

	var erow := HBoxContainer.new()
	erow.add_theme_constant_override("separation", 12)
	emp_card.add_child(erow)

	var sh := UIAssets.create_shield(Vector2(56, 56), false)
	erow.add_child(sh["root"])
	emp_flag = sh["flag_rect"]

	var einfo := VBoxContainer.new()
	einfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	einfo.add_theme_constant_override("separation", 2)
	erow.add_child(einfo)

	emp_name_lbl = Label.new()
	UIAssets.style_ink_label(emp_name_lbl, 18, UIAssets.COLOR_INK_DARK, true)
	einfo.add_child(emp_name_lbl)

	emp_monarch_lbl = Label.new()
	UIAssets.style_ink_label(emp_monarch_lbl, 13, UIAssets.COLOR_INK_MUTED, false)
	einfo.add_child(emp_monarch_lbl)

	bonuses_lbl = Label.new()
	bonuses_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	UIAssets.style_ink_label(bonuses_lbl, 12, Color(0.14, 0.36, 0.14), false)
	einfo.add_child(bonuses_lbl)

	# Dos columnas inferiores: Electores y sus votos | Estados Miembros del Imperio
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	root.add_child(cols)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.1
	cols.add_child(left_col)

	var el_hdr := Label.new()
	el_hdr.text = "Príncipes Electores y Votos"
	UIAssets.style_ink_label(el_hdr, 15, UIAssets.COLOR_INK_DARK, true)
	left_col.add_child(el_hdr)

	var el_scroll := ScrollContainer.new()
	el_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(el_scroll)

	electors_box = VBoxContainer.new()
	electors_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	electors_box.add_theme_constant_override("separation", 4)
	el_scroll.add_child(electors_box)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	cols.add_child(right_col)

	var mem_hdr := Label.new()
	mem_hdr.text = "Estados Miembros del Imperio"
	UIAssets.style_ink_label(mem_hdr, 15, UIAssets.COLOR_INK_DARK, true)
	right_col.add_child(mem_hdr)

	var mem_scroll := ScrollContainer.new()
	mem_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(mem_scroll)

	members_box = HFlowContainer.new()
	members_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	members_box.add_theme_constant_override("h_separation", 4)
	members_box.add_theme_constant_override("v_separation", 4)
	mem_scroll.add_child(members_box)

	GameState.hre_changed.connect(func():
		if visible:
			refresh()
	)
	visible = false


func show_panel() -> void:
	refresh()
	visible = true


func hide_panel() -> void:
	visible = false


func refresh() -> void:
	if GameState.authenticity_sys == null:
		return
	var snap: Dictionary = GameState.authenticity_sys.get_hre_snapshot(GameState)
	var emp := str(snap.get("emperor", ""))
	emp_flag.texture = UIAssets.load_flag_tex(emp)
	emp_name_lbl.text = "Emperador actual: %s" % str(snap.get("emperor_name", ""))
	emp_monarch_lbl.text = "Soberano: %s" % str(snap.get("emperor_monarch", ""))
	var m_cnt := int(snap.get("member_count", 0))
	var p_cnt := int(snap.get("province_count", 0))
	stats_lbl.text = "%d Estados · %d Provincias" % [m_cnt, p_cnt]

	var b: Dictionary = snap.get("bonuses", {})
	var fl_tot := m_cnt * int(b.get("per_state_forcelimit", 2))
	bonuses_lbl.text = "Bonif. Emperador: +%d Dip/año · +%d Límite terrestre (%d estados) · +%.1f%% Prestigio | Miembros: -%.2f Infamia · +%.1f%% Prestigio" % [
		int(b.get("emperor_diplomats", 1)), fl_tot, m_cnt, float(m_cnt) * float(b.get("per_state_prestige", 0.001)) * 100.0,
		absf(float(b.get("member_badboy", -0.25))), float(b.get("member_prestige", 0.002)) * 100.0
	]

	for ch: Node in electors_box.get_children():
		electors_box.remove_child(ch)
		ch.queue_free()
	for el_v in snap.get("electors", []):
		var el: Dictionary = el_v
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var f1 := UIAssets.make_icon_rect(UIAssets.load_flag_tex(str(el["tag"])), Vector2(22, 22))
		row.add_child(f1)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  →  vota a %s" % [str(el["name"]), str(el["vote_name"])]
		UIAssets.style_ink_label(lbl, 13, UIAssets.COLOR_INK_DARK, false)
		row.add_child(lbl)
		var f2 := UIAssets.make_icon_rect(UIAssets.load_flag_tex(str(el["vote_tag"])), Vector2(20, 20))
		row.add_child(f2)
		var rel_l := Label.new()
		rel_l.text = "(Rel %+d)" % int(el.get("relation_player", 0))
		UIAssets.style_ink_label(rel_l, 12, UIAssets.COLOR_INK_MUTED, false)
		row.add_child(rel_l)
		electors_box.add_child(row)

	for ch: Node in members_box.get_children():
		members_box.remove_child(ch)
		ch.queue_free()
	for mtag_v in snap.get("members", []):
		var mtag := str(mtag_v)
		var mb := Button.new()
		mb.text = GameData.country_name(mtag)
		mb.custom_minimum_size = Vector2(118, 28)
		mb.add_theme_font_size_override("font_size", 11)
		UIAssets.set_btn_icon(mb, UIAssets.load_flag_tex(mtag), 16)
		UIAssets.style_dark_btn(mb)
		var cap := int(GameState.countries.get(mtag, {}).get("capital", -1))
		mb.pressed.connect(func():
			if cap > 0:
				AudioSystem.play_sfx("click")
				focus_province_requested.emit(cap)
				hide_panel()
		)
		members_box.add_child(mb)
