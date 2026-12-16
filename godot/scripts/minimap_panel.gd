extends PanelContainer
## Minimapa interactivo clasico EU3 PC (esquina inferior derecha):
## Muestra colores politicos reales + Terra Incognita + rectangulo en vivo de Camera3D,
## salto/arrastre tactil de camara, boton de plegado y botones clasicos de HRE, Papado y Libro.

signal hre_requested()
signal papacy_requested()
signal ledger_requested()

const MINI_W := 264
const MINI_H := 98

var _camera: Camera3D
var _map: Node3D
var _mini_img: Image
var _mini_tex: ImageTexture
var _sample_pids: PackedInt32Array = PackedInt32Array()
var _coast: PackedByteArray = PackedByteArray()
var _dirty: bool = true
var _dragging: bool = false
var _safe_padding := Vector2(10.0, 10.0)
var collapsed: bool = false

var map_canvas: Control
var collapse_btn: Button
var north_btn: Button
var hre_btn: Button
var papacy_btn: Button
var ledger_btn: Button
var content_box: VBoxContainer
var viewport_rects: Array[Rect2] = []


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.085, 0.058, 0.95)
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color(0.78, 0.62, 0.28, 0.96)
	sb.corner_radius_top_left = 6; sb.corner_radius_top_right = 6; sb.corner_radius_bottom_left = 6; sb.corner_radius_bottom_right = 6
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.50)
	sb.shadow_size = 5
	sb.content_margin_left = 7; sb.content_margin_right = 7; sb.content_margin_top = 5; sb.content_margin_bottom = 6
	add_theme_stylebox_override("panel", sb)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	add_child(root)

	# Fila superior de accesos clasicos junto al minimapa: HRE, Papado, Libro y Plegar
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 3)
	root.add_child(bar)

	hre_btn = _make_emblem_btn("SIR", UIAssets.auth_tex("shield_hre.png"), func(): hre_requested.emit())
	bar.add_child(hre_btn)

	papacy_btn = _make_emblem_btn("Curia", UIAssets.auth_tex("icon_papacy.png"), func(): papacy_requested.emit())
	bar.add_child(papacy_btn)

	ledger_btn = _make_emblem_btn("Libro", UIAssets.auth_tex("button_ledger.png"), func(): ledger_requested.emit())
	bar.add_child(ledger_btn)

	north_btn = Button.new()
	north_btn.text = "N"
	north_btn.tooltip_text = "Volver al norte"
	north_btn.custom_minimum_size = Vector2(34, 36)
	north_btn.add_theme_font_size_override("font_size", 12)
	UIAssets.style_gold_btn(north_btn)
	north_btn.pressed.connect(func():
		if _camera != null and _camera.has_method("reset_north"):
			_camera.reset_north()
		AudioSystem.play_sfx("click")
	)
	bar.add_child(north_btn)

	collapse_btn = Button.new()
	collapse_btn.text = "▼"
	collapse_btn.custom_minimum_size = Vector2(36, 36)
	collapse_btn.add_theme_font_size_override("font_size", 13)
	UIAssets.style_dark_btn(collapse_btn)
	collapse_btn.pressed.connect(toggle_collapsed)
	bar.add_child(collapse_btn)

	content_box = VBoxContainer.new()
	content_box.add_theme_constant_override("separation", 2)
	root.add_child(content_box)

	var frame := PanelContainer.new()
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.04, 0.09, 0.16, 1.0)
	fsb.border_width_left = 2; fsb.border_width_top = 2; fsb.border_width_right = 2; fsb.border_width_bottom = 2
	fsb.border_color = Color(0.68, 0.54, 0.24, 0.92)
	fsb.content_margin_left = 1; fsb.content_margin_right = 1; fsb.content_margin_top = 1; fsb.content_margin_bottom = 1
	frame.add_theme_stylebox_override("panel", fsb)
	content_box.add_child(frame)

	map_canvas = Control.new()
	map_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_canvas.custom_minimum_size = Vector2(MINI_W, MINI_H)
	map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	map_canvas.draw.connect(_on_canvas_draw)
	map_canvas.gui_input.connect(_on_canvas_gui_input)
	frame.add_child(map_canvas)

	_precompute_samples()
	_mini_img = Image.create(MINI_W, MINI_H, false, Image.FORMAT_RGBA8)
	_mini_tex = ImageTexture.create_from_image(_mini_img)

	GameState.province_controller_changed.connect(func(_p, _c): _dirty = true)
	GameState.discovery_changed.connect(func(_t, _p): _dirty = true)
	GameState.game_started.connect(func(_t): _dirty = true)
	GameState.state_loaded.connect(func(): _dirty = true)
	GameState.returned_to_select.connect(func(): _dirty = true)
	GameState.scenario_date_changed.connect(func(_y: int, _m: int, _d: int): _dirty = true)
	GameState.colony_completed.connect(func(_p, _t): _dirty = true)
	GameState.full_map_toggled.connect(func(_e: bool): _dirty = true)

	_apply_offsets()
	get_viewport().size_changed.connect(_apply_offsets)


