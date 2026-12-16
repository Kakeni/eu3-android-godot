extends Node
## Genera las 3 capturas reales de la Pasada Integral Final (Bloques 1, 2 y 3):
## 1) final_1_evento_espanol.png: EventPopup abierto con evento real del juego base en espanol UTF-8 limpio,
##    variables sustituidas ($MONARCH$, $COUNTRY$, $PROVINCENAME$) y efectos claros en cada opcion.
## 2) final_2_vestimenta_paises_3d.png: Primer plano comparando vestimenta unica de 4 paises/culturas
##    (Castilla amarillo/carmesi + morrion/caballeria/cañon, Francia azul/blanco/dorado + tricornio/mosquete,
##     Otomano carmesi/esmeralda + tocado jenizaro + caballeria arabe/cañon, Granada carmesi/crema + turbante/kalkan).
## 3) final_3_flotas_emblemas_estela_3d.png: Primer plano naval en mar abierto con Galeon (CAS),
##    Galera mediterranea con remos y velas latinas (TUR/VEN) y Transporte (POR) con emblemas en velas y estelas.

func _frames(n: int = 10) -> void:
	for _i in n:
		await get_tree().process_frame


func _ready() -> void:
	GameState.ai_sys.enabled = false
	await _frames(8)
	var out_dir := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out-dir="):
			out_dir = a.substr(10)
		elif a.begins_with("--out="):
			out_dir = a.substr(6)
	if not out_dir.ends_with("/") and not out_dir.ends_with("\\"):
		out_dir += "/"

	if "--spain-america" in OS.get_cmdline_user_args():
		await _capture_spain_america(out_dir)
		get_tree().quit(0)
		return
	if "--world-wrap" in OS.get_cmdline_user_args():
		await _capture_world_wrap(out_dir)
		get_tree().quit(0)
		return
	if "--collab-block-a" in OS.get_cmdline_user_args():
		await _capture_collab_audit(out_dir, true)
		get_tree().quit(0)
		return
	if "--collab-audit" in OS.get_cmdline_user_args():
		await _capture_collab_audit(out_dir, false)
		get_tree().quit(0)
		return
	if "--era-selector" in OS.get_cmdline_user_args():
		await _capture_era_selector(out_dir)
		get_tree().quit(0)
		return
	if "--eu4-events" in OS.get_cmdline_user_args():
		await _capture_eu4_events(out_dir)
		get_tree().quit(0)
		return
	if "--eu3-visual-audit" in OS.get_cmdline_user_args():
		await _capture_eu3_visual_audit(out_dir)
		get_tree().quit(0)
		return

	var main := get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var notice_panel: PanelContainer = main.get_node("UI/IconicNoticePanel")
	var ev_popup: PanelContainer = main.get_node("UI/EventPopup")

	# =========================================================================
	# CAPTURA 1: EventPopup abierto con evento real del juego base en espanol UTF-8 limpio
	# =========================================================================
	main._hide_all_bottom_panels()
	notice_panel.visible = false
	GameState.initialize_scenario()
	GameState.start_game("CAS")
	GameClock.set_state(1402, 5, 18, 945, 2, true)
	map._update_winter_season(5)
	map.set_map_mode(map.MapMode.POLITICAL)
	outliner.set_expanded(false)
	minimap.set_collapsed(true)
	main.top_hud._refresh_date()
	main.top_hud._refresh_economy()
	alert_bar.refresh_alerts()
	cam.focus_map_px(Vector2(2670.0, 675.0), 2.15)
	await _frames(6)

	var ev_real: Dictionary = GameState.event_sys.find_event_by_id(9464) # "$PROVINCENAME$ Universidad -- Curso de $YEAR$" (100% completo con ¡ ¿ tildes y variables)
	if ev_real.is_empty():
		ev_real = GameState.event_sys.find_event_by_id(9465)
	if not ev_real.is_empty():
		GameState.event_sys.fire_event(GameState, "CAS", ev_real, 217)
	notice_panel.visible = false
	await _frames(16)
	get_viewport().get_texture().get_image().save_png(out_dir + "final_1_evento_espanol.png")
	print("Saved: final_1_evento_espanol.png (popup_visible=%s)" % str(ev_popup.visible))

	# Cerrar popup antes de pasar a las vistas 3D
	if not GameState.pending_player_event.is_empty():
		GameState.event_sys.resolve_player_event(GameState, 0)
	ev_popup.visible = false

	# =========================================================================
	# CAPTURA 2: Primer Plano Comparando Vestimenta Unica de 4 Paises / Culturas + Caballeria y Artilleria
	# =========================================================================
	notice_panel.visible = false
	map.set_map_mode(map.MapMode.POLITICAL)
	GameState.initialize_scenario()
	GameState.start_game("CAS")
	GameClock.set_state(1400, 6, 15, 240, 2, true)
	map._update_winter_season(6)
	outliner.set_expanded(false)
	minimap.set_collapsed(true)
	alert_bar.visible = false
	main.top_hud.visible = false
	main.map_mode_bar.visible = false
	main.event_log_panel.visible = false

	# 4 provincias terrestres despejadas en sur de Iberia para lucir lado a lado 4 uniformes y culturas distintas:
	# 224 Andalucia (CAS), 229 Alentejo (FRA tardio tricornio+mosquete), 223 Granada (TUR jenizaro), 334 Tanger (GRA musulman)
	var p_cas: int = 224
	var p_fra: int = 229
	var p_tur: int = 223
	var p_gra: int = 334
	var c_cas := GameData.province_centroid(p_cas)
	var c_fra := GameData.province_centroid(p_fra)
	var c_tur := GameData.province_centroid(p_tur)
	var c_gra := GameData.province_centroid(p_gra)

	for aid_v in GameState.armies.keys():
		var apid: int = int(GameState.armies[aid_v].get("province_id", -1))
		if apid in [p_cas, p_fra, p_tur, p_gra, 225, 226, 222]:
			GameState.armies.erase(aid_v)

	# 1) Castilla (latingfx temprano: amarillo ocre + banda/pluma carmesi, morrion, caballeria europea + cañon de bronce)
	var a_cas: int = GameState.army_sys.create_army(GameState, "CAS", p_cas, 2, 1, "western")
	(GameState.armies[a_cas]["regiments"] as Array).append(GameState.army_sys.create_regiment("artillery", "western", 2.5))
	GameState.army_sys.recalc_army_stats(GameState.armies[a_cas])
	GameState.armies[a_cas]["visual_pos"] = c_cas

	# 2) Francia (latingfx tardio tech>=18: casaca azul real + solapas/vueltas crema + tricornio con pluma y mosquete con bayoneta)
	(GameState.countries["FRA"]["tech_levels"] as Dictionary)["land"] = 20
	var a_fra: int = GameState.army_sys.create_army(GameState, "FRA", p_fra, 2, 1, "western")
	GameState.armies[a_fra]["visual_pos"] = c_fra + Vector2(6.0, 2.0)

	# 3) Imperio Otomano (jenizaro TUR: dolama carmesi + faja/penacho esmeralda + alto tocado curvo blanco börk + caballeria arabe + cañon)
	var a_tur: int = GameState.army_sys.create_army(GameState, "TUR", p_tur, 2, 1, "ottoman")
	(GameState.armies[a_tur]["regiments"] as Array).append(GameState.army_sys.create_regiment("artillery", "ottoman", 2.5))
	GameState.army_sys.recalc_army_stats(GameState.armies[a_tur])
	GameState.armies[a_tur]["visual_pos"] = c_tur

	# 4) Granada / Magreb (muslimgfx: caftan carmesi + turbante/faja crema + casco conico + cimitarra + escudo kalkan + caballeria)
	var a_gra: int = GameState.army_sys.create_army(GameState, "GRA", p_gra, 2, 1, "muslim")
	GameState.armies[a_gra]["visual_pos"] = c_gra + Vector2(2.0, -4.0)

	map.units_3d.sync_all()
	var m_c: ArmyModel3D = map.units_3d.get_army_model(a_cas)
	var m_f: ArmyModel3D = map.units_3d.get_army_model(a_fra)
	var m_t: ArmyModel3D = map.units_3d.get_army_model(a_tur)
	var m_g: ArmyModel3D = map.units_3d.get_army_model(a_gra)
	if m_c != null: m_c.body_pivot.rotation.y = 0.42
	if m_f != null: m_f.body_pivot.rotation.y = 0.52
	if m_t != null: m_t.body_pivot.rotation.y = -0.52
	if m_g != null: m_g.body_pivot.rotation.y = -0.40

	var focus_u: Vector2 = (c_cas + c_fra + c_tur + c_gra) * 0.25
	cam.focus_map_px(focus_u + Vector2(3.0, 2.0), 5.5)
	await _frames(20)
	if m_c != null: m_c.body_pivot.rotation.y = 0.42; m_c._target_yaw = 0.42
	if m_f != null: m_f.body_pivot.rotation.y = 0.52; m_f._target_yaw = 0.52
	if m_t != null: m_t.body_pivot.rotation.y = -0.52; m_t._target_yaw = -0.52
	if m_g != null: m_g.body_pivot.rotation.y = -0.40; m_g._target_yaw = -0.40
	await _frames(8)
	get_viewport().get_texture().get_image().save_png(out_dir + "final_2_vestimenta_paises_3d.png")
	print("Saved: final_2_vestimenta_paises_3d.png")

	# =========================================================================
	# CAPTURA 3: Primer Plano Naval en Mar Abierto (Galeon CAS, Galera VEN, Transporte POR) con Emblemas y Estelas
	# =========================================================================
	var open_center := Vector2(2608.0, 712.0)
	var sea_pid: int = GameData.province_at(int(open_center.x), int(open_center.y))
	if sea_pid <= 0 or str(GameData.provinces.get(sea_pid, {}).get("type", "")) != "sea":
		sea_pid = GameData.get_sea_neighbors(p_fra)[0]
		open_center = GameData.province_centroid(sea_pid)
	var sea_nbs := GameData.get_sea_neighbors(sea_pid)
	var dst_sea: int = sea_nbs[0] if not sea_nbs.is_empty() else sea_pid

	var fl_defs: Array = [
		{"tag": "CAS", "type": "big_ship", "off": Vector2(-24.0, -6.0), "yaw": 0.92},
		{"tag": "VEN", "type": "galley", "off": Vector2(0.0, 6.0), "yaw": 0.92},
		{"tag": "POR", "type": "transport", "off": Vector2(24.0, -4.0), "yaw": 0.92},
	]
	var created_fids: Array[int] = []
	for fd_v in fl_defs:
		var fd: Dictionary = fd_v
		var nfid: int = GameState.next_fleet_id
		GameState.next_fleet_id += 1
		var stype: String = str(fd["type"])
		var pos2: Vector2 = open_center + (fd["off"] as Vector2)
		GameState.fleets[nfid] = {
			"id": nfid,
			"owner": str(fd["tag"]),
			"province_id": sea_pid,
			"docked_province": -1,
			"ships": [GameState.naval_sys.create_ship(stype), GameState.naval_sys.create_ship(stype)],
			"ship_count": 2,
			"transport_capacity": 2 if stype == "transport" else 0,
			"min_speed": 6,
			"morale": 2.5,
			"carried_armies": [],
			"target_province": dst_sea,
			"target_dock": -1,
			"travel_days_total": 10,
			"travel_days_elapsed": 3,
			"in_battle_province": -1,
			"retreating": false,
			"exploring": false,
			"months_at_sea": 0,
			"attrition_pct": 0.0,
			"visual_pos": pos2,
		}
		created_fids.append(nfid)

	map.units_3d.sync_all()
	cam.focus_map_px(open_center + Vector2(0.0, 2.0), 6.2)
	await _frames(16)
	for i in created_fids.size():
		var fm: FleetModel3D = map.units_3d.get_fleet_model(created_fids[i])
		if fm != null:
			var yw: float = float((fl_defs[i] as Dictionary)["yaw"])
			fm.hull_pivot.rotation.y = yw
			fm._target_yaw = yw
			fm.set_motion_state(true, false, yw)
	await _frames(26)
	get_viewport().get_texture().get_image().save_png(out_dir + "final_3_flotas_emblemas_estela_3d.png")
	print("Saved: final_3_flotas_emblemas_estela_3d.png")

	get_tree().quit(0)


