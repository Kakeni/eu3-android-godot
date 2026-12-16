extends Control

const Campaign = preload("res://systems/campaign.gd")
const Atlas = preload("res://data/atlas.gd")
const Slot = preload("res://systems/save_slot.gd")
const Chart = preload("res://map/chart.gd")
const CREAM := Color("#f4ead1")
const MUTED := Color("#adc3b9")
const GOLD := Color("#dec390")
var game := Campaign.new()
var chart := Chart.new()
var top := HBoxContainer.new()
var content := VBoxContainer.new()
var scroll := ScrollContainer.new()
var date_label := Label.new()
var clock := Button.new()
var speed := Button.new()
var country_name := Label.new()
var mode_button := Button.new()
var treasury := Label.new()
var status := Label.new()
var view := "choose"
var chosen := "AL"
var selection := "lumbre"
var previous_view := "province"
var safe := MarginContainer.new()

func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("#142b30")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(safe)
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(apply_safe_area)
	apply_safe_area()
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",2)
	safe.add_child(stack)
	stack.add_child(top)
	top.add_theme_constant_override("separation", 6)
	configure_label(country_name,19,GOLD)
	country_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(country_name)
	configure_label(date_label,18,CREAM)
	top.add_child(date_label)
	configure_button(clock,"Pausa",toggle_clock)
	top.add_child(clock)
	configure_button(speed,"1×",cycle_speed)
	top.add_child(speed)
	add_button(top,"Partida",open_menu)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(body)
	body.add_child(chart)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.picked.connect(on_pick)
	var side := VBoxContainer.new()
	body.add_child(side)
	side.custom_minimum_size.x = 267
	side.add_theme_constant_override("separation",8)
	side.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(content)
	content.add_theme_constant_override("separation",7)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	configure_label(status,15,GOLD)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(status)
	var foot := HBoxContainer.new()
	stack.add_child(foot)
	configure_button(mode_button,"Mapa político",change_mode)
	foot.add_child(mode_button)
	add_button(foot,"−",func(): chart.transform_gesture(chart.size/2,chart.size/2,1/1.25))
	add_button(foot,"+",func(): chart.transform_gesture(chart.size/2,chart.size/2,1.25))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	configure_label(treasury,16,GOLD)
	foot.add_child(treasury)
	chart.selected = selection
	refresh()

func apply_safe_area() -> void:
	var insets := Vector4(0,0,0,0)
	if DisplayServer.get_name() == "Android":
		var rect := DisplayServer.get_display_safe_area()
		var screen := DisplayServer.screen_get_size()
		if rect.has_area() and screen.x > 0 and screen.y > 0:
			var factor := size / Vector2(screen)
			insets = Vector4(rect.position.x*factor.x,rect.position.y*factor.y,(screen.x-rect.end.x)*factor.x,(screen.y-rect.end.y)*factor.y)
	var edges := ["left","top","right","bottom"]
	for i in edges.size():
		safe.add_theme_constant_override("margin_" + edges[i], 8 + maxi(0,ceili(insets[i])))

