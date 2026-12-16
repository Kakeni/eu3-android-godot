class_name ArmyModel3D
extends Node3D
## Soldado historico 3D articulado con variacion cultural y por epoca (Bloque 3):
## - Occidental Temprano (morrion, coraza, alabarda, escudo) y Tardio land_tech>=18 (tricornio, casaca, mosquete+bayoneta).
## - Musulman/Otomano/Magrebi (turbante + casco conico, caftan con faja, cimitarra, escudo redondo y caballeria arabe).
## - Oriental/Este/Otros (yelmo puntiagudo y armadura lamelar).
## - Rebeldes REB (equipo irregular oscuro y estandarte desgarrado).
## - Caballeria esculpida y artilleria con retroceso animado de cañon.

var army_id: int = -1
var owner_tag: String = ""
var is_rebel: bool = false
var cultural_style: String = "western_early"
var uniform_primary_color: Color = Color(0.5, 0.5, 0.5)
var uniform_secondary_color: Color = Color(0.85, 0.82, 0.76)

var body_pivot: Node3D
var torso_pivot: Node3D
var leg_l_pivot: Node3D
var leg_r_pivot: Node3D
var arm_r_pivot: Node3D
var arm_l_pivot: Node3D

var torso_mi: MeshInstance3D
var leg_l_mi: MeshInstance3D
var leg_r_mi: MeshInstance3D
var arm_r_mi: MeshInstance3D
var arm_l_mi: MeshInstance3D
var banner_mi: MeshInstance3D
var cav_mi: MeshInstance3D
var cannon_mi: MeshInstance3D
var select_ring: MeshInstance3D

var _team_mat: StandardMaterial3D
var _secondary_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D

var _target_yaw: float = 0.0
var _anim_phase: float = 0.0
var _is_moving: bool = false
var _in_battle: bool = false
var _in_siege: bool = false

static var _torso_western_early: Mesh
static var _torso_western_late: Mesh
static var _torso_muslim: Mesh
static var _torso_janissary: Mesh
static var _torso_eastern: Mesh
static var _torso_asian: Mesh
static var _torso_indian: Mesh
static var _torso_tribal: Mesh
static var _leg_mesh: Mesh
static var _arm_weapon_early: Mesh
static var _arm_weapon_musket: Mesh
static var _arm_weapon_muslim: Mesh
static var _arm_shield_early: Mesh
static var _arm_shield_late: Mesh
static var _arm_shield_muslim: Mesh
static var _cav_western: Mesh
static var _cav_muslim: Mesh
static var _cannon_mesh: Mesh
static var _banner_mesh: Mesh
static var _banner_tattered_mesh: Mesh
static var _flag_shader: Shader
static var _ring_mesh: TorusMesh
static var _ring_mat: StandardMaterial3D
static var _base_mesh: CylinderMesh
static var _base_mat: StandardMaterial3D
static var _country_mats_cache: Dictionary = {}


