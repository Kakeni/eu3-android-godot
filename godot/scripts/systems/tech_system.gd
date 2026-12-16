class_name TechSystem
extends RefCounted
## Motor interno del juego base de EU3 (Fase 6):
## 5 ramas tecnologicas, presupuesto/inflacion, estabilidad (-3..+3), politicas internas,
## ideas nacionales, consejeros, edificios base, religion, misioneros y riesgo de revuelta / rebeldes (REB).

const BRANCHES := ["government", "production", "trade", "naval", "land"]
const MIN_TECH_COST := 50.0
const MIN_STABILITY_COST := 25.0
const DEFAULT_POOL_TYPES := ["statesman", "natural_scientist", "artist", "treasurer", "theologian", "army_reformer"]


func _idef(key: String, default_val: Variant) -> Variant:
	var defs: Dictionary = GameData.internal_data.get("defines", {})
	return defs.get(key, default_val)


func init_internal(state: Node) -> void:
	state.building_queue.clear()
	state.missionaries_active.clear()
	var tgroups: Dictionary = GameData.internal_data.get("tech_groups", {})
	var levels_by_group: Dictionary = {}
	var pol_defs: Array = GameData.internal_data.get("policies", [])

	for pid in state.provinces:
		var pst: Dictionary = state.provinces[pid]
		var blds: Array = []
		var flvl := int(pst.get("fort_level", 0))
		for lv in range(1, flvl + 1):
			blds.append("fort%d" % lv)
		pst["buildings"] = blds
		pst["revolt_risk"] = 0.0
		pst["nationalism_years"] = 0.0

	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		var meta_c: Dictionary = GameData.countries.get(tag, {})
		var tg: String = str(c.get("tech_group", c.get("technology_group", meta_c.get("technology_group", "western"))))
		if tg == "" or not tgroups.has(tg):
			tg = "western"
		var rel: String = str(c.get("religion", meta_c.get("religion", "catholic")))
		if rel == "":
			rel = "catholic"
		var pcult: String = str(c.get("primary_culture", meta_c.get("primary_culture", "")))

		var pol_vals: Dictionary = {}
		var hist_pol: Dictionary = c.get("policies", meta_c.get("policies", {}))
		for pdef in pol_defs:
			var pid_k := str(pdef["id"])
			pol_vals[pid_k] = clampi(int(hist_pol.get(pid_k, 0)), -5, 5)

		c["tech_group"] = tg
		c["primary_culture"] = pcult
		c["religion"] = rel
		if not levels_by_group.has(tg):
			var initial: Dictionary = {}
			for branch: String in BRANCHES:
				initial[branch] = GameData.get_tech_level_for_year(branch, state.scenario_year, tg)
			levels_by_group[tg] = initial
		var levels: Dictionary = levels_by_group[tg].duplicate()
		c["tech_levels"] = levels
		c["tech_invest"] = {
			"government": 0.0,
			"production": 0.0,
			"trade": 0.0,
			"naval": 0.0,
			"land": 0.0,
		}
		c["budget"] = {
			"government": 20,
			"production": 20,
			"trade": 20,
			"naval": 20,
			"land": 20,
			"stability": 0,
			"treasury": 0,
		}
		c["stability"] = 0
		c["stability_invest"] = 0.0
		c["inflation"] = 0.0
		c["war_exhaustion"] = 0.0
		c["policies"] = pol_vals
		c["policy_cooldown_end_day"] = 0
		c["ideas"] = []
		if state.scenario_year > 1399 and int(levels["government"]) >= 4:
			_init_historical_ideas(state, tag, c["ideas"])
		c["advisors"] = []
		c["advisor_pool"] = _generate_advisor_pool()
		c["missionaries"] = 2.0
		c["max_missionaries"] = 5.0
		c["yearly_missionaries"] = 0.5
		c["modifiers"] = {}

	for tag in state.countries:
		recalculate_country_modifiers(state, tag)
	refresh_all_revolt_risk(state)


func _init_historical_ideas(state: Node, tag: String, ideas: Array) -> void:
	var slots: int = mini(12, get_max_idea_slots(state, tag))
	var historical: Array = GameData.country_profiles.get(tag, {}).get("historical_ideas", [])
	var available: Dictionary = GameData.internal_data.get("ideas", {})
	for idea in historical + available.keys():
		if ideas.size() >= slots:
			break
		if available.has(idea) and idea not in ideas and _idea_requirement(state, tag, available[idea]) == "":
			ideas.append(str(idea))


func _generate_advisor_pool() -> Array:
	var advs: Dictionary = GameData.internal_data.get("advisors", {})
	var pool: Array = []
	var idx := 1
	for atype in DEFAULT_POOL_TYPES:
		if not advs.has(atype):
			continue
		var ad: Dictionary = advs[atype]
		var skill := 1 + (idx % 3)
		pool.append({
			"id": atype,
			"name": str(ad.get("name", atype)),
			"skill": skill,
			"modifiers": ad.get("modifiers", {}).duplicate(true),
		})
		idx += 1
	# Si faltaron tipos, completar con los primeros disponibles
	if pool.size() < 4:
		for ak in advs:
			if pool.size() >= 6:
				break
			var ad: Dictionary = advs[ak]
			pool.append({
				"id": str(ak),
				"name": str(ad.get("name", ak)),
				"skill": 2,
				"modifiers": ad.get("modifiers", {}).duplicate(true),
			})
	return pool


