extends Node2D
## Capa proyectada sobre el mapa 3D: placas compactas, nitidas y uniformes bajo cada unidad 3D
## (mini escudo enmarcado + cifra limpia + barra de moral fina, sin recuadros dispersos).

var selected_army_id: int = -1
var selected_fleet_id: int = -1
var _flag_cache: Dictionary = {}
var _font: Font
var _camera: Camera3D
var _map: Node3D
var _serif: Font
var _cartography: Node2D
var _last_camera: Transform3D
var _view_center: Vector2
var _view_radius: float
var _names: Array[Dictionary] = []
var _pennants: Dictionary = {}
var visible_crowns: int = 0
var visible_ports: int = 0
var _wave_time: float = 0.0
var _army_badges: Dictionary = {}
var _fleet_badges: Dictionary = {}

var _sb_army_player: StyleBoxFlat
var _sb_army_ai: StyleBoxFlat
var _sb_army_reb: StyleBoxFlat
var _sb_army_sel: StyleBoxFlat
var _sb_fleet_player: StyleBoxFlat
var _sb_fleet_ai: StyleBoxFlat
var _sb_fleet_sel: StyleBoxFlat
var _sb_siege: StyleBoxFlat
var _sb_battle: StyleBoxFlat


func _make_plaque(bg: Color, border: Color, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_top = bw
	sb.border_width_right = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_left = 3
	sb.corner_radius_bottom_right = 3
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(0.0, 1.5)
	return sb


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_serif = preload("res://scripts/country_labels_3d.gd").map_serif(500, 1)
	_cartography = Node2D.new()
	_cartography.name = "Cartography"
	_cartography.show_behind_parent = true
	add_child(_cartography)
	_cartography.draw.connect(_draw_cartography)
	get_viewport().size_changed.connect(_cartography.queue_redraw)
	for pid: int in GameData.provinces:
		var p: Dictionary = GameData.provinces[pid]
		var title: String = str(p.get("name", "")).strip_edges().to_upper()
		if title.is_empty() or p["type"] == "wasteland":
			continue
		_names.append({"id": pid, "pos": GameData.province_centroid(pid), "text": title,
				"sea": p["type"] == "sea", "span": sqrt(float(p.get("pixels", 0)))})
	_names.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["span"] > b["span"])

	_sb_army_player = _make_plaque(Color(0.09, 0.13, 0.09, 0.94), Color(0.76, 0.62, 0.30, 0.94), 1)
	_sb_army_ai = _make_plaque(Color(0.11, 0.09, 0.07, 0.91), Color(0.50, 0.41, 0.27, 0.86), 1)
	_sb_army_reb = _make_plaque(Color(0.20, 0.05, 0.05, 0.95), Color(0.84, 0.24, 0.18, 0.94), 1)
	_sb_army_sel = _make_plaque(Color(0.14, 0.17, 0.10, 0.97), Color(0.98, 0.86, 0.36, 1.0), 2)

	_sb_fleet_player = _make_plaque(Color(0.06, 0.13, 0.20, 0.93), Color(0.56, 0.72, 0.84, 0.90), 1)
	_sb_fleet_ai = _make_plaque(Color(0.08, 0.11, 0.16, 0.89), Color(0.42, 0.50, 0.58, 0.82), 1)
	_sb_fleet_sel = _make_plaque(Color(0.08, 0.18, 0.26, 0.97), Color(0.48, 0.92, 0.98, 1.0), 2)

	_sb_siege = _make_plaque(Color(0.16, 0.11, 0.06, 0.94), Color(0.84, 0.66, 0.28, 0.95), 1)
	_sb_battle = _make_plaque(Color(0.22, 0.06, 0.05, 0.96), Color(0.94, 0.74, 0.28, 0.98), 2)

	var root := get_tree().current_scene
	if root != null:
		_camera = root.get_node_or_null("Camera3D") as Camera3D
		_map = root.get_node_or_null("Map") as Node3D
	GameState.armies_changed.connect(queue_redraw)
	GameState.fleets_changed.connect(queue_redraw)
	GameState.battles_changed.connect(queue_redraw)
	GameState.naval_battles_changed.connect(queue_redraw)
	GameState.sieges_changed.connect(queue_redraw)
	GameState.recruitment_changed.connect(queue_redraw)
	GameState.colonies_changed.connect(queue_redraw)
	GameState.game_started.connect(func(_t): queue_redraw())
	GameState.full_map_toggled.connect(func(_e: bool): queue_redraw())


func bind_3d(map_node: Node3D, cam_node: Camera3D) -> void:
	_map = map_node
	_camera = cam_node
	var world: MapWorld3D = _map.world_3d
	if not world.landmarks_changed.is_connected(_cartography.queue_redraw):
		world.landmarks_changed.connect(_cartography.queue_redraw)
	_cartography.queue_redraw()
	queue_redraw()


