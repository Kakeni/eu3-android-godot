class_name AuthenticitySystem
extends RefCounted
## Sistemas clasicos del juego base de EU3:
## - Sacro Imperio Romano (Emperador, 7 Electores, votaciones dinamicas, miembros y bonificaciones).
## - Curia Papal (Controlador Papal, 15 Cardenales, soborno con coste/cooldown base y bonificaciones).
## - Monarcas historicos, muerte del monarca y Consejos de Regencia.
## - Registro cronologico de sucesos (EventLog) y avisos iconicos con sonido.

const CARDINAL_NAMES := [
	"de Medici", "Borgia", "Farnese", "Colonna", "Orsini", "Carafa", "della Rovere",
	"de Mendoza", "Cisneros", "de Borja", "d'Amboise", "de Guise", "de Richelieu",
	"von Habsburg", "von Hohenzollern", "von Wittelsbach", "Wolsey", "Beaufort",
	"Pole", "Oleśnicki", "Albergati", "Piccolomini", "Bessarion", "Contarini",
]

var hre_emperor: String = "BOH"
var hre_electors: Array[String] = []
var hre_provinces: Dictionary = {} # pid -> true
var elector_votes: Dictionary = {} # elector_tag -> voted_tag

var papal_controller: String = "PAP"
var cardinals: Array[Dictionary] = [] # [{id, name, province_id, home_tag, controller_tag, age, bribes}]
var cardinal_bribe_cooldown: Dictionary = {} # tag -> total_days_unlock

var monarchs: Dictionary = {} # tag -> {name, dynasty, adm, dip, mil, age, regency, regency_months}
var event_log: Array[Dictionary] = [] # [{date, category, text, pid}]
var peace_history: Array[Dictionary] = [] # [{date, text}]

var _next_cardinal_id: int = 1


func init_authenticity(state: Node) -> void:
	event_log.clear()
	peace_history.clear()
	cardinal_bribe_cooldown.clear()
	_next_cardinal_id = 1

	var ad: Dictionary = GameData.authenticity
	var target: int = state.scenario_date_int()
	hre_emperor = str(ad.get("emperor", "BOH"))
	if target != 13991014:
		for entry: Array in GameData.history_timeline.get("emperor_events", []):
			if int(entry[0]) > target:
				break
			hre_emperor = str(entry[1])
	elif not state.countries.has(hre_emperor):
		hre_emperor = "HAB" if state.countries.has("HAB") else ""

	hre_electors.clear()
	if state.scenario_year > 1399:
		for tag in state.countries:
			if bool(state.countries[tag].get("elector", false)):
				hre_electors.append(str(tag))
	if hre_electors.size() < 3:
		hre_electors.clear()
		for et in ad.get("electors", []):
			var tag: String = str(et)
			if state.countries.has(tag):
				hre_electors.append(tag)

	_restore_hre_provinces(state)

	# La instantánea de 1399 conserva sus monarcas originales.
	monarchs.clear()
	var src_monarchs: Dictionary = ad.get("monarchs", {})
	for tag_v in state.countries:
		var tag := str(tag_v)
		var historical: Array = state.countries[tag].get("historical_monarch", [])
		if historical.size() >= 6:
			monarchs[tag] = {
				"name": str(historical[0]), "dynasty": str(historical[1]),
				"adm": int(historical[2]), "dip": int(historical[3]), "mil": int(historical[4]),
				"age": clampi(state.scenario_year - int(historical[5]) + 18, 18, 90),
				"regency": false, "regency_months": 0,
			}
		elif state.scenario_year == 1399 and src_monarchs.has(tag):
			var sm: Dictionary = src_monarchs[tag]
			var sy := int(sm.get("start_year", 1375))
			monarchs[tag] = {
				"name": str(sm.get("name", "Soberano")),
				"dynasty": str(sm.get("dynasty", "")),
				"adm": int(sm.get("adm", 5)),
				"dip": int(sm.get("dip", 5)),
				"mil": int(sm.get("mil", 5)),
				"age": clampi(1399 - sy + 18, 18, 56),
				"regency": false,
				"regency_months": 0,
			}
		else:
			monarchs[tag] = {
				"name": "Consejo de " + GameData.country_name(tag),
				"dynasty": "",
				"adm": 5, "dip": 5, "mil": 5,
				"age": 32,
				"regency": false,
				"regency_months": 0,
			}

	recalc_hre_votes(state)
	_init_cardinals(state)


