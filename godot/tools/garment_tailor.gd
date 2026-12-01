extends SceneTree
## Takes a fitted garment in where it stands off the body like a pipe:
##   Godot --headless --path . -s tools/garment_tailor.gd -- --key=soldier [--inspect] [--wrist=0.036] [--cuff=0.012] [--elbow=0.064] [--hem=0.8] [--neck=0.005]
##   (as made: officer with nothing more, soldier --wrist=0.046: his body's shirt cuff is thicker, and showed through)
## then tools/garment_hang.gd for the same key (it marks the hanging cloth and makes the levels of detail again).
##
## Sleeves. The uniform tunic was sculpted for another body: on these arms its sleeves ran down as wide tubes, off to
## one side of the forearm, and ended in an open bell beside the wrist; the hand hung out of one edge of it, with the
## body's own narrow cuff showing next to it like a block. Here each sleeve is taken in from the elbow to the wrist:
## ring by ring along the forearm the cloth is brought to sit round the bone (its ring's middle drawn onto the bone's
## line) and narrowed, evenly, until at the wrist it clears the body's own wrist (--wrist metres thick) by --cuff metres. Buttons and straps
## on the sleeve move with the cloth they are sewn to.
##
## Hem. A scanned shirt's lower edge is whatever the scan left: teeth 3 cm long. A garment of one surface (the shirt)
## has its hem cut level, at the height that --hem of its edge already reaches (so only the teeth go), and what of it
## was skinned to the legs is given to the hips (it hangs from them; pulled by a thigh, a vertex made a new tooth).
## (Then tools/undershirt_tex.gd paints the body under it, so the gaps a scan leaves show shirt and not skin.)
##
## Buttons. First, on a tunic: the front buttons that fitting broke are replaced by whole ones (_mend_buttons); and
## last, every small hard piece (button, stem, hook) is put back in its own shape and carried with the cloth it is
## sewn to (_sew_on), since the steps between move cloth vertex by vertex.
##
## Neck. Last, for every garment: the cloth is put round the neck of the head he wears now (see _round_the_neck;
## --neck is how far over the skin it is to lie, 0.005 m).
##
## Positions and, at the cut, new vertices; skin weights, UVs and everything else are carried over. The garment as it
## was is kept as KEY.untailored.res and every run starts from that (tools/garment_mend.gd throws it away when it
## makes the garment again).

var names: Array
var at := {}                   # bone name -> where its joint is in the fitted pose

func _init():
	var key := "soldier"; var inspect := false; var clear := 0.012; var hem_share := 0.8
	var wrist_r := 0.036; var elbow_r := 0.064; var neck_clear := 0.005
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): key = a.substr(6)
		if a == "--inspect": inspect = true
		if a.begins_with("--cuff="): clear = float(a.substr(7))
		if a.begins_with("--hem="): hem_share = float(a.substr(6))
		if a.begins_with("--wrist="): wrist_r = float(a.substr(8))
		if a.begins_with("--elbow="): elbow_r = float(a.substr(8))
		if a.begins_with("--neck="): neck_clear = float(a.substr(7))
	var path := "res://assets/garments/%s.res" % key
	# (always from the garment as it was before it was taken in, kept beside it: taking it in twice would not be the same)
	var kept := "res://assets/garments/%s.untailored.res" % key
	if not ResourceLoader.exists(kept) and not inspect:
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept))
	var m: ArrayMesh = load(kept if ResourceLoader.exists(kept) else path)
	names = m.get_meta("bind_names"); var poses: Array = m.get_meta("bind_poses")
	for i in names.size(): at[str(names[i])] = (poses[i] as Transform3D).affine_inverse().origin
	var arrays := []
	for s in m.get_surface_count(): arrays.append(m.surface_get_arrays(s))
	var one := m.get_surface_count() == 1
	if not one and not inspect: _mend_buttons(arrays, m)
	var sewn := []
	for s in arrays.size(): sewn.append((arrays[s] as Array).duplicate(true))
	if not one:
		for sd in ["L", "R"]:
			var shoulder: Vector3 = at["Bip01 %s UpperArm" % sd]; var elbow: Vector3 = at["Bip01 %s Forearm" % sd]; var wrist: Vector3 = at["Bip01 %s Hand" % sd]
			# whose cloth is whose: each vertex of the sleeve belongs to the upper arm or to the forearm
			var upper := []; var fore := []                  # [surface, vertex]
			for s in m.get_surface_count():
				var arr: Array = arrays[s]
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
				var per := bo.size() / vs.size()
				for i in vs.size():
					var wu := 0.0; var wf := 0.0
					for k in per:
						var n := str(names[bo[i * per + k]])
						if not n.contains(" %s " % sd): continue
						if n.contains("UpperArm"): wu += we[i * per + k]
						elif n.contains("Forearm") or n.contains("Hand") or n.contains("Finger"): wf += we[i * per + k]
					if wu + wf < 0.6: continue
					if wf >= wu: fore.append([s, i])
					else: upper.append([s, i])
			var cuff := wrist_r + clear
			var at_elbow := minf(elbow_r, _ring_width(arrays, m, fore, elbow, wrist, 0.0, 0.2))
			var before := _ring_width(arrays, m, fore, elbow, wrist, 0.9, 1.1)
			var off := _ring_middle(arrays, m, fore, elbow, wrist, 0.9, 1.1)
			print("%s %s sleeve: at the wrist it was %.3f m wide and %.3f off the bone's line; taken in to %.3f at the elbow and %.3f at the wrist, round the bone" % [key, sd, before, off.length(), at_elbow, cuff])
			if inspect: continue
			# the upper arm: brought onto the bone's line by the elbow, and to the elbow's width
			_take_in(arrays, m, upper, shoulder, elbow, 0.25, 0.95, -1.0, at_elbow)
			# the forearm: round the bone all the way, narrowing to the cuff
			_take_in(arrays, m, fore, elbow, wrist, -1.0, -1.0, at_elbow, cuff)
	else:
		_level_hem(arrays, m, hem_share, inspect)
		# A shirt that ends at the waist hangs from the hips; it does not follow the thighs. The scan's hem was partly
		# skinned to them, a vertex here and there, and each of those was pulled down into a tooth when he stood.
		var pelvis := names.find("Bip01 Pelvis")
		if pelvis < 0: pelvis = names.find(&"Bip01 Pelvis")
		var bo: PackedInt32Array = arrays[0][Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arrays[0][Mesh.ARRAY_WEIGHTS]
		var moved := 0
		for i in bo.size():
			var n := str(names[bo[i]])
			if we[i] > 0.0 and pelvis >= 0 and (n.contains("Thigh") or n.contains("Calf") or n.contains("Foot")):
				bo[i] = pelvis; moved += 1
		arrays[0][Mesh.ARRAY_BONES] = bo
		print("   %d holds on the legs' bones given to the hips" % moved)
	if inspect: quit(); return
	_round_the_neck(arrays, m, key, neck_clear, one)
	if not one: _sew_on(sewn, arrays, m)
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays[s], [], {}, m.surface_get_material(s), m.surface_get_name(s))
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	for k in m.get_meta_list(): out.set_meta(k, m.get_meta(k))
	ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
	print("saved ", path)
	quit()

