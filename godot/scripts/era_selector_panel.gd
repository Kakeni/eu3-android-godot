extends PanelContainer
## Selector de escenario del lobby. Solo la lista y el detalle se desplazan.

signal country_focus_requested(tag: String)

const PANEL_WIDTH := 308.0
const GAP := 8.0

var _fold: Button
var _title: Label
var _body: VBoxContainer
var _date: Label
var _year: Label
var _month: Label
var _day: Label
var _list: ScrollContainer
var _buttons: Array[Button] = []
var _description_scroll: ScrollContainer
var _description: Label
var _countries_scroll: ScrollContainer
var _countries: HBoxContainer
var _collapsed: bool = false
var _safe_left: float = GAP
var _safe_bottom: float = 0.0


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = Color("191e19f5")
	frame.border_color = Color("b59450")
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(6)
	frame.set_content_margin_all(8.0)
	add_theme_stylebox_override("panel", frame)

	var root: VBoxContainer = VBoxContainer.new()
	add_child(root)
	var header: HBoxContainer = HBoxContainer.new()
	root.add_child(header)
	_title = _make_label(header, "Época Histórica", 20)
	UIAssets.style_heading(_title, 20)
	_fold = _button(header, "◀", _toggle, 42.0)
	_style_button(_fold, true)

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 5)
	root.add_child(_body)
	_date = _make_label(_body, "", 17)
	_make_date_rows()
	var heading: Label = _make_label(_body, "Marcadores históricos", 16)
	UIAssets.style_heading(heading, 16)

	_list = _vertical_scroll()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var entries: VBoxContainer = VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(entries)
	for bookmark: Dictionary in GameData.bookmarks:
		var date: Array = bookmark["date"]
		var caption: String = "%d · %s" % [int(date[0]), str(bookmark["name"])]
		var btn: Button = _button(entries, caption, _choose.bind(date))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 13)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_buttons.append(btn)

	_description_scroll = _vertical_scroll()
	_description = _make_label(_description_scroll, "", 14)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_countries_scroll = ScrollContainer.new()
	_countries_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_countries_scroll.custom_minimum_size.y = 52.0
	_body.add_child(_countries_scroll)
	_countries = HBoxContainer.new()
	_countries_scroll.add_child(_countries)

	get_viewport().size_changed.connect(_update_safe_area)
	_update_safe_area()
	GameState.scenario_date_changed.connect(_refresh)
	GameState.game_started.connect(func(_tag: String): hide())
	GameState.returned_to_select.connect(_show_lobby)
	_show_lobby()


