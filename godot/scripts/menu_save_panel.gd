extends PanelContainer
## Panel modal de Menu / Guardar / Cargar partidas + Audio en estilo pergamino/oro clasico de EU3 PC.

signal closed

var title_label: Label
var status_label: Label
var playing_actions_row: HBoxContainer
var save_input_row: HBoxContainer
var slot_edit: LineEdit
var autosave_btn: Button
var full_map_btn: Button
var music_vol_label: Label
var sfx_vol_label: Label
var mute_btn: Button
var saves_list: VBoxContainer


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(760, 520)
	offset_left = -380
	offset_right = 380
	offset_top = -260
	offset_bottom = 260

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	# Encabezado oscuro marmol/oro
	var hdr_bar := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.11, 0.14, 0.10, 0.94)
	hsb.border_width_left = 2
	hsb.border_width_top = 2
	hsb.border_width_right = 2
	hsb.border_width_bottom = 2
	hsb.border_color = Color(0.76, 0.60, 0.24, 0.92)
	hsb.corner_radius_top_left = 5
	hsb.corner_radius_top_right = 5
	hsb.corner_radius_bottom_left = 5
	hsb.corner_radius_bottom_right = 5
	hsb.content_margin_left = 12
	hsb.content_margin_right = 10
	hsb.content_margin_top = 5
	hsb.content_margin_bottom = 5
	hdr_bar.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr_bar)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	hdr_bar.add_child(header)

	title_label = Label.new()
	UIAssets.style_heading(title_label, 23, UIAssets.COLOR_GOLD_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text = "Menú de Partida"
	header.add_child(title_label)

	var close := UIAssets.make_close_button(func():
		hide_panel()
		closed.emit()
	, 44.0)
	header.add_child(close)

	playing_actions_row = HBoxContainer.new()
	playing_actions_row.add_theme_constant_override("separation", 8)
	root.add_child(playing_actions_row)

	var cont_btn := _make_btn("Continuar", func():
		hide_panel()
		closed.emit()
	, true)
	autosave_btn = _make_btn("Autoguardado: Sí", func():
		GameState.autosave_enabled = not GameState.autosave_enabled
		AudioSystem.save_settings()
		_refresh()
	, false)
	var sel_btn := _make_btn("Selector de país", func():
		if GameState.is_ironman():
			var saved: Dictionary = GameState.save_sys.save_game(GameState, GameState.ironman_slot)
			if not bool(saved.get("ok", false)):
				status_label.text = "No se pudo guardar la partida Ironman. Inténtalo de nuevo."
				return
		hide_panel()
		GameState.return_to_country_select()
	, false)
	playing_actions_row.add_child(cont_btn)
	playing_actions_row.add_child(autosave_btn)
	playing_actions_row.add_child(sel_btn)

	save_input_row = HBoxContainer.new()
	save_input_row.add_theme_constant_override("separation", 8)
	root.add_child(save_input_row)

	slot_edit = LineEdit.new()
	slot_edit.placeholder_text = "Nombre del guardado..."
	slot_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_edit.custom_minimum_size = Vector2(0, 44)
	slot_edit.add_theme_font_size_override("font_size", 16)
	save_input_row.add_child(slot_edit)

	var save_btn := _make_btn("Guardar partida", _on_save_pressed, true)
	save_btn.custom_minimum_size = Vector2(186, 44)
	save_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	save_input_row.add_child(save_btn)

	status_label = _make_ink(15, UIAssets.COLOR_INK_GREEN, true)
	root.add_child(status_label)

	# Controles tactiles de Audio (Musica, SFX y Silencio)
	var audio_card := PanelContainer.new()
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color(0.75, 0.66, 0.47, 0.56)
	asb.border_width_left = 1
	asb.border_width_top = 1
	asb.border_width_right = 1
	asb.border_width_bottom = 1
	asb.border_color = Color(0.46, 0.35, 0.18, 0.6)
	asb.corner_radius_top_left = 4
	asb.corner_radius_top_right = 4
	asb.corner_radius_bottom_left = 4
	asb.corner_radius_bottom_right = 4
	asb.content_margin_left = 8
	asb.content_margin_right = 8
	asb.content_margin_top = 5
	asb.content_margin_bottom = 5
	audio_card.add_theme_stylebox_override("panel", asb)
	root.add_child(audio_card)

	var audio_row := HBoxContainer.new()
	audio_row.add_theme_constant_override("separation", 6)
	audio_row.alignment = BoxContainer.ALIGNMENT_CENTER
	audio_card.add_child(audio_row)

	music_vol_label = _make_ink(15, UIAssets.COLOR_INK_DARK, true)
	music_vol_label.custom_minimum_size = Vector2(115, 0)
	audio_row.add_child(music_vol_label)
	var mm := _make_btn("−", func(): AudioSystem.set_music_volume(AudioSystem.music_volume - 0.1); _refresh(), false)
	mm.custom_minimum_size = Vector2(44, 38)
	mm.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var mp := _make_btn("+", func(): AudioSystem.set_music_volume(AudioSystem.music_volume + 0.1); _refresh(), false)
	mp.custom_minimum_size = Vector2(44, 38)
	mp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	audio_row.add_child(mm)
	audio_row.add_child(mp)

	sfx_vol_label = _make_ink(15, UIAssets.COLOR_INK_DARK, true)
	sfx_vol_label.custom_minimum_size = Vector2(98, 0)
	audio_row.add_child(sfx_vol_label)
	var sm := _make_btn("−", func(): AudioSystem.set_sfx_volume(AudioSystem.sfx_volume - 0.1); AudioSystem.play_sfx("click"); _refresh(), false)
	sm.custom_minimum_size = Vector2(44, 38)
	sm.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sp := _make_btn("+", func(): AudioSystem.set_sfx_volume(AudioSystem.sfx_volume + 0.1); AudioSystem.play_sfx("click"); _refresh(), false)
	sp.custom_minimum_size = Vector2(44, 38)
	sp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	audio_row.add_child(sm)
	audio_row.add_child(sp)

	mute_btn = _make_btn("Silenciar", func(): AudioSystem.set_muted(not AudioSystem.muted); _refresh(), true)
	mute_btn.custom_minimum_size = Vector2(130, 38)
	audio_row.add_child(mute_btn)

	full_map_btn = _make_btn("Mapa completo (sin TI): No", func():
		GameState.set_reveal_full_map(not GameState.reveal_full_map)
		AudioSystem.play_sfx("click")
		_refresh()
	, false)
	full_map_btn.custom_minimum_size = Vector2(0, 34)
	root.add_child(full_map_btn)
	GameState.full_map_toggled.connect(func(_e: bool): _refresh_full_map_btn())

	var hdr_saves := _make_ink(17, UIAssets.COLOR_INK_DARK, true)
	hdr_saves.text = "Partidas guardadas (user://saves/)"
	root.add_child(hdr_saves)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	saves_list = VBoxContainer.new()
	saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	saves_list.add_theme_constant_override("separation", 6)
	scroll.add_child(saves_list)

	visible = false


func _refresh_full_map_btn() -> void:
	if full_map_btn == null:
		return
	full_map_btn.text = "Mostrar mapa completo / Sin Tierra Incógnita: Sí" if GameState.reveal_full_map else "Mostrar mapa completo / Sin Tierra Incógnita: No"
	if GameState.reveal_full_map:
		UIAssets.style_gold_btn(full_map_btn)
	else:
		UIAssets.style_dark_btn(full_map_btn)


func _make_ink(sz: int, col: Color = UIAssets.COLOR_INK_DARK, serif: bool = false) -> Label:
	var l := Label.new()
	UIAssets.style_ink_label(l, sz, col, serif)
	return l


func _make_btn(txt: String, cb: Callable, is_gold: bool = true) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 15)
	if is_gold:
		UIAssets.style_gold_btn(b)
	else:
		UIAssets.style_dark_btn(b)
	b.pressed.connect(cb)
	return b


