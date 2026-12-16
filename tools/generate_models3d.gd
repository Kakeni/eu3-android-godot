extends SceneTree
## Genera mallas 3D historicas esculpidas y articuladas (low-poly ligero para Android ARM64 / gl_compatibility)
## en res://assets/models3d/: soldados articulados, caballeria con jinete, cañon con artillero y carracas curvadas.

# --- Primitivas de esculpido organico (lathe suave, loft por secciones, velas curvadas y cajas) ---

func _add_tri_flat(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	st.set_color(col)
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(b)
	st.set_normal(n); st.add_vertex(c)


func _add_quad_smooth(st: SurfaceTool, p00: Vector3, p10: Vector3, p11: Vector3, p01: Vector3,
		n00: Vector3, n10: Vector3, n11: Vector3, n01: Vector3, c0: Color, c1: Color) -> void:
	st.set_color(c0); st.set_normal(n00); st.add_vertex(p00)
	st.set_color(c0); st.set_normal(n10); st.add_vertex(p10)
	st.set_color(c1); st.set_normal(n11); st.add_vertex(p11)
	st.set_color(c0); st.set_normal(n00); st.add_vertex(p00)
	st.set_color(c1); st.set_normal(n11); st.add_vertex(p11)
	st.set_color(c1); st.set_normal(n01); st.add_vertex(p01)


func _add_box(st: SurfaceTool, center: Vector3, sz: Vector3, col: Color, rot_y: float = 0.0, rot_x: float = 0.0, rot_z: float = 0.0) -> void:
	var hs := sz * 0.5
	var b := Basis.from_euler(Vector3(rot_x, rot_y, rot_z))
	var corners: Array[Vector3] = [
		Vector3(-hs.x, -hs.y, -hs.z), Vector3(hs.x, -hs.y, -hs.z),
		Vector3(hs.x, hs.y, -hs.z), Vector3(-hs.x, hs.y, -hs.z),
		Vector3(-hs.x, -hs.y, hs.z), Vector3(hs.x, -hs.y, hs.z),
		Vector3(hs.x, hs.y, hs.z), Vector3(-hs.x, hs.y, hs.z),
	]
	for i in corners.size():
		corners[i] = center + b * corners[i]
	var faces: Array = [
		[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7],
		[1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0],
	]
	st.set_color(col)
	for f_v in faces:
		var f: Array = f_v
		var v0: Vector3 = corners[int(f[0])]
		var v1: Vector3 = corners[int(f[1])]
		var v2: Vector3 = corners[int(f[2])]
		var v3: Vector3 = corners[int(f[3])]
		var n: Vector3 = (v2 - v0).cross(v1 - v0).normalized()
		st.set_normal(n)
		st.add_vertex(v0); st.add_vertex(v1); st.add_vertex(v2)
		st.add_vertex(v0); st.add_vertex(v2); st.add_vertex(v3)


func _add_cyl(st: SurfaceTool, base_pos: Vector3, r_bot: float, r_top: float, height: float, segs: int, col: Color, rot_x: float = 0.0, rot_z: float = 0.0) -> void:
	var b := Basis.from_euler(Vector3(rot_x, 0.0, rot_z))
	st.set_color(col)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var p0 := base_pos + b * Vector3(c0 * r_bot, 0.0, s0 * r_bot)
		var p1 := base_pos + b * Vector3(c1 * r_bot, 0.0, s1 * r_bot)
		var p2 := base_pos + b * Vector3(c1 * r_top, height, s1 * r_top)
		var p3 := base_pos + b * Vector3(c0 * r_top, height, s0 * r_top)
		var n0 := (b * Vector3(c0, 0.0, s0)).normalized()
		var n1 := (b * Vector3(c1, 0.0, s1)).normalized()
		st.set_normal(n0); st.add_vertex(p0)
		st.set_normal(n1); st.add_vertex(p1)
		st.set_normal(n1); st.add_vertex(p2)
		if r_top > 0.001:
			st.set_normal(n0); st.add_vertex(p0)
			st.set_normal(n1); st.add_vertex(p2)
			st.set_normal(n0); st.add_vertex(p3)
	if r_top > 0.001:
		var tc := base_pos + b * Vector3(0.0, height, 0.0)
		var tn := (b * Vector3.UP).normalized()
		st.set_normal(tn)
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var q0 := base_pos + b * Vector3(cos(a0) * r_top, height, sin(a0) * r_top)
			var q1 := base_pos + b * Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
			st.add_vertex(tc); st.add_vertex(q1); st.add_vertex(q0)


# Torneado organico suave a partir de anillos [y, rx, rz, z_off, col]
func _add_lathe(st: SurfaceTool, rings: Array, segs: int, origin: Vector3 = Vector3.ZERO, euler: Vector3 = Vector3.ZERO, cap_bottom: bool = true, cap_top: bool = true) -> void:
	var b := Basis.from_euler(euler)
	var n_rings := rings.size()
	if n_rings < 2:
		return
	var pts: Array = []
	var cols: Array[Color] = []
	for ri in n_rings:
		var r: Array = rings[ri]
		var yy: float = float(r[0])
		var rx: float = float(r[1])
		var rz: float = float(r[2])
		var zoff: float = float(r[3])
		cols.append(r[4] as Color)
		var ring_pts: Array[Vector3] = []
		for si in segs:
			var ang := TAU * float(si) / float(segs)
			var lp := Vector3(cos(ang) * rx, yy, sin(ang) * rz + zoff)
			ring_pts.append(origin + b * lp)
		pts.append(ring_pts)

	for ri in range(n_rings - 1):
		var r0: Array[Vector3] = pts[ri]
		var r1: Array[Vector3] = pts[ri + 1]
		var c0: Color = cols[ri]
		var c1: Color = cols[ri + 1]
		var ring_d0: Array = rings[ri]
		var ring_d1: Array = rings[ri + 1]
		var dy: float = float(ring_d1[0]) - float(ring_d0[0])
		var dr: float = ((float(ring_d1[1]) + float(ring_d1[2])) - (float(ring_d0[1]) + float(ring_d0[2]))) * 0.5
		var slope_y: float = -dr / maxf(absf(dy), 0.02)
		var y_sign: float = 1.0 if dy >= 0.0 else -1.0
		for si in segs:
			var s_next := (si + 1) % segs
			var a0 := TAU * float(si) / float(segs)
			var a1 := TAU * float(s_next) / float(segs)
			var n0 := (b * Vector3(cos(a0), slope_y * y_sign, sin(a0))).normalized()
			var n1 := (b * Vector3(cos(a1), slope_y * y_sign, sin(a1))).normalized()
			if dy >= 0.0:
				_add_quad_smooth(st, r0[si], r0[s_next], r1[s_next], r1[si], n0, n1, n1, n0, c0, c1)
			else:
				_add_quad_smooth(st, r0[s_next], r0[si], r1[si], r1[s_next], n1, n0, n0, n1, c0, c1)

	if cap_bottom:
		var r0_d: Array = rings[0]
		if float(r0_d[1]) > 0.004 or float(r0_d[2]) > 0.004:
			var bc := origin + b * Vector3(0.0, float(r0_d[0]), float(r0_d[3]))
			var bn := (b * Vector3.DOWN).normalized()
			var r0_p: Array[Vector3] = pts[0]
			st.set_color(cols[0]); st.set_normal(bn)
			for si in segs:
				var sn := (si + 1) % segs
				st.add_vertex(bc); st.add_vertex(r0_p[si]); st.add_vertex(r0_p[sn])

	if cap_top:
		var rt_d: Array = rings[n_rings - 1]
		if float(rt_d[1]) > 0.004 or float(rt_d[2]) > 0.004:
			var tc := origin + b * Vector3(0.0, float(rt_d[0]), float(rt_d[3]))
			var tn := (b * Vector3.UP).normalized()
			var rt_p: Array[Vector3] = pts[n_rings - 1]
			st.set_color(cols[n_rings - 1]); st.set_normal(tn)
			for si in segs:
				var sn := (si + 1) % segs
				st.add_vertex(tc); st.add_vertex(rt_p[sn]); st.add_vertex(rt_p[si])


# Esfera/ovoide suave (cabezas, hombreras, remates, pomos)
func _add_ellipsoid(st: SurfaceTool, center: Vector3, radii: Vector3, segs: int, stacks: int, col: Color, euler: Vector3 = Vector3.ZERO) -> void:
	var rings: Array = []
	for i in range(stacks + 1):
		var t := float(i) / float(stacks)
		var phi := -PI * 0.5 + t * PI
		var yy := sin(phi) * radii.y
		var c := maxf(0.003, cos(phi))
		var shade := 0.88 + 0.14 * t
		rings.append([yy, c * radii.x, c * radii.z, 0.0, col * shade])
	_add_lathe(st, rings, segs, center, euler, false, false)


# Loft por secciones elipticas a lo largo de un eje/espina [pos: Vector3, rx: float, ry: float, col: Color]
func _add_spine_loft(st: SurfaceTool, sections: Array, segs: int, cap_ends: bool = true) -> void:
	var n := sections.size()
	if n < 2:
		return
	var rings_pts: Array = []
	var rings_norms: Array = []
	var cols: Array[Color] = []
	for i in n:
		var sec: Array = sections[i]
		var pos: Vector3 = sec[0]
		var rx: float = float(sec[1])
		var ry: float = float(sec[2])
		cols.append(sec[3] as Color)
		var fwd: Vector3
		if i == 0:
			fwd = ((sections[1][0] as Vector3) - pos).normalized()
		elif i == n - 1:
			fwd = (pos - (sections[i - 1][0] as Vector3)).normalized()
		else:
			fwd = ((sections[i + 1][0] as Vector3) - (sections[i - 1][0] as Vector3)).normalized()
		var up := Vector3.UP
		if absf(fwd.dot(up)) > 0.96:
			up = Vector3.FORWARD
		var right := up.cross(fwd).normalized()
		var real_up := fwd.cross(right).normalized()
		var rpts: Array[Vector3] = []
		var rns: Array[Vector3] = []
		for si in segs:
			var ang := TAU * float(si) / float(segs)
			var ca := cos(ang); var sa := sin(ang)
			var p := pos + right * (ca * rx) + real_up * (sa * ry)
			var nm := (right * (ca / maxf(rx, 0.01)) + real_up * (sa / maxf(ry, 0.01))).normalized()
			rpts.append(p)
			rns.append(nm)
		rings_pts.append(rpts)
		rings_norms.append(rns)

	for i in range(n - 1):
		var p0: Array[Vector3] = rings_pts[i]
		var p1: Array[Vector3] = rings_pts[i + 1]
		var n0: Array[Vector3] = rings_norms[i]
		var n1: Array[Vector3] = rings_norms[i + 1]
		var c0: Color = cols[i]
		var c1: Color = cols[i + 1]
		for si in segs:
			var sn := (si + 1) % segs
			_add_quad_smooth(st, p0[si], p1[si], p1[sn], p0[sn], n0[si], n1[si], n1[sn], n0[sn], c0, c1)

	if cap_ends:
		var p_first: Array[Vector3] = rings_pts[0]
		var c_first: Vector3 = sections[0][0]
		var n_first: Vector3 = (c_first - (sections[1][0] as Vector3)).normalized()
		st.set_color(cols[0]); st.set_normal(n_first)
		for si in segs:
			var sn := (si + 1) % segs
			st.add_vertex(c_first); st.add_vertex(p_first[sn]); st.add_vertex(p_first[si])
		var p_last: Array[Vector3] = rings_pts[n - 1]
		var c_last: Vector3 = sections[n - 1][0]
		var n_last: Vector3 = (c_last - (sections[n - 2][0] as Vector3)).normalized()
		st.set_color(cols[n - 1]); st.set_normal(n_last)
		for si in segs:
			var sn := (si + 1) % segs
			st.add_vertex(c_last); st.add_vertex(p_last[si]); st.add_vertex(p_last[sn])


# Vela curvada hinchada por el viento (doble cara con pliegues sutiles de lino crema, nunca blanca quemada)
func _add_curved_sail(st: SurfaceTool, center: Vector3, w_top: float, w_bot: float, height: float, belly: float, cols_n: int, rows_n: int, col_top: Color, col_bot: Color, rot_y: float = 0.0) -> void:
	var b := Basis.from_euler(Vector3(0.0, rot_y, 0.0))
	var grid: Array = []
	for iy in range(rows_n + 1):
		var v := float(iy) / float(rows_n) # 0 = arriba, 1 = abajo
		var y := (0.5 - v) * height
		var w := lerpf(w_top, w_bot, v)
		var v_bulge := sin(v * PI)
		var row_pts: Array[Vector3] = []
		for ix in range(cols_n + 1):
			var u := float(ix) / float(cols_n) # 0 = izq, 1 = der
			var x := (u - 0.5) * w
			var u_bulge := sin(u * PI)
			var z := belly * v_bulge * (0.35 + 0.65 * u_bulge)
			row_pts.append(center + b * Vector3(x, y, z))
		grid.append(row_pts)

	for iy in rows_n:
		var v0 := float(iy) / float(rows_n)
		var v1 := float(iy + 1) / float(rows_n)
		var c0 := col_top.lerp(col_bot, v0)
		var c1 := col_top.lerp(col_bot, v1)
		var r0: Array[Vector3] = grid[iy]
		var r1: Array[Vector3] = grid[iy + 1]
		for ix in cols_n:
			# Leve sombreado de costuras verticales de paño de lino
			var seam := 0.94 if (ix % 2 == 1) else 1.0
			var a: Vector3 = r0[ix]
			var bb: Vector3 = r0[ix + 1]
			var c: Vector3 = r1[ix + 1]
			var d: Vector3 = r1[ix]
			var n := (c - a).cross(bb - a).normalized()
			# Cara delantera (+Z)
			st.set_color(c0 * seam); st.set_normal(n); st.add_vertex(a)
			st.set_color(c0 * seam); st.set_normal(n); st.add_vertex(bb)
			st.set_color(c1 * seam); st.set_normal(n); st.add_vertex(c)
			st.set_color(c0 * seam); st.set_normal(n); st.add_vertex(a)
			st.set_color(c1 * seam); st.set_normal(n); st.add_vertex(c)
			st.set_color(c1 * seam); st.set_normal(n); st.add_vertex(d)
			# Cara trasera (-Z) ligeramente mas sombreada
			var back_mul := seam * 0.86
			st.set_color(c0 * back_mul); st.set_normal(-n); st.add_vertex(a)
			st.set_color(c1 * back_mul); st.set_normal(-n); st.add_vertex(c)
			st.set_color(c0 * back_mul); st.set_normal(-n); st.add_vertex(bb)
			st.set_color(c0 * back_mul); st.set_normal(-n); st.add_vertex(a)
			st.set_color(c1 * back_mul); st.set_normal(-n); st.add_vertex(d)
			st.set_color(c1 * back_mul); st.set_normal(-n); st.add_vertex(c)


func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	var arr := st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


func _mat_vcol(rough: float = 0.78, metal: float = 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	return m


# --- 1) SOLDADO HISTORICO ARTICULADO (TORSO/CABEZA/CASCO + PIERNAS + BRAZO ARMA + BRAZO ESCUDO/ESTANDARTE) ---

func _build_soldier_torso() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Origen en la cintura/cadera (y = 0.0 en local -> y = 0.64 en mundo). Altura total del personaje ~1.76u.

	# Surface 0: Casaca/tabardo, capa ondulada y penacho del casco (tintado con color de pais en runtime)
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Faldon/casaca entallada que cae sobre los muslos
	_add_lathe(st_cloth, [
		[-0.22, 0.25, 0.20, 0.0, Color(0.84, 0.84, 0.84)],
		[-0.10, 0.22, 0.17, 0.0, Color(0.92, 0.92, 0.92)],
		[0.04, 0.18, 0.14, 0.0, Color(0.96, 0.96, 0.96)],
		[0.14, 0.19, 0.14, 0.0, Color(0.90, 0.90, 0.90)],
	], 10)
	# Cuello/mangas de casaca asomando en hombros
	_add_ellipsoid(st_cloth, Vector3(-0.22, 0.45, 0.0), Vector3(0.09, 0.09, 0.09), 8, 5, Color(0.92, 0.92, 0.92))
	_add_ellipsoid(st_cloth, Vector3(0.22, 0.45, 0.0), Vector3(0.09, 0.09, 0.09), 8, 5, Color(0.92, 0.92, 0.92))
	# Capa historica curvada cayendo desde los hombros
	_add_curved_sail(st_cloth, Vector3(0.0, 0.15, -0.17), 0.36, 0.50, 0.72, -0.11, 4, 4, Color(0.96, 0.96, 0.96), Color(0.76, 0.76, 0.76))
	# Penacho de plumas elegante en el morrion
	_add_spine_loft(st_cloth, [
		[Vector3(0.0, 0.96, -0.02), 0.03, 0.03, Color(0.95, 0.95, 0.95)],
		[Vector3(0.0, 1.07, -0.10), 0.065, 0.055, Color(1.0, 1.0, 1.0)],
		[Vector3(0.0, 1.04, -0.22), 0.055, 0.045, Color(0.90, 0.90, 0.90)],
		[Vector3(0.0, 0.92, -0.29), 0.02, 0.02, Color(0.78, 0.78, 0.78)],
	], 6)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Armadura de acero (coraza/peto esculpido, hombreras redondeadas, gola y casco morrion con cresta)
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Coraza / peto anatomico ancho en pecho y entallado en cintura
	_add_lathe(st_steel, [
		[0.05, 0.17, 0.135, 0.01, Color(0.68, 0.71, 0.76)],
		[0.18, 0.21, 0.165, 0.02, Color(0.78, 0.81, 0.86)],
		[0.36, 0.25, 0.185, 0.025, Color(0.84, 0.87, 0.92)],
		[0.50, 0.23, 0.155, 0.01, Color(0.80, 0.83, 0.88)],
		[0.57, 0.13, 0.11, 0.0, Color(0.72, 0.75, 0.80)], # Gola del cuello
	], 10)
	# Hombreras redondeadas laminadas (izq y der)
	_add_ellipsoid(st_steel, Vector3(-0.26, 0.48, 0.0), Vector3(0.11, 0.10, 0.12), 8, 5, Color(0.78, 0.81, 0.86), Vector3(0.0, 0.0, 0.35))
	_add_ellipsoid(st_steel, Vector3(0.26, 0.48, 0.0), Vector3(0.11, 0.10, 0.12), 8, 5, Color(0.78, 0.81, 0.86), Vector3(0.0, 0.0, -0.35))
	# Casco Morrion español/renacentista: encajado sobre la frente con copa abovedada, ala curvada y cresta
	_add_lathe(st_steel, [
		[0.74, 0.155, 0.17, 0.0, Color(0.72, 0.75, 0.80)],
		[0.82, 0.15, 0.165, 0.0, Color(0.82, 0.85, 0.90)],
		[0.90, 0.115, 0.13, 0.0, Color(0.86, 0.89, 0.94)],
		[0.96, 0.055, 0.06, 0.0, Color(0.82, 0.85, 0.90)],
		[0.98, 0.006, 0.006, 0.0, Color(0.78, 0.81, 0.86)],
	], 10)
	# Ala curvada del morrion (baja a los lados y se levanta delante y detras)
	_add_box(st_steel, Vector3(0.0, 0.75, 0.15), Vector3(0.22, 0.030, 0.16), Color(0.76, 0.79, 0.84), 0.0, -0.34)
	_add_box(st_steel, Vector3(0.0, 0.75, -0.15), Vector3(0.22, 0.030, 0.16), Color(0.74, 0.77, 0.82), 0.0, 0.34)
	_add_box(st_steel, Vector3(0.0, 0.725, 0.0), Vector3(0.34, 0.026, 0.22), Color(0.72, 0.75, 0.80))
	# Cresta/peineta central del morrion
	_add_box(st_steel, Vector3(0.0, 0.98, 0.0), Vector3(0.034, 0.12, 0.24), Color(0.86, 0.89, 0.94))
	# Hebilla de cinturon
	_add_box(st_steel, Vector3(0.0, 0.04, 0.155), Vector3(0.08, 0.065, 0.03), Color(0.86, 0.74, 0.36))
	_commit_surface(mesh, st_steel, _mat_vcol(0.32, 0.72))

	# Surface 2: Cabeza/rostro, barba, cinturones de cuero y vaina de espada en la cadera
	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cuello y cabeza ovalada bien proporcionada
	_add_cyl(st_det, Vector3(0.0, 0.56, 0.0), 0.075, 0.07, 0.10, 8, Color(0.72, 0.56, 0.44))
	_add_ellipsoid(st_det, Vector3(0.0, 0.72, 0.015), Vector3(0.115, 0.135, 0.125), 10, 6, Color(0.78, 0.62, 0.48))
	# Nariz discreta y perilla/barba oscura de epoca
	_add_box(st_det, Vector3(0.0, 0.71, 0.135), Vector3(0.032, 0.048, 0.032), Color(0.75, 0.59, 0.46))
	_add_ellipsoid(st_det, Vector3(0.0, 0.64, 0.07), Vector3(0.085, 0.06, 0.07), 8, 4, Color(0.24, 0.16, 0.10))
	# Cinturon de cuero y tahali cruzado sobre la coraza
	_add_lathe(st_det, [
		[0.01, 0.195, 0.155, 0.008, Color(0.26, 0.16, 0.09)],
		[0.07, 0.195, 0.155, 0.008, Color(0.30, 0.19, 0.11)],
	], 10)
	_add_box(st_det, Vector3(0.0, 0.28, 0.02), Vector3(0.052, 0.50, 0.31), Color(0.27, 0.17, 0.10), 0.0, 0.0, 0.62)
	# Vaina de espada con empuñadura de cruz en el costado izquierdo
	_add_cyl(st_det, Vector3(-0.20, -0.26, -0.26), 0.022, 0.028, 0.54, 6, Color(0.22, 0.14, 0.09), 0.55, -0.15)
	_add_box(st_det, Vector3(-0.23, 0.16, 0.04), Vector3(0.12, 0.024, 0.024), Color(0.76, 0.64, 0.28), 0.2, 0.4)
	_commit_surface(mesh, st_det, _mat_vcol(0.80, 0.06))

	# Surface 3: Color secundario / ribete heraldico del pais (banda diagonal, faja cintura, pluma extra y ribete de capa)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Banda militar cruzada sobre la coraza en color secundario del pais
	_add_box(st_sec, Vector3(0.0, 0.29, 0.03), Vector3(0.082, 0.50, 0.34), Color(0.98, 0.98, 0.98), 0.0, 0.0, -0.58)
	# Faja de cintura y acuchillado de mangas
	_add_lathe(st_sec, [
		[0.02, 0.205, 0.165, 0.008, Color(0.94, 0.94, 0.94)],
		[0.09, 0.205, 0.165, 0.008, Color(1.00, 1.00, 1.00)],
	], 10)
	_add_ellipsoid(st_sec, Vector3(-0.22, 0.43, 0.03), Vector3(0.065, 0.065, 0.075), 6, 4, Color(0.96, 0.96, 0.96))
	_add_ellipsoid(st_sec, Vector3(0.22, 0.43, 0.03), Vector3(0.065, 0.065, 0.075), 6, 4, Color(0.96, 0.96, 0.96))
	# Penacho lateral secundario en el morrion + borde inferior de la capa
	_add_spine_loft(st_sec, [
		[Vector3(0.03, 0.97, -0.04), 0.026, 0.026, Color(0.96, 0.96, 0.96)],
		[Vector3(0.05, 1.11, -0.14), 0.058, 0.048, Color(1.00, 1.00, 1.00)],
		[Vector3(0.04, 1.02, -0.27), 0.024, 0.022, Color(0.88, 0.88, 0.88)],
	], 6)
	_add_box(st_sec, Vector3(0.0, -0.19, -0.21), Vector3(0.49, 0.065, 0.04), Color(0.96, 0.96, 0.96))
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


func _build_soldier_leg() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Origen en la articulacion de la cadera (y = 0.0 -> pie en y = -0.63)

	# Surface 0: Calzas/muslo en tela del pais
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.31, 0.075, 0.078, 0.0, Color(0.78, 0.78, 0.78)],
		[-0.14, 0.095, 0.098, 0.0, Color(0.88, 0.88, 0.88)],
		[0.02, 0.092, 0.092, 0.0, Color(0.84, 0.84, 0.84)],
	], 8)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Bota alta de cuero marron oscuro con vuelta en rodilla y pie definido
	var st_boot := SurfaceTool.new()
	st_boot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_boot, [
		[-0.61, 0.068, 0.076, 0.01, Color(0.19, 0.12, 0.07)],
		[-0.45, 0.066, 0.072, 0.0, Color(0.24, 0.15, 0.09)],
		[-0.30, 0.088, 0.092, 0.0, Color(0.28, 0.18, 0.11)], # Vuelta de la bota
		[-0.25, 0.096, 0.098, 0.0, Color(0.25, 0.16, 0.10)],
	], 8)
	# Empeine y punta de la bota hacia +Z
	_add_ellipsoid(st_boot, Vector3(0.0, -0.59, 0.065), Vector3(0.068, 0.048, 0.11), 8, 4, Color(0.20, 0.13, 0.08))
	_commit_surface(mesh, st_boot, _mat_vcol(0.78, 0.06))
	return mesh