func bind_3d(map_node: Node3D, cam_node: Camera3D) -> void:
	_map = map_node
	_camera = cam_node
	_dirty = true


func _make_emblem_btn(txt: String, icon_tex: Texture2D, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	if icon_tex != null:
		UIAssets.set_btn_icon(b, icon_tex, 18)
	b.custom_minimum_size = Vector2(66 if txt == "SIR" else 78, 36)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 11)
	UIAssets.style_gold_btn(b)
	b.pressed.connect(func():
		AudioSystem.play_sfx("click")
		cb.call()
	)
	return b


func _apply_offsets() -> void:
	var win_sz := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var vp := get_viewport_rect().size
	var rpad := 10.0
	var bpad := 10.0
	if win_sz.x > 0 and win_sz.y > 0 and vp.x > 0 and vp.y > 0:
		var sx := vp.x / float(win_sz.x)
		var sy := vp.y / float(win_sz.y)
		rpad = maxf(10.0, float(win_sz.x - (safe.position.x + safe.size.x)) * sx + 6.0)
		bpad = maxf(10.0, float(win_sz.y - (safe.position.y + safe.size.y)) * sy + 6.0)
	_safe_padding = Vector2(rpad, bpad)
	offset_right = -rpad
	offset_bottom = -bpad
	offset_left = -rpad - (MINI_W + 24.0)
	offset_top = -bpad - (52.0 if collapsed else (MINI_H + 62.0))


func fit_above_panels(bottom_top: float) -> void:
	var vp := get_viewport_rect().size
	var corner := vp - _safe_padding
	corner.y = minf(corner.y, bottom_top - 8.0)
	var target := corner - size
	# Reservar la cabecera y la barra de modos cuando el panel ocupa casi toda la pantalla.
	visible = target.y >= 144.0 or bottom_top >= vp.y
	if visible and not position.is_equal_approx(target):
		position = target


func toggle_collapsed() -> void:
	collapsed = not collapsed
	content_box.visible = not collapsed
	collapse_btn.text = "▲" if collapsed else "▼"
	AudioSystem.play_sfx("click")
	_apply_offsets()


func set_collapsed(val: bool) -> void:
	collapsed = val
	if content_box != null:
		content_box.visible = not collapsed
	if collapse_btn != null:
		collapse_btn.text = "▲" if collapsed else "▼"
	_apply_offsets()


func _precompute_samples() -> void:
	_sample_pids.resize(MINI_W * MINI_H)
	var land: PackedByteArray = PackedByteArray()
	land.resize(_sample_pids.size())
	_coast.resize(_sample_pids.size())
	var mw := float(GameData.map_width)
	var mh := float(GameData.map_height)
	var idx := 0
	for y in MINI_H:
		var sy := int((float(y) + 0.5) / float(MINI_H) * mh)
		for x in MINI_W:
			var sx := int((float(x) + 0.5) / float(MINI_W) * mw)
			var pid: int = GameData.province_at(sx, sy)
			_sample_pids[idx] = pid
			land[idx] = int(pid > 0 and GameData.provinces.get(pid, {}).get("type", "sea") != "sea")
			idx += 1
	# Costa estatica con vecinos periodicos en longitud.
	for y in MINI_H:
		for x in MINI_W:
			idx = y * MINI_W + x
			var west: int = y * MINI_W + posmod(x - 1, MINI_W)
			var east: int = y * MINI_W + (x + 1) % MINI_W
			if land[idx] != land[west] or land[idx] != land[east] \
					or (y > 0 and land[idx] != land[idx - MINI_W]) \
					or (y + 1 < MINI_H and land[idx] != land[idx + MINI_W]):
				_coast[idx] = 1 + land[idx]


func _rebuild_minimap_texture() -> void:
	_dirty = false
	var sea_c: Color = Color("ada07c")
	var shade: Color = Color("47392350")
	var unowned_c: Color = Color("ddd0a8")
	var waste_c: Color = Color("c9bb94")
	var ptag: String = GameState.player_tag

	# Cache de color por provincia para evitar consultas de estado por pixel
	var pcol: Dictionary = {}
	for pid_v in GameData.provinces:
		var pid := int(pid_v)
		var p: Dictionary = GameData.provinces[pid]
		var pt := str(p.get("type", ""))
		var known := GameState.is_visually_discovered(ptag, pid)
		var base := unowned_c
		if pt == "sea":
			base = sea_c
		elif pt == "wasteland":
			base = waste_c
		elif known:
			var st: Dictionary = GameState.provinces.get(pid, p.get("state", {}))
			var own := str(st.get("owner", ""))
			if own != "" and GameData.countries.has(own):
				var col: Array = GameData.countries[own]["color"]
				base = unowned_c.lerp(Color8(int(col[0]), int(col[1]), int(col[2])), 0.24)
		# La silueta desconocida conserva tierra y mar, sin revelar propietarios.
		pcol[pid] = base if known else base.blend(shade)

	var idx := 0
	for y in MINI_H:
		for x in MINI_W:
			var pid := _sample_pids[idx]
			var color: Color = pcol.get(pid, sea_c)
			if _coast[idx] == 1:
				color = color.lerp(Color("8c7e5c"), 0.80)
			elif _coast[idx] == 2:
				color = color.lerp(Color("5b4a31"), 0.92)
			_mini_img.set_pixel(x, y, color)
			idx += 1
	_mini_tex.update(_mini_img)


