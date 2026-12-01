class_name Colony
extends Node3D
## Everything beyond the machine: boulders on the slopes, the colony's lime-washed houses and red tiles,
## the Kommandantur with its flag, the smoke-blackened teahouse with the old Commandant's grave, the pier,
## the boatman's rowing boat, the steamer, palms, and the sea.

var town_boxes := []        # {x, z, hx, hz}
var reserved := []
var tea_group: Node3D
var grave_table: Node3D
var grave_box := {}
var boat: Node3D
var oars := []              # {pivot, hand, s}
var flag: MeshInstance3D
var sea: MeshInstance3D
var px := 0.0
var interact_bodies := []
var wall_mats := []
var shutter_mats := []
var t_stone: Material
var t_dark: Material
var t_trim: Material
var t_wood: Material
var t_roof: Material
var t_ridge: Material

func rnd() -> float: return U.rnd()
func M(n: String) -> Material: return Mats.get_mat(n)
func mesh(parent: Node, m: Mesh, mat, x := 0.0, y := 0.0, z := 0.0) -> MeshInstance3D:
	var mt: Material = Mats.get_mat(mat) if mat is String else mat
	return U.add(parent, m, mt, Vector3(x, y, z))

func proxy(parent: Node3D, key: String, size: Vector3, pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 2; b.collision_mask = 0
	b.set_meta("key", key)
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = size; cs.shape = bs
	b.add_child(cs); b.position = pos
	parent.add_child(b)
	interact_bodies.append(b)
	return b

func _ready() -> void:
	name = "Colony"
	px = Terrain.path_x(74)
	Terrain.harbour_px = px
	# the browser build drew its sea texture with this generator first: burn the same numbers so the rocks fall alike
	U.seed_ = 11
	for i in 2080: rnd()
	_rocks()
	_make_town_materials()
	_kommandantur()
	for z in [51.0, 56.5, 62.0, 67.5, 72.0]:
		for side in [-1, 1]:
			for row in [0, 1]:
				if rnd() < 0.15: continue
				var w := 4.0 + rnd() * 3.0
				var d := 4.5 + rnd() * 2.5
				var h := 5.2 + rnd() * 0.8 if rnd() < 0.32 else 2.8 + rnd() * 1.2
				house(Terrain.path_x(z) + side * (5.2 + w / 2 + row * 9 + rnd() * 1.5), z + (rnd() - 0.5) * 2.0, w, d, h)
	_teahouse()
	for p in [[-7, 54, 6.5, 0.3], [8, 58, 7.5, -0.3], [-14, 68, 5.5, 0.2], [11, 70, 6.2, 0.4], [-2, 74, 6.8, 0.35]]:
		palm(p[0], p[1], p[2], p[3])
	_harbour()
	_sea()

# ---------- rocks ----------

var scans := {}       # name -> [mesh, material]

func _scan(name: String) -> Array:
	if scans.has(name): return scans[name]
	var sc: Node = load("res://assets/models/%s/%s_1k.gltf" % [name, name]).instantiate()
	var out := []
	var st: Array = [sc]
	while not st.is_empty():
		var n = st.pop_back()
		if n is MeshInstance3D:
			var src: StandardMaterial3D = n.mesh.surface_get_material(0)
			var m := ShaderMaterial.new(); m.shader = load("res://shaders/scan_rock.gdshader")
			m.set_shader_parameter("alb", src.albedo_texture)
			m.set_shader_parameter("nrm", src.normal_texture)
			m.set_shader_parameter("arm", src.roughness_texture if src.roughness_texture else src.ao_texture)
			m.set_shader_parameter("sand_alb", load("res://assets/tex/aerial_sand_diff.jpg"))
			m.set_shader_parameter("grain", Mats.noise(601, 0.3, 3, 256))
			out.append([_cliff_front(n.mesh) if name.contains("cliff") else n.mesh, m, n.transform])
		st.append_array(n.get_children())
	sc.free()
	scans[name] = out
	return out

## A scanned cliff face is an open shell, photographed from the front. Seen from behind (from the path as you come
## down through the cutting, over the crest of its wall) the shell is not drawn, but the bits of its ragged rim
## that curl round and face backwards are: black shards standing in the air, in the video's opening shot. Those
## triangles (facing away from the way the shell as a whole faces) are left out. From the front they were never seen.
func _cliff_front(m: Mesh) -> Mesh:
	var im := ImporterMesh.new()             # (so that the mesh keeps levels of detail: there are sixty of these)
	var dropped := 0; var total := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if arr[Mesh.ARRAY_INDEX] == null: return m
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var whole := Vector3.ZERO
		for t in range(0, ix.size(), 3): whole += (vs[ix[t + 1]] - vs[ix[t]]).cross(vs[ix[t + 2]] - vs[ix[t]])
		if whole.length() < 1e-9: return m
		whole = whole.normalized()
		var keep := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			var nn := (vs[ix[t + 1]] - vs[ix[t]]).cross(vs[ix[t + 2]] - vs[ix[t]])
			total += 1
			if nn.length_squared() > 1e-20 and nn.normalized().dot(whole) < 0.0:
				dropped += 1; continue
			keep.append(ix[t]); keep.append(ix[t + 1]); keep.append(ix[t + 2])
		arr[Mesh.ARRAY_INDEX] = keep
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, m.surface_get_material(s), m.surface_get_name(s))
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

## a scanned rock: kind is "boulder", "cliff"; size given as the half-extents the browser build used for its rocks
var _rock_spots: Array = []         # [x, z, reach] of every rock set down so far: plants keep clear of them
func rock(x: float, y: float, z: float, sx: float, sy: float, sz: float, kind := "boulder") -> MeshInstance3D:
	_rock_spots.append([x, z, maxf(sx, sz)])
	var k := rnd() * 10.0
	var pick := int(floor(rnd() * 3.0))
	var nm := "namaqualand_boulder_02" if (kind == "boulder" and pick != 1) else ("namaqualand_boulder_05" if kind == "boulder" else "namaqualand_cliff_01")
	# the photographed set has more shapes than the browser's three rock colours: spread them about
	if kind == "boulder": nm = ["namaqualand_boulder_02", "namaqualand_boulder_03", "namaqualand_boulder_04", "namaqualand_boulder_05", "namaqualand_boulder_06"][int(k * 7.3) % 5]
	var sc: Array = _scan(nm)[0]
	var half: Vector3 = (sc[0] as Mesh).get_aabb().size * 0.5
	var mi := U.add(self, sc[0], sc[1], Vector3(x, y, z))
	mi.scale = Vector3(sx / half.x, sy / maxf(half.y * 2.0, 0.01), sz / half.z)
	mi.rotation = Vector3((rnd() - 0.5) * 0.25, rnd() * 6.28, (rnd() - 0.5) * 0.25)
	mi.set_instance_shader_parameter("variant", k / 10.0)
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	return mi

var _cliff_n := 0
## the scanned cliff faces are open shells, photographed from the front only: from the town you would see their
## missing backs as rock fragments floating over the ridge, so they are hidden while you are down there
var cliffs: Array[MeshInstance3D] = []
var town_cliffs: Array[MeshInstance3D] = []   # the reverse: faces on the outer slope, seen only from the town
var _town_view := false
func town_view(on: bool) -> void:
	if on == _town_view: return
	_town_view = on
	for c in cliffs: c.visible = not on
	for c in town_cliffs: c.visible = on

func cliff(x: float, z: float, s: float, yaw: float, sink := 0.6) -> MeshInstance3D:
	# every fifth face is the second, larger cliff scan (it is 20 m long, so it comes in smaller)
	_cliff_n += 1
	var big := _cliff_n % 5 == 0
	var sc: Array = _scan("namaqualand_cliff_02" if big else "namaqualand_cliff_01")[0]
	if big: s *= 0.55
	var mi := U.add(self, sc[0], sc[1], Vector3(x, Terrain.drawn_at(x, z) - sink * s, z))
	mi.scale = Vector3(s, s * (0.85 + rnd() * 0.5), s)
	mi.rotation = Vector3((rnd() - 0.5) * 0.12, yaw, (rnd() - 0.5) * 0.12)
	mi.set_instance_shader_parameter("variant", rnd())
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	cliffs.append(mi)
	return mi

