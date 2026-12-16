class_name Units3D
extends Node3D
## Gestor 3D de unidades activas sobre el mapa: ejercitos, flotas, enfrentamiento en batalla
## y efectos visuales ligeros (CPUParticles3D de humo/destellos + cañon de asedio) bajo gl_compatibility.

var _map: Node3D
var _sync_dirty: bool = false
var army_models: Dictionary = {}      # army_id -> ArmyModel3D
var fleet_models: Dictionary = {}     # fleet_id -> FleetModel3D
var battle_fx_nodes: Dictionary = {}  # key ("L_pid" o "N_spid") -> Node3D
var siege_fx_nodes: Dictionary = {}   # pid -> Node3D

var selected_army_id: int = -1
var selected_fleet_id: int = -1

var _cannon_mesh: Mesh
var _smoke_mesh: SphereMesh
var _smoke_mat: StandardMaterial3D
var _flash_mesh: SphereMesh
var _flash_mat: StandardMaterial3D
var _fire_smoke_mat: StandardMaterial3D


func setup(map_node: Node3D) -> void:
	_map = map_node
	_cannon_mesh = load("res://assets/models3d/army_cannon.tres")

	# Particulas ligeras sin shaders de computo (100% compatibles con GLES3/gl_compatibility)
	_smoke_mesh = SphereMesh.new()
	_smoke_mesh.radius = 0.26
	_smoke_mesh.height = 0.52
	_smoke_mesh.radial_segments = 6
	_smoke_mesh.rings = 4
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.albedo_color = Color(0.88, 0.87, 0.84, 0.54)
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.roughness = 0.95
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_mesh.material = _smoke_mat

	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.16
	_flash_mesh.height = 0.32
	_flash_mesh.radial_segments = 5
	_flash_mesh.rings = 3
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.72, 0.18, 0.95)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.56, 0.10)
	_flash_mat.emission_energy_multiplier = 2.4
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mesh.material = _flash_mat

	_fire_smoke_mat = StandardMaterial3D.new()
	_fire_smoke_mat.albedo_color = Color(0.26, 0.22, 0.18, 0.46)
	_fire_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fire_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	GameState.armies_changed.connect(_request_sync)
	GameState.fleets_changed.connect(_request_sync)
	GameState.battles_changed.connect(sync_all)
	GameState.naval_battles_changed.connect(sync_all)
	GameState.sieges_changed.connect(sync_all)
	GameState.internal_changed.connect(_request_sync)
	GameState.game_started.connect(func(_t): sync_all())
	GameState.state_loaded.connect(sync_all)
	GameState.returned_to_select.connect(sync_all)
	GameState.scenario_date_changed.connect(func(_y: int, _m: int, _d: int): _request_sync())
	GameState.full_map_toggled.connect(func(_e: bool): sync_all())
	sync_all()


func set_selected_army(aid: int) -> void:
	selected_army_id = aid
	if aid > 0:
		selected_fleet_id = -1
	for k in army_models:
		(army_models[k] as ArmyModel3D).set_selected(int(k) == selected_army_id)
	for k in fleet_models:
		(fleet_models[k] as FleetModel3D).set_selected(false)


func set_selected_fleet(fid: int) -> void:
	selected_fleet_id = fid
	if fid > 0:
		selected_army_id = -1
	for k in fleet_models:
		(fleet_models[k] as FleetModel3D).set_selected(int(k) == selected_fleet_id)
	for k in army_models:
		(army_models[k] as ArmyModel3D).set_selected(false)


func _is_visible_pid(pid: int) -> bool:
	return GameState.is_visually_discovered(GameState.player_tag, pid)


func _fleet_water_px(fl: Dictionary) -> Vector2:
	var docked := int(fl.get("docked_province", -1))
	if docked > 0 and int(fl.get("travel_days_elapsed", 0)) == 0:
		var ppx := GameData.province_port_pos(docked)
		var sea_nbs := GameData.get_sea_neighbors(docked)
		if not sea_nbs.is_empty():
			var spx := GameData.province_centroid(sea_nbs[0])
			var d := GameData.wrapped_delta_px(ppx, spx)
			if d.length() > 1.0:
				return GameData.wrap_px(ppx + d.normalized() * minf(11.0, d.length() * 0.35))
		return ppx
	return fl.get("visual_pos", GameData.province_centroid(int(fl.get("province_id", 1))))