# --- Modificadores agregados del pais ---
func recalculate_country_modifiers(state: Node, tag: String) -> Dictionary:
	if not state.countries.has(tag):
		return {}
	var c: Dictionary = state.countries[tag]
	var mods: Dictionary = {}
	var add_mod := func(k: String, v: float):
		mods[k] = float(mods.get(k, 0.0)) + v

	# 1) Estabilidad (-3..+3) segun common/static_modifiers.txt
	var stab := int(c.get("stability", 0))
	add_mod.call("global_revolt_risk", -float(stab))
	if stab > 0:
		add_mod.call("global_tax_modifier", 0.10 * float(stab))
	elif stab < 0:
		# Penalizacion extra de negative_stability (-1% RR adicional por punto negativo)
		add_mod.call("global_revolt_risk", -float(stab))

	# 2) Politicas internas (-5..+5)
	var pol_defs: Array = GameData.internal_data.get("policies", [])
	var cpol: Dictionary = c.get("policies", {})
	for pdef in pol_defs:
		var pk := str(pdef["id"])
		var val := int(cpol.get(pk, 0))
		if val == 0:
			continue
		var lin: Dictionary = pdef.get("linear", {})
		for mk in lin:
			add_mod.call(str(mk), float(lin[mk]) * float(val))
		if val < 0:
			var lm: Dictionary = pdef.get("left_specific", {})
			for mk in lm:
				add_mod.call(str(mk), float(lm[mk]) * float(-val))
		elif val > 0:
			var rm: Dictionary = pdef.get("right_specific", {})
			for mk in rm:
				add_mod.call(str(mk), float(rm[mk]) * float(val))

	# 3) Ideas Nacionales adoptadas
	var ideas_dict: Dictionary = GameData.internal_data.get("ideas", {})
	for iid in c.get("ideas", []):
		if ideas_dict.has(iid):
			var imods: Dictionary = ideas_dict[iid].get("modifiers", {})
			for mk in imods:
				add_mod.call(str(mk), float(imods[mk]))

	# 4) Consejeros activos (multiplicados por nivel de habilidad 1..6)
	for adv in c.get("advisors", []):
		var sk := float(adv.get("skill", 1))
		var amods: Dictionary = adv.get("modifiers", {})
		for mk in amods:
			add_mod.call(str(mk), float(amods[mk]) * sk)

	# 5) Religion de estado
	var rels: Dictionary = GameData.internal_data.get("religions", {})
	var rel := str(c.get("religion", "catholic"))
	if rels.has(rel):
		var rmods: Dictionary = rels[rel].get("country_modifiers", {})
		for mk in rmods:
			add_mod.call(str(mk), float(rmods[mk]))

	# 6) Estadisticas de tecnologia (production_efficiency, trade_efficiency, land_morale, naval_morale, supply_limit)
	var tables: Dictionary = GameData.internal_data.get("technologies", {})
	var tlvls: Dictionary = c.get("tech_levels", {})
	for branch in BRANCHES:
		var lvl := int(tlvls.get(branch, 3))
		var tarr: Array = tables.get(branch, [])
		if not tarr.is_empty():
			var idx := clampi(lvl, 0, tarr.size() - 1)
			var st_d: Dictionary = tarr[idx].get("stats", {})
			for sk in st_d:
				if str(sk) in ["production_efficiency", "trade_efficiency", "land_morale", "naval_morale", "supply_limit"]:
					add_mod.call(str(sk), float(st_d[sk]))

	var disaster_key: String = str(state.active_disasters.get(tag, ""))
	var disaster_mods: Dictionary = GameData.eu4_disasters_by_key.get(disaster_key, {}).get("active_modifiers", {})
	for key in disaster_mods:
		add_mod.call(key, float(disaster_mods[key]))
	if state.mode == state.Mode.PLAYING:
		if state.is_lucky_nation(tag):
			add_mod.call("global_tax_modifier", 0.10)
			add_mod.call("manpower_recovery", 0.20)
			add_mod.call("stability_cost_modifier", -0.15)
			add_mod.call("land_morale", 0.05)
		var difficulty: Dictionary = state.get_difficulty_modifiers(state.is_player(tag))
		for key in difficulty:
			add_mod.call(key, float(difficulty[key]))

	c["modifiers"] = mods
	c["yearly_missionaries"] = maxf(0.1, 0.25 + float(mods.get("missionaries", 0.0)))
	return mods


func get_country_mod(state: Node, tag: String, key: String, default_val: float = 0.0) -> float:
	if not state.countries.has(tag):
		return default_val
	return float(state.countries[tag].get("modifiers", {}).get(key, default_val))


# --- Costes auditados de Tecnologia y Estabilidad (eu3game.exe FUN_00615a10 / FUN_00614f90 / FUN_008e81c0) ---
func get_tech_level(state: Node, tag: String, branch: String) -> int:
	if not state.countries.has(tag):
		return 3
	return int(state.countries[tag].get("tech_levels", {}).get(branch, 3))


