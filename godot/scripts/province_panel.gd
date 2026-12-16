extends PanelContainer
## Panel clasico de Provincia EU3 PC en HD: cabecera con pintura de terreno, escudo heraldico,
## iconos reales de bien comercial, religion, fortaleza, unidades, edificios y misionero.

signal closed
signal play_requested(owner_tag: String)
signal select_army_requested(army_id: int)
signal select_fleet_requested(fleet_id: int)
signal diplomacy_requested(target_tag: String)
signal recruit_requested(pid: int, reg_type: String)
signal build_ship_requested(pid: int, ship_type: String)
signal colonize_requested(pid: int)
signal build_building_requested(pid: int, building_id: String)
signal send_missionary_requested(pid: int)
signal trade_cot_requested(cot_pid: int)

var flag_rect: TextureRect
var flag_color: ColorRect
var terrain_rect: TextureRect
var religion_icon_rect: TextureRect
var good_icon_rect: TextureRect
var name_label: Label
var owner_label: Label
var tax_label: Label
var culture_label: Label
var religion_label: Label
var fort_supply_label: Label
var recruit_row: HFlowContainer
var build_row: HFlowContainer
var recruit_status_label: Label
var recruit_inf_btn: Button
var recruit_cav_btn: Button
var recruit_art_btn: Button
var ship_gal_btn: Button
var ship_trp_btn: Button
var ship_big_btn: Button
var colonize_btn: Button
var play_button: Button
var army_button: Button
var fleet_button: Button
var cot_button: Button
var war_button: Button

var _current_pid: int = -1
var _current_cot_pid: int = -1
var _current_owner_tag: String = ""
var _current_army_id: int = -1
var _current_fleet_id: int = -1