func _build_soldier_arm_weapon() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Origen en el hombro derecho (posicionado en Vector3(0.26, 1.13, 0.0))

	# Surface 0: Manga abullonada en tela del pais
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_cloth, [
		[Vector3(0.0, 0.0, 0.0), 0.082, 0.082, Color(0.92, 0.92, 0.92)],
		[Vector3(0.04, -0.12, 0.03), 0.086, 0.086, Color(0.96, 0.96, 0.96)],
		[Vector3(0.06, -0.24, 0.06), 0.068, 0.068, Color(0.84, 0.84, 0.84)],
	], 8)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Brazalete y guantelete de acero + hoja de alabarda/pica forjada
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_steel, [
		[Vector3(0.06, -0.22, 0.06), 0.064, 0.064, Color(0.74, 0.78, 0.84)],
		[Vector3(0.08, -0.34, 0.17), 0.056, 0.056, Color(0.80, 0.84, 0.89)],
		[Vector3(0.09, -0.38, 0.25), 0.062, 0.056, Color(0.76, 0.80, 0.86)], # Guantelete
	], 8)
	# Hoja de alabarda renacentista (punta de lanza + hacha frontal + pico trasero)
	var hx := 0.09
	var hz := 0.27
	# Punta de lanza superior
	_add_lathe(st_steel, [
		[0.72, 0.036, 0.036, 0.0, Color(0.74, 0.78, 0.84)],
		[0.86, 0.042, 0.018, 0.0, Color(0.86, 0.90, 0.95)],
		[1.22, 0.004, 0.004, 0.0, Color(0.92, 0.95, 0.98)],
	], 6, Vector3(hx, 0.0, hz))
	# Hoja de hacha orientada hacia +Z
	_add_box(st_steel, Vector3(hx, 0.79, hz + 0.12), Vector3(0.022, 0.22, 0.18), Color(0.84, 0.88, 0.93), 0.0, -0.14)
	# Gancho/pico trasero orientado hacia -Z
	_add_box(st_steel, Vector3(hx, 0.81, hz - 0.09), Vector3(0.022, 0.065, 0.13), Color(0.78, 0.82, 0.88), 0.0, 0.30)
	_commit_surface(mesh, st_steel, _mat_vcol(0.30, 0.74))

	# Surface 2: Asta de nogal de la alabarda
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_wood, Vector3(hx, -1.04, hz), 0.026, 0.024, 1.80, 8, Color(0.40, 0.25, 0.13))
	_add_cyl(st_wood, Vector3(hx, -1.06, hz), 0.032, 0.026, 0.06, 6, Color(0.55, 0.56, 0.58)) # Regaton metalico
	_commit_surface(mesh, st_wood, _mat_vcol(0.78, 0.10))

	# Surface 3: Bocamanga y borla de alabarda en color secundario del pais
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_sec, Vector3(hx, 0.64, hz), 0.052, 0.030, 0.10, 6, Color(0.98, 0.98, 0.98))
	_add_ellipsoid(st_sec, Vector3(0.055, -0.22, 0.055), Vector3(0.082, 0.042, 0.082), 8, 4, Color(0.96, 0.96, 0.96))
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


func _build_soldier_arm_shield() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Origen en el hombro izquierdo (posicionado en Vector3(-0.26, 1.13, 0.0))

	# Surface 0: Manga + cara pintada del escudo heraldico (color de pais)
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_cloth, [
		[Vector3(0.0, 0.0, 0.0), 0.082, 0.082, Color(0.92, 0.92, 0.92)],
		[Vector3(-0.04, -0.12, 0.03), 0.086, 0.086, Color(0.96, 0.96, 0.96)],
		[Vector3(-0.06, -0.24, 0.07), 0.068, 0.068, Color(0.84, 0.84, 0.84)],
	], 8)
	# Escudo medieval/renacentista tipo gota/broquel llevado en el brazo izquierdo
	_add_box(st_cloth, Vector3(-0.14, -0.28, 0.15), Vector3(0.045, 0.34, 0.28), Color(0.96, 0.96, 0.96), 0.32, 0.0, -0.08)
	_add_box(st_cloth, Vector3(-0.13, -0.46, 0.15), Vector3(0.042, 0.15, 0.18), Color(0.86, 0.86, 0.86), 0.32, 0.0, -0.08)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.80, 0.04))

	# Surface 1: Guantelete de acero + borde metalico y umbo central del escudo
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_steel, [
		[Vector3(-0.06, -0.22, 0.07), 0.062, 0.062, Color(0.74, 0.78, 0.84)],
		[Vector3(-0.08, -0.33, 0.15), 0.056, 0.056, Color(0.80, 0.84, 0.89)],
	], 8)
	# Marco y umbo metalico del escudo
	_add_box(st_steel, Vector3(-0.125, -0.28, 0.15), Vector3(0.032, 0.38, 0.32), Color(0.72, 0.75, 0.80), 0.32, 0.0, -0.08)
	_add_ellipsoid(st_steel, Vector3(-0.175, -0.29, 0.16), Vector3(0.04, 0.065, 0.065), 8, 4, Color(0.86, 0.74, 0.34))
	_commit_surface(mesh, st_steel, _mat_vcol(0.32, 0.72))

	# Surface 2: Asta dorada de estandarte sostenida por la mano izquierda + remate de lanza
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_wood, Vector3(-0.10, -1.04, 0.04), 0.025, 0.022, 2.24, 6, Color(0.50, 0.34, 0.16))
	_add_lathe(st_wood, [
		[1.18, 0.048, 0.048, 0.0, Color(0.86, 0.70, 0.24)],
		[1.24, 0.062, 0.062, 0.0, Color(0.92, 0.76, 0.28)],
		[1.36, 0.008, 0.008, 0.0, Color(0.88, 0.72, 0.24)],
	], 6, Vector3(-0.10, 0.0, 0.04))
	_commit_surface(mesh, st_wood, _mat_vcol(0.55, 0.35))

	# Surface 3: Cruz/emblema heraldico del escudo y bocamanga en color secundario del pais
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_sec, Vector3(-0.165, -0.31, 0.155), Vector3(0.020, 0.34, 0.075), Color(0.98, 0.98, 0.98), 0.32, 0.0, -0.08)
	_add_box(st_sec, Vector3(-0.165, -0.28, 0.155), Vector3(0.020, 0.075, 0.24), Color(0.98, 0.98, 0.98), 0.32, 0.0, -0.08)
	_add_ellipsoid(st_sec, Vector3(-0.055, -0.22, 0.062), Vector3(0.080, 0.042, 0.080), 8, 4, Color(0.96, 0.96, 0.96))
	_commit_surface(mesh, st_sec, _mat_vcol(0.80, 0.05))
	return mesh


# --- 2) CABALLERIA ESCULPIDA (CORCEL DE GUERRA CON GUALDRAPA + JINETE CON CORAZA Y LANZA) ---

