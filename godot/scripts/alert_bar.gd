extends Control
## Banderas de alerta clasicas EU3 (Alert Banners) debajo del HUD superior:
## Solo aparecen cuando corresponde (guerra/asedio, rebeldes/RR, idea/politica/consejero,
## agentes disponibles, estabilidad < 0, paz favorable). Al tocar ejecutan accion directa y muestran aviso breve.

signal focus_province_requested(pid: int)
signal open_war_requested(war_id: int)
signal open_country_tab_requested(tab_idx: int)
signal open_trade_cot_requested(cot_pid: int)
signal open_diplo_offer_requested()
signal open_disaster_requested()

var row: HBoxContainer
var tooltip_panel: PanelContainer
var tooltip_label: Label
var _tooltip_timer: float = 0.0
var _alerts_dirty: bool = false
var _active_alerts: Array[Dictionary] = []
var _alert_btns: Dictionary = {} # key -> Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	get_viewport().size_changed.connect(_apply_safe_area)
	var hud: Control = get_node_or_null("../TopHUD") as Control
	if hud != null:
		hud.resized.connect(_apply_safe_area)
	_apply_safe_area()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vb)

	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(row)
	row.add_to_group("ui_block")

	tooltip_panel = PanelContainer.new()
	tooltip_panel.visible = false
	tooltip_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.11, 0.09, 0.06, 0.94)
	tsb.border_width_left = 1; tsb.border_width_top = 1; tsb.border_width_right = 1; tsb.border_width_bottom = 1
	tsb.border_color = Color(0.80, 0.65, 0.30, 0.92)
	tsb.corner_radius_top_left = 4; tsb.corner_radius_top_right = 4; tsb.corner_radius_bottom_left = 4; tsb.corner_radius_bottom_right = 4
	tsb.content_margin_left = 10; tsb.content_margin_right = 10; tsb.content_margin_top = 4; tsb.content_margin_bottom = 4
	tooltip_panel.add_theme_stylebox_override("panel", tsb)
	vb.add_child(tooltip_panel)

	tooltip_label = Label.new()
	UIAssets.style_light_label(tooltip_label, 13, UIAssets.COLOR_GOLD_TEXT)
	tooltip_panel.add_child(tooltip_label)

	GameState.game_started.connect(func(_t): refresh_alerts())
	GameState.state_loaded.connect(refresh_alerts)
	GameState.disasters_changed.connect(refresh_alerts)
	GameState.returned_to_select.connect(refresh_alerts)
	GameState.wars_changed.connect(refresh_alerts)
	GameState.sieges_changed.connect(_request_refresh)
	GameState.armies_changed.connect(_request_refresh)
	GameState.internal_changed.connect(_request_refresh)
	GameState.economy_updated.connect(_request_refresh)
	GameState.trade_changed.connect(_request_refresh)
	GameState.diplomatic_offers_changed.connect(refresh_alerts)
	refresh_alerts()


func _apply_safe_area() -> void:
	var window: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var vp: Vector2 = get_viewport_rect().size
	var left_pad: float = 12.0
	var top_pad: float = 78.0
	if window.x > 0 and window.y > 0 and safe.has_area():
		left_pad += maxf(0.0, safe.position.x * vp.x / window.x)
		top_pad += maxf(0.0, safe.position.y * vp.y / window.y)
	var hud: Control = get_node_or_null("../TopHUD") as Control
	if hud != null:
		top_pad = maxf(top_pad, hud.get_global_rect().end.y + 4.0)
	position = Vector2(left_pad, top_pad)
	size = Vector2(648.0, 94.0)


func _request_refresh() -> void:
	_alerts_dirty = true


func _process(delta: float) -> void:
	if _alerts_dirty:
		refresh_alerts()
	if _tooltip_timer > 0.0:
		_tooltip_timer -= delta
		if _tooltip_timer <= 0.0:
			tooltip_panel.visible = false


