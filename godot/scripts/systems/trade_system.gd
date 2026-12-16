class_name TradeSystem
extends RefCounted
## Motor de Comercio y Centros de Comercio (CoT) del juego base de EU3 (Fase 7).
## Formulas auditadas de CCenterOfTrade (FUN_0053b8e0, FUN_0053c430) y common/defines.txt.


func _tdef(key: String, default_val: Variant) -> Variant:
	var defs: Dictionary = GameData.trade_data.get("defines", {})
	return defs.get(key, default_val)


func _nearest_center(point: Vector2, centers: Dictionary) -> int:
	var nearest: int = -1
	var distance: float = INF
	for cid: int in centers:
		var candidate: float = GameData.wrapped_distance_px(point, centers[cid])
		if candidate < distance:
			nearest = cid
			distance = candidate
	return nearest


func _historical_centers(state: Node, initial: Array) -> Dictionary:
	var centers: Dictionary = {}
	for pid: int in state.provinces:
		var st: Dictionary = state.provinces[pid]
		if bool(st.get("cot", false)):
			centers[pid] = GameData.province_centroid(pid)
	# Conservar cobertura regional si falta el registro o no hay un sustituto cercano.
	for original in initial:
		var cid: int = int(original)
		var st: Dictionary = state.provinces.get(cid, {})
		if centers.has(cid) or str(st.get("owner", "")) == "":
			continue
		var point: Vector2 = GameData.province_centroid(cid)
		var nearest: int = _nearest_center(point, centers)
		if not st.has("cot") or nearest < 0 or GameData.wrapped_distance_px(point, centers[nearest]) > 300.0:
			centers[cid] = point
	return centers


func init_trade(state: Node) -> void:
	state.cots.clear()
	state.merchant_transit.clear()
	var init_cots: Array = GameData.trade_data.get("initial_cots", [])
	var prov_cot: Dictionary = GameData.trade_data.get("province_cot", {})
	if state.scenario_date_int() != 13991014:
		var centers: Dictionary = _historical_centers(state, init_cots)
		init_cots = centers.keys()
		prov_cot = {}
		for pid: int in state.provinces:
			var st: Dictionary = state.provinces[pid]
			st["cot_id"] = -1
			if GameData.provinces[pid].get("type", "") != "land" or str(st.get("owner", "")) == "":
				continue
			var nearest: int = _nearest_center(GameData.province_centroid(pid), centers)
			st["cot_id"] = nearest
			prov_cot[pid] = nearest

	for cid_v in init_cots:
		var cid := int(cid_v)
		if not state.provinces.has(cid):
			continue
		var own := str(state.provinces[cid].get("owner", ""))
		state.cots[cid] = {
			"province_id": cid,
			"name": str(GameData.provinces.get(cid, {}).get("name", "CoT %d" % cid)),
			"owner": own,
			"value": 0.0,
			"provinces": [],
			"merchants": {},
		}

	for pid_str in prov_cot:
		var pid := int(pid_str)
		var cid := int(prov_cot[pid_str])
		if state.cots.has(cid) and state.provinces.has(pid):
			(state.cots[cid]["provinces"] as Array).append(pid)

	# Mercaderes iniciales coherentes en cada CoT (dueno + vecinos comerciales)
	var max_slots := int(_tdef("cot_max_levels", 20))
	for cid in state.cots:
		var cot: Dictionary = state.cots[cid]
		var merch: Dictionary = cot["merchants"]
		var used := 0
		var own := str(cot["owner"])
		if own != "" and state.countries.has(own):
			merch[own] = 3
			used += 3
		# Recolectar paises con provincias en el CoT
		var local_tags: Dictionary = {}
		for pid_v in cot["provinces"]:
			var pown := str(state.provinces.get(int(pid_v), {}).get("owner", ""))
			if pown != "" and pown != own and state.countries.has(pown):
				local_tags[pown] = int(local_tags.get(pown, 0)) + 1
		var sorted_tags: Array = local_tags.keys()
		sorted_tags.sort_custom(func(a, b): return int(local_tags[a]) > int(local_tags[b]))
		for t_v in sorted_tags:
			if used + 2 > max_slots - 4:
				break
			var t := str(t_v)
			merch[t] = 2
			used += 2

	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		c["merchants"] = 3.0
		c["max_merchants"] = 5.0
		c["yearly_merchants"] = 2.0
		c["monthly_trade_income"] = 0.0

	recalculate_all_cots(state)


