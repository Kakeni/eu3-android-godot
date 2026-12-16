extends Node3D
## Mapa 3D Remastered: malla por chunks con relieve real, normales HD, agua animada, rios,
## fronteras suaves, Terra Incognita pergamino y raycast 3D exacto sobre el heightfield.

enum MapMode { POLITICAL, RELIGIOUS, DIPLOMATIC, TRADE, TERRAIN }

const WORLD_SCALE := 0.1
const WATER_Y := -0.14
const POLAR_FADE_PX := 160.0
const HEIGHT_SCALE := 5.0
const CHUNKS_X := 8
const CHUNKS_Z := 4
const LAND_SUB_X := 88
const LAND_SUB_Z := 66
const SEA_SUB_X := 4
const SEA_SUB_Z := 4

const UNOWNED_COLOR := Color8(170, 170, 170)
const WASTE_COLOR := Color8(70, 70, 70)

# Paleta solo para la cartografia, independiente de uniformes y escudos.
const POLITICAL_COLORS := {
	"SCO": Color("b89c3c"), "CAS": Color("b89c3c"), "ENG": Color("b44339"),
	"FRA": Color("2d3d96"), "ARA": Color("b26b62"), "POR": Color("3c6e44"),
	"POL": Color("b6686c"), "TUR": Color("789a68"),
}
var _owner_ids: Dictionary = {"": 0}
var _last_owner: Dictionary = {}
var map_mode: int = MapMode.POLITICAL
var world_width: float = 561.6
var world_height: float = 216.0

var lut_image: Image
var lut_texture: ImageTexture
var occ_image: Image
var occ_texture: ImageTexture
var ti_image: Image
var ti_texture: ImageTexture
var winter_image: Image
var winter_texture: ImageTexture
var _last_winter_month: int = -1
var current_winter_factor: float = 0.0

var heightmap_image: Image
var height_bytes: PackedByteArray = PackedByteArray()
var hm_width: int = 0
var hm_height: int = 0

var terrain_mat: ShaderMaterial
var water_mat: ShaderMaterial
var ocean_mat: ShaderMaterial
var terrain_chunks_root: Node3D
var terrain_wrap_left: Node3D
var terrain_wrap_right: Node3D
var water_mesh_node: MeshInstance3D
var water_wrap_left: MeshInstance3D
var water_wrap_right: MeshInstance3D
var country_labels: Node3D
var world_3d: MapWorld3D
var units_3d: Units3D

var assets_loaded_ok: bool = false
var chunk_count: int = 0