func _process(delta: float) -> void:
	if _camera != null:
		_wave_time += delta
		if _last_camera != _camera.global_transform:
			_last_camera = _camera.global_transform
			_cartography.queue_redraw()
		queue_redraw()


func set_selected_army(id: int) -> void:
	selected_army_id = id
	if id > 0:
		selected_fleet_id = -1
	queue_redraw()


func set_selected_fleet(id: int) -> void:
	selected_fleet_id = id
	if id > 0:
		selected_army_id = -1
	queue_redraw()


func _is_visible_to_player(pid: int) -> bool:
	return GameState.is_visually_discovered(GameState.player_tag, pid)


func _get_flag(tag: String) -> Texture2D:
	if _flag_cache.has(tag):
		return _flag_cache[tag]
	var tex: Texture2D = UIAssets.load_flag_tex(tag)
	_flag_cache[tag] = tex
	return tex


func _ui_scale() -> float:
	var z := 1.2
	if _camera != null and _camera.has_method("get_zoom_scalar"):
		z = float(_camera.get_zoom_scalar())
	# Placas discretas y nitidas: no se inflan exageradamente al acercar la camara
	return clampf(0.62 + z * 0.11, 0.68, 1.02)


func _format_troops(troops: int) -> String:
	if troops < 1000:
		return str(troops)
	var k10 := int(round(float(troops) / 100.0))
	if k10 % 10 == 0:
		return "%dk" % (k10 / 10)
	return "%.1fk" % (float(k10) / 10.0)


func _project_world(wpos: Vector3) -> Vector2:
	if _camera == null or not wpos.is_finite() or _camera.is_position_behind(wpos):
		return Vector2(-9999.0, -9999.0)
	return _camera.unproject_position(wpos)


func _project_px(px: Vector2, extra_y: float = 0.22) -> Vector2:
	if _map == null or _camera == null:
		return Vector2(-9999.0, -9999.0)
	return _project_world(_map.px_to_world3d_near(px, _camera.global_position.x, extra_y))


func _on_screen(sp: Vector2, margin: float = 70.0) -> bool:
	var vp := get_viewport_rect().size
	return sp.x >= -margin and sp.x <= vp.x + margin and sp.y >= -margin and sp.y <= vp.y + margin


func _draw_mini_shield(pos: Vector2, sz: Vector2, tag: String) -> void:
	var frect := Rect2(pos, sz)
	var tex := _get_flag(tag)
	if tex != null:
		draw_texture_rect(tex, frect, false)
	else:
		draw_rect(frect, Color(0.2, 0.15, 0.1), true)
	draw_rect(frect, Color(0.76, 0.62, 0.30, 0.90), false, 1.0)


# Descartar puntos lejanos antes del muestreo de altura y la proyeccion.
func _near_view(px: Vector2) -> bool:
	if absf(px.y - _view_center.y) > _view_radius:
		return false
	var dx: float = absf(px.x - _view_center.x)
	return minf(dx, float(GameData.map_width) - dx) <= _view_radius


const PENNANT_ZOOM: float = 2.05


# La capa estatica se redibuja solo al mover la camara o cambiar el mundo.
func _draw_cartography() -> void:
	_pennants.clear()
	visible_crowns = 0
	visible_ports = 0
	if _camera == null or _map == null or _map.world_3d == null:
		return
	var z: float = _camera.get_zoom_scalar()
	if z < 0.85:
		return
	var world: MapWorld3D = _map.world_3d
	_view_center = _camera.target_px
	_view_radius = get_viewport_rect().size.length() * 1.22 / z + 80.0
	var scale_px: float = clampf(0.48 + z * 0.16, 0.60, 1.30)
	var occupied: Array[Rect2] = []
	for pid: int in world.city_roofs:
		var capital: bool = world.capital_ids.has(pid)
		if not capital and z < PENNANT_ZOOM:
			continue
		var anchor: Vector3 = world.city_roofs[pid]
		var px: Vector2 = Vector2(anchor.x, anchor.y)
		if not _near_view(px):
			continue
		var st: Dictionary = GameState.provinces.get(pid, {})
		var tag: String = str(st.get("owner", ""))
		if capital and z < 1.45 and not GameState.is_player(tag) and GameState.countries.get(tag, {}).get("provinces", []).size() <= 1:
			continue
		var roof: Vector2 = _project_px(px, anchor.z)
		if not _on_screen(roof, 24.0):
			continue
		if z >= PENNANT_ZOOM:
			if tag != "":
				_pennants[pid] = [px, anchor.z, tag]
				occupied.append(Rect2(roof + Vector2(-3, -17) * scale_px, Vector2(22, 21) * scale_px))
		if capital:
			var center: Vector2 = roof - Vector2(0, 25 if z >= PENNANT_ZOOM else 11) * scale_px
			visible_crowns += 1
			_draw_crown(center, scale_px)
			occupied.append(Rect2(center - Vector2(10, 8) * scale_px, Vector2(20, 16) * scale_px))
	if z >= 1.15:
		for pid: int in world.port_positions:
			if not _near_view(world.port_positions[pid]):
				continue
			var port: Vector2 = _project_px(world.port_positions[pid], 0.10)
			if _on_screen(port, 12.0):
				visible_ports += 1
				_draw_port(port, scale_px)
				occupied.append(Rect2(port - Vector2.ONE * 9.0 * scale_px, Vector2.ONE * 18.0 * scale_px))
	if z >= 1.55:
		_draw_names(z, occupied)


