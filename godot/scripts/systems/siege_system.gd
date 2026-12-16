class_name SiegeSystem
extends RefCounted
## Sistema de suministro, desgaste (atricion), fortalezas y asedios (auditado en CSiegeCombat 0x6b9460).


func _siege_cfg(key: String, default_val: Variant) -> Variant:
	var cfg: Dictionary = GameData.combat_defines.get("siege", {})
	return cfg.get(key, default_val)


func _is_winter_month() -> bool:
	return GameClock.month >= 11 or GameClock.month <= 3


func get_winter_severity(pid: int) -> float:
	if not _is_winter_month():
		return 0.0
	var clim := GameData.get_province_climate(pid)
	var m := GameClock.month
	if clim == "severe_winter":
		return 1.0 if (m == 12 or m == 1 or m == 2) else 0.65
	if clim == "normal_winter":
		return 0.85 if (m == 12 or m == 1 or m == 2) else 0.45
	if clim == "mild_winter":
		return 0.55 if (m == 12 or m == 1 or m == 2) else 0.20
	return 0.0


func get_supply_limit(state: Node, pid: int, tag: String) -> float:
	if not GameData.provinces.has(pid):
		return 1.0
	var pmeta: Dictionary = GameData.provinces[pid]
	if pmeta.get("type", "") != "land":
		return 1.0
	var pst: Dictionary = state.provinces.get(pid, {})
	var terrain := GameData.get_province_terrain(pid)
	var base := float(terrain.get("supply_limit", 4))
	base += float(pst.get("base_tax", 1.0)) * 0.5
	base += float(pst.get("fort_level", 0)) * 0.5

	var owner := str(pst.get("owner", ""))
	var ctl := str(pst.get("controller", owner))
	var friendly := (ctl == tag or owner == tag)
	var limit := base * (2.0 if friendly else 1.0)

	var clim := GameData.get_province_climate(pid)
	var wsev := get_winter_severity(pid)
	if wsev > 0.01:
		limit -= (3.5 if clim == "severe_winter" else (2.2 if clim == "normal_winter" else 1.0)) * wsev
	elif clim == "tropical":
		limit -= 1.0
	return maxf(1.0, snappedf(limit, 0.5))


func _build_province_weights(state: Node) -> Dictionary:
	var wmap: Dictionary = {}
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		var tr := int(a.get("troops", 0))
		if tr > 0 and int(a.get("embarked_fleet_id", -1)) <= 0:
			var pid := int(a.get("province_id", -1))
			if pid > 0:
				wmap[pid] = float(wmap.get(pid, 0.0)) + maxf(1.0, float(tr) / 1000.0)
	return wmap


func _province_army_weight(state: Node, pid: int, weight_cache: Dictionary = {}) -> float:
	if not weight_cache.is_empty():
		return float(weight_cache.get(pid, 0.0))
	var total := 0.0
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("embarked_fleet_id", -1)) <= 0 and int(a.get("province_id", -1)) == pid and int(a.get("troops", 0)) > 0:
			total += maxf(1.0, float(a.get("troops", 0)) / 1000.0)
	return total


func calc_attrition_pct(state: Node, pid: int, army: Dictionary, weight_cache: Dictionary = {}) -> float:
	if int(army.get("embarked_fleet_id", -1)) > 0 or int(army.get("troops", 0)) <= 0 or int(army.get("in_battle_province", -1)) > 0:
		return 0.0
	var tag := str(army.get("owner", ""))
	var limit := get_supply_limit(state, pid, tag)
	var weight := _province_army_weight(state, pid, weight_cache)
	var attr := 0.0
	if weight > limit:
		attr += (weight - limit) * 1.5
		var terrain := GameData.get_province_terrain(pid)
		attr += float(terrain.get("attrition", 0))
	var clim := GameData.get_province_climate(pid)
	var wsev := get_winter_severity(pid)
	var pst_w: Dictionary = state.provinces.get(pid, {})
	var friendly_w := (str(pst_w.get("owner", "")) == tag or str(pst_w.get("controller", "")) == tag)
	if wsev > 0.01:
		if clim == "severe_winter" and (not friendly_w or GameClock.month == 12 or GameClock.month == 1 or GameClock.month == 2 or weight > limit * 0.75):
			attr += 5.0 * wsev
		elif clim == "normal_winter" and (not friendly_w or weight > limit * 0.80):
			attr += 3.0 * wsev
		elif clim == "mild_winter" and (not friendly_w or weight > limit * 0.85):
			attr += 1.5 * wsev
	elif clim == "tropical" and str(pst_w.get("owner", "")) != tag:
		attr += 2.0
	return clampf(attr, 0.0, 15.0)


