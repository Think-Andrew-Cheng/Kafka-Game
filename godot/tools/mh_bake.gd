extends SceneTree
## Bakes a MetaHuman face for Godot: Godot --headless --path . -s tools/mh_bake.gd -- --key=officer
## Unreal evaluated its face rig for each of the 52 ARKit shapes (frame i of arkit_baked.fbx = pose i, at i/24 s).
## Here each frame's joint pose is skinned onto the face mesh and stored as a blendshape. The facial joints are then
## dropped: every vertex's weights collapse onto the few neck and head joints the Rocketbox skeleton also has.

var SRC := "res://assets/metahuman/officer/"
var OUT := ""
const POSES := ["Default", "EyeBlinkLeft", "EyeLookDownLeft", "EyeLookInLeft", "EyeLookOutLeft", "EyeLookUpLeft", "EyeSquintLeft", "EyeWideLeft",
	"EyeBlinkRight", "EyeLookDownRight", "EyeLookInRight", "EyeLookOutRight", "EyeLookUpRight", "EyeSquintRight", "EyeWideRight", "JawForward",
	"JawLeft", "JawRight", "JawOpen", "MouthFunnel", "MouthPucker", "MouthLeft", "MouthRight", "MouthSmileLeft", "MouthSmileRight",
	"MouthFrownLeft", "MouthFrownRight", "MouthDimpleLeft", "MouthDimpleRight", "MouthStretchLeft", "MouthStretchRight", "MouthRollLower",
	"MouthRollUpper", "MouthShrugLower", "MouthShrugUpper", "MouthPressLeft", "MouthPressRight", "MouthLowerDownLeft", "MouthLowerDownRight",
	"MouthUpperUpLeft", "MouthUpperUpRight", "BrowDownLeft", "BrowDownRight", "BrowInnerUp", "BrowOuterUpLeft", "BrowOuterUpRight",
	"CheekPuff", "CheekSquintLeft", "CheekSquintRight", "NoseSneerLeft", "NoseSneerRight", "TongueOut"]
# visemes the Rocketbox heads had and the ARKit set lacks, mixed from ARKit shapes
const MIX := {"AA_VI_10_aa": {"JawOpen": 0.55, "MouthLowerDownLeft": 0.35, "MouthLowerDownRight": 0.35, "MouthStretchLeft": 0.15, "MouthStretchRight": 0.15},
	"AA_VI_13_O": {"JawOpen": 0.3, "MouthFunnel": 0.65, "MouthPucker": 0.3}}
# joints kept for skinning (the rest fold into their nearest kept ancestor)
const KEEP := ["spine_04", "spine_05", "clavicle_l", "clavicle_r", "neck_01", "neck_02", "head"]

var CARDS := []
var sk: Skeleton3D
var skin_b4: PackedInt32Array
var skin_w4: PackedFloat32Array
var skin: Skin
var bind_bone := PackedInt32Array()

