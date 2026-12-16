class_name DiplomacySystem
extends RefCounted
## Diplomacia y sistema dinastico completo del juego base EU3:
## - Tratados historicos reales (history/diplomacy/) y gobiernos base (common/governments.txt).
## - Matrimonios Reales, Uniones Personales, Guerras de Sucesion y Herencias directas.
## - Acciones Paradox completas con indicador transparente (Imposible..Muy probable).
## - Confirmacion de guerra con CB, desglose de penalizaciones de estabilidad y aliados.

var _next_war_id: int = 1
var _next_offer_id: int = 1


func _dip_def(key: String, default_val: Variant) -> Variant:
	var d: Dictionary = GameData.diplomacy.get("defines", {})
	return d.get(key, default_val)


func pair_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


func dir_key(a: String, b: String) -> String:
	return a + ">" + b


func _days_before_start(state: Node, date_str: String) -> int:
	var parts := date_str.strip_edges().split(".")
	if parts.size() < 3:
		return -3650
	var y: int = int(parts[0])
	var m: int = int(parts[1])
	var d: int = int(parts[2])
	var days: int = (y - state.scenario_year) * 365 + d - state.scenario_day
	if state.scenario_date_int() == 13991014:
		return days + (m - state.scenario_month) * 30
	for month in range(1, clampi(m, 1, 12)):
		days += int(GameClock.DAYS_IN_MONTH[month])
	for month in range(1, state.scenario_month):
		days -= int(GameClock.DAYS_IN_MONTH[month])
	return days


func _historical_treaties(state: Node, target: int) -> Dictionary:
	var kinds: Dictionary = {
		"a": "alliances", "v": "vassals", "u": "unions",
		"m": "royal_marriages", "g": "guarantees",
	}
	var treaties: Dictionary = {}
	for entry: Array in GameData.history_timeline.get("diplomacy", []):
		var start: int = int(entry[3])
		if start > target or target >= int(entry[4]) or not kinds.has(entry[0]):
			continue
		if not state.countries.has(entry[1]) or not state.countries.has(entry[2]):
			continue
		var kind: String = kinds[entry[0]]
		var items: Array = treaties.get_or_add(kind, [])
		items.append({
			"first": entry[1], "second": entry[2],
			"start_date": "%d.%d.%d" % [start / 10000, start / 100 % 100, start % 100],
		})
	return treaties


const HISTORICAL_CB: Dictionary = {
	"cb_dishonored_call": "Llamamiento desatendido", "cb_sphere_of_influence": "Esfera de influencia",
	"cb_border_war": "Conflicto fronterizo", "cb_claim_throne": "Reclamación del trono",
	"cb_conquest": "Conquista", "cb_trade_war": "Conflicto comercial", "cb_crusade": "Cruzada",
	"cb_restore_personal_union": "Restaurar la unión personal", "cb_core": "Reconquista",
	"cb_disloyal_vassal": "Vasallo desleal", "cb_liberation": "Liberación", "cb_insult": "Insulto",
	"cb_colonial": "Disputa colonial", "cb_loan_cancelled": "Préstamo impagado",
	"cb_nationalist": "Nacionalismo", "cb_defender_of_the_faith": "Defensa de la fe",
	"cb_vassalize_mission": "Vasallaje", "cb_primitives": "Expansión colonial",
	"cb_religious_conformance": "Unidad religiosa", "cb_fabricated_claims": "Reclamaciones falsas",
	"cb_defection": "Deserción", "cb_heretic": "Herejía", "cb_super_badboy": "Contención",
	"cb_warning": "Advertencia", "cb_hre_attacked": "Defensa del Imperio",
	"cb_imperial": "Autoridad imperial", "cb_offensive_call": "Llamamiento ofensivo",
}


func war_cause(war: Dictionary) -> String:
	var cb: String = str(war.get("cb", ""))
	if cb.is_empty() or cb.begins_with("cb_"):
		return HISTORICAL_CB.get(cb, "Histórica")
	return cb


func war_title(war: Dictionary) -> String:
	# Conservar el nombre y la clave históricos originales en la partida.
	var cb: String = str(war.get("cb", ""))
	if not cb.is_empty() and not cb.begins_with("cb_") and cb != "Histórica":
		return str(war.get("name", "Guerra"))
	return "Guerra entre %s y %s" % [
		GameData.country_name(str(war["attacker_leader"])), GameData.country_name(str(war["defender_leader"]))]


func _historical_wars(state: Node, target: int) -> Array:
	var active: Array = []
	for entry: Array in GameData.history_timeline.get("wars", []):
		if int(entry[2]) > target:
			continue
		var attackers: Array = []
		var defenders: Array = []
		for op: Array in entry[4]:
			if int(op[0]) > target:
				break
			var tag: String = str(op[2])
			if not state.countries.has(tag):
				continue
			var side: Array = attackers if str(op[1]).ends_with("a") else defenders
			if str(op[1]).begins_with("-"):
				side.erase(tag)
			elif tag not in side:
				side.append(tag)
		if not attackers.is_empty() and not defenders.is_empty():
			active.append({"name": entry[0], "cb": entry[1], "attackers": attackers, "defenders": defenders})
	return active


func init_diplomacy(state: Node) -> void:
	state.relations.clear()
	state.alliances.clear()
	state.royal_marriages.clear()
	state.royal_marriage_origins.clear()
	state.military_access.clear()
	state.vassals.clear()
	state.vassal_since.clear()
	state.personal_unions.clear()
	state.guarantees.clear()
	state.warnings.clear()
	state.truces.clear()
	state.insults.clear()
	state.trade_agreements.clear()
	state.trade_embargoes.clear()
	state.custom_cbs.clear()
	state.pending_ai_offers.clear()
	state.wars.clear()
	_next_war_id = 1
	_next_offer_id = 1

	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		c["diplomats"] = 3.0
		c["max_diplomats"] = 5.0
		c["yearly_diplomats"] = 2.0
		c["badboy"] = 0.0
		c["prestige"] = 0.0

	var dip_data: Dictionary = GameData.diplomacy_history if not GameData.diplomacy_history.is_empty() else GameData.diplomacy
	var initial_wars: Array = GameData.wars
	var target: int = state.scenario_date_int()
	if target != 13991014:
		dip_data = _historical_treaties(state, target)
		initial_wars = _historical_wars(state, target)
	for item in dip_data.get("alliances", []):
		var a := str(item.get("first", ""))
		var b := str(item.get("second", ""))
		if state.countries.has(a) and state.countries.has(b):
			state.alliances[pair_key(a, b)] = true
			set_relation(state, a, b, 75)
	for item in dip_data.get("vassals", []):
		var lord := str(item.get("first", ""))
		var vas := str(item.get("second", ""))
		if state.countries.has(lord) and state.countries.has(vas):
			state.vassals[vas] = lord
			state.vassal_since[vas] = _days_before_start(state, str(item.get("start_date", "1385.1.1")))
			set_relation(state, lord, vas, 100)
	for item in dip_data.get("unions", []):
		var senior := str(item.get("first", ""))
		var junior := str(item.get("second", ""))
		if state.countries.has(senior) and state.countries.has(junior):
			state.personal_unions[junior] = senior
			set_relation(state, senior, junior, 110)
	for item in dip_data.get("royal_marriages", []):
		var a := str(item.get("first", ""))
		var b := str(item.get("second", ""))
		if state.countries.has(a) and state.countries.has(b):
			var pk := pair_key(a, b)
			state.royal_marriages[pk] = true
			state.royal_marriage_origins[pk] = {"proposer": a, "monarch": ""}
			set_relation(state, a, b, max(get_relation(state, a, b), 60))
	for item in dip_data.get("guarantees", []):
		var a := str(item.get("first", ""))
		var b := str(item.get("second", ""))
		if state.countries.has(a) and state.countries.has(b):
			state.guarantees[dir_key(a, b)] = true
	for item in dip_data.get("trade_agreements", []):
		var a := str(item.get("first", ""))
		var b := str(item.get("second", ""))
		if state.countries.has(a) and state.countries.has(b):
			state.trade_agreements[pair_key(a, b)] = true
	for item in dip_data.get("truces", []):
		var a := str(item.get("first", ""))
		var b := str(item.get("second", ""))
		if state.countries.has(a) and state.countries.has(b):
			state.truces[pair_key(a, b)] = 365 * 2

	for w in initial_wars:
		var atks: Array = w.get("attackers", []).duplicate()
		var defs: Array = w.get("defenders", []).duplicate()
		if atks.is_empty() or defs.is_empty():
			continue
		var war := {
			"id": _next_war_id,
			"name": str(w.get("name", "Guerra")),
			"cb": "Histórica" if target == 13991014 else str(w["cb"]),
			"start_day": 0,
			"attacker_leader": str(atks[0]),
			"defender_leader": str(defs[0]),
			"attackers": atks,
			"defenders": defs,
			"battle_score": 0.0,
			"battles_log": [],
			"warscore": 0,
		}
		_next_war_id += 1
		state.wars.append(war)


func get_relation(state: Node, a: String, b: String) -> int:
	if a == b or a == "" or b == "":
		return 0
	var pk := pair_key(a, b)
	if state.relations.has(pk):
		return int(state.relations[pk])
	var ra := str(state.countries.get(a, {}).get("religion", GameData.countries.get(a, {}).get("religion", "")))
	var rb := str(state.countries.get(b, {}).get("religion", GameData.countries.get(b, {}).get("religion", "")))
	return 15 if (ra != "" and ra == rb) else -15


func set_relation(state: Node, a: String, b: String, val: int) -> void:
	if a == b or a == "" or b == "":
		return
	state.relations[pair_key(a, b)] = clampi(val, -200, 200)


func change_relation(state: Node, a: String, b: String, delta: int) -> int:
	var nv := clampi(get_relation(state, a, b) + delta, -200, 200)
	set_relation(state, a, b, nv)
	return nv


func _consume_diplomat(state: Node, tag: String) -> bool:
	if not state.countries.has(tag):
		return false
	var c: Dictionary = state.countries[tag]
	if float(c.get("diplomats", 0.0)) < 1.0:
		return false
	c["diplomats"] = maxf(0.0, float(c["diplomats"]) - 1.0)
	state.economy_updated.emit()
	return true


func are_allied(state: Node, a: String, b: String) -> bool:
	return state.alliances.has(pair_key(a, b))


func has_royal_marriage(state: Node, a: String, b: String) -> bool:
	return state.royal_marriages.has(pair_key(a, b))


func has_trade_agreement(state: Node, a: String, b: String) -> bool:
	return state.trade_agreements.has(pair_key(a, b))


func has_trade_embargo(state: Node, embargoer: String, target: String) -> bool:
	return state.trade_embargoes.has(dir_key(embargoer, target))


func has_military_access(state: Node, traveler: String, host: String) -> bool:
	if traveler == host:
		return true
	if str(state.vassals.get(traveler, "")) == host or str(state.vassals.get(host, "")) == traveler:
		return true
	if get_union_senior(state, traveler) == host or get_union_senior(state, host) == traveler:
		return true
	return state.military_access.has(dir_key(traveler, host))


