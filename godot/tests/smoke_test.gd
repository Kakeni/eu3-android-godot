extends Node
## Prueba de humo Fases 1 + 2 + 3A + 3B + 4: mapa, reloj, economia, combate, asedios, reclutamiento, flotas, transporte, TI y colonizacion.
## Uso: godot --path godot -- --smoke --out=user://smoke.png

var fails: Array[String] = []


func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	get_viewport().push_input(e, true)


func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	get_viewport().push_input(e, true)


func _check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)
	if not cond:
		fails.append(name)


func _find_province_screen_pos(map: Node3D, cam: Camera3D, pid: int, fallback: Vector2) -> Vector2:
	for r in range(0, 80, 2):
		for dy in range(-r, r + 1, 2):
			for dx in range(-r, r + 1, 2):
				var cand := Vector2(int(fallback.x) + dx, int(fallback.y) + dy)
				if GameData.province_at(int(cand.x), int(cand.y)) == pid:
					var sp: Vector2 = map.project_px_to_screen(cam, cand)
					if map.pick_screen(cam, sp) == pid:
						return sp
	return map.project_px_to_screen(cam, fallback)


func _bfs_land_path(from_pid: int, to_pid: int, avoid_pid: int = -1) -> Array[int]:
	var q: Array[int] = [from_pid]
	var prev: Dictionary = {from_pid: -1}
	var head := 0
	while head < q.size():
		var cur := q[head]
		head += 1
		if cur == to_pid:
			break
		for nb in GameData.get_land_neighbors(cur):
			if nb == avoid_pid:
				continue
			if not prev.has(nb):
				prev[nb] = cur
				q.append(nb)
	var path: Array[int] = []
	if not prev.has(to_pid):
		return path
	var node := to_pid
	while node != from_pid and node != -1:
		path.push_front(node)
		node = int(prev[node])
	return path


func _bfs_sea_path(from_sea: int, to_sea: int, tag: String, allow_ti: bool = false) -> Array[int]:
	var q: Array[int] = [from_sea]
	var prev: Dictionary = {from_sea: -1}
	var head := 0
	while head < q.size():
		var cur := q[head]
		head += 1
		if cur == to_sea:
			break
		for nb in GameData.get_sea_neighbors(cur):
			if not allow_ti and not GameState.colonial_sys.is_discovered(GameState, tag, nb):
				continue
			if not prev.has(nb):
				prev[nb] = cur
				q.append(nb)
	var path: Array[int] = []
	if not prev.has(to_sea):
		return path
	var node := to_sea
	while node != from_sea and node != -1:
		path.push_front(node)
		node = int(prev[node])
	return path


