class_name RecruitmentSystem
extends RefCounted
## Sistema de soldadesca (manpower), refuerzos mensuales y reclutamiento tactil por provincia.


func _reg_cost_gold(reg_type: String) -> float:
	match reg_type:
		"cavalry":
			return float(GameData.defines.get("cavalry_cost", 21.0))
		"artillery":
			return float(GameData.defines.get("artillery_cost", 30.0))
		_:
			return float(GameData.defines.get("infantry_cost", 9.0))


func get_recruit_days(reg_type: String) -> int:
	match reg_type:
		"cavalry":
			return int(GameData.defines.get("cavalry_time", 90))
		"artillery":
			return int(GameData.defines.get("artillery_time", 120))
		_:
			return int(GameData.defines.get("infantry_time", 60))


func get_regiment_manpower_cost() -> int:
	return int(GameData.defines.get("regiment_manpower_cost", 1000))


func init_country_manpower(state: Node) -> void:
	var years := float(GameData.defines.get("max_manpower_years", 10))
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		recalculate_country_manpower(tag, state)
		c["manpower"] = float(c.get("max_manpower", 2000.0))
		c["manpower_years"] = years


func recalculate_country_manpower(tag: String, state: Node) -> void:
	if not state.countries.has(tag):
		return
	var c: Dictionary = state.countries[tag]
	var prov_mp_sum := 0.0
	for pid in c.get("provinces", []):
		if state.provinces.has(pid):
			var pst: Dictionary = state.provinces[pid]
			if str(pst.get("controller", tag)) == tag:
				prov_mp_sum += float(pst.get("manpower", 1.0))
	var years := maxf(1.0, float(GameData.defines.get("max_manpower_years", 10)))
	# Cada punto provincial aporta ~500 hombres al tope maximo (minimo 2000) y se rellena en 10 anos (120 meses)
	var max_mp := maxf(2000.0, prov_mp_sum * 500.0)
	var monthly_mp := maxf(50.0, max_mp / (years * 12.0))
	var mods: Dictionary = c.get("modifiers", {})
	max_mp *= maxf(0.0, 1.0 + float(mods.get("global_manpower_modifier", 0.0)))
	monthly_mp *= maxf(0.0, 1.0 + float(mods.get("manpower_recovery", 0.0)))
	c["max_manpower"] = max_mp
	c["monthly_manpower"] = monthly_mp
	if not c.has("manpower"):
		c["manpower"] = max_mp
	else:
		c["manpower"] = minf(max_mp, float(c["manpower"]))


func can_recruit(state: Node, pid: int, reg_type: String) -> Dictionary:
	if not state.provinces.has(pid):
		return {"ok": false, "reason": "Provincia inválida"}
	var pst: Dictionary = state.provinces[pid]
	var tag := str(pst.get("owner", ""))
	if tag == "" or not state.countries.has(tag):
		return {"ok": false, "reason": "Sin dueño"}
	if str(pst.get("controller", tag)) != tag:
		return {"ok": false, "reason": "Provincia ocupada"}
	if state.battles.has(pid) or state.sieges.has(pid):
		return {"ok": false, "reason": "En combate/asedio"}

	var mp_cost := get_regiment_manpower_cost()
	var c: Dictionary = state.countries[tag]
	if float(c.get("manpower", 0.0)) < float(mp_cost):
		return {"ok": false, "reason": "Sin soldadesca"}

	var gold_cost := _reg_cost_gold(reg_type)
	if not state.can_afford(tag, gold_cost):
		return {"ok": false, "reason": "Sin tesoro"}

	return {"ok": true, "gold_cost": gold_cost, "mp_cost": mp_cost, "days": get_recruit_days(reg_type)}


func start_recruitment(state: Node, pid: int, reg_type: String) -> bool:
	var chk := can_recruit(state, pid, reg_type)
	if not bool(chk.get("ok", false)):
		return false
	var tag := str(state.provinces[pid]["owner"])
	var gold_cost := float(chk["gold_cost"])
	var mp_cost := int(chk["mp_cost"])
	var days := int(chk["days"])

	if not state.spend(tag, gold_cost):
		return false
	state.countries[tag]["manpower"] = maxf(0.0, float(state.countries[tag]["manpower"]) - float(mp_cost))

	var tech_group: String = str(state.countries[tag].get("technology_group", GameData.countries.get(tag, {}).get("technology_group", "western")))
	var unit_id := GameData.get_default_unit_id(tech_group, reg_type)
	if not state.recruit_queue.has(pid):
		state.recruit_queue[pid] = []
	(state.recruit_queue[pid] as Array).append({
		"owner": tag,
		"type": reg_type,
		"unit_id": unit_id,
		"days_total": days,
		"days_elapsed": 0,
	})
	state.economy_updated.emit()
	state.recruitment_changed.emit()
	return true