func _init_cardinals(state: Node) -> void:
	cardinals.clear()
	var pdef: Dictionary = GameData.authenticity.get("papacy_defines", {})
	var target_count := int(pdef.get("cardinal_count", 15))

	# Seleccionar 15 provincias catolicas europeas mas prosperas para los cardenales iniciales
	var cath_provs: Array[Dictionary] = []
	for pid_v in state.provinces:
		var pid := int(pid_v)
		var pst: Dictionary = state.provinces[pid]
		var own := str(pst.get("owner", ""))
		if own == "" or not state.countries.has(own):
			continue
		if str(pst.get("religion", "")) != "catholic":
			continue
		var bt := float(pst.get("base_tax", 1.0))
		cath_provs.append({"pid": pid, "owner": own, "tax": bt})
	cath_provs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["tax"]) > float(b["tax"])
	)

	var seen_tags: Dictionary = {}
	var chosen: Array[Dictionary] = []
	# Primero 1 por gran reino catolico para diversidad historica (PAP, FRA, CAS, HAB, ENG, BOH, VEN, POL, POR, ARA, MLO, NAP, BUR, HUN, SWE)
	for entry in cath_provs:
		var ow := str(entry["owner"])
		if not seen_tags.has(ow):
			seen_tags[ow] = true
			chosen.append(entry)
			if chosen.size() >= target_count:
				break
	for entry in cath_provs:
		if chosen.size() >= target_count:
			break
		if not (entry in chosen):
			chosen.append(entry)

	for i in chosen.size():
		var e: Dictionary = chosen[i]
		var pid := int(e["pid"])
		var ow := str(e["owner"])
		var cname := "Cardenal %s" % CARDINAL_NAMES[i % CARDINAL_NAMES.size()]
		var ctrl := ow if (i % 3 != 2) else ("PAP" if state.countries.has("PAP") else ow)
		cardinals.append({
			"id": _next_cardinal_id,
			"name": cname,
			"province_id": pid,
			"home_tag": ow,
			"controller_tag": ctrl,
			"age": 48 + (i * 2) % 24,
			"bribes": 0,
		})
		_next_cardinal_id += 1
	_recalc_papal_controller(state, false)


func _recalc_papal_controller(state: Node, notify: bool = true) -> void:
	var counts: Dictionary = {}
	for c in cardinals:
		var ct := str(c.get("controller_tag", ""))
		if ct != "" and state.countries.has(ct):
			counts[ct] = int(counts.get(ct, 0)) + 1
	var best_tag := "PAP" if state.countries.has("PAP") else ""
	var best_n := -1
	var best_prest := -9999.0
	for tag_v in counts:
		var tag := str(tag_v)
		var n := int(counts[tag])
		var pr := float(state.countries[tag].get("prestige", 0.0))
		if n > best_n or (n == best_n and pr > best_prest):
			best_n = n
			best_prest = pr
			best_tag = tag
	var old_ctl := papal_controller
	papal_controller = best_tag
	if notify and old_ctl != papal_controller and papal_controller != "":
		add_log(state, "papacy", "%s es el nuevo Controlador Papal de la Curia." % GameData.country_name(papal_controller))
		state.papacy_changed.emit()


func get_cardinal_bribe_cost(state: Node, tag: String, card_idx: int) -> int:
	if card_idx < 0 or card_idx >= cardinals.size():
		return 50
	var pdef: Dictionary = GameData.authenticity.get("papacy_defines", {})
	var base_cost := int(pdef.get("bribe_cost", 50))
	var home_disc := int(pdef.get("home_discount", 10))
	var c: Dictionary = cardinals[card_idx]
	var cost := base_cost + int(c.get("bribes", 0)) * 10
	if str(c.get("home_tag", "")) == tag:
		cost -= home_disc
	return maxi(15, cost)


func get_bribe_cooldown_days(tag: String) -> int:
	var unlock := int(cardinal_bribe_cooldown.get(tag, 0))
	return maxi(0, unlock - GameClock.total_days)


