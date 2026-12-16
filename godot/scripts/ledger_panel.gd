extends PanelContainer
## Libro de Estadisticas resumido (LedgerPanel) en pergamino EU3 PC con 5 pestanas rapidas:
## 1) Economia, 2) Ejercitos, 3) Flotas, 4) Religiones, 5) Guerras y Paces.

signal closed

const TABS := ["Economía", "Ejércitos", "Flotas", "Religiones", "Guerras"]

var _tab: int = 0
var tab_btns: Array[Button] = []
var header_lbl: Label
var rows_box: VBoxContainer


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -470
	offset_right = 470
	offset_top = -285
	offset_bottom = 285

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	var hdr := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.11, 0.12, 0.08, 0.95)
	hsb.border_width_left = 2; hsb.border_width_top = 2; hsb.border_width_right = 2; hsb.border_width_bottom = 2
	hsb.border_color = Color(0.78, 0.62, 0.26, 0.96)
	hsb.corner_radius_top_left = 5; hsb.corner_radius_top_right = 5; hsb.corner_radius_bottom_left = 5; hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 10; hsb.content_margin_right = 10; hsb.content_margin_top = 6; hsb.content_margin_bottom = 6
	hdr.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hdr.add_child(hrow)

	hrow.add_child(UIAssets.make_icon_rect(UIAssets.auth_tex("button_ledger.png"), Vector2(36, 30)))
	var title := Label.new()
	title.text = "Libro de Estadísticas del Mundo"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_heading(title, 21, UIAssets.COLOR_GOLD_TEXT)
	hrow.add_child(title)

	hrow.add_child(UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 40.0))

	# 5 pestanas rapidas tactiles
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 6)
	root.add_child(trow)

	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 38)
		b.add_theme_font_size_override("font_size", 14)
		var idx := i
		b.pressed.connect(func():
			AudioSystem.play_sfx("click")
			show_tab(idx)
		)
		trow.add_child(b)
		tab_btns.append(b)

	header_lbl = Label.new()
	UIAssets.style_ink_label(header_lbl, 14, UIAssets.COLOR_INK_DARK, true)
	root.add_child(header_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	rows_box = VBoxContainer.new()
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 4)
	scroll.add_child(rows_box)

	visible = false


func show_panel(tab_idx: int = 0) -> void:
	show_tab(tab_idx)
	visible = true


func hide_panel() -> void:
	visible = false


func show_tab(idx: int) -> void:
	_tab = clampi(idx, 0, TABS.size() - 1)
	for i in tab_btns.size():
		if i == _tab:
			UIAssets.style_gold_btn(tab_btns[i])
		else:
			UIAssets.style_dark_btn(tab_btns[i])
	refresh()


func _add_row(flag_tex: Texture2D, col_left: String, col_right: String, highlight: bool = false) -> void:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.89, 0.68, 0.95) if highlight else Color(0.92, 0.87, 0.75, 0.78)
	sb.border_width_bottom = 1
	sb.border_color = Color(0.64, 0.52, 0.30, 0.45)
	sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 4; sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	panel.add_child(hb)
	if flag_tex != null:
		hb.add_child(UIAssets.make_icon_rect(flag_tex, Vector2(22, 22)))

	var l1 := Label.new()
	l1.text = col_left
	l1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_ink_label(l1, 13, UIAssets.COLOR_INK_DARK, highlight)
	hb.add_child(l1)

	var l2 := Label.new()
	l2.text = col_right
	UIAssets.style_ink_label(l2, 13, UIAssets.COLOR_INK_MUTED if not highlight else Color(0.14, 0.38, 0.14), false)
	hb.add_child(l2)
	rows_box.add_child(panel)