func _build_cavalry_accent() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Gualdrapa heraldica del caballo, sobrevesta/capa y penacho del jinete (color del pais)
	var st_team := SurfaceTool.new()
	st_team.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Gualdrapa/manta heraldica sobre grupa y pecho del caballo
	_add_curved_sail(st_team, Vector3(0.0, 0.62, -0.24), 0.44, 0.50, 0.44, -0.06, 3, 3, Color(0.96, 0.96, 0.96), Color(0.82, 0.82, 0.82), PI * 0.5)
	_add_box(st_team, Vector3(0.0, 0.68, -0.20), Vector3(0.42, 0.28, 0.50), Color(0.94, 0.94, 0.94))
	_add_box(st_team, Vector3(0.0, 0.66, 0.34), Vector3(0.34, 0.26, 0.22), Color(0.92, 0.92, 0.92), 0.0, 0.20)
	# Sobrevesta y capa del jinete
	_add_lathe(st_team, [
		[0.82, 0.18, 0.16, 0.0, Color(0.88, 0.88, 0.88)],
		[1.02, 0.16, 0.14, 0.0, Color(0.96, 0.96, 0.96)],
	], 8, Vector3(0.0, 0.0, -0.04))
	_add_curved_sail(st_team, Vector3(0.0, 1.04, -0.22), 0.28, 0.40, 0.48, -0.12, 3, 3, Color(0.96, 0.96, 0.96), Color(0.78, 0.78, 0.78))
	# Penacho del jinete y banderin triangular de la lanza
	_add_spine_loft(st_team, [
		[Vector3(0.0, 1.54, -0.04), 0.025, 0.025, Color(0.96, 0.96, 0.96)],
		[Vector3(0.0, 1.62, -0.14), 0.05, 0.04, Color(1.0, 1.0, 1.0)],
		[Vector3(0.0, 1.54, -0.24), 0.015, 0.015, Color(0.82, 0.82, 0.82)],
	], 5)
	_add_box(st_team, Vector3(0.24, 1.52, 0.74), Vector3(0.02, 0.14, 0.32), Color(0.98, 0.98, 0.98), 0.0, 0.20)
	_commit_surface(mesh, st_team, _mat_vcol(0.82, 0.0))

	# Surface 1: Acero del jinete (coraza, hombreras, morrion, testera del caballo y punta de lanza)
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_steel, [
		[0.94, 0.16, 0.13, 0.0, Color(0.72, 0.76, 0.82)],
		[1.14, 0.20, 0.15, 0.01, Color(0.84, 0.87, 0.92)],
		[1.28, 0.18, 0.13, 0.0, Color(0.78, 0.82, 0.88)],
	], 8, Vector3(0.0, 0.0, -0.02))
	_add_ellipsoid(st_steel, Vector3(-0.21, 1.21, -0.02), Vector3(0.09, 0.08, 0.09), 6, 4, Color(0.78, 0.82, 0.88))
	_add_ellipsoid(st_steel, Vector3(0.21, 1.21, -0.02), Vector3(0.09, 0.08, 0.09), 6, 4, Color(0.78, 0.82, 0.88))
	# Casco morrion del jinete
	_add_lathe(st_steel, [
		[1.40, 0.135, 0.15, 0.0, Color(0.76, 0.80, 0.86)],
		[1.52, 0.11, 0.125, 0.0, Color(0.86, 0.89, 0.94)],
		[1.58, 0.01, 0.01, 0.0, Color(0.82, 0.85, 0.90)],
	], 8, Vector3(0.0, 0.0, -0.02))
	_add_box(st_steel, Vector3(0.0, 1.56, -0.02), Vector3(0.028, 0.10, 0.22), Color(0.86, 0.89, 0.94))
	# Testera metalica en la frente del caballo
	_add_box(st_steel, Vector3(0.0, 1.15, 0.63), Vector3(0.11, 0.06, 0.24), Color(0.76, 0.80, 0.86), 0.0, 0.42)
	# Punta de lanza
	_add_cyl(st_steel, Vector3(0.24, 1.66, 0.98), 0.032, 0.004, 0.30, 5, Color(0.88, 0.92, 0.96), 0.72)
	_commit_surface(mesh, st_steel, _mat_vcol(0.32, 0.72))

	# Surface 2: Caballo esculpido organico (cuerpo, cuello arqueado, cabeza, crin, cola, 4 patas, silla y asta de lanza)
	var st_horse := SurfaceTool.new()
	st_horse.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bay := Color(0.42, 0.23, 0.12)
	var bay_dk := Color(0.30, 0.16, 0.08)
	# Cuerpo organico del caballo (pecho -> lomo -> grupa)
	_add_spine_loft(st_horse, [
		[Vector3(0.0, 0.68, -0.52), 0.14, 0.15, bay_dk],
		[Vector3(0.0, 0.76, -0.34), 0.21, 0.22, bay],
		[Vector3(0.0, 0.74, 0.0), 0.19, 0.20, bay],
		[Vector3(0.0, 0.77, 0.32), 0.21, 0.23, bay * 1.06],
		[Vector3(0.0, 0.73, 0.48), 0.13, 0.15, bay],
	], 10)
	# Cuello arqueado + cabeza estilizada + hocico
	_add_spine_loft(st_horse, [
		[Vector3(0.0, 0.78, 0.36), 0.14, 0.16, bay],
		[Vector3(0.0, 0.98, 0.46), 0.11, 0.13, bay * 1.05],
		[Vector3(0.0, 1.15, 0.54), 0.095, 0.11, bay],
		[Vector3(0.0, 1.12, 0.68), 0.075, 0.08, bay_dk],
		[Vector3(0.0, 1.04, 0.80), 0.052, 0.056, bay_dk * 0.9],
	], 8)
	# Orejas y crin oscura
	_add_cyl(st_horse, Vector3(-0.06, 1.20, 0.52), 0.025, 0.005, 0.10, 4, bay_dk, -0.20)
	_add_cyl(st_horse, Vector3(0.06, 1.20, 0.52), 0.025, 0.005, 0.10, 4, bay_dk, -0.20)
	_add_box(st_horse, Vector3(0.0, 1.02, 0.40), Vector3(0.045, 0.34, 0.09), Color(0.14, 0.09, 0.06), 0.0, 0.38)
	# Cola fluida
	_add_spine_loft(st_horse, [
		[Vector3(0.0, 0.74, -0.50), 0.04, 0.04, Color(0.14, 0.09, 0.06)],
		[Vector3(0.0, 0.54, -0.62), 0.055, 0.055, Color(0.12, 0.08, 0.05)],
		[Vector3(0.0, 0.28, -0.66), 0.022, 0.022, Color(0.10, 0.07, 0.04)],
	], 6)
	# 4 patas estilizadas con rodillas y cascos oscuros (postura dinamica al trote)
	var legs: Array = [
		[Vector3(-0.13, 0.60, 0.34), Vector3(-0.13, 0.30, 0.40), Vector3(-0.13, 0.02, 0.38)],
		[Vector3(0.13, 0.60, 0.32), Vector3(0.13, 0.30, 0.28), Vector3(0.13, 0.02, 0.22)],
		[Vector3(-0.13, 0.60, -0.34), Vector3(-0.13, 0.30, -0.40), Vector3(-0.13, 0.02, -0.44)],
		[Vector3(0.13, 0.60, -0.32), Vector3(0.13, 0.30, -0.28), Vector3(0.13, 0.02, -0.26)],
	]
	for lg_v in legs:
		var lg: Array = lg_v
		_add_spine_loft(st_horse, [
			[lg[0], 0.068, 0.076, bay],
			[lg[1], 0.044, 0.048, bay_dk],
			[lg[2], 0.048, 0.052, Color(0.13, 0.10, 0.08)],
		], 6)
	# Rostro y botas del jinete + silla de cuero + asta de lanza
	_add_ellipsoid(st_horse, Vector3(0.0, 1.35, -0.01), Vector3(0.095, 0.11, 0.10), 8, 5, Color(0.76, 0.60, 0.47))
	_add_box(st_horse, Vector3(-0.20, 0.72, -0.02), Vector3(0.08, 0.34, 0.10), Color(0.22, 0.14, 0.08))
	_add_box(st_horse, Vector3(0.20, 0.72, -0.02), Vector3(0.08, 0.34, 0.10), Color(0.22, 0.14, 0.08))
	_add_cyl(st_horse, Vector3(0.24, 0.74, -0.14), 0.022, 0.015, 1.48, 6, Color(0.42, 0.26, 0.13), 0.72)
	_commit_surface(mesh, st_horse, _mat_vcol(0.78, 0.05))

	# Surface 3: Color secundario del pais en cenefa de gualdrapa, faja del jinete, penacho secundario y banderin de lanza
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_sec, Vector3(0.0, 0.55, -0.20), Vector3(0.44, 0.075, 0.52), Color(0.98, 0.98, 0.98))
	_add_box(st_sec, Vector3(0.0, 0.54, 0.35), Vector3(0.36, 0.070, 0.24), Color(0.98, 0.98, 0.98), 0.0, 0.20)
	_add_box(st_sec, Vector3(0.0, 1.12, 0.0), Vector3(0.072, 0.32, 0.29), Color(0.98, 0.98, 0.98), 0.0, 0.0, -0.58)
	_add_box(st_sec, Vector3(0.24, 1.44, 0.66), Vector3(0.024, 0.09, 0.24), Color(1.00, 1.00, 1.00), 0.0, 0.20)
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


# --- 3) CAÑON DE BRONCE SOBRE CUREÑA CON RUEDAS DE RADIOS + ARTILLERO HISTORICO AL LADO ---

func _add_spoked_wheel(st: SurfaceTool, center: Vector3, radius: float, thickness: float, wood_col: Color, iron_col: Color) -> void:
	# Aro exterior de madera/hierro (10 segmentos) + cubo + 6 radios reales
	var segs := 10
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var am := (a0 + a1) * 0.5
		var seg_len := 2.0 * radius * sin(PI / float(segs)) * 1.06
		var p := center + Vector3(0.0, cos(am) * radius, sin(am) * radius)
		_add_box(st, p, Vector3(thickness, 0.055, seg_len), iron_col, 0.0, am)
	_add_cyl(st, center + Vector3(-thickness * 0.65, 0.0, 0.0), 0.065, 0.065, thickness * 1.3, 8, wood_col, 0.0, -PI * 0.5)
	for s in 6:
		var ang := TAU * float(s) / 6.0
		var sp_pos := center + Vector3(0.0, cos(ang) * radius * 0.5, sin(ang) * radius * 0.5)
		_add_box(st, sp_pos, Vector3(thickness * 0.45, radius * 0.94, 0.032), wood_col, 0.0, ang)


func _build_cannon() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Casaca y banda del artillero (color del pais)
	var st_team := SurfaceTool.new()
	st_team.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gx := 0.50
	var gz := -0.06
	_add_lathe(st_team, [
		[0.44, 0.16, 0.13, 0.0, Color(0.84, 0.84, 0.84)],
		[0.64, 0.14, 0.12, 0.0, Color(0.94, 0.94, 0.94)],
		[0.88, 0.18, 0.14, 0.0, Color(0.98, 0.98, 0.98)],
		[0.98, 0.12, 0.10, 0.0, Color(0.88, 0.88, 0.88)],
	], 8, Vector3(gx, 0.0, gz))
	# Brazos del artillero
	_add_box(st_team, Vector3(gx - 0.18, 0.80, gz + 0.08), Vector3(0.09, 0.28, 0.09), Color(0.90, 0.90, 0.90), 0.0, -0.55, -0.25)
	_add_box(st_team, Vector3(gx + 0.18, 0.78, gz + 0.06), Vector3(0.09, 0.28, 0.09), Color(0.90, 0.90, 0.90), 0.0, -0.40, 0.20)
	_commit_surface(mesh, st_team, _mat_vcol(0.84, 0.0))

	# Surface 1: Tubo de cañon de bronce fundido con anillos de refuerzo, muñones y boca acampanada
	var st_bronze := SurfaceTool.new()
	st_bronze.begin(Mesh.PRIMITIVE_TRIANGLES)
	var br := Color(0.68, 0.54, 0.25)
	var br_dk := Color(0.54, 0.42, 0.19)
	# Eje a lo largo de +Z (rot_x = PI*0.47 para leve elevacion de tiro)
	_add_lathe(st_bronze, [
		[-0.44, 0.048, 0.048, 0.0, br_dk], # Cascabel trasero
		[-0.38, 0.028, 0.028, 0.0, br_dk],
		[-0.35, 0.135, 0.135, 0.0, br],    # Culata
		[-0.12, 0.125, 0.125, 0.0, br * 1.06],
		[-0.08, 0.138, 0.138, 0.0, br],    # Anillo de refuerzo
		[-0.04, 0.118, 0.118, 0.0, br],
		[0.24, 0.098, 0.098, 0.0, br * 1.06],
		[0.44, 0.084, 0.084, 0.0, br],
		[0.52, 0.118, 0.118, 0.0, br * 1.08], # Boca acampanada
		[0.56, 0.082, 0.082, 0.0, br_dk],
	], 10, Vector3(0.0, 0.40, 0.06), Vector3(PI * 0.46, 0.0, 0.0))
	# Muñones laterales de bronce
	_add_cyl(st_bronze, Vector3(-0.20, 0.39, 0.08), 0.036, 0.036, 0.40, 6, br_dk, 0.0, -PI * 0.5)
	_commit_surface(mesh, st_bronze, _mat_vcol(0.36, 0.68))

	# Surface 2: Cureña de roble, ruedas con radios, balas de hierro y cuerpo/sombrero del artillero
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var oak := Color(0.36, 0.22, 0.11)
	var iron := Color(0.24, 0.25, 0.27)
	# Gualderas gemelas de la cureña inclinadas hacia la cola trasera
	_add_box(st_wood, Vector3(-0.13, 0.26, -0.14), Vector3(0.07, 0.16, 0.88), oak, 0.0, 0.18)
	_add_box(st_wood, Vector3(0.13, 0.26, -0.14), Vector3(0.07, 0.16, 0.88), oak, 0.0, 0.18)
	_add_box(st_wood, Vector3(0.0, 0.22, 0.10), Vector3(0.46, 0.09, 0.12), oak) # Eje
	_add_box(st_wood, Vector3(0.0, 0.12, -0.50), Vector3(0.24, 0.08, 0.14), iron) # Contera
	# Dos ruedas con radios reales
	_add_spoked_wheel(st_wood, Vector3(-0.24, 0.24, 0.10), 0.24, 0.065, oak * 1.1, iron)
	_add_spoked_wheel(st_wood, Vector3(0.24, 0.24, 0.10), 0.24, 0.065, oak * 1.1, iron)
	# Piramide de balas de cañon junto a la cureña
	for bp in [Vector3(-0.34, 0.06, -0.34), Vector3(-0.23, 0.06, -0.34), Vector3(-0.28, 0.06, -0.25), Vector3(-0.28, 0.14, -0.31)]:
		_add_ellipsoid(st_wood, bp, Vector3(0.055, 0.055, 0.055), 6, 4, iron)

	# Artillero historico: piernas, botas, cabeza, sombrero de ala ancha y atacador/botafuego
	_add_cyl(st_wood, Vector3(gx - 0.07, 0.0, gz), 0.055, 0.06, 0.46, 6, Color(0.22, 0.14, 0.08))
	_add_cyl(st_wood, Vector3(gx + 0.07, 0.0, gz), 0.055, 0.06, 0.46, 6, Color(0.22, 0.14, 0.08))
	_add_ellipsoid(st_wood, Vector3(gx, 1.07, gz + 0.01), Vector3(0.09, 0.105, 0.095), 8, 5, Color(0.76, 0.60, 0.46))
	# Sombrero de fieltro de ala ancha de artillero
	_add_cyl(st_wood, Vector3(gx, 1.14, gz), 0.20, 0.19, 0.025, 8, Color(0.18, 0.14, 0.11), -0.08)
	_add_cyl(st_wood, Vector3(gx, 1.16, gz), 0.11, 0.085, 0.12, 8, Color(0.20, 0.15, 0.12))
	# Botafuego / atacador de madera sostenido junto al cañon
	_add_cyl(st_wood, Vector3(gx - 0.20, 0.18, gz + 0.20), 0.018, 0.016, 1.06, 6, Color(0.46, 0.30, 0.15), 0.22)
	_commit_surface(mesh, st_wood, _mat_vcol(0.80, 0.08))

	# Surface 3: Faja, bocamangas, cinta de sombrero y banda heraldica en cureña (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_sec, [
		[0.60, 0.155, 0.135, 0.0, Color(0.96, 0.96, 0.96)],
		[0.67, 0.155, 0.135, 0.0, Color(1.00, 1.00, 1.00)],
	], 8, Vector3(gx, 0.0, gz))
	_add_cyl(st_sec, Vector3(gx, 1.18, gz), 0.116, 0.110, 0.040, 8, Color(0.98, 0.98, 0.98))
	_add_box(st_sec, Vector3(-0.17, 0.27, -0.14), Vector3(0.022, 0.06, 0.74), Color(0.96, 0.96, 0.96), 0.0, 0.18)
	_add_box(st_sec, Vector3(0.17, 0.27, -0.14), Vector3(0.022, 0.06, 0.74), Color(0.96, 0.96, 0.96), 0.0, 0.18)
	_commit_surface(mesh, st_sec, _mat_vcol(0.80, 0.05))
	return mesh