func get_trade_good_price(good_id: String) -> float:
	var goods: Dictionary = GameData.trade_data.get("trade_goods", {})
	if goods.has(good_id):
		return float(goods[good_id].get("base_price", 10.0))
	return 10.0


func get_trade_good_name(good_id: String) -> String:
	var goods: Dictionary = GameData.trade_data.get("trade_goods", {})
	if goods.has(good_id):
		return str(goods[good_id].get("name", good_id))
	return good_id


func recalculate_cot(state: Node, cot_pid: int) -> float:
	if not state.cots.has(cot_pid):
		return 0.0
	var cot: Dictionary = state.cots[cot_pid]
	cot["owner"] = str(state.provinces.get(cot_pid, {}).get("owner", ""))
	var val := 0.0
	for pid_v in cot.get("provinces", []):
		var pid := int(pid_v)
		var pst: Dictionary = state.provinces.get(pid, {})
		if str(pst.get("owner", "")) == "" or bool(pst.get("is_colony", false)):
			continue
		var good := str(pst.get("trade_goods", "grain"))
		var price := get_trade_good_price(good)
		var bt := maxf(1.0, float(pst.get("base_tax", 1.0)))
		val += price * (0.8 + bt * 0.12)
	cot["value"] = val
	return val


func recalculate_all_cots(state: Node) -> void:
	var annual: Dictionary = {}
	for cid in state.cots:
		recalculate_cot(state, int(cid))
		# Solo los países con puestos en este centro perciben ingresos.
		for tag: String in state.cots[cid].get("merchants", {}):
			annual[tag] = float(annual.get(tag, 0.0)) + get_country_cot_annual_income(state, tag, int(cid))
	for tag in state.countries:
		state.countries[tag]["monthly_trade_income"] = float(annual.get(tag, 0.0)) / 12.0


func get_total_merchants_in_cot(cot: Dictionary) -> int:
	var tot := 0
	var merch: Dictionary = cot.get("merchants", {})
	for t in merch:
		tot += int(merch[t])
	return tot


func get_max_merchants_per_country(state: Node, tag: String) -> int:
	var mono_lvl := int(_tdef("monopoly_tech_level", 15))
	var t_lvl: int = state.tech_sys.get_tech_level(state, tag, "trade")
	if t_lvl >= mono_lvl:
		return int(_tdef("cot_monopoly", 6))
	return 5


# Formula auditada de FUN_0053b8e0 + FUN_0053c430
func get_country_cot_annual_income(state: Node, tag: String, cot_pid: int) -> float:
	if not state.cots.has(cot_pid) or not state.countries.has(tag):
		return 0.0
	var cot: Dictionary = state.cots[cot_pid]
	var m := int((cot.get("merchants", {}) as Dictionary).get(tag, 0))
	if m <= 0:
		return 0.0
	var max_slots := maxi(1, int(_tdef("cot_max_levels", 20)))
	var mono_req := int(_tdef("cot_monopoly", 6))
	var occ := get_total_merchants_in_cot(cot)
	var eff_slots := m
	if m >= mono_req and occ < max_slots:
		eff_slots += (max_slots - occ)
	var te := maxf(0.10, float(state.countries[tag].get("modifiers", {}).get("trade_efficiency", 0.25)))
	var val := float(cot.get("value", 0.0))
	return val * (float(eff_slots) / float(max_slots)) * te


func get_country_trade_income_monthly(state: Node, tag: String) -> float:
	var annual := 0.0
	for cid in state.cots:
		annual += get_country_cot_annual_income(state, tag, int(cid))
	return annual / 12.0


func get_merchant_cost(state: Node, tag: String, cot_pid: int) -> float:
	var base := float(_tdef("merchant_cost", 5.0))
	var cap := int(state.countries.get(tag, {}).get("capital", 0))
	var dist := 0.0
	if cap > 0:
		dist = GameData.province_centroid(cap).distance_to(GameData.province_centroid(cot_pid))
	var mod := float(state.countries.get(tag, {}).get("modifiers", {}).get("merchant_cost", 0.0))
	return maxf(2.0, (base + clampf(dist / 160.0, 0.0, 15.0)) * maxf(0.3, 1.0 + mod))


