extends SceneTree
## Mends a fitted garment (assets/garments/KEY.res, made by tools/garment_fit.gd) where it does not hang as one piece
## of cloth: seams that stand open, spikes in its surface, and a ragged outline.
##   Godot --headless --path . -s tools/garment_mend.gd -- --key=officer [--inspect] [--smooth=8] [--seam=0.006] [--weights=2]
##   Godot --headless --path . -s tools/garment_mend.gd -- --key=condemned --scan
## --inspect only reports. The garment as it was is kept beside it as KEY.unmended.res; later runs start from that
## copy, so running this twice changes nothing. tools/motion_check.gd shows the result (its "inside showing" and
## "ragged outline" figures, and its --lit pictures).
##
## What is wrong with a fitted garment, and what is done about each:
## 1. Seams stand open. A scan is cut along its seams (the same place has one vertex for each side of the cut, so
##    that each side can have its own place in the texture). In the fitted garments the two sides of most cuts lie
##    about a tenth of a millimetre apart, and where they do the renderer leaves stray pixels unfilled along the
##    seam: a dotted line of whatever is behind (bright sand, on a dark coat). Places on open edges that lie within
##    0.3 mm of each other are made one place. Where reducing the garment simplified the two sides differently (one
##    keeps a corner the other has straightened), each place on an open edge is moved onto the nearest open edge
##    that is not its own (within --seam metres) and takes that edge's skin weights there, so the sides stay
##    together when he moves.
## 2. Spikes and a ragged outline. Pushing the cloth out of the body moved each vertex on its own, and the reduction
##    left thin triangles standing out of the surface. Places standing far out of their neighbours' surface are
##    drawn in, then the whole cloth is smoothed (Taubin: a step in, a step out, so that it does not shrink); open
##    edges (hems, cuffs, the collar) are smoothed only along themselves, so they keep their place.
## 3. The skin weights are smoothed the same way, a little: neighbouring places that followed different bones (the
##    nearest skin under a loose garment is not always the same limb) pulled apart whenever he moved.
## 4. --scan, for a garment that is a scan of real cloth (the condemned man's shirt): a scan's edges are torn where the
##    scanner lost them and it carries scraps and holes. Scraps (loose pieces of under 40 triangles) are taken away,
##    holes (open edges that close on themselves in under --hole metres) are filled, and hems are drawn smooth along
##    their own length (--hem rounds), so a sleeve ends in a line and not in teeth.
## Normals are made again, shared across the cut seams so that the light does not show them. Buttons, buckles and
## the belt are small hard things made of many tiny pieces, and are left exactly as they are.
var key := "officer"
var inspect := false
var smooth_n := 8
var seam := 0.006
var weight_n := 2
var scan := false
var hem_n := 0
var hole := 0.28

var arrays := []                   # each surface's arrays
var offs := []                     # where each surface's vertices start in V
var cloth := []                    # surface -> it is cloth
var V := PackedVector3Array()      # every vertex
var surf := PackedInt32Array()     # its surface
var node := PackedInt32Array()     # vertex -> place (-1: not cloth): vertices in the same place are one
var P: Array[Vector3] = []         # place -> position
var nbr: Array = []                # place -> neighbouring places
var tris := PackedInt32Array()     # triangles, as places
var tsurf := PackedInt32Array()    # triangle -> surface
var open_node := PackedByteArray() # place lies on an open edge
var open_edges: Array = []         # [place a, place b], in the order its one triangle goes round
var tsrc := PackedInt32Array()     # triangle -> its number in its surface's own list
var dropped := {}                  # surface -> {triangle number: true}: scraps taken away
var extra := {}                    # surface -> [[place, a vertex of the surface to copy the rest from]]: vertices added
var extra_tris := {}               # surface -> [vertex a, vertex b, number among the surface's added vertices]
var vert_of := {}                  # [surface, place] -> a vertex of that surface at that place

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): key = a.substr(6)
		if a == "--inspect": inspect = true
		if a.begins_with("--smooth="): smooth_n = int(a.substr(9))
		if a.begins_with("--seam="): seam = float(a.substr(7))
		if a.begins_with("--weights="): weight_n = int(a.substr(10))
		if a == "--scan": scan = true; hem_n = 14
		if a.begins_with("--hem="): hem_n = int(a.substr(6))
		if a.begins_with("--hole="): hole = float(a.substr(7))
	_run()
	quit()

