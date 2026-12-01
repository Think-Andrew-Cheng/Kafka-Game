extends Node
## --trace=PATH: writes down, frame by frame, everything that moves, for tools/motion_smooth.py to judge
## (what snaps from one place to another, what starts or stops dead, what travels at a machine's even speed).
## It goes with anything that plays the game: a scene of the film, a gait test, the autopilot.
##
##   tools/trace_scenes.sh [scene ...]        every scene of the showcase video, small and off-screen
##
## One line per thing per frame, and only for things that moved:
##   F frame seconds black        a frame begins (black: how far the film has the picture faded out, 0..1)
##   C x y z yaw pitch fov        the camera
##   H key x y z yaw clip         a character: where he stands, which way he faces, the clip he is in
##   B key bone x y z             one of his bones, as shown (the pose is only readable inside his pose modifier, so
##                                these are the last frame's: one frame late, which the analysis does not mind)
##   N id x y z qx qy qz qw       any other node whose own transform changed this frame (its place in the world)
##   V id 0|1                     ... went out of sight, or came into it
##   S id name value              a blend shape of a face that changed by more than a hundredth
##   # id path                    what an id is
## and with --tracefooting, five times a second, what everyone stands on as it is SEEN (not where the game believes
## the ground to be: the pier's boards once lay half a metre under the height people walked at, and nothing that
## asks the game for the ground's height could notice):
##   G key clip lying  x y z seen   Lx Ly Lz seenL   Rx Ry Rz seenR
##                                a character: where he stands and how high the highest visible surface under that
##                                point is (of everything drawn that faces up, up to 45 cm over his feet); the same
##                                for each ankle. tools/footing.py judges them.
##   E x y z seen                 the same under the camera (your own eyes: how far above what you stand on)

const BONES := ["Bip01", "Bip01 Spine2", "Bip01 Head", "Bip01 L Forearm", "Bip01 R Forearm", "Bip01 L Hand", "Bip01 R Hand",
	"Bip01 L Calf", "Bip01 R Calf", "Bip01 L Foot", "Bip01 R Foot", "Bip01 L Toe0", "Bip01 R Toe0"]

var G: Node
var out: FileAccess
var n_frame := 0
var secs := 0.0
var watched: Array = []        # [node, last local transform, id, last visible]
var faces: Array = []          # [mesh instance, id, PackedFloat32Array of last values]
var _next := 0

var footing := false
var _grid := {}                # coarse cell -> [MeshInstance3D, ...] whose boxes reach into it
var _grid_at := -1000
var _soup := {}                # mesh instance id -> {xf, cells: {Vector2i: PackedVector3Array}, big: PackedVector3Array}
const COARSE := 4.0
const FINE := 1.0

func _of_character(n: Node) -> bool:
	var up := n
	while up != null:
		if up is Character or up is Skeleton3D: return true
		up = up.get_parent()
	return false

