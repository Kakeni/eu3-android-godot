class_name FleetModel3D
extends Node3D
## Navios historicos 3D diferenciados por tipo dominante (Bloque 3):
## - big_ship: Carraca / Galeon (casco alto con alcazar, portas de cañon, 3 mastiles, velas de lino crema y gallardetes).
## - galley: Galera mediterranea (casco bajo alargado, 14 remos visibles, espolon y velas latinas triangulares).
## - transport: Transporte / Coca mercante (casco ancho robusto, barriles de carga y 2 velas cuadradas).
## Incluye estela animada de espuma al navegar y descargas laterales de andanada en combate naval.

var fleet_id: int = -1
var owner_tag: String = ""
var ship_variant: String = "big_ship"

var hull_pivot: Node3D
var ship_mi: MeshInstance3D
var banner_mi: MeshInstance3D
var wake_ribbon_mi: MeshInstance3D
var wake_particles: CPUParticles3D
var broadside_fx: CPUParticles3D
var select_ring: MeshInstance3D

var _trim_mat: StandardMaterial3D
var _secondary_mat: StandardMaterial3D
var trim_primary_color: Color = Color(0.68, 0.58, 0.28)
var trim_secondary_color: Color = Color(0.84, 0.80, 0.72)
var _target_yaw: float = 0.0
var _anim_phase: float = 0.0
var _is_moving: bool = false
var _in_battle: bool = false

static var _carrack_mesh: Mesh
static var _galley_mesh: Mesh
static var _transport_mesh: Mesh
static var _banner_mesh: Mesh
static var _flag_shader: Shader
static var _ring_mesh: TorusMesh
static var _ring_mat: StandardMaterial3D
static var _wake_ribbon_mesh: ArrayMesh
static var _wake_ribbon_mat: StandardMaterial3D
static var _wake_drop_mesh: SphereMesh
static var _broadside_mesh: SphereMesh
static var _ship_mats_cache: Dictionary = {}


static func _build_wake_ribbon() -> ArrayMesh:
	# Estela en V suave de espuma detras de la popa (a ras del agua y = 0.05)
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_near := Color(0.88, 0.96, 0.99, 0.62)
	var c_far := Color(0.76, 0.90, 0.96, 0.0)
	for sx in [-1.0, 1.0]:
		var p0 := Vector3(sx * 0.16, 0.05, -0.82)
		var p1 := Vector3(sx * 0.34, 0.05, -0.88)
		var p2 := Vector3(sx * 0.95, 0.05, -2.25)
		var p3 := Vector3(sx * 0.56, 0.05, -2.25)
		st.set_normal(Vector3.UP)
		st.set_color(c_near); st.add_vertex(p0)
		st.set_color(c_near); st.add_vertex(p1)
		st.set_color(c_far); st.add_vertex(p2)
		st.set_color(c_near); st.add_vertex(p0)
		st.set_color(c_far); st.add_vertex(p2)
		st.set_color(c_far); st.add_vertex(p3)
	# Estela central tenue
	st.set_normal(Vector3.UP)
	st.set_color(Color(0.86, 0.95, 0.98, 0.45)); st.add_vertex(Vector3(-0.14, 0.045, -0.86))
	st.set_color(Color(0.86, 0.95, 0.98, 0.45)); st.add_vertex(Vector3(0.14, 0.045, -0.86))
	st.set_color(c_far); st.add_vertex(Vector3(0.30, 0.045, -2.00))
	st.set_color(Color(0.86, 0.95, 0.98, 0.45)); st.add_vertex(Vector3(-0.14, 0.045, -0.86))
	st.set_color(c_far); st.add_vertex(Vector3(0.30, 0.045, -2.00))
	st.set_color(c_far); st.add_vertex(Vector3(-0.30, 0.045, -2.00))
	var arr := st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


