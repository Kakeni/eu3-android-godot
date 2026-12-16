extends PanelContainer
## Barra tactil compacta de Modos de Mapa base en estilo marmol/oro EU3 PC con iconos reales.

signal map_mode_selected(mode: int)

const MODE_LABELS := ["Político", "Religioso", "Diplomático", "Comercial", "Terreno"]

var mode_btns: Array[Button] = []
var current_mode: int = 0


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -512
	offset_right = -10
	offset_top = 80
	offset_bottom = 132

	# El marco del tema reserva 12 px por lado y ensancha la fila.
	var frame: StyleBox = get_theme_stylebox("panel").duplicate()
	frame.set_content_margin_all(6.0)
	add_theme_stylebox_override("panel", frame)
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 3)
	add_child(hbox)

	for i in MODE_LABELS.size():
		var b := Button.new()
		b.text = MODE_LABELS[i]
		var icon_tex: Texture2D = UIAssets.icon("mapmode_%d" % i) if i < 4 else UIAssets.terrain_banner("plains")
		UIAssets.set_btn_icon(b, icon_tex, 16)
		b.add_theme_constant_override("h_separation", 2)
		b.custom_minimum_size = Vector2(94, 38)
		b.add_theme_font_size_override("font_size", 11)
		var idx := i
		b.pressed.connect(func():
			set_active_mode(idx)
			AudioSystem.play_sfx("click")
			map_mode_selected.emit(idx)
		)
		hbox.add_child(b)
		mode_btns.append(b)
	set_active_mode(0)


func set_active_mode(mode: int) -> void:
	current_mode = clampi(mode, 0, mode_btns.size() - 1)
	for i in mode_btns.size():
		if i == current_mode:
			UIAssets.style_gold_btn(mode_btns[i])
		else:
			UIAssets.style_dark_btn(mode_btns[i])