func _run() -> void:
	var path := "res://assets/garments/%s.res" % key
	var kept := "res://assets/garments/%s.unmended.res" % key
	var src := kept if ResourceLoader.exists(kept) else path
	var m: ArrayMesh = ResourceLoader.load(src, "", ResourceLoader.CACHE_MODE_IGNORE)
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		arrays.append(arr); offs.append(V.size())
		var nm := m.surface_get_name(s).to_lower()
		cloth.append(not (nm.contains("button") or nm.contains("belt") or nm.contains("buckle")))
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		print("  surface ", s, " ", m.surface_get_name(s), ": ", vs.size(), " vertices, ", (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, " triangles", "" if cloth[-1] else " (left as it is)")
		V.append_array(vs)
		for i in vs.size(): surf.append(s)
	_places(0.00002)
	_edges()
	_report("as it is")
	if inspect: return
	var joined := _join_open(0.0003)
	_edges()
	if scan:
		print("   scraps taken away: ", _drop_scraps(40), " triangles")
		_edges()
	var W := _weights()                              # place -> {bone: weight}
	var moved := _close_seams(W)
	if scan:
		print("   holes filled: ", _fill_holes(W))
		_edges()
	_smooth()
	for i in weight_n: W = _smooth_weights(W)
	moved += _close_seams(W)
	_report("mended (%d places on facing edges made one, %d drawn onto the facing edge)" % [joined, moved])
	# write it back: positions, weights, normals; everything else as it was
	var im := ImporterMesh.new()
	var normals := _normals()
	for s in m.get_surface_count():
		var arr: Array = arrays[s]
		if cloth[s]:
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns := PackedVector3Array(); ns.resize(vs.size())
			var per: int = (arr[Mesh.ARRAY_BONES] as PackedInt32Array).size() / vs.size()
			var bo := PackedInt32Array(); bo.resize(vs.size() * per); var we := PackedFloat32Array(); we.resize(vs.size() * per)
			for i in vs.size():
				var nd := node[offs[s] + i]
				vs[i] = P[nd]; ns[i] = normals[nd]
				var w: Dictionary = W[nd]
				var ks := w.keys(); ks.sort_custom(func(a, b): return w[a] > w[b])
				var tot := 0.0
				for k in mini(per, ks.size()): tot += w[ks[k]]
				for k in per:
					bo[i * per + k] = ks[k] if k < ks.size() else 0
					we[i * per + k] = (w[ks[k]] / tot) if k < ks.size() and tot > 0.0 else 0.0
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if dropped.has(s):
				var kept_ix := PackedInt32Array()
				for t in ix.size() / 3:
					if not dropped[s].has(t): kept_ix.append(ix[t * 3]); kept_ix.append(ix[t * 3 + 1]); kept_ix.append(ix[t * 3 + 2])
				ix = kept_ix
			# vertices added to fill holes: placed and skinned as their place is, the rest copied from a vertex of the rim
			var first_new := vs.size()
			for x in extra.get(s, []):
				var nd: int = x[0]; var from: int = x[1]
				vs.append(P[nd]); ns.append(normals[nd])
				var w: Dictionary = W[nd]
				var ks := w.keys(); ks.sort_custom(func(a, b): return w[a] > w[b])
				var tot := 0.0
				for k in mini(per, ks.size()): tot += w[ks[k]]
				for k in per:
					bo.append(ks[k] if k < ks.size() else 0); we.append((w[ks[k]] / tot) if k < ks.size() and tot > 0.0 else 0.0)
				for a in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
					if arr[a] != null: arr[a].append(arr[a][from])
				if arr[Mesh.ARRAY_TANGENT] != null:
					for k in 4: arr[Mesh.ARRAY_TANGENT].append(arr[Mesh.ARRAY_TANGENT][from * 4 + k])
			for e in extra_tris.get(s, []):
				ix.append(e[0]); ix.append(e[1]); ix.append(first_new + e[2])
			arr[Mesh.ARRAY_VERTEX] = vs; arr[Mesh.ARRAY_NORMAL] = ns; arr[Mesh.ARRAY_BONES] = bo; arr[Mesh.ARRAY_WEIGHTS] = we; arr[Mesh.ARRAY_INDEX] = ix
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, m.surface_get_material(s), m.surface_get_name(s))
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	out.set_meta("bind_names", m.get_meta("bind_names")); out.set_meta("bind_poses", m.get_meta("bind_poses"))
	if not ResourceLoader.exists(kept):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept))
	ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
	# (what tools/garment_tailor.gd kept of the garment before taking it in is of the old one)
	var untailored := path.replace(".res", ".untailored.res")
	if FileAccess.file_exists(untailored): DirAccess.remove_absolute(ProjectSettings.globalize_path(untailored))
	print("saved ", path, " (as it was: ", kept, "); now tools/garment_tailor.gd and tools/garment_hang.gd for the same key")

