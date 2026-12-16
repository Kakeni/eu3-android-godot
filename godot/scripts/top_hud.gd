extends PanelContainer
## HUD superior clasico de EU3 PC en HD: escudo barroco con leones, recursos con iconos reales,
## estabilidad, prestigio, infamia, agentes, indicador de guerra, fecha y reloj tactil con Safe Area.

signal war_panel_requested(war_id: int)
signal country_panel_requested()
signal menu_requested()
signal lobby_options_requested()

var select_row: HBoxContainer
var select_banner: Label
var select_load_btn: Button
var select_options_btn: Button
var playing_row: HBoxContainer
var country_btn: Button
var flag_rect: TextureRect
var country_label: Label
var treasury_label: Label
var manpower_label: Label
var stability_label: Label
var prestige_label: Label
var infamy_label: Label
var colonists_label: Label
var diplomats_label: Label
var missionaries_label: Label
var merchants_label: Label
var war_btn: Button
var date_label: Label
var pause_btn: Button
var speed_down_btn: Button
var speed_up_btn: Button
var menu_btn: Button
var speed_btns: Array[Button] = []
var _panel_style: StyleBox
var _active_war_id: int = -1


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"TopBarPanel"
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	custom_minimum_size = Vector2(0, 74)
	grow_vertical = Control.GROW_DIRECTION_END

	var base_sb := get_theme_stylebox("panel", "TopBarPanel")
	if base_sb != null:
		_panel_style = base_sb.duplicate()
		add_theme_stylebox_override("panel", _panel_style)
	else:
		var fb := StyleBoxFlat.new()
		fb.bg_color = Color(0.09, 0.12, 0.09, 0.96)
		fb.border_width_bottom = 2
		fb.border_color = Color(0.76, 0.62, 0.30, 0.95)
		_panel_style = fb
		add_theme_stylebox_override("panel", _panel_style)
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)

	var root := VBoxContainer.new()
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(root)

	# --- Modo selector de pais: cinta carmesi clasica de EU3 + boton dorado Cargar partida ---
	select_row = HBoxContainer.new()
	select_row.add_theme_constant_override("separation", 14)
	select_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(select_row)

	var banner_wrap := Control.new()
	banner_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_wrap.custom_minimum_size = Vector2(0, 56)
	banner_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	select_row.add_child(banner_wrap)

	var banner_tex := TextureRect.new()
	banner_tex.texture = UIAssets.ui_tex("banner_crimson.png")
	banner_tex.set_anchors_preset(Control.PRESET_CENTER)
	banner_tex.custom_minimum_size = Vector2(720, 54)
	banner_tex.offset_left = -360
	banner_tex.offset_right = 360
	banner_tex.offset_top = -27
	banner_tex.offset_bottom = 27
	banner_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_tex.stretch_mode = TextureRect.STRETCH_SCALE
	banner_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_wrap.add_child(banner_tex)

	select_banner = Label.new()
	select_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	select_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	select_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIAssets.style_heading(select_banner, 20, UIAssets.COLOR_GOLD_TEXT)
	banner_wrap.add_child(select_banner)

	select_load_btn = Button.new()
	select_load_btn.text = "Cargar partida"
	select_load_btn.custom_minimum_size = Vector2(168, 48)
	select_load_btn.add_theme_font_size_override("font_size", 16)
	UIAssets.style_gold_btn(select_load_btn)
	select_load_btn.pressed.connect(func(): menu_requested.emit())
	select_row.add_child(select_load_btn)

	select_options_btn = Button.new()
	select_options_btn.text = "Opciones"
	select_options_btn.custom_minimum_size = Vector2(130, 48)
	select_options_btn.add_theme_font_size_override("font_size", 16)
	UIAssets.style_gold_btn(select_options_btn)
	select_options_btn.pressed.connect(func(): lobby_options_requested.emit())
	select_row.add_child(select_options_btn)

	# --- Modo partida activa: barra horizontal clasica de EU3 PC ---
	playing_row = HBoxContainer.new()
	playing_row.add_theme_constant_override("separation", 3)
	playing_row.alignment = BoxContainer.ALIGNMENT_CENTER
	playing_row.visible = false
	root.add_child(playing_row)

	# Escudo grande barroco con marco de leones (tocar abre Panel de Gobierno)
	country_btn = Button.new()
	country_btn.flat = true
	country_btn.theme_type_variation = &"IconButton"
	country_btn.custom_minimum_size = Vector2(64, 62)
	country_btn.pressed.connect(func(): country_panel_requested.emit())
	playing_row.add_child(country_btn)

	var shield_d := UIAssets.create_shield(Vector2(64, 62), true)
	var shield_root: Control = shield_d["root"]
	shield_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	country_btn.add_child(shield_root)
	flag_rect = shield_d["flag_rect"]

	var country_plate := PanelContainer.new()
	var plate_style := StyleBoxFlat.new()
	plate_style.bg_color = Color("#1B3E66")
	plate_style.border_color = Color("#C8A24A")
	plate_style.set_border_width_all(1)
	plate_style.set_corner_radius_all(5)
	plate_style.set_content_margin_all(5.0)
	country_plate.add_theme_stylebox_override("panel", plate_style)
	country_plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	country_plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	country_plate.custom_minimum_size = Vector2(90, 44)
	playing_row.add_child(country_plate)
	country_label = Label.new()
	UIAssets.style_heading(country_label, 16, UIAssets.COLOR_GOLD_TEXT)
	country_label.clip_text = true
	country_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	country_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	country_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	country_plate.add_child(country_label)

	# Bloque de recursos con iconos reales de gfx/interface/
	var tr_chip := _make_stat_chip("gold", 15, Color(1.0, 0.88, 0.34))
	treasury_label = tr_chip["label"]
	playing_row.add_child(tr_chip["box"])

	var mp_chip := _make_stat_chip("manpower", 14, Color(0.76, 0.94, 0.74))
	manpower_label = mp_chip["label"]
	playing_row.add_child(mp_chip["box"])

	var st_chip := _make_stat_chip("stability", 14, Color(0.96, 0.90, 0.70))
	stability_label = st_chip["label"]
	playing_row.add_child(st_chip["box"])

	var pr_chip := _make_stat_chip("prestige", 14, Color(0.98, 0.86, 0.50))
	prestige_label = pr_chip["label"]
	playing_row.add_child(pr_chip["box"])

	var inf_chip := _make_stat_chip("infamy", 13, Color(0.95, 0.68, 0.62))
	infamy_label = inf_chip["label"]
	playing_row.add_child(inf_chip["box"])

	# Bloque de agentes (Colonos, Diplomaticos, Misioneros, Mercaderes)
	var agents := GridContainer.new()
	agents.columns = 2
	agents.add_theme_constant_override("h_separation", 3)
	agents.add_theme_constant_override("v_separation", 2)
	agents.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	playing_row.add_child(agents)
	var col_chip := _make_stat_chip("colonist", 13, Color(0.68, 0.92, 1.0))
	colonists_label = col_chip["label"]
	agents.add_child(col_chip["box"])

	var dip_chip := _make_stat_chip("diplomat", 13, Color(0.95, 0.84, 0.96))
	diplomats_label = dip_chip["label"]
	agents.add_child(dip_chip["box"])

	var mis_chip := _make_stat_chip("missionary", 13, Color(1.0, 0.88, 0.64))
	missionaries_label = mis_chip["label"]
	agents.add_child(mis_chip["box"])

	var mer_chip := _make_stat_chip("merchant", 13, Color(1.0, 0.82, 0.42))
	merchants_label = mer_chip["label"]
	agents.add_child(mer_chip["box"])

	# Indicador de guerra activa
	war_btn = Button.new()
	war_btn.text = "⚔ 0%"
	war_btn.custom_minimum_size = Vector2(74, 44)
	war_btn.add_theme_font_size_override("font_size", 14)
	UIAssets.style_dark_btn(war_btn)
	war_btn.add_theme_color_override("font_color", Color(1.0, 0.56, 0.48))
	war_btn.visible = false
	war_btn.pressed.connect(func():
		if _active_war_id > 0:
			war_panel_requested.emit(_active_war_id)
	)
	playing_row.add_child(war_btn)

	# Placa de fecha clasica + controles de reloj
	var date_panel := PanelContainer.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.06, 0.08, 0.06, 0.82)
	dsb.border_width_left = 1
	dsb.border_width_top = 1
	dsb.border_width_right = 1
	dsb.border_width_bottom = 1
	dsb.border_color = Color(0.72, 0.58, 0.26, 0.85)
	dsb.corner_radius_top_left = 4
	dsb.corner_radius_top_right = 4
	dsb.corner_radius_bottom_left = 4
	dsb.corner_radius_bottom_right = 4
	dsb.content_margin_left = 8
	dsb.content_margin_right = 8
	dsb.content_margin_top = 4
	dsb.content_margin_bottom = 4
	date_panel.add_theme_stylebox_override("panel", dsb)
	playing_row.add_child(date_panel)

	date_label = Label.new()
	UIAssets.style_heading(date_label, 15, UIAssets.COLOR_IVORY_TEXT)
	date_label.custom_minimum_size = Vector2(102, 0)
	date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	date_panel.add_child(date_label)

	speed_down_btn = _make_speed_step("−", GameClock.speed_down)
	pause_btn = Button.new()
	pause_btn.custom_minimum_size = Vector2(44, 44)
	pause_btn.add_theme_font_size_override("font_size", 18)
	UIAssets.style_gold_btn(pause_btn)
	pause_btn.pressed.connect(func(): GameClock.toggle_pause())
	playing_row.add_child(pause_btn)

	for s in range(1, 6):
		var b := Button.new()
		b.text = "%dx" % s
		b.custom_minimum_size = Vector2(36, 42)
		b.add_theme_font_size_override("font_size", 13)
		UIAssets.style_dark_btn(b)
		var spd := s
		b.pressed.connect(func(): GameClock.set_speed(spd))
		playing_row.add_child(b)
		speed_btns.append(b)

	speed_up_btn = _make_speed_step("+", GameClock.speed_up)
	menu_btn = Button.new()
	menu_btn.text = "≡"
	menu_btn.custom_minimum_size = Vector2(44, 44)
	menu_btn.add_theme_font_size_override("font_size", 20)
	UIAssets.style_gold_btn(menu_btn)
	menu_btn.pressed.connect(func(): menu_requested.emit())
	playing_row.add_child(menu_btn)

	GameState.game_started.connect(_on_game_started)
	GameState.state_loaded.connect(_refresh_mode)
	GameState.returned_to_select.connect(_refresh_mode)
	GameState.scenario_date_changed.connect(func(_y: int, _m: int, _d: int): _refresh_mode())
	GameState.economy_updated.connect(_request_refresh)
	GameState.wars_changed.connect(_refresh_wars)
	GameState.diplomacy_changed.connect(_request_refresh)
	GameState.internal_changed.connect(_request_refresh)
	GameState.trade_changed.connect(_request_refresh)
	set_process(false)
	GameClock.day_passed.connect(func(_y, _m, _d): _refresh_date())
	GameClock.pause_changed.connect(func(_p): _refresh_clock_controls())
	GameClock.speed_changed.connect(func(_s): _refresh_clock_controls())
	_refresh_mode()