func get_tech_cost(state: Node, tag: String, branch: String) -> float:
	if not state.countries.has(tag):
		return 1000.0
	var c: Dictionary = state.countries[tag]
	var tables: Dictionary = GameData.internal_data.get("technologies", {})
	var tarr: Array = tables.get(branch, [])
	var cur := get_tech_level(state, tag, branch)
	if tarr.is_empty() or cur >= tarr.size() - 1:
		return 999999.0

	var cur_year := int(tarr[cur].get("average_year", 1400))
	var next_year := int(tarr[cur + 1].get("average_year", cur_year + 10))
	var ydiff := maxi(1, next_year - cur_year)
	var base := float(ydiff) * float(_idef("tech_base_year_mult", 210.0))

	# Escalado por numero de provincias (tabla exacta FUN_00614f90)
	var n_prov := maxi(1, (c.get("provinces", []) as Array).size())
	var ptable: Array = _idef("tech_province_table", [0.50, 0.50, 0.60, 0.70, 0.75, 0.80, 0.90, 0.95, 1.00])
	var p_mult := 1.0
	if n_prov < ptable.size():
		p_mult = float(ptable[n_prov])
	else:
		p_mult = 1.0 + float(_idef("tech_province_slope", 0.0125)) * float(n_prov - 8)

	# Grupo tecnologico (FUN_00615200)
	var tg := str(c.get("tech_group", "western"))
	var grp_mod := maxf(0.10, float(GameData.internal_data.get("tech_groups", {}).get(tg, {}).get("modifier", 1.0)))

	# Penalizacion por adelantarse en fecha (FUN_00615610 + 0xbc4150 = +20%/ano)
	var ahead_yrs := maxi(0, cur_year - GameClock.year)
	var ahead_mult := 1.0 + float(ahead_yrs) * float(_idef("tech_ahead_penalty", 0.20))

	var mods: Dictionary = c.get("modifiers", {})
	var mod_mult := maxf(0.25, 1.0 + float(mods.get("technology_cost", 0.0)) + float(mods.get(branch + "_tech_cost_modifier", 0.0)))
	return maxf(MIN_TECH_COST, base * p_mult / grp_mod * ahead_mult * mod_mult)


func get_stability_cost(state: Node, tag: String) -> float:
	if not state.countries.has(tag):
		return 100.0
	var c: Dictionary = state.countries[tag]
	var rels: Dictionary = GameData.internal_data.get("religions", {})
	var blds_meta: Dictionary = GameData.internal_data.get("buildings", {})
	var crel := str(c.get("religion", "catholic"))
	var ccult := str(c.get("primary_culture", ""))
	var total := 0.0
	for pid_v in c.get("provinces", []):
		var pid := int(pid_v)
		var pst: Dictionary = state.provinces.get(pid, {})
		if bool(pst.get("is_colony", false)):
			continue
		var prel := str(pst.get("religion", crel))
		var rcost := float(rels.get(prel, {}).get("stability_cost", 20.0))
		var pcost := 5.0 + rcost
		if ccult != "" and str(pst.get("culture", ccult)) != ccult:
			pcost += 10.0
		if prel != crel:
			pcost += 10.0
		for bid in pst.get("buildings", []):
			var bmods: Dictionary = blds_meta.get(str(bid), {}).get("modifiers", {})
			pcost += float(bmods.get("stability_cost", 0.0))
		total += maxf(1.0, pcost)
	var stab := int(c.get("stability", 0))
	var level_mult := 1.0
	if stab == 1:
		level_mult = 1.5
	elif stab >= 2:
		level_mult = 2.0
	var mod_mult := maxf(0.25, 1.0 + get_country_mod(state, tag, "stability_cost_modifier", 0.0))
	return maxf(MIN_STABILITY_COST, total * level_mult * mod_mult)


func set_budget_focus(state: Node, tag: String, focus_key: String) -> void:
	if not state.countries.has(tag):
		return
	var b: Dictionary = state.countries[tag]["budget"]
	for k in b:
		b[k] = 5
	if b.has(focus_key):
		b[focus_key] = 70
	state.internal_changed.emit()


func set_budget_value(state: Node, tag: String, key: String, delta: int) -> void:
	if not state.countries.has(tag):
		return
	var b: Dictionary = state.countries[tag]["budget"]
	if not b.has(key):
		return
	b[key] = clampi(int(b[key]) + delta, 0, 100)
	var total := 0
	for k in b:
		total += int(b[k])
	if total <= 0:
		b["government"] = 100
	elif total != 100:
		# Normalizar proporcionalmente para sumar 100
		var rem := 100 - int(b[key])
		var other_sum := total - int(b[key])
		var others: Array[String] = []
		for k in b:
			if str(k) != key:
				others.append(str(k))
		var assigned := 0
		for i in others.size():
			var ok := others[i]
			var v := 0
			if i == others.size() - 1:
				v = maxi(0, rem - assigned)
			elif other_sum > 0:
				v = int(round(float(b[ok]) / float(other_sum) * float(rem)))
			else:
				v = int(floor(float(rem) / float(others.size())))
			b[ok] = maxi(0, v)
			assigned += int(b[ok])
	state.internal_changed.emit()


