extends PanelContainer
## Ventana modal de Eventos historicos con el pergamino clasico original de EU3 PC (event_bg.dds),
## sustitucion en tiempo real de variables dinamicas ($COUNTRY$, $MONARCH$, $PROVINCENAME$, etc.),
## conversion limpia de codigos de color Paradox (§Y/§R/§G) a BBCode y resumen claro de efectos en espanol.

signal focus_province_requested(pid: int)

var category_label: Label
var focus_button: Button
var _province_id: int = -1
var title_label: Label
var desc_label: RichTextLabel
var art_rect: TextureRect
var options_box: VBoxContainer
var option_buttons: Array[Button] = []
var _last_plain_desc: String = ""


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"EventPanel"
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(720, 520)
	grow_vertical = Control.GROW_DIRECTION_BOTH
	offset_left = -360
	offset_right = 360
	offset_top = -260
	offset_bottom = 260

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	# Encabezado centrado dentro de la cinta roja carmesi de event_bg.dds
	var title_box := MarginContainer.new()
	title_box.add_theme_constant_override("margin_top", 2)
	title_box.add_theme_constant_override("margin_bottom", 34)
	title_box.add_theme_constant_override("margin_left", 42)
	title_box.add_theme_constant_override("margin_right", 20)
	root.add_child(title_box)

	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIAssets.style_heading(title_label, 22, UIAssets.COLOR_GOLD_TEXT)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(title_label)

	# Dejar libre el lazo izquierdo del pergamino.
	var context_margin: MarginContainer = MarginContainer.new()
	context_margin.add_theme_constant_override("margin_left", 132)
	root.add_child(context_margin)
	var context: HBoxContainer = HBoxContainer.new()
	context_margin.add_child(context)
	category_label = Label.new()
	category_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_ink_label(category_label, 15, UIAssets.COLOR_INK_MUTED, true)
	context.add_child(category_label)
	focus_button = Button.new()
	focus_button.custom_minimum_size.y = 44
	UIAssets.style_dark_btn(focus_button)
	focus_button.add_theme_color_override("font_color", Color("f5efe0"))
	focus_button.pressed.connect(func(): focus_province_requested.emit(_province_id))
	context.add_child(focus_button)

	# Cuerpo: grabado historico + cronica en tinta sepia con soporte BBCode limpio
	var body_row := HBoxContainer.new()
	body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_row.add_theme_constant_override("separation", 12)
	root.add_child(body_row)

	var art_frame := PanelContainer.new()
	var afsb := StyleBoxFlat.new()
	afsb.bg_color = Color(0.18, 0.14, 0.09, 0.85)
	afsb.border_width_left = 2
	afsb.border_width_top = 2
	afsb.border_width_right = 2
	afsb.border_width_bottom = 2
	afsb.border_color = Color(0.55, 0.42, 0.20, 0.9)
	afsb.content_margin_left = 3
	afsb.content_margin_right = 3
	afsb.content_margin_top = 3
	afsb.content_margin_bottom = 3
	art_frame.add_theme_stylebox_override("panel", afsb)
	art_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body_row.add_child(art_frame)

	art_rect = UIAssets.make_icon_rect(UIAssets.ui_tex("event_header_art.png"), Vector2(118, 118))
	art_frame.add_child(art_rect)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 155)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_row.add_child(scroll)

	desc_label = RichTextLabel.new()
	desc_label.bbcode_enabled = true
	desc_label.fit_content = true
	desc_label.scroll_active = false
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_label.add_theme_color_override("default_color", UIAssets.COLOR_INK_DARK)
	desc_label.add_theme_font_size_override("normal_font_size", 16)
	desc_label.add_theme_font_size_override("bold_font_size", 16)
	scroll.add_child(desc_label)

	var option_scroll: ScrollContainer = ScrollContainer.new()
	option_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	option_scroll.custom_minimum_size.y = 164
	root.add_child(option_scroll)
	options_box = VBoxContainer.new()
	options_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options_box.add_theme_constant_override("separation", 8)
	option_scroll.add_child(options_box)

	GameState.game_started.connect(func(_tag: String): visible = false)
	GameState.returned_to_select.connect(func(): visible = false)
	GameState.player_event_triggered.connect(_on_event_triggered)
	GameState.player_event_resolved.connect(func(_r): visible = false)
	visible = false


func get_plain_desc() -> String:
	return _last_plain_desc


func _on_event_triggered(payload: Dictionary) -> void:
	if payload.is_empty() or not payload.has("event"):
		return
	var ev: Dictionary = payload["event"]
	var tag: String = str(payload.get("tag", GameState.player_tag))
	var pid: int = int(payload.get("province_id", -1))
	var evs: EventSystem = GameState.event_sys

	var base: Dictionary = evs.find_event_by_id(int(ev.get("id", -1)))
	var provincial: bool = str(ev.get("type", "country")) == "province"
	var categories: Dictionary = {
		"dhe": "Evento Histórico · DHE", "pulse": "Evento de Pulso",
		"idea": "Grupo de Ideas", "disaster": "Desastre",
	}
	category_label.text = str(categories.get(ev.get("category", ""), "Evento Provincial" if provincial else "Evento del Reino"))
	_province_id = pid
	focus_button.visible = provincial and pid > 0
	if focus_button.visible:
		focus_button.text = "Centrar en %s" % GameData.provinces.get(pid, {}).get("name", str(pid))
	var base_opts: Array = base.get("options", [])
	title_label.text = evs.event_title(GameState, tag, pid, ev, base)
	var raw_desc: String = str(base.get("desc", ev.get("desc", "")))
	_last_plain_desc = evs.format_event_text(GameState, tag, pid, raw_desc, false)
	desc_label.text = evs.format_event_text(GameState, tag, pid, raw_desc, true)

	option_buttons.clear()
	for ch in options_box.get_children():
		options_box.remove_child(ch)
		ch.queue_free()
	(options_box.get_parent() as ScrollContainer).scroll_vertical = 0
	(desc_label.get_parent() as ScrollContainer).scroll_vertical = 0

	var opts: Array = ev.get("options", [])
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var label_opt: Dictionary = base_opts[i] if i < base_opts.size() else opt
		var opt_name: String = evs.format_event_text(GameState, tag, pid, str(label_opt.get("name", "")))
		var eff_txt: String = evs.format_option_effects(opt)
		var btn := Button.new()
		if opt_name.is_empty():
			opt_name = eff_txt if not eff_txt.is_empty() else "Aceptar"
			eff_txt = ""
		btn.text = opt_name if eff_txt.is_empty() else "%s  [%s]" % [opt_name, eff_txt]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(0, 48)
		btn.add_theme_font_size_override("font_size", 15)
		UIAssets.style_gold_btn(btn)
		btn.pressed.connect(GameState.event_sys.resolve_player_event.bind(GameState, i))
		options_box.add_child(btn)
		option_buttons.append(btn)

	visible = true
