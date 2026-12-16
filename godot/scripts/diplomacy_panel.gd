extends PanelContainer
## Panel clasico de Diplomacia EU3 PC (Bloque 1):
## - Tratados historicos reales (Uniones Personales, Matrimonios Reales, Vasallos, Alianzas, Acuerdos).
## - Acciones Paradox completas con indicador transparente (Imposible..Muy probable).
## - Confirmacion de declaracion de guerra con CB, desglose de estabilidad y aliados.

signal closed
signal open_war_requested(war_id: int)

const GOVERNMENTS := {
	"despotic_monarchy": "Monarquía Despótica", "feudal_monarchy": "Monarquía Feudal",
	"merchant_republic": "República Mercantil", "noble_republic": "República Nobiliaria",
	"administrative_monarchy": "Monarquía Administrativa", "absolute_monarchy": "Monarquía Absoluta",
	"constitutional_monarchy": "Monarquía Constitucional", "enlightened_despotism": "Despotismo Ilustrado",
	"imperial_government": "Gobierno Imperial", "celestial_empire": "Imperio Celestial",
	"theocratic_government": "Teocracia", "papal_government": "Papado",
	"steppe_horde": "Horda Esteparia", "tribal_despotism": "Despotismo Tribal",
	"tribal_federation": "Federación Tribal", "tribal_democracy": "Democracia Tribal",
	"administrative_republic": "República Administrativa", "constitutional_republic": "República Constitucional",
	"republican_dictatorship": "Dictadura Republicana", "bureaucratic_despotism": "Despotismo Burocrático",
	"revolutionary_republic": "República Revolucionaria", "revolutionary_empire": "Imperio Revolucionario",
}


var _target_tag: String = ""
var _confirming_war: bool = false

var flag_rect: TextureRect
var title_label: Label
var relation_label: Label
var dynastic_label: Label
var summary_label: Label
var status_label: Label

var actions_grid: GridContainer
var war_confirm_box: PanelContainer
var war_confirm_title: Label
var war_confirm_body: Label
var btn_confirm_war_yes: Button
var btn_confirm_war_no: Button

var btn_alliance: Button
var btn_marriage: Button
var btn_access: Button
var btn_grant_access: Button
var btn_vassal: Button
var btn_diplo_annex: Button
var btn_gift: Button
var btn_insult: Button
var btn_guarantee: Button
var btn_warn: Button
var btn_trade_agree: Button
var btn_embargo: Button
var btn_war_peace: Button