func _compute_alerts() -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	if GameState.mode != GameState.Mode.PLAYING or GameState.player_tag == "":
		return res
	var tag := GameState.player_tag
	var c: Dictionary = GameState.countries.get(tag, {})
	if c.is_empty():
		return res

	var active: bool = GameState.active_disasters.has(tag)
	var progress: float = 0.0
	for value in GameState.disaster_progress.get(tag, {}).values():
		progress = maxf(progress, float(value))
	if active or progress > 0.0:
		res.append({
			"key": "disaster", "color": "red" if active else "yellow", "icon": "stability",
			"badge": "¡Desastre!" if active else "Des. %d%%" % ceili(progress),
			"tip": "Ver las condiciones de cierre del desastre." if active else "Ver el avance mensual de los desastres.",
			"action": "disaster", "target": -1,
		})

	# 1) Guerra activa o Asedio en curso
	var pwars := GameState.diplomacy_sys.get_wars_of(GameState, tag)
	var active_siege_pid := -1
	for spid_v in GameState.sieges:
		var sg: Dictionary = GameState.sieges[spid_v]
		if str(sg.get("besieger_tag", "")) == tag or str(sg.get("defender_tag", "")) == tag:
			active_siege_pid = int(spid_v)
			break
	if not pwars.is_empty() or active_siege_pid > 0:
		var wid := int(pwars[0]["id"]) if not pwars.is_empty() else -1
		var ws := GameState.diplomacy_sys.get_warscore_for(pwars[0], tag) if not pwars.is_empty() else 0
		res.append({
			"key": "war_siege",
			"color": "red",
			"icon": "war_swords",
			"badge": "%+d%%" % ws if not pwars.is_empty() else "Ased.",
			"tip": "Guerra o asedio en curso (%s). Toca para abrir/centrar." % (GameState.diplomacy_sys.war_title(pwars[0]) if not pwars.is_empty() else "Asedio"),
			"action": "siege" if active_siege_pid > 0 else "war",
			"target": active_siege_pid if active_siege_pid > 0 else wid,
		})

	# 2) Rebeldes REB o Riesgo de revuelta alto en tu territorio
	var reb_pid := -1
	for aid_v in GameState.armies:
		var a: Dictionary = GameState.armies[aid_v]
		if str(a.get("owner", "")) == "REB":
			var apid := int(a.get("province_id", -1))
			if str(GameState.provinces.get(apid, {}).get("owner", "")) == tag:
				reb_pid = apid
				break
	if reb_pid < 0:
		for pid_v in c.get("provinces", []):
			var ipid := int(pid_v)
			if float(GameState.provinces.get(ipid, {}).get("revolt_risk", 0.0)) >= 5.0:
				reb_pid = ipid
				break
	if reb_pid > 0:
		res.append({
			"key": "revolt",
			"color": "red",
			"icon": "fort",
			"badge": "Rev.",
			"tip": "Rebeldes o riesgo de revuelta en %s." % str(GameData.provinces.get(reb_pid, {}).get("name", "")),
			"action": "province",
			"target": reb_pid,
		})

	# 3) Estabilidad baja (< 0)
	var stab := int(c.get("stability", 0))
	if stab < 0:
		res.append({
			"key": "low_stab",
			"color": "red",
			"icon": "stability",
			"badge": "%d" % stab,
			"tip": "Estabilidad baja (%d). Toca para invertir en estabilidad." % stab,
			"action": "country",
			"target": 0,
		})

	# 4) Idea Nacional libre, Politica lista o Consejero vacante
	var free_ideas: int = GameState.tech_sys.get_max_idea_slots(GameState, tag) - (c.get("national_ideas", []) as Array).size()
	var can_policy: bool = GameClock.total_days >= int(c.get("policy_next_day", 0))
	var adv_free: bool = (c.get("advisors", []) as Array).size() < 3
	if free_ideas > 0:
		res.append({
			"key": "idea_slot",
			"color": "yellow",
			"icon": "tab_policies",
			"badge": "Idea",
			"tip": "Tienes %d espacio(s) libre(s) de Idea Nacional." % free_ideas,
			"action": "country",
			"target": 1,
		})
	elif adv_free:
		res.append({
			"key": "advisor_slot",
			"color": "yellow",
			"icon": "tab_advisors",
			"badge": "Cons.",
			"tip": "Hay plaza libre de Consejero en la Corte Real.",
			"action": "country",
			"target": 2,
		})
	elif can_policy:
		res.append({
			"key": "policy_ready",
			"color": "yellow",
			"icon": "tab_policies",
			"badge": "Pol.",
			"tip": "Puedes ajustar una Política Interna.",
			"action": "country",
			"target": 1,
		})

	# 5) Agentes disponibles (Mercaderes con CoT descubierto o Colonos)
	var mers := int(floor(float(c.get("merchants", 0.0))))
	var cols := int(floor(float(c.get("colonists", 0.0))))
	if mers >= 1 and not GameState.cots.is_empty():
		var best_cot := -1
		for cid_v in GameState.cots:
			var cid := int(cid_v)
			if GameState.colonial_sys.is_discovered(GameState, tag, cid):
				best_cot = cid
				break
		if best_cot > 0:
			res.append({
				"key": "merchants",
				"color": "green",
				"icon": "merchant",
				"badge": "M:%d" % mers,
				"tip": "Tienes %d mercader(es) libres para enviar a un Centro de Comercio." % mers,
				"action": "trade",
				"target": best_cot,
			})
	elif cols >= 1:
		var col_pid := -1
		for pid_v in GameData.provinces:
			var pid := int(pid_v)
			var p: Dictionary = GameData.provinces[pid]
			if str(p.get("type", "")) == "land" and str(GameState.provinces[pid].get("owner", "")) == "" \
					and GameState.colonial_sys.is_discovered(GameState, tag, pid):
				col_pid = pid
				break
		if col_pid > 0:
			res.append({
				"key": "colonists",
				"color": "green",
				"icon": "colonist",
				"badge": "C:%d" % cols,
				"tip": "Tienes %d colono(s) disponibles para fundar colonias." % cols,
				"action": "province",
				"target": col_pid,
			})

	# 6) Oferta de paz favorable disponible (warscore >= 15%)
	if not pwars.is_empty():
		var ws0 := GameState.diplomacy_sys.get_warscore_for(pwars[0], tag)
		if ws0 >= 15:
			res.append({
				"key": "peace_ready",
				"color": "green",
				"icon": "diplomat",
				"badge": "Paz",
				"tip": "Puntuación de guerra favorable (+%d%%): puedes negociar la paz." % ws0,
				"action": "war",
				"target": int(pwars[0]["id"]),
			})
	# 7) Ofertas diplomaticas pendientes de la IA (Aceptar / Rechazar)
	if not GameState.pending_ai_offers.is_empty():
		var off0: Dictionary = GameState.pending_ai_offers[0]
		res.append({
			"key": "diplo_offer",
			"color": "green",
			"icon": "diplomat",
			"badge": "Of:%d" % GameState.pending_ai_offers.size(),
			"tip": "%s de %s. Toca para responder." % [str(off0.get("title", "Propuesta")), str(off0.get("from_name", ""))],
			"action": "diplo_offer",
			"target": int(off0.get("id", 0)),
		})
	return res


