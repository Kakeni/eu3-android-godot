class_name CombatSystem
extends RefCounted
## Motor de combate terrestre fiel a la auditoria de eu3game.exe (Fuego/Choque, dados 0-9, moral y retiradas).

var _next_battle_id: int = 1


func init_wars(state: Node) -> void:
	state.wars.clear()
	for w in GameData.wars:
		state.wars.append(w.duplicate(true))


func are_at_war(state: Node, tag_a: String, tag_b: String) -> bool:
	if tag_a == "" or tag_b == "" or tag_a == tag_b:
		return false
	if tag_a == "REB" or tag_b == "REB":
		return true
	for w in state.wars:
		var atk: Array = w.get("attackers", [])
		var def_: Array = w.get("defenders", [])
		if (tag_a in atk and tag_b in def_) or (tag_b in atk and tag_a in def_):
			return true
	return false


func declare_war(state: Node, attacker: String, defender: String) -> bool:
	if attacker == "" or defender == "" or attacker == defender:
		return false
	if not state.countries.has(attacker) or not state.countries.has(defender):
		return false
	if are_at_war(state, attacker, defender):
		return false
	state.wars.append({
		"name": "Guerra %s - %s" % [GameData.country_name(attacker), GameData.country_name(defender)],
		"attackers": [attacker],
		"defenders": [defender],
	})
	state.wars_changed.emit()
	_scan_all_provinces(state)
	return true


func _cd(key: String, default_val: Variant) -> Variant:
	return GameData.combat_defines.get(key, default_val)


func _lookup_base(net_roll: int) -> float:
	var table: Array = _cd("base_damage_table", [20, 40, 60, 80, 100, 120, 160, 200, 250, 300, 350, 400, 450, 500, 600])
	var idx := clampi(net_roll + 2, 0, table.size() - 1)
	return float(table[idx])


func _tech_mult(reg_type: String, phase: int) -> float:
	var tb: Dictionary = _cd("tech_base", {})
	var suffix := "fire" if phase == 0 else "shock"
	var key := "%s_%s" % [reg_type, suffix]
	if tb.has(key):
		return float(tb[key])
	return 0.05 if phase == 0 else 0.40


func check_all_after_war(state: Node) -> void:
	_scan_all_provinces(state)


func _scan_all_provinces(state: Node) -> void:
	var by_prov: Dictionary = {}
	for aid in state.armies:
		var army: Dictionary = state.armies[aid]
		if int(army.get("embarked_fleet_id", -1)) > 0 or bool(army.get("retreating", false)) or int(army.get("troops", 0)) <= 0:
			continue
		var pid := int(army.get("province_id", -1))
		if pid <= 0:
			continue
		if not by_prov.has(pid):
			by_prov[pid] = []
		by_prov[pid].append(int(aid))
	for pid in by_prov:
		if (by_prov[pid] as Array).size() >= 2:
			check_province_combat(state, int(pid), -1)