func _request_sync() -> void:
	_sync_dirty = true


func sync_all() -> void:
	_sync_dirty = false
	if _map == null:
		return

	# 1) Sincronizar modelos 3D de ejercitos
	for old_id in army_models.keys():
		if not GameState.armies.has(old_id) or int(GameState.armies[old_id].get("embarked_fleet_id", -1)) > 0:
			var m: ArmyModel3D = army_models[old_id]
			if is_instance_valid(m):
				m.queue_free()
			army_models.erase(old_id)

	for aid_v in GameState.armies:
		var aid := int(aid_v)
		var army: Dictionary = GameState.armies[aid]
		if int(army.get("embarked_fleet_id", -1)) > 0:
			continue
		var tag: String = str(army.get("owner", ""))
		var model: ArmyModel3D = army_models.get(aid)
		if is_instance_valid(model) and (model.owner_tag != tag or model.cultural_style != ArmyModel3D.resolve_cultural_style(tag)):
			model.queue_free()
			army_models.erase(aid)
			model = null
		if not is_instance_valid(model):
			model = ArmyModel3D.new()
			model.name = "Army3D_%d" % aid
			model.setup(aid, tag)
			add_child(model)
			army_models[aid] = model
		model.sync_composition(army)
		model.set_selected(aid == selected_army_id)

	# 2) Sincronizar modelos 3D de flotas
	for old_fid in fleet_models.keys():
		if not GameState.fleets.has(old_fid):
			var fm: FleetModel3D = fleet_models[old_fid]
			if is_instance_valid(fm):
				fm.queue_free()
			fleet_models.erase(old_fid)

	for fid_v in GameState.fleets:
		var fid := int(fid_v)
		var fl: Dictionary = GameState.fleets[fid]
		var tag: String = str(fl.get("owner", ""))
		var fmodel: FleetModel3D = fleet_models.get(fid)
		if is_instance_valid(fmodel) and fmodel.owner_tag != tag:
			fmodel.queue_free()
			fleet_models.erase(fid)
			fmodel = null
		if not is_instance_valid(fmodel):
			fmodel = FleetModel3D.new()
			fmodel.name = "Fleet3D_%d" % fid
			fmodel.setup(fid, tag)
			add_child(fmodel)
			fleet_models[fid] = fmodel
		fmodel.sync_composition(fl)
		fmodel.set_selected(fid == selected_fleet_id)

	# 3) Sincronizar efectos 3D de batallas activas (terrestres y navales)
	var needed_battles: Dictionary = {}
	for bpid_v in GameState.battles:
		var bpid := int(bpid_v)
		if _is_visible_pid(bpid):
			needed_battles["L_%d" % bpid] = bpid
	for nspid_v in GameState.naval_battles:
		var nspid := int(nspid_v)
		if _is_visible_pid(nspid):
			needed_battles["N_%d" % nspid] = nspid

	for k in battle_fx_nodes.keys():
		if not needed_battles.has(k):
			var bn: Node3D = battle_fx_nodes[k]
			if is_instance_valid(bn):
				bn.queue_free()
			battle_fx_nodes.erase(k)

	for k in needed_battles:
		if not battle_fx_nodes.has(k):
			var pid := int(needed_battles[k])
			var is_naval := str(k).begins_with("N_")
			var fx := _create_battle_fx(pid, is_naval)
			add_child(fx)
			battle_fx_nodes[k] = fx

	# 4) Sincronizar efectos 3D de asedios activos (cañon apuntando a la fortaleza + humo)
	var needed_sieges: Dictionary = {}
	for spid_v in GameState.sieges:
		var spid := int(spid_v)
		if not GameState.battles.has(spid) and _is_visible_pid(spid):
			needed_sieges[spid] = true

	for spid_v in siege_fx_nodes.keys():
		if not needed_sieges.has(spid_v):
			var sn: Node3D = siege_fx_nodes[spid_v]
			if is_instance_valid(sn):
				sn.queue_free()
			siege_fx_nodes.erase(spid_v)

	for spid_v in needed_sieges:
		var spid := int(spid_v)
		if not siege_fx_nodes.has(spid):
			var sfx := _create_siege_fx(spid)
			add_child(sfx)
			siege_fx_nodes[spid] = sfx
		else:
			# Intensificar humo si hay brecha
			var sg: Dictionary = GameState.sieges.get(spid, {})
			var fort_smoke: CPUParticles3D = siege_fx_nodes[spid].get_node_or_null("FortSmoke") as CPUParticles3D
			if fort_smoke != null:
				fort_smoke.amount = 14 if bool(sg.get("breach", false)) else 7

	# Actualizar posiciones inmediatamente para que el primer frame/smoke_test vea alturas exactas
	_update_transforms(0.016)