func add_tech_investment(state: Node, tag: String, branch: String, amount: float) -> bool:
	if not state.countries.has(tag) or not (branch in BRANCHES):
		return false
	var c: Dictionary = state.countries[tag]
	var inv: Dictionary = c["tech_invest"]
	var lvls: Dictionary = c["tech_levels"]
	inv[branch] = float(inv.get(branch, 0.0)) + amount
	if float(inv[branch]) < MIN_TECH_COST:
		return false
	var leveled := false
	var cost := get_tech_cost(state, tag, branch)
	var tables: Dictionary = GameData.internal_data.get("technologies", {})
	var max_lvl := maxi(0, (tables.get(branch, []) as Array).size() - 1)
	while float(inv[branch]) >= cost and int(lvls[branch]) < max_lvl:
		inv[branch] = float(inv[branch]) - cost
		lvls[branch] = int(lvls[branch]) + 1
		leveled = true
		recalculate_country_modifiers(state, tag)
		cost = get_tech_cost(state, tag, branch)
	if leveled:
		state.economy.recalculate_country(tag, state)
		state.internal_changed.emit()
		state.economy_updated.emit()
	return leveled


func change_stability(state: Node, tag: String, delta: int) -> int:
	if not state.countries.has(tag):
		return 0
	var c: Dictionary = state.countries[tag]
	c["stability"] = clampi(int(c.get("stability", 0)) + delta, -3, 3)
	recalculate_country_modifiers(state, tag)
	refresh_country_revolt_risk(state, tag)
	state.economy.recalculate_country(tag, state)
	state.internal_changed.emit()
	state.economy_updated.emit()
	return int(c["stability"])


# --- Politicas Internas (8 sliders clasicos con cooldown de 10 anos) ---
func can_move_policy(state: Node, tag: String, policy_id: String, dir: int) -> Dictionary:
	if not state.countries.has(tag):
		return {"ok": false, "reason": "País inválido"}
	var c: Dictionary = state.countries[tag]
	var pols: Dictionary = c.get("policies", {})
	if not pols.has(policy_id):
		return {"ok": false, "reason": "Política inválida"}
	var cur := int(pols[policy_id])
	if (dir < 0 and cur <= -5) or (dir > 0 and cur >= 5):
		return {"ok": false, "reason": "En el límite"}
	var cd_end := int(c.get("policy_cooldown_end_day", 0))
	if GameClock.total_days < cd_end:
		return {"ok": false, "reason": "Espera %d días" % (cd_end - GameClock.total_days)}
	return {"ok": true, "reason": "Disponible"}


func move_policy(state: Node, tag: String, policy_id: String, dir: int) -> Dictionary:
	var chk := can_move_policy(state, tag, policy_id, dir)
	if not bool(chk["ok"]):
		return chk
	var c: Dictionary = state.countries[tag]
	var step := -1 if dir < 0 else 1
	c["policies"][policy_id] = clampi(int(c["policies"][policy_id]) + step, -5, 5)
	var cd_years := int(_idef("policy_cooldown_years", 10))
	c["policy_cooldown_end_day"] = GameClock.total_days + cd_years * 365
	recalculate_country_modifiers(state, tag)
	refresh_country_revolt_risk(state, tag)
	state.economy.recalculate_country(tag, state)
	state.internal_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "value": int(c["policies"][policy_id])}


# --- Ideas Nacionales (espacios desbloqueados por tecnologia de Gobierno) ---
func get_max_idea_slots(state: Node, tag: String) -> int:
	var gov := get_tech_level(state, tag, "government")
	var tarr: Array = GameData.internal_data.get("technologies", {}).get("government", [])
	var slots := 0
	for lvl_d in tarr:
		if int(lvl_d.get("id", 0)) <= gov:
			var st_d: Dictionary = lvl_d.get("stats", {})
			if st_d.has("allowed_ideas"):
				slots = maxi(slots, int(st_d["allowed_ideas"]))
	return slots


func can_adopt_idea(state: Node, tag: String, idea_id: String) -> Dictionary:
	if not state.countries.has(tag):
		return {"ok": false, "reason": "País inválido"}
	var ideas_dict: Dictionary = GameData.internal_data.get("ideas", {})
	if not ideas_dict.has(idea_id):
		return {"ok": false, "reason": "Idea desconocida"}
	var c: Dictionary = state.countries[tag]
	var owned: Array = c.get("ideas", [])
	if idea_id in owned:
		return {"ok": false, "reason": "Ya adoptada"}
	var max_slots := get_max_idea_slots(state, tag)
	if owned.size() >= max_slots:
		return {"ok": false, "reason": "Sin espacios (Gob. %d)" % get_tech_level(state, tag, "government")}
	var reason: String = _idea_requirement(state, tag, ideas_dict[idea_id])
	if reason != "":
		return {"ok": false, "reason": reason}
	return {"ok": true, "reason": "Disponible"}


func _idea_requirement(state: Node, tag: String, idea: Dictionary) -> String:
	var trig: Dictionary = idea.get("trigger", {})
	for tk in trig:
		var req := int(trig[tk])
		var branch := str(tk).replace("_tech", "")
		if branch in BRANCHES and get_tech_level(state, tag, branch) < req:
			return "Requiere %s %d" % [branch, req]
	return ""


