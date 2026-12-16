class_name UIAssets
extends RefCounted
## Cargador cacheado de graficos originales de EU3 PC (res://assets/ui_pc/) y fabrica de widgets.

const THEME_PATH := "res://assets/ui_pc/eu3_theme.tres"
const BASE_DIR := "res://assets/ui_pc/"

const COLOR_GOLD_TEXT := Color(0.98, 0.89, 0.58)
const COLOR_IVORY_TEXT := Color(0.95, 0.92, 0.84)
const COLOR_MUTED_GOLD := Color(0.84, 0.78, 0.64)
const COLOR_INK_DARK := Color(0.16, 0.10, 0.05)
const COLOR_INK_MUTED := Color(0.34, 0.24, 0.14)
const COLOR_INK_GREEN := Color(0.10, 0.44, 0.16)
const COLOR_INK_RED := Color(0.62, 0.12, 0.10)

static var _tex_cache: Dictionary = {}
static var _theme_cache: Theme = null
static var _serif_font: Font = null
static var _shield_shader: Shader = null


static func get_theme() -> Theme:
	if _theme_cache == null and ResourceLoader.exists(THEME_PATH):
		_theme_cache = load(THEME_PATH) as Theme
	return _theme_cache


static func get_serif_font() -> Font:
	if _serif_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([
			"Garamond", "Palatino Linotype", "Georgia", "Times New Roman", "Noto Serif", "Droid Serif", "serif"
		])
		sf.font_weight = 700
		_serif_font = sf
	return _serif_font


static func load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[path] = tex
	return tex


static func ui_tex(rel_path: String) -> Texture2D:
	return load_tex(BASE_DIR + rel_path)


static func auth_tex(rel_path: String) -> Texture2D:
	return load_tex(BASE_DIR + "authenticity/" + rel_path)


static func loading_tex(idx: int) -> Texture2D:
	var n := clampi(idx, 1, 5)
	return load_tex("res://assets/loading/load_%d.png" % n)


static func icon(name: String) -> Texture2D:
	return load_tex(BASE_DIR + "icons/" + name + ".png")


static func religion_icon(rel_id: String) -> Texture2D:
	var t := load_tex(BASE_DIR + "religions/" + rel_id.to_lower() + ".png")
	return t if t != null else icon("missionary")


static func good_icon(good_id: String) -> Texture2D:
	var t := load_tex(BASE_DIR + "goods/" + good_id.to_lower() + ".png")
	return t if t != null else load_tex(BASE_DIR + "goods/unknown.png")


static func building_icon(bid: String) -> Texture2D:
	var t := load_tex(BASE_DIR + "buildings/" + bid.to_lower() + ".png")
	return t if t != null else icon("hammer")


static func idea_icon(iid: String) -> Texture2D:
	var t := load_tex(BASE_DIR + "ideas/" + iid.to_lower() + ".png")
	return t if t != null else icon("star")


static func advisor_icon(aid: String) -> Texture2D:
	var t := load_tex(BASE_DIR + "advisors/" + aid.to_lower() + ".png")
	return t if t != null else icon("prestige")


static func terrain_banner(tid: String) -> Texture2D:
	var t := load_tex(BASE_DIR + "terrains/" + tid.to_lower() + ".png")
	return t if t != null else load_tex(BASE_DIR + "terrains/plains.png")


static func make_icon_rect(tex: Texture2D, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func make_close_button(cb: Callable, sz: float = 46.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(sz, sz)
	b.flat = true
	b.theme_type_variation = &"IconButton"
	var ctex := ui_tex("btn_close.png")
	if ctex != null:
		b.icon = ctex
		b.expand_icon = true
		b.text = ""
	else:
		b.text = "✕"
	b.pressed.connect(cb)
	return b


static func style_heading(lbl: Label, size: int = 22, col: Color = COLOR_GOLD_TEXT) -> void:
	lbl.add_theme_font_override("font", get_serif_font())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.01, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)


static func style_ink_label(lbl: Label, size: int = 16, col: Color = COLOR_INK_DARK, serif: bool = false) -> void:
	if serif:
		lbl.add_theme_font_override("font", get_serif_font())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", col)


static func style_light_label(lbl: Label, size: int = 16, col: Color = COLOR_IVORY_TEXT) -> void:
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)


static func _button_colors(btn: Button, ink: Color, disabled: Color) -> void:
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		btn.add_theme_color_override(key, ink)
	btn.add_theme_color_override(&"font_disabled_color", disabled)
	btn.add_theme_color_override(&"icon_normal_color", Color.WHITE)


static func style_dark_btn(btn: Button) -> void:
	btn.theme_type_variation = &"DarkButton"
	_button_colors(btn, Color(0.96, 0.93, 0.86, 1.0), Color(0.66, 0.62, 0.54, 0.78))


static func style_gold_btn(btn: Button) -> void:
	btn.theme_type_variation = &"GoldButton"
	_button_colors(btn, Color(0.102, 0.071, 0.031, 1.0), Color(0.24, 0.17, 0.09, 0.92))


static func set_btn_icon(btn: Button, tex: Texture2D, max_px: int = 24) -> void:
	btn.icon = tex
	btn.expand_icon = false
	btn.add_theme_constant_override("icon_max_width", max_px)


static func create_shield(sz: Vector2, is_large: bool = false) -> Dictionary:
	if _shield_shader == null and ResourceLoader.exists("res://shaders/shield_mask.gdshader"):
		_shield_shader = load("res://shaders/shield_mask.gdshader") as Shader

	var root := Control.new()
	root.custom_minimum_size = sz
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var flag_rect := TextureRect.new()
	flag_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag_rect.stretch_mode = TextureRect.STRETCH_SCALE
	flag_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_large:
		flag_rect.anchor_left = 0.22
		flag_rect.anchor_top = 0.28
		flag_rect.anchor_right = 0.78
		flag_rect.anchor_bottom = 0.90
	else:
		flag_rect.anchor_left = 0.08
		flag_rect.anchor_top = 0.11
		flag_rect.anchor_right = 0.84
		flag_rect.anchor_bottom = 0.88

	var mask_tex := ui_tex("shield_large_mask.png" if is_large else "shield_small_mask.png")
	if _shield_shader != null and mask_tex != null:
		var sm := ShaderMaterial.new()
		sm.shader = _shield_shader
		sm.set_shader_parameter("mask_tex", mask_tex)
		flag_rect.material = sm
	root.add_child(flag_rect)

	var frame_rect := TextureRect.new()
	frame_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_rect.texture = ui_tex("shield_large_frame.png" if is_large else "shield_small_frame.png")
	root.add_child(frame_rect)

	return {"root": root, "flag_rect": flag_rect, "frame_rect": frame_rect}


static func load_flag_tex(tag: String) -> Texture2D:
	if GameData.countries.has(tag):
		var fp = GameData.countries[tag].get("flag")
		if fp != null and ResourceLoader.exists(str(fp)):
			return load_tex(str(fp))
	return null