static func _ensure_shared() -> void:
	if _carrack_mesh == null:
		_carrack_mesh = load("res://assets/models3d/fleet_carrack.tres")
		_galley_mesh = load("res://assets/models3d/fleet_galley.tres")
		_transport_mesh = load("res://assets/models3d/fleet_transport.tres")
		_banner_mesh = load("res://assets/models3d/army_banner_flag.tres")
		_flag_shader = load("res://shaders/flag_wave.gdshader")

		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.80
		_ring_mesh.outer_radius = 1.00
		_ring_mesh.rings = 18
		_ring_mesh.ring_segments = 6
		_ring_mat = StandardMaterial3D.new()
		_ring_mat.albedo_color = Color(0.28, 0.92, 1.0)
		_ring_mat.emission_enabled = true
		_ring_mat.emission = Color(0.22, 0.85, 1.0)
		_ring_mat.emission_energy_multiplier = 1.5
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

		_wake_ribbon_mesh = _build_wake_ribbon()
		_wake_ribbon_mat = StandardMaterial3D.new()
		_wake_ribbon_mat.vertex_color_use_as_albedo = true
		_wake_ribbon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_wake_ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_wake_ribbon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		_wake_drop_mesh = SphereMesh.new()
		_wake_drop_mesh.radius = 0.11
		_wake_drop_mesh.height = 0.07
		_wake_drop_mesh.radial_segments = 5
		_wake_drop_mesh.rings = 3
		var wpm := StandardMaterial3D.new()
		wpm.albedo_color = Color(0.86, 0.95, 0.99, 0.56)
		wpm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wpm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_wake_drop_mesh.material = wpm

		_broadside_mesh = SphereMesh.new()
		_broadside_mesh.radius = 0.14
		_broadside_mesh.height = 0.28
		_broadside_mesh.radial_segments = 5
		_broadside_mesh.rings = 3
		var bsm := StandardMaterial3D.new()
		bsm.albedo_color = Color(1.0, 0.78, 0.30, 0.88)
		bsm.emission_enabled = true
		bsm.emission = Color(1.0, 0.58, 0.14)
		bsm.emission_energy_multiplier = 2.0
		bsm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bsm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_broadside_mesh.material = bsm


static func _tone_ship_rgb(rgb_arr: Array, fallback: Color) -> Color:
	if rgb_arr.size() < 3:
		return fallback
	var raw_c := Color8(int(rgb_arr[0]), int(rgb_arr[1]), int(rgb_arr[2]))
	var max_ch := maxf(raw_c.r, maxf(raw_c.g, raw_c.b))
	var tone := 0.84 if max_ch > 0.78 else 0.92
	return Color(raw_c.r * tone, raw_c.g * tone, raw_c.b * tone)


static func _get_cached_ship_mats(tag: String) -> Dictionary:
	if _ship_mats_cache.has(tag):
		return _ship_mats_cache[tag]
	var prof: Dictionary = GameData.get_country_profile(tag)
	var m_pri := StandardMaterial3D.new()
	m_pri.vertex_color_use_as_albedo = true
	m_pri.roughness = 0.68
	m_pri.metallic = 0.08
	m_pri.albedo_color = _tone_ship_rgb(prof.get("uniform_primary", []), Color(0.68, 0.58, 0.28))

	var m_sec := StandardMaterial3D.new()
	m_sec.vertex_color_use_as_albedo = true
	m_sec.roughness = 0.76
	m_sec.metallic = 0.05
	m_sec.albedo_color = _tone_ship_rgb(prof.get("uniform_secondary", []), Color(0.84, 0.80, 0.72))

	var bundle := {"primary": m_pri, "secondary": m_sec}
	_ship_mats_cache[tag] = bundle
	return bundle