func bribe_cardinal(state: Node, tag: String, card_idx: int) -> Dictionary:
	if card_idx < 0 or card_idx >= cardinals.size() or not state.countries.has(tag):
		return {"ok": false, "reason": "Cardenal inválido"}
	if str(state.countries[tag].get("religion", "")) != "catholic":
		return {"ok": false, "reason": "Solo naciones católicas pueden influir en la Curia"}
	var rem := get_bribe_cooldown_days(tag)
	if rem > 0:
		return {"ok": false, "reason": "Espera %d días para volver a sobornar" % rem}
	var c: Dictionary = cardinals[card_idx]
	if str(c.get("controller_tag", "")) == tag:
		return {"ok": false, "reason": "Este cardenal ya responde a tu corona"}
	var cost := get_cardinal_bribe_cost(state, tag, card_idx)
	if not state.can_afford(tag, float(cost)):
		return {"ok": false, "reason": "Tesoro insuficiente (%d ducados)" % cost}
	state.spend(tag, float(cost))
	var pdef: Dictionary = GameData.authenticity.get("papacy_defines", {})
	var cd_months := int(pdef.get("bribe_cooldown_months", 3))
	cardinal_bribe_cooldown[tag] = GameClock.total_days + cd_months * 30

	# Probabilidad base de exito (alta si es provincia propia o buen prestigio)
	var prest := float(state.countries[tag].get("prestige", 0.0))
	var chance := clampf(0.58 + prest * 0.004 + (0.18 if str(c.get("home_tag", "")) == tag else 0.0), 0.35, 0.92)
	var ok: bool = (randf() <= chance) or bool(state.is_player(tag)) # Jugador: influencia segura o alta para respuesta tactil clara
	c["bribes"] = int(c.get("bribes", 0)) + 1
	if ok:
		c["controller_tag"] = tag
		state.countries[tag]["prestige"] = clampf(prest + 0.5, -100.0, 100.0)
		add_log(state, "papacy", "%s gana la lealtad del %s en la Curia." % [GameData.country_name(tag), str(c["name"])])
		_recalc_papal_controller(state, true)
		state.papacy_changed.emit()
		state.economy_updated.emit()
		return {"ok": true, "msg": "El %s apoya ahora a %s" % [str(c["name"]), GameData.country_name(tag)]}
	state.papacy_changed.emit()
	return {"ok": false, "reason": "El soborno fracasó"}


func get_papacy_snapshot(state: Node) -> Dictionary:
	var counts: Dictionary = {}
	for c in cardinals:
		var ct := str(c.get("controller_tag", ""))
		counts[ct] = int(counts.get(ct, 0)) + 1
	return {
		"controller": papal_controller,
		"controller_name": GameData.country_name(papal_controller) if papal_controller != "" else "Ninguno",
		"cardinals": cardinals.duplicate(true),
		"counts": counts,
		"defines": GameData.authenticity.get("papacy_defines", {}),
		"player_cooldown_days": get_bribe_cooldown_days(state.player_tag),
	}


# --- Sacro Imperio Romano (HRE) ---

func get_hre_members(state: Node) -> Array[String]:
	var members: Array[String] = []
	for tag_v in state.countries:
		var tag := str(tag_v)
		var c: Dictionary = state.countries[tag]
		if (c.get("provinces", []) as Array).is_empty():
			continue
		var cap := int(c.get("capital", 0))
		if cap <= 0 and not (c.get("provinces", []) as Array).is_empty():
			cap = int(c["provinces"][0])
		if hre_provinces.has(cap):
			members.append(tag)
	members.sort_custom(func(a: String, b: String) -> bool:
		var pa := (state.countries[a].get("provinces", []) as Array).size()
		var pb := (state.countries[b].get("provinces", []) as Array).size()
		if pa != pb:
			return pa > pb
		return a < b
	)
	return members