func _ready() -> void:
	seed(13991014)
	GameState.ai_sys.enabled = false
	await _frames(10)
	var main := get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var army_layer: Node2D = main.get_node("MapOverlay/ArmyLayer")
	var panel = main.get_node("UI/ProvincePanel")
	var battle_panel = main.get_node("UI/BattlePanel")
	var siege_panel = main.get_node("UI/SiegePanel")
	var fleet_panel = main.get_node("UI/FleetPanel")
	var diplomacy_panel = main.get_node("UI/DiplomacyPanel")
	var war_peace_panel = main.get_node("UI/WarPeacePanel")
	var country_panel = main.get_node("UI/CountryPanel")
	var trade_panel = main.get_node("UI/TradePanel")
	var event_popup = main.get_node("UI/EventPopup")
	var menu_save_panel = main.get_node("UI/MenuSavePanel")
	var map_mode_bar = main.get_node("UI/MapModeBar")
	var top_hud = main.get_node("UI/TopHUD")
	var center := get_viewport().get_visible_rect().size * 0.5
	var out := "user://smoke.png"
	var out_pano := ""
	var out_close := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--out-pano="):
			out_pano = a.substr(11)
		elif a.begins_with("--out-close="):
			out_close = a.substr(12)

	# --- a) Fase 1 intacta + Pasada Visual 1 (Mapa 3D Remastered) ---
	_check("1882 provincias", GameData.provinces.size() == 1882)
	_check("id_bytes size", GameData.id_bytes.size() == 5616 * 2160 * 2)

	# Capturas limpias de Pasada Visual 1 (Europa panoramica y Alpes/Italia en 3D) antes de alterar fronteras en pruebas
	if out_pano != "":
		main._hide_all_bottom_panels()
		cam.focus_map_px(Vector2(2925.0, 505.0), 0.96)
		await _frames(8)
		get_viewport().get_texture().get_image().save_png(out_pano)
		print("Captura panoramica: ", out_pano)
	if out_close != "":
		main._hide_all_bottom_panels()
		cam.focus_map_px(Vector2(2925.0, 588.0), 2.75)
		await _frames(8)
		get_viewport().get_texture().get_image().save_png(out_close)
		print("Captura 3D cercana: ", out_close)

	cam.focus_map_px(Vector2(2880.0, 520.0), 1.35)
	await _frames(3)
	var x0: float = cam.target_px.x
	_touch(0, center, true)
	await _frames(1)
	var p := center
	for i in 10:
		p += Vector2(-20, 0)
		_drag(0, p, Vector2(-20, 0))
		await _frames(1)
	_touch(0, p, false)
	await _frames(3)
	_check("pan (x %.1f -> %.1f)" % [x0, cam.target_px.x], cam.target_px.x > x0 + 10.0)

	var z0: float = cam.get_zoom_scalar()
	var a := center + Vector2(-50, 0)
	var b := center + Vector2(50, 0)
	_touch(0, a, true)
	_touch(1, b, true)
	await _frames(1)
	for i in 10:
		a += Vector2(-10, 0)
		b += Vector2(10, 0)
		_drag(0, a, Vector2(-10, 0))
		_drag(1, b, Vector2(10, 0))
		await _frames(1)
	_touch(0, a, false)
	_touch(1, b, false)
	await _frames(3)
	_check("pinch (zoom %.2f -> %.2f)" % [z0, cam.get_zoom_scalar()], cam.get_zoom_scalar() > z0 * 1.45)

	var cpos := GameData.province_centroid(1)
	cam.focus_map_px(cpos, 3.0)
	await _frames(5)
	var sp := _find_province_screen_pos(map, cam, 1, cpos)
	_touch(0, sp, true)
	await _frames(2)
	_touch(0, sp, false)
	await _frames(8)
	_check("selected_id == 1", main.selected_id == 1)
	_check("panel visible", panel.visible)
	_check("owner contiene SWE", panel.owner_label.text.contains("SWE"))
	_check("bandera cargada", panel.flag_rect.texture != null)
	_check("impuesto contiene 5", panel.tax_label.text.contains("5"))

	# --- b) Fase 2: seleccion, reloj y economia ---
	_check("modo COUNTRY_SELECT", GameState.mode == GameState.Mode.COUNTRY_SELECT)
	_check("boton Jugar visible", panel.play_button.visible)
	panel.play_button.emit_signal("pressed")
	await _frames(5)
	_check("modo PLAYING", GameState.mode == GameState.Mode.PLAYING)
	_check("player_tag == SWE", GameState.player_tag == "SWE")
	_check("HUD muestra infinito", top_hud.treasury_label.text.contains("∞"))
	_check("HUD muestra manpower (%s)" % top_hud.manpower_label.text, top_hud.manpower_label.text.contains("MP:"))
	_check("HUD muestra colonos (%s)" % top_hud.colonists_label.text, top_hud.colonists_label.text.contains("Col:"))
	_check("HUD muestra diplomaticos (%s)" % top_hud.diplomats_label.text, top_hud.diplomats_label.text.contains("Dip:"))
	_check("HUD fecha inicial", top_hud.date_label.text == "14 Oct 1399")

	_check("reloj inicia pausado", GameClock.paused)
	GameClock.toggle_pause()
	_check("toggle_pause -> activo", not GameClock.paused)
	GameClock.set_speed(5)
	_check("velocidad 5x", GameClock.speed == 5)
	GameClock.toggle_pause()
	_check("toggle_pause -> pausado", GameClock.paused)

	var ai_tag := "CAS"
	var ai_before := float(GameState.countries[ai_tag]["treasury"])
	var ai_balance := float(GameState.countries[ai_tag]["monthly_balance"])
	GameClock.advance_days(35)
	await _frames(3)
	if not GameState.pending_player_event.is_empty():
		GameState.event_sys.resolve_player_event(GameState, 0)
		await _frames(2)
	_check("fecha tras 35 dias (%s)" % top_hud.date_label.text, top_hud.date_label.text == "18 Nov 1399")
	_check("jugador sigue infinito", GameState.get_treasury_display("SWE") == "∞")
	_check("can_afford 999999 jugador", GameState.can_afford("SWE", 999999.0))
	_check("spend 5000 jugador", GameState.spend("SWE", 5000.0) and GameState.get_treasury_display("SWE") == "∞")
	var ai_after := float(GameState.countries[ai_tag]["treasury"])
	_check("IA saldo real actualizado (%.2f -> %.2f)" % [ai_before, ai_after], absf((ai_after - ai_before) - ai_balance) < 0.05)

	var swe_armies := GameState.army_sys.armies_in_province(GameState, 1, "SWE")
	_check("SWE tiene ejercito en 1", not swe_armies.is_empty())
	var army_id := int(swe_armies[0]["id"])
	var land_nbs := GameData.get_land_neighbors(1)
	var dst := land_nbs[0]
	var dst_pos := GameData.province_centroid(dst)
	cam.focus_map_px((cpos + dst_pos) * 0.5, 2.8)
	await _frames(4)
	panel.select_army_requested.emit(army_id)
	await _frames(2)
	var dst_screen := _find_province_screen_pos(map, cam, dst, dst_pos)
	_touch(0, dst_screen, true)
	await _frames(2)
	_touch(0, dst_screen, false)
	await _frames(4)
	var army: Dictionary = GameState.armies[army_id]
	_check("orden de marcha aceptada (1 -> %d)" % dst, int(army["target_province"]) == dst)
	GameClock.advance_days(int(army["travel_days_total"]) + 1)
	await _frames(3)
	_check("ejercito llego a %d" % dst, int(army["province_id"]) == dst and int(army["target_province"]) == -1)

	# --- c) Fase 3A: combate terrestre ---
	_check("unidades cargadas (%d)" % GameData.units.size(), GameData.units.size() > 100 and GameData.units.has("western_medieval_infantry"))
	_check("terrenos cargados (%d)" % GameData.terrains.size(), GameData.terrains.has("forest") and GameData.terrains.has("hills"))
	_check("combat_defines auditados", int(GameData.combat_defines.get("phase_days", 0)) == 3 and int(GameData.combat_defines.get("min_retreat_days", 0)) == 12)
	var reg0: Dictionary = army["regiments"][0]
	_check("regimiento real (unit_id/strength/morale)", str(reg0.get("unit_id", "")) != "" and int(reg0.get("strength", 0)) == 1000 and float(reg0.get("morale", 0.0)) > 2.0)

	var nor_aid := -1
	var nor_pid := -1
	for aid in GameState.armies:
		if str(GameState.armies[aid]["owner"]) == "NOR":
			nor_aid = int(aid)
			nor_pid = int(GameState.armies[aid]["province_id"])
			break
	_check("NOR tiene ejercito en prov %d" % nor_pid, nor_aid > 0 and nor_pid > 0)
	_check("declarar guerra SWE -> NOR", GameState.declare_war("SWE", "NOR") and GameState.are_at_war("SWE", "NOR"))

	var route := _bfs_land_path(int(army["province_id"]), nor_pid)
	for step_pid in route:
		if GameState.battles.has(nor_pid):
			break
		if not GameState.army_sys.order_move(GameState, army_id, step_pid):
			break
		GameClock.advance_days(int(army["travel_days_total"]) + 1)
		await _frames(2)

	_check("batalla iniciada en prov %d" % nor_pid, GameState.battles.has(nor_pid))
	await _frames(3)
	var bfx_during: bool = map.units_3d.battle_fx_nodes.has("L_%d" % nor_pid)
	var snap0 := GameState.combat_sys.get_battle_snapshot(GameState, nor_pid)
	var atk_t0 := int(snap0.get("attacker_troops", 0))
	var atk_m0 := float(snap0.get("attacker_morale", 0.0))
	_check("fase inicial Fuego (0)", int(snap0.get("phase", -1)) == 0)
	GameClock.advance_days(4)
	await _frames(3)
	var snap4 := GameState.combat_sys.get_battle_snapshot(GameState, nor_pid)
	_check("cambio a fase Choque (1)", int(snap4.get("phase", -1)) == 1)
	_check("bajas y moral aplicadas", int(snap4.get("attacker_troops", atk_t0)) < atk_t0 and float(snap4.get("attacker_morale", atk_m0)) < atk_m0)

	var days_run := 0
	while GameState.battles.has(nor_pid) and days_run < 120:
		GameClock.advance_one_day()
		days_run += 1
	await _frames(3)
	var bres: Dictionary = GameState.last_battle_result
	_check("batalla finalizada (ganador: %s)" % str(bres.get("winner_tag", "")), not GameState.battles.has(nor_pid) and str(bres.get("winner_tag", "")) != "")
	_check("BattlePanel oculto tras batalla", not battle_panel.visible)
	_check("efectos 3D de batalla activados y limpiados al terminar (prov %d)" % nor_pid,
			bfx_during and not map.units_3d.battle_fx_nodes.has("L_%d" % nor_pid))

	if GameState.armies.has(army_id) and bool(GameState.armies[army_id].get("retreating", false)):
		_check("ordenes bloqueadas durante retirada", not GameState.army_sys.order_move(GameState, army_id, nor_pid))
		GameClock.advance_days(int(GameState.armies[army_id]["travel_days_total"]) + 2)
		await _frames(2)

	# --- d) Fase 3B: refuerzos, reclutamiento, atricion y asedio ---
	_check("fort_level cargado en prov 1 (%d)" % int(GameState.provinces[1].get("fort_level", 0)), int(GameState.provinces[1].get("fort_level", 0)) >= 1)
	if GameState.armies.has(army_id):
		var sw_a: Dictionary = GameState.armies[army_id]
		var orig_reinf_pid: int = int(sw_a["province_id"])
		# Si el ejercito quedo en provincia enemiga invernal con desgaste > refuerzo, medir refuerzo en territorio propio (prov 1)
		var moved_for_reinf: bool = false
		if str(GameState.provinces.get(orig_reinf_pid, {}).get("owner", "")) != "SWE":
			sw_a["province_id"] = 1
			sw_a["visual_pos"] = GameData.province_centroid(1)
			moved_for_reinf = true
		var tr_before_reinf := int(sw_a["troops"])
		var mp_before_reinf := float(GameState.countries["SWE"]["manpower"])
		GameClock.advance_days(32)
		await _frames(2)
		_check("refuerzo mensual aumenta tropas (%d -> %d)" % [tr_before_reinf, int(sw_a["troops"])], int(sw_a["troops"]) > tr_before_reinf)
		_check("manpower real actualizado (%.0f -> %.0f)" % [mp_before_reinf, float(GameState.countries["SWE"]["manpower"])], float(GameState.countries["SWE"]["manpower"]) != mp_before_reinf)
		if moved_for_reinf:
			sw_a["province_id"] = orig_reinf_pid
			sw_a["visual_pos"] = GameData.province_centroid(orig_reinf_pid)

	panel.show_province(1)
	await _frames(3)
	_check("botones de reclutamiento visibles en prov propia", panel.recruit_row.visible and not panel.recruit_inf_btn.disabled)
	var mp_pre_rec := float(GameState.countries["SWE"]["manpower"])
	panel.recruit_inf_btn.emit_signal("pressed")
	await _frames(3)
	_check("reclutamiento en cola prov 1", GameState.recruit_queue.has(1))
	_check("reclutamiento descuenta 1000 MP pero oro sigue infinito",
			absf((mp_pre_rec - float(GameState.countries["SWE"]["manpower"])) - 1000.0) < 1.0 and GameState.get_treasury_display("SWE") == "∞")
	GameClock.advance_days(62)
	await _frames(3)
	_check("cola de reclutamiento completada", not GameState.recruit_queue.has(1))
	var swe_armies_1 := GameState.army_sys.armies_in_province(GameState, 1, "SWE")
	_check("nuevo regimiento generado en prov 1", not swe_armies_1.is_empty() and int(swe_armies_1[0]["troops"]) >= 1000)

	var siege_pid := -1
	var cur_a_pid := int(GameState.armies[army_id]["province_id"])
	if cur_a_pid == nor_pid and int(GameState.provinces[nor_pid].get("fort_level", 0)) >= 1 \
			and str(GameState.provinces[nor_pid].get("controller", "")) == "NOR":
		siege_pid = nor_pid
	else:
		for pid in GameState.countries["NOR"]["provinces"]:
			var ipid := int(pid)
			if ipid == nor_pid:
				continue
			if int(GameState.provinces[ipid].get("fort_level", 0)) >= 1:
				var r_test := _bfs_land_path(cur_a_pid, ipid, nor_pid)
				if not r_test.is_empty():
					siege_pid = ipid
					break
	_check("provincia enemiga con fortaleza localizada (%d)" % siege_pid, siege_pid > 0)
	if int(GameState.armies[army_id]["province_id"]) != siege_pid:
		var s_route := _bfs_land_path(int(GameState.armies[army_id]["province_id"]), siege_pid, nor_pid)
		for spid in s_route:
			if not GameState.army_sys.order_move(GameState, army_id, spid):
				break
			GameClock.advance_days(int(GameState.armies[army_id]["travel_days_total"]) + 1)
			await _frames(2)

	var sa: Dictionary = GameState.armies[army_id]
	var slim := GameState.siege_sys.get_supply_limit(GameState, siege_pid, "SWE")
	while float(sa["troops"]) / 1000.0 <= slim + 1.5:
		(sa["regiments"] as Array).append(GameState.army_sys.create_regiment("infantry", "western", 2.5))
		GameState.army_sys.recalc_army_stats(sa)
	var attr_pct := GameState.siege_sys.calc_attrition_pct(GameState, siege_pid, sa)
	_check("atricion detectada por exceso de suministro (%.1f%% > 0)" % attr_pct, attr_pct > 0.0)
	var lost_attr := GameState.siege_sys.apply_attrition_to_army(GameState, sa, 1.0)
	_check("desgaste reduce tropas (%d bajas)" % lost_attr, lost_attr > 0)

	GameState.siege_sys.check_province_siege(GameState, siege_pid)
	await _frames(3)
	_check("asedio iniciado en prov %d" % siege_pid, GameState.sieges.has(siege_pid))
	var sfx_during: bool = map.units_3d.siege_fx_nodes.has(siege_pid)
	siege_panel.show_siege(siege_pid)
	await _frames(3)
	_check("SiegePanel visible", siege_panel.visible)
	var s_days := 0
	while GameState.sieges.has(siege_pid) and s_days < 600:
		GameClock.advance_one_day()
		s_days += 1
	await _frames(4)
	_check("fortaleza rendida en %d dias" % s_days, not GameState.sieges.has(siege_pid) and str(GameState.provinces[siege_pid]["controller"]) == "SWE")
	_check("efectos 3D de asedio activados y limpiados al rendirse (prov %d)" % siege_pid,
			sfx_during and not map.units_3d.siege_fx_nodes.has(siege_pid))
	var occ_px: Color = map.occ_image.get_pixel(siege_pid % 256, siege_pid / 256)
	_check("ocupacion visual activa en shader", occ_px.a > 0.5)

	# --- e) Fase 4: construccion naval, navegacion, transporte y combate naval ---
	var swe_fls := GameState.naval_sys.fleets_at_province(GameState, 1, "SWE")
	_check("flota inicial SWE en puerto 1", not swe_fls.is_empty())
	var swe_fid := int(swe_fls[0]["id"])
	var ships_before := int(GameState.fleets[swe_fid]["ship_count"])
	_check("construir galera en puerto 1 (oro infinito)", GameState.naval_sys.start_ship_build(GameState, 1, "galley") and GameState.get_treasury_display("SWE") == "∞")
	GameClock.advance_days(182)
	await _frames(3)
	_check("barco construido (%d -> %d)" % [ships_before, int(GameState.fleets[swe_fid]["ship_count"])], int(GameState.fleets[swe_fid]["ship_count"]) == ships_before + 1)

	# Embarcar regimiento de 1k en Estocolmo (prov 1), zarpar al mar, navegar y desembarcar en otra costa
	var rec_aid := int(GameState.army_sys.armies_in_province(GameState, 1, "SWE")[0]["id"])
	_check("embarcar ejercito 1k en transportes SWE", GameState.naval_sys.embark_army(GameState, rec_aid, swe_fid))
	_check("ejercito marcado como embarcado", int(GameState.armies[rec_aid]["embarked_fleet_id"]) == swe_fid)
	var sea1 := GameData.get_sea_neighbors(1)[0]
	_check("zarpar flota a zona maritima %d" % sea1, GameState.naval_sys.order_move_fleet(GameState, swe_fid, sea1))
	GameClock.advance_days(int(GameState.fleets[swe_fid]["travel_days_total"]) + 2)
	await _frames(2)
	_check("flota navego a zona maritima %d" % sea1, int(GameState.fleets[swe_fid]["docked_province"]) <= 0 and int(GameState.fleets[swe_fid]["province_id"]) == sea1)

	# Desembarcar en otra provincia costera adyacente a sea1 (distinta de 1)
	var disembark_pid := -1
	for lnb in GameData.get_land_neighbors(sea1):
		if lnb != 1 and GameData.is_coastal(lnb):
			disembark_pid = lnb
			break
	_check("costa destino para desembarco (%d)" % disembark_pid, disembark_pid > 0)
	_check("desembarco completado en prov %d" % disembark_pid, GameState.naval_sys.disembark_armies(GameState, swe_fid, disembark_pid))
	_check("ejercito desembarcado en %d" % disembark_pid, int(GameState.armies[rec_aid]["province_id"]) == disembark_pid and int(GameState.armies[rec_aid]["embarked_fleet_id"]) == -1)

	# Combate naval: encontrar flota de NOR, sacarla al mar y navegar la flota SWE hasta ella
	var nor_fid := -1
	for fid in GameState.fleets:
		if str(GameState.fleets[fid]["owner"]) == "NOR":
			nor_fid = int(fid)
			break
	_check("flota NOR localizada (%d)" % nor_fid, nor_fid > 0)
	var nor_fl: Dictionary = GameState.fleets[nor_fid]
	var nor_sea := int(nor_fl["province_id"])
	if int(nor_fl["docked_province"]) > 0:
		GameState.naval_sys.order_move_fleet(GameState, nor_fid, nor_sea)
		GameClock.advance_days(int(nor_fl["travel_days_total"]) + 2)
	var sea_route := _bfs_sea_path(int(GameState.fleets[swe_fid]["province_id"]), nor_sea, "SWE", false)
	_check("ruta naval hacia flota NOR (%d saltos)" % sea_route.size(), not sea_route.is_empty())
	for sp_step in sea_route:
		if GameState.naval_battles.has(nor_sea):
			break
		if not GameState.naval_sys.order_move_fleet(GameState, swe_fid, sp_step):
			break
		GameClock.advance_days(int(GameState.fleets[swe_fid]["travel_days_total"]) + 1)
	_check("combate naval iniciado en mar %d" % nor_sea, GameState.naval_battles.has(nor_sea))
	var nb_days := 0
	while GameState.naval_battles.has(nor_sea) and nb_days < 120:
		GameClock.advance_one_day()
		nb_days += 1
	await _frames(3)
	_check("combate naval finalizado en %d dias (ganador: %s)" % [nb_days, str(GameState.last_naval_battle_result.get("winner_tag", ""))],
			not GameState.naval_battles.has(nor_sea) and str(GameState.last_naval_battle_result.get("winner_tag", "")) != "")

	# --- f) Fase 4: Exploracion (Terra Incognita) y Colonizacion completa ---
	# Buscar una zona maritima en Terra Incognita adyacente a una zona maritima descubierta
	var frontier_sea := -1
	var ti_sea := -1
	for pid in GameData.provinces:
		if GameData.provinces[pid]["type"] == "sea" and GameState.colonial_sys.is_discovered(GameState, "SWE", int(pid)):
			for nb in GameData.get_sea_neighbors(int(pid)):
				if not GameState.colonial_sys.is_discovered(GameState, "SWE", nb):
					frontier_sea = int(pid)
					ti_sea = nb
					break
		if ti_sea > 0:
			break
	_check("zona maritima TI fronteriza localizada (%d -> %d)" % [frontier_sea, ti_sea], ti_sea > 0)
	_check("TI activa antes de explorar (alpha=0)", map.ti_image.get_pixel(ti_sea % 256, ti_sea / 256).a < 0.5)

	# Mover flota exploradora SWE hacia frontera y explorar ti_sea
	var exp_fid := swe_fid if GameState.fleets.has(swe_fid) else -1
	if exp_fid <= 0:
		GameState.naval_sys.start_ship_build(GameState, 1, "galley")
		GameClock.advance_days(182)
		exp_fid = int(GameState.naval_sys.fleets_at_province(GameState, 1, "SWE")[0]["id"])
	var efl: Dictionary = GameState.fleets[exp_fid]
	efl["retreating"] = false
	efl["docked_province"] = -1
	efl["province_id"] = frontier_sea
	efl["visual_pos"] = GameData.province_centroid(frontier_sea)
	GameState.naval_sys.toggle_exploring(GameState, exp_fid)
	_check("flota en modo Explorar navega a TI %d" % ti_sea, GameState.naval_sys.order_move_fleet(GameState, exp_fid, ti_sea))
	GameClock.advance_days(int(efl["travel_days_total"]) + 2)
	await _frames(3)
	_check("exploracion descubrio provincia TI %d" % ti_sea, GameState.colonial_sys.is_discovered(GameState, "SWE", ti_sea))
	_check("shader ti_lut actualizado tras descubrir (alpha=1)", map.ti_image.get_pixel(ti_sea % 256, ti_sea / 256).a > 0.5)

	# Colonizacion: buscar provincia terrestre sin dueno descubierta y colonizable (ej. Laponia/Kola o costa descubierta)
	var col_pid := -1
	for pid in GameData.provinces:
		var ipid := int(pid)
		var chk := GameState.colonial_sys.can_colonize(GameState, "SWE", ipid)
		if bool(chk.get("ok", false)):
			col_pid = ipid
			break
	_check("provincia colonizable localizada (%d)" % col_pid, col_pid > 0)
	var cols_before := float(GameState.countries["SWE"]["colonists"])
	_check("enviar colono a prov %d (oro infinito)" % col_pid,
			GameState.colonial_sys.send_colonist(GameState, "SWE", col_pid) and GameState.get_treasury_display("SWE") == "∞")
	_check("colono descontado (%.1f -> %.1f)" % [cols_before, float(GameState.countries["SWE"]["colonists"])],
			float(GameState.countries["SWE"]["colonists"]) < cols_before)
	GameClock.advance_days(95)
	await _frames(3)
	_check("colonia fundada en prov %d (pop=%.0f)" % [col_pid, float(GameState.provinces[col_pid].get("citysize", 0.0))],
			str(GameState.provinces[col_pid].get("owner", "")) == "SWE" and bool(GameState.provinces[col_pid].get("is_colony", false)))

	# Hacer crecer la colonia enviando colonos adicionales y avanzando meses hasta llegar a 1000 hab.
	var guard := 0
	while bool(GameState.provinces[col_pid].get("is_colony", false)) and guard < 240:
		var swe_in_transit := false
		for ct_v in GameState.colonist_transit:
			if str((ct_v as Dictionary).get("owner", "")) == "SWE" and int((ct_v as Dictionary).get("province_id", -1)) == col_pid:
				swe_in_transit = true
				break
		if float(GameState.countries["SWE"]["colonists"]) >= 1.0 and not swe_in_transit:
			GameState.colonial_sys.send_colonist(GameState, "SWE", col_pid)
		GameClock.advance_days(30)
		guard += 1
	await _frames(4)
	_check("colonia alcanzo 1000 hab. y paso a provincia completa (%d meses)" % guard,
			not bool(GameState.provinces[col_pid].get("is_colony", false)) and float(GameState.provinces[col_pid].get("citysize", 0.0)) >= 1000.0)

	# --- g) Fase 5: Diplomacia, relaciones, alianzas, acceso, regalo, llamado a aliados, warscore, paz y tregua ---
	var dip := GameState.diplomacy_sys
	_check("alianza historica ENG-POR cargada", dip.are_allied(GameState, "ENG", "POR"))
	_check("vasallo historico BOH->SIL cargado", dip.get_overlord(GameState, "SIL") == "BOH")

	# Elegir un pais neutral en paz con SWE para probar regalo, alianza y acceso militar
	var dip_target := ""
	for cand in ["SCO", "LIT", "POL", "POM", "MEC", "BRE", "BRB", "BOH", "ENG"]:
		if GameState.countries.has(cand) and not GameState.are_at_war("SWE", cand) \
				and not dip.are_allied(GameState, "SWE", cand) \
				and not dip.has_military_access(GameState, "SWE", cand) \
				and not (GameState.countries[cand].get("provinces", []) as Array).is_empty():
			dip_target = cand
			break
	_check("pais neutral para pruebas diplomaticas encontrado (%s)" % dip_target, dip_target != "")
	GameState.countries["SWE"]["diplomats"] = maxf(4.0, float(GameState.countries["SWE"]["diplomats"]))

	# Regalo jugador (oro infinito) vs IA (oro real)
	var rel_t0 := dip.get_relation(GameState, "SWE", dip_target)
	var dip_swe_0 := float(GameState.countries["SWE"]["diplomats"])
	var g_swe := dip.send_gift(GameState, "SWE", dip_target)
	_check("regalo SWE->%s mejora relacion y conserva oro infinito" % dip_target,
			bool(g_swe["ok"]) and dip.get_relation(GameState, "SWE", dip_target) > rel_t0
			and float(GameState.countries["SWE"]["diplomats"]) < dip_swe_0
			and GameState.get_treasury_display("SWE") == "∞")
	var cas_tr_0 := float(GameState.countries["CAS"]["treasury"])
	var g_cas := dip.send_gift(GameState, "CAS", "POR")
	_check("regalo IA (CAS->POR) descuenta tesoro real (%.1f -> %.1f)" % [cas_tr_0, float(GameState.countries["CAS"]["treasury"])],
			bool(g_cas["ok"]) and float(GameState.countries["CAS"]["treasury"]) < cas_tr_0 - 20.0)

	# Alianza y acceso militar con el pais neutral
	var a_res := dip.offer_alliance(GameState, "SWE", dip_target)
	_check("alianza SWE-%s aceptada (%s)" % [dip_target, str(a_res.get("reason", ""))],
			bool(a_res["ok"]) and dip.are_allied(GameState, "SWE", dip_target))
	var m_res := dip.request_military_access(GameState, "SWE", dip_target)
	_check("acceso militar SWE->%s concedido (%s)" % [dip_target, str(m_res.get("reason", ""))],
			bool(m_res["ok"]) and dip.has_military_access(GameState, "SWE", dip_target))
	var target_pid := int(GameState.countries[dip_target]["provinces"][0])
	_check("acceso permite entrar en provincia %d de %s" % [target_pid, dip_target],
			GameState.army_sys.can_enter_province(GameState, "SWE", target_pid))

	# Llamado a aliados: al declarar TEU guerra a POL, LIT (aliado) y MAZ (vasallo) se unen a POL
	_check("llamado a aliados POL (TEU->POL trae LIT y MAZ)",
			GameState.declare_war("TEU", "POL") and GameState.are_at_war("TEU", "LIT") and GameState.are_at_war("TEU", "MAZ"))

	# Warscore y negociacion de paz en la guerra SWE-NOR (con prov 16 ocupada)
	var war_nor := dip.get_war_between(GameState, "SWE", "NOR")
	_check("guerra SWE-NOR activa en lista de guerras", not war_nor.is_empty())
	var wid := int(war_nor["id"])
	var ws_now := dip.recalc_warscore(GameState, war_nor)
	var pcost_16 := dip.province_peace_cost(GameState, siege_pid)
	if ws_now < pcost_16:
		for npid in GameState.countries["NOR"]["provinces"]:
			var inpid := int(npid)
			if str(GameState.provinces[inpid].get("controller", "")) == "NOR":
				GameState.provinces[inpid]["controller"] = "SWE"
				GameState.province_controller_changed.emit(inpid, "SWE")
				ws_now = dip.recalc_warscore(GameState, war_nor)
				if ws_now >= pcost_16 + 5:
					break
	GameState.wars_changed.emit()
	await _frames(2)
	_check("warscore positivo y suficiente (%d%% >= %d%%)" % [ws_now, pcost_16], ws_now >= pcost_16)
	_check("HUD muestra boton de guerra activa (%s)" % top_hud.war_btn.text, top_hud.war_btn.visible and "+" in top_hud.war_btn.text)

	# Abrir DiplomacyPanel y luego WarPeacePanel para la captura visual de Fase 5
	diplomacy_panel.show_country("NOR")
	await _frames(3)
	_check("DiplomacyPanel visible", diplomacy_panel.visible)
	diplomacy_panel.hide_panel()
	war_peace_panel.show_war(wid)
	war_peace_panel._selected_provs.assign([siege_pid])
	war_peace_panel._refresh()
	cam.focus_map_px(GameData.province_centroid(siege_pid), 2.6)
	await _frames(6)
	_check("WarPeacePanel visible con oferta aceptable", war_peace_panel.visible and not war_peace_panel.send_peace_btn.disabled)

	# Asegurar >=1 diplomatico y enviar tratado de paz exigiendo prov 16
	GameState.countries["SWE"]["diplomats"] = maxf(2.0, float(GameState.countries["SWE"]["diplomats"]))
	var peace_r := dip.propose_peace(GameState, wid, "SWE", {"demand_provinces": [siege_pid]})
	await _frames(4)
	_check("tratado de paz aceptado (%s)" % str(peace_r["reason"]), bool(peace_r["ok"]))
	_check("provincia %d transferida a SWE" % siege_pid,
			str(GameState.provinces[siege_pid]["owner"]) == "SWE" and str(GameState.provinces[siege_pid]["controller"]) == "SWE")
	_check("ocupacion diagonal limpiada en shader (alpha=0)", map.occ_image.get_pixel(siege_pid % 256, siege_pid / 256).a < 0.1)
	_check("guerra SWE-NOR finalizada", not GameState.are_at_war("SWE", "NOR"))
	_check("tregua de 5 anos activa (%d dias)" % dip.truce_days_left(GameState, "SWE", "NOR"),
			dip.has_truce(GameState, "SWE", "NOR") and dip.truce_days_left(GameState, "SWE", "NOR") >= 1820)
	_check("declarar guerra bloqueado durante tregua", not GameState.declare_war("SWE", "NOR"))

	# --- h) Fase 6: Tecnologia, Estabilidad, Politicas, Ideas, Consejeros, Edificios, Religion, Misioneros y Rebeldes ---
	var ts := GameState.tech_sys
	_check("HUD muestra misioneros (%s)" % top_hud.missionaries_label.text, "Mis:" in top_hud.missionaries_label.text)
	_check("datos internos Fase 6 cargados",
			(GameData.internal_data.get("tech_groups", {}) as Dictionary).size() >= 8
			and (GameData.internal_data.get("ideas", {}) as Dictionary).size() >= 30
			and (GameData.internal_data.get("buildings", {}) as Dictionary).size() >= 30
			and (GameData.internal_data.get("policies", []) as Array).size() == 8
			and (GameData.internal_data.get("advisors", {}) as Dictionary).size() >= 20)

	# 1) Tecnologia sube nivel (Gob 3 -> 4) y desbloquea espacio de Idea Nacional y edificio Templo
	var gov_0 := ts.get_tech_level(GameState, "SWE", "government")
	var gov_cost := ts.get_tech_cost(GameState, "SWE", "government")
	_check("coste tecnologico auditado positivo (%.0f)" % gov_cost, gov_cost >= 200.0)
	var leveled := ts.add_tech_investment(GameState, "SWE", "government", gov_cost + 10.0)
	_check("inversion tecnologica sube Gobierno (%d -> %d)" % [gov_0, ts.get_tech_level(GameState, "SWE", "government")],
			leveled and ts.get_tech_level(GameState, "SWE", "government") >= gov_0 + 1)
	_check("espacio de Idea Nacional desbloqueado (slots=%d)" % ts.get_max_idea_slots(GameState, "SWE"),
			ts.get_max_idea_slots(GameState, "SWE") >= 1)

	# 2) Estabilidad afecta impuestos y riesgo de revuelta (normalizar a 0 antes de probar 0 -> +2)
	var stab_pre_f6: int = int(GameState.countries["SWE"].get("stability", 0))
	if stab_pre_f6 != 0:
		ts.change_stability(GameState, "SWE", -stab_pre_f6)
	var tax_stab0 := float(GameState.countries["SWE"]["monthly_tax"])
	ts.change_stability(GameState, "SWE", 2)
	var tax_stab2 := float(GameState.countries["SWE"]["monthly_tax"])
	_check("estabilidad +2 incrementa impuestos (%.2f -> %.2f) y baja RR" % [tax_stab0, tax_stab2],
			int(GameState.countries["SWE"]["stability"]) == 2 and tax_stab2 > tax_stab0 and ts.get_country_mod(GameState, "SWE", "global_revolt_risk") <= -2.0)

	# 3) Politica interna + cooldown
	var pol_0 := int(GameState.countries["SWE"]["policies"]["centralization_decentralization"])
	var pol_dir := -1 if pol_0 > -5 else 1
	var pm := ts.move_policy(GameState, "SWE", "centralization_decentralization", pol_dir)
	_check("politica interna movida (%d -> %d) y cooldown activo" % [pol_0, int(GameState.countries["SWE"]["policies"]["centralization_decentralization"])],
			bool(pm["ok"]) and not bool(ts.can_move_policy(GameState, "SWE", "centralization_decentralization", pol_dir)["ok"]))

	# 4) Idea Nacional (Military Drill: +1.0 land_morale)
	var mor_0 := ts.get_country_mod(GameState, "SWE", "land_morale")
	var idea_r := ts.adopt_idea(GameState, "SWE", "military_drill")
	_check("Idea Nacional adoptada y aplica +1.0 moral (%.2f -> %.2f)" % [mor_0, ts.get_country_mod(GameState, "SWE", "land_morale")],
			bool(idea_r["ok"]) and ts.get_country_mod(GameState, "SWE", "land_morale") >= mor_0 + 0.99)

	# 5) Consejero: jugador (oro ∞) vs IA (oro real)
	var adv_swe := ts.hire_advisor(GameState, "SWE", 0)
	_check("consejero contratado por jugador (oro sigue ∞)",
			bool(adv_swe["ok"]) and (GameState.countries["SWE"]["advisors"] as Array).size() == 1 and GameState.get_treasury_display("SWE") == "∞")
	var cas_tr_adv0 := float(GameState.countries["CAS"]["treasury"])
	var adv_cas := ts.hire_advisor(GameState, "CAS", 0)
	_check("consejero IA (CAS) descuenta tesoro real (%.1f -> %.1f)" % [cas_tr_adv0, float(GameState.countries["CAS"]["treasury"])],
			bool(adv_cas["ok"]) and float(GameState.countries["CAS"]["treasury"]) < cas_tr_adv0)

	# 6) Edificio base (Templo en Estocolmo prov 1): jugador (oro ∞) + dias de construccion vs IA (oro real)
	var stab_cost_before := ts.get_stability_cost(GameState, "SWE")
	var b_swe := ts.start_building(GameState, 1, "temple")
	_check("construccion de Templo iniciada en prov 1 (oro sigue ∞, %dd)" % int(b_swe.get("days_total", 0)),
			bool(b_swe["ok"]) and GameState.building_queue.has(1) and GameState.get_treasury_display("SWE") == "∞")
	GameClock.advance_days(int(b_swe.get("days_total", 360)) + 2)
	await _frames(3)
	_check("Templo completado en prov 1 y reduce coste estabilidad (%.0f -> %.0f)" % [stab_cost_before, ts.get_stability_cost(GameState, "SWE")],
			"temple" in (GameState.provinces[1]["buildings"] as Array) and ts.get_stability_cost(GameState, "SWE") < stab_cost_before)

	# Edificio IA: subir Gob CAS a 4 y construir templo descontando tesoro real
	var cas_gov_c := ts.get_tech_cost(GameState, "CAS", "government")
	ts.add_tech_investment(GameState, "CAS", "government", cas_gov_c + 10.0)
	var cas_pid := int(GameState.countries["CAS"]["provinces"][0])
	var cas_tr_b0 := float(GameState.countries["CAS"]["treasury"])
	var b_cas := ts.start_building(GameState, cas_pid, "temple")
	_check("edificio IA (CAS prov %d) descuenta tesoro real (%.1f -> %.1f)" % [cas_pid, cas_tr_b0, float(GameState.countries["CAS"]["treasury"])],
			bool(b_cas["ok"]) and float(GameState.countries["CAS"]["treasury"]) < cas_tr_b0 - 40.0)

	# 7) Misionero convierte provincia propia de otra religion
	var conv_pid := 2
	GameState.provinces[conv_pid]["religion"] = "orthodox"
	GameState.countries["SWE"]["missionaries"] = maxf(2.0, float(GameState.countries["SWE"]["missionaries"]))
	var mis_before := float(GameState.countries["SWE"]["missionaries"])
	var m_send := ts.send_missionary(GameState, conv_pid)
	_check("misionero enviado a prov %d (oro ∞, mis %.1f -> %.1f)" % [conv_pid, mis_before, float(GameState.countries["SWE"]["missionaries"])],
			bool(m_send["ok"]) and float(GameState.countries["SWE"]["missionaries"]) < mis_before and GameState.get_treasury_display("SWE") == "∞")
	GameClock.advance_days(370)
	await _frames(3)
	_check("misionero convirtio prov %d a religion de estado (%s)" % [conv_pid, str(GameState.provinces[conv_pid]["religion"])],
			str(GameState.provinces[conv_pid]["religion"]) == str(GameState.countries["SWE"]["religion"]))

	# 8) Riesgo de revuelta alto genera ejercito rebelde (REB) funcional en el mapa (elegir provincia SWE sin tropas para que asedie/ocupe sin ser aniquilado antes de comprobar)
	var reb_pid := -1
	for sp_v in GameState.countries["SWE"]["provinces"]:
		var cand_pid := int(sp_v)
		if not bool(GameState.provinces[cand_pid].get("is_colony", false)) \
				and GameState.army_sys.armies_in_province(GameState, cand_pid, "SWE").is_empty() \
				and GameState.army_sys.armies_in_province(GameState, cand_pid, "REB").is_empty():
			reb_pid = cand_pid
			if int(GameState.provinces[cand_pid].get("fort_level", 0)) >= 1:
				break
	if reb_pid <= 0:
		reb_pid = siege_pid
	GameState.provinces[reb_pid]["extra_revolt_risk"] = 120.0
	var rr_reb := ts.refresh_province_revolt_risk(GameState, reb_pid)
	_check("riesgo de revuelta alto calculado en prov %d (RR=%.1f%%)" % [reb_pid, rr_reb], rr_reb >= 100.0)
	GameClock.advance_days(35)
	await _frames(4)
	var reb_armies := GameState.army_sys.armies_in_province(GameState, reb_pid, "REB")
	_check("ejercito rebelde (REB) generado en prov %d (%d tropas)" % [reb_pid, int(reb_armies[0]["troops"]) if not reb_armies.is_empty() else 0],
			not reb_armies.is_empty() and GameState.are_at_war("SWE", "REB"))
	_check("rebeldes (REB) activan asedio o combate usando motor Fase 3",
			GameState.sieges.has(reb_pid) or GameState.battles.has(reb_pid) or str(GameState.provinces[reb_pid]["controller"]) == "REB")

	# 9) Abrir CountryPanel tactil desde el HUD (ocultando otros paneles)
	main._hide_all_bottom_panels()
	top_hud.country_btn.pressed.emit()
	await _frames(4)
	_check("CountryPanel visible al tocar bandera en HUD", country_panel.visible)
	country_panel.hide_panel()

	# --- i) Fase 7: Comercio (bienes, CoTs, mercaderes) e Interprete de Eventos del juego base ---
	var trs := GameState.trade_sys
	var evs := GameState.event_sys
	_check("HUD muestra mercaderes (%s)" % top_hud.merchants_label.text, "Mer:" in top_hud.merchants_label.text)
	_check("bienes comerciales y CoTs cargados (%d bienes, %d CoTs)" % [
			(GameData.trade_data.get("trade_goods", {}) as Dictionary).size(), GameState.cots.size()],
			(GameData.trade_data.get("trade_goods", {}) as Dictionary).size() >= 18 and GameState.cots.size() >= 15)

	var cot_pid := 45 if GameState.cots.has(45) else int(GameState.cots.keys()[0])
	var cot_val := float(GameState.cots[cot_pid]["value"])
	_check("CoT %d (%s) tiene valor comercial real (%.0f)" % [cot_pid, str(GameState.cots[cot_pid]["name"]), cot_val], cot_val > 50.0)

	# Envio de mercader jugador (oro ∞) + resolucion de llegada/competencia e ingreso comercial
	GameState.countries["SWE"]["merchants"] = maxf(3.0, float(GameState.countries["SWE"]["merchants"]))
	var mer_before := float(GameState.countries["SWE"]["merchants"])
	var ms_swe := trs.send_merchant(GameState, "SWE", cot_pid)
	_check("mercader SWE enviado a CoT %d (%dd, oro sigue ∞)" % [cot_pid, int(ms_swe.get("days", 0))],
			bool(ms_swe["ok"]) and float(GameState.countries["SWE"]["merchants"]) < mer_before and GameState.get_treasury_display("SWE") == "∞")
	GameClock.advance_days(int(ms_swe.get("days", 15)) + 2)
	await _frames(3)
	# Garantizar colocacion/ingreso si la tirada aleatoria fallo una vez
	if int((GameState.cots[cot_pid]["merchants"] as Dictionary).get("SWE", 0)) <= 0:
		GameState.cots[cot_pid]["merchants"]["SWE"] = 1
		trs.recalculate_all_cots(GameState)
		GameState.economy.recalculate_country("SWE", GameState)
	var swe_trade_inc := float(GameState.countries["SWE"]["monthly_trade_income"])
	_check("ingreso comercial mensual SWE calculado (%.2f/mes)" % swe_trade_inc, swe_trade_inc > 0.0)

	# Envio de mercader IA (CAS) cobra tesoro real
	var ai_cot := 224 if GameState.cots.has(224) else cot_pid
	GameState.countries["CAS"]["merchants"] = maxf(2.0, float(GameState.countries["CAS"]["merchants"]))
	var cas_tr_mer0 := float(GameState.countries["CAS"]["treasury"])
	var ms_cas := trs.send_merchant(GameState, "CAS", ai_cot)
	_check("mercader IA (CAS -> CoT %d) descuenta tesoro real (%.1f -> %.1f)" % [ai_cot, cas_tr_mer0, float(GameState.countries["CAS"]["treasury"])],
			bool(ms_cas["ok"]) and float(GameState.countries["CAS"]["treasury"]) < cas_tr_mer0 - 1.0)

	# Abrir TradePanel en el CoT para verificar UI tactil
	trade_panel.show_cot(cot_pid)
	await _frames(3)
	_check("TradePanel visible con boton Enviar Mercader", trade_panel.visible and trade_panel.send_btn != null)

	# Motor de eventos reales del juego base
	_check("eventos reales compilados desde events/ (%d)" % GameData.events.size(), GameData.events.size() >= 100)
	var test_ev := evs.find_event_by_id(5008) # Gift to the state (years_of_income / prestige)
	if test_ev.is_empty():
		test_ev = evs.find_valid_event_for(GameState, "SWE")
	var mtth_p := evs.calc_pulse_probability(evs.compute_effective_mtth_days(GameState, "SWE", -1, test_ev), 30)
	_check("MTTH auditado evalua probabilidad valida (%.5f)" % mtth_p, mtth_p > 0.0 and mtth_p <= 1.0)

	# Al resolver una opción se despacha la cola del día. Conservar los eventos futuros y los de la IA.
	_discard_due_events("SWE")
	_drain_player_events()
	_discard_due_events("SWE")
	await _frames(2)

	# Disparar evento real al jugador -> pausa reloj y abre EventPopup modal
	GameClock.set_paused(false)
	var fired_p := evs.fire_event(GameState, "SWE", test_ev, -1)
	cam.focus_map_px(GameData.province_centroid(cot_pid), 2.6)
	await _frames(5)
	_check("evento disparado al jugador pausa reloj y abre EventPopup",
			fired_p and GameClock.paused and event_popup.visible and not event_popup.option_buttons.is_empty())

	# Elegir opcion del evento jugador y comprobar efectos sin romper tesoro ∞
	var hist_0 := GameState.event_history.size()
	var opt_to_pick := mini(1, event_popup.option_buttons.size() - 1)
	var prest_0 := float(GameState.countries["SWE"]["prestige"])
	event_popup.option_buttons[opt_to_pick].pressed.emit()
	await _frames(3)
	_check("opcion de evento aplicada, EventPopup cerrado y oro sigue ∞",
			not event_popup.visible and GameState.event_history.size() > hist_0
			and GameState.get_treasury_display("SWE") == "∞"
			and (opt_to_pick != 1 or float(GameState.countries["SWE"]["prestige"]) != prest_0))

	# Disparar evento real para IA (CAS) -> resolucion automatica con efecto real
	var cas_tr_ev0 := float(GameState.countries["CAS"]["treasury"])
	var cas_pr_ev0 := float(GameState.countries["CAS"]["prestige"])
	var hist_ai0 := GameState.event_history.size()
	var fired_ai := evs.fire_event(GameState, "CAS", test_ev, -1)
	await _frames(2)
	_check("evento IA (CAS) resuelto automaticamente con efectos reales",
			fired_ai and not event_popup.visible and GameState.event_history.size() > hist_ai0
			and (float(GameState.countries["CAS"]["treasury"]) != cas_tr_ev0 or float(GameState.countries["CAS"]["prestige"]) != cas_pr_ev0))

	# --- j) Fase 8: Inteligencia Artificial autonoma (6 meses en vivo) + Guardar/Cargar partidas + Autoguardado ---
	GameState.ai_sys.enabled = true
	var ai_cas_tr0 := float(GameState.countries["CAS"]["treasury"])
	GameClock.advance_days(185)
	await _frames(4)
	var aist: Dictionary = GameState.ai_stats
	var ai_econ_acts := int(aist.get("buildings", 0)) + int(aist.get("advisors", 0)) + int(aist.get("recruits", 0)) + int(aist.get("merchants", 0)) + int(aist.get("ships", 0))
	var ai_dip_acts := int(aist.get("diplomacy", 0)) + int(aist.get("wars", 0)) + int(aist.get("peaces", 0))
	var ai_mil_acts := int(aist.get("moves", 0)) + int(aist.get("naval_moves", 0))
	_check("IA ejecuto acciones autonomas economicas/comerciales en 6 meses (%d)" % ai_econ_acts, ai_econ_acts > 0)
	_check("IA ejecuto acciones autonomas diplomaticas en 6 meses (%d)" % ai_dip_acts, ai_dip_acts > 0)
	_check("IA ejecuto movimientos militares/navales autonomos (%d)" % ai_mil_acts, ai_mil_acts > 0)
	_check("IA opera con tesoro real (CAS %.1f -> %.1f) sin alterar oro ∞ jugador" % [ai_cas_tr0, float(GameState.countries["CAS"]["treasury"])],
			float(GameState.countries["CAS"]["treasury"]) != ai_cas_tr0 and GameState.get_treasury_display("SWE") == "∞")

	# Autoguardado anual automatico verificado en disco
	_check("autoguardado anual generado en user://saves/", FileAccess.file_exists(GameState.save_sys.slot_path("autosave")))

	# Capturar snapshot completo antes de guardar
	var snap_date := GameClock.format_date()
	var snap_cas_tr := float(GameState.countries["CAS"]["treasury"])
	var snap_gov := GameState.tech_sys.get_tech_level(GameState, "SWE", "government")
	var snap_armies := GameState.armies.size()
	var snap_fleets := GameState.fleets.size()
	var snap_wars := GameState.wars.size()
	var snap_cot_v := float(GameState.cots[cot_pid]["value"])
	var snap_ti_ok := GameState.colonial_sys.is_discovered(GameState, "SWE", 1563)
	var snap_swe_p := (GameState.countries["SWE"]["provinces"] as Array).size()

	var sv_r: Dictionary = GameState.save_sys.save_game(GameState, "smoke_slot")
	_check("SaveSystem guardo partida completa (%d KB)" % maxi(1, int(sv_r.get("bytes", 0)) / 1024),
			bool(sv_r["ok"]) and FileAccess.file_exists(GameState.save_sys.slot_path("smoke_slot")))

	# Abrir MenuSavePanel desde boton ≡ del HUD
	main._hide_all_bottom_panels()
	top_hud.menu_btn.pressed.emit()
	await _frames(4)
	_check("MenuSavePanel visible al tocar ≡ y reloj pausado", menu_save_panel.visible and GameClock.paused)
	menu_save_panel.hide_panel()

	# Volver al selector de pais (reset limpio a 1399) y verificar boton Cargar partida
	GameState.return_to_country_select()
	await _frames(3)
	_check("volver a COUNTRY_SELECT limpia estado y muestra Cargar partida",
			GameState.mode == GameState.Mode.COUNTRY_SELECT and GameClock.year == 1399 and top_hud.select_load_btn.visible)

	# Cargar smoke_slot desde disco en limpio y verificar restauracion integra
	var ld_r: Dictionary = GameState.save_sys.load_game(GameState, "smoke_slot")
	await _frames(4)
	_check("SaveSystem cargo partida desde disco sin errores", bool(ld_r["ok"]) and GameState.mode == GameState.Mode.PLAYING)
	_check("fecha y pais restaurados (%s, %s, oro ∞)" % [GameClock.format_date(), GameState.player_tag],
			GameClock.format_date() == snap_date and GameState.player_tag == "SWE" and GameState.get_treasury_display("SWE") == "∞")
	_check("saldo real IA restaurado (CAS %.1f == %.1f)" % [float(GameState.countries["CAS"]["treasury"]), snap_cas_tr],
			absf(float(GameState.countries["CAS"]["treasury"]) - snap_cas_tr) < 0.05)
	_check("tecnologias, ejercitos, flotas y guerras restaurados (%d/%d/%d/%d)" % [
			GameState.tech_sys.get_tech_level(GameState, "SWE", "government"), GameState.armies.size(), GameState.fleets.size(), GameState.wars.size()],
			GameState.tech_sys.get_tech_level(GameState, "SWE", "government") == snap_gov
			and GameState.armies.size() == snap_armies and GameState.fleets.size() == snap_fleets and GameState.wars.size() == snap_wars)
	_check("CoT, provincias SWE y Terra Incognita restaurados en shader",
			absf(float(GameState.cots[cot_pid]["value"]) - snap_cot_v) < 0.5
			and (GameState.countries["SWE"]["provinces"] as Array).size() == snap_swe_p
			and GameState.colonial_sys.is_discovered(GameState, "SWE", 1563) == snap_ti_ok
			and map.ti_image.get_pixel(1563 % 256, 1563 / 256).a > 0.5)
	GameState.save_sys.delete_save("smoke_slot")

	# --- k) Fase 9: AudioSystem, WarPeacePanel extra, modos de mapa, boton Atras y pausa en segundo plano ---
	_check("AudioSystem cargo musica y SFX desde res://audio/ (%d mus, %d sfx)" % [
			AudioSystem.get_loaded_music_count(), AudioSystem.get_loaded_sfx_count()],
			AudioSystem.get_loaded_music_count() >= 5 and AudioSystem.get_loaded_sfx_count() >= 14)
	AudioSystem.set_music_volume(0.55)
	AudioSystem.set_sfx_volume(0.75)
	AudioSystem.set_muted(false)
	AudioSystem.music_volume = 0.0
	AudioSystem.load_settings()
	_check("AudioSystem persiste volumenes en user://settings.cfg (%.2f/%.2f)" % [AudioSystem.music_volume, AudioSystem.sfx_volume],
			FileAccess.file_exists(AudioSystem.SETTINGS_PATH) and absf(AudioSystem.music_volume - 0.55) < 0.02 and absf(AudioSystem.sfx_volume - 0.75) < 0.02)

	# Nuevos botones de WarPeacePanel (Liberar vasallo y Ofrecer oro)
	_check("WarPeacePanel incluye botones Liberar vasallo y Ofrecer oro",
			war_peace_panel.release_vassal_btn != null and war_peace_panel.offer_ducats_btn != null)
	war_peace_panel._offer_ducats = 0
	war_peace_panel.offer_ducats_btn.pressed.emit()
	_check("boton Ofrecer oro actualiza offer_ducats en terminos de paz (%d)" % int(war_peace_panel._current_terms()["offer_ducats"]),
			int(war_peace_panel._current_terms()["offer_ducats"]) == 25)

	# 4 Modos de mapa base (Politico, Religioso, Diplomatico, Comercial)
	var px_pol: Color = map.lut_image.get_pixel(1 % 256, 1 / 256)
	map_mode_bar.mode_btns[1].pressed.emit()
	await _frames(2)
	var px_rel: Color = map.lut_image.get_pixel(1 % 256, 1 / 256)
	map_mode_bar.mode_btns[2].pressed.emit()
	await _frames(2)
	var px_dip: Color = map.lut_image.get_pixel(1 % 256, 1 / 256)
	map_mode_bar.mode_btns[3].pressed.emit()
	await _frames(2)
	var px_trd: Color = map.lut_image.get_pixel(45 % 256, 45 / 256)
	var icons_ok: bool = map_mode_bar.mode_btns.size() == 5
	for button: Button in map_mode_bar.mode_btns:
		icons_ok = icons_ok and button.icon != null
	_check("Cinco modos de mapa con iconos cargados", icons_ok)
	var modes_bounds: Rect2 = map_mode_bar.get_global_rect()
	_check("Barra de mapa dentro del viewport y separada de pausa y alertas",
			get_viewport().get_visible_rect().encloses(modes_bounds)
			and not modes_bounds.intersects(main.pause_banner.get_global_rect())
			and not modes_bounds.intersects(main.alert_bar.row.get_global_rect()))
	if icons_ok:
		map_mode_bar.mode_btns[4].pressed.emit()
		await _frames(2)
		_check("Terreno neutro, relieve activo en tierra, agua y copias", map.map_mode == 4
				and map.lut_image.get_pixel(1, 0) == Color("8a924c")
				and map.terrain_mat.get_shader_parameter("terrain_mode") == 1.0
				and map.water_mat.get_shader_parameter("terrain_mode") == 1.0
				and map.ocean_mat.get_shader_parameter("terrain_mode") == 1.0)
	map_mode_bar.mode_btns[0].pressed.emit()
	await _frames(2)
	_check("4 modos de mapa base (Politico/Religioso/Diplomatico/Comercial) actualizan shader",
			map.terrain_mat.get_shader_parameter("terrain_mode") == 0.0 and px_rel != px_pol and px_dip != px_rel and px_trd.r > 0.8 and px_trd.g > 0.6)

	# Boton Atras de Android (resolver evento organico si existiera, luego cierra panel abierto y abre menu pausa)
	if not GameState.pending_player_event.is_empty():
		GameState.event_sys.resolve_player_event(GameState, 0)
		await _frames(2)
	panel.show_province(1)
	await _frames(2)
	main.handle_back_request()
	await _frames(2)
	var closed_ok: bool = not panel.visible and not menu_save_panel.visible
	main.handle_back_request()
	await _frames(2)
	var opened_menu_ok: bool = menu_save_panel.visible and GameClock.paused
	_check("boton Atras Android cierra paneles y luego abre menu de pausa", closed_ok and opened_menu_ok)

	# Pausa automatica en segundo plano (NOTIFICATION_APPLICATION_PAUSED)
	GameClock.set_paused(false)
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var paused_bg: bool = GameClock.paused
	main._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check("app en segundo plano pausa reloj y audio automaticamente", paused_bg)

	# --- l) Pasada Visual 1: Mapa 3D Remastered, shaders, texturas, raycast 3D, alturas y nombres de paises ---
	_check("shaders 3D terreno y agua cargados en gl_compatibility (%d chunks)" % map.chunk_count,
			map.terrain_mat != null and map.terrain_mat.shader != null
			and map.water_mat != null and map.water_mat.shader != null and map.chunk_count == 32)
	var h_alps: float = map.get_terrain_height_px(GameData.province_centroid(73)) # Tirol / Alpes
	var h_sea: float = map.get_terrain_height_px(GameData.province_centroid(1563)) # Mar abierto
	_check("texturas map3d cargadas (Alpes y=%.2f > Mar y=%.2f)" % [h_alps, h_sea],
			map.assets_loaded_ok and map.hm_width == 1872 and map.hm_height == 720
			and h_alps > 1.2 and h_sea < 0.05)

	# Pitch dinamico de camara 3D (cenital al alejar, inclinado al acercar)
	cam.focus_map_px(Vector2(2925.0, 588.0), 0.65)
	await _frames(2)
	var pitch_far: float = cam.get_pitch_degrees()
	cam.focus_map_px(Vector2(2925.0, 588.0), 3.4)
	await _frames(2)
	var pitch_near: float = cam.get_pitch_degrees()
	_check("camara 3D pitch dinamico (lejos %.1f° -> cerca %.1f°)" % [pitch_far, pitch_near],
			pitch_far < -75.0 and pitch_near > -52.0 and pitch_near > pitch_far + 25.0)

	# Raycast 3D preciso en provincias pequenas europeas (Venecia 112, Milan 104, Berna 165, Roma 118)
	var ray_ok := true
	var ray_tested: Array[String] = []
	for test_pid in [112, 104, 165, 118]:
		var tc := GameData.province_centroid(test_pid)
		cam.focus_map_px(tc, 3.2)
		await _frames(2)
		var tsp := _find_province_screen_pos(map, cam, test_pid, tc)
		var picked: int = map.pick_screen(cam, tsp)
		ray_tested.append("%d->%d" % [test_pid, picked])
		if picked != test_pid:
			ray_ok = false
	_check("raycast 3D exacto en provincias pequenas europeas (%s)" % ", ".join(ray_tested), ray_ok)

	# Proyeccion de altura 3D de ejercitos y flotas sobre el terreno
	var any_aid := int(GameState.armies.keys()[0]) if not GameState.armies.is_empty() else -1
	var any_fid := int(GameState.fleets.keys()[0]) if not GameState.fleets.is_empty() else -1
	var army_wpos: Vector3 = army_layer.get_army_world_pos(any_aid)
	var army_ground: float = map.get_terrain_height_world(army_wpos.x, army_wpos.z)
	var fleet_wpos: Vector3 = army_layer.get_fleet_world_pos(any_fid)
	_check("ejercitos y flotas apoyados sobre altura real del terreno 3D (y=%.2f vs %.2f)" % [army_wpos.y, army_ground],
			any_aid > 0 and any_fid > 0 and absf(army_wpos.y - army_ground) < 0.15 and absf(fleet_wpos.y - (-0.05)) < 0.15)

	# Nombres de paises sobre el mapa 3D y actualizacion automatica al cambiar propiedad de provincia
	var clabels: Node3D = map.country_labels
	var lbl_count: int = clabels.get_label_count()
	var swe_lbl_before: Dictionary = clabels.get_label_info("SWE")
	var swe_n0: int = int(swe_lbl_before.get("prov_count", 0))
	var swe_c0: Vector2 = swe_lbl_before.get("center_px", Vector2.ZERO)
	# Transferir una provincia vecina terrestre a SWE y comprobar actualizacion inmediata del nombre
	var border_pid := -1
	for sp_v in GameState.countries["SWE"]["provinces"]:
		for nb in GameData.get_land_neighbors(int(sp_v)):
			var nb_own := str(GameState.provinces[nb].get("owner", ""))
			if nb_own != "SWE" and nb_own != "" and GameState.colonial_sys.is_discovered(GameState, "SWE", nb):
				border_pid = nb
				break
		if border_pid > 0:
			break
	if border_pid > 0:
		GameState.provinces[border_pid]["owner"] = "SWE"
		GameState.provinces[border_pid]["controller"] = "SWE"
		map.refresh_owner(border_pid)
		await _frames(3)
	var swe_lbl_after: Dictionary = clabels.get_label_info("SWE")
	var swe_n1: int = int(swe_lbl_after.get("prov_count", 0))
	var swe_c1: Vector2 = swe_lbl_after.get("center_px", Vector2.ZERO)
	_check("nombres de paises 3D creados (%d) y actualizados al cambiar fronteras (%d -> %d provs)" % [lbl_count, swe_n0, swe_n1],
			lbl_count >= 50 and border_pid > 0 and swe_n1 == swe_n0 + 1 and swe_c1.distance_to(swe_c0) > 0.1)

	# --- m) Pasada Visual 2: Interfaz clasica de PC (eu3_theme.tres + gfx/interface/ en res://assets/ui_pc/) ---
	var ui_theme := UIAssets.get_theme()
	_check("tema global eu3_theme.tres cargado con variaciones ParchmentPanel/EventPanel/TopBarPanel",
			ui_theme != null
			and ui_theme.has_stylebox("panel", "ParchmentPanel")
			and ui_theme.has_stylebox("panel", "EventPanel")
			and ui_theme.has_stylebox("panel", "TopBarPanel")
			and ui_theme.has_stylebox("normal", "DarkButton"))
	_check("assets clave de res://assets/ui_pc/ cargados (escudos, iconos, religiones, bienes, edificios, ideas, consejeros, terrenos)",
			UIAssets.ui_tex("shield_large_frame.png") != null
			and UIAssets.ui_tex("event_scroll_bg.png") != null
			and UIAssets.icon("gold") != null
			and UIAssets.icon("prestige") != null
			and UIAssets.religion_icon("catholic") != null
			and UIAssets.good_icon("wine") != null
			and UIAssets.building_icon("temple") != null
			and UIAssets.idea_icon("military_drill") != null
			and UIAssets.advisor_icon("statesman") != null
			and UIAssets.terrain_banner("mountain") != null)
	_check("HUD superior PC muestra escudo, estabilidad, prestigio, infamia y oro ∞",
			top_hud.theme_type_variation == &"TopBarPanel"
			and top_hud.flag_rect.texture != null
			and top_hud.stability_label.text != ""
			and top_hud.prestige_label.text != ""
			and top_hud.infamy_label.text != ""
			and top_hud.treasury_label.text.contains("∞"))
	panel.show_province(1)
	await _frames(3)
	_check("ProvincePanel aplica cabecera de terreno e iconos reales de religion y bien comercial",
			panel.visible and panel.terrain_rect.texture != null
			and panel.religion_icon_rect.texture != null and panel.good_icon_rect.texture != null)
	panel.hide_panel()
	_check("paneles Country, WarPeace, EventPopup y MenuSave usan variaciones de tema EU3",
			country_panel.theme_type_variation == &"ParchmentPanel"
			and war_peace_panel.theme_type_variation == &"ParchmentPanel"
			and event_popup.theme_type_variation == &"EventPanel"
			and menu_save_panel.theme_type_variation == &"ParchmentPanel")

	# --- n) Pasada Visual 3: Modelos 3D de ejercitos, flotas, ciudades/fortalezas/bosques MultiMesh y seleccion 3D ---
	var w3d: MapWorld3D = map.world_3d
	var u3d: Units3D = map.units_3d
	_check("MapWorld3D instancia ciudades/fortalezas, capitales, puertos, bosques MultiMesh y sellos CoT (%d/%d/%d/%d/%d)" % [
			w3d.fort_instance_count, w3d.capital_instance_count, w3d.port_instance_count, w3d.tree_instance_count, w3d.get_cot_3d_count()],
			w3d.forts_mm is MultiMeshInstance3D and w3d.capitals_mm is MultiMeshInstance3D
			and w3d.fort_instance_count > 50 and w3d.capital_instance_count > 20
			and w3d.port_instance_count > 50 and w3d.tree_instance_count > 100
			and w3d.forest_chunks[0].visibility_range_end > 50.0 and w3d.get_cot_3d_count() >= 5)
	_check("Units3D instancia modelos ArmyModel3D (%d) y FleetModel3D (%d) sobre el terreno" % [
			u3d.get_army_model_count(), u3d.get_fleet_model_count()],
			u3d.get_army_model_count() >= 50 and u3d.get_fleet_model_count() >= 20)

	# Seleccion tactil de unidad 3D propia activa anillo luminoso en el suelo sin romper seleccion de provincia
	var p_army_id := -1
	for aid_v in GameState.armies:
		var a_d: Dictionary = GameState.armies[aid_v]
		if str(a_d.get("owner", "")) == "SWE" and int(a_d.get("embarked_fleet_id", -1)) <= 0 and int(a_d.get("in_battle_province", -1)) <= 0:
			p_army_id = int(aid_v)
			break
	var ring_ok := false
	if p_army_id > 0:
		var amodel: ArmyModel3D = u3d.get_army_model(p_army_id)
		var shield: ShaderMaterial = amodel.arm_l_mi.get_surface_override_material(0) as ShaderMaterial
		_check("Escudo con bandera nacional y acero pulido", shield != null
				and shield.get_shader_parameter("flag_tex") == UIAssets.load_flag_tex("SWE")
				and is_equal_approx(amodel._steel_mat.metallic, 0.72)
				and is_equal_approx(amodel._steel_mat.roughness, 0.28))
		var apx: Vector2 = GameState.armies[p_army_id].get("visual_pos", GameData.province_centroid(int(GameState.armies[p_army_id]["province_id"])))
		cam.focus_map_px(apx, 3.0)
		main._hide_all_bottom_panels()
		main._deselect()
		await _frames(4)
		var body_sp: Vector2 = cam.unproject_position(amodel.position + Vector3(0.0, 0.95, 0.0))
		_touch(0, body_sp, true)
		await _frames(2)
		_touch(0, body_sp, false)
		await _frames(4)
		ring_ok = (main.selected_army_id == p_army_id and amodel.select_ring.visible)
		main._deselect()
	_check("seleccion tactil sobre ArmyModel3D activa anillo luminoso 3D", ring_ok)

	# --- o) Paquete de Autenticidad EU3 Clasico (BattleWindow, SiegeWindow, Outliner, Minimapa, Alertas, EventLog, HRE, Papado, Nieve, Loading, Ledger) ---
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var event_log_ui: PanelContainer = main.get_node("UI/EventLogPanel")
	var hre_ui: PanelContainer = main.get_node("UI/HREPanel")
	var papacy_ui: PanelContainer = main.get_node("UI/PapacyPanel")
	var ledger_ui: PanelContainer = main.get_node("UI/LedgerPanel")
	var notice_ui: PanelContainer = main.get_node("UI/IconicNoticePanel")
	var load_ui: Control = main.get_node("UI/LoadingScreen")

	# 1) Pantallas de carga originales en res://assets/loading/
	var load_cnt := 0
	for li in range(1, 6):
		if UIAssets.loading_tex(li) != null:
			load_cnt += 1
	load_ui.show_splash(2, "Prueba de carga", 0.0)
	var load_ok: bool = (load_cnt == 5 and load_ui.visible and load_ui.painting_rect.texture != null)
	load_ui.hide_overlay()
	_check("pantallas de carga originales cargadas desde res://assets/loading/ (%d/5)" % load_cnt, load_ok)

	# 2) Nieve invernal estacional (0.0 en verano/julio -> 1.0 en enero) y desgaste invernal
	var saved_m_win: int = GameClock.month
	map._update_winter_season(7)
	await _frames(1)
	var wf_jul: float = map.get_winter_factor()
	GameClock.set_state(1409, 1, 15, GameClock.total_days + 195, GameClock.speed, true)
	map._update_winter_season(1)
	await _frames(2)
	var wf_jan: float = map.get_winter_factor()
	var win_sev_swe: float = GameState.siege_sys.get_winter_severity(1)
	map._update_winter_season(7)
	GameClock.set_state(1408, saved_m_win, 4, GameClock.total_days - 195, GameClock.speed, true)
	_check("nieve invernal limpia por mes (Jul=%.2f -> Ene=%.2f, sev. Estocolmo=%.2f)" % [wf_jul, wf_jan, win_sev_swe],
			wf_jul < 0.01 and wf_jan >= 0.95 and win_sev_swe >= 0.70 and map.get_winter_factor() < 0.01)
	map._update_winter_season(saved_m_win)

	# 3) Minimapa interactivo mueve la Camera3D al tocar coordenadas
	var cam_before_mm: Vector2 = cam.target_px
	minimap.jump_to_uv(Vector2(0.45, 0.35))
	await _frames(2)
	var cam_after_mm: Vector2 = cam.target_px
	_check("minimapa interactivo desplaza Camera3D al tocar (%.0f -> %.0f)" % [cam_before_mm.x, cam_after_mm.x],
			cam_after_mm.distance_to(cam_before_mm) > 30.0)

	# 4) Outliner desplegable con ejercitos/flotas propios
	outliner.set_expanded(true)
	await _frames(2)
	var out_items: int = outliner.get_item_count()
	outliner.set_expanded(false)
	_check("Outliner derecho agrupa unidades/flotas propias y se pliega (%d elementos)" % out_items,
			out_items >= 2 and not outliner.expanded)

	# 5) Banderas de alerta superiores y accion directa
	GameState.countries["SWE"]["stability"] = -1
	alert_bar.refresh_alerts()
	await _frames(2)
	var akeys: Array[String] = alert_bar.get_active_alert_keys()
	var triggered_al: bool = alert_bar.trigger_alert_by_key("low_stab")
	await _frames(2)
	var al_opened_country: bool = country_panel.visible
	country_panel.hide_panel()
	GameState.countries["SWE"]["stability"] = 2
	alert_bar.refresh_alerts()
	_check("banderas de alerta detectan estado activo (%s) y abren su panel" % ", ".join(akeys),
			"low_stab" in akeys and triggered_al and al_opened_country)

	# 6) Registro de sucesos colapsable (inicia cerrado, guarda entradas fechadas)
	GameState.authenticity_sys.add_log(GameState, "test", "Registro de prueba verificado.", 1)
	var log_closed_def: bool = not event_log_ui.expanded
	event_log_ui.set_expanded(true)
	await _frames(2)
	var log_entries: int = GameState.authenticity_sys.event_log.size()
	event_log_ui.set_expanded(false)
	_check("registro de sucesos colapsable (cerrado por defecto, %d entradas)" % log_entries,
			log_closed_def and log_entries >= 1)

	# 7) Sacro Imperio Romano (HREPanel) con Emperador, 7 Electores y miembros
	hre_ui.show_panel()
	await _frames(2)
	var hre_snap: Dictionary = GameState.authenticity_sys.get_hre_snapshot(GameState)
	var hre_ok: bool = (hre_ui.visible and str(hre_snap["emperor"]) != ""
			and (hre_snap["electors"] as Array).size() >= 6 and int(hre_snap["member_count"]) >= 20)
	hre_ui.hide_panel()
	_check("HREPanel muestra Emperador (%s), %d electores y %d miembros" % [
			str(hre_snap["emperor"]), (hre_snap["electors"] as Array).size(), int(hre_snap["member_count"])], hre_ok)

	# 8) Curia Papal (PapacyPanel) con Controlador Papal, 15 Cardenales y soborno con oro ∞ jugador
	papacy_ui.show_panel()
	await _frames(2)
	var pap_snap: Dictionary = GameState.authenticity_sys.get_papacy_snapshot(GameState)
	var bribe_ok := false
	for ci in (pap_snap["cardinals"] as Array).size():
		if str(pap_snap["cardinals"][ci]["controller_tag"]) != "SWE":
			var br := GameState.authenticity_sys.bribe_cardinal(GameState, "SWE", ci)
			bribe_ok = bool(br.get("ok", false))
			break
	var pap_ok: bool = (papacy_ui.visible and (pap_snap["cardinals"] as Array).size() == 15
			and bribe_ok and GameState.get_treasury_display("SWE") == "∞")
	papacy_ui.hide_panel()
	_check("PapacyPanel muestra Curia (15 cardenales, ctrl=%s) y soborno conserva oro ∞" % str(pap_snap["controller"]), pap_ok)

	# 9) Libro de Estadisticas (LedgerPanel) con 5 pestanas funcionales
	ledger_ui.show_panel(0)
	await _frames(1)
	var led_tabs_ok := true
	for ti in 5:
		ledger_ui.show_tab(ti)
		await _frames(1)
		if ledger_ui.rows_box.get_child_count() == 0:
			led_tabs_ok = false
	ledger_ui.hide_panel()
	_check("LedgerPanel renderiza las 5 pestanas (Economia/Ejercitos/Flotas/Religiones/Guerras)", led_tabs_ok)

	# 10) BattleWindow (dados 0-9 + generales) y SiegeWindow (estado + boton Asaltar)
	var bw_ok := false
	var sw_ok := false
	var test_bpid := 1
	var t_swe := GameState.army_sys.create_army(GameState, "SWE", test_bpid, 2, 1, "western")
	var t_reb := GameState.army_sys.create_army(GameState, "REB", test_bpid, 2, 0, "western")
	if t_swe > 0 and t_reb > 0:
		GameState.combat_sys.check_province_combat(GameState, test_bpid, t_reb)
		if GameState.battles.has(test_bpid):
			battle_panel.show_battle(test_bpid)
			await _frames(2)
			var bsnap := GameState.combat_sys.get_battle_snapshot(GameState, test_bpid)
			var ad := int(bsnap.get("attacker_dice", -1))
			var dd := int(bsnap.get("defender_dice", -1))
			bw_ok = (battle_panel.visible and ad >= 0 and ad <= 9 and dd >= 0 and dd <= 9
					and battle_panel.atk_gen_label.text != "" and battle_panel.atk_dice_label.text == str(ad))
			battle_panel.hide_panel()
			GameState.battles.erase(test_bpid)
		GameState.armies.erase(t_swe)
		GameState.armies.erase(t_reb)
	# Verificar SiegeWindow con boton Asaltar sobre fortaleza activa
	var test_spid := 2
	GameState.sieges[test_spid] = {
		"province_id": test_spid, "besieger_tag": "SWE", "defender_tag": "NOR",
		"fort_level": 1, "garrison": 1000, "max_garrison": 1000, "progress": 3,
		"breach": true, "day_in_cycle": 12, "cycle_days": 30, "total_days": 42,
		"last_roll": 7, "last_event": "¡Brecha en murallas! (+2)", "assaulting": false, "stalled": false,
	}
	siege_panel.show_siege(test_spid)
	await _frames(2)
	siege_panel.assault_btn.pressed.emit()
	await _frames(2)
	sw_ok = (siege_panel.visible and bool(GameState.sieges[test_spid].get("assaulting", false))
			and siege_panel.condition_label.text != "")
	siege_panel.hide_panel()
	GameState.sieges.erase(test_spid)
	_check("BattleWindow (dados 0-9, generales) y SiegeWindow (estados, Asaltar) operativos", bw_ok and sw_ok)

	# 11) Aviso iconico de muerte del monarca / Consejo de Regencia
	GameState.authenticity_sys.trigger_monarch_death(GameState, "SWE", true)
	await _frames(2)
	var notice_ok: bool = notice_ui.visible and notice_ui.title_lbl.text.contains("Regencia")
	notice_ui.visible = false
	_check("aviso iconico de muerte del monarca / Consejo de Regencia visible", notice_ok)

	# --- p) Bloque 1: Diplomacia Paradox y Sistema Dinastico Sincronizado ---
	# 1) Datos historicos reales de history/diplomacy/ cargados en diplomacy_history.json
	var dh: Dictionary = GameData.diplomacy_history
	_check("Bloque 1: diplomacy_history.json cargado con tratados y gobiernos reales",
			not dh.is_empty()
			and (dh.get("unions", []) as Array).size() >= 6
			and (dh.get("alliances", []) as Array).size() >= 15
			and (dh.get("governments", {}) as Dictionary).has("feudal_monarchy")
			and (dh.get("governments", {}) as Dictionary).has("merchant_republic"))

	# 2) Reglas de Matrimonio Real (republicas bloqueadas, monarquias compatibles permitidas, ruptura -1 Estab)
	# Si la IA proactiva ya sello RM CAS-POR durante los 6 meses previos, limpiarlo para probar la mecanica limpia
	GameState.royal_marriages.erase(dip.pair_key("CAS", "POR"))
	GameState.royal_marriage_origins.erase(dip.pair_key("CAS", "POR"))
	var rm_rep: Dictionary = dip.can_royal_marriage(GameState, "CAS", "VEN")
	var rm_ok_chk: Dictionary = dip.can_royal_marriage(GameState, "CAS", "POR")
	var rm_diff_rel: Dictionary = dip.can_royal_marriage(GameState, "CAS", "MOR")
	_check("Bloque 1: reglas RM base (republica/otra religion bloqueadas, monarquia compatible OK)",
			not bool(rm_rep["ok"]) and not bool(rm_diff_rel["ok"]) and bool(rm_ok_chk["ok"]))
	GameState.countries["CAS"]["diplomats"] = 5.0
	dip.set_relation(GameState, "CAS", "POR", 100)
	var rm_res: Dictionary = dip.offer_royal_marriage(GameState, "CAS", "POR", true)
	var stab_before_brk: int = int(GameState.countries["CAS"].get("stability", 0))
	if stab_before_brk <= -3:
		ts.change_stability(GameState, "CAS", 2)
		stab_before_brk = int(GameState.countries["CAS"].get("stability", 0))
	var brk_rm: Dictionary = dip.break_royal_marriage(GameState, "CAS", "POR", true)
	_check("Bloque 1: Matrimonio Real acordado y ruptura aplica -1 Estabilidad",
			bool(rm_res["ok"]) and bool(brk_rm["ok"])
			and not dip.has_royal_marriage(GameState, "CAS", "POR")
			and int(GameState.countries["CAS"].get("stability", 0)) == stab_before_brk - 1)

	# 3) Union Personal: monarca compartido, bloqueo de guerras externas, auto-llamado, ruptura (<0) y Herencia directa con nucleos
	var pu_ok_create: bool = dip.create_personal_union(GameState, "CAS", "NAV", false) if GameState.countries.has("NAV") and not (GameState.countries["NAV"].get("provinces", []) as Array).is_empty() else false
	var pu_junior: String = "NAV"
	if not pu_ok_create:
		for cand_j in ["POR", "BRI", "SAV", "LOR", "MLO"]:
			if GameState.countries.has(cand_j) and not (GameState.countries[cand_j].get("provinces", []) as Array).is_empty():
				pu_junior = cand_j
				pu_ok_create = dip.create_personal_union(GameState, "CAS", pu_junior, false)
				break
	var shared_mon_ok: bool = pu_ok_create and str(GameState.authenticity_sys.monarchs.get("CAS", {}).get("name", "")) == str(GameState.authenticity_sys.monarchs.get(pu_junior, {}).get("name", ""))
	var junior_blocked_ext: bool = pu_ok_create and (not GameState.declare_war(pu_junior, "SCO", false))
	_check("Bloque 1: Union Personal comparte monarca y bloquea guerras externas del socio menor",
			pu_ok_create and shared_mon_ok and junior_blocked_ext)

	# Muerte del monarca con relacion < 0 rompe la Union Personal
	dip.set_relation(GameState, "CAS", pu_junior, -40)
	var d_brk: Dictionary = GameState.authenticity_sys.trigger_monarch_death(GameState, "CAS", false, "break_union")
	var pu_broken_ok: bool = not dip.is_senior_union_with(GameState, "CAS", pu_junior)
	_check("Bloque 1: muerte de monarca con relacion < 0 disuelve Union Personal", pu_broken_ok and str((d_brk.get("dynastic", {}) as Dictionary).get("outcome", "")) == "union_broken")

	# Herencia directa de PU con nucleos en provincias heredadas
	var inh_provs_before: Array = (GameState.countries[pu_junior].get("provinces", []) as Array).duplicate()
	var inh_pid0: int = int(inh_provs_before[0]) if not inh_provs_before.is_empty() else -1
	dip.create_personal_union(GameState, "CAS", pu_junior, false)
	dip.set_relation(GameState, "CAS", pu_junior, 195)
	GameState.countries["CAS"]["prestige"] = 50.0
	var d_inh: Dictionary = GameState.authenticity_sys.trigger_monarch_death(GameState, "CAS", false, "inherit")
	var inh_cores_ok: bool = inh_pid0 > 0 and str(GameState.provinces[inh_pid0].get("owner", "")) == "CAS" and ("CAS" in (GameState.provinces[inh_pid0].get("cores", []) as Array))
	_check("Bloque 1: Herencia directa anexa socio menor con nucleos legitimos",
			str((d_inh.get("dynastic", {}) as Dictionary).get("outcome", "")) == "inheritance" and inh_cores_ok)

	# 4) Guerra de Sucesion al morir monarca con 2 pretendientes de alto prestigio en Matrimonio Real
	var sw_target: String = ""
	for cand_t in ["SAV", "MLO", "PRO", "BRI", "LOR", "BAD", "WUR", "HES"]:
		if GameState.countries.has(cand_t) and not (GameState.countries[cand_t].get("provinces", []) as Array).is_empty() \
				and dip.is_monarchy(GameState, cand_t) and not dip.is_lesser_in_union(GameState, cand_t):
			sw_target = cand_t
			break
	var sw_ok_flag: bool = false
	if sw_target != "":
		GameState.countries["FRA"]["prestige"] = 40.0
		GameState.countries["HAB"]["prestige"] = 35.0
		GameState.royal_marriages[dip.pair_key("FRA", sw_target)] = true
		GameState.royal_marriages[dip.pair_key("HAB", sw_target)] = true
		var d_sw: Dictionary = GameState.authenticity_sys.trigger_monarch_death(GameState, sw_target, true, "succession_war", ["FRA", "HAB"])
		var sw_info: Dictionary = (d_sw.get("dynastic", {}) as Dictionary).get("succession_war", {})
		sw_ok_flag = str((d_sw.get("dynastic", {}) as Dictionary).get("outcome", "")) == "succession_war" \
				and bool(sw_info.get("started", false)) and GameState.are_at_war("HAB", "FRA")
	_check("Bloque 1: Guerra de Sucesion disparada entre dos pretendientes con Matrimonio Real", sw_ok_flag)

	# 5) Indicador Paradox (Imposible..Muy probable), Anexion Diplomatica (10+ anos y rel>=190), Acuerdo/Embargo y Confirmacion de Guerra
	var ev_imp: Dictionary = dip.evaluate_action_acceptance(GameState, "SWE", "MOR", "royal_marriage")
	dip.set_relation(GameState, "SWE", dip_target, 180)
	var ev_vl: Dictionary = dip.evaluate_action_acceptance(GameState, "SWE", dip_target, "trade_agreement")
	var ta_res: Dictionary = dip.propose_trade_agreement(GameState, "SWE", dip_target, false)
	var emb_res: Dictionary = dip.trade_embargo(GameState, "SWE", "MOR", false)
	var emb_cb: String = dip.get_casus_belli(GameState, "MOR", "SWE")
	_check("Bloque 1: indicador Paradox, Acuerdo Comercial y Embargo (con CB) operativos",
			str(ev_imp["label"]) == "Imposible"
			and str(ev_vl["label"]) in ["Probable", "Muy probable"]
			and bool(ta_res["ok"]) and dip.has_trade_agreement(GameState, "SWE", dip_target)
			and bool(emb_res["ok"]) and dip.has_trade_embargo(GameState, "SWE", "MOR") and emb_cb != "")

	# Anexion diplomatica de vasallo (requiere 10+ anos y rel >= 190)
	var da_vas: String = "SIL" if GameState.countries.has("SIL") and not (GameState.countries["SIL"].get("provinces", []) as Array).is_empty() else ""
	var da_ok: bool = false
	if da_vas != "":
		GameState.vassals[da_vas] = "BOH"
		GameState.vassal_since[da_vas] = GameClock.total_days - 4000
		# Asegurar paz temporal de BOH/SIL para probar anexion diplomatica limpia
		var saved_wars_da: Array = []
		for w_i in range(GameState.wars.size() - 1, -1, -1):
			var ww: Dictionary = GameState.wars[w_i]
			if ("BOH" in (ww["attackers"] as Array)) or ("BOH" in (ww["defenders"] as Array)) or (da_vas in (ww["attackers"] as Array)) or (da_vas in (ww["defenders"] as Array)):
				saved_wars_da.append(ww)
				GameState.wars.remove_at(w_i)
		dip.set_relation(GameState, "BOH", da_vas, 195)
		var da_r: Dictionary = dip.diplomatic_annex(GameState, "BOH", da_vas, false)
		da_ok = bool(da_r.get("ok", false)) and (GameState.countries[da_vas].get("provinces", []) as Array).is_empty()
		for sw_w in saved_wars_da:
			GameState.wars.append(sw_w)
	_check("Bloque 1: Anexion Diplomatica tras 10+ anos y rel >= 190 integra vasallo", da_ok)

	# Confirmacion de declaracion de guerra en DiplomacyPanel muestra CB, desglose de estabilidad y aliados
	diplomacy_panel.show_country("SCO")
	await _frames(2)
	var war_prev: Dictionary = dip.preview_declare_war(GameState, "SWE", "SCO")
	diplomacy_panel._confirming_war = true
	diplomacy_panel._refresh()
	await _frames(2)
	var wc_ui_ok: bool = diplomacy_panel.war_confirm_box.visible and "Casus Belli" in diplomacy_panel.war_confirm_body.text and int(war_prev["total_stability_hit"]) <= -1
	diplomacy_panel.hide_panel()
	_check("Bloque 1: confirmacion de guerra en DiplomacyPanel muestra CB, estabilidad y aliados", wc_ui_ok)

	# 6) Sincronizacion bidireccional con EventSystem (triggers y efectos diplomaticos/dinasticos)
	var ev_trig_ok: bool = evs.evaluate_trigger(GameState, "SWE", -1, [
		{"op": "alliance_with", "val": dip_target},
		{"op": "truce_with", "val": "NOR"},
		{"op": "regency", "val": "yes"},
		{"op": "government", "val": dip.get_country_government(GameState, "SWE")},
	])
	var synth_ev := {
		"id": 999901, "type": "country", "title": "Pacto Dinástico de Prueba", "desc": "Sincronización bidireccional.",
		"options": [{
			"name": "Sellar pacto", "ai_chance": 100.0,
			"effects": [
				{"op": "create_marriage", "val": dip_target},
				{"op": "relation", "who": dip_target, "val": 15},
				{"op": "casus_belli", "val": "SCO", "reason": "Reclamación de evento"},
			],
		}],
	}
	var rel_pre_ev: int = dip.get_relation(GameState, "SWE", dip_target)
	evs.apply_option(GameState, "SWE", synth_ev, 0, -1)
	var ev_eff_ok: bool = dip.has_royal_marriage(GameState, "SWE", dip_target) \
			and dip.get_relation(GameState, "SWE", dip_target) >= rel_pre_ev \
			and dip.get_casus_belli(GameState, "SWE", "SCO") == "Reclamación de evento" \
			and evs.evaluate_trigger(GameState, "SWE", -1, [{"op": "marriage_with", "val": dip_target}, {"op": "casus_belli", "val": "SCO"}])
	_check("Bloque 1: EventSystem bidireccional evalua triggers y aplica efectos diplomaticos/dinasticos", ev_trig_ok and ev_eff_ok)
	notice_ui.visible = false

	# --- q) Bloque 2: Pulido Profundo de la IA (Tactica, Desgaste, Desembarcos, Coaliciones y Ofertas al Jugador) ---
	var ai := GameState.ai_sys
	# 1) Gestion de desgaste: dividir pila sobredimensionada en provincia con atricion
	var sp_tag: String = "CAS"
	var sp_pid: int = int(GameState.countries[sp_tag]["provinces"][0])
	var big_aid: int = GameState.army_sys.create_army(GameState, sp_tag, sp_pid, 16, 0, "western")
	var splits_0: int = int(GameState.ai_stats.get("splits", 0))
	ai._ai_manage_attrition_and_stacks(GameState, sp_tag, false)
	var splits_1: int = int(GameState.ai_stats.get("splits", 0))
	_check("Bloque 2: IA divide ejercitos sobredimensionados ante desgaste (%d -> %d)" % [splits_0, splits_1],
			big_aid > 0 and splits_1 > splits_0)

	# 2) Evaluacion tactica con terreno + prioridad de caza de rebeldes REB
	var reb_ai_tag: String = "POR"
	var reb_ai_provs: Array = GameState.countries[reb_ai_tag].get("provinces", [])
	var reb_hunt_ok: bool = false
	var rp0: int = -1
	var rp1: int = -1
	for p_a in reb_ai_provs:
		var ia: int = int(p_a)
		for nb in GameData.get_land_neighbors(ia):
			if nb in reb_ai_provs and GameState.army_sys.armies_in_province(GameState, nb, reb_ai_tag).is_empty():
				rp0 = ia
				rp1 = nb
				break
		if rp0 > 0:
			break
	if rp0 > 0 and rp1 > 0:
		var por_aid: int = GameState.army_sys.create_army(GameState, reb_ai_tag, rp0, 4, 0, "western")
		var r_aid: int = GameState.army_sys.create_army(GameState, "REB", rp1, 1, 0, "western")
		var moves_pre: int = int(GameState.ai_stats.get("moves", 0))
		ai._daily_military_step(GameState, reb_ai_tag)
		reb_hunt_ok = int(GameState.ai_stats.get("moves", 0)) > moves_pre or (GameState.armies.has(por_aid) and int(GameState.armies[por_aid].get("target_province", -1)) > 0)
		GameState.armies.erase(por_aid)
		GameState.armies.erase(r_aid)
	var mtn_pid: int = -1
	var pln_pid: int = -1
	for pid_v in GameData.provinces:
		var ipid: int = int(pid_v)
		if str(GameData.provinces[ipid].get("type", "")) != "land":
			continue
		if not GameState.army_sys.armies_in_province(GameState, ipid).is_empty():
			continue
		var td: int = GameData.get_terrain_defence(ipid)
		if td >= 2 and mtn_pid < 0:
			mtn_pid = ipid
		elif td == 0 and pln_pid < 0:
			pln_pid = ipid
		if mtn_pid > 0 and pln_pid > 0:
			break
	var odds_ok: bool = false
	if mtn_pid > 0 and pln_pid > 0:
		var mock_a: Dictionary = {"troops": 3000, "morale": 2.5, "max_morale": 2.5}
		var e1: int = GameState.army_sys.create_army(GameState, "REB", mtn_pid, 3, 0, "western")
		var e2: int = GameState.army_sys.create_army(GameState, "REB", pln_pid, 3, 0, "western")
		var om: float = ai._eval_tactical_odds(GameState, "CAS", mock_a, mtn_pid)
		var op: float = ai._eval_tactical_odds(GameState, "CAS", mock_a, pln_pid)
		odds_ok = (om < op and om < 0.85)
		GameState.armies.erase(e1)
		GameState.armies.erase(e2)
	_check("Bloque 2: IA evalua penalizacion de terreno y prioriza cazar rebeldes REB", reb_hunt_ok and odds_ok)

	# 3) Desembarco naval anfibio con transporte (ENG en isla vs MOR ultramarino)
	var nav_emb_0: int = int(GameState.ai_stats.get("naval_embarks", 0))
	var nav_land_0: int = int(GameState.ai_stats.get("naval_landings", 0))
	var eng_port: int = int(GameState.countries.get("ENG", {}).get("capital", -1))
	if eng_port <= 0 or not GameData.is_coastal(eng_port):
		for ep_v in GameState.countries.get("ENG", {}).get("provinces", []):
			if GameData.is_coastal(int(ep_v)):
				eng_port = int(ep_v)
				break
	var mor_coast: int = -1
	for mp_v in GameState.countries.get("MOR", {}).get("provinces", []):
		if GameData.is_coastal(int(mp_v)):
			mor_coast = int(mp_v)
			break
	var naval_ai_ok: bool = false
	if eng_port > 0 and mor_coast > 0:
		GameState.truces.erase(dip.pair_key("ENG", "MOR"))
		if not GameState.are_at_war("ENG", "MOR"):
			GameState.declare_war("ENG", "MOR", false, {"skip_stab_hit": true})
		var amp_aid: int = GameState.army_sys.create_army(GameState, "ENG", eng_port, 2, 0, "western")
		var amp_fid: int = GameState.next_fleet_id
		GameState.next_fleet_id += 1
		var eng_sea: int = GameData.get_sea_neighbors(eng_port)[0]
		var amp_ships: Array = [
			GameState.naval_sys.create_ship("big_ship"),
			GameState.naval_sys.create_ship("transport"),
			GameState.naval_sys.create_ship("transport"),
		]
		GameState.fleets[amp_fid] = {
			"id": amp_fid, "owner": "ENG", "province_id": eng_sea, "docked_province": eng_port,
			"ships": amp_ships, "ship_count": 3, "transport_capacity": 2, "min_speed": 6, "morale": 2.5,
			"carried_armies": [], "target_province": -1, "target_dock": -1, "travel_days_total": 0,
			"travel_days_elapsed": 0, "in_battle_province": -1, "retreating": false, "exploring": false,
			"months_at_sea": 0, "attrition_pct": 0.0, "visual_pos": GameData.province_port_pos(eng_port),
		}
		ai._ai_naval_landing_step(GameState, "ENG")
		var did_embark: bool = int(GameState.ai_stats.get("naval_embarks", 0)) > nav_emb_0
		# Localizar la flota ENG que lleva el ejercito embarcado (puede haberse fusionado con la escolta del puerto)
		var carrier_fid: int = -1
		for fid_v in GameState.fleets:
			var fl_chk: Dictionary = GameState.fleets[fid_v]
			if str(fl_chk.get("owner", "")) == "ENG" and not (fl_chk.get("carried_armies", []) as Array).is_empty():
				carrier_fid = int(fid_v)
				break
		var mor_seas := GameData.get_sea_neighbors(mor_coast)
		if did_embark and carrier_fid > 0 and not mor_seas.is_empty():
			GameState.fleets[carrier_fid]["docked_province"] = -1
			GameState.fleets[carrier_fid]["province_id"] = mor_seas[0]
			GameState.fleets[carrier_fid]["target_province"] = -1
			ai._ai_naval_landing_step(GameState, "ENG")
		naval_ai_ok = did_embark and int(GameState.ai_stats.get("naval_landings", 0)) > nav_land_0
		if GameState.fleets.has(amp_fid):
			GameState.fleets.erase(amp_fid)
		GameState.armies.erase(amp_aid)
	_check("Bloque 2: IA planifica embarque con escolta y desembarco anfibio ultramarino", naval_ai_ok)

	# 4) Reaccion defensiva ante alta infamia (badboy >= 8)
	var def_p_0: int = int(GameState.ai_stats.get("defensive_pacts", 0))
	GameState.countries["FRA"]["badboy"] = 14.0
	var fra_nbs: Array[String] = ai._get_neighbor_countries(GameState, "FRA")
	for nb_t in fra_nbs:
		if not GameState.is_player(nb_t):
			GameState.countries[nb_t]["diplomats"] = 5.0
			if ai._ai_react_to_badboy(GameState, nb_t, ai._get_neighbor_countries(GameState, nb_t)):
				break
	_check("Bloque 2: IA forma pactos/advertencias defensivas ante alta infamia (%d -> %d)" % [def_p_0, int(GameState.ai_stats.get("defensive_pacts", 0))],
			int(GameState.ai_stats.get("defensive_pacts", 0)) > def_p_0)

	# 5) Oferta diplomatica proactiva IA -> jugador + bandera AlertBar + dialogo DiploOfferPanel (Aceptar/Rechazar)
	var diplo_offer_ui: PanelContainer = main.get_node("UI/DiploOfferPanel")
	GameState.pending_ai_offers.clear()
	var offer_sender: String = "POR" if not dip.has_trade_agreement(GameState, "SWE", "POR") else "BRI"
	GameState.trade_agreements.erase(dip.pair_key("SWE", offer_sender))
	GameState.countries[offer_sender]["diplomats"] = 5.0
	var off_res: Dictionary = dip.send_offer_to_player(GameState, offer_sender, "trade_agreement")
	await _frames(2)
	var off_alert_ok: bool = "diplo_offer" in alert_bar.get_active_alert_keys()
	alert_bar.trigger_alert_by_key("diplo_offer")
	await _frames(2)
	var off_dlg_ok: bool = diplo_offer_ui.visible and not diplo_offer_ui.accept_btn.disabled
	diplo_offer_ui.accept_btn.pressed.emit()
	await _frames(2)
	var off_acc_ok: bool = not diplo_offer_ui.visible and dip.has_trade_agreement(GameState, "SWE", offer_sender)
	_check("Bloque 2: oferta proactiva IA muestra alerta, abre DiploOfferPanel y se aplica al Aceptar",
			bool(off_res.get("ok", false)) and off_alert_ok and off_dlg_ok and off_acc_ok)

	# 6) Tratado de paz logico IA-vs-IA (exigir provincia fronteriza ocupada y cerrar guerra)
	var peaces_0: int = int(GameState.ai_stats.get("peaces", 0))
	var peace_ai_ok: bool = false
	var w_em := dip.get_war_between(GameState, "ENG", "MOR")
	if not w_em.is_empty() and mor_coast > 0:
		GameState.provinces[mor_coast]["controller"] = "ENG"
		w_em["battle_score"] = 35.0
		dip.recalc_warscore(GameState, w_em)
		GameState.countries["ENG"]["diplomats"] = 5.0
		peace_ai_ok = ai._ai_evaluate_peace(GameState, "ENG", GameState.countries["ENG"], w_em) \
				and int(GameState.ai_stats.get("peaces", 0)) > peaces_0 \
				and not GameState.are_at_war("ENG", "MOR")
	_check("Bloque 2: IA negocia tratado de paz logico con warscore y cierra guerra sin estancamiento", peace_ai_ok)
	notice_ui.visible = false

	# --- r) Bloque 3: Personajes 3D Culturales/Epoca y 3 Tipos de Navios con Estela ---
	var m_west := ArmyModel3D.new()
	m_west.setup(9901, "CAS")
	var style_w_early: String = m_west.cultural_style
	var saved_cas_land: int = int((GameState.countries["CAS"].get("tech_levels", {}) as Dictionary).get("land", 3))
	(GameState.countries["CAS"]["tech_levels"] as Dictionary)["land"] = 18
	m_west.sync_composition({"regiments": [{"type": "infantry"}, {"type": "cavalry"}, {"type": "artillery"}]})
	var style_w_late: String = m_west.cultural_style
	(GameState.countries["CAS"]["tech_levels"] as Dictionary)["land"] = saved_cas_land

	var m_mus := ArmyModel3D.new()
	m_mus.setup(9902, "MOR")
	m_mus.sync_composition({"regiments": [{"type": "infantry"}, {"type": "cavalry"}]})
	var m_east := ArmyModel3D.new()
	m_east.setup(9903, "MOS" if GameData.countries.has("MOS") else "POL")
	var m_reb := ArmyModel3D.new()
	m_reb.setup(9904, "REB")
	var b3_army_ok: bool = (style_w_early == "western_early" and style_w_late == "western_late"
			and m_mus.cultural_style == "muslim"
			and m_east.cultural_style == "eastern"
			and m_reb.cultural_style == "rebel"
			and m_west.cav_mi.visible and m_west.cannon_mi.visible
			and m_west.torso_mi.mesh != m_mus.torso_mi.mesh
			and m_mus.arm_r_mi.mesh != m_reb.arm_r_mi.mesh)
	m_west.free(); m_mus.free(); m_east.free(); m_reb.free()
	_check("Bloque 3: ArmyModel3D variantes culturales (Occidental/Musulman/Oriental/Rebelde) y epoca tricornio+mosquete", b3_army_ok)

	var f_big := FleetModel3D.new()
	main.add_child(f_big)
	f_big.setup(9911, "CAS")
	f_big.sync_composition({"ships": [{"type": "big_ship"}, {"type": "big_ship"}]})
	f_big.set_motion_state(true, false, 0.5)
	var wake_moving_ok: bool = f_big.wake_ribbon_mi.visible and f_big.wake_particles.emitting

	var f_gal := FleetModel3D.new()
	main.add_child(f_gal)
	f_gal.setup(9912, "ARA")
	f_gal.sync_composition({"ships": [{"type": "galley"}, {"type": "galley"}]})
	f_gal.set_motion_state(false, true, 0.0)
	var broadside_ok: bool = (not f_gal.wake_ribbon_mi.visible) and f_gal.broadside_fx.emitting

	var f_trn := FleetModel3D.new()
	main.add_child(f_trn)
	f_trn.setup(9913, "POR")
	f_trn.sync_composition({"ships": [{"type": "transport"}, {"type": "transport"}]})

	var b3_fleet_ok: bool = (f_big.ship_variant == "big_ship" and f_gal.ship_variant == "galley" and f_trn.ship_variant == "transport"
			and f_big.ship_mi.mesh != f_gal.ship_mi.mesh
			and f_gal.ship_mi.mesh != f_trn.ship_mi.mesh
			and f_big.ship_mi.mesh != f_trn.ship_mi.mesh
			and wake_moving_ok and broadside_ok)
	main.remove_child(f_big); main.remove_child(f_gal); main.remove_child(f_trn)
	f_big.free(); f_gal.free(); f_trn.free()
	_check("Bloque 3: FleetModel3D diferencia Galeon/Galera/Transporte con estela en marcha y andanada en batalla", b3_fleet_ok)

	# --- s) Pasada Final Bloque 1: Auditoria de Eventos (763 base), Localizacion UTF-8 ES y EventPopup ---
	var raw_k_cnt: int = 0
	var bad_utf_cnt: int = 0
	var var_ev_ids: Array[int] = []
	for ev_it in GameData.events:
		var evd: Dictionary = ev_it
		var tt: String = str(evd.get("title", ""))
		var dd: String = str(evd.get("desc", ""))
		if tt.begins_with("EVTNAME") or dd.begins_with("EVTDESC"):
			raw_k_cnt += 1
		for bad_s in ["Ã¡", "Ã©", "Ã­", "Ã³", "Ãº", "Ã±", "\ufffd", "Â¡", "Â¿"]:
			if tt.contains(bad_s) or dd.contains(bad_s):
				bad_utf_cnt += 1
		if (tt.contains("$") or dd.contains("$")) and var_ev_ids.size() < 12:
			var_ev_ids.append(int(evd.get("id", 0)))
		for opt_it in evd.get("options", []):
			var onm: String = str((opt_it as Dictionary).get("name", ""))
			if onm.begins_with("EVTOPT"):
				raw_k_cnt += 1
	_check("Pasada Final B1: %d eventos base cargados con 0 claves crudas y 0 UTF-8 corrupto" % GameData.events.size(),
			GameData.events.size() >= 700 and raw_k_cnt == 0 and bad_utf_cnt == 0)

	# Disparar 10 eventos variados reales en EventPopup y verificar sustitucion de $VAR$, BBCode y resumen de efectos
	var fired_10_ok: int = 0
	var test_ids: Array[int] = []
	for vid in var_ev_ids:
		if test_ids.size() < 10:
			test_ids.append(vid)
	for ev_it in GameData.events:
		if test_ids.size() >= 10:
			break
		var eid_c: int = int((ev_it as Dictionary).get("id", 0))
		if not (eid_c in test_ids):
			test_ids.append(eid_c)
	for teid in test_ids:
		var tev: Dictionary = evs.find_event_by_id(teid)
		if tev.is_empty():
			continue
		var tpid_ev: int = 1 if str(tev.get("type", "country")) == "province" else -1
		if not GameState.pending_player_event.is_empty():
			evs.resolve_player_event(GameState, 0)
		evs.fire_event(GameState, "SWE", tev, tpid_ev)
		await _frames(1)
		var pt_t: String = event_popup.title_label.text
		var pt_d: String = event_popup.get_plain_desc()
		var has_eff_btn: bool = (not event_popup.option_buttons.is_empty()) and event_popup.option_buttons[0].text.contains("[")
		if event_popup.visible and pt_t != "" and pt_d != "" \
				and not pt_t.contains("$") and not pt_d.contains("$") \
				and not pt_t.contains("§") and not pt_d.contains("§") \
				and has_eff_btn:
			fired_10_ok += 1
		evs.resolve_player_event(GameState, 0)
	await _frames(1)
	var bb_conv: String = evs.format_event_text(GameState, "SWE", 1, "En $YEAR$, §Y$COUNTRY$§W prospera en $PROVINCENAME$.", true)
	var bb_ok: bool = bb_conv.contains("[color=#8a5800]") and bb_conv.contains("[/color]") and not bb_conv.contains("§") and not bb_conv.contains("$")
	_check("Pasada Final B1: 10 eventos reales variados disparados limpios en EventPopup (%d/10) y BBCode OK" % fired_10_ok,
			fired_10_ok == 10 and bb_ok)

	# --- t) Pasada Final Bloque 2: Perfiles Historicos, Arquetipos IA, Mantenimiento Paz/Guerra, Traiciones y Anti-Spam ---
	var prof_cas: Dictionary = GameData.get_country_profile("CAS")
	var prof_ven: Dictionary = GameData.get_country_profile("VEN")
	var prof_hab: Dictionary = GameData.get_country_profile("HAB")
	var prof_tur: Dictionary = GameData.get_country_profile("TUR")
	var b2_prof_ok: bool = GameData.country_profiles.size() >= 330 \
			and is_equal_approx(GameData.get_ai_define("badboy_limit", 0.0), 25.0) \
			and str(prof_cas.get("archetype", "")) == "colonial" \
			and str(prof_ven.get("archetype", "")) == "mercantile" \
			and str(prof_hab.get("archetype", "")) == "imperial" \
			and str(prof_tur.get("archetype", "")) == "land_expansion" \
			and (prof_cas.get("historical_ideas", []) as Array).has("quest_for_the_new_world") \
			and ai._needs_reconquista(GameState, "CAS")
	_check("Pasada Final B2: %d perfiles historicos cargados (defines badboy=25, arquetipos y Reconquista CAS)" % GameData.country_profiles.size(), b2_prof_ok)

	# Verificar ahorro de mantenimiento en paz (0.50) vs guerra (1.00) y adopcion de historical_ideas
	var saved_td_b2: int = GameClock.total_days
	GameClock.total_days = maxi(GameClock.total_days, 60)
	var hab_c: Dictionary = GameState.countries["HAB"]
	hab_c["land_maintenance_slider"] = 1.0
	GameState.economy.recalculate_country("HAB", GameState)
	var m_war_hab: float = float(hab_c.get("monthly_maintenance", 0.0))
	ai._update_ai_maintenance(GameState, "HAB", hab_c, false, false, false)
	var m_peace_hab: float = float(hab_c.get("monthly_maintenance", 0.0))
	var sl_peace: float = float(hab_c.get("land_maintenance_slider", 1.0))
	ai._update_ai_maintenance(GameState, "HAB", hab_c, true, false, false)
	var sl_war: float = float(hab_c.get("land_maintenance_slider", 0.5))
	GameClock.total_days = saved_td_b2
	# Adopcion de idea historica exacta en Venecia
	var ven_c: Dictionary = GameState.countries["VEN"]
	var saved_ven_g: int = int((ven_c.get("tech_levels", {}) as Dictionary).get("government", 3))
	(ven_c["tech_levels"] as Dictionary)["government"] = 4
	(ven_c["ideas"] as Array).clear()
	ai._adopt_historical_idea(GameState, "VEN", ven_c, prof_ven)
	var ven_got_hist: bool = not (ven_c["ideas"] as Array).is_empty() and str((ven_c["ideas"] as Array)[0]) == str((prof_ven["historical_ideas"] as Array)[0])
	(ven_c["tech_levels"] as Dictionary)["government"] = saved_ven_g
	_check("Pasada Final B2: mantenimiento IA paz(%.2f) < guerra(%.2f) y adopcion exacta de historical_ideas" % [m_peace_hab, m_war_hab],
			sl_peace <= 0.51 and sl_war >= 0.99 and m_peace_hab < m_war_hab and ven_got_hist)

	# Memoria de traiciones + enfriamiento anti-spam de ofertas al jugador
	dip.record_betrayal(GameState, "HAB", "FRA", 1825)
	var betr_ok: bool = dip.has_betrayal(GameState, "HAB", "FRA")
	GameState.pending_ai_offers.clear()
	GameState.countries["NAV"]["diplomats"] = 5.0
	GameState.trade_agreements.erase(dip.pair_key("SWE", "NAV"))
	GameState.ai_offer_cooldowns.erase("NAV|SWE|trade_agreement")
	var sp1: Dictionary = dip.send_offer_to_player(GameState, "NAV", "trade_agreement")
	if bool(sp1.get("ok", false)):
		dip.respond_to_player_offer(GameState, int((sp1["offer"] as Dictionary)["id"]), false)
	var sp2: Dictionary = dip.send_offer_to_player(GameState, "NAV", "trade_agreement")
	_check("Pasada Final B2: memoria de traiciones y enfriamiento anti-spam bloquean ofertas repetidas",
			betr_ok and bool(sp1.get("ok", false)) and (not bool(sp2.get("ok", false))))

	# --- u) Pasada Final Bloque 3: Vestimenta Unica por Pais, 8 Culturas Graficas + Jenizaro + Materiales Cacheados ---
	var u_cas := ArmyModel3D.new(); u_cas.setup(9951, "CAS")
	var u_fra := ArmyModel3D.new(); u_fra.setup(9952, "FRA")
	var u_eng := ArmyModel3D.new(); u_eng.setup(9953, "ENG")
	var u_tur := ArmyModel3D.new(); u_tur.setup(9954, "TUR")
	var u_mng := ArmyModel3D.new(); u_mng.setup(9955, "MNG")
	var u_vij := ArmyModel3D.new(); u_vij.setup(9956, "VIJ")
	var u_azt := ArmyModel3D.new(); u_azt.setup(9957, "AZT")
	var u_cas2 := ArmyModel3D.new(); u_cas2.setup(9958, "CAS")
	var b3_unique_ok: bool = (u_cas.uniform_primary_color != u_fra.uniform_primary_color
			and u_fra.uniform_primary_color != u_eng.uniform_primary_color
			and u_cas.uniform_secondary_color != u_fra.uniform_secondary_color
			and u_cas._team_mat == u_cas2._team_mat
			and u_tur.cultural_style == "janissary"
			and u_mng.cultural_style == "asian"
			and u_vij.cultural_style == "indian"
			and u_azt.cultural_style == "tribal"
			and u_cas.torso_mi.mesh.get_surface_count() == 4
			and u_tur.torso_mi.mesh.get_surface_count() == 4
			and u_tur.torso_mi.mesh != u_cas.torso_mi.mesh
			and u_mng.torso_mi.mesh != u_vij.torso_mi.mesh
			and u_vij.torso_mi.mesh != u_azt.torso_mi.mesh)
	for um in [u_cas, u_fra, u_eng, u_tur, u_mng, u_vij, u_azt, u_cas2]:
		(um as Node).free()
	_check("Pasada Final B3: vestimenta unica por pais (primario+secundario cacheados) y las 8 culturas + jenizaro", b3_unique_ok)

	var sf_cas := FleetModel3D.new(); sf_cas.setup(9961, "CAS")
	var sf_ven := FleetModel3D.new(); sf_ven.setup(9962, "VEN")
	var sf_por := FleetModel3D.new(); sf_por.setup(9963, "POR")
	sf_ven.apply_ship_variant("galley")
	sf_por.apply_ship_variant("transport")
	var b3_ship_u_ok: bool = (sf_cas.trim_primary_color != sf_por.trim_primary_color
			and sf_cas.trim_secondary_color != sf_ven.trim_secondary_color
			and sf_cas.ship_mi.mesh.get_surface_count() == 4
			and sf_ven.ship_mi.mesh.get_surface_count() == 4
			and sf_por.ship_mi.mesh.get_surface_count() == 4)
	sf_cas.free(); sf_ven.free(); sf_por.free()
	_check("Pasada Final B3: navios 3D con ribete/emblema heraldico primario+secundario por pais (4 superficies)", b3_ship_u_ok)

	# --- v) Bloque 1: World Wrap Horizontal Infinito (costura Pacifico, picking, ruta naval, minimapa y opcion Sin TI) ---
	GameState.initialize_scenario()
	GameState.start_game("CAS")
	GameState.set_reveal_full_map(false)
	await _frames(4)

	# Desplazar izquierda cruzando x=0 multiples vueltas y derecha cruzando MAP_WIDTH multiples vueltas
	cam.focus_map_px(Vector2(180.0, 920.0), 1.4)
	for _lw in range(8):
		cam.target_px.x -= 480.0
		cam._clamp_target()
		cam._apply_camera_transform()
	var wrap_left_ok: bool = (not is_nan(cam.target_px.x) and not is_inf(cam.target_px.x)
			and cam.target_px.x >= 0.0 and cam.target_px.x < float(GameData.map_width))
	for _rw in range(18):
		cam.target_px.x += 520.0
		cam._clamp_target()
		cam._apply_camera_transform()
	var wrap_right_ok: bool = (not is_nan(cam.target_px.x) and not is_inf(cam.target_px.x)
			and cam.target_px.x >= 0.0 and cam.target_px.x < float(GameData.map_width))
	_check("World Wrap: desplazamiento continuo multi-vuelta izquierda/derecha acotado en [0, MAP_WIDTH)",
			wrap_left_ok and wrap_right_ok and map.terrain_wrap_left != null and map.terrain_wrap_right != null
			and map.water_wrap_left != null and map.water_wrap_right != null)

	# Picking tactil en ambos lados de la costura del Pacifico (camara sobre x=18, y=870)
	cam.focus_map_px(Vector2(18.0, 870.0), 1.35)
	await _frames(4)
	var vp_sz := get_viewport().get_visible_rect().size
	var pick_west_copy: int = map.pick_screen(cam, Vector2(vp_sz.x * 0.30, vp_sz.y * 0.50))
	var pick_east_side: int = map.pick_screen(cam, Vector2(vp_sz.x * 0.72, vp_sz.y * 0.50))
	_check("World Wrap: raycast/seleccion funciona a ambos lados de la costura del Pacifico (%d / %d)" % [pick_west_copy, pick_east_side],
			pick_west_copy > 0 and pick_east_side > 0)

	# Ruta naval mas corta cruzando la costura del Pacifico (1672 Pacifico occidental x=5521 -> 1691 Isla Wake x=116)
	var p_pac_w := GameData.province_centroid(1672)
	var p_pac_e := GameData.province_centroid(1691)
	var short_d := GameData.wrapped_distance_px(p_pac_w, p_pac_e)
	var wfid: int = GameState.next_fleet_id
	GameState.next_fleet_id += 1
	GameState.fleets[wfid] = {
		"id": wfid,
		"owner": "CAS",
		"province_id": 1672,
		"docked_province": -1,
		"ships": [GameState.naval_sys.create_ship("big_ship")],
		"ship_count": 1,
		"transport_capacity": 0,
		"min_speed": 6,
		"morale": 2.5,
		"carried_armies": [],
		"target_province": -1,
		"target_dock": -1,
		"travel_days_total": 0,
		"travel_days_elapsed": 0,
		"in_battle_province": -1,
		"retreating": false,
		"exploring": true,
		"months_at_sea": 0,
		"attrition_pct": 0.0,
		"visual_pos": p_pac_w,
	}
	GameState.colonial_sys.discover_province(GameState, "CAS", 1672)
	GameState.colonial_sys.discover_province(GameState, "CAS", 1691)
	var seam_ord_ok: bool = GameState.naval_sys.order_move_fleet(GameState, wfid, 1691)
	var seam_days: int = int(GameState.fleets[wfid].get("travel_days_total", 99))
	for _d in range(maxi(1, seam_days / 2)):
		GameClock.advance_one_day()
	var mid_vx: float = float((GameState.fleets[wfid].get("visual_pos", Vector2.ZERO) as Vector2).x)
	var mid_near_seam: bool = (mid_vx > 5200.0 or mid_vx < 400.0)
	for _d in range(seam_days):
		GameClock.advance_one_day()
	var seam_arrived: bool = int(GameState.fleets[wfid].get("province_id", -1)) == 1691
	GameState.fleets.erase(wfid)
	map.units_3d.sync_all()
	_check("World Wrap: ruta naval por costura del Pacifico usa distancia corta (%.0fpx vs %.0fpx, %dd) y cruza sin retroceder" % [short_d, p_pac_w.distance_to(p_pac_e), seam_days],
			short_d < 300.0 and p_pac_w.distance_to(p_pac_e) > 5000.0 and seam_ord_ok and seam_days <= 24 and mid_near_seam and seam_arrived)

	# Minimapa partido sobre la costura + opcion "Mapa completo / Sin Tierra Incognita"
	var minimap_n = main.get_node("UI/MinimapPanel")
	minimap_n.set_collapsed(false)
	cam.focus_map_px(Vector2(10.0, 900.0), 0.85)
	await _frames(4)
	var split_rects: Array = minimap_n.compute_viewport_rects()
	var default_ti_off: bool = not GameState.reveal_full_map
	menu_save_panel.open_menu()
	menu_save_panel.full_map_btn.pressed.emit()
	await _frames(3)
	var full_on_ok: bool = GameState.reveal_full_map and GameState.is_visually_discovered("CAS", 1672)
	menu_save_panel.full_map_btn.pressed.emit()
	await _frames(3)
	var full_off_ok: bool = not GameState.reveal_full_map
	menu_save_panel.hide_panel()
	_check("World Wrap: minimapa divide recuadro en costura (%d rects) y toggle Sin TI funciona" % split_rects.size(),
			split_rects.size() == 2 and default_ti_off and full_on_ok and full_off_ok)

	# --- w) Bloque 2: Blindaje de Persistencia 3D (zoom min/max, modos de mapa, ventanas y pausa/reanudacion Android) ---
	GameState.set_reveal_full_map(true)
	map.units_3d.sync_all()
	await _frames(3)

	cam.focus_map_px(Vector2(5605.0, 920.0), 0.42)
	await _frames(3)
	var min_z_armies_ok := false
	for am_v in map.units_3d.army_models.values():
		var am: ArmyModel3D = am_v as ArmyModel3D
		if am != null and am.visible:
			min_z_armies_ok = true
			break
	cam.focus_map_px(Vector2(2670.0, 675.0), 6.0)
	await _frames(3)
	var max_z_armies_ok := false
	for am_v in map.units_3d.army_models.values():
		var am: ArmyModel3D = am_v as ArmyModel3D
		if am != null and am.visible:
			max_z_armies_ok = true
			break

	# Rotar todos los modos de mapa y abrir/cerrar ventanas
	for mm_idx in [1, 2, 3, 4, 0]:
		map_mode_bar.mode_btns[mm_idx].pressed.emit()
		await _frames(2)
	main.diplomacy_panel.show_country("FRA")
	await _frames(2)
	main.diplomacy_panel.hide_panel()
	main.ledger_panel.show_panel(0)
	await _frames(2)
	main.ledger_panel.hide_panel()
	menu_save_panel.open_menu()
	await _frames(2)
	menu_save_panel.hide_panel()

	# Simular pausa/reanudacion de Android
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _frames(2)
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames(3)

	var chunks_ok := true
	for ch_v in map.terrain_chunks_root.get_children():
		var ch_mi: MeshInstance3D = ch_v as MeshInstance3D
		if ch_mi == null or not ch_mi.visible or ch_mi.mesh == null or ch_mi.material_override == null or ch_mi.extra_cull_margin < 32.0:
			chunks_ok = false
			break
	var water_ok: bool = (map.water_mesh_node != null and map.water_mesh_node.visible
			and map.water_mesh_node.material_override != null and map.water_wrap_left.visible and map.water_wrap_right.visible)
	var sun_n: DirectionalLight3D = main.get_node_or_null("SunLight") as DirectionalLight3D
	var persist_ok: bool = (min_z_armies_ok and max_z_armies_ok and chunks_ok and water_ok
			and map.visible and map.units_3d.visible and map.world_3d.visible
			and sun_n != null and sun_n.visible and cam.current and cam.far >= 1800.0)
	_check("Persistencia 3D: terreno, agua, iluminacion y ArmyModel3D/FleetModel3D intactos tras zoom/modos/ventanas/resume", persist_ok)

	# --- x) Auditoria conjunta Bloque A + Bloque B (mallas, evento 728, gobiernos/tecnologias, botones y Outliner) ---
	GameState.initialize_scenario()
	GameState.start_game("CAS")
	await _frames(3)

	# 1) 0 triangulos con salto > world_width * 0.4 en todos los 32 chunks
	var bad_tri_count := 0
	var max_jump: float = float(map.world_width) * 0.4
	for ch_v in map.terrain_chunks_root.get_children():
		var ch_mi: MeshInstance3D = ch_v as MeshInstance3D
		if ch_mi == null or ch_mi.mesh == null:
			continue
		var arr: Array = ch_mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for ti in range(0, idx.size(), 3):
			var v0 := verts[idx[ti]]
			var v1 := verts[idx[ti + 1]]
			var v2 := verts[idx[ti + 2]]
			if absf(v0.x - v1.x) > max_jump or absf(v1.x - v2.x) > max_jump or absf(v2.x - v0.x) > max_jump:
				bad_tri_count += 1
	_check("Bloque A: 0 triangulos con salto horizontal > MAP_WIDTH * 0.4 (%d)" % bad_tri_count, bad_tri_count == 0)

	# 2) Evento 728 en español real en EventPopup (sin EVTNAME/EVTDESC/1 opciones)
	var ev728: Dictionary = GameState.event_sys.find_event_by_id(728)
	var ev728_ok := false
	if not ev728.is_empty():
		GameState.event_sys.fire_event(GameState, "CAS", ev728, 217)
		await _frames(3)
		var t728: String = event_popup.title_label.text
		var d728: String = event_popup.get_plain_desc()
		var o728: String = event_popup.option_buttons[0].text if not event_popup.option_buttons.is_empty() else ""
		ev728_ok = (event_popup.visible
				and not t728.contains("EVTNAME") and not d728.contains("EVTDESC") and not o728.contains("EVTOPT")
				and not d728.contains("requiere tu atención") and not o728.contains("1 opciones")
				and not t728.contains("$") and not d728.contains("$") and not o728.contains("$")
				and o728.contains("Castilla") and not main.outliner_panel.visible)
		if not event_popup.option_buttons.is_empty():
			event_popup.option_buttons[0].pressed.emit()
		await _frames(2)
	_check("Bloque B: evento 728 en espanol limpio sin EVTNAME/1 opciones y Outliner sin choque", ev728_ok)

	# 3) Gobierno, Diplomacia, Comercio, botones legibles y Outliner oculto al abrir paneles
	main._hide_all_bottom_panels()
	main.outliner_panel.set_expanded(true)
	await _frames(2)
	var outliner_was_vis: bool = main.outliner_panel.visible
	main._on_open_country_panel()
	await _frames(3)
	var outliner_hidden_in_gov: bool = not main.outliner_panel.visible
	var gov_title: String = main.country_panel.title_label.text
	var gov_title_ok: bool = gov_title == "Gobierno — Castilla"
	var gov_btn_blank := 0
	for n in main.country_panel.find_children("*", "Button", true, false):
		var gb: Button = n as Button
		if gb != null and gb.visible and gb.theme_type_variation != &"IconButton" and gb.text.strip_edges() == "":
			gov_btn_blank += 1
	var gov_has_branches := false
	for n in main.country_panel.body_box.find_children("*", "Label", true, false):
		var gl: Label = n as Label
		if gl != null and gl.text.contains("Tecnología de Gobierno"):
			gov_has_branches = true
			break
	main.country_panel.hide_panel()
	await _frames(2)

	main.diplomacy_panel.show_country("FRA")
	await _frames(3)
	var dip_title: String = main.diplomacy_panel.title_label.text
	var dip_gov_es: bool = dip_title.contains("Monarquía")
	var dip_war_vis: bool = main.diplomacy_panel.btn_war_peace.visible and main.diplomacy_panel.btn_war_peace.text.strip_edges() != ""
	var dip_btn_blank := 0
	for n in main.diplomacy_panel.find_children("*", "Button", true, false):
		var db: Button = n as Button
		if db != null and db.visible and db.theme_type_variation != &"IconButton" and db.text.strip_edges() == "":
			dip_btn_blank += 1
	main.diplomacy_panel.hide_panel()

	main._on_open_trade_panel(224)
	await _frames(3)
	var tr_btn_ok: bool = main.trade_panel.send_btn.text == "Enviar Mercader (Sin costo)"
	main.trade_panel.send_btn.pressed.emit()
	await _frames(2)
	var tr_after_ok: bool = main.trade_panel.send_btn.text.strip_edges() != "" and is_inf(float(GameState.countries["CAS"]["treasury"]))
	main.trade_panel.hide_panel()
	await _frames(2)
	var outliner_restored: bool = main.outliner_panel.visible

	_check("Bloque B: Gobierno/Diplomacia/Comercio en espanol, 0 botones en blanco, Sin costo, Outliner limpio y Tesoro infinito (blank=%d/%d)" % [gov_btn_blank, dip_btn_blank],
			outliner_was_vis and outliner_hidden_in_gov and outliner_restored
			and gov_title_ok and gov_has_branches and gov_btn_blank == 0
			and dip_gov_es and dip_war_vis and dip_btn_blank == 0
			and tr_btn_ok and tr_after_ok)

	GameState.set_reveal_full_map(false)
	menu_save_panel.hide_panel()

	# --- y) Selector de Epoca y Fecha Historica (EU3 base) ---
	var bm_raw_err := 0
	var bm_trunc_err := 0
	var bm_utf_err := 0
	for bm_v in GameData.bookmarks:
		var bm: Dictionary = bm_v
		var bname: String = str(bm.get("name", ""))
		var bdesc: String = str(bm.get("desc", ""))
		if bname == "" or bdesc == "" or bname.contains("_NAME") or bdesc.contains("_DESC") or bname.contains("EVTNAME") or bdesc.contains("EVTDESC"):
			bm_raw_err += 1
		if not (bdesc.ends_with(".") or bdesc.ends_with("!") or bdesc.ends_with("?") or bdesc.ends_with("\"")):
			bm_trunc_err += 1
		for bad_s in ["Ã¡", "Ã©", "Ã­", "Ã³", "Ãº", "Ã±", "\ufffd", "Â¡", "Â¿"]:
			if bname.contains(bad_s) or bdesc.contains(bad_s):
				bm_utf_err += 1
	_check("Epocas: %d marcadores reales cargados en espanol limpio (raw=%d trunc=%d utf=%d)" % [GameData.bookmarks.size(), bm_raw_err, bm_trunc_err, bm_utf_err],
			GameData.bookmarks.size() >= 10 and bm_raw_err == 0 and bm_trunc_err == 0 and bm_utf_err == 0)

	var mon_1399: String = str(GameState.authenticity_sys.monarchs.get("CAS", {}).get("name", ""))
	var tech_1399: int = int((GameState.countries.get("CAS", {}).get("tech_levels", {}) as Dictionary).get("land", 0))

	GameState.return_to_country_select()
	await _frames(4)
	var era_panel: PanelContainer = main.era_selector_panel
	var era_blank_btns := 0
	for n in era_panel.find_children("*", "Button", true, false):
		var eb: Button = n as Button
		if eb != null and eb.visible and eb.theme_type_variation != &"IconButton" and eb.text.strip_edges() == "":
			era_blank_btns += 1
	var era_rect: Rect2 = era_panel.get_global_rect()
	var hud_rect: Rect2 = main.top_hud.get_global_rect()
	var mini_rect_lobby: Rect2 = main.minimap_panel.get_global_rect()
	var era_ui_ok: bool = (era_panel != null and era_panel.visible and era_blank_btns == 0
			and not era_rect.intersects(hud_rect)
			and (not main.minimap_panel.visible or not era_rect.intersects(mini_rect_lobby)))
	_check("Epocas: EraSelectorPanel visible en Lobby, 0 botones en blanco y sin solapar TopHUD/Minimapa", era_ui_ok)

	# Fecha 1453.5.29 (Caida de Bizancio)
	GameState.set_scenario_date(1453, 5, 29)
	await _frames(3)
	var byz_fall_ok: bool = (GameClock.year == 1453 and GameClock.month == 5 and GameClock.day == 29
			and str(GameState.provinces.get(151, {}).get("owner", "")) == "TUR"
			and GameState.authenticity_sys.hre_emperor == "HAB")
	_check("Epocas: fecha 1453.5.29 reconstruye Constantinopla otomana (TUR) y Emperador HAB", byz_fall_ok)

	# Fecha 1492.1.1 (El Nuevo Mundo)
	GameState.set_scenario_date(1492, 1, 1)
	await _frames(3)
	var mon_1492: String = str(GameState.authenticity_sys.monarchs.get("CAS", {}).get("name", ""))
	var tech_1492: int = int((GameState.countries.get("CAS", {}).get("tech_levels", {}) as Dictionary).get("land", 0))
	var era_1492_ok: bool = (GameClock.year == 1492 and GameState.countries.has("CAS")
			and mon_1492 != "" and mon_1492 != mon_1399
			and tech_1492 > tech_1399 and GameState.wars.size() > 0)
	_check("Epocas: fecha 1492.1.1 actualiza monarca CAS (%s -> %s), tech (%d -> %d) y %d guerras historicas" % [mon_1399, mon_1492, tech_1399, tech_1492, GameState.wars.size()], era_1492_ok)

	# Seleccionar Madrid (CAS) en 1492 y saltar a 1776.7.4 para verificar deseleccion limpia de CAS y evolucion 3D siglo XVIII
	main._show_selected_province(217)
	await _frames(2)
	var cas_was_selected: bool = (main.selected_id == 217 and main.panel.visible)
	GameState.set_scenario_date(1776, 7, 4)
	await _frames(4)
	var spa_land_1776: int = int((GameState.countries.get("SPA", {}).get("tech_levels", {}) as Dictionary).get("land", 0))
	var gbr_land_1776: int = int((GameState.countries.get("GBR", {}).get("tech_levels", {}) as Dictionary).get("land", 0))
	var has_late_3d_army := false
	for am_v in map.units_3d.army_models.values():
		var am: ArmyModel3D = am_v as ArmyModel3D
		if am != null and is_instance_valid(am) and am.cultural_style == "western_late":
			has_late_3d_army = true
			break
	var idle_fleet_particles_hidden := true
	var checked_idle_fleets := 0
	for fm_v in map.units_3d.fleet_models.values():
		var fm: FleetModel3D = fm_v as FleetModel3D
		if fm != null and is_instance_valid(fm):
			var fl_d: Dictionary = GameState.fleets.get(fm.fleet_id, {})
			var is_mv: bool = int(fl_d.get("target_province", -1)) > 0 or int(fl_d.get("target_dock", -1)) > 0
			var is_bat: bool = int(fl_d.get("in_battle_province", -1)) > 0
			if not is_mv and not is_bat:
				checked_idle_fleets += 1
				if fm.wake_particles.visible or fm.broadside_fx.visible:
					idle_fleet_particles_hidden = false
					break
	_check("Epocas: flotas inactivas mantienen CPUParticles3D ocultos tras cambiar de fecha (%d flotas)" % checked_idle_fleets,
			checked_idle_fleets > 0 and idle_fleet_particles_hidden)
	var usa_war_active := false
	for w_v in GameState.wars:
		var wd: Dictionary = w_v
		var atks: Array = wd.get("attackers", [])
		var defs: Array = wd.get("defenders", [])
		if "USA" in atks or "USA" in defs:
			usa_war_active = true
			break
	var era_1776_ok: bool = (cas_was_selected and main.selected_id == -1 and not main.panel.visible
			and GameState.countries.has("USA") and GameState.countries.has("GBR") and GameState.countries.has("SPA")
			and str(GameState.provinces.get(217, {}).get("owner", "")) == "SPA"
			and str(GameState.provinces.get(26, {}).get("controller", "")) == str(GameState.provinces.get(26, {}).get("owner", ""))
			and usa_war_active and spa_land_1776 >= 18 and gbr_land_1776 >= 18
			and ArmyModel3D.resolve_cultural_style("SPA") == "western_late" and has_late_3d_army)
	_check("Epocas: fecha 1776.7.4 crea USA/GBR/SPA, guerra independencia, deselecciona CAS limpio y activa tricornio/mosquete 3D", era_1776_ok)

	# Arrancar partida jugable desde 1492.1.1 con Castilla (Tesoro infinito humano + IA real)
	GameState.set_scenario_date(1492, 1, 1)
	await _frames(3)
	var started_1492: bool = GameState.start_game("CAS")
	await _frames(3)
	GameClock.advance_days(5)
	await _frames(3)
	var ai_finite_1492: bool = (not is_inf(float(GameState.countries.get("FRA", {}).get("treasury", INF)))) \
			and (not is_inf(float(GameState.countries.get("POR", {}).get("treasury", INF))))
	var play_1492_ok: bool = (started_1492 and GameState.mode == GameState.Mode.PLAYING
			and GameClock.year == 1492 and not era_panel.visible
			and GameState.get_treasury_display("CAS") == "∞"
			and is_inf(float(GameState.countries["CAS"]["treasury"]))
			and ai_finite_1492 and GameState.discovered.has("CAS")
			and map.visible and map.units_3d.visible and main.minimap_panel.visible)
	_check("Epocas: partida iniciada en 1492.1.1 jugable con Tesoro infinito solo humano, IA real y graficos 3D intactos", play_1492_ok)

	# Guardar y recargar partida iniciada en 1492 conservando fecha historica y exclusividad de Tesoro infinito
	var sav1492: Dictionary = GameState.save_sys.save_game(GameState, "smoke_era_1492")
	GameState.return_to_country_select()
	await _frames(2)
	var lod1492: Dictionary = GameState.save_sys.load_game(GameState, "smoke_era_1492")
	await _frames(2)
	var save_1492_ok: bool = (bool(sav1492.get("ok", false)) and bool(lod1492.get("ok", false))
			and GameState.scenario_year == 1492 and GameClock.year == 1492
			and GameState.is_player("CAS") and is_inf(float(GameState.countries["CAS"]["treasury"]))
			and not is_inf(float(GameState.countries.get("FRA", {}).get("treasury", INF))))
	GameState.save_sys.delete_save("smoke_era_1492")
	_check("Epocas: Save/Load conserva fecha historica 1492 y tesoro infinito exclusivo humano", save_1492_ok)

	# --- z) Sistema de Eventos EU4 y Opciones de Lobby EU4 ---
	_check_eu4_data()
	await _test_columbus(main, event_popup)
	await _test_iberian_wedding(event_popup)
	await _test_eu4_pulses(main, event_popup)
	await _test_peasants_war(main, event_popup)
	await _test_lobby_options(main, menu_save_panel)

	# --- aa) Velocidades 0-5, Acabado Visual EU3, IA y Auditoria Android ---
	await _audit_block_four(main)

	# Captura visual final (HUD Safe Area, MapModeBar y MenuSavePanel con controles de audio)
	cam.focus_map_px(Vector2(2925.0, 505.0), 1.15)
	menu_save_panel.open_menu()
	await _frames(4)
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png(out)
		print("Captura: ", out)

	if fails.is_empty():
		print("SMOKE OK")
		get_tree().quit(0)
	else:
		print("SMOKE FAIL: ", ", ".join(fails))
		get_tree().quit(1)