func get_overlord(state: Node, tag: String) -> String:
	return str(state.vassals.get(tag, ""))


func get_vassals_of(state: Node, lord: String) -> Array[String]:
	var res: Array[String] = []
	for v in state.vassals:
		if str(state.vassals[v]) == lord:
			res.append(str(v))
	return res


func get_vassal_years(state: Node, vassal: String) -> float:
	if not state.vassals.has(vassal):
		return 0.0
	var start_d: int = int(state.vassal_since.get(vassal, 0))
	return float(GameClock.total_days - start_d) / 365.0


func get_union_senior(state: Node, tag: String) -> String:
	return str(state.personal_unions.get(tag, ""))


func get_union_juniors(state: Node, senior: String) -> Array[String]:
	var res: Array[String] = []
	for j in state.personal_unions:
		if str(state.personal_unions[j]) == senior:
			res.append(str(j))
	return res


func is_lesser_in_union(state: Node, tag: String) -> bool:
	return get_union_senior(state, tag) != ""


func is_senior_union_with(state: Node, senior: String, junior: String) -> bool:
	return get_union_senior(state, junior) == senior


func get_royal_marriages_of(state: Node, tag: String) -> Array[String]:
	var res: Array[String] = []
	for pk in state.royal_marriages:
		var parts := str(pk).split("|")
		if parts.size() == 2:
			if parts[0] == tag:
				res.append(parts[1])
			elif parts[1] == tag:
				res.append(parts[0])
	return res


func get_allies_of(state: Node, tag: String) -> Array[String]:
	var res: Array[String] = []
	for pk in state.alliances:
		var parts := str(pk).split("|")
		if parts.size() == 2:
			if parts[0] == tag:
				res.append(parts[1])
			elif parts[1] == tag:
				res.append(parts[0])
	return res


func get_guarantees_of(state: Node, tag: String) -> Array[String]:
	var res: Array[String] = []
	for dk in state.guarantees:
		var parts := str(dk).split(">")
		if parts.size() == 2 and parts[0] == tag:
			res.append(parts[1])
	return res


func get_warnings_of(state: Node, tag: String) -> Array[String]:
	var res: Array[String] = []
	for dk in state.warnings:
		var parts := str(dk).split(">")
		if parts.size() == 2 and parts[0] == tag:
			res.append(parts[1])
	return res


func has_truce(state: Node, a: String, b: String) -> bool:
	var pk := pair_key(a, b)
	if not state.truces.has(pk):
		return false
	return int(state.truces[pk]) > GameClock.total_days


func truce_days_left(state: Node, a: String, b: String) -> int:
	var pk := pair_key(a, b)
	if not state.truces.has(pk):
		return 0
	return maxi(0, int(state.truces[pk]) - GameClock.total_days)


func grant_casus_belli(state: Node, attacker: String, defender: String, reason: String, duration_days: int = 365) -> void:
	if attacker == "" or defender == "" or attacker == defender:
		return
	state.custom_cbs[dir_key(attacker, defender)] = {
		"reason": reason,
		"expire_day": GameClock.total_days + maxi(30, duration_days),
	}
	state.diplomacy_changed.emit()


func get_casus_belli(state: Node, attacker: String, defender: String) -> String:
	if attacker == "" or defender == "" or attacker == defender:
		return ""
	# 0. Guerra de independencia contra socio mayor/union o senor feudal
	var sen := get_union_senior(state, attacker)
	if sen != "" and (defender == sen or get_union_senior(state, defender) == sen):
		return "Guerra de Independencia"
	if get_overlord(state, attacker) == defender:
		return "Guerra de Independencia"
	# 1. CB explicito (eventos, advertencias, sucesion)
	var ck := dir_key(attacker, defender)
	if state.custom_cbs.has(ck):
		var cbd: Dictionary = state.custom_cbs[ck]
		if int(cbd.get("expire_day", 0)) > GameClock.total_days:
			return str(cbd.get("reason", "Casus Belli"))
		state.custom_cbs.erase(ck)
	# 2. Nucleos (cores) de attacker en territorio de defender
	for pid in state.countries.get(defender, {}).get("provinces", []):
		var cores: Array = state.provinces.get(int(pid), {}).get("cores", [])
		if attacker in cores:
			return "Reconquista de núcleo"
	# 3. Embargo comercial sufrido
	if has_trade_embargo(state, defender, attacker):
		return "Embargo comercial"
	# 4. Insulto diplomatico reciente
	var ik := dir_key(defender, attacker)
	if state.insults.has(ik) and int(state.insults[ik]) > GameClock.total_days:
		return "Insulto diplomático"
	return ""


# --- Gobierno, Monarquias y Sistema Dinastico ---

func get_country_government(state: Node, tag: String) -> String:
	var c: Dictionary = state.countries.get(tag, {})
	if c.has("government") and str(c["government"]) != "":
		return str(c["government"])
	return GameData.get_country_government(tag)


func allows_royal_marriage(state: Node, tag: String) -> bool:
	var gov_id := get_country_government(state, tag)
	var ginfo: Dictionary = GameData.get_government_info(gov_id)
	return bool(ginfo.get("royal_marriage", false))


func is_monarchy(state: Node, tag: String) -> bool:
	var gov_id := get_country_government(state, tag)
	var ginfo: Dictionary = GameData.get_government_info(gov_id)
	return bool(ginfo.get("monarchy", false))


func can_royal_marriage(state: Node, a: String, b: String) -> Dictionary:
	if a == "" or b == "" or a == b:
		return {"ok": false, "reason": "Objetivo inválido"}
	if not state.countries.has(a) or not state.countries.has(b):
		return {"ok": false, "reason": "País inexistente"}
	if state.are_at_war(a, b):
		return {"ok": false, "reason": "En guerra"}
	if has_royal_marriage(state, a, b):
		return {"ok": false, "reason": "Ya existe Matrimonio Real"}
	if is_lesser_in_union(state, a) or is_lesser_in_union(state, b):
		return {"ok": false, "reason": "Socio menor de Unión Personal"}
	if not allows_royal_marriage(state, a):
		return {"ok": false, "reason": "Tu gobierno no permite Matrimonio Real"}
	if not allows_royal_marriage(state, b):
		return {"ok": false, "reason": "Su gobierno no permite Matrimonio Real"}
	var ra := str(state.countries[a].get("religion", GameData.countries.get(a, {}).get("religion", "")))
	var rb := str(state.countries[b].get("religion", GameData.countries.get(b, {}).get("religion", "")))
	var ga := GameData.get_religion_group(ra)
	var gb := GameData.get_religion_group(rb)
	if ga != "" and gb != "" and ga != gb:
		return {"ok": false, "reason": "Grupos religiosos incompatibles"}
	return {"ok": true, "reason": "Compatible"}


func sync_union_monarch(state: Node, senior: String, junior: String) -> void:
	if state.authenticity_sys == null:
		return
	if state.authenticity_sys.monarchs.has(senior):
		var sm: Dictionary = (state.authenticity_sys.monarchs[senior] as Dictionary).duplicate(true)
		state.authenticity_sys.monarchs[junior] = sm


func sync_all_union_monarchs(state: Node) -> void:
	for j_v in state.personal_unions:
		var junior := str(j_v)
		var senior := str(state.personal_unions[junior])
		sync_union_monarch(state, senior, junior)


func create_personal_union(state: Node, senior: String, junior: String, announce: bool = true) -> bool:
	if senior == "" or junior == "" or senior == junior:
		return false
	if not state.countries.has(senior) or not state.countries.has(junior):
		return false
	if (state.countries[junior].get("provinces", []) as Array).is_empty():
		return false
	# Si junior ya era socio menor de otro, reemplazar
	state.personal_unions[junior] = senior
	state.vassals.erase(junior)
	state.vassal_since.erase(junior)
	state.alliances[pair_key(senior, junior)] = true
	if get_relation(state, senior, junior) < 60:
		set_relation(state, senior, junior, 80)
	sync_union_monarch(state, senior, junior)
	if announce and state.authenticity_sys != null:
		var sn := GameData.country_name(senior)
		var jn := GameData.country_name(junior)
		var cap := int(state.countries[junior].get("capital", -1))
		state.authenticity_sys.add_log(state, "dynastic", "¡Unión Personal! %s lidera ahora la corona de %s." % [sn, jn], cap)
		if state.is_player(senior) or state.is_player(junior):
			state.authenticity_sys.push_iconic_notice(state, "personal_union", "¡Unión Personal!",
					"%s y %s comparten ahora el mismo monarca bajo el liderazgo de %s." % [sn, jn, sn],
					cap, "tech_up")
	state.diplomacy_changed.emit()
	state.internal_changed.emit()
	return true


func break_personal_union(state: Node, junior: String, reason: String = "") -> bool:
	var senior := get_union_senior(state, junior)
	if senior == "":
		return false
	state.personal_unions.erase(junior)
	if state.authenticity_sys != null:
		# Nuevo monarca propio para el antiguo socio menor
		var heir_names := ["Erik", "Carlos", "Enrique", "Alfonso", "Federico", "Juan", "Luis", "Gustavo"]
		state.authenticity_sys.monarchs[junior] = {
			"name": "%s %s" % [heir_names[randi() % heir_names.size()], ["I", "II", "III"][randi() % 3]],
			"dynasty": "",
			"adm": randi_range(4, 7),
			"dip": randi_range(4, 7),
			"mil": randi_range(4, 7),
			"age": randi_range(20, 36),
			"regency": false,
			"regency_months": 0,
		}
		var sn := GameData.country_name(senior)
		var jn := GameData.country_name(junior)
		var cap := int(state.countries.get(junior, {}).get("capital", -1))
		var msg := "La Unión Personal entre %s y %s se ha disuelto%s." % [sn, jn, (" (" + reason + ")") if reason != "" else ""]
		state.authenticity_sys.add_log(state, "dynastic", msg, cap)
		if state.is_player(senior) or state.is_player(junior):
			state.authenticity_sys.push_iconic_notice(state, "union_broken", "Fin de Unión Personal", msg, cap, "event_popup")
	state.diplomacy_changed.emit()
	state.internal_changed.emit()
	return true


