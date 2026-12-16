extends Node
## Simulacion automatica (hands-off) de 30 anos (1399.10.14 -> 1429.10.14) en modo headless.
## Evalua salud economica de la IA, paz/guerras, ideas historicas, edificios, misioneros, colonias y anti-spam.

const MAJOR_TAGS := ["CAS", "FRA", "ENG", "HAB", "TUR", "POR", "VEN", "MOS"]
const SIM_YEARS := 30


func _ready() -> void:
	call_deferred("_run")


func _count_country_buildings(tag: String) -> int:
	var tot := 0
	for pid_v in GameState.countries.get(tag, {}).get("provinces", []):
		var blds: Array = GameState.provinces.get(int(pid_v), {}).get("buildings", [])
		tot += blds.size()
	return tot


func _count_country_colonies(tag: String) -> int:
	var tot := 0
	for pid_v in GameState.countries.get(tag, {}).get("provinces", []):
		if bool(GameState.provinces.get(int(pid_v), {}).get("is_colony", false)):
			tot += 1
	return tot


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	GameState.autosave_enabled = false

	# Desacoplar nodos puramente visuales en modo --handsoff headless para no gastar CPU en redibujos 3D/HUD
	var main_node := get_parent()
	if main_node != null:
		main_node.set_process(false)
		for vis_name in ["Map", "MapOverlay", "UI", "Camera3D", "SunLight", "WorldEnvironment"]:
			var vn := main_node.get_node_or_null(vis_name)
			if vn != null:
				vn.free()
	await get_tree().process_frame

	# Elegir pais observador remoto para que las 8 grandes potencias sean 100% IA
	var obs_tag := ""
	for cand in ["RYU", "ASH", "KON", "ZAP", "MAI", "NAV"]:
		if GameState.countries.has(cand) and not (cand in MAJOR_TAGS):
			obs_tag = cand
			break
	if obs_tag == "":
		for k in GameState.countries:
			if not (str(k) in MAJOR_TAGS):
				obs_tag = str(k)
				break

	GameState.start_game(obs_tag)
	GameClock.set_paused(true)
	print("HANDSOFF_START: observer=%s date=%s countries=%d" % [obs_tag, GameClock.format_date(), GameState.countries.size()])

	if "--prof" in OS.get_cmdline_user_args():
		var dpairs := [
			["army", func(): GameState.army_sys.on_day_passed(GameState)],
			["naval", func(): GameState.naval_sys.on_day_passed(GameState)],
			["combat", func(): GameState.combat_sys.on_day_passed(GameState)],
			["siege", func(): GameState.siege_sys.on_day_passed(GameState)],
			["recruit", func(): GameState.recruit_sys.on_day_passed(GameState)],
			["colonial", func(): GameState.colonial_sys.on_day_passed(GameState)],
			["tech", func(): GameState.tech_sys.on_day_passed(GameState)],
			["trade", func(): GameState.trade_sys.on_day_passed(GameState)],
			["ai", func(): GameState.ai_sys.on_day_passed(GameState)],
		]
		for p in dpairs:
			var tp0 := Time.get_ticks_usec()
			(p[1] as Callable).call()
			print("DAY  %-10s: %.2f ms" % [p[0], float(Time.get_ticks_usec() - tp0) / 1000.0])
		var mpairs := [
			["siege", func(): GameState.siege_sys.on_month_passed(GameState)],
			["naval", func(): GameState.naval_sys.on_month_passed(GameState)],
			["army", func(): GameState.army_sys.on_month_passed(GameState)],
			["recruit", func(): GameState.recruit_sys.on_month_passed(GameState)],
			["colonial", func(): GameState.colonial_sys.on_month_passed(GameState)],
			["diplomacy", func(): GameState.diplomacy_sys.on_month_passed(GameState)],
			["tech", func(): GameState.tech_sys.on_month_passed(GameState)],
			["trade", func(): GameState.trade_sys.on_month_passed(GameState)],
			["event", func(): GameState.event_sys.on_month_passed(GameState)],
			["ai", func(): GameState.ai_sys.on_month_passed(GameState)],
			["auth", func(): GameState.authenticity_sys.on_month_passed(GameState)],
			["economy", func(): GameState.economy.on_month_passed(GameState)],
		]
		for p in mpairs:
			var tp0 := Time.get_ticks_usec()
			(p[1] as Callable).call()
			print("MON  %-10s: %.2f ms" % [p[0], float(Time.get_ticks_usec() - tp0) / 1000.0])
		get_tree().quit(0)
		return

	var start_provs: Dictionary = {}
	var start_blds: Dictionary = {}
	var start_religions: Dictionary = {}
	for mtag in MAJOR_TAGS:
		start_provs[mtag] = (GameState.countries.get(mtag, {}).get("provinces", []) as Array).size()
		start_blds[mtag] = _count_country_buildings(mtag)
	for pid_v in GameState.provinces:
		start_religions[int(pid_v)] = str(GameState.provinces[pid_v].get("religion", ""))

	var max_war_days_seen := 0
	var max_concurrent_wars := 0
	var peak_pending_offers := 0

	for yr in range(1, SIM_YEARS + 1):
		for _d in range(365):
			GameClock.advance_one_day()
			# Resolver silenciosamente cualquier evento pendiente del observador
			if not GameState.pending_player_event.is_empty():
				var ev: Dictionary = GameState.pending_player_event.get("event", {})
				var epid: int = int(GameState.pending_player_event.get("province_id", -1))
				GameState.pending_player_event.clear()
				if not ev.is_empty():
					GameState.event_sys.apply_option(GameState, obs_tag, ev, 0, epid)
		peak_pending_offers = maxi(peak_pending_offers, GameState.pending_ai_offers.size())
		max_concurrent_wars = maxi(max_concurrent_wars, GameState.wars.size())
		for w in GameState.wars:
			var wd: int = GameClock.total_days - int((w as Dictionary).get("start_day", 0))
			if wd > max_war_days_seen:
				max_war_days_seen = wd
		if yr == 1 or yr % 5 == 0:
			var sec_now := float(Time.get_ticks_msec() - t0) / 1000.0
			print("HANDSOFF_YEAR %2d (%s) [%.1fs]: wars=%d peaces=%d blds=%d ideas=%d merch=%d mis=%d col=%d" % [
				yr, GameClock.format_date(), sec_now, GameState.wars.size(),
				int(GameState.ai_stats.get("peaces", 0)),
				int(GameState.ai_stats.get("buildings", 0)),
				int(GameState.ai_stats.get("ideas", 0)),
				int(GameState.ai_stats.get("merchants", 0)),
				int(GameState.ai_stats.get("missionaries", 0)),
				int(GameState.ai_stats.get("colonists", 0)),
			])
		await get_tree().process_frame

	# Auditoria final tras 30 anos
	var dip: DiplomacySystem = GameState.diplomacy_sys
	var bankrupt_tags: Array = []
	var active_countries := 0
	var total_inflation := 0.0
	var total_peace_maint_low := 0
	var peace_countries := 0
	for tag_v in GameState.countries:
		var tag := str(tag_v)
		if tag == obs_tag or tag == "REB":
			continue
		var c: Dictionary = GameState.countries[tag]
		if (c.get("provinces", []) as Array).is_empty():
			continue
		active_countries += 1
		var tr := float(c.get("treasury", 0.0))
		if tr < -100.0:
			bankrupt_tags.append("%s(%.0f)" % [tag, tr])
		total_inflation += float(c.get("inflation", 0.0))
		if dip.get_wars_of(GameState, tag).is_empty():
			peace_countries += 1
			if float(c.get("land_maintenance_slider", 1.0)) <= 0.60:
				total_peace_maint_low += 1

	var conversions := 0
	for pid_v in GameState.provinces:
		var ipid := int(pid_v)
		if start_religions.has(ipid) and str(GameState.provinces[ipid].get("religion", "")) != str(start_religions[ipid]):
			conversions += 1

	var max_active_war_years := 0.0
	var frozen_wars := 0
	for w in GameState.wars:
		var wy := float(GameClock.total_days - int((w as Dictionary).get("start_day", 0))) / 365.0
		max_active_war_years = maxf(max_active_war_years, wy)
		if wy >= 15.0:
			frozen_wars += 1

	print("=== HANDSOFF 30-YEAR MAJOR POWERS SUMMARY (%s) ===" % GameClock.format_date())
	var majors_report: Dictionary = {}
	for mtag in MAJOR_TAGS:
		var c: Dictionary = GameState.countries.get(mtag, {})
		var prof: Dictionary = GameData.get_country_profile(mtag)
		var p_end: int = (c.get("provinces", []) as Array).size()
		var p_start: int = int(start_provs.get(mtag, 0))
		var b_diff: int = _count_country_buildings(mtag) - int(start_blds.get(mtag, 0))
		var ideas: Array = c.get("ideas", [])
		var hist_ideas: Array = prof.get("historical_ideas", [])
		var matched_hist := 0
		for id_v in ideas:
			if str(id_v) in hist_ideas:
				matched_hist += 1
		var rms: int = dip.get_royal_marriages_of(GameState, mtag).size()
		var vass: int = dip.get_vassals_of(GameState, mtag).size()
		var pus: int = dip.get_union_juniors(GameState, mtag).size()
		var cols: int = _count_country_colonies(mtag)
		var tlvls: Dictionary = c.get("tech_levels", {})
		var rec := {
			"archetype": str(prof.get("archetype", "balanced")),
			"provs_start": p_start,
			"provs_end": p_end,
			"treasury": snappedf(float(c.get("treasury", 0.0)), 0.1),
			"balance": snappedf(float(c.get("monthly_balance", 0.0)), 0.01),
			"inflation_pct": snappedf(float(c.get("inflation", 0.0)) * 100.0, 0.1),
			"maint_slider": snappedf(float(c.get("land_maintenance_slider", 1.0)), 0.01),
			"stability": int(c.get("stability", 0)),
			"badboy": snappedf(float(c.get("badboy", 0.0)), 0.1),
			"gov_tech": int(tlvls.get("government", 3)),
			"land_tech": int(tlvls.get("land", 3)),
			"trade_tech": int(tlvls.get("trade", 3)),
			"naval_tech": int(tlvls.get("naval", 3)),
			"ideas": ideas,
			"hist_ideas_matched": matched_hist,
			"new_buildings": b_diff,
			"marriages": rms,
			"vassals": vass,
			"pus": pus,
			"colonies": cols,
		}
		majors_report[mtag] = rec
		print("  %-3s [%-14s] provs:%2d->%2d tr:%7.1f bal:%+5.2f infl:%4.1f%% maint:%.2f stab:%+d bb:%4.1f tech:G%d/L%d/T%d/N%d blds:+%d ideas:%s RM:%d VAS:%d PU:%d COL:%d" % [
			mtag, rec["archetype"], p_start, p_end, rec["treasury"], rec["balance"], rec["inflation_pct"],
			rec["maint_slider"], rec["stability"], rec["badboy"],
			rec["gov_tech"], rec["land_tech"], rec["trade_tech"], rec["naval_tech"],
			b_diff, str(ideas), rms, vass, pus, cols
		])

	var gra_provs: int = (GameState.countries.get("GRA", {}).get("provinces", []) as Array).size()
	var byz_provs: int = (GameState.countries.get("BYZ", {}).get("provinces", []) as Array).size()
	var elapsed_s := float(Time.get_ticks_msec() - t0) / 1000.0
	var summary := {
		"date_end": GameClock.format_date(),
		"elapsed_sec": snappedf(elapsed_s, 0.1),
		"active_countries": active_countries,
		"bankrupt_count": bankrupt_tags.size(),
		"bankrupt_sample": bankrupt_tags.slice(0, 10),
		"avg_inflation_pct": snappedf((total_inflation / maxf(1.0, float(active_countries))) * 100.0, 0.01),
		"peace_countries_low_maint_pct": snappedf(float(total_peace_maint_low) * 100.0 / maxf(1.0, float(peace_countries)), 0.1),
		"active_wars_end": GameState.wars.size(),
		"max_active_war_years": snappedf(max_active_war_years, 0.1),
		"max_war_years_seen": snappedf(float(max_war_days_seen) / 365.0, 0.1),
		"frozen_wars_over_15y": frozen_wars,
		"religious_conversions": conversions,
		"granada_provinces_left": gra_provs,
		"byzantium_provinces_left": byz_provs,
		"peak_pending_player_offers": peak_pending_offers,
		"ai_stats": GameState.ai_stats,
		"majors": majors_report,
	}
	print("=== HANDSOFF GLOBAL METRICS ===")
	print("HANDSOFF_JSON:" + JSON.stringify(summary))
	var f := FileAccess.open("user://handsoff_30y_report.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary, "  "))
		f.close()

	var ok_sim: bool = (frozen_wars == 0) \
			and (int(GameState.ai_stats.get("buildings", 0)) >= 20) \
			and (int(GameState.ai_stats.get("peaces", 0)) >= 1) \
			and (bankrupt_tags.size() <= 5) \
			and (peak_pending_offers <= 2)
	print("HANDSOFF_STATUS: %s (elapsed=%.1fs)" % ["PASS" if ok_sim else "NEEDS_TUNE", elapsed_s])
	get_tree().quit(0 if ok_sim else 1)