func _capture_spain_america(out_dir: String) -> void:
	var main := get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var notice_panel: PanelContainer = main.get_node("UI/IconicNoticePanel")

	main._hide_all_bottom_panels()
	notice_panel.visible = false
	GameState.initialize_scenario()

	# a) Crear entrada SPA copiando estructura de CAS
	var cas_base: Dictionary = GameState.countries.get("CAS", {}).duplicate(true)
	cas_base["tag"] = "SPA"
	cas_base["name"] = GameData.country_name("SPA")
	cas_base["capital"] = 217
	cas_base["provinces"] = []
	cas_base["treasury"] = INF
	GameState.countries["SPA"] = cas_base

	# b) Transferir provincias ibéricas de CAS, ARA y GRA a SPA + colonias/ciudades en América
	var spa_provs: Array = []
	for pid_v in GameState.provinces:
		var pid: int = int(pid_v)
		var pmeta: Dictionary = GameData.provinces.get(pid, {})
		if str(pmeta.get("type", "")) != "land":
			continue
		var pst: Dictionary = GameState.provinces[pid]
		var own: String = str(pst.get("owner", ""))
		if own in ["CAS", "ARA", "GRA"]:
			pst["owner"] = "SPA"
			pst["controller"] = "SPA"
			pst["is_colony"] = false
			spa_provs.append(pid)

	var carib_pids: Array[int] = [482, 483, 484, 485, 486, 487, 488, 489, 490, 491, 492, 502]
	var target_amer_pids: Array[int] = []
	for cpid in carib_pids:
		if GameState.provinces.has(cpid):
			target_amer_pids.append(cpid)
	for pid_v in GameState.provinces:
		var pid: int = int(pid_v)
		if pid in target_amer_pids or pid in spa_provs:
			continue
		var pmeta: Dictionary = GameData.provinces.get(pid, {})
		if str(pmeta.get("type", "")) != "land":
			continue
		var pst: Dictionary = GameState.provinces[pid]
		if str(pst.get("owner", "")) != "":
			continue
		var cc: Array = pmeta.get("centroid", [0.0, 0.0])
		var cx: float = float(cc[0])
		var cy: float = float(cc[1])
		if cx >= 1180.0 and cx <= 1760.0 and cy >= 960.0 and cy <= 1240.0:
			target_amer_pids.append(pid)

	for pid in target_amer_pids:
		var pst: Dictionary = GameState.provinces[pid]
		pst["owner"] = "SPA"
		pst["controller"] = "SPA"
		pst["is_colony"] = false
		pst["religion"] = "catholic"
		pst["culture"] = "castillian"
		pst["base_tax"] = maxf(2.0, float(pst.get("base_tax", 1.0)))
		if not (pid in spa_provs):
			spa_provs.append(pid)

	GameState.countries["SPA"]["provinces"] = spa_provs
	for old_t in ["CAS", "ARA", "GRA"]:
		if GameState.countries.has(old_t):
			GameState.countries[old_t]["provinces"] = []

	for aid_v in GameState.armies:
		var a: Dictionary = GameState.armies[aid_v]
		if str(a.get("owner", "")) in ["CAS", "ARA", "GRA"]:
			a["owner"] = "SPA"
	for fid_v in GameState.fleets:
		var fl: Dictionary = GameState.fleets[fid_v]
		if str(fl.get("owner", "")) in ["CAS", "ARA", "GRA"]:
			fl["owner"] = "SPA"

	# c) Iniciar partida como SPA en 1535 y actualizar estación
	GameState.start_game("SPA")
	GameClock.set_state(1535, 6, 15, 49500, 2, true)
	map._update_winter_season(6)

	# d) Descubrir toda Europa, Atlántico y América (sin Terra Incognita cortando el mapa)
	var disc_spa: Dictionary = {}
	for pid_v in GameData.provinces:
		disc_spa[int(pid_v)] = true
	GameState.discovered["SPA"] = disc_spa

	# e) Desplegar Tercios SPA, guerreros AZT/MAY y 3 flotas de Galeones cruzando el Atlántico y el Caribe
	var a_mad: int = GameState.army_sys.create_army(GameState, "SPA", 217, 3, 1, "western")
	if a_mad > 0:
		(GameState.armies[a_mad]["regiments"] as Array).append(GameState.army_sys.create_regiment("artillery", "western", 2.5))
		GameState.army_sys.recalc_army_stats(GameState.armies[a_mad])
		GameState.armies[a_mad]["visual_pos"] = GameData.province_centroid(217)

	var a_hab: int = GameState.army_sys.create_army(GameState, "SPA", 484, 2, 1, "western")
	if a_hab > 0:
		(GameState.armies[a_hab]["regiments"] as Array).append(GameState.army_sys.create_regiment("artillery", "western", 2.5))
		GameState.army_sys.recalc_army_stats(GameState.armies[a_hab])
		GameState.armies[a_hab]["visual_pos"] = GameData.province_centroid(484)

	var a_ctg: int = GameState.army_sys.create_army(GameState, "SPA", 828, 2, 1, "western")
	if a_ctg > 0:
		GameState.armies[a_ctg]["visual_pos"] = GameData.province_centroid(828)

	if GameState.countries.has("AZT") and GameState.provinces.has(852):
		var a_azt: int = GameState.army_sys.create_army(GameState, "AZT", 852, 3, 0, "new_world")
		if a_azt > 0:
			GameState.armies[a_azt]["visual_pos"] = GameData.province_centroid(852)
	if GameState.countries.has("MAY") and GameState.provinces.has(841):
		var a_may: int = GameState.army_sys.create_army(GameState, "MAY", 841, 2, 0, "new_world")
		if a_may > 0:
			GameState.armies[a_may]["visual_pos"] = GameData.province_centroid(841)

	var sea_coords: Array[Vector2] = [Vector2(2120.0, 820.0), Vector2(1820.0, 920.0), Vector2(1540.0, 1020.0)]
	var spa_fids: Array[int] = []
	for sc_pt in sea_coords:
		var spid: int = GameData.province_at(int(sc_pt.x), int(sc_pt.y))
		if spid <= 0 or str(GameData.provinces.get(spid, {}).get("type", "")) != "sea":
			continue
		var snbs := GameData.get_sea_neighbors(spid)
		var dst_s: int = snbs[0] if not snbs.is_empty() else spid
		var nfid: int = GameState.next_fleet_id
		GameState.next_fleet_id += 1
		GameState.fleets[nfid] = {
			"id": nfid,
			"owner": "SPA",
			"province_id": spid,
			"docked_province": -1,
			"ships": [GameState.naval_sys.create_ship("big_ship"), GameState.naval_sys.create_ship("big_ship"), GameState.naval_sys.create_ship("big_ship")],
			"ship_count": 3,
			"transport_capacity": 0,
			"min_speed": 6,
			"morale": 2.5,
			"carried_armies": [],
			"target_province": dst_s,
			"target_dock": -1,
			"travel_days_total": 12,
			"travel_days_elapsed": 4,
			"in_battle_province": -1,
			"retreating": false,
			"exploring": false,
			"months_at_sea": 0,
			"attrition_pct": 0.0,
			"visual_pos": sc_pt,
		}
		spa_fids.append(nfid)

	# f) Refrescar mapa politico, etiquetas 3D, unidades y HUD
	map.set_map_mode(map.MapMode.POLITICAL)
	map.refresh_all_visuals()
	map.units_3d.sync_all()
	GameState.game_started.emit("SPA")
	main.top_hud._refresh_date()
	main.top_hud._refresh_economy()
	alert_bar.refresh_alerts()
	outliner.set_expanded(false)
	minimap.set_collapsed(true)
	notice_panel.visible = false

	# CAPTURA 1: Vista panorámica España + Atlántico + América
	cam.focus_map_px(Vector2(1940.0, 960.0), 0.56)
	await _frames(18)
	for nfid in spa_fids:
		var fm: FleetModel3D = map.units_3d.get_fleet_model(nfid)
		if fm != null:
			fm.hull_pivot.rotation.y = -1.35
			fm._target_yaw = -1.35
			fm.set_motion_state(true, false, -1.35)
	await _frames(8)
	get_viewport().get_texture().get_image().save_png(out_dir + "espana_america_global.png")
	print("Saved: espana_america_global.png")

	# CAPTURA 2: Primer plano América Española (Caribe + Nueva España + Tierra Firme)
	cam.focus_map_px(Vector2(1430.0, 1025.0), 2.35)
	await _frames(20)
	for nfid in spa_fids:
		var fm: FleetModel3D = map.units_3d.get_fleet_model(nfid)
		if fm != null:
			fm.hull_pivot.rotation.y = -1.35
			fm._target_yaw = -1.35
			fm.set_motion_state(true, false, -1.35)
	await _frames(6)
	get_viewport().get_texture().get_image().save_png(out_dir + "espana_america_caribe_nueva_espana.png")
	print("Saved: espana_america_caribe_nueva_espana.png")