func _build_banner_flag() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 6
	var rows := 3
	var w := 0.80
	var h := 0.56
	for iy in rows:
		var v0 := float(iy) / float(rows)
		var v1 := float(iy + 1) / float(rows)
		var y0 := (1.0 - v0) * h
		var y1 := (1.0 - v1) * h
		for ix in cols:
			var u0 := float(ix) / float(cols)
			var u1 := float(ix + 1) / float(cols)
			var x0 := u0 * w
			var x1 := u1 * w
			st.set_normal(Vector3(0, 0, 1))
			st.set_uv(Vector2(u0, v0)); st.add_vertex(Vector3(x0, y0, 0.0))
			st.set_uv(Vector2(u1, v0)); st.add_vertex(Vector3(x1, y0, 0.0))
			st.set_uv(Vector2(u1, v1)); st.add_vertex(Vector3(x1, y1, 0.0))
			st.set_uv(Vector2(u0, v0)); st.add_vertex(Vector3(x0, y0, 0.0))
			st.set_uv(Vector2(u1, v1)); st.add_vertex(Vector3(x1, y1, 0.0))
			st.set_uv(Vector2(u0, v1)); st.add_vertex(Vector3(x0, y1, 0.0))
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_surface(mesh, st, mat)
	return mesh


# --- 4) CARRACA / GALEON RENACENTISTA CON CASCO CURVADO, COFAS Y VELAS HINCHADAS DE LINO CREMA ---

func _add_curved_hull(st: SurfaceTool) -> void:
	# Estaciones de proa (+Z) a popa (-Z): [z, half_beam_bot, half_beam_mid, half_beam_top, y_keel, y_mid, y_rail]
	var stations: Array = [
		[-0.90, 0.16, 0.28, 0.24, 0.10, 0.34, 0.72], # Espejo de popa alto (alcazar)
		[-0.64, 0.24, 0.36, 0.31, 0.02, 0.28, 0.64], # Alcazar trasero
		[-0.36, 0.26, 0.40, 0.34, 0.00, 0.24, 0.46], # Cintura popa
		[0.02,  0.28, 0.42, 0.36, 0.00, 0.24, 0.42], # Cuaderna maestra (manga maxima)
		[0.42,  0.24, 0.36, 0.31, 0.02, 0.26, 0.48], # Amura delantera
		[0.72,  0.12, 0.22, 0.20, 0.08, 0.30, 0.56], # Castillo de proa
		[0.98,  0.015, 0.03, 0.03, 0.18, 0.36, 0.52], # Roda / proa afilada
	]
	var oak_dk := Color(0.24, 0.14, 0.075)
	var oak_md := Color(0.32, 0.19, 0.10)
	var oak_lt := Color(0.40, 0.25, 0.13)
	var deck_c := Color(0.48, 0.34, 0.20)

	# Construir anillos cerrados en U (babor -> quilla -> estribor) por estacion
	var profiles: Array = []
	for s_v in stations:
		var s: Array = s_v
		var zz: float = float(s[0])
		var wb: float = float(s[1])
		var wm: float = float(s[2])
		var wt: float = float(s[3])
		var yk: float = float(s[4])
		var ym: float = float(s[5])
		var yr: float = float(s[6])
		var ring: Array[Vector3] = [
			Vector3(-wt, yr, zz),
			Vector3(-wm, ym, zz),
			Vector3(-wb, yk + 0.05, zz),
			Vector3(0.0, yk, zz),
			Vector3(wb, yk + 0.05, zz),
			Vector3(wm, ym, zz),
			Vector3(wt, yr, zz),
		]
		profiles.append(ring)

	var pcols: Array[Color] = [oak_lt, oak_md, oak_dk, oak_dk * 0.85, oak_dk, oak_md, oak_lt]
	for i in range(profiles.size() - 1):
		var r0: Array[Vector3] = profiles[i]
		var r1: Array[Vector3] = profiles[i + 1]
		for k in range(r0.size() - 1):
			_add_tri_flat(st, r0[k], r1[k], r1[k + 1], pcols[k])
			_add_tri_flat(st, r0[k], r1[k + 1], r0[k + 1], pcols[k])
		# Cubierta interior entre babor y estribor
		var p_l0: Vector3 = r0[0] + Vector3(0.03, -0.06, 0.0)
		var p_r0: Vector3 = r0[6] + Vector3(-0.03, -0.06, 0.0)
		var p_l1: Vector3 = r1[0] + Vector3(0.03, -0.06, 0.0)
		var p_r1: Vector3 = r1[6] + Vector3(-0.03, -0.06, 0.0)
		_add_tri_flat(st, p_l0, p_r0, p_r1, deck_c)
		_add_tri_flat(st, p_l0, p_r1, p_l1, deck_c)

	# Tapa del espejo de popa (transom)
	var st_aft: Array[Vector3] = profiles[0]
	var aft_c := Vector3(0.0, 0.42, -0.90)
	for k in range(st_aft.size() - 1):
		_add_tri_flat(st, aft_c, st_aft[k + 1], st_aft[k], oak_md)

	# Ventanas ambarinas del alcazar y farol dorado de popa
	for wx in [-0.12, 0.0, 0.12]:
		_add_box(st, Vector3(wx, 0.56, -0.915), Vector3(0.07, 0.09, 0.03), Color(0.84, 0.68, 0.30))
	_add_cyl(st, Vector3(0.0, 0.72, -0.88), 0.02, 0.015, 0.16, 5, oak_lt)
	_add_ellipsoid(st, Vector3(0.0, 0.90, -0.88), Vector3(0.055, 0.075, 0.055), 6, 4, Color(0.90, 0.74, 0.28))

	# Portas de cañon laterales con bocas de bronce a babor y estribor
	for sx in [-1.0, 1.0]:
		for gz in [-0.36, -0.10, 0.16, 0.40]:
			_add_box(st, Vector3(sx * 0.38, 0.28, gz), Vector3(0.05, 0.065, 0.075), Color(0.11, 0.09, 0.08))
			_add_cyl(st, Vector3(sx * 0.39, 0.28, gz), 0.022, 0.018, 0.09, 5, Color(0.62, 0.48, 0.22), 0.0, -sx * PI * 0.5)


func _build_carrack() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var oak_mast := Color(0.38, 0.24, 0.12)
	var rope_col := Color(0.22, 0.17, 0.12)

	# Surface 0: Casco curvado de roble oscuro, bauprés, 3 mastiles con cofas, vergas y obenques
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_curved_hull(st_wood)
	# Espolon / bauprés inclinado en proa
	_add_cyl(st_wood, Vector3(0.0, 0.48, 0.88), 0.042, 0.016, 0.76, 6, oak_mast, 1.06)
	_add_box(st_wood, Vector3(0.0, 0.72, 1.28), Vector3(0.54, 0.026, 0.026), oak_mast) # Verga de cebadera

	# Mastil mayor (centro), trinquete (proa) y mesana (popa) + cofas redondas
	_add_cyl(st_wood, Vector3(0.0, 0.36, 0.04), 0.046, 0.022, 1.72, 8, oak_mast)
	_add_cyl(st_wood, Vector3(0.0, 1.48, 0.04), 0.13, 0.15, 0.08, 8, Color(0.32, 0.20, 0.10)) # Cofa mayor
	_add_cyl(st_wood, Vector3(0.0, 0.44, 0.56), 0.036, 0.018, 1.36, 7, oak_mast)
	_add_cyl(st_wood, Vector3(0.0, 1.24, 0.56), 0.10, 0.12, 0.07, 8, Color(0.32, 0.20, 0.10)) # Cofa trinquete
	_add_cyl(st_wood, Vector3(0.0, 0.62, -0.56), 0.030, 0.016, 1.02, 6, oak_mast)

	# Vergas horizontales y verga latina de mesana
	_add_box(st_wood, Vector3(0.0, 1.40, 0.08), Vector3(1.18, 0.036, 0.036), oak_mast) # Verga mayor
	_add_box(st_wood, Vector3(0.0, 1.84, 0.08), Vector3(0.76, 0.028, 0.028), oak_mast) # Verga gavia mayor
	_add_box(st_wood, Vector3(0.0, 1.18, 0.60), Vector3(0.88, 0.032, 0.032), oak_mast) # Verga trinquete
	_add_box(st_wood, Vector3(0.0, 1.54, 0.60), Vector3(0.56, 0.024, 0.024), oak_mast) # Verga velacho
	_add_cyl(st_wood, Vector3(0.0, 0.94, -0.84), 0.022, 0.016, 0.92, 5, oak_mast, 1.10) # Antena latina

	# Obenques / jarcias laterales sutiles
	for sx in [-1.0, 1.0]:
		_add_cyl(st_wood, Vector3(sx * 0.34, 0.40, 0.02), 0.012, 0.010, 1.12, 4, rope_col, 0.0, sx * 0.26)
		_add_cyl(st_wood, Vector3(sx * 0.28, 0.44, 0.54), 0.010, 0.008, 0.84, 4, rope_col, 0.0, sx * 0.24)
	_commit_surface(mesh, st_wood, _mat_vcol(0.80, 0.05))

	# Surface 1: Velas curvadas hinchadas en lino crema calido suave (rugosidad alta, CERO blanco quemado)
	var st_sail := SurfaceTool.new()
	st_sail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var linen_hi := Color(0.78, 0.73, 0.62)
	var linen_lo := Color(0.67, 0.61, 0.50)
	# Vela mayor + gavia mayor
	_add_curved_sail(st_sail, Vector3(0.0, 1.02, 0.10), 1.12, 1.02, 0.70, 0.20, 6, 4, linen_hi, linen_lo)
	_add_curved_sail(st_sail, Vector3(0.0, 1.66, 0.10), 0.70, 0.92, 0.34, 0.13, 5, 3, linen_hi, linen_lo)
	# Trinquete + velacho
	_add_curved_sail(st_sail, Vector3(0.0, 0.90, 0.62), 0.82, 0.74, 0.52, 0.16, 5, 4, linen_hi * 0.97, linen_lo)
	_add_curved_sail(st_sail, Vector3(0.0, 1.39, 0.62), 0.52, 0.68, 0.26, 0.10, 4, 3, linen_hi * 0.97, linen_lo)
	# Mesana y cebadera delantera
	_add_curved_sail(st_sail, Vector3(0.0, 1.12, -0.52), 0.56, 0.46, 0.44, 0.12, 4, 3, linen_hi * 0.95, linen_lo, 0.38)
	_add_curved_sail(st_sail, Vector3(0.0, 0.58, 1.29), 0.48, 0.42, 0.26, 0.09, 4, 3, linen_hi * 0.95, linen_lo)
	_commit_surface(mesh, st_sail, _mat_vcol(0.92, 0.0))

	# Surface 2: Franja heraldica elegante a lo largo de la regala + paveses + gallardetes (tintada con color de pais)
	var st_trim := SurfaceTool.new()
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		_add_box(st_trim, Vector3(sx * 0.37, 0.38, 0.02), Vector3(0.04, 0.08, 0.84), Color.WHITE)
		_add_box(st_trim, Vector3(sx * 0.30, 0.58, -0.60), Vector3(0.04, 0.08, 0.52), Color.WHITE)
		_add_box(st_trim, Vector3(sx * 0.24, 0.48, 0.64), Vector3(0.04, 0.07, 0.38), Color.WHITE)
	# Gallardetes en el trinquete y mesana
	_add_box(st_trim, Vector3(0.14, 1.76, 0.56), Vector3(0.28, 0.07, 0.02), Color.WHITE)
	_add_box(st_trim, Vector3(0.12, 1.60, -0.56), Vector3(0.24, 0.06, 0.02), Color.WHITE)
	_commit_surface(mesh, st_trim, _mat_vcol(0.72, 0.08))

	# Surface 3: Emblema heraldico / cruz sutil en la vela mayor + gallardetes secundarios y ribete de alcazar
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_sec, Vector3(0.0, 1.02, 0.295), Vector3(0.13, 0.48, 0.025), Color(0.96, 0.96, 0.96))
	_add_box(st_sec, Vector3(0.0, 1.05, 0.295), Vector3(0.46, 0.12, 0.025), Color(0.96, 0.96, 0.96))
	_add_box(st_sec, Vector3(0.0, 0.91, 0.775), Vector3(0.38, 0.09, 0.022), Color(0.96, 0.96, 0.96))
	_add_box(st_sec, Vector3(0.0, 0.68, -0.90), Vector3(0.46, 0.065, 0.045), Color(0.98, 0.98, 0.98))
	_add_box(st_sec, Vector3(0.15, 1.98, 0.04), Vector3(0.32, 0.06, 0.02), Color(0.98, 0.98, 0.98))
	_commit_surface(mesh, st_sec, _mat_vcol(0.76, 0.06))
	return mesh


# --- 4B) GALERA MEDITERRANEA (CASCO BAJO ALARGADO, REMOS VISIBLES Y VELAS LATINAS TRIANGULARES) ---

func _add_lateen_sail(st: SurfaceTool, p_peak: Vector3, p_tack: Vector3, p_clew: Vector3, belly: Vector3, col_hi: Color, col_lo: Color) -> void:
	# Vela triangular latina subdividida 3x3 con curvatura suave y doble cara
	var steps := 3
	for i in steps:
		var u0 := float(i) / float(steps)
		var u1 := float(i + 1) / float(steps)
		for j in (steps - i):
			var v0 := float(j) / float(steps)
			var v1 := float(j + 1) / float(steps)
			var w00 := 1.0 - u0 - v0
			var w10 := 1.0 - u1 - v0
			var w01 := 1.0 - u0 - v1
			var a := p_peak * u0 + p_tack * v0 + p_clew * w00 + belly * (4.0 * u0 * v0 * w00 * 3.0 + sin((u0 + v0) * PI) * 0.35)
			var b := p_peak * u1 + p_tack * v0 + p_clew * w10 + belly * (4.0 * u1 * v0 * w10 * 3.0 + sin((u1 + v0) * PI) * 0.35)
			var c := p_peak * u0 + p_tack * v1 + p_clew * w01 + belly * (4.0 * u0 * v1 * w01 * 3.0 + sin((u0 + v1) * PI) * 0.35)
			var col := col_hi.lerp(col_lo, 1.0 - u0)
			_add_tri_flat(st, a, b, c, col)
			_add_tri_flat(st, a, c, b, col * 0.88)
			if j + 1 < steps - i:
				var w11 := 1.0 - u1 - v1
				var d := p_peak * u1 + p_tack * v1 + p_clew * w11 + belly * (4.0 * u1 * v1 * w11 * 3.0 + sin((u1 + v1) * PI) * 0.35)
				_add_tri_flat(st, b, d, c, col * 0.96)
				_add_tri_flat(st, b, c, d, col * 0.85)