func _discard_due_events(tag: String) -> void:
	for i in range(GameState.scheduled_events.size() - 1, -1, -1):
		var item: Dictionary = GameState.scheduled_events[i]
		if item["tag"] == tag and int(item["due_day"]) <= GameClock.total_days:
			GameState.scheduled_events.remove_at(i)


func _pending_event_id() -> int:
	return int(GameState.pending_player_event.get("event", {}).get("id", -1))


func _drain_player_events(stop_before: int = -1) -> void:
	var drain: int = 0
	while not GameState.pending_player_event.is_empty() and drain < 16:
		if stop_before >= 0 and _pending_event_id() == stop_before:
			return
		GameState.event_sys.resolve_player_event(GameState, 0)
		drain += 1
	if not GameState.pending_player_event.is_empty() and _pending_event_id() != stop_before:
		_check("La cola de eventos no se vació en 16 pasos", false)


func _buttons_labeled(panel: Control) -> bool:
	for button: Button in panel.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree():
			continue
		if button.theme_type_variation == &"IconButton" and button.icon != null:
			continue
		if button.text.strip_edges().is_empty():
			return false
	return true


func _choose_first(event_popup: Control) -> bool:
	if not event_popup.visible or event_popup.option_buttons.is_empty():
		return false
	var event_id: int = _pending_event_id()
	event_popup.option_buttons[0].pressed.emit()
	return event_id > 0 and _pending_event_id() != event_id