func _ready() -> void:
	var w := GameData.map_width
	var h := GameData.map_height
	world_width = float(w) * WORLD_SCALE
	world_height = float(h) * WORLD_SCALE

	var id_img := Image.create_from_data(w, h, false, Image.FORMAT_RG8, GameData.id_bytes)
	var id_tex := ImageTexture.create_from_image(id_img)

	lut_image = Image.create(256, 8, false, Image.FORMAT_RGBA8)
	lut_image.fill(Color(0, 0, 0, 0))
	occ_image = Image.create(256, 8, false, Image.FORMAT_RGBA8)
	occ_image.fill(Color(0, 0, 0, 0))
	ti_image = Image.create(256, 8, false, Image.FORMAT_RGBA8)
	ti_image.fill(Color(1, 1, 1, 1))
	winter_image = Image.create(256, 8, false, Image.FORMAT_RGBA8)
	winter_image.fill(Color(0, 0, 0, 1))
	for id in GameData.provinces:
		_write_lut(id)
		_write_occ(id)
	lut_texture = ImageTexture.create_from_image(lut_image)
	occ_texture = ImageTexture.create_from_image(occ_image)
	ti_texture = ImageTexture.create_from_image(ti_image)
	winter_texture = ImageTexture.create_from_image(winter_image)

	# Cargar texturas 3D Remastered desde res://assets/map3d/
	var hm_tex := _load_tex("res://assets/map3d/heightmap.png")
	var nm_tex := _load_tex("res://assets/map3d/normalmap.png")
	var cm_tex := _load_tex("res://assets/map3d/colormap.png")
	var wd_tex := _load_tex("res://assets/map3d/water_depth.png")
	var rv_tex := _load_tex("res://assets/map3d/rivers_mask.png")
	var wn_tex := _load_tex("res://assets/map3d/water_normal.png")
	var pt_tex := _load_tex("res://assets/map3d/parchment_tile.png")
	assets_loaded_ok = (hm_tex != null and nm_tex != null and cm_tex != null
			and wd_tex != null and rv_tex != null and wn_tex != null and pt_tex != null)

	if hm_tex != null:
		heightmap_image = hm_tex.get_image()
		if heightmap_image != null:
			if heightmap_image.is_compressed():
				heightmap_image.decompress()
			if heightmap_image.get_format() != Image.FORMAT_L8:
				heightmap_image.convert(Image.FORMAT_L8)
			hm_width = heightmap_image.get_width()
			hm_height = heightmap_image.get_height()
			height_bytes = heightmap_image.get_data()

	# Configurar ShaderMaterial de terreno 3D
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/map3d_terrain.gdshader")
	terrain_mat.set_shader_parameter("id_map", id_tex)
	terrain_mat.set_shader_parameter("lut", lut_texture)
	terrain_mat.set_shader_parameter("occ_lut", occ_texture)
	terrain_mat.set_shader_parameter("ti_lut", ti_texture)
	terrain_mat.set_shader_parameter("winter_lut", winter_texture)
	terrain_mat.set_shader_parameter("winter_factor", 0.0)
	terrain_mat.set_shader_parameter("heightmap", hm_tex)
	terrain_mat.set_shader_parameter("water_depth", wd_tex)
	terrain_mat.set_shader_parameter("normalmap", nm_tex)
	terrain_mat.set_shader_parameter("colormap", cm_tex)
	terrain_mat.set_shader_parameter("rivers_mask", rv_tex)
	terrain_mat.set_shader_parameter("parchment_tile", pt_tex)
	terrain_mat.set_shader_parameter("map_size", Vector2(w, h))
	terrain_mat.set_shader_parameter("polar_fade_px", POLAR_FADE_PX)
	terrain_mat.set_shader_parameter("selected_id", -1)
	terrain_mat.set_shader_parameter("zoom_detail", 0.35)

	# Configurar ShaderMaterial de oceano 3D
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/map3d_water.gdshader")
	water_mat.set_shader_parameter("id_map", id_tex)
	water_mat.set_shader_parameter("water_depth", wd_tex)
	water_mat.set_shader_parameter("water_normal", wn_tex)
	water_mat.set_shader_parameter("parchment_tile", pt_tex)
	water_mat.set_shader_parameter("map_size", Vector2(w, h))
	water_mat.set_shader_parameter("selected_id", -1)
	water_mat.set_shader_parameter("zoom_detail", 0.35)

	_build_water_mesh()
	_build_terrain_chunks()
	_setup_country_labels()
	_setup_world_and_units_3d()

	GameState.province_controller_changed.connect(_on_controller_changed)
	GameState.game_started.connect(_on_game_started)
	GameState.discovery_changed.connect(_on_discovery_changed)
	GameState.state_loaded.connect(refresh_all_visuals)
	GameState.returned_to_select.connect(refresh_all_visuals)
	GameState.scenario_date_changed.connect(func(_y: int, _m: int, _d: int): refresh_all_visuals())
	GameState.full_map_toggled.connect(func(_enabled: bool): refresh_all_visuals())
	GameState.colony_completed.connect(_on_colony_completed)
	GameClock.day_passed.connect(func(_y, m, _d): _update_winter_season(m))
	_update_winter_season(GameClock.month)
	GameState.diplomacy_changed.connect(func():
		if map_mode == MapMode.DIPLOMATIC:
			refresh_all_owners()
	)
	GameState.wars_changed.connect(func():
		if map_mode == MapMode.DIPLOMATIC:
			refresh_all_owners()
	)
	GameState.internal_changed.connect(func():
		if map_mode == MapMode.RELIGIOUS:
			refresh_all_owners()
	)
	GameState.trade_changed.connect(func():
		if map_mode == MapMode.TRADE:
			refresh_all_owners()
	)


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			return t
	return null