func refresh_alerts() -> void:
	_alerts_dirty = false
	var next_alerts: Array[Dictionary] = _compute_alerts()
	visible = not next_alerts.is_empty()
	if _active_alerts == next_alerts:
		return
	tooltip_panel.hide()
	_active_alerts = next_alerts
	for ch: Node in row.get_children():
		row.remove_child(ch)
		ch.queue_free()
	_alert_btns.clear()

	for al in _active_alerts:
		var btn := _make_banner_button(al)
		row.add_child(btn)
		_alert_btns[str(al["key"])] = btn


func _make_banner_button(al: Dictionary) -> Button:
	var b := Button.new()
	b.flat = true
	b.theme_type_variation = &"IconButton"
	b.custom_minimum_size = Vector2(76 if al["key"] == "disaster" else 54, 62)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.tooltip_text = str(al["tip"])

	var banner_tex := UIAssets.auth_tex("alert_banner_%s.png" % str(al["color"]))
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.texture = banner_tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bg)

	var icon_tex := UIAssets.icon(str(al["icon"]))
	if icon_tex != null:
		var ic := UIAssets.make_icon_rect(icon_tex, Vector2(24, 24))
		ic.set_anchors_preset(Control.PRESET_CENTER_TOP)
		ic.offset_top = 8
		ic.offset_left = -12
		ic.offset_right = 12
		ic.offset_bottom = 32
		b.add_child(ic)

	var lbl := Label.new()
	lbl.text = str(al["badge"])
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_top = -24
	lbl.offset_bottom = -6
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIAssets.style_light_label(lbl, 11, Color(1.0, 0.96, 0.84))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)

	var al_copy := al.duplicate()
	b.pressed.connect(func(): _trigger_alert(al_copy))
	return b


func _trigger_alert(al: Dictionary) -> void:
	AudioSystem.play_sfx("click")
	tooltip_label.text = str(al["tip"])
	tooltip_panel.visible = true
	_tooltip_timer = 3.5

	var act := str(al["action"])
	var tgt := int(al["target"])
	match act:
		"war":
			if tgt > 0:
				open_war_requested.emit(tgt)
		"siege", "province":
			if tgt > 0:
				focus_province_requested.emit(tgt)
		"country":
			open_country_tab_requested.emit(tgt)
		"trade":
			if tgt > 0:
				open_trade_cot_requested.emit(tgt)
		"disaster":
			open_disaster_requested.emit()
		"diplo_offer":
			open_diplo_offer_requested.emit()


func get_active_alert_keys() -> Array[String]:
	var keys: Array[String] = []
	for al in _active_alerts:
		keys.append(str(al["key"]))
	return keys


func trigger_alert_by_key(key: String) -> bool:
	for al in _active_alerts:
		if str(al["key"]) == key:
			_trigger_alert(al)
			return true
	return false