func _process(_delta: float) -> void:
	if not visible or collapsed:
		return
	if _dirty:
		_rebuild_minimap_texture()
	map_canvas.queue_redraw()


func compute_viewport_rects() -> Array[Rect2]:
	var res: Array[Rect2] = []
	if _camera == null or _map == null:
		return res
	var vp := get_viewport_rect().size
	var corners := [
		Vector2(0.0, 74.0),
		Vector2(vp.x, 74.0),
		Vector2(vp.x, vp.y),
		Vector2(0.0, vp.y),
	]
	var min_u := 999.0
	var max_u := -999.0
	var min_v := 1.0
	var max_v := 0.0
	var valid := 0
	var mw := maxf(1.0, float(GameData.map_width))
	var mh := maxf(1.0, float(GameData.map_height))
	for sp in corners:
		# El faldon no se puede seleccionar, pero sus esquinas tambien definen
		# la huella de la camara. Recortar en latitud solo al final.
		var ro: Vector3 = _camera.project_ray_origin(sp)
		var rd: Vector3 = _camera.project_ray_normal(sp)
		if rd.y < -0.0005:
			var px: Vector2 = _map.world3d_to_px(ro + rd * ((_map.WATER_Y - ro.y) / rd.y))
			var u := px.x / mw
			var v := clampf(px.y / mh, 0.0, 1.0)
			min_u = minf(min_u, u); max_u = maxf(max_u, u)
			min_v = minf(min_v, v); max_v = maxf(max_v, v)
			valid += 1
	if valid < 2:
		var tpx: Vector2 = _camera.target_px
		var z := maxf(0.4, float(_camera.get_zoom_scalar()))
		var hu := clampf(0.14 / z, 0.015, 0.45)
		var hv := clampf(0.20 / z, 0.02, 0.48)
		var cu := clampf(tpx.x / mw, 0.0, 1.0)
		var cv := clampf(tpx.y / mh, 0.0, 1.0)
		min_u = cu - hu; max_u = cu + hu
		min_v = clampf(cv - hv, 0.0, 1.0); max_v = clampf(cv + hv, 0.0, 1.0)

	var cw := map_canvas.size.x
	var ch := map_canvas.size.y
	if cw < 8.0 or ch < 6.0:
		return res
	var rh := clampf((max_v - min_v) * ch, 6.0, ch)
	var ry := clampf((min_v + max_v) * 0.5 * ch - rh * 0.5, 0.0, ch - rh)
	var rw := clampf((max_u - min_u) * cw, 8.0, cw)
	var rx := fposmod((min_u + max_u) * 0.5 * cw - rw * 0.5, cw) if rw < cw else 0.0
	var first_w := minf(rw, cw - rx)
	res.append(Rect2(rx, ry, first_w, rh))
	if rw > first_w:
		res.append(Rect2(0.0, ry, rw - first_w, rh))
	return res


func _on_canvas_draw() -> void:
	if _mini_tex != null:
		map_canvas.draw_texture_rect(_mini_tex, Rect2(Vector2.ZERO, map_canvas.size), false)
	viewport_rects = compute_viewport_rects()
	for r in viewport_rects:
		var frame: Rect2 = Rect2(r.position.round(), r.size.round())
		map_canvas.draw_rect(frame, Color("412a18"), false, 3.0)
		map_canvas.draw_rect(frame, Color("fff4cc"), false, 1.3)


func jump_to_uv(uv: Vector2) -> void:
	if _camera == null:
		return
	var map_px := Vector2(
		clampf(uv.x, 0.0, 1.0) * float(GameData.map_width),
		clampf(uv.y, 0.0, 1.0) * float(GameData.map_height)
	)
	if _camera.has_method("pan_to_shortest_x"):
		_camera.pan_to_shortest_x(map_px, _camera.zoom_level)
	else:
		_camera.focus_map_px(map_px, _camera.zoom_level)


func _jump_from_local(local_pos: Vector2) -> void:
	var sz := map_canvas.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	jump_to_uv(Vector2(local_pos.x / sz.x, local_pos.y / sz.y))


func _on_canvas_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed
		if st.pressed:
			_jump_from_local(st.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_jump_from_local(sd.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_jump_from_local(mb.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_jump_from_local(mm.position)
		get_viewport().set_input_as_handled()