func _build_water_mesh() -> void:
	water_mesh_node = MeshInstance3D.new()
	water_mesh_node.name = "WaterMesh"
	var st_mesh := ArrayMesh.new()
	# Cada copia comparte solo la arista con su vecina. Limitar tambien el
	# tamano de los triangulos del agua para la interpolacion en GLES3.
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for z in range(CHUNKS_Z + 1):
		for x in range(CHUNKS_X + 1):
			var uv := Vector2(float(x) / CHUNKS_X, float(z) / CHUNKS_Z)
			verts.append(Vector3(uv.x * world_width, WATER_Y, uv.y * world_height))
			norms.append(Vector3.UP)
			uvs.append(uv)
			if x > 0 and z > 0:
				var c := verts.size() - 1
				var a := c - CHUNKS_X - 2
				idx.append_array(PackedInt32Array([a, a + 1, c, a, c, c - 1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	st_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	water_mesh_node.mesh = st_mesh
	water_mesh_node.material_override = water_mat
	water_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var water_aabb := AABB(Vector3(-4.0, -4.0, -4.0), Vector3(world_width + 8.0, 12.0, world_height + 8.0))
	water_mesh_node.custom_aabb = water_aabb
	water_mesh_node.extra_cull_margin = 96.0
	add_child(water_mesh_node)

	water_wrap_left = MeshInstance3D.new()
	water_wrap_left.name = "WaterWrapLeft"
	water_wrap_left.mesh = st_mesh
	water_wrap_left.material_override = water_mat
	water_wrap_left.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_wrap_left.position = Vector3(-world_width, 0.0, 0.0)
	water_wrap_left.custom_aabb = water_aabb
	water_wrap_left.extra_cull_margin = 96.0
	add_child(water_wrap_left)

	water_wrap_right = MeshInstance3D.new()
	water_wrap_right.name = "WaterWrapRight"
	water_wrap_right.mesh = st_mesh
	water_wrap_right.material_override = water_mat
	water_wrap_right.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_wrap_right.position = Vector3(world_width, 0.0, 0.0)
	water_wrap_right.custom_aabb = water_aabb
	water_wrap_right.extra_cull_margin = 96.0
	add_child(water_wrap_right)
	_build_ocean_skirt(st_mesh)


func _build_ocean_skirt(tile: Mesh) -> void:
	# Misma superficie y ondas, sin extender IDs, costas ni seleccion fuera del mapa.
	var deep := Image.create(1, 1, false, Image.FORMAT_RGB8)
	deep.fill(Color.BLACK)
	var neutral := ImageTexture.create_from_image(deep)
	ocean_mat = water_mat.duplicate() as ShaderMaterial
	ocean_mat.set_shader_parameter("id_map", neutral)
	ocean_mat.set_shader_parameter("water_depth", neutral)
	ocean_mat.set_shader_parameter("map_size", Vector2.ONE)
	var ocean := MultiMesh.new()
	ocean.transform_format = MultiMesh.TRANSFORM_3D
	ocean.mesh = tile
	ocean.instance_count = 5 * 5 - 3
	var index := 0
	for z in range(-2, 3):
		for x in range(-2, 3):
			if z == 0 and absi(x) <= 1:
				continue
			ocean.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x * world_width, 0.0, z * world_height)))
			index += 1
	var skirt := MultiMeshInstance3D.new()
	skirt.name = "OceanSkirt"
	skirt.multimesh = ocean
	skirt.material_override = ocean_mat
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skirt)


func _chunk_has_land(u0: float, v0: float, u1: float, v1: float) -> bool:
	if height_bytes.is_empty():
		return true
	var x0 := maxi(0, int(floor(u0 * float(hm_width))) - 3)
	var x1 := mini(hm_width - 1, int(ceil(u1 * float(hm_width))) + 3)
	var y0 := maxi(0, int(floor(v0 * float(hm_height))) - 3)
	var y1 := mini(hm_height - 1, int(ceil(v1 * float(hm_height))) + 3)
	for y in range(y0, y1 + 1, 2):
		var row := y * hm_width
		for x in range(x0, x1 + 1, 2):
			if height_bytes[row + x] > 0:
				return true
	return false


func _valid_triangle(a: Vector3, b: Vector3, c: Vector3) -> bool:
	# Usar las coordenadas sin envolver. Ningun indice debe saltar a otra copia.
	var limit_sq: float = (world_width * 0.4) ** 2
	return a.distance_squared_to(b) <= limit_sq and b.distance_squared_to(c) <= limit_sq and c.distance_squared_to(a) <= limit_sq


