extends PanelContainer
## Ventana clasica de Combate EU3 PC (BattleWindow):
## Escudos, generales (Fuego/Choque), fase activa, dados visuales 0-9 rodando en cada ronda,
## modificadores de terreno/rio/desembarco, regimientos Inf/Cab/Art, moral, bajas y Retirada tactil.

signal closed

var _battle_pid: int = -1
var _last_phase: int = -1
var _last_a_dice: int = -1
var _last_d_dice: int = -1
var _roll_flash: float = 0.0

var title_label: Label
var phase_label: Label
var mods_label: Label
var atk_flag: TextureRect
var def_flag: TextureRect
var atk_name: Label
var def_name: Label
var atk_gen_label: Label
var def_gen_label: Label
var atk_regs_label: Label
var def_regs_label: Label
var atk_stats: Label
var def_stats: Label
var atk_morale_bar: ProgressBar
var def_morale_bar: ProgressBar
var atk_dice_box: PanelContainer
var def_dice_box: PanelContainer
var atk_dice_label: Label
var def_dice_label: Label
var retreat_btn: Button


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	custom_minimum_size = Vector2(0, 268)
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Cabecera oscura estilo madera/marmol y oro
	var hdr_bar := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.11, 0.13, 0.09, 0.94)
	hsb.border_width_left = 2; hsb.border_width_top = 2; hsb.border_width_right = 2; hsb.border_width_bottom = 2
	hsb.border_color = Color(0.78, 0.62, 0.26, 0.95)
	hsb.corner_radius_top_left = 5; hsb.corner_radius_top_right = 5; hsb.corner_radius_bottom_left = 5; hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 10; hsb.content_margin_right = 10; hsb.content_margin_top = 6; hsb.content_margin_bottom = 6
	hdr_bar.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr_bar)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	hdr_bar.add_child(header)

	header.add_child(UIAssets.make_icon_rect(UIAssets.icon("war_swords"), Vector2(28, 28)))
	title_label = Label.new()
	UIAssets.style_heading(title_label, 20, UIAssets.COLOR_GOLD_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)

	phase_label = Label.new()
	UIAssets.style_heading(phase_label, 17, Color(1.0, 0.88, 0.40))
	header.add_child(phase_label)

	retreat_btn = Button.new()
	retreat_btn.text = "Retirarse"
	retreat_btn.custom_minimum_size = Vector2(154, 42)
	retreat_btn.add_theme_font_size_override("font_size", 15)
	UIAssets.style_gold_btn(retreat_btn)
	retreat_btn.pressed.connect(_on_retreat_pressed)
	header.add_child(retreat_btn)

	header.add_child(UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 42.0))

	# Cuerpo principal: Atacante | Arena de Dados 0-9 y Modificadores | Defensor
	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 14)
	root.add_child(main_row)

	main_row.add_child(_build_side_box(true))
	main_row.add_child(_build_center_dice_arena())
	main_row.add_child(_build_side_box(false))

	GameState.battles_changed.connect(_on_battles_changed)
	visible = false


func _process(delta: float) -> void:
	if _roll_flash > 0.0:
		_roll_flash = maxf(0.0, _roll_flash - delta * 2.5)
		var sc := 1.0 + _roll_flash * 0.14
		if atk_dice_box != null:
			atk_dice_box.scale = Vector2(sc, sc)
		if def_dice_box != null:
			def_dice_box.scale = Vector2(sc, sc)


func _make_die_widget(tint: Color) -> Dictionary:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(62, 62)
	box.pivot_offset = Vector2(31, 31)
	var sb := StyleBoxFlat.new()
	sb.bg_color = tint
	sb.border_width_left = 3; sb.border_width_top = 3; sb.border_width_right = 3; sb.border_width_bottom = 3
	sb.border_color = Color(0.92, 0.78, 0.36, 1.0)
	sb.corner_radius_top_left = 8; sb.corner_radius_top_right = 8; sb.corner_radius_bottom_left = 8; sb.corner_radius_bottom_right = 8
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	box.add_theme_stylebox_override("panel", sb)

	var l := Label.new()
	l.text = "0"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIAssets.style_heading(l, 32, Color(0.99, 0.96, 0.86))
	box.add_child(l)
	return {"box": box, "label": l}