func check_province_combat(state: Node, pid: int, arriving_aid: int = -1) -> bool:
	var candidates: Array[int] = []
	for aid in state.armies:
		var army: Dictionary = state.armies[aid]
		if int(army.get("province_id", -1)) == pid and int(army.get("embarked_fleet_id", -1)) <= 0 and not bool(army.get("retreating", false)) and int(army.get("troops", 0)) > 0:
			candidates.append(int(aid))
	if candidates.size() < 2:
		return false

	# Si ya hay batalla en pid, unir ejercitos elegibles
	if state.battles.has(pid):
		var b: Dictionary = state.battles[pid]
		var joined := false
		for aid in candidates:
			if aid in b["attacker_armies"] or aid in b["defender_armies"]:
				continue
			var own := str(state.armies[aid]["owner"])
			if own == b["attacker_tag"] or are_at_war(state, own, b["defender_tag"]):
				b["attacker_armies"].append(aid)
				_lock_army_for_battle(state.armies[aid], pid)
				joined = true
			elif own == b["defender_tag"] or are_at_war(state, own, b["attacker_tag"]):
				b["defender_armies"].append(aid)
				_lock_army_for_battle(state.armies[aid], pid)
				joined = true
		if joined:
			state.battles_changed.emit()
		return joined

	# Determinar si hay un par hostil
	var atk_aid := -1
	var def_aid := -1
	if arriving_aid > 0 and arriving_aid in candidates:
		var a_own := str(state.armies[arriving_aid]["owner"])
		for other in candidates:
			if other == arriving_aid:
				continue
			if are_at_war(state, a_own, str(state.armies[other]["owner"])):
				atk_aid = arriving_aid
				def_aid = other
				break
	if atk_aid < 0:
		var prov_owner := str(state.provinces.get(pid, {}).get("owner", ""))
		for i in candidates.size():
			for j in range(i + 1, candidates.size()):
				var o1 := str(state.armies[candidates[i]]["owner"])
				var o2 := str(state.armies[candidates[j]]["owner"])
				if are_at_war(state, o1, o2):
					if o1 == prov_owner:
						def_aid = candidates[i]
						atk_aid = candidates[j]
					else:
						atk_aid = candidates[i]
						def_aid = candidates[j]
					break
			if atk_aid > 0:
				break
	if atk_aid < 0 or def_aid < 0:
		return false

	var atk_tag := str(state.armies[atk_aid]["owner"])
	var def_tag := str(state.armies[def_aid]["owner"])
	var atk_list: Array[int] = []
	var def_list: Array[int] = []
	for aid in candidates:
		var own := str(state.armies[aid]["owner"])
		if own == atk_tag or are_at_war(state, own, def_tag):
			atk_list.append(aid)
			_lock_army_for_battle(state.armies[aid], pid)
		elif own == def_tag or are_at_war(state, own, atk_tag):
			def_list.append(aid)
			_lock_army_for_battle(state.armies[aid], pid)

	var dice_sides := int(_cd("dice_sides", 10))
	var terrain_info := GameData.get_province_terrain(pid)
	var atk_gen := _make_general_for_side(state, atk_tag, pid + _next_battle_id)
	var def_gen := _make_general_for_side(state, def_tag, pid + _next_battle_id + 17)
	var river_pen := 1 if (int(terrain_info.get("defence", 0)) == 0 and (pid % 4 == 0)) else 0
	var battle := {
		"id": _next_battle_id,
		"province_id": pid,
		"terrain": str(terrain_info.get("id", "plains")),
		"terrain_name": str(terrain_info.get("name", "Llanuras")),
		"terrain_defence": int(terrain_info.get("defence", 0)),
		"river_crossing": river_pen,
		"landing_penalty": 0,
		"attacker_tag": atk_tag,
		"defender_tag": def_tag,
		"attacker_general": atk_gen,
		"defender_general": def_gen,
		"attacker_armies": atk_list,
		"defender_armies": def_list,
		"day_count": 0,
		"phase": 0, # 0 = Fuego, 1 = Choque (sub_6bc700)
		"phase_day": 0,
		"attacker_dice": randi() % dice_sides,
		"defender_dice": randi() % dice_sides,
		"attacker_initial_troops": _side_troops(state, atk_list),
		"defender_initial_troops": _side_troops(state, def_list),
		"attacker_losses": 0,
		"defender_losses": 0,
		"attacker_daily_loss": 0,
		"defender_daily_loss": 0,
		"winner_tag": "",
		"annihilated": false,
	}
	_next_battle_id += 1
	state.battles[pid] = battle
	state.battles_changed.emit()
	state.armies_changed.emit()
	return true


func _lock_army_for_battle(army: Dictionary, pid: int) -> void:
	army.erase("route_goal")
	army["in_battle_province"] = pid
	army["target_province"] = -1
	army["travel_days_elapsed"] = 0
	army["travel_days_total"] = 0
	army["visual_pos"] = GameData.province_centroid(pid)


func _side_troops(state: Node, army_ids: Array) -> int:
	var total := 0
	for aid in army_ids:
		if state.armies.has(aid):
			total += int(state.armies[aid].get("troops", 0))
	return total


func _side_morale_stats(state: Node, army_ids: Array) -> Vector2:
	var cur := 0.0
	var mx := 0.0
	var cnt := 0
	for aid in army_ids:
		if not state.armies.has(aid):
			continue
		for reg in state.armies[aid].get("regiments", []):
			if int(reg.get("strength", 0)) > 0:
				cur += float(reg.get("morale", 0.0))
				mx += float(reg.get("max_morale", 2.5))
				cnt += 1
	if cnt == 0:
		return Vector2(0.0, float(_cd("base_max_morale", 2.5)))
	return Vector2(cur / float(cnt), mx / float(cnt))


func _make_general_for_side(state: Node, tag: String, seed_val: int) -> Dictionary:
	if tag == "REB":
		return {"name": "Cabecilla Rebelde", "fire": 1, "shock": 2}
	var mil := 4
	if state.authenticity_sys != null and state.authenticity_sys.monarchs.has(tag):
		mil = int(state.authenticity_sys.monarchs[tag].get("mil", 4))
	var gname := GameData.get_leader_name(tag, seed_val)
	var fire := clampi(int(mil / 3) + (seed_val % 2), 1, 5)
	var shock := clampi(int((mil + 1) / 2) + ((seed_val / 3) % 2), 1, 6)
	return {"name": "Gral. %s" % gname, "fire": fire, "shock": shock}