func _apply_safe_area(padding: MarginContainer) -> void:
	var window_size: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var inset: int = 0
	if window_size.y > 0 and safe.has_area():
		inset = ceili(maxi(0, window_size.y - safe.end.y) * get_viewport_rect().size.y / window_size.y)
	padding.add_theme_constant_override("margin_bottom", 12 + inset)
	custom_minimum_size = Vector2(0, 232 + inset)


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	var padding := MarginContainer.new()
	add_child(padding)
	padding.add_child(root)
	_apply_safe_area(padding)
	get_viewport().size_changed.connect(_apply_safe_area.bind(padding))

	# --- Cabecera con ilustracion de terreno de EU3 PC, escudo heraldico, religion, bien y cerrar ---
	var hdr_wrap := Control.new()
	hdr_wrap.custom_minimum_size = Vector2(0, 68)
	hdr_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hdr_wrap)

	terrain_rect = TextureRect.new()
	terrain_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	terrain_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	terrain_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	terrain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_wrap.add_child(terrain_rect)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.04, 0.05, 0.03, 0.30)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_wrap.add_child(scrim)

	var hdr_border := Panel.new()
	hdr_border.set_anchors_preset(Control.PRESET_FULL_RECT)
	hdr_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0, 0, 0, 0)
	hsb.border_width_left = 2
	hsb.border_width_top = 2
	hsb.border_width_right = 2
	hsb.border_width_bottom = 2
	hsb.border_color = Color(0.76, 0.62, 0.28, 0.88)
	hdr_border.add_theme_stylebox_override("panel", hsb)
	hdr_wrap.add_child(hdr_border)

	var hdr_row := HBoxContainer.new()
	hdr_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	hdr_row.offset_left = 8
	hdr_row.offset_right = -8
	hdr_row.offset_top = 4
	hdr_row.offset_bottom = -4
	hdr_row.add_theme_constant_override("separation", 10)
	hdr_wrap.add_child(hdr_row)

	# Escudo heraldico con marco original shield_frame.dds
	var flag_box := Control.new()
	flag_box.custom_minimum_size = Vector2(60, 60)
	flag_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(flag_box)

	flag_color = ColorRect.new()
	flag_color.anchor_left = 0.14
	flag_color.anchor_top = 0.14
	flag_color.anchor_right = 0.84
	flag_color.anchor_bottom = 0.84
	flag_box.add_child(flag_color)

	var shield_d := UIAssets.create_shield(Vector2(60, 60), false)
	var sroot: Control = shield_d["root"]
	sroot.set_anchors_preset(Control.PRESET_FULL_RECT)
	flag_box.add_child(sroot)
	flag_rect = shield_d["flag_rect"]

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.alignment = BoxContainer.ALIGNMENT_CENTER
	title_col.add_theme_constant_override("separation", 1)
	hdr_row.add_child(title_col)

	name_label = Label.new()
	UIAssets.style_heading(name_label, 23, UIAssets.COLOR_GOLD_TEXT)
	owner_label = Label.new()
	UIAssets.style_light_label(owner_label, 16, UIAssets.COLOR_IVORY_TEXT)
	title_col.add_child(name_label)
	title_col.add_child(owner_label)

	# Iconos grandes de Religion y Bien Comercial en la cabecera
	religion_icon_rect = UIAssets.make_icon_rect(null, Vector2(42, 42))
	religion_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(religion_icon_rect)

	good_icon_rect = UIAssets.make_icon_rect(null, Vector2(44, 44))
	good_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(good_icon_rect)

	var close := UIAssets.make_close_button(_on_close, 48.0)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(close)

	# --- Cuerpo principal: estadisticas, reclutamiento, edificios y botones de accion ---
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	body.add_child(vbox)

	# Fila de cifras de provincia con iconos reales
	var chips: HFlowContainer = HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 14)
	vbox.add_child(chips)

	chips.add_child(UIAssets.make_icon_rect(UIAssets.icon("gold"), Vector2(20, 20)))
	tax_label = _make_label(15, Color(1.0, 0.90, 0.45))
	chips.add_child(tax_label)

	culture_label = _make_label(15, UIAssets.COLOR_IVORY_TEXT)
	chips.add_child(culture_label)

	religion_label = _make_label(15, Color(0.95, 0.88, 0.72))
	chips.add_child(religion_label)

	chips.add_child(UIAssets.make_icon_rect(UIAssets.icon("fort"), Vector2(20, 20)))
	fort_supply_label = _make_label(15, Color(0.84, 0.92, 0.86))
	chips.add_child(fort_supply_label)

	# Fila de reclutamiento terrestre y naval con iconos reales de unit_types_strip.dds
	recruit_row = HFlowContainer.new()
	recruit_row.add_theme_constant_override("h_separation", 5)
	recruit_row.visible = false
	vbox.add_child(recruit_row)

	recruit_inf_btn = _make_action_btn("+Inf", func(): recruit_requested.emit(_current_pid, "infantry"), 84, UIAssets.icon("unit_infantry"))
	recruit_cav_btn = _make_action_btn("+Cab", func(): recruit_requested.emit(_current_pid, "cavalry"), 84, UIAssets.icon("unit_cavalry"))
	recruit_art_btn = _make_action_btn("+Art", func(): recruit_requested.emit(_current_pid, "artillery"), 84, UIAssets.icon("unit_artillery"))
	ship_gal_btn = _make_action_btn("+Gal", func(): build_ship_requested.emit(_current_pid, "galley"), 82, UIAssets.icon("unit_galley"))
	ship_trp_btn = _make_action_btn("+Trp", func(): build_ship_requested.emit(_current_pid, "transport"), 82, UIAssets.icon("unit_transport"))
	ship_big_btn = _make_action_btn("+Pes", func(): build_ship_requested.emit(_current_pid, "big_ship"), 82, UIAssets.icon("unit_big_ship"))
	recruit_status_label = _make_label(14, Color(0.68, 0.96, 0.76))
	for b in [recruit_inf_btn, recruit_cav_btn, recruit_art_btn, ship_gal_btn, ship_trp_btn, ship_big_btn, recruit_status_label]:
		recruit_row.add_child(b)

	# Fila de edificios base (con iconos reales de buildings_latingfx.dds) y misionero
	build_row = HFlowContainer.new()
	build_row.add_theme_constant_override("h_separation", 5)
	build_row.visible = false
	vbox.add_child(build_row)

	# Columna derecha de acciones principales (botones dorados clasicos de EU3)
	var actions: GridContainer = GridContainer.new()
	actions.columns = 2
	actions.add_theme_constant_override("h_separation", 8)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(actions)

	colonize_btn = _make_primary_btn("Enviar colono", 168, UIAssets.icon("colonist"))
	colonize_btn.visible = false
	colonize_btn.pressed.connect(func():
		if _current_pid > 0:
			colonize_requested.emit(_current_pid)
	)
	actions.add_child(colonize_btn)

	play_button = _make_primary_btn("Jugar", 142, UIAssets.icon("prestige"))
	play_button.add_theme_font_size_override("font_size", 20)
	play_button.visible = false
	play_button.pressed.connect(func():
		if _current_owner_tag != "":
			play_requested.emit(_current_owner_tag)
	)
	actions.add_child(play_button)

	army_button = _make_primary_btn("Ejército", 146, UIAssets.icon("unit_infantry"))
	army_button.visible = false
	army_button.pressed.connect(func():
		if _current_army_id > 0:
			select_army_requested.emit(_current_army_id)
	)
	actions.add_child(army_button)

	fleet_button = _make_primary_btn("Flota", 132, UIAssets.icon("unit_big_ship"))
	fleet_button.visible = false
	fleet_button.pressed.connect(func():
		if _current_fleet_id > 0:
			select_fleet_requested.emit(_current_fleet_id)
	)
	actions.add_child(fleet_button)

	cot_button = _make_primary_btn("Comercio", 146, UIAssets.icon("merchant"))
	cot_button.visible = false
	cot_button.pressed.connect(func():
		if _current_cot_pid > 0:
			trade_cot_requested.emit(_current_cot_pid)
	)
	actions.add_child(cot_button)

	war_button = _make_primary_btn("Diplomacia", 152, UIAssets.icon("diplomat"))
	war_button.visible = false
	war_button.pressed.connect(func():
		if _current_owner_tag != "":
			diplomacy_requested.emit(_current_owner_tag)
	)
	actions.add_child(war_button)

	var refresh_cb := func():
		if visible and _current_pid > 0:
			show_province(_current_pid)
	GameState.recruitment_changed.connect(refresh_cb)
	GameState.fleets_changed.connect(refresh_cb)
	GameState.colonies_changed.connect(refresh_cb)
	GameState.internal_changed.connect(refresh_cb)
	GameState.full_map_toggled.connect(func(_enabled: bool): refresh_cb.call())
	GameState.discovery_changed.connect(func(tag: String, pid: int):
		if tag == GameState.player_tag and pid == _current_pid:
			refresh_cb.call()
	)
	GameState.province_controller_changed.connect(func(pid: int, _c: String):
		if visible and pid == _current_pid:
			show_province(_current_pid)
	)
	visible = false