# z1. Comprobar también los eventos anidados de los tres archivos, sin depender de los índices por ID.
func _check_eu4_data() -> void:
	var events: Array = GameData.eu4_dhe_events.duplicate()
	var pools_ok: bool = GameData.eu4_pulses.size() == 4 and GameData.eu4_pulses.has_all(EventSystem.PULSE_INTERVALS.keys())
	for pool: Array in GameData.eu4_pulses.values():
		pools_ok = pools_ok and not pool.is_empty()
		events.append_array(pool)
	for group: Dictionary in GameData.eu4_idea_group_events.values():
		pools_ok = pools_ok and not group.get("events", []).is_empty()
		events.append_array(group.get("events", []))
	events.append_array(GameData.eu4_triggered_events.values())
	for disaster: Dictionary in GameData.eu4_disasters:
		events.append(disaster["start_event"])
		events.append_array(disaster["pulse_events"])
		events.append(disaster["end_event"])
	_check("z1 · Eventos históricos, cuatro pulsos, ocho grupos de ideas, nueve acciones y cinco desastres",
			GameData.eu4_dhe_events.size() >= 25 and pools_ok and GameData.eu4_idea_group_events.size() == 8
			and GameData.eu4_triggered_events.size() == 9 and GameData.eu4_disasters.size() == 5
			and events.size() == GameData.eu4_events_by_id.size() and events.size() == GameData.eu4_events_by_key.size())

	var forbidden: Array[String] = [
		"EVTNAME", "EVTDESC", "EVTOPT", "1 opciones", "situación política en",
		"\u00c3\u00a1", "\u00c3\u00a9", "\u00c3\u00ad", "\u00c3\u00b3", "\u00c3\u00ba",
		"\u00c3\u00b1", "\ufffd", "\u00c2\u00a1", "\u00c2\u00bf",
	]
	var invalid: Array[String] = []
	for ev: Dictionary in events:
		var fields: Array[String] = [str(ev.get("title", "")), str(ev.get("desc", ""))]
		for option: Dictionary in ev.get("options", []):
			fields.append(str(option.get("name", "")))
		var valid: bool = fields.size() > 2
		for field in fields:
			if field.strip_edges().is_empty():
				valid = false
			for marker in forbidden:
				if field.contains(marker):
					valid = false
		if not valid:
			invalid.append(str(ev.get("id", "?")))
	_check("z1 · Textos en español de %d eventos, errores en %s" % [events.size(), invalid], invalid.is_empty())


