class_name NavalSystem
extends RefCounted
## Sistema naval: flotas, puertos, construccion, navegacion, atricion/reparacion, transporte y combate naval.

var _next_naval_battle_id: int = 1


func _ship_cost_gold(ship_type: String) -> float:
	match ship_type:
		"big_ship":
			return float(GameData.defines.get("big_ship_cost", 50.0))
		"light_ship":
			return float(GameData.defines.get("light_ship_cost", 20.0))
		"galley":
			return float(GameData.defines.get("galley_cost", 10.0))
		_:
			return float(GameData.defines.get("transport_cost", 12.0))


func get_ship_build_days(ship_type: String) -> int:
	match ship_type:
		"big_ship":
			return int(GameData.defines.get("big_ship_time", 365))
		"light_ship":
			return int(GameData.defines.get("light_ship_time", 180))
		"galley":
			return int(GameData.defines.get("galley_time", 180))
		_:
			return int(GameData.defines.get("transport_time", 180))


func create_ship(ship_type: String) -> Dictionary:
	var uid := GameData.get_default_ship_id(ship_type)
	var u := GameData.get_unit(uid)
	var max_mor := float(GameData.combat_defines.get("base_max_morale", 2.5))
	return {
		"type": ship_type,
		"unit_id": uid,
		"hull": 100.0,
		"max_hull": 100.0,
		"morale": max_mor,
		"max_morale": max_mor,
		"hull_size": maxi(8, int(u.get("hull_size", 12))),
		"cannons": maxi(5, int(u.get("base_cannons", 10))),
		"sail_speed": maxi(4, int(u.get("sail_speed", 6))),
	}


func recalc_fleet_stats(fleet: Dictionary) -> void:
	var ships: Array = fleet.get("ships", [])
	var tr_cap := 0
	var min_spd := 10
	var mor_sum := 0.0
	for sh in ships:
		if str(sh.get("type", "")) == "transport":
			tr_cap += 1
		min_spd = mini(min_spd, maxi(3, int(sh.get("sail_speed", 6))))
		mor_sum += float(sh.get("morale", 2.5))
	fleet["ship_count"] = ships.size()
	fleet["transport_capacity"] = tr_cap
	fleet["min_speed"] = min_spd
	fleet["morale"] = mor_sum / float(ships.size()) if not ships.is_empty() else 0.0


func init_starting_fleets(state: Node) -> void:
	state.fleets.clear()
	state.next_fleet_id = 1
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		var port_pid := _pick_home_port(state, c)
		if port_pid <= 0:
			continue
		var total_tax := float(c.get("total_base_tax", 5.0))
		var ships: Array = []
		if total_tax >= 35.0:
			ships.append(create_ship("big_ship"))
			ships.append(create_ship("big_ship"))
		else:
			ships.append(create_ship("galley"))
			if total_tax >= 18.0:
				ships.append(create_ship("galley"))
		var n_tr := clampi(int(round(total_tax / 14.0)), 1, 4)
		for i in n_tr:
			ships.append(create_ship("transport"))

		var fid: int = state.next_fleet_id
		state.next_fleet_id += 1
		var sea_nbs := GameData.get_sea_neighbors(port_pid)
		var sea_pid := sea_nbs[0] if not sea_nbs.is_empty() else port_pid
		var fleet := {
			"id": fid,
			"owner": tag,
			"province_id": sea_pid,
			"docked_province": port_pid,
			"ships": ships,
			"ship_count": ships.size(),
			"transport_capacity": n_tr,
			"min_speed": 5,
			"morale": 2.5,
			"carried_armies": [],
			"target_province": -1,
			"target_dock": -1,
			"travel_days_total": 0,
			"travel_days_elapsed": 0,
			"in_battle_province": -1,
			"retreating": false,
			"exploring": false,
			"months_at_sea": 0,
			"attrition_pct": 0.0,
			"visual_pos": GameData.province_port_pos(port_pid),
		}
		recalc_fleet_stats(fleet)
		state.fleets[fid] = fleet