func recalc_hre_votes(state: Node) -> void:
	elector_votes.clear()
	var members := get_hre_members(state)
	var eligible: Array[String] = []
	for tag_v in state.countries:
		var tag := str(tag_v)
		var c: Dictionary = state.countries[tag]
		if (c.get("provinces", []) as Array).is_empty():
			continue
		if str(c.get("religion", "")) != "catholic":
			continue
		# Monarquias catolicas (preferencia a miembros del HRE)
		eligible.append(tag)

	for el in hre_electors:
		if not state.countries.has(el) or (state.countries[el].get("provinces", []) as Array).is_empty():
			continue
		var best_cand := hre_emperor if state.countries.has(hre_emperor) else el
		var best_score := -99999.0
		for cand in eligible:
			var sc := 0.0
			if cand == el:
				# Elector grande vota por si mismo
				var sz := (state.countries[el].get("provinces", []) as Array).size()
				sc += 45.0 if sz >= 4 else -15.0
			else:
				sc += float(state.diplomacy_sys.get_relation(state, el, cand)) * 0.55
			if cand == hre_emperor:
				sc += 35.0
			if cand in members:
				sc += 25.0
			if state.diplomacy_sys.are_allied(state, el, cand):
				sc += 28.0
			if str(state.vassals.get(el, "")) == cand:
				sc += 90.0
			if state.are_at_war(el, cand):
				sc -= 150.0
			sc += float(state.countries[cand].get("prestige", 0.0)) * 0.4
			sc += minf(40.0, float((state.countries[cand].get("provinces", []) as Array).size()) * 3.5)
			if sc > best_score:
				best_score = sc
				best_cand = cand
		elector_votes[el] = best_cand


func run_hre_election(state: Node) -> String:
	recalc_hre_votes(state)
	var tally: Dictionary = {}
	for el in elector_votes:
		var v := str(elector_votes[el])
		tally[v] = int(tally.get(v, 0)) + 1
	var winner := hre_emperor
	var best_v := -1
	var best_pr := -999.0
	for cand_v in tally:
		var cand := str(cand_v)
		var v := int(tally[cand])
		var pr := float(state.countries.get(cand, {}).get("prestige", 0.0))
		if v > best_v or (v == best_v and pr > best_pr):
			best_v = v
			best_pr = pr
			winner = cand
	if winner != "":
		var old_emp := hre_emperor
		hre_emperor = winner
		if old_emp != winner:
			add_log(state, "hre", "%s ha sido elegido Emperador del Sacro Imperio Romano." % GameData.country_name(winner))
			if state.is_player(winner):
				push_iconic_notice(state, "hre_emperor", "¡Elegido Emperador!",
						"Los príncipes electores han coronado a %s como Emperador del Sacro Imperio Romano." % GameData.country_name(winner),
						int(state.countries[winner].get("capital", -1)), "tech_up")
		state.hre_changed.emit()
	return hre_emperor


func get_hre_snapshot(state: Node) -> Dictionary:
	recalc_hre_votes(state)
	var members := get_hre_members(state)
	var el_list: Array[Dictionary] = []
	for el in hre_electors:
		if not state.countries.has(el):
			continue
		var vote := str(elector_votes.get(el, hre_emperor))
		el_list.append({
			"tag": el,
			"name": GameData.country_name(el),
			"vote_tag": vote,
			"vote_name": GameData.country_name(vote),
			"relation_player": state.diplomacy_sys.get_relation(state, el, state.player_tag) if state.player_tag != "" else 0,
		})
	return {
		"emperor": hre_emperor,
		"emperor_name": GameData.country_name(hre_emperor) if hre_emperor != "" else "Vacante",
		"emperor_monarch": get_monarch_display(hre_emperor),
		"electors": el_list,
		"members": members,
		"member_count": members.size(),
		"province_count": hre_provinces.size(),
		"bonuses": GameData.authenticity.get("hre_bonuses", {}),
		"player_is_member": (state.player_tag in members),
		"player_is_emperor": (state.player_tag == hre_emperor),
	}


# --- Monarcas, Sucesion y Regencias ---

func get_monarch_display(tag: String) -> String:
	if not monarchs.has(tag):
		return "Soberano"
	var m: Dictionary = monarchs[tag]
	if bool(m.get("regency", false)):
		return "Consejo de Regencia (%d/%d/%d)" % [int(m["adm"]), int(m["dip"]), int(m["mil"])]
	var nm := str(m.get("name", "Soberano"))
	var dy := str(m.get("dynasty", ""))
	var full := ("%s %s" % [nm, dy]).strip_edges()
	return "%s (%d/%d/%d)" % [full, int(m["adm"]), int(m["dip"]), int(m["mil"])]


