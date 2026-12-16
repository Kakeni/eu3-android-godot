extends PanelContainer
## Panel clasico de Pais/Gobierno EU3 PC (estilo libro de pergamino con marco dorado):
## 4 pestanas con iconos reales (Tecnologia, Politicas/Ideas, Consejeros, Religion) y retratos de PC.

signal closed

const BRANCH_NAMES := {
	"government": "Tecnología de Gobierno",
	"production": "Producción",
	"trade": "Comercio",
	"naval": "Naval",
	"land": "Terrestre",
}
const TAB_ICONS := ["tab_tech", "tab_policies", "tab_advisors", "tab_religion"]

const MOD_NAMES := {
	"prestige": "Prestigio", "production_tech_investment": "Inv. Producción",
	"stability_investment": "Estabilidad", "government_tech_investment": "Inv. Gobierno",
	"trade_tech_investment": "Inv. Comercio", "naval_tech_investment": "Inv. Naval",
	"land_tech_investment": "Inv. Terrestre", "naval_tradition_cost": "Coste trad. naval",
	"army_tradition_cost": "Coste trad. militar", "merchant_compete_chance": "Competencia",
	"missionary_placement_chance": "Conversión", "spy_efficiency": "Espionaje",
	"global_tariffs": "Aranceles", "badboy": "Infamia", "global_tax_modifier": "Impuestos",
	"global_revolt_risk": "Revueltas", "production_efficiency": "Producción",
	"merc_maintenance_modifier": "Coste mercenarios", "trade_efficiency": "Comercio",
	"inflation_reduction": "Red. inflación", "interest": "Interés",
	"global_colonial_growth": "Crec. colonial", "colonist_placement_chance": "Colonización",
	"naval_morale": "Moral naval", "naval_forcelimit_modifier": "Límite naval",
	"range": "Alcance", "navy_tradition": "Trad. naval", "blockade_efficiency": "Bloqueo",
	"army_tradition": "Trad. militar", "land_morale": "Moral terrestre",
	"land_forcelimit_modifier": "Límite terrestre", "discipline": "Disciplina",
	"reinforce_speed": "Refuerzos", "global_manpower_modifier": "Reservas",
	"defensiveness": "Defensa", "global_spy_defence": "Contraespionaje", "diplomatic_skill": "Diplomacia",
}

var _tab: int = 0
var shield_flag_rect: TextureRect
var title_label: Label
var summary_label: Label
var tab_btns: Array[Button] = []
var body_box: VBoxContainer


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 450)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Cabecera oscura estilo banda de marmol/oro dentro del libro de pergamino
	var hdr_bar := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.11, 0.14, 0.10, 0.92)
	hsb.border_width_left = 2
	hsb.border_width_top = 2
	hsb.border_width_right = 2
	hsb.border_width_bottom = 2
	hsb.border_color = Color(0.76, 0.60, 0.24, 0.92)
	hsb.corner_radius_top_left = 5
	hsb.corner_radius_top_right = 5
	hsb.corner_radius_bottom_left = 5
	hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 10
	hsb.content_margin_right = 10
	hsb.content_margin_top = 5
	hsb.content_margin_bottom = 5
	hdr_bar.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr_bar)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	hdr_bar.add_child(header)

	var shield_d := UIAssets.create_shield(Vector2(50, 50), false)
	header.add_child(shield_d["root"])
	shield_flag_rect = shield_d["flag_rect"]

	title_label = Label.new()
	UIAssets.style_heading(title_label, 22, UIAssets.COLOR_GOLD_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title_label)

	summary_label = Label.new()
	UIAssets.style_light_label(summary_label, 15, UIAssets.COLOR_IVORY_TEXT)
	summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(summary_label)

	var close := UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 44.0)
	header.add_child(close)

	# 4 pestanas clasicas con iconos de gfx/interface/tab_domestic_*.dds
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	root.add_child(tabs)
	var tnames := ["Tecnología", "Políticas / Ideas", "Consejeros", "Religión"]
	for i in tnames.size():
		var tb := Button.new()
		tb.text = tnames[i]
		UIAssets.set_btn_icon(tb, UIAssets.icon(TAB_ICONS[i]), 24)
		tb.custom_minimum_size = Vector2(0, 44)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 15)
		var idx := i
		tb.pressed.connect(func():
			_tab = idx
			_refresh()
		)
		tabs.add_child(tb)
		tab_btns.append(tb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 305)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	body_box = VBoxContainer.new()
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.add_theme_constant_override("separation", 7)
	scroll.add_child(body_box)

	GameState.internal_changed.connect(func():
		if visible:
			_refresh()
	)
	GameState.economy_updated.connect(func():
		if visible:
			_refresh()
	)
	visible = false