func _pick_home_port(state: Node, c: Dictionary) -> int:
	var cap := int(c.get("capital", 0))
	if cap > 0 and GameData.is_coastal(cap) and state.provinces.has(cap) and str(state.provinces[cap].get("owner", "")) == str(c["tag"]):
		return cap
	var best_pid := 0
	var best_tax := -1.0
	for pid in c.get("provinces", []):
		var ipid := int(pid)
		if GameData.is_coastal(ipid):
			var t := float(state.provinces.get(ipid, {}).get("base_tax", 0.0))
			if t > best_tax:
				best_tax = t
				best_pid = ipid
	return best_pid


func can_build_ship(state: Node, pid: int, ship_type: String) -> Dictionary:
	if not GameData.is_coastal(pid) or not state.provinces.has(pid):
		return {"ok": false, "reason": "No es provincia costera"}
	var pst: Dictionary = state.provinces[pid]
	var tag := str(pst.get("owner", ""))
	if tag == "" or str(pst.get("controller", tag)) != tag or bool(pst.get("is_colony", false)):
		return {"ok": false, "reason": "Puerto no disponible"}
	if state.battles.has(pid) or state.sieges.has(pid):
		return {"ok": false, "reason": "En combate/asedio"}
	var cost := _ship_cost_gold(ship_type)
	if not state.can_afford(tag, cost):
		return {"ok": false, "reason": "Sin tesoro"}
	return {"ok": true, "cost": cost, "days": get_ship_build_days(ship_type)}


func start_ship_build(state: Node, pid: int, ship_type: String) -> bool:
	var chk := can_build_ship(state, pid, ship_type)
	if not bool(chk.get("ok", false)):
		return false
	var tag := str(state.provinces[pid]["owner"])
	if not state.spend(tag, float(chk["cost"])):
		return false
	if not state.ship_queue.has(pid):
		state.ship_queue[pid] = []
	(state.ship_queue[pid] as Array).append({
		"owner": tag,
		"type": ship_type,
		"days_total": int(chk["days"]),
		"days_elapsed": 0,
	})
	state.economy_updated.emit()
	state.fleets_changed.emit()
	return true


func _spawn_ship(state: Node, pid: int, item: Dictionary) -> void:
	var tag := str(item["owner"])
	var sh := create_ship(str(item["type"]))
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		if str(fl["owner"]) == tag and int(fl["docked_province"]) == pid and int(fl["target_province"]) <= 0:
			(fl["ships"] as Array).append(sh)
			recalc_fleet_stats(fl)
			state.economy.recalculate_country(tag, state)
			state.fleets_changed.emit()
			state.economy_updated.emit()
			return
	var new_id: int = state.next_fleet_id
	state.next_fleet_id += 1
	var sea_nbs := GameData.get_sea_neighbors(pid)
	var sea_pid := sea_nbs[0] if not sea_nbs.is_empty() else pid
	var fleet := {
		"id": new_id,
		"owner": tag,
		"province_id": sea_pid,
		"docked_province": pid,
		"ships": [sh],
		"ship_count": 1,
		"transport_capacity": 1 if sh["type"] == "transport" else 0,
		"min_speed": int(sh["sail_speed"]),
		"morale": float(sh["morale"]),
		"carried_armies": [],
		"target_province": -1,
		"target_dock": -1,
		"travel_days_total": 0,
		"travel_days_elapsed": 0,
		"in_battle_province": -1,
		"retreating": false,
		"exploring": false,
		"months_at_sea": 0,
		"attrition_pct": 0.0,
		"visual_pos": GameData.province_port_pos(pid),
	}
	state.fleets[new_id] = fleet
	state.economy.recalculate_country(tag, state)
	state.fleets_changed.emit()
	state.economy_updated.emit()


func toggle_exploring(state: Node, fleet_id: int) -> bool:
	if not state.fleets.has(fleet_id):
		return false
	var fl: Dictionary = state.fleets[fleet_id]
	fl["exploring"] = not bool(fl.get("exploring", false))
	state.fleets_changed.emit()
	return bool(fl["exploring"])