func _government_name(raw: String) -> String:
	var key: String = raw.strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	if GOVERNMENTS.has(key):
		return str(GOVERNMENTS[key])
	if key.ends_with("monarchy"):
		return "Monarquía"
	if key.ends_with("republic"):
		return "República"
	return "Gobierno tribal" if key.begins_with("tribal") else "Gobierno sin identificar"


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 355)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)

	var shield_d := UIAssets.create_shield(Vector2(56, 56), false)
	header.add_child(shield_d["root"])
	flag_rect = shield_d["flag_rect"]

	var hinfo := VBoxContainer.new()
	hinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hinfo.add_theme_constant_override("separation", 2)
	header.add_child(hinfo)
	title_label = Label.new()
	UIAssets.style_heading(title_label, 21, UIAssets.COLOR_GOLD_TEXT)
	dynastic_label = _make_label(14, Color(0.95, 0.88, 0.65))
	summary_label = _make_label(13, UIAssets.COLOR_MUTED_GOLD)
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hinfo.add_child(title_label)
	dynastic_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hinfo.add_child(dynastic_label)
	hinfo.add_child(summary_label)

	var rel_box := HBoxContainer.new()
	rel_box.add_theme_constant_override("separation", 6)
	rel_box.alignment = BoxContainer.ALIGNMENT_CENTER
	rel_box.add_child(UIAssets.make_icon_rect(UIAssets.icon("relations"), Vector2(26, 26)))
	relation_label = Label.new()
	UIAssets.style_heading(relation_label, 19, Color(0.55, 0.96, 0.58))
	rel_box.add_child(relation_label)
	header.add_child(rel_box)

	var close := UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 44.0)
	header.add_child(close)

	# Cuadricula compacta de acciones Paradox (3 filas x 5 columnas, tactil)
	actions_grid = GridContainer.new()
	actions_grid.columns = 5
	actions_grid.add_theme_constant_override("h_separation", 6)
	actions_grid.add_theme_constant_override("v_separation", 6)
	root.add_child(actions_grid)

	btn_marriage = _make_btn("Matrimonio", _on_marriage, UIAssets.icon("prestige"))
	btn_alliance = _make_btn("Alianza", _on_alliance, UIAssets.icon("diplomat"))
	btn_vassal = _make_btn("Vasallizar", _on_vassal, UIAssets.icon("relations"))
	btn_diplo_annex = _make_btn("Anexar vas.", _on_diplo_annex, UIAssets.icon("stability"))
	btn_war_peace = _make_btn("Declarar guerra", _on_war_or_peace, UIAssets.icon("war_swords"), true)

	btn_access = _make_btn("Pedir acceso", _on_access, UIAssets.icon("unit_infantry"))
	btn_grant_access = _make_btn("Dar acceso", _on_grant_access, UIAssets.icon("fort"))
	btn_guarantee = _make_btn("Garantizar", _on_guarantee, UIAssets.icon("truce"))
	btn_warn = _make_btn("Advertir", _on_warn, UIAssets.icon("casus_belli"))
	btn_gift = _make_btn("Regalo (∞)", _on_gift, UIAssets.icon("gold"), true)

	btn_insult = _make_btn("Insultar", _on_insult, UIAssets.icon("infamy"))
	btn_trade_agree = _make_btn("Acuerdo com.", _on_trade_agree, UIAssets.icon("merchant"))
	btn_embargo = _make_btn("Embargo", _on_embargo, UIAssets.icon("infamy"))

	for b in [
		btn_marriage, btn_alliance, btn_vassal, btn_diplo_annex, btn_war_peace,
		btn_access, btn_grant_access, btn_guarantee, btn_warn, btn_gift,
		btn_insult, btn_trade_agree, btn_embargo
	]:
		actions_grid.add_child(b)

	# Sub-panel de confirmacion de declaracion de guerra (oculto hasta pulsar Declarar guerra)
	war_confirm_box = PanelContainer.new()
	war_confirm_box.theme_type_variation = &"ParchmentPanel"
	war_confirm_box.visible = false
	root.add_child(war_confirm_box)
	var wcv := VBoxContainer.new()
	wcv.add_theme_constant_override("separation", 6)
	war_confirm_box.add_child(wcv)
	war_confirm_title = Label.new()
	UIAssets.style_heading(war_confirm_title, 18, Color(0.62, 0.10, 0.08))
	war_confirm_body = Label.new()
	UIAssets.style_ink_label(war_confirm_body, 14)
	war_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wcv.add_child(war_confirm_title)
	wcv.add_child(war_confirm_body)
	var wc_btns := HBoxContainer.new()
	wc_btns.add_theme_constant_override("separation", 10)
	btn_confirm_war_yes = _make_btn("Confirmar Guerra", _on_confirm_war_yes, UIAssets.icon("war_swords"), true)
	btn_confirm_war_no = _make_btn("Cancelar", _on_confirm_war_no, null, false)
	wc_btns.add_child(btn_confirm_war_yes)
	wc_btns.add_child(btn_confirm_war_no)
	wcv.add_child(wc_btns)

	status_label = _make_label(15, Color(1.0, 0.90, 0.48))
	root.add_child(status_label)

	GameState.diplomacy_changed.connect(func():
		if visible and _target_tag != "":
			_refresh()
	)
	GameClock.month_passed.connect(func(_year: int, _month: int):
		if visible:
			_refresh()
	)
	GameState.wars_changed.connect(func():
		if visible and _target_tag != "":
			_refresh()
	)
	visible = false


func _make_label(size: int, col: Color) -> Label:
	var l := Label.new()
	UIAssets.style_light_label(l, size, col)
	return l