func on_day_passed(state: Node) -> void:
	if state.recruit_queue.is_empty():
		return
	var pids: Array = state.recruit_queue.keys()
	var changed := false
	for pid_v in pids:
		var pid := int(pid_v)
		var q: Array = state.recruit_queue[pid]
		if q.is_empty():
			state.recruit_queue.erase(pid)
			continue
		var pst: Dictionary = state.provinces.get(pid, {})
		var item: Dictionary = q[0]
		# Cancelar si la provincia fue ocupada o entro en asedio
		if str(pst.get("controller", "")) != str(item["owner"]) or state.sieges.has(pid):
			q.remove_at(0)
			if q.is_empty():
				state.recruit_queue.erase(pid)
			changed = true
			continue

		item["days_elapsed"] = int(item["days_elapsed"]) + 1
		changed = true
		if int(item["days_elapsed"]) >= int(item["days_total"]):
			q.remove_at(0)
			if q.is_empty():
				state.recruit_queue.erase(pid)
			_spawn_recruited_regiment(state, pid, item)
	if changed:
		state.recruitment_changed.emit()


func _spawn_recruited_regiment(state: Node, pid: int, item: Dictionary) -> void:
	var tag := str(item["owner"])
	var rtype := str(item["type"])
	var tech_group: String = str(state.countries.get(tag, {}).get("technology_group", GameData.countries.get(tag, {}).get("technology_group", "western")))
	var max_mor := float(GameData.combat_defines.get("base_max_morale", 2.5))
	var reg: Dictionary = state.army_sys.create_regiment(rtype, tech_group, max_mor)
	reg["unit_id"] = str(item["unit_id"])

	# Unir a un ejercito estacionado propio en la provincia si existe
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("province_id", -1)) == pid and str(a.get("owner", "")) == tag \
				and int(a.get("in_battle_province", -1)) <= 0 and not bool(a.get("retreating", false)) \
				and int(a.get("target_province", -1)) <= 0:
			(a["regiments"] as Array).append(reg)
			state.army_sys.recalc_army_stats(a)
			state.economy.recalculate_country(tag, state)
			state.armies_changed.emit()
			state.economy_updated.emit()
			return

	# Si no hay ejercito estacionado, crear uno nuevo
	var new_id: int = state.next_army_id
	state.next_army_id += 1
	var army := {
		"id": new_id,
		"owner": tag,
		"province_id": pid,
		"regiments": [reg],
		"troops": 1000,
		"morale": max_mor,
		"max_morale": max_mor,
		"target_province": -1,
		"travel_days_total": 0,
		"travel_days_elapsed": 0,
		"in_battle_province": -1,
		"retreating": false,
		"attrition_pct": 0.0,
		"visual_pos": GameData.province_centroid(pid),
	}
	state.armies[new_id] = army
	state.economy.recalculate_country(tag, state)
	state.armies_changed.emit()
	state.economy_updated.emit()


func on_month_passed(state: Node) -> void:
	var rate := float(GameData.defines.get("reinforce_rate", 0.1))
	for tag in state.countries:
		recalculate_country_manpower(tag, state)
		var c: Dictionary = state.countries[tag]
		c["manpower"] = minf(float(c["max_manpower"]), float(c["manpower"]) + float(c["monthly_manpower"]))

	# Refuerzos mensuales automaticos de regimientos incompletos consumiendo manpower real
	var reinforced_any := false
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("in_battle_province", -1)) > 0:
			continue
		var tag := str(a.get("owner", ""))
		if not state.countries.has(tag):
			continue
		var c: Dictionary = state.countries[tag]
		var mp_avail: int = floori(float(c.get("manpower", 0.0)))
		# El coste de los refuerzos de este sistema se paga en reservas.
		var unit_cost: float = maxf(0.1, 1.0 + float(c.get("modifiers", {}).get("reinforcement_cost_modifier", 0.0)))
		if mp_avail <= 0:
			continue
		var pid := int(a.get("province_id", -1))
		var pst: Dictionary = state.provinces.get(pid, {})
		var friendly := (str(pst.get("controller", "")) == tag or str(pst.get("owner", "")) == tag)
		var mult := 1.0 if friendly else 0.5
		var army_changed := false
		for reg in a.get("regiments", []):
			var cur := int(reg.get("strength", 0))
			var mx := int(reg.get("max_strength", 1000))
			if cur >= mx:
				continue
			var want := mini(mx - cur, maxi(1, int(round(float(mx) * rate * mult))))
			var take: int = mini(want, floori(float(mp_avail) / unit_cost))
			if take > 0:
				reg["strength"] = cur + take
				mp_avail -= ceili(take * unit_cost)
				army_changed = true
				reinforced_any = true
			if mp_avail <= 0:
				break
		c["manpower"] = float(mp_avail)
		if army_changed:
			state.army_sys.recalc_army_stats(a)

	if reinforced_any:
		state.armies_changed.emit()
	state.economy_updated.emit()