func _rocks() -> void:
	for i in 85:
		var a := rnd() * 6.283
		var r := 14.0 + rnd() * 16.0
		var x := cos(a) * r; var z := sin(a) * r
		if z > 6.0 and absf(x - Terrain.path_x(z)) < 4.4: continue
		var h := Terrain.drawn_at(x, z)
		if h < 0.8: continue
		var s := 0.6 + rnd() * 1.3
		var sx := s * (1.0 + rnd() * 0.7); var sy := s * (0.5 + rnd() * 0.9); var sz := s * (1.0 + rnd() * 0.7)
		if i % 3 == 0:
			# on a steep slope a wide rock set at its centre's height hangs out over the downhill side:
			# bed it toward the lowest ground under its footprint instead
			var low := h
			for o in [Vector2(sx, 0), Vector2(-sx, 0), Vector2(0, sz), Vector2(0, -sz)]: low = minf(low, Terrain.drawn_at(x + o.x, z + o.y))
			rock(x, lerpf(h, low, 0.75) - 0.3 * s, z, sx, sy, sz)
	var zz := 12.0
	while zz < 46.0:
		for sd in [-1, 1]:
			if rnd() < 0.4: continue
			var x: float = Terrain.path_x(zz) + sd * (2.6 + rnd() * 1.4)
			var s := 0.35 + rnd() * 0.9
			rock(x, Terrain.drawn_at(x, zz) - 0.1 * s, zz, s, s * 0.7, s)
		zz += 1.9
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	# weathered rock faces all round the valley, facing in, so the slopes read as rock rather than smooth sand
	for ring in [[15.5, 19.0, 30, 1.1, 2.0], [21.0, 27.0, 22, 1.8, 3.2], [28.0, 33.0, 14, 2.6, 4.0]]:
		for i in ring[2]:
			var a: float = (i + rng.randf() * 0.7) / ring[2] * TAU
			var r: float = lerpf(ring[0], ring[1], rng.randf())
			var x := cos(a) * r; var z := sin(a) * r
			if z > 4.0 and absf(x - Terrain.path_x(z)) < 6.5: continue
			if z > 40.0: continue
			var cm := cliff(x, z, lerpf(ring[3], ring[4], rng.randf()), atan2(-x, -z) + (rng.randf() - 0.5) * 0.7)
			# the far rings sit up on the slopes: their shadows fall on nothing you walk on
			if ring[0] > 20.0: cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# rock faces on the outer slope of the ridge, facing down toward the colony
	for i in 14:
		var x := lerpf(-34.0, 26.0, (i + rng.randf() * 0.8) / 14.0)
		var z := 33.0 + rng.randf() * 6.0
		if absf(x - Terrain.path_x(z)) < 6.0: continue
		if Terrain.drawn_at(x, z) < 1.0: continue
		var tc := cliff(x, z, lerpf(1.0, 1.7, rng.randf()), (rng.randf() - 0.5) * 0.8 + atan2(x * 0.02, 1.0), 1.0)
		cliffs.erase(tc); town_cliffs.append(tc); tc.visible = false
		tc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the cutting the path climbs through: rock walls either side, facing the path
	var pz := 13.0
	while pz < 44.0:
		for sd in [-1, 1]:
			if rng.randf() < 0.25: continue
			var x: float = Terrain.path_x(pz) + sd * (3.6 + rng.randf() * 1.2)
			var s := 0.9 + rng.randf() * 1.1
			rock(x, Terrain.drawn_at(x, pz) - 0.35 * s, pz, s * 1.4, s * (1.2 + rng.randf()), s * 1.1)
		pz += 3.2
	# pebbles and stones scattered over the valley floor: scanned stones, instanced
	var pebs := _scan("namaqualand_rocks_01")
	for pi_ in pebs.size():
		var xf := []
		var n := 45
		for i in n:
			var a := rng.randf() * TAU
			var r := 2.4 + pow(rng.randf(), 0.8) * 17.0
			var x := cos(a) * r; var z := sin(a) * r
			if Vector2(x, z).length() < 2.0: continue
			var s := 0.3 + pow(rng.randf(), 2.5) * 2.4
			xf.append(Transform3D(Basis.from_euler(Vector3((rng.randf() - 0.5) * 0.4, rng.randf() * TAU, (rng.randf() - 0.5) * 0.4)).scaled(Vector3.ONE * s), Vector3(x, Terrain.drawn_at(x, z) - 0.01 * s, z) - (pebs[pi_][2] as Transform3D).origin * 0.0))
		# small pebbles: no shadow passes (four cascades of them cost ~2.5 ms); SSAO grounds them up close
		U.multimesh_clustered(self, pebs[pi_][0], pebs[pi_][1], xf, false)
	# scanned stones, a few groups near the machine and the path
	var stones := _scan("namaqualand_stones_01")
	for si in stones.size():
		var xs := []
		for i in 18:
			var a := rng.randf() * TAU
			var r := 3.0 + pow(rng.randf(), 0.7) * 12.0
			var x := cos(a) * r; var z := sin(a) * r
			var sc_ := 0.8 + rng.randf() * 1.6
			xs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc_), Vector3(x, Terrain.drawn_at(x, z), z)))
		U.multimesh_clustered(self, stones[si][0], stones[si][1], xs)
	_plants(rng)
	# the fine grit: a cheap low-poly stone, many of them
	var low := SphereMesh.new(); low.radius = 1.0; low.height = 1.4; low.radial_segments = 7; low.rings = 4
	var xf2 := []
	for i in 1200:
		var a := rng.randf() * TAU
		var r := 2.5 + pow(rng.randf(), 0.8) * 18.0
		var x := cos(a) * r; var z := sin(a) * r
		var s := 0.012 + pow(rng.randf(), 3.0) * 0.06
		xf2.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 6.0, 0)).scaled(Vector3(s, s * 0.6, s * 1.2)), Vector3(x, Terrain.drawn_at(x, z) + s * 0.2, z)))
	U.multimesh_clustered(self, low, Mats.get_mat("rock"), xf2, false)

## sparse, dry life on the slopes: dead quiver trees, fallen branches, succulents hugging the rock
func _plants(rng: RandomNumberGenerator) -> void:
	var place := func(name: String, x: float, z: float, s: float, sink := 0.05) -> Node3D:
		var n := U.model(name)
		add_child(n)
		n.position = Vector3(x, Terrain.drawn_at(x, z) - sink * s, z)
		n.rotation = Vector3((rng.randf() - 0.5) * 0.15, rng.randf() * TAU, (rng.randf() - 0.5) * 0.15)
		n.scale = Vector3.ONE * s
		return n
	# A plant's model is made for level ground: a cluster of rosettes a metre across, a shrub of several stems, a
	# branch two metres long. Set down whole on a slope, its uphill pieces were buried and its downhill ones hung in
	# the air over their own shadows (by up to 2.4 m, measured: tools/footing.py). Each piece is let down by itself
	# onto the lowest ground under it.
	var settle := func(nd: Node3D, sink: float) -> void:
		for c in nd.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			var g := mi.global_transform
			var box := g * mi.get_aabb()
			var mid := box.get_center()
			# (a small piece sits on the ground under its middle; a long one, a branch or a wide shrub, on the lowest
			# ground under it, so that no end of it hangs in the air)
			var low := Terrain.drawn_at(mid.x, mid.z)
			if maxf(box.size.x, box.size.z) > 0.6:
				for o in [Vector2(0.3, 0.3), Vector2(-0.3, 0.3), Vector2(0.3, -0.3), Vector2(-0.3, -0.3)]:
					low = minf(low, Terrain.drawn_at(mid.x + o.x * box.size.x, mid.z + o.y * box.size.z))
			# (its own lowest point, not its box's: a branch lying at a slant has a box that reaches well under it)
			var foot := INF
			for s in mi.mesh.get_surface_count():
				var vs = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				if vs != null:
					for v in (vs as PackedVector3Array): foot = minf(foot, (g * v).y)
			if foot == INF: foot = box.position.y
			mi.global_position.y += low - sink - foot
	var ok := func(x: float, z: float) -> bool:
		if Vector2(x, z - 0.5).length() < 6.5: return false
		if z > 4.0 and absf(x - Terrain.path_x(z)) < 3.2: return false
		return z < 44.0
	# Is there a rock here? The plants were set down without asking: dead trunks stood up through boulders (their
	# bleached tops on the rock like perched birds), branches and succulents lay inside them. Each is still drawn
	# from the same numbers at the same place (so everything set down after them falls where it did); one that
	# finds itself in a rock is moved to the nearest clear ground within 3 m (a trunk), or left out.
	var in_rock := func(x: float, z: float, room: float) -> bool:
		for r in _rock_spots:
			if Vector2(x - r[0], z - r[1]).length() < float(r[2]) * 0.9 + room: return true
		return false
	var clear_near := func(x: float, z: float, room: float):
		for ring in range(1, 7):
			for k in 8:
				var a := TAU * k / 8.0 + ring * 0.4
				var q := Vector2(x + cos(a) * ring * 0.5, z + sin(a) * ring * 0.5)
				if ok.call(q.x, q.y) and not in_rock.call(q.x, q.y, room): return q
		return null
	var moved := 0; var left_out := 0
	var n := 0; var guard := 0
	while n < 11 and guard < 400:
		guard += 1
		var a := rng.randf() * TAU; var r := 11.0 + rng.randf() * 12.0
		var x := cos(a) * r; var z := sin(a) * r
		if not ok.call(x, z): continue
		var s := 1.6 + rng.randf() * 1.2
		var nd: Node3D = place.call("dead_quiver_trunk", x, z, s, 0.1); n += 1
		if in_rock.call(x, z, 0.25):
			var q = clear_near.call(x, z, 0.25)
			if q == null:
				nd.queue_free(); left_out += 1
			else:
				nd.position = Vector3(q.x, Terrain.drawn_at(q.x, q.y) - 0.1 * s, q.y); moved += 1
	n = 0; guard = 0
	while n < 26 and guard < 600:
		guard += 1
		var a := rng.randf() * TAU; var r := 6.0 + rng.randf() * 16.0
		var x := cos(a) * r; var z := sin(a) * r
		if not ok.call(x, z): continue
		var nd: Node3D = place.call("dead_quiver_branch_01", x, z, 1.0 + rng.randf() * 1.5, 0.0)
		nd.rotation.x = PI / 2 * (0.7 + rng.randf() * 0.3)
		n += 1
		if in_rock.call(x, z, 0.1):
			nd.queue_free(); left_out += 1
		else: settle.call(nd, 0.03)
	n = 0; guard = 0
	while n < 18 and guard < 600:
		guard += 1
		var a := rng.randf() * TAU; var r := 9.0 + rng.randf() * 10.0
		var x := cos(a) * r; var z := sin(a) * r
		if not ok.call(x, z): continue
		var nd: Node3D = place.call("cheiridopsis_succulent" if n % 3 else "othonna_cerarioides", x, z, 0.6 + rng.randf() * 0.6, 0.05); n += 1
		if in_rock.call(x, z, 0.1):
			nd.queue_free(); left_out += 1
		else: settle.call(nd, 0.02)
	if moved + left_out > 0: print("plants: %d dead trunks moved off rocks, %d plants left out (they lay inside a rock)" % [moved, left_out])

# ---------- the colony ----------

func _plaster_tex() -> NoiseTexture2D:
	var t := Mats.noise(301, 0.02, 6, 512)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.78, 0.72, 0.64), Color(0.93, 0.91, 0.88), Color(0.98, 0.97, 0.95), Color(1, 1, 1)])
	var t2 := t.duplicate(); t2.color_ramp = g
	return t2

## weathered lime-wash (shaders/plaster.gdshader); walls set their ground and eaves heights per instance
func plaster_mat(tint: Color, kind := "white_plaster_02") -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/plaster.gdshader")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("alb", load("res://assets/tex/%s_diff.jpg" % kind))
	m.set_shader_parameter("nrm", load("res://assets/tex/%s_nor.jpg" % kind))
	m.set_shader_parameter("rgh", load("res://assets/tex/%s_rough.jpg" % kind))
	m.set_shader_parameter("grain", Mats.noise(351, 0.05, 4, 256))
	return m

func _wall(mi: MeshInstance3D, ground: float, top: float) -> void:
	mi.set_meta("dynamic", true)   # keeps U.merge from folding it into a mesh without these per-instance values
	mi.set_instance_shader_parameter("ground_y", ground)
	mi.set_instance_shader_parameter("top_y", top)