func _draw_names(z: float, occupied: Array[Rect2]) -> void:
	var fade: float = smoothstep(1.55, 1.88, z)
	for item: Dictionary in _names:
		var span: float = float(item["span"]) * z
		if span < 29.0 or not _near_view(item["pos"]) or not _is_visible_to_player(item["id"]):
			continue
		var center: Vector2 = _project_px(item["pos"], 0.12)
		if not _on_screen(center, 0.0):
			continue
		var sea: bool = item["sea"]
		var title: String = item["text"]
		var font_px: int = clampi(int(span / (title.length() * 0.78 + 1.0)), 11, 23 if sea else 19)
		var extent: Vector2 = _serif.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px)
		if extent.x > span * 1.38:
			continue
		# Dejar sitio a la ciudad y a las tropas ancladas al centroide.
		if not sea:
			center.y += clampf(span * 0.29, 16.0, 40.0)
		var bounds: Rect2 = Rect2(center - extent * 0.5, extent).grow(2.0)
		# Un puerto en una bahia estrecha no debe borrar el nombre del mar.
		var placed: bool = false
		for dy: float in [0.0, 1.0, -1.0]:
			var candidate: Rect2 = bounds
			candidate.position.y += dy * minf(span * 0.20, extent.y * 1.25)
			var clear: bool = true
			for other: Rect2 in occupied:
				if candidate.intersects(other):
					clear = false
					break
			if clear:
				occupied.append(candidate)
				center = candidate.get_center()
				placed = true
				break
		if not placed:
			continue
		var origin: Vector2 = (center - extent * 0.5 + Vector2(0, _serif.get_ascent(font_px))).round()
		var ink: Color = Color("1c344a") if sea else Color("18120b")
		_cartography.draw_string_outline(_serif, origin, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, 2, Color(Color("f2e2ba"), fade * 0.34))
		_cartography.draw_string(_serif, origin, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, Color(ink, fade))


func _draw_crown(center: Vector2, s: float) -> void:
	_cartography.draw_set_transform(center, 0.0, Vector2.ONE * s)
	var rim: Color = Color("6e480c")
	var gold: Color = Color("e8be3b")
	var points: PackedVector2Array = PackedVector2Array([Vector2(-7,5), Vector2(-9,-4), Vector2(-4,0),
			Vector2(0,-6), Vector2(4,0), Vector2(9,-4), Vector2(7,5)])
	_cartography.draw_colored_polygon(points, gold)
	points.append(points[0])
	_cartography.draw_polyline(points, rim, 1.5, true)
	_cartography.draw_line(Vector2(-7,2), Vector2(7,2), rim, 1.0)
	_cartography.draw_line(Vector2(-6,3), Vector2(6,3), Color("fff0a3"), 1.0)
	for i: int in [1, 3, 5]:
		_cartography.draw_circle(points[i], 1.8, rim, true, -1, true)
		_cartography.draw_circle(points[i], 1.0, Color("ffdf68"))
	_cartography.draw_circle(Vector2.ZERO, 1.5, Color("942d20"))
	_cartography.draw_set_transform(Vector2.ZERO)


func _draw_port(center: Vector2, s: float) -> void:
	_cartography.draw_set_transform(center, 0.0, Vector2.ONE * s)
	var ink: Color = Color("241d15")
	_cartography.draw_circle(Vector2.ZERO, 8.5, Color("463826"), true, -1, true)
	_cartography.draw_circle(Vector2.ZERO, 7.1, Color("c8bca4"), true, -1, true)
	_cartography.draw_arc(Vector2.ZERO, 6.5, PI, TAU, 14, Color("f1dfb9"), 1.0, true)
	_cartography.draw_arc(Vector2(0,-4), 1.35, 0, TAU, 10, ink, 1.2, true)
	_cartography.draw_line(Vector2(0,-3), Vector2(0,5), ink, 1.5, true)
	_cartography.draw_line(Vector2(-3,-1), Vector2(3,-1), ink, 1.3, true)
	_cartography.draw_polyline(PackedVector2Array([Vector2(-4,1), Vector2(-3,3.5), Vector2(0,5), Vector2(3,3.5), Vector2(4,1)]), ink, 1.5, true)
	_cartography.draw_set_transform(Vector2.ZERO)