## cloth vertices within `tol` of each other (the two sides of a cut) become one place
func _places(tol: float) -> void:
	var cell := tol * 2.0
	var at := {}
	node.resize(V.size())
	for i in V.size():
		if not cloth[surf[i]]:
			node[i] = -1; continue
		var c := Vector3i((V[i] / cell).floor())
		var found := -1
		for x in range(c.x - 1, c.x + 2):
			for y in range(c.y - 1, c.y + 2):
				for z in range(c.z - 1, c.z + 2):
					for n in at.get(Vector3i(x, y, z), []):
						if found < 0 and P[n].distance_to(V[i]) < tol: found = n
		if found < 0:
			found = P.size(); P.append(V[i])
			if not at.has(c): at[c] = []
			at[c].append(found)
		node[i] = found

## triangles, neighbours and open edges, counted over places
func _edges() -> void:
	tris.clear(); tsurf.clear(); tsrc.clear(); vert_of.clear()
	for s in arrays.size():
		if not cloth[s]: continue
		var ix: PackedInt32Array = arrays[s][Mesh.ARRAY_INDEX]
		for t in ix.size() / 3:
			if dropped.get(s, {}).has(t): continue
			var a := node[offs[s] + ix[t * 3]]; var b := node[offs[s] + ix[t * 3 + 1]]; var c := node[offs[s] + ix[t * 3 + 2]]
			if a == b or b == c or a == c: continue
			tris.append(a); tris.append(b); tris.append(c); tsurf.append(s); tsrc.append(t)
			for k in 3: vert_of[Vector2i(s, node[offs[s] + ix[t * 3 + k]])] = ix[t * 3 + k]
	for s in extra_tris:
		for e in extra_tris[s]:
			tris.append(node[offs[s] + e[0]]); tris.append(node[offs[s] + e[1]]); tris.append(extra[s][e[2]][0]); tsurf.append(s); tsrc.append(-1)
	var count := {}          # edge (low place, high place) -> how many triangles use it
	var dir := {}            # ... and the way its (one) triangle goes along it
	nbr.clear(); nbr.resize(P.size())
	for i in P.size(): nbr[i] = {}
	for t in tsurf.size():
		for e in 3:
			var a := tris[t * 3 + e]; var b := tris[t * 3 + (e + 1) % 3]
			nbr[a][b] = true; nbr[b][a] = true
			var k := Vector2i(mini(a, b), maxi(a, b))
			count[k] = count.get(k, 0) + 1; dir[k] = [a, b, tsurf[t]]
	open_node.resize(P.size()); open_node.fill(0)
	open_edges.clear()
	for k in count:
		if count[k] == 1:
			open_edges.append(dir[k]); open_node[k.x] = 1; open_node[k.y] = 1

