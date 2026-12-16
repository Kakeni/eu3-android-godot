extends PanelContainer
## Aviso iconico compacto de pergamino (IconicNoticePanel):
## Muerte del monarca, Consejo de Regencia, Asedio ganado/perdido, Provincia descubierta y Declaracion de guerra,
## con botones rapidos "Ir" y "Cerrar" (sin bloquear el resto del mapa).

signal focus_province_requested(pid: int)

var _current_pid: int = -1
var _auto_hide: float = 0.0
var icon_rect: TextureRect
var title_lbl: Label
var body_lbl: Label
var goto_btn: Button


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = &"ParchmentPanel"
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -250
	offset_right = 250
	offset_top = 148
	offset_bottom = 266

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)

	icon_rect = UIAssets.make_icon_rect(UIAssets.icon("prestige"), Vector2(30, 30))
	top.add_child(icon_rect)

	title_lbl = Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIAssets.style_ink_label(title_lbl, 17, UIAssets.COLOR_INK_DARK, true)
	top.add_child(title_lbl)

	goto_btn = Button.new()
	goto_btn.text = "Ir"
	goto_btn.custom_minimum_size = Vector2(68, 34)
	goto_btn.add_theme_font_size_override("font_size", 13)
	UIAssets.style_gold_btn(goto_btn)
	goto_btn.pressed.connect(func():
		if _current_pid > 0:
			AudioSystem.play_sfx("click")
			focus_province_requested.emit(_current_pid)
		visible = false
	)
	top.add_child(goto_btn)

	top.add_child(UIAssets.make_close_button(func(): visible = false, 34.0))

	body_lbl = Label.new()
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	UIAssets.style_ink_label(body_lbl, 13, UIAssets.COLOR_INK_MUTED, false)
	root.add_child(body_lbl)

	GameState.iconic_notice_triggered.connect(show_notice)
	GameState.returned_to_select.connect(func(): visible = false)
	visible = false


func _process(delta: float) -> void:
	if visible and _auto_hide > 0.0:
		_auto_hide -= delta
		if _auto_hide <= 0.0:
			visible = false


func show_notice(payload: Dictionary) -> void:
	var kind := str(payload.get("kind", ""))
	var ic_name := "prestige"
	match kind:
		"declare_war": ic_name = "war_swords"
		"siege_won", "siege_lost": ic_name = "fort"
		"discovery": ic_name = "colonist"
		"monarch_death", "regency_council": ic_name = "stability"
	icon_rect.texture = UIAssets.icon(ic_name)
	title_lbl.text = "%s · %s" % [str(payload.get("title", "Aviso")), str(payload.get("date", ""))]
	body_lbl.text = str(payload.get("body", ""))
	_current_pid = int(payload.get("province_id", -1))
	goto_btn.visible = (_current_pid > 0)
	_auto_hide = 9.0
	visible = true
