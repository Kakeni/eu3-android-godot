class_name AISystem
extends RefCounted
## Controlador de Inteligencia Artificial profundo y escalonado para Android (Fase 8 + Bloque 2):
## - Economia real, construccion, comercio, misioneros y colonizacion.
## - Gestion inteligente de desgaste/invierno (divide ejercitos sobredimensionados y agrupa antes del combate).
## - Evaluacion tactica (moral, lideres, terreno/montana, retirada de desgastados y caza de rebeldes REB).
## - Desembarcos anfibios con escolta naval (transporte + buques de guerra) y coordinacion aliada.
## - Diplomacia proactiva (ofertas a IA y jugador, coaliciones defensivas ante alta infamia y paz logica).

const DAILY_BUCKETS := 15
const STRATEGY_DAYS := 28
const GARRISON_COOLDOWN := 45

const HISTORICAL_TARGETS := {
	"CAS": ["GRA"],
	"TUR": ["BYZ", "CND", "KAR", "SER", "BOS", "WAL", "TRE", "ATH", "ACH"],
	"FRA": ["ENG", "BUR", "PRO", "BRI"],
	"MOS": ["YAR", "TVE", "RYA", "NOV", "PSK"],
	"ENG": ["SCO", "TYR", "CON", "LEI", "MNS"],
	"POL": ["TEU", "MAZ"],
	"SWE": ["NOR", "DAN", "NOV"],
	"ARA": ["SIC", "NAP", "SAR"],
}

var enabled: bool = true
var _day_bucket: int = 0
var _strategy_month: int = -1
var _strategy_day: int = -1
var _strategy_tags: Array[String] = []
var _last_player_offer_day: int = -999


func init_ai(state: Node) -> void:
	_day_bucket = 0
	_strategy_month = -1
	_strategy_day = -1
	_strategy_tags.clear()
	_last_player_offer_day = -999
	state.ai_stats = {
		"buildings": 0,
		"advisors": 0,
		"recruits": 0,
		"ships": 0,
		"moves": 0,
		"naval_moves": 0,
		"merchants": 0,
		"missionaries": 0,
		"colonists": 0,
		"diplomacy": 0,
		"wars": 0,
		"peaces": 0,
		"splits": 0,
		"merges": 0,
		"retreats": 0,
		"ally_supports": 0,
		"naval_embarks": 0,
		"naval_landings": 0,
		"defensive_pacts": 0,
		"player_offers": 0,
		"ideas": 0,
		"vassal_annexes": 0,
		"explorations": 0,
		"maint_savings": 0,
	}


func save_timing() -> Dictionary:
	return {
		"bucket": _day_bucket, "month": _strategy_month, "day": _strategy_day,
		"tags": _strategy_tags.duplicate(), "last_offer": _last_player_offer_day,
	}


func restore_timing(data: Dictionary) -> void:
	_day_bucket = clampi(int(data.get("bucket", 0)), 0, DAILY_BUCKETS - 1)
	_strategy_month = int(data.get("month", -1))
	_strategy_day = int(data.get("day", -1))
	_strategy_tags.assign(data.get("tags", []))
	_last_player_offer_day = int(data.get("last_offer", -999))


func _reserve_gold(c: Dictionary) -> float:
	var maint := float(c.get("monthly_maintenance", 1.0))
	return maxf(65.0, maint * 12.0)


func _country_troops(state: Node, tag: String) -> int:
	var tot := 0
	var ids: Array = _cached_armies_by_owner.get(tag, []) if _indexed else state.armies.keys()
	for aid in ids:
		var a: Dictionary = state.armies.get(aid, {})
		if str(a.get("owner", "")) == tag:
			tot += int(a.get("troops", 0))
	return tot


func _country_ships(state: Node, tag: String) -> int:
	var tot := 0
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		if str(fl.get("owner", "")) == tag:
			tot += int(fl.get("ship_count", 0))
	return tot


func _country_transports(state: Node, tag: String) -> int:
	var tot := 0
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		if str(fl.get("owner", "")) == tag:
			tot += int(fl.get("transport_capacity", 0))
	return tot


func _has_rebels_in_country(state: Node, tag: String, provs: Array) -> bool:
	var prov_set: Dictionary = {}
	for pid_v in provs:
		var pid := int(pid_v)
		if str(state.provinces.get(pid, {}).get("controller", tag)) == "REB" or _cached_reb_pids.has(pid):
			return true
		prov_set[pid] = true
	if _indexed:
		return false
	for aid_v in state.armies:
		var a: Dictionary = state.armies[aid_v]
		if str(a.get("owner", "")) == "REB" and prov_set.has(int(a.get("province_id", -1))):
			return true
	return false


func _needs_reconquista(state: Node, tag: String) -> bool:
	if tag != "CAS":
		return false
	if not state.countries.has("GRA"):
		return false
	var gprovs: Array = state.countries["GRA"].get("provinces", [])
	if gprovs.is_empty():
		return false
	return "GRA" in _get_neighbor_countries(state, tag)


func _update_ai_maintenance(state: Node, tag: String, c: Dictionary, at_war: bool, has_rebels: bool, preparing_war: bool) -> void:
	if state.is_player(tag) or (GameClock.total_days < 40 and not at_war and not has_rebels and not preparing_war):
		return
	var peace_slider: float = clampf(GameData.get_ai_define("peace_maint_slider", 0.50), 0.50, 1.0)
	var want_land: float = 1.0 if (at_war or has_rebels or preparing_war) else peace_slider
	var want_naval: float = 1.0 if (at_war or preparing_war) else peace_slider
	var prev_land: float = float(c.get("land_maintenance_slider", 1.0))
	var prev_naval: float = float(c.get("naval_maintenance_slider", 1.0))
	if not is_equal_approx(prev_land, want_land) or not is_equal_approx(prev_naval, want_naval):
		c["land_maintenance_slider"] = want_land
		c["naval_maintenance_slider"] = want_naval
		if want_land < 0.99:
			state.ai_stats["maint_savings"] = int(state.ai_stats.get("maint_savings", 0)) + 1
		state.economy.recalculate_country(tag, state)

	# Salvaguarda economica: evitar bancarrota en paz recortando excedente insostenible
	var tr: float = float(c.get("treasury", 0.0))
	var bal: float = float(c.get("monthly_balance", 0.0))
	if not at_war and not has_rebels and tr < -25.0 and bal < 0.0:
		var advs: Array = c.get("advisors", [])
		if not advs.is_empty():
			advs.pop_back()
			state.tech_sys.recalculate_country_modifiers(state, tag)
			state.economy.recalculate_country(tag, state)
		elif _country_troops(state, tag) > 3000:
			for aid_v in state.armies.keys():
				var a: Dictionary = state.armies[aid_v]
				if str(a.get("owner", "")) == tag and (a.get("regiments", []) as Array).size() > 2:
					var regs: Array = a["regiments"]
					regs.pop_back()
					a["troops"] = 0
					for r in regs:
						a["troops"] = int(a["troops"]) + int((r as Dictionary).get("strength", 0))
					state.economy.recalculate_country(tag, state)
					break


func _set_ai_budget(state: Node, tag: String, c: Dictionary, at_war: bool, archetype: String) -> void:
	var focus := "government"
	var stab := int(c.get("stability", 0))
	if stab < 1:
		focus = "stability"
	elif at_war:
		var l_lvl: int = state.tech_sys.get_tech_level(state, tag, "land")
		var n_lvl: int = state.tech_sys.get_tech_level(state, tag, "naval")
		focus = "naval" if (archetype in ["colonial", "mercantile"] and n_lvl + 1 < l_lvl) else "land"
	elif state.tech_sys.get_tech_level(state, tag, "government") < 4:
		focus = "government"
	else:
		match archetype:
			"colonial":
				var t_l: int = state.tech_sys.get_tech_level(state, tag, "trade")
				var n_l: int = state.tech_sys.get_tech_level(state, tag, "naval")
				focus = "trade" if t_l <= n_l else "naval"
			"mercantile":
				var t_l: int = state.tech_sys.get_tech_level(state, tag, "trade")
				var p_l: int = state.tech_sys.get_tech_level(state, tag, "production")
				focus = "trade" if t_l <= p_l + 1 else "production"
			"imperial":
				var g_l: int = state.tech_sys.get_tech_level(state, tag, "government")
				var l_l: int = state.tech_sys.get_tech_level(state, tag, "land")
				focus = "government" if g_l <= l_l else "land"
			"land_expansion":
				var l_l: int = state.tech_sys.get_tech_level(state, tag, "land")
				var g_l: int = state.tech_sys.get_tech_level(state, tag, "government")
				focus = "land" if l_l <= g_l + 1 else "government"
			_:
				var lowest_b := "government"
				var lowest_v := 999
				for br in ["government", "production", "trade", "naval", "land"]:
					var lv: int = state.tech_sys.get_tech_level(state, tag, br)
					if lv < lowest_v:
						lowest_v = lv
						lowest_b = br
				focus = lowest_b

	state.tech_sys.set_budget_focus(state, tag, focus)
	# Control estricto de inflacion: no acunar tesoro salvo emergencia real con inflacion < 4%
	var b: Dictionary = c.get("budget", {})
	if not b.is_empty():
		var tr: float = float(c.get("treasury", 0.0))
		var infl: float = float(c.get("inflation", 0.0))
		if tr < 15.0 and infl < 0.04 and float(c.get("monthly_balance", 0.0)) < 0.0:
			b["treasury"] = 5
		else:
			b["treasury"] = 0