func _build_galley() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var oak_dk := Color(0.24, 0.14, 0.08)
	var oak_md := Color(0.34, 0.21, 0.11)
	var oak_lt := Color(0.44, 0.28, 0.14)
	var deck_c := Color(0.50, 0.36, 0.21)

	# Surface 0: Casco bajo y alargado de galera + espolon de proa + 14 remos visibles + 2 mastiles y antenas latinas
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations: Array = [
		[-1.12, 0.12, 0.20, 0.18, 0.08, 0.20, 0.38], # Toldilla de popa
		[-0.74, 0.17, 0.26, 0.24, 0.01, 0.16, 0.28],
		[-0.18, 0.19, 0.29, 0.26, 0.00, 0.15, 0.25], # Manga central baja
		[0.44,  0.17, 0.26, 0.23, 0.01, 0.16, 0.26],
		[0.90,  0.09, 0.16, 0.14, 0.05, 0.18, 0.29],
		[1.22,  0.02, 0.03, 0.03, 0.12, 0.22, 0.30], # Proa afilada
	]
	var profiles: Array = []
	for s_v in stations:
		var s: Array = s_v
		var zz: float = float(s[0])
		var wb: float = float(s[1]); var wm: float = float(s[2]); var wt: float = float(s[3])
		var yk: float = float(s[4]); var ym: float = float(s[5]); var yr: float = float(s[6])
		profiles.append([
			Vector3(-wt, yr, zz), Vector3(-wm, ym, zz), Vector3(-wb, yk + 0.03, zz),
			Vector3(0.0, yk, zz),
			Vector3(wb, yk + 0.03, zz), Vector3(wm, ym, zz), Vector3(wt, yr, zz),
		])
	var pcols: Array[Color] = [oak_lt, oak_md, oak_dk, oak_dk * 0.85, oak_dk, oak_md, oak_lt]
	for i in range(profiles.size() - 1):
		var r0: Array = profiles[i]
		var r1: Array = profiles[i + 1]
		for k in range(r0.size() - 1):
			_add_tri_flat(st_wood, r0[k], r1[k], r1[k + 1], pcols[k])
			_add_tri_flat(st_wood, r0[k], r1[k + 1], r0[k + 1], pcols[k])
		_add_tri_flat(st_wood, r0[0] + Vector3(0.02, -0.04, 0), r0[6] + Vector3(-0.02, -0.04, 0), r1[6] + Vector3(-0.02, -0.04, 0), deck_c)
		_add_tri_flat(st_wood, r0[0] + Vector3(0.02, -0.04, 0), r1[6] + Vector3(-0.02, -0.04, 0), r1[0] + Vector3(0.02, -0.04, 0), deck_c)
	# Espolon metalico de ataque en proa
	_add_cyl(st_wood, Vector3(0.0, 0.24, 1.12), 0.045, 0.012, 0.52, 6, Color(0.55, 0.46, 0.26), PI * 0.47)
	# Dos filas de 7 remos largos inclinados hacia el agua (babor y estribor)
	for sx in [-1.0, 1.0]:
		for oi in 7:
			var oz := -0.58 + float(oi) * 0.20
			_add_cyl(st_wood, Vector3(sx * 0.25, 0.22, oz), 0.016, 0.012, 0.62, 5, oak_lt, 0.08, -sx * 1.92)
			_add_box(st_wood, Vector3(sx * 0.80, 0.04, oz + 0.03), Vector3(0.14, 0.018, 0.05), oak_md, 0.0, 0.0, -sx * 0.25)
	# Dos mastiles con largas antenas latinas diagonales
	_add_cyl(st_wood, Vector3(0.0, 0.22, 0.12), 0.036, 0.018, 1.32, 7, oak_md)
	_add_cyl(st_wood, Vector3(0.0, 0.56, 0.72), 0.022, 0.016, 1.66, 6, oak_lt, -0.96) # Antena mayor
	_add_cyl(st_wood, Vector3(0.0, 0.24, -0.54), 0.028, 0.015, 0.96, 6, oak_md)
	_add_cyl(st_wood, Vector3(0.0, 0.46, -0.10), 0.018, 0.013, 1.18, 5, oak_lt, -0.98) # Antena popa
	_commit_surface(mesh, st_wood, _mat_vcol(0.80, 0.06))

	# Surface 1: Velas latinas triangulares en lino crema calido
	var st_sail := SurfaceTool.new()
	st_sail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var linen_hi := Color(0.80, 0.75, 0.63)
	var linen_lo := Color(0.68, 0.62, 0.51)
	_add_lateen_sail(st_sail, Vector3(0.0, 1.56, -0.52), Vector3(0.0, 0.54, 0.74), Vector3(0.0, 0.44, -0.44), Vector3(0.24, 0.04, 0.0), linen_hi, linen_lo)
	_add_lateen_sail(st_sail, Vector3(0.0, 1.18, -1.04), Vector3(0.0, 0.46, -0.12), Vector3(0.0, 0.42, -0.92), Vector3(0.18, 0.03, 0.0), linen_hi * 0.96, linen_lo)
	_commit_surface(mesh, st_sail, _mat_vcol(0.92, 0.0))

	# Surface 2: Toldo de popa y banda lateral del pais
	var st_trim := SurfaceTool.new()
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		_add_box(st_trim, Vector3(sx * 0.27, 0.25, 0.05), Vector3(0.032, 0.06, 1.38), Color.WHITE)
	_add_curved_sail(st_trim, Vector3(0.0, 0.44, -0.88), 0.34, 0.36, 0.38, 0.08, 3, 2, Color.WHITE, Color(0.86, 0.86, 0.86), 0.0)
	_commit_surface(mesh, st_trim, _mat_vcol(0.76, 0.06))

	# Surface 3: Gallardetes largos de galera y franja heraldica en vela latina / toldo (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_sec, Vector3(0.18, 0.86, 0.06), Vector3(0.026, 0.14, 0.66), Color(0.96, 0.96, 0.96), 0.0, -0.25)
	_add_box(st_sec, Vector3(0.0, 0.50, -0.88), Vector3(0.38, 0.055, 0.16), Color(0.98, 0.98, 0.98))
	_add_box(st_sec, Vector3(0.0, 1.48, -0.58), Vector3(0.025, 0.065, 0.44), Color(0.98, 0.98, 0.98))
	_add_box(st_sec, Vector3(0.0, 1.15, -0.96), Vector3(0.025, 0.055, 0.34), Color(0.98, 0.98, 0.98))
	_commit_surface(mesh, st_sec, _mat_vcol(0.76, 0.06))
	return mesh


# --- 4C) TRANSPORTE / COCA MERCANTE (CASCO ANCHO ROBUSTO, BARRILES EN CUBIERTA, 1-2 VELAS CUADRADAS) ---

func _build_transport() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var oak_dk := Color(0.26, 0.16, 0.09)
	var oak_md := Color(0.36, 0.22, 0.12)
	var oak_lt := Color(0.44, 0.28, 0.15)
	var deck_c := Color(0.50, 0.36, 0.22)

	# Surface 0: Casco panzudo y ancho de transporte + carga de barriles/cajas + 2 mastiles sencillos
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations: Array = [
		[-0.78, 0.24, 0.38, 0.34, 0.06, 0.28, 0.54], # Popa ancha
		[-0.46, 0.34, 0.50, 0.45, 0.00, 0.25, 0.44],
		[0.02,  0.38, 0.54, 0.48, 0.00, 0.24, 0.42], # Manga muy ancha
		[0.48,  0.32, 0.46, 0.40, 0.02, 0.26, 0.45],
		[0.80,  0.10, 0.20, 0.18, 0.10, 0.30, 0.48], # Proa roma mercante
	]
	var profiles: Array = []
	for s_v in stations:
		var s: Array = s_v
		var zz: float = float(s[0])
		var wb: float = float(s[1]); var wm: float = float(s[2]); var wt: float = float(s[3])
		var yk: float = float(s[4]); var ym: float = float(s[5]); var yr: float = float(s[6])
		profiles.append([
			Vector3(-wt, yr, zz), Vector3(-wm, ym, zz), Vector3(-wb, yk + 0.04, zz),
			Vector3(0.0, yk, zz),
			Vector3(wb, yk + 0.04, zz), Vector3(wm, ym, zz), Vector3(wt, yr, zz),
		])
	var pcols: Array[Color] = [oak_lt, oak_md, oak_dk, oak_dk * 0.85, oak_dk, oak_md, oak_lt]
	for i in range(profiles.size() - 1):
		var r0: Array = profiles[i]
		var r1: Array = profiles[i + 1]
		for k in range(r0.size() - 1):
			_add_tri_flat(st_wood, r0[k], r1[k], r1[k + 1], pcols[k])
			_add_tri_flat(st_wood, r0[k], r1[k + 1], r0[k + 1], pcols[k])
		_add_tri_flat(st_wood, r0[0] + Vector3(0.03, -0.05, 0), r0[6] + Vector3(-0.03, -0.05, 0), r1[6] + Vector3(-0.03, -0.05, 0), deck_c)
		_add_tri_flat(st_wood, r0[0] + Vector3(0.03, -0.05, 0), r1[6] + Vector3(-0.03, -0.05, 0), r1[0] + Vector3(0.03, -0.05, 0), deck_c)
	# Tapa popa y proa
	var aft_r: Array = profiles[0]
	for k in range(aft_r.size() - 1):
		_add_tri_flat(st_wood, Vector3(0.0, 0.30, -0.78), aft_r[k + 1], aft_r[k], oak_md)
	# Cajas y barriles de suministros en cubierta
	_add_box(st_wood, Vector3(-0.18, 0.44, -0.24), Vector3(0.22, 0.16, 0.22), Color(0.56, 0.40, 0.22))
	_add_box(st_wood, Vector3(0.18, 0.43, -0.20), Vector3(0.18, 0.14, 0.24), Color(0.48, 0.34, 0.19))
	_add_cyl(st_wood, Vector3(-0.16, 0.38, 0.26), 0.08, 0.08, 0.18, 6, Color(0.42, 0.26, 0.13))
	_add_cyl(st_wood, Vector3(0.16, 0.38, 0.26), 0.08, 0.08, 0.18, 6, Color(0.42, 0.26, 0.13))
	# Mastil mayor + trinquete compacto
	_add_cyl(st_wood, Vector3(0.0, 0.36, 0.02), 0.044, 0.022, 1.38, 8, oak_md)
	_add_box(st_wood, Vector3(0.0, 1.32, 0.06), Vector3(1.16, 0.036, 0.036), oak_md)
	_add_cyl(st_wood, Vector3(0.0, 0.40, 0.54), 0.030, 0.016, 0.92, 6, oak_md)
	_add_box(st_wood, Vector3(0.0, 0.98, 0.58), Vector3(0.68, 0.028, 0.028), oak_md)
	_commit_surface(mesh, st_wood, _mat_vcol(0.82, 0.04))

	# Surface 1: 2 velas cuadradas amplias de transporte
	var st_sail := SurfaceTool.new()
	st_sail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var linen_hi := Color(0.77, 0.72, 0.61)
	var linen_lo := Color(0.66, 0.60, 0.50)
	_add_curved_sail(st_sail, Vector3(0.0, 0.94, 0.08), 1.08, 1.04, 0.68, 0.22, 6, 4, linen_hi, linen_lo)
	_add_curved_sail(st_sail, Vector3(0.0, 0.74, 0.60), 0.62, 0.58, 0.42, 0.14, 4, 3, linen_hi * 0.96, linen_lo)
	_commit_surface(mesh, st_sail, _mat_vcol(0.92, 0.0))

	# Surface 2: Franja heraldica del pais en la borda
	var st_trim := SurfaceTool.new()
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		_add_box(st_trim, Vector3(sx * 0.49, 0.40, 0.02), Vector3(0.045, 0.09, 1.05), Color.WHITE)
	_commit_surface(mesh, st_trim, _mat_vcol(0.76, 0.06))

	# Surface 3: Emblema en vela mercante + gallardete secundario en mastil
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_sec, Vector3(0.0, 0.94, 0.295), Vector3(0.56, 0.14, 0.024), Color(0.96, 0.96, 0.96))
	_add_box(st_sec, Vector3(0.0, 0.94, 0.295), Vector3(0.14, 0.44, 0.024), Color(0.96, 0.96, 0.96))
	_add_box(st_sec, Vector3(0.14, 1.66, 0.02), Vector3(0.28, 0.065, 0.022), Color(0.98, 0.98, 0.98))
	_add_box(st_sec, Vector3(0.12, 1.26, 0.54), Vector3(0.22, 0.055, 0.020), Color(0.98, 0.98, 0.98))
	_commit_surface(mesh, st_sec, _mat_vcol(0.78, 0.05))
	return mesh


# --- 5) VARIANTES CULTURALES Y POR EPOCA DE SOLDADOS Y CABALLERIA (BLOQUE 3) ---

# 5A) Occidental Tardia (siglo XVII-XVIII, land_tech >= 18): Tricornio + Casaca larga + Mosquete con bayoneta
func _build_soldier_torso_western_late() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Casaca larga de epoca con faldones, solapas y escarapela del pais
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.28, 0.27, 0.22, 0.0, Color(0.84, 0.84, 0.84)],
		[-0.12, 0.23, 0.18, 0.0, Color(0.92, 0.92, 0.92)],
		[0.04, 0.18, 0.14, 0.0, Color(0.98, 0.98, 0.98)],
		[0.24, 0.22, 0.16, 0.01, Color(0.96, 0.96, 0.96)],
		[0.44, 0.24, 0.17, 0.01, Color(0.98, 0.98, 0.98)],
		[0.54, 0.18, 0.13, 0.0, Color(0.90, 0.90, 0.90)],
	], 10)
	_add_ellipsoid(st_cloth, Vector3(-0.23, 0.46, 0.0), Vector3(0.095, 0.09, 0.095), 8, 5, Color(0.94, 0.94, 0.94))
	_add_ellipsoid(st_cloth, Vector3(0.23, 0.46, 0.0), Vector3(0.095, 0.09, 0.095), 8, 5, Color(0.94, 0.94, 0.94))
	# Escarapela / pluma de color nacional en el tricornio
	_add_box(st_cloth, Vector3(-0.11, 0.92, 0.10), Vector3(0.06, 0.10, 0.06), Color(1.0, 1.0, 1.0))
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Botones dorados, gola metalica y galones del sombrero tricornio
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_steel, Vector3(0.0, 0.48, 0.155), Vector3(0.11, 0.06, 0.03), Color(0.86, 0.74, 0.34)) # Gola oficial
	for by in [0.14, 0.26, 0.38]:
		_add_box(st_steel, Vector3(-0.05, by, 0.165), Vector3(0.025, 0.025, 0.02), Color(0.88, 0.76, 0.34))
		_add_box(st_steel, Vector3(0.05, by, 0.165), Vector3(0.025, 0.025, 0.02), Color(0.88, 0.76, 0.34))
	# Ribete dorado en las 3 alas del tricornio
	_add_box(st_steel, Vector3(0.0, 0.90, 0.17), Vector3(0.26, 0.022, 0.028), Color(0.86, 0.74, 0.32))
	_commit_surface(mesh, st_steel, _mat_vcol(0.32, 0.72))

	# Surface 2: Cabeza, peluca/coleta empolvada, correajes cruzados crema y SOMBRERO TRICORNIO de fieltro negro
	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_det, Vector3(0.0, 0.54, 0.0), 0.072, 0.068, 0.11, 8, Color(0.74, 0.58, 0.46))
	_add_ellipsoid(st_det, Vector3(0.0, 0.72, 0.015), Vector3(0.112, 0.132, 0.122), 10, 6, Color(0.80, 0.64, 0.50))
	_add_box(st_det, Vector3(0.0, 0.71, 0.132), Vector3(0.030, 0.044, 0.030), Color(0.76, 0.60, 0.47))
	# Peluca / coleta trasera
	_add_ellipsoid(st_det, Vector3(0.0, 0.66, -0.10), Vector3(0.095, 0.10, 0.065), 8, 4, Color(0.74, 0.72, 0.68))
	# Sombrero Tricornio clasico (copa oscura + 3 alas triangulares dobladas hacia arriba)
	var felt := Color(0.14, 0.13, 0.15)
	_add_lathe(st_det, [
		[0.78, 0.145, 0.155, 0.0, felt],
		[0.89, 0.125, 0.135, 0.0, felt * 1.15],
		[0.95, 0.04, 0.04, 0.0, felt],
	], 9)
	# Tres picos del tricornio (frente + izquierda + derecha)
	_add_box(st_det, Vector3(0.0, 0.85, 0.15), Vector3(0.28, 0.09, 0.05), felt, 0.0, -0.35)
	_add_box(st_det, Vector3(-0.14, 0.85, -0.05), Vector3(0.05, 0.09, 0.28), felt, -0.52, 0.0, 0.35)
	_add_box(st_det, Vector3(0.14, 0.85, -0.05), Vector3(0.05, 0.09, 0.28), felt, 0.52, 0.0, -0.35)
	# Correajes cruzados de cuero crema + cartuchera trasera
	var strap := Color(0.80, 0.75, 0.64)
	_add_box(st_det, Vector3(0.0, 0.29, 0.02), Vector3(0.055, 0.52, 0.33), strap, 0.0, 0.0, 0.58)
	_add_box(st_det, Vector3(0.0, 0.29, 0.02), Vector3(0.055, 0.52, 0.33), strap, 0.0, 0.0, -0.58)
	_add_box(st_det, Vector3(0.16, 0.02, -0.17), Vector3(0.12, 0.12, 0.07), Color(0.16, 0.12, 0.09))
	_commit_surface(mesh, st_det, _mat_vcol(0.82, 0.04))

	# Surface 3: Solapas, vueltas de casaca, chaleco central, faja y pluma de tricornio (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_sec, Vector3(-0.085, 0.30, 0.155), Vector3(0.082, 0.34, 0.042), Color(0.98, 0.98, 0.98), 0.0, 0.0, -0.10)
	_add_box(st_sec, Vector3(0.085, 0.30, 0.155), Vector3(0.082, 0.34, 0.042), Color(0.98, 0.98, 0.98), 0.0, 0.0, 0.10)
	_add_box(st_sec, Vector3(-0.14, -0.14, 0.18), Vector3(0.11, 0.22, 0.04), Color(0.94, 0.94, 0.94), 0.16)
	_add_box(st_sec, Vector3(0.14, -0.14, 0.18), Vector3(0.11, 0.22, 0.04), Color(0.94, 0.94, 0.94), -0.16)
	_add_lathe(st_sec, [
		[0.01, 0.195, 0.155, 0.005, Color(0.96, 0.96, 0.96)],
		[0.07, 0.195, 0.155, 0.005, Color(1.00, 1.00, 1.00)],
	], 10)
	_add_cyl(st_sec, Vector3(-0.12, 0.91, 0.09), 0.036, 0.014, 0.19, 6, Color(1.00, 1.00, 1.00), -0.18, 0.22)
	_commit_surface(mesh, st_sec, _mat_vcol(0.84, 0.02))
	return mesh


