class_name U
## Shared helpers: easing, angles, seeded random numbers and procedural meshes that mirror the three.js primitives.

static var seed_: int = 11

## toward `target`, gathering speed and losing it again (`smooth` is about half the time it takes):
## [the new value, the new speed]. Unlike closing a fixed share of the gap every frame, whose fastest moment is its
## first, this starts from rest (or from whatever speed it had).
static func damp(cur: float, target: float, vel: float, smooth: float, dt: float) -> Array:
	var om := 2.0 / maxf(smooth, 0.01); var x := om * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - target
	var temp := (vel + om * change) * dt
	return [target + (change + temp) * e, (vel - om * temp) * e]

static func ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func wrapa(a: float) -> float:
	return atan2(sin(a), cos(a))

## Milliseconds, for timing what is seen and heard. The real clock, except while a movie is being written
## (--write-movie): frames are then drawn slower than they will play, so the clock is the film's own (the game adds
## each frame's step in tick()). Without this the procedure clock raced and the oil poured in a blink in a recording.
static var _film_ms := 0.0
static func tick(dt: float) -> void: _film_ms += dt * 1000.0
static func now_ms() -> int:
	return int(_film_ms) if Engine.get_write_movie_path() != "" else Time.get_ticks_msec()

## the browser build's Park-Miller generator, so the scattered rocks and houses fall in the same places
static func rnd() -> float:
	seed_ = (seed_ * 16807) % 2147483647
	return float(seed_) / 2147483647.0

static func hexc(h: int) -> Color:
	return Color.hex((h << 8) | 0xff)

# ---------- placing meshes ----------

static func add(parent: Node, m: Mesh, mat: Material, pos := Vector3.ZERO, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	if mat: mi.material_override = mat
	mi.position = pos
	mi.rotation_order = EULER_ORDER_XYZ
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func box(w: float, h: float, d: float) -> BoxMesh:
	var b := BoxMesh.new(); b.size = Vector3(w, h, d); return b

static func cyl(rt: float, rb: float, h: float, seg := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt; c.bottom_radius = rb; c.height = h; c.radial_segments = seg; c.rings = 1
	return c

static func sphere(r: float, seg := 24, rings := 12) -> SphereMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0; s.radial_segments = seg; s.rings = rings
	return s

static func hemi(r: float, seg := 12, rings := 4) -> SphereMesh:
	var s := sphere(r, seg, rings); s.is_hemisphere = true; s.height = r; return s

## a torus lying in the XY plane (axis +Z), like THREE.TorusGeometry, optionally only part of the way round
static func torus(r: float, tube: float, radial := 10, tubular := 32, arc := TAU) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in radial + 1:
		for i in tubular + 1:
			var u := float(i) / tubular * arc
			var v := float(j) / radial * TAU
			var c := Vector3(cos(u) * r, sin(u) * r, 0.0)
			var p := Vector3((r + tube * cos(v)) * cos(u), (r + tube * cos(v)) * sin(u), tube * sin(v))
			st.set_normal((p - c).normalized()); st.set_uv(Vector2(float(i) / tubular, float(j) / radial))
			st.add_vertex(p)
	for j in range(1, radial + 1):
		for i in range(1, tubular + 1):
			var a := (tubular + 1) * j + i - 1
			var b := (tubular + 1) * (j - 1) + i - 1
			var c2 := (tubular + 1) * (j - 1) + i
			var d := (tubular + 1) * j + i
			st.add_index(a); st.add_index(d); st.add_index(b)
			st.add_index(b); st.add_index(d); st.add_index(c2)
	st.generate_tangents()
	return st.commit()

## centripetal-free (uniform) Catmull-Rom through the points, as THREE.CatmullRomCurve3 does by default
static func catmull(pts: Array, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var cnt := pts.size()
	for k in n + 1:
		var t := float(k) / n * (cnt - 1)
		var i := mini(int(floor(t)), cnt - 2)
		var f := t - i
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, cnt - 1)]
		if i == 0: p0 = p1 * 2.0 - p2
		if i + 2 > cnt - 1: p3 = p2 * 2.0 - p1
		out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * f * f * f))
	return out

