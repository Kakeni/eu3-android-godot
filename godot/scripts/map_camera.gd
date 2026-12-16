extends Camera3D
## Camara 3D estilo EU3 PC adaptada a tactil:
## - Zoom alejado -> vista casi cenital (-82°); zoom cercano -> inclinacion 3D suave (-45°).
## - Arrastre con 1 dedo e inercia suave, pellizco de 2 dedos, raton/rueda, y respeto total a paneles UI.

signal tapped(screen_pos: Vector2)

const WORLD_SCALE := 0.1
const TAP_MAX_TIME := 0.5
const MAX_ZOOM := 7.5
const WHEEL_FACTOR := 1.16
const INERTIA_DAMP := 8.5

var tap_max_dist := 14.0
var target_px := Vector2(2880.0, 520.0)
var zoom_level := 1.15
var current_pitch_deg := -72.0
var yaw_offset_deg := 0.0

var pan_vel := Vector2.ZERO
var _last_drag_time := 0.0

var touches: Dictionary = {}
var gesture_multi := false
var tap_start_pos := Vector2.ZERO
var tap_start_time := 0.0
var pinch_start_dist := 1.0
var pinch_start_zoom := 1.0
var _prev_pinch_dist := 1.0
var _prev_pinch_angle := 0.0

var mouse_down := false
var mouse_pan := false
var mouse_start := Vector2.ZERO
var mouse_start_time := 0.0

var _map: Node3D


func _ready() -> void:
	fov = 40.0
	near = 0.5
	far = 2000.0
	current = true
	tap_max_dist = maxf(12.0, DisplayServer.screen_get_dpi() / 160.0 * 10.0)
	_map = get_parent().get_node_or_null("Map") as Node3D

	if GameData.provinces.has(183):
		var cc: Array = GameData.provinces[183]["centroid"]
		target_px = Vector2(float(cc[0]) + 95.0, float(cc[1]) + 25.0)
	else:
		target_px = Vector2(float(GameData.map_width) * 0.5, float(GameData.map_height) * 0.35)

	zoom_level = 1.15
	_clamp_target()
	_apply_camera_transform()


func _process(delta: float) -> void:
	if touches.is_empty() and not mouse_down and pan_vel.length_squared() > 1.0:
		target_px += pan_vel * delta
		pan_vel *= exp(-INERTIA_DAMP * delta)
		if pan_vel.length() < 2.0:
			pan_vel = Vector2.ZERO
		_clamp_target()
		_apply_camera_transform()


func get_zoom_scalar() -> float:
	return zoom_level


func get_pitch_degrees() -> float:
	return current_pitch_deg


func reset_north() -> void:
	yaw_offset_deg = 0.0
	_apply_camera_transform()


func focus_map_px(px: Vector2, new_zoom: float = -1.0) -> void:
	pan_vel = Vector2.ZERO
	target_px = GameData.wrap_px(px)
	if new_zoom > 0.0:
		zoom_level = clampf(new_zoom, _min_zoom(), MAX_ZOOM)
	_clamp_target()
	_apply_camera_transform()


func pan_to_shortest_x(px: Vector2, new_zoom: float = -1.0) -> void:
	pan_vel = Vector2.ZERO
	var d := GameData.wrapped_delta_px(target_px, px)
	target_px = target_px + d
	if new_zoom > 0.0:
		zoom_level = clampf(new_zoom, _min_zoom(), MAX_ZOOM)
	_clamp_target()
	_apply_camera_transform()


func _min_zoom() -> float:
	var vp := get_viewport().get_visible_rect().size
	if vp.y <= 1.0 or GameData.map_height <= 0:
		return 0.42
	return maxf(0.42, vp.y / float(GameData.map_height))


func _clamp_target() -> void:
	var vp := get_viewport().get_visible_rect().size
	var half_h := (vp.y * 0.45) / maxf(zoom_level, 0.25)
	var mw := float(GameData.map_width)
	var mh := float(GameData.map_height)
	if mw > 0.0:
		target_px.x = wrapf(target_px.x, 0.0, mw)
	target_px.y = clampf(target_px.y, minf(half_h, mh * 0.5), maxf(mh - half_h, mh * 0.5))


func _apply_camera_transform() -> void:
	var vp := get_viewport().get_visible_rect().size
	var vp_h := maxf(vp.y, 360.0)
	var min_z := _min_zoom()
	zoom_level = clampf(zoom_level, min_z, MAX_ZOOM)

	var t := clampf((zoom_level - 0.65) / (3.35 - 0.65), 0.0, 1.0)
	var smooth_t := t * t * (3.0 - 2.0 * t)
	current_pitch_deg = lerpf(-82.0, -44.0, smooth_t)

	var half_tan := tan(deg_to_rad(fov * 0.5))
	var dist := (vp_h * 0.5 * WORLD_SCALE) / maxf(zoom_level * half_tan, 0.01)

	var ground_y := 0.0
	if _map != null and _map.has_method("get_terrain_height_px"):
		ground_y = float(_map.get_terrain_height_px(target_px)) * 0.40
		_map.set_zoom_detail(smooth_t)

	var focus := Vector3(target_px.x * WORLD_SCALE, ground_y, target_px.y * WORLD_SCALE)
	var elev_rad := deg_to_rad(-current_pitch_deg)
	var cam_offset := Vector3(0.0, sin(elev_rad) * dist, cos(elev_rad) * dist)
	if absf(yaw_offset_deg) > 0.01:
		cam_offset = cam_offset.rotated(Vector3.UP, deg_to_rad(yaw_offset_deg))
	global_position = focus + cam_offset
	look_at(focus, Vector3.UP)