# z2. Continuar la partida de 1492 que acaba de recargarse.
func _test_columbus(main: Node, event_popup: Control) -> void:
	var evs: EventSystem = GameState.event_sys
	var flags: Dictionary = GameState.country_flags.get("CAS", {})
	_check("z2 · Castilla en 1492 ya celebró la boda y aún no ha patrocinado a Colón",
			GameState.is_player("CAS") and GameState.scenario_date_int() == 14920101
			and flags.get("iberian_wedding", false) and GameState.global_flags.get("byzantium_fallen", false)
			and not flags.get("columbus_sponsored", false))
	_drain_player_events()
	var columbus: Dictionary = evs.find_event_by_key("dhe_columbus")
	var fired: bool = evs.fire_event(GameState, "CAS", columbus)
	await _frames()
	_check("z2 · El evento histórico de Colón oculta el panel lateral y ofrece financiar el viaje",
			fired and event_popup.visible and not main.outliner_panel.visible
			and "DHE" in event_popup.category_label.text and _buttons_labeled(event_popup)
			and not event_popup.option_buttons.is_empty() and event_popup.option_buttons[0].text.contains("Tesoro -50"))
	var chosen: bool = _choose_first(event_popup)
	var scheduled: bool = false
	for item: Dictionary in GameState.scheduled_events:
		if item["tag"] == "CAS" and item["event_key"] == "dhe_new_world_discovery" and int(item["due_day"]) == GameClock.total_days + 180:
			scheduled = true
	_check("z2 · El patrocinio conserva el tesoro infinito y programa el descubrimiento una sola vez",
			chosen and is_inf(float(GameState.countries["CAS"]["treasury"])) and GameState.get_treasury_display("CAS") == "∞"
			and GameState.country_flags.get("CAS", {}).get("columbus_sponsored", false)
			and GameState.global_flags.get("columbus_expedition_launched", false)
			and GameState.fired_once_events.has("dhe_columbus") and scheduled
			and not evs.fire_event(GameState, "CAS", columbus))

	var snapshot: Dictionary = {}
	for key: String in ["country_flags", "global_flags", "fired_once_events", "scheduled_events", "game_options", "lucky_nations_set"]:
		snapshot[key] = GameState.get(key).duplicate(true)
	var saved: Dictionary = GameState.save_sys.save_game(GameState, "smoke_eu4_state")
	GameState.return_to_country_select()
	GameState.set_game_option("lucky_nations", "none")
	await _frames(2)
	var loaded: Dictionary = GameState.save_sys.load_game(GameState, "smoke_eu4_state")
	await _frames(2)
	var changed: Array[String] = []
	for key: String in snapshot:
		if GameState.get(key) != snapshot[key]:
			changed.append(key)
	GameState.save_sys.delete_save("smoke_eu4_state")
	_check("z2 · Guardado y carga de la expedición, campos alterados %s" % [changed],
			saved.get("ok", false) and loaded.get("ok", false) and changed.is_empty())
	if not loaded.get("ok", false):
		return

	GameClock.advance_days(185)
	# Otro evento puede estar delante del descubrimiento al vencer el plazo.
	_drain_player_events(90004)
	await _frames()
	_check("z2 · El descubrimiento del Nuevo Mundo se abre automáticamente",
			event_popup.visible and _pending_event_id() == 90004 and _choose_first(event_popup))
	_check("z2 · El Nuevo Mundo queda descubierto y Castilla conserva el tesoro infinito",
			GameState.global_flags.get("new_world_discovered", false) and GameState.get_treasury_display("CAS") == "∞"
			and is_finite(float(GameState.countries["FRA"]["treasury"])))