func _capture_world_wrap(out_dir: String) -> void:
	var main := get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var notice_panel: PanelContainer = main.get_node("UI/IconicNoticePanel")
	var map_mode_bar: PanelContainer = main.get_node("UI/MapModeBar")

	main._hide_all_bottom_panels()
	notice_panel.visible = false
	GameState.initialize_scenario()
	GameState.start_game("CAS")
	GameState.set_reveal_full_map(true)
	GameClock.set_state(1522, 6, 15, 45000, 2, true)
	map._update_winter_season(6)
	map.set_map_mode(map.MapMode.POLITICAL)
	map.refresh_all_visuals()
	outliner.set_expanded(false)
	minimap.set_collapsed(false)
	main.top_hud._refresh_date()
	main.top_hud._refresh_economy()
	alert_bar.refresh_alerts()

	# Flotas en la costura del Pacifico (ambos lados: 5521 y 116)
	var pac_fids: Array[int] = []
	for spec in [[1672, "CAS", Vector2(5525.0, 860.0)], [1691, "POR", Vector2(115.0, 900.0)], [1675, "MNG", Vector2(5545.0, 1060.0)]]:
		var nfid: int = GameState.next_fleet_id
		GameState.next_fleet_id += 1
		var spid: int = int(spec[0])
		GameState.fleets[nfid] = {
			"id": nfid, "owner": str(spec[1]), "province_id": spid, "docked_province": -1,
			"ships": [GameState.naval_sys.create_ship("big_ship"), GameState.naval_sys.create_ship("big_ship")],
			"ship_count": 2, "transport_capacity": 0, "min_speed": 6, "morale": 2.5,
			"carried_armies": [], "target_province": 1691 if spid == 1672 else 1672, "target_dock": -1,
			"travel_days_total": 10, "travel_days_elapsed": 3, "in_battle_province": -1,
			"retreating": false, "exploring": false, "months_at_sea": 0, "attrition_pct": 0.0,
			"visual_pos": spec[2],
		}
		pac_fids.append(nfid)
	map.units_3d.sync_all()

	# CAPTURA 1: Costura del Pacifico (Asia <-> America continua + barcos 3D + minimapa partido)
	cam.focus_map_px(Vector2(5610.0, 920.0), 0.52)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "wrap_1_costura_pacifico.png")
	print("Saved: wrap_1_costura_pacifico.png")

	# CAPTURA 2: Otro continente (Asia Oriental: Ming y Japon con relieve 3D, unidades y minimapa alineado)
	cam.focus_map_px(Vector2(4740.0, 820.0), 1.65)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "wrap_2_continente_minimapa.png")
	print("Saved: wrap_2_continente_minimapa.png")

	# CAPTURA 3: Persistencia 3D en partida tras alternar modos de mapa, abrir/cerrar ventana y resume
	for m in [1, 2, 3, 0]:
		map_mode_bar.mode_btns[m].pressed.emit()
		await _frames(4)
	main.diplomacy_panel.show_country("FRA")
	await _frames(6)
	main.diplomacy_panel.hide_panel()
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _frames(3)
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	cam.focus_map_px(Vector2(2760.0, 740.0), 2.35)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "wrap_3_persistencia_3d_partida.png")
	print("Saved: wrap_3_persistencia_3d_partida.png")