func _adopt_historical_idea(state: Node, tag: String, c: Dictionary, profile: Dictionary) -> void:
	var owned: Array = c.get("ideas", [])
	if owned.size() >= state.tech_sys.get_max_idea_slots(state, tag):
		return
	var hist_ideas: Array = profile.get("historical_ideas", [])
	for iid_v in hist_ideas:
		var iid := str(iid_v)
		if iid in owned:
			continue
		if bool(state.tech_sys.adopt_idea(state, tag, iid).get("ok", false)):
			state.ai_stats["ideas"] = int(state.ai_stats.get("ideas", 0)) + 1
			return
	var arch := str(profile.get("archetype", "balanced"))
	var fallback: Array = []
	match arch:
		"colonial":
			fallback = ["quest_for_the_new_world", "colonial_ventures", "superior_seamanship", "national_bank"]
		"mercantile":
			fallback = ["shrewd_commerce_practise", "national_trade_policy", "merchant_adventures", "national_bank"]
		"imperial":
			fallback = ["bureaucracy", "patron_of_art", "military_drill", "national_bank"]
		"land_expansion":
			fallback = ["military_drill", "national_conscripts", "grand_army", "national_bank"]
		_:
			fallback = ["bureaucracy", "national_bank", "military_drill", "shrewd_commerce_practise"]
	for iid in fallback:
		if iid in owned:
			continue
		if bool(state.tech_sys.adopt_idea(state, tag, iid).get("ok", false)):
			state.ai_stats["ideas"] = int(state.ai_stats.get("ideas", 0)) + 1
			return


func _pick_ai_building(state: Node, tag: String, pid: int, avail: Array, archetype: String) -> String:
	var is_border := false
	for nb in GameData.get_land_neighbors(pid):
		var nown := str(state.provinces.get(nb, {}).get("owner", ""))
		if nown != "" and nown != tag:
			is_border = true
			break
	var prio: Array[String] = ["workshop", "constable", "temple", "marketplace", "courthouse", "armory", "dock"]
	if archetype == "mercantile":
		prio = ["marketplace", "workshop", "constable", "dock", "temple", "courthouse"]
	elif archetype == "colonial":
		prio = ["workshop", "dock", "marketplace", "temple", "constable"]
	elif archetype == "land_expansion":
		prio = ["workshop", "armory", "constable", "temple", "barracks"]
	if is_border:
		prio.insert(1, "fort1")
		prio.insert(3, "fort2")
	var avail_ids: Dictionary = {}
	for av in avail:
		avail_ids[str((av as Dictionary).get("id", ""))] = true
	for p_bid in prio:
		if avail_ids.has(p_bid):
			return p_bid
	return str((avail[0] as Dictionary).get("id", ""))


func _building_candidates(c: Dictionary, treasury: float) -> Array[Dictionary]:
	# Filtrar una vez por país. Las reglas de la provincia se validan al construir.
	var buildings: Dictionary = GameData.internal_data.get("buildings", {})
	var levels: Dictionary = c.get("tech_levels", {})
	var candidates: Array[Dictionary] = []
	for id: String in buildings:
		var info: Dictionary = buildings[id]
		var branch: String = str(info.get("tech_branch", ""))
		if branch != "" and int(levels.get(branch, 3)) < int(info.get("tech_level", 0)):
			continue
		if float(info.get("cost", 50.0)) <= treasury:
			candidates.append({"id": id, "previous": info.get("previous", ""), "coastal": info.get("coastal_only", false)})
	return candidates


func _ai_colonial_step(state: Node, tag: String, c: Dictionary, profile: Dictionary, reserve: float, bal: float) -> void:
	if float(c.get("colonists", 0.0)) < 1.0:
		return
	var tr: float = float(c.get("treasury", 0.0))
	var col_cost: float = GameData.get_ai_define("colonist_cost", 20.0)
	if tr <= reserve + col_cost + 15.0 or bal <= 0.35:
		return
	var arch := str(profile.get("archetype", "balanced"))
	var ideas: Array = c.get("ideas", [])
	var is_colonial_power: bool = (arch == "colonial") or ("quest_for_the_new_world" in ideas) or ("colonial_ventures" in ideas)

	# Castilla prioriza completar la Reconquista sobre Granada antes de lanzarse al Atlantico
	if _needs_reconquista(state, tag):
		return

	# 1) Reforzar colonias propias en curso antes de abrir frentes nuevos
	var own_col_count: int = 0
	for cpid_v in state.colonies:
		var cpid := int(cpid_v)
		if str(state.colonies[cpid].get("owner", "")) == tag:
			own_col_count += 1
			if state.colonial_sys.send_colonist(state, tag, cpid):
				state.ai_stats["colonists"] = int(state.ai_stats.get("colonists", 0)) + 1
				return
	if own_col_count >= (3 if is_colonial_power else 1):
		return

	# 2) Colonizar frontera terrestre adyacente libre
	var provs: Array = c.get("provinces", [])
	for pid_v in provs:
		var pid := int(pid_v)
		for nb in GameData.get_land_neighbors(pid):
			if str(state.provinces.get(nb, {}).get("owner", "")) == "":
				if state.colonial_sys.send_colonist(state, tag, nb):
					state.ai_stats["colonists"] = int(state.ai_stats.get("colonists", 0)) + 1
					return

	# 3) Potencias coloniales: explorar costas atlanticas/africanas y fundar colonias costeras
	if not is_colonial_power:
		return
	var can_explore: bool = ("quest_for_the_new_world" in ideas) or (tag in ["POR", "CAS", "ENG", "HOL"] and GameClock.year >= 1408)
	if can_explore:
		var disc: Dictionary = state.colonial_sys.ensure_discovery_loaded(state, tag)
		# Revelar 1 zona maritima adyacente no descubierta si tiene flota
		if _country_ships(state, tag) >= 2:
			var explored_now := false
			for dpid_v in disc.keys():
				var dpid := int(dpid_v)
				if str(GameData.provinces.get(dpid, {}).get("type", "")) != "sea":
					continue
				for snb in GameData.get_sea_neighbors(dpid):
					if not disc.has(snb):
						if state.colonial_sys.explore_from_sea(state, tag, snb) > 0:
							state.ai_stats["explorations"] = int(state.ai_stats.get("explorations", 0)) + 1
							explored_now = true
							break
				if explored_now:
					break
		# Buscar provincia costera descubierta y libre mas cercana a la capital
		var cap := int(c.get("capital", 0))
		var cap_pos := GameData.province_centroid(cap) if cap > 0 else Vector2.ZERO
		var best_col_pid := -1
		var best_dist := 999999.0
		for dpid_v in disc:
			var dpid := int(dpid_v)
			if not GameData.is_coastal(dpid):
				continue
			if str(GameData.provinces.get(dpid, {}).get("type", "")) != "land":
				continue
			if str(state.provinces.get(dpid, {}).get("owner", "")) != "":
				continue
			var dd := cap_pos.distance_to(GameData.province_centroid(dpid))
			if dd < best_dist:
				best_dist = dd
				best_col_pid = dpid
		if best_col_pid > 0 and state.colonial_sys.send_colonist(state, tag, best_col_pid):
			state.ai_stats["colonists"] = int(state.ai_stats.get("colonists", 0)) + 1


var _cached_reb_pids: Dictionary = {}
var _cached_armies_by_owner: Dictionary = {}
var _indexed: bool = false
var _garrison_load: Dictionary = {}


func on_day_passed(state: Node) -> void:
	if not enabled or state.mode != state.Mode.PLAYING:
		return
	var tags: Array = state.countries.keys()
	if tags.is_empty():
		return
	# Pre-indexar rebeldes y ejercitos por dueno UNA vez al dia (O(N) en lugar de O(N*P*A))
	_cached_reb_pids.clear()
	_cached_armies_by_owner.clear()
	_indexed = true
	for aid_v in state.armies:
		var a: Dictionary = state.armies[aid_v]
		var aown := str(a.get("owner", ""))
		if aown == "REB":
			_cached_reb_pids[int(a.get("province_id", -1))] = true
		else:
			if not _cached_armies_by_owner.has(aown):
				_cached_armies_by_owner[aown] = []
			(_cached_armies_by_owner[aown] as Array).append(int(aid_v))
	_run_strategy_slice(state)
	var bucket := _day_bucket
	_day_bucket = (_day_bucket + 1) % DAILY_BUCKETS
	for i in range(bucket, tags.size(), DAILY_BUCKETS):
		var tag := str(tags[i])
		if state.is_player(tag) or tag == "REB":
			continue
		_daily_military_step(state, tag)
	_indexed = false
	_cached_reb_pids.clear()
	_cached_armies_by_owner.clear()
	_garrison_load.clear()


func on_month_passed(state: Node) -> void:
	# El reloj emite day_passed antes de month_passed. Admitir también llamadas directas.
	if enabled and state.mode == state.Mode.PLAYING:
		_run_strategy_slice(state)


func _run_strategy_slice(state: Node) -> void:
	var period: int = GameClock.year * 12 + GameClock.month
	var day: int = GameClock.day
	if day > STRATEGY_DAYS or (_strategy_month == period and _strategy_day == day):
		return
	if _strategy_month != period:
		_strategy_month = period
		_strategy_tags.clear()
		for tag: String in state.countries:
			if tag != "REB" and not state.is_player(tag) and not state.countries[tag].get("provinces", []).is_empty():
				_strategy_tags.append(tag)
		_strategy_tags.sort()
	_strategy_day = day
	# Congelar el orden del mes para que las anexiones no desplacen los turnos.
	for i in range(day - 1, _strategy_tags.size(), STRATEGY_DAYS):
		step_country_strategic(state, _strategy_tags[i])