## a tube of radius r swept along a path, with parallel-transported frames so it never twists
static func tube(path: PackedVector3Array, r: float, radial := 8) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := path.size()
	var tang := (path[1] - path[0]).normalized()
	var nrm := tang.cross(Vector3.UP)
	if nrm.length_squared() < 1e-6: nrm = tang.cross(Vector3.RIGHT)
	nrm = nrm.normalized()
	var length_acc := 0.0
	for i in n:
		var t2: Vector3
		if i == 0: t2 = path[1] - path[0]
		elif i == n - 1: t2 = path[i] - path[i - 1]
		else: t2 = path[i + 1] - path[i - 1]
		t2 = t2.normalized()
		var ax := tang.cross(t2)
		if ax.length_squared() > 1e-10:
			nrm = nrm.rotated(ax.normalized(), tang.angle_to(t2))
		tang = t2
		var bin := tang.cross(nrm).normalized()
		if i > 0: length_acc += path[i].distance_to(path[i - 1])
		for j in radial + 1:
			var a := float(j) / radial * TAU
			var d := nrm * cos(a) + bin * sin(a)
			st.set_normal(d); st.set_uv(Vector2(length_acc / (TAU * r), float(j) / radial))
			st.add_vertex(path[i] + d * r)
	for i in n - 1:
		for j in radial:
			var a := i * (radial + 1) + j
			var b := a + radial + 1
			st.add_index(a); st.add_index(b); st.add_index(a + 1)
			st.add_index(b); st.add_index(b + 1); st.add_index(a + 1)
	st.generate_tangents()
	return st.commit()

static func tube_through(pts: Array, r: float, segs := 0, radial := 8) -> ArrayMesh:
	return tube(catmull(pts, segs if segs > 0 else maxi(16, pts.size() * 12)), r, radial)

static func helix(r: float, h: float, turns: int, wire: float) -> ArrayMesh:
	var pts := []
	for i in turns * 16 + 1:
		var a := float(i) / 16.0 * TAU
		pts.append(Vector3(cos(a) * r, float(i) / (turns * 16) * h, sin(a) * r))
	return tube(catmull(pts, turns * 16), wire, 6)

## emit one triangle wound so that its front face looks along n (Godot treats clockwise as front)
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, uvs := []) -> void:
	var pts := [a, b, c]
	var u := uvs if uvs.size() == 3 else [Vector2(a.x + a.z, a.y), Vector2(b.x + b.z, b.y), Vector2(c.x + c.z, c.y)]
	if (b - a).cross(c - a).dot(n) > 0.0:
		pts = [a, c, b]; u = [u[0], u[2], u[1]]
	for k in 3:
		st.set_normal(n); st.set_uv(u[k]); st.add_vertex(pts[k])

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	tri(st, a, b, c, n); tri(st, a, c, d, n)

## a flat ring extruded along Z: outer and inner outlines sampled at matching angles, front, back and both walls
static func ring_extrude(st: SurfaceTool, outer: PackedVector2Array, inner: PackedVector2Array, th: float) -> void:
	var n := outer.size()
	var z0 := -th * 0.5
	var z1 := th * 0.5
	for i in n:
		var j := (i + 1) % n
		var o0 := outer[i]; var o1 := outer[j]; var i0 := inner[i]; var i1 := inner[j]
		for z in [z0, z1]:
			var nn := Vector3(0, 0, signf(z))
			quad(st, Vector3(o0.x, o0.y, z), Vector3(o1.x, o1.y, z), Vector3(i1.x, i1.y, z), Vector3(i0.x, i0.y, z), nn)
		var mo := (o0 + o1) * 0.5
		var en := Vector3(o1.y - o0.y, -(o1.x - o0.x), 0).normalized()
		if en.dot(Vector3(mo.x, mo.y, 0)) < 0: en = -en
		quad(st, Vector3(o0.x, o0.y, z0), Vector3(o1.x, o1.y, z0), Vector3(o1.x, o1.y, z1), Vector3(o0.x, o0.y, z1), en)
		var mi := (i0 + i1) * 0.5
		var inn := Vector3(i1.y - i0.y, -(i1.x - i0.x), 0).normalized()
		if inn.dot(Vector3(mi.x, mi.y, 0)) > 0: inn = -inn
		quad(st, Vector3(i0.x, i0.y, z0), Vector3(i1.x, i1.y, z0), Vector3(i1.x, i1.y, z1), Vector3(i0.x, i0.y, z1), inn)

static func circle_pts(r: float, n: int, phase := 0.0) -> PackedVector2Array:
	var a := PackedVector2Array()
	for i in n: a.append(Vector2(cos(phase + float(i) / n * TAU), sin(phase + float(i) / n * TAU)) * r)
	return a

