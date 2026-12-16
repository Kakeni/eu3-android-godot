extends PanelContainer
## Seguimiento de desastres nacionales y requisitos de recuperación.

var _list: VBoxContainer
var _scroll: ScrollContainer


func _ready() -> void:
	hide()
	add_to_group("ui_block")
	theme_type_variation = &"ParchmentPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -320
	offset_right = 320
	offset_top = -260
	offset_bottom = 260
	var root: VBoxContainer = VBoxContainer.new()
	add_child(root)
	var header: HBoxContainer = HBoxContainer.new()
	root.add_child(header)
	var title: Label = Label.new()
	title.text = "Desastres nacionales"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_ink_label(title, 23, Color("1a1208"), true)
	header.add_child(title)
	header.add_child(UIAssets.make_close_button(hide))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 7)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	GameState.disasters_changed.connect(_refresh)
	GameState.internal_changed.connect(_refresh)
	GameState.returned_to_select.connect(hide)
	GameState.game_started.connect(func(_tag: String): hide())
	GameClock.month_passed.connect(func(_year: int, _month: int): _refresh())


func show_panel() -> void:
	if GameState.mode == GameState.Mode.PLAYING:
		show()
		_scroll.scroll_vertical = 0
		_refresh()


func _line(caption: String, font_size: int = 16, ink: Color = UIAssets.COLOR_INK_DARK) -> void:
	var label: Label = Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIAssets.style_ink_label(label, font_size, ink, font_size >= 18)
	_list.add_child(label)


func _bar(value: float, active: bool) -> void:
	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size.y = 12
	bar.show_percentage = false
	bar.value = value
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = Color("493925")
	bar.add_theme_stylebox_override("background", track)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = Color("b4281d") if active else Color("e09a24")
	bar.add_theme_stylebox_override("fill", fill)
	_list.add_child(bar)


func _condition_text(node: Dictionary) -> String:
	match node["op"]:
		"OR":
			var alternatives: Array[String] = []
			for part: Dictionary in node["children"]:
				alternatives.append(_condition_text(part))
			return " o ".join(alternatives)
		"NOT":
			var excluded: Dictionary = node["children"][0]
			if excluded["op"] == "num_of_revolts":
				return "Sin revueltas en provincias propias"
			if excluded["op"] == "war_exhaustion":
				return "Fatiga bélica de 2 o menos"
		"stability":
			return "Estabilidad de %+d o más" % int(node["val"])
		"legitimacy":
			return "Legitimidad de al menos %d" % int(node["val"])
		"religious_unity":
			return "Unidad religiosa del %d %% o más" % roundi(float(node["val"]) * 100.0)
	return "Requisito adicional"


func _refresh() -> void:
	if not visible or GameState.mode != GameState.Mode.PLAYING:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var tag: String = GameState.player_tag
	var status: Dictionary = GameState.event_sys.get_disaster_status(GameState, tag)
	var active: Dictionary = GameData.eu4_disasters_by_key.get(status["active"], {})
	if not active.is_empty():
		_line("%s  ·  100 %%" % active["name"], 21, UIAssets.COLOR_INK_RED)
		_bar(100.0, true)
		var mods: Dictionary = active["active_modifiers"]
		_line("Riesgo de revuelta %+.0f  ·  Coste de estabilidad %+.0f %%  ·  Impuestos %+.0f %%" % [
			float(mods["global_revolt_risk"]), float(mods["stability_cost_modifier"]) * 100.0,
			float(mods["global_tax_modifier"]) * 100.0], 15, UIAssets.COLOR_INK_RED)
		_line("Condiciones para poner fin al desastre", 18)
		for node: Dictionary in active["can_end"]:
			var met: bool = GameState.event_sys.evaluate_trigger(GameState, tag, -1, [node])
			_line("%s  %s" % ["✓" if met else "✗", _condition_text(node)], 16,
				UIAssets.COLOR_INK_GREEN if met else UIAssets.COLOR_INK_RED)
		_list.add_child(HSeparator.new())
	_line("En vigilancia", 20)
	if not active.is_empty():
		_line("Los demás desastres quedan en pausa hasta que se resuelva la crisis.", 15)
	if status["watch"].is_empty():
		_line("No hay otros desastres en vigilancia.")
	for entry: Dictionary in status["watch"]:
		_line("%s  ·  %.0f %%  ·  %+.0f/mes" % [entry["name"], entry["progress"], entry["delta"]], 18)
		_bar(float(entry["progress"]), false)
		for rule: Dictionary in entry["rules"]:
			_line("    %+.0f/mes  ·  %s" % [rule["monthly_delta"], rule["label"]], 15)