func trigger_monarch_death(state: Node, tag: String, force_regency: bool = false, force_dynastic_mode: String = "", force_contenders: Array = []) -> Dictionary:
	if not state.countries.has(tag):
		return {}
	var old_m: Dictionary = monarchs.get(tag, {"name": "Monarca", "dynasty": ""})
	var old_name := str(old_m.get("name", "Monarca"))
	var dyn := str(old_m.get("dynasty", ""))
	var is_reg := force_regency or (randf() < 0.22)
	var new_adm := randi_range(3, 8)
	var new_dip := randi_range(3, 8)
	var new_mil := randi_range(3, 8)
	var heir_names := ["Carlos", "Enrique", "Felipe", "Luis", "Federico", "Alfonso", "Juan", "Fernando", "Gustavo", "Cristián"]
	var new_name := "Consejo de Regencia" if is_reg else ("%s %s" % [heir_names[randi() % heir_names.size()], ["II", "III", "IV", "V"][randi() % 4]])
	monarchs[tag] = {
		"name": new_name,
		"dynasty": dyn,
		"adm": new_adm,
		"dip": new_dip,
		"mil": new_mil,
		"age": 8 if is_reg else randi_range(18, 34),
		"regency": is_reg,
		"regency_months": randi_range(36, 72) if is_reg else 0,
	}
	# Muerte de monarca reduce estabilidad en -1 en EU3 clasico (acotado a -3)
	state.countries[tag]["stability"] = maxi(-3, int(state.countries[tag].get("stability", 0)) - 1)
	var cap := int(state.countries[tag].get("capital", -1))

	# Resolucion dinastica (disolucion de RM originados, Uniones Personales, Herencia o Guerra de Sucesion)
	var dyn_res: Dictionary = {}
	if state.diplomacy_sys != null:
		dyn_res = state.diplomacy_sys.resolve_dynastic_succession(state, tag, is_reg, force_dynastic_mode, force_contenders)

	if force_dynastic_mode == "":
		state.event_sys.trigger_on_action(state, "on_regency_start" if is_reg else "on_monarch_death", tag)

	if state.is_player(tag) and str(dyn_res.get("outcome", "normal")) == "normal":
		if is_reg:
			add_log(state, "monarch", "Muerte de %s. Un Consejo de Regencia asume el trono." % old_name, cap)
			push_iconic_notice(state, "regency_council", "Consejo de Regencia",
					"Nuestro soberano %s ha fallecido. Un Consejo de Regencia (%d/%d/%d) gobernará hasta la mayoría de edad del heredero (-1 Estabilidad)." % [old_name, new_adm, new_dip, new_mil],
					cap, "event_popup")
		else:
			add_log(state, "monarch", "Muerte de %s. Asciende al trono %s." % [old_name, new_name], cap)
			push_iconic_notice(state, "monarch_death", "Muerte del Monarca",
					"%s ha fallecido. Larga vida a %s (%d/%d/%d). El reino sufre -1 de Estabilidad." % [old_name, new_name, new_adm, new_dip, new_mil],
					cap, "event_popup")
	if tag == hre_emperor:
		run_hre_election(state)
	state.internal_changed.emit()
	state.economy_updated.emit()
	var out: Dictionary = (monarchs[tag] as Dictionary).duplicate(true)
	out["dynastic"] = dyn_res
	return out


# --- Registro Cronologico (EventLog) y Avisos Iconicos ---

func add_log(state: Node, category: String, text: String, pid: int = -1) -> void:
	event_log.append({
		"date": GameClock.format_date(),
		"category": category,
		"text": text,
		"pid": pid,
	})
	if event_log.size() > 50:
		event_log.pop_front()
	if state != null:
		state.event_log_changed.emit()


func record_peace(state: Node, text: String) -> void:
	peace_history.append({"date": GameClock.format_date(), "text": text})
	if peace_history.size() > 30:
		peace_history.pop_front()
	add_log(state, "peace", text)