func _capture_collab_audit(out_dir: String, only_block_a: bool = false) -> void:
	var main := get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var notice_panel: PanelContainer = main.get_node("UI/IconicNoticePanel")

	main._hide_all_bottom_panels()
	notice_panel.visible = false
	GameState.initialize_scenario()
	GameState.start_game("CAS")
	GameClock.set_state(1400, 6, 15, 300, 2, true)
	map._update_winter_season(6)
	map.set_map_mode(map.MapMode.POLITICAL)
	outliner.set_expanded(false)
	minimap.set_collapsed(false)
	main.top_hud._refresh_date()
	main.top_hud._refresh_economy()
	alert_bar.refresh_alerts()

	# CAPTURA A1: Asia Central / Rusia / Ming / Pacifico (Novgorod, Horda de Oro, Timuridas, Ming)
	GameState.set_reveal_full_map(true)
	map.refresh_all_visuals()
	map.units_3d.sync_all()
	cam.focus_map_px(Vector2(4180.0, 610.0), 0.72)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "collab_1_asia_pacifico_limpio.png")
	print("Saved: collab_1_asia_pacifico_limpio.png")

	# CAPTURA A2: Iberia + Atlantico en partida (TI clasica activa, minimapa visible/legible, flota CAS reducida)
	GameState.set_reveal_full_map(false)
	map.refresh_all_visuals()
	map.units_3d.sync_all()
	minimap.set_collapsed(false)
	cam.focus_map_px(Vector2(2625.0, 745.0), 1.95)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "collab_2_iberia_atlantico_minimapa.png")
	print("Saved: collab_2_iberia_atlantico_minimapa.png")

	if only_block_a:
		return

	# CAPTURA B3: EventPopup con el evento 728 real en espanol limpio
	var ev728: Dictionary = GameState.event_sys.find_event_by_id(728)
	if not ev728.is_empty():
		GameState.event_sys.fire_event(GameState, "CAS", ev728, 217)
	await _frames(10)
	get_viewport().get_texture().get_image().save_png(out_dir + "collab_3_evento_728_espanol.png")
	print("Saved: collab_3_evento_728_espanol.png")
	GameState.event_sys.resolve_player_event(GameState, 0)
	main.event_popup.visible = false
	await _frames(4)

	# CAPTURA B4a: Gobierno abierto en espanol con todos los botones legibles y sin chocar con Outliner
	outliner.set_expanded(true)
	main._on_open_country_panel()
	await _frames(10)
	get_viewport().get_texture().get_image().save_png(out_dir + "collab_4a_gobierno_ui.png")
	print("Saved: collab_4a_gobierno_ui.png")
	main.country_panel.hide_panel()

	# CAPTURA B4b: Diplomacia abierta contra FRA/POR en espanol con botones legibles y sin chocar con Outliner
	main.diplomacy_panel.show_country("FRA")
	await _frames(10)
	get_viewport().get_texture().get_image().save_png(out_dir + "collab_4b_diplomacia_ui.png")
	print("Saved: collab_4b_diplomacia_ui.png")
	main.diplomacy_panel.hide_panel()