func calc_sail_days(from_pos: Vector2, to_pos: Vector2, fleet: Dictionary) -> int:
	var spd := maxf(3.0, float(fleet.get("min_speed", 6)))
	return clampi(int(round(GameData.wrapped_distance_px(from_pos, to_pos) / (spd * 1.4))), 4, 24)


func order_move_fleet(state: Node, fleet_id: int, target_pid: int) -> bool:
	if not state.fleets.has(fleet_id) or not GameData.provinces.has(target_pid):
		return false
	var fl: Dictionary = state.fleets[fleet_id]
	if int(fl.get("in_battle_province", -1)) > 0 or bool(fl.get("retreating", false)):
		return false
	var tag := str(fl["owner"])
	var t_type := str(GameData.provinces[target_pid].get("type", ""))
	var docked := int(fl.get("docked_province", -1))
	var cur_sea := int(fl.get("province_id", -1))
	var human: bool = state.is_player(tag)
	var origin := docked if docked > 0 else cur_sea
	var goal := target_pid

	if human and t_type == "land" and GameData.is_coastal(goal):
		if not state.is_visually_discovered(tag, goal):
			return false
		var port: Dictionary = state.provinces.get(goal, {})
		var friendly: bool = str(port.get("controller", port.get("owner", ""))) == tag
		if not friendly and (fl.get("carried_armies", []) as Array).is_empty():
			return false
		if docked != goal and (docked > 0 or not GameData.is_sea_neighbor(goal, cur_sea)):
			target_pid = state.first_discovered_step(origin, goal, true)
			if target_pid <= 0:
				return false
			t_type = "sea"

	if t_type == "sea":
		var disc: bool = state.is_visually_discovered(tag, target_pid) if human else state.colonial_sys.is_discovered(state, tag, target_pid)
		if not disc and not bool(fl.get("exploring", false)):
			return false
		if target_pid == origin:
			return false
		if not GameData.is_sea_neighbor(origin, target_pid) and not (docked > 0 and target_pid == cur_sea):
			# Explorar conserva la entrada directa a TI, nunca traza atajos por ella.
			if not human or not disc:
				return false
			target_pid = state.first_discovered_step(origin, goal, true)
			if target_pid <= 0:
				return false
		var from_p: Vector2 = fl["visual_pos"]
		var to_p := GameData.province_centroid(target_pid)
		if goal != target_pid:
			fl["route_goal"] = goal
		else:
			fl.erase("route_goal")
		if int(fl.get("target_province", -1)) == target_pid and int(fl.get("target_dock", -1)) <= 0:
			return true
		fl["target_province"] = target_pid
		fl["target_dock"] = -1
		fl["travel_days_total"] = calc_sail_days(from_p, to_p, fl)
		fl["travel_days_elapsed"] = 0
		state.fleets_changed.emit()
		return true

	if t_type == "land" and GameData.is_coastal(target_pid):
		# Si lleva ejercitos a bordo y toca una provincia costera adyacente -> desembarcar!
		var carried: Array = fl.get("carried_armies", [])
		if not carried.is_empty() and (GameData.is_sea_neighbor(target_pid, cur_sea) or docked == target_pid):
			return disembark_armies(state, fleet_id, target_pid)
		# Si es puerto propio/controlado adyacente -> atracar
		var pst: Dictionary = state.provinces.get(target_pid, {})
		if docked <= 0 and str(pst.get("controller", pst.get("owner", ""))) == tag and GameData.is_sea_neighbor(target_pid, cur_sea):
			fl.erase("route_goal")
			if int(fl.get("target_dock", -1)) == target_pid:
				return true
			fl["target_province"] = cur_sea
			fl["target_dock"] = target_pid
			fl["travel_days_total"] = 3
			fl["travel_days_elapsed"] = 0
			state.fleets_changed.emit()
			return true
	return false


