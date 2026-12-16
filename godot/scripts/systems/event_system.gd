class_name EventSystem
extends RefCounted
## Interprete de eventos reales del juego base de EU3 (Fase 7 + Bloque 1 Dinastico/Diplomatico).
## Evalua triggers, MTTH auditado (FUN_0073a630 / FUN_0073ab00), opciones y efectos sincronizados.

const POLICY_KEYS := [
	"centralization_decentralization", "aristocracy_plutocracy",
	"serfdom_freesubjects", "innovative_narrowminded",
	"mercantilism_freetrade", "offensive_defensive",
	"land_naval", "quality_quantity",
]

const TECH_LABELS := {
	"government_tech": "Inv. Gobierno", "production_tech": "Inv. Producción",
	"trade_tech": "Inv. Comercio", "naval_tech": "Inv. Naval", "land_tech": "Inv. Terrestre",
}

const PULSE_INTERVALS = {
	"on_bi_yearly_pulse": 730, "on_tri_yearly_pulse": 1095,
	"on_four_year_pulse": 1460, "on_five_year_pulse": 1825,
}
var _pulse_days: Dictionary = {}
var _dispatching: bool = false
var _ai_cursor: int = 0
var _last_player_event_day: int = -999


func init_events(state: Node) -> void:
	state.pending_player_event = {}
	state.event_cooldowns.clear()
	state.event_history.clear()
	_pulse_days.clear()
	_ai_cursor = 0
	_last_player_event_day = -999


func seed_historical_flags_for_date(state: Node, target_int: int) -> void:
	for row: Array in GameData.eu4_historical_flags:
		if int(row[0]) > target_int:
			continue
		var flag: String = str(row[3])
		if row[1] == "global":
			state.global_flags[flag] = true
		elif row[1] == "country":
			state.country_flags.get_or_add(str(row[2]), {})[flag] = true
	for ev: Dictionary in GameData.eu4_dhe_events:
		if not bool(ev.get("fire_only_once", false)):
			continue
		var tags: Array = ev.get("tags", [])
		if tags.is_empty():
			tags = state.country_flags.keys()
		for condition: Dictionary in ev.get("trigger", []):
			if condition["op"] != "NOT":
				continue
			for child: Dictionary in condition["children"]:
				var flag: String = str(child.get("val", ""))
				if child["op"] == "has_global_flag" and state.global_flags.has(flag):
					state.fired_once_events[str(ev["key"])] = true
				elif child["op"] == "has_country_flag":
					for tag in tags:
						if state.country_flags.get(tag, {}).has(flag):
							state.fired_once_events[str(ev["key"])] = true
							break


func _has_idea_group(c: Dictionary, group_key: String) -> bool:
	var group: Dictionary = GameData.eu4_idea_group_events.get(group_key, {})
	for idea in group.get("idea_ids", []):
		if idea in c.get("ideas", []):
			return true
	return false


# Formula auditada de FUN_0073a630 (meantimetohappen.cpp)
func calc_pulse_probability(effective_mtth_days: float, pulse_days: int) -> float:
	return clampf(float(pulse_days) / maxf(1.0, effective_mtth_days), 0.000001, 1.0)


func compute_effective_mtth_days(state: Node, tag: String, prov_id: int, ev: Dictionary) -> float:
	var days := maxf(1.0, float(ev.get("mtth_days", 1800)))
	for mod in ev.get("mtth_modifiers", []):
		var conds: Array = mod.get("conditions", [])
		if evaluate_trigger(state, tag, prov_id, conds):
			days *= maxf(0.05, float(mod.get("factor", 1.0)))
	return maxf(1.0, days)


func _resolve_scope_tag(state: Node, tag: String, who_raw: String) -> String:
	var w := who_raw.strip_edges().to_upper()
	if w == "" or w == "THIS":
		return tag
	if w == "OVERLORD":
		var sen: String = state.diplomacy_sys.get_union_senior(state, tag)
		if sen != "":
			return sen
		return state.diplomacy_sys.get_overlord(state, tag)
	if w == "NEIGHBOR":
		for pid_v in state.countries.get(tag, {}).get("provinces", []):
			for nb in GameData.get_land_neighbors(int(pid_v)):
				var nown := str(state.provinces.get(nb, {}).get("owner", ""))
				if nown != "" and nown != tag and nown != "REB" and state.countries.has(nown):
					return nown
		return ""
	return w


func evaluate_trigger(state: Node, tag: String, prov_id: int, nodes: Array) -> bool:
	if not state.countries.has(tag):
		return false
	for node in nodes:
		if not _eval_node(state, tag, prov_id, node):
			return false
	return true


