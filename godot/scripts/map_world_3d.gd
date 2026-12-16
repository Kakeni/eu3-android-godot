class_name MapWorld3D
extends Node3D
## Propiedades 3D estaticas y semi-estaticas sobre el Mapa 3D usando MultiMeshInstance3D:
## ciudades/fortalezas, capitales, puertos, bosques ligeros con visibility_range y sellos 3D de CoTs.

var _map: Node3D
var forts_mm: MultiMeshInstance3D
var capitals_mm: MultiMeshInstance3D
var ports_mm: MultiMeshInstance3D
var forests_root: Node3D
var forest_chunks: Array[MultiMeshInstance3D] = []
var world_wrap_left: Node3D
var world_wrap_right: Node3D
var cot_root: Node3D
var cot_meshes: Dictionary = {}   # cot_pid -> MeshInstance3D

# Anclas en pixeles del mapa, compartidas con la capa de simbolos.
const CITY_OFFSET := Vector2(7.5, -1.5)
var capital_ids: Dictionary = {}
var city_roofs: Dictionary = {}
var port_positions: Dictionary = {}
signal landmarks_changed

var _forest_points: Array = []    # [[x, y, pid, kind, scale, rot], ...]
var _cot_mesh_res: Mesh
var _dirty: bool = true
var _time: float = 0.0

var fort_instance_count: int = 0
var capital_instance_count: int = 0
var port_instance_count: int = 0
var tree_instance_count: int = 0


func setup(map_node: Node3D) -> void:
	_map = map_node
	_load_forest_points()

	forts_mm = _make_mm_node("FortsMM", "res://assets/models3d/city_fort.tres", 420.0)
	capitals_mm = _make_mm_node("CapitalsMM", "res://assets/models3d/city_capital.tres", 480.0)
	ports_mm = _make_mm_node("PortsMM", "res://assets/models3d/port_harbor.tres", 340.0)

	forests_root = Node3D.new()
	forests_root.name = "Forests"
	add_child(forests_root)
	var ww: float = float(_map.world_width)
	var wh: float = float(_map.world_height)
	var full_aabb := AABB(Vector3(-4.0, -4.0, -4.0), Vector3(ww + 8.0, 28.0, wh + 8.0))
	var tree_mesh: Mesh = load("res://assets/models3d/tree_cluster.tres")
	for i in 8:
		var fmm := MultiMeshInstance3D.new()
		fmm.name = "ForestChunk_%d" % i
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = tree_mesh
		fmm.multimesh = mm
		fmm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fmm.visibility_range_end = 210.0
		var strip_width: float = ww / 8.0
		fmm.custom_aabb = AABB(Vector3(i * strip_width - 2.0, -2.0, -2.0), Vector3(strip_width + 4.0, 12.0, wh + 4.0))
		fmm.extra_cull_margin = 4.0
		forests_root.add_child(fmm)
		forest_chunks.append(fmm)

	world_wrap_left = Node3D.new()
	world_wrap_left.name = "WorldWrapLeft"
	world_wrap_left.position = Vector3(-ww, 0.0, 0.0)
	add_child(world_wrap_left)
	world_wrap_right = Node3D.new()
	world_wrap_right.name = "WorldWrapRight"
	world_wrap_right.position = Vector3(ww, 0.0, 0.0)
	add_child(world_wrap_right)
	for side_root in [world_wrap_left, world_wrap_right]:
		for src_mm in [forts_mm, capitals_mm, ports_mm]:
			_add_wrap_mm(side_root, src_mm, full_aabb)
		for fmm_src in forest_chunks:
			_add_wrap_mm(side_root, fmm_src, fmm_src.custom_aabb)

	cot_root = Node3D.new()
	cot_root.name = "CoTSeals3D"
	add_child(cot_root)
	_cot_mesh_res = load("res://assets/models3d/cot_seal.tres")

	GameState.game_started.connect(func(_t): mark_dirty())
	GameState.discovery_changed.connect(func(_t, _p): mark_dirty())
	GameState.state_loaded.connect(mark_dirty)
	GameState.returned_to_select.connect(mark_dirty)
	GameState.scenario_date_changed.connect(func(_y: int, _m: int, _d: int): mark_dirty())
	GameState.trade_changed.connect(mark_dirty)
	GameState.colony_completed.connect(func(_p, _t): mark_dirty())
	GameState.full_map_toggled.connect(func(_e: bool): mark_dirty())
	rebuild_all()