func step_country_strategic(state: Node, tag: String) -> void:
	if state.is_player(tag) or tag == "REB" or not state.countries.has(tag):
		return
	var c: Dictionary = state.countries[tag]
	var provs: Array = c.get("provinces", [])
	if provs.is_empty():
		return

	var profile: Dictionary = GameData.get_country_profile(tag)
	var archetype := str(profile.get("archetype", "balanced"))
	var at_war: bool = not state.diplomacy_sys.get_wars_of(state, tag).is_empty()
	var has_rebels: bool = _has_rebels_in_country(state, tag, provs)
	var preparing_war: bool = _needs_reconquista(state, tag) and float(c.get("badboy", 0.0)) < 12.0

	# 0. Mantenimiento militar/naval dinamico (50% en paz sin rebeldes, 100% en guerra/rebeldes/preparacion)
	_update_ai_maintenance(state, tag, c, at_war, has_rebels, preparing_war)

	var reserve := _reserve_gold(c)
	var tr := float(c.get("treasury", 0.0))
	var bal := float(c.get("monthly_balance", 0.0))

	# 1. Presupuesto de tecnologia, estabilidad (<+1) y control de inflacion segun arquetipo
	_set_ai_budget(state, tag, c, at_war, archetype)

	# Adoptar Idea Nacional siguiendo historical_ideas exactas de common/countries/*.txt
	_adopt_historical_idea(state, tag, c, profile)

	# 2. Construir edificios rentables (talleres, templos, mercados, fuertes fronterizos)
	if tr > reserve + 55.0:
		var candidates: Array[Dictionary] = _building_candidates(c, tr)
		for pid_v in provs:
			var pid := int(pid_v)
			var province: Dictionary = state.provinces.get(pid, {})
			if state.building_queue.has(pid) or bool(province.get("is_colony", false)) or province.get("controller", tag) != tag:
				continue
			var built: Array = province.get("buildings", [])
			var avail: Array[Dictionary] = []
			for candidate in candidates:
				if candidate["id"] in built or (candidate["previous"] != "" and candidate["previous"] not in built):
					continue
				if not candidate["coastal"] or GameData.is_coastal(pid):
					avail.append(candidate)
			if not avail.is_empty():
				var bid := _pick_ai_building(state, tag, pid, avail, archetype)
				if bid != "" and bool(state.tech_sys.start_building(state, pid, bid).get("ok", false)):
					state.ai_stats["buildings"] = int(state.ai_stats.get("buildings", 0)) + 1
					tr = float(c.get("treasury", 0.0))
					break

	# 3. Contratar consejeros si saldo mensual y liquidez lo permiten
	var max_advs := 3 if (tr > reserve + 140.0 and bal > 3.0) else 2
	if (c.get("advisors", []) as Array).size() < max_advs and tr > reserve + 40.0 and bal > 0.6:
		var pool: Array = c.get("advisor_pool", [])
		if not pool.is_empty():
			if bool(state.tech_sys.hire_advisor(state, tag, 0).get("ok", false)):
				state.ai_stats["advisors"] = int(state.ai_stats.get("advisors", 0)) + 1
				tr = float(c.get("treasury", 0.0))

	# 4. Reclutar regimientos y barcos segun arquetipo y sostenibilidad economica
	var base_desired: float = float(c.get("total_base_tax", 5.0)) / (4.2 if archetype == "land_expansion" else 5.0)
	var desired_regs := clampi(int(round(base_desired)), 2, 18 if archetype == "land_expansion" else 13)
	if preparing_war:
		desired_regs = maxi(desired_regs, 8)
	var cur_regs := int(floor(float(_country_troops(state, tag)) / 1000.0))
	if cur_regs < desired_regs and float(c.get("manpower", 0.0)) >= 1500.0 and tr > reserve + 20.0 and (bal > 0.15 or at_war):
		var cap_pid := int(c.get("capital", int(provs[0])))
		if state.provinces.has(cap_pid) and str(state.provinces[cap_pid].get("controller", "")) == tag:
			var reg_kind := "cavalry" if (archetype == "land_expansion" and cur_regs >= 3 and (cur_regs % 4 == 0) and tr > reserve + 45.0) else "infantry"
			if state.recruit_sys.start_recruitment(state, cap_pid, reg_kind):
				state.ai_stats["recruits"] = int(state.ai_stats.get("recruits", 0)) + 1
				tr = float(c.get("treasury", 0.0))

	var desired_ships := 10 if archetype in ["colonial", "mercantile"] else 6
	if tr > reserve + 45.0 and bal > 0.45 and _country_ships(state, tag) < desired_ships:
		var want_ship := "transport"
		if _country_transports(state, tag) >= 2:
			if tag in ["VEN", "GEN", "TUR", "ARA", "BYZ", "MAM", "NAP"]:
				want_ship = "galley"
			elif archetype == "colonial" and tr > reserve + 65.0:
				want_ship = "big_ship"
			elif float(c.get("total_base_tax", 5.0)) >= 35.0 and tr > reserve + 70.0:
				want_ship = "big_ship"
			else:
				want_ship = "light_ship" if archetype == "mercantile" else "galley"
		for pid_v in provs:
			var pid := int(pid_v)
			if GameData.is_coastal(pid) and str(state.provinces[pid].get("controller", "")) == tag:
				if state.naval_sys.start_ship_build(state, pid, want_ship):
					state.ai_stats["ships"] = int(state.ai_stats.get("ships", 0)) + 1
					tr = float(c.get("treasury", 0.0))
					break

	# 5. Comercio: enviar mercader al CoT mas rentable (mercantes priorizan CoTs con mas agresividad)
	var merch_reserve := reserve + (6.0 if archetype == "mercantile" else 14.0)
	if float(c.get("merchants", 0.0)) >= 1.0 and tr > merch_reserve:
		var best_cot := _pick_best_cot_for(state, tag)
		if best_cot > 0:
			if bool(state.trade_sys.send_merchant(state, tag, best_cot).get("ok", false)):
				state.ai_stats["merchants"] = int(state.ai_stats.get("merchants", 0)) + 1
				tr = float(c.get("treasury", 0.0))

	# 6. Religion: enviar misionero a provincia propia de otra fe (coste defines.txt = 25)
	var mis_cost: float = GameData.get_ai_define("missionary_cost", 25.0)
	if float(c.get("missionaries", 0.0)) >= 1.0 and tr > reserve + mis_cost + 5.0:
		var crel := str(c.get("religion", "catholic"))
		for pid_v in provs:
			var pid := int(pid_v)
			if state.missionaries_active.has(pid):
				continue
			var pst: Dictionary = state.provinces.get(pid, {})
			if not bool(pst.get("is_colony", false)) and str(pst.get("religion", crel)) != crel:
				if bool(state.tech_sys.send_missionary(state, pid).get("ok", false)):
					state.ai_stats["missionaries"] = int(state.ai_stats.get("missionaries", 0)) + 1
					tr = float(c.get("treasury", 0.0))
					break

	# 7. Colonizacion y exploracion segun arquetipo (respetando Reconquista de Castilla)
	_ai_colonial_step(state, tag, c, profile, reserve, bal)

	# 8. Diplomacia proactiva, objetivos historicos, memoria de traiciones y paz logica
	_strategic_diplomacy(state, tag, c, profile)


func _pick_best_cot_for(state: Node, tag: String) -> int:
	var cap := int(state.countries[tag].get("capital", 0))
	var cap_pos := GameData.province_centroid(cap) if cap > 0 else Vector2.ZERO
	var best_cid := -1
	var best_score := -1.0
	for cid_v in state.cots:
		var cid := int(cid_v)
		var cot: Dictionary = state.cots[cid]
		var seats: Dictionary = cot.get("merchants", {})
		var my_seats: int = int(seats.get(tag, 0))
		if my_seats >= 5:
			continue
		var total_comp: int = 0
		for k in seats:
			total_comp += int(seats[k])
		var dist := maxf(40.0, cap_pos.distance_to(GameData.province_centroid(cid)))
		var val := float(cot.get("value", 0.0))
		var comp_factor := 1.0 / (1.0 + float(total_comp) * 0.04)
		var sc := (val * comp_factor) / dist
		if sc > best_score and bool(state.trade_sys.can_send_merchant(state, tag, cid).get("ok", false)):
			best_score = sc
			best_cid = cid
	return best_cid


# --- Diplomacia Proactiva, Coaliciones ante Infamia y Paz Logica ---