func _eval_node(state: Node, tag: String, prov_id: int, node: Dictionary) -> bool:
	var op: String = str(node.get("op", ""))
	if op == "AND":
		for ch in node.get("children", []):
			if not _eval_node(state, tag, prov_id, ch):
				return false
		return true
	if op == "OR":
		var children: Array = node.get("children", [])
		if children.is_empty():
			return true
		for ch in children:
			if _eval_node(state, tag, prov_id, ch):
				return true
		return false
	if op == "NOT":
		for ch in node.get("children", []):
			if _eval_node(state, tag, prov_id, ch):
				return false
		return true

	var val_s: String = str(node.get("val", ""))
	var who_s: String = str(node.get("who", ""))
	var c: Dictionary = state.countries[tag]
	var pst: Dictionary = state.provinces.get(prov_id, {}) if prov_id > 0 else {}
	var dip: DiplomacySystem = state.diplomacy_sys

	match op:
		"tag":
			return tag == val_s.to_upper()
		"has_country_flag":
			return bool(state.country_flags.get(tag, {}).get(val_s, false))
		"has_global_flag":
			return bool(state.global_flags.get(val_s, false))
		"has_province_flag":
			return bool(state.province_flags.get(prov_id, {}).get(val_s, false))
		"has_active_disaster":
			return str(state.active_disasters.get(tag, "")) == val_s
		"has_any_disaster":
			return state.active_disasters.has(tag) == (val_s == "yes")
		"completed_disaster":
			return bool(state.completed_disasters.get(tag, {}).get(val_s, false))
		"idea_group":
			return _has_idea_group(c, val_s)
		"exists":
			return state.countries.has(val_s.to_upper())
		"owns":
			return int(float(val_s)) in c.get("provinces", [])
		"is_monarchy":
			var gov: Dictionary = GameData.get_government_info(dip.get_country_government(state, tag))
			return bool(gov.get("monarchy", false)) == (val_s == "yes")
		"legitimacy":
			return float(c.get("legitimacy", 100.0)) >= float(val_s)
		"religious_unity":
			return state.get_religious_unity(tag) >= float(val_s)
		"overextension":
			return state.get_overextension(tag) >= float(val_s)
		"has_colonies":
			for pid in c.get("provinces", []):
				if bool(state.provinces.get(pid, {}).get("is_colony", false)):
					return val_s == "yes"
			return val_s == "no"
		"max_year":
			return GameClock.year <= int(float(val_s))
		"year":
			return GameClock.year >= int(float(val_s))
		"war":
			var at_w: bool = not dip.get_wars_of(state, tag).is_empty()
			return at_w == (val_s == "yes")
		"war_with":
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and state.are_at_war(tag, tgt)
		"truce_with":
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and dip.has_truce(state, tag, tgt)
		"marriage_with":
			if val_s.to_lower() == "any" or val_s.to_lower() == "yes":
				return not dip.get_royal_marriages_of(state, tag).is_empty()
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and dip.has_royal_marriage(state, tag, tgt)
		"alliance_with":
			if val_s.to_lower() == "any" or val_s.to_lower() == "yes":
				return not dip.get_allies_of(state, tag).is_empty()
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and dip.are_allied(state, tag, tgt)
		"vassal_of":
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and dip.get_overlord(state, tag) == tgt
		"num_of_vassals":
			return dip.get_vassals_of(state, tag).size() >= int(float(val_s))
		"num_of_unions":
			return dip.get_union_juniors(state, tag).size() >= int(float(val_s))
		"senior_union_with":
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and dip.is_senior_union_with(state, tag, tgt)
		"junior_union_with":
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and dip.is_senior_union_with(state, tgt, tag)
		"is_lesser_in_union":
			var is_less: bool = dip.is_lesser_in_union(state, tag)
			return is_less == (val_s.to_lower() == "yes")
		"relation":
			var tgt := _resolve_scope_tag(state, tag, who_s if who_s != "" else "OVERLORD")
			if tgt == "" or tgt == tag:
				return false
			return dip.get_relation(state, tag, tgt) >= int(float(val_s))
		"casus_belli":
			if val_s.to_lower() == "yes" or val_s.to_lower() == "any":
				for ot_v in state.countries:
					var ot := str(ot_v)
					if ot != tag and dip.get_casus_belli(state, tag, ot) != "":
						return true
				return false
			var tgt := _resolve_scope_tag(state, tag, val_s)
			return tgt != "" and dip.get_casus_belli(state, tag, tgt) != ""
		"regency":
			var is_reg: bool = false
			if state.authenticity_sys != null and state.authenticity_sys.monarchs.has(tag):
				is_reg = bool((state.authenticity_sys.monarchs[tag] as Dictionary).get("regency", false))
			return is_reg == (val_s.to_lower() == "yes")
		"stability":
			return int(c.get("stability", 0)) >= int(float(val_s))
		"prestige":
			var req_p: float = float(val_s)
			var thresh_p: float = req_p * 100.0 if absf(req_p) <= 1.0 else req_p
			return float(c.get("prestige", 0.0)) >= thresh_p
		"badboy", "reputation":
			var req_bb: float = float(val_s)
			var thresh_bb: float = req_bb * 25.0 if absf(req_bb) <= 1.0 else req_bb
			return float(c.get("badboy", 0.0)) >= thresh_bb
		"treasury":
			return state.is_player(tag) or float(c.get("treasury", 0.0)) >= float(val_s)
		"years_of_income":
			var yr_inc := maxf(1.0, float(c.get("monthly_tax", 1.0)) * 12.0)
			return state.is_player(tag) or float(c.get("treasury", 0.0)) >= yr_inc * float(val_s)
		"religion":
			var rel := str(pst.get("religion", c.get("religion", ""))) if prov_id > 0 else str(c.get("religion", ""))
			return rel == val_s
		"religion_group":
			var rel := str(pst.get("religion", c.get("religion", ""))) if prov_id > 0 else str(c.get("religion", ""))
			var rgrp := GameData.get_religion_group(rel)
			return rgrp == val_s
		"government":
			return dip.get_country_government(state, tag) == val_s
		"num_of_cities":
			return (c.get("provinces", []) as Array).size() >= int(float(val_s))
		"inflation":
			return float(c.get("inflation", 0.0)) >= float(val_s)
		"war_exhaustion":
			return float(c.get("war_exhaustion", 0.0)) >= float(val_s)
		"idea":
			return val_s in (c.get("ideas", []) as Array)
		"advisor":
			for adv in c.get("advisors", []):
				if str(adv.get("id", "")) == val_s:
					return true
			return false
		"base_tax":
			return float(pst.get("base_tax", 0.0)) >= float(val_s)
		"trade_goods":
			return str(pst.get("trade_goods", "")) == val_s
		"revolt_risk":
			return float(pst.get("revolt_risk", 0.0)) >= float(val_s)
		"manpower_percentage":
			var mx := maxf(1.0, float(c.get("max_manpower", 1.0)))
			return float(c.get("manpower", 0.0)) / mx >= float(val_s)
		"merchants":
			return float(c.get("merchants", 0.0)) >= float(val_s)
		"diplomats":
			return float(c.get("diplomats", 0.0)) >= float(val_s)
		"colonists":
			return float(c.get("colonists", 0.0)) >= float(val_s)
		"missionaries":
			return float(c.get("missionaries", 0.0)) >= float(val_s)
		"government_tech", "production_tech", "trade_tech", "naval_tech", "land_tech":
			var br := op.replace("_tech", "")
			return state.tech_sys.get_tech_level(state, tag, br) >= int(float(val_s))
		"adm", "dip", "mil":
			var mval: int = 5
			if state.authenticity_sys != null and state.authenticity_sys.monarchs.has(tag):
				mval = int((state.authenticity_sys.monarchs[tag] as Dictionary).get(op, 5))
			return mval >= int(float(val_s))
		"is_capital":
			var cap_id: int = int(c.get("capital", -1))
			return (prov_id > 0 and prov_id == cap_id) == (val_s.to_lower() == "yes")
		"is_core":
			var tgt_c: String = _resolve_scope_tag(state, tag, val_s)
			var cores: Array = pst.get("cores", [])
			return (tgt_c in cores) if prov_id > 0 else false
		"has_building":
			var blds: Array = pst.get("buildings", [])
			return (val_s in blds) if prov_id > 0 else false
		"num_of_ports":
			var ports: int = 0
			for p_v in c.get("provinces", []):
				if GameData.is_coastal(int(p_v)):
					ports += 1
			return ports >= int(float(val_s))
		"num_of_allies":
			return dip.get_allies_of(state, tag).size() >= int(float(val_s))
		"num_of_revolts":
			var rv: int = 0
			for p_v in c.get("provinces", []):
				if not state.army_sys.armies_in_province(state, int(p_v), "REB").is_empty():
					rv += 1
			return rv >= int(float(val_s))
		"is_emperor":
			var is_emp: bool = (state.authenticity_sys != null and state.authenticity_sys.hre_emperor == tag)
			return is_emp == (val_s.to_lower() == "yes")
		_:
			if op in POLICY_KEYS:
				var pval := int((c.get("policies", {}) as Dictionary).get(op, 0))
				return pval >= int(float(val_s))
			return true


func find_valid_event_for(state: Node, tag: String) -> Dictionary:
	for ev in GameData.events:
		if str(ev.get("type", "country")) != "country":
			continue
		if evaluate_trigger(state, tag, -1, ev.get("trigger", [])):
			return ev
	if not GameData.events.is_empty():
		return GameData.events[0]
	return {}