func _capture_era_selector(out_dir: String) -> void:
	var main := get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var notice_panel: PanelContainer = main.get_node("UI/IconicNoticePanel")

	main._hide_all_bottom_panels()
	notice_panel.visible = false
	GameState.return_to_country_select()
	await _frames(4)
	minimap.set_collapsed(false)
	if main.era_selector_panel != null and main.era_selector_panel._collapsed:
		main.era_selector_panel._toggle()

	# CAPTURA 1: Lobby en 1492.1.1 (Marcadores en espanol, controles Ano/Mes/Dia, minimapa y fronteras 1492)
	GameState.set_scenario_date(1492, 1, 1)
	cam.focus_map_px(Vector2(2790.0, 665.0), 1.05)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "era_1_lobby_1492.png")
	print("Saved: era_1_lobby_1492.png")

	# CAPTURA 2: Lobby en fecha tardia del siglo XVIII (1776.7.4: USA, GBR, SPA, Atlantico/Europa)
	GameState.set_scenario_date(1776, 7, 4)
	cam.focus_map_px(Vector2(1840.0, 650.0), 0.68)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "era_2_lobby_1776.png")
	print("Saved: era_2_lobby_1776.png")

	# CAPTURA 3: Partida iniciada en 1492 con Castilla (Tesoro infinito, minimapa visible, unidades 3D limpias)
	GameState.set_scenario_date(1492, 1, 1)
	await _frames(4)
	GameState.start_game("CAS")
	outliner.set_expanded(false)
	minimap.set_collapsed(false)
	notice_panel.visible = false
	main.top_hud._refresh_date()
	main.top_hud._refresh_economy()
	alert_bar.refresh_alerts()
	cam.focus_map_px(Vector2(2660.0, 745.0), 1.95)
	await _frames(20)
	get_viewport().get_texture().get_image().save_png(out_dir + "era_3_partida_1492.png")
	print("Saved: era_3_partida_1492.png")