func _build_terrain_chunks() -> void:
	terrain_chunks_root = Node3D.new()
	terrain_chunks_root.name = "TerrainChunks"
	add_child(terrain_chunks_root)
	terrain_wrap_left = Node3D.new()
	terrain_wrap_left.name = "TerrainWrapLeft"
	terrain_wrap_left.position = Vector3(-world_width, 0.0, 0.0)
	add_child(terrain_wrap_left)
	terrain_wrap_right = Node3D.new()
	terrain_wrap_right.name = "TerrainWrapRight"
	terrain_wrap_right.position = Vector3(world_width, 0.0, 0.0)
	add_child(terrain_wrap_right)
	chunk_count = 0
	var cw := world_width / float(CHUNKS_X)
	var ch := world_height / float(CHUNKS_Z)

	for cz in CHUNKS_Z:
		var v0 := float(cz) / float(CHUNKS_Z)
		var v1 := float(cz + 1) / float(CHUNKS_Z)
		# Una fila exterior sin provincias extiende el pergamino sobre el faldon.
		var north_rows := 1 if cz == 0 else 0
		var south_rows := 1 if cz == CHUNKS_Z - 1 else 0
		var polar_v := POLAR_FADE_PX / float(GameData.map_height)
		for cx in CHUNKS_X:
			var u0 := float(cx) / float(CHUNKS_X)
			var u1 := float(cx + 1) / float(CHUNKS_X)
			var has_land := _chunk_has_land(u0, v0, u1, v1)
			var sx := LAND_SUB_X if has_land else SEA_SUB_X
			var sz := LAND_SUB_Z if has_land else SEA_SUB_Z

			var cols := sx + 1
			var rows := sz + 1 + north_rows + south_rows
			var vcount := cols * rows
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var uvs := PackedVector2Array()
			verts.resize(vcount)
			norms.resize(vcount)
			uvs.resize(vcount)

			var vi := 0
			for iz in rows:
				var tz := float(iz - north_rows) / float(sz)
				var v := lerpf(v0, v1, tz)
				if tz < 0.0:
					v = -polar_v
				elif tz > 1.0:
					v = 1.0 + polar_v
				var wz := v * world_height
				for ix in cols:
					var tx := float(ix) / float(sx)
					var u := lerpf(u0, u1, tx)
					var wx := u * world_width
					var wy := get_terrain_height(Vector2(u, v)) if v >= 0.0 and v <= 1.0 else 0.0
					verts[vi] = Vector3(wx, wy, wz)
					norms[vi] = Vector3.UP
					uvs[vi] = Vector2(u, v)
					vi += 1

			var indices := PackedInt32Array()
			indices.resize(sx * (rows - 1) * 6)
			var ii := 0
			for iz in range(rows - 1):
				var r0 := iz * cols
				var r1 := (iz + 1) * cols
				for ix in sx:
					var a := r0 + ix
					var b := a + 1
					var c := r1 + ix + 1
					var d := r1 + ix
					if _valid_triangle(verts[a], verts[b], verts[c]):
						indices[ii] = a
						indices[ii + 1] = b
						indices[ii + 2] = c
						ii += 3
					if _valid_triangle(verts[a], verts[c], verts[d]):
						indices[ii] = a
						indices[ii + 1] = c
						indices[ii + 2] = d
						ii += 3
			indices.resize(ii)
			if ii == 0:
				continue

			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_INDEX] = indices

			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var z_start := float(cz) * ch - north_rows * POLAR_FADE_PX * WORLD_SCALE
			var z_span := ch + (north_rows + south_rows) * POLAR_FADE_PX * WORLD_SCALE
			var chunk_aabb := AABB(Vector3(float(cx) * cw - 2.0, -2.0, z_start - 2.0), Vector3(cw + 4.0, HEIGHT_SCALE + 14.0, z_span + 4.0))
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = mesh
			mi.material_override = terrain_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = chunk_aabb
			mi.extra_cull_margin = 64.0
			terrain_chunks_root.add_child(mi)

			var mi_l := MeshInstance3D.new()
			mi_l.name = "ChunkL_%d_%d" % [cx, cz]
			mi_l.mesh = mesh
			mi_l.material_override = terrain_mat
			mi_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi_l.custom_aabb = chunk_aabb
			mi_l.extra_cull_margin = 64.0
			terrain_wrap_left.add_child(mi_l)

			var mi_r := MeshInstance3D.new()
			mi_r.name = "ChunkR_%d_%d" % [cx, cz]
			mi_r.mesh = mesh
			mi_r.material_override = terrain_mat
			mi_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi_r.custom_aabb = chunk_aabb
			mi_r.extra_cull_margin = 64.0
			terrain_wrap_right.add_child(mi_r)
			chunk_count += 1