func get_merchant_travel_days(state: Node, tag: String, cot_pid: int) -> int:
	var cap := int(state.countries.get(tag, {}).get("capital", 0))
	var dist := 100.0
	if cap > 0:
		dist = GameData.province_centroid(cap).distance_to(GameData.province_centroid(cot_pid))
	var mult := float(_tdef("merchant_time_distance", 0.25))
	return clampi(int(round(dist * mult * 0.2)), 5, 45)


func get_placement_chance(state: Node, tag: String, cot_pid: int) -> float:
	if not state.countries.has(tag) or not state.cots.has(cot_pid):
		return 0.35
	var c: Dictionary = state.countries[tag]
	var base := float(_tdef("merchant_chance", 0.35))
	var te := float(c.get("modifiers", {}).get("trade_efficiency", 0.25))
	var stab := float(c.get("stability", 0))
	var pmod := float(c.get("modifiers", {}).get("merchant_placement_chance", 0.0))
	var own_bonus := 0.15 if str(state.cots[cot_pid].get("owner", "")) == tag else 0.0
	return clampf(base + te * 0.5 + stab * 0.05 + pmod + own_bonus, 0.05, 0.98)


func get_compete_chance(state: Node, tag: String, rival_tag: String, cot_pid: int) -> float:
	if not state.countries.has(tag) or not state.cots.has(cot_pid):
		return 0.50
	var c: Dictionary = state.countries[tag]
	var base := float(_tdef("merchant_compete", 0.50))
	var my_te := float(c.get("modifiers", {}).get("trade_efficiency", 0.25))
	var my_cc := float(c.get("modifiers", {}).get("merchant_compete_chance", 0.0))
	var my_pr := float(c.get("prestige", 0.0))
	var my_bb := float(c.get("badboy", 0.0))
	var rv_te := 0.25
	var rv_cc := 0.0
	var rv_pr := 0.0
	if state.countries.has(rival_tag):
		var rc: Dictionary = state.countries[rival_tag]
		rv_te = float(rc.get("modifiers", {}).get("trade_efficiency", 0.25))
		rv_cc = float(rc.get("modifiers", {}).get("merchant_compete_chance", 0.0))
		rv_pr = float(rc.get("prestige", 0.0))
	var own_bonus := 0.10 if str(state.cots[cot_pid].get("owner", "")) == tag else 0.0
	return clampf(base + (my_te - rv_te) * 0.5 + (my_cc - rv_cc) + (my_pr - rv_pr) * 0.002 - my_bb * 0.02 + own_bonus, 0.05, 0.98)


func get_effective_chance_display(state: Node, tag: String, cot_pid: int) -> float:
	if not state.cots.has(cot_pid):
		return 0.0
	var cot: Dictionary = state.cots[cot_pid]
	var max_slots := int(_tdef("cot_max_levels", 20))
	if get_total_merchants_in_cot(cot) < max_slots:
		return get_placement_chance(state, tag, cot_pid)
	var rival := _pick_rival_in_cot(state, cot, tag)
	if rival != "":
		return get_compete_chance(state, tag, rival, cot_pid)
	return get_placement_chance(state, tag, cot_pid)


func _pick_rival_in_cot(state: Node, cot: Dictionary, exclude_tag: String) -> String:
	var merch: Dictionary = cot.get("merchants", {})
	var best_t := ""
	var best_m := -1
	for t_v in merch:
		var t := str(t_v)
		var cnt := int(merch[t])
		if t != exclude_tag and cnt > 0 and cnt > best_m:
			if state != null and state.diplomacy_sys != null and state.diplomacy_sys.has_trade_agreement(state, exclude_tag, t):
				continue
			best_m = cnt
			best_t = t
	return best_t