func _side_regiment_counts(state: Node, army_ids: Array) -> Vector3i:
	var inf := 0
	var cav := 0
	var art := 0
	for aid in army_ids:
		if not state.armies.has(aid):
			continue
		for reg in state.armies[aid].get("regiments", []):
			if int(reg.get("strength", 0)) <= 0:
				continue
			var rt := str(reg.get("type", "infantry"))
			if rt == "cavalry":
				cav += 1
			elif rt == "artillery":
				art += 1
			else:
				inf += 1
	return Vector3i(inf, cav, art)


func get_battle_snapshot(state: Node, pid: int) -> Dictionary:
	if not state.battles.has(pid):
		return {}
	var b: Dictionary = state.battles[pid]
	var atk_m := _side_morale_stats(state, b["attacker_armies"])
	var def_m := _side_morale_stats(state, b["defender_armies"])
	var a_cnt := _side_regiment_counts(state, b["attacker_armies"])
	var d_cnt := _side_regiment_counts(state, b["defender_armies"])
	return {
		"province_id": pid,
		"terrain": b.get("terrain", "plains"),
		"terrain_name": b["terrain_name"],
		"terrain_defence": b["terrain_defence"],
		"river_crossing": int(b.get("river_crossing", 0)),
		"landing_penalty": int(b.get("landing_penalty", 0)),
		"attacker_tag": b["attacker_tag"],
		"defender_tag": b["defender_tag"],
		"attacker_general": b.get("attacker_general", {"name": "Comandante", "fire": 1, "shock": 2}),
		"defender_general": b.get("defender_general", {"name": "Comandante", "fire": 1, "shock": 2}),
		"attacker_troops": _side_troops(state, b["attacker_armies"]),
		"defender_troops": _side_troops(state, b["defender_armies"]),
		"attacker_regs": a_cnt,
		"defender_regs": d_cnt,
		"attacker_morale": atk_m.x,
		"attacker_max_morale": atk_m.y,
		"defender_morale": def_m.x,
		"defender_max_morale": def_m.y,
		"attacker_dice": b["attacker_dice"],
		"defender_dice": b["defender_dice"],
		"phase": b["phase"],
		"phase_day": b["phase_day"],
		"phase_days": int(_cd("phase_days", 3)),
		"day_count": b["day_count"],
		"min_retreat_days": int(_cd("min_retreat_days", 12)),
		"attacker_losses": b["attacker_losses"],
		"defender_losses": b["defender_losses"],
		"attacker_daily_loss": int(b.get("attacker_daily_loss", 0)),
		"defender_daily_loss": int(b.get("defender_daily_loss", 0)),
	}


func on_day_passed(state: Node) -> void:
	_scan_all_provinces(state)
	if state.battles.is_empty():
		return

	var phase_days := int(_cd("phase_days", 3))
	var dice_sides := int(_cd("dice_sides", 10))
	var pids: Array = state.battles.keys()
	for pid in pids:
		if not state.battles.has(pid):
			continue
		var b: Dictionary = state.battles[pid]
		b["day_count"] = int(b["day_count"]) + 1
		if int(b["phase_day"]) >= phase_days:
			b["phase_day"] = 0
			b["phase"] = 1 - int(b["phase"])
			b["attacker_dice"] = randi() % dice_sides
			b["defender_dice"] = randi() % dice_sides

		var atk_discipline: Array[float] = []
		var def_discipline: Array[float] = []
		var atk_regs: Array[Dictionary] = _active_regiments(state, b["attacker_armies"], atk_discipline)
		var def_regs: Array[Dictionary] = _active_regiments(state, b["defender_armies"], def_discipline)
		if not atk_regs.is_empty() and not def_regs.is_empty():
			var dmg_to_def := _compute_side_damage(atk_regs, def_regs, int(b["attacker_dice"]), int(b["phase"]), int(b["terrain_defence"]) + int(b.get("river_crossing", 0)), atk_discipline)
			var dmg_to_atk := _compute_side_damage(def_regs, atk_regs, int(b["defender_dice"]), int(b["phase"]), 0, def_discipline)
			var d_loss := _apply_damage(def_regs, dmg_to_def)
			var a_loss := _apply_damage(atk_regs, dmg_to_atk)
			b["defender_daily_loss"] = d_loss
			b["attacker_daily_loss"] = a_loss
			b["defender_losses"] = int(b["defender_losses"]) + d_loss
			b["attacker_losses"] = int(b["attacker_losses"]) + a_loss
			for aid in b["attacker_armies"]:
				if state.armies.has(aid):
					state.army_sys.recalc_army_stats(state.armies[aid])
			for aid in b["defender_armies"]:
				if state.armies.has(aid):
					state.army_sys.recalc_army_stats(state.armies[aid])

		b["phase_day"] = int(b["phase_day"]) + 1

		var atk_left := _active_regiments(state, b["attacker_armies"]).size()
		var def_left := _active_regiments(state, b["defender_armies"]).size()
		if atk_left == 0 or def_left == 0:
			var winner_is_atk := (atk_left > 0 and def_left == 0)
			_finish_battle(state, int(pid), winner_is_atk, false)

	state.battles_changed.emit()
	state.armies_changed.emit()