func _ai_evaluate_peace(state: Node, tag: String, c: Dictionary, w: Dictionary) -> bool:
	var dip: DiplomacySystem = state.diplomacy_sys
	var atk_l := str(w["attackers"][0])
	var def_l := str(w["defenders"][0])
	if state.is_player(atk_l) or state.is_player(def_l):
		return false
	if tag != atk_l and tag != def_l:
		return false
	if float(c.get("diplomats", 0.0)) < 1.0:
		return false

	var ws: int = dip.get_warscore_for(w, tag)
	var wid: int = int(w["id"])
	var dur: int = GameClock.total_days - int(w.get("start_day", 0))
	var we: float = float(c.get("war_exhaustion", 0.0))
	var enemy_l: String = def_l if tag == atk_l else atk_l
	var bb_cur: float = float(c.get("badboy", 0.0))
	var bb_lim: float = GameData.get_ai_define("badboy_limit", 25.0)
	var bb_per_prov: float = GameData.get_ai_define("po_demand_provinces_badboy", 4.0)

	# 1. Si vamos ganando con claridad: exigir nucleos primero, luego provincias fronterizas respetando limite de badboy
	if ws >= 18 or (dur >= 1825 and ws >= 10):
		var occ: Array[int] = dip.get_occupied_enemy_provinces(state, w, tag)
		var scored: Array[Dictionary] = []
		var my_provs: Array = c.get("provinces", [])
		for pid in occ:
			var pst: Dictionary = state.provinces.get(pid, {})
			var pcost: int = dip.province_peace_cost(state, pid)
			var is_core: bool = tag in (pst.get("cores", []) as Array)
			var borders_me: bool = false
			for nb in GameData.get_land_neighbors(pid):
				if nb in my_provs:
					borders_me = true
					break
			var prio: int = (70 if is_core else 0) + (35 if borders_me else 0) - pcost
			scored.append({"pid": pid, "cost": pcost, "prio": prio, "is_core": is_core})
		scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["prio"]) > int(b["prio"])
		)

		var picked: Array = []
		var used_cost: int = 0
		var proj_bb: float = bb_cur
		for entry in scored:
			var pc: int = int(entry["cost"])
			var add_bb: float = 0.0 if bool(entry["is_core"]) else bb_per_prov * 0.5
			if used_cost + pc <= ws and picked.size() < 3 and (proj_bb + add_bb <= bb_lim - 2.0 or bool(entry["is_core"])):
				picked.append(int(entry["pid"]))
				used_cost += pc
				proj_bb += add_bb

		var terms: Dictionary = {}
		if not picked.is_empty():
			terms["demand_provinces"] = picked
		var rem_ws: int = ws - used_cost
		var enemy_vas: Array[String] = dip.get_vassals_of(state, enemy_l)
		if rem_ws >= 18 and not enemy_vas.is_empty():
			terms["release_vassals"] = [enemy_vas[0]]
			rem_ws -= 15
		if rem_ws >= 4:
			var e_tr: float = float(state.countries.get(enemy_l, {}).get("treasury", 0.0))
			var ask_d: int = mini(int(floor(maxf(0.0, e_tr) / 25.0)) * 25, (rem_ws / 2) * 25)
			if ask_d >= 25:
				terms["demand_ducats"] = mini(ask_d, 150)

		if not terms.is_empty() and bool(dip.propose_peace(state, wid, tag, terms).get("ok", false)):
			state.ai_stats["peaces"] = int(state.ai_stats.get("peaces", 0)) + 1
			return true

	# 2. Evitar guerras estancadas o interminables (nunca superar 10 anos congeladas)
	var stale: bool = (we >= 3.5 and ws >= -14 and ws <= 16) \
			or (dur >= 540 and ws >= -15 and ws <= 15) \
			or (dur >= 2190 and ws >= -28 and ws <= 22) \
			or (dur >= 3650)
	if stale:
		if bool(dip.propose_peace(state, wid, tag, {"white_peace": true}).get("ok", false)):
			state.ai_stats["peaces"] = int(state.ai_stats.get("peaces", 0)) + 1
			return true
	return false


func _ai_react_to_badboy(state: Node, tag: String, neighbors: Array[String]) -> bool:
	var dip: DiplomacySystem = state.diplomacy_sys
	var threats: Array[String] = []
	for ntag in neighbors:
		if float(state.countries.get(ntag, {}).get("badboy", 0.0)) >= 8.0 and not dip.are_allied(state, tag, ntag):
			threats.append(ntag)
	if threats.is_empty():
		return false

	var threat: String = threats[0]
	# 1) Advertir al agresor con alta infamia
	if not state.warnings.has(dip.dir_key(tag, threat)):
		if state.is_player(threat) and GameClock.total_days - _last_player_offer_day >= 180:
			var r := dip.send_offer_to_player(state, tag, "warning")
			if bool(r.get("ok", false)):
				_last_player_offer_day = GameClock.total_days
				state.ai_stats["defensive_pacts"] = int(state.ai_stats.get("defensive_pacts", 0)) + 1
				state.ai_stats["player_offers"] = int(state.ai_stats.get("player_offers", 0)) + 1
				return true
		elif not state.is_player(threat) and dip.send_warning(state, tag, threat, true):
			state.ai_stats["defensive_pacts"] = int(state.ai_stats.get("defensive_pacts", 0)) + 1
			state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
			return true

	# 2) Formar alianzas o garantias defensivas con otros vecinos del agresor
	var threat_nbs := _get_neighbor_countries(state, threat)
	for ally_cand in threat_nbs:
		if ally_cand == tag or ally_cand == threat or state.is_player(ally_cand):
			continue
		if state.are_at_war(tag, ally_cand) or dip.are_allied(state, tag, ally_cand):
			continue
		if dip.has_betrayal(state, tag, ally_cand):
			continue
		if dip.get_allies_of(state, tag).size() < 4:
			if not _begin_offer(state, tag, ally_cand, "alliance"):
				continue
			if dip.get_relation(state, tag, ally_cand) < 15:
				dip.change_relation(state, tag, ally_cand, 25)
			if bool(dip.offer_alliance(state, tag, ally_cand, true).get("ok", false)):
				state.ai_stats["defensive_pacts"] = int(state.ai_stats.get("defensive_pacts", 0)) + 1
				state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
				return true
		elif not state.guarantees.has(dip.dir_key(tag, ally_cand)):
			if dip.guarantee_independence(state, tag, ally_cand, true):
				state.ai_stats["defensive_pacts"] = int(state.ai_stats.get("defensive_pacts", 0)) + 1
				state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
				return true
	return false


func _begin_offer(state: Node, tag: String, target: String, kind: String) -> bool:
	var dip: DiplomacySystem = state.diplomacy_sys
	if dip.is_offer_on_cooldown(state, tag, target, kind) or float(state.countries[tag].get("diplomats", 0.0)) < 1.0:
		return false
	# También se enfrían los intentos rechazados.
	dip.set_offer_cooldown(state, tag, target, kind, 180)
	return true


func _seek_access(state: Node, tag: String, neighbors: Array[String], wars: Array[Dictionary]) -> bool:
	var dip: DiplomacySystem = state.diplomacy_sys
	var goals: Array = HISTORICAL_TARGETS.get(tag, []).duplicate()
	for war in wars:
		goals.append_array(war["defenders"] if tag in war["attackers"] else war["attackers"])
	if goals.is_empty():
		return false
	for host in neighbors:
		if host in goals or dip.are_allied(state, tag, host) or dip.has_military_access(state, tag, host) \
				or dip.has_betrayal(state, tag, host) or dip.get_relation(state, tag, host) < 10:
			continue
		if dip.is_offer_on_cooldown(state, tag, host, "military_access"):
			continue
		var beyond: Array[String] = _get_neighbor_countries(state, host)
		for goal in goals:
			if goal in neighbors or not goal in beyond:
				continue
			if state.is_player(host):
				if GameClock.total_days - _last_player_offer_day < 180 or state.pending_ai_offers.size() >= 2:
					break
				if bool(dip.send_offer_to_player(state, tag, "military_access").get("ok", false)):
					_last_player_offer_day = GameClock.total_days
					state.ai_stats["player_offers"] = int(state.ai_stats.get("player_offers", 0)) + 1
					return true
			elif _begin_offer(state, tag, host, "military_access"):
				return bool(dip.request_military_access(state, tag, host).get("ok", false))
			break
	return false


func _seek_protection_pact(state: Node, tag: String, neighbors: Array[String]) -> bool:
	var dip: DiplomacySystem = state.diplomacy_sys
	if dip.get_overlord(state, tag) != "" or dip.is_lesser_in_union(state, tag):
		return false
	var size: int = state.countries[tag]["provinces"].size()
	for target in neighbors:
		if state.is_player(target) or dip.has_betrayal(state, tag, target) or dip.get_overlord(state, target) != "" \
				or dip.is_lesser_in_union(state, target) or target in HISTORICAL_TARGETS.get(tag, []):
			continue
		var smaller: int = state.countries[target]["provinces"].size()
		if smaller > 4 or size <= smaller or not dip.get_wars_of(state, target).is_empty():
			continue
		var relation: int = dip.get_relation(state, tag, target)
		if dip.are_allied(state, tag, target):
			if relation >= 190 and _begin_offer(state, tag, target, "vassalize"):
				if bool(dip.offer_vassalization(state, tag, target).get("ok", false)):
					return true
		elif relation >= 35 and size >= 2 * smaller and not state.guarantees.has(dip.dir_key(tag, target)) \
				and dip.get_guarantees_of(state, tag).size() < 2 and _begin_offer(state, tag, target, "guarantee"):
			if dip.guarantee_independence(state, tag, target):
				state.ai_stats["defensive_pacts"] = int(state.ai_stats.get("defensive_pacts", 0)) + 1
				return true
	return false