func _make_town_materials() -> void:
	var i := 0
	for c in [0xf1e9d8, 0xece0c6, 0xe6d2a8, 0xdab27c, 0xcf9474, 0xb7cdd4, 0xf4efe4, 0xe9d9b8]:
		# lime-wash over photographed plaster: half the houses clean, half cracked and patched
		var kind := "white_plaster_02" if i % 2 == 0 else "damaged_plaster"
		wall_mats.append(plaster_mat(U.hexc(c).lightened(0.1), kind))
		i += 1
	for c in [0x2f5d62, 0x34658a, 0x6b4a2e, 0x52693a, 0x8a2e1e, 0x2c4b6e]:
		var m := Mats.std(U.hexc(c), 0.7)
		m.normal_enabled = true; m.normal_texture = Mats.noise(303, 0.3, 3, 256, true, 3.0); m.normal_scale = 0.5
		m.uv1_triplanar = true; m.uv1_scale = Vector3(1, 6, 1)
		shutter_mats.append(m)
	t_stone = Mats.col(0x9c8a72, 1.0); t_dark = Mats.col(0x1c1612, 1.0); t_trim = Mats.col(0xece4d3, 0.9); t_wood = M("crate")
	var roof := Mats.std(Color(1.0, 0.92, 0.88), 1.0)
	roof.albedo_texture = load("res://assets/tex/clay_roof_tiles_02_diff.jpg")
	roof.normal_enabled = true; roof.normal_texture = load("res://assets/tex/clay_roof_tiles_02_nor.jpg"); roof.normal_scale = 1.3
	roof.roughness_texture = load("res://assets/tex/clay_roof_tiles_02_rough.jpg")
	roof.uv1_scale = Vector3(1.6, 1.6, 1.6)
	t_roof = roof
	t_ridge = Mats.col(0x7e3a1f, 0.85)

var t_glass: StandardMaterial3D
var t_iron: Material
var _louvre: ArrayMesh
var _door_mesh: ArrayMesh

## a louvred shutter leaf, 0.33 x 0.92 m: a frame and twelve angled slats (built once, shared)
func _louvre_mesh() -> ArrayMesh:
	if _louvre: return _louvre
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(m: Mesh, xf: Transform3D): st.append_from(m, 0, xf)
	for zz in [-0.15, 0.15]: add.call(U.box(0.035, 0.92, 0.03), Transform3D(Basis(), Vector3(0, 0, zz)))
	for yy in [-0.445, 0.445]: add.call(U.box(0.035, 0.03, 0.33), Transform3D(Basis(), Vector3(0, yy, 0)))
	for k in 13:
		add.call(U.box(0.008, 0.07, 0.28), Transform3D(Basis(Vector3.BACK, 0.75), Vector3(0, -0.4 + k * 0.066, 0)))
	_louvre = st.commit()
	return _louvre

## a four-panel door leaf, 0.95 x 2.12 m, with raised panels (built once, shared)
func _door_leaf() -> ArrayMesh:
	if _door_mesh: return _door_mesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(U.box(0.05, 2.12, 0.95), 0, Transform3D.IDENTITY)
	for py in [0.5, -0.45]:
		for pz in [-0.22, 0.22]:
			st.append_from(U.box(0.02, 0.8, 0.32), 0, Transform3D(Basis(), Vector3(0.03, py, pz)))
			st.append_from(U.box(0.012, 0.66, 0.24), 0, Transform3D(Basis(), Vector3(0.045, py, pz)))
	_door_mesh = st.commit()
	return _door_mesh

## windows and doors set into a thick wall: a deep plaster surround, sill and lintel, glazing bars over glass with a
## dark room behind, louvred shutters (some swung open), iron grilles on some street windows; panelled doors with a
## transom light, iron handle and a worn step
func opening(parent: Node3D, shutter: Material, ppx: float, pz: float, ry: float, wy: float, kind := "window") -> Node3D:
	var g := U.grp(parent, Vector3(ppx, 0, pz)); g.rotation.y = ry
	if not t_glass:
		t_glass = StandardMaterial3D.new(); t_glass.albedo_color = Color(0.1, 0.12, 0.13); t_glass.roughness = 0.04
		t_glass.metallic_specular = 0.9; t_glass.metallic = 0.2
		t_iron = Mats.get_mat("iron_plain")
	if kind == "door":
		for zz in [-0.6, 0.6]: mesh(g, U.box(0.16, 2.75, 0.14), t_trim, 0.06, 1.37, zz)
		mesh(g, U.box(0.2, 0.18, 1.5), t_trim, 0.08, 2.82, 0)
		mesh(g, U.box(0.04, 2.7, 1.06), t_dark, 0.0, 1.35, 0)
		var leaf := mesh(g, _door_leaf(), t_wood, 0.06, 1.06, 0)
		if rnd() < 0.2: leaf.rotation.y = 0.5; leaf.position.z = -0.25
		mesh(g, U.box(0.03, 0.45, 0.95), t_glass, 0.05, 2.47, 0)
		for k in 3: mesh(g, U.box(0.035, 0.45, 0.025), t_wood, 0.065, 2.47, -0.32 + k * 0.32)
		mesh(g, U.sphere(0.025, 8, 6), t_iron, 0.1, 1.0, 0.36)
		mesh(g, U.box(0.42, 0.14, 1.45), t_stone, 0.2, 0.07, 0)
		return g
	# deep surround: the window reads as set back in a 25 cm wall
	for zz in [-0.47, 0.47]: mesh(g, U.box(0.22, 1.18, 0.1), t_trim, 0.1, wy, zz)
	mesh(g, U.box(0.22, 0.12, 1.04), t_trim, 0.1, wy + 0.6, 0)
	mesh(g, U.box(0.26, 0.09, 1.12), t_stone, 0.14, wy - 0.6, 0)
	mesh(g, U.box(0.03, 0.03, 1.12), t_stone, 0.27, wy - 0.655, 0)
	mesh(g, U.box(0.02, 1.0, 0.84), t_dark, -0.02, wy, 0)
	mesh(g, U.box(0.015, 1.0, 0.84), t_glass, 0.02, wy, 0)
	for zz in [-0.21, 0.21]: mesh(g, U.box(0.03, 1.0, 0.03), t_wood, 0.035, wy, zz)
	for yy in [-0.17, 0.17]: mesh(g, U.box(0.03, 0.03, 0.84), t_wood, 0.035, wy + yy, 0)
	mesh(g, U.box(0.04, 1.04, 0.05), t_wood, 0.03, wy, 0)
	if wy < 2.0 and rnd() < 0.35:
		for k in 5: mesh(g, U.cyl(0.009, 0.009, 1.0, 5), t_iron, 0.17, wy, -0.36 + k * 0.18)
		for yy in [-0.42, 0.42]: mesh(g, U.box(0.015, 0.02, 0.84), t_iron, 0.17, wy + yy, 0)
	if shutter:
		var open_ := rnd() < 0.45
		for s in [-1, 1]:
			var leaf := mesh(g, _louvre_mesh(), shutter, 0.2, wy, s * 0.255)
			if open_:
				leaf.position = Vector3(0.24, wy, s * 0.62); leaf.rotation.y = s * (PI / 2 - 0.15)
	return g

func house(x: float, z: float, w: float, d: float, h: float, o := {}) -> Node3D:
	var tx := Terrain.tea_x()
	if not o.get("force", false) and absf(x - tx) < 3.9 + w / 2 and absf(z - Terrain.TEA_Z) < 4.9 + d / 2: return null
	if not o.get("force", false):
		for r in reserved:
			if absf(x - r.x) < r.hx + w / 2 + 0.6 and absf(z - r.z) < r.hz + d / 2 + 0.6: return null
	town_boxes.append({"x": x, "z": z, "hx": w / 2, "hz": d / 2})
	var y := minf(minf(Terrain.drawn_at(x - w / 2, z - d / 2), Terrain.drawn_at(x + w / 2, z - d / 2)), minf(Terrain.drawn_at(x - w / 2, z + d / 2), Terrain.drawn_at(x + w / 2, z + d / 2)))
	var g := U.grp(self, Vector3(x, y, z))
	var wall: Material = o.get("wall", wall_mats[int(floor(rnd() * wall_mats.size()))])
	var sh: Material = shutter_mats[int(floor(rnd() * shutter_mats.size()))] if rnd() < 0.85 else null
	var side: int = o.get("side", 1 if x < Terrain.path_x(z) else -1)
	var ry := 0.0 if side > 0 else PI
	_wall(mesh(g, U.box(w, h + 1.5, d), wall, 0, (h - 1.5) / 2, 0), y, y + h)
	mesh(g, U.box(w + 0.08, 0.6, d + 0.08), t_stone, 0, 0.1, 0)
	mesh(g, U.box(w + 0.14, 0.16, d + 0.14), t_trim, 0, h - 0.05, 0)
	var two := h > 4.6
	var dz := (rnd() - 0.5) * d * 0.3
	opening(g, sh, side * w / 2, dz, ry, 0, "door")
	for wz in [dz - 1.45, dz + 1.45]:
		if absf(wz) < d / 2 - 0.6: opening(g, sh, side * w / 2, wz, ry, 1.55)
	if two:
		var n := maxi(2, int(floor(d / 1.7)))
		for k in n: opening(g, sh, side * w / 2, -d / 2 + (k + 0.5) * d / n, ry, h - 1.45)
		if rnd() < 0.55:
			var b := U.grp(g, Vector3(side * w / 2, h - 2.15, 0)); b.rotation.y = ry
			mesh(b, U.box(0.85, 0.12, 2.4), t_stone, 0.42, 0, 0)
			mesh(b, U.box(0.05, 0.05, 2.4), t_wood, 0.82, 0.95, 0)
			for k in 11: mesh(b, U.box(0.03, 0.95, 0.03), t_wood, 0.82, 0.48, -1.2 + k * 0.24)
			for s in [-1, 1]: mesh(b, U.box(0.8, 0.05, 0.05), t_wood, 0.42, 0.95, s * 1.2)
	for zs in [-1, 1]:
		opening(g, sh, side * w * 0.15, zs * d / 2, -PI / 2 if zs > 0 else PI / 2, h - 1.45 if two else 1.55)
	var roof_kind = o.get("roof", null)
	if roof_kind == "tile" or (roof_kind == null and rnd() < 0.55):
		var rh := 0.8 + w * 0.13
		var len_ := sqrt(w * w / 4 + rh * rh) + 0.5
		var ang := atan2(rh, w / 2)
		var gable := U.extrude(PackedVector2Array([Vector2(-w / 2, 0), Vector2(w / 2, 0), Vector2(0, rh)]), d)
		_wall(mesh(g, gable, wall, 0, h, -d / 2), y, y + h + rh)
		for s in [-1, 1]:
			var slab := mesh(g, U.box(len_, 0.1, d + 0.55), t_roof, s * w / 4 + s * sin(ang) * 0.06, h + rh / 2 + cos(ang) * 0.06, 0)
			slab.rotation.z = -s * ang
			# the eave: barrel-tile ends in a row, a fascia board and rafter tails under the overhang
			var sf := float(s)
			var ex: float = sf * w / 4 + sf * cos(ang) * len_ / 2
			var ey: float = h + rh / 2 + cos(ang) * 0.06 - sin(ang) * len_ / 2
			var nt := int((d + 0.5) / 0.19)
			for k in nt:
				var tz := -(d + 0.5) / 2 + (k + 0.5) * (d + 0.5) / nt
				var tile := mesh(g, U.cyl(0.062, 0.07, 0.22, 7), t_ridge, ex - s * cos(ang) * 0.08, ey + 0.05 + sin(ang) * 0.08, tz)
				tile.rotation = Vector3(0, 0, s * (PI / 2 - ang))
			mesh(g, U.box(0.03, 0.14, d + 0.55), t_wood, ex - s * 0.02, ey - 0.03, 0)
			for k in int(d / 0.6) + 1:
				var raf := mesh(g, U.box(0.38, 0.07, 0.06), t_wood, ex - s * 0.2, ey - 0.08, -d / 2 + k * 0.6)
				raf.rotation.z = -s * ang
		mesh(g, U.cyl(0.08, 0.08, d + 0.55, 8), t_ridge, 0, h + rh + 0.07, 0).rotation.x = PI / 2
		if rnd() < 0.5: mesh(g, U.box(0.42, 1.1, 0.42), wall, -side * w * 0.2, h + rh * 0.6 + 0.3, (rnd() - 0.5) * d * 0.5)
	else:
		for e in [[0, d / 2, w, 0.2], [0, -d / 2, w, 0.2], [w / 2, 0, 0.2, d], [-w / 2, 0, 0.2, d]]:
			_wall(mesh(g, U.box(e[2], 0.6, e[3]), wall, e[0], h + 0.3, e[1]), y, y + h + 0.6)
			mesh(g, U.box(e[2] + 0.08, 0.08, e[3] + 0.08), t_trim, e[0], h + 0.62, e[1])
		# roof-beam ends through the street wall, and a tin rain spout or two
		var nb := int(d / 0.8)
		for k in nb: mesh(g, U.cyl(0.06, 0.07, 0.4, 7), t_wood, side * (w / 2 + 0.12), h - 0.25, -d / 2 + (k + 0.5) * d / nb).rotation.z = PI / 2
		for k in 2:
			var sp := mesh(g, U.box(0.5, 0.1, 0.14), Mats.get_mat("iron_plain"), side * (w / 2 + 0.22), h + 0.15, (k - 0.5) * d * 0.6)
			sp.rotation.z = side * -0.15
		if rnd() < 0.45: mesh(g, U.cyl(0.45, 0.45, 0.9, 14), Mats.col(0x8e8a80, 0.6, 0.4), -side * w * 0.2, h + 0.45, (rnd() - 0.5) * d * 0.4)
	if not two and rnd() < 0.5:
		var am := Mats.std(U.hexc([0x9a2c1b, 0xc49a4c, 0x3d6b72, 0xe8dcc0][int(floor(rnd() * 4))]), 0.9)
		am.cull_mode = BaseMaterial3D.CULL_DISABLED
		var aw := mesh(g, U.box(1.3, 0.04, 2.2), am, side * (w / 2 + 0.6), 2.55, dz)
		aw.rotation.z = side * 0.38
		for s in [-1, 1]: mesh(g, U.cyl(0.03, 0.03, 2.4, 6), t_wood, side * (w / 2 + 1.15), 1.2, dz + s * 1.0)
	# one draw per material per house (frames, sills, shutters, beams...); the plaster walls keep their own settings
	if is_inside_tree(): U.merge(g)
	return g

