class_name Regalia
## The Officer's dress details, built as real geometry: bullion epaulettes, and the two ladies' handkerchiefs
## tucked into his collar (folded triangles of fine lawn with a lace edge).

## An epaulette, local axes: x across the shoulder, z out toward the arm, y up. Origin at the board's centre.
static func epaulette(gold: Material) -> Node3D:
	var root := Node3D.new()
	var cloth := Mats.std(Color(0.06, 0.07, 0.13), 0.85)
	cloth.normal_enabled = true; cloth.normal_texture = Mats.noise(911, 0.6, 3, 128, true, 1.5)
	# the board: a domed oval of braid-covered cloth
	U.add(root, _dome(0.045, 0.07, 0.011, 20, 6), gold)
	U.add(root, _dome(0.047, 0.072, 0.004, 20, 2), cloth, Vector3(0, -0.004, 0))
	# its bed: a pad of the tunic's own cloth under the board, going down into the shoulder, so that board and tunic
	# are one piece whatever the shoulder does (the board used to hover a finger's breadth over the cloth), and the
	# strap that runs from under it up to the collar
	U.add(root, U.box(0.078, 0.03, 0.128), cloth, Vector3(0, -0.019, 0))
	U.add(root, U.box(0.036, 0.012, 0.06), cloth, Vector3(0, -0.012, -0.085))
	# the padded crescent at the arm end
	var rim := MeshInstance3D.new(); rim.mesh = U.torus(0.05, 0.009, 8, 32, PI * 1.15); rim.material_override = gold
	rim.rotation = Vector3(PI / 2, 0, -PI * 0.075 - PI / 2 + PI); rim.scale = Vector3(0.95, 1.25, 1.0)
	rim.position = Vector3(0, 0.002, 0.025)
	root.add_child(rim)
	# the bullion fringe: twisted gold cords hanging from the crescent
	var cord := U.helix(0.0028, 0.055, 7, 0.0016)
	var core := U.cyl(0.0022, 0.0026, 0.055, 6)
	for i in 21:
		var a := lerpf(-PI * 0.55, PI * 0.55, i / 20.0)
		var p := Vector3(sin(a) * 0.048 * 0.95, -0.03, 0.025 + cos(a) * 0.05 * 1.2)
		var out := Vector3(sin(a), 0, cos(a))
		var g := Node3D.new(); g.position = p
		g.rotation = Vector3(0.18 * out.z, 0, -0.18 * out.x)
		U.add(g, core, gold)
		var h := U.add(g, cord, gold, Vector3(0, -0.0275, 0)); h.rotation.y = i * 1.7
		root.add_child(g)
	# a little button holding the board at the collar end
	U.add(root, U.sphere(0.008, 10, 6), gold, Vector3(0, 0.012, -0.05))
	return root

## The condemned man's iron: a round bar bent into a ring, lying on his shirt's collar. `cloth` is his shirt as it is
## fitted (in the skeleton's resting pose), `neck` the neck's joint there; the ring comes back placed about that joint.
## A level ring had his jaw through its front whenever he hung his head; a ring tilted down in front went through the
## collar at the sides, where the collar stands highest. So the bar follows the cloth: all the way round, at `r` from
## the neck's middle, it lies just on top of whatever cloth is there, low on the breastbone, up over the collar at the
## sides and the nape, its shape evened out (a bar bent in long curves) and raised until it clears the cloth everywhere.
static func neck_iron(cloth: ArrayMesh, neck: Vector3, iron: Material, r := 0.1, bar := 0.008) -> MeshInstance3D:
	const N := 48
	var mid := Vector2(neck.x, neck.z + 0.022)                 # (the neck's middle is in front of its joint)
	var top := PackedFloat32Array(); top.resize(N); top.fill(-1.0)
	for s in cloth.get_surface_count():
		var vs: PackedVector3Array = cloth.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for v in vs:
			if absf(v.y - neck.y) > 0.12: continue
			var d := Vector2(v.x, v.z) - mid
			if absf(d.length() - r) > bar + 0.008: continue
			var i := int(round(fposmod(atan2(d.x, d.y), TAU) / TAU * N)) % N
			for k in [-1, 0, 1]:
				var j: int = (i + k + N) % N
				top[j] = maxf(top[j], v.y)
	for pass_ in N:                                            # (a direction with no cloth in it: its neighbours')
		for i in N:
			if top[i] < 0.0: top[i] = maxf(top[(i + 1) % N], top[(i + N - 1) % N])
	# evened out: the highest within a hand's breadth of each place, then the mean of those, twice; raised by what
	# little that still leaves it short anywhere
	for i in N:
		if top[i] < 0.0: top[i] = neck.y
	var high := PackedFloat32Array(); high.resize(N)
	for i in N:
		for k in range(-2, 3): high[i] = maxf(high[i], top[(i + k + N) % N])
	for pass_ in 2:
		var mean := PackedFloat32Array(); mean.resize(N)
		for i in N:
			for k in range(-3, 4): mean[i] += high[(i + k + N) % N] / 7.0
		high = mean
	var lift := 0.0
	for i in N: lift = maxf(lift, top[i] - high[i])
	var path := PackedVector3Array()
	for i in N:
		var th := TAU * i / N
		path.append(Vector3(mid.x + sin(th) * r, high[i] + lift + bar + 0.002, mid.y + cos(th) * r) - neck)
	const M := 10
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in N + 1:
		var p := path[i % N]
		var along := (path[(i + 1) % N] - path[(i + N - 1) % N]).normalized()
		var out := Vector3(sin(TAU * i / N), 0, cos(TAU * i / N))
		out = (out - along * out.dot(along)).normalized()
		var up := out.cross(along).normalized()
		for j in M + 1:
			var ph := TAU * j / M
			var n := out * cos(ph) + up * sin(ph)
			st.set_normal(n); st.set_uv(Vector2(float(i) / N * 6.0, float(j) / M)); st.add_vertex(p + n * bar)
	for i in N:
		for j in M:
			var a := i * (M + 1) + j; var b := a + M + 1
			for t in [a, a + 1, b, a + 1, b + 1, b]: st.add_index(t)
	var ring := MeshInstance3D.new(); ring.mesh = st.commit(); ring.material_override = iron
	# the lock: a block where the two ends of the bar meet, at the nape
	U.add(ring, U.box(0.03, 0.026, 0.02), iron, path[N / 2])
	return ring

