class_name ArmySystem
extends RefCounted
## Sistema de ejercitos: regimientos reales, moral, ordenes de marcha y avance diario.


func _base_max_morale() -> float:
	return float(GameData.combat_defines.get("base_max_morale", 2.5))


func get_country_max_morale(state: Node, tag: String) -> float:
	var bonus := 0.0
	if state != null and state.countries.has(tag):
		bonus = float(state.countries[tag].get("modifiers", {}).get("land_morale", 0.0))
	return maxf(1.0, _base_max_morale() + bonus)


func create_army(state: Node, owner_tag: String, pid: int, inf_count: int = 1, cav_count: int = 0, tech_group: String = "western") -> int:
	if not state.provinces.has(pid):
		return -1
	var max_mor := get_country_max_morale(state, owner_tag)
	var regs: Array = []
	for i in maxi(0, inf_count):
		regs.append(create_regiment("infantry", tech_group, max_mor))
	for i in maxi(0, cav_count):
		regs.append(create_regiment("cavalry", tech_group, max_mor))
	if regs.is_empty():
		regs.append(create_regiment("infantry", tech_group, max_mor))
	var aid: int = state.next_army_id
	state.next_army_id += 1
	var army := {
		"id": aid,
		"owner": owner_tag,
		"province_id": pid,
		"regiments": regs,
		"troops": regs.size() * 1000,
		"morale": max_mor,
		"max_morale": max_mor,
		"target_province": -1,
		"travel_days_total": 0,
		"travel_days_elapsed": 0,
		"in_battle_province": -1,
		"retreating": false,
		"embarked_fleet_id": -1,
		"attrition_pct": 0.0,
		"visual_pos": GameData.province_centroid(pid),
	}
	recalc_army_stats(army)
	state.armies[aid] = army
	return aid


func create_regiment(reg_type: String, tech_group: String, max_morale: float) -> Dictionary:
	var uid := GameData.get_default_unit_id(tech_group, reg_type)
	return {
		"type": reg_type,
		"unit_id": uid,
		"strength": 1000,
		"max_strength": 1000,
		"morale": max_morale,
		"max_morale": max_morale,
	}


func recalc_army_stats(army: Dictionary) -> void:
	var total_troops := 0
	var mor_sum := 0.0
	var max_mor_sum := 0.0
	var alive_regs := 0
	for reg in army.get("regiments", []):
		var s := maxi(0, int(reg.get("strength", 0)))
		reg["strength"] = s
		total_troops += s
		if s > 0:
			alive_regs += 1
			mor_sum += float(reg.get("morale", 0.0))
			max_mor_sum += float(reg.get("max_morale", _base_max_morale()))
	army["troops"] = total_troops
	if alive_regs > 0:
		army["morale"] = mor_sum / float(alive_regs)
		army["max_morale"] = max_mor_sum / float(alive_regs)
	else:
		army["morale"] = 0.0
		army["max_morale"] = _base_max_morale()


func init_starting_armies(state: Node) -> void:
	state.armies.clear()
	state.next_army_id = 1
	var max_mor := _base_max_morale()
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		var owned: Array = c.get("provinces", [])
		if owned.is_empty():
			continue
		var spawn_pid := int(c.get("capital", 0))
		if spawn_pid <= 0 or not state.provinces.has(spawn_pid) \
				or state.provinces[spawn_pid].get("owner", "") != tag \
				or GameData.provinces.get(spawn_pid, {}).get("type", "") != "land":
			spawn_pid = _best_land_province(state, owned)
		if spawn_pid <= 0:
			continue

		var tech_group: String = str(c.get("technology_group", GameData.countries.get(tag, {}).get("technology_group", "western")))
		var total_tax := float(c.get("total_base_tax", 1.0))
		var inf := clampi(int(round(total_tax / 6.0)), 1, 10)
		var cav := clampi(int(round(total_tax / 18.0)), 0, 4)
		var regs: Array = []
		for i in inf:
			regs.append(create_regiment("infantry", tech_group, max_mor))
		for i in cav:
			regs.append(create_regiment("cavalry", tech_group, max_mor))

		var aid: int = state.next_army_id
		state.next_army_id += 1
		var army := {
			"id": aid,
			"owner": tag,
			"province_id": spawn_pid,
			"regiments": regs,
			"troops": regs.size() * 1000,
			"morale": max_mor,
			"max_morale": max_mor,
			"target_province": -1,
			"travel_days_total": 0,
			"travel_days_elapsed": 0,
			"in_battle_province": -1,
			"retreating": false,
			"embarked_fleet_id": -1,
			"attrition_pct": 0.0,
			"visual_pos": GameData.province_centroid(spawn_pid),
		}
		recalc_army_stats(army)
		state.armies[aid] = army