func _make_ink(sz: int, col: Color = UIAssets.COLOR_INK_DARK, serif: bool = false) -> Label:
	var l := Label.new()
	UIAssets.style_ink_label(l, sz, col, serif)
	return l


func _make_card_row() -> HBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.76, 0.67, 0.48, 0.52)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.46, 0.35, 0.18, 0.55)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	pc.add_theme_stylebox_override("panel", sb)
	body_box.add_child(pc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(row)
	return row


func show_panel(tab_index: int = -1) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	if tab_index >= 0 and tab_index < tab_btns.size():
		_tab = tab_index
	_refresh()
	visible = true


func hide_panel() -> void:
	visible = false


func _refresh() -> void:
	var tag := GameState.player_tag
	if tag == "" or not GameState.countries.has(tag):
		visible = false
		return
	var c: Dictionary = GameState.countries[tag]
	var ts := GameState.tech_sys
	var stab := int(c.get("stability", 0))
	shield_flag_rect.texture = UIAssets.load_flag_tex(tag)
	title_label.text = "Gobierno — %s" % GameData.country_name(tag)
	summary_label.text = "Estab: %+d · Inf: %.1f%% · Fatiga: %.1f · Oro: %s" % [
		stab, float(c.get("inflation", 0.0)), float(c.get("war_exhaustion", 0.0)), GameState.get_treasury_display(tag)
	]

	for i in tab_btns.size():
		if i == _tab:
			UIAssets.style_gold_btn(tab_btns[i])
		else:
			UIAssets.style_dark_btn(tab_btns[i])

	for ch: Node in body_box.get_children():
		body_box.remove_child(ch)
		ch.queue_free()

	match _tab:
		0:
			_build_tech_tab(tag, c, ts)
		1:
			_build_policies_ideas_tab(tag, c, ts)
		2:
			_build_advisors_tab(tag, c, ts)
		3:
			_build_religion_tab(tag, c, ts)


func _build_tech_tab(tag: String, c: Dictionary, ts: TechSystem) -> void:
	var b: Dictionary = c.get("budget", {})
	var lvls: Dictionary = c.get("tech_levels", {})
	var inv: Dictionary = c.get("tech_invest", {})

	for branch in TechSystem.BRANCHES:
		var row := _make_card_row()
		row.add_child(UIAssets.make_icon_rect(UIAssets.icon("tech_" + str(branch)), Vector2(32, 32)))

		var lvl := int(lvls.get(branch, 3))
		var cur: float = maxf(0.0, float(inv.get(branch, 0.0)))
		var cost := maxf(1.0, ts.get_tech_cost(GameState, tag, branch))
		var pct := int(b.get(branch, 20))

		var col_box := VBoxContainer.new()
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", 3)
		row.add_child(col_box)

		var lbl := _make_ink(15, UIAssets.COLOR_INK_DARK, true)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var progress: String = "Sin inversión" if cur == 0.0 else ("<0,01" if cur < 0.01 else String.num(cur, 2).replace(".", ","))
		lbl.text = "%s  Nv.%d   —   %s / %s   ·   Presupuesto: %d%%" % [BRANCH_NAMES[branch], lvl, progress, String.num(cost, 2).replace(".", ","), pct]
		col_box.add_child(lbl)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 12)
		pb.max_value = cost
		pb.value = clampf(cur, 0.0, cost)
		pb.show_percentage = false
		col_box.add_child(pb)

		var cap_b := str(branch)
		row.add_child(_make_small_btn("-10%", func(): ts.set_budget_value(GameState, tag, cap_b, -10)))
		row.add_child(_make_small_btn("+10%", func(): ts.set_budget_value(GameState, tag, cap_b, 10)))
		row.add_child(_make_small_btn("Foco", func(): ts.set_budget_focus(GameState, tag, cap_b), true))

	# Fila de Estabilidad con icono real icon_stability.dds
	var srow := _make_card_row()
	srow.add_child(UIAssets.make_icon_rect(UIAssets.icon("stability"), Vector2(32, 32)))
	var stab := int(c.get("stability", 0))
	var scost := maxf(1.0, ts.get_stability_cost(GameState, tag))
	var sinv := float(c.get("stability_invest", 0.0))
	var spct := int(b.get("stability", 0))

	var scol := VBoxContainer.new()
	scol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scol.add_theme_constant_override("separation", 3)
	srow.add_child(scol)

	var slbl := _make_ink(15, UIAssets.COLOR_INK_GREEN if stab >= 0 else UIAssets.COLOR_INK_RED, true)
	slbl.text = "Estabilidad %+d   —   %d / %d   ·   Presup: %d%%   (Impuestos: %+d%%)" % [
		stab, int(sinv), int(scost), spct, maxi(0, stab) * 10
	]
	scol.add_child(slbl)

	var spb := ProgressBar.new()
	spb.custom_minimum_size = Vector2(0, 12)
	spb.max_value = scost
	spb.value = clampf(sinv, 0.0, scost)
	spb.show_percentage = false
	scol.add_child(spb)

	srow.add_child(_make_small_btn("-10%", func(): ts.set_budget_value(GameState, tag, "stability", -10)))
	srow.add_child(_make_small_btn("+10%", func(): ts.set_budget_value(GameState, tag, "stability", 10)))
	srow.add_child(_make_small_btn("Foco", func(): ts.set_budget_focus(GameState, tag, "stability"), true))