func inherit_country(state: Node, senior: String, junior: String, grant_cores: bool = true, is_diplo_annex: bool = false) -> Dictionary:
	if senior == "" or junior == "" or senior == junior:
		return {"ok": false, "reason": "Objetivo inválido"}
	if not state.countries.has(senior) or not state.countries.has(junior):
		return {"ok": false, "reason": "País inexistente"}

	var j_provs: Array = (state.countries[junior].get("provinces", []) as Array).duplicate()
	if j_provs.is_empty():
		return {"ok": false, "reason": "Sin provincias que heredar"}

	var cap_pid: int = int(state.countries[junior].get("capital", int(j_provs[0])))
	for pid_v in j_provs:
		var pid: int = int(pid_v)
		if not state.provinces.has(pid):
			continue
		if grant_cores:
			var cores: Array = state.provinces[pid].get("cores", [])
			if not (senior in cores):
				cores.append(senior)
				state.provinces[pid]["cores"] = cores
		_transfer_province_owner(state, pid, junior, senior)

	# Transferir ejercitos y flotas del pais heredado al socio mayor
	for aid_v in state.armies.keys():
		var a: Dictionary = state.armies[aid_v]
		if str(a.get("owner", "")) == junior:
			a["owner"] = senior
	for fid_v in state.fleets.keys():
		var fl: Dictionary = state.fleets[fid_v]
		if str(fl.get("owner", "")) == junior:
			fl["owner"] = senior

	# Limpiar pactos del pais desaparecido
	state.personal_unions.erase(junior)
	state.vassals.erase(junior)
	state.vassal_since.erase(junior)
	for pk_v in state.alliances.keys():
		if junior in str(pk_v).split("|"):
			state.alliances.erase(pk_v)
	for pk_v in state.royal_marriages.keys():
		if junior in str(pk_v).split("|"):
			state.royal_marriages.erase(pk_v)
			state.royal_marriage_origins.erase(pk_v)

	# Penalizacion clasica solo en anexión diplomática de vasallo (no en herencia directa de PU)
	if is_diplo_annex:
		state.countries[senior]["badboy"] = float(state.countries[senior].get("badboy", 0.0)) + float(j_provs.size())
		state.tech_sys.change_stability(state, senior, -1)
	else:
		state.countries[senior]["prestige"] = clampf(float(state.countries[senior].get("prestige", 0.0)) + 15.0, -100.0, 100.0)

	var sn := GameData.country_name(senior)
	var jn := GameData.country_name(junior)
	if state.authenticity_sys != null:
		var title := "Anexión Diplomática" if is_diplo_annex else "¡Herencia Dinástica!"
		var body := "%s ha integrado diplomáticamente a su vasallo %s (%d provincias)." % [sn, jn, j_provs.size()] if is_diplo_annex \
				else "%s ha heredado la corona de %s (%d provincias con núcleos legítimos)." % [sn, jn, j_provs.size()]
		state.authenticity_sys.add_log(state, "dynastic", body, cap_pid)
		if state.is_player(senior) or state.is_player(junior):
			state.authenticity_sys.push_iconic_notice(state, "inheritance", title, body, cap_pid, "tech_up")

	state.economy.recalculate_all(state)
	state.diplomacy_changed.emit()
	state.internal_changed.emit()
	state.armies_changed.emit()
	state.fleets_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "provinces_inherited": j_provs.size(), "cores_granted": grant_cores}


func resolve_dynastic_succession(state: Node, tag: String, was_regency: bool = false, force_mode: String = "", force_contenders: Array = []) -> Dictionary:
	var result := {
		"tag": tag,
		"outcome": "normal",
		"dissolved_marriages": [],
		"unions_broken": [],
		"unions_inherited": [],
		"new_union_senior": "",
		"succession_war": {},
	}
	if not state.countries.has(tag):
		return result

	# 1. Recoger socios de Matrimonio Real ANTES de disolver los originados por el monarca fallecido
	var rm_partners: Array[String] = get_royal_marriages_of(state, tag)
	var to_dissolve: Array[String] = []
	for pk_v in state.royal_marriages.keys():
		var pk := str(pk_v)
		var parts := pk.split("|")
		if parts.size() != 2 or (parts[0] != tag and parts[1] != tag):
			continue
		var orig: Dictionary = state.royal_marriage_origins.get(pk, {})
		var prop := str(orig.get("proposer", parts[0]))
		if prop == tag:
			to_dissolve.append(pk)
	for pk in to_dissolve:
		state.royal_marriages.erase(pk)
		state.royal_marriage_origins.erase(pk)
		var parts := pk.split("|")
		var other := parts[1] if parts[0] == tag else parts[0]
		(result["dissolved_marriages"] as Array).append(other)
		if state.authenticity_sys != null and (state.is_player(tag) or state.is_player(other)):
			state.authenticity_sys.add_log(state, "dynastic",
					"El Matrimonio Real entre %s y %s concluye tras el fallecimiento del monarca." % [
						GameData.country_name(tag), GameData.country_name(other)])

	# 2. Si el fallecido era socio MAYOR de una o mas Uniones Personales
	var juniors := get_union_juniors(state, tag)
	for junior in juniors:
		if not state.countries.has(junior):
			state.personal_unions.erase(junior)
			continue
		var rel := get_relation(state, tag, junior)
		var prest := float(state.countries[tag].get("prestige", 0.0))
		if force_mode == "inherit" or (force_mode == "" and rel >= 150 and prest >= 25.0 and randf() < 0.35):
			var inh := inherit_country(state, tag, junior, true, false)
			if bool(inh.get("ok", false)):
				(result["unions_inherited"] as Array).append(junior)
				result["outcome"] = "inheritance"
		elif force_mode == "break_union" or (force_mode == "" and rel < 0):
			break_personal_union(state, junior, "relaciones negativas al morir el soberano")
			(result["unions_broken"] as Array).append(junior)
			result["outcome"] = "union_broken"
		else:
			sync_union_monarch(state, tag, junior)

	# 3. Evaluacion de sucesion del propio trono de `tag` (si es monarquia independiente y tiene socios RM)
	var candidates: Array[Dictionary] = []
	for pt in rm_partners:
		if not state.countries.has(pt) or (state.countries[pt].get("provinces", []) as Array).is_empty():
			continue
		if is_lesser_in_union(state, pt) or state.are_at_war(tag, pt):
			continue
		var pr := float(state.countries[pt].get("prestige", 0.0))
		var rl := get_relation(state, tag, pt)
		var sz := (state.countries[pt].get("provinces", []) as Array).size()
		var sc := pr * 1.2 + float(rl) * 0.4 + float(sz) * 2.5
		candidates.append({"tag": pt, "score": sc, "prestige": pr, "relation": rl})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)

	var can_be_claimed: bool = is_monarchy(state, tag) and not is_lesser_in_union(state, tag) and not (state.countries[tag].get("provinces", []) as Array).is_empty()
	if can_be_claimed:
		# 3a. Guerra de Sucesion entre dos potencias rivales con Matrimonio Real
		var c1 := ""
		var c2 := ""
		if force_mode == "succession_war" and force_contenders.size() >= 2:
			c1 = str(force_contenders[0])
			c2 = str(force_contenders[1])
		elif candidates.size() >= 2:
			c1 = str(candidates[0]["tag"])
			c2 = str(candidates[1]["tag"])
		var trigger_sw := (force_mode == "succession_war" and c1 != "" and c2 != "") \
				or (force_mode == "" and was_regency and candidates.size() >= 2 \
				and float(candidates[0]["prestige"]) >= 15.0 and float(candidates[1]["prestige"]) >= 10.0 and randf() < 0.22)
		if trigger_sw and c1 != "" and c2 != "" and c1 != c2:
			create_personal_union(state, c1, tag, false)
			# Asegurar que no haya tregua bloqueando la crisis sucesoria
			state.truces.erase(pair_key(c1, c2))
			var wname := "Guerra de Sucesión de %s" % GameData.country_name(tag)
			var w_ok := declare_war(state, c2, c1, false, {
				"war_name": wname,
				"cb": "Guerra de Sucesión",
				"skip_stab_hit": true,
				"succession_target": tag,
			})
			result["outcome"] = "succession_war"
			result["new_union_senior"] = c1
			result["succession_war"] = {"claimant": c2, "defender": c1, "target": tag, "started": w_ok, "name": wname}
			if state.authenticity_sys != null:
				var cap := int(state.countries[tag].get("capital", -1))
				var msg := "¡Crisis dinástica en %s! %s disputa la Unión Personal de %s en la %s." % [
					GameData.country_name(tag), GameData.country_name(c2), GameData.country_name(c1), wname]
				state.authenticity_sys.add_log(state, "war", msg, cap)
				if state.is_player(tag) or state.is_player(c1) or state.is_player(c2):
					state.authenticity_sys.push_iconic_notice(state, "declare_war", "¡Guerra de Sucesión!", msg, cap, "declare_war")
		else:
			# 3b. Union Personal directa con el pretendiente principal
			var top_c := ""
			if force_mode == "personal_union":
				if not force_contenders.is_empty():
					top_c = str(force_contenders[0])
				elif not candidates.is_empty():
					top_c = str(candidates[0]["tag"])
			elif force_mode == "" and was_regency and not candidates.is_empty() \
					and float(candidates[0]["prestige"]) >= 15.0 and int(candidates[0]["relation"]) >= 50 and randf() < 0.28:
				top_c = str(candidates[0]["tag"])
			if top_c != "":
				create_personal_union(state, top_c, tag, true)
				result["outcome"] = "personal_union"
				result["new_union_senior"] = top_c

	state.diplomacy_changed.emit()
	return result


# --- Indicador transparente Paradox (Imposible / Muy improbable / Quizas / Probable / Muy probable) ---

func _country_mil_strength(state: Node, tag: String) -> float:
	var troops: float = float(state.ai_sys._country_troops(state, tag))
	var provs: int = (state.countries.get(tag, {}).get("provinces", []) as Array).size()
	return maxf(1.0, troops / 1000.0 + float(provs) * 1.5)


func _band_from_score(score: int, hard_impossible: bool = false, reason: String = "") -> Dictionary:
	if hard_impossible or score <= -45:
		return {"score": score, "band": "impossible", "label": "Imposible", "will_accept": false, "reason": reason if reason != "" else "Imposible"}
	if score <= -15:
		return {"score": score, "band": "very_unlikely", "label": "Muy improbable", "will_accept": false, "reason": reason if reason != "" else "Muy improbable"}
	if score < 15:
		return {"score": score, "band": "maybe", "label": "Quizás", "will_accept": score >= 0, "reason": reason if reason != "" else "Quizás"}
	if score < 45:
		return {"score": score, "band": "likely", "label": "Probable", "will_accept": true, "reason": reason if reason != "" else "Probable"}
	return {"score": score, "band": "very_likely", "label": "Muy probable", "will_accept": true, "reason": reason if reason != "" else "Muy probable"}