func _build_center_dice_arena() -> PanelContainer:
	var arena := PanelContainer.new()
	arena.custom_minimum_size = Vector2(238, 172)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.10, 0.06, 0.90)
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color(0.76, 0.60, 0.26, 0.90)
	sb.corner_radius_top_left = 6; sb.corner_radius_top_right = 6; sb.corner_radius_bottom_left = 6; sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 8; sb.content_margin_bottom = 8
	arena.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	arena.add_child(vb)

	var dice_title := Label.new()
	dice_title.text = "DADOS DE RONDA (0–9)"
	dice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIAssets.style_heading(dice_title, 12, UIAssets.COLOR_GOLD_TEXT)
	vb.add_child(dice_title)

	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 14)
	vb.add_child(drow)

	var ad := _make_die_widget(Color(0.56, 0.14, 0.12, 0.98))
	atk_dice_box = ad["box"]
	atk_dice_label = ad["label"]
	drow.add_child(atk_dice_box)

	var vs_lbl := Label.new()
	vs_lbl.text = "–"
	UIAssets.style_heading(vs_lbl, 16, UIAssets.COLOR_GOLD_TEXT)
	drow.add_child(vs_lbl)

	var dd := _make_die_widget(Color(0.14, 0.28, 0.52, 0.98))
	def_dice_box = dd["box"]
	def_dice_label = dd["label"]
	drow.add_child(def_dice_box)

	mods_label = Label.new()
	mods_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mods_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	UIAssets.style_light_label(mods_label, 12, Color(0.95, 0.87, 0.68))
	vb.add_child(mods_label)
	return arena


func _build_side_box(is_atk: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.87, 0.75, 0.86)
	sb.border_width_left = 1; sb.border_width_top = 1; sb.border_width_right = 1; sb.border_width_bottom = 1
	sb.border_color = Color(0.58, 0.44, 0.22, 0.82)
	sb.corner_radius_top_left = 5; sb.corner_radius_top_right = 5; sb.corner_radius_bottom_left = 5; sb.corner_radius_bottom_right = 5
	sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 8; sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var shield_d := UIAssets.create_shield(Vector2(56, 56), false)
	row.add_child(shield_d["root"])
	var flag: TextureRect = shield_d["flag_rect"]

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)

	var n_lbl := Label.new()
	UIAssets.style_ink_label(n_lbl, 16, UIAssets.COLOR_INK_DARK, true)
	var gen_lbl := Label.new()
	UIAssets.style_ink_label(gen_lbl, 13, Color(0.42, 0.22, 0.08), false)
	var regs_lbl := Label.new()
	UIAssets.style_ink_label(regs_lbl, 13, UIAssets.COLOR_INK_MUTED, false)
	var s_lbl := Label.new()
	UIAssets.style_ink_label(s_lbl, 13, UIAssets.COLOR_INK_DARK, false)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 20)
	bar.show_percentage = false
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.18, 0.13, 0.09, 0.92)
	bg_sb.corner_radius_top_left = 3; bg_sb.corner_radius_top_right = 3; bg_sb.corner_radius_bottom_left = 3; bg_sb.corner_radius_bottom_right = 3
	bar.add_theme_stylebox_override("background", bg_sb)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color(0.24, 0.68, 0.30) if is_atk else Color(0.22, 0.50, 0.78)
	fill_sb.corner_radius_top_left = 3; fill_sb.corner_radius_top_right = 3; fill_sb.corner_radius_bottom_left = 3; fill_sb.corner_radius_bottom_right = 3
	bar.add_theme_stylebox_override("fill", fill_sb)

	info.add_child(n_lbl)
	info.add_child(gen_lbl)
	info.add_child(regs_lbl)
	info.add_child(bar)
	info.add_child(s_lbl)

	if is_atk:
		atk_flag = flag
		atk_name = n_lbl
		atk_gen_label = gen_lbl
		atk_regs_label = regs_lbl
		atk_stats = s_lbl
		atk_morale_bar = bar
	else:
		def_flag = flag
		def_name = n_lbl
		def_gen_label = gen_lbl
		def_regs_label = regs_lbl
		def_stats = s_lbl
		def_morale_bar = bar
	return card


func show_battle(pid: int) -> void:
	_battle_pid = pid
	_refresh()


func hide_panel() -> void:
	_battle_pid = -1
	visible = false


func _on_battles_changed() -> void:
	if _battle_pid > 0:
		_refresh()