func _build_policies_ideas_tab(tag: String, c: Dictionary, ts: TechSystem) -> void:
	var max_slots := ts.get_max_idea_slots(GameState, tag)
	var owned_ideas: Array = c.get("ideas", [])
	var ihdr := _make_ink(17, UIAssets.COLOR_INK_DARK, true)
	ihdr.text = "Ideas Nacionales (%d / %d espacios — Gob. Nv.%d)" % [owned_ideas.size(), max_slots, ts.get_tech_level(GameState, tag, "government")]
	body_box.add_child(ihdr)

	var ideas_dict: Dictionary = GameData.internal_data.get("ideas", {})
	if not owned_ideas.is_empty():
		var active_row := HFlowContainer.new()
		active_row.add_theme_constant_override("h_separation", 8)
		body_box.add_child(active_row)
		for iid in owned_ideas:
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 4)
			chip.add_child(UIAssets.make_icon_rect(UIAssets.idea_icon(str(iid)), Vector2(28, 28)))
			var il := _make_ink(14, UIAssets.COLOR_INK_GREEN, true)
			il.text = str(ideas_dict.get(iid, {}).get("name", iid))
			chip.add_child(il)
			active_row.add_child(chip)

	var irow := HFlowContainer.new()
	irow.add_theme_constant_override("h_separation", 6)
	irow.add_theme_constant_override("v_separation", 6)
	body_box.add_child(irow)
	var featured: Array[String] = ["military_drill", "bureaucracy", "national_bank", "bill_of_rights", "colonial_ventures", "grand_army", "press_gangs", "church_attendance_duty"]
	for iid in featured:
		if not ideas_dict.has(iid) or iid in owned_ideas:
			continue
		var chk := ts.can_adopt_idea(GameState, tag, iid)
		var ib := Button.new()
		ib.text = str(ideas_dict[iid]["name"])
		UIAssets.set_btn_icon(ib, UIAssets.idea_icon(iid), 28)
		UIAssets.style_dark_btn(ib)
		ib.custom_minimum_size = Vector2(185, 42)
		ib.add_theme_font_size_override("font_size", 13)
		ib.disabled = not bool(chk["ok"])
		var cap_id: String = iid
		ib.pressed.connect(func(): ts.adopt_idea(GameState, tag, cap_id))
		irow.add_child(ib)

	var cd_rem := maxi(0, int(c.get("policy_cooldown_end_day", 0)) - GameClock.total_days)
	var phdr := _make_ink(17, UIAssets.COLOR_INK_DARK, true)
	phdr.text = "Políticas Internas" + (" (Espera: %d días)" % cd_rem if cd_rem > 0 else " (Listo para mover)")
	body_box.add_child(phdr)

	var cpol: Dictionary = c.get("policies", {})
	for pdef in GameData.internal_data.get("policies", []):
		var pk := str(pdef["id"])
		var val := int(cpol.get(pk, 0))
		var prow := _make_card_row()

		var cap_pk := pk
		var lb := _make_small_btn("◀", func(): ts.move_policy(GameState, tag, cap_pk, -1))
		lb.disabled = not bool(ts.can_move_policy(GameState, tag, pk, -1)["ok"])
		var rb := _make_small_btn("▶", func(): ts.move_policy(GameState, tag, cap_pk, 1))
		rb.disabled = not bool(ts.can_move_policy(GameState, tag, pk, 1)["ok"])
		var plbl := _make_ink(15, UIAssets.COLOR_INK_DARK, false)
		plbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plbl.text = "%s   [%+d]   %s" % [str(pdef["left_name"]), val, str(pdef["right_name"])]
		prow.add_child(lb)
		prow.add_child(plbl)
		prow.add_child(rb)


