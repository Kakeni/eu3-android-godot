extends Control

const Atlas = preload("res://data/atlas.gd")
const WATER := Color("#254851")
const INK := Color("#294243")
const LIGHT := Color("#f6eac9")
signal picked(id: String)
var selected := ""
var relief := false
var center := Atlas.SIZE / 2
var zoom := 1.0
var contours := {}
var touches := {}
var mouse_held := false
var dragged := false
var start_point := Vector2.ZERO
var terrain_colors := {"Costa":"c5b589", "Bosque":"8fa284", "Llanura":"bec69a", "Sierra":"bc9d85"}

func _ready() -> void:
	clip_contents = true
	for id: String in Atlas.LAND:
		contours[id] = Atlas.polygon(id)
	resized.connect(queue_redraw)

func scale_factor() -> float:
	return maxf(0.001, minf(size.x / Atlas.SIZE.x, size.y / Atlas.SIZE.y) * zoom)

func world_at(pixel: Vector2) -> Vector2:
	return center + (pixel - size / 2) / scale_factor()

func constrain() -> void:
	var half := size / (2.0 * scale_factor())
	var margin := Vector2(90, 60)
	var extent := (Atlas.SIZE / 2 + margin - half).max(Vector2.ZERO)
	center = center.clamp(Atlas.SIZE / 2 - extent, Atlas.SIZE / 2 + extent)
	queue_redraw()

func transform_gesture(old_mid: Vector2, new_mid: Vector2, ratio: float) -> void:
	var anchor := world_at(old_mid)
	zoom = clampf(zoom * ratio, 0.85, 4.0)
	center += anchor - world_at(new_mid)
	constrain()

func pick(pixel: Vector2) -> void:
	var id := Atlas.province_at(world_at(pixel))
	if not id.is_empty():
		selected = id
		queue_redraw()
		picked.emit(id)

func cancel_gesture() -> void:
	touches.clear()
	mouse_held = false
	dragged = false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position
			if touches.size() == 1:
				start_point = event.position
				dragged = false
			else:
				dragged = true
		elif touches.has(event.index):
			touches.erase(event.index)
			if not event.canceled and not dragged and event.position.distance_to(start_point) < 9.0:
				pick(event.position)
	elif event is InputEventScreenDrag and touches.has(event.index):
		var before := touches.values()
		touches[event.index] = event.position
		var after := touches.values()
		if after.size() == 2:
			var old_span: Vector2 = before[0] - before[1]
			var new_span: Vector2 = after[0] - after[1]
			transform_gesture((before[0]+before[1])/2, (after[0]+after[1])/2, new_span.length()/maxf(old_span.length(),1))
		elif after.size() == 1:
			dragged = dragged or event.position.distance_to(start_point) >= 9.0
			if dragged:
				transform_gesture(before[0], event.position, 1.0)
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					start_point = event.position
					mouse_held = true
					dragged = false
				elif mouse_held:
					mouse_held = false
					if not dragged and event.position.distance_to(start_point) < 9.0:
						pick(event.position)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					transform_gesture(event.position, event.position, 1.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1/1.18)
	elif event is InputEventMouseMotion and mouse_held:
		dragged = dragged or event.position.distance_to(start_point) >= 9.0
		if dragged:
			transform_gesture(event.position-event.relative, event.position, 1.0)
	accept_event()

func lettering(text: String, p: Vector2, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, p - Vector2(w / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WATER)
	var k := scale_factor()
	draw_set_transform(size / 2 - center * k, 0, Vector2(k,k))
	var grid := Color("#345861")
	for x in range(-600, 1500, 76):
		draw_line(Vector2(x,-500),Vector2(x,1000),grid,0.7)
	for y in range(-500, 1000, 48):
		draw_line(Vector2(-600,y),Vector2(1500,y),grid,0.7)
	# A navigable boundary between the two sea provinces.
	draw_dashed_line(Vector2(0,202),Vector2(760,202),Color("#83a3a4"),1.0,5)
	if Atlas.SEAS.has(selected):
		var y := 0 if selected == "norte" else 202
		draw_rect(Rect2(0,y,760,202 if y == 0 else 278),Color(0.7,0.85,0.8,0.13))
	lettering("M A R   B O R E A L",Vector2(396,54),16,Color("#abc3bd"))
	lettering("M A R   D E   L A S   V E L A S",Vector2(274,392),16,Color("#abc3bd"))
	for id: String in contours:
		var poly: PackedVector2Array = contours[id]
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, Color("#648183"), 8.0, true)
	for id: String in contours:
		var p: Array = Atlas.LAND[id]
		var poly: PackedVector2Array = contours[id]
		var tint := Color(terrain_colors[p[3]] if relief else Atlas.COUNTRIES[p[1]].color)
		draw_colored_polygon(poly, tint.lightened(0.20) if id == selected else tint)
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, INK, 1.8, true)
		var pos: Vector2 = p[4]
		var capital: bool = Atlas.COUNTRIES[p[1]].seat == id
		draw_circle(pos - Vector2(0,7), 4.6 if capital else 2.5, INK, true, -1, true)
		if capital:
			draw_circle(pos - Vector2(0,7), 2.0, LIGHT)
		lettering(p[0],pos + Vector2(0,12),13,Color("#172a2a"))
	if contours.has(selected):
		var outline: PackedVector2Array = contours[selected].duplicate()
		outline.append(outline[0])
		draw_polyline(outline,LIGHT,3.2,true)
	# Compass rose in the lower-left water.
	var c := Vector2(88,371)
	draw_arc(c,17,0,TAU,48,Color("#829d9b"),1.0,true)
	draw_colored_polygon(PackedVector2Array([c+Vector2(0,-23),c+Vector2(5,5),c,c+Vector2(-5,5)]),LIGHT)
	draw_line(c,c+Vector2(0,22),LIGHT,1)
	draw_line(c+Vector2(-21,0),c+Vector2(21,0),Color("#829d9b"),1)
	lettering("N",c-Vector2(0,29),12,LIGHT)