func refresh_all_attrition(state: Node) -> void:
	var wcache := _build_province_weights(state)
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		var pid := int(a.get("province_id", -1))
		a["attrition_pct"] = calc_attrition_pct(state, pid, a, wcache) if pid > 0 else 0.0


func apply_attrition_to_army(state: Node, army: Dictionary, scale: float = 1.0, weight_cache: Dictionary = {}) -> int:
	var pid := int(army.get("province_id", -1))
	if pid <= 0 or int(army.get("in_battle_province", -1)) > 0:
		return 0
	var base_pct := calc_attrition_pct(state, pid, army, weight_cache)
	army["attrition_pct"] = base_pct
	var pct := base_pct * scale
	if pct <= 0.01:
		return 0
	var lost_total := 0
	for reg in army.get("regiments", []):
		var s := int(reg.get("strength", 0))
		if s <= 1:
			continue
		var loss := maxi(1, int(round(float(s) * pct / 100.0)))
		var ns := maxi(1, s - loss)
		reg["strength"] = ns
		lost_total += (s - ns)
	if lost_total > 0:
		state.army_sys.recalc_army_stats(army)
	return lost_total


func on_month_passed(state: Node) -> void:
	var wcache := _build_province_weights(state)
	var changed := false
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if apply_attrition_to_army(state, a, 1.0, wcache) > 0:
			changed = true
	if changed:
		state.armies_changed.emit()


func check_province_siege(state: Node, pid: int) -> void:
	if pid <= 0 or not state.provinces.has(pid):
		return
	if GameData.provinces.get(pid, {}).get("type", "") != "land":
		return
	if state.battles.has(pid):
		return

	var pst: Dictionary = state.provinces[pid]
	var owner := str(pst.get("owner", ""))
	if owner == "":
		return
	var ctl := str(pst.get("controller", owner))

	var hostiles: Array[int] = []
	var besieger_tag := ""
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("province_id", -1)) != pid:
			continue
		if bool(a.get("retreating", false)) or int(a.get("in_battle_province", -1)) > 0 or int(a.get("troops", 0)) <= 0:
			continue
		if int(a.get("embarked_fleet_id", -1)) > 0 or int(a.get("target_province", -1)) > 0:
			continue
		var atag := str(a.get("owner", ""))
		if state.are_at_war(atag, ctl):
			if besieger_tag == "":
				besieger_tag = atag
			if atag == besieger_tag or state.are_at_war(atag, ctl):
				hostiles.append(int(aid))

	if hostiles.is_empty():
		if state.sieges.has(pid):
			state.sieges.erase(pid)
			state.sieges_changed.emit()
		return

	var fort_lvl := int(pst.get("fort_level", 0))
	if fort_lvl <= 0:
		_occupy_province(state, pid, besieger_tag)
		return

	if not state.sieges.has(pid):
		var garr_per := int(_siege_cfg("garrison_per_level", 1000))
		var base_cycle := int(_siege_cfg("cycle_days", 30))
		var t_def := GameData.get_terrain_defence(pid)
		var cycle := int(round(float(base_cycle) * (1.0 + float(t_def) * 0.05)))
		state.sieges[pid] = {
			"province_id": pid,
			"besieger_tag": besieger_tag,
			"defender_tag": ctl,
			"fort_level": fort_lvl,
			"garrison": fort_lvl * garr_per,
			"max_garrison": fort_lvl * garr_per,
			"progress": 0,
			"breach": false,
			"day_in_cycle": 0,
			"cycle_days": maxi(10, cycle),
			"total_days": 0,
			"last_roll": 0,
			"last_event": "Asedio iniciado",
			"assaulting": false,
			"stalled": false,
		}
		state.sieges_changed.emit()


