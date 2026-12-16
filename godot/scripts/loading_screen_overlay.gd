extends Control
## Portada con pinturas históricas y música de inicio.

signal dismissed

var painting_rect: TextureRect
var title_lbl: Label
var status_lbl: Label
var enter_btn: Button
var current_index: int = 1
var _auto_timer: float = 0.0


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.04, 0.03, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	painting_rect = TextureRect.new()
	painting_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	painting_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	painting_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	painting_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(painting_rect)

	# Placa inferior clasica de titulo y boton de entrada / progreso
	var bottom := PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -132
	bottom.offset_bottom = -18
	bottom.offset_left = 120
	bottom.offset_right = -120
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.045, 0.90)
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color(0.82, 0.66, 0.28, 0.95)
	sb.corner_radius_top_left = 6; sb.corner_radius_top_right = 6; sb.corner_radius_bottom_left = 6; sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 22; sb.content_margin_right = 22; sb.content_margin_top = 12; sb.content_margin_bottom = 12
	bottom.add_theme_stylebox_override("panel", sb)
	add_child(bottom)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_child(hb)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	hb.add_child(left)

	title_lbl = Label.new()
	title_lbl.text = "EUROPA UNIVERSALIS III · Edición Clásica Remastered"
	UIAssets.style_heading(title_lbl, 24, UIAssets.COLOR_GOLD_TEXT)
	left.add_child(title_lbl)

	status_lbl = Label.new()
	status_lbl.text = "14 de Octubre de 1399 · Mundo listo para comenzar"
	UIAssets.style_light_label(status_lbl, 15, UIAssets.COLOR_IVORY_TEXT)
	left.add_child(status_lbl)

	enter_btn = Button.new()
	enter_btn.text = "Elegir País"
	enter_btn.custom_minimum_size = Vector2(180, 52)
	enter_btn.add_theme_font_size_override("font_size", 18)
	UIAssets.style_gold_btn(enter_btn)
	enter_btn.pressed.connect(func():
		AudioSystem.play_sfx("click")
		hide_overlay()
	)
	hb.add_child(enter_btn)

	# En modo interactivo mostrar la portada inicial; en --smoke / --gallery iniciar oculta
	var args := OS.get_cmdline_user_args()
	if "--smoke" in args or "--gallery" in args:
		visible = false
	else:
		show_splash(1, "14 de Octubre de 1399 · Toca para elegir tu nación", false)


func _process(delta: float) -> void:
	if visible and _auto_timer > 0.0:
		_auto_timer -= delta
		if _auto_timer <= 0.0:
			hide_overlay()


func show_splash(idx: int = 1, msg: String = "", auto_close_sec: float = 0.0) -> void:
	current_index = clampi(idx, 1, 5)
	var tex := UIAssets.loading_tex(current_index)
	if tex != null:
		painting_rect.texture = tex
	if msg != "":
		status_lbl.text = msg
	enter_btn.visible = (auto_close_sec <= 0.0)
	_auto_timer = auto_close_sec
	visible = true


func hide_overlay() -> void:
	_auto_timer = 0.0
	visible = false
	dismissed.emit()
