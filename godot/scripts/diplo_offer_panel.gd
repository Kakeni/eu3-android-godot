extends PanelContainer
## Dialogo clasico de pergamino (DiploOfferPanel) para propuestas diplomaticas de la IA al jugador:
## Matrimonio Real, Alianza, Acceso Militar, Acuerdo Comercial y Llamado a las Armas (Aceptar / Rechazar).

signal closed

var _current_offer_id: int = -1

var flag_rect: TextureRect
var title_lbl: Label
var meta_lbl: Label
var body_lbl: Label
var accept_btn: Button
var reject_btn: Button


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -255
	offset_right = 255
	offset_top = -135
	offset_bottom = 135

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root.add_child(head)

	var shield_d := UIAssets.create_shield(Vector2(54, 54), false)
	head.add_child(shield_d["root"])
	flag_rect = shield_d["flag_rect"]

	var htxt := VBoxContainer.new()
	htxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	htxt.add_theme_constant_override("separation", 2)
	head.add_child(htxt)

	title_lbl = Label.new()
	UIAssets.style_ink_label(title_lbl, 19, UIAssets.COLOR_INK_DARK, true)
	meta_lbl = Label.new()
	UIAssets.style_ink_label(meta_lbl, 13, UIAssets.COLOR_INK_MUTED, false)
	htxt.add_child(title_lbl)
	htxt.add_child(meta_lbl)

	head.add_child(UIAssets.make_close_button(func(): hide_panel(), 38.0))

	body_lbl = Label.new()
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UIAssets.style_ink_label(body_lbl, 15, UIAssets.COLOR_INK_DARK, false)
	root.add_child(body_lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	root.add_child(btns)

	accept_btn = Button.new()
	accept_btn.text = "Aceptar"
	accept_btn.custom_minimum_size = Vector2(0, 48)
	accept_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accept_btn.add_theme_font_size_override("font_size", 16)
	UIAssets.style_gold_btn(accept_btn)
	accept_btn.pressed.connect(func(): _respond(true))
	btns.add_child(accept_btn)

	reject_btn = Button.new()
	reject_btn.text = "Rechazar"
	reject_btn.custom_minimum_size = Vector2(0, 48)
	reject_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reject_btn.add_theme_font_size_override("font_size", 16)
	UIAssets.style_dark_btn(reject_btn)
	reject_btn.pressed.connect(func(): _respond(false))
	btns.add_child(reject_btn)

	GameState.diplomatic_offers_changed.connect(func():
		if visible:
			show_next_offer()
	)
	GameState.returned_to_select.connect(hide_panel)
	visible = false


func show_next_offer() -> void:
	if GameState.pending_ai_offers.is_empty():
		hide_panel()
		return
	var off: Dictionary = GameState.pending_ai_offers[0]
	_current_offer_id = int(off.get("id", -1))
	var ftag: String = str(off.get("from_tag", ""))
	flag_rect.texture = UIAssets.load_flag_tex(ftag)
	title_lbl.text = str(off.get("title", "Propuesta Diplomática"))
	var rem: int = GameState.pending_ai_offers.size()
	meta_lbl.text = "%s · %s · Pendientes: %d" % [
		str(off.get("from_name", GameData.country_name(ftag))), str(off.get("date", "")), rem]
	body_lbl.text = str(off.get("body", ""))
	visible = true


func hide_panel() -> void:
	_current_offer_id = -1
	visible = false
	closed.emit()


func _respond(accept: bool) -> void:
	if _current_offer_id <= 0:
		hide_panel()
		return
	AudioSystem.play_sfx("click")
	GameState.diplomacy_sys.respond_to_player_offer(GameState, _current_offer_id, accept)
	if GameState.pending_ai_offers.is_empty():
		hide_panel()
	else:
		show_next_offer()
