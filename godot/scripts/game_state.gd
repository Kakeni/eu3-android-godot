extends Node
## Autoload: estado mutable global de la partida (paises, provincias, ejercitos, flotas, diplomacia, guerras, colonias).

signal disasters_changed()
signal game_options_changed()
signal game_started(player_tag: String)
signal economy_updated()
signal armies_changed()
signal army_moved(army_id: int, from_pid: int, to_pid: int)
signal fleets_changed()
signal wars_changed()
signal diplomacy_changed()
signal battles_changed()
signal battle_ended(result: Dictionary)
signal naval_battles_changed()
signal naval_battle_ended(result: Dictionary)
signal sieges_changed()
signal siege_ended(result: Dictionary)
signal province_controller_changed(pid: int, new_controller: String)
signal recruitment_changed()
signal discovery_changed(tag: String, pid: int)
signal colonies_changed()
signal colony_completed(pid: int, tag: String)
signal internal_changed()
signal trade_changed()
signal player_event_triggered(payload: Dictionary)
signal player_event_resolved(result: Dictionary)
signal event_log_changed()
signal iconic_notice_triggered(payload: Dictionary)
signal hre_changed()
signal papacy_changed()
signal diplomatic_offers_changed()
signal state_loaded()
signal returned_to_select()
signal scenario_date_changed(year: int, month: int, day: int)
signal full_map_toggled(enabled: bool)

enum Mode { COUNTRY_SELECT, PLAYING }

var mode: int = Mode.COUNTRY_SELECT
var scenario_year: int = 1399
var scenario_month: int = 10
var scenario_day: int = 14
var player_tag: String = ""
var countries: Dictionary = {}        # tag -> Dictionary
var provinces: Dictionary = {}        # int -> Dictionary (copia mutable de state)
var armies: Dictionary = {}           # int -> Dictionary
var fleets: Dictionary = {}           # int -> Dictionary
var wars: Array = []                  # Array[Dictionary]
var relations: Dictionary = {}        # "A|B" -> int (-200..200)
var alliances: Dictionary = {}        # "A|B" -> true
var royal_marriages: Dictionary = {}  # "A|B" -> true
var military_access: Dictionary = {}  # "A>B" -> true
var vassals: Dictionary = {}          # vassal_tag -> overlord_tag
var guarantees: Dictionary = {}       # "A>B" -> true
var warnings: Dictionary = {}         # "A>B" -> true
var truces: Dictionary = {}           # "A|B" -> end_total_days
var insults: Dictionary = {}          # "A>B" -> end_total_days
var personal_unions: Dictionary = {}  # junior_tag -> senior_tag
var vassal_since: Dictionary = {}     # vassal_tag -> start_total_days
var royal_marriage_origins: Dictionary = {} # "A|B" -> {"proposer": tag, "monarch": name}
var trade_agreements: Dictionary = {} # "A|B" -> true
var trade_embargoes: Dictionary = {}  # "A>B" -> true
var custom_cbs: Dictionary = {}       # "A>B" -> {"reason": str, "expire_day": int}
var pending_ai_offers: Array = []     # Array[Dictionary] ofertas diplomaticas activas al jugador
var ai_betrayals: Dictionary = {}     # "victim>betrayer" -> expire_day (memoria de traiciones)
var ai_offer_cooldowns: Dictionary = {} # "from|to|kind" -> next_allowed_day (anti-spam)
var battles: Dictionary = {}          # province_id -> Dictionary
var naval_battles: Dictionary = {}    # sea_province_id -> Dictionary
var sieges: Dictionary = {}           # province_id -> Dictionary
var recruit_queue: Dictionary = {}    # province_id -> Array[Dictionary]
var ship_queue: Dictionary = {}       # province_id -> Array[Dictionary]
var building_queue: Dictionary = {}   # province_id -> Dictionary
var missionaries_active: Dictionary = {} # province_id -> Dictionary
var discovered: Dictionary = {}       # tag -> Dictionary(pid -> true)
var colonies: Dictionary = {}         # province_id -> Dictionary
var colonist_transit: Array = []      # Array[Dictionary]
var cots: Dictionary = {}             # cot_pid -> Dictionary
var merchant_transit: Array = []      # Array[Dictionary]
var pending_player_event: Dictionary = {}
var event_cooldowns: Dictionary = {}  # "tag|eid" -> end_day
var event_history: Array = []
var country_flags: Dictionary = {}
var global_flags: Dictionary = {}
var province_flags: Dictionary = {}
var fired_once_events: Dictionary = {}
var scheduled_events: Array = []
var active_disasters: Dictionary = {}
var disaster_progress: Dictionary = {}
var completed_disasters: Dictionary = {}
var reform_desire: float = 0.0