## a properly cut gear: trapezoid teeth; larger gears get a rim, a hub and spokes between their lightening holes
static func gear(r: float, teeth: int, th: float, holes := -1) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := minf(0.045, r * 0.13)
	var n := teeth * 4
	var prof := PackedVector2Array()
	for i in n:
		var off := 0.25 if i % 4 == 1 else (-0.25 if i % 4 == 2 else 0.0)
		var a := (i + off) / n * TAU
		var rr := r if (i % 4 == 1 or i % 4 == 2) else r - d
		prof.append(Vector2(cos(a), sin(a)) * rr)
	var hn := holes if holes >= 0 else (0 if teeth < 14 else (6 if teeth >= 22 else 5))
	if hn == 0:
		ring_extrude(st, prof, U.circle_pts(r * 0.07, n), th)
	else:
		ring_extrude(st, prof, U.circle_pts(r * 0.72, n), th)
		ring_extrude(st, U.circle_pts(r * 0.32, 48), U.circle_pts(r * 0.07, 48), th * 1.02)
		# spokes between the holes
		for k in hn:
			var a := (k + 0.5) / hn * TAU
			var dir := Vector2(cos(a), sin(a))
			var perp := Vector2(-dir.y, dir.x) * r * 0.085
			var p0 := dir * r * 0.3
			var p1 := dir * r * 0.74
			_prism(st, PackedVector2Array([p0 - perp, p1 - perp * 0.8, p1 + perp * 0.8, p0 + perp]), th * 0.8)
	st.generate_tangents()
	return st.commit()

static func _prism(st: SurfaceTool, poly: PackedVector2Array, th: float, z0 := NAN) -> void:
	var n := poly.size()
	var za := -th * 0.5 if is_nan(z0) else z0
	var zb := za + th
	var idx := Geometry2D.triangulate_polygon(poly)
	var area := 0.0
	for i in n: area += poly[i].x * poly[(i + 1) % n].y - poly[(i + 1) % n].x * poly[i].y
	for t in range(0, idx.size(), 3):
		var a := poly[idx[t]]; var b := poly[idx[t + 1]]; var c := poly[idx[t + 2]]
		tri(st, Vector3(a.x, a.y, zb), Vector3(b.x, b.y, zb), Vector3(c.x, c.y, zb), Vector3(0, 0, 1), [a, b, c])
		tri(st, Vector3(a.x, a.y, za), Vector3(b.x, b.y, za), Vector3(c.x, c.y, za), Vector3(0, 0, -1), [a, b, c])
	for i in n:
		var a := poly[i]; var b := poly[(i + 1) % n]
		var e := Vector3(b.y - a.y, -(b.x - a.x), 0).normalized()
		if area < 0: e = -e
		quad(st, Vector3(a.x, a.y, za), Vector3(b.x, b.y, za), Vector3(b.x, b.y, zb), Vector3(a.x, a.y, zb), e)