## A domed oval (half-axes a, b; height h).
static func _dome(a: float, b: float, h: float, seg: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for r in rings + 1:
		var t := float(r) / rings
		var ring := []
		for s in seg:
			var th := TAU * s / seg
			ring.append(Vector3(cos(th) * a * t, h * sqrt(maxf(0.0, 1.0 - t * t)), sin(th) * b * t))
		pts.append(ring)
	for r in rings:
		for s in seg:
			var s2 := (s + 1) % seg
			var p0: Vector3 = pts[r][s]; var p1: Vector3 = pts[r][s2]; var p2: Vector3 = pts[r + 1][s2]; var p3: Vector3 = pts[r + 1][s]
			U.tri(st, p0, p1, p2, Vector3.UP); U.tri(st, p0, p2, p3, Vector3.UP)
	st.generate_normals()
	return st.commit()

static var _kmat: StandardMaterial3D

## A handkerchief tucked into the collar: a soft fold of fine cloth hanging out over the lapel, narrow where it is
## stuffed in, fuller below, with a rounded lower edge and a few loose folds. Local axes: x across, y down from the
## collar, z forward.
static func kerchief(seed: int, w := 0.13, h := 0.11) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var nu := 20; var nv := 18
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ph1 := rng.randf() * TAU
	var grid := []
	for j in nv + 1:
		var v := float(j) / nv
		var row := []
		for i in nu + 1:
			var u := float(i) / nu
			var side := 2.0 * u - 1.0                                   # -1 .. 1 across
			# narrow at the collar, full by a third of the way down, drawn in again to a rounded end
			var half := w * 0.5 * (0.5 + 0.5 * smoothstep(0.0, 0.35, v)) * (1.0 - 0.3 * smoothstep(0.65, 1.0, v))
			var x := side * half
			var y := -h * (v - 0.2 * v * v * side * side)                 # the lower edge curves up toward its corners
			# the bulge where it is stuffed in, a slight forward hang, and two or three soft folds
			var z := 0.012 * sin(PI * u) * (1.0 - v) * (1.0 - v) + 0.004 * v
			z += 0.0065 * sin(u * TAU * 1.9 + ph1 + v * 1.3) * (0.3 + 0.7 * v) + 0.002 * sin(v * 9.0 + ph1)
			row.append([Vector3(x, y, z), Vector2(u, v)])
		grid.append(row)
	for j in nv:
		for i in nu:
			var a: Array = grid[j][i]; var b: Array = grid[j][i + 1]; var c: Array = grid[j + 1][i + 1]; var d: Array = grid[j + 1][i]
			for tri in [[a, b, c], [a, c, d]]:
				for q in tri:
					st.set_uv(q[1]); st.add_vertex(q[0])
	st.generate_normals(); st.generate_tangents()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	mi.material_override = _material()
	return mi

static func _material() -> StandardMaterial3D:
	if _kmat: return _kmat
	# fine lawn with an embroidered border along the hanging edges: a hem line and a row of small worked eyelets
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		var v := float(y) / n
		for x in n:
			var u := float(x) / n
			var weave := 0.95 + 0.035 * sin(x * 1.9) * sin(y * 2.1)
			var d := minf(minf(u, 1.0 - u), 1.0 - v)                  # distance into the cloth from a hanging edge
			if d < 0.085 and v > 0.12:
				weave *= 0.965
				if absf(d - 0.085) < 0.006 or d < 0.012: weave *= 0.9      # the hem lines
				var along := (v if d < 1.0 - v else u) * 26.0
				if Vector2(fmod(along, 1.0) - 0.5, (d - 0.047) * 26.0).length() < 0.22: weave *= 0.84   # the eyelets
			img.set_pixel(x, y, Color(0.97 * weave, 0.955 * weave, 0.92 * weave, 1.0))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.8, 0.79, 0.76)        # white cloth in this sun burns out to a flat patch otherwise
	m.roughness = 0.9
	m.normal_enabled = true; m.normal_texture = Mats.noise(905, 0.5, 3, 256, true, 1.2)
	_kmat = m
	return m
