extends PanelContainer
## Registro cronologico de sucesos colapsable (Event Log) en la esquina inferior izquierda:
## Inicia cerrado por defecto para dejar el mapa 3D despejado; al abrir muestra guerras, paces,
## batallas, asedios, descubrimientos, tecnologias y eventos en pergamino semitransparente.

signal focus_province_requested(pid: int)

var expanded: bool = false
var toggle_btn: Button
var scroll: ScrollContainer
var log_box: VBoxContainer
var _preview: VBoxContainer
var _lines: Array[Button] = []


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#18120AD8")
	sb.set_border_width_all(1)
	sb.border_color = Color(0.76, 0.60, 0.28, 0.92)
	sb.corner_radius_top_left = 6; sb.corner_radius_top_right = 6; sb.corner_radius_bottom_left = 6; sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 5; sb.content_margin_bottom = 6
	add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	add_child(vb)

	scroll = ScrollContainer.new()
	scroll.visible = false
	scroll.custom_minimum_size = Vector2(360, 152)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	log_box = VBoxContainer.new()
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_box.add_theme_constant_override("separation", 3)
	scroll.add_child(log_box)

	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	vb.add_child(strip)
	toggle_btn = Button.new()
	toggle_btn.text = "📜 Crónica (0)"
	toggle_btn.custom_minimum_size = Vector2(138, 36)
	toggle_btn.add_theme_font_size_override("font_size", 12)
	UIAssets.style_dark_btn(toggle_btn)
	toggle_btn.pressed.connect(toggle_expanded)
	strip.add_child(toggle_btn)
	_preview = VBoxContainer.new()
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.add_theme_constant_override("separation", 0)
	strip.add_child(_preview)
	for i in 2:
		var line := Button.new()
		line.flat = true
		line.clip_text = true
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.custom_minimum_size.y = 24
		line.add_theme_font_size_override("font_size", 13)
		line.add_theme_color_override("font_color", UIAssets.COLOR_IVORY_TEXT if i == 0 else UIAssets.COLOR_MUTED_GOLD)
		for key in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			line.add_theme_stylebox_override(key, StyleBoxEmpty.new())
		line.pressed.connect(_open_recent.bind(i))
		_preview.add_child(line)
		_lines.append(line)

	GameState.event_log_changed.connect(refresh)
	GameState.game_started.connect(func(_t): refresh())
	GameState.state_loaded.connect(refresh)
	GameState.returned_to_select.connect(func():
		set_expanded(false)
		refresh()
	)

	_apply_layout()
	get_viewport().size_changed.connect(_apply_layout)
	refresh()


func _apply_layout() -> void:
	var win: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var vp: Vector2 = get_viewport_rect().size
	var pad := Vector2(12, 12)
	if win.x > 0 and win.y > 0 and safe.has_area():
		pad.x = maxf(pad.x, safe.position.x * vp.x / win.x + 6.0)
		pad.y = maxf(pad.y, (win.y - safe.end.y) * vp.y / win.y + 6.0)
	offset_left = pad.x
	offset_bottom = -pad.y
	offset_right = pad.x + (380.0 if expanded else minf(612.0, vp.x * 0.48))
	offset_top = -pad.y - (212.0 if expanded else 60.0)


func _open_recent(index: int) -> void:
	var entries: Array[Dictionary] = GameState.authenticity_sys.event_log
	if index >= entries.size():
		return
	var pid: int = int(entries[-1 - index].get("pid", -1))
	if pid > 0:
		AudioSystem.play_sfx("click")
		focus_province_requested.emit(pid)
	else:
		toggle_expanded()


func toggle_expanded() -> void:
	set_expanded(not expanded)
	AudioSystem.play_sfx("click")


func set_expanded(val: bool) -> void:
	expanded = val
	if scroll != null:
		scroll.visible = expanded
		_preview.visible = not expanded
	_apply_layout()
	refresh()


func refresh() -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		hide()
		return
	var entries: Array[Dictionary] = GameState.authenticity_sys.event_log if GameState.authenticity_sys != null else []
	if toggle_btn != null:
		toggle_btn.text = ("📜 Crónica (%d) ▾" if expanded else "📜 Crónica (%d)") % entries.size()
	if not expanded:
		for i in _lines.size():
			var line: Button = _lines[i]
			line.visible = i < entries.size()
			if line.visible:
				var entry: Dictionary = entries[-1 - i]
				line.text = "[%s] %s" % [entry.get("date", ""), str(entry.get("text", "")).replace("\n", " ")]
				line.tooltip_text = line.text
		return
	for ch: Node in log_box.get_children():
		log_box.remove_child(ch)
		ch.queue_free()

	if entries.is_empty():
		var empty_l := Label.new()
		empty_l.text = "Aún no hay sucesos registrados en la crónica."
		UIAssets.style_light_label(empty_l, 12, UIAssets.COLOR_MUTED_GOLD)
		log_box.add_child(empty_l)
		return

	# Mostrar los mas recientes arriba
	for i in range(entries.size() - 1, maxi(-1, entries.size() - 25), -1):
		var e: Dictionary = entries[i]
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "[%s] %s" % [str(e.get("date", "")), str(e.get("text", ""))]
		b.autowrap_mode = TextServer.AUTOWRAP_WORD
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Color(0.96, 0.91, 0.78))
		var pid := int(e.get("pid", -1))
		b.pressed.connect(func():
			if pid > 0:
				AudioSystem.play_sfx("click")
				focus_province_requested.emit(pid)
		)
		log_box.add_child(b)