func _draw_pennants(z: float) -> void:
	var s: float = clampf(0.48 + z * 0.16, 0.60, 1.30)
	for pid: int in _pennants:
		var data: Array = _pennants[pid]
		var roof: Vector2 = _project_px(data[0], data[1])
		var tex: Texture2D = _get_flag(data[2])
		if tex == null or not _on_screen(roof, 24.0):
			continue
		var top: Vector2 = roof - Vector2(0, 16) * s
		var tip: Vector2 = top + Vector2(14, sin(_wave_time * 3.1 + pid) * 1.65) * s
		var down: Vector2 = Vector2(0, 9) * s
		var quad: PackedVector2Array = PackedVector2Array([top, tip, tip + down, top + down])
		draw_line(roof, top - Vector2(0, 2), Color("432e1b"), 1.5, true)
		draw_colored_polygon(quad, Color.WHITE, PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]), tex)
		quad.append(top)
		draw_polyline(quad, Color("493521"), 0.9, true)


func _draw_unit_flag(wpos: Vector3, tag: String, s: float) -> void:
	var top: Vector2 = _project_world(wpos + Vector3.UP * 1.35)
	var base: Vector2 = _project_world(wpos)
	top.y = minf(top.y, base.y - 12.0 * s)
	var flag_size: Vector2 = Vector2(19, 15) * s
	var pos: Vector2 = (top - Vector2(flag_size.x * 0.5, flag_size.y + 3.0)).round()
	if _on_screen(pos, 20.0):
		draw_rect(Rect2(pos, flag_size).grow(1.5), Color("281b11"))
		_draw_mini_shield(pos, flag_size, tag)


func _draw_morale(rect: Rect2, unit: Dictionary) -> void:
	var maximum: float = maxf(float(unit.get("max_morale", GameData.combat_defines.get("base_max_morale", 2.5))), 0.1)
	var pct: float = clampf(float(unit.get("morale", 0.0)) / maximum, 0.0, 1.0)
	var bar: Rect2 = Rect2(rect.position + Vector2(3, rect.size.y - 4), Vector2(rect.size.x - 6, 2.5))
	draw_rect(bar, Color("17130f"))
	var color: Color = Color("41c449") if pct > 0.55 else (Color("ebbe39") if pct > 0.25 else Color("df3928"))
	bar.size.x *= pct
	draw_rect(bar, color)


func _draw_terrain_arrow(from_px: Vector2, to_px: Vector2, col: Color, s: float, lift_y: float = 0.28) -> void:
	# Elegir una sola copia para toda la marcha, incluso si cruza el Pacifico.
	var delta_px: Vector2 = GameData.wrapped_delta_px(from_px, to_px)
	if not delta_px.is_finite() or absf(delta_px.x) > GameData.map_width * 0.4:
		return
	var start: Vector3 = _map.px_to_world3d_near(from_px, _camera.global_position.x)
	var origin: Vector2 = _map.world3d_to_px(start)
	var pts := PackedVector2Array()
	const SEGS := 10
	var max_step: float = clampf(get_viewport_rect().size.x * 0.09, 48.0, 128.0)
	for i in range(SEGS + 1):
		var p: Vector2 = origin + delta_px * (float(i) / SEGS)
		var sp: Vector2 = _project_world(_map.px_to_world3d(p, lift_y))
		if not sp.is_finite() or not _on_screen(sp, 300.0):
			return
		if i > 0:
			var step: Vector2 = sp - pts[i - 1]
			if step.length_squared() < 0.25 or step.length() > max_step:
				return
			# Una inversion casi completa produce ingletes enormes en draw_polyline.
			if i > 1 and step.normalized().dot((pts[i - 1] - pts[i - 2]).normalized()) < -0.5:
				return
		pts.append(sp)
	var end_pt: Vector2 = pts[SEGS]
	var dir: Vector2 = end_pt - pts[SEGS - 1]
	var dlen: float = dir.length()
	if not is_finite(dlen) or dlen < 1.0 or dlen > max_step or end_pt.distance_to(pts[0]) < 13.0 * s:
		return
	var u := dir / dlen
	# No retroceder mas alla del penultimo punto si la flecha es corta.
	pts[SEGS] = end_pt - u * minf(4.5 * s, dlen * 0.5)
	var base := end_pt - u * (11.3 * s)
	var perp := Vector2(-u.y, u.x)
	var left := base + perp * (4.4 * s)
	var right := base - perp * (4.4 * s)
	var area2 := absf((left - end_pt).cross(right - end_pt))
	if not is_finite(area2) or area2 < 1.0 or area2 > 150.0 or not _on_screen(left, 300.0) or not _on_screen(right, 300.0):
		return
	draw_polyline(pts, Color(0.06, 0.04, 0.02, col.a * 0.76), 4.4 * s, true)
	draw_polyline(pts, col, 2.5 * s, true)
	draw_colored_polygon(PackedVector2Array([end_pt, left, right]), col)