func _occupy_province(state: Node, pid: int, new_controller: String) -> void:
	var pst: Dictionary = state.provinces[pid]
	pst["controller"] = new_controller
	var was_siege: bool = state.sieges.has(pid)
	var siege_info: Dictionary = state.sieges.get(pid, {})
	if was_siege:
		state.sieges.erase(pid)
	state.last_siege_result = {
		"province_id": pid,
		"winner_tag": new_controller,
		"loser_tag": str(siege_info.get("defender_tag", pst.get("owner", ""))),
		"fort_level": int(pst.get("fort_level", 0)),
		"days": int(siege_info.get("total_days", 0)),
	}
	var pname := str(GameData.provinces.get(pid, {}).get("name", "Provincia %d" % pid))
	if state.authenticity_sys != null and was_siege:
		var def_tag := str(siege_info.get("defender_tag", ""))
		if state.is_player(new_controller):
			state.authenticity_sys.add_log(state, "siege", "Asedio ganado en %s." % pname, pid)
			state.authenticity_sys.push_iconic_notice(state, "siege_won", "Asedio Ganado",
					"Nuestras tropas han tomado la fortaleza de %s tras %d días de asedio." % [pname, int(siege_info.get("total_days", 0))],
					pid, "siege_won")
		elif state.is_player(def_tag):
			state.authenticity_sys.add_log(state, "siege", "Hemos perdido el asedio de %s ante %s." % [pname, GameData.country_name(new_controller)], pid)
			state.authenticity_sys.push_iconic_notice(state, "siege_lost", "Fortaleza Perdida",
					"%s ha capturado nuestra plaza de %s." % [GameData.country_name(new_controller), pname],
					pid, "revolt")
	state.province_controller_changed.emit(pid, new_controller)
	state.diplomacy_sys.recalc_all_warscores(state)
	state.wars_changed.emit()
	state.siege_ended.emit(state.last_siege_result)
	state.sieges_changed.emit()


func get_siege_troops_and_artillery(state: Node, pid: int, besieger_tag: String) -> Vector2i:
	var troops := 0
	var art_regs := 0
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("province_id", -1)) != pid or bool(a.get("retreating", false)) or int(a.get("in_battle_province", -1)) > 0:
			continue
		if int(a.get("embarked_fleet_id", -1)) > 0 or int(a.get("target_province", -1)) > 0:
			continue
		var own := str(a.get("owner", ""))
		if own == besieger_tag or state.are_at_war(own, str(state.provinces.get(pid, {}).get("controller", ""))):
			troops += int(a.get("troops", 0))
			for reg in a.get("regiments", []):
				if str(reg.get("type", "")) == "artillery" and int(reg.get("strength", 0)) >= 500:
					art_regs += 1
	return Vector2i(troops, art_regs)


func start_assault(state: Node, pid: int) -> bool:
	if not state.sieges.has(pid):
		return false
	var sg: Dictionary = state.sieges[pid]
	if bool(sg.get("stalled", false)) or bool(sg.get("assaulting", false)):
		return false
	sg["assaulting"] = true
	sg["last_event"] = "Asalto en curso"
	state.sieges_changed.emit()
	return true