func _setup_country_labels() -> void:
	var script_res = load("res://scripts/country_labels_3d.gd")
	if script_res != null:
		country_labels = Node3D.new()
		country_labels.name = "CountryLabels"
		country_labels.set_script(script_res)
		add_child(country_labels)
		country_labels.setup(self)


func _setup_world_and_units_3d() -> void:
	world_3d = MapWorld3D.new()
	world_3d.name = "MapWorld3D"
	add_child(world_3d)
	world_3d.setup(self)

	units_3d = Units3D.new()
	units_3d.name = "Units3D"
	add_child(units_3d)
	units_3d.setup(self)


# --- Conversion de coordenadas y consulta exacta de altura del terreno 3D ---

func get_terrain_height(uv: Vector2) -> float:
	if height_bytes.is_empty() or hm_width <= 1 or hm_height <= 1:
		return 0.0
	var u_wrap := fposmod(uv.x, 1.0)
	var fx := u_wrap * float(hm_width - 1)
	var fy := clampf(uv.y, 0.0, 1.0) * float(hm_height - 1)
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var x1 := mini(x0 + 1, hm_width - 1)
	var y1 := mini(y0 + 1, hm_height - 1)
	var tx := fx - float(x0)
	var ty := fy - float(y0)

	var r0 := y0 * hm_width
	var r1 := y1 * hm_width
	var h00 := float(height_bytes[r0 + x0])
	var h10 := float(height_bytes[r0 + x1])
	var h01 := float(height_bytes[r1 + x0])
	var h11 := float(height_bytes[r1 + x1])
	var top := lerpf(h00, h10, tx)
	var bot := lerpf(h01, h11, tx)
	return (lerpf(top, bot, ty) / 255.0) * HEIGHT_SCALE


func get_terrain_height_world(wx: float, wz: float) -> float:
	return get_terrain_height(Vector2(wx / world_width, wz / world_height))


func get_terrain_height_px(px: Vector2) -> float:
	return get_terrain_height(Vector2(px.x / float(GameData.map_width), px.y / float(GameData.map_height)))


func px_to_world3d(px: Vector2, extra_y: float = 0.0) -> Vector3:
	var wx := px.x * WORLD_SCALE
	var wz := px.y * WORLD_SCALE
	var wy := get_terrain_height_px(px) + extra_y
	return Vector3(wx, wy, wz)


func nearest_wrapped_world_x(wx: float, ref_wx: float) -> float:
	if world_width <= 0.0:
		return wx
	var base := fposmod(wx, world_width)
	var best := base
	var best_d := absf(base - ref_wx)
	var left_x := base - world_width
	if absf(left_x - ref_wx) < best_d:
		best = left_x
		best_d = absf(left_x - ref_wx)
	var right_x := base + world_width
	if absf(right_x - ref_wx) < best_d:
		best = right_x
	return best


func px_to_world3d_near(px: Vector2, ref_wx: float, extra_y: float = 0.0) -> Vector3:
	var wpos := px_to_world3d(px, extra_y)
	wpos.x = nearest_wrapped_world_x(wpos.x, ref_wx)
	return wpos


func world3d_to_px(wpos: Vector3) -> Vector2:
	return Vector2(wpos.x / WORLD_SCALE, wpos.z / WORLD_SCALE)


func set_zoom_detail(t: float) -> void:
	var c := clampf(t, 0.0, 1.0)
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("zoom_detail", c)
	if water_mat != null:
		water_mat.set_shader_parameter("zoom_detail", c)
		ocean_mat.set_shader_parameter("zoom_detail", c)


# --- Raycast 3D preciso sobre el relieve desplazado (terreno + plano maritimo) ---