## 4a. loose scraps: pieces of cloth of fewer than `least` triangles, joined to nothing
func _drop_scraps(least: int) -> int:
	var par := PackedInt32Array(); par.resize(P.size())
	for i in P.size(): par[i] = i
	var find := func(x: int) -> int:
		while par[x] != x:
			par[x] = par[par[x]]; x = par[x]
		return x
	for t in tsurf.size():
		var a: int = find.call(tris[t * 3])
		par[find.call(tris[t * 3 + 1])] = a; par[find.call(tris[t * 3 + 2])] = a
	var size := {}
	for t in tsurf.size():
		var r: int = find.call(tris[t * 3]); size[r] = size.get(r, 0) + 1
	var n := 0
	for t in tsurf.size():
		if size[find.call(tris[t * 3])] < least and tsrc[t] >= 0:
			if not dropped.has(tsurf[t]): dropped[tsurf[t]] = {}
			dropped[tsurf[t]][tsrc[t]] = true; n += 1
	return n

## 4b. holes: open edges that close on themselves within `hole` metres are filled from their middle
func _fill_holes(W: Array) -> int:
	var next := {}           # place -> [the open edges leaving it]
	for e in open_edges:
		if not next.has(e[0]): next[e[0]] = []
		next[e[0]].append(e)
	var used := {}
	var filled := 0
	for e0 in open_edges:
		if used.has(e0): continue
		var loop := [e0]; used[e0] = true
		var at: int = e0[1]; var ok := true
		while at != e0[0] and ok:
			var outs: Array = next.get(at, [])
			if outs.size() != 1 or used.has(outs[0]) or loop.size() > 400: ok = false
			else:
				loop.append(outs[0]); used[outs[0]] = true; at = outs[0][1]
		if not ok or loop.size() < 3: continue
		var length := 0.0; var s: int = e0[2]; var one := true
		for e in loop:
			length += P[e[0]].distance_to(P[e[1]])
			if e[2] != s: one = false
		if length > hole or not one: continue
		var c := Vector3.ZERO; var w := {}
		for e in loop:
			c += P[e[0]]
			for b in W[e[0]]: w[b] = w.get(b, 0.0) + W[e[0]][b] / loop.size()
		var nd := P.size()
		P.append(c / loop.size()); W.append(w)
		if not extra.has(s): extra[s] = []; extra_tris[s] = []
		extra[s].append([nd, vert_of[Vector2i(s, e0[0])]])
		for e in loop:
			# (the new triangle runs the other way along the edge from the one already there)
			extra_tris[s].append([vert_of[Vector2i(s, e[1])], vert_of[Vector2i(s, e[0])], extra[s].size() - 1])
		filled += 1
	return filled

## 1a. places on open edges within `tol` of each other, and not joined by an edge, become one place
func _join_open(tol: float) -> int:
	var cell := tol * 2.0
	var at := {}
	var to := PackedInt32Array(); to.resize(P.size())
	for n in P.size(): to[n] = n
	var joined := 0
	for n in P.size():
		if not open_node[n]: continue
		var c := Vector3i((P[n] / cell).floor())
		var found := -1
		for x in range(c.x - 1, c.x + 2):
			for y in range(c.y - 1, c.y + 2):
				for z in range(c.z - 1, c.z + 2):
					for o in at.get(Vector3i(x, y, z), []):
						if found < 0 and P[o].distance_to(P[n]) < tol and not nbr[n].has(o): found = o
		if found >= 0:
			to[n] = found; joined += 1
		else:
			if not at.has(c): at[c] = []
			at[c].append(n)
	for i in node.size():
		if node[i] >= 0: node[i] = to[node[i]]
	return joined

func _seg_point(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	return clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)

## open edges by where they lie, for finding the ones near a point
func _edge_grid(limit: float) -> Dictionary:
	var cell := limit * 2.0
	var grid := {}
	for ei in open_edges.size():
		var a: Vector3 = P[open_edges[ei][0]]; var b: Vector3 = P[open_edges[ei][1]]
		var lo := Vector3i(((a.min(b) - Vector3.ONE * limit) / cell).floor()); var hi := Vector3i(((a.max(b) + Vector3.ONE * limit) / cell).floor())
		if (hi - lo).x > 40 or (hi - lo).y > 40 or (hi - lo).z > 40: continue        # (a stray long edge)
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var k := Vector3i(x, y, z)
					if not grid.has(k): grid[k] = []
					grid[k].append(ei)
	return grid