func _build_soldier_arm_weapon_musket() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Surface 0: Manga de casaca con bocamanga
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_cloth, [
		[Vector3(0.0, 0.0, 0.0), 0.080, 0.080, Color(0.94, 0.94, 0.94)],
		[Vector3(0.04, -0.14, 0.05), 0.078, 0.078, Color(0.96, 0.96, 0.96)],
		[Vector3(0.07, -0.28, 0.14), 0.076, 0.076, Color(0.86, 0.86, 0.86)],
	], 8)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Cañon de acero del mosquete + llave de chispa + BAYONETA calada
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mx := 0.09
	var mz := 0.24
	_add_cyl(st_steel, Vector3(mx, -0.12, mz), 0.026, 0.022, 1.18, 8, Color(0.76, 0.80, 0.86), 0.12)
	# Bayoneta triangular de acero brillando en la punta
	_add_lathe(st_steel, [
		[1.04, 0.024, 0.024, 0.0, Color(0.78, 0.82, 0.88)],
		[1.18, 0.028, 0.012, 0.0, Color(0.88, 0.92, 0.96)],
		[1.48, 0.003, 0.003, 0.0, Color(0.94, 0.96, 1.00)],
	], 5, Vector3(mx + 0.025, 0.0, mz + 0.14))
	_commit_surface(mesh, st_steel, _mat_vcol(0.28, 0.76))

	# Surface 2: Culata y caña de madera de nogal del mosquete + mano
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_wood, Vector3(mx, -0.34, mz - 0.04), Vector3(0.048, 0.34, 0.095), Color(0.38, 0.22, 0.11), 0.0, 0.22)
	_add_cyl(st_wood, Vector3(mx, -0.18, mz - 0.02), 0.032, 0.026, 0.86, 6, Color(0.42, 0.25, 0.12), 0.12)
	_add_ellipsoid(st_wood, Vector3(mx - 0.01, -0.32, mz - 0.04), Vector3(0.05, 0.05, 0.055), 6, 4, Color(0.78, 0.62, 0.48))
	_commit_surface(mesh, st_wood, _mat_vcol(0.78, 0.08))

	# Surface 3: Bocamanga contrastada de casaca (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_ellipsoid(st_sec, Vector3(0.07, -0.25, 0.13), Vector3(0.088, 0.055, 0.088), 8, 4, Color(0.98, 0.98, 0.98))
	_commit_surface(mesh, st_sec, _mat_vcol(0.84, 0.02))
	return mesh


func _build_soldier_arm_shield_late() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Surface 0: Manga de casaca sin escudo medieval (epoca de mosquetes)
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_cloth, [
		[Vector3(0.0, 0.0, 0.0), 0.080, 0.080, Color(0.94, 0.94, 0.94)],
		[Vector3(-0.04, -0.14, 0.04), 0.078, 0.078, Color(0.96, 0.96, 0.96)],
		[Vector3(-0.07, -0.28, 0.10), 0.074, 0.074, Color(0.86, 0.86, 0.86)],
	], 8)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Mano/guante + punta de lanza del asta regimental
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_ellipsoid(st_steel, Vector3(-0.09, -0.33, 0.11), Vector3(0.048, 0.048, 0.052), 6, 4, Color(0.86, 0.84, 0.78))
	_commit_surface(mesh, st_steel, _mat_vcol(0.60, 0.20))

	# Surface 2: Asta dorada de bandera regimental
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_wood, Vector3(-0.10, -1.04, 0.04), 0.025, 0.022, 2.24, 6, Color(0.50, 0.34, 0.16))
	_add_lathe(st_wood, [
		[1.18, 0.050, 0.050, 0.0, Color(0.88, 0.72, 0.24)],
		[1.26, 0.064, 0.064, 0.0, Color(0.94, 0.78, 0.28)],
		[1.38, 0.008, 0.008, 0.0, Color(0.88, 0.72, 0.24)],
	], 6, Vector3(-0.10, 0.0, 0.04))
	_commit_surface(mesh, st_wood, _mat_vcol(0.50, 0.42))

	# Surface 3: Bocamanga contrastada izquierda (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_ellipsoid(st_sec, Vector3(-0.07, -0.25, 0.09), Vector3(0.086, 0.055, 0.086), 8, 4, Color(0.98, 0.98, 0.98))
	_commit_surface(mesh, st_sec, _mat_vcol(0.84, 0.02))
	return mesh


# 5B) Musulman / Otomano / Magrebi (GRA, MOR, ALG, TUN, TUR, MAM): Turbante + Casco conico + Caftan con faja + Cimitarra + Escudo redondo
func _build_soldier_torso_muslim() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Caftan/chaleco con faja de cintura, capa ligera y banda del turbante en color del pais
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.30, 0.29, 0.24, 0.0, Color(0.86, 0.86, 0.86)], # Caftan largo
		[-0.12, 0.24, 0.19, 0.0, Color(0.94, 0.94, 0.94)],
		[0.04, 0.20, 0.16, 0.0, Color(1.00, 1.00, 1.00)],  # Faja ancha en la cintura
		[0.14, 0.21, 0.16, 0.0, Color(0.96, 0.96, 0.96)],
		[0.36, 0.24, 0.18, 0.01, Color(0.94, 0.94, 0.94)],
		[0.52, 0.19, 0.14, 0.0, Color(0.88, 0.88, 0.88)],
	], 10)
	_add_ellipsoid(st_cloth, Vector3(-0.23, 0.45, 0.0), Vector3(0.095, 0.09, 0.095), 8, 5, Color(0.94, 0.94, 0.94))
	_add_ellipsoid(st_cloth, Vector3(0.23, 0.45, 0.0), Vector3(0.095, 0.09, 0.095), 8, 5, Color(0.94, 0.94, 0.94))
	_add_curved_sail(st_cloth, Vector3(0.0, 0.16, -0.18), 0.34, 0.46, 0.68, -0.10, 4, 4, Color(0.96, 0.96, 0.96), Color(0.76, 0.76, 0.76))
	# Paño enrollado del turbante en tono del pais alrededor del casco conico
	_add_lathe(st_cloth, [
		[0.75, 0.165, 0.175, 0.0, Color(0.92, 0.92, 0.92)],
		[0.82, 0.195, 0.205, 0.0, Color(1.00, 1.00, 1.00)],
		[0.88, 0.175, 0.185, 0.0, Color(0.92, 0.92, 0.92)],
		[0.92, 0.125, 0.130, 0.0, Color(0.84, 0.84, 0.84)],
	], 12)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Casco conico metalico (Kulah-khud) con aguja superior + cota de malla pectoral + hebilla dorada
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Peto de cota/espejo metalico (char-aina) sobre el chaleco
	_add_box(st_steel, Vector3(0.0, 0.30, 0.15), Vector3(0.24, 0.24, 0.06), Color(0.78, 0.80, 0.84))
	_add_ellipsoid(st_steel, Vector3(0.0, 0.30, 0.18), Vector3(0.08, 0.08, 0.025), 8, 4, Color(0.86, 0.74, 0.34))
	# Cupula conica de acero/laton sobresaliendo sobre el turbante + punta aguda
	_add_lathe(st_steel, [
		[0.88, 0.125, 0.130, 0.0, Color(0.78, 0.81, 0.86)],
		[0.99, 0.075, 0.078, 0.0, Color(0.86, 0.89, 0.94)],
		[1.10, 0.024, 0.024, 0.0, Color(0.88, 0.76, 0.36)],
		[1.22, 0.004, 0.004, 0.0, Color(0.92, 0.80, 0.38)],
	], 10)
	# Cubrenuca de cota de malla cayendo bajo el turbante
	_add_box(st_steel, Vector3(0.0, 0.67, -0.12), Vector3(0.24, 0.18, 0.04), Color(0.62, 0.65, 0.70))
	_commit_surface(mesh, st_steel, _mat_vcol(0.32, 0.72))

	# Surface 2: Cabeza/rostro moreno, barba oscura, faja de tela crema en turbante y vaina curva
	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_det, Vector3(0.0, 0.55, 0.0), 0.072, 0.068, 0.10, 8, Color(0.64, 0.47, 0.34))
	_add_ellipsoid(st_det, Vector3(0.0, 0.71, 0.015), Vector3(0.112, 0.132, 0.122), 10, 6, Color(0.68, 0.50, 0.36))
	_add_box(st_det, Vector3(0.0, 0.70, 0.132), Vector3(0.030, 0.046, 0.030), Color(0.65, 0.48, 0.35))
	_add_ellipsoid(st_det, Vector3(0.0, 0.63, 0.075), Vector3(0.090, 0.072, 0.072), 8, 4, Color(0.16, 0.12, 0.09)) # Barba poblada
	# Pliegue crema de contraste en el turbante + joya dorada frontal
	_add_lathe(st_det, [
		[0.78, 0.185, 0.195, 0.0, Color(0.84, 0.79, 0.68)],
		[0.83, 0.198, 0.208, 0.0, Color(0.88, 0.83, 0.72)],
	], 12)
	_add_ellipsoid(st_det, Vector3(0.0, 0.85, 0.195), Vector3(0.036, 0.052, 0.028), 6, 4, Color(0.88, 0.72, 0.24))
	# Faja de cuero y vaina curva
	_add_lathe(st_det, [
		[0.02, 0.21, 0.17, 0.0, Color(0.76, 0.62, 0.28)],
		[0.08, 0.21, 0.17, 0.0, Color(0.82, 0.68, 0.32)],
	], 10)
	_commit_surface(mesh, st_det, _mat_vcol(0.78, 0.08))

	# Surface 3: Faja ancha de seda, bandas del turbante y ribete frontal del caftan (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_sec, [
		[0.00, 0.222, 0.180, 0.0, Color(0.94, 0.94, 0.94)],
		[0.10, 0.225, 0.182, 0.0, Color(1.00, 1.00, 1.00)],
	], 10)
	_add_lathe(st_sec, [
		[0.79, 0.204, 0.214, 0.0, Color(0.96, 0.96, 0.96)],
		[0.85, 0.208, 0.218, 0.0, Color(1.00, 1.00, 1.00)],
	], 12)
	_add_box(st_sec, Vector3(0.0, -0.08, 0.21), Vector3(0.11, 0.44, 0.045), Color(0.96, 0.96, 0.96))
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


func _build_soldier_arm_weapon_muslim() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Surface 0: Manga amplia de caftan
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_cloth, [
		[Vector3(0.0, 0.0, 0.0), 0.085, 0.085, Color(0.92, 0.92, 0.92)],
		[Vector3(0.04, -0.13, 0.04), 0.092, 0.092, Color(0.98, 0.98, 0.98)],
		[Vector3(0.07, -0.25, 0.09), 0.072, 0.072, Color(0.86, 0.86, 0.86)],
	], 8)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	# Surface 1: Brazalete (bazuband) + CIMITARRA CURVA afilada de acero damasquino
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_steel, [
		[Vector3(0.07, -0.24, 0.09), 0.062, 0.062, Color(0.74, 0.78, 0.84)],
		[Vector3(0.09, -0.35, 0.20), 0.054, 0.054, Color(0.80, 0.84, 0.88)],
	], 8)
	# Hoja curva de cimitarra proyectada hacia adelante y arriba
	_add_spine_loft(st_steel, [
		[Vector3(0.09, -0.34, 0.28), 0.018, 0.044, Color(0.82, 0.86, 0.92)],
		[Vector3(0.09, -0.14, 0.56), 0.016, 0.052, Color(0.88, 0.92, 0.96)],
		[Vector3(0.09, 0.14, 0.76), 0.014, 0.056, Color(0.92, 0.95, 0.98)],
		[Vector3(0.09, 0.44, 0.82), 0.010, 0.042, Color(0.94, 0.96, 1.00)],
		[Vector3(0.09, 0.66, 0.72), 0.004, 0.010, Color(0.96, 0.98, 1.00)],
	], 6)
	_commit_surface(mesh, st_steel, _mat_vcol(0.28, 0.76))

	# Surface 2: Empuñadura y guarda dorada de la cimitarra
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_wood, Vector3(0.09, -0.44, 0.16), 0.024, 0.022, 0.16, 6, Color(0.32, 0.18, 0.10), 0.72)
	_add_box(st_wood, Vector3(0.09, -0.34, 0.26), Vector3(0.16, 0.030, 0.032), Color(0.88, 0.72, 0.26))
	_commit_surface(mesh, st_wood, _mat_vcol(0.55, 0.42))

	# Surface 3: Puño bordado de manga (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_ellipsoid(st_sec, Vector3(0.068, -0.23, 0.085), Vector3(0.084, 0.045, 0.084), 8, 4, Color(0.98, 0.98, 0.98))
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


func _build_soldier_arm_shield_muslim() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Surface 0: Manga + cara pintada del ESCUDO REDONDO ornamentado (kalkan)
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spine_loft(st_cloth, [
		[Vector3(0.0, 0.0, 0.0), 0.084, 0.084, Color(0.92, 0.92, 0.92)],
		[Vector3(-0.04, -0.13, 0.04), 0.090, 0.090, Color(0.96, 0.96, 0.96)],
		[Vector3(-0.06, -0.25, 0.08), 0.070, 0.070, Color(0.84, 0.84, 0.84)],
	], 8)
	# Escudo redondo convexo (kalkan) llevado en el brazo izquierdo
	_add_cyl(st_cloth, Vector3(-0.15, -0.30, 0.16), 0.22, 0.20, 0.045, 12, Color(0.96, 0.96, 0.96), 0.0, PI * 0.5)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.78, 0.06))

	# Surface 1: Aro metalico ornamentado y umbo central dorado del escudo redondo
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_steel, Vector3(-0.135, -0.30, 0.16), 0.24, 0.24, 0.025, 12, Color(0.86, 0.74, 0.34), 0.0, PI * 0.5)
	_add_ellipsoid(st_steel, Vector3(-0.20, -0.30, 0.16), Vector3(0.055, 0.075, 0.075), 8, 5, Color(0.90, 0.76, 0.32))
	_commit_surface(mesh, st_steel, _mat_vcol(0.30, 0.74))

	# Surface 2: Asta de estandarte con remate de media luna / esfera dorada
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_wood, Vector3(-0.10, -1.04, 0.04), 0.025, 0.022, 2.22, 6, Color(0.48, 0.32, 0.15))
	_add_ellipsoid(st_wood, Vector3(-0.10, 1.24, 0.04), Vector3(0.068, 0.068, 0.068), 8, 5, Color(0.90, 0.74, 0.24))
	_add_cyl(st_wood, Vector3(-0.10, 1.29, 0.04), 0.022, 0.005, 0.14, 5, Color(0.92, 0.78, 0.28))
	_commit_surface(mesh, st_wood, _mat_vcol(0.50, 0.42))

	# Surface 3: Aro pintado del escudo kalkan y puño bordado (color secundario del pais)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_sec, Vector3(-0.18, -0.30, 0.16), 0.145, 0.145, 0.025, 10, Color(0.98, 0.98, 0.98), 0.0, PI * 0.5)
	_add_ellipsoid(st_sec, Vector3(-0.058, -0.23, 0.075), Vector3(0.082, 0.044, 0.082), 8, 4, Color(0.96, 0.96, 0.96))
	_commit_surface(mesh, st_sec, _mat_vcol(0.80, 0.05))
	return mesh