func find_event_by_key(ev_key: String) -> Dictionary:
	if GameData.eu4_events_by_key.has(ev_key):
		return GameData.eu4_events_by_key[ev_key]
	if not ev_key.is_empty():
		for ev: Dictionary in GameData.events:
			if ev.get("key") == ev_key:
				return ev
	return {}


func find_event_by_id(eid: int) -> Dictionary:
	if GameData.eu4_events_by_id.has(eid):
		return GameData.eu4_events_by_id[eid]
	for ev in GameData.events:
		if int(ev.get("id", -1)) == eid:
			return ev
	return {}


func _event_reference(value: Variant) -> Dictionary:
	if value is int or value is float or str(value).is_valid_int():
		return find_event_by_id(int(value))
	return find_event_by_key(str(value))


func _schedule(state: Node, ev: Dictionary, tag: String, pid: int, days: int) -> void:
	if not ev.is_empty():
		state.scheduled_events.append({
			"due_day": GameClock.total_days + maxi(0, days), "event_id": int(ev["id"]),
			"event_key": str(ev.get("key", "")), "tag": tag, "province_id": pid,
		})


func on_day_passed(state: Node) -> void:
	if _dispatching or state.scheduled_events.is_empty():
		return
	_dispatching = true
	var index: int = 0
	# La IA puede encadenar sucesos de plazo cero durante el despacho.
	var remaining: int = state.scheduled_events.size() + 64
	while index < state.scheduled_events.size() and remaining > 0:
		var item: Dictionary = state.scheduled_events[index]
		var tag: String = str(item["tag"])
		if int(item["due_day"]) > GameClock.total_days or _player_busy(state, tag):
			index += 1
			continue
		state.scheduled_events.remove_at(index)
		remaining -= 1
		var ev: Dictionary = find_event_by_key(str(item.get("event_key", "")))
		if ev.is_empty():
			ev = find_event_by_id(int(item.get("event_id", -1)))
		fire_event(state, tag, ev, int(item.get("province_id", -1)))
	_dispatching = false


func _player_busy(state: Node, tag: String) -> bool:
	return state.is_player(tag) and not state.pending_player_event.is_empty()


func _already_fired(state: Node, ev: Dictionary) -> bool:
	return bool(ev.get("fire_only_once", false)) and state.fired_once_events.has(str(ev.get("key", int(ev.get("id", 0)))))


func fire_event(state: Node, tag: String, ev: Dictionary, prov_id: int = -1) -> bool:
	if ev.is_empty() or not state.countries.has(tag):
		return false
	if _player_busy(state, tag) or _already_fired(state, ev):
		return false
	var eid: int = int(ev.get("id", 0))
	if bool(ev.get("fire_only_once", false)):
		state.fired_once_events[str(ev.get("key", eid))] = true
	state.event_cooldowns["%s|%d" % [tag, eid]] = GameClock.total_days + 1825

	if state.is_player(tag):
		_last_player_event_day = GameClock.total_days
		state.pending_player_event = {
			"event": ev,
			"tag": tag,
			"province_id": prov_id,
		}
		GameClock.push_event_pause()
		state.player_event_triggered.emit(state.pending_player_event)
		return true

	# IA: elige opcion ponderada por ai_chance
	var opts: Array = ev.get("options", [])
	if opts.is_empty():
		return false
	var total_w := 0.0
	for o in opts:
		total_w += maxf(1.0, float(o.get("ai_chance", 50.0)))
	var roll := randf() * total_w
	var chosen := 0
	var acc := 0.0
	for i in opts.size():
		acc += maxf(1.0, float(opts[i].get("ai_chance", 50.0)))
		if roll <= acc:
			chosen = i
			break
	apply_option(state, tag, ev, chosen, prov_id)
	on_day_passed(state)
	return true


func resolve_player_event(state: Node, option_idx: int) -> Dictionary:
	if state.pending_player_event.is_empty():
		return {"ok": false}
	var payload: Dictionary = state.pending_player_event
	var ev: Dictionary = payload["event"]
	var tag := str(payload["tag"])
	var pid := int(payload.get("province_id", -1))
	state.pending_player_event = {}
	var res := apply_option(state, tag, ev, option_idx, pid)
	res["title"] = event_title(state, tag, pid, ev)
	state.player_event_resolved.emit(res)
	on_day_passed(state)
	if state.pending_player_event.is_empty():
		GameClock.pop_event_pause()
	return res