func open_menu() -> void:
	if GameState.mode == GameState.Mode.PLAYING:
		GameClock.set_paused(true)
		slot_edit.text = "%s_%d" % [GameState.player_tag, GameClock.year]
	status_label.text = ""
	_refresh()
	visible = true


func hide_panel() -> void:
	visible = false


func _refresh() -> void:
	var playing := (GameState.mode == GameState.Mode.PLAYING)
	title_label.text = "Menú de Partida" if playing else "Cargar Partida Guardada"
	playing_actions_row.visible = playing
	var ironman: bool = playing and GameState.is_ironman()
	save_input_row.visible = playing and not ironman
	autosave_btn.visible = not ironman
	if ironman:
		status_label.text = "Ironman · Guardado automático en una única ranura (%s)." % GameState.ironman_slot
	autosave_btn.text = "Autoguardado: Sí" if GameState.autosave_enabled else "Autoguardado: No"
	if GameState.autosave_enabled:
		UIAssets.style_gold_btn(autosave_btn)
	else:
		UIAssets.style_dark_btn(autosave_btn)
	music_vol_label.text = "Música: %d%%" % int(round(AudioSystem.music_volume * 100.0))
	sfx_vol_label.text = "SFX: %d%%" % int(round(AudioSystem.sfx_volume * 100.0))
	mute_btn.text = "Activar sonido" if AudioSystem.muted else "Silenciar"
	if AudioSystem.muted:
		UIAssets.style_dark_btn(mute_btn)
	else:
		UIAssets.style_gold_btn(mute_btn)
	_refresh_full_map_btn()

	for ch: Node in saves_list.get_children():
		saves_list.remove_child(ch)
		ch.queue_free()

	var saves: Array[Dictionary] = GameState.save_sys.list_saves()
	if saves.is_empty():
		var empty_l := _make_ink(15, UIAssets.COLOR_INK_MUTED)
		empty_l.text = "Todavía no hay partidas guardadas."
		saves_list.add_child(empty_l)
		return

	for meta in saves:
		var slot := str(meta.get("slot", ""))
		var ptag := str(meta.get("player_tag", ""))
		var pname := str(meta.get("player_name", ptag))
		var dstr := str(meta.get("date_str", ""))

		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.76, 0.67, 0.48, 0.52)
		csb.border_width_left = 1
		csb.border_width_top = 1
		csb.border_width_right = 1
		csb.border_width_bottom = 1
		csb.border_color = Color(0.46, 0.35, 0.18, 0.55)
		csb.corner_radius_top_left = 4
		csb.corner_radius_top_right = 4
		csb.corner_radius_bottom_left = 4
		csb.corner_radius_bottom_right = 4
		csb.content_margin_left = 8
		csb.content_margin_right = 8
		csb.content_margin_top = 4
		csb.content_margin_bottom = 4
		card.add_theme_stylebox_override("panel", csb)
		saves_list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(row)

		var shield_d := UIAssets.create_shield(Vector2(38, 38), false)
		(shield_d["flag_rect"] as TextureRect).texture = UIAssets.load_flag_tex(ptag)
		row.add_child(shield_d["root"])

		var lbl := _make_ink(15, UIAssets.COLOR_INK_DARK, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s  —  %s  ·  %s" % [slot, pname, dstr]
		row.add_child(lbl)

		if ironman:
			continue
		var cap_slot: String = slot
		var load_b := Button.new()
		load_b.text = "Cargar"
		load_b.custom_minimum_size = Vector2(96, 38)
		load_b.add_theme_font_size_override("font_size", 14)
		UIAssets.style_gold_btn(load_b)
		load_b.pressed.connect(func():
			var r: Dictionary = GameState.save_sys.load_game(GameState, cap_slot)
			if bool(r["ok"]):
				hide_panel()
			else:
				status_label.text = "Error al cargar: %s" % str(r.get("reason", ""))
		)
		row.add_child(load_b)

		var del_b := Button.new()
		del_b.text = "Borrar"
		del_b.custom_minimum_size = Vector2(82, 38)
		del_b.add_theme_font_size_override("font_size", 14)
		UIAssets.style_dark_btn(del_b)
		del_b.pressed.connect(func():
			GameState.save_sys.delete_save(cap_slot)
			status_label.text = "Guardado '%s' borrado." % cap_slot
			_refresh()
		)
		row.add_child(del_b)


func _on_save_pressed() -> void:
	var sname := slot_edit.text.strip_edges()
	if sname == "":
		sname = "%s_%d" % [GameState.player_tag, GameClock.year]
	var r: Dictionary = GameState.save_sys.save_game(GameState, sname)
	if bool(r["ok"]):
		status_label.text = "Guardado '%s' completado (%d KB)." % [str(r["slot"]), maxi(1, int(r["bytes"]) / 1024)]
		_refresh()
	else:
		status_label.text = "Error: %s" % str(r.get("reason", ""))