## the nearest open edge to place n that is not its own or the next one along: [distance, edge, how far along it]
func _facing(n: int, grid: Dictionary, limit: float) -> Array:
	var p := P[n]
	var best := limit; var be := -1; var bt := 0.0
	for ei in grid.get(Vector3i((p / (limit * 2.0)).floor()), []):
		var e: Array = open_edges[ei]
		if e[0] == n or e[1] == n or nbr[n].has(e[0]) or nbr[n].has(e[1]): continue
		var t := _seg_point(p, P[e[0]], P[e[1]])
		var d := p.distance_to((P[e[0]] as Vector3).lerp(P[e[1]], t))
		if d < best: best = d; be = ei; bt = t
	return [best, be, bt]

func _report(label: String) -> void:
	var grid := _edge_grid(seam)
	var gaps := []
	var open_n := 0
	for n in P.size():
		if not open_node[n]: continue
		open_n += 1
		var f := _facing(n, grid, seam)
		if f[1] >= 0: gaps.append(f[0])
	gaps.sort()
	# how far each place stands out of the surface: its distance from the middle of its neighbours, along its normal,
	# against the length of the edges round it
	var N := _normals()
	var rough := []
	for n in P.size():
		if open_node[n] or nbr[n].size() < 3: continue
		var c := Vector3.ZERO; var l := 0.0
		for o in nbr[n]: c += P[o]; l += P[n].distance_to(P[o])
		c /= nbr[n].size(); l /= nbr[n].size()
		rough.append(absf((P[n] - c).dot(N[n])) / maxf(l, 1e-6))
	rough.sort()
	print("%s, %s: cloth in %d places, %d triangles; %d places on an open edge" % [key, label, P.size(), tsurf.size(), open_n])
	if gaps.size() > 0:
		var apart := 0
		for g in gaps:
			if g > 0.00002: apart += 1
		print("   open edges facing another open edge within %.0f mm: %d places, %d of them apart (half by more than %.2f mm, the widest %.1f mm)" % [seam * 1000.0, gaps.size(), apart, gaps[gaps.size() / 2] * 1000.0, gaps[-1] * 1000.0])
	else: print("   no open edge faces another within %.0f mm" % (seam * 1000.0))
	if rough.size() > 0:
		print("   how far a place stands out of the surface (in edge lengths): half over %.3f, one in ten over %.3f, one in a hundred over %.3f, the worst %.2f" % [rough[rough.size() / 2], rough[rough.size() * 9 / 10], rough[rough.size() * 99 / 100], rough[-1]])