## an extruded flat polygon (XY plane) of depth d from z=0 to z=d, like THREE.ExtrudeGeometry without bevel
static func extrude(poly: PackedVector2Array, d: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(st, poly, d, 0.0)
	st.generate_tangents()
	var m := st.commit()
	return m

static func polygon(poly: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx := Geometry2D.triangulate_polygon(poly)
	for t in range(0, idx.size(), 3):
		var a := poly[idx[t]]; var b := poly[idx[t + 1]]; var c := poly[idx[t + 2]]
		tri(st, Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(c.x, c.y, 0), Vector3(0, 0, 1), [a, b, c])
	st.generate_tangents()
	return st.commit()

## a plane in XZ (facing up), segmented, like PlaneGeometry rotated to the ground
static func ground_plane(w: float, d: float, sx: int, sz: int) -> ArrayMesh:
	var pm := PlaneMesh.new(); pm.size = Vector2(w, d); pm.subdivide_width = sx - 1; pm.subdivide_depth = sz - 1
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pm.get_mesh_arrays())
	return am

static func multimesh(parent: Node, m: Mesh, mat: Material, xforms: Array, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = xforms.size()
	for i in xforms.size(): mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
	if mat: mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

## Spatial batches let Godot cull offscreen scatter and choose LOD from the
## nearby cell rather than from the bounding box of the whole valley.
static func partition_transforms(xforms: Array, cell_size := 10.0) -> Dictionary:
	var cells := {}
	var span := maxf(cell_size, 0.001)
	for transform: Transform3D in xforms:
		var cell := Vector2i(floori(transform.origin.x / span), floori(transform.origin.z / span))
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(transform)
	return cells

static func multimesh_clustered(parent: Node, mesh: Mesh, material: Material, xforms: Array, shadows := true, cell_size := 10.0) -> Array[MultiMeshInstance3D]:
	var batches: Array[MultiMeshInstance3D] = []
	var cells := partition_transforms(xforms, cell_size)
	var mesh_bounds := mesh.get_aabb()
	for cell in cells:
		var transforms: Array = cells[cell]
		var batch := multimesh(parent, mesh, material, transforms, shadows)
		batch.name = "Scatter_%d_%d" % [cell.x, cell.y]
		var bounds: AABB = transforms[0] * mesh_bounds
		for i in range(1, transforms.size()): bounds = bounds.merge(transforms[i] * mesh_bounds)
		batch.multimesh.custom_aabb = bounds
		batches.append(batch)
	return batches

## rotation that turns +Y onto n (for rivets, pins, needles)
static func basis_up_to(n: Vector3) -> Basis:
	var nn := n.normalized()
	var ax := Vector3.UP.cross(nn)
	if ax.length_squared() < 1e-9:
		return Basis() if nn.y > 0 else Basis(Vector3.RIGHT, PI)
	return Basis(ax.normalized(), Vector3.UP.angle_to(nn))

## three.js euler rotation (order XYZ by default) to a Godot basis
static func euler_xyz(x: float, y: float, z: float) -> Basis:
	return Basis.from_euler(Vector3(x, y, z), EULER_ORDER_XYZ)

static func grp(parent: Node, pos := Vector3.ZERO, nm := "") -> Node3D:
	var g := Node3D.new(); g.position = pos; g.rotation_order = EULER_ORDER_XYZ
	if nm != "": g.name = nm
	parent.add_child(g)
	return g

static func dyn(n: Node) -> Node:
	n.set_meta("dynamic", true); return n

## merge every static mesh under root into one mesh per material (nodes tagged dynamic, and their children, are left alone)
static func merge(root: Node3D) -> void:
	var groups := {}
	var inv := root.global_transform.affine_inverse()
	var stack: Array = root.get_children()
	var victims := []
	while not stack.is_empty():
		var n = stack.pop_back()
		if n.has_meta("dynamic"): continue
		if n is MeshInstance3D and n.mesh and n.visible and n.material_override and n.mesh.get_surface_count() == 1 and not (n.mesh is ArrayMesh and n.mesh.get_blend_shape_count() > 0):
			var mat: Material = n.material_override
			if not groups.has(mat): groups[mat] = []
			groups[mat].append(n)
		if n is Node3D and not (n is MeshInstance3D and victims.has(n)):
			stack.append_array(n.get_children())
	for mat in groups:
		var list: Array = groups[mat]
		if list.size() < 2: continue
		var st := SurfaceTool.new()
		for mi in list:
			st.append_from(mi.mesh, 0, inv * mi.global_transform)
		var out := MeshInstance3D.new()
		out.mesh = st.commit()
		out.material_override = mat
		out.cast_shadow = list[0].cast_shadow
		root.add_child(out)
		for mi in list:
			if mi.get_child_count() == 0: mi.queue_free()
			else: mi.visible = false

## append a tube along a path to plain vertex/normal/index arrays (fast, no tangents): for meshes rebuilt every frame
static func tube_into(path: PackedVector3Array, r: float, radial: int, v: PackedVector3Array, nr: PackedVector3Array, ix: PackedInt32Array) -> void:
	var base := v.size()
	var n := path.size()
	var tang := (path[1] - path[0]).normalized()
	var nrm := tang.cross(Vector3.UP)
	if nrm.length_squared() < 1e-6: nrm = tang.cross(Vector3.RIGHT)
	nrm = nrm.normalized()
	for i in n:
		var t2: Vector3 = (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var ax := tang.cross(t2)
		if ax.length_squared() > 1e-10: nrm = nrm.rotated(ax.normalized(), tang.angle_to(t2))
		tang = t2
		var bin := tang.cross(nrm).normalized()
		for j in radial:
			var a := float(j) / radial * TAU
			var d := nrm * cos(a) + bin * sin(a)
			v.append(path[i] + d * r); nr.append(d)
	for i in n - 1:
		for j in radial:
			var a := base + i * radial + j
			var b := base + i * radial + (j + 1) % radial
			var c := a + radial
			var d := b + radial
			ix.append(a); ix.append(c); ix.append(b)
			ix.append(b); ix.append(c); ix.append(d)

## an instance of a downloaded Poly Haven model (keeps its own materials and LODs)
static func model(name: String) -> Node3D:
	var ps: PackedScene = load("res://assets/models/%s/%s_1k.gltf" % [name, name])
	var n: Node3D = ps.instantiate()
	n.rotation_order = EULER_ORDER_XYZ
	return n

## the meshes inside a downloaded model, each with its local transform
static func model_meshes(name: String) -> Array:
	var n := model(name)
	var out := []
	var st: Array = [[n, Transform3D.IDENTITY]]
	while not st.is_empty():
		var e = st.pop_back()
		var node: Node = e[0]
		var xf: Transform3D = e[1]
		if node is Node3D and node != n: xf = xf * (node as Node3D).transform
		if node is MeshInstance3D: out.append([node.mesh, node.mesh.surface_get_material(0), xf, node.name])
		for c in node.get_children(): st.append([c, xf])
	n.free()
	return out