func _build_advisors_tab(tag: String, c: Dictionary, ts: TechSystem) -> void:
	var active: Array = c.get("advisors", [])
	var ahdr := _make_ink(17, UIAssets.COLOR_INK_DARK, true)
	ahdr.text = "Consejeros Activos (%d / 3)" % active.size()
	body_box.add_child(ahdr)

	if active.is_empty():
		var el := _make_ink(15, UIAssets.COLOR_INK_MUTED)
		el.text = "Ningún consejero contratado todavía."
		body_box.add_child(el)
	else:
		for i in active.size():
			var adv: Dictionary = active[i]
			var row := _make_card_row()
			var atype := str(adv.get("type", adv.get("id", "")))
			row.add_child(UIAssets.make_icon_rect(UIAssets.advisor_icon(atype), Vector2(44, 44)))
			var lbl := _make_ink(15, UIAssets.COLOR_INK_GREEN, true)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.text = "%s  (★%d)  ·  %s" % [str(adv["name"]), int(adv["skill"]), _fmt_mods(adv.get("modifiers", {}), int(adv["skill"]))]
			row.add_child(lbl)
			var cap_i := i
			row.add_child(_make_small_btn("Despedir", func(): ts.fire_advisor(GameState, tag, cap_i)))

	var phdr := _make_ink(17, UIAssets.COLOR_INK_DARK, true)
	phdr.text = "Corte Disponible (Jugador: Oro ∞)"
	body_box.add_child(phdr)

	var pool: Array = c.get("advisor_pool", [])
	for i in pool.size():
		var cand: Dictionary = pool[i]
		var row := _make_card_row()
		var ctype := str(cand.get("type", cand.get("id", "")))
		row.add_child(UIAssets.make_icon_rect(UIAssets.advisor_icon(ctype), Vector2(44, 44)))
		var lbl := _make_ink(15, UIAssets.COLOR_INK_DARK, false)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s  (★%d)  ·  %s" % [str(cand["name"]), int(cand["skill"]), _fmt_mods(cand.get("modifiers", {}), int(cand["skill"]))]
		row.add_child(lbl)
		var cap_i := i
		var hb := _make_small_btn("Contratar", func(): ts.hire_advisor(GameState, tag, cap_i), true)
		hb.disabled = active.size() >= 3
		row.add_child(hb)