func raycast_map_px_unwrapped(cam: Camera3D, screen_pos: Vector2) -> Vector2:
	if cam == null:
		return Vector2(-1.0, -1.0)
	var ro := cam.project_ray_origin(screen_pos)
	var rd := cam.project_ray_normal(screen_pos)
	if rd.y >= -0.0005:
		return Vector2(-1.0, -1.0)

	var t_bot := (WATER_Y - ro.y) / rd.y
	if t_bot <= 0.0:
		return Vector2(-1.0, -1.0)
	var t_top := maxf(0.0, (HEIGHT_SCALE + 0.25 - ro.y) / rd.y)
	if t_top > t_bot:
		t_top = 0.0

	var sea_hit := ro + rd * t_bot
	var sea_px := world3d_to_px(sea_hit)
	var sea_id := pick(sea_px)
	var visible_sea: bool = GameData.provinces.get(sea_id, {}).get("type", "") == "sea" and GameState.is_visually_discovered(GameState.player_tag, sea_id)
	var steps := 44
	var dt := (t_bot - t_top) / float(steps)
	var prev_t := t_top
	for i in range(1, steps + 1):
		var cur_t := t_top + dt * float(i)
		var pt := ro + rd * cur_t
		if pt.z < 0.0 or pt.z > world_height:
			prev_t = cur_t
			continue
		var th := get_terrain_height_world(pt.x, pt.z)
		if pt.y <= th:
			var lo := prev_t
			var hi := cur_t
			for _b in 9:
				var mid := (lo + hi) * 0.5
				var mp := ro + rd * mid
				if mp.y <= get_terrain_height_world(mp.x, mp.z):
					hi = mid
				else:
					lo = mid
			var hit := ro + rd * hi
			var hit_px := world3d_to_px(hit)
			var hit_id := pick(hit_px)
			# El relieve costero puede interceptar el rayo por delante del mar
			# visible. Conservar la tierra visible, nunca priorizar TI sobre ese mar.
			if visible_sea and (hit_id <= 0 or not GameState.is_visually_discovered(GameState.player_tag, hit_id)):
				return sea_px
			if hit_id > 0 and GameData.provinces.has(hit_id) and str(GameData.provinces[hit_id].get("type", "")) != "sea":
				return hit_px
			# Si es Terra Incognita maritima, el pergamino si se dibuja en TerrainMesh
			if hit_id > 0 and not GameState.is_visually_discovered(GameState.player_tag, hit_id):
				return hit_px
			break
		prev_t = cur_t

	if sea_hit.z < 0.0 or sea_hit.z >= world_height:
		return Vector2(-1.0, -1.0)
	return sea_px


func raycast_map_px(cam: Camera3D, screen_pos: Vector2) -> Vector2:
	var raw := raycast_map_px_unwrapped(cam, screen_pos)
	if raw.y < 0.0:
		return Vector2(-1.0, -1.0)
	return GameData.wrap_px(raw)


func pick_screen(cam: Camera3D, screen_pos: Vector2) -> int:
	var px := raycast_map_px(cam, screen_pos)
	if px.x < 0.0:
		return 0
	return pick(px)


func pick(local: Vector2) -> int:
	return GameData.province_at(int(floor(local.x)), int(floor(local.y)))


func project_px_to_screen(cam: Camera3D, px: Vector2, extra_y: float = 0.0) -> Vector2:
	if cam == null:
		return Vector2(-9999.0, -9999.0)
	var wpos := px_to_world3d_near(px, cam.global_position.x, extra_y)
	if cam.is_position_behind(wpos):
		return Vector2(-9999.0, -9999.0)
	return cam.unproject_position(wpos)


# --- LUTs de modos de mapa, ocupacion, Terra Incognita y seleccion (compatibilidad 100% Fases 1-9) ---

func _write_winter_lut(id: int, owner: String) -> void:
	if _last_owner.get(id) == owner:
		return
	_last_owner[id] = owner
	if world_3d != null:
		world_3d.mark_dirty()
	var clim: String = GameData.get_province_climate(id)
	var sev := 0.0
	if clim == "severe_winter":
		sev = 1.0
	elif clim == "normal_winter":
		sev = 0.76
	elif clim == "mild_winter":
		sev = 0.42
	# R conserva el clima. GB identifica al dueno incluso con colores iguales.
	if not _owner_ids.has(owner):
		_owner_ids[owner] = _owner_ids.size()
	var code: int = _owner_ids[owner]
	winter_image.set_pixel(id % 256, id / 256, Color(sev, float(code & 255) / 255.0, float(code >> 8) / 255.0))