static func _ensure_shared() -> void:
	if _torso_western_early == null:
		_torso_western_early = load("res://assets/models3d/soldier_torso.tres")
		_torso_western_late = load("res://assets/models3d/soldier_torso_western_late.tres")
		_torso_muslim = load("res://assets/models3d/soldier_torso_muslim.tres")
		_torso_janissary = load("res://assets/models3d/soldier_torso_janissary.tres")
		_torso_eastern = load("res://assets/models3d/soldier_torso_eastern.tres")
		_torso_asian = load("res://assets/models3d/soldier_torso_asian.tres")
		_torso_indian = load("res://assets/models3d/soldier_torso_indian.tres")
		_torso_tribal = load("res://assets/models3d/soldier_torso_tribal.tres")
		_leg_mesh = load("res://assets/models3d/soldier_leg.tres")
		_arm_weapon_early = load("res://assets/models3d/soldier_arm_weapon.tres")
		_arm_weapon_musket = load("res://assets/models3d/soldier_arm_weapon_musket.tres")
		_arm_weapon_muslim = load("res://assets/models3d/soldier_arm_weapon_muslim.tres")
		_arm_shield_early = load("res://assets/models3d/soldier_arm_shield.tres")
		_arm_shield_late = load("res://assets/models3d/soldier_arm_shield_late.tres")
		_arm_shield_muslim = load("res://assets/models3d/soldier_arm_shield_muslim.tres")
		_cav_western = load("res://assets/models3d/army_cavalry_accent.tres")
		_cav_muslim = load("res://assets/models3d/army_cavalry_muslim.tres")
		_cannon_mesh = load("res://assets/models3d/army_cannon.tres")
		_banner_mesh = load("res://assets/models3d/army_banner_flag.tres")
		_banner_tattered_mesh = load("res://assets/models3d/army_banner_tattered.tres")
		_flag_shader = load("res://shaders/flag_wave.gdshader")

		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.56
		_ring_mesh.outer_radius = 0.76
		_ring_mesh.rings = 18
		_ring_mesh.ring_segments = 6
		_ring_mat = StandardMaterial3D.new()
		_ring_mat.albedo_color = Color(1.0, 0.88, 0.25)
		_ring_mat.emission_enabled = true
		_ring_mat.emission = Color(1.0, 0.82, 0.18)
		_ring_mat.emission_energy_multiplier = 1.5
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

		_base_mesh = CylinderMesh.new()
		_base_mesh.top_radius = 0.36
		_base_mesh.bottom_radius = 0.40
		_base_mesh.height = 0.03
		_base_mesh.radial_segments = 12
		_base_mat = StandardMaterial3D.new()
		_base_mat.albedo_color = Color(0.14, 0.12, 0.09)
		_base_mat.roughness = 0.90
		_base_mat.metallic = 0.08


static func resolve_cultural_style(tag: String) -> String:
	if tag == "REB":
		return "rebel"
	var prof: Dictionary = GameData.get_country_profile(tag)
	var ustyle: String = str(prof.get("uniform_style", "default"))
	if ustyle == "janissary":
		return "janissary"
	var gc: String = str(prof.get("graphical_culture", "latingfx")).to_lower()
	match gc:
		"muslimgfx":
			return "muslim"
		"easterngfx":
			return "eastern"
		"chinesegfx":
			return "asian"
		"indiangfx":
			return "indian"
		"africangfx", "northamericagfx", "southamericagfx":
			return "tribal"
		_:
			var land_lvl: int = 0
			if GameState != null and GameState.tech_sys != null and GameState.countries.has(tag):
				land_lvl = GameState.tech_sys.get_tech_level(GameState, tag, "land")
			if land_lvl >= 18:
				return "western_late"
			return "western_early"


static func _tone_cloth_color(rgb_arr: Array, fallback: Color) -> Color:
	if rgb_arr.size() < 3:
		return fallback
	var raw_c := Color8(int(rgb_arr[0]), int(rgb_arr[1]), int(rgb_arr[2]))
	var max_ch := maxf(raw_c.r, maxf(raw_c.g, raw_c.b))
	var tone := 0.84 if max_ch > 0.78 else 0.92
	return Color(raw_c.r * tone, raw_c.g * tone, raw_c.b * tone)


static func _get_cached_country_mats(tag: String) -> Dictionary:
	if _country_mats_cache.has(tag):
		return _country_mats_cache[tag]
	var prof: Dictionary = GameData.get_country_profile(tag)
	var reb := (tag == "REB")

	var pri_mat := StandardMaterial3D.new()
	pri_mat.vertex_color_use_as_albedo = true
	pri_mat.roughness = 0.84
	pri_mat.metallic = 0.0
	pri_mat.albedo_color = Color(0.20, 0.18, 0.20) if reb else _tone_cloth_color(prof.get("uniform_primary", []), Color(0.48, 0.46, 0.44))

	var sec_mat := StandardMaterial3D.new()
	sec_mat.vertex_color_use_as_albedo = true
	sec_mat.roughness = 0.80
	sec_mat.metallic = 0.04
	sec_mat.albedo_color = Color(0.68, 0.12, 0.12) if reb else _tone_cloth_color(prof.get("uniform_secondary", []), Color(0.84, 0.80, 0.72))

	var st_mat := StandardMaterial3D.new()
	st_mat.vertex_color_use_as_albedo = true
	if reb:
		st_mat.albedo_color = Color(0.28, 0.26, 0.28)
		st_mat.roughness = 0.42
		st_mat.metallic = 0.58
	else:
		st_mat.albedo_color = Color(0.84, 0.86, 0.90)
		st_mat.roughness = 0.28
		st_mat.metallic = 0.72

	var bundle := {"primary": pri_mat, "secondary": sec_mat, "steel": st_mat}
	_country_mats_cache[tag] = bundle
	return bundle