func on_day_passed(state: Node) -> void:
	# Actualizar desgaste cada 5 dias (se aplica mensualmente, no hace falta recalcular los 250 ejercitos cada dia)
	if (GameClock.total_days % 5) == 0:
		refresh_all_attrition(state)

	# Escanear SOLO provincias donde haya un ejercito de otro controlador (evita escanear 200 provincias amigas al dia)
	var check_pids: Dictionary = {}
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		var pid := int(a.get("province_id", -1))
		if pid <= 0 or bool(a.get("retreating", false)) or int(a.get("in_battle_province", -1)) > 0 \
				or int(a.get("target_province", -1)) > 0 or int(a.get("embarked_fleet_id", -1)) > 0:
			continue
		var pst: Dictionary = state.provinces.get(pid, {})
		var ctl := str(pst.get("controller", pst.get("owner", "")))
		if ctl != "" and str(a.get("owner", "")) != ctl:
			check_pids[pid] = true
	for pid in state.sieges.keys():
		check_pids[int(pid)] = true
	for pid in check_pids:
		check_province_siege(state, int(pid))

	if state.sieges.is_empty():
		return

	var max_prog := int(_siege_cfg("max_progress", 8))
	var garr_per := int(_siege_cfg("garrison_per_level", 1000))
	var pids: Array = state.sieges.keys()
	var any_update := false
	for pid_v in pids:
		var pid := int(pid_v)
		if not state.sieges.has(pid):
			continue
		if state.battles.has(pid):
			continue
		var sg: Dictionary = state.sieges[pid]
		var btag := str(sg["besieger_tag"])
		var ta := get_siege_troops_and_artillery(state, pid, btag)
		var troops := ta.x
		var art_regs := ta.y
		var min_req := maxi(1000, int(sg["fort_level"]) * garr_per)
		if troops <= 0:
			state.sieges.erase(pid)
			any_update = true
			continue
		if troops < min_req:
			sg["stalled"] = true
			sg["assaulting"] = false
			sg["last_event"] = "Tropas insuficientes (%d/%d)" % [troops, min_req]
			any_update = true
			continue
		sg["stalled"] = false
		sg["total_days"] = int(sg["total_days"]) + 1
		any_update = true

		# Asalto diario si esta activo
		if bool(sg.get("assaulting", false)):
			_tick_assault(state, pid, sg)
			continue

		sg["day_in_cycle"] = int(sg["day_in_cycle"]) + 1
		if int(sg["day_in_cycle"]) < int(sg["cycle_days"]):
			continue

		# Fin de ciclo de 30 dias: tirada auditada de CSiegeCombat (0x6b9460)
		sg["day_in_cycle"] = 0
		var raw_roll := randi() % 10
		var art_bonus := mini(3, art_regs)
		var breach_bonus := 2 if bool(sg["breach"]) else 0
		var total := raw_roll + int(sg["progress"]) + art_bonus + breach_bonus - int(sg["fort_level"])
		sg["last_roll"] = raw_roll

		var garr := int(sg["garrison"])
		if total >= 13 or garr < 100:
			sg["last_event"] = "Rendición"
			_occupy_province(state, pid, btag)
		elif total == 12:
			sg["progress"] = mini(max_prog, int(sg["progress"]) + 2)
			sg["garrison"] = maxi(0, int(round(float(garr) * 0.90)))
			sg["last_event"] = "Deserción de defensores (+2)"
		elif raw_roll == 9 or total >= 10:
			sg["breach"] = true
			sg["progress"] = mini(max_prog, int(sg["progress"]) + 2)
			sg["garrison"] = maxi(0, int(round(float(garr) * 0.95)))
			sg["last_event"] = "¡Brecha en murallas! (+2)"
		elif total >= 8:
			sg["progress"] = mini(max_prog, int(sg["progress"]) + 3)
			sg["garrison"] = maxi(0, int(round(float(garr) * 0.95)))
			sg["last_event"] = "Escasez de agua (+3)"
		elif total >= 5:
			sg["progress"] = mini(max_prog, int(sg["progress"]) + 1)
			sg["garrison"] = maxi(0, int(round(float(garr) * 0.95)))
			sg["last_event"] = "Escasez de alimentos (+1)"
		else:
			sg["last_event"] = "Sin cambios (Status quo)"

		if state.sieges.has(pid) and int(sg["garrison"]) <= 0:
			_occupy_province(state, pid, btag)

	if any_update:
		state.sieges_changed.emit()


func _tick_assault(state: Node, pid: int, sg: Dictionary) -> void:
	var btag := str(sg["besieger_tag"])
	var inf_regs: Array[Dictionary] = []
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("embarked_fleet_id", -1)) <= 0 and int(a.get("province_id", -1)) == pid and str(a.get("owner", "")) == btag and not bool(a.get("retreating", false)):
			for reg in a.get("regiments", []):
				if str(reg.get("type", "")) == "infantry" and int(reg.get("strength", 0)) > 0 and float(reg.get("morale", 0.0)) > 0.1:
					inf_regs.append(reg)
	if inf_regs.is_empty():
		sg["assaulting"] = false
		sg["last_event"] = "Asalto detenido (sin moral)"
		return

	var atk_loss_m := float(_siege_cfg("assault_attacker_loss", 1.0))
	var def_loss_m := float(_siege_cfg("assault_defender_loss", 0.05))
	var breach_mult := 2.0 if bool(sg["breach"]) else 0.7
	var total_inf := 0
	for reg in inf_regs:
		total_inf += int(reg["strength"])
	var roll := randi() % 10
	var garr := int(sg["garrison"])
	var def_kill := maxi(25, int(round(float(total_inf) * def_loss_m * breach_mult * (0.5 + float(roll) * 0.1))))
	sg["garrison"] = maxi(0, garr - def_kill)

	var atk_kill_total := maxi(30, int(round(float(garr) * 0.08 * atk_loss_m / breach_mult)))
	var per_reg := maxi(5, int(round(float(atk_kill_total) / float(inf_regs.size()))))
	for reg in inf_regs:
		reg["strength"] = maxi(0, int(reg["strength"]) - per_reg)
		reg["morale"] = maxf(0.0, float(reg["morale"]) - 0.25)
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("embarked_fleet_id", -1)) <= 0 and int(a.get("province_id", -1)) == pid and str(a.get("owner", "")) == btag:
			state.army_sys.recalc_army_stats(a)
	state.armies_changed.emit()

	if int(sg["garrison"]) <= 0:
		_occupy_province(state, pid, btag)


func get_siege_progress_pct(sg: Dictionary) -> int:
	var max_p := maxi(1, int(_siege_cfg("max_progress", 8)))
	return clampi(int(round(float(sg.get("progress", 0)) / float(max_p) * 100.0)), 0, 100)