const OPTION_VALUES = {
	"mode": ["normal", "ironman"],
	"lucky_nations": ["historical", "random", "none"],
	"difficulty": ["very_easy", "easy", "normal", "hard", "very_hard"],
}
const DEFAULT_OPTIONS = {"mode": "normal", "lucky_nations": "historical", "difficulty": "normal"}
var game_options: Dictionary = DEFAULT_OPTIONS.duplicate()
var lucky_nations_set: Dictionary = {}
var ironman_slot: String = ""
var ai_stats: Dictionary = {}
var autosave_enabled: bool = true
var reveal_full_map: bool = false
var last_battle_result: Dictionary = {}
var last_naval_battle_result: Dictionary = {}
var last_siege_result: Dictionary = {}
var next_army_id: int = 1
var next_fleet_id: int = 1

var economy := EconomySystem.new()
var army_sys := ArmySystem.new()
var combat_sys := CombatSystem.new()
var siege_sys := SiegeSystem.new()
var recruit_sys := RecruitmentSystem.new()
var naval_sys := NavalSystem.new()
var colonial_sys := ColonialSystem.new()
var diplomacy_sys := DiplomacySystem.new()
var tech_sys := TechSystem.new()
var trade_sys := TradeSystem.new()
var event_sys := EventSystem.new()
var ai_sys := AISystem.new()
var save_sys := SaveSystem.new()
var authenticity_sys := AuthenticitySystem.new()


func _ready() -> void:
	initialize_scenario()
	GameClock.day_passed.connect(_on_day_passed)
	GameClock.month_passed.connect(_on_month_passed)
	GameClock.year_passed.connect(_on_year_passed)
	discovery_changed.connect(func(tag: String, pid: int):
		if is_player(tag) and mode == Mode.PLAYING:
			var pn := str(GameData.provinces.get(pid, {}).get("name", "Provincia %d" % pid))
			authenticity_sys.add_log(self, "discovery", "Hemos descubierto %s." % pn, pid)
			authenticity_sys.push_iconic_notice(self, "discovery", "Provincia Descubierta",
					"Nuestros exploradores han cartografiado %s." % pn, pid, "send_colonist")
	)
	colony_completed.connect(func(pid: int, tag: String):
		if is_player(tag):
			var pn := str(GameData.provinces.get(pid, {}).get("name", "Provincia %d" % pid))
			authenticity_sys.add_log(self, "colony", "La colonia de %s es ahora una ciudad autosuficiente." % pn, pid)
	)
	player_event_resolved.connect(func(res: Dictionary):
		var ttl := str(res.get("title", "Evento histórico"))
		authenticity_sys.add_log(self, "event", "Evento resuelto: %s." % ttl)
	)


func set_game_option(opt_key: String, val: String) -> void:
	if val not in OPTION_VALUES.get(opt_key, []) or game_options.get(opt_key) == val:
		return
	game_options[opt_key] = val
	if opt_key == "lucky_nations":
		assign_lucky_nations()
	if mode == Mode.PLAYING and opt_key != "mode":
		_refresh_campaign_modifiers()
	game_options_changed.emit()


func is_ironman() -> bool:
	return str(game_options.get("mode", "normal")) == "ironman"


func is_lucky_nation(tag: String) -> bool:
	return tag != "" and tag != player_tag and bool(lucky_nations_set.get(tag, false))


