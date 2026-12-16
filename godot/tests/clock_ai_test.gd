extends Node
## godot --headless --path godot res://tests/clock_ai_test.tscn

class CountingAI extends AISystem:
	var turns: Dictionary = {}

	func step_country_strategic(_state: Node, tag: String) -> void:
		turns[tag] = int(turns.get(tag, 0)) + 1

var failures: int = 0


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
	else:
		print("OK   ", message)


func _ready() -> void:
	seed(13991014)
	GameClock.set_process(false)
	var main: Node = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.loading_screen.hide()
	await get_tree().process_frame
	_check(not main.pause_banner.visible and not main.event_log_panel.visible, "Lobby limpio")
	GameState.start_game("SWE")
	GameState.ai_sys.enabled = false
	for i in 5:
		await get_tree().process_frame
	var hud: PanelContainer = main.top_hud
	_check(main.pause_banner.visible and main.pause_banner.position.y > hud.get_global_rect().end.y, "Placa de pausa bajo el HUD")
	_check(main.event_log_panel.visible and not main.event_log_panel.expanded, "Crónica compacta")
	main.menu_save_panel.open_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not main.pause_banner.visible, "Placa oculta detrás del menú")
	main.menu_save_panel.hide_panel()
	hud.speed_up_btn.pressed.emit()
	_check(GameClock.speed == 2 and GameClock.paused, "Subir velocidad mantiene la pausa")
	hud.speed_down_btn.pressed.emit()
	_check(GameClock.speed == 1 and hud.speed_btns.size() == 5, "Bajar velocidad conserva los cinco botones")
	_test_clock()
	_test_month()
	_test_economy()
	_test_garrison()
	_test_diplomacy()
	_test_escort()
	for i in 5:
		await get_tree().process_frame
	_check(hud.war_btn.visible and hud.get_combined_minimum_size().x <= 1280.0 and hud.menu_btn.get_global_rect().end.x <= 1280.0,
			"Ancho del HUD en guerra %.0f, extremo derecho %.0f" % [hud.get_combined_minimum_size().x, hud.menu_btn.get_global_rect().end.x])
	_check(main.event_log_panel._lines[1].visible and main.event_log_panel.size.y <= 64, "Dos entradas en %.0f px" % main.event_log_panel.size.y)
	main.event_log_panel.toggle_btn.pressed.emit()
	_check(main.event_log_panel.expanded and main.event_log_panel.scroll.visible, "Abrir crónica")
	_test_live_clock()
	_test_pacts()
	print("CLOCK_AI ", "OK" if failures == 0 else "FAIL")
	get_tree().quit(0 if failures == 0 else 1)


func _test_clock() -> void:
	for speed in range(1, 5):
		GameClock.set_state(1399, 10, 5, 0, speed, false)
		for i in 4:
			GameClock._process(0.25)
		_check(GameClock.total_days == [0, 1, 2, 4, 10][speed], "Ritmo %dx" % speed)
	GameClock._process(25.0)
	_check(GameClock.last_frame_days == 2, "Delta limitado al volver del fondo")
	GameClock.set_speed(0)
	_check(GameClock.paused and GameClock._accum == 0.0, "Velocidad cero")
	var event: Dictionary = {"id": -99, "title": "Prueba", "options": [{"name": "Aceptar", "effects": []}]}
	for speed in [4, 5]:
		GameClock.set_state(1399, 10, 5, 0, speed, false)
		GameClock.day_passed.connect(func(_y: int, _m: int, _d: int):
			GameState.event_sys.fire_event(GameState, "SWE", event)
		, CONNECT_ONE_SHOT)
		GameClock._process(0.25)
		_check(GameClock.last_frame_days == 1 and GameClock.paused and GameClock._accum == 0.0, "Pausa inmediata en %dx" % speed)
		GameClock.toggle_pause()
		_check(GameClock.paused, "El evento pendiente bloquea la reanudación")
		GameState.event_sys.resolve_player_event(GameState, 0)
		_check(not GameClock.paused and GameClock.speed == speed, "Recuperar %dx tras evento" % speed)
	GameClock._process(0.016)
	print("5x días ", GameClock.last_frame_days, ", ms ", GameClock.last_frame_sim_ms)
	_check(GameClock.last_frame_days in range(1, 9) and GameClock.speed5_max_frame_ms >= GameClock.last_frame_sim_ms, "Presupuesto y telemetría")
	GameClock.set_speed(1)
	GameClock._process(0.01)
	_check(GameClock.last_frame_days == 0, "Sin deuda al bajar de 5x")
	GameState.event_sys.fire_event(GameState, "SWE", event)
	GameState.scheduled_events.append({"tag": "SWE", "event_id": int(GameData.events[0]["id"]), "due_day": GameClock.total_days})
	GameState.event_sys.resolve_player_event(GameState, 0)
	_check(GameClock.paused and not GameState.pending_player_event.is_empty(), "Pausa entre eventos encadenados")
	GameState.event_sys.resolve_player_event(GameState, 0)
	_check(not GameClock.paused, "Reanudación al cerrar el último evento")
	GameClock.set_paused(true)
	GameState.event_sys.fire_event(GameState, "SWE", event)
	GameState.event_sys.resolve_player_event(GameState, 0)
	_check(GameClock.paused, "Respetar la pausa manual")


