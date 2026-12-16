extends SceneTree
## Genera res://assets/ui_pc/eu3_theme.tres usando ResourceSaver nativo de Godot 4.7.2.

func _make_9patch(tex_path: String, ml: float, mt: float, mr: float, mb: float,
		cl: float, ct: float, cr: float, cb: float) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(tex_path)
	sb.texture_margin_left = ml
	sb.texture_margin_top = mt
	sb.texture_margin_right = mr
	sb.texture_margin_bottom = mb
	sb.content_margin_left = cl
	sb.content_margin_top = ct
	sb.content_margin_right = cr
	sb.content_margin_bottom = cb
	return sb


func _init() -> void:
	var th := Theme.new()

	# Fuentes clasicas: cuerpo legible de alto contraste y serif historica para encabezados
	var body_font := SystemFont.new()
	body_font.font_names = PackedStringArray(["Segoe UI", "Roboto", "Noto Sans", "DejaVu Sans", "sans-serif"])
	body_font.font_weight = 500
	th.default_font = body_font
	th.default_font_size = 16

	# --- PanelContainer por defecto: marmol verde oscuro con filigrana dorada (EU3 PC) ---
	var sb_marble := _make_9patch("res://assets/ui_pc/panel_marble_frame.png", 26, 26, 26, 26, 16, 12, 16, 12)
	th.set_stylebox("panel", "PanelContainer", sb_marble)
	th.set_stylebox("panel", "Panel", sb_marble)

	# Variacion ParchmentPanel: pergamino historico con marco dorado (Pais/Gobierno, Paz, Menu)
	th.set_type_variation("ParchmentPanel", "PanelContainer")
	var sb_parch := _make_9patch("res://assets/ui_pc/panel_parchment_frame.png", 26, 26, 26, 26, 18, 14, 18, 14)
	th.set_stylebox("panel", "ParchmentPanel", sb_parch)

	# Variacion EventPanel: pergamino clasico de eventos con cinta roja carmesi y astas doradas
	th.set_type_variation("EventPanel", "PanelContainer")
	var sb_event := _make_9patch("res://assets/ui_pc/event_scroll_bg.png", 72, 118, 72, 110, 56, 32, 56, 98)
	th.set_stylebox("panel", "EventPanel", sb_event)

	# Variacion TopBarPanel: barra superior clasica de marmol oscuro y riel dorado
	th.set_type_variation("TopBarPanel", "PanelContainer")
	var sb_top := _make_9patch("res://assets/ui_pc/topbar_bg.png", 16, 8, 16, 10, 12, 6, 12, 8)
	th.set_stylebox("panel", "TopBarPanel", sb_top)

	# --- Button por defecto (estilo dorado con remaches de EU3 PC) ---
	var btn_gold_n := _make_9patch("res://assets/ui_pc/btn_gold_normal.png", 18, 12, 18, 12, 10, 6, 10, 6)
	var btn_gold_h := _make_9patch("res://assets/ui_pc/btn_gold_hover.png", 18, 12, 18, 12, 10, 6, 10, 6)
	var btn_gold_p := _make_9patch("res://assets/ui_pc/btn_gold_pressed.png", 18, 12, 18, 12, 10, 7, 10, 5)
	var btn_gold_d := _make_9patch("res://assets/ui_pc/btn_gold_disabled.png", 18, 12, 18, 12, 10, 6, 10, 6)
	var empty_focus := StyleBoxEmpty.new()

	for bt in ["Button", "GoldButton"]:
		if bt == "GoldButton":
			th.set_type_variation("GoldButton", "Button")
		th.set_stylebox("normal", bt, btn_gold_n)
		th.set_stylebox("hover", bt, btn_gold_h)
		th.set_stylebox("pressed", bt, btn_gold_p)
		th.set_stylebox("disabled", bt, btn_gold_d)
		th.set_stylebox("focus", bt, empty_focus)
		th.set_color("font_color", bt, Color(0.14, 0.08, 0.02))
		th.set_color("font_hover_color", bt, Color(0.08, 0.04, 0.01))
		th.set_color("font_pressed_color", bt, Color(0.05, 0.02, 0.0))
		th.set_color("font_disabled_color", bt, Color(0.32, 0.25, 0.18, 0.78))
		th.set_color("font_focus_color", bt, Color(0.14, 0.08, 0.02))

	# Variacion DarkButton: marmol verde oscuro con borde dorado y texto marfil/dorado
	th.set_type_variation("DarkButton", "Button")
	var btn_dk_n := _make_9patch("res://assets/ui_pc/btn_dark_normal.png", 18, 18, 18, 18, 10, 6, 10, 6)
	var btn_dk_h := _make_9patch("res://assets/ui_pc/btn_dark_hover.png", 18, 18, 18, 18, 10, 6, 10, 6)
	var btn_dk_p := _make_9patch("res://assets/ui_pc/btn_dark_pressed.png", 18, 18, 18, 18, 10, 7, 10, 5)
	var btn_dk_d := _make_9patch("res://assets/ui_pc/btn_dark_disabled.png", 18, 18, 18, 18, 10, 6, 10, 6)
	th.set_stylebox("normal", "DarkButton", btn_dk_n)
	th.set_stylebox("hover", "DarkButton", btn_dk_h)
	th.set_stylebox("pressed", "DarkButton", btn_dk_p)
	th.set_stylebox("disabled", "DarkButton", btn_dk_d)
	th.set_stylebox("focus", "DarkButton", empty_focus)
	th.set_color("font_color", "DarkButton", Color(0.96, 0.91, 0.76))
	th.set_color("font_hover_color", "DarkButton", Color(1.0, 0.95, 0.78))
	th.set_color("font_pressed_color", "DarkButton", Color(1.0, 0.88, 0.45))
	th.set_color("font_disabled_color", "DarkButton", Color(0.60, 0.56, 0.48, 0.72))
	th.set_color("font_focus_color", "DarkButton", Color(0.96, 0.91, 0.76))

	# Variacion IconButton: limpio sin recuadro (para boton cerrar sello de cera / escudo)
	th.set_type_variation("IconButton", "Button")
	var eb := StyleBoxEmpty.new()
	th.set_stylebox("normal", "IconButton", eb)
	th.set_stylebox("hover", "IconButton", eb)
	th.set_stylebox("pressed", "IconButton", eb)
	th.set_stylebox("disabled", "IconButton", eb)
	th.set_stylebox("focus", "IconButton", eb)

	# --- Label por defecto ---
	th.set_color("font_color", "Label", Color(0.95, 0.91, 0.82))

	# --- LineEdit en estilo pergamino/tinta ---
	var le_bg := StyleBoxFlat.new()
	le_bg.bg_color = Color(0.94, 0.89, 0.76, 0.96)
	le_bg.border_width_left = 2
	le_bg.border_width_top = 2
	le_bg.border_width_right = 2
	le_bg.border_width_bottom = 2
	le_bg.border_color = Color(0.48, 0.36, 0.18, 0.95)
	le_bg.corner_radius_top_left = 4
	le_bg.corner_radius_top_right = 4
	le_bg.corner_radius_bottom_left = 4
	le_bg.corner_radius_bottom_right = 4
	le_bg.content_margin_left = 10
	le_bg.content_margin_right = 10
	le_bg.content_margin_top = 6
	le_bg.content_margin_bottom = 6
	th.set_stylebox("normal", "LineEdit", le_bg)
	th.set_stylebox("focus", "LineEdit", le_bg)
	th.set_color("font_color", "LineEdit", Color(0.14, 0.08, 0.03))
	th.set_color("font_placeholder_color", "LineEdit", Color(0.45, 0.36, 0.24))
	th.set_color("caret_color", "LineEdit", Color(0.22, 0.12, 0.04))

	# --- ProgressBar en estilo bronce/oro ---
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.12, 0.10, 0.07, 0.92)
	pb_bg.border_width_left = 1
	pb_bg.border_width_top = 1
	pb_bg.border_width_right = 1
	pb_bg.border_width_bottom = 1
	pb_bg.border_color = Color(0.68, 0.54, 0.24, 0.92)
	pb_bg.corner_radius_top_left = 3
	pb_bg.corner_radius_top_right = 3
	pb_bg.corner_radius_bottom_left = 3
	pb_bg.corner_radius_bottom_right = 3
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.76, 0.56, 0.16, 0.96)
	pb_fill.corner_radius_top_left = 2
	pb_fill.corner_radius_top_right = 2
	pb_fill.corner_radius_bottom_left = 2
	pb_fill.corner_radius_bottom_right = 2
	th.set_stylebox("background", "ProgressBar", pb_bg)
	th.set_stylebox("fill", "ProgressBar", pb_fill)
	th.set_color("font_color", "ProgressBar", Color(0.98, 0.94, 0.84))

	# --- VScrollBar en tono madera/oro ---
	var sc_bg := StyleBoxFlat.new()
	sc_bg.bg_color = Color(0.14, 0.11, 0.08, 0.55)
	sc_bg.content_margin_left = 4
	sc_bg.content_margin_right = 4
	var sc_grab := StyleBoxFlat.new()
	sc_grab.bg_color = Color(0.68, 0.54, 0.24, 0.88)
	sc_grab.corner_radius_top_left = 4
	sc_grab.corner_radius_top_right = 4
	sc_grab.corner_radius_bottom_left = 4
	sc_grab.corner_radius_bottom_right = 4
	th.set_stylebox("scroll", "VScrollBar", sc_bg)
	th.set_stylebox("grabber", "VScrollBar", sc_grab)
	th.set_stylebox("grabber_highlight", "VScrollBar", sc_grab)
	th.set_stylebox("grabber_pressed", "VScrollBar", sc_grab)

	var err := ResourceSaver.save(th, "res://assets/ui_pc/eu3_theme.tres")
	print("Saved eu3_theme.tres err=", err)
	quit(0 if err == OK else 1)