func _add_wrap_mm(parent_root: Node3D, src: MultiMeshInstance3D, bounds: AABB) -> void:
	var c := MultiMeshInstance3D.new()
	c.name = src.name + "_Wrap"
	c.multimesh = src.multimesh
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.visibility_range_end = src.visibility_range_end
	c.custom_aabb = bounds
	c.extra_cull_margin = src.extra_cull_margin
	parent_root.add_child(c)


func _make_mm_node(node_name: String, mesh_path: String, vis_end: float) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = load(mesh_path)
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	var ww: float = float(_map.world_width) if _map != null else 561.6
	var wh: float = float(_map.world_height) if _map != null else 216.0
	mmi.custom_aabb = AABB(Vector3(-4.0, -4.0, -4.0), Vector3(ww + 8.0, 28.0, wh + 8.0))
	mmi.extra_cull_margin = 64.0
	add_child(mmi)
	return mmi


func _load_forest_points() -> void:
	var path := "res://data/forest_points.json"
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Array:
		_forest_points = data


func mark_dirty() -> void:
	_dirty = true


func _is_visible_pid(pid: int) -> bool:
	return GameState.is_visually_discovered(GameState.player_tag, pid)


func _process(delta: float) -> void:
	if _dirty:
		rebuild_all()
	_time += delta
	var cam := get_viewport().get_camera_3d()
	var ref_wx: float = cam.global_position.x if cam != null else (_map.world_width * 0.5)
	# Rotacion y flotacion suave de los sellos dorados 3D de Centros de Comercio
	for pid_v in cot_meshes:
		var mi: MeshInstance3D = cot_meshes[pid_v]
		if is_instance_valid(mi):
			mi.rotation.y = _time * 1.15 + float(int(pid_v) % 13) * 0.4
			var base_y := float(mi.get_meta("base_y", 1.2))
			mi.position.y = base_y + sin(_time * 2.4 + float(int(pid_v) % 7)) * 0.10
			mi.position.x = _map.nearest_wrapped_world_x(float(mi.get_meta("base_wx", mi.position.x)), ref_wx)