func evaluate_action_acceptance(state: Node, actor: String, target: String, action_id: String) -> Dictionary:
	if actor == "" or target == "" or actor == target or not state.countries.has(actor) or not state.countries.has(target):
		return _band_from_score(-100, true, "Objetivo inválido")

	var rel: int = get_relation(state, actor, target)
	var prest: float = float(state.countries[actor].get("prestige", 0.0))
	var bb: float = float(state.countries[actor].get("badboy", 0.0))
	var mil_a: float = _country_mil_strength(state, actor)
	var mil_t: float = _country_mil_strength(state, target)
	var mil_ratio: float = mil_a / maxf(1.0, mil_t)
	var same_rel: bool = str(state.countries[actor].get("religion", "")) == str(state.countries[target].get("religion", ""))
	var trust_bonus: int = 0
	if are_allied(state, actor, target):
		trust_bonus += 22
	if has_royal_marriage(state, actor, target):
		trust_bonus += 15
	if state.guarantees.has(dir_key(actor, target)):
		trust_bonus += 10
	if same_rel:
		trust_bonus += 10
	else:
		trust_bonus -= 18

	var base_score: int = int(round(float(rel) * 0.45 + prest * 0.30 - bb * 2.4 + float(trust_bonus)))

	match action_id:
		"royal_marriage":
			var chk := can_royal_marriage(state, actor, target)
			if not bool(chk["ok"]):
				return _band_from_score(-100, true, str(chk["reason"]))
			var sc: int = base_score + 18 + (8 if mil_ratio >= 0.8 else -5)
			return _band_from_score(sc)

		"alliance":
			if state.are_at_war(actor, target) or are_allied(state, actor, target):
				return _band_from_score(-100, true, "No disponible")
			if is_lesser_in_union(state, actor) or is_lesser_in_union(state, target):
				return _band_from_score(-100, true, "Unión Personal activa")
			var ally_pen: int = maxi(0, get_allies_of(state, target).size() - 2) * 14
			var sc: int = base_score + 18 + clampi(int(round((mil_ratio - 0.7) * 18.0)), -15, 25) - ally_pen
			return _band_from_score(sc)

		"ask_access":
			if state.are_at_war(actor, target) or has_military_access(state, actor, target):
				return _band_from_score(-100, true, "No disponible")
			var sc: int = base_score + 24
			return _band_from_score(sc)

		"vassalize":
			if state.are_at_war(actor, target) or not get_wars_of(state, actor).is_empty() or not get_wars_of(state, target).is_empty():
				return _band_from_score(-100, true, "Ambos deben estar en paz")
			if state.vassals.has(target) or is_lesser_in_union(state, target):
				return _band_from_score(-100, true, "Ya es súbdito")
			if not are_allied(state, actor, target):
				return _band_from_score(-100, true, "Requiere alianza activa")
			if rel < 190:
				return _band_from_score(-100, true, "Requiere relación ≥ +190")
			var t_provs: int = (state.countries[target].get("provinces", []) as Array).size()
			var a_provs: int = (state.countries[actor].get("provinces", []) as Array).size()
			if t_provs > 4 or a_provs <= t_provs:
				return _band_from_score(-80, true, "País demasiado grande para vasallizar")
			var sc: int = int(round((float(rel) - 170.0) * 1.1 + prest * 0.4 - bb * 3.0 + (mil_ratio - 1.5) * 16.0))
			return _band_from_score(sc)

		"diplomatic_annex":
			if get_overlord(state, target) != actor:
				return _band_from_score(-100, true, "No es tu vasallo")
			if not get_wars_of(state, actor).is_empty() or not get_wars_of(state, target).is_empty():
				return _band_from_score(-100, true, "Requiere paz absoluta")
			var yrs: float = get_vassal_years(state, target)
			if yrs < 10.0:
				return _band_from_score(-100, true, "Requiere 10 años de vasallaje (%.1f)" % yrs)
			if rel < 190:
				return _band_from_score(-100, true, "Requiere relación ≥ +190")
			var sc: int = int(round(20.0 + (yrs - 10.0) * 3.0 + prest * 0.45 - bb * 3.2 + (mil_ratio - 1.2) * 14.0))
			return _band_from_score(sc)

		"trade_agreement":
			if state.are_at_war(actor, target) or has_trade_agreement(state, actor, target):
				return _band_from_score(-100, true, "No disponible")
			var sc: int = base_score + 16
			return _band_from_score(sc)

		_:
			return _band_from_score(base_score)


# --- Acciones diplomaticas completas del juego base ---

func _newsworthy(state: Node, a: String, b: String) -> bool:
	for tag: String in [a, b]:
		if state.is_player(tag) or tag == state.authenticity_sys.hre_emperor \
				or state.countries.get(tag, {}).get("provinces", []).size() >= 8:
			return true
	return false


func offer_alliance(state: Node, a: String, b: String, require_diplomat: bool = true) -> Dictionary:
	if a == b or are_allied(state, a, b) or state.are_at_war(a, b):
		return {"ok": false, "reason": "No disponible"}
	if require_diplomat and not _consume_diplomat(state, a):
		return {"ok": false, "reason": "Sin diplomáticos"}
	var ev := evaluate_action_acceptance(state, a, b, "alliance")
	if bool(ev["will_accept"]):
		state.alliances[pair_key(a, b)] = true
		change_relation(state, a, b, 25)
		if state.authenticity_sys != null and _newsworthy(state, a, b):
			state.authenticity_sys.add_log(state, "diplomacy", "%s y %s firmaron una alianza militar." % [
				GameData.country_name(a), GameData.country_name(b)], int(state.countries[b].get("capital", -1)))
		state.diplomacy_changed.emit()
		return {"ok": true, "reason": "Alianza aceptada (%s)" % str(ev["label"]), "acceptance": ev}
	return {"ok": false, "reason": "Rechazada (%s)" % str(ev["label"]), "acceptance": ev}


func break_alliance(state: Node, a: String, b: String, require_diplomat: bool = true) -> bool:
	if not are_allied(state, a, b):
		return false
	if require_diplomat and not _consume_diplomat(state, a):
		return false
	state.alliances.erase(pair_key(a, b))
	change_relation(state, a, b, -50)
	record_betrayal(state, b, a, 1825)
	state.diplomacy_changed.emit()
	return true


func offer_royal_marriage(state: Node, a: String, b: String, require_diplomat: bool = true) -> Dictionary:
	var chk := can_royal_marriage(state, a, b)
	if not bool(chk["ok"]):
		return {"ok": false, "reason": str(chk["reason"])}
	if require_diplomat and not _consume_diplomat(state, a):
		return {"ok": false, "reason": "Sin diplomáticos"}
	var ev := evaluate_action_acceptance(state, a, b, "royal_marriage")
	if bool(ev["will_accept"]):
		var pk := pair_key(a, b)
		state.royal_marriages[pk] = true
		var mname := ""
		if state.authenticity_sys != null and state.authenticity_sys.monarchs.has(a):
			mname = str(state.authenticity_sys.monarchs[a].get("name", ""))
		state.royal_marriage_origins[pk] = {"proposer": a, "monarch": mname}
		change_relation(state, a, b, 20)
		if state.authenticity_sys != null and _newsworthy(state, a, b):
			state.authenticity_sys.add_log(state, "dynastic", "%s y %s acordaron un matrimonio real." % [
				GameData.country_name(a), GameData.country_name(b)], int(state.countries[b].get("capital", -1)))
		state.diplomacy_changed.emit()
		return {"ok": true, "reason": "Matrimonio Real acordado (%s)" % str(ev["label"]), "acceptance": ev}
	return {"ok": false, "reason": "Rechazado (%s)" % str(ev["label"]), "acceptance": ev}


func break_royal_marriage(state: Node, a: String, b: String, require_diplomat: bool = true) -> Dictionary:
	var pk := pair_key(a, b)
	if not state.royal_marriages.has(pk):
		return {"ok": false, "reason": "No existe Matrimonio Real"}
	if require_diplomat and not _consume_diplomat(state, a):
		return {"ok": false, "reason": "Sin diplomáticos"}
	state.royal_marriages.erase(pk)
	state.royal_marriage_origins.erase(pk)
	change_relation(state, a, b, -50)
	record_betrayal(state, b, a, 1825)
	state.tech_sys.change_stability(state, a, -1)
	if state.authenticity_sys != null and (state.is_player(a) or state.is_player(b)):
		state.authenticity_sys.add_log(state, "dynastic", "%s ha roto su Matrimonio Real con %s (-1 Estabilidad)." % [
			GameData.country_name(a), GameData.country_name(b)])
	state.diplomacy_changed.emit()
	state.internal_changed.emit()
	return {"ok": true, "reason": "Matrimonio Real roto (-1 Estabilidad)"}


func request_military_access(state: Node, traveler: String, host: String, require_diplomat: bool = true) -> Dictionary:
	if traveler == host or has_military_access(state, traveler, host) or state.are_at_war(traveler, host):
		return {"ok": false, "reason": "No disponible"}
	if require_diplomat and not _consume_diplomat(state, traveler):
		return {"ok": false, "reason": "Sin diplomáticos"}
	var ev := evaluate_action_acceptance(state, traveler, host, "ask_access")
	if bool(ev["will_accept"]):
		state.military_access[dir_key(traveler, host)] = true
		change_relation(state, traveler, host, 10)
		state.diplomacy_changed.emit()
		return {"ok": true, "reason": "Acceso militar concedido (%s)" % str(ev["label"]), "acceptance": ev}
	return {"ok": false, "reason": "Acceso rechazado (%s)" % str(ev["label"]), "acceptance": ev}


func grant_military_access(state: Node, host: String, traveler: String, require_diplomat: bool = true) -> bool:
	if host == traveler or has_military_access(state, traveler, host) or state.are_at_war(host, traveler):
		return false
	if require_diplomat and not _consume_diplomat(state, host):
		return false
	state.military_access[dir_key(traveler, host)] = true
	change_relation(state, host, traveler, 15)
	state.diplomacy_changed.emit()
	return true


func cancel_military_access(state: Node, traveler: String, host: String, require_diplomat: bool = true) -> bool:
	var dk := dir_key(traveler, host)
	if not state.military_access.has(dk):
		return false
	if require_diplomat and not _consume_diplomat(state, traveler):
		return false
	state.military_access.erase(dk)
	change_relation(state, traveler, host, -15)
	state.diplomacy_changed.emit()
	return true


func offer_vassalization(state: Node, lord: String, target: String, require_diplomat: bool = true) -> Dictionary:
	var ev := evaluate_action_acceptance(state, lord, target, "vassalize")
	if not bool(ev["will_accept"]):
		return {"ok": false, "reason": str(ev["reason"]), "acceptance": ev}
	if require_diplomat and not _consume_diplomat(state, lord):
		return {"ok": false, "reason": "Sin diplomáticos"}
	state.vassals[target] = lord
	state.vassal_since[target] = GameClock.total_days
	change_relation(state, lord, target, 25)
	state.economy.recalculate_all(state)
	if state.authenticity_sys != null:
		state.authenticity_sys.add_log(state, "diplomacy", "%s se convierte en vasallo de %s." % [
			GameData.country_name(target), GameData.country_name(lord)], int(state.countries[target].get("capital", -1)))
	state.diplomacy_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "reason": "Vasallización aceptada (%s)" % str(ev["label"]), "acceptance": ev}


func diplomatic_annex(state: Node, lord: String, vassal: String, require_diplomat: bool = true) -> Dictionary:
	var ev := evaluate_action_acceptance(state, lord, vassal, "diplomatic_annex")
	if not bool(ev["will_accept"]):
		return {"ok": false, "reason": str(ev["reason"]), "acceptance": ev}
	if require_diplomat and not _consume_diplomat(state, lord):
		return {"ok": false, "reason": "Sin diplomáticos"}
	var res := inherit_country(state, lord, vassal, false, true)
	res["acceptance"] = ev
	if bool(res.get("ok", false)):
		res["reason"] = "Anexión diplomática completada (%d prov.)" % int(res.get("provinces_inherited", 0))
	return res