func adopt_idea(state: Node, tag: String, idea_id: String) -> Dictionary:
	var chk := can_adopt_idea(state, tag, idea_id)
	if not bool(chk["ok"]):
		return chk
	var c: Dictionary = state.countries[tag]
	(c["ideas"] as Array).append(idea_id)
	recalculate_country_modifiers(state, tag)
	refresh_country_revolt_risk(state, tag)
	state.economy.recalculate_country(tag, state)
	state.internal_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "idea_id": idea_id}


# --- Consejeros (hasta 3 activos; oro infinito jugador vs coste real IA) ---
func hire_advisor(state: Node, tag: String, pool_idx: int) -> Dictionary:
	if not state.countries.has(tag):
		return {"ok": false, "reason": "País inválido"}
	var c: Dictionary = state.countries[tag]
	var active: Array = c.get("advisors", [])
	if active.size() >= 3:
		return {"ok": false, "reason": "Máximo 3 consejeros"}
	var pool: Array = c.get("advisor_pool", [])
	if pool_idx < 0 or pool_idx >= pool.size():
		return {"ok": false, "reason": "Consejero inválido"}
	var cand: Dictionary = pool[pool_idx]
	var skill := int(cand.get("skill", 1))
	var hire_cost := float(skill) * float(_idef("advisor_hire_cost_per_skill", 10.0))
	if not state.can_afford(tag, hire_cost):
		return {"ok": false, "reason": "Sin tesoro (%.0f)" % hire_cost}
	state.spend(tag, hire_cost)
	var adv_copy: Dictionary = cand.duplicate(true)
	adv_copy["monthly_cost"] = float(skill) * float(_idef("advisor_monthly_cost_per_skill", 0.5))
	active.append(adv_copy)
	pool.remove_at(pool_idx)
	recalculate_country_modifiers(state, tag)
	refresh_country_revolt_risk(state, tag)
	state.economy.recalculate_country(tag, state)
	state.internal_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "advisor": adv_copy, "cost": hire_cost}


func fire_advisor(state: Node, tag: String, slot_idx: int) -> bool:
	if not state.countries.has(tag):
		return false
	var active: Array = state.countries[tag].get("advisors", [])
	if slot_idx < 0 or slot_idx >= active.size():
		return false
	active.remove_at(slot_idx)
	recalculate_country_modifiers(state, tag)
	refresh_country_revolt_risk(state, tag)
	state.economy.recalculate_country(tag, state)
	state.internal_changed.emit()
	state.economy_updated.emit()
	return true


# --- Edificios base por provincia (sin magistrados; oro infinito jugador vs coste real IA) ---
func can_build_building(state: Node, pid: int, building_id: String) -> Dictionary:
	var blds: Dictionary = GameData.internal_data.get("buildings", {})
	if not blds.has(building_id) or not state.provinces.has(pid):
		return {"ok": false, "reason": "Edificio inválido"}
	var pst: Dictionary = state.provinces[pid]
	var own := str(pst.get("owner", ""))
	if own == "" or str(pst.get("controller", own)) != own or bool(pst.get("is_colony", false)):
		return {"ok": false, "reason": "Provincia no disponible"}
	if state.building_queue.has(pid):
		return {"ok": false, "reason": "Construcción en curso"}
	var built: Array = pst.get("buildings", [])
	if building_id in built:
		return {"ok": false, "reason": "Ya construido"}
	var bdef: Dictionary = blds[building_id]
	if bool(bdef.get("coastal_only", false)) and not GameData.is_coastal(pid):
		return {"ok": false, "reason": "Solo en costa"}
	var prev := str(bdef.get("previous", ""))
	if prev != "" and not (prev in built):
		return {"ok": false, "reason": "Requiere %s" % str(blds.get(prev, {}).get("name", prev))}
	var tb := str(bdef.get("tech_branch", ""))
	var tl := int(bdef.get("tech_level", 0))
	if tb != "" and get_tech_level(state, own, tb) < tl:
		return {"ok": false, "reason": "Requiere %s %d" % [tb, tl]}
	var cost := float(bdef.get("cost", 50.0))
	if not state.can_afford(own, cost):
		return {"ok": false, "reason": "Sin tesoro (%.0f)" % cost}
	return {"ok": true, "cost": cost, "time_days": int(bdef.get("time_days", 365))}


func get_available_buildings_for_province(state: Node, pid: int) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	var blds: Dictionary = GameData.internal_data.get("buildings", {})
	# Priorizar los edificios clasicos del juego base
	var priority := ["temple", "constable", "workshop", "marketplace", "armory", "courthouse", "dock", "fort1", "fort2", "fort3", "training_fields", "barracks", "shipyard"]
	var seen: Dictionary = {}
	for bid in priority:
		if blds.has(bid):
			seen[bid] = true
			var chk := can_build_building(state, pid, bid)
			if bool(chk["ok"]):
				var b: Dictionary = blds[bid]
				res.append({"id": bid, "name": str(b["name"]), "cost": float(b["cost"]), "time_days": int(b["time_days"])})
	for bid_k in blds:
		var bid := str(bid_k)
		if seen.has(bid):
			continue
		var chk := can_build_building(state, pid, bid)
		if bool(chk["ok"]):
			var b: Dictionary = blds[bid]
			res.append({"id": bid, "name": str(b["name"]), "cost": float(b["cost"]), "time_days": int(b["time_days"])})
		if res.size() >= 8:
			break
	return res