func assign_lucky_nations() -> void:
	lucky_nations_set.clear()
	var selection: String = str(game_options.get("lucky_nations", "historical"))
	if selection == "none":
		return
	if selection == "random":
		# Muestreo ponderado sin reemplazo. Cada país aporta un solo candidato.
		var ranks: Dictionary = {}
		for tag: String in countries:
			if tag != player_tag and tag != "REB" and not countries[tag].get("provinces", []).is_empty():
				var weight: float = maxf(1.0, float(countries[tag].get("total_base_tax", 0.0)))
				ranks[tag] = -log(maxf(randf(), 0.000001)) / weight
		var tags: Array = ranks.keys()
		tags.sort_custom(func(a: String, b: String) -> bool: return ranks[a] < ranks[b])
		for i in mini(8, tags.size()):
			lucky_nations_set[tags[i]] = true
		return
	var powers: Array = [
		["SPA", "CAS"] if scenario_year >= 1516 else ["CAS", "SPA"],
		["POR"], ["FRA"], ["GBR", "ENG"] if scenario_year >= 1707 else ["ENG", "GBR"],
		["HAB"], ["TUR"], ["RUS", "MOS"] if scenario_year >= 1547 else ["MOS", "RUS"],
		["PRU", "BRA"] if scenario_year >= 1701 else ["SWE"],
		["NED"], ["POL"], ["SWE"] if scenario_year >= 1701 else ["BRA", "PRU"],
	]
	for candidates: Array in powers:
		for tag: String in candidates:
			if tag != player_tag and countries.has(tag):
				lucky_nations_set[tag] = true
				break
		if lucky_nations_set.size() == 8:
			break


func get_difficulty_modifiers(is_human: bool) -> Dictionary:
	match game_options.get("difficulty", "normal"):
		"very_easy":
			if is_human:
				return {"land_morale": 0.25, "global_revolt_risk": -2.0, "stability_cost_modifier": -0.25}
			return {"land_morale": -0.15, "discipline": -0.05}
		"easy":
			return {"land_morale": 0.12, "global_revolt_risk": -1.0} if is_human else {"land_morale": -0.05}
		"hard":
			if not is_human:
				return {"land_morale": 0.12, "discipline": 0.05, "global_tax_modifier": 0.15,
					"global_manpower_modifier": 0.20, "reinforcement_cost_modifier": -0.15}
		"very_hard":
			if not is_human:
				return {"land_morale": 0.25, "discipline": 0.10, "global_tax_modifier": 0.30,
					"global_manpower_modifier": 0.40, "global_revolt_risk": -2.0}
	return {}


func _refresh_campaign_modifiers() -> void:
	for tag: String in countries:
		tech_sys.recalculate_country_modifiers(self, tag)
		recruit_sys.recalculate_country_manpower(tag, self)
	tech_sys.refresh_all_revolt_risk(self)
	economy.recalculate_all(self)


func get_religious_unity(tag: String) -> float:
	var c: Dictionary = countries.get(tag, {})
	var total: float = 0.0
	var matching: float = 0.0
	for pid in c.get("provinces", []):
		var p: Dictionary = provinces.get(pid, {})
		var tax: float = maxf(0.0, float(p.get("base_tax", 0)))
		total += tax
		if p.get("religion") == c.get("religion"):
			matching += tax
	return matching / total if total > 0.0 else 1.0


func get_overextension(tag: String) -> float:
	var total: float = 0.0
	var non_core: float = 0.0
	for pid in countries.get(tag, {}).get("provinces", []):
		var p: Dictionary = provinces.get(pid, {})
		var tax: float = maxf(0.0, float(p.get("base_tax", 0)))
		total += tax
		if tag not in p.get("cores", []):
			non_core += tax
	return non_core / maxf(1.0, total)


func scenario_date_int() -> int:
	return GameData.date_to_int(scenario_year, scenario_month, scenario_day)


func set_scenario_date(y: int, m: int, d: int) -> void:
	if mode != Mode.COUNTRY_SELECT:
		return
	var date: Array[int] = GameData.clamp_date(y, m, d)
	initialize_scenario(date[0], date[1], date[2])
	scenario_date_changed.emit(scenario_year, scenario_month, scenario_day)
	armies_changed.emit()
	fleets_changed.emit()
	wars_changed.emit()
	diplomacy_changed.emit()
	trade_changed.emit()
	internal_changed.emit()


const PROVINCE_FIELDS := {
	"o": "owner", "c": "controller", "p": "citysize", "r": "religion",
	"cu": "culture", "g": "trade_goods", "f": "fort_level", "h": "hre", "cot": "cot",
}


func _apply_province_delta(st: Dictionary, changes: Dictionary) -> void:
	for key in changes:
		if PROVINCE_FIELDS.has(key):
			st[PROVINCE_FIELDS[key]] = changes[key]
	if changes.has("o") and not changes.has("c"):
		st["controller"] = st["owner"]
	for tag in changes.get("ac", []):
		if tag not in st["cores"]:
			st["cores"].append(tag)
	for tag in changes.get("rc", []):
		st["cores"].erase(tag)
	for observer in changes.get("d", []):
		if observer not in st["discovered_by"]:
			st["discovered_by"].append(observer)