func _kommandantur() -> void:
	var z0 := 67.5; var w := 9.0; var d := 13.0; var h := 7.4
	var x0 := Terrain.path_x(z0) + 5.4 + w / 2 + 1.6
	reserved.append({"x": x0, "z": z0, "hx": w / 2 + 1.8, "hz": d / 2})
	# ochre lime-wash over photographed plaster, like the houses (the old noise ramp read as leopard spots)
	var wm := plaster_mat(U.hexc(0xe8c992))
	wm.set_shader_parameter("spall_amount", 0.35)   # the Commandant's house is kept up better than the rest
	var g := house(x0, z0, w, d, h, {"force": true, "wall": wm, "side": -1, "roof": "flat"})
	var fx := -w / 2 - 1.7
	var col := Mats.col(0xf1ead9, 0.85)
	# Tuscan columns: a swelling shaft (entasis), a moulded base on a square plinth, a capital with its echinus and abacus
	var stone2 := plaster_mat(Color(0.93, 0.9, 0.82))
	stone2.set_shader_parameter("spall_amount", 0.0)
	for k in 6:
		var cz := -d / 2 + 0.6 + k * (d - 1.2) / 5
		for yh in [[0.25, 3.4], [3.95, 3.2]]:
			var y0: float = yh[0]; var hh: float = yh[1]
			var shaft := _column_shaft(0.19, 0.155, hh - 0.5, 20)
			mesh(g, shaft, col, fx, y0 + 0.3, cz)
			mesh(g, U.box(0.5, 0.12, 0.5), col, fx, y0 + 0.06, cz)
			mesh(g, U.torus(0.205, 0.05, 8, 24), col, fx, y0 + 0.17, cz)
			mesh(g, U.torus(0.18, 0.03, 6, 24), col, fx, y0 + 0.25, cz)
			mesh(g, U.torus(0.165, 0.025, 6, 24), col, fx, y0 + hh - 0.22, cz)
			mesh(g, U.cyl(0.24, 0.17, 0.1, 20), col, fx, y0 + hh - 0.14, cz)
			mesh(g, U.box(0.52, 0.1, 0.52), col, fx, y0 + hh - 0.05, cz)
	# entablatures over each storey: architrave, frieze, and a cornice carried on a row of dentils
	for ey in [3.62, 7.12]:
		mesh(g, U.box(1.95, 0.22, d + 0.3), col, -w / 2 - 0.95, ey + 0.11, 0)
		mesh(g, U.box(1.98, 0.3, d + 0.34), stone2, -w / 2 - 0.96, ey + 0.37, 0)
		var nd := int((d + 0.3) / 0.16)
		for k in nd: mesh(g, U.box(0.07, 0.07, 0.08), col, -w / 2 - 1.98, ey + 0.56, -(d + 0.3) / 2 + (k + 0.5) * (d + 0.3) / nd)
		mesh(g, U.box(2.15, 0.1, d + 0.55), t_trim, -w / 2 - 1.02, ey + 0.65, 0)
		mesh(g, U.box(2.2, 0.06, d + 0.6), t_trim, -w / 2 - 1.03, ey + 0.72, 0)
	mesh(g, U.box(1.9, 0.28, d + 0.3), t_stone, -w / 2 - 0.95, 0.12, 0)
	# three steps up to the door in the middle of the colonnade
	for k in 3: mesh(g, U.box(0.42, 0.14, 2.6 - k * 0.3), t_stone, fx - 0.55 + k * 0.28, 0.07 + k * 0.14 - 0.14, 0)
	# the gallery: a turned-baluster balustrade with a stone handrail, instead of sticks
	mesh(g, U.box(0.16, 0.08, d), stone2, fx, 4.88, 0)
	mesh(g, U.box(0.2, 0.08, d), stone2, fx, 4.0, 0)
	var bal := _baluster(0.8)
	var nb := int(d / 0.22)
	for k in nb:
		var bz := -d / 2 + (k + 0.5) * d / nb
		if absf(fposmod(bz + d / 2 - 0.6, (d - 1.2) / 5.0)) < 0.26: continue   # columns stand there
		mesh(g, bal, col, fx, 4.04, bz)
	# rusticated quoins up the street corners, string course at the floor line
	for cz in [-d / 2, d / 2]:
		for k in 14:
			var big := k % 2 == 0
			mesh(g, U.box(0.12, 0.42, 0.62 if big else 0.4), stone2, -w / 2 - 0.04, 0.4 + k * 0.5, cz - signf(cz) * (0.31 if big else 0.2))
	mesh(g, U.box(0.14, 0.16, d + 0.1), stone2, -w / 2 - 0.05, 3.85, 0)
	# the name over the door
	var st := Paint.texture(Vector2i(1024, 128), func(n: Node2D):
		n.draw_rect(Rect2(0, 0, 1024, 128), Color("#efe6d2"))
		n.draw_string(Paint.font("serif_bold"), Vector2(0, 92), "K O M M A N D A N T U R", HORIZONTAL_ALIGNMENT_CENTER, 1024, 72, Color("#3a2a1c")))
	var sm := StandardMaterial3D.new(); sm.albedo_texture = st; sm.roughness = 0.9
	var pm := QuadMesh.new(); pm.size = Vector2(5.6, 0.7)
	var sign := mesh(g, pm, sm, -w / 2 - 2.12, 6.75, 0); sign.rotation.y = -PI / 2
	mesh(g, U.cyl(0.05, 0.06, 6, 8), Mats.col(0xd8d0c0), -1, h + 3.6, -d / 2 + 1.5)
	var fm := Mats.std(U.hexc(0x9a2c1b), 0.95); fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fq := PlaneMesh.new(); fq.size = Vector2(1.9, 1.2); fq.subdivide_width = 12; fq.subdivide_depth = 6; fq.orientation = PlaneMesh.FACE_Z
	var arr := fq.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var u := (v[i].x + 0.95) / 1.9
		v[i].z = sin(u * 4.0) * 0.08 * u; v[i].y -= u * u * 0.35
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = null; arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var stt := SurfaceTool.new(); stt.create_from(am, 0); stt.generate_normals()
	# (it flies: waves run out along it from the pole, larger toward the fly. It was a wave frozen in the mesh.)
	flag = mesh(g, stt.commit(), Mats.moved(fm, "", """
	{
		float fly = clamp((VERTEX.x + 0.95) / 1.9, 0.0, 1.0);
		float run = fly * 6.5 - TIME * 4.6;
		VERTEX.z += (sin(run) * 0.085 + sin(run * 2.3 + 1.7) * 0.028) * fly;
		VERTEX.y += sin(run * 0.8 + 0.6) * 0.035 * fly * fly;
		NORMAL = normalize(NORMAL + vec3(-(cos(run) * 0.5 + cos(run * 2.3 + 1.7) * 0.35) * fly, 0.0, 0.0));
	}
"""), -1, h + 5.8, -d / 2 + 1.5 + 0.97)
	flag.rotation.y = PI / 2
	for k in 2: mesh(g, U.box(1.2, 0.8, 0.9), t_wood, -w / 2 - 3.4, 0.4, -4 + k * 7.6)