func cancel_vassalization(state: Node, lord: String, vassal: String, require_diplomat: bool = true) -> bool:
	if get_overlord(state, vassal) != lord:
		return false
	if require_diplomat and not _consume_diplomat(state, lord):
		return false
	state.vassals.erase(vassal)
	state.vassal_since.erase(vassal)
	change_relation(state, lord, vassal, -50)
	state.economy.recalculate_all(state)
	state.diplomacy_changed.emit()
	state.economy_updated.emit()
	return true


func send_gift(state: Node, sender: String, target: String, require_diplomat: bool = true) -> Dictionary:
	if sender == target or not state.countries.has(sender) or not state.countries.has(target):
		return {"ok": false, "reason": "Objetivo inválido"}
	var cost := float(_dip_def("gift_cost_base", 25.0))
	if not state.can_afford(sender, cost):
		return {"ok": false, "reason": "Sin tesoro"}
	if require_diplomat and not _consume_diplomat(state, sender):
		return {"ok": false, "reason": "Sin diplomáticos"}
	state.spend(sender, cost) # Gratis para jugador (∞), real para IA
	var gain := 35
	change_relation(state, sender, target, gain)
	state.diplomacy_changed.emit()
	state.economy_updated.emit()
	return {"ok": true, "gain": gain, "cost": cost}


func send_insult(state: Node, sender: String, target: String, require_diplomat: bool = true) -> bool:
	if sender == target:
		return false
	if require_diplomat and not _consume_diplomat(state, sender):
		return false
	change_relation(state, sender, target, -50)
	state.insults[dir_key(sender, target)] = GameClock.total_days + 365
	state.diplomacy_changed.emit()
	return true


func guarantee_independence(state: Node, guarantor: String, target: String, require_diplomat: bool = true) -> bool:
	var dk := dir_key(guarantor, target)
	if guarantor == target or state.guarantees.has(dk):
		return false
	if require_diplomat and not _consume_diplomat(state, guarantor):
		return false
	state.guarantees[dk] = true
	change_relation(state, guarantor, target, 10)
	state.diplomacy_changed.emit()
	return true


func send_warning(state: Node, warner: String, target: String, require_diplomat: bool = true) -> bool:
	var dk := dir_key(warner, target)
	if warner == target or state.warnings.has(dk):
		return false
	if require_diplomat and not _consume_diplomat(state, warner):
		return false
	state.warnings[dk] = true
	change_relation(state, warner, target, -15)
	state.diplomacy_changed.emit()
	return true


func propose_trade_agreement(state: Node, a: String, b: String, require_diplomat: bool = true) -> Dictionary:
	var ev := evaluate_action_acceptance(state, a, b, "trade_agreement")
	if not bool(ev["will_accept"]):
		return {"ok": false, "reason": "Rechazado (%s)" % str(ev["label"]), "acceptance": ev}
	if require_diplomat and not _consume_diplomat(state, a):
		return {"ok": false, "reason": "Sin diplomáticos"}
	state.trade_agreements[pair_key(a, b)] = true
	change_relation(state, a, b, 15)
	state.diplomacy_changed.emit()
	state.trade_changed.emit()
	return {"ok": true, "reason": "Acuerdo comercial firmado (%s)" % str(ev["label"]), "acceptance": ev}


func cancel_trade_agreement(state: Node, a: String, b: String, require_diplomat: bool = true) -> bool:
	var pk := pair_key(a, b)
	if not state.trade_agreements.has(pk):
		return false
	if require_diplomat and not _consume_diplomat(state, a):
		return false
	state.trade_agreements.erase(pk)
	change_relation(state, a, b, -20)
	state.diplomacy_changed.emit()
	state.trade_changed.emit()
	return true


func trade_embargo(state: Node, embargoer: String, target: String, require_diplomat: bool = true) -> Dictionary:
	var dk := dir_key(embargoer, target)
	if embargoer == target or state.trade_embargoes.has(dk):
		return {"ok": false, "reason": "Embargo ya activo"}
	if require_diplomat and not _consume_diplomat(state, embargoer):
		return {"ok": false, "reason": "Sin diplomáticos"}
	state.trade_embargoes[dk] = true
	state.trade_agreements.erase(pair_key(embargoer, target))
	change_relation(state, embargoer, target, -35)
	grant_casus_belli(state, target, embargoer, "Embargo comercial", 730)
	state.diplomacy_changed.emit()
	state.trade_changed.emit()
	return {"ok": true, "reason": "Embargo comercial impuesto"}


func lift_trade_embargo(state: Node, embargoer: String, target: String, require_diplomat: bool = true) -> bool:
	var dk := dir_key(embargoer, target)
	if not state.trade_embargoes.has(dk):
		return false
	if require_diplomat and not _consume_diplomat(state, embargoer):
		return false
	state.trade_embargoes.erase(dk)
	change_relation(state, embargoer, target, 15)
	state.diplomacy_changed.emit()
	state.trade_changed.emit()
	return true


# --- Guerras, Vista Previa de Confirmacion, Llamado a Aliados y Warscore ---

func get_war_between(state: Node, a: String, b: String) -> Dictionary:
	for w in state.wars:
		var atks: Array = w.get("attackers", [])
		var defs: Array = w.get("defenders", [])
		if (a in atks and b in defs) or (b in atks and a in defs):
			return w
	return {}


func get_wars_of(state: Node, tag: String) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for w in state.wars:
		if tag in (w.get("attackers", []) as Array) or tag in (w.get("defenders", []) as Array):
			res.append(w)
	return res


func preview_declare_war(state: Node, attacker: String, defender: String) -> Dictionary:
	var out := {
		"can_declare": false,
		"blocker": "",
		"cb": "",
		"is_independence_war": false,
		"stability_penalties": [],
		"total_stability_hit": 0,
		"attacker_allies": [],
		"defender_allies": [],
		"breaks_marriage": false,
		"breaks_access": false,
	}
	if attacker == "" or defender == "" or attacker == defender:
		out["blocker"] = "Objetivo inválido"
		return out
	if not state.countries.has(attacker) or not state.countries.has(defender):
		out["blocker"] = "País inexistente"
		return out
	if state.are_at_war(attacker, defender):
		out["blocker"] = "Ya estáis en guerra"
		return out
	if has_truce(state, attacker, defender):
		out["blocker"] = "Tregua activa (%d días)" % truce_days_left(state, attacker, defender)
		return out

	# Regla PU: un socio menor NO puede declarar guerras externas (solo guerra de independencia contra su socio mayor o co-junior)
	var atk_sen := get_union_senior(state, attacker)
	var is_indep: bool = false
	if atk_sen != "":
		if defender == atk_sen or get_union_senior(state, defender) == atk_sen:
			is_indep = true
		else:
			out["blocker"] = "Socio menor en Unión Personal con %s: no puede declarar guerras externas" % GameData.country_name(atk_sen)
			return out
	if get_overlord(state, attacker) == defender:
		is_indep = true

	var cb := get_casus_belli(state, attacker, defender)
	var pens: Array = []
	var total_hit: int = 0
	if cb == "":
		pens.append({"label": "Sin Casus Belli", "delta": -2})
		total_hit -= 2
	var ra := str(state.countries[attacker].get("religion", GameData.countries.get(attacker, {}).get("religion", "")))
	var rb := str(state.countries[defender].get("religion", GameData.countries.get(defender, {}).get("religion", "")))
	if ra != "" and ra == rb:
		pens.append({"label": "Misma religión (%s)" % GameData.religion_name(ra), "delta": -1})
		total_hit -= 1
	if has_royal_marriage(state, attacker, defender):
		pens.append({"label": "Matrimonio Real", "delta": -1})
		total_hit -= 1
		out["breaks_marriage"] = true
	if state.military_access.has(dir_key(attacker, defender)):
		pens.append({"label": "Acceso militar activo", "delta": -5})
		total_hit -= 5
		out["breaks_access"] = true

	# Calcular aliados que entraran en cada bando
	var def_allies: Array[String] = []
	var atk_allies: Array[String] = []

	for ally in get_allies_of(state, defender):
		if ally != attacker and not (ally in def_allies):
			def_allies.append(ally)
	for vas in get_vassals_of(state, defender):
		if vas != attacker and not (vas in def_allies):
			def_allies.append(vas)
	var def_lord := get_overlord(state, defender)
	if def_lord != "" and def_lord != attacker and not (def_lord in def_allies):
		def_allies.append(def_lord)
	var def_sen := get_union_senior(state, defender)
	if def_sen != "" and def_sen != attacker and not (def_sen in def_allies):
		def_allies.append(def_sen)
	for jun in get_union_juniors(state, defender):
		if jun != attacker and not (jun in def_allies):
			def_allies.append(jun)
	for dk in state.guarantees:
		var parts := str(dk).split(">")
		if parts.size() == 2 and parts[1] == defender and parts[0] != attacker and not (parts[0] in def_allies):
			def_allies.append(parts[0])
	for dk in state.warnings:
		var parts := str(dk).split(">")
		if parts.size() == 2 and parts[1] == attacker and parts[0] != defender and not (parts[0] in def_allies):
			def_allies.append(parts[0])

	for ally in get_allies_of(state, attacker):
		if ally != defender and not (ally in def_allies) and not (ally in atk_allies):
			atk_allies.append(ally)
	for vas in get_vassals_of(state, attacker):
		if vas != defender and not (vas in def_allies) and not (vas in atk_allies):
			atk_allies.append(vas)
	for jun in get_union_juniors(state, attacker):
		if jun != defender and not (jun in def_allies) and not (jun in atk_allies):
			atk_allies.append(jun)

	out["can_declare"] = true
	out["cb"] = cb
	out["is_independence_war"] = is_indep
	out["stability_penalties"] = pens
	out["total_stability_hit"] = total_hit
	out["attacker_allies"] = atk_allies
	out["defender_allies"] = def_allies
	return out