func _restore_province(st: Dictionary, history: Dictionary, target: int) -> void:
	# Los núcleos se reconstruyen desde la base, no desde la instantánea de 1399.
	if not history.is_empty():
		st["cores"] = []
		st["discovered_by"] = st.get("discovered_by", [])
		_apply_province_delta(st, history.get("base", {}))
		for entry: Array in history.get("ev", []):
			if int(entry[0]) > target:
				break
			_apply_province_delta(st, entry[1])
	var owner: String = str(st.get("owner", ""))
	if owner == "" or str(st.get("controller", "")) == "":
		st["controller"] = owner
	var population: float = float(st.get("citysize", 0))
	st["is_colony"] = owner != "" and population > 0.0 and population < 1000.0


func _restore_country(tag: String, meta_c: Dictionary, history: Dictionary, target: int) -> void:
	var c: Dictionary = countries[tag]
	var fields: Dictionary = history.get("base", {}).duplicate(true)
	var policies: Dictionary = meta_c.get("policies", {}).duplicate()
	policies.merge(fields.get("pol", {}), true)
	for entry: Array in history.get("ev", []):
		if int(entry[0]) > target:
			break
		var changes: Dictionary = entry[1]
		fields.merge(changes, true)
		policies.merge(changes.get("pol", {}), true)

	var owned: Array = c["provinces"]
	var capital: int = int(fields.get("cap", 0))
	if capital not in owned:
		capital = int(meta_c.get("capital", 0))
	if capital not in owned:
		var best_tax: float = -INF
		for pid: int in owned:
			var tax: float = float(provinces[pid].get("base_tax", 0))
			if tax > best_tax:
				best_tax = tax
				capital = pid
	c["capital"] = capital
	c["government"] = str(fields.get("gov", c["government"]))
	c["religion"] = str(fields.get("rel", meta_c.get("religion", "catholic")))
	c["primary_culture"] = str(fields.get("cul", meta_c.get("primary_culture", "")))
	c["technology_group"] = str(fields.get("tg", meta_c.get("technology_group", "western")))
	c["policies"] = policies
	c["elector"] = bool(fields.get("elec", tag in GameData.authenticity.get("electors", [])))
	c["historical_monarch"] = fields.get("mon", []).duplicate()