func _capture_eu4_events(out_dir: String) -> void:
	var main: Node = get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var notice_panel: PanelContainer = main.get_node("UI/IconicNoticePanel")

	main._hide_all_bottom_panels()
	notice_panel.visible = false
	GameState.return_to_country_select()
	await _frames(4)
	minimap.set_collapsed(false)
	if main.era_selector_panel != null and main.era_selector_panel._collapsed:
		main.era_selector_panel._toggle()

	# CAPTURA 1: Panel de Opciones del Lobby (Normal/Ironman, Naciones Afortunadas, Dificultad) junto al selector 1492
	GameState.set_scenario_date(1492, 1, 1)
	await _frames(4)
	main._on_lobby_options_requested()
	cam.focus_map_px(Vector2(2760.0, 680.0), 1.05)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "eu4_1_lobby_opciones_1492.png")
	print("Saved: eu4_1_lobby_opciones_1492.png")

	# CAPTURA 2: EventPopup mostrando un DHE historico encadenado (La Boda Iberica) en espanol limpio
	main.lobby_options_panel.hide()
	GameState.set_scenario_date(1469, 10, 1)
	await _frames(4)
	GameState.start_game("CAS")
	GameClock.set_state(1469, 10, 1, 25550, 2, true)
	map._update_winter_season(10)
	outliner.set_expanded(true)
	minimap.set_collapsed(false)
	notice_panel.visible = false
	main.top_hud._refresh_date()
	main.top_hud._refresh_economy()
	alert_bar.refresh_alerts()
	cam.focus_map_px(Vector2(2680.0, 725.0), 1.95)
	await _frames(4)
	var drain: int = 0
	while not GameState.pending_player_event.is_empty() and drain < 8:
		GameState.event_sys.resolve_player_event(GameState, 0)
		drain += 1
	if GameState.country_flags.has("CAS"):
		(GameState.country_flags["CAS"] as Dictionary).erase("iberian_wedding")
	GameState.fired_once_events.erase("dhe_iberian_wedding")
	var ev_wedding: Dictionary = GameState.event_sys.find_event_by_key("dhe_iberian_wedding")
	if not ev_wedding.is_empty():
		GameState.event_sys.fire_event(GameState, "CAS", ev_wedding, -1)
	await _frames(14)
	get_viewport().get_texture().get_image().save_png(out_dir + "eu4_2_dhe_boda_iberica.png")
	print("Saved: eu4_2_dhe_boda_iberica.png")
	if not GameState.pending_player_event.is_empty():
		GameState.event_sys.resolve_player_event(GameState, 0)
	main.event_popup.visible = false
	await _frames(4)

	# CAPTURA 3: Desastre activo (Guerra Campesina) con DisasterPanel + alerta en AlertBar sin chocar con Outliner
	GameState.return_to_country_select()
	await _frames(3)
	GameState.set_scenario_date(1492, 1, 1)
	await _frames(4)
	GameState.start_game("CAS")
	GameClock.set_state(1492, 6, 15, 33840, 2, true)
	map._update_winter_season(6)
	GameState.wars.clear()
	var cas_c: Dictionary = GameState.countries["CAS"]
	cas_c["stability"] = -2
	cas_c["war_exhaustion"] = 8.0
	cas_c["manpower"] = 0.0
	GameState.active_disasters["CAS"] = "peasants_war"
	GameState.disaster_progress["CAS"] = {"peasants_war": 100.0, "internal_conflicts": 42.0}
	GameState.tech_sys.recalculate_country_modifiers(GameState, "CAS")
	GameState.tech_sys.refresh_country_revolt_risk(GameState, "CAS")
	GameState.economy.recalculate_country("CAS", GameState)
	outliner.set_expanded(true)
	minimap.set_collapsed(false)
	notice_panel.visible = false
	main.top_hud._refresh_date()
	main.top_hud._refresh_economy()
	alert_bar.refresh_alerts()
	main._hide_all_bottom_panels()
	main.disaster_panel.show_panel()
	cam.focus_map_px(Vector2(2680.0, 725.0), 1.95)
	await _frames(16)
	get_viewport().get_texture().get_image().save_png(out_dir + "eu4_3_desastre_activo.png")
	print("Saved: eu4_3_desastre_activo.png")