func _make_btn(txt: String, cb: Callable, ic: Texture2D = null, is_gold: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	if ic != null:
		UIAssets.set_btn_icon(b, ic, 20)
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 13)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_gold:
		UIAssets.style_gold_btn(b)
	else:
		UIAssets.style_dark_btn(b)
	b.pressed.connect(cb)
	return b


func _short_band(ev: Dictionary) -> String:
	var band := str(ev.get("band", "impossible"))
	match band:
		"very_likely": return "Muy prob."
		"likely": return "Probable"
		"maybe": return "Quizás"
		"very_unlikely": return "Muy improb."
		_: return "Imposible"


func show_country(tag: String) -> void:
	_target_tag = tag
	_confirming_war = false
	status_label.text = ""
	_refresh()


func hide_panel() -> void:
	_target_tag = ""
	_confirming_war = false
	war_confirm_box.visible = false
	actions_grid.visible = true
	visible = false


func _refresh() -> void:
	if _target_tag == "" or not GameState.countries.has(_target_tag):
		hide_panel()
		return
	var ptag := GameState.player_tag
	var dip := GameState.diplomacy_sys
	flag_rect.texture = UIAssets.load_flag_tex(_target_tag)

	var rel: int = dip.get_relation(GameState, ptag, _target_tag)
	var gov_id: String = _government_name(dip.get_country_government(GameState, _target_tag))
	title_label.text = "Diplomacia: %s (%s)" % [GameData.country_name(_target_tag), gov_id]
	relation_label.text = "Relación: %+d" % rel
	relation_label.add_theme_color_override("font_color", Color(0.50, 0.96, 0.56) if rel >= 25 else (Color(1.0, 0.45, 0.42) if rel <= -25 else UIAssets.COLOR_IVORY_TEXT))

	# Linea dinastica (Monarca, Union Personal, Matrimonio Real)
	var mon_disp: String = GameState.authenticity_sys.get_monarch_display(_target_tag) if GameState.authenticity_sys != null else "Soberano"
	var dyn_parts: Array[String] = ["Soberano: %s" % mon_disp]
	var pu_sen: String = dip.get_union_senior(GameState, _target_tag)
	var pu_juns: Array[String] = dip.get_union_juniors(GameState, _target_tag)
	if pu_sen != "":
		dyn_parts.append("Unión Personal bajo %s" % GameData.country_name(pu_sen))
	if not pu_juns.is_empty():
		dyn_parts.append("Lidera UP: %s" % GameData.country_names(pu_juns.slice(0, 4)))
	var rms: Array[String] = dip.get_royal_marriages_of(GameState, _target_tag)
	if not rms.is_empty():
		dyn_parts.append("Matrimonios: %s" % GameData.country_names(rms.slice(0, 4)))
	dynastic_label.text = " · ".join(dyn_parts)

	# Resumen de tratados activos
	var allies := dip.get_allies_of(GameState, _target_tag)
	var vass := dip.get_vassals_of(GameState, _target_tag)
	var lord := dip.get_overlord(GameState, _target_tag)
	var tdays := dip.truce_days_left(GameState, ptag, _target_tag)
	var parts: Array[String] = []
	if not allies.is_empty():
		parts.append("Aliados: %s" % GameData.country_names(allies.slice(0, 4)))
	if not vass.is_empty():
		parts.append("Vasallos: %s" % GameData.country_names(vass.slice(0, 4)))
	if lord != "":
		parts.append("Vasallo de %s (%.1fa)" % [GameData.country_name(lord), dip.get_vassal_years(GameState, _target_tag)])
	if dip.has_trade_agreement(GameState, ptag, _target_tag):
		parts.append("Acuerdo comercial")
	if dip.has_trade_embargo(GameState, ptag, _target_tag):
		parts.append("Embargado por ti")
	if dip.has_trade_embargo(GameState, _target_tag, ptag):
		parts.append("Te embarga")
	if tdays > 0:
		parts.append("Tregua: %dd" % tdays)
	var cb := dip.get_casus_belli(GameState, ptag, _target_tag)
	if cb != "":
		parts.append("CB: %s" % cb)
	summary_label.text = " · ".join(parts) if not parts.is_empty() else "Sin pactos activos"

	# Mostrar confirmacion de guerra o cuadricula de acciones
	var at_war: bool = GameState.are_at_war(ptag, _target_tag)
	if at_war:
		_confirming_war = false
	if _confirming_war:
		_refresh_war_confirm()
		actions_grid.visible = false
		war_confirm_box.visible = true
		visible = true
		return
	war_confirm_box.visible = false
	actions_grid.visible = true

	var has_dip: bool = float(GameState.countries.get(ptag, {}).get("diplomats", 0.0)) >= 1.0

	# Matrimonio Real / Romper Matrimonio
	if dip.has_royal_marriage(GameState, ptag, _target_tag):
		btn_marriage.text = "Romper matrimonio (-1 Est.)"
		btn_marriage.tooltip_text = "Rompe el Matrimonio Real (-1 Estabilidad, -50 relación)"
		btn_marriage.disabled = at_war or not has_dip
	else:
		var ev_rm := dip.evaluate_action_acceptance(GameState, ptag, _target_tag, "royal_marriage")
		btn_marriage.text = "Matrimonio (%s)" % _short_band(ev_rm)
		btn_marriage.tooltip_text = "Matrimonio Real — %s (%s)" % [str(ev_rm["label"]), str(ev_rm["reason"])]
		btn_marriage.disabled = at_war or not has_dip

	# Alianza / Romper alianza
	if dip.are_allied(GameState, ptag, _target_tag):
		btn_alliance.text = "Romper alianza"
		btn_alliance.tooltip_text = "Rompe la alianza militar (-50 relación)"
		btn_alliance.disabled = at_war or not has_dip
	else:
		var ev_al := dip.evaluate_action_acceptance(GameState, ptag, _target_tag, "alliance")
		btn_alliance.text = "Alianza (%s)" % _short_band(ev_al)
		btn_alliance.tooltip_text = "Proponer Alianza — %s" % str(ev_al["label"])
		btn_alliance.disabled = at_war or not has_dip

	# Vasallizar / Liberar vasallo
	if lord == ptag:
		btn_vassal.text = "Liberar vasallo"
		btn_vassal.tooltip_text = "Cancela el vasallaje"
		btn_vassal.disabled = at_war or not has_dip
	else:
		var ev_vs := dip.evaluate_action_acceptance(GameState, ptag, _target_tag, "vassalize")
		btn_vassal.text = "Vasallizar (%s)" % _short_band(ev_vs)
		btn_vassal.tooltip_text = "Exige alianza, paz y relación ≥ +190 — %s (%s)" % [str(ev_vs["label"]), str(ev_vs["reason"])]
		btn_vassal.disabled = at_war or not has_dip

	# Anexion diplomatica
	var ev_da := dip.evaluate_action_acceptance(GameState, ptag, _target_tag, "diplomatic_annex")
	btn_diplo_annex.text = "Anexar (%s)" % _short_band(ev_da)
	btn_diplo_annex.tooltip_text = "Anexión diplomática (10+ años vasallo, rel. ≥ +190) — %s" % str(ev_da["reason"])
	btn_diplo_annex.disabled = (lord != ptag) or at_war or not has_dip

	# Acceso militar
	if GameState.military_access.has(dip.dir_key(ptag, _target_tag)):
		btn_access.text = "Cancelar acceso"
	else:
		var ev_ac := dip.evaluate_action_acceptance(GameState, ptag, _target_tag, "ask_access")
		btn_access.text = "Acceso (%s)" % _short_band(ev_ac)
	btn_access.disabled = at_war or not has_dip
	btn_grant_access.disabled = at_war or dip.has_military_access(GameState, _target_tag, ptag) or not has_dip

	btn_gift.disabled = not has_dip
	btn_insult.disabled = not has_dip
	btn_guarantee.disabled = GameState.guarantees.has(dip.dir_key(ptag, _target_tag)) or not has_dip
	btn_warn.disabled = GameState.warnings.has(dip.dir_key(ptag, _target_tag)) or not has_dip

	# Acuerdo comercial y Embargo
	if dip.has_trade_agreement(GameState, ptag, _target_tag):
		btn_trade_agree.text = "Cancelar ac. com."
	else:
		var ev_ta := dip.evaluate_action_acceptance(GameState, ptag, _target_tag, "trade_agreement")
		btn_trade_agree.text = "Ac. com. (%s)" % _short_band(ev_ta)
	btn_trade_agree.disabled = at_war or not has_dip

	btn_embargo.text = "Levantar embargo" if dip.has_trade_embargo(GameState, ptag, _target_tag) else "Embargo com."
	btn_embargo.disabled = not has_dip

	# Guerra o Paz
	if at_war:
		btn_war_peace.text = "Ofrecer paz"
		btn_war_peace.tooltip_text = "Abrir negociaciones de paz"
		btn_war_peace.disabled = false
	else:
		var prev := dip.preview_declare_war(GameState, ptag, _target_tag)
		var reason: String = str(prev["blocker"]) if not bool(prev["can_declare"]) else ""
		if reason.is_empty() and not has_dip:
			reason = "Se necesita un diplomático"
		btn_war_peace.text = "Declarar guerra"
		btn_war_peace.disabled = not reason.is_empty()
		btn_war_peace.tooltip_text = reason if btn_war_peace.disabled else "Estabilidad: %d" % int(prev["total_stability_hit"])
		if btn_war_peace.disabled:
			summary_label.text += " · Declarar guerra: " + reason
	visible = true