func _apply_heraldry() -> void:
	# El uniforme tardio lleva un asta sin escudo. Conservar tambien los rebeldes.
	if is_rebel or arm_l_mi.mesh == _arm_shield_late:
		return
	var ftex: Texture2D = UIAssets.load_flag_tex(owner_tag)
	if ftex == null:
		return
	var round_shield: bool = arm_l_mi.mesh == _arm_shield_muslim
	var cache: Dictionary = _country_mats_cache[owner_tag]
	for surface: int in [0, 3]:
		var key: String = ("round_" if round_shield else "heater_") + str(surface)
		if not cache.has(key):
			var mat: ShaderMaterial = ShaderMaterial.new()
			mat.shader = preload("res://shaders/soldier_heraldry.gdshader")
			mat.set_shader_parameter("flag_tex", ftex)
			mat.set_shader_parameter("round_shield", round_shield)
			mat.set_shader_parameter("trim", surface == 3)
			mat.set_shader_parameter("cloth", uniform_primary_color if surface == 0 else uniform_secondary_color)
			cache[key] = mat
		arm_l_mi.set_surface_override_material(surface, cache[key])


func setup(aid: int, tag: String) -> void:
	_ensure_shared()
	army_id = aid
	owner_tag = tag
	is_rebel = (tag == "REB")
	_anim_phase = float(aid % 19) * 0.65

	body_pivot = Node3D.new()
	add_child(body_pivot)

	var base_mi := MeshInstance3D.new()
	base_mi.mesh = _base_mesh
	base_mi.material_override = _base_mat
	base_mi.position = Vector3(0.0, 0.015, 0.0)
	base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_pivot.add_child(base_mi)

	var mat_bundle := _get_cached_country_mats(tag)
	_team_mat = mat_bundle["primary"]
	_secondary_mat = mat_bundle["secondary"]
	_steel_mat = mat_bundle["steel"]
	uniform_primary_color = _team_mat.albedo_color
	uniform_secondary_color = _secondary_mat.albedo_color

	# Piernas articuladas desde la cadera (y = 0.63)
	leg_l_pivot = Node3D.new()
	leg_l_pivot.position = Vector3(-0.105, 0.63, 0.0)
	body_pivot.add_child(leg_l_pivot)
	leg_l_mi = MeshInstance3D.new()
	leg_l_mi.mesh = _leg_mesh
	leg_l_mi.set_surface_override_material(0, _team_mat)
	leg_l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leg_l_pivot.add_child(leg_l_mi)

	leg_r_pivot = Node3D.new()
	leg_r_pivot.position = Vector3(0.105, 0.63, 0.0)
	body_pivot.add_child(leg_r_pivot)
	leg_r_mi = MeshInstance3D.new()
	leg_r_mi.mesh = _leg_mesh
	leg_r_mi.set_surface_override_material(0, _team_mat)
	leg_r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leg_r_pivot.add_child(leg_r_mi)

	# Torso, cabeza y casco/turbante/tricornio articulados en la cintura
	torso_pivot = Node3D.new()
	torso_pivot.position = Vector3(0.0, 0.63, 0.0)
	body_pivot.add_child(torso_pivot)

	torso_mi = MeshInstance3D.new()
	torso_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torso_pivot.add_child(torso_mi)

	# Brazo derecho con arma (alabarda / mosquete con bayoneta / cimitarra)
	arm_r_pivot = Node3D.new()
	arm_r_pivot.position = Vector3(0.24, 0.49, 0.0)
	torso_pivot.add_child(arm_r_pivot)
	arm_r_mi = MeshInstance3D.new()
	arm_r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_r_pivot.add_child(arm_r_mi)

	# Brazo izquierdo con escudo/estandarte
	arm_l_pivot = Node3D.new()
	arm_l_pivot.position = Vector3(-0.24, 0.49, 0.0)
	torso_pivot.add_child(arm_l_pivot)
	arm_l_mi = MeshInstance3D.new()
	arm_l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_l_pivot.add_child(arm_l_mi)

	# Estandarte ondeante (desgarrado si es REB)
	banner_mi = MeshInstance3D.new()
	banner_mi.mesh = _banner_tattered_mesh if is_rebel else _banner_mesh
	banner_mi.position = Vector3(-0.10, 0.56, 0.04)
	banner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fmat := ShaderMaterial.new()
	fmat.shader = _flag_shader
	var ftex := UIAssets.load_flag_tex(tag)
	if ftex != null:
		fmat.set_shader_parameter("flag_tex", ftex)
	if is_rebel:
		fmat.set_shader_parameter("tint_color", Color(0.86, 0.18, 0.18, 1.0))
	banner_mi.material_override = fmat
	arm_l_pivot.add_child(banner_mi)

	# Variante de caballeria (jinete europeo o arabe/magrebi segun cultura)
	cav_mi = MeshInstance3D.new()
	cav_mi.position = Vector3(0.74, 0.0, -0.16)
	cav_mi.scale = Vector3.ONE * 0.80
	cav_mi.visible = false
	cav_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_pivot.add_child(cav_mi)

	# Variante de artilleria (cañon de bronce con cureña, balas y artillero)
	cannon_mi = MeshInstance3D.new()
	cannon_mi.mesh = _cannon_mesh
	cannon_mi.position = Vector3(-0.84, 0.0, 0.14)
	cannon_mi.scale = Vector3.ONE * 0.78
	cannon_mi.set_surface_override_material(0, _team_mat)
	if _cannon_mesh != null and _cannon_mesh.get_surface_count() > 3:
		cannon_mi.set_surface_override_material(3, _secondary_mat)
	cannon_mi.visible = false
	cannon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_pivot.add_child(cannon_mi)

	# Aplicar estilo cultural y epoca inicial
	apply_cultural_style(resolve_cultural_style(tag))

	# Anillo luminoso en el suelo al seleccionar la unidad
	select_ring = MeshInstance3D.new()
	select_ring.mesh = _ring_mesh
	select_ring.material_override = _ring_mat
	select_ring.position = Vector3(0.0, 0.08, 0.0)
	select_ring.scale = Vector3(1.0, 0.22, 1.0)
	select_ring.visible = false
	select_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(select_ring)
	_harden_all_meshes()