## a column shaft with entasis: widest a third of the way up, tapering to the top
func _column_shaft(r0: float, r1: float, h: float, seg: int) -> ArrayMesh:
	var pts := PackedVector3Array(); var rad := PackedFloat32Array()
	for i in 13:
		var t := i / 12.0
		pts.append(Vector3(0, t * h, 0))
		rad.append(lerpf(r0, r1, t) + sin(clampf(t / 0.9, 0.0, 1.0) * PI) * 0.008)
	return _lathe(pts, rad, seg)

## a turned baluster: a vase on a foot, a neck, a collar under the cap
func _baluster(h: float) -> ArrayMesh:
	var prof := [[0.0, 0.05], [0.08, 0.05], [0.1, 0.035], [0.25, 0.06], [0.42, 0.04], [0.55, 0.022], [0.62, 0.03], [0.7, 0.022], [0.78, 0.045], [0.8, 0.045]]
	var pts := PackedVector3Array(); var rad := PackedFloat32Array()
	for p in prof: pts.append(Vector3(0, p[0] * h / 0.8, 0)); rad.append(p[1])
	return _lathe(pts, rad, 10)

func _teahouse() -> void:
	var tx := Terrain.tea_x()
	tea_group = U.grp(self, Vector3(tx, Terrain.TEA_Y, Terrain.TEA_Z), "Teahouse")
	var plaster := plaster_mat(Color(0.94, 0.85, 0.7), "damaged_plaster")
	var soot := Mats.col(0x3a2e24, 1.0)
	soot.normal_enabled = true; soot.normal_texture = load("res://assets/tex/damaged_plaster_nor.jpg"); soot.uv1_triplanar = true; soot.uv1_scale = Vector3.ONE * 0.5
	var timber := M("crate")
	var dark_timber := Mats.col(0x33271c, 0.85)
	# walls: plaster outside, soot-blackened inside (a thin dark skin on the inner face)
	var box := func(w: float, h: float, d: float, x: float, y: float, z: float, inner: Vector3):
		_wall(mesh(tea_group, U.box(w, h, d), plaster, x, y, z), Terrain.TEA_Y, Terrain.TEA_Y + 2.9)
		var skin := mesh(tea_group, U.box(w if inner.x == 0 else 0.01, h if inner.y == 0 else 0.01, d if inner.z == 0 else 0.01), soot, x + inner.x * (w / 2 + 0.006), y + inner.y * (h / 2 + 0.006), z + inner.z * (d / 2 + 0.006))
	box.call(0.3, 3.4, 8.3, -3.15, 1.2, 0, Vector3(1, 0, 0))
	box.call(6.3, 3.4, 0.3, 0, 1.2, 4.15, Vector3(0, 0, -1))
	box.call(6.3, 3.4, 0.3, 0, 1.2, -4.15, Vector3(0, 0, 1))
	box.call(6.7, 0.3, 8.7, 0, 2.85, 0, Vector3(0, -1, 0))
	for z in [-2.2, 2.2]: mesh(tea_group, U.box(0.32, 2.7, 0.32), dark_timber, 3.0, 1.35, z)
	# roof beams pushing out through both long walls, a parapet lip, and a faded canvas awning over the open front
	var beam := M("crate")
	for k in 7:
		for sz in [-1, 1]:
			mesh(tea_group, U.cyl(0.075, 0.085, 0.55, 8), beam, -2.6 + k * 0.85, 2.65, sz * 4.45).rotation.x = PI / 2
	_wall(mesh(tea_group, U.box(6.9, 0.25, 0.22), plaster, 0, 3.1, 4.25), Terrain.TEA_Y, Terrain.TEA_Y + 3.2)
	_wall(mesh(tea_group, U.box(6.9, 0.25, 0.22), plaster, 0, 3.1, -4.25), Terrain.TEA_Y, Terrain.TEA_Y + 3.2)
	_wall(mesh(tea_group, U.box(0.22, 0.25, 8.7), plaster, -3.3, 3.1, 0), Terrain.TEA_Y, Terrain.TEA_Y + 3.2)
	var stripes := Image.create(64, 8, true, Image.FORMAT_RGBA8)
	for xx in 64:
		var on := (xx / 8) % 2 == 0
		for yy in 8: stripes.set_pixel(xx, yy, Color(0.72, 0.31, 0.2) if on else Color(0.86, 0.8, 0.68))
	stripes.generate_mipmaps()
	var canvas := StandardMaterial3D.new(); canvas.albedo_texture = ImageTexture.create_from_image(stripes)
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED; canvas.roughness = 0.95
	canvas.normal_enabled = true; canvas.normal_texture = Mats.weave_normal(); canvas.uv1_scale = Vector3(1, 1, 1)
	canvas.backlight_enabled = true; canvas.backlight = Color(0.6, 0.4, 0.3)
	var aw := PlaneMesh.new(); aw.size = Vector2(1.5, 7.4); aw.subdivide_width = 6; aw.subdivide_depth = 20
	# (the canvas lifts and settles between its beam and its poles as the wind gets under it)
	var awn := mesh(tea_group, aw, Mats.moved(canvas, "", """
	{
		float slack = sin(clamp((VERTEX.x + 0.75) / 1.5, 0.0, 1.0) * 3.14159);
		float billow = sin(TIME * 1.15 + VERTEX.z * 0.85) * 0.6 + sin(TIME * 2.3 - VERTEX.z * 1.9 + 1.0) * 0.4;
		VERTEX.y += billow * 0.035 * slack;
	}
"""), 3.85, 2.55, 0); awn.rotation.z = -0.38
	for z in [-3.6, 3.6]: mesh(tea_group, U.cyl(0.03, 0.03, 2.3, 6), beam, 4.5, 1.15, z)
	mesh(tea_group, U.box(0.36, 0.5, 8.3), dark_timber, 3.0, 2.45, 0)
	mesh(tea_group, U.box(6, 0.04, 8), Mats.col(0x2f251b, 1.0), 0, 0.0, 0)
	var table := func(x: float, z: float) -> Node3D:
		var g := U.grp(tea_group, Vector3(x, 0, z))
		var tm := U.model("WoodenTable_01"); g.add_child(tm)
		tm.rotation.y = PI / 2; tm.scale = Vector3(0.7, 1.35, 1.2)
		for i in 2: mesh(g, U.cyl(0.035, 0.03, 0.08, 12), Mats.col(0xd8cfbf, 0.4), -0.15 + i * 0.3, 0.76, (i - 0.5) * 0.35)
		# a candle in a saucer on every table: the tables and the faces round them read in the smoky room
		mesh(g, U.cyl(0.045, 0.04, 0.01, 14), Mats.col(0x8a7a62, 0.5, 0.3), 0.1, 0.725, 0.05)
		mesh(g, U.cyl(0.012, 0.012, 0.07, 10), Mats.col(0xeee4cc, 0.6), 0.1, 0.765, 0.05)
		var fl := StandardMaterial3D.new(); fl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fl.albedo_color = Color(1.0, 0.75, 0.35)
		fl.emission_enabled = true; fl.emission = Color(1.0, 0.65, 0.3); fl.emission_energy_multiplier = 4.0
		mesh(g, U.sphere(0.008, 8, 6), fl, 0.1, 0.81, 0.05).scale = Vector3(1, 2.2, 1)
		var cl := OmniLight3D.new(); cl.light_color = Color(1.0, 0.7, 0.4); cl.light_energy = 1.6; cl.omni_range = 2.6
		cl.omni_attenuation = 1.6; cl.position = Vector3(0.1, 0.9, 0.05); cl.shadow_enabled = false
		g.add_child(cl)
		return g
	for z in [-2.4, 0.0, 2.4]:
		table.call(1.6, z)
		town_boxes.append({"x": tx + 1.6, "z": Terrain.TEA_Z + z, "hx": 0.6, "hz": 0.4})
	for z in [-2.4, 0.0]:
		var st_ := U.model("folding_wooden_stool"); tea_group.add_child(st_); st_.position = Vector3(0.85, 0, z)
	var jug := U.model("metal_jug"); tea_group.add_child(jug); jug.position = Vector3(1.75, 0.74, -2.2)
	var bk := U.model("wicker_basket_02"); tea_group.add_child(bk); bk.position = Vector3(-2.6, 0, -3.4); bk.scale = Vector3.ONE * 1.6
	grave_table = table.call(-2.2, 2.4)
	proxy(grave_table, "grave", Vector3(1.3, 0.9, 0.9), Vector3(0, 0.45, 0))
	var words := "HERE RESTS THE OLD COMMANDANT · HIS FOLLOWERS WHO MAY NO LONGER BEAR A NAME DUG THIS GRAVE · IT IS PROPHESIED THAT AFTER A CERTAIN NUMBER OF YEARS THE COMMANDANT WILL RISE AGAIN · HAVE FAITH AND WAIT".split(" ")
	var stx := Paint.texture(Vector2i(512, 300), func(n: Node2D):
		n.draw_rect(Rect2(0, 0, 512, 300), Color("#8b857b"))
		var line := ""; var yy := 60.0
		for w_ in words:
			if (line + w_).length() > 44:
				n.draw_string(Paint.font("serif"), Vector2(0, yy), line, HORIZONTAL_ALIGNMENT_CENTER, 512, 13, Color(0.16, 0.14, 0.12, 0.75)); yy += 26; line = ""
			line += w_ + " "
		n.draw_string(Paint.font("serif"), Vector2(0, yy), line, HORIZONTAL_ALIGNMENT_CENTER, 512, 13, Color(0.16, 0.14, 0.12, 0.75)))
	var stone := Mats.std(U.hexc(0x857f75), 0.9)
	stone.normal_enabled = true; stone.normal_texture = Mats.noise(311, 0.08, 4, 256, true, 4.0); stone.uv1_triplanar = true
	mesh(tea_group, U.box(0.95, 0.12, 0.56), stone, -2.2, 0.06, 2.4)
	var top := StandardMaterial3D.new(); top.albedo_texture = stx; top.roughness = 0.9
	var q := QuadMesh.new(); q.size = Vector2(0.95, 0.56)
	var lid := mesh(tea_group, q, top, -2.2, 0.121, 2.4); lid.rotation.x = -PI / 2
	var lamp := U.grp(tea_group, Vector3(0, 2.25, 0))
	mesh(lamp, U.cyl(0.005, 0.005, 0.45, 6), dark_timber, 0, 0.3, 0)
	var bulb := StandardMaterial3D.new(); bulb.albedo_color = U.hexc(0xffd9a0); bulb.emission_enabled = true; bulb.emission = U.hexc(0xffb35a); bulb.emission_energy_multiplier = 6.0
	var lan := U.model("Lantern_01"); lamp.add_child(lan); lan.position = Vector3(0, -0.15, 0); lan.scale = Vector3.ONE * 1.3
	mesh(lamp, U.sphere(0.025, 12, 8), bulb, 0, -0.06, 0)
	var pl := OmniLight3D.new(); pl.light_color = U.hexc(0xffb36b); pl.light_energy = 4.5; pl.omni_range = 9.0; pl.omni_attenuation = 1.4
	pl.shadow_enabled = true; pl.position = Vector3(0, 2.1, 0); pl.light_volumetric_fog_energy = 2.0
	tea_group.add_child(pl)
	# daylight bounced in off the sand through the open front: a broad, soft, shadowless warm fill
	var bounce := OmniLight3D.new(); bounce.light_color = Color(1.0, 0.86, 0.68); bounce.light_energy = 2.8
	bounce.omni_range = 9.5; bounce.omni_attenuation = 0.9; bounce.position = Vector3(2.4, 0.6, 0); bounce.light_specular = 0.2
	bounce.light_volumetric_fog_energy = 0.0
	tea_group.add_child(bounce)
	for b in [[-3.15, 0, 0.15, 4.15], [0, 4.15, 3.15, 0.15], [0, -4.15, 3.15, 0.15], [3.0, -2.2, 0.16, 0.16], [3.0, 2.2, 0.16, 0.16]]:
		town_boxes.append({"x": tx + b[0], "z": Terrain.TEA_Z + b[1], "hx": b[2], "hz": b[3]})
	grave_box = {"x": tx - 2.2, "z": Terrain.TEA_Z + 2.4, "hx": 0.6, "hz": 0.4}
	town_boxes.append(grave_box)