func _refresh_war_confirm() -> void:
	var ptag := GameState.player_tag
	var dip := GameState.diplomacy_sys
	var prev := dip.preview_declare_war(GameState, ptag, _target_tag)
	war_confirm_title.text = "Confirmar Declaración de Guerra contra %s" % GameData.country_name(_target_tag)
	var lines: Array[String] = []
	var cb_txt := str(prev["cb"]) if str(prev["cb"]) != "" else "Ninguno (Sin Casus Belli)"
	lines.append("• Casus Belli: %s" % cb_txt)
	var pens: Array = prev["stability_penalties"]
	if pens.is_empty():
		lines.append("• Impacto en Estabilidad: 0 (guerra justificada)")
	else:
		var p_strs: Array[String] = []
		for pd in pens:
			p_strs.append("%s (%+d)" % [str((pd as Dictionary)["label"]), int((pd as Dictionary)["delta"])])
		lines.append("• Estabilidad total %+d: %s" % [int(prev["total_stability_hit"]), ", ".join(p_strs)])
	var aa: Array = prev["attacker_allies"]
	var da: Array = prev["defender_allies"]
	lines.append("• Aliados a tu favor: %s" % (GameData.country_names(aa) if not aa.is_empty() else "Ninguno"))
	lines.append("• Aliados defensores: %s" % (GameData.country_names(da) if not da.is_empty() else "Ninguno"))
	var reason: String = str(prev["blocker"])
	if reason.is_empty() and float(GameState.countries[ptag].get("diplomats", 0.0)) < 1.0:
		reason = "Se necesita un diplomático"
	if not reason.is_empty():
		lines.append("• Bloqueado: " + reason)
	war_confirm_body.text = "\n".join(lines)
	btn_confirm_war_yes.disabled = not reason.is_empty()