## The cloth goes round the neck, not through it. Every garment here was made for the body's first neck; the head it
## wears now (scripts/mh_head.gd) has a thicker one, most of all at the nape, and that neck stood through the cloth:
## through the back of the Officer's collar by up to 27 mm, through the Soldier's tunic under his collar's notch. Here
## the garment is measured against the very skin it lies on, the new head's as the game places it and, under an open
## collar (a garment of one surface: the shirt), the base of the old neck that fills it (Character._neck_base):
##   - each vertex of cloth near the neck finds the skin nearest to it; if it lies under that skin, or less than
##     `clear` metres over it, it has to come out along the skin's own facing until it is `clear` over;
##   - the cloth round it comes too, less the further away it is (7 cm), so a collar keeps its shape and its layers
##     their order, and buttons and hooks stay on the cloth they are sewn to;
##   - the middles of the cloth's faces and of their edges are held to the same (a wide face can pass under the skin
##     between corners that are clear of it), by moving the face's corners;
##   - up to four times over, as moved cloth may come to lie over another part of the skin.
## The normals turn by as much as the cloth's surface turned.
func _round_the_neck(arrays: Array, m: ArrayMesh, key: String, clear: float, open_collar: bool) -> void:
	var MH = load("res://scripts/mh_head.gd")
	if not MH.has(key) or not ResourceLoader.exists("res://assets/chars/%s.fbx" % key): return
	var fbx: Node3D = load("res://assets/chars/%s.fbx" % key).instantiate(); root.add_child(fbx)
	var sk: Skeleton3D = fbx.get_node("Skeleton3D")
	var poses: Array = m.get_meta("bind_poses")
	# the new head, where the game puts it (Character._metahuman: its eyes on the body's)
	var hm: ArrayMesh = MH.mesh(key)
	var rest: Dictionary = hm.get_meta("keep_rest")
	var rot := Basis(Vector3.RIGHT, -PI / 2)
	var eyes: Vector3 = (rot * (rest["FACIAL_L_Eye"] as Transform3D).origin + rot * (rest["FACIAL_R_Eye"] as Transform3D).origin) * 0.5
	var body_eyes := (sk.get_bone_global_rest(sk.find_bone("Bip01 LEye")).origin + sk.get_bone_global_rest(sk.find_bone("Bip01 REye")).origin) * 0.5
	var place := Transform3D(rot, body_eyes - eyes)
	var top := sk.get_bone_global_rest(sk.find_bone("Bip01 Head")).origin.y + 0.04
	var skin_at := PackedVector3Array(); var skin_out := PackedVector3Array()
	var ha := hm.surface_get_arrays(0)
	var hv: PackedVector3Array = ha[Mesh.ARRAY_VERTEX]; var hn: PackedVector3Array = ha[Mesh.ARRAY_NORMAL]
	for i in hv.size():
		var p := place * hv[i]
		if p.y < top: skin_at.append(p); skin_out.append((rot * hn[i]).normalized())
	var of_head := skin_at.size()
	if open_collar:
		# the base of the old neck, as Character._neck_base shows it: what the neck's and the chest's bones carry
		var src: MeshInstance3D = null
		for c in sk.get_children(): if c is MeshInstance3D: src = c
		for s in (src.mesh.get_surface_count() if src != null and src.skin != null else 0):
			var nm := (src.mesh.surface_get_material(s).resource_name if src.mesh.surface_get_material(s) else "").to_lower()
			if not nm.contains("head"): continue
			var arr := src.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bo.size() / vs.size()
			var to_rest := []; var head_bone := PackedByteArray()
			for i in src.skin.get_bind_count():
				var bn := str(src.skin.get_bind_name(i))
				var bi := sk.find_bone(bn) if bn != "" else src.skin.get_bind_bone(i)
				if bn == "": bn = sk.get_bone_name(bi)
				to_rest.append(sk.get_bone_global_rest(bi) * src.skin.get_bind_pose(i))
				head_bone.append(0 if (bn.contains("Neck") or bn.contains("Spine") or bn.contains("Clavicle") or bn.contains("Pelvis") or bn == "Bip01") else 1)
			for i in vs.size():
				var on_head := 0.0; var p := Vector3.ZERO; var n := Vector3.ZERO
				for k in per:
					var w := we[i * per + k]
					if w <= 0.0: continue
					var t: Transform3D = to_rest[bo[i * per + k]]
					p += (t * vs[i]) * w; n += (t.basis * ns[i]) * w
					if head_bone[bo[i * per + k]] == 1: on_head += w
				if on_head < 0.65: skin_at.append(p); skin_out.append(n.normalized())
	# the cloth near the neck, in the body's resting pose (a vertex an arm holds was fitted with the arm lowered)
	var to_rest_g := []
	for i in names.size():
		var bi := sk.find_bone(str(names[i]))
		to_rest_g.append(sk.get_bone_global_rest(bi) * (poses[i] as Transform3D) if bi >= 0 else Transform3D())
	var neck := sk.get_bone_global_rest(sk.find_bone("Bip01 Neck")).origin
	var who := []                                    # [surface, vertex]
	var at_rest := PackedVector3Array(); var back := []
	for s in arrays.size():
		var vs: PackedVector3Array = arrays[s][Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arrays[s][Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arrays[s][Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / vs.size()
		for i in vs.size():
			if vs[i].y < neck.y - 0.22 or absf(vs[i].x) > 0.27: continue
			var t := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
			for k in per:
				var w := we[i * per + k]
				if w <= 0.0: continue
				var tb: Transform3D = to_rest_g[bo[i * per + k]]
				t.basis.x += tb.basis.x * w; t.basis.y += tb.basis.y * w; t.basis.z += tb.basis.z * w; t.origin += tb.origin * w
			who.append([s, i]); at_rest.append(t * vs[i]); back.append(t.basis.inverse())
	var was := at_rest.duplicate()
	var total := 0; var deepest := 0.0
	# (the skin's points by where they are, to find the nearest quickly)
	var cells := {}
	for j in skin_at.size():
		var c := Vector3i((skin_at[j] / CELL).floor())
		if not cells.has(c): cells[c] = []
		(cells[c] as Array).append(j)
	# the cloth's faces near the neck: a wide face can pass under the skin between corners that are clear of it
	var index_of := {}
	for c in who.size(): index_of[who[c]] = c
	var faces := PackedInt32Array()
	for s in arrays.size():
		var ix: PackedInt32Array = arrays[s][Mesh.ARRAY_INDEX]
		for t in range(0, ix.size(), 3):
			var fa: int = index_of.get([s, ix[t]], -1); var fb: int = index_of.get([s, ix[t + 1]], -1); var fc: int = index_of.get([s, ix[t + 2]], -1)
			if fa >= 0 and fb >= 0 and fc >= 0 and at_rest[fa].y > neck.y - 0.1:
				faces.append(fa); faces.append(fb); faces.append(fc)
	for pass_ in 4:
		var need := PackedVector3Array(); need.resize(at_rest.size())
		var needy := PackedInt32Array()
		for i in at_rest.size():
			var bj := _nearest(at_rest[i], skin_at, cells)
			if bj < 0: continue
			var off := at_rest[i] - skin_at[bj]
			var over := off.dot(skin_out[bj])
			if over >= clear or (off - skin_out[bj] * over).length() > 0.014: continue      # (clear of it, or off its edge)
			need[i] = skin_out[bj] * (clear - over); needy.append(i)
			if pass_ == 0:
				total += 1; deepest = minf(deepest, over)
		for t in range(0, faces.size(), 3):
			for share in [Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.34, 0.33, 0.33)]:
				var p: Vector3 = at_rest[faces[t]] * share.x + at_rest[faces[t + 1]] * share.y + at_rest[faces[t + 2]] * share.z
				var bj := _nearest(p, skin_at, cells)
				if bj < 0: continue
				var off := p - skin_at[bj]
				var over := off.dot(skin_out[bj])
				if over >= clear * 0.5 or (off - skin_out[bj] * over).length() > 0.014: continue
				var push: Vector3 = skin_out[bj] * (clear - over)
				for e in 3:
					var v := faces[t + e]
					if push.length_squared() > need[v].length_squared():
						if need[v] == Vector3.ZERO: needy.append(v)
						need[v] = push
		if needy.is_empty(): break
		const REACH := 0.07
		var asked := need.duplicate()
		for i in at_rest.size():
			var d_best: Vector3 = asked[i]; var l_best := d_best.length_squared()
			for k in needy:
				var d := at_rest[i].distance_to(at_rest[k])
				if d >= REACH: continue
				var f := 1.0 - smoothstep(0.0, REACH, d)
				var cand: Vector3 = asked[k] * f
				if cand.length_squared() > l_best: d_best = cand; l_best = cand.length_squared()
			need[i] = d_best
		for i in at_rest.size(): at_rest[i] += need[i]
	if total == 0:
		print("   neck: the cloth is clear of the skin all round"); fbx.free(); return
	# back into the garment, and its normals turned with the surface
	var before := _facing(arrays, {})
	var moved := {}
	for c in who.size():
		var d := at_rest[c] - was[c]
		if d.length_squared() < 1e-10: continue
		var s: int = who[c][0]; var i: int = who[c][1]
		var vs: PackedVector3Array = arrays[s][Mesh.ARRAY_VERTEX]
		vs[i] += (back[c] as Basis) * d
		arrays[s][Mesh.ARRAY_VERTEX] = vs
		moved[[s, i]] = true
	var after := _facing(arrays, {})
	for c in moved:
		var s: int = c[0]; var i: int = c[1]
		var ns: PackedVector3Array = arrays[s][Mesh.ARRAY_NORMAL]
		var turned: Quaternion = Quaternion(before[s][i] as Vector3, after[s][i] as Vector3) if (before[s][i] as Vector3).length_squared() > 0.5 and (after[s][i] as Vector3).length_squared() > 0.5 else Quaternion.IDENTITY
		ns[i] = (turned * ns[i]).normalized()
		arrays[s][Mesh.ARRAY_NORMAL] = ns
	print("   neck: %d vertices of cloth lay under the skin or within %.0f mm of it (the deepest %.0f mm under; skin measured at %d points of the new head%s); %d moved so the cloth goes round" % [total, clear * 1000.0, -deepest * 1000.0, of_head, (" and %d of the old neck's base" % (skin_at.size() - of_head)) if skin_at.size() > of_head else "", moved.size()])
	fbx.free()

# ---------- buttons, hooks and other small hard things sewn to the cloth ----------

## the pieces a surface is made of (vertices joined by triangles, taking vertices at one place as one):
## [{"v": PackedInt32Array of vertex indices, "mid": centre, "size": box size}]
func _pieces(arr: Array) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var id := {}; var of := PackedInt32Array(); of.resize(vs.size()); var n := 0
	for i in vs.size():
		var k := (vs[i] * 20000.0).round()
		if not id.has(k):
			id[k] = n; n += 1
		of[i] = id[k]
	var par := PackedInt32Array(); par.resize(n)
	for i in n: par[i] = i
	var root_of := func(a: int) -> int:
		while par[a] != a:
			par[a] = par[par[a]]; a = par[a]
		return a
	for t in range(0, ix.size(), 3):
		var a: int = root_of.call(of[ix[t]])
		par[root_of.call(of[ix[t + 1]])] = a; par[root_of.call(of[ix[t + 2]])] = a
	var by := {}
	for i in vs.size():
		var r: int = root_of.call(of[i])
		if not by.has(r): by[r] = PackedInt32Array()
		var l: PackedInt32Array = by[r]; l.append(i); by[r] = l
	var out := []
	for r in by:
		var lo := Vector3.ONE * 1e9; var hi := -lo; var mid := Vector3.ZERO
		for i in by[r]:
			lo = lo.min(vs[i]); hi = hi.max(vs[i]); mid += vs[i]
		out.append({"v": by[r], "mid": mid / (by[r] as PackedInt32Array).size(), "size": hi - lo})
	return out

func _cloth_surface(m: ArrayMesh) -> int:
	for s in m.get_surface_count():
		if m.surface_get_name(s).to_lower().contains("coat"): return s
	return 0

func _nearest_vertex(vs: PackedVector3Array, p: Vector3) -> int:
	var best := 1e18; var bi := -1
	for i in vs.size():
		var d := vs[i].distance_squared_to(p)
		if d < best: best = d; bi = i
	return bi

## The tunic's front buttons, made whole. Fitting the tunic to these bodies broke the ones nearest the collar: the
## Soldier's top two were swollen to twice their size, short of triangles, their stems in bits (from the path they
## read as a ragged black patch hanging under his collar), and one of the Officer's was in four fragments. Each
## button down the front that is not like the rest (the rest: the same count of vertices, about the same size) is
## taken out with its bits, and a copy of the whole button nearest to it is set in its place: turned the way the
## cloth faces there, at the same height over the cloth, and held by the bones that hold the cloth under it.
func _mend_buttons(arrays: Array, m: ArrayMesh) -> void:
	var cs := _cloth_surface(m)
	var cloth: PackedVector3Array = arrays[cs][Mesh.ARRAY_VERTEX]
	var facing: PackedVector3Array = _facing(arrays, {})[cs]
	for s in arrays.size():
		var nm := m.surface_get_name(s).to_lower()
		if s == cs or nm.contains("trousers") or not nm.contains("button"): continue
		var arr: Array = arrays[s]
		var pieces := _pieces(arr)
		# down the front: near the middle, in front of the chest, of a button's size
		var caps := []; var small := []
		for pc in pieces:
			var mid: Vector3 = pc.mid; var diag: float = (pc.size as Vector3).length()
			if absf(mid.x) > 0.07 or mid.z < 0.04 or diag > 0.08: continue
			if diag >= 0.025: caps.append(pc)
			else: small.append(pc)
		if caps.size() < 3: continue
		var counts := {}
		for pc in caps: counts[(pc.v as PackedInt32Array).size()] = counts.get((pc.v as PackedInt32Array).size(), 0) + 1
		var usual := 0
		for c in counts:
			if counts[c] > counts.get(usual, 0): usual = c
		var sizes := []
		for pc in caps:
			if (pc.v as PackedInt32Array).size() == usual: sizes.append((pc.size as Vector3).length())
		sizes.sort()
		var size_usual: float = sizes[sizes.size() / 2]
		var whole := []; var broken := []
		for pc in caps:
			if (pc.v as PackedInt32Array).size() == usual and absf((pc.size as Vector3).length() / size_usual - 1.0) < 0.2: whole.append(pc)
			else: broken.append(pc)
		if broken.is_empty() or whole.is_empty():
			print("   buttons: all %d down the front are whole" % caps.size()); continue
		var drop := {}                     # vertex -> true
		var add := []                      # [reference pieces, from point, to point, turn, cloth vertex to hold it]
		for pc in broken:
			for i in pc.v: drop[i] = true
			for sm in small:
				if (sm.mid as Vector3).distance_to(pc.mid) < 0.03:
					for i in sm.v: drop[i] = true
			# the whole button nearest to it, and its stem
			var ref: Dictionary = whole[0]
			for w in whole:
				if (w.mid as Vector3).distance_to(pc.mid) < (ref.mid as Vector3).distance_to(pc.mid): ref = w
			var parts := [ref]
			for sm in small:
				if (sm.mid as Vector3).distance_to(ref.mid) < 0.012: parts.append(sm)
			var jr := _nearest_vertex(cloth, ref.mid); var jt := _nearest_vertex(cloth, pc.mid)
			var nr := facing[jr]; var nt := facing[jt]
			if nr.z < 0.0: nr = -nr                 # (out of the chest)
			if nt.z < 0.0: nt = -nt
			var turn := Quaternion(nr, nt) if nr.length_squared() > 0.5 and nt.length_squared() > 0.5 else Quaternion.IDENTITY
			# how high the whole one's middle stands over its cloth; the new one stands as high over its own
			var up_r: float = ((ref.mid as Vector3) - cloth[jr]).dot(nr)
			var foot: Vector3 = (pc.mid as Vector3) - nt * ((pc.mid as Vector3) - cloth[jt]).dot(nt)
			add.append([parts, ref.mid, foot + nt * up_r, turn, jt])
		# out with the broken ones
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var count := vs.size()
		var to := PackedInt32Array(); to.resize(count); var kept := 0
		for i in count:
			to[i] = -1 if drop.has(i) else kept
			if not drop.has(i): kept += 1
		var each := {}
		for a in Mesh.ARRAY_MAX:
			if arr[a] == null or a == Mesh.ARRAY_INDEX: continue
			each[a] = int(arr[a].size() / count)
		var fresh := []; fresh.resize(Mesh.ARRAY_MAX)
		for a in each:
			var src = arr[a]; var dst = src.duplicate(); dst.resize(0)
			for i in count:
				if to[i] < 0: continue
				for e in each[a]: dst.append(src[i * each[a] + e])
			fresh[a] = dst
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]; var nix := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			if to[ix[t]] < 0 or to[ix[t + 1]] < 0 or to[ix[t + 2]] < 0: continue
			nix.append(to[ix[t]]); nix.append(to[ix[t + 1]]); nix.append(to[ix[t + 2]])
		# in with whole ones
		var cb: PackedInt32Array = arrays[cs][Mesh.ARRAY_BONES]; var cw: PackedFloat32Array = arrays[cs][Mesh.ARRAY_WEIGHTS]
		var cper := cb.size() / cloth.size()
		for job in add:
			var from: Vector3 = job[1]; var at_: Vector3 = job[2]; var turn: Quaternion = job[3]; var hold: int = job[4]
			var new_of := {}
			for part in job[0]:
				for i in part.v:
					new_of[i] = (fresh[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
					for a in each:
						for e in each[a]:
							var val = arr[a][i * each[a] + e]
							fresh[a].append(val)
					var k: int = new_of[i]
					fresh[Mesh.ARRAY_VERTEX][k] = at_ + turn * (vs[i] - from)
					if fresh[Mesh.ARRAY_NORMAL] != null: fresh[Mesh.ARRAY_NORMAL][k] = turn * (arr[Mesh.ARRAY_NORMAL][i] as Vector3)
					if fresh[Mesh.ARRAY_TANGENT] != null:
						var tg := turn * Vector3(arr[Mesh.ARRAY_TANGENT][i * 4], arr[Mesh.ARRAY_TANGENT][i * 4 + 1], arr[Mesh.ARRAY_TANGENT][i * 4 + 2])
						fresh[Mesh.ARRAY_TANGENT][k * 4] = tg.x; fresh[Mesh.ARRAY_TANGENT][k * 4 + 1] = tg.y; fresh[Mesh.ARRAY_TANGENT][k * 4 + 2] = tg.z
					if each.has(Mesh.ARRAY_BONES) and each[Mesh.ARRAY_BONES] == cper:
						for e in cper:
							fresh[Mesh.ARRAY_BONES][k * cper + e] = cb[hold * cper + e]; fresh[Mesh.ARRAY_WEIGHTS][k * cper + e] = cw[hold * cper + e]
			for t in range(0, ix.size(), 3):
				if new_of.has(ix[t]) and new_of.has(ix[t + 1]) and new_of.has(ix[t + 2]):
					nix.append(new_of[ix[t]]); nix.append(new_of[ix[t + 1]]); nix.append(new_of[ix[t + 2]])
		fresh[Mesh.ARRAY_INDEX] = nix
		arrays[s] = fresh
		print("   buttons: %d of the %d down the front were broken (not %d vertices, or not within a fifth of %.0f mm across); each replaced by a copy of the whole one nearest it" % [broken.size(), caps.size(), usual, size_usual * 1000.0])

## Small hard things keep their shape. Taking a sleeve in, or moving a collar out, moves each vertex of the cloth by
## itself, and a button's vertices with it: the Soldier's cuff buttons came out as spikes. So every small piece that
## is not cloth (a button, its stem, a hook: under 7 cm across) is put back as it was made (`was`: the garment
## before any cloth was moved) and carried whole with the cloth it is sewn to: with the cloth vertex that was nearest
## its middle, turned by as much as the cloth's surface turned there.
func _sew_on(was: Array, arrays: Array, m: ArrayMesh) -> void:
	var cs := _cloth_surface(m)
	var cloth0: PackedVector3Array = was[cs][Mesh.ARRAY_VERTEX]; var cloth1: PackedVector3Array = arrays[cs][Mesh.ARRAY_VERTEX]
	if cloth0.size() != cloth1.size(): return
	var f0: PackedVector3Array = _facing(was, {})[cs]; var f1: PackedVector3Array = _facing(arrays, {})[cs]
	var carried := 0
	for s in arrays.size():
		var nm := m.surface_get_name(s).to_lower()
		if s == cs or nm.contains("trousers"): continue
		var v0: PackedVector3Array = was[s][Mesh.ARRAY_VERTEX]; var v1: PackedVector3Array = arrays[s][Mesh.ARRAY_VERTEX]
		if v0.size() != v1.size(): continue
		var n0 = was[s][Mesh.ARRAY_NORMAL]; var n1 = arrays[s][Mesh.ARRAY_NORMAL]
		for pc in _pieces(was[s]):
			if (pc.size as Vector3).length() > 0.07: continue
			var moved := 0.0
			for i in pc.v: moved = maxf(moved, v0[i].distance_to(v1[i]))
			if moved < 0.0005: continue
			var j := _nearest_vertex(cloth0, pc.mid)
			var turn := Quaternion(f0[j], f1[j]) if f0[j].length_squared() > 0.5 and f1[j].length_squared() > 0.5 else Quaternion.IDENTITY
			for i in pc.v:
				v1[i] = cloth1[j] + turn * (v0[i] - cloth0[j])
				if n0 != null and n1 != null: n1[i] = turn * (n0[i] as Vector3)
			carried += 1
		arrays[s][Mesh.ARRAY_VERTEX] = v1
		if n1 != null: arrays[s][Mesh.ARRAY_NORMAL] = n1
	print("   sewn on: %d small pieces (buttons, stems, hooks) carried whole with the cloth under them" % carried)

const CELL := 0.04
## the skin's point nearest to p (-1: none within a cell's width)
func _nearest(p: Vector3, pts: PackedVector3Array, cells: Dictionary) -> int:
	var c := Vector3i((p / CELL).floor())
	var best := 1e9; var bj := -1
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var cell = cells.get(c + Vector3i(dx, dy, dz))
				if cell == null: continue
				for j: int in (cell as Array):
					var d := p.distance_squared_to(pts[j])
					if d < best: best = d; bj = j
	return bj

## which way the cloth's surface faces at each vertex: its triangles' normals, shared by vertices at one place
func _facing(arrays: Array, _unused: Dictionary) -> Array:
	var out := []
	for s in arrays.size():
		var vs: PackedVector3Array = arrays[s][Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = arrays[s][Mesh.ARRAY_INDEX]
		var by_place := {}
		for t in range(0, ix.size(), 3):
			var n := (vs[ix[t + 1]] - vs[ix[t]]).cross(vs[ix[t + 2]] - vs[ix[t]])
			for e in 3:
				var k := (vs[ix[t + e]] * 20000.0).round()
				by_place[k] = by_place.get(k, Vector3.ZERO) + n
		var f := PackedVector3Array(); f.resize(vs.size())
		for i in vs.size():
			var n: Vector3 = by_place.get((vs[i] * 20000.0).round(), Vector3.ZERO)
			f[i] = n.normalized() if n.length_squared() > 1e-16 else Vector3.ZERO
		out.append(f)
	return out

const RINGS := 20
## the rings of cloth along a bone from A to B (u from -0.1 to 1.15): for each, its middle (off the bone's line) and
## its width (what nine tenths of its cloth lies within, from that middle). Only the tunic's own cloth is measured.
func _rings(arrays: Array, m: ArrayMesh, members: Array, A: Vector3, B: Vector3) -> Array:
	var axis := (B - A).normalized(); var blen := A.distance_to(B)
	var mid := []; var wide := []; var count := []
	for i in RINGS:
		mid.append(Vector3.ZERO); wide.append([]); count.append(0)
	for c in members:
		if not m.surface_get_name(c[0]).to_lower().contains("coat"): continue
		var rel: Vector3 = (arrays[c[0]][Mesh.ARRAY_VERTEX] as PackedVector3Array)[c[1]] - A
		var u := rel.dot(axis) / blen
		var b := int(floor((u + 0.1) / 1.25 * RINGS))
		if b < 0 or b >= RINGS: continue
		mid[b] += rel - axis * rel.dot(axis); count[b] += 1
	for b in RINGS:
		if count[b] > 0: mid[b] /= count[b]
	for c in members:
		if not m.surface_get_name(c[0]).to_lower().contains("coat"): continue
		var rel: Vector3 = (arrays[c[0]][Mesh.ARRAY_VERTEX] as PackedVector3Array)[c[1]] - A
		var u := rel.dot(axis) / blen
		var b := int(floor((u + 0.1) / 1.25 * RINGS))
		if b < 0 or b >= RINGS: continue
		wide[b].append((rel - axis * rel.dot(axis) - (mid[b] as Vector3)).length())
	var ring := []
	for b in RINGS:
		var w: Array = wide[b]; w.sort()
		ring.append(w[int(w.size() * 0.9)] if w.size() > 3 else 0.0)
	# a ring with too little cloth to judge takes its neighbour's
	for b in RINGS:
		if count[b] <= 3:
			var nb := b
			while nb > 0 and count[nb] <= 3: nb -= 1
			if count[nb] <= 3:
				nb = b
				while nb < RINGS - 1 and count[nb] <= 3: nb += 1
			mid[b] = mid[nb]; ring[b] = ring[nb]
	return [mid, ring]

func _ring_width(arrays: Array, m: ArrayMesh, members: Array, A: Vector3, B: Vector3, from: float, to: float) -> float:
	var r := _rings(arrays, m, members, A, B)
	var tot := 0.0; var n := 0
	for b in RINGS:
		var u := -0.1 + (b + 0.5) * 1.25 / RINGS
		if u >= from and u <= to and r[1][b] > 0.0: tot += r[1][b]; n += 1
	return tot / maxf(n, 1)

func _ring_middle(arrays: Array, m: ArrayMesh, members: Array, A: Vector3, B: Vector3, from: float, to: float) -> Vector3:
	var r := _rings(arrays, m, members, A, B)
	var tot := Vector3.ZERO; var n := 0
	for b in RINGS:
		var u := -0.1 + (b + 0.5) * 1.25 / RINGS
		if u >= from and u <= to: tot += r[0][b]; n += 1
	return tot / maxf(n, 1)

## The cloth along the bone from A to B is brought to sit round the bone and to a width: wholly, or (c0 >= 0) from
## nothing at c0 of the way along to wholly at c1. Its width runs from w0 at A (as it is, if w0 < 0) to w1 at B.
func _take_in(arrays: Array, m: ArrayMesh, members: Array, A: Vector3, B: Vector3, c0: float, c1: float, w0: float, w1: float) -> void:
	var r := _rings(arrays, m, members, A, B)
	var mid: Array = r[0]; var ring: Array = r[1]
	var axis := (B - A).normalized(); var blen := A.distance_to(B)
	for c in members:
		var vs: PackedVector3Array = arrays[c[0]][Mesh.ARRAY_VERTEX]
		var rel: Vector3 = vs[c[1]] - A
		var u := rel.dot(axis) / blen
		# (cloth beyond the last ring goes with the last ring: left where it was, it drew a spike out of the cuff)
		var f := clampf((u + 0.1) / 1.25 * RINGS - 0.5, 0.0, RINGS - 1.0)
		var b0 := clampi(int(floor(f)), 0, RINGS - 1); var b1 := clampi(b0 + 1, 0, RINGS - 1)
		var k := clampf(f - b0, 0.0, 1.0)
		var centre: Vector3 = (mid[b0] as Vector3).lerp(mid[b1], k)
		var width: float = lerpf(ring[b0], ring[b1], k)
		var along := clampf(u, 0.0, 1.0); along = along * along * (3.0 - 2.0 * along)
		var t := 1.0
		if c0 >= 0.0:
			t = clampf((u - c0) / (c1 - c0), 0.0, 1.0); t = t * t * (3.0 - 2.0 * t)
		var want := lerpf(w0 if w0 >= 0.0 else width, w1, along)
		var scale := clampf(want / maxf(width, 0.001), 0.5, 1.6)
		scale = lerpf(1.0, scale, t if c0 >= 0.0 else 1.0)
		var rad := rel - axis * rel.dot(axis)
		vs[c[1]] = A + axis * (u * blen) + centre * (1.0 - t) + (rad - centre) * scale
		arrays[c[0]][Mesh.ARRAY_VERTEX] = vs

## the shirt's lower edge cut level, and each sleeve's opening cut flat
func _level_hem(arrays: Array, m: ArrayMesh, share: float, inspect: bool) -> void:
	var arr: Array = arrays[0]
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bo.size() / vs.size()
	var hip: float = ((at["Bip01 L Thigh"] as Vector3).y + (at["Bip01 R Thigh"] as Vector3).y) * 0.5
	# its open edges: edges that only one triangle has
	var place := {}; var pid := PackedInt32Array(); pid.resize(vs.size())
	for i in vs.size():
		var k := Vector3i((vs[i] * 20000.0).round())
		if not place.has(k): place[k] = place.size()
		pid[i] = place[k]
	var edges := {}
	for t in range(0, ix.size(), 3):
		for e in 3:
			var a := pid[ix[t + e]]; var b := pid[ix[t + (e + 1) % 3]]
			var k := Vector2i(mini(a, b), maxi(a, b))
			edges[k] = edges.get(k, 0) + 1
	var of_place := {}
	for i in vs.size(): of_place[pid[i]] = i
	var open := {}                                   # a vertex on an open edge
	for k in edges:
		if edges[k] == 1:
			open[of_place[k.x]] = true; open[of_place[k.y]] = true
	# how much of each vertex is an arm's
	var arm := {"L": PackedFloat32Array(), "R": PackedFloat32Array()}
	for sd in ["L", "R"]:
		arm[sd].resize(vs.size())
		for i in vs.size():
			for k in per:
				var n := str(names[bo[i * per + k]])
				if n.contains(" %s " % sd) and (n.contains("UpperArm") or n.contains("Forearm")): arm[sd][i] += we[i * per + k]
	# 1. the hem: level, at the height that `share` of its edge already reaches
	var heights := []
	for i in open:
		if vs[i].y < hip + 0.22 and arm.L[i] + arm.R[i] < 0.1: heights.append(vs[i].y)
	heights.sort()
	if heights.size() >= 10:
		var cut: float = heights[int((heights.size() - 1) * share)]
		print("   hem: its edge runs from %.3f to %.3f high; cut level at %.3f (hips at %.3f)" % [heights[0], heights[heights.size() - 1], cut, hip])
		if not inspect:
			arrays[0] = _cut(arrays[0], func(v: Vector3) -> float: return v.y - cut, func(v: Vector3) -> bool: return v.y < hip + 0.25)
	# 2. the sleeves: each opening cut flat. The flat is the one the opening's own edge lies nearest to; it is set
	# back toward the shoulder until `share` of the edge is beyond it, so the teeth go and the cloth between stays.
	for sd in ["L", "R"]:
		arr = arrays[0]; vs = arr[Mesh.ARRAY_VERTEX]
		var shoulder: Vector3 = at["Bip01 %s UpperArm" % sd]; var elbow: Vector3 = at["Bip01 %s Forearm" % sd]
		var down := (elbow - shoulder).normalized()
		var rim := []
		# (found again by place: the hem's cut has renumbered the vertices)
		var bo2: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we2: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]; var ix2: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var place2 := {}; var pid2 := PackedInt32Array(); pid2.resize(vs.size())
		for i in vs.size():
			var k := Vector3i((vs[i] * 20000.0).round())
			if not place2.has(k): place2[k] = place2.size()
			pid2[i] = place2[k]
		var edges2 := {}
		for t in range(0, ix2.size(), 3):
			for e in 3:
				var a := pid2[ix2[t + e]]; var b := pid2[ix2[t + (e + 1) % 3]]
				var k := Vector2i(mini(a, b), maxi(a, b))
				edges2[k] = edges2.get(k, 0) + 1
		var on_edge := {}
		for k in edges2:
			if edges2[k] == 1:
				on_edge[k.x] = true; on_edge[k.y] = true
		var arm2 := PackedFloat32Array(); arm2.resize(vs.size())
		for i in vs.size():
			for k in per:
				var n := str(names[bo2[i * per + k]])
				if n.contains(" %s " % sd) and (n.contains("UpperArm") or n.contains("Forearm")): arm2[i] += we2[i * per + k]
			if on_edge.has(pid2[i]) and arm2[i] > 0.45 and (vs[i] - shoulder).dot(down) > 0.05: rim.append(vs[i])
		if rim.size() < 12:
			print("   %s sleeve: no opening found" % sd); continue
		var mid := Vector3.ZERO
		for v in rim: mid += v
		mid /= rim.size()
		# the flat the rim lies nearest to: its normal is the direction the rim varies least in (found by trying)
		var normal := down; var best := 1e18
		for i in 400:
			var tryn := (down + Vector3(sin(i * 2.399) * cos(i * 0.731), sin(i * 0.731), cos(i * 2.399) * cos(i * 0.731)) * (0.9 * (i % 20) / 20.0)).normalized()
			var spread := 0.0
			for v in rim: spread += pow((v - mid).dot(tryn), 2.0)
			if spread < best: best = spread; normal = tryn
		var ds := []
		for v in rim: ds.append((v - mid).dot(normal))
		ds.sort()
		var back: float = ds[int((ds.size() - 1) * (1.0 - share))]
		print("   %s sleeve: its opening's edge lies %.3f m either side of a flat" % [sd, (ds[ds.size() - 1] - ds[0]) * 0.5])
		if inspect: continue
		if (ds[ds.size() - 1] - ds[0]) > 0.012:
			var cut_at := mid + normal * back
			arrays[0] = _cut(arrays[0], func(v: Vector3) -> float: return -(v - cut_at).dot(normal),
				func(v: Vector3) -> bool: return (v - shoulder).dot(down) > 0.03 and (v - mid).length() < 0.2)
			continue
		# The opening itself is clean. What looks torn is under the arm: the same edge leaves the flat there and runs
		# up toward the armpit and back, a notch where the seam under the sleeve should be (the scanner saw nothing
		# there). It is closed with a gusset: the notch's two sides are sewn to each other, from its point outward.
		var next := {}                              # place -> the places it shares an open edge with
		for k in edges2:
			if edges2[k] != 1: continue
			if not next.has(k.x): next[k.x] = []
			if not next.has(k.y): next[k.y] = []
			next[k.x].append(k.y); next[k.y].append(k.x)
		var vert_of := {}
		for i in vs.size():
			if not vert_of.has(pid2[i]) or arm2[i] > arm2[vert_of[pid2[i]]]: vert_of[pid2[i]] = i
		# walk the edge's loop from a place on the rim
		var start := -1
		for i in vs.size():
			if on_edge.has(pid2[i]) and arm2[i] > 0.45 and (vs[i] - shoulder).dot(down) > 0.05: start = pid2[i]; break
		var loop := [start]; var prev := -1; var cur := start
		while loop.size() < 4000:
			var nx := -1
			for q in next.get(cur, []):
				if q != prev: nx = q; break
			if nx < 0 or nx == start: break
			loop.append(nx); prev = cur; cur = nx
		# the notch: the longest run of the loop that lies behind the flat
		var depth := []
		for q in loop: depth.append((vs[vert_of[q]] - mid).dot(normal))
		var best_from := -1; var best_len := 0; var n_loop := loop.size()
		var i0 := 0
		while i0 < n_loop:
			if depth[i0] < -0.008:
				var j := i0
				while j + 1 < n_loop * 2 and depth[(j + 1) % n_loop] < -0.008 and j - i0 < n_loop: j += 1
				if j - i0 + 1 > best_len: best_len = j - i0 + 1; best_from = i0
				i0 = j + 1
			else: i0 += 1
		if best_len < 3:
			print("      no notch under it"); continue
		var run := []
		for k in range(-1, best_len + 1): run.append(loop[(best_from + k + n_loop) % n_loop])
		var apex := 0
		for k in run.size():
			if (vs[vert_of[run[k]]] - mid).dot(normal) < (vs[vert_of[run[apex]]] - mid).dot(normal): apex = k
		var left := []; var right := []                # from the notch's point out to the flat, either side
		for k in range(apex, -1, -1): left.append(vert_of[run[k]])
		for k in range(apex, run.size()): right.append(vert_of[run[k]])
		var ix_out: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var li := 0; var ri := 0; var sewn := 0
		while li < left.size() - 1 or ri < right.size() - 1:
			# take the next step on whichever side is behind (by how far along it is)
			var lf := float(li) / maxf(left.size() - 1, 1); var rf := float(ri) / maxf(right.size() - 1, 1)
			if ri >= right.size() - 1 or (li < left.size() - 1 and lf <= rf):
				if left[li] != right[ri]:
					ix_out.append(left[li]); ix_out.append(right[ri]); ix_out.append(left[li + 1]); sewn += 1
				li += 1
			else:
				if left[li] != right[ri]:
					ix_out.append(left[li]); ix_out.append(right[ri]); ix_out.append(right[ri + 1]); sewn += 1
				elif li < left.size() - 1 or ri < right.size() - 1: pass
				ri += 1
		arr[Mesh.ARRAY_INDEX] = ix_out
		arrays[0] = arr
		print("      the notch under it: %d places of edge, %.3f m deep; closed with %d triangles" % [best_len, -(vs[vert_of[run[apex]]] - mid).dot(normal), sewn])

## What lies beyond a boundary is cut away: `keep` says how far a point is on the side that stays (below zero: it
## goes), `near` whether a point is in the part of the garment the cut is for (the rest is left as it is).
func _cut(arr: Array, keep: Callable, near: Callable) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var out := []; out.resize(Mesh.ARRAY_MAX)
	var kinds := []
	for a in Mesh.ARRAY_MAX:
		if arr[a] == null or a == Mesh.ARRAY_INDEX: continue
		kinds.append(a); out[a] = arr[a].duplicate()
	var per: int = (arr[Mesh.ARRAY_BONES] as PackedInt32Array).size() / vs.size()
	var side := PackedFloat32Array(); side.resize(vs.size())
	for i in vs.size(): side[i] = float(keep.call(vs[i])) if near.call(vs[i]) else 1.0
	var new_ix := PackedInt32Array()
	var made := {}                 # (a, b) -> the vertex made where edge a-b crosses the cut
	var cross := func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if made.has(key): return made[key]
		var k: float = side[a] / (side[a] - side[b])
		var id: int = (out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for kind in kinds:
			if kind == Mesh.ARRAY_BONES or kind == Mesh.ARRAY_WEIGHTS: continue
			var each: int = arr[kind].size() / vs.size()
			for e in each: out[kind].append(lerp(arr[kind][a * each + e], arr[kind][b * each + e], k))
		# skin weights: both ends', in proportion, the heaviest kept
		var w := {}
		for e in per:
			w[arr[Mesh.ARRAY_BONES][a * per + e]] = w.get(arr[Mesh.ARRAY_BONES][a * per + e], 0.0) + arr[Mesh.ARRAY_WEIGHTS][a * per + e] * (1.0 - k)
			w[arr[Mesh.ARRAY_BONES][b * per + e]] = w.get(arr[Mesh.ARRAY_BONES][b * per + e], 0.0) + arr[Mesh.ARRAY_WEIGHTS][b * per + e] * k
		var ks := w.keys(); ks.sort_custom(func(p, q): return w[p] > w[q])
		var tot := 0.0
		for e in mini(per, ks.size()): tot += w[ks[e]]
		for e in per:
			out[Mesh.ARRAY_BONES].append(ks[e] if e < ks.size() else 0)
			out[Mesh.ARRAY_WEIGHTS].append((w[ks[e]] / tot) if e < ks.size() and tot > 0.0 else 0.0)
		made[key] = id
		return id
	var dropped := 0; var cut_n := 0
	for t in range(0, ix.size(), 3):
		var tri := [ix[t], ix[t + 1], ix[t + 2]]
		var above := [side[tri[0]] >= 0.0, side[tri[1]] >= 0.0, side[tri[2]] >= 0.0]
		var n := int(above[0]) + int(above[1]) + int(above[2])
		if n == 3:
			for v in tri: new_ix.append(v)
		elif n == 0: dropped += 1
		else:
			cut_n += 1
			var poly := []
			for e in 3:
				var a: int = tri[e]; var b: int = tri[(e + 1) % 3]
				if above[e]: poly.append(a)
				if above[e] != above[(e + 1) % 3]: poly.append(cross.call(a, b))
			for e in range(1, poly.size() - 1):
				new_ix.append(poly[0]); new_ix.append(poly[e]); new_ix.append(poly[e + 1])
	out[Mesh.ARRAY_INDEX] = new_ix
	print("      %d triangles beyond the cut dropped, %d cut through" % [dropped, cut_n])
	return out
