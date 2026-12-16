class_name SaveSystem
extends RefCounted
## Sistema completo de Guardar y Cargar partidas + autoguardado (Fase 8).
## Guarda JSON versionado comprimido (GZIP) en user://saves/ compatible con Android y escritorio.

const SAVE_DIR := "user://saves"
const SAVE_EXT := ".eu3save"
const SAVE_VERSION := 1


func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func sanitize_slot_name(slot: String) -> String:
	var s := slot.strip_edges()
	var out := ""
	for i in s.length():
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	if out == "":
		out = "partida"
	return out.substr(0, 40)


func slot_path(slot: String) -> String:
	return "%s/%s%s" % [SAVE_DIR, sanitize_slot_name(slot), SAVE_EXT]


func _serialize_value(v: Variant) -> Variant:
	if v is Vector2:
		return {"__v2": [float(v.x), float(v.y)]}
	if v is float:
		if is_inf(v) or is_nan(v):
			return 0.0
		return v
	if v is Dictionary:
		var out: Dictionary = {}
		for k in v:
			out[str(k)] = _serialize_value(v[k])
		return out
	if v is Array:
		var arr: Array = []
		for item in v:
			arr.append(_serialize_value(item))
		return arr
	return v


func _deserialize_value(v: Variant) -> Variant:
	if v is Dictionary:
		if v.size() == 1 and v.has("__v2") and v["__v2"] is Array and (v["__v2"] as Array).size() >= 2:
			var a: Array = v["__v2"]
			return Vector2(float(a[0]), float(a[1]))
		var out: Dictionary = {}
		for k in v:
			out[k] = _deserialize_value(v[k])
		return out
	if v is Array:
		var arr: Array = []
		for item in v:
			arr.append(_deserialize_value(item))
		return arr
	return v


