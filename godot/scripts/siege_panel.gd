extends PanelContainer
## Ventana clasica de Asedio EU3 PC (SiegeWindow):
## Nivel de fortaleza y muralla, guarnicion restante, estado descriptivo con icono
## (escasez de comida/agua, deserciones, brecha), porcentaje de avance y boton Asaltar fortaleza.

signal closed

var _siege_pid: int = -1
var title_label: Label
var status_label: Label
var condition_badge: PanelContainer
var condition_label: Label
var besieger_flag: TextureRect
var defender_flag: TextureRect
var detail_label: Label
var fort_detail_label: Label
var progress_bar: ProgressBar
var assault_btn: Button


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 232)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Cabecera oscura madera/oro
	var hdr_bar := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.11, 0.13, 0.09, 0.94)
	hsb.border_width_left = 2; hsb.border_width_top = 2; hsb.border_width_right = 2; hsb.border_width_bottom = 2
	hsb.border_color = Color(0.78, 0.62, 0.26, 0.95)
	hsb.corner_radius_top_left = 5; hsb.corner_radius_top_right = 5; hsb.corner_radius_bottom_left = 5; hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 10; hsb.content_margin_right = 10; hsb.content_margin_top = 6; hsb.content_margin_bottom = 6
	hdr_bar.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr_bar)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	hdr_bar.add_child(header)

	header.add_child(UIAssets.make_icon_rect(UIAssets.icon("fort"), Vector2(28, 28)))
	title_label = Label.new()
	UIAssets.style_heading(title_label, 20, UIAssets.COLOR_GOLD_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)

	status_label = Label.new()
	UIAssets.style_light_label(status_label, 14, Color(1.0, 0.88, 0.46))
	header.add_child(status_label)

	assault_btn = Button.new()
	assault_btn.text = "Asaltar fortaleza"
	UIAssets.set_btn_icon(assault_btn, UIAssets.icon("war_swords"), 20)
	assault_btn.custom_minimum_size = Vector2(182, 42)
	assault_btn.add_theme_font_size_override("font_size", 15)
	UIAssets.style_gold_btn(assault_btn)
	assault_btn.pressed.connect(func():
		if _siege_pid > 0:
			AudioSystem.play_sfx("battle_start")
			GameState.siege_sys.start_assault(GameState, _siege_pid)
	)
	header.add_child(assault_btn)

	header.add_child(UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 42.0))

	# Cuerpo: Escudo sitiador | Estado de muralla + guarnicion + progreso | Escudo defensor
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	var b_sh := UIAssets.create_shield(Vector2(60, 60), false)
	body.add_child(b_sh["root"])
	besieger_flag = b_sh["flag_rect"]

	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	body.add_child(center)

	var top_info := HBoxContainer.new()
	top_info.add_theme_constant_override("separation", 10)
	center.add_child(top_info)

	detail_label = Label.new()
	detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_ink_label(detail_label, 16, UIAssets.COLOR_INK_DARK, true)
	top_info.add_child(detail_label)

	# Placa descriptiva del estado actual del asedio (comida, agua, deserciones, brecha)
	condition_badge = PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.24, 0.16, 0.08, 0.94)
	csb.border_width_left = 1; csb.border_width_top = 1; csb.border_width_right = 1; csb.border_width_bottom = 1
	csb.border_color = Color(0.84, 0.66, 0.28, 0.95)
	csb.corner_radius_top_left = 4; csb.corner_radius_top_right = 4; csb.corner_radius_bottom_left = 4; csb.corner_radius_bottom_right = 4
	csb.content_margin_left = 10; csb.content_margin_right = 10; csb.content_margin_top = 4; csb.content_margin_bottom = 4
	condition_badge.add_theme_stylebox_override("panel", csb)
	top_info.add_child(condition_badge)

	condition_label = Label.new()
	UIAssets.style_light_label(condition_label, 14, Color(1.0, 0.92, 0.72))
	condition_badge.add_child(condition_label)

	fort_detail_label = Label.new()
	UIAssets.style_ink_label(fort_detail_label, 14, UIAssets.COLOR_INK_MUTED, false)
	center.add_child(fort_detail_label)

	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size = Vector2(0, 26)
	progress_bar.max_value = 100.0
	progress_bar.show_percentage = true
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color(0.18, 0.13, 0.09, 0.92)
	pbg.corner_radius_top_left = 4; pbg.corner_radius_top_right = 4; pbg.corner_radius_bottom_left = 4; pbg.corner_radius_bottom_right = 4
	progress_bar.add_theme_stylebox_override("background", pbg)
	var pfill := StyleBoxFlat.new()
	pfill.bg_color = Color(0.76, 0.56, 0.16, 0.96)
	pfill.corner_radius_top_left = 4; pfill.corner_radius_top_right = 4; pfill.corner_radius_bottom_left = 4; pfill.corner_radius_bottom_right = 4
	progress_bar.add_theme_stylebox_override("fill", pfill)
	center.add_child(progress_bar)

	var d_sh := UIAssets.create_shield(Vector2(60, 60), false)
	body.add_child(d_sh["root"])
	defender_flag = d_sh["flag_rect"]

	GameState.sieges_changed.connect(func():
		if _siege_pid > 0:
			_refresh()
	)
	visible = false