func get_embarked_regiment_count(state: Node, fleet: Dictionary) -> int:
	var n := 0
	for aid in fleet.get("carried_armies", []):
		if state.armies.has(aid):
			n += (state.armies[aid].get("regiments", []) as Array).size()
	return n


func merge_fleets_at_location(state: Node, tag: String, pid: int, is_docked: bool) -> int:
	var cands: Array[Dictionary] = []
	for fid_v in state.fleets:
		var fl: Dictionary = state.fleets[fid_v]
		if str(fl.get("owner", "")) != tag:
			continue
		if int(fl.get("in_battle_province", -1)) > 0 or bool(fl.get("retreating", false)) or int(fl.get("target_province", -1)) > 0:
			continue
		if is_docked:
			if int(fl.get("docked_province", -1)) == pid:
				cands.append(fl)
		else:
			if int(fl.get("docked_province", -1)) <= 0 and int(fl.get("province_id", -1)) == pid:
				cands.append(fl)
	if cands.size() < 2:
		return int(cands[0]["id"]) if cands.size() == 1 else -1
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("ship_count", 0)) > int(b.get("ship_count", 0))
	)
	var main_f: Dictionary = cands[0]
	var main_id: int = int(main_f["id"])
	var main_ships: Array = main_f["ships"]
	var main_carried: Array = main_f["carried_armies"]
	for i in range(1, cands.size()):
		var sub: Dictionary = cands[i]
		for sh in sub.get("ships", []):
			main_ships.append(sh)
		for aid_v in sub.get("carried_armies", []):
			var aid: int = int(aid_v)
			if not (aid in main_carried):
				main_carried.append(aid)
			if state.armies.has(aid):
				state.armies[aid]["embarked_fleet_id"] = main_id
		state.fleets.erase(int(sub["id"]))
	recalc_fleet_stats(main_f)
	state.fleets_changed.emit()
	return main_id


func can_transfer(fleet: Dictionary) -> bool:
	return int(fleet.get("in_battle_province", -1)) <= 0 and not bool(fleet.get("retreating", false)) \
			and int(fleet.get("target_province", -1)) <= 0 and int(fleet.get("target_dock", -1)) <= 0


func embark_army(state: Node, army_id: int, fleet_id: int) -> bool:
	if not state.armies.has(army_id) or not state.fleets.has(fleet_id):
		return false
	var a: Dictionary = state.armies[army_id]
	var fl: Dictionary = state.fleets[fleet_id]
	if str(a["owner"]) != str(fl["owner"]):
		return false
	if int(a.get("in_battle_province", -1)) > 0 or bool(a.get("retreating", false)) or int(a.get("embarked_fleet_id", -1)) > 0:
		return false
	if not can_transfer(fl):
		return false

	var apid := int(a["province_id"])
	var docked := int(fl.get("docked_province", -1))
	var fsea := int(fl.get("province_id", -1))
	var adjacent := (docked == apid) or (docked <= 0 and GameData.is_sea_neighbor(apid, fsea))
	if not adjacent:
		return false

	var needed := (a.get("regiments", []) as Array).size()
	var cap := int(fl.get("transport_capacity", 0)) - get_embarked_regiment_count(state, fl)
	if needed <= 0 or needed > cap:
		return false

	a["embarked_fleet_id"] = fleet_id
	a["visual_pos"] = fl["visual_pos"]
	a["attrition_pct"] = 0.0
	a["target_province"] = -1
	a.erase("route_goal")
	a["travel_days_elapsed"] = 0
	a["travel_days_total"] = 0
	(fl["carried_armies"] as Array).append(army_id)
	state.armies_changed.emit()
	state.fleets_changed.emit()
	return true