func _best_land_province(state: Node, owned: Array) -> int:
	var best_pid := 0
	var best_tax := -1.0
	for pid in owned:
		if GameData.provinces.get(pid, {}).get("type", "") != "land":
			continue
		var t := float(state.provinces.get(pid, {}).get("base_tax", 0.0))
		if t > best_tax:
			best_tax = t
			best_pid = int(pid)
	return best_pid


func calc_travel_days(from_pid: int, to_pid: int) -> int:
	var a := GameData.province_centroid(from_pid)
	var b := GameData.province_centroid(to_pid)
	var t_cost := float(GameData.get_province_terrain(to_pid).get("movement_cost", 1.0))
	var base := GameData.wrapped_distance_px(a, b) / 6.0 * clampf(t_cost, 1.0, 2.0)
	return clampi(int(round(base)), 6, 30)


func can_enter_province(state: Node, tag: String, target_pid: int) -> bool:
	var pst: Dictionary = state.provinces.get(target_pid, {})
	var pown := str(pst.get("owner", ""))
	var pctl := str(pst.get("controller", pown))
	if pown == "" or pown == tag or pctl == tag:
		return true
	if state.are_at_war(tag, pown) or state.are_at_war(tag, pctl):
		return true
	if state.diplomacy_sys.has_military_access(state, tag, pown) or state.diplomacy_sys.are_allied(state, tag, pown):
		return true
	return false


func order_move(state: Node, army_id: int, target_pid: int) -> bool:
	if not state.armies.has(army_id) or not state.provinces.has(target_pid):
		return false
	var army: Dictionary = state.armies[army_id]
	if int(army.get("in_battle_province", -1)) > 0 or bool(army.get("retreating", false)) or int(army.get("embarked_fleet_id", -1)) > 0:
		return false
	var cur_pid := int(army.get("province_id", 0))
	if target_pid <= 0 or target_pid == cur_pid:
		return false
	var tag: String = str(army["owner"])
	var goal := target_pid
	if state.is_player(tag):
		if GameData.provinces.get(goal, {}).get("type", "") != "land" or not state.is_visually_discovered(tag, goal):
			return false
		if not GameData.is_land_neighbor(cur_pid, goal):
			target_pid = state.first_discovered_step(cur_pid, goal, false)
	elif not GameData.is_land_neighbor(cur_pid, target_pid):
		return false
	if target_pid <= 0 or not can_enter_province(state, tag, target_pid):
		return false
	if goal != target_pid:
		army["route_goal"] = goal
	else:
		army.erase("route_goal")
	if int(army.get("target_province", -1)) == target_pid:
		return true # Mantener los días ya recorridos al repetir una orden.
	army["target_province"] = target_pid
	army["travel_days_total"] = calc_travel_days(cur_pid, target_pid)
	army["travel_days_elapsed"] = 0
	state.armies_changed.emit()
	return true


func on_day_passed(state: Node) -> void:
	var moved_any := false
	var daily_rec := float(GameData.combat_defines.get("daily_morale_recovery", 0.01))
	var arrived_provinces: Dictionary = {}
	var onward: Dictionary = {}
	for aid in state.armies:
		var army: Dictionary = state.armies[aid]
		if int(army.get("in_battle_province", -1)) > 0 or int(army.get("embarked_fleet_id", -1)) > 0:
			continue
		# Recuperacion diaria suave de moral fuera de combate
		var recovered := false
		for reg in army.get("regiments", []):
			if int(reg.get("strength", 0)) > 0:
				var mx := float(reg.get("max_morale", _base_max_morale()))
				var cur := float(reg.get("morale", 0.0))
				if cur < mx:
					reg["morale"] = minf(mx, cur + mx * daily_rec)
					recovered = true
		if recovered:
			recalc_army_stats(army)

		var target := int(army.get("target_province", -1))
		if target <= 0:
			continue
		moved_any = true
		var elapsed := int(army.get("travel_days_elapsed", 0)) + 1
		var total := maxi(int(army.get("travel_days_total", 1)), 1)
		army["travel_days_elapsed"] = elapsed
		var cur_pid := int(army["province_id"])
		if elapsed >= total:
			var was_retreat := bool(army.get("retreating", false))
			var goal := int(army.get("route_goal", -1))
			army.erase("route_goal")
			if not was_retreat and goal > 0 and state.is_player(str(army["owner"])):
				onward[aid] = goal
			army["province_id"] = target
			army["target_province"] = -1
			army["travel_days_elapsed"] = 0
			army["travel_days_total"] = 0
			army["retreating"] = false
			army["visual_pos"] = GameData.province_centroid(target)
			state.army_moved.emit(aid, cur_pid, target)
			if not was_retreat:
				arrived_provinces[target] = int(aid)
				# Atricion ligera al llegar a provincia sobrecargada (como en EU3)
				state.siege_sys.apply_attrition_to_army(state, army, 0.25)
		else:
			var a := GameData.province_centroid(cur_pid)
			var b := GameData.province_centroid(target)
			army["visual_pos"] = GameData.wrapped_lerp_px(a, b, float(elapsed) / float(total))

	for pid in arrived_provinces:
		if not state.combat_sys.check_province_combat(state, int(pid), int(arrived_provinces[pid])):
			state.siege_sys.check_province_siege(state, int(pid))
	# Volver a comprobar acceso y combate en cada escala, tambien tras cargar.
	for aid in onward:
		order_move(state, int(aid), int(onward[aid]))
	if moved_any:
		state.armies_changed.emit()