func _strategic_diplomacy(state: Node, tag: String, c: Dictionary, profile: Dictionary) -> void:
	var dip: DiplomacySystem = state.diplomacy_sys
	var wars: Array[Dictionary] = dip.get_wars_of(state, tag)

	# 1) Evaluar tratados de paz logicos en guerras IA-vs-IA
	for w in wars:
		if _ai_evaluate_peace(state, tag, c, w):
			return

	if float(c.get("diplomats", 0.0)) < 1.0:
		return

	for war in wars:
		if tag == war["attacker_leader"] or tag == war["defender_leader"]:
			if dip.call_player_ally(state, tag, war):
				_last_player_offer_day = GameClock.total_days
				return
	var neighbors: Array[String] = _get_neighbor_countries(state, tag)
	var archetype := str(profile.get("archetype", "balanced"))
	var reserve := _reserve_gold(c)
	var tr := float(c.get("treasury", 0.0))

	# 2) Reaccion defensiva ante expansion agresiva / alta infamia
	if wars.is_empty() and not neighbors.is_empty() and _ai_react_to_badboy(state, tag, neighbors):
		return

	if _seek_access(state, tag, neighbors, wars):
		state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
		return
	if not wars.is_empty() or float(c.get("diplomats", 0.0)) < 1.0:
		return
	if _seek_protection_pact(state, tag, neighbors):
		state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
		return

	# 3) Integracion diplomatica de vasallos propios (ej. Francia con sus feudos, Austria con vasallos)
	var my_vassals: Array[String] = dip.get_vassals_of(state, tag)
	for vtag in my_vassals:
		if state.is_player(vtag) or not state.countries.has(vtag):
			continue
		if (state.countries[vtag].get("provinces", []) as Array).is_empty():
			continue
		var vrel: int = dip.get_relation(state, tag, vtag)
		var vdays: int = GameClock.total_days - int(state.vassal_since.get(vtag, 0))
		if vdays >= 3650 and vrel >= 190:
			var ares: Dictionary = dip.diplomatic_annex(state, tag, vtag, true)
			if bool(ares.get("ok", false)):
				state.ai_stats["vassal_annexes"] = int(state.ai_stats.get("vassal_annexes", 0)) + 1
				state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
				return
		elif vrel < 190 and tr > reserve + 40.0 and randf() < 0.35:
			if bool(dip.send_gift(state, tag, vtag, true).get("ok", false)):
				state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
				return

	# 4) Diplomacia Imperial HRE (Austria, Bohemia, candidatos imperiales -> Electores y matrimonios)
	if archetype == "imperial" and state.authenticity_sys != null:
		var electors: Array = state.authenticity_sys.hre_electors
		for el_v in electors:
			var el := str(el_v)
			if el == tag or state.is_player(el) or not state.countries.has(el):
				continue
			if (state.countries[el].get("provinces", []) as Array).is_empty():
				continue
			if dip.has_betrayal(state, tag, el):
				continue
			var erel: int = dip.get_relation(state, tag, el)
			if not dip.has_royal_marriage(state, tag, el) and bool(dip.can_royal_marriage(state, tag, el)["ok"]) and erel >= 0 \
					and _begin_offer(state, tag, el, "royal_marriage"):
				if bool(dip.offer_royal_marriage(state, tag, el, true).get("ok", false)):
					state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
					return
			if erel < 120 and tr > reserve + 50.0 and randf() < 0.30:
				if bool(dip.send_gift(state, tag, el, true).get("ok", false)):
					state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
					return

	# 5) Ofertas proactivas al jugador humano (anti-spam estricto por par + enfriamiento global + memoria de traiciones)
	var ptag: String = state.player_tag
	if ptag != "" and (ptag in neighbors) and not state.are_at_war(tag, ptag) \
			and (GameClock.total_days - _last_player_offer_day) >= 180 and state.pending_ai_offers.size() < 2:
		var prel: int = dip.get_relation(state, tag, ptag)
		var same_rel: bool = str(c.get("religion", "")) == str(state.countries.get(ptag, {}).get("religion", ""))
		var betrayed_by_p: bool = dip.has_betrayal(state, tag, ptag)
		var sent_p: bool = false
		if not betrayed_by_p and same_rel and prel >= 20 and bool(dip.can_royal_marriage(state, tag, ptag)["ok"]) \
				and not dip.is_offer_on_cooldown(state, tag, ptag, "royal_marriage") and randf() < 0.22:
			sent_p = bool(dip.send_offer_to_player(state, tag, "royal_marriage").get("ok", false))
		elif not betrayed_by_p and same_rel and prel >= 40 and not dip.are_allied(state, tag, ptag) \
				and dip.get_allies_of(state, tag).size() < 3 \
				and not dip.is_offer_on_cooldown(state, tag, ptag, "alliance") and randf() < 0.18:
			sent_p = bool(dip.send_offer_to_player(state, tag, "alliance").get("ok", false))
		elif not betrayed_by_p and prel >= 25 and not dip.has_trade_agreement(state, tag, ptag) \
				and not dip.is_offer_on_cooldown(state, tag, ptag, "trade_agreement") and randf() < (0.20 if archetype == "mercantile" else 0.10):
			sent_p = bool(dip.send_offer_to_player(state, tag, "trade_agreement").get("ok", false))
		elif prel <= -75 and float(c.get("badboy", 0.0)) < 10.0 \
				and not dip.is_offer_on_cooldown(state, tag, ptag, "insult") and randf() < 0.08:
			sent_p = bool(dip.send_offer_to_player(state, tag, "insult").get("ok", false))
		if sent_p:
			_last_player_offer_day = GameClock.total_days
			state.ai_stats["player_offers"] = int(state.ai_stats.get("player_offers", 0)) + 1
			state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
			return

	if neighbors.is_empty():
		return

	# 6) Diplomacia activa entre naciones IA (Alianzas, Matrimonios Reales, Acuerdos Comerciales)
	var allies := dip.get_allies_of(state, tag)
	var my_rel := str(c.get("religion", ""))
	if allies.size() < (3 if archetype == "imperial" else 2):
		for ntag in neighbors:
			if state.is_player(ntag) or dip.are_allied(state, tag, ntag) or dip.has_truce(state, tag, ntag):
				continue
			if dip.has_betrayal(state, tag, ntag):
				continue
			if str(state.countries[ntag].get("religion", "")) == my_rel and dip.get_relation(state, tag, ntag) >= 10:
				if _begin_offer(state, tag, ntag, "alliance") and bool(dip.offer_alliance(state, tag, ntag).get("ok", false)):
					state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
					return

	if dip.get_royal_marriages_of(state, tag).size() < (3 if archetype == "imperial" else 2):
		for ntag in neighbors:
			if state.is_player(ntag) or dip.has_royal_marriage(state, tag, ntag):
				continue
			if dip.has_betrayal(state, tag, ntag):
				continue
			if bool(dip.can_royal_marriage(state, tag, ntag)["ok"]) and dip.get_relation(state, tag, ntag) >= 5:
				if _begin_offer(state, tag, ntag, "royal_marriage") and bool(dip.offer_royal_marriage(state, tag, ntag).get("ok", false)):
					state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
					return

	if archetype == "mercantile":
		for ntag in neighbors:
			if state.is_player(ntag) or dip.has_trade_agreement(state, tag, ntag):
				continue
			if dip.get_relation(state, tag, ntag) >= 15 and randf() < 0.25:
				if _begin_offer(state, tag, ntag, "trade_agreement") and bool(dip.propose_trade_agreement(state, tag, ntag, true).get("ok", false)):
					state.ai_stats["diplomacy"] = int(state.ai_stats.get("diplomacy", 0)) + 1
					return

	# 7) Declaracion de guerra oportuna y objetivos historicos (respetando limite badboy = 25 de defines.txt)
	var bb_limit: float = GameData.get_ai_define("badboy_limit", 25.0)
	var bb_cap: float = bb_limit * (0.60 if archetype == "land_expansion" else 0.48)
	if GameClock.year >= 1400 and int(c.get("stability", 0)) >= 0 and float(c.get("badboy", 0.0)) < bb_cap \
			and not dip.is_lesser_in_union(state, tag):
		var my_troops := _country_troops(state, tag)
		if my_troops >= 4000:
			var hist_list: Array = HISTORICAL_TARGETS.get(tag, [])
			var best_target := ""
			var best_score := -999.0
			for ntag in neighbors:
				if state.is_player(ntag) or dip.are_allied(state, tag, ntag) or dip.has_truce(state, tag, ntag) \
						or state.guarantees.has(dip.dir_key(tag, ntag)):
					continue
				if dip.get_overlord(state, ntag) == tag or dip.get_overlord(state, tag) == ntag:
					continue
				if dip.is_senior_union_with(state, tag, ntag) or dip.is_senior_union_with(state, ntag, tag):
					continue
				var cb := dip.get_casus_belli(state, tag, ntag)
				var rel := dip.get_relation(state, tag, ntag)
				var nt := _country_troops(state, ntag)
				var is_hist := ntag in hist_list
				var ratio_req := 1.25 if is_hist else 1.55
				if (is_hist or cb != "" or rel < -25) and my_troops >= maxi(3000, int(float(nt) * ratio_req)):
					var sc: float = (60.0 if is_hist else 0.0) + (35.0 if cb != "" else 0.0) + float(my_troops - nt) / 500.0
					if sc > best_score:
						best_score = sc
						best_target = ntag
			if best_target != "":
				var is_hist_t := best_target in hist_list
				var prob := 0.55 if is_hist_t else (0.20 if archetype == "land_expansion" else 0.12)
				if randf() < prob:
					if dip.declare_war(state, tag, best_target, true):
						state.ai_stats["wars"] = int(state.ai_stats.get("wars", 0)) + 1
						return


func _get_neighbor_countries(state: Node, tag: String) -> Array[String]:
	var seen: Dictionary = {}
	var res: Array[String] = []
	for pid_v in state.countries.get(tag, {}).get("provinces", []):
		for nb in GameData.get_land_neighbors(int(pid_v)):
			var nown := str(state.provinces.get(nb, {}).get("owner", ""))
			if nown != "" and nown != tag and nown != "REB" and state.countries.has(nown) and not seen.has(nown):
				seen[nown] = true
				res.append(nown)
	return res


# --- IA Militar Tactica: Desgaste/Split/Merge, Terreno, Retiradas, Rebeldes, Aliados y Desembarcos ---