func _test_month() -> void:
	var counter := CountingAI.new()
	var expected: int = 0
	for tag: String in GameState.countries:
		if tag != "REB" and not GameState.is_player(tag) and not GameState.countries[tag]["provinces"].is_empty():
			expected += 1
	var biggest: int = 0
	for d in range(1, 32):
		GameClock.set_state(1400, 1, d, d, 1)
		var before: int = counter.turns.size()
		counter._run_strategy_slice(GameState)
		if d == 1:
			counter.on_month_passed(GameState)
		biggest = maxi(biggest, counter.turns.size() - before)
	_check(counter.turns.size() == expected and counter.turns.values().max() == 1 and biggest == ceili(expected / 28.0),
			"%d países, un turno por mes, máximo diario %d" % [expected, biggest])


func _test_economy() -> void:
	var c: Dictionary = GameState.countries["CAS"]
	c["treasury"] = -10.0
	GameState.economy.on_month_passed(GameState)
	_check(c["loan_principal"] > 0.0 and is_finite(c["treasury"]), "Crédito de la IA")
	c["treasury"] = 100.0
	GameState.economy.on_month_passed(GameState)
	_check(c["monthly_interest"] > 0.0 and c["loan_principal"] == 0.0, "Interés y devolución")
	for tag: String in GameState.countries:
		if is_inf(GameState.countries[tag]["treasury"]) != GameState.is_player(tag):
			_check(false, "Tesoro incorrecto en " + tag)
			return
	_check(true, "Infinito exclusivo del jugador")


func _test_diplomacy() -> void:
	var dip: DiplomacySystem = GameState.diplomacy_sys
	GameState.wars.clear()
	GameState.alliances.clear()
	GameState.truces.clear()
	GameState.alliances[dip.pair_key("CAS", "SWE")] = true
	GameState.countries["CAS"]["diplomats"] = 5.0
	for tag: String in ["CAS", "MOR"]:
		GameState.countries[tag]["land_maintenance_slider"] = 0.5
		GameState.countries[tag]["naval_maintenance_slider"] = 0.5
	_check(GameState.declare_war("CAS", "MOR"), "Guerra de prueba")
	for tag: String in ["CAS", "MOR"]:
		var c: Dictionary = GameState.countries[tag]
		_check(c["land_maintenance_slider"] == 1.0 and c["naval_maintenance_slider"] == 1.0, "Mantenimiento inmediato " + tag)
	_check(not GameState.are_at_war("SWE", "MOR") and GameState.pending_ai_offers.size() == 1, "Llamado pendiente de decisión")
	if not GameState.pending_ai_offers.is_empty():
		var offer: Dictionary = GameState.pending_ai_offers[0]
		dip.respond_to_player_offer(GameState, int(offer["id"]), true)
		_check(GameState.are_at_war("SWE", "MOR"), "Aceptar llamado")


func _test_garrison() -> void:
	var ai: AISystem = GameState.ai_sys
	var origin: int = 207 # Asturias, sin frontera terrestre extranjera en 1399.
	GameState.armies.clear()
	var aid: int = GameState.army_sys.create_army(GameState, "CAS", origin, 1)
	var army: Dictionary = GameState.armies[aid]
	ai._ai_border_garrison_step(GameState, "CAS")
	_check(int(army["target_province"]) > 0 and int(army.get("garrison_after", 0)) == GameClock.total_days + 45, "Guarnición desde el interior")
	army["target_province"] = -1
	ai._ai_border_garrison_step(GameState, "CAS")
	_check(int(army["target_province"]) == -1, "Enfriamiento de guarnición")
	GameClock.total_days += 45
	army["troops"] = 1000000
	ai._ai_border_garrison_step(GameState, "CAS")
	_check(int(army["target_province"]) == -1, "Sin marcha por encima del límite de suministro")