# 5C) Oriental / Europa del Este / Asiatico (eastern, chinese, indian, new_world, african): Yelmo puntiagudo + caftan lamelar
func _build_soldier_torso_eastern() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.28, 0.28, 0.23, 0.0, Color(0.85, 0.85, 0.85)],
		[-0.10, 0.23, 0.19, 0.0, Color(0.94, 0.94, 0.94)],
		[0.05, 0.19, 0.15, 0.0, Color(0.98, 0.98, 0.98)],
		[0.36, 0.24, 0.18, 0.01, Color(0.94, 0.94, 0.94)],
		[0.54, 0.18, 0.14, 0.0, Color(0.88, 0.88, 0.88)],
	], 10)
	_add_curved_sail(st_cloth, Vector3(0.0, 0.16, -0.17), 0.36, 0.48, 0.68, -0.10, 4, 4, Color(0.95, 0.95, 0.95), Color(0.76, 0.76, 0.76))
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Armadura lamelar en pecho y hombros + yelmo puntiagudo con guardamejillas
	_add_lathe(st_steel, [
		[0.10, 0.20, 0.16, 0.01, Color(0.70, 0.72, 0.76)],
		[0.34, 0.24, 0.18, 0.02, Color(0.80, 0.82, 0.86)],
		[0.50, 0.22, 0.15, 0.01, Color(0.76, 0.78, 0.82)],
	], 10)
	_add_lathe(st_steel, [
		[0.75, 0.16, 0.17, 0.0, Color(0.74, 0.76, 0.80)],
		[0.88, 0.13, 0.14, 0.0, Color(0.84, 0.86, 0.90)],
		[1.04, 0.04, 0.04, 0.0, Color(0.88, 0.90, 0.94)],
		[1.18, 0.005, 0.005, 0.0, Color(0.88, 0.76, 0.36)],
	], 10)
	_add_box(st_steel, Vector3(-0.13, 0.69, 0.01), Vector3(0.04, 0.14, 0.11), Color(0.72, 0.74, 0.78))
	_add_box(st_steel, Vector3(0.13, 0.69, 0.01), Vector3(0.04, 0.14, 0.11), Color(0.72, 0.74, 0.78))
	_commit_surface(mesh, st_steel, _mat_vcol(0.34, 0.70))

	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_det, Vector3(0.0, 0.55, 0.0), 0.072, 0.068, 0.10, 8, Color(0.76, 0.60, 0.46))
	_add_ellipsoid(st_det, Vector3(0.0, 0.72, 0.015), Vector3(0.112, 0.132, 0.122), 10, 6, Color(0.78, 0.62, 0.48))
	# Ribete de piel oscura en el borde del yelmo y cinturon
	_add_lathe(st_det, [
		[0.74, 0.168, 0.178, 0.0, Color(0.24, 0.16, 0.10)],
		[0.79, 0.168, 0.178, 0.0, Color(0.28, 0.19, 0.12)],
	], 10)
	_add_lathe(st_det, [
		[0.01, 0.20, 0.16, 0.0, Color(0.26, 0.16, 0.09)],
		[0.07, 0.20, 0.16, 0.0, Color(0.30, 0.19, 0.11)],
	], 10)
	_commit_surface(mesh, st_det, _mat_vcol(0.80, 0.06))

	# Surface 3: Faja polaca/rusa ancha (pas kontuszowy), alamares en el pecho y penacho en el yelmo (color secundario)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_sec, [
		[0.00, 0.215, 0.175, 0.0, Color(0.96, 0.96, 0.96)],
		[0.10, 0.215, 0.175, 0.0, Color(1.00, 1.00, 1.00)],
	], 10)
	for fy in [0.22, 0.32, 0.42]:
		_add_box(st_sec, Vector3(0.0, fy, 0.175), Vector3(0.24, 0.036, 0.032), Color(0.98, 0.98, 0.98))
	_add_cyl(st_sec, Vector3(0.0, 1.08, -0.02), 0.042, 0.016, 0.22, 6, Color(1.00, 1.00, 1.00), -0.35)
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


# 5C-2) Jenizaro Otomano (TUR): Alto tocado curvo de fieltro blanco (börk) con banda dorada, dolama y faja secundaria
func _build_soldier_torso_janissary() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.32, 0.30, 0.24, 0.0, Color(0.86, 0.86, 0.86)],
		[-0.12, 0.24, 0.19, 0.0, Color(0.94, 0.94, 0.94)],
		[0.08, 0.20, 0.16, 0.0, Color(0.98, 0.98, 0.98)],
		[0.36, 0.24, 0.18, 0.01, Color(0.96, 0.96, 0.96)],
		[0.54, 0.19, 0.14, 0.0, Color(0.90, 0.90, 0.90)],
	], 10)
	_add_ellipsoid(st_cloth, Vector3(-0.23, 0.45, 0.0), Vector3(0.095, 0.09, 0.095), 8, 5, Color(0.94, 0.94, 0.94))
	_add_ellipsoid(st_cloth, Vector3(0.23, 0.45, 0.0), Vector3(0.095, 0.09, 0.095), 8, 5, Color(0.94, 0.94, 0.94))
	_add_curved_sail(st_cloth, Vector3(0.0, 0.16, -0.18), 0.34, 0.46, 0.68, -0.10, 4, 4, Color(0.96, 0.96, 0.96), Color(0.76, 0.76, 0.76))
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_steel, [
		[0.77, 0.142, 0.152, 0.01, Color(0.88, 0.74, 0.28)],
		[0.85, 0.145, 0.155, 0.01, Color(0.94, 0.80, 0.32)],
	], 10)
	_add_box(st_steel, Vector3(0.0, 0.92, 0.155), Vector3(0.045, 0.14, 0.035), Color(0.92, 0.78, 0.30))
	for by in [0.22, 0.34, 0.44]:
		_add_box(st_steel, Vector3(0.0, by, 0.175), Vector3(0.14, 0.025, 0.024), Color(0.88, 0.74, 0.30))
	_commit_surface(mesh, st_steel, _mat_vcol(0.32, 0.72))

	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_det, Vector3(0.0, 0.55, 0.0), 0.072, 0.068, 0.10, 8, Color(0.72, 0.55, 0.41))
	_add_ellipsoid(st_det, Vector3(0.0, 0.71, 0.015), Vector3(0.112, 0.132, 0.122), 10, 6, Color(0.75, 0.58, 0.44))
	_add_box(st_det, Vector3(0.0, 0.65, 0.125), Vector3(0.14, 0.036, 0.038), Color(0.15, 0.11, 0.08))
	var felt_w := Color(0.86, 0.84, 0.78)
	_add_lathe(st_det, [
		[0.84, 0.138, 0.148, 0.0, felt_w],
		[1.06, 0.128, 0.140, -0.02, felt_w * 1.03],
		[1.20, 0.105, 0.125, -0.07, felt_w * 0.96],
		[1.22, 0.030, 0.035, -0.10, felt_w * 0.92],
	], 10)
	_add_curved_sail(st_det, Vector3(0.0, 0.88, -0.15), 0.22, 0.26, 0.56, -0.08, 3, 3, felt_w, felt_w * 0.86)
	_commit_surface(mesh, st_det, _mat_vcol(0.84, 0.02))

	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_sec, [
		[-0.01, 0.225, 0.185, 0.0, Color(0.94, 0.94, 0.94)],
		[0.11, 0.225, 0.185, 0.0, Color(1.00, 1.00, 1.00)],
	], 10)
	_add_box(st_sec, Vector3(0.0, 0.30, 0.16), Vector3(0.18, 0.34, 0.05), Color(0.96, 0.96, 0.96))
	_add_spine_loft(st_sec, [
		[Vector3(0.0, 0.98, 0.14), 0.024, 0.024, Color(0.94, 0.94, 0.94)],
		[Vector3(0.0, 1.24, 0.18), 0.055, 0.045, Color(1.00, 1.00, 1.00)],
		[Vector3(0.0, 1.38, 0.06), 0.032, 0.026, Color(0.92, 0.92, 0.92)],
	], 6)
	_commit_surface(mesh, st_sec, _mat_vcol(0.80, 0.05))
	return mesh


# 5C-3) Asiatico (chinesegfx: Ming, Japon, Corea)
func _build_soldier_torso_asian() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.28, 0.28, 0.23, 0.0, Color(0.86, 0.86, 0.86)],
		[0.02, 0.20, 0.16, 0.0, Color(0.96, 0.96, 0.96)],
		[0.36, 0.24, 0.18, 0.01, Color(0.96, 0.96, 0.96)],
		[0.52, 0.18, 0.14, 0.0, Color(0.90, 0.90, 0.90)],
	], 10)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_steel, Vector3(0.0, 0.30, 0.02), Vector3(0.40, 0.36, 0.30), Color(0.56, 0.58, 0.64))
	_add_box(st_steel, Vector3(-0.27, 0.44, 0.0), Vector3(0.11, 0.22, 0.22), Color(0.62, 0.64, 0.70), 0.0, 0.0, 0.28)
	_add_box(st_steel, Vector3(0.27, 0.44, 0.0), Vector3(0.11, 0.22, 0.22), Color(0.62, 0.64, 0.70), 0.0, 0.0, -0.28)
	_add_lathe(st_steel, [
		[0.77, 0.25, 0.25, 0.0, Color(0.68, 0.70, 0.76)],
		[0.86, 0.17, 0.17, 0.0, Color(0.78, 0.80, 0.86)],
		[0.98, 0.04, 0.04, 0.0, Color(0.88, 0.76, 0.34)],
		[1.08, 0.008, 0.008, 0.0, Color(0.92, 0.80, 0.36)],
	], 12)
	_commit_surface(mesh, st_steel, _mat_vcol(0.34, 0.68))

	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_det, Vector3(0.0, 0.55, 0.0), 0.072, 0.068, 0.10, 8, Color(0.78, 0.65, 0.49))
	_add_ellipsoid(st_det, Vector3(0.0, 0.71, 0.015), Vector3(0.112, 0.130, 0.120), 10, 6, Color(0.80, 0.67, 0.51))
	_commit_surface(mesh, st_det, _mat_vcol(0.80, 0.04))

	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_sec, [
		[0.00, 0.22, 0.18, 0.0, Color(0.96, 0.96, 0.96)],
		[0.09, 0.22, 0.18, 0.0, Color(1.00, 1.00, 1.00)],
	], 10)
	_add_box(st_sec, Vector3(0.0, -0.14, 0.18), Vector3(0.18, 0.32, 0.045), Color(0.96, 0.96, 0.96))
	_add_cyl(st_sec, Vector3(0.0, 1.06, 0.0), 0.055, 0.015, 0.18, 8, Color(1.00, 1.00, 1.00))
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


# 5C-4) Indio / Mogul (indiangfx)
func _build_soldier_torso_indian() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.32, 0.32, 0.26, 0.0, Color(0.86, 0.86, 0.86)],
		[-0.10, 0.25, 0.20, 0.0, Color(0.94, 0.94, 0.94)],
		[0.06, 0.19, 0.15, 0.0, Color(0.98, 0.98, 0.98)],
		[0.36, 0.23, 0.18, 0.01, Color(0.96, 0.96, 0.96)],
		[0.52, 0.18, 0.14, 0.0, Color(0.90, 0.90, 0.90)],
	], 10)
	_commit_surface(mesh, st_cloth, _mat_vcol(0.84, 0.0))

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_steel, Vector3(0.0, 0.30, 0.15), Vector3(0.24, 0.24, 0.05), Color(0.76, 0.78, 0.84))
	_add_ellipsoid(st_steel, Vector3(0.0, 0.89, 0.19), Vector3(0.042, 0.068, 0.030), 6, 4, Color(0.92, 0.78, 0.28))
	_commit_surface(mesh, st_steel, _mat_vcol(0.30, 0.74))

	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_det, Vector3(0.0, 0.55, 0.0), 0.072, 0.068, 0.10, 8, Color(0.54, 0.37, 0.25))
	_add_ellipsoid(st_det, Vector3(0.0, 0.71, 0.015), Vector3(0.112, 0.130, 0.120), 10, 6, Color(0.58, 0.40, 0.27))
	_add_ellipsoid(st_det, Vector3(0.0, 0.63, 0.075), Vector3(0.088, 0.068, 0.070), 8, 4, Color(0.14, 0.10, 0.08))
	_commit_surface(mesh, st_det, _mat_vcol(0.80, 0.04))

	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_sec, [
		[0.76, 0.175, 0.185, 0.0, Color(0.92, 0.92, 0.92)],
		[0.85, 0.225, 0.235, 0.0, Color(1.00, 1.00, 1.00)],
		[0.95, 0.185, 0.195, 0.0, Color(0.94, 0.94, 0.94)],
		[1.01, 0.095, 0.100, 0.0, Color(0.86, 0.86, 0.86)],
	], 12)
	_add_box(st_sec, Vector3(0.0, 0.28, 0.02), Vector3(0.08, 0.50, 0.34), Color(0.98, 0.98, 0.98), 0.0, 0.0, 0.55)
	_add_cyl(st_sec, Vector3(0.0, 0.96, 0.17), 0.026, 0.010, 0.22, 6, Color(1.00, 1.00, 1.00), 0.22)
	_commit_surface(mesh, st_sec, _mat_vcol(0.80, 0.05))
	return mesh


# 5C-5) Africano y Americano (africangfx, northamericagfx, southamericagfx)
func _build_soldier_torso_tribal() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_cloth, [
		[-0.26, 0.26, 0.21, 0.0, Color(0.86, 0.86, 0.86)],
		[0.02, 0.19, 0.15, 0.0, Color(0.96, 0.96, 0.96)],
		[0.36, 0.22, 0.17, 0.01, Color(0.96, 0.96, 0.96)],
		[0.52, 0.17, 0.13, 0.0, Color(0.88, 0.88, 0.88)],
	], 10)
	_add_curved_sail(st_cloth, Vector3(0.0, 0.18, -0.17), 0.34, 0.44, 0.62, -0.10, 4, 4, Color(0.96, 0.96, 0.96), Color(0.76, 0.76, 0.76))
	_commit_surface(mesh, st_cloth, _mat_vcol(0.86, 0.0))

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe(st_steel, [
		[0.36, 0.22, 0.17, 0.01, Color(0.86, 0.70, 0.26)],
		[0.48, 0.21, 0.16, 0.01, Color(0.92, 0.76, 0.30)],
	], 10)
	_commit_surface(mesh, st_steel, _mat_vcol(0.34, 0.68))

	var st_det := SurfaceTool.new()
	st_det.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_det, Vector3(0.0, 0.55, 0.0), 0.072, 0.068, 0.10, 8, Color(0.46, 0.30, 0.20))
	_add_ellipsoid(st_det, Vector3(0.0, 0.71, 0.015), Vector3(0.112, 0.130, 0.120), 10, 6, Color(0.49, 0.32, 0.22))
	_add_lathe(st_det, [
		[0.77, 0.125, 0.132, 0.0, Color(0.24, 0.16, 0.10)],
		[0.83, 0.128, 0.135, 0.0, Color(0.28, 0.19, 0.12)],
	], 10)
	_commit_surface(mesh, st_det, _mat_vcol(0.82, 0.04))

	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	for fi in range(-2, 3):
		var ang := float(fi) * 0.26
		_add_cyl(st_sec, Vector3(sin(ang) * 0.09, 0.83, -0.02), 0.028, 0.010, 0.28, 5, Color(1.00, 1.00, 1.00), -0.18, -ang)
	_add_lathe(st_sec, [
		[0.00, 0.21, 0.17, 0.0, Color(0.96, 0.96, 0.96)],
		[0.09, 0.21, 0.17, 0.0, Color(1.00, 1.00, 1.00)],
	], 10)
	_commit_surface(mesh, st_sec, _mat_vcol(0.82, 0.04))
	return mesh