func _eval_tactical_odds(state: Node, tag: String, army: Dictionary, target_pid: int) -> float:
	var my_t: float = float(army.get("troops", 0))
	var my_m_ratio: float = clampf(float(army.get("morale", 1.0)) / maxf(1.0, float(army.get("max_morale", 2.5))), 0.25, 1.2)
	var my_pow: float = my_t * my_m_ratio

	# Sumar fuerzas aliadas/propias ya presentes en la provincia destino
	for aid_v in state.armies:
		var a: Dictionary = state.armies[aid_v]
		if int(a.get("province_id", -1)) != target_pid or int(a.get("embarked_fleet_id", -1)) > 0:
			continue
		var aown := str(a.get("owner", ""))
		if aown == tag or state.diplomacy_sys.are_allied(state, tag, aown):
			my_pow += float(a.get("troops", 0)) * clampf(float(a.get("morale", 1.0)) / maxf(1.0, float(a.get("max_morale", 2.5))), 0.25, 1.2)

	var en_pow: float = 0.0
	for aid_v in state.armies:
		var a: Dictionary = state.armies[aid_v]
		if int(a.get("province_id", -1)) != target_pid or int(a.get("embarked_fleet_id", -1)) > 0:
			continue
		var aown := str(a.get("owner", ""))
		if state.are_at_war(tag, aown) or aown == "REB":
			var emr := clampf(float(a.get("morale", 1.0)) / maxf(1.0, float(a.get("max_morale", 2.5))), 0.25, 1.2)
			en_pow += float(a.get("troops", 0)) * emr

	if en_pow <= 1.0:
		return 99.0
	# Penalizacion defensiva de terreno (montanas, colinas, bosque, cruce de rio)
	var tdef: int = GameData.get_terrain_defence(target_pid)
	en_pow *= (1.0 + float(maxi(0, tdef)) * 0.14)
	return my_pow / maxf(1.0, en_pow)


func _army_strength_ratio(army: Dictionary) -> float:
	var regs: Array = army.get("regiments", [])
	if regs.is_empty():
		return 0.0
	var max_t: float = float(regs.size() * 1000)
	return float(army.get("troops", 0)) / maxf(1.0, max_t)


func _ai_manage_attrition_and_stacks(state: Node, tag: String, at_war: bool) -> void:
	var my_aids: Array = []
	if _cached_armies_by_owner.has(tag):
		my_aids = (_cached_armies_by_owner[tag] as Array).duplicate()
	elif not _indexed:
		for aid_k in state.armies.keys():
			if str((state.armies[aid_k] as Dictionary).get("owner", "")) == tag:
				my_aids.append(int(aid_k))
	if my_aids.is_empty():
		return
	# 1) Fusionar pilas pequenas en la misma provincia durante guerra (sin exceder suministro)
	if at_war and my_aids.size() >= 2:
		var seen_pids: Dictionary = {}
		for aid_v in my_aids:
			if not state.armies.has(aid_v):
				continue
			var a: Dictionary = state.armies[aid_v]
			if str(a.get("owner", "")) != tag or int(a.get("embarked_fleet_id", -1)) > 0:
				continue
			var pid: int = int(a["province_id"])
			if seen_pids.has(pid):
				continue
			seen_pids[pid] = true
			var idle_in_p: Array = state.army_sys.armies_in_province(state, pid, tag)
			if idle_in_p.size() >= 2:
				var total_regs: int = 0
				for ia in idle_in_p:
					total_regs += (ia.get("regiments", []) as Array).size()
				var slim: float = state.siege_sys.get_supply_limit(state, pid, tag)
				if float(total_regs) <= slim * 1.15:
					if state.army_sys.merge_armies_in_province(state, pid, tag) > 0:
						state.ai_stats["merges"] = int(state.ai_stats.get("merges", 0)) + 1

	# 2) Dividir ejercitos grandes que sufren desgaste innecesario por suministro/invierno
	for aid_v in my_aids:
		if not state.armies.has(aid_v):
			continue
		var a: Dictionary = state.armies[aid_v]
		if str(a.get("owner", "")) != tag:
			continue
		if int(a.get("in_battle_province", -1)) > 0 or bool(a.get("retreating", false)) \
				or int(a.get("embarked_fleet_id", -1)) > 0 or int(a.get("target_province", -1)) > 0:
			continue
		var regs: Array = a.get("regiments", [])
		if regs.size() < 4:
			continue
		var cur_pid: int = int(a["province_id"])
		# No dividir si ya asedia una fortaleza que requiere tropas
		if state.sieges.has(cur_pid) and str(state.sieges[cur_pid].get("besieger_tag", "")) == tag:
			var fort_lvl: int = int(state.sieges[cur_pid].get("fort_level", 1))
			if regs.size() <= fort_lvl * 2 + 1:
				continue
		var attr: float = state.siege_sys.calc_attrition_pct(state, cur_pid, a)
		if attr >= 2.0:
			# Buscar provincia vecina segura con mejor limite de suministro
			var best_nb: int = -1
			var best_sup: float = -1.0
			for nb in GameData.get_land_neighbors(cur_pid):
				if not state.army_sys.can_enter_province(state, tag, nb):
					continue
				if _hostile_troops_in(state, tag, nb) > 0:
					continue
				var nb_own := str(state.provinces.get(nb, {}).get("owner", ""))
				if not at_war and nb_own != tag:
					continue
				var sup: float = state.siege_sys.get_supply_limit(state, nb, tag)
				if sup > best_sup:
					best_sup = sup
					best_nb = nb
			if best_nb > 0:
				var new_aid: int = state.army_sys.split_army(state, int(aid_v))
				if new_aid > 0:
					state.ai_stats["splits"] = int(state.ai_stats.get("splits", 0)) + 1
					if state.army_sys.order_move(state, new_aid, best_nb):
						state.ai_stats["moves"] = int(state.ai_stats.get("moves", 0)) + 1


func _find_allied_support_step(state: Node, tag: String, army: Dictionary, cur_pid: int) -> int:
	# Buscar batalla o asedio aliado cercano (hasta 2 saltos terrestres) donde nuestro refuerzo incline la balanza
	var nbs1 := GameData.get_land_neighbors(cur_pid)
	var cand_pids: Array[int] = []
	for bpid_v in state.battles:
		var bpid: int = int(bpid_v)
		var b: Dictionary = state.battles[bpid]
		var at := str(b.get("attacker_tag", ""))
		var dt := str(b.get("defender_tag", ""))
		if state.diplomacy_sys.are_allied(state, tag, at) or state.diplomacy_sys.are_allied(state, tag, dt) \
				or state.diplomacy_sys.is_senior_union_with(state, tag, at) or state.diplomacy_sys.is_senior_union_with(state, at, tag) \
				or state.diplomacy_sys.is_senior_union_with(state, tag, dt) or state.diplomacy_sys.is_senior_union_with(state, dt, tag):
			if state.are_at_war(tag, at) or state.are_at_war(tag, dt):
				cand_pids.append(bpid)
	for cpid in cand_pids:
		if cpid == cur_pid:
			continue
		if cpid in nbs1:
			if state.army_sys.can_enter_province(state, tag, cpid) and _eval_tactical_odds(state, tag, army, cpid) >= 0.85:
				return cpid
		else:
			for nb1 in nbs1:
				if cpid in GameData.get_land_neighbors(nb1) and state.army_sys.can_enter_province(state, tag, nb1):
					if _eval_tactical_odds(state, tag, army, cpid) >= 0.90:
						return nb1
	return -1


func _await_escort(state: Node, tag: String, carrier: Dictionary) -> bool:
	if int(carrier["ship_count"]) > int(carrier["transport_capacity"]):
		carrier.erase("escort_id")
		return false
	var port: int = int(carrier.get("docked_province", -1))
	var seas: Array[int] = []
	if port > 0:
		seas = GameData.get_sea_neighbors(port)
	else:
		seas.append(int(carrier["province_id"]))
	var assigned: int = int(carrier.get("escort_id", -1))
	for fid in state.fleets:
		var escort: Dictionary = state.fleets[fid]
		if escort.get("owner", "") != tag or int(escort["ship_count"]) <= int(escort["transport_capacity"]) \
				or not escort.get("carried_armies", []).is_empty() or int(escort.get("in_battle_province", -1)) > 0 \
				or bool(escort.get("retreating", false)):
			continue
		if int(escort.get("target_province", -1)) > 0:
			if assigned == int(fid):
				return true
			continue
		var dock: int = int(escort.get("docked_province", -1))
		var origin: int = dock if dock > 0 else int(escort["province_id"])
		var next: int = port if origin in seas else _next_sea_step(state, tag, origin, seas)
		if next > 0 and state.naval_sys.order_move_fleet(state, int(fid), next):
			carrier["escort_id"] = int(fid)
			state.ai_stats["naval_moves"] = int(state.ai_stats.get("naval_moves", 0)) + 1
			return true
	carrier.erase("escort_id")
	return false