func _refresh() -> void:
	var snap := GameState.combat_sys.get_battle_snapshot(GameState, _battle_pid)
	if snap.is_empty():
		hide_panel()
		return
	var pname := str(GameData.provinces.get(_battle_pid, {}).get("name", "Provincia %d" % _battle_pid))
	title_label.text = "Batalla de %s (%s)" % [pname, str(snap["terrain_name"])]

	var phase := int(snap["phase"])
	var phase_txt := "🔥 FUEGO" if phase == 0 else "⚔ CHOQUE"
	var pday := mini(int(snap["phase_day"]) + 1, int(snap["phase_days"]))
	phase_label.text = "Día %d · %s (%d/%d)" % [int(snap["day_count"]), phase_txt, pday, int(snap["phase_days"])]

	var a_dice := int(snap["attacker_dice"])
	var d_dice := int(snap["defender_dice"])
	if phase != _last_phase or a_dice != _last_a_dice or d_dice != _last_d_dice:
		_last_phase = phase
		_last_a_dice = a_dice
		_last_d_dice = d_dice
		_roll_flash = 1.0
	atk_dice_label.text = str(a_dice)
	def_dice_label.text = str(d_dice)

	# Modificadores activos claros
	var mod_parts: Array[String] = []
	var t_def := int(snap["terrain_defence"])
	if t_def > 0:
		mod_parts.append("Terreno (%s): -%d Atq" % [str(snap["terrain_name"]), t_def])
	var r_pen := int(snap.get("river_crossing", 0))
	if r_pen > 0:
		mod_parts.append("Cruce de río: -%d Atq" % r_pen)
	var l_pen := int(snap.get("landing_penalty", 0))
	if l_pen > 0:
		mod_parts.append("Desembarco: -%d Atq" % l_pen)
	mods_label.text = " · ".join(mod_parts) if not mod_parts.is_empty() else "Campo abierto (sin penalizaciones)"

	var a_tag := str(snap["attacker_tag"])
	var d_tag := str(snap["defender_tag"])
	atk_flag.texture = UIAssets.load_flag_tex(a_tag)
	def_flag.texture = UIAssets.load_flag_tex(d_tag)
	atk_name.text = "Atacante: %s" % GameData.country_name(a_tag)
	def_name.text = "Defensor: %s" % GameData.country_name(d_tag)

	var a_gen: Dictionary = snap.get("attacker_general", {"name": "Comandante", "fire": 1, "shock": 2})
	var d_gen: Dictionary = snap.get("defender_general", {"name": "Comandante", "fire": 1, "shock": 2})
	atk_gen_label.text = "%s · Fuego %d / Choque %d" % [str(a_gen["name"]), int(a_gen["fire"]), int(a_gen["shock"])]
	def_gen_label.text = "%s · Fuego %d / Choque %d" % [str(d_gen["name"]), int(d_gen["fire"]), int(d_gen["shock"])]

	var a_regs: Vector3i = snap.get("attacker_regs", Vector3i.ZERO)
	var d_regs: Vector3i = snap.get("defender_regs", Vector3i.ZERO)
	atk_regs_label.text = "Inf: %d · Cab: %d · Art: %d" % [a_regs.x, a_regs.y, a_regs.z]
	def_regs_label.text = "Inf: %d · Cab: %d · Art: %d" % [d_regs.x, d_regs.y, d_regs.z]

	var a_mor := float(snap["attacker_morale"])
	var a_mx := maxf(float(snap["attacker_max_morale"]), 0.1)
	var d_mor := float(snap["defender_morale"])
	var d_mx := maxf(float(snap["defender_max_morale"]), 0.1)
	atk_stats.text = "Tropas: %d · Moral %.2f/%.2f · Bajas: %d (-%d/d)" % [
		int(snap["attacker_troops"]), a_mor, a_mx, int(snap["attacker_losses"]), int(snap.get("attacker_daily_loss", 0))
	]
	def_stats.text = "Tropas: %d · Moral %.2f/%.2f · Bajas: %d (-%d/d)" % [
		int(snap["defender_troops"]), d_mor, d_mx, int(snap["defender_losses"]), int(snap.get("defender_daily_loss", 0))
	]

	atk_morale_bar.max_value = a_mx
	atk_morale_bar.value = a_mor
	def_morale_bar.max_value = d_mx
	def_morale_bar.value = d_mor

	var player_in := (GameState.is_player(a_tag) or GameState.is_player(d_tag))
	retreat_btn.visible = player_in
	if player_in:
		var rem := int(snap["min_retreat_days"]) - int(snap["day_count"])
		if rem > 0:
			retreat_btn.disabled = true
			retreat_btn.text = "Retirarse (%dd)" % rem
		else:
			retreat_btn.disabled = false
			retreat_btn.text = "Retirarse"
	visible = true


func _on_retreat_pressed() -> void:
	if _battle_pid > 0:
		AudioSystem.play_sfx("click")
		GameState.combat_sys.retreat_battle(GameState, _battle_pid, GameState.player_tag)