func palm(x: float, z: float, h: float, lean: float) -> void:
	var g := U.grp(self, Vector3(x, Terrain.drawn_at(x, z), z)); g.rotation.y = rnd() * 6.28
	if not _palm_trunk_mat:
		# leaf-scar rings and fibrous bark, running along the trunk (uv.y is height)
		var img := Image.create(64, 256, true, Image.FORMAT_RGBA8)
		for ty in 256:
			for tx in 64:
				var ring := pow(absf(sin(ty / 256.0 * PI * 18.0)), 6.0)
				var fib := 0.5 + 0.5 * sin(tx * 0.9 + sin(ty * 0.2) * 2.0)
				var k := 0.62 + 0.25 * fib - 0.35 * ring
				img.set_pixel(tx, ty, Color(0.55 * k, 0.47 * k, 0.36 * k))
		img.generate_mipmaps()
		var bump := img.duplicate(); bump.bump_map_to_normal_map(4.0); bump.generate_mipmaps()
		_palm_trunk_mat = StandardMaterial3D.new()
		_palm_trunk_mat.albedo_texture = ImageTexture.create_from_image(img)
		_palm_trunk_mat.normal_enabled = true; _palm_trunk_mat.normal_texture = ImageTexture.create_from_image(bump)
		_palm_trunk_mat.roughness = 0.95
	# one continuous trunk: a gentle curve that leans and recovers, thickest at the swollen base
	var pts := PackedVector3Array(); var rad := PackedFloat32Array()
	var n := 24
	for i in n + 1:
		var t := float(i) / n
		var bend := lean * (t * 1.15 - 0.25 * t * t)
		pts.append(Vector3(sin(bend) * h * t * 0.8, h * t, 0))
		rad.append(0.12 + 0.07 * pow(1.0 - t, 6.0) - 0.015 * t)
	mesh(g, _lathe(pts, rad, 12), _palm_trunk_mat)
	var top := pts[n]
	var leaf := ShaderMaterial.new(); leaf.shader = load("res://shaders/frond.gdshader")
	var dead := ShaderMaterial.new(); dead.shader = leaf.shader
	dead.set_shader_parameter("base_col", Color(0.5, 0.42, 0.3)); dead.set_shader_parameter("dry_col", Color(0.62, 0.55, 0.42))
	# the crown: live fronds arching out, younger ones standing up in the middle
	for i in 13:
		var l := U.grp(g, top); l.rotation.y = i / 13.0 * TAU + rnd() * 0.3
		var f := mesh(l, _frond(2.0 + rnd() * 0.8, 0.6), leaf, 0, 0, 0)
		f.rotation.z = (0.55 if i % 4 == 0 else -0.15) - rnd() * 0.35
	# a skirt of dead fronds hanging against the trunk, and a cluster of coconuts
	for i in 6:
		var l := U.grp(g, top - Vector3(0, 0.15, 0)); l.rotation.y = i / 6.0 * TAU + rnd()
		var f := mesh(l, _frond(1.5 + rnd() * 0.4, 0.45), dead, 0, 0, 0)
		f.rotation.z = -1.25 - rnd() * 0.25
	var nut := Mats.std(Color(0.36, 0.3, 0.16), 0.7)
	for i in 5:
		var a := i * 1.3
		mesh(g, U.sphere(0.09, 10, 7), nut, top.x + cos(a) * 0.14, top.y - 0.18 - (i % 2) * 0.08, sin(a) * 0.14)

var _palm_trunk_mat: StandardMaterial3D

## a tube with varying radius along a path (uv.y follows the length)
func _lathe(path: PackedVector3Array, rad: PackedFloat32Array, radial: int) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := path.size()
	var acc := 0.0
	for i in n:
		var t := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := t.cross(Vector3.FORWARD).normalized()
		var bin := t.cross(side).normalized()
		if i > 0: acc += path[i].distance_to(path[i - 1])
		for j in radial + 1:
			var a := float(j) / radial * TAU
			var d := side * cos(a) + bin * sin(a)
			st.set_normal(d); st.set_uv(Vector2(float(j) / radial * 2.0, acc / 1.6))
			st.add_vertex(path[i] + d * rad[i])
	for i in n - 1:
		for j in radial:
			var a := i * (radial + 1) + j; var b := a + radial + 1
			st.add_index(a); st.add_index(b); st.add_index(a + 1)
			st.add_index(b); st.add_index(b + 1); st.add_index(a + 1)
	st.generate_tangents()
	return st.commit()