func _init():
	var t0 := Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): SRC = "res://assets/metahuman/%s/" % a.substr(6)
	OUT = SRC + "face.res"
	for f in DirAccess.get_files_at(SRC + "cards"):
		if f.ends_with(".fbx") and FileAccess.file_exists(SRC + "cards/" + f.get_basename() + "_cards.png"): CARDS.append(f.get_basename())
	print("baking ", SRC, " cards ", CARDS)
	var face: Node = load(SRC + "fbx/face.fbx").instantiate()
	root.add_child(face)
	var mi: MeshInstance3D = face.find_children("*", "MeshInstance3D", true, false)[0]
	sk = mi.get_node(mi.skeleton)
	skin = mi.skin
	for b in skin.get_bind_count():
		var bn := skin.get_bind_name(b)
		bind_bone.append(sk.find_bone(bn) if bn != &"" else skin.get_bind_bone(b))
	var an: Node = load(SRC + "fbx/arkit_baked.fbx").instantiate()
	var ap: AnimationPlayer = an.find_children("*", "AnimationPlayer", true, false)[0]
	var a: Animation = ap.get_animation(ap.get_animation_list()[0])
	# tracks of facial joints only; RigLogic moves nothing else for these shapes
	var tracks := []
	for t in a.get_track_count():
		var bn := str(a.track_get_path(t).get_concatenated_subnames())
		var b := sk.find_bone(bn)
		if b < 0 or not bn.begins_with("FACIAL_"): continue
		tracks.append([t, a.track_get_type(t), b])
	print("tracks used ", tracks.size(), " of ", a.get_track_count(), "  anim len ", a.length)
	# sanity: frame 0 (neutral) should match the face mesh's own rest
	var jb := sk.find_bone("FACIAL_C_Jaw")
	for tr in tracks:
		if tr[2] == jb and tr[1] == Animation.TYPE_POSITION_3D:
			print("jaw rest ", sk.get_bone_rest(jb).origin, "  anim f0 ", a.position_track_interpolate(tr[0], 0.0), "  JawOpen ", a.position_track_interpolate(tr[0], 18.0 / 24.0))
		if tr[2] == jb and tr[1] == Animation.TYPE_ROTATION_3D:
			print("jaw rest rot ", sk.get_bone_rest(jb).basis.get_rotation_quaternion(), "  anim f0 ", a.rotation_track_interpolate(tr[0], 0.0), "  JawOpen ", a.rotation_track_interpolate(tr[0], 18.0 / 24.0))
	# folded weights: bind index -> KEEP index
	var keep_idx := {}
	for k in KEEP.size(): keep_idx[sk.find_bone(KEEP[k])] = k
	var fold := PackedInt32Array()
	for b in skin.get_bind_count():
		var j := bind_bone[b]
		while j >= 0 and not keep_idx.has(j): j = sk.get_bone_parent(j)
		fold.append(keep_idx.get(j, KEEP.find("head")))
	# pose each frame and skin
	var src := mi.mesh as ArrayMesh
	var surfs := []
	for s in src.get_surface_count():
		var mname: String = src.surface_get_material(s).resource_name if src.surface_get_material(s) else ""
		if mname.begins_with("M_Hide"): continue
		surfs.append([s, mname, src.surface_get_arrays(s), src.surface_get_format(s)])
	var poses := {}  # name -> Array per surf of [pos, nrm, tan]
	var neutral := []
	for p in POSES.size():
		var time := p / 24.0
		sk.reset_bone_poses()
		for tr in tracks:
			match tr[1]:
				Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(tr[2], a.position_track_interpolate(tr[0], time))
				Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(tr[2], a.rotation_track_interpolate(tr[0], time))
				Animation.TYPE_SCALE_3D: sk.set_bone_pose_scale(tr[2], a.scale_track_interpolate(tr[0], time))
		var g := _globals()
		if p == 18: print("jaw global after JawOpen pose ", g[jb].origin, " rest ", sk.get_bone_global_rest(jb).origin)
		var mats := []
		for b in skin.get_bind_count(): mats.append(g[bind_bone[b]] * skin.get_bind_pose(b))
		var res := []
		for su in surfs: res.append(_skin(su[2], su[3], mats))
		if p == 0: neutral = res
		else: poses[POSES[p]] = res
	print("posed in ", Time.get_ticks_msec() - t0, " ms")
	# the lower neck tapers inward (up to a quarter) so it sits inside collars and necklines instead of poking out
	var nk := sk.get_bone_global_rest(sk.find_bone("neck_01")).origin
	var taper := func(arr3: PackedVector3Array) -> PackedVector3Array:
		for v in arr3.size():
			var q := arr3[v]
			if q.z >= nk.z + 0.01: continue
			var t := clampf((nk.z + 0.01 - q.z) / 0.07, 0.0, 1.0)
			var k := 1.0 - 0.15 * t
			arr3[v] = Vector3(nk.x + (q.x - nk.x) * k, nk.y + (q.y - nk.y) * k, q.z)
		return arr3
	neutral[0][0] = taper.call(neutral[0][0])
	for pk in poses: poses[pk][0][0] = taper.call(poses[pk][0][0])
	# viseme mixes, as offsets from neutral
	for mk in MIX:
		var res := []
		for si in surfs.size():
			var pos: PackedVector3Array = neutral[si][0].duplicate(); var nrm: PackedVector3Array = neutral[si][1].duplicate()
			for pk in MIX[mk]:
				var w: float = MIX[mk][pk]
				var pp: PackedVector3Array = poses[pk][si][0]; var pn: PackedVector3Array = poses[pk][si][1]
				for v in pos.size():
					pos[v] += (pp[v] - neutral[si][0][v]) * w
					nrm[v] += (pn[v] - neutral[si][1][v]) * w
			for v in nrm.size(): nrm[v] = nrm[v].normalized()
			res.append([pos, nrm, neutral[si][2]])
		poses[mk] = res
	# AK_ names numbered like the Rocketbox heads, so the existing expression table finds them
	var ak := {"BrowDownLeft": 1, "BrowDownRight": 2, "BrowInnerUp": 3, "BrowOuterUpLeft": 4, "BrowOuterUpRight": 5, "CheekPuff": 6, "CheekSquintLeft": 7,
		"CheekSquintRight": 8, "EyeBlinkLeft": 9, "EyeBlinkRight": 10, "EyeLookDownLeft": 11, "EyeLookDownRight": 12, "EyeLookInLeft": 13,
		"EyeLookInRight": 14, "EyeLookOutLeft": 15, "EyeLookOutRight": 16, "EyeLookUpLeft": 17, "EyeLookUpRight": 18, "EyeSquintLeft": 19,
		"EyeSquintRight": 20, "EyeWideLeft": 21, "EyeWideRight": 22, "JawForward": 23, "JawLeft": 24, "JawOpen": 25, "JawRight": 26,
		"MouthClose": 27, "MouthDimpleLeft": 28, "MouthDimpleRight": 29, "MouthFrownLeft": 30, "MouthFrownRight": 31, "MouthFunnel": 32,
		"MouthLeft": 33, "MouthLowerDownLeft": 34, "MouthLowerDownRight": 35, "MouthPressLeft": 36, "MouthPressRight": 37, "MouthPucker": 38,
		"MouthRight": 39, "MouthRollLower": 40, "MouthRollUpper": 41, "MouthShrugLower": 42, "MouthShrugUpper": 43, "MouthSmileLeft": 44,
		"MouthSmileRight": 45, "MouthStretchLeft": 46, "MouthStretchRight": 47, "MouthUpperUpLeft": 48, "MouthUpperUpRight": 49,
		"NoseSneerLeft": 50, "NoseSneerRight": 51, "TongueOut": 52}
	var names := []
	for pk in poses:
		names.append(("AK_%02d_%s" % [ak[pk], pk]) if ak.has(pk) else pk)
	# an ImporterMesh, so Godot can build its levels of detail; converted to an ArrayMesh before saving
	var im := ImporterMesh.new()
	im.set_blend_shape_mode(Mesh.BLEND_SHAPE_MODE_NORMALIZED)
	for n in names: im.add_blend_shape(n)
	var max_d := {}
	for si in surfs.size():
		var arr: Array = surfs[si][2].duplicate()
		arr[Mesh.ARRAY_VERTEX] = neutral[si][0]
		arr[Mesh.ARRAY_NORMAL] = neutral[si][1]
		arr[Mesh.ARRAY_TANGENT] = neutral[si][2]
		_fold(arr, surfs[si][3], fold)
		if si == 0:
			_trim(arr)
			skin_b4 = arr[Mesh.ARRAY_BONES]; skin_w4 = arr[Mesh.ARRAY_WEIGHTS]
		var bs := []
		for pk in poses:
			var b := []; b.resize(Mesh.ARRAY_MAX)
			b[Mesh.ARRAY_VERTEX] = poses[pk][si][0]; b[Mesh.ARRAY_NORMAL] = poses[pk][si][1]; b[Mesh.ARRAY_TANGENT] = poses[pk][si][2]
			bs.append(b)
			var m := 0.0
			for v in poses[pk][si][0].size(): m = maxf(m, (poses[pk][si][0][v] - neutral[si][0][v]).length())
			max_d[pk] = maxf(max_d.get(pk, 0.0), m)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, bs, {}, null, surfs[si][1])
	# hair cards: each vertex rides the nearest skin vertex, through every shape and the skinning
	var sv: PackedVector3Array = neutral[0][0]
	var grid := {}
	for v in sv.size():
		var c := Vector3i((sv[v] / 0.01).floor())
		if not grid.has(c): grid[c] = PackedInt32Array()
		grid[c].append(v)
	for g in CARDS:
		var cs: Node = load(SRC + "cards/" + g + ".fbx").instantiate()
		var cm: Mesh = (cs.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		var ca := cm.surface_get_arrays(0)
		var cv: PackedVector3Array = ca[Mesh.ARRAY_VERTEX]
		var near := PackedInt32Array(); near.resize(cv.size())
		for v in cv.size():
			var c := Vector3i((cv[v] / 0.01).floor())
			var best := -1; var bd := 1e9; var r := 1
			while best < 0 and r < 12:
				for x in range(-r, r + 1):
					for y in range(-r, r + 1):
						for z in range(-r, r + 1):
							var cell = grid.get(c + Vector3i(x, y, z))
							if cell == null: continue
							for i in cell:
								var d := sv[i].distance_squared_to(cv[v])
								if d < bd: bd = d; best = i
				r += 2
			near[v] = best
		var b4 := PackedInt32Array(); b4.resize(cv.size() * 4)
		var w4 := PackedFloat32Array(); w4.resize(cv.size() * 4)
		for v in cv.size():
			for k in 4: b4[v * 4 + k] = skin_b4[near[v] * 4 + k]; w4[v * 4 + k] = skin_w4[near[v] * 4 + k]
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]: arr[k] = ca[k]
		arr[Mesh.ARRAY_BONES] = b4; arr[Mesh.ARRAY_WEIGHTS] = w4
		var bs := []
		for pk in poses:
			var pp: PackedVector3Array = poses[pk][0][0]
			var pos := cv.duplicate()
			for v in cv.size(): pos[v] += pp[near[v]] - sv[near[v]]
			var b := []; b.resize(Mesh.ARRAY_MAX)
			b[Mesh.ARRAY_VERTEX] = pos; b[Mesh.ARRAY_NORMAL] = ca[Mesh.ARRAY_NORMAL]; b[Mesh.ARRAY_TANGENT] = ca[Mesh.ARRAY_TANGENT]
			bs.append(b)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, bs, {}, null, "cards_" + g)
		print("cards ", g, " verts ", cv.size())
		cs.free()
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	var lods := []
	for si in im.get_surface_count(): lods.append(im.get_surface_lod_count(si))
	print("lods per surface ", lods)
	out.set_meta("keep_bones", KEEP)
	var rest := {}
	sk.reset_bone_poses(); sk.force_update_all_bone_transforms()
	for k in KEEP + ["FACIAL_L_Eye", "FACIAL_R_Eye"]: rest[k] = sk.get_bone_global_rest(sk.find_bone(k))
	print("rest ", rest)
	out.set_meta("keep_rest", rest)
	out.set_meta("skeleton_xform", (sk.get_parent() as Node3D).transform)
	var e := ResourceSaver.save(out, OUT, ResourceSaver.FLAG_COMPRESS)
	print("saved ", OUT, " err=", e, " surfaces ", out.get_surface_count(), " shapes ", out.get_blend_shape_count(), " in ", Time.get_ticks_msec() - t0, " ms")
	var md := []
	for pk in max_d: md.append("%s %.1fmm" % [pk, max_d[pk] * 1000.0])
	print("max displacement: ", ", ".join(md))
	face.free(); an.free()
	quit()