func _create_battle_fx(pid: int, is_naval: bool) -> Node3D:
	var root := Node3D.new()
	root.name = ("NavalBattleFX_%d" % pid) if is_naval else ("BattleFX_%d" % pid)
	var cpx := GameData.province_centroid(pid)
	var wpos: Vector3 = _map.px_to_world3d(cpx, 0.35)
	if is_naval:
		wpos.y = 0.25
	root.position = wpos
	root.set_meta("base_wx", wpos.x)

	# Humo de mosquetes y cañones
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.mesh = _smoke_mesh
	smoke.extra_cull_margin = 16.0
	smoke.amount = 14
	smoke.lifetime = 1.6
	smoke.explosiveness = 0.22
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.85, 0.15, 0.55)
	smoke.direction = Vector3(0.15, 1.0, 0.0)
	smoke.spread = 28.0
	smoke.gravity = Vector3(0.0, 0.35, 0.0)
	smoke.initial_velocity_min = 0.45
	smoke.initial_velocity_max = 1.05
	smoke.scale_amount_min = 0.65
	smoke.scale_amount_max = 1.65
	root.add_child(smoke)

	# Destellos de disparos / cañonazos
	var flash := CPUParticles3D.new()
	flash.name = "MuzzleFlash"
	flash.mesh = _flash_mesh
	flash.extra_cull_margin = 16.0
	flash.amount = 8
	flash.lifetime = 0.32
	flash.explosiveness = 0.55
	flash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flash.emission_box_extents = Vector3(0.75, 0.15, 0.40)
	flash.direction = Vector3(0.0, 0.6, 0.0)
	flash.spread = 70.0
	flash.gravity = Vector3.ZERO
	flash.initial_velocity_min = 0.6
	flash.initial_velocity_max = 1.6
	flash.scale_amount_min = 0.7
	flash.scale_amount_max = 1.3
	root.add_child(flash)
	return root