func push_iconic_notice(state: Node, kind: String, title: String, body: String, pid: int = -1, sfx: String = "event_popup") -> void:
	if state == null or state.mode != state.Mode.PLAYING:
		return
	var payload := {
		"kind": kind,
		"title": title,
		"body": body,
		"province_id": pid,
		"date": GameClock.format_date(),
		"sfx": sfx,
	}
	if AudioSystem != null and sfx != "":
		AudioSystem.play_sfx(sfx)
	state.iconic_notice_triggered.emit(payload)


func on_month_passed(state: Node) -> void:
	# Envejecimiento de cardenales y reemplazo natural si fallecen (muy ligero)
	var card_changed := false
	for i in cardinals.size():
		var c: Dictionary = cardinals[i]
		if GameClock.month == 1:
			c["age"] = int(c.get("age", 55)) + 1
		if int(c.get("age", 55)) >= 72 and randf() < 0.04:
			c["age"] = randi_range(44, 56)
			c["bribes"] = 0
			c["name"] = "Cardenal %s" % CARDINAL_NAMES[randi() % CARDINAL_NAMES.size()]
			card_changed = true
	if card_changed:
		_recalc_papal_controller(state, true)

	# Fin de consejos de regencia y envejecimiento de monarcas
	for tag_v in monarchs:
		var tag := str(tag_v)
		var m: Dictionary = monarchs[tag]
		if bool(m.get("regency", false)):
			m["regency_months"] = int(m.get("regency_months", 0)) - 1
			if int(m["regency_months"]) <= 0:
				m["regency"] = false
				m["age"] = 16
				m["name"] = "Soberano " + GameData.country_name(tag)
				if state.is_player(tag):
					add_log(state, "monarch", "Fin del Consejo de Regencia: nuestro nuevo monarca alcanza la mayoría de edad.")
		elif GameClock.month == 1:
			m["age"] = int(m.get("age", 30)) + 1
			# Probabilidad historica baja de muerte natural de monarcas mayores
			var age := int(m["age"])
			if age >= 58 and randf() < (float(age - 55) * 0.015):
				trigger_monarch_death(state, tag, false)


func _restore_hre_provinces(state: Node) -> void:
	hre_provinces.clear()
	if state.scenario_year == 1399:
		for pv in GameData.authenticity.get("hre_provinces", []):
			hre_provinces[int(pv)] = true
	for pid: int in state.provinces:
		if bool(state.provinces[pid].get("hre", false)):
			hre_provinces[pid] = true


func serialize() -> Dictionary:
	return {
		"hre_emperor": hre_emperor,
		"hre_electors": hre_electors.duplicate(),
		"papal_controller": papal_controller,
		"cardinals": cardinals.duplicate(true),
		"next_cardinal_id": _next_cardinal_id,
		"bribe_cooldown": cardinal_bribe_cooldown.duplicate(),
		"monarchs": monarchs.duplicate(true),
		"event_log": event_log.duplicate(true),
		"peace_history": peace_history.duplicate(true),
	}


func deserialize(state: Node, data: Dictionary) -> void:
	if data.is_empty():
		return
	_restore_hre_provinces(state)
	cardinal_bribe_cooldown = data.get("bribe_cooldown", {})
	_next_cardinal_id = maxi(1, int(data.get("next_cardinal_id", 1)))
	hre_emperor = str(data.get("hre_emperor", hre_emperor))
	if data.has("hre_electors"):
		hre_electors.clear()
		for e in data["hre_electors"]:
			hre_electors.append(str(e))
	papal_controller = str(data.get("papal_controller", papal_controller))
	if data.has("cardinals"):
		cardinals.clear()
		for c in data["cardinals"]:
			cardinals.append((c as Dictionary).duplicate(true))
			_next_cardinal_id = maxi(_next_cardinal_id, int(c.get("id", 0)) + 1)
	if data.has("monarchs"):
		monarchs = (data["monarchs"] as Dictionary).duplicate(true)
	if data.has("event_log"):
		event_log.clear()
		for l in data["event_log"]:
			event_log.append((l as Dictionary).duplicate(true))
	if data.has("peace_history"):
		peace_history.clear()
		for ph in data["peace_history"]:
			peace_history.append((ph as Dictionary).duplicate(true))
	recalc_hre_votes(state)
	state.hre_changed.emit()
	state.papacy_changed.emit()
	state.event_log_changed.emit()