func configure_label(label: Label, pixels: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",color)

func line(text: String, pixels := 16, color := CREAM) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	configure_label(label,pixels,color)
	content.add_child(label)
	return label

func configure_button(button: Button, title: String, action: Callable) -> void:
	button.text = title
	button.custom_minimum_size = Vector2(48,46)
	button.add_theme_font_size_override("font_size",16)
	button.add_theme_color_override("font_color",CREAM)
	for state: String in ["normal","hover","pressed","disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color({"normal":"294448","hover":"385b5d","pressed":"486468","disabled":"21373a"}[state])
		style.set_corner_radius_all(3)
		style.content_margin_left = 11
		style.content_margin_right = 11
		button.add_theme_stylebox_override(state,style)
	button.pressed.connect(action)

func add_button(parent: Container, title: String, action: Callable) -> Button:
	var button := Button.new()
	configure_button(button,title,action)
	parent.add_child(button)
	return button

func _process(delta: float) -> void:
	var old_month := game.month_number() if not game.paused else 0
	if game.advance(delta):
		if old_month != game.month_number():
			refresh()
		else:
			update_bar()

func update_bar() -> void:
	var started := not game.player.is_empty()
	country_name.text = "  " + (str(Atlas.COUNTRIES[game.player].name) if started else "Tres Costas")
	date_label.text = game.date_text() + "   "
	clock.text = "Reanudar" if game.paused else "Pausar"
	clock.disabled = not started or view == "menu" or game.date >= game.last_date
	speed.text = "%d×" % game.speed
	speed.disabled = not started or view == "menu"
	treasury.text = ("Tesoro   %.1f ducados  " % game.accounts[game.player].gold) if started else "Escenario de prueba  "

func refresh() -> void:
	update_bar()
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	match view:
		"choose":
			line("NUEVA CAMPAÑA",14,GOLD)
			line("Las Tres Costas",27)
			line("Elige tu país",17,MUTED)
			for tag: String in Atlas.COUNTRIES:
				add_button(content,("◆   " if tag == chosen else "") + str(Atlas.COUNTRIES[tag].name),choose.bind(tag))
			add_button(content,"Comenzar campaña",begin)
			if FileAccess.file_exists(Slot.SLOT) or FileAccess.file_exists(Slot.SLOT + ".bak"):
				add_button(content,"Cargar partida",load_game)
		"province":
			show_province()
			add_button(content,"País y presupuesto",switch_view.bind("budget"))
		"budget":
			show_budget()
		"menu":
			line("PARTIDA",14,GOLD)
			line("Archivo de campaña",24)
			if not game.player.is_empty():
				add_button(content,"Guardar partida",save_game)
			add_button(content,"Cargar partida",load_game)
			add_button(content,"Volver",close_menu)

func choose(tag: String) -> void:
	chosen = tag
	selection = Atlas.COUNTRIES[tag].seat
	chart.selected = selection
	chart.queue_redraw()
	refresh()

func begin() -> void:
	game.player = chosen
	switch_view("province")
	status.text = "Pulsa Reanudar para avanzar."

func on_pick(id: String) -> void:
	if view == "menu":
		chart.selected = selection
		return
	if game.player.is_empty():
		if Atlas.LAND.has(id):
			choose(Atlas.LAND[id][1])
		else:
			chart.selected = selection
		return
	selection = id
	switch_view("province")

func switch_view(next: String) -> void:
	view = next
	scroll.scroll_vertical = 0
	status.text = ""
	refresh()

func show_province() -> void:
	if Atlas.SEAS.has(selection):
		line("PROVINCIA MARÍTIMA",14,GOLD)
		line(Atlas.SEAS[selection],25)
		line("Aguas abiertas",17,MUTED)
		return
	var p: Array = Atlas.LAND[selection]
	line("PROVINCIA TERRESTRE",14,GOLD)
	line(p[0],26)
	line("%s  ·  %s" % [Atlas.COUNTRIES[p[1]].name,p[3]],17,MUTED)
	line("Base fiscal     %d ducados" % p[2])
	if game.workshops.has(selection):
		var remaining := int(game.workshops[selection]) - game.month_number()
		line("Taller en actividad  ·  +2 base fiscal" if remaining <= 0 else "Taller en obras  ·  %d meses" % remaining)
	elif p[1] == game.player:
		var cost := game.workshop_price()
		var button := add_button(content,"Construir taller  ·  %d ¤" % cost,construct)
		button.disabled = game.accounts[game.player].gold < cost
		line("Construcción de 12 meses",14,MUTED)

func construct() -> void:
	if game.build_workshop(selection):
		refresh()
		status.text = "Obra iniciada en " + str(Atlas.LAND[selection][0]) + "."

func show_budget() -> void:
	var a: Dictionary = game.accounts[game.player]
	var nation: Dictionary = Atlas.COUNTRIES[game.player]
	line(nation.name,24)
	line("%s  ·  %s" % [nation.government,nation.ruler],15,MUTED)
	line("Ingreso mensual     %.2f ¤" % (game.annual_base(game.player)/12.0))
	line("Inflación     %.2f %%" % a.inflation)
	add_button(content,"A tesorería    %d %%" % int(a.mint),adjust_mint)
	var branch := int(a.focus)
	add_button(content,"Investigar    " + Campaign.BRANCHES[branch],adjust_focus)
	line("Nivel %d   ·   %.1f / %d ducados" % [a.levels[branch],a.progress[branch],20*a.levels[branch]],15,MUTED)
	add_button(content,"Volver a provincia",switch_view.bind("province"))

func adjust_mint() -> void:
	var a: Dictionary = game.accounts[game.player]
	a.mint = (int(a.mint) + 25) % 125
	refresh()

func adjust_focus() -> void:
	var a: Dictionary = game.accounts[game.player]
	a.focus = (int(a.focus) + 1) % Campaign.BRANCHES.size()
	refresh()

func change_mode() -> void:
	chart.relief = not chart.relief
	mode_button.text = "Mapa físico" if chart.relief else "Mapa político"
	chart.queue_redraw()

func toggle_clock() -> void:
	game.paused = not game.paused
	status.text = ""
	update_bar()

func cycle_speed() -> void:
	game.speed = game.speed % 5 + 1
	update_bar()

func open_menu() -> void:
	if view == "menu":
		close_menu()
		return
	previous_view = view
	game.paused = true
	switch_view("menu")

func close_menu() -> void:
	switch_view(previous_view)

func save_game() -> void:
	var result := Slot.write(game)
	status.text = "Partida guardada." if result == OK else "Error al guardar. " + error_string(result)

func load_game() -> void:
	if not Slot.read(game):
		status.text = "No se encontró una partida válida."
		return
	selection = Atlas.COUNTRIES[game.player].seat
	chart.selected = selection
	chart.queue_redraw()
	switch_view("province")
	status.text = "Partida cargada en pausa."

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if is_node_ready():
			game.paused = true
			chart.cancel_gesture()
			update_bar()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		open_menu()