func refresh() -> void:
	for ch: Node in rows_box.get_children():
		rows_box.remove_child(ch)
		ch.queue_free()
	var ptag := GameState.player_tag

	match _tab:
		0: # Economia
			header_lbl.text = "Potencias Económicas (Ingreso mensual / anual y provincias)"
			var items: Array[Dictionary] = []
			for tag_v in GameState.countries:
				var tag := str(tag_v)
				var c: Dictionary = GameState.countries[tag]
				var pcnt := (c.get("provinces", []) as Array).size()
				if pcnt == 0:
					continue
				var inc := float(c.get("monthly_tax", 0.0)) + float(c.get("monthly_trade", 0.0))
				items.append({"tag": tag, "inc": inc, "provs": pcnt, "tax": float(c.get("total_base_tax", 0.0))})
			items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["inc"]) > float(b["inc"]))
			for i in mini(30, items.size()):
				var it: Dictionary = items[i]
				var tag := str(it["tag"])
				var inc := float(it["inc"])
				var tr_val := float(GameState.countries[tag].get("treasury", 0.0))
				var tr_disp := "Tesoro: ∞" if (tag == ptag or is_inf(tr_val)) else ("Tesoro: %.0f d." % tr_val)
				_add_row(UIAssets.load_flag_tex(tag), "#%d  %s (%d prov.)" % [i + 1, GameData.country_name(tag), int(it["provs"])],
						"%.1f/mes · %.0f/año · %s" % [inc, inc * 12.0, tr_disp], tag == ptag)

		1: # Ejercitos
			header_lbl.text = "Fuerzas Terrestres por País (Infantería / Caballería / Artillería / Total)"
			var by_tag: Dictionary = {}
			for aid_v in GameState.armies:
				var a: Dictionary = GameState.armies[aid_v]
				var tag := str(a.get("owner", ""))
				if tag == "" or tag == "REB":
					continue
				if not by_tag.has(tag):
					by_tag[tag] = {"inf": 0, "cav": 0, "art": 0, "tot": 0}
				var d: Dictionary = by_tag[tag]
				for reg in a.get("regiments", []):
					var s := int(reg.get("strength", 0))
					var rt := str(reg.get("type", "infantry"))
					if rt == "cavalry": d["cav"] = int(d["cav"]) + s
					elif rt == "artillery": d["art"] = int(d["art"]) + s
					else: d["inf"] = int(d["inf"]) + s
					d["tot"] = int(d["tot"]) + s
			var list: Array[Dictionary] = []
			for tag_v in by_tag:
				var d: Dictionary = by_tag[tag_v]
				d["tag"] = str(tag_v)
				list.append(d)
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tot"]) > int(b["tot"]))
			for i in mini(30, list.size()):
				var d: Dictionary = list[i]
				var tag := str(d["tag"])
				_add_row(UIAssets.load_flag_tex(tag), "#%d  %s" % [i + 1, GameData.country_name(tag)],
						"Inf %d · Cab %d · Art %d · Total: %d" % [int(d["inf"]), int(d["cav"]), int(d["art"]), int(d["tot"])], tag == ptag)

		2: # Flotas
			header_lbl.text = "Armadas Navales por País (Total de navíos)"
			var by_tag: Dictionary = {}
			for fid_v in GameState.fleets:
				var fl: Dictionary = GameState.fleets[fid_v]
				var tag := str(fl.get("owner", ""))
				if tag == "":
					continue
				if not by_tag.has(tag):
					by_tag[tag] = {"big": 0, "light": 0, "galley": 0, "trans": 0, "tot": 0}
				var d: Dictionary = by_tag[tag]
				for sh in fl.get("ships", []):
					var st := str(sh.get("type", "galley"))
					if st == "big_ship": d["big"] = int(d["big"]) + 1
					elif st == "light_ship": d["light"] = int(d["light"]) + 1
					elif st == "transport": d["trans"] = int(d["trans"]) + 1
					else: d["galley"] = int(d["galley"]) + 1
					d["tot"] = int(d["tot"]) + 1
			var list: Array[Dictionary] = []
			for tag_v in by_tag:
				var d: Dictionary = by_tag[tag_v]
				d["tag"] = str(tag_v)
				list.append(d)
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tot"]) > int(b["tot"]))
			for i in mini(30, list.size()):
				var d: Dictionary = list[i]
				var tag := str(d["tag"])
				_add_row(UIAssets.load_flag_tex(tag), "#%d  %s" % [i + 1, GameData.country_name(tag)],
						"Carracas %d · Lig %d · Galeras %d · Transp %d · Total: %d" % [int(d["big"]), int(d["light"]), int(d["galley"]), int(d["trans"]), int(d["tot"])], tag == ptag)

		3: # Religiones
			header_lbl.text = "Distribución Mundial de Religiones (Provincias y Naciones)"
			var r_provs: Dictionary = {}
			var r_cnts: Dictionary = {}
			for pid_v in GameState.provinces:
				var r := str(GameState.provinces[pid_v].get("religion", ""))
				if r != "":
					r_provs[r] = int(r_provs.get(r, 0)) + 1
			for tag_v in GameState.countries:
				var c: Dictionary = GameState.countries[tag_v]
				if (c.get("provinces", []) as Array).is_empty():
					continue
				var r := str(c.get("religion", ""))
				if r != "":
					r_cnts[r] = int(r_cnts.get(r, 0)) + 1
			var rlist: Array[Dictionary] = []
			for rv in r_provs:
				rlist.append({"rel": str(rv), "provs": int(r_provs[rv]), "cnts": int(r_cnts.get(rv, 0))})
			rlist.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["provs"]) > int(b["provs"]))
			var p_rel := str(GameState.countries.get(ptag, {}).get("religion", ""))
			for d in rlist:
				var r := str(d["rel"])
				_add_row(UIAssets.religion_icon(r), GameData.religion_name(r),
						"%d provincias · %d naciones" % [int(d["provs"]), int(d["cnts"])], r == p_rel)

		4: # Guerras y Paces
			header_lbl.text = "Guerras Activas (%d) y Tratados de Paz Recientes" % GameState.wars.size()
			if GameState.wars.is_empty():
				_add_row(UIAssets.icon("diplomat"), "Paz en el mundo conocido", "No hay guerras activas actualmente", false)
			else:
				for w in GameState.wars:
					var atk := str(w.get("attacker_leader", ""))
					var ws := int(w.get("warscore", 0))
					var in_w: bool = (ptag != "" and (ptag in (w.get("attackers", []) as Array) or ptag in (w.get("defenders", []) as Array)))
					_add_row(UIAssets.load_flag_tex(atk), GameState.diplomacy_sys.war_title(w),
							"Puntuación: %+d%% · CB: %s" % [ws, GameState.diplomacy_sys.war_cause(w)], in_w)
			var ph: Array[Dictionary] = GameState.authenticity_sys.peace_history if GameState.authenticity_sys != null else []
			if not ph.is_empty():
				for i in range(ph.size() - 1, maxi(-1, ph.size() - 10), -1):
					var entry: Dictionary = ph[i]
					_add_row(UIAssets.icon("diplomat"), str(entry.get("text", "")), str(entry.get("date", "")), false)
