class_name ColonialSystem
extends RefCounted
## Sistema de Terra Incognita (descubrimiento real), exploracion y colonizacion progresiva.


func _col_cfg(key: String, default_val: Variant) -> Variant:
	var cfg: Dictionary = GameData.combat_defines.get("colonial", {})
	return cfg.get(key, default_val)


func init_country_discovery(state: Node, tag: String) -> void:
	var disc: Dictionary = {}
	var base_group: String = str(GameData.countries.get(tag, {}).get("technology_group", "western"))
	var grp: String = str(state.countries.get(tag, {}).get("tech_group", base_group))
	for pid in GameData.provinces:
		var p: Dictionary = GameData.provinces[pid]
		var dlist: Array = p.get("discovered_by", [])
		var pst: Dictionary = state.provinces.get(pid, {})
		var historical: Array = pst.get("discovered_by", [])
		if grp in dlist or tag in dlist or grp in historical or tag in historical or str(pst.get("owner", "")) == tag:
			disc[int(pid)] = true
	state.discovered[tag] = disc


func ensure_discovery_loaded(state: Node, tag: String) -> Dictionary:
	if not state.discovered.has(tag):
		init_country_discovery(state, tag)
	return state.discovered[tag]


func is_discovered(state: Node, tag: String, pid: int) -> bool:
	if tag == "":
		return true
	var disc := ensure_discovery_loaded(state, tag)
	return disc.has(pid)


func discover_province(state: Node, tag: String, pid: int) -> bool:
	if tag == "" or not GameData.provinces.has(pid):
		return false
	var disc := ensure_discovery_loaded(state, tag)
	if disc.has(pid):
		return false
	disc[pid] = true
	state.discovery_changed.emit(tag, pid)
	return true


func explore_from_sea(state: Node, tag: String, sea_pid: int) -> int:
	var revealed := 0
	if discover_province(state, tag, sea_pid):
		revealed += 1
	# Revelar costas adyacentes al explorar una zona maritima
	for nb in GameData.get_land_neighbors(sea_pid):
		if discover_province(state, tag, nb):
			revealed += 1
	return revealed


func init_colonists(state: Node) -> void:
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		var has_coast := false
		for pid in c.get("provinces", []):
			if GameData.is_coastal(int(pid)):
				has_coast = true
				break
		c["colonists"] = 3.0 if has_coast else 1.0
		c["max_colonists"] = 5.0
		c["yearly_colonists"] = 1.0


func can_colonize(state: Node, tag: String, pid: int) -> Dictionary:
	if tag == "" or not state.countries.has(tag) or not GameData.provinces.has(pid):
		return {"ok": false, "reason": "Provincia inválida"}
	var pmeta: Dictionary = GameData.provinces[pid]
	if str(pmeta.get("type", "")) != "land":
		return {"ok": false, "reason": "No es tierra colonizable"}
	if not is_discovered(state, tag, pid):
		return {"ok": false, "reason": "Terra Incognita"}

	var pst: Dictionary = state.provinces[pid]
	var own := str(pst.get("owner", ""))
	var is_own_colony := (own == tag and bool(pst.get("is_colony", false)))
	if own != "" and not is_own_colony:
		return {"ok": false, "reason": "Ya tiene dueño"}

	if not is_own_colony:
		var reachable := GameData.is_coastal(pid)
		if not reachable:
			for nb in GameData.get_land_neighbors(pid):
				if str(state.provinces.get(nb, {}).get("owner", "")) == tag:
					reachable = true
					break
		if not reachable:
			return {"ok": false, "reason": "Requiere costa o frontera propia"}

	var c: Dictionary = state.countries[tag]
	if float(c.get("colonists", 0.0)) < 1.0:
		return {"ok": false, "reason": "Sin colonos disponibles"}

	var cost := float(_col_cfg("colonist_cost", 20.0))
	if not state.can_afford(tag, cost):
		return {"ok": false, "reason": "Sin tesoro"}

	return {"ok": true, "cost": cost, "travel_days": _calc_colonist_days(state, tag, pid), "is_expand": is_own_colony}


func _calc_colonist_days(state: Node, tag: String, pid: int) -> int:
	var cap := int(state.countries[tag].get("capital", 0))
	if cap <= 0:
		return 35
	var d := GameData.wrapped_distance_px(GameData.province_centroid(cap), GameData.province_centroid(pid))
	return clampi(int(round(d / 18.0)), 25, 90)