## every drawn, unskinned mesh, by where its box lies (made again every two seconds: some things move)
func _regrid() -> void:
	_grid.clear(); _grid_at = n_frame
	var todo: Array[Node] = [get_tree().root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if not (n is MeshInstance3D): continue
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin != null or not mi.is_visible_in_tree() or _of_character(mi): continue
		var box := mi.global_transform * mi.get_aabb()
		if box.size.x > 4000.0 or box.size.z > 4000.0: continue                    # (the sky)
		for cx in range(int(floor(box.position.x / COARSE)), int(floor(box.end.x / COARSE)) + 1):
			if cx < -60 or cx > 60: continue
			for cz in range(int(floor(box.position.z / COARSE)), int(floor(box.end.z / COARSE)) + 1):
				if cz < -60 or cz > 60: continue
				var k := Vector2i(cx, cz)
				if not _grid.has(k): _grid[k] = []
				(_grid[k] as Array).append(mi)

## a mesh's upward-facing triangles in the world, by the square metre they lie over
func _triangles(mi: MeshInstance3D) -> Dictionary:
	var id := mi.get_instance_id(); var g := mi.global_transform
	if _soup.has(id) and (_soup[id].xf as Transform3D).is_equal_approx(g): return _soup[id]
	var cells := {}; var big := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null: continue
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix = arr[Mesh.ARRAY_INDEX]
		var count: int = (ix as PackedInt32Array).size() if ix != null else vs.size()
		var world := PackedVector3Array(); world.resize(vs.size())
		for i in vs.size(): world[i] = g * vs[i]
		for t in range(0, count - 2, 3):
			var a: Vector3 = world[ix[t]] if ix != null else world[t]
			var b: Vector3 = world[ix[t + 1]] if ix != null else world[t + 1]
			var c: Vector3 = world[ix[t + 2]] if ix != null else world[t + 2]
			var nn := (b - a).cross(c - a)
			if nn.length_squared() < 1e-16 or absf(nn.normalized().y) < 0.35: continue        # (a wall, or nothing)
			var x0 := int(floor(minf(a.x, minf(b.x, c.x)) / FINE)); var x1 := int(floor(maxf(a.x, maxf(b.x, c.x)) / FINE))
			var z0 := int(floor(minf(a.z, minf(b.z, c.z)) / FINE)); var z1 := int(floor(maxf(a.z, maxf(b.z, c.z)) / FINE))
			if (x1 - x0 + 1) * (z1 - z0 + 1) > 64:
				big.append(a); big.append(b); big.append(c); continue
			for cx in range(x0, x1 + 1):
				for cz in range(z0, z1 + 1):
					var k := Vector2i(cx, cz)
					if not cells.has(k): cells[k] = PackedVector3Array()
					var l: PackedVector3Array = cells[k]
					l.append(a); l.append(b); l.append(c)
					cells[k] = l
	_soup[id] = {"xf": g, "cells": cells, "big": big}
	return _soup[id]

static func _height_in(tris: PackedVector3Array, x: float, z: float, top: float, best: float) -> float:
	for t in range(0, tris.size(), 3):
		var a := tris[t]; var b := tris[t + 1]; var c := tris[t + 2]
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-12: continue
		var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var v := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		if u < -0.001 or v < -0.001 or u + v > 1.001: continue
		var y := a.y * u + b.y * v + c.y * (1.0 - u - v)
		if y <= top and y > best: best = y
	return best

## ... under a foot's breadth round (x, z): the highest of five points 7 cm apart, so that the gap between two boards
## is not taken for the floor
func seen_under(x: float, z: float, top: float) -> float:
	var best := -1000.0
	for o in [Vector2.ZERO, Vector2(0.07, 0), Vector2(-0.07, 0), Vector2(0, 0.07), Vector2(0, -0.07)]:
		best = maxf(best, _seen_at(x + o.x, z + o.y, top))
	return best

## how high the highest drawn surface is under (x, z), of what lies no higher than `top` (-1000: nothing there);
## `but` is a mesh left out of it (the thing itself, when asking what a thing stands on)
func _seen_at(x: float, z: float, top: float, but: MeshInstance3D = null) -> float:
	if n_frame - _grid_at > 60: _regrid()
	var best := -1000.0
	var here: Array = _grid.get(Vector2i(int(floor(x / COARSE)), int(floor(z / COARSE))), [])
	for one in here:
		if not is_instance_valid(one): continue
		var mi: MeshInstance3D = one
		if mi == but or not mi.is_visible_in_tree(): continue
		var box := mi.global_transform * mi.get_aabb()
		if x < box.position.x or x > box.end.x or z < box.position.z or z > box.end.z or box.position.y > top: continue
		var tr := _triangles(mi)
		best = _height_in(tr.big, x, z, top, best)
		var cell = (tr.cells as Dictionary).get(Vector2i(int(floor(x / FINE)), int(floor(z / FINE))))
		if cell != null: best = _height_in(cell, x, z, top, best)
	return best

## --tracefloat: once, three seconds in, every drawn thing that is not a person is asked what its lowest point
## rests on (of everything else that is drawn, under that point and no higher than the thing's own top). A thing whose
## lowest point has nothing within 6 cm under it is written down:
##   P gap lowest x z height path      (tools/footing.py lists them; things hung on walls and held in frames are
##                                     among them, and are told apart by eye from their names)
func _floating() -> void:
	_regrid()
	var todo: Array[Node] = [get_tree().root]
	var n_seen := 0
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if not (n is MeshInstance3D): continue
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin != null or not mi.is_visible_in_tree() or _of_character(mi): continue
		var box := mi.global_transform * mi.get_aabb()
		if box.size.length() > 12.0 or box.size.length() < 0.04: continue
		var g := mi.global_transform
		var low := Vector3(0, 1e9, 0); var count := 0
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null: continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			count += vs.size()
			if count > 150000: break
			for v in vs:
				var w := g * v
				if w.y < low.y: low = w
		if low.y > 1e8: continue
		n_seen += 1
		var under := -1000.0
		for o in [Vector2.ZERO, Vector2(0.05, 0), Vector2(-0.05, 0), Vector2(0, 0.05), Vector2(0, -0.05)]:
			under = maxf(under, _seen_at(low.x + o.x, low.z + o.y, box.end.y, mi))
		if under >= low.y - 0.06: continue
		out.store_line("P %.3f %.3f %.2f %.2f %.2f %s" % [low.y - under if under > -900.0 else 999.0, low.y, low.x, low.z, box.size.y, str(mi.get_path())])
	out.store_line("P# %d things asked" % n_seen)

func _footing() -> void:
	for key in G.chars:
		var ch: Character = G.chars[key]
		if not ch.is_visible_in_tree(): continue
		var p := ch.global_position
		var top := p.y + 0.45
		var line := "G %s %s %d  %.3f %.3f %.3f %.3f" % [key, ch.cur if ch.cur != "" else "-", int(ch.lying), p.x, p.y, p.z, seen_under(p.x, p.z, top)]
		for bn in ["Bip01 L Foot", "Bip01 R Foot"]:
			if ch.shown_bones.has(bn):
				var f: Vector3 = ch.shown_bones[bn]
				line += "  %.3f %.3f %.3f %.3f" % [f.x, f.y, f.z, seen_under(f.x, f.z, top)]
		out.store_line(line)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var c := cam.global_position
		out.store_line("E %.3f %.3f %.3f %.3f" % [c.x, c.y, c.z, seen_under(c.x, c.z, c.y - 0.3)])

func start(game: Node, path: String) -> void:
	G = game
	footing = "--tracefooting" in OS.get_cmdline_user_args()
	out = FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		push_error("cannot write " + path); return
	Character.track_bones = BONES
	process_priority = 1000          # after the game and the film have moved everything
	get_tree().node_added.connect(_added)
	var todo: Array[Node] = [get_tree().root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		_added(n)
		todo.append_array(n.get_children())
	set_process(true)

func _added(n: Node) -> void:
	if not (n is Node3D) or n is Camera3D or n is Character or n is Skeleton3D or n is AudioStreamPlayer3D or n is AudioListener3D: return
	var id := _next; _next += 1
	watched.append([n, (n as Node3D).transform, id, false])
	out.store_line("# %d %s %s" % [id, n.get_class(), str(n.get_path()) if n.is_inside_tree() else str(n.name)])
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).get_blend_shape_count() > 8:
		var vals := PackedFloat32Array(); vals.resize((n as MeshInstance3D).get_blend_shape_count())
		faces.append([n, id, vals])

func _process(dt: float) -> void:
	if out == null: return
	n_frame += 1; secs += dt
	var black := 0.0
	if G.get("film") != null and G.film != null and G.film.black != null: black = G.film.black.color.a
	# (the game's own dip to white, behind which it moves people about, hides the picture as well)
	if G.get("ui") != null and G.ui.get("flash_rect") != null: black = maxf(black, G.ui.flash_rect.color.a)
	out.store_line("F %d %.4f %.3f" % [n_frame, secs, black])
	var cam := get_viewport().get_camera_3d()
	if cam:
		var p := cam.global_position; var e := cam.global_basis.get_euler(EULER_ORDER_YXZ)
		out.store_line("C %.4f %.4f %.4f %.5f %.5f %.2f" % [p.x, p.y, p.z, e.y, e.x, cam.fov])
	for key in G.chars:
		var ch: Character = G.chars[key]
		if not ch.is_visible_in_tree(): continue
		var p := ch.global_position
		out.store_line("H %s %.4f %.4f %.4f %.5f %s" % [key, p.x, p.y, p.z, ch.rotation.y, ch.cur if ch.cur != "" else "-"])
		for bn in ch.shown_bones:
			var b: Vector3 = ch.shown_bones[bn]
			out.store_line("B %s %s %.4f %.4f %.4f" % [key, (bn as String).replace(" ", "_"), b.x, b.y, b.z])
	var i := 0
	while i < watched.size():
		var w: Array = watched[i]
		if not is_instance_valid(w[0]):
			watched.remove_at(i); continue
		i += 1
		var n: Node3D = w[0]
		if not n.is_inside_tree(): continue
		var vis := n.is_visible_in_tree()
		if vis != w[3]:
			w[3] = vis; out.store_line("V %d %d" % [w[2], int(vis)])
		if not vis: continue
		var t := n.transform
		if t == w[1]: continue
		w[1] = t
		if w.size() < 5:
			# the first time it moves: what it is (its size, what it is made of, the first named thing it belongs to)
			w.append(true)
			var size := Vector3.ZERO; var stuff := ""
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				size = (n as MeshInstance3D).mesh.get_aabb().size
				var m := (n as MeshInstance3D).get_active_material(0)
				if m != null: stuff = m.resource_name if m.resource_name != "" else (str((m as BaseMaterial3D).albedo_color.to_html(false)) if m is BaseMaterial3D else m.get_class())
			var owner_name := ""
			var up: Node = n
			while up != null and owner_name == "":
				if not str(up.name).begins_with("@"): owner_name = str(up.name)
				up = up.get_parent()
			out.store_line("@ %d in %s, %.2f x %.2f x %.2f %s" % [w[2], owner_name, size.x, size.y, size.z, stuff])
		var g := n.global_transform; var q := g.basis.orthonormalized().get_rotation_quaternion()
		out.store_line("N %d %.4f %.4f %.4f %.5f %.5f %.5f %.5f" % [w[2], g.origin.x, g.origin.y, g.origin.z, q.x, q.y, q.z, q.w])
	if footing and n_frame % 6 == 0: _footing()
	if n_frame == 90 and "--tracefloat" in OS.get_cmdline_user_args(): _floating()
	for fc in faces:
		if not is_instance_valid(fc[0]): continue
		var mi: MeshInstance3D = fc[0]
		if not mi.is_visible_in_tree(): continue
		var vals: PackedFloat32Array = fc[2]
		for s in vals.size():
			var v := mi.get_blend_shape_value(s)
			if absf(v - vals[s]) > 0.01:
				vals[s] = v
				out.store_line("S %d %s %.3f" % [fc[1], mi.mesh.get_blend_shape_name(s), v])

func _exit_tree() -> void:
	if out: out.close()