func disembark_armies(state: Node, fleet_id: int, land_pid: int) -> bool:
	if not state.fleets.has(fleet_id) or not GameData.is_coastal(land_pid):
		return false
	var fl: Dictionary = state.fleets[fleet_id]
	var carried: Array = fl.get("carried_armies", [])
	if carried.is_empty() or not can_transfer(fl):
		return false
	var fsea := int(fl.get("province_id", -1))
	var docked := int(fl.get("docked_province", -1))
	if (docked > 0 and docked != land_pid) or (docked <= 0 and not GameData.is_sea_neighbor(land_pid, fsea)):
		return false

	if state.is_player(str(fl["owner"])) and not state.is_visually_discovered(str(fl["owner"]), land_pid):
		return false
	var ids: Array = carried.duplicate()
	fl["carried_armies"] = []
	for aid in ids:
		if not state.armies.has(aid):
			continue
		var a: Dictionary = state.armies[aid]
		a["embarked_fleet_id"] = -1
		a["province_id"] = land_pid
		a["visual_pos"] = GameData.province_centroid(land_pid)
		state.colonial_sys.discover_province(state, str(a["owner"]), land_pid)
		if not state.combat_sys.check_province_combat(state, land_pid, int(aid)):
			state.siege_sys.check_province_siege(state, land_pid)
	state.armies_changed.emit()
	state.fleets_changed.emit()
	return true


func on_day_passed(state: Node) -> void:
	# 1. Cola de construccion naval
	if not state.ship_queue.is_empty():
		var qpids: Array = state.ship_queue.keys()
		for pid_v in qpids:
			var pid := int(pid_v)
			var q: Array = state.ship_queue[pid]
			if q.is_empty():
				state.ship_queue.erase(pid)
				continue
			var item: Dictionary = q[0]
			var pst: Dictionary = state.provinces.get(pid, {})
			if str(pst.get("controller", "")) != str(item["owner"]) or state.sieges.has(pid):
				q.remove_at(0)
				if q.is_empty():
					state.ship_queue.erase(pid)
				continue
			item["days_elapsed"] = int(item["days_elapsed"]) + 1
			if int(item["days_elapsed"]) >= int(item["days_total"]):
				q.remove_at(0)
				if q.is_empty():
					state.ship_queue.erase(pid)
				_spawn_ship(state, pid, item)
		state.fleets_changed.emit()

	# 2. Movimiento diario de flotas
	var moved := false
	var arrived_seas: Dictionary = {}
	var onward: Dictionary = {}
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		if int(fl.get("in_battle_province", -1)) > 0:
			continue
		var tpid := int(fl.get("target_province", -1))
		var tdock := int(fl.get("target_dock", -1))
		if tpid <= 0 and tdock <= 0:
			continue
		moved = true
		var elapsed := int(fl.get("travel_days_elapsed", 0)) + 1
		var total := maxi(1, int(fl.get("travel_days_total", 1)))
		fl["travel_days_elapsed"] = elapsed
		var from_p := GameData.province_port_pos(int(fl["docked_province"])) if int(fl["docked_province"]) > 0 else GameData.province_centroid(int(fl["province_id"]))
		var to_p := GameData.province_port_pos(tdock) if tdock > 0 else GameData.province_centroid(tpid)

		if elapsed >= total:
			var goal := int(fl.get("route_goal", -1))
			fl.erase("route_goal")
			if goal > 0 and not bool(fl.get("retreating", false)) and state.is_player(str(fl["owner"])):
				onward[fid] = goal
			if tdock > 0:
				fl["docked_province"] = tdock
				fl["months_at_sea"] = 0
				fl["attrition_pct"] = 0.0
				fl["visual_pos"] = GameData.province_port_pos(tdock)
			else:
				fl["docked_province"] = -1
				fl["province_id"] = tpid
				fl["visual_pos"] = GameData.province_centroid(tpid)
				if bool(fl.get("exploring", false)):
					state.colonial_sys.explore_from_sea(state, str(fl["owner"]), tpid)
				if not bool(fl.get("retreating", false)):
					arrived_seas[tpid] = int(fid)
			fl["target_province"] = -1
			fl["target_dock"] = -1
			fl["travel_days_elapsed"] = 0
			fl["travel_days_total"] = 0
			fl["retreating"] = false
		else:
			fl["visual_pos"] = GameData.wrapped_lerp_px(from_p, to_p, float(elapsed) / float(total))

		# Sincronizar posicion visual de ejercitos embarcados
		for aid in fl.get("carried_armies", []):
			if state.armies.has(aid):
				state.armies[aid]["visual_pos"] = fl["visual_pos"]

	for spid in arrived_seas:
		check_naval_combat(state, int(spid), int(arrived_seas[spid]))
	for fid in onward:
		order_move_fleet(state, int(fid), int(onward[fid]))

	# 3. Combates navales diarios
	_tick_naval_battles(state)
	if moved:
		state.fleets_changed.emit()