func _capture_eu3_visual_audit(out_dir: String) -> void:
	var main: Node = get_parent()
	var cam: Camera3D = main.get_node("Camera3D")
	var map: Node3D = main.get_node("Map")
	var alert_bar: Control = main.get_node("UI/AlertBar")
	var outliner: PanelContainer = main.get_node("UI/OutlinerPanel")
	var minimap: PanelContainer = main.get_node("UI/MinimapPanel")
	var notice_panel: PanelContainer = main.get_node("UI/IconicNoticePanel")

	main._hide_all_bottom_panels()
	notice_panel.visible = false
	GameState.ai_sys.enabled = false

	# CAPTURA 1: Modo Politico de cerca (Islas Britanicas en 1453: relieve/nieve, borde oscuro, coronas, puertos, nombres de mar y unidades)
	GameState.return_to_country_select()
	await _frames(3)
	GameState.set_scenario_date(1453, 12, 20)
	await _frames(4)
	GameState.start_game("SCO")
	GameClock.set_state(1453, 12, 20, 19780, 2, true)
	map._update_winter_season(12)
	map.set_map_mode(map.MapMode.POLITICAL)
	main.map_mode_bar.set_active_mode(map.MapMode.POLITICAL)
	outliner.set_expanded(false)
	minimap.set_collapsed(false)
	notice_panel.visible = false
	main.top_hud._refresh_mode()
	alert_bar.refresh_alerts()
	var sco_cap: int = int((GameState.countries.get("SCO", {}) as Dictionary).get("capital", 248))
	var eng_north: int = 246 if GameData.provinces.has(246) else sco_cap
	var focus_uk: Vector2 = (GameData.province_centroid(sco_cap) + GameData.province_centroid(eng_north)) * 0.5 + Vector2(-18.0, 18.0)
	cam.focus_map_px(focus_uk, 2.35)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "v1_politico_cerca.png")
	print("Saved: v1_politico_cerca.png")

	# CAPTURA 2: Modo Politico alejado (Vista Atlas de Europa 1453 con papel, cuadricula, nombres grandes, ocupacion y minimapa pergamino)
	GameState.return_to_country_select()
	await _frames(3)
	GameState.set_scenario_date(1453, 5, 29)
	await _frames(4)
	GameState.start_game("ENG")
	GameClock.set_state(1453, 5, 29, 19580, 2, true)
	map._update_winter_season(5)
	map.set_map_mode(map.MapMode.POLITICAL)
	main.map_mode_bar.set_active_mode(map.MapMode.POLITICAL)
	# Asegurar franjas diagonales de ocupacion visibles en Europa del Este si no hay ocupacion en curso
	var occ_cnt: int = 0
	for pid_v in GameState.provinces:
		var pst: Dictionary = GameState.provinces[pid_v]
		if str(pst.get("owner", "")) != "" and str(pst.get("controller", "")) != str(pst.get("owner", "")):
			occ_cnt += 1
	if occ_cnt == 0 and GameState.countries.has("LIT"):
		var lit_provs: Array = GameState.countries["LIT"].get("provinces", [])
		for i in mini(2, lit_provs.size()):
			var lpid: int = int(lit_provs[i])
			GameState.provinces[lpid]["controller"] = "MOS" if GameState.countries.has("MOS") else "TUR"
			map.refresh_owner(lpid)
	outliner.set_expanded(false)
	minimap.set_collapsed(false)
	notice_panel.visible = false
	main.top_hud._refresh_mode()
	alert_bar.refresh_alerts()
	cam.focus_map_px(Vector2(2965.0, 560.0), 0.62)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "v2_atlas_europa.png")
	print("Saved: v2_atlas_europa.png")

	# CAPTURA 3: Modo Terreno de cerca (Francia / Canal de la Mancha en 1453: praderas, rios, bosques, castillos y heraldica 3D)
	GameState.return_to_country_select()
	await _frames(3)
	GameState.set_scenario_date(1453, 10, 12)
	await _frames(4)
	GameState.start_game("FRA")
	GameClock.set_state(1453, 10, 12, 19715, 2, true)
	map._update_winter_season(10)
	map.set_map_mode(map.MapMode.TERRAIN)
	main.map_mode_bar.set_active_mode(map.MapMode.TERRAIN)
	outliner.set_expanded(false)
	minimap.set_collapsed(false)
	notice_panel.visible = false
	main.top_hud._refresh_mode()
	alert_bar.refresh_alerts()
	var paris_pid: int = int((GameState.countries.get("FRA", {}) as Dictionary).get("capital", 183))
	cam.focus_map_px(GameData.province_centroid(paris_pid) + Vector2(-18.0, -24.0), 2.25)
	await _frames(18)
	get_viewport().get_texture().get_image().save_png(out_dir + "v3_terreno_francia_1453.png")
	print("Saved: v3_terreno_francia_1453.png")

	# CAPTURA 4: Partida en vivo con Velocidad 5 activa y cronica inferior mostrando actividad IA en espanol
	GameState.ai_sys.enabled = true
	map.set_map_mode(map.MapMode.POLITICAL)
	main.map_mode_bar.set_active_mode(map.MapMode.POLITICAL)
	GameClock.set_state(1453, 10, 12, 19715, 5, false)
	for _step in 36:
		await _frames(2)
		if not GameState.pending_player_event.is_empty():
			GameState.event_sys.resolve_player_event(GameState, 0)
			main.event_popup.visible = false
		if GameClock.paused:
			GameClock.set_paused(false)
	main.top_hud._refresh_mode()
	main.top_hud._refresh_clock_controls()
	main.event_log_panel.set_expanded(false)
	main.event_log_panel.refresh()
	alert_bar.refresh_alerts()
	cam.focus_map_px(Vector2(2830.0, 625.0), 1.35)
	await _frames(8)
	get_viewport().get_texture().get_image().save_png(out_dir + "v4_vel5_ia_en_vivo.png")
	print("Saved: v4_vel5_ia_en_vivo.png (speed=%d paused=%s date=%s logs=%d)" % [
		GameClock.speed, str(GameClock.paused), GameClock.format_date(),
		GameState.authenticity_sys.event_log.size() if GameState.authenticity_sys != null else 0])
