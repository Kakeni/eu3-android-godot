extends PanelContainer
## Opciones compartidas por todos los escenarios del selector.

const LABELS = {
	"mode": ["Normal", "Ironman"],
	"lucky_nations": ["Histórico", "Aleatorio", "Ninguno"],
	"difficulty": ["Muy Fácil", "Fácil", "Normal", "Difícil", "Muy Difícil"],
}
const TITLES = {"mode": "Modo de partida", "lucky_nations": "Naciones Afortunadas", "difficulty": "Dificultad"}
const DIFFICULTY_TEXT = {
	"very_easy": "Mejora tu moral, baja el riesgo de revuelta y la estabilidad cuesta menos. La IA pierde moral y disciplina.",
	"easy": "Mejora tu moral y baja el riesgo de revuelta. La IA pierde moral.",
	"normal": "La dificultad no modifica las estadísticas de ningún país.",
	"hard": "La IA gana moral, disciplina, impuestos y reservas. Sus refuerzos cuestan menos.",
	"very_hard": "La IA gana más moral, disciplina, impuestos y reservas, y sufre menos revueltas.",
}
const LUCK_TEXT = {
	"historical": "Hasta ocho potencias históricas de la IA reciben bonificaciones.",
	"random": "Hasta ocho países de la IA reciben bonificaciones por sorteo. Los de mayor base fiscal tienen más probabilidades.",
	"none": "Ningún país recibe bonificaciones de nación afortunada.",
}
var _grids: Dictionary = {}
var _summary: Label
var _safe_right: float = 0.0
var _safe_bottom: float = 0.0


func _ready() -> void:
	hide()
	add_to_group("ui_block")
	theme_type_variation = &"ParchmentPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var header: HBoxContainer = HBoxContainer.new()
	root.add_child(header)
	var title: Label = Label.new()
	title.text = "Opciones de partida"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_ink_label(title, 23, Color("1a1208"), true)
	header.add_child(title)
	header.add_child(UIAssets.make_close_button(hide, 46))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var body: VBoxContainer = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	for key: String in LABELS:
		var heading: Label = Label.new()
		heading.text = TITLES[key]
		UIAssets.style_ink_label(heading, 17, Color("1a1208"), true)
		body.add_child(heading)
		var grid: GridContainer = GridContainer.new()
		_grids[key] = grid
		grid.columns = LABELS[key].size()
		grid.add_theme_constant_override("h_separation", 6)
		body.add_child(grid)
		for i in LABELS[key].size():
			var button: Button = Button.new()
			button.custom_minimum_size.y = 48
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.text = LABELS[key][i]
			button.add_theme_font_size_override("font_size", 15)
			button.pressed.connect(GameState.set_game_option.bind(key, GameState.OPTION_VALUES[key][i]))
			grid.add_child(button)
	body.add_child(HSeparator.new())
	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIAssets.style_ink_label(_summary, 15, Color("1a1208"))
	body.add_child(_summary)
	GameState.game_options_changed.connect(_refresh)
	GameState.game_started.connect(func(_tag: String): hide())
	GameState.returned_to_select.connect(hide)
	get_viewport().size_changed.connect(_safe_area)
	_safe_area()
	_refresh()


func _safe_area() -> void:
	var window: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.has_area() and window.x > 0 and window.y > 0:
		var ratio: Vector2 = get_viewport_rect().size / Vector2(window)
		_safe_right = maxf(0.0, (window.x - safe.end.x) * ratio.x)
		_safe_bottom = maxf(0.0, (window.y - safe.end.y) * ratio.y)


func show_panel() -> void:
	if GameState.mode == GameState.Mode.COUNTRY_SELECT:
		_refresh()
		show()


func fit_bounds(era_right_x: float, top_y: float, bottom_y: float, viewport_w: float) -> void:
	var left: float = era_right_x + 12.0
	var right: float = minf(viewport_w, get_viewport_rect().size.x - _safe_right) - 12.0
	var top: float = top_y + 10.0
	var bottom: float = minf(bottom_y, get_viewport_rect().size.y - _safe_bottom) - 10.0
	var width: float = minf(650.0, right - left)
	var height: float = minf(472.0, bottom - top)
	var columns: int = 5 if width >= 590.0 else (3 if width >= 400.0 else 2)
	for key: String in _grids:
		var grid: GridContainer = _grids[key]
		var desired: int = mini(columns, LABELS[key].size())
		if grid.columns != desired:
			grid.columns = desired
	size = Vector2(width, height)
	position = Vector2(left + (right - left - size.x) * 0.58, top + (bottom - top - size.y) * 0.5).floor()


func _refresh() -> void:
	for key: String in _grids:
		var grid: GridContainer = _grids[key]
		for i in grid.get_child_count():
			var button: Button = grid.get_child(i) as Button
			var selected: bool = GameState.game_options[key] == GameState.OPTION_VALUES[key][i]
			if selected:
				UIAssets.style_gold_btn(button)
			else:
				UIAssets.style_dark_btn(button)
			var ink: Color = Color("1a1208") if selected else Color("f5efe0")
			for color_key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
				button.add_theme_color_override(color_key, ink)
	var mode_text: String = "Ironman guarda automáticamente en una única ranura." if GameState.is_ironman() else "Puedes guardar y cargar partidas manualmente."
	_summary.text = "%s %s\n%s Siempre conservas Tesoro: ∞." % [
		mode_text, LUCK_TEXT[GameState.game_options["lucky_nations"]], DIFFICULTY_TEXT[GameState.game_options["difficulty"]]]