func _on_alliance() -> void:
	var p := GameState.player_tag
	if GameState.diplomacy_sys.are_allied(GameState, p, _target_tag):
		GameState.diplomacy_sys.break_alliance(GameState, p, _target_tag)
		status_label.text = "Alianza rota."
	else:
		var r := GameState.diplomacy_sys.offer_alliance(GameState, p, _target_tag)
		status_label.text = str(r["reason"])


func _on_marriage() -> void:
	var p := GameState.player_tag
	if GameState.diplomacy_sys.has_royal_marriage(GameState, p, _target_tag):
		var br := GameState.diplomacy_sys.break_royal_marriage(GameState, p, _target_tag)
		status_label.text = str(br["reason"])
	else:
		var r := GameState.diplomacy_sys.offer_royal_marriage(GameState, p, _target_tag)
		status_label.text = str(r["reason"])


func _on_access() -> void:
	var p := GameState.player_tag
	if GameState.military_access.has(GameState.diplomacy_sys.dir_key(p, _target_tag)):
		GameState.diplomacy_sys.cancel_military_access(GameState, p, _target_tag)
		status_label.text = "Acceso militar cancelado."
	else:
		var r := GameState.diplomacy_sys.request_military_access(GameState, p, _target_tag)
		status_label.text = str(r["reason"])