func setup(fid: int, tag: String) -> void:
	_ensure_shared()
	fleet_id = fid
	owner_tag = tag
	_anim_phase = float(fid % 17) * 0.72

	hull_pivot = Node3D.new()
	add_child(hull_pivot)

	var sb := _get_cached_ship_mats(tag)
	_trim_mat = sb["primary"]
	_secondary_mat = sb["secondary"]
	trim_primary_color = _trim_mat.albedo_color
	trim_secondary_color = _secondary_mat.albedo_color

	ship_mi = MeshInstance3D.new()
	ship_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hull_pivot.add_child(ship_mi)

	# Bandera ondeante en la cima del mastil mayor
	banner_mi = MeshInstance3D.new()
	banner_mi.mesh = _banner_mesh
	banner_mi.scale = Vector3(0.60, 0.54, 1.0)
	banner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fmat := ShaderMaterial.new()
	fmat.shader = _flag_shader
	var ftex := UIAssets.load_flag_tex(tag)
	if ftex != null:
		fmat.set_shader_parameter("flag_tex", ftex)
	banner_mi.material_override = fmat
	hull_pivot.add_child(banner_mi)

	# Estela de espuma en V + particulas sutiles visibles al navegar
	wake_ribbon_mi = MeshInstance3D.new()
	wake_ribbon_mi.mesh = _wake_ribbon_mesh
	wake_ribbon_mi.material_override = _wake_ribbon_mat
	wake_ribbon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake_ribbon_mi.visible = false
	hull_pivot.add_child(wake_ribbon_mi)

	wake_particles = CPUParticles3D.new()
	wake_particles.name = "FoamWake"
	wake_particles.mesh = _wake_drop_mesh
	wake_particles.position = Vector3(0.0, 0.05, -0.92)
	wake_particles.amount = 10
	wake_particles.lifetime = 0.95
	wake_particles.emitting = false
	wake_particles.visible = false
	wake_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wake_particles.emission_box_extents = Vector3(0.28, 0.02, 0.08)
	wake_particles.direction = Vector3(0.0, 0.02, -1.0)
	wake_particles.spread = 22.0
	wake_particles.gravity = Vector3.ZERO
	wake_particles.initial_velocity_min = 0.55
	wake_particles.initial_velocity_max = 1.10
	wake_particles.scale_amount_min = 0.7
	wake_particles.scale_amount_max = 1.5
	hull_pivot.add_child(wake_particles)

	# Descargas laterales de cañones (andanadas) en combate naval
	broadside_fx = CPUParticles3D.new()
	broadside_fx.name = "BroadsideFX"
	broadside_fx.mesh = _broadside_mesh
	broadside_fx.position = Vector3(0.0, 0.30, 0.05)
	broadside_fx.amount = 8
	broadside_fx.lifetime = 0.38
	broadside_fx.explosiveness = 0.55
	broadside_fx.emitting = false
	broadside_fx.visible = false
	broadside_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	broadside_fx.emission_box_extents = Vector3(0.45, 0.08, 0.42)
	broadside_fx.direction = Vector3(1.0, 0.18, 0.0)
	broadside_fx.spread = 85.0
	broadside_fx.gravity = Vector3(0.0, 0.4, 0.0)
	broadside_fx.initial_velocity_min = 0.9
	broadside_fx.initial_velocity_max = 1.8
	hull_pivot.add_child(broadside_fx)

	# Anillo turquesa luminoso al seleccionar la flota
	select_ring = MeshInstance3D.new()
	select_ring.mesh = _ring_mesh
	select_ring.material_override = _ring_mat
	select_ring.position = Vector3(0.0, 0.06, 0.0)
	select_ring.scale = Vector3(1.0, 0.20, 1.0)
	select_ring.visible = false
	select_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(select_ring)

	apply_ship_variant("big_ship")
	_harden_all_meshes()


func _harden_mesh(gi: GeometryInstance3D) -> void:
	if gi == null:
		return
	gi.extra_cull_margin = 16.0
	gi.custom_aabb = AABB(Vector3(-2.8, -0.6, -3.2), Vector3(5.6, 4.8, 6.4))