# global joint poses from the local ones (the skeleton does not refresh them outside a running frame)
func _globals() -> Array:
	var n := sk.get_bone_count()
	var g := []; g.resize(n)
	var done := PackedByteArray(); done.resize(n)
	for b in n: _glob(b, g, done)
	return g

func _glob(b: int, g: Array, done: PackedByteArray) -> Transform3D:
	if done[b]: return g[b]
	var local := Transform3D(Basis(sk.get_bone_pose_rotation(b)).scaled(sk.get_bone_pose_scale(b)), sk.get_bone_pose_position(b))
	var par := sk.get_bone_parent(b)
	g[b] = (_glob(par, g, done) * local) if par >= 0 else local
	done[b] = 1
	return g[b]

func _skin(arr: Array, fmt: int, mats: Array) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ts: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var nb := 8 if fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
	var n := vs.size()
	var po := PackedVector3Array(); po.resize(n)
	var no := PackedVector3Array(); no.resize(n)
	var to := PackedFloat32Array(); to.resize(ts.size())
	for v in n:
		var p := Vector3.ZERO; var nn := Vector3.ZERO; var tt := Vector3.ZERO
		var tv := Vector3(ts[v * 4], ts[v * 4 + 1], ts[v * 4 + 2]) if ts.size() > 0 else Vector3.ZERO
		for k in nb:
			var w := we[v * nb + k]
			if w <= 0.0: continue
			var m: Transform3D = mats[bo[v * nb + k]]
			p += (m * vs[v]) * w
			nn += (m.basis * ns[v]) * w
			tt += (m.basis * tv) * w
		po[v] = p; no[v] = nn.normalized()
		if ts.size() > 0:
			tt = tt.normalized()
			to[v * 4] = tt.x; to[v * 4 + 1] = tt.y; to[v * 4 + 2] = tt.z; to[v * 4 + 3] = ts[v * 4 + 3]
	return [po, no, to if ts.size() > 0 else null]