func _create_siege_fx(pid: int) -> Node3D:
	var root := Node3D.new()
	root.name = "SiegeFX_%d" % pid
	var fort_px := GameData.province_centroid(pid) + Vector2(5.5, 4.0)
	var cannon_px := GameData.province_centroid(pid) + Vector2(-9.0, 3.0)
	var fort_w: Vector3 = _map.px_to_world3d(fort_px, 0.25)
	var cannon_w: Vector3 = _map.px_to_world3d(cannon_px, 0.0)
	root.position = cannon_w
	root.set_meta("base_wx", cannon_w.x)

	# Cañon de asedio + artillero apuntando hacia la fortaleza (casaca del pais sitiador)
	var can_mi := MeshInstance3D.new()
	can_mi.name = "SiegeCannon"
	can_mi.mesh = _cannon_mesh
	can_mi.extra_cull_margin = 16.0
	can_mi.scale = Vector3.ONE * 0.92
	var sg: Dictionary = GameState.sieges.get(pid, {})
	var btag := str(sg.get("besieger_tag", ""))
	if btag != "":
		var cmat := StandardMaterial3D.new()
		cmat.vertex_color_use_as_albedo = true
		cmat.roughness = 0.86
		cmat.metallic = 0.0
		if btag == "REB":
			cmat.albedo_color = Color(0.56, 0.07, 0.07)
		elif GameData.countries.has(btag):
			var cc: Array = GameData.countries[btag]["color"]
			cmat.albedo_color = Color8(int(cc[0]), int(cc[1]), int(cc[2])) * 0.82
		can_mi.set_surface_override_material(0, cmat)
	var dir_to_fort := fort_w - cannon_w
	can_mi.rotation.y = atan2(dir_to_fort.x, dir_to_fort.z)
	can_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(can_mi)

	# Humo periodico en la boca del cañon
	var muzzle := CPUParticles3D.new()
	muzzle.name = "CannonSmoke"
	muzzle.mesh = _smoke_mesh
	muzzle.position = Vector3(0.0, 0.45, 0.0) + dir_to_fort.normalized() * 0.65
	muzzle.amount = 6
	muzzle.lifetime = 1.4
	muzzle.explosiveness = 0.65
	muzzle.direction = Vector3(dir_to_fort.x, 0.45, dir_to_fort.z).normalized()
	muzzle.spread = 22.0
	muzzle.gravity = Vector3(0.0, 0.30, 0.0)
	muzzle.initial_velocity_min = 0.65
	muzzle.initial_velocity_max = 1.25
	root.add_child(muzzle)

	# Humo de asedio elevandose sobre la fortaleza
	var fort_smoke := CPUParticles3D.new()
	fort_smoke.name = "FortSmoke"
	var f_sphere := SphereMesh.new()
	f_sphere.radius = 0.21
	f_sphere.height = 0.42
	f_sphere.radial_segments = 6
	f_sphere.rings = 4
	f_sphere.material = _fire_smoke_mat
	fort_smoke.mesh = f_sphere
	fort_smoke.position = fort_w - cannon_w + Vector3(0.0, 0.45, 0.0)
	fort_smoke.amount = 8
	fort_smoke.lifetime = 2.0
	fort_smoke.direction = Vector3(0.1, 1.0, 0.0)
	fort_smoke.spread = 18.0
	fort_smoke.gravity = Vector3(0.0, 0.25, 0.0)
	fort_smoke.initial_velocity_min = 0.35
	fort_smoke.initial_velocity_max = 0.85
	fort_smoke.scale_amount_min = 0.6
	fort_smoke.scale_amount_max = 1.45
	root.add_child(fort_smoke)
	return root


func _process(delta: float) -> void:
	if _sync_dirty:
		sync_all()
	_update_transforms(delta)