func _political_color(tag: String) -> Color:
	if POLITICAL_COLORS.has(tag):
		return POLITICAL_COLORS[tag]
	var rgb: Array = GameData.countries[tag]["color"]
	return Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))


func _update_winter_season(month: int) -> void:
	if month == _last_winter_month and terrain_mat != null:
		return
	_last_winter_month = month
	var wf := 0.0
	match month:
		11: wf = 0.48
		12: wf = 0.88
		1: wf = 1.00
		2: wf = 0.88
		3: wf = 0.42
		_: wf = 0.0
	current_winter_factor = wf
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("winter_factor", wf)


func get_winter_factor() -> float:
	return current_winter_factor


func _write_lut(id: int) -> void:
	var p: Dictionary = GameData.provinces[id]
	var st: Dictionary = GameState.provinces.get(id, p["state"])
	var c := Color(0, 0, 0, 0)
	match p["type"]:
		"sea":
			c = Color(0, 0, 0, 0.0)
		"wasteland":
			c = Color(WASTE_COLOR, 85.0 / 255.0)
		_:
			var own_tag: String = str(st.get("owner", ""))
			_write_winter_lut(id, own_tag)
			if map_mode == MapMode.TERRAIN:
				c = Color("8a924c")
			elif map_mode == MapMode.RELIGIOUS:
				var rel := str(st.get("religion", ""))
				var rel_d: Dictionary = GameData.internal_data.get("religions", {}).get(rel, {})
				if rel_d.has("color"):
					var rc: Array = rel_d["color"]
					c = Color8(int(rc[0]), int(rc[1]), int(rc[2]), 255)
				else:
					c = Color(UNOWNED_COLOR, 170.0 / 255.0)
			elif map_mode == MapMode.DIPLOMATIC:
				var ref_tag := GameState.player_tag
				if own_tag == "":
					c = Color(UNOWNED_COLOR, 170.0 / 255.0)
				elif ref_tag == "":
					c = Color8(140, 145, 155, 255)
				elif own_tag == ref_tag:
					c = Color8(48, 185, 72, 255)
				elif GameState.are_at_war(ref_tag, own_tag):
					c = Color8(215, 45, 45, 255)
				elif GameState.diplomacy_sys.is_senior_union_with(GameState, ref_tag, own_tag) or GameState.diplomacy_sys.is_senior_union_with(GameState, own_tag, ref_tag):
					c = Color8(72, 168, 248, 255)
				elif GameState.diplomacy_sys.are_allied(GameState, ref_tag, own_tag) or GameState.diplomacy_sys.get_overlord(GameState, own_tag) == ref_tag or GameState.diplomacy_sys.get_overlord(GameState, ref_tag) == own_tag:
					c = Color8(55, 130, 235, 255)
				elif GameState.diplomacy_sys.has_royal_marriage(GameState, ref_tag, own_tag):
					c = Color8(168, 122, 224, 255)
				elif GameState.diplomacy_sys.has_military_access(GameState, ref_tag, own_tag):
					c = Color8(95, 200, 215, 255)
				else:
					c = Color8(152, 152, 156, 255)
			elif map_mode == MapMode.TRADE:
				if GameState.cots.has(id):
					c = Color8(245, 198, 42, 255)
				else:
					var prov_cot_map: Dictionary = GameData.trade_data.get("province_cot", {})
					var cid: int = int(st.get("cot_id", prov_cot_map.get(str(id), -1)))
					if cid > 0 and GameState.cots.has(cid):
						var h := fmod(float((cid * 73) % 360) / 360.0, 1.0)
						c = Color.from_hsv(h, 0.55, 0.72, 1.0)
					else:
						c = Color(UNOWNED_COLOR, 170.0 / 255.0)
			elif own_tag != "" and GameData.countries.has(own_tag):
				c = _political_color(own_tag)
			else:
				c = Color(UNOWNED_COLOR, 170.0 / 255.0)
	lut_image.set_pixel(id % 256, id / 256, c)


