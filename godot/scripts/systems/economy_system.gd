class_name EconomySystem
extends RefCounted
## Sistema de economia mensual: impuestos base y mantenimiento terrestre, naval y colonial.
## El jugador humano tiene tesoro infinito; la IA opera con saldo real.

const AI_ANNUAL_INTEREST := 0.04


func _land_maint_factor() -> float:
	return float(GameData.defines.get("land_maintenance_factor", 0.3))


func _regiment_cost(reg_type: String) -> float:
	match reg_type:
		"cavalry":
			return float(GameData.defines.get("cavalry_cost", 21.0))
		"artillery":
			return float(GameData.defines.get("artillery_cost", 30.0))
		_:
			return float(GameData.defines.get("infantry_cost", 9.0))


func _ship_monthly_maint(ship_type: String) -> float:
	match ship_type:
		"big_ship":
			return float(GameData.defines.get("big_ship_cost", 50.0)) * float(GameData.defines.get("big_ship_maint_factor", 0.08)) / 12.0
		"light_ship":
			return float(GameData.defines.get("light_ship_cost", 20.0)) * float(GameData.defines.get("light_ship_maint_factor", 0.08)) / 12.0
		"galley":
			return float(GameData.defines.get("galley_cost", 10.0)) * float(GameData.defines.get("galley_maint_factor", 0.03)) / 12.0
		_:
			return float(GameData.defines.get("transport_cost", 12.0)) * float(GameData.defines.get("transport_maint_factor", 0.02)) / 12.0


func recalculate_country(tag: String, state: Node, idx_cache: Dictionary = {}) -> void:
	if not state.countries.has(tag):
		return
	var c: Dictionary = state.countries[tag]
	var total_tax := 0.0
	var colony_count := 0
	var blds_meta: Dictionary = GameData.internal_data.get("buildings", {})
	var global_tax_mod := float(c.get("modifiers", {}).get("global_tax_modifier", 0.0))
	var prod_eff := maxf(0.10, float(c.get("modifiers", {}).get("production_efficiency", 0.25)))
	var weighted_tax := 0.0
	for pid in c.get("provinces", []):
		if state.provinces.has(pid):
			var pst: Dictionary = state.provinces[pid]
			if bool(pst.get("is_colony", false)):
				colony_count += 1
			else:
				var bt := float(pst.get("base_tax", 0.0))
				var local_mod := 0.0
				var flat_bonus := 0.0
				for bid in pst.get("buildings", []):
					var bm: Dictionary = blds_meta.get(str(bid), {}).get("modifiers", {})
					local_mod += float(bm.get("local_tax_modifier", 0.0))
					flat_bonus += float(bm.get("tax_income", 0.0))
				total_tax += bt
				weighted_tax += maxf(0.1, (bt + flat_bonus) * maxf(0.2, 1.0 + global_tax_mod + local_mod)) + bt * prod_eff * 0.25
	var monthly_tax := weighted_tax / 12.0

	# Tributo mensual de vasallos (50% del impuesto mensual del vasallo)
	var tribute_rate := float(GameData.diplomacy.get("defines", {}).get("vassal_tribute_rate", 0.5))
	var tribute_in := 0.0
	var tribute_out := 0.0
	if state.vassals.has(tag):
		tribute_out = monthly_tax * tribute_rate
	var vas_list: Array = []
	if idx_cache.has("vassals_by_lord"):
		vas_list = (idx_cache["vassals_by_lord"] as Dictionary).get(tag, [])
	else:
		for vtag in state.vassals:
			if str(state.vassals[vtag]) == tag:
				vas_list.append(str(vtag))
	for vtag in vas_list:
		var vtax := 0.0
		for vpid in state.countries.get(vtag, {}).get("provinces", []):
			var vpst: Dictionary = state.provinces.get(int(vpid), {})
			if not bool(vpst.get("is_colony", false)):
				vtax += float(vpst.get("base_tax", 0.0))
		tribute_in += (vtax / 12.0) * tribute_rate

	var factor := _land_maint_factor()
	var land_slider := clampf(float(c.get("land_maintenance_slider", 1.0)), 0.5, 1.0)
	var naval_slider := clampf(float(c.get("naval_maintenance_slider", 1.0)), 0.5, 1.0)
	var monthly_maint := 0.0
	if idx_cache.has("armies_by_owner"):
		for army_v in (idx_cache["armies_by_owner"] as Dictionary).get(tag, []):
			for reg in (army_v as Dictionary).get("regiments", []):
				var cost := _regiment_cost(str(reg.get("type", "infantry")))
				monthly_maint += (cost * factor / 12.0) * land_slider
	else:
		for aid in state.armies:
			var army: Dictionary = state.armies[aid]
			if army.get("owner", "") != tag:
				continue
			for reg in army.get("regiments", []):
				var cost := _regiment_cost(str(reg.get("type", "infantry")))
				monthly_maint += (cost * factor / 12.0) * land_slider

	if idx_cache.has("fleets_by_owner"):
		for fl_v in (idx_cache["fleets_by_owner"] as Dictionary).get(tag, []):
			for sh in (fl_v as Dictionary).get("ships", []):
				monthly_maint += _ship_monthly_maint(str(sh.get("type", "galley"))) * naval_slider
	else:
		for fid in state.fleets:
			var fl: Dictionary = state.fleets[fid]
			if fl.get("owner", "") != tag:
				continue
			for sh in fl.get("ships", []):
				monthly_maint += _ship_monthly_maint(str(sh.get("type", "galley"))) * naval_slider

	if colony_count > 0:
		var col_yr := float(GameData.defines.get("colonial_maintenance_factor", 20.0))
		monthly_maint += float(colony_count) * col_yr / 12.0

	# Mantenimiento mensual de consejeros y misioneros activos
	for adv in c.get("advisors", []):
		monthly_maint += float(adv.get("monthly_cost", 0.5))
	var mis_yr := float(GameData.internal_data.get("defines", {}).get("missionary_maintenance", 5.0))
	if idx_cache.has("mis_count_by_owner"):
		monthly_maint += float((idx_cache["mis_count_by_owner"] as Dictionary).get(tag, 0)) * (mis_yr / 12.0)
	else:
		for mpid in state.missionaries_active:
			if str(state.missionaries_active[mpid].get("owner", "")) == tag:
				monthly_maint += mis_yr / 12.0

	var trade_inc := float(c.get("monthly_trade_income", 0.0))
	c["total_base_tax"] = total_tax
	c["monthly_tax"] = monthly_tax + tribute_in + trade_inc
	c["monthly_maintenance"] = monthly_maint + tribute_out
	var interest: float = 0.0 if state.is_player(tag) else float(c.get("loan_principal", 0.0)) * AI_ANNUAL_INTEREST / 12.0
	c["monthly_interest"] = interest
	c["monthly_balance"] = (monthly_tax + tribute_in + trade_inc) - (monthly_maint + tribute_out + interest)