func send_colonist(state: Node, tag: String, pid: int) -> bool:
	var chk := can_colonize(state, tag, pid)
	if not bool(chk.get("ok", false)):
		return false
	var cost := float(chk["cost"])
	if not state.spend(tag, cost):
		return false
	state.countries[tag]["colonists"] = maxf(0.0, float(state.countries[tag]["colonists"]) - 1.0)
	state.colonist_transit.append({
		"owner": tag,
		"province_id": pid,
		"days_total": int(chk["travel_days"]),
		"days_elapsed": 0,
	})
	state.economy_updated.emit()
	state.colonies_changed.emit()
	return true


func on_day_passed(state: Node) -> void:
	if state.colonist_transit.is_empty():
		return
	var remaining: Array = []
	var changed := false
	for item in state.colonist_transit:
		item["days_elapsed"] = int(item["days_elapsed"]) + 1
		changed = true
		if int(item["days_elapsed"]) >= int(item["days_total"]):
			_on_colonist_arrived(state, str(item["owner"]), int(item["province_id"]))
		else:
			remaining.append(item)
	state.colonist_transit = remaining
	if changed:
		state.colonies_changed.emit()


func _on_colonist_arrived(state: Node, tag: String, pid: int) -> void:
	if not state.provinces.has(pid) or not state.countries.has(tag):
		return
	var pst: Dictionary = state.provinces[pid]
	var own := str(pst.get("owner", ""))
	var threshold := int(_col_cfg("colony_city_threshold", 1000))
	if own == "":
		var cmeta: Dictionary = GameData.countries.get(tag, {})
		if state.scenario_date_int() != 13991014:
			cmeta = state.countries[tag]
		pst["owner"] = tag
		pst["controller"] = tag
		pst["is_colony"] = true
		pst["citysize"] = float(_col_cfg("initial_colony_pop", 100))
		if str(pst.get("culture", "")) == "":
			pst["culture"] = str(cmeta.get("primary_culture", "swedish"))
		if str(pst.get("religion", "")) == "":
			pst["religion"] = str(cmeta.get("religion", "catholic"))
		if float(pst.get("base_tax", 0.0)) <= 0.0:
			pst["base_tax"] = 1
		if not (pid in (state.countries[tag]["provinces"] as Array)):
			(state.countries[tag]["provinces"] as Array).append(pid)
		state.colonies[pid] = {"owner": tag, "province_id": pid}
		state.province_controller_changed.emit(pid, tag)
		state.economy.recalculate_country(tag, state)
		state.economy_updated.emit()
	elif own == tag and bool(pst.get("is_colony", false)):
		pst["citysize"] = float(pst.get("citysize", 100.0)) + float(_col_cfg("colonist_pop_bonus", 100))
		if float(pst["citysize"]) >= float(threshold):
			_complete_colony(state, pid, tag)
	state.colonies_changed.emit()


func _complete_colony(state: Node, pid: int, tag: String) -> void:
	var pst: Dictionary = state.provinces[pid]
	pst["is_colony"] = false
	pst["citysize"] = maxf(1000.0, float(pst.get("citysize", 1000.0)))
	state.colonies.erase(pid)
	state.recruit_sys.recalculate_country_manpower(tag, state)
	state.economy.recalculate_country(tag, state)
	state.colony_completed.emit(pid, tag)
	state.event_sys.trigger_on_action(state, "on_colony_completed", tag, pid)
	state.colonies_changed.emit()
	state.economy_updated.emit()


func on_month_passed(state: Node) -> void:
	# Regeneracion mensual de colonos (+1/ano)
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		var mx := float(c.get("max_colonists", 5.0))
		var yr := float(c.get("yearly_colonists", 1.0))
		c["colonists"] = minf(mx, float(c.get("colonists", 0.0)) + yr / 12.0)

	# Crecimiento mensual de colonias activas
	if state.colonies.is_empty():
		return
	var growth_mo := float(_col_cfg("colonial_growth", 50)) / 12.0
	var threshold := float(_col_cfg("colony_city_threshold", 1000))
	var pids: Array = state.colonies.keys()
	for pid_v in pids:
		var pid := int(pid_v)
		if not state.provinces.has(pid):
			state.colonies.erase(pid)
			continue
		var pst: Dictionary = state.provinces[pid]
		var tag := str(pst.get("owner", ""))
		if not bool(pst.get("is_colony", false)) or tag == "":
			state.colonies.erase(pid)
			continue
		pst["citysize"] = float(pst.get("citysize", 100.0)) + growth_mo
		if float(pst["citysize"]) >= threshold:
			_complete_colony(state, pid, tag)
	state.colonies_changed.emit()