# 5D) Estandarte rasgado para rebeldes (REB)
func _build_banner_tattered() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 6
	var rows := 3
	var w := 0.80
	var h := 0.56
	for iy in rows:
		var v0 := float(iy) / float(rows)
		var v1 := float(iy + 1) / float(rows)
		var y0 := (1.0 - v0) * h
		var y1 := (1.0 - v1) * h
		for ix in cols:
			# Recorte irregular en el borde derecho para aspecto rebelde desgarrado
			if ix == cols - 1 and iy == 1:
				continue
			var u0 := float(ix) / float(cols)
			var u1 := float(ix + 1) / float(cols)
			var x0 := u0 * w
			var x1 := u1 * w * (0.86 if (ix == cols - 1 and iy == 2) else 1.0)
			st.set_normal(Vector3(0, 0, 1))
			st.set_uv(Vector2(u0, v0)); st.add_vertex(Vector3(x0, y0, 0.0))
			st.set_uv(Vector2(u1, v0)); st.add_vertex(Vector3(x1, y0, 0.0))
			st.set_uv(Vector2(u1, v1)); st.add_vertex(Vector3(x1, y1, 0.0))
			st.set_uv(Vector2(u0, v0)); st.add_vertex(Vector3(x0, y0, 0.0))
			st.set_uv(Vector2(u1, v1)); st.add_vertex(Vector3(x1, y1, 0.0))
			st.set_uv(Vector2(u0, v1)); st.add_vertex(Vector3(x0, y1, 0.0))
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_surface(mesh, st, mat)
	return mesh


# 5E) Caballeria Musulmana / Magrebi (corcel arabe + jinete con turbante/casco conico, sable curvo y escudo redondo)
func _build_cavalry_muslim() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_team := SurfaceTool.new()
	st_team.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_team, Vector3(0.0, 0.68, -0.20), Vector3(0.42, 0.26, 0.48), Color(0.94, 0.94, 0.94))
	_add_lathe(st_team, [
		[0.82, 0.18, 0.16, 0.0, Color(0.90, 0.90, 0.90)],
		[1.18, 0.19, 0.15, 0.0, Color(0.98, 0.98, 0.98)],
	], 8, Vector3(0.0, 0.0, -0.04))
	_add_curved_sail(st_team, Vector3(0.0, 1.04, -0.22), 0.28, 0.40, 0.46, -0.12, 3, 3, Color(0.96, 0.96, 0.96), Color(0.78, 0.78, 0.78))
	# Turbante del jinete + escudo redondo al costado
	_add_lathe(st_team, [
		[1.40, 0.145, 0.155, 0.0, Color(0.94, 0.94, 0.94)],
		[1.48, 0.175, 0.185, 0.0, Color(1.00, 1.00, 1.00)],
		[1.54, 0.12, 0.12, 0.0, Color(0.88, 0.88, 0.88)],
	], 10, Vector3(0.0, 0.0, -0.02))
	_add_cyl(st_team, Vector3(-0.24, 1.04, 0.08), 0.18, 0.16, 0.04, 10, Color(0.96, 0.96, 0.96), 0.0, PI * 0.5)
	_commit_surface(mesh, st_team, _mat_vcol(0.82, 0.0))

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Punta conica del yelmo + sable curvo alzado
	_add_lathe(st_steel, [
		[1.52, 0.09, 0.09, 0.0, Color(0.82, 0.85, 0.90)],
		[1.70, 0.005, 0.005, 0.0, Color(0.90, 0.76, 0.34)],
	], 8, Vector3(0.0, 0.0, -0.02))
	_add_spine_loft(st_steel, [
		[Vector3(0.26, 1.12, 0.16), 0.016, 0.038, Color(0.84, 0.88, 0.94)],
		[Vector3(0.28, 1.42, 0.42), 0.014, 0.048, Color(0.92, 0.95, 0.98)],
		[Vector3(0.26, 1.72, 0.36), 0.005, 0.014, Color(0.96, 0.98, 1.00)],
	], 6)
	_add_ellipsoid(st_steel, Vector3(-0.28, 1.04, 0.08), Vector3(0.045, 0.06, 0.06), 6, 4, Color(0.90, 0.76, 0.32))
	_commit_surface(mesh, st_steel, _mat_vcol(0.30, 0.74))

	# Corcel arabe (tono alazan claro/tordo calido distinto al caballo europeo)
	var st_horse := SurfaceTool.new()
	st_horse.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coat := Color(0.58, 0.44, 0.30)
	var coat_dk := Color(0.42, 0.30, 0.19)
	_add_spine_loft(st_horse, [
		[Vector3(0.0, 0.68, -0.52), 0.14, 0.15, coat_dk],
		[Vector3(0.0, 0.76, -0.34), 0.20, 0.21, coat],
		[Vector3(0.0, 0.74, 0.0), 0.18, 0.19, coat],
		[Vector3(0.0, 0.77, 0.32), 0.20, 0.22, coat * 1.06],
		[Vector3(0.0, 0.73, 0.48), 0.12, 0.14, coat],
	], 10)
	_add_spine_loft(st_horse, [
		[Vector3(0.0, 0.78, 0.36), 0.13, 0.15, coat],
		[Vector3(0.0, 0.99, 0.46), 0.10, 0.12, coat * 1.05],
		[Vector3(0.0, 1.16, 0.54), 0.09, 0.105, coat],
		[Vector3(0.0, 1.12, 0.68), 0.070, 0.075, coat_dk],
		[Vector3(0.0, 1.04, 0.80), 0.048, 0.052, coat_dk * 0.9],
	], 8)
	_add_cyl(st_horse, Vector3(-0.055, 1.21, 0.52), 0.022, 0.005, 0.10, 4, coat_dk, -0.20)
	_add_cyl(st_horse, Vector3(0.055, 1.21, 0.52), 0.022, 0.005, 0.10, 4, coat_dk, -0.20)
	_add_spine_loft(st_horse, [
		[Vector3(0.0, 0.74, -0.50), 0.04, 0.04, Color(0.18, 0.12, 0.08)],
		[Vector3(0.0, 0.54, -0.64), 0.055, 0.055, Color(0.14, 0.09, 0.06)],
		[Vector3(0.0, 0.28, -0.68), 0.020, 0.020, Color(0.12, 0.08, 0.05)],
	], 6)
	var legs: Array = [
		[Vector3(-0.13, 0.60, 0.34), Vector3(-0.13, 0.30, 0.40), Vector3(-0.13, 0.02, 0.38)],
		[Vector3(0.13, 0.60, 0.32), Vector3(0.13, 0.30, 0.28), Vector3(0.13, 0.02, 0.22)],
		[Vector3(-0.13, 0.60, -0.34), Vector3(-0.13, 0.30, -0.40), Vector3(-0.13, 0.02, -0.44)],
		[Vector3(0.13, 0.60, -0.32), Vector3(0.13, 0.30, -0.28), Vector3(0.13, 0.02, -0.26)],
	]
	for lg_v in legs:
		var lg: Array = lg_v
		_add_spine_loft(st_horse, [
			[lg[0], 0.064, 0.072, coat],
			[lg[1], 0.042, 0.046, coat_dk],
			[lg[2], 0.046, 0.050, Color(0.15, 0.12, 0.10)],
		], 6)
	_add_ellipsoid(st_horse, Vector3(0.0, 1.35, -0.01), Vector3(0.092, 0.108, 0.098), 8, 5, Color(0.68, 0.50, 0.36))
	_commit_surface(mesh, st_horse, _mat_vcol(0.78, 0.05))

	# Surface 3: Color secundario en cenefa de manta arabe, banda del turbante, faja y aro del escudo redondo
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_sec, Vector3(0.0, 0.56, -0.20), Vector3(0.44, 0.075, 0.50), Color(0.98, 0.98, 0.98))
	_add_lathe(st_sec, [
		[1.43, 0.182, 0.192, 0.0, Color(0.98, 0.98, 0.98)],
		[1.49, 0.184, 0.194, 0.0, Color(1.00, 1.00, 1.00)],
	], 10, Vector3(0.0, 0.0, -0.02))
	_add_lathe(st_sec, [
		[0.98, 0.195, 0.165, 0.0, Color(0.96, 0.96, 0.96)],
		[1.06, 0.195, 0.165, 0.0, Color(1.00, 1.00, 1.00)],
	], 8, Vector3(0.0, 0.0, -0.04))
	_add_cyl(st_sec, Vector3(-0.27, 1.04, 0.08), 0.125, 0.125, 0.025, 10, Color(0.98, 0.98, 0.98), 0.0, PI * 0.5)
	_commit_surface(mesh, st_sec, _mat_vcol(0.80, 0.05))
	return mesh


# --- Mallas de entorno intactas de la Pasada 3 (ciudades, fortalezas, puertos, bosques, CoT) ---

# Casas a dos aguas en una sola superficie junto a la muralla.
func _add_hamlet(st: SurfaceTool, radius: float) -> void:
	for i in 3:
		var pos: Vector3 = Vector3(-radius - 0.13, 0.0, float(i - 1) * 0.31)
		var h: float = 0.20 if i == 1 else 0.15
		_add_box(st, pos + Vector3.UP * h * 0.5, Vector3(0.21, h, 0.23), Color("bfb5a2"))
		var roof: Color = Color("9c4436")
		for side: int in [-1, 1]:
			_add_box(st, pos + Vector3(side * 0.06, h + 0.045, 0.0), Vector3(0.16, 0.04, 0.26), roof, 0.0, 0.0, -side * 0.65)


func _city_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = _mat_vcol(0.90, 0.0)
	material.vertex_color_is_srgb = true
	material.metallic_specular = 0.12
	return material


func _build_city_fort() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.18, 0.0), Vector3(0.92, 0.36, 0.92), Color("bfb5a2"))
	for sx in [-0.44, 0.44]:
		for sz in [-0.44, 0.44]:
			_add_cyl(st, Vector3(sx, 0.0, sz), 0.15, 0.14, 0.54, 6, Color("bfb5a2"))
			_add_cyl(st, Vector3(sx, 0.54, sz), 0.17, 0.01, 0.22, 6, Color("9c4436"))
	_add_box(st, Vector3(0.0, 0.40, 0.0), Vector3(0.42, 0.52, 0.42), Color("bfb5a2"))
	_add_cyl(st, Vector3(0.0, 0.66, 0.0), 0.32, 0.01, 0.30, 4, Color("9c4436"))
	_add_box(st, Vector3(0, 0.115, 0.46), Vector3(0.17, 0.23, 0.025), Color("503327"))
	_add_hamlet(st, 0.54)
	_commit_surface(mesh, st, _city_material())
	return mesh


func _build_city_capital() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.20, 0.0), Vector3(1.24, 0.40, 1.24), Color("bfb5a2"))
	for sx in [-0.58, 0.58]:
		for sz in [-0.58, 0.58]:
			_add_cyl(st, Vector3(sx, 0.0, sz), 0.19, 0.17, 0.62, 6, Color("bfb5a2"))
			_add_cyl(st, Vector3(sx, 0.62, sz), 0.21, 0.01, 0.26, 6, Color("9c4436"))
	_add_box(st, Vector3(-0.14, 0.48, -0.06), Vector3(0.56, 0.64, 0.52), Color("bfb5a2"))
	_add_cyl(st, Vector3(-0.14, 0.80, -0.06), 0.24, 0.01, 0.56, 6, Color("9c4436"))
	_add_box(st, Vector3(0.32, 0.36, 0.24), Vector3(0.34, 0.32, 0.32), Color("bfb5a2"))
	_add_cyl(st, Vector3(0.32, 0.52, 0.24), 0.24, 0.01, 0.22, 4, Color("9c4436"))
	_add_box(st, Vector3(0, 0.135, 0.62), Vector3(0.22, 0.27, 0.03), Color("503327"))
	_add_hamlet(st, 0.70)
	_commit_surface(mesh, st, _city_material())
	return mesh


func _build_port_harbor() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.09, 0.25), Vector3(0.24, 0.12, 0.76), Color(0.45, 0.31, 0.18))
	_add_box(st, Vector3(0.0, 0.22, -0.14), Vector3(0.44, 0.28, 0.36), Color(0.76, 0.70, 0.60))
	_add_cyl(st, Vector3(0.0, 0.36, -0.14), 0.30, 0.01, 0.20, 4, Color(0.60, 0.26, 0.18))
	_commit_surface(mesh, st, _mat_vcol(0.82, 0.04))
	return mesh


func _build_tree_cluster() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets := [
		[Vector3(0.0, 0.0, 0.0), 1.0],
		[Vector3(-0.36, 0.0, 0.22), 0.80],
		[Vector3(0.34, 0.0, -0.20), 0.86],
	]
	for o_v in offsets:
		var o: Array = o_v
		var pos: Vector3 = o[0]
		var sc: float = float(o[1])
		_add_cyl(st, pos, 0.06 * sc, 0.04 * sc, 0.24 * sc, 5, Color("c79569"))
		_add_cyl(st, pos + Vector3(0, 0.18 * sc, 0), 0.28 * sc, 0.02 * sc, 0.44 * sc, 5, Color("deded8"))
		_add_cyl(st, pos + Vector3(0, 0.40 * sc, 0), 0.21 * sc, 0.01 * sc, 0.36 * sc, 5, Color("ffffff"))
	_commit_surface(mesh, st, _mat_vcol(0.90, 0.0))
	return mesh


func _build_cot_seal() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st, Vector3(0.0, 0.0, -0.07), 0.58, 0.58, 0.14, 10, Color(0.96, 0.78, 0.22), PI * 0.5)
	_add_cyl(st, Vector3(0.0, 0.0, -0.09), 0.42, 0.42, 0.18, 10, Color(0.84, 0.62, 0.12), PI * 0.5)
	_commit_surface(mesh, st, _mat_vcol(0.28, 0.75))
	return mesh


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/models3d"))
	var builders := {
		"soldier_torso.tres": _build_soldier_torso(),
		"soldier_torso_western_late.tres": _build_soldier_torso_western_late(),
		"soldier_torso_muslim.tres": _build_soldier_torso_muslim(),
		"soldier_torso_janissary.tres": _build_soldier_torso_janissary(),
		"soldier_torso_eastern.tres": _build_soldier_torso_eastern(),
		"soldier_torso_asian.tres": _build_soldier_torso_asian(),
		"soldier_torso_indian.tres": _build_soldier_torso_indian(),
		"soldier_torso_tribal.tres": _build_soldier_torso_tribal(),
		"soldier_leg.tres": _build_soldier_leg(),
		"soldier_arm_weapon.tres": _build_soldier_arm_weapon(),
		"soldier_arm_weapon_musket.tres": _build_soldier_arm_weapon_musket(),
		"soldier_arm_weapon_muslim.tres": _build_soldier_arm_weapon_muslim(),
		"soldier_arm_shield.tres": _build_soldier_arm_shield(),
		"soldier_arm_shield_late.tres": _build_soldier_arm_shield_late(),
		"soldier_arm_shield_muslim.tres": _build_soldier_arm_shield_muslim(),
		"army_cavalry_accent.tres": _build_cavalry_accent(),
		"army_cavalry_muslim.tres": _build_cavalry_muslim(),
		"army_cannon.tres": _build_cannon(),
		"army_banner_flag.tres": _build_banner_flag(),
		"army_banner_tattered.tres": _build_banner_tattered(),
		"fleet_carrack.tres": _build_carrack(),
		"fleet_galley.tres": _build_galley(),
		"fleet_transport.tres": _build_transport(),
		"city_fort.tres": _build_city_fort(),
		"city_capital.tres": _build_city_capital(),
		"port_harbor.tres": _build_port_harbor(),
		"tree_cluster.tres": _build_tree_cluster(),
		"cot_seal.tres": _build_cot_seal(),
	}
	var all_ok := true
	for fn in builders:
		if "--cities-only" in OS.get_cmdline_user_args() and not str(fn).begins_with("city_"):
			continue
		var path: String = "res://assets/models3d/" + str(fn)
		var mesh_res: ArrayMesh = builders[fn]
		var err := ResourceSaver.save(mesh_res, path)
		print("[models3d] ", fn, " surfaces=", mesh_res.get_surface_count(), " err=", err)
		if err != OK:
			all_ok = false
	quit(0 if all_ok else 1)