func _harden_all_meshes() -> void:
	for gi in [ship_mi, banner_mi, wake_ribbon_mi, wake_particles, broadside_fx, select_ring]:
		_harden_mesh(gi)


func apply_ship_variant(variant: String) -> void:
	ship_variant = variant
	match variant:
		"galley":
			ship_mi.mesh = _galley_mesh
			ship_mi.scale = Vector3.ONE
			banner_mi.position = Vector3(0.0, 1.44, 0.12)
		"transport":
			ship_mi.mesh = _transport_mesh
			ship_mi.scale = Vector3.ONE
			banner_mi.position = Vector3(0.0, 1.62, 0.02)
		"light_ship":
			ship_mi.mesh = _carrack_mesh
			ship_mi.scale = Vector3(0.82, 0.86, 0.90)
			banner_mi.position = Vector3(0.0, 1.62, 0.04)
		_:
			ship_mi.mesh = _carrack_mesh
			ship_mi.scale = Vector3.ONE
			banner_mi.position = Vector3(0.0, 1.88, 0.04)
	if ship_mi.mesh != null:
		var sc: int = ship_mi.mesh.get_surface_count()
		if sc > 2:
			ship_mi.set_surface_override_material(2, _trim_mat)
		if sc > 3:
			ship_mi.set_surface_override_material(3, _secondary_mat)
	_harden_mesh(ship_mi)
	_harden_mesh(banner_mi)


func sync_composition(fleet: Dictionary) -> void:
	var n_big: int = 0
	var n_light: int = 0
	var n_gal: int = 0
	var n_tr: int = 0
	for sh in fleet.get("ships", []):
		match str((sh as Dictionary).get("type", "")):
			"big_ship": n_big += 1
			"light_ship": n_light += 1
			"galley": n_gal += 1
			"transport": n_tr += 1
	var desired := "big_ship"
	if n_big > 0:
		desired = "big_ship"
	elif n_gal > 0 and n_gal >= n_light:
		desired = "galley"
	elif n_light > 0:
		desired = "light_ship"
	elif n_tr > 0:
		desired = "transport"
	if desired != ship_variant:
		apply_ship_variant(desired)


func set_selected(sel: bool) -> void:
	select_ring.visible = sel


func set_motion_state(moving: bool, in_battle: bool, target_yaw: float) -> void:
	_is_moving = moving
	_in_battle = in_battle
	_target_yaw = target_yaw
	if wake_ribbon_mi != null:
		wake_ribbon_mi.visible = moving
	if wake_particles != null:
		wake_particles.visible = moving
		wake_particles.emitting = moving
	if broadside_fx != null:
		broadside_fx.visible = in_battle
		broadside_fx.emitting = in_battle


func step_animation(delta: float, unit_scale: float) -> void:
	_anim_phase += delta
	scale = Vector3.ONE * unit_scale
	hull_pivot.rotation.y = lerp_angle(hull_pivot.rotation.y, _target_yaw, clampf(delta * 5.8, 0.0, 1.0))

	var roll_amp := 0.10 if _in_battle else (0.075 if _is_moving else 0.045)
	hull_pivot.position.y = sin(_anim_phase * 2.2) * 0.045
	hull_pivot.rotation.z = sin(_anim_phase * 1.9) * roll_amp
	hull_pivot.rotation.x = cos(_anim_phase * 1.6) * (roll_amp * 0.58)

	if wake_ribbon_mi != null and wake_ribbon_mi.visible:
		var w_pulse := 1.0 + 0.08 * sin(_anim_phase * 5.5)
		wake_ribbon_mi.scale = Vector3(w_pulse, 1.0, 0.94 + 0.10 * cos(_anim_phase * 4.2))

	if select_ring.visible:
		var pulse := 1.0 + 0.07 * sin(_anim_phase * 5.0)
		select_ring.scale = Vector3(pulse, 0.20, pulse)