func check_naval_combat(state: Node, sea_pid: int, arriving_fid: int = -1) -> bool:
	var cands: Array[int] = []
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		if int(fl["docked_province"]) <= 0 and int(fl["province_id"]) == sea_pid and not bool(fl["retreating"]) and int(fl["ship_count"]) > 0:
			cands.append(int(fid))
	if cands.size() < 2:
		return false
	if state.naval_battles.has(sea_pid):
		return false

	var atk_fid := -1
	var def_fid := -1
	if arriving_fid > 0 and arriving_fid in cands:
		var aown := str(state.fleets[arriving_fid]["owner"])
		for o in cands:
			if o != arriving_fid and state.are_at_war(aown, str(state.fleets[o]["owner"])):
				atk_fid = arriving_fid
				def_fid = o
				break
	if atk_fid < 0:
		for i in cands.size():
			for j in range(i + 1, cands.size()):
				if state.are_at_war(str(state.fleets[cands[i]]["owner"]), str(state.fleets[cands[j]]["owner"])):
					atk_fid = cands[i]
					def_fid = cands[j]
					break
			if atk_fid > 0:
				break
	if atk_fid < 0:
		return false

	var atag := str(state.fleets[atk_fid]["owner"])
	var dtag := str(state.fleets[def_fid]["owner"])
	var atk_list: Array[int] = [atk_fid]
	var def_list: Array[int] = [def_fid]
	for fid in [atk_fid, def_fid]:
		var fl: Dictionary = state.fleets[fid]
		fl["in_battle_province"] = sea_pid
		fl["target_province"] = -1
		fl["target_dock"] = -1
		fl.erase("route_goal")
		fl["visual_pos"] = GameData.province_centroid(sea_pid)

	state.naval_battles[sea_pid] = {
		"id": _next_naval_battle_id,
		"province_id": sea_pid,
		"attacker_tag": atag,
		"defender_tag": dtag,
		"attacker_fleets": atk_list,
		"defender_fleets": def_list,
		"day_count": 0,
		"phase": 0,
		"phase_day": 0,
		"attacker_dice": randi() % 10,
		"defender_dice": randi() % 10,
		"attacker_sunk": 0,
		"defender_sunk": 0,
	}
	_next_naval_battle_id += 1
	state.naval_battles_changed.emit()
	state.fleets_changed.emit()
	return true


func _naval_tech_mult(ship_type: String, phase: int) -> float:
	var ncfg: Dictionary = GameData.combat_defines.get("naval", {})
	var tb: Dictionary = ncfg.get("tech_base", {})
	var prefix := ship_type.replace("_", "")
	var suffix := "fire" if phase == 0 else "shock"
	return float(tb.get("%s_%s" % [prefix, suffix], 0.25))