func _harden_mesh(mi: MeshInstance3D) -> void:
	if mi == null:
		return
	mi.extra_cull_margin = 16.0
	mi.custom_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5.0, 4.5, 5.0))


func _harden_all_meshes() -> void:
	for mi in [torso_mi, leg_l_mi, leg_r_mi, arm_r_mi, arm_l_mi, banner_mi, cav_mi, cannon_mi, select_ring]:
		_harden_mesh(mi)
	if body_pivot != null:
		for ch in body_pivot.get_children():
			if ch is MeshInstance3D:
				_harden_mesh(ch as MeshInstance3D)


func apply_cultural_style(style: String) -> void:
	cultural_style = style
	match style:
		"western_late":
			torso_mi.mesh = _torso_western_late
			arm_r_mi.mesh = _arm_weapon_musket
			arm_l_mi.mesh = _arm_shield_late
			cav_mi.mesh = _cav_western
			banner_mi.mesh = _banner_mesh
		"janissary":
			torso_mi.mesh = _torso_janissary
			arm_r_mi.mesh = _arm_weapon_muslim
			arm_l_mi.mesh = _arm_shield_muslim
			cav_mi.mesh = _cav_muslim
			banner_mi.mesh = _banner_mesh
		"muslim":
			torso_mi.mesh = _torso_muslim
			arm_r_mi.mesh = _arm_weapon_muslim
			arm_l_mi.mesh = _arm_shield_muslim
			cav_mi.mesh = _cav_muslim
			banner_mi.mesh = _banner_mesh
		"eastern":
			torso_mi.mesh = _torso_eastern
			arm_r_mi.mesh = _arm_weapon_early
			arm_l_mi.mesh = _arm_shield_muslim
			cav_mi.mesh = _cav_western
			banner_mi.mesh = _banner_mesh
		"asian":
			torso_mi.mesh = _torso_asian
			arm_r_mi.mesh = _arm_weapon_early
			arm_l_mi.mesh = _arm_shield_muslim
			cav_mi.mesh = _cav_western
			banner_mi.mesh = _banner_mesh
		"indian":
			torso_mi.mesh = _torso_indian
			arm_r_mi.mesh = _arm_weapon_muslim
			arm_l_mi.mesh = _arm_shield_muslim
			cav_mi.mesh = _cav_muslim
			banner_mi.mesh = _banner_mesh
		"tribal":
			torso_mi.mesh = _torso_tribal
			arm_r_mi.mesh = _arm_weapon_early
			arm_l_mi.mesh = _arm_shield_muslim
			cav_mi.mesh = _cav_muslim
			banner_mi.mesh = _banner_mesh
		"rebel":
			torso_mi.mesh = _torso_western_early
			arm_r_mi.mesh = _arm_weapon_early
			arm_l_mi.mesh = _arm_shield_early
			cav_mi.mesh = _cav_western
			banner_mi.mesh = _banner_tattered_mesh
		_:
			torso_mi.mesh = _torso_western_early
			arm_r_mi.mesh = _arm_weapon_early
			arm_l_mi.mesh = _arm_shield_early
			cav_mi.mesh = _cav_western
			banner_mi.mesh = _banner_mesh

	for mi in [torso_mi, arm_r_mi, arm_l_mi, cav_mi]:
		var m_inst: MeshInstance3D = mi
		if m_inst.mesh == null:
			continue
		var sc: int = m_inst.mesh.get_surface_count()
		if sc > 0:
			m_inst.set_surface_override_material(0, _team_mat)
		if sc > 1:
			m_inst.set_surface_override_material(1, _steel_mat)
		if sc > 3:
			m_inst.set_surface_override_material(3, _secondary_mat)
		_harden_mesh(m_inst)
	_apply_heraldry()
	_harden_mesh(banner_mi)