func _on_grant_access() -> void:
	if GameState.diplomacy_sys.grant_military_access(GameState, GameState.player_tag, _target_tag):
		status_label.text = "Acceso militar concedido."


func _on_vassal() -> void:
	var p := GameState.player_tag
	if GameState.diplomacy_sys.get_overlord(GameState, _target_tag) == p:
		GameState.diplomacy_sys.cancel_vassalization(GameState, p, _target_tag)
		status_label.text = "Vasallaje cancelado."
	else:
		var r := GameState.diplomacy_sys.offer_vassalization(GameState, p, _target_tag)
		status_label.text = str(r["reason"])


func _on_diplo_annex() -> void:
	var r := GameState.diplomacy_sys.diplomatic_annex(GameState, GameState.player_tag, _target_tag)
	status_label.text = str(r.get("reason", "Resultado de anexión"))


func _on_gift() -> void:
	var r := GameState.diplomacy_sys.send_gift(GameState, GameState.player_tag, _target_tag)
	status_label.text = ("Regalo enviado (+%d relación, oro ∞)" % int(r.get("gain", 0))) if bool(r["ok"]) else str(r["reason"])


func _on_insult() -> void:
	if GameState.diplomacy_sys.send_insult(GameState, GameState.player_tag, _target_tag):
		status_label.text = "Insulto enviado (-50 relación)."


func _on_guarantee() -> void:
	if GameState.diplomacy_sys.guarantee_independence(GameState, GameState.player_tag, _target_tag):
		status_label.text = "Independencia garantizada."


func _on_warn() -> void:
	if GameState.diplomacy_sys.send_warning(GameState, GameState.player_tag, _target_tag):
		status_label.text = "Advertencia enviada (CB y llamado automático si atacan)."


func _on_trade_agree() -> void:
	var p := GameState.player_tag
	if GameState.diplomacy_sys.has_trade_agreement(GameState, p, _target_tag):
		GameState.diplomacy_sys.cancel_trade_agreement(GameState, p, _target_tag)
		status_label.text = "Acuerdo comercial cancelado."
	else:
		var r := GameState.diplomacy_sys.propose_trade_agreement(GameState, p, _target_tag)
		status_label.text = str(r["reason"])


func _on_embargo() -> void:
	var p := GameState.player_tag
	if GameState.diplomacy_sys.has_trade_embargo(GameState, p, _target_tag):
		GameState.diplomacy_sys.lift_trade_embargo(GameState, p, _target_tag)
		status_label.text = "Embargo comercial levantado."
	else:
		var r := GameState.diplomacy_sys.trade_embargo(GameState, p, _target_tag)
		status_label.text = str(r["reason"])


func _on_war_or_peace() -> void:
	var p := GameState.player_tag
	if GameState.are_at_war(p, _target_tag):
		var w := GameState.diplomacy_sys.get_war_between(GameState, p, _target_tag)
		if not w.is_empty():
			hide_panel()
			open_war_requested.emit(int(w["id"]))
	else:
		_confirming_war = true
		_refresh()


func _on_confirm_war_yes() -> void:
	var p := GameState.player_tag
	_confirming_war = false
	if GameState.declare_war(p, _target_tag, true):
		status_label.text = "¡Guerra declarada!"
	else:
		status_label.text = "No se puede declarar guerra."
	_refresh()


func _on_confirm_war_no() -> void:
	_confirming_war = false
	_refresh()