func apply_option(state: Node, tag: String, ev: Dictionary, option_idx: int, prov_id: int = -1) -> Dictionary:
	var opts: Array = ev.get("options", [])
	if opts.is_empty() or not state.countries.has(tag):
		return {"ok": false}
	var idx := clampi(option_idx, 0, opts.size() - 1)
	var opt: Dictionary = opts[idx]
	var c: Dictionary = state.countries[tag]
	var dip: DiplomacySystem = state.diplomacy_sys
	var applied: Array[String] = []
	var dip_dirty: bool = false

	for eff in opt.get("effects", []):
		var op: String = str(eff.get("op", ""))
		var val_raw: Variant = eff.get("val", 0.0)
		var val: float = float(val_raw) if (val_raw is int or val_raw is float) else 0.0
		var val_str: String = str(eff.get("who", val_raw)).strip_edges()
		var eff_target: String = _resolve_scope_tag(state, tag, str(eff.get("who", ""))) if eff.has("who") else tag
		if eff_target == "" or not state.countries.has(eff_target):
			eff_target = tag

		if state.is_player(eff_target):
			state.countries[eff_target]["treasury"] = INF
		match op:
			"set_country_flag", "clr_country_flag", "set_global_flag", "clr_global_flag", "set_province_flag", "clr_province_flag":
				var flags: Dictionary = state.global_flags
				if op.ends_with("country_flag"):
					flags = state.country_flags.get_or_add(eff_target, {})
				elif op.ends_with("province_flag"):
					if prov_id <= 0:
						continue
					flags = state.province_flags.get_or_add(prov_id, {})
				if op.begins_with("set_"):
					flags[str(val_raw)] = true
				else:
					flags.erase(str(val_raw))
				applied.append(format_option_effects({"effects": [eff]}))
			"legitimacy":
				var country: Dictionary = state.countries[eff_target]
				country["legitimacy"] = clampf(float(country.get("legitimacy", 100.0)) + val, 0.0, 100.0)
				applied.append("Legitimidad %+.0f" % val)
			"reform_desire":
				state.reform_desire += val
				applied.append(format_option_effects({"effects": [eff]}))
			"add_core":
				var target_pid: int = int(val) if val > 0 else prov_id
				var core_tag: String = eff_target
				if val_raw is String and str(val_raw).is_valid_int():
					target_pid = int(val_raw)
				elif val_raw is String and state.countries.has(str(val_raw).to_upper()):
					core_tag = str(val_raw).to_upper()
				if state.provinces.has(target_pid):
					var cores: Array = state.provinces[target_pid].get_or_add("cores", [])
					if core_tag not in cores:
						cores.append(core_tag)
						state.tech_sys.refresh_province_revolt_risk(state, target_pid)
					applied.append("Núcleo en %s" % GameData.provinces.get(target_pid, {}).get("name", target_pid))
			"discover_new_world":
				for pid in [482, 483, 484, 485, 486, 488, 489, 490, 491, 492, 493]:
					state.colonial_sys.discover_province(state, eff_target, pid)
					for neighbor in GameData.get_land_neighbors(pid):
						if GameData.is_coastal(neighbor):
							state.colonial_sys.discover_province(state, eff_target, neighbor)
					for sea in GameData.get_sea_neighbors(pid):
						state.colonial_sys.discover_province(state, eff_target, sea)
				applied.append("Descubrimiento del Nuevo Mundo")
			"trigger_event":
				_schedule(state, _event_reference(val_raw), eff_target, prov_id, int(eff.get("days", 0)))
				applied.append(format_option_effects({"effects": [eff]}))
			"stability":
				state.tech_sys.change_stability(state, eff_target, int(round(val)))
				applied.append("Estabilidad %+d" % int(round(val)))
			"prestige":
				var dp: float = val * 100.0 if absf(val) <= 1.0 else val
				state.countries[eff_target]["prestige"] = clampf(float(state.countries[eff_target].get("prestige", 0.0)) + dp, -100.0, 100.0)
				applied.append("Prestigio %+.0f" % dp)
			"badboy", "reputation":
				state.countries[eff_target]["badboy"] = maxf(0.0, float(state.countries[eff_target].get("badboy", 0.0)) + val)
				applied.append("Infamia %+.1f" % val)
			"treasury":
				if not state.is_player(eff_target):
					state.countries[eff_target]["treasury"] = maxf(0.0, float(state.countries[eff_target].get("treasury", 0.0)) + val)
				else:
					state.countries[eff_target]["treasury"] = INF
				applied.append("Tesoro %+.0f" % val)
			"years_of_income":
				var eff_c: Dictionary = state.countries[eff_target]
				var yr_inc := maxf(10.0, float(eff_c.get("monthly_tax", 1.0)) * 12.0)
				var delta := yr_inc * val
				if not state.is_player(eff_target):
					eff_c["treasury"] = maxf(0.0, float(eff_c.get("treasury", 0.0)) + delta)
				else:
					eff_c["treasury"] = INF
				applied.append("Ingresos %+.0f ducados" % delta)
			"inflation":
				if not state.is_player(tag):
					c["inflation"] = maxf(0.0, float(c.get("inflation", 0.0)) + val)
				applied.append("Inflación %+.1f%%" % val)
			"war_exhaustion":
				c["war_exhaustion"] = clampf(float(c.get("war_exhaustion", 0.0)) + val, 0.0, 20.0)
				applied.append("Fatiga %+.1f" % val)
			"manpower":
				var mx := float(c.get("max_manpower", 2000.0))
				c["manpower"] = clampf(float(c.get("manpower", 0.0)) + val * 1000.0, 0.0, mx)
				applied.append("Reservas %+.0f" % (val * 1000.0))
			"diplomats", "merchants", "colonists", "missionaries":
				var mx_k := "max_" + op
				c[op] = clampf(float(c.get(op, 0.0)) + val, 0.0, float(c.get(mx_k, 5.0)))
				applied.append(format_option_effects({"effects": [eff]}))
			"government_tech", "production_tech", "trade_tech", "naval_tech", "land_tech":
				state.tech_sys.add_tech_investment(state, tag, op.replace("_tech", ""), maxf(0.0, val))
				applied.append("%s %+.0f" % [TECH_LABELS[op], val])
			"prov_base_tax", "base_tax":
				var tpid := prov_id
				if tpid <= 0:
					var plist: Array = c.get("provinces", [])
					if not plist.is_empty():
						tpid = int(plist[0])
				if tpid > 0 and state.provinces.has(tpid):
					var nbt := maxf(1.0, float(state.provinces[tpid].get("base_tax", 1.0)) + val)
					state.provinces[tpid]["base_tax"] = nbt
					applied.append("Impuesto base %+.0f" % val)
			"spawn_rebels":
				var tpid := prov_id
				if tpid <= 0:
					var plist: Array = c.get("provinces", [])
					if not plist.is_empty():
						tpid = int(plist[0])
				if tpid > 0:
					state.tech_sys.spawn_rebel_army(state, tpid, maxi(1, int(round(val))))
					applied.append("Revuelta rebelde")
			"revolt_risk":
				var tpid := prov_id
				if tpid <= 0:
					tpid = int(c.get("capital", -1))
				if tpid > 0 and state.provinces.has(tpid):
					state.provinces[tpid]["revolt_risk"] = maxf(0.0, float(state.provinces[tpid].get("revolt_risk", 0.0)) + val)
					applied.append("Riesgo revuelta %+.0f" % val)
			"army_tradition":
				c["army_tradition"] = clampf(float(c.get("army_tradition", 0.0)) + val * 100.0, 0.0, 100.0)
				applied.append("Tradición militar %+.0f" % (val * 100.0))
			"navy_tradition":
				c["navy_tradition"] = clampf(float(c.get("navy_tradition", 0.0)) + val * 100.0, 0.0, 100.0)
				applied.append("Tradición naval %+.0f" % (val * 100.0))
			"change_religion":
				var nrel := str(val_raw).strip_edges().to_lower()
				if nrel != "" and nrel != "heretic" and nrel != "owner" and GameData.internal_data.get("religions", {}).has(nrel):
					if prov_id > 0 and state.provinces.has(prov_id):
						state.provinces[prov_id]["religion"] = nrel
						state.tech_sys.refresh_province_revolt_risk(state, prov_id)
					else:
						c["religion"] = nrel
						state.tech_sys.recalculate_country_modifiers(state, tag)
						state.tech_sys.refresh_country_revolt_risk(state, tag)
					applied.append("Religión: %s" % GameData.religion_name(nrel))
			"change_government":
				var ngov := str(val_raw).strip_edges().to_lower()
				if ngov != "":
					c["government"] = ngov
					applied.append("Gobierno: %s" % ngov.replace("_", " ").capitalize())
			# --- Efectos diplomaticos y dinasticos sincronizados ---
			"relation":
				var other := _resolve_scope_tag(state, tag, str(eff.get("who", "OVERLORD")))
				if other != "" and other != tag and state.countries.has(other):
					dip.change_relation(state, tag, other, int(round(val)))
					applied.append("Relación con %s %+d" % [GameData.country_name(other), int(round(val))])
					dip_dirty = true
			"create_marriage":
				var other := _resolve_scope_tag(state, tag, val_str)
				if other != "" and other != tag and state.countries.has(other):
					var pk: String = dip.pair_key(tag, other)
					state.royal_marriages[pk] = true
					var mname := ""
					if state.authenticity_sys != null and state.authenticity_sys.monarchs.has(tag):
						mname = str(state.authenticity_sys.monarchs[tag].get("name", ""))
					state.royal_marriage_origins[pk] = {"proposer": tag, "monarch": mname}
					dip.change_relation(state, tag, other, 20)
					applied.append("Matrimonio Real con %s" % GameData.country_name(other))
					dip_dirty = true
			"create_alliance":
				var other := _resolve_scope_tag(state, tag, val_str)
				if other != "" and other != tag and state.countries.has(other):
					state.alliances[dip.pair_key(tag, other)] = true
					dip.change_relation(state, tag, other, 25)
					applied.append("Alianza con %s" % GameData.country_name(other))
					dip_dirty = true
			"vassalize":
				var other := _resolve_scope_tag(state, tag, val_str)
				if other != "" and other != tag and state.countries.has(other):
					state.vassals[other] = tag
					state.vassal_since[other] = GameClock.total_days
					dip.change_relation(state, tag, other, 25)
					applied.append("Vasallaje sobre %s" % GameData.country_name(other))
					dip_dirty = true
			"create_union":
				var other := _resolve_scope_tag(state, tag, val_str)
				if other != "" and other != tag and state.countries.has(other):
					dip.create_personal_union(state, tag, other, true)
					applied.append("Unión Personal sobre %s" % GameData.country_name(other))
					dip_dirty = true
			"break_union":
				var other := _resolve_scope_tag(state, tag, val_str)
				var j_to_break := other if (other != "" and dip.is_lesser_in_union(state, other)) else tag
				if dip.break_personal_union(state, j_to_break, "evento histórico"):
					applied.append("Fin de Unión Personal (%s)" % GameData.country_name(j_to_break))
					dip_dirty = true
			"inherit":
				var other := _resolve_scope_tag(state, tag, val_str)
				if other != "" and other != tag and state.countries.has(other):
					var inh: Dictionary = dip.inherit_country(state, tag, other, true, false)
					if bool(inh.get("ok", false)):
						applied.append("Herencia directa de %s" % GameData.country_name(other))
						dip_dirty = true
			"casus_belli":
				var other := _resolve_scope_tag(state, tag, val_str)
				if other != "" and other != tag and state.countries.has(other):
					var dur_d: int = int(eff.get("days", 730))
					dip.grant_casus_belli(state, tag, other, str(eff.get("reason", "Evento histórico")), dur_d)
					applied.append("Casus Belli contra %s" % GameData.country_name(other))
					dip_dirty = true
			"war":
				var other := _resolve_scope_tag(state, tag, val_str)
				if other != "" and other != tag and state.countries.has(other):
					state.truces.erase(dip.pair_key(tag, other))
					if dip.declare_war(state, tag, other, false, {"cb": "Evento histórico", "skip_stab_hit": true}):
						applied.append("Guerra contra %s" % GameData.country_name(other))
						dip_dirty = true
			_:
				if op in POLICY_KEYS:
					var pols: Dictionary = c.get("policies", {})
					pols[op] = clampi(int(pols.get(op, 0)) + int(round(val)), -5, 5)
					state.tech_sys.recalculate_country_modifiers(state, tag)
					applied.append(format_option_effects({"effects": [eff]}))

	# Regla fija: el jugador humano conserva siempre tesoro infinito
	if state.is_player(tag):
		c["treasury"] = INF

	if dip_dirty:
		state.economy.recalculate_all(state)
		state.diplomacy_changed.emit()
		if state.authenticity_sys != null and (state.is_player(tag) or not applied.is_empty()):
			if state.is_player(tag):
				state.authenticity_sys.add_log(state, "event", "%s: %s." % [
					event_title(state, tag, prov_id, ev), ", ".join(applied)])
	else:
		state.economy.recalculate_country(tag, state)
	state.economy_updated.emit()
	state.internal_changed.emit()
	state.event_history.append({"event_id": int(ev.get("id", 0)), "tag": tag, "option": idx, "applied": applied})
	return {"ok": true, "event_id": int(ev.get("id", 0)), "tag": tag, "option": idx, "applied": applied}