func start_building(state: Node, pid: int, building_id: String) -> Dictionary:
	var chk := can_build_building(state, pid, building_id)
	if not bool(chk["ok"]):
		return chk
	var own := str(state.provinces[pid]["owner"])
	var cost := float(chk["cost"])
	state.spend(own, cost)
	state.building_queue[pid] = {
		"building_id": building_id,
		"owner": own,
		"days_elapsed": 0,
		"days_total": int(chk["time_days"]),
	}
	state.internal_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "cost": cost, "days_total": int(chk["time_days"])}


func _complete_building(state: Node, pid: int, building_id: String) -> void:
	if not state.provinces.has(pid):
		return
	var pst: Dictionary = state.provinces[pid]
	var blds: Array = pst.get("buildings", [])
	if not (building_id in blds):
		blds.append(building_id)
	pst["buildings"] = blds
	var bdef: Dictionary = GameData.internal_data.get("buildings", {}).get(building_id, {})
	var flvl := int(bdef.get("fort_level", 0))
	if flvl > int(pst.get("fort_level", 0)):
		pst["fort_level"] = flvl
	var own := str(pst.get("owner", ""))
	if own != "":
		refresh_province_revolt_risk(state, pid)
		state.economy.recalculate_country(own, state)
		state.economy_updated.emit()
	state.internal_changed.emit()


# --- Religion y Misioneros ---
func can_send_missionary(state: Node, pid: int) -> Dictionary:
	if not state.provinces.has(pid):
		return {"ok": false, "reason": "Provincia inválida"}
	var pst: Dictionary = state.provinces[pid]
	var own := str(pst.get("owner", ""))
	if own == "" or not state.countries.has(own) or str(pst.get("controller", own)) != own or bool(pst.get("is_colony", false)):
		return {"ok": false, "reason": "Provincia no disponible"}
	if state.missionaries_active.has(pid):
		return {"ok": false, "reason": "Misionero activo"}
	var crel := str(state.countries[own].get("religion", "catholic"))
	var prel := str(pst.get("religion", crel))
	if prel == crel:
		return {"ok": false, "reason": "Misma religión"}
	if float(state.countries[own].get("missionaries", 0.0)) < 1.0:
		return {"ok": false, "reason": "Sin misioneros"}
	var cost := float(_idef("missionary_cost", 25.0))
	if not state.can_afford(own, cost):
		return {"ok": false, "reason": "Sin tesoro (%.0f)" % cost}
	return {"ok": true, "cost": cost, "target_religion": crel}


func send_missionary(state: Node, pid: int) -> Dictionary:
	var chk := can_send_missionary(state, pid)
	if not bool(chk["ok"]):
		return chk
	var own := str(state.provinces[pid]["owner"])
	var c: Dictionary = state.countries[own]
	state.spend(own, float(chk["cost"]))
	c["missionaries"] = maxf(0.0, float(c["missionaries"]) - 1.0)
	var base_ch := float(_idef("missionary_base_chance", 0.08))
	var bonus := get_country_mod(state, own, "missionary_placement_chance", 0.0)
	state.missionaries_active[pid] = {
		"owner": own,
		"target_religion": str(chk["target_religion"]),
		"days_elapsed": 0,
		"days_total": int(_idef("missionary_time_days", 365)),
		"monthly_chance": clampf(base_ch + bonus, 0.05, 0.50),
	}
	refresh_province_revolt_risk(state, pid)
	state.economy.recalculate_country(own, state)
	state.internal_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "target_religion": str(chk["target_religion"])}


func convert_country_religion(state: Node, tag: String, new_rel: String) -> Dictionary:
	if not state.countries.has(tag):
		return {"ok": false, "reason": "País inválido"}
	var rels: Dictionary = GameData.internal_data.get("religions", {})
	var cur := str(state.countries[tag].get("religion", "catholic"))
	if not rels.has(new_rel) or new_rel == cur:
		return {"ok": false, "reason": "Religión no disponible"}
	var allowed: Array = rels.get(cur, {}).get("allowed_conversion", [])
	if not (new_rel in allowed):
		return {"ok": false, "reason": "Conversión no permitida"}
	state.countries[tag]["religion"] = new_rel
	change_stability(state, tag, -1)
	recalculate_country_modifiers(state, tag)
	refresh_country_revolt_risk(state, tag)
	state.internal_changed.emit()
	state.event_sys.trigger_on_action(state, "on_religion_changed", tag)
	return {"ok": true, "religion": new_rel}