func _tick_naval_battles(state: Node) -> void:
	if state.naval_battles.is_empty():
		return
	var table: Array = GameData.combat_defines.get("base_damage_table", [20, 40, 60, 80, 100, 120, 160, 200, 250, 300, 350, 400, 450, 500, 600])
	var pids: Array = state.naval_battles.keys()
	for pid_v in pids:
		var pid := int(pid_v)
		if not state.naval_battles.has(pid):
			continue
		var nb: Dictionary = state.naval_battles[pid]
		nb["day_count"] = int(nb["day_count"]) + 1
		if int(nb["phase_day"]) >= 3:
			nb["phase_day"] = 0
			nb["phase"] = 1 - int(nb["phase"])
			nb["attacker_dice"] = randi() % 10
			nb["defender_dice"] = randi() % 10

		var atk_ships := _active_ships(state, nb["attacker_fleets"])
		var def_ships := _active_ships(state, nb["defender_fleets"])
		if not atk_ships.is_empty() and not def_ships.is_empty():
			var d_def := _compute_naval_dmg(atk_ships, def_ships, int(nb["attacker_dice"]), int(nb["phase"]), table)
			var d_atk := _compute_naval_dmg(def_ships, atk_ships, int(nb["defender_dice"]), int(nb["phase"]), table)
			nb["defender_sunk"] = int(nb["defender_sunk"]) + _apply_naval_dmg(state, nb["defender_fleets"], def_ships, d_def)
			nb["attacker_sunk"] = int(nb["attacker_sunk"]) + _apply_naval_dmg(state, nb["attacker_fleets"], atk_ships, d_atk)

		nb["phase_day"] = int(nb["phase_day"]) + 1
		var a_left := _active_ships(state, nb["attacker_fleets"]).size()
		var d_left := _active_ships(state, nb["defender_fleets"]).size()
		if a_left == 0 or d_left == 0:
			_finish_naval_battle(state, pid, a_left > 0 and d_left == 0)

	state.naval_battles_changed.emit()
	state.fleets_changed.emit()


func _active_ships(state: Node, fids: Array) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for fid in fids:
		if not state.fleets.has(fid):
			continue
		for sh in state.fleets[fid].get("ships", []):
			if float(sh.get("hull", 0.0)) > 0.0 and float(sh.get("morale", 0.0)) > 0.01:
				res.append(sh)
	return res


func _compute_naval_dmg(atks: Array[Dictionary], defs: Array[Dictionary], dice: int, phase: int, table: Array) -> Array:
	var hdmg: Array[float] = []
	var mdmg: Array[float] = []
	hdmg.resize(defs.size())
	mdmg.resize(defs.size())
	hdmg.fill(0.0)
	mdmg.fill(0.0)
	for i in atks.size():
		var a := atks[i]
		var ti := i % defs.size()
		var d := defs[ti]
		var base := float(table[clampi(dice + 2, 0, table.size() - 1)]) / 1000.0
		var tm := _naval_tech_mult(str(a["type"]), phase)
		var ratio := float(a["cannons"]) / maxf(8.0, float(d["hull_size"]))
		var hull_f := float(a["hull"]) / 100.0
		hdmg[ti] += base * tm * ratio * hull_f * 28.0
		mdmg[ti] += base * tm * hull_f * 1.65
	return [hdmg, mdmg]


func _apply_naval_dmg(state: Node, fids: Array, targets: Array[Dictionary], pair: Array) -> int:
	var hd: Array = pair[0]
	var md: Array = pair[1]
	for i in targets.size():
		targets[i]["hull"] = maxf(0.0, float(targets[i]["hull"]) - float(hd[i]))
		targets[i]["morale"] = maxf(0.0, float(targets[i]["morale"]) - float(md[i]))
	var sunk := 0
	for fid in fids:
		if not state.fleets.has(fid):
			continue
		var fl: Dictionary = state.fleets[fid]
		var alive: Array = []
		for sh in fl["ships"]:
			if float(sh["hull"]) > 0.0:
				alive.append(sh)
			else:
				sunk += 1
		fl["ships"] = alive
		recalc_fleet_stats(fl)
	return sunk