func initialize_scenario(y: int = 0, m: int = 0, d: int = 0) -> void:
	var date: Array[int] = GameData.min_date if y <= 0 else GameData.clamp_date(y, m, d)
	scenario_year = date[0]
	scenario_month = date[1]
	scenario_day = date[2]
	var target_int: int = scenario_date_int()
	var is_default_start: bool = target_int == 13991014
	var province_history: Dictionary = GameData.history_timeline.get("provinces", {})
	var country_history: Dictionary = GameData.history_timeline.get("countries", {})
	mode = Mode.COUNTRY_SELECT
	player_tag = ""
	ironman_slot = ""
	country_flags.clear()
	global_flags.clear()
	province_flags.clear()
	fired_once_events.clear()
	scheduled_events.clear()
	active_disasters.clear()
	disaster_progress.clear()
	completed_disasters.clear()
	reform_desire = 0.0
	countries.clear()
	provinces.clear()
	armies.clear()
	fleets.clear()
	next_army_id = 1
	next_fleet_id = 1
	event_cooldowns.clear()
	event_history.clear()
	pending_player_event.clear()
	battles.clear()
	naval_battles.clear()
	sieges.clear()
	recruit_queue.clear()
	ship_queue.clear()
	building_queue.clear()
	missionaries_active.clear()
	discovered.clear()
	colonies.clear()
	colonist_transit.clear()
	last_battle_result.clear()
	last_naval_battle_result.clear()
	combat_sys._next_battle_id = 1
	naval_sys._next_naval_battle_id = 1
	last_siege_result.clear()
	ai_betrayals.clear()
	ai_offer_cooldowns.clear()

	var by_owner: Dictionary = {}
	for pid in GameData.provinces:
		var p: Dictionary = GameData.provinces[pid]
		var st: Dictionary = p.get("state", {}).duplicate(true)
		if not is_default_start:
			_restore_province(st, province_history.get(str(pid), {}), target_int)
		if not st.has("fort_level"):
			st["fort_level"] = 0
		provinces[pid] = st
		if p.get("type", "") == "land":
			var own: String = str(st.get("owner", ""))
			if own != "" and GameData.countries.has(own):
				if not is_default_start and bool(st.get("is_colony", false)):
					colonies[pid] = {"owner": own, "province_id": pid}
				if not by_owner.has(own):
					by_owner[own] = []
				by_owner[own].append(pid)

	for tag in by_owner:
		var plist: Array = by_owner[tag]
		var total_tax := 0.0
		for pid in plist:
			total_tax += float(provinces[pid].get("base_tax", 0.0))
		var meta_c: Dictionary = GameData.countries.get(tag, {})
		countries[tag] = {
			"tag": tag,
			"name": str(meta_c.get("name", tag)),
			"capital": int(meta_c.get("capital", 0)),
			"government": GameData.get_country_government(tag),
			"provinces": plist,
			"total_base_tax": total_tax,
			"treasury": maxf(50.0, total_tax * 5.0),
			"monthly_tax": 0.0,
			"monthly_maintenance": 0.0,
			"monthly_balance": 0.0,
			"land_maintenance_slider": 1.0,
			"naval_maintenance_slider": 1.0,
			"manpower": 2000.0,
			"max_manpower": 2000.0,
			"monthly_manpower": 50.0,
			"colonists": 3.0,
			"max_colonists": 5.0,
			"yearly_colonists": 1.0,
			"diplomats": 3.0,
			"max_diplomats": 5.0,
			"yearly_diplomats": 2.0,
			"badboy": 0.0,
			"prestige": 0.0,
		}
		if not is_default_start:
			_restore_country(tag, meta_c, country_history.get(tag, {}), target_int)
		var gov: Dictionary = GameData.get_government_info(str(countries[tag]["government"]))
		countries[tag]["legitimacy"] = 85.0 if bool(gov.get("republic", false)) else 100.0

	assign_lucky_nations()
	diplomacy_sys.init_diplomacy(self)
	army_sys.init_starting_armies(self)
	naval_sys.init_starting_fleets(self)
	recruit_sys.init_country_manpower(self)
	colonial_sys.init_colonists(self)
	tech_sys.init_internal(self)
	trade_sys.init_trade(self)
	event_sys.init_events(self)
	if target_int > 13991014:
		event_sys.seed_historical_flags_for_date(self, target_int)
	ai_sys.init_ai(self)
	authenticity_sys.init_authenticity(self)
	diplomacy_sys.sync_all_union_monarchs(self)
	economy.recalculate_all(self)
	if is_default_start:
		GameClock.reset_to_start()
	else:
		GameClock.reset_to_date(scenario_year, scenario_month, scenario_day)
	# El desgaste inicial depende del mes de invierno del escenario.
	siege_sys.refresh_all_attrition(self)


func start_game(tag: String) -> bool:
	if not countries.has(tag):
		return false
	if player_tag != tag and countries.has(player_tag):
		countries[player_tag]["treasury"] = 0.0
	player_tag = tag
	mode = Mode.PLAYING
	countries[tag]["treasury"] = INF
	colonial_sys.ensure_discovery_loaded(self, tag)
	assign_lucky_nations()
	_refresh_campaign_modifiers()
	GameClock.set_paused(true)
	authenticity_sys.add_log(self, "start", "Comienza el reinado de %s (%s)." % [
		GameData.country_name(tag), authenticity_sys.get_monarch_display(tag)
	], int(countries[tag].get("capital", -1)))
	if is_ironman():
		ironman_slot = "ironman_%s_%d" % [tag, scenario_year]
		save_sys.save_game(self, ironman_slot)
	game_started.emit(tag)
	economy_updated.emit()
	armies_changed.emit()
	fleets_changed.emit()
	diplomacy_changed.emit()
	return true


func return_to_country_select() -> void:
	initialize_scenario()
	returned_to_select.emit()
	armies_changed.emit()
	fleets_changed.emit()
	wars_changed.emit()
	diplomacy_changed.emit()
	sieges_changed.emit()
	battles_changed.emit()


func is_player(tag: String) -> bool:
	return player_tag != "" and tag == player_tag


func set_reveal_full_map(enabled: bool) -> void:
	if reveal_full_map == enabled:
		return
	reveal_full_map = enabled
	full_map_toggled.emit(enabled)


func is_visually_discovered(tag: String, pid: int) -> bool:
	if reveal_full_map or mode != Mode.PLAYING or tag == "":
		return true
	return colonial_sys.is_discovered(self, tag, pid)