func _update_transforms(delta: float) -> void:
	if _map == null:
		return
	var cam := get_viewport().get_camera_3d()
	var z := 1.4
	if cam != null and cam.has_method("get_zoom_scalar"):
		z = float(cam.get_zoom_scalar())
	var ref_wx: float = cam.global_position.x if cam != null else (_map.world_width * 0.5)
	# Mantener los modelos activos y reducir su huella bajo la rotulacion del Atlas.
	var unit_scale: float = lerpf(0.22, 0.94, smoothstep(1.05, 2.65, z))
	unit_scale = minf(unit_scale, clampf(1.06 - (z - 1.2) * 0.08, 0.78, 1.06))

	for bk in battle_fx_nodes:
		var bn: Node3D = battle_fx_nodes[bk]
		if is_instance_valid(bn):
			bn.position.x = _map.nearest_wrapped_world_x(float(bn.get_meta("base_wx", bn.position.x)), ref_wx)
	for sk in siege_fx_nodes:
		var sn: Node3D = siege_fx_nodes[sk]
		if is_instance_valid(sn):
			sn.position.x = _map.nearest_wrapped_world_x(float(sn.get_meta("base_wx", sn.position.x)), ref_wx)

	# Actualizar posiciones, orientaciones y animaciones de ejercitos 3D
	for aid_v in army_models:
		var aid := int(aid_v)
		var model: ArmyModel3D = army_models[aid]
		if not is_instance_valid(model) or not GameState.armies.has(aid):
			continue
		var army: Dictionary = GameState.armies[aid]
		var pid := int(army.get("province_id", -1))
		var bpid := int(army.get("in_battle_province", -1))
		var vis := _is_visible_pid(pid)
		model.visible = vis

		var px: Vector2 = army.get("visual_pos", GameData.province_centroid(pid))
		var target_pid := int(army.get("target_province", -1))
		var moving := target_pid > 0
		var in_siege := false
		var yaw := 0.0

		if bpid > 0 and GameState.battles.has(bpid):
			# Enfrentar modelos atacante vs defensor en la provincia en batalla
			var snap := GameState.combat_sys.get_battle_snapshot(GameState, bpid)
			var is_atk := str(army.get("owner", "")) == str(snap.get("attacker_tag", ""))
			var bpx := GameData.province_centroid(bpid)
			var side_off := Vector2(-11.0, 2.0) if is_atk else Vector2(11.0, -2.0)
			px = bpx + side_off
			yaw = PI * 0.5 if is_atk else -PI * 0.5
		elif GameState.sieges.has(pid) and str(GameState.sieges[pid].get("besieger_tag", "")) == str(army.get("owner", "")):
			# En asedio: posicionar junto al cañon mirando a la fortaleza
			in_siege = true
			var spx := GameData.province_centroid(pid)
			px = spx + Vector2(-13.0, -3.5)
			yaw = atan2(18.5, 7.5)
		elif moving:
			var tpx := GameData.province_centroid(target_pid)
			var d := GameData.wrapped_delta_px(px, tpx)
			if d.length_squared() > 0.25:
				yaw = atan2(d.x, d.y)

		model.position = _map.px_to_world3d_near(px, ref_wx, 0.0)
		model.set_motion_state(moving, bpid > 0, yaw, in_siege)
		if vis:
			model.step_animation(delta, unit_scale)

	# Actualizar posiciones, orientaciones y balanceo de flotas 3D
	for fid_v in fleet_models:
		var fid := int(fid_v)
		var fmodel: FleetModel3D = fleet_models[fid]
		if not is_instance_valid(fmodel) or not GameState.fleets.has(fid):
			continue
		var fl: Dictionary = GameState.fleets[fid]
		var loc_pid := int(fl["docked_province"]) if int(fl["docked_province"]) > 0 else int(fl["province_id"])
		var nbpid := int(fl.get("in_battle_province", -1))
		var vis := _is_visible_pid(loc_pid)
		fmodel.visible = vis

		var fpx := _fleet_water_px(fl)
		var tpid := int(fl.get("target_province", -1))
		var tdock := int(fl.get("target_dock", -1))
		var moving := (tpid > 0 or tdock > 0)
		var yaw := 0.35

		if nbpid > 0 and GameState.naval_battles.has(nbpid):
			var nb: Dictionary = GameState.naval_battles[nbpid]
			var is_atk := str(fl.get("owner", "")) == str(nb.get("attacker_tag", ""))
			var bpx := GameData.province_centroid(nbpid)
			fpx = bpx + (Vector2(-12.0, 2.0) if is_atk else Vector2(12.0, -2.0))
			yaw = PI * 0.5 if is_atk else -PI * 0.5
		elif moving:
			var dst_px := GameData.province_port_pos(tdock) if tdock > 0 else GameData.province_centroid(tpid)
			var d := GameData.wrapped_delta_px(fpx, dst_px)
			if d.length_squared() > 0.25:
				yaw = atan2(d.x, d.y)

		var fx_w := Vector3(_map.nearest_wrapped_world_x(fpx.x * float(_map.WORLD_SCALE), ref_wx), _map.WATER_Y + 0.01, fpx.y * float(_map.WORLD_SCALE))
		fmodel.position = fx_w
		fmodel.set_motion_state(moving, nbpid > 0, yaw)
		if vis:
			fmodel.step_animation(delta, unit_scale * 0.54)


func get_army_model(aid: int) -> ArmyModel3D:
	return army_models.get(aid) as ArmyModel3D


func get_fleet_model(fid: int) -> FleetModel3D:
	return fleet_models.get(fid) as FleetModel3D


func get_army_model_count() -> int:
	return army_models.size()


func get_fleet_model_count() -> int:
	return fleet_models.size()


func get_battle_fx_count() -> int:
	return battle_fx_nodes.size()


func get_siege_fx_count() -> int:
	return siege_fx_nodes.size()