func _build_religion_tab(tag: String, c: Dictionary, ts: TechSystem) -> void:
	var crel := str(c.get("religion", "catholic"))
	var rels: Dictionary = GameData.internal_data.get("religions", {})
	var rname := str(rels.get(crel, {}).get("name", GameData.religion_name(crel)))

	var top_row := _make_card_row()
	top_row.add_child(UIAssets.make_icon_rect(UIAssets.religion_icon(crel), Vector2(40, 40)))
	var rhdr := _make_ink(17, UIAssets.COLOR_INK_DARK, true)
	rhdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhdr.text = "Religión de Estado: %s  ·  Misioneros: %s (+%.2f/año)" % [
		rname, GameState.get_missionaries_display(tag), float(c.get("yearly_missionaries", 0.5))
	]
	top_row.add_child(rhdr)

	var allowed: Array = rels.get(crel, {}).get("allowed_conversion", [])
	if not allowed.is_empty():
		var crow := HFlowContainer.new()
		body_box.add_child(crow)
		var cl := _make_ink(15, UIAssets.COLOR_INK_MUTED)
		cl.text = "Convertir estado (-1 Estab):"
		crow.add_child(cl)
		for ar in allowed:
			var cap_r := str(ar)
			var ar_name: String = str(rels.get(cap_r, {}).get("name", GameData.religion_name(cap_r))).strip_edges()
			if ar_name.is_empty():
				ar_name = "Convertir"
			var cb := _make_small_btn(ar_name, func(): ts.convert_country_religion(GameState, tag, cap_r), true)
			cb.custom_minimum_size = Vector2(130, 38)
			crow.add_child(cb)

	var diff_provs: Array[int] = []
	for pid_v in c.get("provinces", []):
		var pid := int(pid_v)
		var pst: Dictionary = GameState.provinces.get(pid, {})
		if not bool(pst.get("is_colony", false)) and str(pst.get("religion", crel)) != crel:
			diff_provs.append(pid)

	var phdr := _make_ink(16, UIAssets.COLOR_INK_DARK, true)
	phdr.text = "Provincias de otra fe (%d)" % diff_provs.size()
	body_box.add_child(phdr)
	if diff_provs.is_empty():
		var ok_l := _make_ink(15, UIAssets.COLOR_INK_GREEN)
		ok_l.text = "Todas tus provincias siguen la fe del Estado."
		body_box.add_child(ok_l)
	else:
		for pid in diff_provs:
			var pst: Dictionary = GameState.provinces[pid]
			var pname := str(GameData.provinces.get(pid, {}).get("name", "Prov %d" % pid))
			var prel_id := str(pst.get("religion", ""))
			var prel: String = str(rels.get(prel_id, {}).get("name", GameData.religion_name(prel_id)))
			var row := _make_card_row()
			row.add_child(UIAssets.make_icon_rect(UIAssets.religion_icon(prel_id), Vector2(28, 28)))
			var lbl := _make_ink(15, UIAssets.COLOR_INK_DARK)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.text = "%s (%s)  ·  RR: %.1f%%" % [pname, prel, float(pst.get("revolt_risk", 0.0))]
			row.add_child(lbl)
			if GameState.missionaries_active.has(pid):
				var mit: Dictionary = GameState.missionaries_active[pid]
				var rem := maxi(1, int(mit["days_total"]) - int(mit["days_elapsed"]))
				var ml := _make_ink(14, UIAssets.COLOR_INK_MUTED, true)
				ml.text = "Convirtiendo (%dd)" % rem
				row.add_child(ml)
			else:
				var cap_p := pid
				var mb := _make_small_btn("Misionero", func(): ts.send_missionary(GameState, cap_p), true)
				mb.custom_minimum_size = Vector2(118, 38)
				mb.disabled = not bool(ts.can_send_missionary(GameState, pid)["ok"])
				row.add_child(mb)


func _make_small_btn(txt: String, cb: Callable, is_gold: bool = false) -> Button:
	var b := Button.new()
	b.text = txt.strip_edges()
	b.clip_text = false
	b.custom_minimum_size = Vector2(114 if is_gold else 76, 40)
	b.add_theme_font_size_override("font_size", 14)
	if is_gold:
		UIAssets.style_gold_btn(b)
	else:
		UIAssets.style_dark_btn(b)
	b.pressed.connect(cb)
	return b


func _fmt_mods(mods: Dictionary, mult: int) -> String:
	var parts: Array[String] = []
	for k in mods:
		if not MOD_NAMES.has(k):
			continue
		var v := float(mods[k]) * float(mult)
		parts.append("%s %+.2f" % [MOD_NAMES[k], v])
		if parts.size() >= 2:
			break
	return ", ".join(parts)