# drop the chest and shoulders: triangles entirely below the collar line, which the uniform covers
var CUT_Z := 1.505
func _trim(arr: Array) -> void:
	# keep the whole neck, down to where collars and necklines cover it (cutting at the top of the neck left a gap)
	CUT_Z = sk.get_bone_global_rest(sk.find_bone("neck_01")).origin.z - 0.05
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	# below the jaw keep only a column round the neck: the shoulders and trapezius poked out beside the collar
	var nk := sk.get_bone_global_rest(sk.find_bone("neck_01")).origin
	var outside := func(q: Vector3) -> bool:
		return q.z < nk.z + 0.03 and Vector2(q.x - nk.x, (q.y - nk.y) * 0.85).length() > 0.062
	for t in range(0, ix.size(), 3):
		if vs[ix[t]].z < CUT_Z and vs[ix[t + 1]].z < CUT_Z and vs[ix[t + 2]].z < CUT_Z: continue
		if outside.call(vs[ix[t]]) or outside.call(vs[ix[t + 1]]) or outside.call(vs[ix[t + 2]]): continue
		keep.append(ix[t]); keep.append(ix[t + 1]); keep.append(ix[t + 2])
	print("trim: kept ", keep.size() / 3, " of ", ix.size() / 3, " triangles")
	arr[Mesh.ARRAY_INDEX] = keep

func _fold(arr: Array, fmt: int, fold: PackedInt32Array) -> void:
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var nb := 8 if fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
	var n := bo.size() / nb
	var b4 := PackedInt32Array(); b4.resize(n * 4)
	var w4 := PackedFloat32Array(); w4.resize(n * 4)
	for v in n:
		var acc := {}
		for k in nb:
			var w := we[v * nb + k]
			if w > 0.0: acc[fold[bo[v * nb + k]]] = acc.get(fold[bo[v * nb + k]], 0.0) + w
		var ks := acc.keys()
		ks.sort_custom(func(x, y): return acc[x] > acc[y])
		var tot := 0.0
		for k in mini(4, ks.size()): tot += acc[ks[k]]
		for k in 4:
			b4[v * 4 + k] = ks[k] if k < ks.size() else 0
			w4[v * 4 + k] = (acc[ks[k]] / tot) if k < ks.size() else 0.0
	arr[Mesh.ARRAY_BONES] = b4
	arr[Mesh.ARRAY_WEIGHTS] = w4