func format_option_effects(opt: Dictionary) -> String:
	var parts: Array[String] = []
	for eff in opt.get("effects", []):
		var op: String = str(eff.get("op", ""))
		var val_raw: Variant = eff.get("val", 0.0)
		var val: float = float(val_raw) if (val_raw is int or val_raw is float) else 0.0
		var who_s: String = str(eff.get("who", val_raw))
		if GameData.countries.has(who_s):
			who_s = GameData.country_name(who_s)
		match op:
			"set_country_flag", "clr_country_flag", "set_global_flag", "clr_global_flag", "set_province_flag", "clr_province_flag":
				var scope: String = "nacional" if op.contains("country") else ("provincial" if op.contains("province") else "mundial")
				var milestone: String = str(GameData.eu4_flag_titles.get(str(val_raw), str(val_raw).capitalize()))
				parts.append("%s hito %s · %s" % ["Activar" if op.begins_with("set") else "Retirar", scope, milestone])
			"legitimacy": parts.append("Legitimidad %+.0f" % val)
			"reform_desire": parts.append("Deseo de reforma %+.0f%%" % (val * 100.0))
			"add_core": parts.append("Añadir núcleo" + (" en %s" % GameData.provinces.get(int(val), {}).get("name", int(val)) if val > 0 else ""))
			"discover_new_world": parts.append("Descubrir el Nuevo Mundo")
			"trigger_event":
				var next: Dictionary = _event_reference(val_raw)
				var delay: int = int(eff.get("days", 0))
				parts.append("%s%s" % [next.get("title", "Nuevo evento"), " en %d días" % delay if delay > 0 else ""])
			"stability": parts.append("Estabilidad %+d" % int(round(val)))
			"prestige": parts.append("Prestigio %+.0f" % (val * 100.0 if absf(val) <= 1.0 else val))
			"badboy", "reputation": parts.append("Infamia %+.1f" % val)
			"treasury": parts.append("Tesoro %+.0f" % val)
			"years_of_income": parts.append("%+.0f%% ingresos anuales" % (val * 100.0))
			"inflation": parts.append("Inflación %+.1f%%" % val)
			"war_exhaustion": parts.append("Fatiga %+.1f" % val)
			"manpower": parts.append("Reservas %+.0f" % (val * 1000.0))
			"prov_base_tax", "base_tax": parts.append("Impuesto prov. %+.0f" % val)
			"spawn_rebels": parts.append("Revuelta (%d reg.)" % maxi(1, int(round(val))))
			"revolt_risk": parts.append("Riesgo revuelta %+.0f" % val)
			"army_tradition": parts.append("Trad. militar %+.0f" % (val * 100.0 if absf(val) <= 1.0 else val))
			"navy_tradition": parts.append("Trad. naval %+.0f" % (val * 100.0 if absf(val) <= 1.0 else val))
			"diplomats": parts.append("Diplomáticos %+.0f" % val)
			"merchants": parts.append("Mercaderes %+.0f" % val)
			"colonists": parts.append("Colonos %+.0f" % val)
			"missionaries": parts.append("Misioneros %+.0f" % val)
			"government_tech", "production_tech", "trade_tech", "naval_tech", "land_tech":
				parts.append("%s %+.0f" % [TECH_LABELS[op], val])
			"change_religion": parts.append("Religión: %s" % GameData.religion_name(str(val_raw)))
			"change_government": parts.append("Cambio de gobierno")
			"relation": parts.append("Relación %+d" % int(round(val)))
			"create_marriage": parts.append("Matrimonio Real (%s)" % who_s)
			"create_alliance": parts.append("Alianza (%s)" % who_s)
			"vassalize": parts.append("Vasallizar (%s)" % who_s)
			"create_union": parts.append("Unión Personal (%s)" % who_s)
			"break_union": parts.append("Romper Unión Personal")
			"inherit": parts.append("Heredar (%s)" % who_s)
			"casus_belli": parts.append("Casus Belli")
			"war": parts.append("Guerra vs %s" % who_s)
			_:
				for policy in GameData.internal_data.get("policies", []):
					if policy["id"] == op:
						parts.append("%s / %s %+d" % [policy["left_name"], policy["right_name"], int(round(val))])
						break
	return ", ".join(parts)


