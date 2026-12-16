extends SceneTree

const Campaign = preload("res://systems/campaign.gd")
const Atlas = preload("res://data/atlas.gd")
const Slot = preload("res://systems/save_slot.gd")
const Scene = preload("res://scenes/campaign.tscn")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FALLO  ", description)

func run() -> void:
	for id: String in Atlas.LAND:
		check(Atlas.province_at(Atlas.LAND[id][4]) == id, "Centro de " + id)
	check(Atlas.province_at(Vector2(40,40)) == "norte", "Provincia marítima norte")
	check(Atlas.province_at(Vector2(40,340)) == "sur", "Provincia marítima sur")
	check(Atlas.province_at(Vector2(-1,0)).is_empty(), "Fuera del mapa")
	var game := Campaign.new()
	check(game.date_text() == "30 may 1453", "Inicio del escenario")
	check(not game.advance(2), "Selector con reloj detenido")
	game.player = "AL"
	check(not game.advance(1), "Partida en pausa")
	check(not game.build_workshop("sur") and not game.build_workshop("vela"), "Construcción en propiedad")
	check(game.build_workshop("lumbre") and game.accounts.AL.gold == 15, "Coste del taller")
	check(not game.build_workshop("lumbre") and not game.build_workshop("paso"), "Duplicado y saldo insuficiente")
	game.speed = 2
	game.paused = false
	game.advance(0.8)
	check(game.date_text() == "1 jun 1453", "Velocidad y cambio de mes")
	check(is_equal_approx(game.accounts.AL.progress[1],20.0 / 12), "Investigación mensual")
	game.accounts.AL.mint = 50
	game.speed = 1
	game.advance(30)
	check(game.accounts.AL.gold > 15 and game.accounts.AL.inflation > 0, "Acuñación")
	game.advance(184)
	check(game.date_text() == "1 ene 1454" and game.accounts.AL.gold > 35, "Impuesto anual")
	game.advance(120)
	check(game.annual_base("AL") == 22, "Taller completado")
	var restored := Campaign.new()
	var path := "user://atlas_test_%d.json" % Time.get_ticks_usec()
	check(Slot.write(game,path) == OK and Slot.read(restored,path), "Guardar y cargar")
	check(restored.date == game.date and restored.player == game.player and restored.speed == game.speed and restored.paused, "Calendario y país guardados")
	check(restored.workshops.get("lumbre") == game.workshops.lumbre, "Obra guardada")
	for tag: String in Atlas.COUNTRIES:
		var original: Dictionary = game.accounts[tag]
		var loaded: Dictionary = restored.accounts[tag]
		check(is_equal_approx(loaded.gold,original.gold) and is_equal_approx(loaded.inflation,original.inflation) and loaded.focus == original.focus and loaded.mint == original.mint, "Presupuesto de " + tag)
		for i in 5:
			check(loaded.levels[i] == original.levels[i] and is_equal_approx(loaded.progress[i],original.progress[i]), "Investigación de %s, rama %d" % [tag,i])
	game.speed = 5
	check(Slot.write(game,path) == OK and Slot.write(game,path) == OK, "Reemplazo repetido")
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	check(Slot.read(restored,path) and restored.speed == 5, "Recuperación de copia")
	for suffix in ["",".bak"]:
		DirAccess.remove_absolute(path + suffix)
	var invalid := game.snapshot()
	invalid.accounts.AL.progress = []
	var previous := restored.snapshot()
	check(not restored.restore(invalid) and restored.snapshot() == previous, "Rechazo sin cambios parciales")
	game.date = game.last_date - Campaign.DAY_SECONDS
	game.advance(2)
	check(game.date_text() == "31 dic 1792" and game.paused, "Fin de campaña")
	var ui := Scene.instantiate()
	root.add_child(ui)
	await process_frame
	ui.choose("CL")
	ui.begin()
	check(ui.game.player == "CL" and ui.selection == "vela", "Elegir país")
	var chart = ui.chart
	var p: Vector2 = chart.size / 2 + (Vector2(261,122)-chart.center)*chart.scale_factor()
	var global_point: Vector2 = chart.global_position + p
	touch(global_point,0,true)
	touch(global_point,0,false)
	check(ui.selection == "lumbre", "Selección táctil mediante viewport")
	var first: Vector2 = chart.global_position + chart.size / 2
	touch(first,0,true)
	touch(first + Vector2(50,0),1,true)
	drag(first + Vector2(100,0),Vector2(50,0),1)
	touch(first + Vector2(100,0),1,false)
	touch(first,0,false)
	check(chart.zoom > 1.8 and ui.selection == "lumbre", "Pellizco sin toque fantasma")
	var center: Vector2 = chart.center
	touch(first,0,true)
	drag(first+Vector2(50,30),Vector2(50,30),0)
	touch(first+Vector2(50,30),0,false)
	check(chart.center != center and ui.selection == "lumbre", "Arrastre sin cambiar selección")
	ui.toggle_clock()
	ui.open_menu()
	check(ui.view == "menu" and ui.game.paused, "Menú de pausa")
	ui.close_menu()
	ui.change_mode()
	check(chart.relief and ui.view == "province", "Modo físico")
	print("%d comprobaciones, %d fallos" % [checks,failures])
	quit(1 if failures else 0)

func touch(p: Vector2, index: int, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = p
	e.index = index
	e.pressed = pressed
	root.push_input(e,true)

func drag(p: Vector2, relative: Vector2, index: int) -> void:
	var e := InputEventScreenDrag.new()
	e.position = p
	e.relative = relative
	e.index = index
	root.push_input(e,true)