func declare_war(state: Node, attacker: String, defender: String, require_diplomat: bool = false, opts: Dictionary = {}) -> bool:
	var prev := preview_declare_war(state, attacker, defender)
	if not bool(prev["can_declare"]):
		return false
	if require_diplomat and not _consume_diplomat(state, attacker):
		return false

	# Si era guerra de independencia de PU o vasallaje, romper el vinculo
	if bool(prev["is_independence_war"]):
		if is_lesser_in_union(state, attacker):
			break_personal_union(state, attacker, "guerra de independencia")
		if get_overlord(state, attacker) == defender:
			state.vassals.erase(attacker)
			state.vassal_since.erase(attacker)

	# Romper alianzas, matrimonio real y acceso mutuos
	var pk := pair_key(attacker, defender)
	state.alliances.erase(pk)
	if state.royal_marriages.has(pk):
		state.royal_marriages.erase(pk)
		state.royal_marriage_origins.erase(pk)
	state.military_access.erase(dir_key(attacker, defender))
	state.military_access.erase(dir_key(defender, attacker))

	var cb := str(opts.get("cb", prev["cb"]))
	if cb == "":
		state.countries[attacker]["badboy"] = float(state.countries[attacker].get("badboy", 0.0)) + 2.0

	# Aplicar penalizaciones reales de estabilidad (sin CB, misma religion, Matrimonio Real, acceso)
	if not bool(opts.get("skip_stab_hit", false)):
		var stab_hit: int = int(prev["total_stability_hit"])
		if stab_hit < 0:
			state.tech_sys.change_stability(state, attacker, stab_hit)

	# Otorgar CB a quienes advirtieron al atacante
	for dk in state.warnings:
		var parts := str(dk).split(">")
		if parts.size() == 2 and parts[1] == attacker and parts[0] != defender:
			grant_casus_belli(state, parts[0], attacker, "Advertencia violada", 730)

	var atks: Array = [attacker]
	var defs: Array = [defender]
	for da in prev["defender_allies"]:
		if _needs_player_call(state, defender, da):
			continue
		if not (da in defs) and not (da in atks):
			defs.append(da)
	for aa in prev["attacker_allies"]:
		if _needs_player_call(state, attacker, aa):
			continue
		if not (aa in defs) and not (aa in atks):
			atks.append(aa)

	change_relation(state, attacker, defender, -100)
	var default_wname := "Guerra %s-%s" % [GameData.country_name(attacker), GameData.country_name(defender)]
	var war := {
		"id": _next_war_id,
		"name": str(opts.get("war_name", default_wname)),
		"cb": cb if cb != "" else "Sin Casus Belli",
		"start_day": GameClock.total_days,
		"attacker_leader": attacker,
		"defender_leader": defender,
		"attackers": atks,
		"defenders": defs,
		"battle_score": 0.0,
		"battles_log": [],
		"warscore": 0,
		"succession_target": str(opts.get("succession_target", "")),
	}
	_next_war_id += 1
	state.wars.append(war)
	for participant: String in atks + defs:
		if not state.is_player(participant) and state.countries.has(participant):
			state.ai_sys._update_ai_maintenance(state, participant, state.countries[participant], true, false, false)
	for leader: String in [defender, attacker]:
		if not state.is_player(leader) and are_allied(state, leader, state.player_tag):
			if call_player_ally(state, leader, war):
				break
	recalc_warscore(state, war)
	if state.authenticity_sys != null:
		var atk_n := GameData.country_name(attacker)
		var def_n := GameData.country_name(defender)
		var cap_pid := int(state.countries.get(defender, {}).get("capital", -1))
		if state.is_player(attacker) or state.is_player(defender):
			state.authenticity_sys.add_log(state, "war", "¡Declaración de guerra! %s ataca a %s (%s)." % [atk_n, def_n, str(war["cb"])], cap_pid)
			state.authenticity_sys.push_iconic_notice(state, "declare_war", "¡Declaración de Guerra!",
					"%s ha declarado la guerra a %s (%s)." % [atk_n, def_n, str(war["cb"])],
					cap_pid, "declare_war")
		else:
			state.authenticity_sys.add_log(state, "war", "%s declaró la guerra a %s." % [atk_n, def_n], cap_pid)
	state.wars_changed.emit()
	state.diplomacy_changed.emit()
	state.internal_changed.emit()
	state.combat_sys.check_all_after_war(state)
	if not bool(opts.get("skip_stab_hit", false)):
		state.event_sys.trigger_on_action(state, "on_war_declared", attacker)
		if state.is_player(attacker) and state.is_ironman():
			state.save_sys.save_game(state, state.ironman_slot)
	return true


func record_battle(state: Node, winner_tag: String, loser_tag: String, weight: float, label: String = "") -> void:
	var war := get_war_between(state, winner_tag, loser_tag)
	if war.is_empty():
		return
	var sign_dir := 1.0 if winner_tag in (war["attackers"] as Array) else -1.0
	war["battle_score"] = clampf(float(war.get("battle_score", 0.0)) + sign_dir * clampf(weight, 2.0, 12.0), -40.0, 40.0)
	var log_arr: Array = war.get("battles_log", [])
	log_arr.append({"winner": winner_tag, "loser": loser_tag, "delta": sign_dir * weight, "label": label})
	war["battles_log"] = log_arr
	recalc_warscore(state, war)
	state.wars_changed.emit()


func recalc_warscore(state: Node, war: Dictionary) -> int:
	var atks: Array = war["attackers"]
	var defs: Array = war["defenders"]

	var def_total_val := 0.0
	var def_occ_val := 0.0
	var def_provs_total := 0
	var def_provs_occ := 0
	for dtag in defs:
		var c: Dictionary = state.countries.get(dtag, {})
		var cap := int(c.get("capital", 0))
		for pid in c.get("provinces", []):
			var ipid := int(pid)
			var pst: Dictionary = state.provinces.get(ipid, {})
			var w := maxf(2.0, float(pst.get("base_tax", 1.0)) * 2.0) + (15.0 if ipid == cap else 0.0)
			def_total_val += w
			def_provs_total += 1
			if str(pst.get("controller", dtag)) in atks:
				def_occ_val += w
				def_provs_occ += 1

	var atk_total_val := 0.0
	var atk_occ_val := 0.0
	var atk_provs_total := 0
	var atk_provs_occ := 0
	for atag in atks:
		var c: Dictionary = state.countries.get(atag, {})
		var cap := int(c.get("capital", 0))
		for pid in c.get("provinces", []):
			var ipid := int(pid)
			var pst: Dictionary = state.provinces.get(ipid, {})
			var w := maxf(2.0, float(pst.get("base_tax", 1.0)) * 2.0) + (15.0 if ipid == cap else 0.0)
			atk_total_val += w
			atk_provs_total += 1
			if str(pst.get("controller", atag)) in defs:
				atk_occ_val += w
				atk_provs_occ += 1

	if def_provs_total > 0 and def_provs_occ == def_provs_total:
		war["warscore"] = 100
		return 100
	if atk_provs_total > 0 and atk_provs_occ == atk_provs_total:
		war["warscore"] = -100
		return -100

	var occ_score := 0.0
	if def_total_val > 0.0:
		occ_score += (def_occ_val / def_total_val) * 85.0
	if atk_total_val > 0.0:
		occ_score -= (atk_occ_val / atk_total_val) * 85.0

	var blk := 0.0
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		if int(fl["docked_province"]) > 0 or int(fl["ship_count"]) <= 0:
			continue
		var fown := str(fl["owner"])
		var spid := int(fl["province_id"])
		if fown in atks:
			for lnb in GameData.get_land_neighbors(spid):
				if str(state.provinces.get(lnb, {}).get("controller", "")) in defs:
					blk += 2.0
		elif fown in defs:
			for lnb in GameData.get_land_neighbors(spid):
				if str(state.provinces.get(lnb, {}).get("controller", "")) in atks:
					blk -= 2.0
	blk = clampf(blk, -25.0, 25.0)

	var ws := clampi(int(round(float(war.get("battle_score", 0.0)) + occ_score + blk)), -100, 100)
	war["warscore"] = ws
	return ws


func recalc_all_warscores(state: Node) -> void:
	for w in state.wars:
		recalc_warscore(state, w)


func get_warscore_for(war: Dictionary, tag: String) -> int:
	var ws := int(war.get("warscore", 0))
	return ws if tag in (war["attackers"] as Array) else -ws


# --- Negociacion de Tratados de Paz ---

func province_peace_cost(state: Node, pid: int) -> int:
	var pst: Dictionary = state.provinces.get(pid, {})
	var own := str(pst.get("owner", ""))
	var cap := int(state.countries.get(own, {}).get("capital", 0))
	var base := clampi(int(round(8.0 + float(pst.get("base_tax", 1.0)) * 2.0)), 8, 36)
	if pid == cap:
		base += 10
	return base


func get_occupied_enemy_provinces(state: Node, war: Dictionary, for_tag: String) -> Array[int]:
	var is_atk := for_tag in (war["attackers"] as Array)
	var allies: Array = war["attackers"] if is_atk else war["defenders"]
	var enemies: Array = war["defenders"] if is_atk else war["attackers"]
	var res: Array[int] = []
	for etag in enemies:
		for pid in state.countries.get(etag, {}).get("provinces", []):
			var ipid := int(pid)
			if str(state.provinces.get(ipid, {}).get("controller", etag)) in allies:
				res.append(ipid)
	return res


func calc_peace_cost(state: Node, war: Dictionary, proposer: String, terms: Dictionary) -> int:
	if bool(terms.get("white_peace", false)):
		return 0
	var is_atk := proposer in (war["attackers"] as Array)
	var enemy_leader := str(war["defender_leader"] if is_atk else war["attacker_leader"])
	var cost := 0
	for pid in terms.get("demand_provinces", []):
		cost += province_peace_cost(state, int(pid))
	if bool(terms.get("force_vassalize", false)):
		var vcost := 0
		for pid in state.countries.get(enemy_leader, {}).get("provinces", []):
			vcost += province_peace_cost(state, int(pid))
		cost += clampi(vcost, 15, 90)
	if bool(terms.get("force_union", false)):
		cost += 60
	for _v in terms.get("release_vassals", []):
		cost += int(_dip_def("peace_cost_release_vassal", 5)) + 10
	if bool(terms.get("annul_treaties", false)):
		cost += int(_dip_def("peace_cost_annul", 10))
	var ducats := int(terms.get("demand_ducats", 0))
	if ducats > 0:
		cost += maxi(1, int(ceil(float(ducats) / float(_dip_def("gold_step_ducats", 25.0)))))
	var offer_ducats := int(terms.get("offer_ducats", 0))
	if offer_ducats > 0:
		cost -= maxi(1, int(ceil(float(offer_ducats) / float(_dip_def("gold_step_ducats", 25.0)))))
	return cost


func will_ai_accept_peace(state: Node, war: Dictionary, proposer: String, terms: Dictionary) -> Dictionary:
	recalc_warscore(state, war)
	var ws := get_warscore_for(war, proposer)
	var cost := calc_peace_cost(state, war, proposer, terms)
	var dur := GameClock.total_days - int(war.get("start_day", 0))
	var is_atk := proposer in (war["attackers"] as Array)
	var enemy_leader := str(war["defender_leader"] if is_atk else war["attacker_leader"])
	var enemy_we: float = float(state.countries.get(enemy_leader, {}).get("war_exhaustion", 0.0))
	var we_bonus: int = int(floor(enemy_we * 1.5)) + (8 if dur >= 730 else 0) + (25 if dur >= 1825 else 0) + (45 if dur >= 3285 else 0)
	if bool(terms.get("white_peace", false)):
		var ok := (ws + we_bonus >= -5) or (dur >= 180 and ws + we_bonus >= -15) or (dur >= 3650)
		return {"accept": ok, "cost": 0, "warscore": ws, "reason": "Aceptarán Paz Blanca" if ok else "Quieren seguir luchando"}
	var bonus := (5 if ws >= 85 else 0) + mini(15, we_bonus)
	var ok := (ws + bonus) >= cost
	return {
		"accept": ok,
		"cost": cost,
		"warscore": ws,
		"reason": "Aceptarán la paz (%d%% ≥ %d%%)" % [ws, cost] if ok else "Rechazarán (%d%% < %d%%)" % [ws, cost],
	}