func _test_escort() -> void:
	var navy: NavalSystem = GameState.naval_sys
	GameState.fleets.clear()
	navy._spawn_ship(GameState, 206, {"owner": "CAS", "type": "transport"})
	var carrier: Dictionary = GameState.fleets[GameState.next_fleet_id - 1]
	var sea: int = int(carrier["province_id"])
	var escort: Dictionary = carrier.duplicate(true)
	escort["id"] = GameState.next_fleet_id
	GameState.next_fleet_id += 1
	escort["ships"] = [navy.create_ship("galley")]
	escort["docked_province"] = -1
	escort["visual_pos"] = GameData.province_centroid(sea)
	navy.recalc_fleet_stats(escort)
	GameState.fleets[escort["id"]] = escort
	GameState.army_sys.create_army(GameState, "CAS", 206, 1)
	GameState.ai_sys._ai_naval_landing_step(GameState, "CAS")
	_check(escort["target_dock"] == 206 and carrier["target_province"] == -1, "Esperar a la escolta en puerto")
	for i in 3:
		navy.on_day_passed(GameState)
	GameState.ai_sys._ai_naval_landing_step(GameState, "CAS")
	var convoy: Dictionary = GameState.fleets.values()[0]
	_check(GameState.fleets.size() == 1 and convoy["ship_count"] == 2 and convoy["transport_capacity"] == 1 \
			and not convoy["carried_armies"].is_empty(), "Embarque con escolta reunida")


func _test_live_clock() -> void:
	GameState.return_to_country_select()
	GameState.start_game("SWE")
	GameState.ai_sys.enabled = true
	GameClock.set_speed(5)
	GameClock.set_paused(false)
	var frames: int = 0
	var elapsed: float = 0.0
	while GameClock.total_days < 30 and not GameClock.paused and frames < 30:
		GameClock._process(1.0 / 60.0)
		frames += 1
		elapsed += GameClock.last_frame_sim_ms
		if GameClock.last_frame_sim_ms >= 20.0:
			print(GameClock.format_date(), " · ", GameClock.last_frame_days, " días · ", GameClock.last_frame_sim_ms, " ms")
	_check(GameClock.total_days >= 30 or not GameState.pending_player_event.is_empty(), "Avance con IA activa")
	print("5x con IA · ", GameClock.total_days, " días en ", frames, " frames · ", elapsed, " ms · pico ", GameClock.speed5_max_frame_ms, " ms")


func _test_pacts() -> void:
	var dip: DiplomacySystem = GameState.diplomacy_sys
	var ai: AISystem = GameState.ai_sys
	GameState.wars.clear()
	GameState.alliances.clear()
	GameState.royal_marriages.clear()
	GameState.guarantees.clear()
	GameState.military_access.clear()
	GameState.ai_offer_cooldowns.clear()
	GameState.vassals.erase("NAV")
	GameState.personal_unions.clear()
	var castile: Dictionary = GameState.countries["CAS"]
	castile["prestige"] = 100.0
	castile["diplomats"] = 5.0
	dip.set_relation(GameState, "CAS", "ARA", 100)
	var wars: Array[Dictionary] = [{"attackers": ["CAS"], "defenders": ["FRA"]}]
	_check(ai._seek_access(GameState, "CAS", ["ARA"], wars) and dip.has_military_access(GameState, "CAS", "ARA"), "Acceso para alcanzar una frontera")
	_check(not ai._begin_offer(GameState, "CAS", "ARA", "military_access"), "Sin ofertas repetidas")
	dip.set_relation(GameState, "CAS", "NAV", 150)
	_check(ai._seek_protection_pact(GameState, "CAS", ["NAV"]) and GameState.guarantees.has(dip.dir_key("CAS", "NAV")), "Garantizar al vecino menor")
	var log: Array[Dictionary] = GameState.authenticity_sys.event_log
	_check(bool(dip.offer_alliance(GameState, "CAS", "NAV").get("ok", false)) and log.back()["category"] == "diplomacy", "Alianza entre IA en la crónica")
	_check(bool(dip.offer_royal_marriage(GameState, "CAS", "NAV").get("ok", false)) and log.back()["category"] == "dynastic", "Matrimonio entre IA en la crónica")
	_check(ai._seek_protection_pact(GameState, "CAS", ["NAV"]) and dip.get_overlord(GameState, "NAV") == "CAS", "Vasallaje diplomático")