func _active_regiments(state: Node, army_ids: Array, multipliers: Array[float] = []) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for aid in army_ids:
		if not state.armies.has(aid):
			continue
		var army: Dictionary = state.armies[aid]
		var c: Dictionary = state.countries.get(army.get("owner", ""), {})
		var discipline: float = maxf(0.0, 1.0 + float(c.get("modifiers", {}).get("discipline", 0.0)))
		for reg in army.get("regiments", []):
			if int(reg.get("strength", 0)) > 0 and float(reg.get("morale", 0.0)) > 0.001:
				res.append(reg)
				multipliers.append(discipline)
	return res


func _compute_side_damage(attackers: Array[Dictionary], defenders: Array[Dictionary], dice: int, phase: int, terrain_pen: int, multipliers: Array[float]) -> Array:
	var str_dmg: Array[float] = []
	var mor_dmg: Array[float] = []
	str_dmg.resize(defenders.size())
	mor_dmg.resize(defenders.size())
	str_dmg.fill(0.0)
	mor_dmg.fill(0.0)

	var front_mod := float(_cd("front_line_modifier", 1.0))
	var back_mod := float(_cd("back_line_modifier", 0.5))
	var str_mult := float(_cd("strength_mult", 0.20))
	var mor_mult := float(_cd("morale_mult", 1.75))
	var mor_div: float = maxf(0.01, float(_cd("morale_divisor", 3.0)))
	var def_tactics := maxf(float(_cd("tech_base", {}).get("military_tactics", 1.0)), 0.25)

	for i in attackers.size():
		var areg := attackers[i]
		var tidx := i % defenders.size()
		var dreg := defenders[tidx]
		var au := GameData.get_unit(str(areg.get("unit_id", "")))
		var du := GameData.get_unit(str(dreg.get("unit_id", "")))
		var rtype := str(areg.get("type", "infantry"))
		var line_mod := back_mod if rtype == "artillery" else front_mod
		var tech_m := _tech_mult(rtype, phase)
		var strength_ratio := float(areg.get("strength", 0)) / 1000.0
		var max_mor := float(areg.get("max_morale", 2.5))

		var off_pip := int(au.get("offensive_fire", 0)) if phase == 0 else int(au.get("offensive_shock", 0))
		var def_pip := int(du.get("defensive_fire", 0)) if phase == 0 else int(du.get("defensive_shock", 0))
		var net_str := dice + off_pip - def_pip - terrain_pen
		var base_str := _lookup_base(net_str)
		var casualties := base_str * line_mod * tech_m * strength_ratio / def_tactics * str_mult

		var off_m := int(au.get("offensive_morale", 0))
		var def_m := int(du.get("defensive_morale", 0))
		var net_mor := dice + off_m - def_m - terrain_pen
		var base_mor := _lookup_base(net_mor) / 1000.0
		var m_loss := base_mor * (max_mor / mor_div) * strength_ratio * tech_m * mor_mult

		str_dmg[tidx] += casualties * multipliers[i]
		mor_dmg[tidx] += m_loss * multipliers[i]

	return [str_dmg, mor_dmg]


func _apply_damage(targets: Array[Dictionary], dmg_pair: Array) -> int:
	var str_dmg: Array = dmg_pair[0]
	var mor_dmg: Array = dmg_pair[1]
	var total_killed := 0
	for i in targets.size():
		var reg := targets[i]
		var before := int(reg.get("strength", 0))
		var kill := int(round(float(str_dmg[i])))
		if kill == 0 and float(str_dmg[i]) > 0.2:
			kill = 1
		var after := maxi(0, before - kill)
		reg["strength"] = after
		total_killed += (before - after)
		var m_after := maxf(0.0, float(reg.get("morale", 0.0)) - float(mor_dmg[i]))
		reg["morale"] = m_after
	return total_killed