# z3. Boda ibérica anterior al hito histórico.
func _test_iberian_wedding(event_popup: Control) -> void:
	GameState.return_to_country_select()
	GameState.set_scenario_date(1453, 5, 29)
	var started: bool = GameState.start_game("CAS")
	await _frames()
	_check("z3 · La boda ibérica está pendiente en 1453", started and GameState.scenario_date_int() == 14530529
			and not GameState.country_flags.get("CAS", {}).get("iberian_wedding", false))
	var evs: EventSystem = GameState.event_sys
	var fired: bool = evs.fire_event(GameState, "CAS", evs.find_event_by_key("dhe_iberian_wedding"))
	await _frames()
	_check("z3 · La opción de la boda nombra a Aragón", fired and event_popup.visible
			and not event_popup.option_buttons.is_empty() and event_popup.option_buttons[0].text.contains("Unión Personal (Aragón)"))
	_check("z3 · Castilla encabeza la unión personal con Aragón", _choose_first(event_popup)
			and GameState.country_flags.get("CAS", {}).get("iberian_wedding", false)
			and GameState.diplomacy_sys.get_union_senior(GameState, "ARA") == "CAS")


# z4. Pulsos, exploración y enfoque de provincia.
func _test_eu4_pulses(main: Node, event_popup: Control) -> void:
	var evs: EventSystem = GameState.event_sys
	_drain_player_events()
	for pulse: String in ["on_bi_yearly_pulse", "on_tri_yearly_pulse", "on_five_year_pulse"]:
		var fired: bool = evs.run_pulse(GameState, pulse, "CAS", true)
		await _frames(2)
		_check("z4 · Disparo y resolución del pulso de %d años" % (int(EventSystem.PULSE_INTERVALS[pulse]) / 365),
				fired and _choose_first(event_popup))
		_drain_player_events()

	var ideas: Array = GameState.countries["CAS"]["ideas"]
	if "quest_for_the_new_world" not in ideas:
		ideas.append("quest_for_the_new_world")
	var exploration: Array = GameData.eu4_idea_group_events.get("exploration", {}).get("events", [])
	var idea_fired: bool = not exploration.is_empty() and evs.fire_event(GameState, "CAS", exploration[0])
	await _frames(2)
	_check("z4 · El evento de exploración conserva el tesoro infinito",
			idea_fired and event_popup.visible and event_popup.category_label.text == "Grupo de Ideas"
			and _choose_first(event_popup) and GameState.get_treasury_display("CAS") == "∞")
	_drain_player_events()
	var colony: bool = evs.trigger_on_action(GameState, "on_colony_completed", "CAS", 217, true)
	await _frames(2)
	_check("z4 · El evento provincial permite centrar la cámara", colony and event_popup.visible
			and event_popup.focus_button.visible and event_popup.focus_button.text.contains("Centrar en"))
	event_popup.focus_button.pressed.emit()
	await _frames(2)
	_check("z4 · El foco de la colonia mantiene oculto el panel lateral",
			not main.outliner_panel.visible and main.camera.target_px.is_equal_approx(GameData.province_centroid(217))
			and _choose_first(event_popup))
	_drain_player_events()