func _finish_naval_battle(state: Node, sea_pid: int, winner_is_atk: bool) -> void:
	var nb: Dictionary = state.naval_battles[sea_pid]
	var win_fids: Array = nb["attacker_fleets"] if winner_is_atk else nb["defender_fleets"]
	var lose_fids: Array = nb["defender_fleets"] if winner_is_atk else nb["attacker_fleets"]
	var win_tag: String = nb["attacker_tag"] if winner_is_atk else nb["defender_tag"]
	var lose_tag: String = nb["defender_tag"] if winner_is_atk else nb["attacker_tag"]

	for fid in win_fids:
		if state.fleets.has(fid):
			state.fleets[fid]["in_battle_province"] = -1

	var sea_nbs := GameData.get_sea_neighbors(sea_pid)
	var retreat_sea := sea_nbs[0] if not sea_nbs.is_empty() else -1
	for fid in lose_fids:
		if not state.fleets.has(fid):
			continue
		var fl: Dictionary = state.fleets[fid]
		fl["in_battle_province"] = -1
		if int(fl["ship_count"]) <= 0 or retreat_sea <= 0:
			# Si se hunde toda la flota, se pierden los ejercitos a bordo
			for aid in fl.get("carried_armies", []):
				state.armies.erase(aid)
			state.fleets.erase(fid)
		else:
			fl["retreating"] = true
			fl["target_province"] = retreat_sea
			fl["target_dock"] = -1
			fl["travel_days_total"] = 8
			fl["travel_days_elapsed"] = 0

	state.last_naval_battle_result = {
		"province_id": sea_pid,
		"winner_tag": win_tag,
		"loser_tag": lose_tag,
		"attacker_sunk": nb["attacker_sunk"],
		"defender_sunk": nb["defender_sunk"],
		"days": nb["day_count"],
	}
	state.naval_battles.erase(sea_pid)
	state.diplomacy_sys.record_battle(state, win_tag, lose_tag, clampf(3.0 + float(nb["attacker_sunk"] + nb["defender_sunk"]) * 2.0, 3.0, 10.0), "Batalla naval")
	state.naval_battle_ended.emit(state.last_naval_battle_result)


func on_month_passed(state: Node) -> void:
	var repair := float(GameData.defines.get("ship_repair_speed", 0.1)) * 100.0
	var to_delete: Array[int] = []
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		if int(fl["in_battle_province"]) > 0:
			continue
		if int(fl["docked_province"]) > 0:
			fl["months_at_sea"] = 0
			fl["attrition_pct"] = 0.0
			for sh in fl["ships"]:
				sh["hull"] = minf(100.0, float(sh["hull"]) + repair)
				sh["morale"] = minf(float(sh["max_morale"]), float(sh["morale"]) + float(sh["max_morale"]) * 0.30)
			recalc_fleet_stats(fl)
		else:
			var spid := int(fl["province_id"])
			var near_own_port := false
			for lnb in GameData.get_land_neighbors(spid):
				if str(state.provinces.get(lnb, {}).get("controller", "")) == str(fl["owner"]):
					near_own_port = true
					break
			if near_own_port:
				fl["months_at_sea"] = 0
				fl["attrition_pct"] = 0.0
			else:
				fl["months_at_sea"] = int(fl["months_at_sea"]) + 1
				var open_sea := GameData.is_open_sea(spid)
				var attr := 0.0
				if open_sea or int(fl["months_at_sea"]) >= 2:
					attr = clampf(float(fl["months_at_sea"]) * (3.0 if open_sea else 2.0), 2.0, 12.0)
				fl["attrition_pct"] = attr
				if attr > 0.0:
					var alive: Array = []
					for sh in fl["ships"]:
						sh["hull"] = maxf(0.0, float(sh["hull"]) - attr)
						if float(sh["hull"]) > 0.0:
							alive.append(sh)
					fl["ships"] = alive
					recalc_fleet_stats(fl)
					if alive.is_empty():
						to_delete.append(int(fid))
	for fid in to_delete:
		for aid in state.fleets[fid].get("carried_armies", []):
			state.armies.erase(aid)
		state.fleets.erase(fid)
	state.fleets_changed.emit()


func fleets_at_province(state: Node, pid: int, owner_filter: String = "") -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		var match_loc := (int(fl["docked_province"]) == pid) or (int(fl["docked_province"]) <= 0 and int(fl["province_id"]) == pid)
		if match_loc and (owner_filter == "" or str(fl["owner"]) == owner_filter):
			res.append(fl)
	return res