# --- Riesgo de Revuelta (Revolt Risk) y Generacion de Rebeldes (REB) ---
func refresh_province_revolt_risk(state: Node, pid: int, friendly_regs_override: int = -1) -> float:
	if not state.provinces.has(pid):
		return 0.0
	var pst: Dictionary = state.provinces[pid]
	var own := str(pst.get("owner", ""))
	if own == "" or not state.countries.has(own) or bool(pst.get("is_colony", false)):
		pst["revolt_risk"] = 0.0
		return 0.0
	var c: Dictionary = state.countries[own]
	var rr := get_country_mod(state, own, "global_revolt_risk", 0.0)

	# Religion
	var crel := str(c.get("religion", "catholic"))
	var prel := str(pst.get("religion", crel))
	var rels: Dictionary = GameData.internal_data.get("religions", {})
	if prel == crel:
		rr -= 3.0
	else:
		var cg := str(rels.get(crel, {}).get("group", ""))
		var pg := str(rels.get(prel, {}).get("group", ""))
		rr += 2.5 if (cg != "" and cg == pg) else 3.75

	# Cultura no aceptada
	var ccult := str(c.get("primary_culture", ""))
	if ccult != "" and str(pst.get("culture", ccult)) != ccult:
		rr += 1.0

	# Misionero activo (+6%)
	if state.missionaries_active.has(pid):
		rr += 6.0

	# Nacionalismo y fatiga de guerra
	rr += float(pst.get("nationalism_years", 0.0)) * 0.3
	rr += float(c.get("war_exhaustion", 0.0))

	# Ocupacion enemiga
	if str(pst.get("controller", own)) != own:
		rr += 1.0

	# Edificios locales (ej. courthouse = -1)
	var blds_meta: Dictionary = GameData.internal_data.get("buildings", {})
	for bid in pst.get("buildings", []):
		var bmods: Dictionary = blds_meta.get(str(bid), {}).get("modifiers", {})
		rr += float(bmods.get("local_revolt_risk", 0.0))

	# Regimientos amigos estacionados (-1% cada uno)
	var friendly_regs := friendly_regs_override
	if friendly_regs < 0:
		friendly_regs = 0
		for aid in state.armies:
			var a: Dictionary = state.armies[aid]
			if int(a.get("province_id", -1)) == pid and str(a.get("owner", "")) == own:
				friendly_regs += (a.get("regiments", []) as Array).size()
	rr -= float(friendly_regs)

	# Bonus de prueba/manual si existe
	rr += float(pst.get("extra_revolt_risk", 0.0))

	rr = maxf(0.0, rr)
	pst["revolt_risk"] = rr
	return rr


func refresh_country_revolt_risk(state: Node, tag: String) -> void:
	if not state.countries.has(tag):
		return
	var regs_by_pid: Dictionary = {}
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if str(a.get("owner", "")) == tag:
			var apid := int(a.get("province_id", -1))
			regs_by_pid[apid] = int(regs_by_pid.get(apid, 0)) + (a.get("regiments", []) as Array).size()
	for pid_v in state.countries[tag].get("provinces", []):
		var pid := int(pid_v)
		refresh_province_revolt_risk(state, pid, int(regs_by_pid.get(pid, 0)))


func refresh_all_revolt_risk(state: Node) -> void:
	var regs_by_key: Dictionary = {}
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		var k := "%s|%d" % [str(a.get("owner", "")), int(a.get("province_id", -1))]
		regs_by_key[k] = int(regs_by_key.get(k, 0)) + (a.get("regiments", []) as Array).size()
	for tag in state.countries:
		for pid_v in state.countries[tag].get("provinces", []):
			var pid := int(pid_v)
			refresh_province_revolt_risk(state, pid, int(regs_by_key.get("%s|%d" % [tag, pid], 0)))


func spawn_rebel_army(state: Node, pid: int, reg_count: int = 2) -> int:
	if not state.provinces.has(pid):
		return -1
	var aid: int = state.army_sys.create_army(state, "REB", pid, reg_count, 0, "western")
	if aid > 0:
		state.armies[aid]["name"] = "Ejército Rebelde"
		state.armies_changed.emit()
		state.combat_sys.check_province_combat(state, pid, aid)
		state.siege_sys.check_province_siege(state, pid)
	return aid


# --- Ticks diarios y mensuales ---
func on_day_passed(state: Node) -> void:
	# 1) Progreso diario de construccion de edificios
	if not state.building_queue.is_empty():
		var bpids: Array = state.building_queue.keys()
		for pid_v in bpids:
			var pid := int(pid_v)
			if not state.building_queue.has(pid):
				continue
			var it: Dictionary = state.building_queue[pid]
			if str(state.provinces.get(pid, {}).get("controller", "")) != str(it["owner"]):
				state.building_queue.erase(pid)
				state.internal_changed.emit()
				continue
			it["days_elapsed"] = int(it["days_elapsed"]) + 1
			if int(it["days_elapsed"]) >= int(it["days_total"]):
				var bid := str(it["building_id"])
				state.building_queue.erase(pid)
				_complete_building(state, pid, bid)

	# 2) Progreso diario de misioneros
	if not state.missionaries_active.is_empty():
		var mpids: Array = state.missionaries_active.keys()
		for pid_v in mpids:
			var pid := int(pid_v)
			if not state.missionaries_active.has(pid):
				continue
			var mit: Dictionary = state.missionaries_active[pid]
			if str(state.provinces.get(pid, {}).get("owner", "")) != str(mit["owner"]):
				state.missionaries_active.erase(pid)
				state.internal_changed.emit()
				continue
			mit["days_elapsed"] = int(mit["days_elapsed"]) + 1
			if int(mit["days_elapsed"]) >= int(mit["days_total"]):
				var new_rel := str(mit["target_religion"])
				state.provinces[pid]["religion"] = new_rel
				state.missionaries_active.erase(pid)
				refresh_province_revolt_risk(state, pid)
				var own: String = str(mit["owner"])
				state.economy.recalculate_country(own, state)
				state.event_sys.trigger_on_action(state, "on_province_converted", own, pid)
				state.internal_changed.emit()
				state.economy_updated.emit()