# z5. Seguir la Guerra Campesina desde el primer mes hasta el evento de cierre.
func _test_peasants_war(main: Node, event_popup: Control) -> void:
	var evs: EventSystem = GameState.event_sys
	GameState.wars.clear()
	GameState.active_disasters.erase("CAS")
	GameState.completed_disasters.erase("CAS")
	var castile: Dictionary = GameState.countries["CAS"]
	# Sin causas de inicio, la recuperación específica debe prevalecer sobre la genérica.
	GameState.disaster_progress["CAS"] = {"peasants_war": 10.0, "internal_conflicts": 10.0}
	castile["stability"] = 1
	castile["war_exhaustion"] = 0.0
	castile["manpower"] = castile["max_manpower"]
	evs.step_disasters_month(GameState)
	_check("z5 · En recuperación el riesgo campesino baja 3 puntos y el de conflictos internos baja 2",
			GameState.disaster_progress["CAS"].get("peasants_war") == 7.0
			and GameState.disaster_progress["CAS"].get("internal_conflicts") == 8.0)
	GameState.disaster_progress.erase("CAS")
	castile["stability"] = -2
	castile["war_exhaustion"] = 8.0
	castile["manpower"] = 0.0
	GameState.tech_sys.recalculate_country_modifiers(GameState, "CAS")
	var months: int = 0
	var start_event: bool = false
	while GameState.active_disasters.get("CAS", "") != "peasants_war" and months < 40:
		evs.step_disasters_month(GameState)
		months += 1
		if months == 1:
			var progress: Dictionary = GameState.disaster_progress.get("CAS", {})
			_check("z5 · En crisis grave la Guerra Campesina suma 4 y los Conflictos Internos suman 5",
					progress.get("peasants_war") == 4.0 and progress.get("internal_conflicts") == 5.0)
			# Por debajo de 8, los Conflictos Internos avanzan a 3 y no se adelantan a la Guerra Campesina.
			castile["war_exhaustion"] = 7.0
		if _pending_event_id() == 93001:
			start_event = event_popup.visible
		_drain_player_events()
	_check("z5 · La Guerra Campesina alcanza el 100 % en 25 meses y se abre el evento 93001",
			months == 25 and start_event and GameState.active_disasters.get("CAS") == "peasants_war"
			and GameState.disaster_progress.get("CAS", {}).get("peasants_war") == 100.0)
	main.alert_bar.refresh_alerts()
	_check("z5 · La barra de alertas avisa del desastre", "disaster" in main.alert_bar.get_active_alert_keys())
	main.disaster_panel.show_panel()
	await _frames()
	_check("z5 · El panel de desastres oculta el panel lateral", main.disaster_panel.visible and not main.outliner_panel.visible)
	main.disaster_panel.hide()

	castile["stability"] = 2
	castile["war_exhaustion"] = 0.0
	for pid in castile["provinces"]:
		for army: Dictionary in GameState.army_sys.armies_in_province(GameState, int(pid), "REB"):
			GameState.armies.erase(int(army["id"]))
	evs.step_disasters_month(GameState)
	await _frames(2)
	_check("z5 · La Guerra Campesina termina y queda registrada",
			not GameState.active_disasters.has("CAS") and GameState.completed_disasters.get("CAS", {}).get("peasants_war", false))
	_check("z5 · Se resuelve el evento de cierre 93004", _pending_event_id() == 93004 and _choose_first(event_popup))
	_drain_player_events()


# z6. Probar las opciones mediante los mismos botones que utiliza el jugador.
func _press_lobby_option(panel: Control, key: String, value: String) -> void:
	var grid: GridContainer = panel._grids[key]
	var button: Button = grid.get_child(GameState.OPTION_VALUES[key].find(value)) as Button
	button.pressed.emit()


func _test_lobby_options(main: Node, menu_save_panel: Control) -> void:
	GameState.return_to_country_select()
	GameState.set_scenario_date(1492, 1, 1)
	await _frames()
	main._on_lobby_options_requested()
	await _frames()
	var panel: Control = main.lobby_options_panel
	var bounds: Rect2 = panel.get_global_rect()
	_check("z6 · Las tres opciones de partida se muestran sin solapamientos ni botones vacíos",
			panel.visible and main.era_selector_panel.visible and _buttons_labeled(panel)
			and panel._grids.size() == 3 and panel._grids.has_all(["mode", "lucky_nations", "difficulty"])
			and not bounds.intersects(main.era_selector_panel.get_global_rect())
			and not bounds.intersects(main.top_hud.get_global_rect())
			and (not main.map_mode_bar.visible or not bounds.intersects(main.map_mode_bar.get_global_rect()))
			and (not main.minimap_panel.visible or not bounds.intersects(main.minimap_panel.get_global_rect())))

	_press_lobby_option(panel, "lucky_nations", "none")
	_check("z6 · Se pueden desactivar las naciones afortunadas", GameState.lucky_nations_set.is_empty())
	_press_lobby_option(panel, "lucky_nations", "random")
	var random_ok: bool = GameState.lucky_nations_set.size() == 8 and not GameState.lucky_nations_set.has("REB")
	for tag: String in GameState.lucky_nations_set:
		random_ok = random_ok and GameState.is_lucky_nation(tag) and not GameState.countries[tag]["provinces"].is_empty()
	_check("z6 · El sorteo elige ocho países distintos con provincias", random_ok)
	_press_lobby_option(panel, "lucky_nations", "historical")
	_check("z6 · La selección histórica incluye a las potencias de 1492", GameState.lucky_nations_set.size() == 8
			and GameState.lucky_nations_set.has_all(["CAS", "FRA", "POR", "ENG", "TUR"]))

	_press_lobby_option(panel, "difficulty", "very_easy")
	_check("z6 · Muy fácil aumenta la moral humana y reduce la de la IA",
			GameState.get_difficulty_modifiers(true).get("land_morale", 0.0) > 0.0
			and GameState.get_difficulty_modifiers(false).get("land_morale", 0.0) < 0.0)
	_press_lobby_option(panel, "difficulty", "very_hard")
	_check("z6 · Muy difícil aumenta la moral y la disciplina de la IA", GameState.get_difficulty_modifiers(true).is_empty()
			and GameState.get_difficulty_modifiers(false).get("land_morale", 0.0) > 0.0
			and GameState.get_difficulty_modifiers(false).get("discipline", 0.0) > 0.0)
	_press_lobby_option(panel, "difficulty", "normal")
	_press_lobby_option(panel, "mode", "ironman")
	await _test_ironman(menu_save_panel)

	GameState.return_to_country_select()
	for key: String in GameState.DEFAULT_OPTIONS:
		GameState.set_game_option(key, GameState.DEFAULT_OPTIONS[key])
	GameState.set_scenario_date(1492, 1, 1)
	var started: bool = GameState.start_game("CAS")
	await _frames()
	_check("z6 · Restaurada la partida normal de Castilla con opciones predeterminadas",
			started and GameState.game_options == GameState.DEFAULT_OPTIONS and GameState.ironman_slot.is_empty()
			and GameState.get_treasury_display("CAS") == "∞" and not GameState.is_lucky_nation("CAS"))


func _test_ironman(menu_save_panel: Control) -> void:
	var saves: SaveSystem = GameState.save_sys
	# El nombre se genera a partir del país y el año. Proteger cualquier partida previa.
	if FileAccess.file_exists(saves.slot_path("ironman_CAS_1492")):
		_check("z6 · Ya existe una partida Ironman de Castilla en 1492, se conserva intacta", false)
		return
	var started: bool = GameState.start_game("CAS")
	await _frames()
	var slot: String = GameState.ironman_slot
	var listed: bool = false
	for meta: Dictionary in saves.list_saves():
		if meta.get("slot") == slot and meta.get("player_tag") == "CAS" and int(meta.get("month", 0)) == 1:
			listed = true
	_check("z6 · Ironman crea su ranura en enero", started and GameState.is_ironman() and not slot.is_empty() and listed)
	menu_save_panel.open_menu()
	await _frames()
	var restricted: bool = not menu_save_panel.save_input_row.visible and not menu_save_panel.autosave_btn.visible
	for button: Button in menu_save_panel.saves_list.find_children("*", "Button", true, false):
		if button.text in ["Cargar", "Borrar"]:
			restricted = false
	_check("z6 · Ironman oculta los controles de guardado manual, carga y borrado", menu_save_panel.visible and restricted)
	GameClock.advance_days(95)
	await _frames()
	var quarter: Dictionary = saves.read_save_meta(slot)
	_check("z6 · El autoguardado trimestral actualiza la misma ranura el 1 de abril",
			quarter.get("slot") == slot and int(quarter.get("year", 0)) == 1492
			and int(quarter.get("month", 0)) == 4 and int(quarter.get("day", 0)) == 1)
	menu_save_panel.hide_panel()
	if slot == "ironman_CAS_1492":
		_check("z6 · Eliminada la ranura Ironman de prueba", saves.delete_save(slot))