func propose_peace(state: Node, war_id: int, proposer: String, terms: Dictionary) -> Dictionary:
	var war_idx := -1
	for i in state.wars.size():
		if int(state.wars[i].get("id", -1)) == war_id:
			war_idx = i
			break
	if war_idx < 0:
		return {"ok": false, "reason": "Guerra no encontrada"}
	var war: Dictionary = state.wars[war_idx]
	if not _consume_diplomat(state, proposer):
		return {"ok": false, "reason": "Sin diplomáticos"}

	var eval := will_ai_accept_peace(state, war, proposer, terms)
	if not bool(eval["accept"]):
		return {"ok": false, "reason": str(eval["reason"])}

	var is_atk := proposer in (war["attackers"] as Array)
	var enemy_leader := str(war["defender_leader"] if is_atk else war["attacker_leader"])

	if not bool(terms.get("white_peace", false)):
		for pid_v in terms.get("demand_provinces", []):
			var pid := int(pid_v)
			if not state.provinces.has(pid):
				continue
			var pst: Dictionary = state.provinces[pid]
			var old_own := str(pst.get("owner", ""))
			if old_own == proposer:
				continue
			var is_core := proposer in (pst.get("cores", []) as Array)
			_transfer_province_owner(state, pid, old_own, proposer)
			if not is_core:
				state.countries[proposer]["badboy"] = float(state.countries[proposer].get("badboy", 0.0)) + float(_dip_def("po_province_badboy", 4.0))
			state.countries[proposer]["prestige"] = clampf(float(state.countries[proposer].get("prestige", 0.0)) + float(_dip_def("po_province_prestige", 5.0)), -100.0, 100.0)

		if bool(terms.get("force_vassalize", false)) and state.countries.has(enemy_leader):
			state.vassals[enemy_leader] = proposer
			state.vassal_since[enemy_leader] = GameClock.total_days
			state.countries[proposer]["badboy"] = float(state.countries[proposer].get("badboy", 0.0)) + float(_dip_def("po_vassal_badboy", 4.0))
			state.countries[proposer]["prestige"] = clampf(float(state.countries[proposer].get("prestige", 0.0)) + float(_dip_def("po_vassal_prestige", 10.0)), -100.0, 100.0)

		if bool(terms.get("force_union", false)):
			var succ_t := str(war.get("succession_target", enemy_leader))
			if succ_t != "" and state.countries.has(succ_t):
				create_personal_union(state, proposer, succ_t, true)

		for vtag in terms.get("release_vassals", []):
			state.vassals.erase(str(vtag))
			state.vassal_since.erase(str(vtag))

		if bool(terms.get("annul_treaties", false)):
			for ally in get_allies_of(state, enemy_leader):
				state.alliances.erase(pair_key(enemy_leader, ally))

		var demand_g := float(terms.get("demand_ducats", 0))
		if demand_g > 0.0 and state.countries.has(enemy_leader):
			var pay := minf(demand_g, maxf(0.0, float(state.countries[enemy_leader].get("treasury", 0.0))))
			state.spend(enemy_leader, pay)
			if not state.is_player(proposer):
				state.countries[proposer]["treasury"] = float(state.countries[proposer]["treasury"]) + pay
		var offer_g := float(terms.get("offer_ducats", 0))
		if offer_g > 0.0 and state.countries.has(enemy_leader):
			if state.spend(proposer, offer_g) and not state.is_player(enemy_leader):
				state.countries[enemy_leader]["treasury"] = float(state.countries[enemy_leader]["treasury"]) + offer_g

	var attacker_name: String = GameData.country_name(str(war["attacker_leader"]))
	var defender_name: String = GameData.country_name(str(war["defender_leader"]))
	_cleanup_after_peace(state, war)
	state.wars.remove_at(war_idx)
	for participant in war["attackers"] + war["defenders"]:
		state.event_sys.trigger_on_action(state, "on_war_ended", str(participant))
	if state.authenticity_sys != null:
		state.authenticity_sys.record_peace(state, "%s y %s firmaron la paz." % [attacker_name, defender_name])
	state.economy.recalculate_all(state)
	state.wars_changed.emit()
	state.diplomacy_changed.emit()
	state.economy_updated.emit()
	state.armies_changed.emit()
	state.sieges_changed.emit()
	return {"ok": true, "reason": "Paz firmada"}


func _transfer_province_owner(state: Node, pid: int, old_owner: String, new_owner: String) -> void:
	var pst: Dictionary = state.provinces[pid]
	pst["owner"] = new_owner
	pst["controller"] = new_owner
	pst["is_colony"] = false
	var cores: Array = pst.get("cores", [])
	if not (new_owner in cores):
		pst["nationalism_years"] = float(GameData.internal_data.get("defines", {}).get("years_of_nationalism", 30))
	if state.countries.has(old_owner):
		var op: Array = state.countries[old_owner]["provinces"]
		op.erase(pid)
		if int(state.countries[old_owner].get("capital", 0)) == pid and not op.is_empty():
			state.countries[old_owner]["capital"] = int(op[0])
	if state.countries.has(new_owner):
		var np: Array = state.countries[new_owner]["provinces"]
		if not (pid in np):
			np.append(pid)
	state.recruit_sys.recalculate_country_manpower(old_owner, state)
	state.recruit_sys.recalculate_country_manpower(new_owner, state)
	state.province_controller_changed.emit(pid, new_owner)


func _cleanup_after_peace(state: Node, war: Dictionary) -> void:
	var removed_call: bool = false
	for i in range(state.pending_ai_offers.size() - 1, -1, -1):
		var offer: Dictionary = state.pending_ai_offers[i]
		if offer.get("kind", "") == "call_to_arms" and int(offer.get("extra", {}).get("war_id", -1)) == int(war["id"]):
			state.pending_ai_offers.remove_at(i)
			removed_call = true
	if removed_call:
		state.diplomatic_offers_changed.emit()
	var atks: Array = war["attackers"]
	var defs: Array = war["defenders"]
	var truce_days := int(_dip_def("truce_years", 5)) * 365
	var truce_end := GameClock.total_days + truce_days

	for a in atks:
		for d in defs:
			state.truces[pair_key(str(a), str(d))] = truce_end

	for pid in state.provinces:
		var pst: Dictionary = state.provinces[pid]
		var own := str(pst.get("owner", ""))
		var ctl := str(pst.get("controller", own))
		if own != "" and ctl != own:
			if (own in atks and ctl in defs) or (own in defs and ctl in atks):
				pst["controller"] = own
				state.province_controller_changed.emit(int(pid), own)

	var spids: Array = state.sieges.keys()
	for pid_v in spids:
		var pid := int(pid_v)
		var sg: Dictionary = state.sieges[pid]
		var bt := str(sg["besieger_tag"])
		var dt := str(sg["defender_tag"])
		if (bt in atks and dt in defs) or (bt in defs and dt in atks):
			state.sieges.erase(pid)

	var bpids: Array = state.battles.keys()
	for pid_v in bpids:
		var pid := int(pid_v)
		var b: Dictionary = state.battles[pid]
		var at := str(b["attacker_tag"])
		var dt := str(b["defender_tag"])
		if (at in atks and dt in defs) or (at in defs and dt in atks):
			for aid in b["attacker_armies"]:
				if state.armies.has(aid):
					state.armies[aid]["in_battle_province"] = -1
			for aid in b["defender_armies"]:
				if state.armies.has(aid):
					state.armies[aid]["in_battle_province"] = -1
			state.battles.erase(pid)
	state.battles_changed.emit()

	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		var aown := str(a["owner"])
		var pid := int(a["province_id"])
		var pown := str(state.provinces.get(pid, {}).get("owner", ""))
		if (aown in atks and pown in defs) or (aown in defs and pown in atks):
			if not has_military_access(state, aown, pown):
				var home := int(state.countries.get(aown, {}).get("capital", 0))
				if home <= 0 or str(state.provinces.get(home, {}).get("owner", "")) != aown:
					var plist: Array = state.countries.get(aown, {}).get("provinces", [])
					home = int(plist[0]) if not plist.is_empty() else pid
				a["province_id"] = home
				a["target_province"] = -1
				a["retreating"] = false
				a["visual_pos"] = GameData.province_centroid(home)


func on_month_passed(state: Node) -> void:
	for key in state.ai_offer_cooldowns.keys():
		if int(state.ai_offer_cooldowns[key]) <= GameClock.total_days:
			state.ai_offer_cooldowns.erase(key)
	for tag in state.countries:
		var c: Dictionary = state.countries[tag]
		var mx := float(c.get("max_diplomats", 5.0))
		var yr := float(c.get("yearly_diplomats", 2.0))
		c["diplomats"] = minf(mx, float(c.get("diplomats", 0.0)) + yr / 12.0)
		c["badboy"] = maxf(0.0, float(c.get("badboy", 0.0)) - 0.05)
	# Caducar ofertas diplomaticas sin respuesta tras 180 dias
	if not state.pending_ai_offers.is_empty():
		var kept: Array = []
		var expired_any: bool = false
		for off_v in state.pending_ai_offers:
			var off: Dictionary = off_v
			if GameClock.total_days - int(off.get("day_sent", 0)) < 180:
				kept.append(off)
			else:
				expired_any = true
		if expired_any:
			state.pending_ai_offers = kept
			state.diplomatic_offers_changed.emit()
	recalc_all_warscores(state)
	if not state.wars.is_empty():
		state.wars_changed.emit()
	state.economy_updated.emit()


# --- Ofertas Diplomaticas Proactivas de la IA hacia el Jugador (Bloque 2) ---

func record_betrayal(state: Node, victim: String, betrayer: String, duration_days: int = 3650) -> void:
	if victim == "" or betrayer == "" or victim == betrayer:
		return
	var bk := dir_key(victim, betrayer)
	var exp_d: int = GameClock.total_days + maxi(365, duration_days)
	state.ai_betrayals[bk] = maxi(int(state.ai_betrayals.get(bk, 0)), exp_d)


func has_betrayal(state: Node, victim: String, betrayer: String) -> bool:
	var bk := dir_key(victim, betrayer)
	if not state.ai_betrayals.has(bk):
		return false
	if int(state.ai_betrayals[bk]) <= GameClock.total_days:
		state.ai_betrayals.erase(bk)
		return false
	return true


func _offer_cd_key(from_tag: String, to_tag: String, kind: String) -> String:
	return "%s|%s|%s" % [from_tag, to_tag, kind]


func is_offer_on_cooldown(state: Node, from_tag: String, to_tag: String, kind: String) -> bool:
	var ck := _offer_cd_key(from_tag, to_tag, kind)
	return int(state.ai_offer_cooldowns.get(ck, -999999)) > GameClock.total_days


func set_offer_cooldown(state: Node, from_tag: String, to_tag: String, kind: String, duration_days: int = 365) -> void:
	var ck := _offer_cd_key(from_tag, to_tag, kind)
	state.ai_offer_cooldowns[ck] = GameClock.total_days + maxi(30, duration_days)


func _needs_player_call(state: Node, leader: String, ally: String) -> bool:
	return state.is_player(ally) and are_allied(state, leader, ally) \
			and get_overlord(state, ally) != leader and get_union_senior(state, ally) != leader