func _build_index_cache(state: Node) -> Dictionary:
	var armies_by_owner: Dictionary = {}
	for aid in state.armies:
		var a: Dictionary = state.armies[aid]
		var own := str(a.get("owner", ""))
		if not armies_by_owner.has(own):
			armies_by_owner[own] = []
		(armies_by_owner[own] as Array).append(a)
	var fleets_by_owner: Dictionary = {}
	for fid in state.fleets:
		var fl: Dictionary = state.fleets[fid]
		var own := str(fl.get("owner", ""))
		if not fleets_by_owner.has(own):
			fleets_by_owner[own] = []
		(fleets_by_owner[own] as Array).append(fl)
	var vassals_by_lord: Dictionary = {}
	for vtag in state.vassals:
		var lord := str(state.vassals[vtag])
		if not vassals_by_lord.has(lord):
			vassals_by_lord[lord] = []
		(vassals_by_lord[lord] as Array).append(str(vtag))
	var mis_count_by_owner: Dictionary = {}
	for mpid in state.missionaries_active:
		var own := str(state.missionaries_active[mpid].get("owner", ""))
		mis_count_by_owner[own] = int(mis_count_by_owner.get(own, 0)) + 1
	return {
		"armies_by_owner": armies_by_owner,
		"fleets_by_owner": fleets_by_owner,
		"vassals_by_lord": vassals_by_lord,
		"mis_count_by_owner": mis_count_by_owner,
	}


func recalculate_all(state: Node) -> void:
	var cache := _build_index_cache(state)
	for tag in state.countries:
		recalculate_country(tag, state, cache)


func _settle_ai_balance(c: Dictionary) -> void:
	var cash: float = float(c.get("treasury", 0.0)) + float(c.get("monthly_balance", 0.0))
	var debt: float = float(c.get("loan_principal", 0.0))
	# Crédito de emergencia hasta un año de ingresos. Amortizar con el siguiente superávit.
	if cash < 0.0:
		var limit: float = maxf(0.0, float(c.get("monthly_tax", 0.0)) * 12.0)
		var borrowed: float = minf(-cash, maxf(0.0, limit - debt))
		debt += borrowed
		cash += borrowed
	elif debt > 0.0:
		var repayment: float = minf(cash, debt)
		debt -= repayment
		cash -= repayment
	c["loan_principal"] = debt
	c["treasury"] = cash


func on_month_passed(state: Node) -> void:
	var cache := _build_index_cache(state)
	for tag in state.countries:
		recalculate_country(tag, state, cache)
		var c: Dictionary = state.countries[tag]
		if state.is_player(tag):
			c["treasury"] = INF
		else:
			_settle_ai_balance(c)
	state.economy_updated.emit()