# Las partidas antiguas conservan una copia del evento. Recuperar solo sus textos.
func event_title(state: Node, tag: String, pid: int, ev: Dictionary, base: Dictionary = {}) -> String:
	if base.is_empty():
		base = find_event_by_id(int(ev.get("id", -1)))
	var title: String = format_event_text(state, tag, pid, str(base.get("title", ev.get("title", ""))))
	if title.is_empty():
		return GameData.country_name(tag) + " — " + str(GameClock.year)
	return title


func _resolve_event_keys(raw: String) -> String:
	var txt: String = raw
	if raw.containsn("situación política en") and raw.containsn("requiere tu atención directa"):
		return ""
	if raw.containsn("EVT"):
		var keys := RegEx.create_from_string("(?i)EVT(NAME|DESC|OPT)([A-Z]?)([0-9]+)")
		for hit in keys.search_all(raw):
			var base: Dictionary = find_event_by_id(hit.get_string(3).to_int())
			var value: String = ""
			match hit.get_string(1).to_upper():
				"NAME": value = str(base.get("title", ""))
				"DESC": value = str(base.get("desc", ""))
				"OPT":
					var letter: String = hit.get_string(2).to_upper()
					var index: int = letter.unicode_at(0) - 65 if not letter.is_empty() else 0
					var opts: Array = base.get("options", [])
					if index >= 0 and index < opts.size():
						value = str(opts[index].get("name", ""))
			txt = txt.replace(hit.get_string(), value)
		txt = RegEx.create_from_string("(?i)EVT(?:NAME|DESC|OPT)[A-Z0-9_]*").sub(txt, "", true)
	if txt.containsn("opciones"):
		txt = RegEx.create_from_string("(?i)\\b1\\s+opciones\\b").sub(txt, "1 opción", true)
	return txt.strip_edges()


func format_event_text(state: Node, tag: String, prov_id: int, raw_text: String, use_bbcode: bool = false, from_tag: String = "") -> String:
	var txt: String = _resolve_event_keys(raw_text)
	if txt == "":
		return ""
	var c: Dictionary = state.countries.get(tag, {})
	var cname: String = GameData.country_name(tag)
	var cadj: String = GameData.country_adjective(tag)
	var cap_pid: int = int(c.get("capital", -1))
	if cap_pid <= 0:
		var plist: Array = c.get("provinces", [])
		if not plist.is_empty():
			cap_pid = int(plist[0])
	var cap_name: String = str(GameData.provinces.get(cap_pid, {}).get("name", cname))
	var use_pid: int = prov_id if (prov_id > 0 and GameData.provinces.has(prov_id)) else cap_pid
	var prov_name: String = str(GameData.provinces.get(use_pid, {}).get("name", cap_name))
	var owner_tag: String = str(state.provinces.get(use_pid, {}).get("owner", tag))
	var owner_name: String = GameData.country_name(owner_tag) if owner_tag != "" else cname
	var rel_id: String = str(state.provinces.get(use_pid, {}).get("religion", c.get("religion", "catholic")))
	var rel_name: String = GameData.religion_name(rel_id)
	var cult_id: String = str(state.provinces.get(use_pid, {}).get("culture", GameData.countries.get(tag, {}).get("primary_culture", "")))
	var cult_name: String = GameData.culture_name(cult_id)

	var monarch_name: String = "nuestro soberano"
	var monarch_title: String = "Su Majestad"
	if state.authenticity_sys != null and state.authenticity_sys.monarchs.has(tag):
		var m: Dictionary = state.authenticity_sys.monarchs[tag]
		if bool(m.get("regency", false)):
			monarch_name = "el Consejo de Regencia"
			monarch_title = "el Consejo de Regencia"
		else:
			monarch_name = ("%s %s" % [str(m.get("name", "Soberano")), str(m.get("dynasty", ""))]).strip_edges()
	var gov_info: Dictionary = GameData.get_government_info(state.diplomacy_sys.get_country_government(state, tag))
	if bool(gov_info.get("republic", false)):
		monarch_title = "Su Excelencia"

	var f_tag: String = from_tag
	if f_tag == "":
		f_tag = state.diplomacy_sys.get_union_senior(state, tag)
	if f_tag == "":
		f_tag = _resolve_scope_tag(state, tag, "NEIGHBOR")
	var from_name: String = GameData.country_name(f_tag) if f_tag != "" else "un reino vecino"

	# Consejeros reales contratados o titulos historicos en espanol
	var adv_names := {
		"$TREASURER$": "el Tesorero Real",
		"$PHILOSOPHER$": "el Filósofo de la Corte",
		"$NATURAL_SCIENTIST$": "el Erudito Natural",
		"$STATESMAN$": "el Estadista Real",
		"$ARTIST$": "el Maestro de las Artes",
		"$DIPLOMAT$": "el Canciller Diplomático",
		"$THEOLOGIAN$": "el Teólogo de la Corte",
		"$ARMY_REFORMER$": "el Reformador Militar",
		"$NAVAL_REFORMER$": "el Almirante Reformador",
		"$TRADER$": "el Consejero de Comercio",
		"$MASTER_OF_MINT$": "el Maestro de la Casa de Moneda",
		"$COLONIAL_GOVERNOR$": "el Gobernador Colonial",
		"$SPYMASTER$": "el Jefe de Espías",
		"$COMMANDANT$": "el Comandante de la Guardia",
		"$GRAND_CAPTAIN$": "el Gran Capitán",
		"$INQUISITOR$": "el Gran Inquisidor",
	}
	for adv in c.get("advisors", []):
		var ak := "$%s$" % str((adv as Dictionary).get("id", "")).to_upper()
		var an := str((adv as Dictionary).get("name", ""))
		if an != "" and adv_names.has(ak):
			adv_names[ak] = an

	var repl := {
		"$COUNTRY$": cname,
		"$COUNTRY_ADJ$": cadj,
		"$FROMCOUNTRY$": from_name,
		"$FROM$": from_name,
		"$MONARCH$": monarch_name,
		"$MONARCHTITLE$": monarch_title,
		"$PROVINCENAME$": prov_name,
		"$PROVINCE$": prov_name,
		"$CAPITAL$": cap_name,
		"$RELIGION$": rel_name,
		"$YEAR$": str(GameClock.year),
		"$OWNER$": owner_name,
		"$CULTURE$": cult_name,
		"$LIKELYREBELS$": "rebeldes",
		"$EMPEROR$": GameData.country_name(state.authenticity_sys.hre_emperor) if state.authenticity_sys != null else "el Emperador",
	}
	for k in repl:
		if txt.contains(k):
			txt = txt.replace(k, str(repl[k]))
	for ak in adv_names:
		if txt.contains(ak):
			txt = txt.replace(ak, str(adv_names[ak]))

	# Limpiar cualquier variable $DESCONOCIDA$ restante para garantizar 0 simbolos '$' sueltos
	var rx_var := RegEx.new()
	rx_var.compile("\\$[A-Za-z0-9_]+\\$")
	txt = rx_var.sub(txt, cname, true)
	txt = txt.replace("$", "")

	# Convertir codigos de color Paradox (§Y, §R, §G, §B, §W, §!) a BBCode limpio o texto plano
	if use_bbcode:
		var out_bb := ""
		var open_col: bool = false
		var i: int = 0
		var n: int = txt.length()
		while i < n:
			if txt[i] == "§" and i + 1 < n:
				var code := txt[i + 1]
				if open_col:
					out_bb += "[/color]"
					open_col = false
				match code:
					"Y": out_bb += "[color=#8a5800]"; open_col = true
					"R": out_bb += "[color=#991a1a]"; open_col = true
					"G": out_bb += "[color=#1b6b2c]"; open_col = true
					"B": out_bb += "[color=#1d4e89]"; open_col = true
					"W", "!", "b", "g", "r", "y":
						pass
				i += 2
				continue
			out_bb += txt[i]
			i += 1
		if open_col:
			out_bb += "[/color]"
		txt = out_bb
	else:
		var rx_sec := RegEx.new()
		rx_sec.compile("§[A-Za-z!]")
		txt = rx_sec.sub(txt, "", true)
		txt = txt.replace("§", "")

	return txt.strip_edges()