func _int_key_dict(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in src:
		out[int(k)] = _deserialize_value(src[k])
	return out


func _to_int_array(src: Array) -> Array:
	var out: Array = []
	for x in src:
		out.append(int(x))
	return out


# Compatibilidad con partidas anteriores que no guardaban los contadores.
func _next_id(records: Array, saved: int) -> int:
	var next: int = maxi(1, saved)
	for record: Dictionary in records:
		next = maxi(next, int(record.get("id", 0)) + 1)
	return next


func save_game(state: Node, slot_name: String) -> Dictionary:
	if state.mode != state.Mode.PLAYING or state.player_tag == "":
		return {"ok": false, "reason": "No hay partida activa"}
	_ensure_dir()
	var clean_slot: String = sanitize_slot_name(state.ironman_slot if state.is_ironman() else slot_name)
	var path := slot_path(clean_slot)

	var countries_ser: Dictionary = {}
	for tag in state.countries:
		var c_copy: Dictionary = _serialize_value(state.countries[tag])
		c_copy["treasury_inf"] = state.is_player(str(tag))
		countries_ser[str(tag)] = c_copy

	var disc_ser: Dictionary = {}
	for tag in state.discovered:
		var pids: Array = []
		var dmap: Dictionary = state.discovered[tag]
		for pid in dmap:
			pids.append(int(pid))
		disc_ser[str(tag)] = pids

	var payload := {
		"save_version": SAVE_VERSION,
		"meta": {
			"slot": clean_slot,
			"player_tag": state.player_tag,
			"player_name": GameData.country_name(state.player_tag),
			"date_str": GameClock.format_date(),
			"year": GameClock.year,
			"month": GameClock.month,
			"day": GameClock.day,
			"timestamp": int(Time.get_unix_time_from_system()),
		},
		"clock": {
			"year": GameClock.year,
			"month": GameClock.month,
			"day": GameClock.day,
			"total_days": GameClock.total_days,
			"speed": GameClock.speed,
		},
		"state": {
			"player_tag": state.player_tag,
			"scenario_date": [state.scenario_year, state.scenario_month, state.scenario_day],
			"next_army_id": state.next_army_id,
			"next_fleet_id": state.next_fleet_id,
			"next_war_id": state.diplomacy_sys._next_war_id,
			"next_offer_id": state.diplomacy_sys._next_offer_id,
			"next_battle_id": state.combat_sys._next_battle_id,
			"next_naval_battle_id": state.naval_sys._next_naval_battle_id,
			"ai_timing": state.ai_sys.save_timing(),
			"ai_stats": _serialize_value(state.ai_stats),
			"reveal_full_map": state.reveal_full_map,
			"autosave_enabled": state.autosave_enabled,
			"countries": countries_ser,
			"provinces": _serialize_value(state.provinces),
			"armies": _serialize_value(state.armies),
			"fleets": _serialize_value(state.fleets),
			"wars": _serialize_value(state.wars),
			"relations": _serialize_value(state.relations),
			"alliances": _serialize_value(state.alliances),
			"royal_marriages": _serialize_value(state.royal_marriages),
			"military_access": _serialize_value(state.military_access),
			"vassals": _serialize_value(state.vassals),
			"guarantees": _serialize_value(state.guarantees),
			"warnings": _serialize_value(state.warnings),
			"truces": _serialize_value(state.truces),
			"insults": _serialize_value(state.insults),
			"personal_unions": _serialize_value(state.personal_unions),
			"vassal_since": _serialize_value(state.vassal_since),
			"royal_marriage_origins": _serialize_value(state.royal_marriage_origins),
			"trade_agreements": _serialize_value(state.trade_agreements),
			"trade_embargoes": _serialize_value(state.trade_embargoes),
			"custom_cbs": _serialize_value(state.custom_cbs),
			"pending_ai_offers": _serialize_value(state.pending_ai_offers),
			"ai_betrayals": _serialize_value(state.ai_betrayals),
			"ai_offer_cooldowns": _serialize_value(state.ai_offer_cooldowns),
			"battles": _serialize_value(state.battles),
			"naval_battles": _serialize_value(state.naval_battles),
			"sieges": _serialize_value(state.sieges),
			"recruit_queue": _serialize_value(state.recruit_queue),
			"ship_queue": _serialize_value(state.ship_queue),
			"building_queue": _serialize_value(state.building_queue),
			"missionaries_active": _serialize_value(state.missionaries_active),
			"discovered": disc_ser,
			"colonies": _serialize_value(state.colonies),
			"colonist_transit": _serialize_value(state.colonist_transit),
			"cots": _serialize_value(state.cots),
			"merchant_transit": _serialize_value(state.merchant_transit),
			"authenticity": _serialize_value(state.authenticity_sys.serialize()) if state.authenticity_sys != null else {},
			"pending_player_event": _serialize_value(state.pending_player_event),
			"event_cooldowns": _serialize_value(state.event_cooldowns),
			"event_history": _serialize_value(state.event_history),
			"event_timing": _serialize_value(state.event_sys.save_timing()),
			"country_flags": _serialize_value(state.country_flags),
			"global_flags": _serialize_value(state.global_flags),
			"province_flags": _serialize_value(state.province_flags),
			"fired_once_events": _serialize_value(state.fired_once_events),
			"scheduled_events": _serialize_value(state.scheduled_events),
			"active_disasters": _serialize_value(state.active_disasters),
			"disaster_progress": _serialize_value(state.disaster_progress),
			"completed_disasters": _serialize_value(state.completed_disasters),
			"reform_desire": _serialize_value(state.reform_desire),
			"game_options": _serialize_value(state.game_options),
			"lucky_nations_set": _serialize_value(state.lucky_nations_set),
			"ironman_slot": _serialize_value(state.ironman_slot),
		},
	}

	# Terminar la compresión antes de sustituir la última partida válida.
	var json_txt: String = JSON.stringify(payload)
	var temporary: String = path + ".tmp"
	var fa: FileAccess = FileAccess.open_compressed(temporary, FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
	if fa == null:
		return {"ok": false, "reason": "Error al abrir archivo"}
	var written: bool = fa.store_string(json_txt)
	fa.close()
	if not written or DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)
		return {"ok": false, "reason": "No se pudo completar el guardado"}
	return {"ok": true, "slot": clean_slot, "path": path, "bytes": json_txt.length()}


func load_game(state: Node, slot_name: String) -> Dictionary:
	var path := slot_path(slot_name)
	if not FileAccess.file_exists(path):
		return {"ok": false, "reason": "Archivo no encontrado"}
	var fa := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if fa == null:
		return {"ok": false, "reason": "Error al leer archivo"}
	var txt := fa.get_as_text()
	fa.close()
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary) or not (parsed.get("state") is Dictionary) or not (parsed.get("clock") is Dictionary):
		return {"ok": false, "reason": "Formato inválido"}

	var st: Dictionary = parsed["state"]
	var clk: Dictionary = parsed.get("clock", {})
	var ptag := str(st.get("player_tag", ""))
	if ptag.is_empty() or not (st.get("countries") is Dictionary) or not (st["countries"].get(ptag) is Dictionary) or not (st.get("provinces") is Dictionary):
		return {"ok": false, "reason": "Sin país jugador"}

	state.mode = state.Mode.PLAYING
	state.player_tag = ptag
	state.last_battle_result.clear()
	state.last_naval_battle_result.clear()
	state.last_siege_result.clear()
	state.reveal_full_map = bool(st.get("reveal_full_map", false))
	state.ai_sys.init_ai(state)
	state.ai_sys.restore_timing(st.get("ai_timing", {}))
	state.ai_stats.merge(st.get("ai_stats", {}), true)
	var start: Variant = st.get("scenario_date")
	if not (start is Array) or start.size() < 3:
		start = [
			int(clk.get("year", GameData.min_date[0])),
			int(clk.get("month", GameData.min_date[1])),
			int(clk.get("day", GameData.min_date[2])),
		]
	var scenario: Array[int] = GameData.clamp_date(int(start[0]), int(start[1]), int(start[2]))
	state.scenario_year = scenario[0]
	state.scenario_month = scenario[1]
	state.scenario_day = scenario[2]
	state.next_army_id = int(st.get("next_army_id", 1))
	state.next_fleet_id = int(st.get("next_fleet_id", 1))
	state.autosave_enabled = bool(st.get("autosave_enabled", true))

	# Provincias
	state.provinces = _int_key_dict(st.get("provinces", {}))
	for pid in state.provinces:
		var pst: Dictionary = state.provinces[pid]
		pst["fort_level"] = int(pst.get("fort_level", 0))

	# Paises (restaurar tesoro ∞ del jugador y entero de provincias)
	state.countries.clear()
	var csrc: Dictionary = st.get("countries", {})
	for tag in csrc:
		var cd: Dictionary = _deserialize_value(csrc[tag])
		cd["capital"] = int(cd.get("capital", 0))
		cd["stability"] = int(cd.get("stability", 0))
		cd["provinces"] = _to_int_array(cd.get("provinces", []))
		var tl: Dictionary = cd.get("tech_levels", {})
		for k in tl:
			tl[k] = int(tl[k])
		var pol: Dictionary = cd.get("policies", {})
		for k in pol:
			pol[k] = int(pol[k])
		cd.erase("treasury_inf")
		if str(tag) == ptag:
			cd["treasury"] = INF
		elif not is_finite(float(cd.get("treasury", 0.0))):
			cd["treasury"] = 0.0
		if not cd.has("legitimacy"):
			var gov: Dictionary = GameData.get_government_info(str(cd.get("government", "")))
			cd["legitimacy"] = 85.0 if bool(gov.get("republic", false)) else 100.0
		state.countries[str(tag)] = cd

	# Ejercitos y flotas
	state.armies = _int_key_dict(st.get("armies", {}))
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		a["id"] = int(aid)
		a["province_id"] = int(a.get("province_id", 0))
		a["target_province"] = int(a.get("target_province", -1))
		a["in_battle_province"] = int(a.get("in_battle_province", -1))
		a["embarked_fleet_id"] = int(a.get("embarked_fleet_id", -1))
		a["troops"] = int(a.get("troops", 0))
		for reg in a.get("regiments", []):
			reg["strength"] = int(reg.get("strength", 0))
			reg["max_strength"] = int(reg.get("max_strength", 1000))

	state.fleets = _int_key_dict(st.get("fleets", {}))
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		fl["id"] = int(fid)
		fl["province_id"] = int(fl.get("province_id", 0))
		fl["docked_province"] = int(fl.get("docked_province", -1))
		fl["target_province"] = int(fl.get("target_province", -1))
		fl["target_dock"] = int(fl.get("target_dock", -1))
		fl["in_battle_province"] = int(fl.get("in_battle_province", -1))
		fl["ship_count"] = int(fl.get("ship_count", 0))
		fl["carried_armies"] = _to_int_array(fl.get("carried_armies", fl.get("embarked_armies", [])))
		fl.erase("embarked_armies")

	# Diplomacia y guerras
	state.wars = _deserialize_value(st.get("wars", []))
	for w in state.wars:
		w["id"] = int(w.get("id", 1))
		w["start_day"] = int(w.get("start_day", 0))
		w["warscore"] = int(w.get("warscore", 0))
	state.relations = _deserialize_value(st.get("relations", {}))
	for rk in state.relations:
		state.relations[rk] = int(state.relations[rk])
	state.alliances = _deserialize_value(st.get("alliances", {}))
	state.royal_marriages = _deserialize_value(st.get("royal_marriages", {}))
	state.military_access = _deserialize_value(st.get("military_access", {}))
	state.vassals = _deserialize_value(st.get("vassals", {}))
	state.guarantees = _deserialize_value(st.get("guarantees", {}))
	state.warnings = _deserialize_value(st.get("warnings", {}))
	state.truces = _deserialize_value(st.get("truces", {}))
	for tk in state.truces:
		state.truces[tk] = int(state.truces[tk])
	state.insults = _deserialize_value(st.get("insults", {}))
	for ik in state.insults:
		state.insults[ik] = int(state.insults[ik])
	state.personal_unions = _deserialize_value(st.get("personal_unions", {}))
	state.vassal_since = _deserialize_value(st.get("vassal_since", {}))
	for vk in state.vassal_since:
		state.vassal_since[vk] = int(state.vassal_since[vk])
	state.royal_marriage_origins = _deserialize_value(st.get("royal_marriage_origins", {}))
	state.trade_agreements = _deserialize_value(st.get("trade_agreements", {}))
	state.trade_embargoes = _deserialize_value(st.get("trade_embargoes", {}))
	state.custom_cbs = _deserialize_value(st.get("custom_cbs", {}))
	for ck in state.custom_cbs:
		if state.custom_cbs[ck] is Dictionary:
			state.custom_cbs[ck]["expire_day"] = int((state.custom_cbs[ck] as Dictionary).get("expire_day", 0))
	state.pending_ai_offers = _deserialize_value(st.get("pending_ai_offers", []))
	for offer: Dictionary in state.pending_ai_offers:
		offer["id"] = int(offer["id"])
		offer["day_sent"] = int(offer.get("day_sent", 0))
	state.ai_betrayals = _deserialize_value(st.get("ai_betrayals", {}))
	for bk in state.ai_betrayals:
		state.ai_betrayals[bk] = int(state.ai_betrayals[bk])
	state.ai_offer_cooldowns = _deserialize_value(st.get("ai_offer_cooldowns", {}))
	for ok in state.ai_offer_cooldowns:
		state.ai_offer_cooldowns[ok] = int(state.ai_offer_cooldowns[ok])

	# Batallas, asedios y colas
	state.battles = _int_key_dict(st.get("battles", {}))
	for bpid in state.battles:
		var b: Dictionary = state.battles[bpid]
		b["attacker_armies"] = _to_int_array(b.get("attacker_armies", []))
		b["defender_armies"] = _to_int_array(b.get("defender_armies", []))
	state.naval_battles = _int_key_dict(st.get("naval_battles", {}))
	for battle: Dictionary in state.naval_battles.values():
		battle["attacker_fleets"] = _to_int_array(battle.get("attacker_fleets", []))
		battle["defender_fleets"] = _to_int_array(battle.get("defender_fleets", []))
	state.diplomacy_sys._next_war_id = _next_id(state.wars, int(st.get("next_war_id", 1)))
	state.diplomacy_sys._next_offer_id = _next_id(state.pending_ai_offers, int(st.get("next_offer_id", 1)))
	state.combat_sys._next_battle_id = _next_id(state.battles.values(), int(st.get("next_battle_id", 1)))
	state.naval_sys._next_naval_battle_id = _next_id(state.naval_battles.values(), int(st.get("next_naval_battle_id", 1)))
	state.sieges = _int_key_dict(st.get("sieges", {}))
	state.recruit_queue = _int_key_dict(st.get("recruit_queue", {}))
	state.ship_queue = _int_key_dict(st.get("ship_queue", {}))
	state.building_queue = _int_key_dict(st.get("building_queue", {}))
	state.missionaries_active = _int_key_dict(st.get("missionaries_active", {}))

	# Terra Incognita y colonias
	state.discovered.clear()
	var dsrc: Dictionary = st.get("discovered", {})
	for tag in dsrc:
		var dset: Dictionary = {}
		for pid_v in dsrc[tag]:
			dset[int(pid_v)] = true
		state.discovered[str(tag)] = dset
	state.colonial_sys.ensure_discovery_loaded(state, ptag)
	state.colonies = _int_key_dict(st.get("colonies", {}))
	state.colonist_transit = _deserialize_value(st.get("colonist_transit", []))

	# Comercio y eventos
	state.cots = _int_key_dict(st.get("cots", {}))
	for cid in state.cots:
		var cot: Dictionary = state.cots[cid]
		cot["province_id"] = int(cid)
		cot["provinces"] = _to_int_array(cot.get("provinces", []))
		var mm: Dictionary = cot.get("merchants", {})
		for mt in mm:
			mm[mt] = int(mm[mt])
	state.merchant_transit = _deserialize_value(st.get("merchant_transit", []))
	state.pending_player_event = _deserialize_value(st.get("pending_player_event", {}))
	state.event_cooldowns = _deserialize_value(st.get("event_cooldowns", {}))
	for ek in state.event_cooldowns:
		state.event_cooldowns[ek] = int(state.event_cooldowns[ek])
	state.event_history = _deserialize_value(st.get("event_history", []))
	state.event_sys.restore_timing(st.get("event_timing", {}), int(clk.get("total_days", 0)))
	state.country_flags = st.get("country_flags", {})
	state.global_flags = st.get("global_flags", {})
	state.province_flags = _int_key_dict(st.get("province_flags", {}))
	state.fired_once_events = st.get("fired_once_events", {})
	if not st.has("fired_once_events") and state.scenario_date_int() > 13991014:
		state.event_sys.seed_historical_flags_for_date(state, state.scenario_date_int())
	state.scheduled_events = st.get("scheduled_events", [])
	for item: Dictionary in state.scheduled_events:
		item["due_day"] = int(item["due_day"])
		item["event_id"] = int(item.get("event_id", -1))
		item["province_id"] = int(item.get("province_id", -1))
	state.active_disasters = st.get("active_disasters", {})
	state.disaster_progress = st.get("disaster_progress", {})
	state.completed_disasters = st.get("completed_disasters", {})
	state.reform_desire = float(st.get("reform_desire", 0.0))
	state.game_options = state.DEFAULT_OPTIONS.duplicate()
	for key in state.OPTION_VALUES:
		var choice: String = str(st.get("game_options", {}).get(key, ""))
		if choice in state.OPTION_VALUES[key]:
			state.game_options[key] = choice
	state.ironman_slot = str(st.get("ironman_slot", ""))
	if state.is_ironman() and state.ironman_slot.is_empty():
		state.ironman_slot = "ironman_%s_%d" % [ptag, state.scenario_year]
	if st.has("lucky_nations_set"):
		state.lucky_nations_set = st["lucky_nations_set"]
		state.lucky_nations_set.erase(ptag)
	else:
		state.assign_lucky_nations()
	if state.authenticity_sys != null and st.has("authenticity"):
		state.authenticity_sys.deserialize(state, _deserialize_value(st["authenticity"]))

	# Reloj (pausado al cargar para que el jugador revise antes de reanudar)
	GameClock.set_state(
		int(clk.get("year", 1399)),
		int(clk.get("month", 10)),
		int(clk.get("day", 14)),
		int(clk.get("total_days", 0)),
		int(clk.get("speed", 2)),
		true
	)

	# Recalcular modificadores y emitir senales de sincronizacion visual
	for tag in state.countries:
		state.tech_sys.recalculate_country_modifiers(state, tag)
	state.economy.recalculate_all(state)
	state.game_options_changed.emit()
	state.disasters_changed.emit()
	state.state_loaded.emit()
	state.game_started.emit(ptag)
	state.economy_updated.emit()
	state.armies_changed.emit()
	state.fleets_changed.emit()
	state.wars_changed.emit()
	state.diplomacy_changed.emit()
	state.sieges_changed.emit()
	state.battles_changed.emit()
	state.naval_battles_changed.emit()
	state.diplomatic_offers_changed.emit()
	state.full_map_toggled.emit(state.reveal_full_map)
	state.internal_changed.emit()
	state.trade_changed.emit()
	if not state.pending_player_event.is_empty():
		state.player_event_triggered.emit(state.pending_player_event)
	return {"ok": true, "slot": sanitize_slot_name(slot_name), "player_tag": ptag}


func list_saves() -> Array[Dictionary]:
	_ensure_dir()
	var res: Array[Dictionary] = []
	var da := DirAccess.open(SAVE_DIR)
	if da == null:
		return res
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		if not da.current_is_dir() and fname.ends_with(SAVE_EXT):
			var slot := fname.substr(0, fname.length() - SAVE_EXT.length())
			var meta := read_save_meta(slot)
			if not meta.is_empty():
				res.append(meta)
		fname = da.get_next()
	da.list_dir_end()
	res.sort_custom(func(a, b): return int(a.get("timestamp", 0)) > int(b.get("timestamp", 0)))
	return res


func read_save_meta(slot_name: String) -> Dictionary:
	var path := slot_path(slot_name)
	if not FileAccess.file_exists(path):
		return {}
	var fa := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if fa == null:
		return {}
	var txt := fa.get_as_text()
	fa.close()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary and parsed.get("meta") is Dictionary:
		return parsed["meta"]
	return {}


func delete_save(slot_name: String) -> bool:
	var path := slot_path(slot_name)
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK


func on_year_passed(state: Node) -> void:
	if state.mode == state.Mode.PLAYING and state.autosave_enabled and not state.is_ironman():
		save_game(state, "autosave")