func _ai_naval_landing_step(state: Node, tag: String) -> void:
	# Planificador de desembarcos anfibios con escolta cuando el enemigo tiene costas ultramarinas
	var enemy_coastal: Array[int] = []
	for w in state.diplomacy_sys.get_wars_of(state, tag):
		var enemies: Array = w["defenders"] if tag in (w["attackers"] as Array) else w["attackers"]
		for et_v in enemies:
			var et := str(et_v)
			for pid_v in state.countries.get(et, {}).get("provinces", []):
				var pid: int = int(pid_v)
				if GameData.is_coastal(pid) and str(state.provinces.get(pid, {}).get("controller", et)) != tag:
					enemy_coastal.append(pid)
	if enemy_coastal.is_empty():
		return

	# Integrar buques disponibles en el puerto o en la misma zona marítima.
	var merged_locations: Dictionary = {}
	for fid_v in state.fleets.keys():
		if not state.fleets.has(fid_v):
			continue
		var fl: Dictionary = state.fleets[fid_v]
		if str(fl.get("owner", "")) != tag or int(fl.get("transport_capacity", 0)) <= 0:
			continue
		var dp: int = int(fl.get("docked_province", -1))
		var location: int = dp if dp > 0 else int(fl["province_id"])
		if not merged_locations.has(location):
			merged_locations[location] = true
			state.naval_sys.merge_fleets_at_location(state, tag, location, dp > 0)

	for fid_v in state.fleets.keys():
		if not state.fleets.has(fid_v):
			continue
		var fl: Dictionary = state.fleets[fid_v]
		if str(fl.get("owner", "")) != tag:
			continue
		if int(fl.get("in_battle_province", -1)) > 0 or bool(fl.get("retreating", false)) \
				or int(fl.get("target_province", -1)) > 0 or int(fl.get("target_dock", -1)) > 0:
			continue
		var tr_cap: int = int(fl.get("transport_capacity", 0))
		if tr_cap <= 0:
			continue
		var carried: Array = fl.get("carried_armies", [])
		var docked: int = int(fl.get("docked_province", -1))
		var cur_sea: int = int(fl.get("province_id", -1))

		# Caso A: La flota YA lleva tropas embarcadas -> desembarcar en costa enemiga o navegar hacia ella
		if not carried.is_empty():
			if docked <= 0:
				var best_beach: int = -1
				var best_enemy_t: int = 999999
				for lnb in GameData.get_land_neighbors(cur_sea):
					if lnb in enemy_coastal:
						var et: int = _hostile_troops_in(state, tag, lnb)
						if et < best_enemy_t:
							best_enemy_t = et
							best_beach = lnb
				if best_beach > 0:
					var aboard_t: int = 0
					for caid in carried:
						aboard_t += int(state.armies.get(int(caid), {}).get("troops", 0))
					if best_enemy_t == 0 or aboard_t >= int(float(best_enemy_t) * 1.10):
						if state.naval_sys.disembark_armies(state, int(fid_v), best_beach):
							state.ai_stats["naval_landings"] = int(state.ai_stats.get("naval_landings", 0)) + 1
							return
			# Navegar 1 zona maritima hacia la costa enemiga mas cercana
			if _await_escort(state, tag, fl):
				continue
			var start_sea: int = cur_sea
			if docked > 0:
				var snbs := GameData.get_sea_neighbors(docked)
				if not snbs.is_empty():
					if state.naval_sys.order_move_fleet(state, int(fid_v), snbs[0]):
						state.ai_stats["naval_moves"] = int(state.ai_stats.get("naval_moves", 0)) + 1
				continue
			var next_sea: int = _next_sea_step_toward_coasts(state, tag, start_sea, enemy_coastal)
			if next_sea > 0 and state.naval_sys.order_move_fleet(state, int(fid_v), next_sea):
				state.ai_stats["naval_moves"] = int(state.ai_stats.get("naval_moves", 0)) + 1
			continue

		# Caso B: Flota con transportes vacia -> embarcar un ejercito costero ocioso sin ruta terrestre directa
		var pick_port: int = docked
		if pick_port <= 0:
			for lnb in GameData.get_land_neighbors(cur_sea):
				if str(state.provinces.get(lnb, {}).get("owner", "")) == tag and not state.army_sys.armies_in_province(state, lnb, tag).is_empty():
					pick_port = lnb
					break
		if pick_port > 0:
			var coastal_armies: Array = state.army_sys.armies_in_province(state, pick_port, tag)
			for ca in coastal_armies:
				var caid: int = int(ca["id"])
				if int(ca.get("in_battle_province", -1)) > 0 or bool(ca.get("retreating", false)) or int(ca.get("target_province", -1)) > 0:
					continue
				# Solo embarcar si NO hay enemigo terrestre directo cerca (objetivo ultramarino)
				if _find_nearest_enemy_province(state, tag, pick_port, 8) > 0:
					continue
				if _await_escort(state, tag, fl):
					break
				var reg_cnt: int = (ca.get("regiments", []) as Array).size()
				var embark_aid: int = caid
				if reg_cnt > tr_cap and tr_cap >= 1:
					var sp_id: int = state.army_sys.split_army(state, caid, tr_cap)
					if sp_id > 0:
						embark_aid = sp_id
						state.ai_stats["splits"] = int(state.ai_stats.get("splits", 0)) + 1
				if state.naval_sys.embark_army(state, embark_aid, int(fid_v)):
					state.ai_stats["naval_embarks"] = int(state.ai_stats.get("naval_embarks", 0)) + 1
					var snbs: Array = GameData.get_sea_neighbors(pick_port) if docked > 0 else []
					var target_sea: int = int(snbs[0]) if not snbs.is_empty() else _next_sea_step_toward_coasts(state, tag, cur_sea, enemy_coastal)
					if target_sea > 0 and state.naval_sys.order_move_fleet(state, int(fid_v), target_sea):
						state.ai_stats["naval_moves"] = int(state.ai_stats.get("naval_moves", 0)) + 1
					return


func _next_sea_step_toward_coasts(state: Node, tag: String, from_sea: int, target_coasts: Array[int]) -> int:
	var goal_seas: Array[int] = []
	for cpid in target_coasts:
		for s in GameData.get_sea_neighbors(cpid):
			if not goal_seas.has(s):
				goal_seas.append(s)
	return _next_sea_step(state, tag, from_sea, goal_seas)


func _next_sea_step(state: Node, tag: String, from_sea: int, goal_seas: Array[int]) -> int:
	if goal_seas.has(from_sea):
		return -1
	var q: Array[int] = [from_sea]
	var prev: Dictionary = {from_sea: -1}
	var head: int = 0
	var limit: int = 80
	var found: int = -1
	while head < q.size() and prev.size() < limit:
		var cur: int = q[head]
		head += 1
		for nb in GameData.get_sea_neighbors(cur):
			if prev.has(nb):
				continue
			if not state.colonial_sys.is_discovered(state, tag, nb):
				continue
			prev[nb] = cur
			if goal_seas.has(nb):
				found = nb
				break
			q.append(nb)
		if found > 0:
			break
	if found <= 0:
		return -1
	var step: int = found
	while int(prev[step]) != from_sea and int(prev[step]) != -1:
		step = int(prev[step])
	return step


func _ai_border_garrison_step(state: Node, tag: String) -> void:
	var provs: Array = state.countries[tag].get("provinces", [])
	if provs.size() < 2 or state.is_player(tag):
		return
	var idle: Array[Dictionary] = []
	var ids: Array = _cached_armies_by_owner.get(tag, []) if _indexed else state.armies.keys()
	for aid in ids:
		var army: Dictionary = state.armies.get(aid, {})
		if army.get("owner", "") != tag or int(army.get("troops", 0)) <= 0:
			continue
		if int(army.get("target_province", -1)) > 0 or int(army.get("embarked_fleet_id", -1)) > 0 \
				or int(army.get("in_battle_province", -1)) > 0 or bool(army.get("retreating", false)):
			continue
		if GameClock.total_days >= int(army.get("garrison_after", 0)):
			idle.append(army)
	if idle.is_empty():
		return

	var historical: Array = HISTORICAL_TARGETS.get(tag, [])
	var scores: Dictionary = {}
	var friendly: Dictionary = {}
	var dip: DiplomacySystem = state.diplomacy_sys
	for pid: int in provs:
		var province: Dictionary = state.provinces.get(pid, {})
		if province.get("controller", tag) != tag or state.battles.has(pid) or state.sieges.has(pid):
			continue
		friendly[pid] = true
		for nb in GameData.get_land_neighbors(pid):
			var rival: String = str(state.provinces.get(nb, {}).get("owner", ""))
			if rival == tag or rival == "REB" or not state.countries.has(rival) or dip.are_allied(state, tag, rival):
				continue
			if dip.get_overlord(state, rival) == tag or dip.get_overlord(state, tag) == rival \
					or dip.is_senior_union_with(state, tag, rival) or dip.is_senior_union_with(state, rival, tag):
				continue
			var priority: int = 5 * int(province.get("fort_level", 0))
			if rival in historical or tag in HISTORICAL_TARGETS.get(rival, []):
				priority += 20
			if dip.get_relation(state, tag, rival) < 0:
				priority += 5
			scores[pid] = maxi(priority, int(scores.get(pid, 0)))
	if scores.is_empty():
		return

	# Contar tanto las guarniciones presentes como las órdenes de marcha pendientes.
	var load_by_pid: Dictionary = _garrison_load if _indexed else {}
	if load_by_pid.is_empty():
		for other: Dictionary in state.armies.values():
			if int(other.get("embarked_fleet_id", -1)) > 0 or int(other.get("troops", 0)) <= 0:
				continue
			var weight: float = maxf(1.0, float(other["troops"]) / 1000.0)
			for key in ["province_id", "target_province"]:
				var location: int = int(other.get(key, -1))
				if location > 0:
					load_by_pid[location] = float(load_by_pid.get(location, 0.0)) + weight
	for army in idle:
		var origin: int = int(army["province_id"])
		if not friendly.has(origin) or scores.has(origin):
			continue
		var weight: float = maxf(1.0, float(army["troops"]) / 1000.0)
		var step: int = _garrison_route(state, tag, origin, weight, friendly, scores, load_by_pid)
		if step > 0 and state.army_sys.order_move(state, int(army["id"]), step):
			load_by_pid[step] = float(load_by_pid.get(step, 0.0)) + weight
			army["garrison_after"] = GameClock.total_days + GARRISON_COOLDOWN
			state.ai_stats["moves"] = int(state.ai_stats.get("moves", 0)) + 1