func _make_label(parent: Control, caption: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIAssets.style_light_label(label, font_size, Color("f5efe0"))
	parent.add_child(label)
	return label


func _style_button(btn: Button, gold: bool) -> void:
	if gold:
		UIAssets.style_gold_btn(btn)
	else:
		UIAssets.style_dark_btn(btn)
	var ink: Color = Color("1a1208") if gold else Color("f5efe0")
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		btn.add_theme_color_override(key, ink)


func _button(parent: Control, caption: String, action: Callable, width: float = 0.0) -> Button:
	var btn: Button = Button.new()
	btn.text = caption
	btn.custom_minimum_size = Vector2(width, 36.0)
	btn.add_theme_font_size_override("font_size", 15)
	_style_button(btn, false)
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn


func _vertical_scroll() -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	return scroll


func _make_date_rows() -> void:
	var years: HBoxContainer = HBoxContainer.new()
	_body.add_child(years)
	_button(years, "-10", _shift.bind(-10, 0, 0), 52.0)
	_button(years, "-", _shift.bind(-1, 0, 0), 42.0)
	_year = _make_label(years, "", 17)
	_button(years, "+", _shift.bind(1, 0, 0), 42.0)
	_button(years, "+10", _shift.bind(10, 0, 0), 52.0)

	var row: HBoxContainer = HBoxContainer.new()
	_body.add_child(row)
	_button(row, "-", _shift.bind(0, -1, 0), 42.0)
	_month = _make_label(row, "", 16)
	_button(row, "+", _shift.bind(0, 1, 0), 42.0)
	row.add_child(VSeparator.new())
	_button(row, "-", _shift.bind(0, 0, -1), 42.0)
	_day = _make_label(row, "", 16)
	_button(row, "+", _shift.bind(0, 0, 1), 42.0)


func _shift(years: int, months: int, days: int) -> void:
	var y: int = GameState.scenario_year + years
	var m: int = GameState.scenario_month + months
	var d: int = GameState.scenario_day + days
	if days > 0 and d > int(GameClock.DAYS_IN_MONTH[m]):
		d = 1
		m += 1
	elif d < 1:
		m -= 1
	if m > 12:
		m = 1
		y += 1
	elif m < 1:
		m = 12
		y -= 1
	if d < 1:
		d = int(GameClock.DAYS_IN_MONTH[m])
	var date: Array[int] = GameData.clamp_date(y, m, d)
	if GameData.date_to_int(date[0], date[1], date[2]) != GameState.scenario_date_int():
		_choose(date)


func _choose(date: Array) -> void:
	GameState.set_scenario_date(int(date[0]), int(date[1]), int(date[2]))


func _show_lobby() -> void:
	visible = GameState.mode == GameState.Mode.COUNTRY_SELECT
	if visible:
		_refresh(GameState.scenario_year, GameState.scenario_month, GameState.scenario_day)


func _refresh(y: int, m: int, d: int) -> void:
	_year.text = str(y)
	_month.text = str(GameClock.MONTH_NAMES[m])
	_day.text = str(d)
	_date.text = "%d %s %d" % [d, _month.text, y]
	var active: Dictionary = {}
	for index in _buttons.size():
		var bookmark: Dictionary = GameData.bookmarks[index]
		var date: Array = bookmark["date"]
		var btn: Button = _buttons[index]
		var selected: bool = int(date[0]) == y and int(date[1]) == m and int(date[2]) == d
		_style_button(btn, selected)
		if selected:
			active = bookmark
			_list.ensure_control_visible.call_deferred(btn)

	_description.text = str(active.get("desc", ""))
	_description_scroll.visible = not _description.text.is_empty()
	_description_scroll.scroll_vertical = 0
	for child: Node in _countries.get_children():
		_countries.remove_child(child)
		child.queue_free()
	for tag: String in active.get("countries", []):
		if not GameState.countries.has(tag):
			continue
		var btn: Button = _button(_countries, GameData.country_name(tag), func(): country_focus_requested.emit(tag))
		btn.add_theme_font_size_override("font_size", 13)
		UIAssets.set_btn_icon(btn, UIAssets.load_flag_tex(tag), 22)
	_countries_scroll.visible = _countries.get_child_count() > 0
	_countries_scroll.scroll_horizontal = 0


func _toggle() -> void:
	_collapsed = not _collapsed
	_fold.text = "▶" if _collapsed else "◀"
	_title.visible = not _collapsed
	_body.visible = not _collapsed


func _update_safe_area() -> void:
	var window: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.has_area() and window.x > 0 and window.y > 0:
		var scale_px: Vector2 = get_viewport_rect().size / Vector2(window)
		_safe_left = maxf(GAP, safe.position.x * scale_px.x + GAP)
		_safe_bottom = maxf(0.0, (window.y - safe.end.y) * scale_px.y)


func fit_between(top_y: float, bottom_y: float) -> void:
	if GameState.mode != GameState.Mode.COUNTRY_SELECT:
		return
	var bottom: float = minf(bottom_y, get_viewport_rect().size.y - _safe_bottom)
	var room: float = floorf(bottom - top_y - 2.0 * GAP)
	position = Vector2(_safe_left, top_y + GAP)
	_description_scroll.custom_minimum_size.y = clampf(room - 335.0, 40.0, 92.0)
	_date.visible = room >= 350.0
	_description_scroll.visible = room >= 315.0 and not _description.text.is_empty()
	_countries_scroll.visible = room >= 265.0 and _countries.get_child_count() > 0
	_body.visible = not _collapsed and room >= 210.0
	var height: float = minf(room, 610.0) if _body.visible else 0.0
	size = Vector2(58.0 if _collapsed else PANEL_WIDTH, height)