func trigger_on_action(state: Node, action_name: String, tag: String, prov_id: int = -1, force: bool = false) -> bool:
	var ev: Dictionary = GameData.eu4_triggered_events.get(action_name, {})
	if ev.is_empty() or _player_busy(state, tag) or state.mode != state.Mode.PLAYING:
		return false
	var cooldown: String = tag + "|on_action"
	if not force and GameClock.total_days < int(state.event_cooldowns.get(cooldown, 0)):
		return false
	if not evaluate_trigger(state, tag, prov_id, ev.get("trigger", [])):
		return false
	if not fire_event(state, tag, ev, prov_id):
		return false
	state.event_cooldowns[cooldown] = GameClock.total_days + 365
	return true


func run_pulse(state: Node, pulse_name: String, tag: String, force: bool = false) -> bool:
	if not state.countries.has(tag) or _player_busy(state, tag):
		return false
	var c: Dictionary = state.countries[tag]
	var pool: Array = GameData.eu4_pulses.get(pulse_name, []).duplicate()
	if pulse_name == "on_five_year_pulse":
		for group: String in GameData.eu4_idea_group_events:
			if _has_idea_group(c, group):
				pool.append_array(GameData.eu4_idea_group_events[group]["events"])
	var chosen: Dictionary = {}
	var chosen_pid: int = -1
	var total: float = 0.0
	for ev: Dictionary in pool:
		var cooldown: String = "%s|%d" % [tag, int(ev["id"])]
		if _already_fired(state, ev) or (not force and GameClock.total_days < int(state.event_cooldowns.get(cooldown, 0))):
			continue
		var pid: int = -1
		if ev.get("type") == "province":
			var eligible: Array[int] = []
			for owned in c.get("provinces", []):
				if evaluate_trigger(state, tag, int(owned), ev.get("trigger", [])):
					eligible.append(int(owned))
			if eligible.is_empty():
				continue
			pid = eligible.pick_random()
		elif not evaluate_trigger(state, tag, pid, ev.get("trigger", [])):
			continue
		var weight: float = float(ev.get("weight", 1))
		if ev.get("category") == "idea":
			weight *= 5.0
		for mult: Dictionary in ev.get("weight_multipliers", []):
			if evaluate_trigger(state, tag, pid, mult.get("conditions", [])):
				weight *= float(mult.get("factor", 1.0))
		if weight <= 0.0:
			continue
		total += weight
		if randf() * total < weight or chosen.is_empty():
			chosen = ev
			chosen_pid = pid
	return fire_event(state, tag, chosen, chosen_pid)


func evaluate_dhes_month(state: Node) -> void:
	var fired: Dictionary = {}
	for ev: Dictionary in GameData.eu4_dhe_events:
		if bool(ev.get("is_triggered_only", false)) or _already_fired(state, ev):
			continue
		if GameClock.year < int(ev.get("min_year", 0)) or GameClock.year > int(ev.get("max_year", 9999)):
			continue
		var tags: Array = ev.get("tags", [])
		if tags.is_empty():
			tags = state.countries.keys()
		for tag: String in tags:
			if tag == "REB" or fired.has(tag) or _player_busy(state, tag):
				continue
			if state.countries.get(tag, {}).get("provinces", []).is_empty():
				continue
			if not evaluate_trigger(state, tag, -1, ev.get("trigger", [])):
				continue
			var mtth: float = compute_effective_mtth_days(state, tag, -1, ev)
			if randf() < calc_pulse_probability(mtth, 30) and fire_event(state, tag, ev):
				fired[tag] = true
				if bool(ev.get("fire_only_once", false)):
					break


# La misma evaluación alimenta el panel y el avance mensual.
func _disaster_rules(state: Node, tag: String, definition: Dictionary) -> Dictionary:
	var rules: Array = []
	var delta: float = 0.0
	var can_start: bool = evaluate_trigger(state, tag, -1, definition["can_start"])
	for rule: Dictionary in definition["progress_rules"]:
		var change: float = float(rule["monthly_delta"])
		# Una recuperación explícita puede exigir que ya no se cumpla ninguna causa de inicio.
		if not can_start and (change >= 0.0 or not rule.get("apply_when_blocked", false)):
			continue
		if evaluate_trigger(state, tag, -1, rule["conditions"]):
			delta += change
			rules.append(rule)
	if not can_start and rules.is_empty():
		delta = -2.0
		rules.append({"label": "Han cesado las causas del desastre", "monthly_delta": delta})
	return {"delta": delta, "rules": rules}