func first_discovered_step(origin: int, destination: int, naval: bool) -> int:
	# BFS por numero de saltos. En el mar solo se admite tierra como
	# origen (puerto) o destino final (atraque/desembarco ya validado).
	if origin == destination or not is_visually_discovered(player_tag, destination):
		return -1
	var queue: Array[int] = [origin]
	var first: Dictionary = {origin: -1}
	var head := 0
	var coast: bool = naval and GameData.is_coastal(destination)
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		var neighbors: Array[int] = GameData.get_sea_neighbors(current) if naval else GameData.get_land_neighbors(current)
		for neighbor: int in neighbors:
			if first.has(neighbor) or not is_visually_discovered(player_tag, neighbor):
				continue
			if not naval and not army_sys.can_enter_province(self, player_tag, neighbor):
				continue
			var step: int = neighbor if current == origin else int(first[current])
			if neighbor == destination or (coast and GameData.is_sea_neighbor(destination, neighbor)):
				return step
			first[neighbor] = step
			queue.append(neighbor)
	return -1


func can_afford(tag: String, cost: float) -> bool:
	if is_player(tag):
		return true
	if not countries.has(tag):
		return false
	return float(countries[tag].get("treasury", 0.0)) >= cost


func spend(tag: String, cost: float) -> bool:
	if is_player(tag):
		return true
	if not can_afford(tag, cost):
		return false
	countries[tag]["treasury"] = float(countries[tag]["treasury"]) - cost
	return true


func get_treasury_display(tag: String) -> String:
	if is_player(tag):
		return "∞"
	if not countries.has(tag):
		return "0.0"
	return "%.1f" % float(countries[tag].get("treasury", 0.0))


func get_manpower_display(tag: String) -> String:
	if not countries.has(tag):
		return "0"
	var mp := int(floor(float(countries[tag].get("manpower", 0.0))))
	if mp >= 1000:
		return "%.1fk" % (float(mp) / 1000.0)
	return str(mp)


func get_colonists_display(tag: String) -> String:
	if not countries.has(tag):
		return "0"
	return str(int(floor(float(countries[tag].get("colonists", 0.0)))))


func get_diplomats_display(tag: String) -> String:
	if not countries.has(tag):
		return "0"
	return str(int(floor(float(countries[tag].get("diplomats", 0.0)))))


func get_missionaries_display(tag: String) -> String:
	if not countries.has(tag):
		return "0"
	return str(int(floor(float(countries[tag].get("missionaries", 0.0)))))


func get_merchants_display(tag: String) -> String:
	if not countries.has(tag):
		return "0"
	return str(int(floor(float(countries[tag].get("merchants", 0.0)))))


func are_at_war(tag_a: String, tag_b: String) -> bool:
	return combat_sys.are_at_war(self, tag_a, tag_b)


func declare_war(attacker: String, defender: String, require_diplomat: bool = false, opts: Dictionary = {}) -> bool:
	return diplomacy_sys.declare_war(self, attacker, defender, require_diplomat, opts)


func _on_day_passed(_y: int, _m: int, _d: int) -> void:
	event_sys.on_day_passed(self)
	army_sys.on_day_passed(self)
	naval_sys.on_day_passed(self)
	combat_sys.on_day_passed(self)
	siege_sys.on_day_passed(self)
	recruit_sys.on_day_passed(self)
	colonial_sys.on_day_passed(self)
	tech_sys.on_day_passed(self)
	trade_sys.on_day_passed(self)
	ai_sys.on_day_passed(self)


func _on_month_passed(_y: int, _m: int) -> void:
	siege_sys.on_month_passed(self)
	naval_sys.on_month_passed(self)
	army_sys.on_month_passed(self)
	recruit_sys.on_month_passed(self)
	colonial_sys.on_month_passed(self)
	diplomacy_sys.on_month_passed(self)
	tech_sys.on_month_passed(self)
	trade_sys.on_month_passed(self)
	event_sys.on_month_passed(self)
	ai_sys.on_month_passed(self)
	authenticity_sys.on_month_passed(self)
	economy.on_month_passed(self)
	if mode == Mode.PLAYING and is_ironman() and GameClock.month in [1, 4, 7, 10]:
		save_sys.save_game(self, ironman_slot)


func _on_year_passed(_y: int) -> void:
	save_sys.on_year_passed(self)