func _weights() -> Array:
	var W := []; W.resize(P.size())
	for s in arrays.size():
		if not cloth[s]: continue
		var vs: PackedVector3Array = arrays[s][Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arrays[s][Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arrays[s][Mesh.ARRAY_WEIGHTS]
		var per: int = bo.size() / vs.size()
		for i in vs.size():
			var nd := node[offs[s] + i]
			if W[nd] != null: continue
			var w := {}
			for k in per:
				if we[i * per + k] > 0.0: w[bo[i * per + k]] = w.get(bo[i * per + k], 0.0) + we[i * per + k]
			W[nd] = w
	return W

func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var w := {}
	for k in a: w[k] = a[k] * (1.0 - t)
	for k in b: w[k] = w.get(k, 0.0) + b[k] * t
	return w

## 1b. each place on an open edge goes onto the nearest open edge that is not its own, and is skinned as that spot
## is. One after another, each seeing where the ones before it now are, three times round.
func _close_seams(W: Array) -> int:
	var moved := {}
	for pass_ in 3:
		var grid := _edge_grid(seam)
		for n in P.size():
			if not open_node[n]: continue
			var f := _facing(n, grid, seam)
			if f[1] < 0 or f[0] < 0.000005: continue
			var e: Array = open_edges[f[1]]
			P[n] = (P[e[0]] as Vector3).lerp(P[e[1]], f[2]); W[n] = _mix(W[e[0]], W[e[1]], f[2])
			moved[n] = true
	return moved.size()

## 2. spikes drawn in, then Taubin smoothing over the cloth
func _smooth() -> void:
	# open edges move only along themselves
	var along := []; along.resize(P.size())
	for e in open_edges:
		for k in 2:
			if along[e[k]] == null: along[e[k]] = []
			along[e[k]].append(e[1 - k])
	# hems: each place on an open edge toward the middle of its two neighbours along the edge
	for it in hem_n:
		var np := P.duplicate()
		for n in P.size():
			if not open_node[n] or along[n] == null or along[n].size() != 2: continue
			np[n] = P[n].lerp((P[along[n][0]] + P[along[n][1]]) * 0.5, 0.5)
		P = np
	# a scan's lower rim: the cloth there is a closed fold, not an open edge, and hangs in little teeth. Round him in 32
	# directions, whatever lies within 3 cm of the lowest cloth in its direction is drawn toward its neighbours.
	if scan:
		var mid := Vector3.ZERO
		for p in P: mid += p
		mid /= P.size()
		var low := PackedFloat32Array(); low.resize(32); low.fill(INF)
		var sector := func(p: Vector3) -> int: return int(floor((atan2(p.x - mid.x, p.z - mid.z) + PI) / TAU * 32.0)) % 32
		for p in P: low[sector.call(p)] = minf(low[sector.call(p)], p.y)
		var rim := 0
		for it in 10:
			var np := P.duplicate()
			for n in P.size():
				if nbr[n].size() < 3 or P[n].y > low[sector.call(P[n])] + 0.03: continue
				var c := Vector3.ZERO
				for o in nbr[n]: c += P[o]
				np[n] = P[n].lerp(c / nbr[n].size(), 0.5)
				if it == 0: rim += 1
			P = np
		print("   the lower rim smoothed: ", rim, " places")
	for it in 3:
		var N := _normals()
		var np := P.duplicate()
		var n_spike := 0
		for n in P.size():
			if open_node[n] or nbr[n].size() < 3: continue
			var c := Vector3.ZERO; var l := 0.0
			for o in nbr[n]: c += P[o]; l += P[n].distance_to(P[o])
			c /= nbr[n].size(); l /= nbr[n].size()
			var h := (P[n] - c).dot(N[n])
			if absf(h) > 0.35 * l: np[n] = P[n] - N[n] * h * 0.8; n_spike += 1
		P = np
		print("   spikes drawn in: ", n_spike)
	for it in smooth_n * 2:
		var f := 0.5 if it % 2 == 0 else -0.53
		var np := P.duplicate()
		for n in P.size():
			var ns = along[n] if open_node[n] else nbr[n].keys()
			if ns == null or ns.size() < 2: continue
			var c := Vector3.ZERO
			for o in ns: c += P[o]
			np[n] = P[n] + (c / ns.size() - P[n]) * f
		P = np

## 3. each place's weights mixed half and half with the mean of its neighbours'
func _smooth_weights(W: Array) -> Array:
	var out := []; out.resize(W.size())
	for n in W.size():
		if W[n] == null or nbr[n].is_empty():
			out[n] = W[n]; continue
		var acc := {}
		var k: float = 0.5 / nbr[n].size()
		for b in W[n]: acc[b] = W[n][b] * 0.5
		for o in nbr[n]:
			if W[o] == null: continue
			for b in W[o]: acc[b] = acc.get(b, 0.0) + W[o][b] * k
		out[n] = acc
	return out

## normals by the area of the triangles round each place, the same on both sides of a cut seam
func _normals() -> Array:
	var N: Array[Vector3] = []; N.resize(P.size())
	for i in P.size(): N[i] = Vector3.ZERO
	for t in tsurf.size():
		var a := tris[t * 3]; var b := tris[t * 3 + 1]; var c := tris[t * 3 + 2]
		var n := (P[c] - P[a]).cross(P[b] - P[a])          # (clockwise winding faces out)
		N[a] += n; N[b] += n; N[c] += n
	for i in P.size(): N[i] = N[i].normalized() if N[i].length() > 1e-12 else Vector3.UP
	return N