func on_month_passed(state: Node) -> void:
	var monthly_rec := float(GameData.combat_defines.get("monthly_morale_recovery", 0.30))
	for aid in state.armies:
		var army: Dictionary = state.armies[aid]
		if int(army.get("in_battle_province", -1)) > 0 or int(army.get("embarked_fleet_id", -1)) > 0:
			continue
		var target_max := get_country_max_morale(state, str(army.get("owner", "")))
		for reg in army.get("regiments", []):
			if int(reg.get("strength", 0)) > 0:
				reg["max_morale"] = target_max
				reg["morale"] = minf(target_max, float(reg.get("morale", 0.0)) + target_max * monthly_rec)
		recalc_army_stats(army)


func armies_in_province(state: Node, pid: int, owner_filter: String = "") -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for aid in state.armies:
		var army: Dictionary = state.armies[aid]
		if int(army.get("embarked_fleet_id", -1)) > 0:
			continue
		if int(army.get("province_id", -1)) == pid:
			if owner_filter == "" or army.get("owner", "") == owner_filter:
				res.append(army)
	return res


func split_army(state: Node, aid: int, split_regs: int = -1) -> int:
	if not state.armies.has(aid):
		return -1
	var src: Dictionary = state.armies[aid]
	if int(src.get("in_battle_province", -1)) > 0 or bool(src.get("retreating", false)) or int(src.get("embarked_fleet_id", -1)) > 0:
		return -1
	var regs: Array = src.get("regiments", [])
	if regs.size() < 2:
		return -1
	var take_n: int = (regs.size() / 2) if split_regs <= 0 else clampi(split_regs, 1, regs.size() - 1)
	var new_regs: Array = []
	for _i in take_n:
		new_regs.append(regs.pop_back())
	recalc_army_stats(src)

	var new_id: int = state.next_army_id
	state.next_army_id += 1
	var pid: int = int(src["province_id"])
	var dst := {
		"id": new_id,
		"owner": str(src["owner"]),
		"province_id": pid,
		"regiments": new_regs,
		"troops": 0,
		"morale": float(src.get("morale", _base_max_morale())),
		"max_morale": float(src.get("max_morale", _base_max_morale())),
		"target_province": -1,
		"travel_days_total": 0,
		"travel_days_elapsed": 0,
		"in_battle_province": -1,
		"retreating": false,
		"embarked_fleet_id": -1,
		"attrition_pct": 0.0,
		"visual_pos": GameData.province_centroid(pid),
	}
	recalc_army_stats(dst)
	state.armies[new_id] = dst
	state.armies_changed.emit()
	return new_id


func merge_armies_in_province(state: Node, pid: int, tag: String) -> int:
	var idle: Array[Dictionary] = []
	for a in armies_in_province(state, pid, tag):
		if int(a.get("in_battle_province", -1)) > 0 or bool(a.get("retreating", false)) or int(a.get("target_province", -1)) > 0:
			continue
		idle.append(a)
	if idle.size() < 2:
		return int(idle[0]["id"]) if idle.size() == 1 else -1
	idle.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("troops", 0)) > int(b.get("troops", 0))
	)
	var main_a: Dictionary = idle[0]
	var main_regs: Array = main_a["regiments"]
	for i in range(1, idle.size()):
		var sub: Dictionary = idle[i]
		for r in sub.get("regiments", []):
			main_regs.append(r)
		state.armies.erase(int(sub["id"]))
	recalc_army_stats(main_a)
	state.armies_changed.emit()
	return int(main_a["id"])