func get_disaster_status(state: Node, tag: String) -> Dictionary:
	var active: String = str(state.active_disasters.get(tag, ""))
	var progress: Dictionary = state.disaster_progress.get(tag, {})
	var completed: Dictionary = state.completed_disasters.get(tag, {})
	var watch: Array = []
	var highest: float = 0.0
	for d: Dictionary in GameData.eu4_disasters:
		var key: String = str(d["key"])
		if key == active or completed.has(key) or not evaluate_trigger(state, tag, -1, d["potential"]):
			continue
		var entry: Dictionary = _disaster_rules(state, tag, d)
		entry["key"] = key
		entry["name"] = d["name"]
		entry["progress"] = float(progress.get(key, 0.0))
		if active != "" or (entry["progress"] <= 0.0 and entry["delta"] < 0.0):
			entry["delta"] = 0.0
			entry["rules"] = []
		highest = maxf(highest, entry["progress"])
		watch.append(entry)
	return {"active": active, "watch": watch, "max_progress": highest, "progress": progress}


func _change_disaster(state: Node, tag: String, d: Dictionary, starting: bool) -> void:
	var key: String = str(d["key"])
	if starting:
		state.active_disasters[tag] = key
	else:
		state.active_disasters.erase(tag)
		state.completed_disasters.get_or_add(tag, {})[key] = true
	state.disaster_progress.get_or_add(tag, {})[key] = 100.0 if starting else 0.0
	state.tech_sys.recalculate_country_modifiers(state, tag)
	state.tech_sys.refresh_country_revolt_risk(state, tag)
	state.economy.recalculate_country(tag, state)
	var ev: Dictionary = d["start_event" if starting else "end_event"]
	if state.mode == state.Mode.PLAYING:
		if _player_busy(state, tag):
			_schedule(state, ev, tag, -1, 0)
		else:
			fire_event(state, tag, ev)
	state.disasters_changed.emit()


func step_disasters_month(state: Node) -> void:
	var tags: Array = state.countries.keys()
	tags.sort_custom(func(a: String, b: String) -> bool:
		return float(state.countries[a].get("total_base_tax", 0)) > float(state.countries[b].get("total_base_tax", 0))
	)
	var targets: Dictionary = {state.player_tag: true}
	for tag in tags.slice(0, 16):
		targets[tag] = true
	# Una potencia que pierde territorio debe poder resolver su crisis.
	for tag in state.disaster_progress:
		targets[tag] = true
	for tag in state.active_disasters:
		targets[tag] = true
	for tag: String in targets:
		if tag == "REB" or not state.countries.has(tag):
			continue
		if state.active_disasters.has(tag):
			var active: Dictionary = GameData.eu4_disasters_by_key.get(state.active_disasters[tag], {})
			if active.is_empty():
				continue
			if evaluate_trigger(state, tag, -1, active["can_end"]):
				_change_disaster(state, tag, active, false)
			elif not _player_busy(state, tag) and randf() < 0.12:
				var pulses: Array = active.get("pulse_events", [])
				if not pulses.is_empty():
					fire_event(state, tag, pulses.pick_random())
			continue
		var status: Dictionary = get_disaster_status(state, tag)
		var changed: bool = false
		for entry: Dictionary in status["watch"]:
			var value: float = clampf(float(entry["progress"]) + float(entry["delta"]), 0.0, 100.0)
			if value != entry["progress"]:
				state.disaster_progress.get_or_add(tag, {})[entry["key"]] = value
				changed = true
			if value >= 100.0:
				_change_disaster(state, tag, GameData.eu4_disasters_by_key[entry["key"]], true)
				changed = false
				break
		if changed and state.is_player(tag):
			state.disasters_changed.emit()


func save_timing() -> Dictionary:
	return {"pulses": _pulse_days, "last_player": _last_player_event_day, "cursor": _ai_cursor}


func restore_timing(data: Dictionary, elapsed: int) -> void:
	_last_player_event_day = int(data.get("last_player", -999))
	_ai_cursor = int(data.get("cursor", 0))
	for pulse: String in PULSE_INTERVALS:
		var interval: int = int(PULSE_INTERVALS[pulse])
		var saved: Dictionary = data.get("pulses", {})
		_pulse_days[pulse] = int(saved.get(pulse, elapsed - elapsed % interval))
		_pulse_days["player:" + pulse] = int(saved.get("player:" + pulse, _pulse_days[pulse]))


func on_month_passed(state: Node) -> void:
	if state.mode != state.Mode.PLAYING:
		return
	step_disasters_month(state)
	evaluate_dhes_month(state)
	for pulse: String in PULSE_INTERVALS:
		var interval: int = int(PULSE_INTERVALS[pulse])
		var elapsed: int = GameClock.total_days
		if elapsed - int(_pulse_days.get(pulse, 0)) >= interval:
			_pulse_days[pulse] = elapsed - elapsed % interval
			for tag: String in state.countries.keys():
				if tag != "REB" and not state.is_player(tag) and not state.countries[tag].get("provinces", []).is_empty():
					run_pulse(state, pulse, tag)
		# Los pulsos simultáneos esperan un mes libre sin acumular ventanas.
		var player_key: String = "player:" + pulse
		if elapsed - int(_pulse_days.get(player_key, 0)) >= interval and state.pending_player_event.is_empty():
			_pulse_days[player_key] = elapsed - elapsed % interval
			run_pulse(state, pulse, state.player_tag)
	_run_base_events(state)


func _run_base_events(state: Node) -> void:
	if GameData.events.is_empty():
		return
	var n_ev: int = GameData.events.size()
	var targets: Array[String] = []
	if state.player_tag != "" and state.pending_player_event.is_empty() \
			and (GameClock.total_days - _last_player_event_day) >= 120:
		targets.append(state.player_tag)
	var all_tags: Array = state.countries.keys()
	if not all_tags.is_empty():
		for i in mini(4, all_tags.size()):
			var t := str(all_tags[(_ai_cursor + i) % all_tags.size()])
			if t != state.player_tag:
				targets.append(t)
		_ai_cursor = (_ai_cursor + 4) % all_tags.size()

	for tag in targets:
		var fired := false
		for _try in 3:
			var ev: Dictionary = GameData.events[randi() % n_ev]
			var eid := int(ev.get("id", 0))
			var cd_k := "%s|%d" % [tag, eid]
			if GameClock.total_days < int(state.event_cooldowns.get(cd_k, 0)):
				continue
			var pid := -1
			if str(ev.get("type", "country")) == "province":
				var plist: Array = state.countries[tag].get("provinces", [])
				if plist.is_empty():
					continue
				pid = int(plist[randi() % plist.size()])
			if not evaluate_trigger(state, tag, pid, ev.get("trigger", [])):
				continue
			var eff_days := compute_effective_mtth_days(state, tag, pid, ev)
			var prob := calc_pulse_probability(eff_days, 30)
			if randf() < prob:
				if state.is_player(tag):
					_last_player_event_day = GameClock.total_days
				fire_event(state, tag, ev, pid)
				fired = true
				break
		if fired and state.is_player(tag):
			break
