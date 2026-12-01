class_name Props
## Hand-built props: the colonial cane chair (bentwood frame, Viennese cane seat and back).

static var _cane: StandardMaterial3D
static var _wood: StandardMaterial3D

## Local axes: front toward +z, seat at 0.46 m.
static func cane_chair() -> Node3D:
	var root := Node3D.new()
	var wood := _wood_mat()
	var r := 0.0135
	var paths := []
	for s in [-1.0, 1.0]:
		# front leg, slightly splayed
		paths.append([Vector3(s * 0.245, 0, 0.235), Vector3(s * 0.235, 0.24, 0.222), Vector3(s * 0.23, 0.46, 0.21)])
		# rear leg rising into the back post, which leans back
		paths.append([Vector3(s * 0.235, 0, -0.26), Vector3(s * 0.228, 0.25, -0.235), Vector3(s * 0.228, 0.46, -0.225),
			Vector3(s * 0.22, 0.7, -0.27), Vector3(s * 0.205, 0.9, -0.31)])
		# armrest: from the back post, out over the seat and down onto the front leg in one bend
		paths.append([Vector3(s * 0.225, 0.68, -0.262), Vector3(s * 0.262, 0.685, -0.08), Vector3(s * 0.262, 0.665, 0.12),
			Vector3(s * 0.245, 0.6, 0.215), Vector3(s * 0.232, 0.5, 0.212)])
	# the bowed top rail
	paths.append([Vector3(-0.205, 0.9, -0.31), Vector3(-0.12, 0.945, -0.33), Vector3(0, 0.96, -0.335), Vector3(0.12, 0.945, -0.33), Vector3(0.205, 0.9, -0.31)])
	# seat ring and the stretcher ring below it (rounded rectangles)
	for y in [0.455, 0.16]:
		var w := 0.235 if y > 0.3 else 0.238
		var f := 0.212 if y > 0.3 else 0.226
		var b := -0.226 if y > 0.3 else -0.245
		var ring := [Vector3(-w + 0.04, y, f), Vector3(0, y, f + 0.012), Vector3(w - 0.04, y, f), Vector3(w, y, f - 0.04), Vector3(w + 0.006, y, 0),
			Vector3(w, y, b + 0.04), Vector3(w - 0.04, y, b), Vector3(0, y, b - 0.008), Vector3(-w + 0.04, y, b), Vector3(-w, y, b + 0.04),
			Vector3(-w - 0.006, y, 0), Vector3(-w, y, f - 0.04), Vector3(-w + 0.04, y, f)]
		root.add_child(_tube(ring, r * (1.0 if y > 0.3 else 0.75), wood))
	for p in paths: root.add_child(_tube(p, r, wood))
	# a lower back rail the cane is laced to
	root.add_child(_tube([Vector3(-0.222, 0.52, -0.24), Vector3(0, 0.51, -0.262), Vector3(0.222, 0.52, -0.24)], r * 0.8, wood))
	# cane panels
	var seat := _panel(func(u: float, v: float) -> Vector3:
		return Vector3(lerpf(-0.222, 0.222, u), 0.462 - 0.012 * sin(PI * u) * sin(PI * v), lerpf(0.2, -0.215, v)), 1.0)
	root.add_child(seat)
	var back := _panel(func(u: float, v: float) -> Vector3:
		var x := lerpf(-0.205, 0.205, u)
		var y := lerpf(0.53, 0.89, v)
		var z := lerpf(-0.255, -0.305, v) - 0.03 * (1.0 - pow(x / 0.205, 2.0))
		return Vector3(x, y, z), 0.8)
	root.add_child(back)
	return root

static func _tube(pts: Array, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = U.tube_through(pts, r, 0, 10); mi.material_override = mat
	return mi

## a gently curved sheet of woven cane, f(u, v) -> position; uv repeats the weave every ~4 cm
static func _panel(f: Callable, rep: float) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var g := []
	for j in n + 1:
		var row := []
		for i in n + 1: row.append(f.call(float(i) / n, float(j) / n))
		g.append(row)
	for j in n:
		for i in n:
			var q := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]
			for k in q:
				st.set_uv(Vector2(k[0], k[1]) / n * 18.0 * rep)
				st.add_vertex(g[k[1]][k[0]])
	st.generate_normals(); st.generate_tangents()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = _cane_mat()
	return mi

static func _wood_mat() -> StandardMaterial3D:
	if _wood: return _wood
	var w := Mats.wood_tex(612, Color(0.62, 0.45, 0.26), 256)
	var m := StandardMaterial3D.new()
	m.albedo_texture = w[0]
	if w.size() > 1 and w[1]: m.normal_enabled = true; m.normal_texture = w[1]
	m.albedo_color = Color(0.78, 0.66, 0.52)
	m.roughness = 0.55
	m.clearcoat_enabled = true; m.clearcoat = 0.2; m.clearcoat_roughness = 0.45   # old, sun-dulled shellac
	m.uv1_scale = Vector3(1.5, 6.0, 1.0)
	_wood = m
	return m

## Viennese (octagonal) cane: strands at 0, 90, 45 and 135 degrees leave open octagons
static func _cane_mat() -> StandardMaterial3D:
	if _cane: return _cane
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var nimg := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := float(x) / n; var v := float(y) / n
			var best := 0.0; var shade := 0.0; var bend := Vector2.ZERO
			# distance to the nearest strand of each family (two per tile for 0/90, one diagonal each way)
			for fam in 4:
				var c: float
				var w := 0.07
				match fam:
					0: c = fposmod(v * 2.0, 1.0)
					1: c = fposmod(u * 2.0, 1.0)
					2: c = fposmod(u + v, 1.0); w = 0.06
					3: c = fposmod(u - v, 1.0); w = 0.06
				var d := absf(c - 0.5) / w
				if d < 1.0:
					var h := sqrt(1.0 - d * d)
					# the strand on top changes at crossings, as in a real weave
					var lift := h + 0.15 * fam * (0.5 + 0.5 * sin((u + v) * TAU * 2.0 + fam))
					if lift > best:
						best = lift; shade = h
						var dir := [Vector2(0, 1), Vector2(1, 0), Vector2(0.707, 0.707), Vector2(0.707, -0.707)][fam] as Vector2
						bend = dir * (c - 0.5) / w
			var a := 1.0 if best > 0.0 else 0.0
			var col := Color(0.86, 0.72, 0.47).lerp(Color(0.66, 0.5, 0.29), 1.0 - shade) * (0.92 + 0.08 * sin(x * 0.7 + y * 0.3))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
			nimg.set_pixel(x, y, Color(0.5 + bend.x * 0.4, 0.5 + bend.y * 0.4, 1.0))
	img.generate_mipmaps(); nimg.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.normal_enabled = true; m.normal_texture = ImageTexture.create_from_image(nimg); m.normal_scale = 0.8
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; m.alpha_scissor_threshold = 0.5
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.55
	m.clearcoat_enabled = true; m.clearcoat = 0.2
	_cane = m
	return m
