extends Node3D
## Nombres clasicos de paises sobre el mapa 3D: calcula el bloque contiguo principal y su eje,
## coloca Label3D sobre el relieve y actualiza automaticamente cuando cambian las fronteras.

var _map: Node3D
var _font: Font
var _labels: Dictionary = {}       # tag -> Label3D
var _label_meta: Dictionary = {}   # tag -> Dictionary {text, center_px, world_pos, span_px, prov_count, min_zoom}
var _dirty: bool = true
var _last_zoom: float = -1.0


func setup(map_node: Node3D) -> void:
	_map = map_node
	_font = map_serif(700, 3)
	_dirty = true
	GameState.full_map_toggled.connect(func(_e: bool): rebuild_labels())
	GameState.scenario_date_changed.connect(func(_y: int, _m: int, _d: int): mark_dirty())
	rebuild_labels()


static func map_serif(weight: int, spacing: int) -> Font:
	var sys: SystemFont = SystemFont.new()
	sys.font_names = PackedStringArray([
		"Garamond",
		"Palatino Linotype",
		"Georgia",
		"Times New Roman",
		"Noto Serif",
		"Droid Serif",
		"serif",
	])
	sys.font_weight = weight
	sys.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	var fv := FontVariation.new()
	fv.base_font = sys
	fv.spacing_glyph = spacing
	return fv


func mark_dirty() -> void:
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty:
		rebuild_labels()
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var ref_wx: float = cam.global_position.x
		for tag_v in _labels:
			var lbl: Label3D = _labels[tag_v]
			if is_instance_valid(lbl) and lbl.visible:
				lbl.position.x = _map.nearest_wrapped_world_x(float(lbl.get_meta("base_wx", lbl.position.x)), ref_wx)
		if cam.has_method("get_zoom_scalar"):
			var z: float = float(cam.get_zoom_scalar())
			if absf(z - _last_zoom) > 0.02:
				_last_zoom = z
				update_zoom_visibility(z)


func _is_discovered_for_label(pid: int) -> bool:
	return GameState.is_visually_discovered(GameState.player_tag, pid)