## a palm frond: a keeled strip (leaflets angle down from the midrib), its alpha cut into leaflets by the shader
func _frond(length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	var twist := (rnd() - 0.5) * 0.6
	var rows := []
	for i in n + 1:
		var u := float(i) / n
		var c := Vector3(u * length, -u * u * length * 0.45, 0)
		var w := width * sin(PI * minf(1.0, u * 1.1 + 0.05)) * 0.5
		var tw := twist * u
		# left edge, midrib, right edge; the leaflets hang below the rib
		var drop := w * 0.55
		rows.append([c + Vector3(0, -drop + sin(tw) * w, -w * cos(tw)), c + Vector3(0, 0.02 * (1.0 - u), 0), c + Vector3(0, -drop - sin(tw) * w, w * cos(tw))])
	for i in n:
		var u0 := float(i) / n; var u1 := float(i + 1) / n
		for side in 2:
			var q := [rows[i][side], rows[i + 1][side], rows[i + 1][side + 1], rows[i][side + 1]]
			var uv := [Vector2(u0, side * 0.5), Vector2(u1, side * 0.5), Vector2(u1, side * 0.5 + 0.5), Vector2(u0, side * 0.5 + 0.5)]
			for tri in [[0, 1, 2], [0, 2, 3]]:
				for k in tri:
					st.set_uv(uv[k]); st.add_vertex(q[k])
	st.generate_normals(); st.generate_tangents()
	return st.commit()

# ---------- the harbour ----------

func hull_geo(L: float, B: float, D: float, rise: float, S0: float, stern := 0.62) -> Dictionary:
	var NU := 30; var NV := 14
	var rows := []
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts := []
	for i in NU + 1:
		var u := float(i) / NU
		var zz := -L / 2 + u * L
		var half := B / 2 * (stern + (1.0 - stern) * sin(u / 0.45 * PI / 2) if u < 0.45 else sqrt(maxf(0.0, 1.0 - pow((u - 0.45) / 0.55, 2.0))))
		var top := S0 + rise * pow(u, 3.0)
		var keel := (S0 - D) * (1.0 - (u - 0.78) / 0.22 * 0.75 if u > 0.78 else 1.0)
		var row := []
		for j in NV + 1:
			var v := float(j) / NV * 2.0 - 1.0
			var a := absf(v)
			var x := half * v
			var y := top + (keel - S0) * (1.0 - pow(a, 2.2))
			verts.append([Vector3(x, y, zz), Vector2(u * L * 0.6, float(j) / NV)])
			row.append(Vector2(x, y))
		rows.append(row)
	for vtx in verts:
		st.set_uv(vtx[1]); st.add_vertex(vtx[0])
	for i in NU:
		for j in NV:
			var a := i * (NV + 1) + j
			var b := a + NV + 1
			st.add_index(a); st.add_index(a + 1); st.add_index(b)
			st.add_index(b); st.add_index(a + 1); st.add_index(b + 1)
	st.generate_normals(); st.generate_tangents()
	return {"mesh": st.commit(), "rows": rows, "NU": NU}

func build_hull(parent: Node3D, L: float, B: float, D: float, rise: float, S0: float, hull_mat: Material, rim_mat: Material, stern: float) -> void:
	var h := hull_geo(L, B, D, rise, S0, stern)
	mesh(parent, h.mesh, hull_mat)
	var tr := PackedVector2Array(h.rows[0])
	var tm := mesh(parent, U.polygon(tr), hull_mat, 0, 0, -L / 2)
	# (and the stern board's other face: it had one side only, and from astern one looked through it into the boat)
	mesh(parent, U.polygon(tr), hull_mat, 0, 0, -L / 2).rotation.y = PI
	for s in [-1, 1]:
		var pts := []
		for i in h.NU + 1:
			var r: Array = h.rows[i]
			var p: Vector2 = r[0] if s < 0 else r[r.size() - 1]
			pts.append(Vector3(p.x, p.y + 0.01, -L / 2 + float(i) / h.NU * L))
		mesh(parent, U.tube(U.catmull(pts, 60), maxf(0.03, B * 0.025), 6), rim_mat)

func _plank_mat(base: Color, lines: int, rough := 0.8) -> StandardMaterial3D:
	var m := Mats.std(base.lightened(0.35), rough)
	m.albedo_texture = load("res://assets/tex/weathered_planks_diff.jpg")
	m.normal_enabled = true; m.normal_texture = load("res://assets/tex/weathered_planks_nor.jpg")
	m.roughness_texture = load("res://assets/tex/weathered_planks_rough.jpg")
	m.uv1_triplanar = true; m.uv1_scale = Vector3(1.5, 1.5, 0.4)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## How high a pier section's boards lie, in the model's own measure: of all that faces up in it, the 8 cm of height
## that holds the most (the boards; the posts' tops and the beams are little beside them), and in that the height
## four fifths of it lies under, so that a foot rests on the boards that stand proud.
static func _boards_top(m: Mesh) -> float:
	var box := m.get_aabb()
	const STEP := 0.01
	var n := int(ceil(box.size.y / STEP)) + 1
	var area := PackedFloat32Array(); area.resize(n)
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix = arr[Mesh.ARRAY_INDEX]
		var count: int = (ix as PackedInt32Array).size() if ix != null else vs.size()
		for t in range(0, count - 2, 3):
			var a: Vector3 = vs[ix[t]] if ix != null else vs[t]
			var b: Vector3 = vs[ix[t + 1]] if ix != null else vs[t + 1]
			var c: Vector3 = vs[ix[t + 2]] if ix != null else vs[t + 2]
			var nn := (b - a).cross(c - a)
			if nn.length() < 1e-9 or absf(nn.normalized().y) < 0.85: continue
			area[clampi(int(((a.y + b.y + c.y) / 3.0 - box.position.y) / STEP), 0, n - 1)] += nn.length() * 0.5
	var best := 0; var most := -1.0
	for i in n - 8:
		var sum := 0.0
		for k in 8: sum += area[i + k]
		if sum > most: most = sum; best = i
	var run := 0.0
	for k in 8:
		run += area[best + k]
		if run >= most * 0.8: return box.position.y + (best + k + 1) * STEP
	return box.position.y + box.size.y

## From where to where a pier section's boards reach along its length (z, in the model's own measure), down its
## middle line: the first and the last place with a board under it.
static func _boards_span(m: Mesh) -> Vector2:
	var box := m.get_aabb()
	var top := _boards_top(m)
	var mx := box.position.x + box.size.x * 0.5
	var first := INF; var last := -INF
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix = arr[Mesh.ARRAY_INDEX]
		var count: int = (ix as PackedInt32Array).size() if ix != null else vs.size()
		for t in range(0, count - 2, 3):
			var a: Vector3 = vs[ix[t]] if ix != null else vs[t]
			var b: Vector3 = vs[ix[t + 1]] if ix != null else vs[t + 1]
			var c: Vector3 = vs[ix[t + 2]] if ix != null else vs[t + 2]
			var nn := (b - a).cross(c - a)
			if nn.length() < 1e-9 or absf(nn.normalized().y) < 0.5 or absf((a.y + b.y + c.y) / 3.0 - top) > 0.09: continue
			# (where the triangle crosses the middle line)
			for edge in [[a, b], [b, c], [c, a]]:
				var p: Vector3 = edge[0]; var q: Vector3 = edge[1]
				if (p.x - mx) * (q.x - mx) > 0.0 or absf(q.x - p.x) < 1e-9: continue
				var z := lerpf(p.z, q.z, (mx - p.x) / (q.x - p.x))
				first = minf(first, z); last = maxf(last, z)
	if first > last: return Vector2(box.position.z, box.end.z)
	return Vector2(first, last)

const BOARDS_Y := -0.16          # the boat's floorboards, below its rim
func _harbour() -> void:
	var wood := M("plank")
	var iron := Mats.col(0x2a2622, 0.5, 0.5)
	var deck := mesh(self, U.box(2.2, 0.15, 22), _plank_mat(Color(0.54, 0.45, 0.35), 8, 0.9), px, -3.15, 84)
	# the photographed pier, section by section, laid over the old boards
	var pier := U.model_meshes("modular_wooden_pier")
	var sec := []
	for e in pier:
		if str(e[3]) in ["modular_wooden_pier_section_02", "modular_wooden_pier_section_03"]: sec.append(e)
	if sec.size() > 0:
		deck.visible = false
		# The sections are laid board to board. They were laid box to box, and a section's box runs 45 cm past the end of
		# its boards (the beams the next one rests on): so between every two sections there was 45 cm of open water
		# across the whole pier, which everyone ran over as if it were floor, and one of the two kinds of section has a
		# board missing as well. Now one kind is used (the whole one), every other one mirrored so that no two
		# neighbours are alike, each a little shortened so that the boards begin where the sand falls away from the
		# walking height (z 72.8) and end at the pier's end as the game has it (z 95: the boards ran 2 m past the place
		# where the two men stop "at the very edge of the boards").
		# Each is set by its boards, at the height everyone walks at there (Terrain.ground_at: -3.075). It was set by the
		# top of its box, which is the top of its posts: they stand 25 cm over the boards in one kind and 52 cm in the
		# other, so the boards lay that far under everyone's feet. Seen from the boat, the two men at the pier's end
		# stood in the air.
		var e: Array = sec[0]
		for cand in sec:
			if str(cand[3]) == "modular_wooden_pier_section_02": e = cand
		var aabb: AABB = (e[0] as Mesh).get_aabb()
		var span := _boards_span(e[0])
		const FROM := 72.8; const TO := 95.0
		var count := maxi(1, int(round((TO - FROM) / (span.y - span.x))))
		var stretch := (TO - FROM) / (count * (span.y - span.x))
		for k in count:
			var mi := MeshInstance3D.new(); mi.mesh = e[0]; mi.material_override = e[1]
			var flip := -1.0 if k % 2 == 1 else 1.0
			mi.transform = Transform3D(Basis().scaled(Vector3(0.9 * flip, 1.0, stretch)),
				Vector3(px - flip * 0.9 * (aabb.position.x + aabb.size.x * 0.5), -3.075 - _boards_top(e[0]), FROM + (k * (span.y - span.x) - span.x) * stretch))
			add_child(mi)

	var z := 75.0
	while z < 95.0:
		for s in [-1, 1]: mesh(self, U.cyl(0.09, 0.09, 2.2, 8), wood, px + s * 1.05, -4.1, z)
		z += 3.0
	z = 77.0
	while z < 95.0:
		for s in [-1, 1]:
			# (each iron head stands on one of the piles: they used to hang in the air between them, clear of the boards)
			mesh(self, U.cyl(0.11, 0.13, 0.35, 12), iron, px + s * 1.05, -2.9, z + 1.0)
			mesh(self, U.cyl(0.15, 0.15, 0.06, 12), iron, px + s * 1.05, -2.7, z + 1.0)
		z += 6.0
	mesh(self, U.cyl(0.06, 0.07, 3, 8), iron, px - 0.95, -1.6, 94.6)
	# (the lamp stands on a pile of its own at the pier's end: its post used to begin in mid-air, beside the boards)
	mesh(self, U.cyl(0.1, 0.12, 2.7, 10), wood, px - 0.95, -4.4, 94.6)
	mesh(self, U.cyl(0.13, 0.13, 0.05, 10), iron, px - 0.95, -3.04, 94.6)
	var lampm := StandardMaterial3D.new(); lampm.albedo_color = U.hexc(0xfff1d0); lampm.emission_enabled = true; lampm.emission = U.hexc(0xffc070); lampm.emission_energy_multiplier = 3.0
	mesh(self, U.sphere(0.16, 14, 10), lampm, px - 0.95, -0.05, 94.6)
	# the boat: blue-painted planks, a wooden rim, three thwarts, floorboards, the knotted rope, two oars
	# (0.3 m further from the pier than it was, clear of the pier's own piles, which stood through its side; and 0.1 m
	# higher in the water, with boards from side to side: its floor lay under the sea, and the sea showed inside it)
	boat = U.grp(self, Vector3(px + 2.3, -3.8, 92), "Boat")
	# blue paint over the planks, chipped and salt-streaked; the grain still shows through
	var hull_m := Mats.worn(Color(0.2, 0.36, 0.46), 0.6, {"metallic": 0.0, "seed": 71, "tarnish": 0.25, "tarnish_col": Color(0.42, 0.36, 0.28), "smudge": 0.3, "streaks": 0.35, "dust": 0.1, "tex_scale": 1.2,
		"albedo": load("res://assets/tex/weathered_planks_diff.jpg"), "normal": load("res://assets/tex/weathered_planks_nor.jpg"), "normal_strength": 1.0})
	var rim := Mats.col(0x7a5a3a, 0.7)
	build_hull(boat, 3.6, 1.32, 0.62, 0.2, 0.22, hull_m, rim, 0.62)
	var thwart := _plank_mat(Color(0.5, 0.4, 0.3), 4, 0.85)
	mesh(boat, U.box(0.84, 0.05, 0.26), thwart, 0, -0.02, 0.65)
	mesh(boat, U.box(0.98, 0.05, 0.3), thwart, 0, -0.02, -0.4)
	mesh(boat, U.box(0.6, 0.05, 0.22), thwart, 0, 0.02, 1.25)
	# (the boards are the shape of the boat at their height, from stem to stern: an oval of them left the corners by
	# the stern open, and the sea showed there)
	var hg := hull_geo(3.6, 1.32, 0.62, 0.2, 0.22, 0.62)
	var bst := SurfaceTool.new(); bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := []                                    # at each station along the boat: [z, left x, right x] at the boards' height
	for i in hg.NU + 1:
		var row: Array = hg.rows[i]
		var xs := []
		for k in row.size() - 1:
			var p: Vector2 = row[k]; var q: Vector2 = row[k + 1]
			if (p.y - BOARDS_Y) * (q.y - BOARDS_Y) <= 0.0 and absf(q.y - p.y) > 1e-6: xs.append(lerpf(p.x, q.x, (BOARDS_Y - p.y) / (q.y - p.y)))
		if xs.size() >= 2:
			xs.sort()
			edge.append([-1.8 + float(i) / hg.NU * 3.6, xs[0] * 0.985, xs[xs.size() - 1] * 0.985])
	for i in edge.size() - 1:
		var a: Array = edge[i]; var b: Array = edge[i + 1]
		for v in [Vector3(a[1], BOARDS_Y, a[0]), Vector3(a[2], BOARDS_Y, a[0]), Vector3(b[2], BOARDS_Y, b[0]), Vector3(a[1], BOARDS_Y, a[0]), Vector3(b[2], BOARDS_Y, b[0]), Vector3(b[1], BOARDS_Y, b[0])]:
			bst.set_normal(Vector3.UP); bst.add_vertex(v)
	if edge.size() >= 2: mesh(boat, bst.commit(), _plank_mat(Color(0.36, 0.29, 0.22), 6, 0.9), 0, 0, 0)
	var rope := Mats.std(U.hexc(0x9c8461), 1.0)
	rope.normal_enabled = true; rope.normal_texture = Mats.noise(331, 0.5, 2, 128, true, 4.0); rope.uv1_triplanar = true; rope.uv1_scale = Vector3.ONE * 20
	for k in 4: mesh(boat, U.torus(0.17 - k * 0.012, 0.028, 8, 28), rope, 0.25, -0.12 + k * 0.045, 0.12).rotation.x = PI / 2
	for k in 5: mesh(boat, U.sphere(0.045, 8, 6), rope, 0.25 + cos(k * 1.3) * 0.17, 0.03, 0.12 + sin(k * 1.3) * 0.17)
	var oar_m := _plank_mat(Color(0.62, 0.5, 0.36), 2, 0.7)
	for s in [-1, 1]:
		mesh(boat, U.box(0.06, 0.13, 0.18), rim, s * 0.58, 0.33, 0.35)
		mesh(boat, U.torus(0.045, 0.012, 6, 12, PI), "brass", s * 0.58, 0.41, 0.35)
		var pivot := U.grp(boat, Vector3(s * 0.58, 0.43, 0.35))
		var arm := U.grp(pivot); arm.scale.x = s
		mesh(arm, U.cyl(0.024, 0.028, 2.35, 10), oar_m, 0.6, 0, 0).rotation.z = PI / 2
		mesh(arm, U.box(0.55, 0.014, 0.15), oar_m, 1.95, 0, 0)
		mesh(arm, U.cyl(0.03, 0.03, 0.16, 10), Mats.col(0x5a4430, 0.9), -0.5, 0, 0).rotation.z = PI / 2
		var hand := U.grp(arm, Vector3(-0.48, 0, 0))
		oars.append({"pivot": pivot, "hand": hand, "s": s})
	# the steamer: same hull, st_black with a st_red boot-top, st_white deckhouse, one funnel, two masts; st_paint weathered by
	# salt, rust running from every scupper, a st_smoke plume, rails, lifeboats in davits, rigging to the mastheads
	var stm := U.grp(self, Vector3(-34, -4, 160), "Steamer")
	var st_paint := func(c: Color, rust: float, seed: int) -> ShaderMaterial:
		var m := Mats.worn(c, 0.55, {"metallic": 0.0, "seed": seed, "tarnish": 0.12, "tarnish_col": Color(0.3, 0.22, 0.15), "smudge": 0.2, "streaks": rust, "dust": 0.08, "tex_scale": 0.4})
		return m
	var st_black: ShaderMaterial = st_paint.call(Color(0.09, 0.085, 0.08), 0.75, 61)
	var st_red: ShaderMaterial = st_paint.call(Color(0.42, 0.11, 0.06), 0.4, 62)
	var st_white: ShaderMaterial = st_paint.call(Color(0.86, 0.83, 0.76), 0.6, 63)
	var sdeck := _plank_mat(Color(0.5, 0.42, 0.32), 40, 0.85)
	var st_iron: ShaderMaterial = st_paint.call(Color(0.12, 0.11, 0.1), 0.5, 64)
	build_hull(stm, 24, 5, 2.6, 1.0, 1.7, st_black, st_red, 0.7)
	mesh(stm, U.box(4.2, 0.08, 22), sdeck, 0, 1.6, 0)
	mesh(stm, U.box(3.2, 1.8, 7), st_white, 0, 2.5, -2)
	mesh(stm, U.box(2.4, 1.1, 3), st_white, 0, 3.95, -2.6)
	mesh(stm, U.box(3.5, 0.06, 7.4), st_iron, 0, 3.42, -2)       # boat deck overhang
	mesh(stm, U.box(2.6, 0.06, 3.3), st_iron, 0, 4.52, -2.6)     # bridge roof
	var st_glass := Mats.col(0x22303a, 0.08, 0.4)
	for k in 5: mesh(stm, U.box(0.32, 0.38, 0.02), st_glass, -0.9 + k * 0.45, 4.05, -1.09)   # bridge windows
	for k in 6:
		for sd in [-1, 1]:
			var st_port := mesh(stm, U.polygon(U.circle_pts(0.16, 12)), st_glass, sd * 1.61, 2.6, -5 + k * 1.15)
			st_port.rotation.y = sd * PI / 2
			mesh(stm, U.torus(0.17, 0.025, 6, 16), Mats.get_mat("brass"), sd * 1.615, 2.6, -5 + k * 1.15).rotation.z = PI / 2
	# funnel with its st_red band, a st_black top and a steam pipe
	mesh(stm, U.cyl(0.7, 0.75, 3.6, 24), st_black, 0, 4.4, 2)
	mesh(stm, U.cyl(0.72, 0.72, 0.55, 24), st_red, 0, 5.7, 2)
	mesh(stm, U.cyl(0.71, 0.71, 0.3, 24), Mats.col(0x111010, 0.9), 0, 6.33, 2)
	mesh(stm, U.cyl(0.07, 0.07, 3.8, 8), st_iron, 0.0, 4.6, 2.85)
	for vx in [-1.2, 1.2]: mesh(stm, U.cyl(0.18, 0.24, 1.0, 12), st_white, vx, 2.1, 3.8)        # ventilators
	# masts, booms, and the rigging down to the rails
	var st_mast_m := Mats.col(0x6a5640, 0.7)
	var st_rope := Mats.col(0x2e2a24, 0.95)
	for mz in [-8.0, 8.0]:
		mesh(stm, U.cyl(0.08, 0.13, 9, 10), st_mast_m, 0, 6, mz)
		mesh(stm, U.cyl(0.04, 0.05, 4.5, 6), st_mast_m, 0, 3.0, mz + signf(mz) * -1.6).rotation.x = PI / 2 - 0.5 * signf(mz)
		for sd in [-1, 1]:
			for k in 3:
				var st_foot := Vector3(sd * 2.1, 1.7, mz - 1.2 + k * 1.2)
				mesh(stm, U.tube(PackedVector3Array([st_foot, Vector3(0, 10.2, mz)]), 0.012, 4), st_rope)
	mesh(stm, U.tube(PackedVector3Array([Vector3(0, 10.4, -8), Vector3(0, 6.4, 2), Vector3(0, 10.4, 8)]), 0.015, 4), st_rope)
	mesh(stm, U.tube(PackedVector3Array([Vector3(0, 10.4, 8), Vector3(0, 2.2, 11.6)]), 0.015, 4), st_rope)
	mesh(stm, U.tube(PackedVector3Array([Vector3(0, 10.4, -8), Vector3(0, 2.4, -11.6)]), 0.015, 4), st_rope)
	# rails along the deck edge
	for sd in [-1, 1]:
		mesh(stm, U.cyl(0.02, 0.02, 20, 6), st_iron, sd * 2.05, 2.55, 0).rotation.x = PI / 2
		mesh(stm, U.cyl(0.015, 0.015, 20, 6), st_iron, sd * 2.05, 2.1, 0).rotation.x = PI / 2
		for k in 21: mesh(stm, U.cyl(0.015, 0.015, 0.95, 5), st_iron, sd * 2.05, 2.08, -10 + k)
	# lifeboats in davits on the boat deck
	for sd in [-1, 1]:
		for bz in [-4.0, -0.5]:
			var st_lb := U.grp(stm, Vector3(sd * 2.0, 3.85, bz))
			mesh(st_lb, U.sphere(0.5, 14, 8), st_white).scale = Vector3(0.75, 0.42, 3.4)
			mesh(st_lb, U.box(0.7, 0.04, 2.8), Mats.col(0x6b5a44, 0.8), 0, 0.12, 0)
			for dz in [-1.3, 1.3]:
				var st_dv := U.tube(U.catmull([Vector3(-sd * 0.25, -0.45, dz), Vector3(-sd * 0.2, 0.5, dz), Vector3(0, 0.7, dz)], 10), 0.035, 6)
				mesh(st_lb, st_dv, st_iron)
	# the st_smoke plume, leaning with the wind
	var st_smoke := GPUParticles3D.new()
	st_smoke.amount = 48; st_smoke.lifetime = 9.0; st_smoke.preprocess = 9.0
	st_smoke.position = Vector3(0, 6.6, 2)
	var st_pm := ParticleProcessMaterial.new()
	st_pm.direction = Vector3(0.25, 1, -0.35); st_pm.spread = 8.0
	st_pm.initial_velocity_min = 1.2; st_pm.initial_velocity_max = 1.8
	st_pm.gravity = Vector3(0.5, 0.15, -0.7)
	st_pm.scale_min = 1.0; st_pm.scale_max = 1.6
	var st_sc := Curve.new(); st_sc.add_point(Vector2(0, 0.6)); st_sc.add_point(Vector2(1, 4.5))
	var st_sct := CurveTexture.new(); st_sct.curve = st_sc; st_pm.scale_curve = st_sct
	var st_gr := Gradient.new(); st_gr.set_color(0, Color(0.22, 0.2, 0.19, 0.55)); st_gr.set_color(1, Color(0.6, 0.58, 0.55, 0.0))
	var st_grt := GradientTexture1D.new(); st_grt.gradient = st_gr; st_pm.color_ramp = st_grt
	st_smoke.process_material = st_pm
	var st_quad := QuadMesh.new(); st_quad.size = Vector2(2, 2)
	var st_sm := StandardMaterial3D.new()
	st_sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; st_sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st_sm.vertex_color_use_as_albedo = true; st_sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	st_sm.albedo_texture = _puff_tex(); st_sm.disable_receive_shadows = true
	st_quad.material = st_sm
	st_smoke.draw_pass_1 = st_quad
	st_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stm.add_child(st_smoke)

## a soft, lumpy puff for smoke particles
func _puff_tex() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new(); fn.seed = 7; fn.frequency = 0.08
	for y in n:
		for x in n:
			var d := Vector2(x - n / 2.0, y - n / 2.0).length() / (n / 2.0)
			var a := clampf((1.0 - d) * 1.6 + fn.get_noise_2d(x, y) * 0.6, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _sea() -> void:
	var pm := PlaneMesh.new(); pm.size = Vector2(600, 300); pm.subdivide_width = 240; pm.subdivide_depth = 120
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("ripple_a", Mats.noise(341, 0.02, 4, 512, true, 6.0))
	m.set_shader_parameter("ripple_b", Mats.noise(342, 0.05, 3, 512, true, 4.0))
	m.set_shader_parameter("foam_noise", Mats.noise(343, 0.05, 4, 256))
	sea = mesh(self, pm, m, 0, -4, 230)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the open sea out to the horizon: a wide flat ring of the same water round the detailed harbour sheet (its far
	# edge showed as a strip of beige land between the water and the hills)
	var far := PlaneMesh.new(); far.size = Vector2(4000, 3000); far.subdivide_width = 8; far.subdivide_depth = 8
	var fm: ShaderMaterial = m.duplicate()
	fm.set_shader_parameter("far_sea", true)
	var fs := mesh(self, far, fm, 0, -4.02, 230 + 1500 - 150 + 2.0)
	fs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