func _garrison_route(state: Node, tag: String, origin: int, weight: float, friendly: Dictionary, scores: Dictionary, loads: Dictionary) -> int:
	var queue: Array[int] = [origin]
	var first: Dictionary = {origin: -1}
	var distance: Dictionary = {origin: 0}
	var head: int = 0
	var best: float = -INF
	var step: int = -1
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		for nb in GameData.get_land_neighbors(cur):
			if not friendly.has(nb) or first.has(nb):
				continue
			var occupied: float = float(loads.get(nb, 0.0))
			if occupied + weight > state.siege_sys.get_supply_limit(state, nb, tag):
				continue
			first[nb] = nb if cur == origin else int(first[cur])
			distance[nb] = int(distance[cur]) + 1
			if scores.has(nb):
				var score: float = float(scores[nb]) - float(distance[nb]) - occupied * 2.0
				if score > best:
					best = score
					step = int(first[nb])
			else:
				queue.append(nb)
	return step


func _daily_military_step(state: Node, tag: String) -> void:
	var c: Dictionary = state.countries[tag]
	var provs: Array = c.get("provinces", [])
	if provs.is_empty():
		return
	var cap_pid := int(c.get("capital", int(provs[0])))
	var at_war: bool = not state.diplomacy_sys.get_wars_of(state, tag).is_empty()

	# 1. Gestion inteligente de desgaste/invierno (splits y merges)
	_ai_manage_attrition_and_stacks(state, tag, at_war)

	# 2. Prioridad absoluta: detectar rebeldes REB dentro de las fronteras propias (O(1) con indice diario)
	var rebel_pid := -1
	var reb_map: Dictionary = _cached_reb_pids
	if not _indexed:
		reb_map = {}
		# Fallback si se llamo directamente desde pruebas unitarias sin pasar por on_day_passed
		for aid_r in state.armies:
			var ar: Dictionary = state.armies[aid_r]
			if str(ar.get("owner", "")) == "REB":
				reb_map[int(ar.get("province_id", -1))] = true
	for pid_v in provs:
		var pid := int(pid_v)
		if str(state.provinces[pid].get("controller", tag)) == "REB" or reb_map.has(pid):
			rebel_pid = pid
			break

	if not at_war and rebel_pid <= 0:
		_ai_border_garrison_step(state, tag)
		return

	# 3. Mover ejercitos ociosos con criterio tactico, apoyo aliado y retirada de desgastados
	var move_aids: Array = (_cached_armies_by_owner.get(tag, []) as Array).duplicate()
	if not _indexed:
		for aid_k in state.armies.keys():
			if str((state.armies[aid_k] as Dictionary).get("owner", "")) == tag:
				move_aids.append(int(aid_k))
	for aid in move_aids:
		if not state.armies.has(aid):
			continue
		var army: Dictionary = state.armies[aid]
		if str(army.get("owner", "")) != tag:
			continue
		if int(army.get("in_battle_province", -1)) > 0 or bool(army.get("retreating", false)) \
				or int(army.get("embarked_fleet_id", -1)) > 0 or int(army.get("target_province", -1)) > 0:
			continue
		var cur_pid := int(army["province_id"])

		# Retirar ejercitos muy desgastados (<48% efectivos o <45% moral) a territorio propio seguro para reforzar
		var str_ratio: float = _army_strength_ratio(army)
		var mor_ratio: float = float(army.get("morale", 1.0)) / maxf(1.0, float(army.get("max_morale", 2.5)))
		if (str_ratio < 0.48 or mor_ratio < 0.45) and str(state.provinces.get(cur_pid, {}).get("owner", "")) != tag:
			var safe_step: int = _next_step_toward(state, tag, cur_pid, cap_pid)
			if safe_step > 0 and _hostile_troops_in(state, tag, safe_step) == 0:
				if state.army_sys.order_move(state, int(aid), safe_step):
					state.ai_stats["retreats"] = int(state.ai_stats.get("retreats", 0)) + 1
					state.ai_stats["moves"] = int(state.ai_stats.get("moves", 0)) + 1
					continue

		# Si ya esta asediando una fortaleza enemiga, mantenerse hasta rendirla (salvo rebeldes urgentes o fuerza superior)
		if state.sieges.has(cur_pid) and str(state.sieges[cur_pid].get("besieger_tag", "")) == tag:
			continue

		var target_step := -1
		# Prioridad A: Limpiar rebeldes REB en territorio propio si tenemos ventaja tactica
		if rebel_pid > 0 and cur_pid != rebel_pid:
			var r_step := _next_step_toward(state, tag, cur_pid, rebel_pid)
			if r_step > 0 and (r_step != rebel_pid or _eval_tactical_odds(state, tag, army, rebel_pid) >= 0.85):
				target_step = r_step
		elif at_war:
			# Prioridad B: Apoyar batalla aliada cercana si inclinamos la victoria
			var ally_step: int = _find_allied_support_step(state, tag, army, cur_pid)
			if ally_step > 0:
				target_step = ally_step
				state.ai_stats["ally_supports"] = int(state.ai_stats.get("ally_supports", 0)) + 1
			else:
				# Defender capital si un vecino enemigo inmediato nos supera
				if cur_pid == cap_pid and _has_stronger_adjacent_enemy(state, tag, cur_pid, int(army["troops"])):
					continue
				# Evaluar vecinos enemigos evitando ataques suicidas (terreno/moral/fuerza)
				var best_nb: int = -1
				var best_nb_score: float = -999.0
				for nb in GameData.get_land_neighbors(cur_pid):
					if not state.army_sys.can_enter_province(state, tag, nb):
						continue
					var pst: Dictionary = state.provinces.get(nb, {})
					var pown := str(pst.get("owner", ""))
					var pctl := str(pst.get("controller", pown))
					if state.are_at_war(tag, pctl) or (pown == tag and pctl != tag):
						var odds: float = _eval_tactical_odds(state, tag, army, nb)
						if odds < 0.85:
							continue # Evitar ataque suicida en montana o contra ejercito superior
						var sc: float = odds + (20.0 if (pown == tag and pctl != tag) else 0.0) - float(GameData.get_terrain_defence(nb)) * 0.5
						if sc > best_nb_score:
							best_nb_score = sc
							best_nb = nb
				target_step = best_nb
				if target_step <= 0:
					var goal := _find_nearest_enemy_province(state, tag, cur_pid, 40)
					if goal > 0:
						var next_p := _next_step_toward(state, tag, cur_pid, goal)
						if next_p > 0 and (_hostile_troops_in(state, tag, next_p) == 0 or _eval_tactical_odds(state, tag, army, next_p) >= 0.85):
							target_step = next_p

		if target_step > 0 and state.army_sys.order_move(state, int(aid), target_step):
			state.ai_stats["moves"] = int(state.ai_stats.get("moves", 0)) + 1

	# 4. Desembarcos navales anfibios + patrulla/bloqueo naval de costas enemigas
	if at_war:
		_ai_naval_landing_step(state, tag)
		for fid in state.fleets:
			var fl: Dictionary = state.fleets[fid]
			if str(fl.get("owner", "")) != tag or int(fl.get("in_battle_province", -1)) > 0 \
					or int(fl.get("target_province", -1)) > 0 or int(fl.get("target_dock", -1)) > 0:
				continue
			if int(fl.get("transport_capacity", 0)) > 0 or not (fl.get("carried_armies", []) as Array).is_empty():
				continue
			var base_pid := int(fl["docked_province"]) if int(fl["docked_province"]) > 0 else int(fl["province_id"])
			for spid in GameData.get_sea_neighbors(base_pid):
				for lnb in GameData.get_land_neighbors(spid):
					var lown := str(state.provinces.get(lnb, {}).get("owner", ""))
					if state.are_at_war(tag, lown):
						if state.naval_sys.order_move_fleet(state, int(fid), spid):
							state.ai_stats["naval_moves"] = int(state.ai_stats.get("naval_moves", 0)) + 1
						break
				if int(fl.get("target_province", -1)) > 0:
					break


func _hostile_troops_in(state: Node, tag: String, pid: int) -> int:
	var tot := 0
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		if int(a.get("province_id", -1)) == pid and int(a.get("embarked_fleet_id", -1)) <= 0 \
				and (state.are_at_war(tag, str(a.get("owner", ""))) or str(a.get("owner", "")) == "REB"):
			tot += int(a.get("troops", 0))
	return tot


func _has_stronger_adjacent_enemy(state: Node, tag: String, pid: int, my_troops: int) -> bool:
	for nb in GameData.get_land_neighbors(pid):
		if _hostile_troops_in(state, tag, nb) > my_troops:
			return true
	return false


func _find_nearest_enemy_province(state: Node, tag: String, from_pid: int, limit: int = 40) -> int:
	var q: Array[int] = [from_pid]
	var visited: Dictionary = {from_pid: true}
	var head := 0
	while head < q.size() and visited.size() < limit:
		var cur: int = q[head]
		head += 1
		for nb in GameData.get_land_neighbors(cur):
			if visited.has(nb) or not state.army_sys.can_enter_province(state, tag, nb):
				continue
			visited[nb] = true
			var ctl := str(state.provinces.get(nb, {}).get("controller", state.provinces.get(nb, {}).get("owner", "")))
			if state.are_at_war(tag, ctl):
				return nb
			q.append(nb)
	return -1


func _next_step_toward(state: Node, tag: String, from_pid: int, to_pid: int) -> int:
	if from_pid == to_pid:
		return -1
	var q: Array[int] = [from_pid]
	var prev: Dictionary = {from_pid: -1}
	var head := 0
	var limit := 50
	while head < q.size() and prev.size() < limit:
		var cur: int = q[head]
		head += 1
		if cur == to_pid:
			break
		for nb in GameData.get_land_neighbors(cur):
			if prev.has(nb) or not state.army_sys.can_enter_province(state, tag, nb):
				continue
			prev[nb] = cur
			q.append(nb)
	if not prev.has(to_pid):
		return -1
	var step := to_pid
	while int(prev[step]) != from_pid and int(prev[step]) != -1:
		step = int(prev[step])
	return step