func retreat_battle(state: Node, pid: int, tag: String) -> bool:
	if not state.battles.has(pid):
		return false
	var b: Dictionary = state.battles[pid]
	var min_days := int(_cd("min_retreat_days", 12))
	if int(b["day_count"]) < min_days:
		return false
	if tag == b["attacker_tag"]:
		_finish_battle(state, pid, false, true)
		state.battles_changed.emit()
		state.armies_changed.emit()
		return true
	if tag == b["defender_tag"]:
		_finish_battle(state, pid, true, true)
		state.battles_changed.emit()
		state.armies_changed.emit()
		return true
	return false


func _finish_battle(state: Node, pid: int, winner_is_atk: bool, manual_retreat: bool) -> void:
	var b: Dictionary = state.battles[pid]
	var win_ids: Array = b["attacker_armies"] if winner_is_atk else b["defender_armies"]
	var lose_ids: Array = b["defender_armies"] if winner_is_atk else b["attacker_armies"]
	var win_tag: String = b["attacker_tag"] if winner_is_atk else b["defender_tag"]
	var lose_tag: String = b["defender_tag"] if winner_is_atk else b["attacker_tag"]

	var win_troops := _side_troops(state, win_ids)
	var lose_troops := _side_troops(state, lose_ids)
	var overrun_ratio := float(_cd("overrun_ratio", 10.0))
	var early_ratio := float(_cd("early_wipe_ratio", 2.0))
	var min_days := int(_cd("min_retreat_days", 12))

	var safe_pid := _pick_retreat_province(state, pid, lose_tag)
	var wipe := false
	if lose_troops <= 0 or safe_pid <= 0:
		wipe = true
	elif not manual_retreat:
		if float(win_troops) >= overrun_ratio * float(lose_troops):
			wipe = true
		elif int(b["day_count"]) < min_days and float(win_troops) >= early_ratio * float(lose_troops):
			wipe = true

	for aid in win_ids:
		if state.armies.has(aid):
			state.armies[aid]["in_battle_province"] = -1

	for aid in lose_ids:
		if not state.armies.has(aid):
			continue
		if wipe:
			state.armies.erase(aid)
		else:
			var a: Dictionary = state.armies[aid]
			a["in_battle_province"] = -1
			a["retreating"] = true
			a["target_province"] = safe_pid
			a["travel_days_total"] = state.army_sys.calc_travel_days(pid, safe_pid)
			a["travel_days_elapsed"] = 0

	var result := {
		"province_id": pid,
		"winner_tag": win_tag,
		"loser_tag": lose_tag,
		"attacker_losses": b["attacker_losses"],
		"defender_losses": b["defender_losses"],
		"days": b["day_count"],
		"annihilated": wipe,
		"retreat_to": -1 if wipe else safe_pid,
	}
	state.last_battle_result = result
	state.battles.erase(pid)
	var b_weight := clampf(4.0 + float(b["attacker_losses"] + b["defender_losses"]) / 600.0, 4.0, 12.0)
	var pname := str(GameData.provinces.get(pid, {}).get("name", ""))
	state.diplomacy_sys.record_battle(state, win_tag, lose_tag, b_weight, pname)
	if state.authenticity_sys != null and (state.is_player(win_tag) or state.is_player(lose_tag)):
		var verb := "Victoria" if state.is_player(win_tag) else "Derrota"
		state.authenticity_sys.add_log(state, "battle", "%s en %s (%s vence a %s)." % [
			verb, pname, GameData.country_name(win_tag), GameData.country_name(lose_tag)
		], pid)
	state.battle_ended.emit(result)


func _pick_retreat_province(state: Node, from_pid: int, tag: String) -> int:
	var nbs := GameData.get_land_neighbors(from_pid)
	if nbs.is_empty():
		return -1
	var own_safe: Array[int] = []
	var neutral_safe: Array[int] = []
	for nid in nbs:
		var has_enemy := false
		for aid in state.armies:
			var a: Dictionary = state.armies[aid]
			if int(a.get("province_id", -1)) == nid and are_at_war(state, tag, str(a.get("owner", ""))):
				has_enemy = true
				break
		if has_enemy:
			continue
		var own := str(state.provinces.get(nid, {}).get("owner", ""))
		if own == tag:
			own_safe.append(nid)
		elif not are_at_war(state, tag, own):
			neutral_safe.append(nid)
	if not own_safe.is_empty():
		return own_safe[0]
	if not neutral_safe.is_empty():
		return neutral_safe[0]
	return nbs[0]