func call_player_ally(state: Node, leader: String, war: Dictionary) -> bool:
	var player: String = state.player_tag
	if not _needs_player_call(state, leader, player) or player in war["attackers"] or player in war["defenders"]:
		return false
	var enemy: String = str(war["defender_leader"] if leader == war["attacker_leader"] else war["attacker_leader"])
	if has_truce(state, player, enemy) or has_betrayal(state, leader, player) or state.pending_ai_offers.size() >= 2:
		return false
	for offer: Dictionary in state.pending_ai_offers:
		if offer.get("kind", "") == "call_to_arms" and int(offer.get("extra", {}).get("war_id", -1)) == int(war["id"]):
			return false
	var result: Dictionary = send_offer_to_player(state, leader, "call_to_arms", {"war_id": war["id"], "enemy_tag": enemy})
	if not bool(result.get("ok", false)):
		return false
	state.ai_stats["player_offers"] = int(state.ai_stats.get("player_offers", 0)) + 1
	return true


func send_offer_to_player(state: Node, from_tag: String, kind: String, extra: Dictionary = {}) -> Dictionary:
	var ptag: String = state.player_tag
	if ptag == "" or from_tag == "" or from_tag == ptag or not state.countries.has(from_tag) or not state.countries.has(ptag):
		return {"ok": false, "reason": "Objetivo inválido"}
	if is_offer_on_cooldown(state, from_tag, ptag, kind):
		return {"ok": false, "reason": "En enfriamiento anti-spam"}
	var fname: String = GameData.country_name(from_tag)
	var cap: int = int(state.countries[from_tag].get("capital", -1))

	# Acciones unilaterales (Garantia, Advertencia, Regalo, Insulto): se aplican de inmediato + aviso/log
	match kind:
		"guarantee":
			if state.guarantees.has(dir_key(from_tag, ptag)):
				return {"ok": false, "reason": "Ya garantizado"}
			if not guarantee_independence(state, from_tag, ptag, true):
				return {"ok": false, "reason": "Sin diplomáticos"}
			if state.authenticity_sys != null:
				state.authenticity_sys.add_log(state, "diplomacy", "%s garantiza ahora nuestra independencia." % fname, cap)
				state.authenticity_sys.push_iconic_notice(state, "diplomacy", "Garantía de Independencia",
						"%s ha garantizado la independencia de nuestra corona (+10 relación)." % fname, cap, "event_popup")
			return {"ok": true, "unilateral": true, "kind": kind}
		"warning":
			if state.warnings.has(dir_key(from_tag, ptag)):
				return {"ok": false, "reason": "Ya advertido"}
			if not send_warning(state, from_tag, ptag, true):
				return {"ok": false, "reason": "Sin diplomáticos"}
			if state.authenticity_sys != null:
				state.authenticity_sys.add_log(state, "diplomacy", "%s nos ha enviado una Advertencia diplomática." % fname, cap)
				state.authenticity_sys.push_iconic_notice(state, "diplomacy", "Advertencia Diplomática",
						"%s nos advierte que no iniciemos guerras contra sus vecinos." % fname, cap, "event_popup")
			return {"ok": true, "unilateral": true, "kind": kind}
		"gift":
			var gr: Dictionary = send_gift(state, from_tag, ptag, true)
			if not bool(gr.get("ok", false)):
				return gr
			if state.authenticity_sys != null:
				state.authenticity_sys.add_log(state, "diplomacy", "%s nos ha enviado un regalo diplomático (+%d relación)." % [fname, int(gr.get("gain", 35))], cap)
			set_offer_cooldown(state, from_tag, ptag, kind, 365)
			return {"ok": true, "unilateral": true, "kind": kind}
		"insult":
			if not send_insult(state, from_tag, ptag, true):
				return {"ok": false, "reason": "Sin diplomáticos"}
			if state.authenticity_sys != null:
				state.authenticity_sys.add_log(state, "diplomacy", "¡%s nos ha enviado un insulto diplomático! (Casus Belli)" % fname, cap)
				state.authenticity_sys.push_iconic_notice(state, "diplomacy", "Insulto Diplomático",
						"%s ha insultado a nuestra corte (-50 relación). Hemos obtenido un Casus Belli." % fname, cap, "event_popup")
			set_offer_cooldown(state, from_tag, ptag, kind, 365)
			return {"ok": true, "unilateral": true, "kind": kind}

	# Ofertas interactivas que requieren Aceptar / Rechazar del jugador
	for ex_v in state.pending_ai_offers:
		var ex: Dictionary = ex_v
		if str(ex.get("from_tag", "")) == from_tag and str(ex.get("kind", "")) == kind:
			return {"ok": false, "reason": "Oferta duplicada"}
	if state.pending_ai_offers.size() >= 6:
		return {"ok": false, "reason": "Bandeja de ofertas llena"}

	var title := "Propuesta Diplomática"
	var body := ""
	match kind:
		"royal_marriage":
			if not bool(can_royal_marriage(state, from_tag, ptag)["ok"]):
				return {"ok": false, "reason": "Matrimonio incompatible"}
			title = "Propuesta de Matrimonio Real"
			body = "%s propone unir nuestras casas reales mediante un Matrimonio Real (+20 relación)." % fname
		"alliance":
			if are_allied(state, from_tag, ptag) or state.are_at_war(from_tag, ptag):
				return {"ok": false, "reason": "Alianza no disponible"}
			title = "Propuesta de Alianza Militar"
			body = "%s ofrece formar una Alianza Militar formal para defensa y campañas conjuntas (+25 relación)." % fname
		"military_access":
			if has_military_access(state, from_tag, ptag) or state.are_at_war(from_tag, ptag):
				return {"ok": false, "reason": "Acceso ya concedido"}
			title = "Solicitud de Acceso Militar"
			body = "%s solicita permiso de paso militar por nuestras provincias (+10 relación)." % fname
		"trade_agreement":
			if has_trade_agreement(state, from_tag, ptag) or state.are_at_war(from_tag, ptag):
				return {"ok": false, "reason": "Acuerdo ya activo"}
			title = "Propuesta de Acuerdo Comercial"
			body = "%s propone un Acuerdo Comercial mutuo para que nuestros mercaderes no compitan entre sí." % fname
		"call_to_arms":
			title = "¡Llamado a las Armas!"
			var enemy_n: String = GameData.country_name(str(extra.get("enemy_tag", "")))
			body = "Nuestro aliado %s nos llama a las armas contra %s. Rechazar romperá la alianza." % [fname, enemy_n]
		_:
			return {"ok": false, "reason": "Tipo de oferta desconocido"}

	if not _consume_diplomat(state, from_tag):
		return {"ok": false, "reason": "Sin diplomáticos"}

	var offer := {
		"id": _next_offer_id,
		"from_tag": from_tag,
		"from_name": fname,
		"kind": kind,
		"title": title,
		"body": body,
		"day_sent": GameClock.total_days,
		"date": GameClock.format_date(),
		"extra": extra.duplicate(true),
	}
	_next_offer_id += 1
	state.pending_ai_offers.append(offer)
	set_offer_cooldown(state, from_tag, ptag, kind, 365)
	if state.authenticity_sys != null:
		state.authenticity_sys.add_log(state, "diplomacy", "%s nos envía: %s." % [fname, title], cap)
	state.diplomatic_offers_changed.emit()
	return {"ok": true, "offer": offer}


func respond_to_player_offer(state: Node, offer_id: int, accept: bool) -> Dictionary:
	var idx: int = -1
	for i in state.pending_ai_offers.size():
		if int((state.pending_ai_offers[i] as Dictionary).get("id", -1)) == offer_id:
			idx = i
			break
	if idx < 0:
		return {"ok": false, "reason": "Oferta no encontrada"}
	var off: Dictionary = state.pending_ai_offers[idx]
	state.pending_ai_offers.remove_at(idx)

	var ptag: String = state.player_tag
	var from_tag: String = str(off.get("from_tag", ""))
	var kind: String = str(off.get("kind", ""))
	var fname: String = GameData.country_name(from_tag)
	var msg := ""

	if not accept:
		if kind == "call_to_arms":
			state.alliances.erase(pair_key(from_tag, ptag))
			change_relation(state, from_tag, ptag, -40)
			record_betrayal(state, from_tag, ptag, 3650)
			state.countries[ptag]["prestige"] = clampf(float(state.countries[ptag].get("prestige", 0.0)) - 10.0, -100.0, 100.0)
			msg = "Rechazaste el llamado a las armas de %s (alianza rota)." % fname
		else:
			change_relation(state, from_tag, ptag, -10)
			set_offer_cooldown(state, from_tag, ptag, kind, 730)
			msg = "Has rechazado la propuesta de %s." % fname
		if state.authenticity_sys != null:
			state.authenticity_sys.add_log(state, "diplomacy", msg)
		state.diplomacy_changed.emit()
		state.diplomatic_offers_changed.emit()
		return {"ok": true, "accepted": false, "msg": msg}

	match kind:
		"royal_marriage":
			var pk := pair_key(from_tag, ptag)
			state.royal_marriages[pk] = true
			var mname := ""
			if state.authenticity_sys != null and state.authenticity_sys.monarchs.has(from_tag):
				mname = str(state.authenticity_sys.monarchs[from_tag].get("name", ""))
			state.royal_marriage_origins[pk] = {"proposer": from_tag, "monarch": mname}
			change_relation(state, from_tag, ptag, 20)
			msg = "Matrimonio Real aceptado con %s." % fname
		"alliance":
			state.alliances[pair_key(from_tag, ptag)] = true
			change_relation(state, from_tag, ptag, 25)
			msg = "Alianza Militar firmada con %s." % fname
		"military_access":
			state.military_access[dir_key(from_tag, ptag)] = true
			change_relation(state, from_tag, ptag, 10)
			msg = "Acceso militar concedido a %s." % fname
		"trade_agreement":
			state.trade_agreements[pair_key(from_tag, ptag)] = true
			change_relation(state, from_tag, ptag, 15)
			msg = "Acuerdo Comercial firmado con %s." % fname
			state.trade_changed.emit()
		"call_to_arms":
			var wid: int = int((off.get("extra", {}) as Dictionary).get("war_id", -1))
			var joined: bool = false
			for w in state.wars:
				if int(w.get("id", -1)) == wid:
					var atks: Array = w["attackers"]
					var defs: Array = w["defenders"]
					if from_tag in atks and not (ptag in atks) and not (ptag in defs):
						atks.append(ptag)
						joined = true
					elif from_tag in defs and not (ptag in defs) and not (ptag in atks):
						defs.append(ptag)
						joined = true
					break
			msg = "Honraste tu alianza con %s y entraste en la guerra." % fname if joined else "La guerra ya concluyó."
			if joined:
				state.combat_sys.check_all_after_war(state)
			state.wars_changed.emit()

	if state.authenticity_sys != null:
		state.authenticity_sys.add_log(state, "diplomacy", msg)
	state.diplomacy_changed.emit()
	state.diplomatic_offers_changed.emit()
	return {"ok": true, "accepted": true, "msg": msg}