func rebuild_all() -> void:
	_dirty = false
	if _map == null:
		return

	# Conjunto de capitales activas
	capital_ids.clear()
	city_roofs.clear()
	port_positions.clear()
	for tag_v in GameState.countries:
		var c: Dictionary = GameState.countries[tag_v]
		if (c.get("provinces", []) as Array).is_empty():
			continue
		var cap := int(c.get("capital", -1))
		if cap > 0:
			capital_ids[cap] = true

	var cap_xforms: Array[Transform3D] = []
	var fort_xforms: Array[Transform3D] = []
	var port_xforms: Array[Transform3D] = []

	for pid_v in GameData.provinces:
		var pid := int(pid_v)
		var p: Dictionary = GameData.provinces[pid]
		if str(p.get("type", "")) != "land":
			continue
		if not _is_visible_pid(pid):
			continue
		var st: Dictionary = GameState.provinces.get(pid, p.get("state", {}))
		var own := str(st.get("owner", ""))
		var flvl := int(st.get("fort_level", 0))
		var is_cap: bool = capital_ids.has(pid)

		if is_cap or (own != "" and flvl >= 1):
			var center: Vector2 = GameData.province_centroid(pid)
			var cpx: Vector2 = center + CITY_OFFSET
			# No colocar castillos en el agua en islas y provincias costeras.
			if GameData.province_at(int(cpx.x), int(cpx.y)) != pid:
				cpx = center - CITY_OFFSET
				if GameData.province_at(int(cpx.x), int(cpx.y)) != pid:
					cpx = center
			var wpos: Vector3 = _map.px_to_world3d(cpx, -0.07)
			var yaw := float((pid * 47) % 360) * PI / 180.0
			var sc: float = 0.57 if is_cap else (0.35 + minf(float(flvl) * 0.045, 0.14))
			city_roofs[pid] = Vector3(cpx.x, cpx.y, sc * (1.36 if is_cap else 0.96) - 0.07)
			var xf := Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * sc), wpos)
			if is_cap:
				cap_xforms.append(xf)
			else:
				fort_xforms.append(xf)

		if bool(p.get("is_coastal", false)) and own != "" and p.get("port_pos") is Array:
			var ppx: Vector2 = GameData.province_port_pos(pid)
			port_positions[pid] = ppx
			var sea_nbs := GameData.get_sea_neighbors(pid)
			var yaw_p := 0.0
			if not sea_nbs.is_empty():
				var sc_px := GameData.province_centroid(sea_nbs[0])
				var dir: Vector2 = GameData.wrapped_delta_px(ppx, sc_px)
				if dir.length_squared() > 1.0:
					yaw_p = atan2(dir.x, dir.y)
			var pwpos: Vector3 = _map.px_to_world3d(ppx, -0.04)
			pwpos.y = maxf(pwpos.y, -0.04)
			port_xforms.append(Transform3D(Basis.from_euler(Vector3(0.0, yaw_p, 0.0)).scaled(Vector3.ONE * 0.54), pwpos))

	_fill_multimesh(capitals_mm.multimesh, cap_xforms)
	_fill_multimesh(forts_mm.multimesh, fort_xforms)
	_fill_multimesh(ports_mm.multimesh, port_xforms)
	capital_instance_count = cap_xforms.size()
	fort_instance_count = fort_xforms.size()
	port_instance_count = port_xforms.size()
	landmarks_changed.emit()

	# Bosques en 8 chunks regionales (por franja X) para frustum + visibility_range culling
	var buckets: Array = []
	var col_buckets: Array = []
	for _i in 8:
		buckets.append([])
		col_buckets.append([])
	var mw := float(GameData.map_width)
	var total_trees := 0
	for pt in _forest_points:
		var px_x := float(pt[0])
		var px_y := float(pt[1])
		var pid := int(pt[2])
		if not _is_visible_pid(pid):
			continue
		var kind := int(pt[3])
		var sc: float = float(pt[4]) * 0.78
		var rot := float(pt[5])
		var wpos: Vector3 = _map.px_to_world3d(Vector2(px_x, px_y), -0.06)
		if wpos.y <= 0.02:
			continue
		var bidx := clampi(int(px_x / mw * 8.0), 0, 7)
		var xf := Transform3D(Basis.from_euler(Vector3(0.0, rot, 0.0)).scaled(Vector3.ONE * sc), wpos)
		(buckets[bidx] as Array).append(xf)
		var col: Color = Color("3f5729") if kind == 0 else (Color("526b34") if kind == 2 else Color("49612f"))
		(col_buckets[bidx] as Array).append(col)
		total_trees += 1

	for i in 8:
		var arr: Array = buckets[i]
		var carr: Array = col_buckets[i]
		var mm: MultiMesh = forest_chunks[i].multimesh
		mm.instance_count = arr.size()
		for j in arr.size():
			mm.set_instance_transform(j, arr[j])
			mm.set_instance_color(j, carr[j])
	tree_instance_count = total_trees

	# Sellos 3D dorados de Centros de Comercio (CoTs) descubiertos
	for old_pid in cot_meshes.keys():
		if not GameState.cots.has(old_pid) or not _is_visible_pid(int(old_pid)):
			var om: MeshInstance3D = cot_meshes[old_pid]
			if is_instance_valid(om):
				om.queue_free()
			cot_meshes.erase(old_pid)

	for cid_v in GameState.cots:
		var cid := int(cid_v)
		if not _is_visible_pid(cid):
			continue
		if not cot_meshes.has(cid):
			var mi := MeshInstance3D.new()
			mi.name = "CoT_%d" % cid
			mi.mesh = _cot_mesh_res
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cpos_px := GameData.province_centroid(cid) + Vector2(-9.5, -8.5)
			var wpos: Vector3 = _map.px_to_world3d(cpos_px, 1.05)
			mi.position = wpos
			mi.scale = Vector3.ONE * 0.72
			mi.extra_cull_margin = 24.0
			mi.set_meta("base_y", wpos.y)
			mi.set_meta("base_wx", wpos.x)
			cot_root.add_child(mi)
			cot_meshes[cid] = mi


func _fill_multimesh(mm: MultiMesh, xforms: Array[Transform3D]) -> void:
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])


func get_cot_3d_count() -> int:
	return cot_meshes.size()