func rebuild_labels() -> void:
	_dirty = false
	if _map == null:
		return

	# Agrupar provincias terrestres descubiertas por dueno actual
	var by_owner: Dictionary = {}
	for pid_v in GameState.provinces:
		var pid := int(pid_v)
		if not GameData.provinces.has(pid):
			continue
		var p: Dictionary = GameData.provinces[pid]
		if str(p.get("type", "")) != "land":
			continue
		if not _is_discovered_for_label(pid):
			continue
		var own := str(GameState.provinces[pid].get("owner", ""))
		if own == "" or own == "REB" or not GameData.countries.has(own):
			continue
		if not by_owner.has(own):
			by_owner[own] = []
		(by_owner[own] as Array).append(pid)

	# Eliminar etiquetas de paises que ya no existen o no son visibles
	var to_remove: Array[String] = []
	for tag in _labels:
		if not by_owner.has(tag):
			to_remove.append(str(tag))
	for tag in to_remove:
		var old_lbl: Label3D = _labels[tag]
		if is_instance_valid(old_lbl):
			old_lbl.queue_free()
		_labels.erase(tag)
		_label_meta.erase(tag)

	# Para cada pais, hallar el componente conexo mas grande y ajustar posicion/rotacion/escala
	for tag_v in by_owner:
		var tag := str(tag_v)
		var pids: Array = by_owner[tag]
		if pids.is_empty():
			continue

		var owned_set: Dictionary = {}
		for pv in pids:
			owned_set[int(pv)] = true

		# BFS para hallar el componente contiguo principal (ponderado por area en pixeles)
		var visited: Dictionary = {}
		var best_comp: Array[int] = []
		var best_area := -1.0
		for pv in pids:
			var start_id := int(pv)
			if visited.has(start_id):
				continue
			var comp: Array[int] = []
			var q: Array[int] = [start_id]
			visited[start_id] = true
			var head := 0
			var area := 0.0
			while head < q.size():
				var cur := q[head]
				head += 1
				comp.append(cur)
				area += maxf(25.0, float(GameData.provinces[cur].get("pixels", 100)))
				for nb in GameData.get_land_neighbors(cur):
					if owned_set.has(nb) and not visited.has(nb):
						visited[nb] = true
						q.append(nb)
			if area > best_area:
				best_area = area
				best_comp = comp

		if best_comp.is_empty():
			continue

		# Centroide ponderado y eje principal (PCA 2D)
		var sum_w := 0.0
		var cx := 0.0
		var cy := 0.0
		for pid in best_comp:
			var p: Dictionary = GameData.provinces[pid]
			var cc: Array = p.get("centroid", [0.0, 0.0])
			var w := maxf(25.0, float(p.get("pixels", 100)))
			cx += float(cc[0]) * w
			cy += float(cc[1]) * w
			sum_w += w
		cx /= maxf(sum_w, 1.0)
		cy /= maxf(sum_w, 1.0)

		var sxx := 0.0
		var syy := 0.0
		var sxy := 0.0
		var min_x := 99999.0
		var max_x := -99999.0
		var min_y := 99999.0
		var max_y := -99999.0
		for pid in best_comp:
			var p: Dictionary = GameData.provinces[pid]
			var cc: Array = p.get("centroid", [0.0, 0.0])
			var w := maxf(25.0, float(p.get("pixels", 100)))
			var dx := float(cc[0]) - cx
			var dy := float(cc[1]) - cy
			sxx += w * dx * dx
			syy += w * dy * dy
			sxy += w * dx * dy
			var bb: Array = p.get("bbox", [cc[0] - 12.0, cc[1] - 12.0, cc[0] + 12.0, cc[1] + 12.0])
			min_x = minf(min_x, float(bb[0]))
			min_y = minf(min_y, float(bb[1]))
			max_x = maxf(max_x, float(bb[2]))
			max_y = maxf(max_y, float(bb[3]))

		# Si el centroide cae fuera del pais (territorio curvo), acercarlo a la provincia mas cercana
		var hit_pid := GameData.province_at(int(round(cx)), int(round(cy)))
		if not owned_set.has(hit_pid):
			var best_d := 1e12
			var near_c := Vector2(cx, cy)
			for pid in best_comp:
				var c2 := GameData.province_centroid(pid)
				var d2 := c2.distance_squared_to(Vector2(cx, cy))
				if d2 < best_d:
					best_d = d2
					near_c = c2
			cx = lerpf(cx, near_c.x, 0.65)
			cy = lerpf(cy, near_c.y, 0.65)

		# Angulo principal (suavizado para paises casi redondos o pequeños)
		var angle_rad := 0.0
		if best_comp.size() >= 2:
			var diff := sxx - syy
			var eig_diff := sqrt(diff * diff + 4.0 * sxy * sxy)
			var lam1 := (sxx + syy + eig_diff) * 0.5
			var lam2 := maxf(1.0, (sxx + syy - eig_diff) * 0.5)
			if lam1 / lam2 > 1.45:
				angle_rad = 0.5 * atan2(2.0 * sxy, diff)
		# Mantener texto legible de izquierda a derecha (limitar inclinacion a +-42 grados)
		angle_rad = clampf(angle_rad, deg_to_rad(-42.0), deg_to_rad(42.0))
		var axis_u := Vector2(cos(angle_rad), sin(angle_rad))
		var axis_v := Vector2(-axis_u.y, axis_u.x)

		# Extension proyectada a lo largo del eje principal y grosor transversal
		var u_min := 1e9
		var u_max := -1e9
		var v_min := 1e9
		var v_max := -1e9
		for pid in best_comp:
			var p: Dictionary = GameData.provinces[pid]
			var cc: Array = p.get("centroid", [cx, cy])
			var bb: Array = p.get("bbox", [cc[0] - 10.0, cc[1] - 10.0, cc[0] + 10.0, cc[1] + 10.0])
			var corners := [
				Vector2(float(bb[0]), float(bb[1])),
				Vector2(float(bb[2]), float(bb[1])),
				Vector2(float(bb[2]), float(bb[3])),
				Vector2(float(bb[0]), float(bb[3])),
			]
			for pt in corners:
				var rel: Vector2 = pt - Vector2(cx, cy)
				var pu := rel.dot(axis_u)
				var pv := rel.dot(axis_v)
				u_min = minf(u_min, pu)
				u_max = maxf(u_max, pu)
				v_min = minf(v_min, pv)
				v_max = maxf(v_max, pv)

		var span_px := maxf(18.0, (u_max - u_min) * 0.56)
		var thick_px := maxf(10.0, (v_max - v_min) * 0.44)

		var disp_name: String = GameData.country_name(tag).to_upper().trim_prefix("LOS ").trim_prefix("LAS ")
		if disp_name.length() > 14:
			disp_name = disp_name.replace("IMPERIO ", "").replace("ESTADOS ", "EST. ").replace("ESTADO ", "").replace("ORDEN ", "ORD. ").replace("LOS ", "")

		# Calcular pixel_size en mundo 3D para que el texto quepa limpiamente DENTRO de las fronteras
		var world_span := span_px * float(_map.WORLD_SCALE)
		var world_thick := thick_px * float(_map.WORLD_SCALE)
		var font_px: int = 72
		var text_w: float = _font.get_string_size(disp_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		var psize_by_w: float = world_span / maxf(text_w, 1.0)
		var psize_by_h := (world_thick * 0.52) / float(font_px)
		var psize := clampf(minf(psize_by_w, psize_by_h), 0.0075, 0.055)

		# Muestrear rejilla 5x3 sobre toda la huella del texto para evitar cualquier recorte en cumbres 3D
		var max_h := 0.0
		var half_span := span_px * 0.46
		var half_thick := thick_px * 0.30
		for si in range(-2, 3):
			for ti in range(-1, 2):
				var spx := Vector2(cx, cy) + axis_u * (half_span * float(si) * 0.5) + axis_v * (half_thick * float(ti))
				var sh: float = float(_map.get_terrain_height_px(spx))
				if sh > max_h:
					max_h = sh

		var wpos := Vector3(cx * float(_map.WORLD_SCALE), max_h + 0.46, cy * float(_map.WORLD_SCALE))

		var lbl: Label3D
		if _labels.has(tag) and is_instance_valid(_labels[tag]):
			lbl = _labels[tag]
		else:
			lbl = Label3D.new()
			lbl.name = "Lbl_" + tag
			lbl.font = _font
			lbl.font_size = font_px
			lbl.outline_size = 7
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.shaded = false
			lbl.double_sided = false
			lbl.no_depth_test = false
			lbl.render_priority = 5
			lbl.alpha_cut = Label3D.ALPHA_CUT_DISABLED
			lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			add_child(lbl)
			_labels[tag] = lbl

		lbl.text = disp_name
		lbl.pixel_size = psize
		lbl.position = wpos
		lbl.extra_cull_margin = 32.0
		lbl.set_meta("base_wx", wpos.x)
		# Plano XZ: -90 en X para acostar sobre el terreno; -angle_rad en Y para girar en el mapa
		lbl.rotation = Vector3(-PI * 0.5, -angle_rad, 0.0)

		# Zoom minimo para mostrar segun tamaño del pais (sin saturar HRE/Italia desde lejos)
		var min_zoom: float = 0.16
		if best_area < 1300.0:
			min_zoom = 1.32
		elif best_area < 2900.0:
			min_zoom = 1.06
		elif best_area < 6500.0:
			min_zoom = 0.62
		elif best_area < 24000.0:
			min_zoom = 0.42

		_label_meta[tag] = {
			"text": disp_name,
			"center_px": Vector2(cx, cy),
			"world_pos": wpos,
			"span_px": span_px,
			"area": best_area,
			"prov_count": best_comp.size(),
			"min_zoom": min_zoom,
		}

	var cam := get_viewport().get_camera_3d()
	var z := 1.2
	if cam != null and cam.has_method("get_zoom_scalar"):
		z = float(cam.get_zoom_scalar())
	_last_zoom = z
	update_zoom_visibility(z)


func update_zoom_visibility(zoom_level: float) -> void:
	for tag_v in _labels:
		var tag := str(tag_v)
		var lbl: Label3D = _labels[tag]
		if not is_instance_valid(lbl):
			continue
		var meta: Dictionary = _label_meta.get(tag, {})
		var min_z := float(meta.get("min_zoom", 0.5))
		var fade_in: float = smoothstep(min_z, min_z + 0.26, zoom_level)
		# La capa de provincias y mares toma el relevo desde z = 1.55.
		var close_fade: float = 1.0 - smoothstep(1.40, 1.88, zoom_level)
		var alpha: float = fade_in * close_fade * 0.97
		lbl.visible = alpha > 0.04
		if lbl.visible:
			lbl.modulate = Color(Color("18120b"), alpha)
			lbl.outline_modulate = Color(Color("f3e5c1"), alpha * 0.78)


func get_label_info(tag: String) -> Dictionary:
	if _dirty:
		rebuild_labels()
	return _label_meta.get(tag, {}).duplicate(true)


func get_label_count() -> int:
	if _dirty:
		rebuild_labels()
	return _labels.size()