func _audit_block_four(main: Node) -> void:
	var ai_enabled: bool = GameState.ai_sys.enabled
	var processing: bool = GameClock.is_processing()
	GameClock.set_process(false)
	GameState.ai_sys.enabled = false
	await _audit_clock(main)
	await _audit_campaigns(main)
	_audit_resources()
	GameState.ai_sys.enabled = ai_enabled
	GameClock.set_process(processing)


func _audit_clock(main: Node) -> void:
	GameClock.set_speed(0)
	var before: int = GameClock.total_days
	GameClock._process(1.0)
	await _frames()
	_check("aa · Pausa sin ticks y cartel bajo el HUD", GameClock.paused and GameClock.total_days == before
			and main.pause_banner.visible and main.pause_banner.position.y >= main.top_hud.get_global_rect().end.y)
	main.menu_save_panel.open_menu()
	await _frames()
	_check("aa · El menú oculta la pausa", not main.pause_banner.visible)
	main.menu_save_panel.hide_panel()
	var rates: Array[int] = [1, 2, 4, 10]
	for level: int in range(1, 5):
		GameClock.set_speed(level)
		GameClock.set_paused(false)
		before = GameClock.total_days
		for frame: int in 60:
			GameClock._process(1.0 / 60.0)
		var days: int = GameClock.total_days - before
		_check("aa · Velocidad %d a 60 Hz, %d días/s" % [level, days], days == rates[level - 1])

	GameClock.set_state(1492, 1, 5, 4, 5, false)
	var peak_ms: float = 0.0
	var days_fast: int = 0
	var bounded: bool = GameClock.SPEED5_BUDGET_USEC <= 9000
	# Ventana controlada dentro del mes. Se mide el coste completo de cada llamada.
	for frame: int in 3:
		var start: int = Time.get_ticks_usec()
		GameClock._process(1.0 / 60.0)
		peak_ms = maxf(peak_ms, (Time.get_ticks_usec() - start) / 1000.0)
		days_fast += GameClock.last_frame_days
		bounded = bounded and GameClock.last_frame_days in range(1, 9) and GameClock._accum == 0.0
		if GameClock.day == GameClock.DAYS_IN_MONTH[GameClock.month]:
			break
	_check("aa · Velocidad 5 controlada, %d días, pico %.3f ms" % [days_fast, peak_ms],
			bounded and days_fast >= 3 and peak_ms <= 9.0)
	GameClock.set_speed(1)
	GameClock._process(0.01)
	_check("aa · Sin deuda al bajar de 5 a 1", GameClock.last_frame_days == 0 and is_equal_approx(GameClock._accum, 0.01))
	GameClock.set_speed(5)
	GameClock.day_passed.connect(func(_y: int, _m: int, _d: int) -> void:
		GameState.event_sys.fire_event(GameState, GameState.player_tag, {
			"id": 990904, "title": "Consejo de la corte", "desc": "El consejo espera una decisión.",
			"options": [{"name": "Aceptar", "effects": []}]})
	, CONNECT_ONE_SHOT)
	GameClock._process(0.25)
	var blocked: bool = GameClock.paused and GameClock.last_frame_days == 1 and main.event_popup.visible
	GameClock.toggle_pause()
	_check("aa · El evento interrumpe el lote y restaura la velocidad", blocked and GameClock.paused
			and _choose_first(main.event_popup) and not GameClock.paused and GameClock.speed == 5)
	for pair: Array in [[NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN],
			[NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED]]:
		GameClock.set_paused(false)
		_touch(4, get_viewport().get_visible_rect().get_center(), true)
		var started: bool = main.camera.touches.has(4)
		main.notification(pair[0])
		var paused: bool = started and main.camera.touches.is_empty() and GameClock.paused and AudioSystem._app_paused
		GameClock._accum = 0.95
		main.notification(pair[1])
		_touch(4, get_viewport().get_visible_rect().get_center(), false)
		_check("aa · Foco y reanudación %d sin salto ni audio detenido" % pair[1],
				paused and not AudioSystem._app_paused and GameClock.paused and GameClock._accum == 0.0
				and main.camera.current and main.map.units_3d.visible)


func _only_human_has_infinity(tag: String) -> bool:
	if GameState.player_tag != tag or not GameState.countries.has(tag):
		return false
	for country: String in GameState.countries:
		var amount: float = float(GameState.countries[country]["treasury"])
		if (country == tag and amount != INF) or (country != tag and not is_finite(amount)):
			return false
	return GameState.get_treasury_display(tag) == "∞" and get_parent().top_hud.treasury_label.text == "Tesoro: ∞"


func _audit_ai() -> void:
	var dip: DiplomacySystem = GameState.diplomacy_sys
	var ai: AISystem = GameState.ai_sys
	var castile: Dictionary = GameState.countries["CAS"]
	GameState.wars.clear()
	GameState.alliances.clear()
	GameState.truces.clear()
	GameState.personal_unions.clear()
	GameState.vassals.erase("NAV")
	var aid: int = GameState.army_sys.create_army(GameState, "CAS", 207)
	ai._ai_border_garrison_step(GameState, "CAS")
	var dest: int = int(GameState.armies[aid]["target_province"])
	_check("aa · Guarnición en paz desde Asturias hacia la frontera", GameData.is_land_neighbor(207, dest)
			and GameState.provinces[dest]["controller"] == "CAS" and GameState.armies[aid].has("garrison_after"))
	castile["prestige"] = 100.0
	castile["diplomats"] = 5.0
	dip.set_relation(GameState, "CAS", "NAV", 200)
	var pact: bool = bool(dip.offer_alliance(GameState, "CAS", "NAV").get("ok", false))
	pact = pact and ai._seek_protection_pact(GameState, "CAS", ["NAV"])
	var news: Dictionary = GameState.authenticity_sys.event_log.back()
	var message: String = str(news.get("text", ""))
	_check("aa · Diplomacia IA registrada en la crónica en español", pact and news.get("category") == "diplomacy"
			and message.contains("vasallo") and message.contains(GameData.country_name("NAV"))
			and message.contains(GameData.country_name("CAS")))
	castile["land_maintenance_slider"] = 0.5
	castile["naval_maintenance_slider"] = 0.5
	_check("aa · Mantenimiento terrestre y naval al 100 % al declarar guerra", GameState.declare_war("CAS", "MOR")
			and castile["land_maintenance_slider"] == 1.0 and castile["naval_maintenance_slider"] == 1.0)
	castile["treasury"] = -20.0
	GameState.economy.on_month_passed(GameState)
	var debt: float = float(castile.get("loan_principal", 0.0))
	var inflation: float = float(castile.get("inflation", 0.0))
	castile["budget"]["treasury"] = 100
	GameState.tech_sys.on_month_passed(GameState)
	castile["treasury"] = 100.0
	GameState.economy.on_month_passed(GameState)
	_check("aa · La IA paga intereses, amortiza y genera inflación", debt > 0.0 and castile["monthly_interest"] > 0.0
			and castile["loan_principal"] == 0.0 and castile["inflation"] > inflation and _only_human_has_infinity("SWE"))


func _audit_map(main: Node, occupied: int) -> void:
	var map: Node3D = main.map
	var world: MapWorld3D = map.world_3d
	var layer: Node2D = main.army_layer
	main.camera.focus_map_px(GameData.province_centroid(1), 2.5)
	map.set_map_mode(map.MapMode.TERRAIN)
	await _frames(5)
	var mat: ShaderMaterial = map.terrain_mat
	_check("aa · Terreno con relieve, normales y ríos", mat.get_shader_parameter("terrain_mode") == 1.0
			and mat.get_shader_parameter("heightmap") is Texture2D and mat.get_shader_parameter("normalmap") is Texture2D
			and mat.get_shader_parameter("rivers_mask") is Texture2D)
	var batches: Array = [world.forts_mm, world.capitals_mm, world.ports_mm]
	batches.append_array(world.forest_chunks)
	var valid: bool = batches.size() > 3 and world.tree_instance_count > 100
	var trees: int = 0
	for batch: MultiMeshInstance3D in batches:
		valid = valid and batch != null and batch.multimesh != null and batch.multimesh.mesh != null
		if batch in world.forest_chunks:
			trees += batch.multimesh.instance_count
		else:
			valid = valid and batch.multimesh.instance_count > 0
	_check("aa · Bosques, fortalezas, capitales y puertos con mallas instanciadas", valid and trees == world.tree_instance_count)
	_check("aa · Coronas, puertos y heráldica en primer plano", layer.visible_crowns > 0 and layer.visible_ports > 0
			and not layer._pennants.is_empty() and main.top_hud.flag_rect.texture == UIAssets.load_flag_tex("SWE")
			and main.top_hud.flag_rect.texture != null)
	map.set_map_mode(map.MapMode.POLITICAL)
	main.camera.focus_map_px(GameData.province_centroid(1), 1.25)
	await _frames(4)
	_check("aa · Político con invierno, ocupación y cuadrícula del atlas", mat.get_shader_parameter("terrain_mode") == 0.0
			and mat.get_shader_parameter("winter_factor") > 0.0 and mat.get_shader_parameter("winter_lut") == map.winter_texture
			and mat.get_shader_parameter("occ_lut") == map.occ_texture and map.occ_image.get_pixel(occupied % 256, occupied / 256).a > 0.5
			and mat.shader.code.contains("atlas_grid(UV)") and layer._pennants.is_empty() and layer.visible_crowns > 0)
	var mini: Control = main.minimap_panel
	var log_panel: Control = main.event_log_panel
	var count: int = 0
	for line: Button in log_panel._lines:
		if line.is_visible_in_tree() and not line.text.is_empty():
			count += 1
	var tint: Color = mini._mini_img.get_pixel(0, 0)
	_check("aa · Minimapa en pergamino y crónica compacta sin solapamiento", mini.visible and mini._mini_tex != null
			and tint.r > tint.b and count in [1, 2] and log_panel.size.y <= 64.0
			and not mini.get_global_rect().intersects(log_panel.get_global_rect()))
	main.outliner_panel.set_expanded(true)
	await _frames()
	var icons_ok: bool = UIAssets.icon("unit_big_ship") != null
	for alert: Dictionary in main.alert_bar._active_alerts:
		icons_ok = icons_ok and UIAssets.icon(alert["icon"]) != null
	_check("aa · Alertas bajo el HUD e iconos visibles", icons_ok and main.alert_bar.row.get_child_count() == main.alert_bar._active_alerts.size()
			and main.alert_bar.position.y >= main.top_hud.get_global_rect().end.y
			and not main.outliner_panel.get_global_rect().intersects(mini.get_global_rect()))
	main.outliner_panel.set_expanded(false)

func _audit_campaigns(main: Node) -> void:
	GameState.return_to_country_select()
	await _frames()
	_check("aa · Sin cartel de pausa en el selector", not main.pause_banner.visible)
	GameState.set_game_option("difficulty", "hard")
	GameState.set_game_option("lucky_nations", "none")
	GameState.start_game("SWE")
	GameClock.set_state(1399, 12, 10, 57, 3, true)
	_audit_ai()
	var dip: DiplomacySystem = GameState.diplomacy_sys
	var navy: NavalSystem = GameState.naval_sys
	var saves: SaveSystem = GameState.save_sys
	var slot: String = "smoke_aa_%d_" % Time.get_ticks_usec()
	if FileAccess.file_exists(saves.slot_path(slot + "A")) or FileAccess.file_exists(saves.slot_path(slot + "B")):
		_check("aa · Ranuras de prueba libres", false)
		return
	_check("aa · Guerra del jugador y oferta pendiente", GameState.declare_war("SWE", "NOR")
			and dip.send_offer_to_player(GameState, "POR", "alliance").get("ok", false))
	_drain_player_events()
	var war: Dictionary = dip.get_war_between(GameState, "SWE", "NOR")
	if war.is_empty():
		_check("aa · Guerra sueco-noruega disponible", false)
		return
	var occupied: int = int(GameState.countries["NOR"]["capital"])
	GameState.siege_sys._occupy_province(GameState, occupied, "SWE")
	GameState.country_flags["SWE"] = {"viaje": true}
	GameState.global_flags["invierno"] = true
	GameState.province_flags[occupied] = {"ocupada": true}
	GameState.authenticity_sys.cardinal_bribe_cooldown["SWE"] = 512
	GameState.set_reveal_full_map(true)
	await _frames()
	main.iconic_notice_panel.hide()
	main.war_peace_panel.show_war(int(war["id"]))
	await _frames()
	var sides: String = main.war_peace_panel.sides_label.text
	_check("aa · Participantes traducidos y panel de paz sin solapamiento", sides.contains(GameData.country_name("SWE"))
			and sides.contains(GameData.country_name("NOR")) and not main.outliner_panel.visible
			and _buttons_labeled(main.war_peace_panel) and main.war_peace_panel.size.x <= get_viewport().get_visible_rect().size.x)
	main.war_peace_panel.hide_panel()
	await _audit_map(main, occupied)
	var home: Array[Dictionary] = navy.fleets_at_province(GameState, 1, "SWE")
	if home.is_empty():
		_check("aa · Flota de Estocolmo disponible", false)
		return
	var fleet: Dictionary = home[0]
	var fid: int = int(fleet["id"])
	var sea: int = GameData.get_sea_neighbors(1)[0]
	var passenger: int = GameState.army_sys.create_army(GameState, "SWE", 1)
	var march: int = GameState.army_sys.create_army(GameState, "SWE", 1)
	var goal: int = -1
	for neighbor: int in GameData.get_land_neighbors(1):
		if GameState.provinces[neighbor]["owner"] == "SWE":
			goal = neighbor
			break
	_check("aa · Embarque y salida de Estocolmo", navy.embark_army(GameState, passenger, fid)
			and navy.order_move_fleet(GameState, fid, sea) and GameState.army_sys.order_move(GameState, march, goal))
	GameClock.advance_one_day()
	_check("aa · Repetir órdenes conserva la marcha y no permite desembarcar en tránsito",
			GameState.army_sys.order_move(GameState, march, goal) and navy.order_move_fleet(GameState, fid, sea)
			and GameState.armies[march]["travel_days_elapsed"] == 1 and fleet["travel_days_elapsed"] == 1
			and not navy.disembark_armies(GameState, fid, 1))
	var previous_controller: String = GameState.provinces[1]["controller"]
	GameState.provinces[1]["controller"] = "NOR"
	var without_passenger: Vector2i = GameState.siege_sys.get_siege_troops_and_artillery(GameState, 1, "SWE")
	var landed: int = 0
	for unit: Dictionary in GameState.army_sys.armies_in_province(GameState, 1, "SWE"):
		if int(unit.get("target_province", -1)) <= 0:
			landed += int(unit["troops"])
	_check("aa · Los pasajeros no asedian en el puerto de origen", without_passenger.x == landed)
	GameState.provinces[1]["controller"] = previous_controller
	var date: String = GameClock.format_date()
	var armies: int = GameState.armies.size()
	var fleets: int = GameState.fleets.size()
	var wars: Array = GameState.wars.duplicate(true)
	var options: Dictionary = GameState.game_options.duplicate()
	var ai_cash: float = float(GameState.countries["CAS"]["treasury"])
	var position: Vector2 = GameState.armies[march]["visual_pos"]
	var ship_position: Vector2 = fleet["visual_pos"]
	var ok_a: bool = saves.save_game(GameState, slot + "A").get("ok", false)
	main.menu_save_panel.open_menu()
	for button: Button in main.menu_save_panel.playing_actions_row.get_children():
		if button.text == "Selector de país":
			button.pressed.emit()
			break
	await _frames()
	_check("aa · Salir por el menú devuelve a Suecia a la IA", ok_a and GameState.mode == GameState.Mode.COUNTRY_SELECT
			and is_finite(GameState.countries["SWE"]["treasury"]) and not main.pause_banner.visible)
	GameState.set_scenario_date(1492, 1, 1)
	GameState.set_game_option("difficulty", "normal")
	GameState.set_game_option("lucky_nations", "historical")
	GameState.set_reveal_full_map(false)
	GameState.start_game("CAS")
	var ok_b: bool = saves.save_game(GameState, slot + "B").get("ok", false)
	GameState.return_to_country_select()
	var loaded_b: Dictionary = saves.load_game(GameState, slot + "B")
	await _frames()
	_check("aa · B de 1492, Castilla humana sin datos de A", ok_b and loaded_b.get("ok", false)
			and _only_human_has_infinity("CAS") and GameClock.year == 1492 and not GameState.global_flags.has("invierno")
			and not GameState.reveal_full_map and GameState.game_options == GameState.DEFAULT_OPTIONS)
	var loaded_a: Dictionary = saves.load_game(GameState, slot + "A")
	await _frames()
	_check("aa · Limpieza de ambas partidas temporales", saves.delete_save(slot + "A") and saves.delete_save(slot + "B"))
	_check("aa · Recargar A restaura fecha, opciones y tesoro exclusivo de Suecia", loaded_a.get("ok", false)
			and GameClock.format_date() == date and GameClock.speed == 3 and GameClock.total_days == 58
			and GameState.game_options == options and GameState.reveal_full_map and _only_human_has_infinity("SWE")
			and is_equal_approx(GameState.countries["CAS"]["treasury"], ai_cash))

	_check("aa · Guerras, ocupación, oferta, Curia y tres ámbitos de banderas", GameState.wars == wars
			and GameState.provinces[occupied]["controller"] == "SWE" and GameState.pending_ai_offers.size() == 1
			and dip._next_war_id > int(war["id"]) and dip._next_offer_id > int(GameState.pending_ai_offers[0]["id"])
			and GameState.authenticity_sys.cardinal_bribe_cooldown.get("SWE") == 512
			and GameState.country_flags.get("SWE", {}).get("viaje", false) and GameState.global_flags.get("invierno", false)
			and GameState.province_flags.get(occupied, {}).get("ocupada", false))
	fleet = GameState.fleets.get(fid, {})
	var army: Dictionary = GameState.armies.get(march, {})
	var cargo: Array = fleet.get("carried_armies", [])
	_check("aa · Marcha, navegación y pasajeros íntegros", GameState.armies.size() == armies and GameState.fleets.size() == fleets
			and army.get("target_province") == goal and army.get("travel_days_elapsed") == 1
			and fleet.get("target_province") == sea and fleet.get("travel_days_elapsed") == 1
			and position.is_equal_approx(army["visual_pos"]) and ship_position.is_equal_approx(fleet["visual_pos"])
			and cargo.size() == 1 and cargo[0] is int and cargo[0] == passenger
			and GameState.armies[passenger]["embarked_fleet_id"] == fid and navy.get_embarked_regiment_count(GameState, fleet) == 1)
	if fleet.is_empty() or army.is_empty():
		return
	GameClock.advance_days(int(fleet["travel_days_total"]) - 1)
	_drain_player_events()
	main.camera.focus_map_px(GameData.province_centroid(sea), 3.0)
	main._deselect()
	await _frames(6)
	var tap: Vector2 = main.camera.unproject_position(main.army_layer.get_fleet_world_pos(fid) + Vector3.UP * 0.48)
	_touch(0, tap, true)
	await _frames(2)
	_touch(0, tap, false)
	await _frames()
	_check("aa · Tocar la flota selecciona el convoy tras la carga", main.selected_fleet_id == fid and main.fleet_panel.visible)
	_check("aa · Desembarco real tras reanudar el trayecto", navy.disembark_armies(GameState, fid, 1)
			and fleet["carried_armies"].is_empty() and GameState.armies[passenger]["embarked_fleet_id"] == -1)
	main._deselect()
	GameState.set_reveal_full_map(false)
	GameState.return_to_country_select()
	GameState.set_scenario_date(1492, 1, 1)
	GameState.start_game("CAS")
	await _frames()


func _audit_resources() -> void:
	var preset: ConfigFile = ConfigFile.new()
	var valid: bool = preset.load("res://export_presets.cfg") == OK
	var excludes: PackedStringArray = str(preset.get_value("preset.0", "exclude_filter", "")).replace(" ", "").split(",")
	var includes: PackedStringArray = str(preset.get_value("preset.0", "include_filter", "")).replace(" ", "").split(",")
	for pattern: String in ["tests/*", "refs_visuales/*", "../refs_visuales/*"]:
		valid = valid and pattern in excludes
	for file: String in DirAccess.get_files_at("res://data"):
		valid = valid and ("*." + file.get_extension()) in includes
	_check("aa · Exportación ARM64 con datos y exclusiones", valid and preset.get_value("preset.0.options", "architectures/arm64-v8a", false)
			and preset.get_value("preset.0", "export_filter", "") == "all_resources")
	_check("aa · Render de compatibilidad", ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility"
			and ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile") == "gl_compatibility"
			and (DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() == "gl_compatibility"))
	var absolute: RegEx = RegEx.create_from_string("(?i)\\b[a-z]:[/\\\\]")
	var literal: RegEx = RegEx.create_from_string("\"(res://[^\"%\\n]+)\"")
	var icons: RegEx = RegEx.create_from_string("UIAssets\\.icon\\(\"([^\"]+)\"\\)")
	var pending: Array[String] = ["res://scripts", "res://scenes", "res://shaders", "res://assets"]
	var checked: Dictionary = {}
	var failures: Array[String] = []
	var windows: Array[String] = []
	while not pending.is_empty():
		var folder: String = pending.pop_back()
		for directory: String in DirAccess.get_directories_at(folder):
			pending.append(folder.path_join(directory))
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() not in ["gd", "tscn", "tres", "gdshader", "gdshaderinc"]:
				continue
			var path: String = folder.path_join(file)
			var source: String = FileAccess.get_file_as_string(path)
			if path.begins_with("res://scripts/") and absolute.search(source) != null:
				windows.append(path)
			for result: RegExMatch in literal.search_all(source):
				checked[result.get_string(1).trim_suffix("/")] = true
			for result: RegExMatch in icons.search_all(source):
				checked["res://assets/ui_pc/icons/" + result.get_string(1) + ".png"] = true
	# Windows acepta nombres con distinta capitalización. Comparar los componentes del directorio real.
	var listings: Dictionary = {}
	for path: String in checked:
		var parent: String = "res://"
		for part: String in path.trim_prefix("res://").split("/", false):
			if not listings.has(parent):
				var entries: PackedStringArray = DirAccess.get_files_at(parent)
				entries.append_array(DirAccess.get_directories_at(parent))
				listings[parent] = entries
			if part not in listings[parent]:
				failures.append(path)
				break
			parent = parent.path_join(part)
	_check("aa · Rutas absolutas de Windows en scripts %s" % str(windows), windows.is_empty())
	_check("aa · %d rutas e iconos con capitalización exacta, fallos %s" % [checked.size(), str(failures)],
			checked.size() > 50 and failures.is_empty())