func can_send_merchant(state: Node, tag: String, cot_pid: int) -> Dictionary:
	if not state.countries.has(tag) or not state.cots.has(cot_pid):
		return {"ok": false, "reason": "CoT inválido"}
	var cot_own := str(state.cots[cot_pid].get("owner", ""))
	if cot_own != "" and cot_own != tag and state.diplomacy_sys != null and state.diplomacy_sys.has_trade_embargo(state, cot_own, tag):
		return {"ok": false, "reason": "Embargado por %s" % GameData.country_name(cot_own)}
	if state.is_player(tag) and not state.colonial_sys.is_discovered(state, tag, cot_pid):
		return {"ok": false, "reason": "Sin descubrir"}
	var c: Dictionary = state.countries[tag]
	if float(c.get("merchants", 0.0)) < 1.0:
		return {"ok": false, "reason": "Sin mercaderes"}
	var cot: Dictionary = state.cots[cot_pid]
	var cur_m := int((cot.get("merchants", {}) as Dictionary).get(tag, 0))
	var max_m := get_max_merchants_per_country(state, tag)
	if cur_m >= max_m:
		return {"ok": false, "reason": "Máximo alcanzado (%d)" % max_m}
	var cost := get_merchant_cost(state, tag, cot_pid)
	if not state.can_afford(tag, cost):
		return {"ok": false, "reason": "Sin tesoro (%.1f)" % cost}
	return {"ok": true, "cost": cost, "days": get_merchant_travel_days(state, tag, cot_pid)}


func send_merchant(state: Node, tag: String, cot_pid: int) -> Dictionary:
	var chk := can_send_merchant(state, tag, cot_pid)
	if not bool(chk["ok"]):
		return chk
	var c: Dictionary = state.countries[tag]
	var cost := float(chk["cost"])
	state.spend(tag, cost) # Gratis para jugador (∞), coste real para IA
	c["merchants"] = maxf(0.0, float(c["merchants"]) - 1.0)
	state.merchant_transit.append({
		"owner": tag,
		"cot_pid": cot_pid,
		"days_elapsed": 0,
		"days_total": int(chk["days"]),
	})
	state.trade_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "cost": cost, "days": int(chk["days"])}


func _resolve_merchant_arrival(state: Node, tag: String, cot_pid: int) -> bool:
	if not state.cots.has(cot_pid) or not state.countries.has(tag):
		return false
	var cot: Dictionary = state.cots[cot_pid]
	var merch: Dictionary = cot["merchants"]
	var cur_m := int(merch.get(tag, 0))
	var max_m := get_max_merchants_per_country(state, tag)
	if cur_m >= max_m:
		return false
	var max_slots := int(_tdef("cot_max_levels", 20))
	var occ := get_total_merchants_in_cot(cot)
	var success := false
	if occ < max_slots:
		var ch := get_placement_chance(state, tag, cot_pid)
		if randf() <= ch:
			merch[tag] = cur_m + 1
			success = true
	else:
		var rival := _pick_rival_in_cot(state, cot, tag)
		if rival != "":
			var ch := get_compete_chance(state, tag, rival, cot_pid)
			if randf() <= ch:
				var rv_cnt := int(merch.get(rival, 0)) - 1
				if rv_cnt <= 0:
					merch.erase(rival)
				else:
					merch[rival] = rv_cnt
				merch[tag] = cur_m + 1
				success = true
	if success:
		state.countries[tag]["monthly_trade_income"] = get_country_trade_income_monthly(state, tag)
		state.economy.recalculate_country(tag, state)
		state.economy_updated.emit()
	state.trade_changed.emit()
	return success


func on_day_passed(state: Node) -> void:
	if state.merchant_transit.is_empty():
		return
	var remain: Array = []
	var resolved_any := false
	for item in state.merchant_transit:
		item["days_elapsed"] = int(item["days_elapsed"]) + 1
		if int(item["days_elapsed"]) >= int(item["days_total"]):
			_resolve_merchant_arrival(state, str(item["owner"]), int(item["cot_pid"]))
			resolved_any = true
		else:
			remain.append(item)
	state.merchant_transit = remain
	if resolved_any:
		state.trade_changed.emit()


func on_month_passed(state: Node) -> void:
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		var stab := maxi(0, int(c.get("stability", 0)))
		var m_mod := float(c.get("modifiers", {}).get("merchants", 0.0))
		var yr := maxf(0.5, 2.0 + float(stab) + m_mod)
		c["yearly_merchants"] = yr
		var mx := float(c.get("max_merchants", 5.0))
		c["merchants"] = minf(mx, float(c.get("merchants", 0.0)) + yr / 12.0)
	recalculate_all_cots(state)
	state.trade_changed.emit()