func _screen_to_plane_px(screen: Vector2, plane_y: float = 0.35) -> Vector2:
	var ro := project_ray_origin(screen)
	var rd := project_ray_normal(screen)
	if rd.y >= -0.001:
		return target_px
	var t := (plane_y - ro.y) / rd.y
	if t <= 0.0:
		return target_px
	var hit := ro + rd * t
	return Vector2(hit.x / WORLD_SCALE, hit.z / WORLD_SCALE)


func _zoom_at(screen: Vector2, new_zoom: float) -> void:
	pan_vel = Vector2.ZERO
	var before := _screen_to_plane_px(screen)
	zoom_level = clampf(new_zoom, _min_zoom(), MAX_ZOOM)
	_apply_camera_transform()
	var after := _screen_to_plane_px(screen)
	target_px += GameData.wrapped_delta_px(after, before)
	_clamp_target()
	_apply_camera_transform()


func _pan_by_screen_delta(old_pos: Vector2, new_pos: Vector2, record_vel: bool = true) -> void:
	var w_old := _screen_to_plane_px(old_pos)
	var w_new := _screen_to_plane_px(new_pos)
	var delta_px := w_old - w_new
	# Evitar saltos extremos si el rayo roza el horizonte
	var max_step := 260.0 / maxf(zoom_level, 0.35)
	if delta_px.length() > max_step:
		delta_px = delta_px.normalized() * max_step
	target_px += delta_px
	_clamp_target()
	_apply_camera_transform()
	if record_vel:
		var now := _now()
		var dt := clampf(now - _last_drag_time, 0.012, 0.08)
		_last_drag_time = now
		var inst_vel := delta_px / dt
		var max_vel := 1800.0 / maxf(zoom_level, 0.4)
		if inst_vel.length() > max_vel:
			inst_vel = inst_vel.normalized() * max_vel
		pan_vel = pan_vel.lerp(inst_vel, 0.5)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func cancel_gesture() -> void:
	touches.clear()
	gesture_multi = false
	mouse_down = false
	mouse_pan = false
	pan_vel = Vector2.ZERO


func _blocked(pos: Vector2) -> bool:
	for n in get_tree().get_nodes_in_group("ui_block"):
		if n.is_visible_in_tree() and n.get_global_rect().has_point(pos):
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		if _blocked(e.position):
			return
		pan_vel = Vector2.ZERO
		touches[e.index] = e.position
		if touches.size() == 1:
			gesture_multi = false
			tap_start_pos = e.position
			tap_start_time = _now()
			_last_drag_time = tap_start_time
		elif touches.size() == 2:
			gesture_multi = true
			var pts := touches.values()
			var pa: Vector2 = pts[0]
			var pb: Vector2 = pts[1]
			pinch_start_dist = maxf(pa.distance_to(pb), 1.0)
			_prev_pinch_dist = pinch_start_dist
			_prev_pinch_angle = (pb - pa).angle()
			pinch_start_zoom = zoom_level
	else:
		if not touches.has(e.index):
			return
		var was_multi: bool = gesture_multi
		touches.erase(e.index)
		if touches.is_empty():
			if not was_multi and e.position.distance_to(tap_start_pos) < tap_max_dist \
					and _now() - tap_start_time < TAP_MAX_TIME:
				pan_vel = Vector2.ZERO
				tapped.emit(e.position)
			gesture_multi = false


func _on_drag(e: InputEventScreenDrag) -> void:
	if not touches.has(e.index):
		return
	var old_pos: Vector2 = touches.get(e.index, e.position)
	touches[e.index] = e.position
	if touches.size() == 1:
		_pan_by_screen_delta(old_pos, e.position, true)
	elif touches.size() >= 2:
		pan_vel = Vector2.ZERO
		var pts := touches.values()
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[1]
		var mid := (a + b) * 0.5
		var dist := maxf(a.distance_to(b), 1.0)
		var ang := (b - a).angle()
		var angle_diff := wrapf(ang - _prev_pinch_angle + PI, 0.0, TAU) - PI
		var scale_step := absf(dist / maxf(_prev_pinch_dist, 1.0) - 1.0)
		_prev_pinch_dist = dist
		_prev_pinch_angle = ang
		if absf(angle_diff) > 0.035 and scale_step < 0.06:
			yaw_offset_deg = clampf(yaw_offset_deg + rad_to_deg(angle_diff) * 0.65, -25.0, 25.0)
		var old_mid := mid - (e.position - old_pos) * 0.5
		_pan_by_screen_delta(old_mid, mid, false)
		_zoom_at(mid, pinch_start_zoom * dist / pinch_start_dist)


func _on_mouse_button(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				if _blocked(e.position):
					return
				pan_vel = Vector2.ZERO
				mouse_down = true
				mouse_pan = false
				mouse_start = e.position
				mouse_start_time = _now()
				_last_drag_time = mouse_start_time
			else:
				if mouse_down and not mouse_pan and e.position.distance_to(mouse_start) < tap_max_dist \
						and _now() - mouse_start_time < TAP_MAX_TIME:
					pan_vel = Vector2.ZERO
					tapped.emit(e.position)
				mouse_down = false
				mouse_pan = false
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed and not _blocked(e.position):
				_zoom_at(e.position, zoom_level * WHEEL_FACTOR)
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed and not _blocked(e.position):
				_zoom_at(e.position, zoom_level / WHEEL_FACTOR)


func _on_mouse_motion(e: InputEventMouseMotion) -> void:
	var panning := (e.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT)) != 0
	if mouse_down and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if not mouse_pan and e.position.distance_to(mouse_start) >= tap_max_dist:
			mouse_pan = true
		if mouse_pan:
			panning = true
	if panning:
		_pan_by_screen_delta(e.position - e.relative, e.position, true)