func _make_speed_step(symbol: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = symbol
	button.custom_minimum_size = Vector2(38, 44)
	button.add_theme_font_size_override("font_size", 18)
	UIAssets.style_dark_btn(button)
	button.pressed.connect(action)
	playing_row.add_child(button)
	return button


func _make_stat_chip(icon_name: String, font_sz: int, col: Color) -> Dictionary:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.05, 0.65)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.56, 0.45, 0.20, 0.58)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	panel.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	panel.add_child(hb)

	var tex := UIAssets.icon(icon_name)
	if tex != null:
		hb.add_child(UIAssets.make_icon_rect(tex, Vector2(20, 20)))

	var l := Label.new()
	UIAssets.style_light_label(l, font_sz, col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	return {"box": panel, "label": l}


func _apply_safe_area() -> void:
	if _panel_style == null:
		return
	var win_sz := DisplayServer.window_get_size()
	if win_sz.x <= 0 or win_sz.y <= 0:
		return
	var safe := DisplayServer.get_display_safe_area()
	var vp_sz := get_viewport_rect().size
	if vp_sz.x <= 0.0 or vp_sz.y <= 0.0:
		return
	var sx := vp_sz.x / float(win_sz.x)
	var sy := vp_sz.y / float(win_sz.y)
	var left_pad := maxf(10.0, float(safe.position.x) * sx + 6.0)
	var right_pad := maxf(10.0, float(win_sz.x - (safe.position.x + safe.size.x)) * sx + 6.0)
	var top_pad := maxf(5.0, float(safe.position.y) * sy + 4.0)
	_panel_style.content_margin_left = left_pad
	_panel_style.content_margin_right = right_pad
	_panel_style.content_margin_top = top_pad


func _on_game_started(_tag: String) -> void:
	_refresh_mode()


func _refresh_mode() -> void:
	var playing := (GameState.mode == GameState.Mode.PLAYING)
	select_row.visible = not playing
	playing_row.visible = playing
	if not playing:
		select_banner.text = "%s · Toca cualquier provincia para elegir tu país" % GameClock.format_date()
	if playing:
		var tag := GameState.player_tag
		var country_name: String = GameData.country_name(tag)
		country_label.text = "%s · Ironman" % country_name if GameState.is_ironman() else country_name
		country_label.tooltip_text = country_label.text
		country_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if GameState.is_ironman() else TextServer.AUTOWRAP_OFF
		country_label.max_lines_visible = 2
		flag_rect.texture = UIAssets.load_flag_tex(tag)
		_refresh_economy()
		_refresh_wars()
		_refresh_date()
		_refresh_clock_controls()


func _request_refresh() -> void:
	set_process(true)


func _process(_delta: float) -> void:
	set_process(false)
	_refresh_economy()


func _refresh_economy() -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	var tag := GameState.player_tag
	var c: Dictionary = GameState.countries.get(tag, {})
	treasury_label.text = "Tesoro: %s" % GameState.get_treasury_display(tag)
	manpower_label.text = "MP: %s" % GameState.get_manpower_display(tag)
	var stab := int(c.get("stability", 0))
	stability_label.text = "%+d" % stab
	stability_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.58) if stab > 0 else (Color(1.0, 0.48, 0.42) if stab < 0 else UIAssets.COLOR_IVORY_TEXT))
	var prest := int(round(float(c.get("prestige", 0.0))))
	prestige_label.text = "%+d" % prest
	var inf := float(c.get("badboy", c.get("infamy", 0.0)))
	infamy_label.text = "%.1f" % inf
	colonists_label.text = "Col: %s" % GameState.get_colonists_display(tag)
	diplomats_label.text = "Dip: %s" % GameState.get_diplomats_display(tag)
	missionaries_label.text = "Mis: %s" % GameState.get_missionaries_display(tag)
	merchants_label.text = "Mer: %s" % GameState.get_merchants_display(tag)


func _refresh_wars() -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		war_btn.visible = false
		_active_war_id = -1
		return
	var pwars := GameState.diplomacy_sys.get_wars_of(GameState, GameState.player_tag)
	if pwars.is_empty():
		war_btn.visible = false
		_active_war_id = -1
	else:
		var w: Dictionary = pwars[0]
		_active_war_id = int(w["id"])
		var ws := GameState.diplomacy_sys.get_warscore_for(w, GameState.player_tag)
		war_btn.text = "⚔ %+d%%" % ws
		war_btn.visible = true


func _refresh_date() -> void:
	date_label.text = GameClock.format_date()


func _refresh_clock_controls() -> void:
	pause_btn.text = "▶" if GameClock.paused else "⏸"
	speed_down_btn.disabled = GameClock.speed <= 1
	speed_up_btn.disabled = GameClock.speed >= 5
	for i in speed_btns.size():
		var spd := i + 1
		var b: Button = speed_btns[i]
		b.disabled = false
		if spd == GameClock.speed:
			UIAssets.style_gold_btn(b)
		else:
			UIAssets.style_dark_btn(b)