func _place_badge(center: Vector2, size_px: Vector2, placed: Array[Rect2]) -> Rect2:
	var rect := Rect2(center - size_px * 0.5, size_px)
	# Probar primero filas cercanas y despues los laterales sin alejar la placa de la unidad.
	var stride := size_px + Vector2(3.0, 2.5)
	for offset: Vector2 in [Vector2.ZERO, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN * 2.0]:
		var candidate := Rect2(rect.position + offset * stride, size_px)
		var clear := true
		for other: Rect2 in placed:
			if candidate.grow(2.0).intersects(other):
				clear = false
				break
		if clear:
			rect = candidate
			break
	placed.append(rect)
	return rect


func _draw() -> void:
	_army_badges.clear()
	_fleet_badges.clear()
	if _map == null or _camera == null:
		return
	var s := _ui_scale()
	var z := float(_camera.get_zoom_scalar()) if _camera.has_method("get_zoom_scalar") else 1.2

	if z >= PENNANT_ZOOM:
		_draw_pennants(z)

	# 1. Destinos alcanzables para unidad seleccionada (anillos dorados/marinos discretos)
	if selected_army_id > 0 and GameState.armies.has(selected_army_id):
		var sel: Dictionary = GameState.armies[selected_army_id]
		if int(sel.get("in_battle_province", -1)) <= 0 and not bool(sel.get("retreating", false)) and int(sel.get("embarked_fleet_id", -1)) <= 0:
			var pid := int(sel.get("province_id", -1))
			for nid in GameData.get_land_neighbors(pid):
				if not _is_visible_to_player(nid):
					continue
				var sp := _project_px(GameData.province_centroid(nid), 0.25)
				if _on_screen(sp):
					draw_circle(sp, 6.2 * s, Color(0.94, 0.80, 0.30, 0.24))
					draw_arc(sp, 6.2 * s, 0.0, TAU, 18, Color(0.95, 0.82, 0.34, 0.86), 1.5 * s)

	if selected_fleet_id > 0 and GameState.fleets.has(selected_fleet_id):
		var fl: Dictionary = GameState.fleets[selected_fleet_id]
		var exp_on := bool(fl.get("exploring", false))
		var base_pid := int(fl["docked_province"]) if int(fl["docked_province"]) > 0 else int(fl["province_id"])
		for spid in GameData.get_sea_neighbors(base_pid):
			if not exp_on and not _is_visible_to_player(spid):
				continue
			var sp := _project_px(GameData.province_centroid(spid), 0.15)
			if _on_screen(sp):
				draw_circle(sp, 6.5 * s, Color(0.38, 0.78, 0.88, 0.24))
				draw_arc(sp, 6.5 * s, 0.0, TAU, 18, Color(0.48, 0.86, 0.94, 0.86), 1.5 * s)

	# 2. Flechas terrestres y navales sobre el relieve 3D
	for aid in GameState.armies:
		var army: Dictionary = GameState.armies[aid]
		if int(army.get("embarked_fleet_id", -1)) > 0:
			continue
		var target := int(army.get("target_province", -1))
		if target <= 0 or not _is_visible_to_player(target) or not _is_visible_to_player(int(army["province_id"])):
			continue
		var from_px: Vector2 = army.get("visual_pos", GameData.province_centroid(int(army["province_id"])))
		var to_px := GameData.province_centroid(target)
		var is_p := GameState.is_player(str(army.get("owner", "")))
		var is_ret := bool(army.get("retreating", false))
		var col := Color(0.70, 0.70, 0.76, 0.82) if is_ret else (Color(0.92, 0.76, 0.26, 0.92) if is_p else Color(0.84, 0.34, 0.26, 0.80))
		_draw_terrain_arrow(from_px, to_px, col, s, 0.30)

	for fid in GameState.fleets:
		var fl: Dictionary = GameState.fleets[fid]
		var tpid := int(fl.get("target_province", -1))
		var tdock := int(fl.get("target_dock", -1))
		if tpid <= 0 and tdock <= 0:
			continue
		var dock := int(fl.get("docked_province", -1))
		if not _is_visible_to_player(dock if dock > 0 else int(fl["province_id"])) or not _is_visible_to_player(tdock if tdock > 0 else tpid):
			continue
		var to_px := GameData.province_port_pos(tdock) if tdock > 0 else GameData.province_centroid(tpid)
		var col := Color(0.46, 0.82, 0.90, 0.90) if GameState.is_player(str(fl["owner"])) else Color(0.56, 0.68, 0.78, 0.74)
		_draw_terrain_arrow(fl["visual_pos"], to_px, col, s, 0.14)

	# 3. Placas compactas y ordenadas debajo de cada ArmyModel3D (evitando solapamientos)
	var army_min_z: float = 2.85 if GameState.mode == GameState.Mode.COUNTRY_SELECT else 2.65
	var show_all_armies := z >= army_min_z
	var font_sz: int = maxi(int(round(10.5 * s)), 9)
	var placed_rects: Array[Rect2] = []

	for aid_v in GameState.armies:
		var aid := int(aid_v)
		var army: Dictionary = GameState.armies[aid]
		if int(army.get("in_battle_province", -1)) > 0 or int(army.get("embarked_fleet_id", -1)) > 0:
			continue
		if not _is_visible_to_player(int(army["province_id"])):
			continue
		var tag: String = str(army.get("owner", ""))
		var is_player := GameState.is_player(tag)
		if not show_all_armies and (not is_player or z < 1.55) and aid != selected_army_id:
			continue

		var base_wpos := get_army_world_pos(aid)
		var sp := _project_world(base_wpos) + Vector2(0.0, 12.0 * s)
		if not _on_screen(sp):
			continue

		var troops := int(army.get("troops", 0))
		var is_ret := bool(army.get("retreating", false))
		var is_reb := (tag == "REB")
		var is_sel := (aid == selected_army_id)
		var label_txt := ("↩" if is_ret else "") + _format_troops(troops)

		var txt_w := _font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x
		var w: float = maxf(32.0 * s, txt_w + 10.0)
		var h: float = font_sz + 8.0
		var rect := _place_badge(sp, Vector2(w, h), placed_rects)
		_army_badges[aid] = rect

		var sb := _sb_army_sel if is_sel else (_sb_army_reb if is_reb else (_sb_army_player if is_player else _sb_army_ai))
		draw_style_box(sb, rect)

		_draw_unit_flag(base_wpos, tag, s)
		var tcol: Color = Color("d1d1d6") if is_ret else Color("f7edd4")
		draw_string(_font, rect.position + Vector2(0, font_sz + 1), label_txt, HORIZONTAL_ALIGNMENT_CENTER, w, font_sz, tcol)
		_draw_morale(rect, army)

		# Indicador discreto de desgaste integrado en la esquina superior derecha (sin cajas rojas sueltas)
		var attr := float(army.get("attrition_pct", 0.0))
		if attr >= 0.5:
			var pip := rect.position + Vector2(w - 2.2 * s, 2.2 * s)
			draw_circle(pip, 2.8 * s, Color(0.82, 0.14, 0.10, 0.96))
			draw_arc(pip, 2.8 * s, 0.0, TAU, 10, Color(0.98, 0.80, 0.45, 0.92), 0.9 * s)

	# 4. Placas compactas y uniformes debajo de cada FleetModel3D
	for fid_v in GameState.fleets:
		var fid := int(fid_v)
		var fl: Dictionary = GameState.fleets[fid]
		if int(fl.get("in_battle_province", -1)) > 0:
			continue
		var loc_pid := int(fl["docked_province"]) if int(fl["docked_province"]) > 0 else int(fl["province_id"])
		if not _is_visible_to_player(loc_pid):
			continue
		var tag := str(fl["owner"])
		var is_p := GameState.is_player(tag)
		if not show_all_armies and (not is_p or z < 1.55) and fid != selected_fleet_id:
			continue
		var base_wpos: Vector3 = get_fleet_world_pos(fid)
		var sp: Vector2 = _project_world(base_wpos) + Vector2(0.0, 12.0 * s)
		if not _on_screen(sp):
			continue

		var is_sel := (fid == selected_fleet_id)
		var emb := GameState.naval_sys.get_embarked_regiment_count(GameState, fl)
		var label_txt := "%d" % int(fl["ship_count"])
		if emb > 0:
			label_txt += "+%dk" % emb

		var txt_w := _font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x
		var w: float = maxf(29.0 * s, txt_w + 10.0)
		var h: float = font_sz + 8.0
		var rect := _place_badge(sp, Vector2(w, h), placed_rects)
		_fleet_badges[fid] = rect

		var fsb := _sb_fleet_sel if is_sel else (_sb_fleet_player if is_p else _sb_fleet_ai)
		draw_style_box(fsb, rect)
		_draw_unit_flag(base_wpos, tag, s)
		draw_string(_font, rect.position + Vector2(0, font_sz + 1), label_txt, HORIZONTAL_ALIGNMENT_CENTER, w, font_sz, Color("e0f2fc"))
		_draw_morale(rect, fl)

		if bool(fl.get("exploring", false)):
			var ep := rect.position + Vector2(w - 2.2 * s, 2.2 * s)
			draw_circle(ep, 2.8 * s, Color(0.28, 0.86, 0.96, 0.96))

	# 5. Reclutamiento y colonos en progreso (integrados en la misma familia visual)
	for pid in GameState.recruit_queue:
		var q: Array = GameState.recruit_queue[pid]
		if q.is_empty() or not _is_visible_to_player(int(pid)):
			continue
		var item: Dictionary = q[0]
		if not GameState.is_player(str(item.get("owner", ""))):
			continue
		var sp := _project_px(GameData.province_centroid(int(pid)), 0.25) + Vector2(0, 21.0 * s)
		if not _on_screen(sp):
			continue
		var rem := maxi(1, int(item["days_total"]) - int(item["days_elapsed"]))
		var rr := Rect2(sp - Vector2(22.0 * s, 6.5 * s), Vector2(44.0 * s, 13.0 * s))
		draw_style_box(_sb_army_player, rr)
		var pct := float(item["days_elapsed"]) / maxf(1.0, float(item["days_total"]))
		draw_rect(Rect2(rr.position + Vector2(2.0 * s, rr.size.y - 2.4 * s), Vector2((rr.size.x - 4.0 * s) * pct, 1.5 * s)), Color(0.36, 0.84, 0.46), true)
		draw_string(_font, rr.position + Vector2(3.5 * s, 9.6 * s), "+%s %dd" % [str(item["type"]).substr(0, 3).capitalize(), rem], HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(round(8.5 * s)), 7), Color(0.95, 0.92, 0.84))

	for pid in GameState.colonies:
		var pst: Dictionary = GameState.provinces.get(int(pid), {})
		if not _is_visible_to_player(int(pid)):
			continue
		var sp := _project_px(GameData.province_centroid(int(pid)), 0.28) + Vector2(0, -16.0 * s)
		if not _on_screen(sp):
			continue
		var pop := int(floor(float(pst.get("citysize", 100.0))))
		var cr := Rect2(sp - Vector2(23.0 * s, 6.5 * s), Vector2(46.0 * s, 13.0 * s))
		draw_style_box(_sb_army_player, cr)
		draw_string(_font, cr.position + Vector2(3.5 * s, 9.8 * s), "Col %d" % pop, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(round(8.5 * s)), 7), Color(0.86, 0.96, 0.84))

	# 6. Marcadores compactos de asedio activo
	for pid in GameState.sieges:
		if GameState.battles.has(pid) or not _is_visible_to_player(int(pid)):
			continue
		var sg: Dictionary = GameState.sieges[pid]
		var sp := _project_px(GameData.province_centroid(int(pid)), 1.50) + Vector2(0, -12.0 * s)
		if not _on_screen(sp):
			continue
		var pct := GameState.siege_sys.get_siege_progress_pct(sg)
		var breach := bool(sg.get("breach", false))
		var stxt := ("*" if breach else "") + "%d%%" % pct
		var sw := 52.0 * s
		var sh := 16.5 * s
		var rect := Rect2(sp - Vector2(sw * 0.5, sh * 0.5), Vector2(sw, sh))
		draw_style_box(_sb_battle if breach else _sb_siege, rect)
		_draw_mini_shield(rect.position + Vector2(2.5 * s, 2.5 * s), Vector2(11.0 * s, 11.0 * s), str(sg.get("besieger_tag", "")))
		draw_string(_font, rect.position + Vector2(15.5 * s, 12.0 * s), "F%d %s" % [int(sg["fort_level"]), stxt], HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(round(9.2 * s)), 8), Color(0.98, 0.92, 0.74))

	# 7. Marcadores compactos de batallas terrestres y navales
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() / 200.0)
	for pid in GameState.battles:
		if not _is_visible_to_player(int(pid)):
			continue
		var snap := GameState.combat_sys.get_battle_snapshot(GameState, int(pid))
		if snap.is_empty():
			continue
		var sp := _project_px(GameData.province_centroid(int(pid)), 1.90) + Vector2(0, -10.0 * s)
		if not _on_screen(sp):
			continue
		var txt := "%s×%s" % [_format_troops(int(snap["attacker_troops"])), _format_troops(int(snap["defender_troops"]))]
		var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x
		var bw := maxf(64.0 * s, tw + 32.0 * s)
		var bh := 18.5 * s
		var rect := Rect2(sp - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
		draw_circle(sp, 16.0 * s * pulse, Color(0.86, 0.24, 0.10, 0.22))
		draw_style_box(_sb_battle, rect)
		_draw_mini_shield(rect.position + Vector2(2.5 * s, 3.2 * s), Vector2(11.5 * s, 11.5 * s), str(snap["attacker_tag"]))
		_draw_mini_shield(rect.position + Vector2(bw - 14.0 * s, 3.2 * s), Vector2(11.5 * s, 11.5 * s), str(snap["defender_tag"]))
		draw_string(_font, rect.position + Vector2(16.0 * s, 13.0 * s), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(0.99, 0.92, 0.72))

	for spid in GameState.naval_battles:
		if not _is_visible_to_player(int(spid)):
			continue
		var nb: Dictionary = GameState.naval_battles[spid]
		var sp := _project_px(GameData.province_centroid(int(spid)), 1.50)
		if not _on_screen(sp):
			continue
		var bw := 60.0 * s
		var bh := 17.5 * s
		var rect := Rect2(sp - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
		draw_circle(sp, 15.0 * s * pulse, Color(0.24, 0.62, 0.88, 0.24))
		draw_style_box(_sb_fleet_sel, rect)
		draw_string(_font, rect.position + Vector2(5.0 * s, 12.6 * s), "⚓%s×%s" % [str(nb["attacker_tag"]), str(nb["defender_tag"])], HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(round(9.0 * s)), 8), Color(0.95, 0.97, 1.0))


# --- Posicion 3D real y hit-testing tactil sobre modelos 3D + placas ---

func _near_camera(wpos: Vector3) -> Vector3:
	if _camera != null:
		wpos.x = _map.nearest_wrapped_world_x(wpos.x, _camera.global_position.x)
	return wpos


func get_army_world_pos(army_id: int) -> Vector3:
	if _map != null and _map.units_3d != null:
		var m: ArmyModel3D = _map.units_3d.get_army_model(army_id)
		if m != null and is_instance_valid(m):
			return _near_camera(m.position)
	if _map == null or not GameState.armies.has(army_id):
		return Vector3.ZERO
	var px: Vector2 = GameState.armies[army_id].get("visual_pos", Vector2.ZERO)
	return _near_camera(_map.px_to_world3d(px))


func get_fleet_world_pos(fleet_id: int) -> Vector3:
	if _map != null and _map.units_3d != null:
		var m: FleetModel3D = _map.units_3d.get_fleet_model(fleet_id)
		if m != null and is_instance_valid(m):
			return _near_camera(m.position)
	if _map == null or not GameState.fleets.has(fleet_id):
		return Vector3.ZERO
	var px: Vector2 = GameState.fleets[fleet_id].get("visual_pos", Vector2.ZERO)
	var wpos: Vector3 = _map.px_to_world3d(px)
	wpos.y = _map.WATER_Y
	return _near_camera(wpos)


func pick_battle_at(screen_pos: Vector2, _zoom_unused: float = 1.0) -> int:
	var s := _ui_scale()
	var hit_r := 40.0 * s
	var best_pid := -1
	var best_d := hit_r
	for pid in GameState.battles:
		if not _is_visible_to_player(int(pid)):
			continue
		var sp_top := _project_px(GameData.province_centroid(int(pid)), 1.90) + Vector2(0, -10.0 * s)
		var sp_mid := _project_px(GameData.province_centroid(int(pid)), 0.75)
		var d := minf(sp_top.distance_to(screen_pos), sp_mid.distance_to(screen_pos))
		if d <= best_d:
			best_d = d
			best_pid = int(pid)
	return best_pid


func pick_siege_at(screen_pos: Vector2, _zoom_unused: float = 1.0) -> int:
	var s := _ui_scale()
	var hit_r := 36.0 * s
	var best_pid := -1
	var best_d := hit_r
	for pid in GameState.sieges:
		if GameState.battles.has(pid) or not _is_visible_to_player(int(pid)):
			continue
		var sp := _project_px(GameData.province_centroid(int(pid)), 1.50) + Vector2(0, -12.0 * s)
		var d := sp.distance_to(screen_pos)
		if d <= best_d:
			best_d = d
			best_pid = int(pid)
	return best_pid


func pick_player_fleet_at(screen_pos: Vector2, _zoom_unused: float = 1.0) -> int:
	if GameState.player_tag == "":
		return -1
	var s := _ui_scale()
	var hit_r := 24.0 * s
	var best_id := -1
	var best_d := hit_r
	for fid_v in GameState.fleets:
		var fid := int(fid_v)
		var fl: Dictionary = GameState.fleets[fid]
		if str(fl["owner"]) != GameState.player_tag or int(fl["in_battle_province"]) > 0 or bool(fl["retreating"]):
			continue
		var dock := int(fl.get("docked_province", -1))
		if not _is_visible_to_player(dock if dock > 0 else int(fl["province_id"])):
			continue
		var badge: Rect2 = _fleet_badges.get(fid, Rect2())
		if badge.has_point(screen_pos):
			return fid
		var wpos := get_fleet_world_pos(fid)
		var sp_ship := _project_world(wpos + Vector3(0.0, 0.48, 0.0))
		var d := minf(sp_ship.distance_to(screen_pos), _project_world(wpos).distance_to(screen_pos))
		if d <= best_d:
			best_d = d
			best_id = fid
	return best_id


func pick_player_army_at(screen_pos: Vector2, _zoom_unused: float = 1.0) -> int:
	if GameState.player_tag == "":
		return -1
	var s := _ui_scale()
	var hit_r := 36.0 * s
	var best_id := -1
	var best_d := hit_r
	for aid_v in GameState.armies:
		var aid := int(aid_v)
		var army: Dictionary = GameState.armies[aid]
		if str(army.get("owner", "")) != GameState.player_tag or not _is_visible_to_player(int(army["province_id"])):
			continue
		if int(army.get("in_battle_province", -1)) > 0 or bool(army.get("retreating", false)) or int(army.get("embarked_fleet_id", -1)) > 0:
			continue
		var badge: Rect2 = _army_badges.get(aid, Rect2())
		if badge.has_point(screen_pos):
			return aid
		var wpos := get_army_world_pos(aid)
		var sp_body := _project_world(wpos + Vector3(0.0, 1.0, 0.0))
		var sp_badge := _project_world(wpos) + Vector2(0.0, 12.0 * s)
		var d := minf(sp_body.distance_to(screen_pos), sp_badge.distance_to(screen_pos))
		if d <= best_d:
			best_d = d
			best_id = aid
	return best_id