func sync_composition(army: Dictionary) -> void:
	var has_cav := false
	var has_art := false
	for reg in army.get("regiments", []):
		var rt := str(reg.get("type", ""))
		if rt == "cavalry":
			has_cav = true
		elif rt == "artillery":
			has_art = true
	cav_mi.visible = has_cav
	cannon_mi.visible = has_art
	var desired_style := resolve_cultural_style(owner_tag)
	if desired_style != cultural_style:
		apply_cultural_style(desired_style)


func set_selected(sel: bool) -> void:
	select_ring.visible = sel


func set_motion_state(moving: bool, in_battle: bool, target_yaw: float, in_siege: bool = false) -> void:
	_is_moving = moving
	_in_battle = in_battle
	_in_siege = in_siege
	_target_yaw = target_yaw


func step_animation(delta: float, unit_scale: float) -> void:
	_anim_phase += delta
	scale = Vector3.ONE * unit_scale
	body_pivot.rotation.y = lerp_angle(body_pivot.rotation.y, _target_yaw, clampf(delta * 8.5, 0.0, 1.0))

	if _in_battle:
		var strike := sin(_anim_phase * 7.2)
		var thrust := maxf(0.0, strike)
		torso_pivot.position = Vector3(0.0, 0.61 + thrust * 0.03, thrust * 0.08)
		torso_pivot.rotation = Vector3(0.14 + thrust * 0.14, -0.18 + strike * 0.26, 0.0)
		leg_l_pivot.rotation = Vector3(-0.24, 0.0, 0.0)
		leg_r_pivot.rotation = Vector3(0.28, 0.0, 0.0)
		if cultural_style == "western_late":
			# Apuntar mosquete en linea y retroceso de disparo
			arm_r_pivot.rotation = Vector3(-0.78 + thrust * 0.16, -0.10, 0.0)
			arm_l_pivot.rotation = Vector3(-0.35, 0.22, 0.0)
		else:
			arm_r_pivot.rotation = Vector3(-0.42 - thrust * 0.68, 0.0, -0.06)
			arm_l_pivot.rotation = Vector3(-0.22, 0.24, 0.06)
		if cav_mi.visible:
			cav_mi.position = Vector3(0.74, thrust * 0.07, -0.16 + thrust * 0.16)
			cav_mi.rotation.x = -thrust * 0.10
		if cannon_mi.visible:
			var fire_cyc := fmod(_anim_phase * 1.4, 1.0)
			var recoil := maxf(0.0, 1.0 - fire_cyc * 5.0) * 0.16
			cannon_mi.position = Vector3(-0.84, 0.0, 0.14 - recoil)
	elif _is_moving:
		var stride := sin(_anim_phase * 7.8)
		var lift := absf(stride)
		torso_pivot.position = Vector3(0.0, 0.63 + lift * 0.045, 0.0)
		torso_pivot.rotation = Vector3(0.08, stride * 0.09, -stride * 0.03)
		leg_l_pivot.rotation = Vector3(stride * 0.46, 0.0, 0.0)
		leg_r_pivot.rotation = Vector3(-stride * 0.46, 0.0, 0.0)
		arm_r_pivot.rotation = Vector3(-0.20 - stride * 0.24, 0.0, 0.0)
		arm_l_pivot.rotation = Vector3(0.06 + stride * 0.16, 0.0, 0.0)
		if cav_mi.visible:
			var gallop := sin(_anim_phase * 8.4)
			cav_mi.position = Vector3(0.74, absf(gallop) * 0.08, -0.16)
			cav_mi.rotation.x = gallop * 0.09
		if cannon_mi.visible:
			cannon_mi.position = Vector3(-0.84, 0.0, 0.14)
	elif _in_siege:
		var watch := sin(_anim_phase * 2.6)
		torso_pivot.position = Vector3(0.0, 0.63 + watch * 0.015, 0.0)
		torso_pivot.rotation = Vector3(0.06, -0.08, 0.0)
		leg_l_pivot.rotation = Vector3(-0.08, 0.0, 0.0)
		leg_r_pivot.rotation = Vector3(0.08, 0.0, 0.0)
		arm_r_pivot.rotation = Vector3(-0.24 + watch * 0.04, 0.0, 0.0)
		arm_l_pivot.rotation = Vector3(-0.10, 0.12, 0.0)
		if cav_mi.visible:
			cav_mi.position = Vector3(0.74, 0.0, -0.16)
			cav_mi.rotation.x = 0.0
		if cannon_mi.visible:
			var fire_cyc := fmod(_anim_phase * 0.9, 1.0)
			var recoil := maxf(0.0, 1.0 - fire_cyc * 5.0) * 0.18
			cannon_mi.position = Vector3(-0.84, 0.0, 0.14 - recoil)
	else:
		var breath := sin(_anim_phase * 2.1)
		torso_pivot.position = Vector3(0.0, 0.63 + breath * 0.014, 0.0)
		torso_pivot.rotation = Vector3(breath * 0.02, sin(_anim_phase * 1.1) * 0.04, 0.0)
		leg_l_pivot.rotation = Vector3(0.05, 0.0, 0.0)
		leg_r_pivot.rotation = Vector3(-0.05, 0.0, 0.0)
		arm_r_pivot.rotation = Vector3(-0.06 + breath * 0.025, 0.0, 0.0)
		arm_l_pivot.rotation = Vector3(0.04 - breath * 0.02, 0.0, 0.0)
		if cav_mi.visible:
			cav_mi.position = Vector3(0.74, 0.0, -0.16)
			cav_mi.rotation.x = breath * 0.02
		if cannon_mi.visible:
			cannon_mi.position = Vector3(-0.84, 0.0, 0.14)

	if select_ring.visible:
		var pulse := 1.0 + 0.07 * sin(_anim_phase * 5.0)
		select_ring.scale = Vector3(pulse, 0.22, pulse)