func show_siege(pid: int) -> void:
	_siege_pid = pid
	_refresh()


func hide_panel() -> void:
	_siege_pid = -1
	visible = false


func _describe_condition(sg: Dictionary) -> Array:
	var ev := str(sg.get("last_event", "Asedio iniciado"))
	if bool(sg.get("assaulting", false)):
		return ["⚔ Asalto a las murallas", Color(0.54, 0.10, 0.08, 0.96)]
	if bool(sg.get("breach", false)) or ev.contains("Brecha"):
		return ["💥 ¡Brecha en la muralla!", Color(0.56, 0.16, 0.08, 0.96)]
	if ev.contains("agua"):
		return ["💧 Escasez de agua", Color(0.14, 0.34, 0.44, 0.96)]
	if ev.contains("alimento") or ev.contains("comida"):
		return ["🍞 Escasez de comida", Color(0.46, 0.30, 0.08, 0.96)]
	if ev.contains("Deserción"):
		return ["🏳 Deserciones en la guarnición", Color(0.42, 0.22, 0.10, 0.96)]
	if bool(sg.get("stalled", false)):
		return ["⚠ Tropas insuficientes", Color(0.32, 0.26, 0.18, 0.94)]
	return ["🛡 Murallas intactas · " + ev, Color(0.20, 0.18, 0.14, 0.94)]


func _refresh() -> void:
	if not GameState.sieges.has(_siege_pid):
		hide_panel()
		return
	var sg: Dictionary = GameState.sieges[_siege_pid]
	var pname := str(GameData.provinces.get(_siege_pid, {}).get("name", "Provincia %d" % _siege_pid))
	var breach := bool(sg.get("breach", false))
	var wall_txt := "Muralla con BRECHA" if breach else "Muralla intacta"
	title_label.text = "Asedio de %s · Fortaleza Nv. %d" % [pname, int(sg["fort_level"])]
	status_label.text = "Ciclo %d/%dd · Dado %d" % [int(sg["day_in_cycle"]), int(sg["cycle_days"]), int(sg.get("last_roll", 0))]

	var cond := _describe_condition(sg)
	condition_label.text = str(cond[0])
	var csb := condition_badge.get_theme_stylebox("panel") as StyleBoxFlat
	if csb != null:
		csb.bg_color = cond[1]

	var btag := str(sg["besieger_tag"])
	var dtag := str(sg["defender_tag"])
	besieger_flag.texture = UIAssets.load_flag_tex(btag)
	defender_flag.texture = UIAssets.load_flag_tex(dtag)
	var pct := GameState.siege_sys.get_siege_progress_pct(sg)
	progress_bar.value = float(pct)

	var ta := GameState.siege_sys.get_siege_troops_and_artillery(GameState, _siege_pid, btag)
	detail_label.text = "%s asedia a %s" % [GameData.country_name(btag), GameData.country_name(dtag)]
	fort_detail_label.text = "%s · Guarnición: %d/%d · Sitiadores: %d (Artillería +%d) · Avance: %d/8 (%d%%)" % [
		wall_txt, int(sg["garrison"]), int(sg["max_garrison"]), ta.x, mini(3, ta.y), int(sg["progress"]), pct
	]

	var is_p := GameState.is_player(btag)
	assault_btn.visible = is_p
	if is_p:
		assault_btn.disabled = bool(sg.get("stalled", false)) or bool(sg.get("assaulting", false))
		assault_btn.text = "Asaltando..." if bool(sg.get("assaulting", false)) else "Asaltar fortaleza"
	visible = true