func _make_primary_btn(txt: String, min_w: int, ic: Texture2D = null) -> Button:
	var b := Button.new()
	b.text = txt
	if ic != null:
		UIAssets.set_btn_icon(b, ic, 24)
	b.custom_minimum_size = Vector2(min_w, 50)
	b.add_theme_font_size_override("font_size", 16)
	UIAssets.style_gold_btn(b)
	return b


func _make_action_btn(txt: String, cb: Callable, min_w: int, ic: Texture2D = null) -> Button:
	var b := Button.new()
	b.text = txt
	if ic != null:
		UIAssets.set_btn_icon(b, ic, 22)
	b.custom_minimum_size = Vector2(min_w, 38)
	b.add_theme_font_size_override("font_size", 13)
	UIAssets.style_dark_btn(b)
	b.pressed.connect(cb)
	return b


func _make_label(size: int, col: Color = UIAssets.COLOR_IVORY_TEXT) -> Label:
	var l := Label.new()
	UIAssets.style_light_label(l, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


func _on_close() -> void:
	hide_panel()
	closed.emit()


func hide_panel() -> void:
	_current_pid = -1
	visible = false


func show_province(id: int) -> void:
	if not GameData.provinces.has(id):
		return
	_current_pid = id
	var p: Dictionary = GameData.provinces[id]
	var st: Dictionary = GameState.provinces.get(id, p["state"])
	flag_rect.texture = null
	flag_color.color = Color(0, 0, 0, 0)
	religion_icon_rect.texture = null
	good_icon_rect.texture = null
	_current_owner_tag = ""
	_current_army_id = -1
	_current_fleet_id = -1
	_current_cot_pid = -1
	play_button.visible = false
	army_button.visible = false
	fleet_button.visible = false
	cot_button.visible = false
	war_button.visible = false
	recruit_row.visible = false
	build_row.visible = false
	colonize_btn.visible = false
	fort_supply_label.text = ""

	# Cabecera de terreno pintado de EU3 PC
	var terrain_id := str(p.get("terrain", "plains"))
	terrain_rect.texture = UIAssets.terrain_banner(terrain_id)

	# Terra Incognita
	if not GameState.is_visually_discovered(GameState.player_tag, id):
		name_label.text = "Terra Incognita"
		owner_label.text = "Región inexplorada — Usa una flota en modo Explorar"
		tax_label.text = ""
		culture_label.text = ""
		religion_label.text = ""
		flag_color.color = Color(0.84, 0.79, 0.68)
		visible = true
		return

	name_label.text = p["name"]
	if p["type"] == "sea":
		owner_label.text = "Zona marítima (Mar abierto)" if bool(p.get("is_open_sea", false)) else "Zona marítima costera"
		tax_label.text = ""
		culture_label.text = ""
		religion_label.text = ""
		flag_color.color = Color(0.14, 0.30, 0.50)
		if GameState.mode == GameState.Mode.PLAYING:
			var fls := GameState.naval_sys.fleets_at_province(GameState, id, GameState.player_tag)
			if not fls.is_empty():
				_current_fleet_id = int(fls[0]["id"])
				fleet_button.text = "Flota (⚓%d)" % int(fls[0]["ship_count"])
				fleet_button.visible = true
		visible = true
		return

	var tag: String = str(st.get("owner", ""))
	var is_col := bool(st.get("is_colony", false))
	if tag == "":
		owner_label.text = "Sin dueño (Colonizable)" if p["type"] == "land" else "Tierra baldía"
		flag_color.color = Color(0.35, 0.35, 0.32)
	else:
		var txt := "%s — %s" % [tag, GameData.country_name(tag)]
		if is_col:
			txt += "  [Colonia: %d/1000 hab.]" % int(floor(float(st.get("citysize", 100.0))))
		var ctl: String = str(st.get("controller", tag))
		if ctl != tag:
			txt += "  (Ocupada por %s)" % GameData.country_name(ctl)
		if GameState.mode == GameState.Mode.COUNTRY_SELECT and GameState.countries.has(tag):
			var cinfo: Dictionary = GameState.countries[tag]
			txt += "  [%d prov · Imp. %d]" % [cinfo["provinces"].size(), int(cinfo["total_base_tax"])]
			_current_owner_tag = tag
			play_button.visible = true
		owner_label.text = txt
		if GameData.countries.has(tag):
			var c: Dictionary = GameData.countries[tag]
			var col: Array = c["color"]
			flag_color.color = Color8(int(col[0]), int(col[1]), int(col[2]))
			flag_rect.texture = UIAssets.load_flag_tex(tag)

	var rel_id := str(st.get("religion", ""))
	if rel_id != "":
		religion_icon_rect.texture = UIAssets.religion_icon(rel_id)
	var good_id := str(st.get("trade_goods", "unknown"))
	good_icon_rect.texture = UIAssets.good_icon(good_id)

	if GameState.mode == GameState.Mode.PLAYING:
		if tag != "" and tag != GameState.player_tag and GameState.countries.has(tag):
			_current_owner_tag = tag
			war_button.visible = true
			war_button.disabled = false
			war_button.text = "Diplomacia (Guerra)" if GameState.are_at_war(GameState.player_tag, tag) else "Diplomacia"

		var prov_cot_map: Dictionary = GameData.trade_data.get("province_cot", {})
		var linked_cot: int = id if GameState.cots.has(id) else int(st.get("cot_id", prov_cot_map.get(str(id), -1)))
		if linked_cot > 0 and GameState.cots.has(linked_cot):
			_current_cot_pid = linked_cot
			cot_button.visible = true
			cot_button.text = "Comercio (%d)" % int(round(float(GameState.cots[linked_cot]["value"]))) if GameState.cots.has(id) else "Comercio"

		if (tag == "" and p["type"] == "land") or (tag == GameState.player_tag and is_col):
			var cchk := GameState.colonial_sys.can_colonize(GameState, GameState.player_tag, id)
			colonize_btn.visible = true
			colonize_btn.disabled = not bool(cchk.get("ok", false))
			if bool(cchk.get("ok", false)):
				colonize_btn.text = "+Colono (+100)" if is_col else "Colonizar (1 Col)"
			else:
				colonize_btn.text = str(cchk.get("reason", "No colonizable"))

		var armies := GameState.army_sys.armies_in_province(GameState, id, GameState.player_tag)
		for a in armies:
			if int(a.get("in_battle_province", -1)) <= 0 and not bool(a.get("retreating", false)):
				_current_army_id = int(a["id"])
				var tr := int(a.get("troops", 0))
				army_button.text = "Ejército (%.1fk)" % (float(tr) / 1000.0)
				army_button.visible = true
				break

		var fls := GameState.naval_sys.fleets_at_province(GameState, id, GameState.player_tag)
		if not fls.is_empty():
			_current_fleet_id = int(fls[0]["id"])
			fleet_button.text = "Flota (⚓%d)" % int(fls[0]["ship_count"])
			fleet_button.visible = true

		# Reclutamiento + Astillero + Edificios + Misionero en provincia propia completa
		if tag == GameState.player_tag and not is_col and str(st.get("controller", tag)) == tag:
			recruit_row.visible = true
			var can_i := GameState.recruit_sys.can_recruit(GameState, id, "infantry")
			var can_c := GameState.recruit_sys.can_recruit(GameState, id, "cavalry")
			var can_a := GameState.recruit_sys.can_recruit(GameState, id, "artillery")
			recruit_inf_btn.disabled = not bool(can_i.get("ok", false))
			recruit_cav_btn.disabled = not bool(can_c.get("ok", false))
			recruit_art_btn.disabled = not bool(can_a.get("ok", false))

			var coastal := GameData.is_coastal(id)
			ship_gal_btn.visible = coastal
			ship_trp_btn.visible = coastal
			ship_big_btn.visible = coastal
			if coastal:
				ship_gal_btn.disabled = not bool(GameState.naval_sys.can_build_ship(GameState, id, "galley").get("ok", false))
				ship_trp_btn.disabled = not bool(GameState.naval_sys.can_build_ship(GameState, id, "transport").get("ok", false))
				ship_big_btn.disabled = not bool(GameState.naval_sys.can_build_ship(GameState, id, "big_ship").get("ok", false))

			var rq: Array = GameState.recruit_queue.get(id, [])
			var sq: Array = GameState.ship_queue.get(id, [])
			if not rq.is_empty():
				var it: Dictionary = rq[0]
				var rem := maxi(1, int(it["days_total"]) - int(it["days_elapsed"]))
				recruit_status_label.text = "%s: %dd" % [{"infantry": "Infantería", "cavalry": "Caballería", "artillery": "Artillería"}.get(it["type"], "Tropas"), rem]
			elif not sq.is_empty():
				var sit: Dictionary = sq[0]
				var srem := maxi(1, int(sit["days_total"]) - int(sit["days_elapsed"]))
				recruit_status_label.text = "Barco: %dd" % srem
			else:
				recruit_status_label.text = "Oro ∞"

			build_row.visible = true
			for ch: Node in build_row.get_children():
				build_row.remove_child(ch)
				ch.queue_free()
			var bq: Dictionary = GameState.building_queue.get(id, {})
			if not bq.is_empty():
				var bid_cur := str(bq["building_id"])
				var bname := str(GameData.internal_data.get("buildings", {}).get(bid_cur, {}).get("name", bid_cur))
				var brem := maxi(1, int(bq["days_total"]) - int(bq["days_elapsed"]))
				build_row.add_child(UIAssets.make_icon_rect(UIAssets.building_icon(bid_cur), Vector2(28, 28)))
				var bl := _make_label(14, Color(1.0, 0.88, 0.45))
				bl.text = "Construyendo %s (%dd)" % [bname, brem]
				build_row.add_child(bl)
			else:
				var avail_b := GameState.tech_sys.get_available_buildings_for_province(GameState, id)
				var shown := 0
				for binfo in avail_b:
					if shown >= 4:
						break
					var cap_bid := str(binfo["id"])
					var bb := _make_action_btn("+%s" % str(binfo["name"]), func(): build_building_requested.emit(_current_pid, cap_bid), 108, UIAssets.building_icon(cap_bid))
					build_row.add_child(bb)
					shown += 1
				var built_cnt := (st.get("buildings", []) as Array).size()
				var bl2 := _make_label(14, UIAssets.COLOR_MUTED_GOLD)
				bl2.text = "Edif: %d" % built_cnt
				build_row.add_child(bl2)

			var mchk := GameState.tech_sys.can_send_missionary(GameState, id)
			if GameState.missionaries_active.has(id):
				var mit: Dictionary = GameState.missionaries_active[id]
				var mrem := maxi(1, int(mit["days_total"]) - int(mit["days_elapsed"]))
				build_row.add_child(UIAssets.make_icon_rect(UIAssets.icon("missionary"), Vector2(24, 24)))
				var ml := _make_label(14, Color(1.0, 0.85, 0.45))
				ml.text = "Misionero: %dd" % mrem
				build_row.add_child(ml)
			elif bool(mchk["ok"]):
				var mb := _make_action_btn("Misionero", func(): send_missionary_requested.emit(_current_pid), 116, UIAssets.icon("missionary"))
				build_row.add_child(mb)

	var tax = st.get("base_tax", 0)
	var tax_txt: String = str(int(tax)) if float(tax) == floorf(float(tax)) else str(tax)
	tax_label.text = "Impuesto base: %s" % tax_txt
	culture_label.text = "Cultura: %s" % GameData.culture_name(st.get("culture", "—"))
	religion_label.text = "Religión: %s" % GameData.religion_name(rel_id if rel_id != "" else "—")
	if p["type"] == "land":
		var flvl := int(st.get("fort_level", 0))
		var ref_tag := GameState.player_tag if GameState.player_tag != "" else tag
		var slim := GameState.siege_sys.get_supply_limit(GameState, id, ref_tag)
		var rr := float(st.get("revolt_risk", 0.0))
		var gname := GameState.trade_sys.get_trade_good_name(good_id)
		fort_supply_label.text = "Fort: %d · Sum: %.1f · RR: %.1f%% · %s" % [flvl, slim, rr, gname]
	visible = true