func on_month_passed(state: Node) -> void:
	var any_revolt := false
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		# Regeneracion de misioneros
		var mxm := float(c.get("max_missionaries", 5.0))
		var yrm := float(c.get("yearly_missionaries", 0.5))
		c["missionaries"] = minf(mxm, float(c.get("missionaries", 0.0)) + yrm / 12.0)

		# Fatiga de guerra: sube en guerra, baja en paz
		var at_war: bool = not state.diplomacy_sys.get_wars_of(state, tag).is_empty()
		var we := float(c.get("war_exhaustion", 0.0))
		we = minf(20.0, we + 0.05) if at_war else maxf(0.0, we - 0.08)
		c["war_exhaustion"] = we

		# Presupuesto mensual -> inversion tecnologica, estabilidad e inflacion (IA real, jugador oro infinito)
		var inc := maxf(1.0, float(c.get("monthly_tax", 1.0)))
		var b: Dictionary = c.get("budget", {})
		var mods: Dictionary = c.get("modifiers", {})
		var infl_red := float(mods.get("inflation_reduction", 0.0))

		# Inflacion para la IA segun % enviado a tesoro
		if not state.is_player(tag):
			var mint_pct := float(b.get("treasury", 0)) / 100.0
			c["inflation"] = maxf(0.0, float(c.get("inflation", 0.0)) + (mint_pct - infl_red) / 12.0)

		# Inversion en las 5 tecnologias (+ bonificador directo de consejeros)
		for branch in BRANCHES:
			var pct := float(b.get(branch, 20)) / 100.0
			var adv_bonus := float(mods.get(branch + "_tech_investment", 0.0))
			var gain := inc * pct + adv_bonus
			if gain > 0.0:
				add_tech_investment(state, tag, branch, gain)

		# Inversion en estabilidad
		var stab := int(c.get("stability", 0))
		if stab < 3:
			var spct := float(b.get("stability", 0)) / 100.0
			var sbonus := float(mods.get("stability_investment", 0.0))
			var sgain := inc * spct + sbonus
			if sgain > 0.0:
				c["stability_invest"] = float(c.get("stability_invest", 0.0)) + sgain
				if float(c["stability_invest"]) < MIN_STABILITY_COST:
					continue
				var scost := get_stability_cost(state, tag)
				if float(c["stability_invest"]) >= scost:
					c["stability_invest"] = float(c["stability_invest"]) - scost
					change_stability(state, tag, 1)

	# Chequeo mensual de conversion de misioneros (probabilidad mensual temprana)
	var mpids: Array = state.missionaries_active.keys()
	for pid_v in mpids:
		var pid := int(pid_v)
		if not state.missionaries_active.has(pid):
			continue
		var mit: Dictionary = state.missionaries_active[pid]
		if randf() < float(mit.get("monthly_chance", 0.08)):
			var own: String = str(mit["owner"])
			if state.provinces.get(pid, {}).get("owner") != own:
				state.missionaries_active.erase(pid)
				continue
			state.provinces[pid]["religion"] = str(mit["target_religion"])
			state.missionaries_active.erase(pid)
			refresh_province_revolt_risk(state, pid)
			state.event_sys.trigger_on_action(state, "on_province_converted", own, pid)
			state.internal_changed.emit()

	# Chequeo mensual de nacionalismo y Riesgo de Revuelta -> Rebeldes (REB)
	var regs_by_key: Dictionary = {}
	var reb_pids: Dictionary = {}
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		var aown := str(a.get("owner", ""))
		var apid := int(a.get("province_id", -1))
		if aown == "REB":
			reb_pids[apid] = true
		else:
			var k := "%s|%d" % [aown, apid]
			regs_by_key[k] = int(regs_by_key.get(k, 0)) + (a.get("regiments", []) as Array).size()

	for tag in state.countries:
		for pid_v in state.countries[tag].get("provinces", []):
			var pid := int(pid_v)
			var pst: Dictionary = state.provinces.get(pid, {})
			if float(pst.get("nationalism_years", 0.0)) > 0.0:
				pst["nationalism_years"] = maxf(0.0, float(pst["nationalism_years"]) - 1.0 / 12.0)
			var rr := refresh_province_revolt_risk(state, pid, int(regs_by_key.get("%s|%d" % [tag, pid], 0)))
			if rr > 0.0 and not reb_pids.has(pid):
				var chance := minf(1.0, rr / 12.0 / 100.0)
				if rr >= 100.0 or randf() < chance:
					spawn_rebel_army(state, pid, 2)
					reb_pids[pid] = true
					any_revolt = true

	if any_revolt:
		state.armies_changed.emit()
	state.internal_changed.emit()