func _write_occ(id: int) -> void:
	var p: Dictionary = GameData.provinces[id]
	var st: Dictionary = GameState.provinces.get(id, p["state"])
	var c := Color(0, 0, 0, 0)
	if p["type"] == "land":
		var own_tag := str(st.get("owner", ""))
		var ctl_tag := str(st.get("controller", own_tag))
		if own_tag != "" and ctl_tag != "" and ctl_tag != own_tag and GameData.countries.has(ctl_tag):
			c = _political_color(ctl_tag)
	occ_image.set_pixel(id % 256, id / 256, c)


func _write_ti(id: int) -> void:
	var vis := GameState.is_visually_discovered(GameState.player_tag, id)
	ti_image.set_pixel(id % 256, id / 256, Color(1, 1, 1, 1) if vis else Color(0, 0, 0, 0))


func _mark_labels_dirty() -> void:
	if country_labels != null and country_labels.has_method("mark_dirty"):
		country_labels.mark_dirty()


func _on_game_started(_tag: String) -> void:
	refresh_all_ti()
	_mark_labels_dirty()
	ensure_3d_persistence()


func _on_discovery_changed(tag: String, pid: int) -> void:
	if tag == GameState.player_tag:
		_write_ti(pid)
		ti_texture.update(ti_image)
		_mark_labels_dirty()


func _on_colony_completed(pid: int, _tag: String) -> void:
	refresh_owner(pid)


func refresh_all_ti() -> void:
	for id in GameData.provinces:
		_write_ti(id)
	ti_texture.update(ti_image)


func set_map_mode(mode: int) -> void:
	map_mode = clampi(mode, MapMode.POLITICAL, MapMode.TERRAIN)
	var terrain_mode: float = 1.0 if map_mode == MapMode.TERRAIN else 0.0
	terrain_mat.set_shader_parameter("terrain_mode", terrain_mode)
	water_mat.set_shader_parameter("terrain_mode", terrain_mode)
	ocean_mat.set_shader_parameter("terrain_mode", terrain_mode)
	refresh_all_owners()
	ensure_3d_persistence()


func refresh_all_owners() -> void:
	for id in GameData.provinces:
		_write_lut(id)
	lut_texture.update(lut_image)
	winter_texture.update(winter_image)


func refresh_all_visuals() -> void:
	for id in GameData.provinces:
		_write_lut(id)
		_write_occ(id)
		_write_ti(id)
	lut_texture.update(lut_image)
	winter_texture.update(winter_image)
	occ_texture.update(occ_image)
	ti_texture.update(ti_image)
	_last_winter_month = -1
	_update_winter_season(GameClock.month)
	_mark_labels_dirty()
	ensure_3d_persistence()


func ensure_3d_persistence() -> void:
	visible = true
	for r_node in [terrain_chunks_root, terrain_wrap_left, terrain_wrap_right]:
		if r_node != null:
			r_node.visible = true
			for ch in r_node.get_children():
				var mi: MeshInstance3D = ch as MeshInstance3D
				if mi != null:
					mi.visible = true
					if mi.material_override == null and terrain_mat != null:
						mi.material_override = terrain_mat
					mi.extra_cull_margin = maxf(mi.extra_cull_margin, 64.0)
	for w_node in [water_mesh_node, water_wrap_left, water_wrap_right]:
		if w_node != null:
			w_node.visible = true
			if w_node.material_override == null and water_mat != null:
				w_node.material_override = water_mat
			w_node.extra_cull_margin = maxf(w_node.extra_cull_margin, 96.0)
	if world_3d != null:
		world_3d.visible = true
	if units_3d != null:
		units_3d.visible = true
	if country_labels != null:
		country_labels.visible = true


func _on_controller_changed(pid: int, _new_ctl: String) -> void:
	refresh_owner(pid)


func set_selected(id: int) -> void:
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("selected_id", id)
	if water_mat != null:
		water_mat.set_shader_parameter("selected_id", id)


func refresh_owner(id: int) -> void:
	_write_lut(id)
	_write_occ(id)
	lut_texture.update(lut_image)
	winter_texture.update(winter_image)
	occ_texture.update(occ_image)
	_mark_labels_dirty()
