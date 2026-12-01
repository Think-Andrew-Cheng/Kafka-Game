extends SceneTree
## Fits a downloaded garment (a static scan or sculpt) onto a Rocketbox character so it animates with them.
##   Godot --headless --path . -s tools/garment_fit.gd -- --key=officer
## 1. the character's skeleton is posed to the garment's arm angle (searched), and its smoothed body skinned in that pose
## 2. the garment is scaled and moved onto the body (landmarks, then a few rounds of nearest-point matching)
## 3. anything inside the body is pushed out to a small margin
## 4. each garment vertex takes the skin weights of its nearest body vertices; bind poses are that posed skeleton
## 5. the garment is reduced to a game budget, and the body triangles it covers are dropped (hands, neck, feet remain)
## Output: assets/garments/<key>.res (garment, with bind names and poses in meta) and assets/chars/<key>_body_fit.res

const CFG := {
	"officer": {"src": "officer", "drop": ["coat_02"], "budget": 60000, "skirt": ["coat"], "cover": ["torso", "arms", "legs", "neck"], "tint": {"coat": Color(0.045, 0.055, 0.12), "trousers": Color(0.04, 0.05, 0.11)}},
	"soldier": {"src": "officer", "drop": ["coat_02"], "budget": 60000, "skirt": ["coat"], "cover": ["torso", "arms", "legs", "neck"], "tint": {"coat": Color(0.36, 0.31, 0.2), "trousers": Color(0.33, 0.29, 0.19)}},
	"condemned": {"src": "condemned", "drop": ["Object_3"], "budget": 25000, "cover": ["torso"], "skin": ["forearms", "upperarms"], "covered_only": true, "waist": true, "margin": 0.02, "sleeve_follow": true, "sleeve_dir": true},
	# (the townsmen's set is not in use: its shirt and waistcoat lie almost in the same surface, and fitted to a moving
	# body the shirt pricks through at the waist and armholes; the layer test below also eats holes in its full sleeves)
	"w1": {"src": "townsmen", "drop": [], "budget": 90000, "cover": ["torso", "arms", "legs"], "tint_all": Color(0.86, 0.8, 0.72)},
	"w2": {"src": "townsmen", "drop": [], "budget": 90000, "cover": ["torso", "arms", "legs"], "tint_all": Color(0.75, 0.75, 0.8)},
	"w3": {"src": "townsmen", "drop": [], "budget": 90000, "cover": ["torso", "arms", "legs"], "tint_all": Color(0.95, 0.88, 0.8)},
}

var key := "officer"
var cfg: Dictionary
var sk: Skeleton3D
var body_mi: MeshInstance3D
var skin: Skin
var bind_bone := PackedInt32Array()
var frames := 0
var garm: Node3D

func _init():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): key = a.substr(6)
	cfg = CFG[key]
	var m: Node3D = load("res://assets/chars/%s.fbx" % key).instantiate()
	root.add_child(m)
	sk = m.get_node("Skeleton3D")
	for c in sk.get_children():
		if c is MeshInstance3D: body_mi = c
	skin = body_mi.skin
	for b in skin.get_bind_count():
		var bn := skin.get_bind_name(b)
		bind_bone.append(sk.find_bone(bn) if bn != &"" else skin.get_bind_bone(b))
	garm = load("res://assets/garments/%s/scene.gltf" % cfg.src).instantiate()
	root.add_child(garm)

func _process(_d):
	frames += 1
	if frames == 2: _run(); quit()
	return false

# ---------------------------------------------------------------- skeleton and body

func _local(b: int) -> Transform3D:
	return Transform3D(Basis(sk.get_bone_pose_rotation(b)).scaled(sk.get_bone_pose_scale(b)), sk.get_bone_pose_position(b))

func _globals() -> Array:
	var g := []; g.resize(sk.get_bone_count())
	for b in sk.get_bone_count():   # Rocketbox bones are stored parents-first
		var p := sk.get_bone_parent(b)
		g[b] = (g[p] * _local(b)) if p >= 0 else _local(b)
	return g

## rest pose with both upper arms swung down (+) or up (-) by `deg` about the body's forward axis
func _pose(deg: float) -> Array:
	sk.reset_bone_poses()
	var g0 := _globals()
	for side in [["Bip01 L UpperArm", 1.0], ["Bip01 R UpperArm", -1.0]]:
		var b := sk.find_bone(side[0])
		var p := sk.get_bone_parent(b)
		var world_rot := Quaternion(Vector3(0, 0, 1), -deg_to_rad(deg) * side[1])
		var parent_rot: Quaternion = (g0[p] as Transform3D).basis.get_rotation_quaternion()
		var cur: Quaternion = (g0[b] as Transform3D).basis.get_rotation_quaternion()
		var want := world_rot * cur
		sk.set_bone_pose_rotation(b, parent_rot.inverse() * want)
	return _globals()

func _skin_body(g: Array, arr: Array) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var nb := bo.size() / vs.size()
	var mats := []
	for b in skin.get_bind_count(): mats.append((g[bind_bone[b]] as Transform3D) * skin.get_bind_pose(b))
	var po := PackedVector3Array(); po.resize(vs.size())
	var no := PackedVector3Array(); no.resize(vs.size())
	for v in vs.size():
		var p := Vector3.ZERO; var n := Vector3.ZERO
		for k in nb:
			var w := we[v * nb + k]
			if w <= 0.0: continue
			var m: Transform3D = mats[bo[v * nb + k]]
			p += (m * vs[v]) * w; n += (m.basis * ns[v]) * w
		po[v] = p; no[v] = n.normalized()
	# the skeleton sits under the model root, which may carry the FBX's axis/scale fix
	var x: Transform3D = sk.global_transform
	for v in po.size(): po[v] = x * po[v]; no[v] = (x.basis * no[v]).normalized()
	return [po, no]

# ---------------------------------------------------------------- spatial grid

class Grid:
	var cell := 0.03
	var map := {}
	var pts: PackedVector3Array
	func _init(p: PackedVector3Array, c := 0.03):
		pts = p; cell = c
		for i in p.size():
			var k := Vector3i((p[i] / cell).floor())
			if not map.has(k): map[k] = PackedInt32Array()
			map[k].append(i)
	func nearest(q: Vector3, kmax := 1, rmax := 6) -> Array:
		var c := Vector3i((q / cell).floor())
		var best := []   # [d2, idx]
		var r := 0
		while r <= rmax:
			for x in range(-r, r + 1):
				for y in range(-r, r + 1):
					for z in range(-r, r + 1):
						if maxi(maxi(absi(x), absi(y)), absi(z)) != r: continue
						var cellp = map.get(c + Vector3i(x, y, z))
						if cellp == null: continue
						for i in cellp:
							best.append([pts[i].distance_squared_to(q), i])
			if best.size() >= kmax and r >= 1: break
			r += 1
		best.sort_custom(func(a, b): return a[0] < b[0])
		return best.slice(0, kmax)

# ---------------------------------------------------------------- garment

func _garment_arrays() -> Array:
	# all kept surfaces, baked into world space (metres, Y up), with their materials
	var out := []
	for mi in garm.find_children("*", "MeshInstance3D", true, false):
		var skip := false
		for d in cfg.drop:
			if str(mi.name).contains(d): skip = true
		if skip: continue
		var x: Transform3D = mi.global_transform
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for v in vs.size(): vs[v] = x * vs[v]
			if ns: for v in ns.size(): ns[v] = (x.basis * ns[v]).normalized()
			arr[Mesh.ARRAY_VERTEX] = vs; arr[Mesh.ARRAY_NORMAL] = ns
			out.append({"arr": arr, "mat": mi.mesh.surface_get_material(s), "name": str(mi.name)})
	return out

func _bounds(parts: Array) -> AABB:
	# over the vertices the triangles still use (cut parts leave unused vertices behind)
	var a := AABB(); var first := true
	for p in parts:
		var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = p.arr[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 7):
			var v := vs[ix[i]]
			if first: a = AABB(v, Vector3.ZERO); first = false
			else: a = a.expand(v)
	return a

func _xform_parts(parts: Array, s: Vector3, t: Vector3) -> void:
	for p in parts:
		var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
		for v in vs.size(): vs[v] = vs[v] * s + t
		p.arr[Mesh.ARRAY_VERTEX] = vs

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var body_src: ArrayMesh = load("res://assets/chars/%s_body_smooth.res" % key)
	var barr := body_src.surface_get_arrays(0)
	var parts := _garment_arrays()
	var tris := 0
	for p in parts: tris += (p.arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print(key, ": garment ", parts.size(), " surfaces, ", tris, " triangles; bounds ", _bounds(parts))
	# units: scans come in metres, centimetres or millimetres
	var raw := _bounds(parts)
	var unit := 1.0 if raw.size.y < 3.0 else (0.01 if raw.size.y < 400.0 else 0.001)
	if unit != 1.0:
		_xform_parts(parts, Vector3.ONE * unit, Vector3.ZERO)
		print("units: scaled by ", unit, " -> ", _bounds(parts))
	if cfg.has("yaw"):
		var rb := Basis(Vector3.UP, cfg.yaw)
		var c := _bounds(parts).get_center()
		for p in parts:
			var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = p.arr[Mesh.ARRAY_NORMAL]
			for v in vs.size(): vs[v] = rb * (vs[v] - c) + c
			if ns: for v in ns.size(): ns[v] = rb * ns[v]
			p.arr[Mesh.ARRAY_VERTEX] = vs; p.arr[Mesh.ARRAY_NORMAL] = ns
	if cfg.has("cut_head"): _cut_head(parts, cfg.cut_head)
	# rough landmarks: garment top -> base of the skull, garment centred over the body
	sk.reset_bone_poses()
	var g := _globals()
	var neck: Vector3 = sk.global_transform * (g[sk.find_bone("Bip01 Neck")] as Transform3D).origin
	var head: Vector3 = sk.global_transform * (g[sk.find_bone("Bip01 Head")] as Transform3D).origin
	var foot: Vector3 = sk.global_transform * (g[sk.find_bone("Bip01 L Foot")] as Transform3D).origin
	var gb := _bounds(parts)
	var body0: Array = _skin_body(g, barr)
	var bb := AABB((body0[0] as PackedVector3Array)[0], Vector3.ZERO)
	for v in (body0[0] as PackedVector3Array): bb = bb.expand(v)
	# scale: the garment's height against the span it covers on the body (collar near the neck joint)
	var top_target := lerpf(neck.y, head.y, 0.55)
	# full-length garments reach the feet; shorter ones keep their own proportion of a 1.8 m wearer
	var bottom_target := foot.y if gb.size.y > 1.2 else top_target - gb.size.y * (bb.size.y / 1.8)
	var sc := (top_target - bottom_target) / gb.size.y
	var s := Vector3.ONE * sc
	_xform_parts(parts, s, Vector3.ZERO)
	gb = _bounds(parts)
	_xform_parts(parts, Vector3.ONE, Vector3(bb.get_center().x - gb.get_center().x, top_target - gb.end.y, bb.get_center().z - gb.get_center().z))
	# arm angle: try a range and keep the pose whose skinned body lies closest under the sleeves
	var best_deg := 0.0; var best_err := INF
	var sample := _sample(parts, 2500)
	for deg in range(-30, 80, 5):
		var gg := _pose(deg)
		var body: Array = _skin_body(gg, barr)
		var grid := Grid.new(body[0], 0.04)
		var err := 0.0
		for q in sample:
			var n := grid.nearest(q, 1, 4)
			err += sqrt(n[0][0]) if n.size() > 0 else 0.3
		err /= sample.size()
		if OS.get_cmdline_user_args().has("--verbose"): print("  arms ", deg, " deg down: mean distance ", snappedf(err * 100.0, 0.01), " cm")
		if err < best_err: best_err = err; best_deg = deg
	if cfg.get("sleeve_dir", false):
		# short sleeves give that search almost nothing to go on (it once hung the arms straight down under sleeves
		# that stand out at 35 degrees): measure the way the sleeves run, and swing the arms to that
		var want := 0.0; var have := 0.0; var sides := 0
		var g0 := _pose(0.0)
		for side in ["L", "R"]:
			var sj: Vector3 = sk.global_transform * (g0[sk.find_bone("Bip01 %s UpperArm" % side)] as Transform3D).origin
			var ej: Vector3 = sk.global_transform * (g0[sk.find_bone("Bip01 %s Forearm" % side)] as Transform3D).origin
			var sgn := signf(sj.x)
			var far := 0.0
			for p in parts:
				for v in (p.arr[Mesh.ARRAY_VERTEX] as PackedVector3Array): far = maxf(far, v.x * sgn)
			var hem := Vector3.ZERO; var hn := 0
			for p in parts:
				for v in (p.arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					if v.x * sgn > lerpf(absf(sj.x), far, 0.85): hem += v; hn += 1
			if hn < 5: continue
			hem /= hn
			var sd := (hem - sj).normalized(); var ad := (ej - sj).normalized()
			want += rad_to_deg(atan2(-sd.y, absf(sd.x))); have += rad_to_deg(atan2(-ad.y, absf(ad.x))); sides += 1
		if sides > 0:
			best_deg = clampf((want - have) / sides, -30.0, 75.0)
			print("sleeves run ", snappedf(want / sides, 0.1), " deg below level, the arms at rest ", snappedf(have / sides, 0.1), ": arms swung ", snappedf(best_deg, 0.1), " deg")
	print("arm offset ", best_deg, " deg, mean distance ", snappedf(best_err * 100.0, 0.1), " cm")
	var pose := _pose(best_deg)
	var body: Array = _skin_body(pose, barr)
	var grid := Grid.new(body[0], 0.03)
	# refine: a few rounds of translation (and a gentle per-axis scale) toward the body
	for it in 6:
		var smp := _sample(parts, 3000)
		var acc := Vector3.ZERO; var cnt := 0
		var c0 := Vector3.ZERO
		for q in smp: c0 += q
		c0 /= smp.size()
		var spread_g := Vector3.ZERO; var spread_b := Vector3.ZERO
		for q in smp:
			var n := grid.nearest(q, 1, 4)
			if n.is_empty(): continue
			var p: Vector3 = (body[0] as PackedVector3Array)[n[0][1]]
			var nrm: Vector3 = (body[1] as PackedVector3Array)[n[0][1]]
			# garments sit ~1.5 cm proud of the skin
			var target := p + nrm * 0.015
			acc += target - q; cnt += 1
			spread_g += (q - c0).abs(); spread_b += (target - c0).abs()
		var shift := acc / maxi(cnt, 1)
		var ss := Vector3(clampf(spread_b.x / maxf(spread_g.x, 1e-4), 0.92, 1.08), 1.0, clampf(spread_b.z / maxf(spread_g.z, 1e-4), 0.92, 1.08))
		ss = Vector3.ONE.lerp(ss, 0.5)
		for p in parts:
			var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
			for v in vs.size(): vs[v] = (vs[v] - c0) * ss + c0 + shift * 0.8
			p.arr[Mesh.ARRAY_VERTEX] = vs
		print("  fit round ", it, ": shift ", shift, " scale ", ss)
	# push out of the body, transfer weights
	var bbo: PackedInt32Array = barr[Mesh.ARRAY_BONES]
	var bwe: PackedFloat32Array = barr[Mesh.ARRAY_WEIGHTS]
	var bnb := bbo.size() / (body[0] as PackedVector3Array).size()
	var head_b := -1
	for b in skin.get_bind_count():
		if bind_bone[b] == sk.find_bone("Bip01 Head"): head_b = b
	var covered := PackedByteArray(); covered.resize((body[0] as PackedVector3Array).size())
	# push-out as a field over the body: each body vertex needs the clothing over it moved out by enough to clear
	# the innermost layer; every layer over that spot moves by the same amount, so layers never swap places
	var need := PackedFloat32Array(); need.resize((body[0] as PackedVector3Array).size())
	for p in parts:
		var vs0: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
		for v in vs0.size():
			var nn := grid.nearest(vs0[v], 1, 6)
			if nn.is_empty(): continue
			var i: int = nn[0][1]
			var dd := (vs0[v] - (body[0] as PackedVector3Array)[i]).dot((body[1] as PackedVector3Array)[i])
			need[i] = maxf(need[i], float(cfg.get("margin", 0.007)) - dd)
	var hand_binds := []
	for side in ["L", "R"]:
		var hb := -1; var fb := -1
		for b in skin.get_bind_count():
			if bind_bone[b] == sk.find_bone("Bip01 %s Hand" % side): hb = b
			if bind_bone[b] == sk.find_bone("Bip01 %s Forearm" % side): fb = b
		if hb >= 0 and fb >= 0: hand_binds.append([hb, fb])
		# fingers too
		for b in skin.get_bind_count():
			var bn := sk.get_bone_name(bind_bone[b])
			if bn.begins_with("Bip01 %s Finger" % side) and fb >= 0: hand_binds.append([b, fb])
	var pelvis_b := -1
	for b in skin.get_bind_count():
		if bind_bone[b] == sk.find_bone("Bip01 Pelvis"): pelvis_b = b
	# a short, loose sleeve stands off the arm, so its nearest skin is as often the shoulder or the ribs as the arm, and
	# it stayed out like a wing when the arm came down: past the shoulder joint it follows the upper arm alone
	var sleeves := []      # [upper arm bind, shoulder joint, direction down the arm]
	if cfg.get("sleeve_follow", false):
		for side in ["L", "R"]:
			var ub := -1
			for b in skin.get_bind_count():
				if bind_bone[b] == sk.find_bone("Bip01 %s UpperArm" % side): ub = b
			var sj: Vector3 = sk.global_transform * (pose[sk.find_bone("Bip01 %s UpperArm" % side)] as Transform3D).origin
			var ej: Vector3 = sk.global_transform * (pose[sk.find_bone("Bip01 %s Forearm" % side)] as Transform3D).origin
			if ub >= 0: sleeves.append([ub, sj, (ej - sj).normalized()])
	var hip_y: float = (sk.global_transform * (pose[sk.find_bone("Bip01 L Thigh")] as Transform3D).origin).y
	for p in parts:
		var is_skirt := false
		for sn in cfg.get("skirt", []):
			if str(p.name).contains(sn): is_skirt = true
		var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
		var b4 := PackedInt32Array(); b4.resize(vs.size() * 4)
		var w4 := PackedFloat32Array(); w4.resize(vs.size() * 4)
		for v in vs.size():
			var q := vs[v]
			var near := grid.nearest(q, 4, 6)
			if near.is_empty(): continue
			var p0: Vector3 = (body[0] as PackedVector3Array)[near[0][1]]
			var n0: Vector3 = (body[1] as PackedVector3Array)[near[0][1]]
			var push := 0.0; var pw := 0.0
			for e in near:
				var wd := 1.0 / (sqrt(e[0]) + 0.005)
				push += need[e[1]] * wd; pw += wd
			push /= maxf(pw, 1e-6)
			if push > 0.0: vs[v] = q + n0 * push
			for e in near:
				if e[0] < 0.05 * 0.05: covered[e[1]] = 1
			var acc := {}
			var tot := 0.0
			for e in near:
				var wd := 1.0 / (sqrt(e[0]) + 0.005)
				for k in bnb:
					var w := bwe[e[1] * bnb + k]
					if w > 0.0: acc[bbo[e[1] * bnb + k]] = acc.get(bbo[e[1] * bnb + k], 0.0) + w * wd
				tot += wd
			if p.get("head_only", false) or (head_b >= 0 and q.y > head.y + 0.02):
				acc = {head_b: 1.0}
			# coat skirts hang from the hips: below the hip joints, hand weight over from the thighs to the pelvis
			if is_skirt and pelvis_b >= 0 and q.y < hip_y:
				var k := clampf((hip_y - q.y) / 0.35, 0.0, 1.0) * 0.7
				var tot2 := 0.0
				for kk in acc: tot2 += acc[kk]
				for kk in acc.keys(): acc[kk] = acc[kk] / maxf(tot2, 1e-6) * (1.0 - k)
				acc[pelvis_b] = acc.get(pelvis_b, 0.0) + k
			for sl in sleeves:
				var rel: Vector3 = q - (sl[1] as Vector3)
				var along := rel.dot(sl[2])
				if along <= 0.0 or (rel - (sl[2] as Vector3) * along).length() > 0.2: continue
				var k := smoothstep(0.0, 0.08, along)
				var tot3 := 0.0
				for kk in acc: tot3 += acc[kk]
				for kk in acc.keys(): acc[kk] = acc[kk] / maxf(tot3, 1e-6) * (1.0 - k)
				acc[sl[0]] = acc.get(sl[0], 0.0) + k
			# sleeves end at the wrist: hand weights go to the forearm, so a bending hand cannot balloon the cuff
			for hb in hand_binds:
				if acc.has(hb[0]):
					acc[hb[1]] = acc.get(hb[1], 0.0) + acc[hb[0]]; acc.erase(hb[0])
			var ks := acc.keys(); ks.sort_custom(func(a, b): return acc[a] > acc[b])
			var t4 := 0.0
			for k in mini(4, ks.size()): t4 += acc[ks[k]]
			for k in 4:
				b4[v * 4 + k] = ks[k] if k < ks.size() else 0
				w4[v * 4 + k] = (acc[ks[k]] / t4) if k < ks.size() else 0.0
		p.arr[Mesh.ARRAY_VERTEX] = vs
		p.arr[Mesh.ARRAY_BONES] = b4; p.arr[Mesh.ARRAY_WEIGHTS] = w4
	# cuffs: the last few centimetres of each sleeve draw in round the wrist (an open, flared tube showed its empty
	# inside whenever the arm was raised)
	for side in ["L", "R"]:
		var fa: Vector3 = sk.global_transform * (pose[sk.find_bone("Bip01 %s Forearm" % side)] as Transform3D).origin
		var hd: Vector3 = sk.global_transform * (pose[sk.find_bone("Bip01 %s Hand" % side)] as Transform3D).origin
		var ax := (hd - fa).normalized()
		var n_cuff := 0
		for p in parts:
			if cfg.has("skirt") and not str(p.name).contains("coat"): continue
			var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
			for v in vs.size():
				var q := vs[v]
				var along := (q - hd).dot(ax)            # 0 at the wrist joint, negative up the forearm
				if along < -0.09 or along > 0.04: continue
				var c := hd + ax * along
				var radial := q - c
				var r := radial.length()
				if r > 0.12: continue                    # not this arm
				var max_r := 0.04 + maxf(0.0, -along) * 0.35
				if r > max_r:
					vs[v] = c + radial / r * lerpf(r, max_r, clampf(1.0 - (-along) / 0.09, 0.0, 1.0)); n_cuff += 1
			p.arr[Mesh.ARRAY_VERTEX] = vs
		print("cuff ", side, ": drew in ", n_cuff, " vertices")
	# hidden layers: where another part lies over a vertex (within 2.5 cm sideways, further from the skin), that vertex
	# is under it; triangles wholly under another layer are removed, so a shirt cannot show through a waistcoat
	if parts.size() > 1 and not cfg.get("single_layer", false):
		var depths := []
		for p in parts:
			var vs1: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
			var dp := PackedFloat32Array(); dp.resize(vs1.size())
			for v in vs1.size():
				var nn := grid.nearest(vs1[v], 1, 6)
				if nn.is_empty(): dp[v] = 1.0; continue
				dp[v] = (vs1[v] - (body[0] as PackedVector3Array)[nn[0][1]]).dot((body[1] as PackedVector3Array)[nn[0][1]])
			depths.append(dp)
		for pi_ in parts.size():
			var vs1: PackedVector3Array = parts[pi_].arr[Mesh.ARRAY_VERTEX]
			var hidden := PackedByteArray(); hidden.resize(vs1.size())
			for pj in parts.size():
				if pj == pi_: continue
				var og := Grid.new(parts[pj].arr[Mesh.ARRAY_VERTEX], 0.025)
				var dj: PackedFloat32Array = depths[pj]
				for v in vs1.size():
					if hidden[v]: continue
					var nn := og.nearest(vs1[v], 1, 1)
					if nn.is_empty() or nn[0][0] > 0.025 * 0.025: continue
					if dj[nn[0][1]] > (depths[pi_] as PackedFloat32Array)[v] + 0.001: hidden[v] = 1
			var ix: PackedInt32Array = parts[pi_].arr[Mesh.ARRAY_INDEX]
			var kept_ix := PackedInt32Array()
			for t in range(0, ix.size(), 3):
				if hidden[ix[t]] and hidden[ix[t + 1]] and hidden[ix[t + 2]]: continue
				kept_ix.append(ix[t]); kept_ix.append(ix[t + 1]); kept_ix.append(ix[t + 2])
			print("  ", parts[pi_].name, ": ", (ix.size() - kept_ix.size()) / 3, " hidden triangles removed")
			parts[pi_].arr[Mesh.ARRAY_INDEX] = kept_ix
	# the garment's vertices are in the posed, world-space frame: put them back into the skeleton's frame,
	# with bind poses = inverse of the posed bone transforms (so the garment sits still in that pose)
	var to_sk: Transform3D = sk.global_transform.affine_inverse()
	for p in parts:
		var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = p.arr[Mesh.ARRAY_NORMAL]
		for v in vs.size(): vs[v] = to_sk * vs[v]
		if ns: for v in ns.size(): ns[v] = (to_sk.basis * ns[v]).normalized()
		p.arr[Mesh.ARRAY_VERTEX] = vs; p.arr[Mesh.ARRAY_NORMAL] = ns
	var names := []; var binds := []
	for b in skin.get_bind_count():
		names.append(sk.get_bone_name(bind_bone[b]))
		binds.append((pose[bind_bone[b]] as Transform3D).affine_inverse())
	# reduce to the budget, then build distance LODs
	var im := ImporterMesh.new()
	for p in parts:
		var arr: Array = p.arr
		for k in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1]: arr[k] = null
		var mat: Material = p.mat
		if mat is BaseMaterial3D:
			mat = mat.duplicate()
			for tk in cfg.get("tint", {}):
				if str(p.name).contains(tk):
					# dyed wool: a flat dark colour, matte, keeping only the cloth's normal map
					mat.albedo_color = cfg.tint[tk]; mat.albedo_texture = null
					mat.metallic = 0.0; mat.metallic_texture = null
					mat.roughness = 0.88; mat.roughness_texture = null
					mat.rim_enabled = true; mat.rim = 0.25; mat.rim_tint = 0.6
			if cfg.has("tint_all"): mat.albedo_color = cfg.tint_all
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat, p.name)
	im.generate_lods(25.0, 60.0, [])
	var total := 0
	for si in im.get_surface_count(): total += im.get_surface_arrays(si)[Mesh.ARRAY_INDEX].size() / 3
	var keep := clampf(float(cfg.budget) / total, 0.0, 1.0)
	var reduced := ImporterMesh.new()
	var out_tris := 0
	for si in im.get_surface_count():
		var arr: Array = im.get_surface_arrays(si)
		var want := int((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 * keep)
		var best: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var best_gap := absi(best.size() / 3 - want)
		for l in im.get_surface_lod_count(si):
			var li := im.get_surface_lod_indices(si, l)
			# the level nearest the budget, but never below 70% of it
			if li.size() / 3 >= want * 0.7 and absi(li.size() / 3 - want) < best_gap: best = li; best_gap = absi(li.size() / 3 - want)
		arr[Mesh.ARRAY_INDEX] = best
		out_tris += best.size() / 3
		reduced.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, im.get_surface_material(si), im.get_surface_name(si))
	reduced.generate_lods(25.0, 60.0, [])
	var mesh := reduced.get_mesh()
	mesh.set_meta("bind_names", names)
	mesh.set_meta("bind_poses", binds)
	ResourceSaver.save(mesh, "res://assets/garments/%s.res" % key, ResourceSaver.FLAG_COMPRESS)
	# (tools/garment_mend.gd keeps the garment it mended as KEY.unmended.res and starts from that copy: a new fit
	# makes that copy stale. Mend the new one: Godot --headless --path . -s tools/garment_mend.gd -- --key=KEY)
	if FileAccess.file_exists("res://assets/garments/%s.unmended.res" % key): DirAccess.remove_absolute(ProjectSettings.globalize_path("res://assets/garments/%s.unmended.res" % key))
	# the garment's lowest edge, in the frame the body is in (for garments that stop short of the trousers)
	var hem_y := INF
	for p in parts:
		for v in (p.arr[Mesh.ARRAY_VERTEX] as PackedVector3Array): hem_y = minf(hem_y, (sk.global_transform * v).y)
	# drop the body triangles the garment now covers, keeping the hands, neck and feet
	var keep_bones := []
	for n in ["Bip01 L Hand", "Bip01 R Hand", "Bip01 Head", "Bip01 Neck"]: keep_bones.append(sk.find_bone(n))
	# a body vertex belongs to the region of its strongest bone; triangles wholly inside covered regions go
	var cover: Array = cfg.get("cover", ["torso"])
	var region := PackedByteArray(); region.resize(bwe.size() / bnb)
	var region_name := []
	for v in region.size():
		var bi := 0; var bw := -1.0
		for k in bnb:
			if bwe[v * bnb + k] > bw: bw = bwe[v * bnb + k]; bi = bbo[v * bnb + k]
		var bn := sk.get_bone_name(bind_bone[bi])
		var r := "torso"
		if bn.contains("Hand") or bn.contains("Finger"): r = "hands"
		elif bn.contains("Foot") or bn.contains("Toe"): r = "feet"
		elif bn.contains("Neck"): r = "neck"     # the MetaHuman neck replaces it, down into the collar
		elif bn.contains("Head") or bn.contains("Eye") or bn.contains("Jaw") or bn.contains("brow") or bn.contains("Blink"): r = "head"
		elif bn.contains("Thigh") or bn.contains("Calf"): r = "legs"
		elif bn.contains("UpperArm") or bn.contains("Clavicle"): r = "upperarms"
		elif bn.contains("Forearm"): r = "forearms"
		region_name.append(r)
		var covers: bool = r in cover or (r in ["upperarms", "forearms"] and "arms" in cover)
		region[v] = 1 if covers else 0
	var bix: PackedInt32Array = barr[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var dropped := 0
	var bpos: PackedVector3Array = body[0]
	for t in range(0, bix.size(), 3):
		var gone: bool = region[bix[t]] and region[bix[t + 1]] and region[bix[t + 2]]
		# a short garment (a shirt worn loose) only replaces the body it really lies over, and never the strip at its hem:
		# dropping the whole region left a hole right through him between shirt and trousers
		if gone and cfg.get("covered_only", false):
			var cy := (bpos[bix[t]].y + bpos[bix[t + 1]].y + bpos[bix[t + 2]].y) / 3.0
			if not (covered[bix[t]] and covered[bix[t + 1]] and covered[bix[t + 2]]) or cy < hem_y + 0.05: gone = false
		if gone:
			dropped += 1; continue
		kept.append(bix[t]); kept.append(bix[t + 1]); kept.append(bix[t + 2])
	if cfg.has("skin"): _bare_arms(barr, bbo, bwe, bnb)
	var barr2 := barr.duplicate(); barr2[Mesh.ARRAY_INDEX] = kept
	var bmesh := ArrayMesh.new(); bmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, barr2)
	bmesh.surface_set_material(0, body_src.surface_get_material(0))
	# bare skin where the old clothes showed and the new garment does not reach (short sleeves): repaint those
	# regions of the body texture in the skin colour sampled from the hands
	if cfg.has("skin"):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/chars/%s_body.jpg" % key))
		var uv: PackedVector2Array = barr[Mesh.ARRAY_TEX_UV]
		var W := img.get_width(); var H := img.get_height()
		# the skin's colour: from the hands, a little lighter than their middle value (their mean is pulled down by the
		# creases between the fingers and came out darker and redder than the back of the hand the arm runs into)
		var hr := []; var hg := []; var hb := []
		for v in region_name.size():
			if region_name[v] == "hands":
				var hp := img.get_pixel(clampi(int(uv[v].x * W), 0, W - 1), clampi(int(uv[v].y * H), 0, H - 1))
				hr.append(hp.r); hg.append(hp.g); hb.append(hp.b)
		hr.sort(); hg.sort(); hb.sort()
		var skin_col := Color(hr[hr.size() * 65 / 100], hg[hg.size() * 65 / 100], hb[hb.size() * 65 / 100]) if hr.size() > 0 else Color(0.7, 0.5, 0.4)
		# and the body's relief, which under the old sleeve is knitted wool: laid flat wherever skin is painted
		var nimg: Image = null
		var npath := "res://assets/chars/%s_body_n.jpg" % key
		if FileAccess.file_exists(npath): nimg = Image.load_from_file(ProjectSettings.globalize_path(npath))
		var nscale := Vector2(nimg.get_width() / float(W), nimg.get_height() / float(H)) if nimg else Vector2.ONE
		# the trousers' cloth, from the thighs
		var tacc := Color(0, 0, 0); var tn := 0
		for v in region_name.size():
			if region_name[v] == "legs" and bpos[v].y > hip_y - 0.3:
				tacc += img.get_pixel(clampi(int(uv[v].x * W), 0, W - 1), clampi(int(uv[v].y * H), 0, H - 1)); tn += 1
		var trouser_col := tacc / maxi(tn, 1)
		# a piece of the trousers' own cloth to lay at the waist: the square round a thigh vertex that is most nearly of
		# one colour. (A flat colour there showed as a smooth dark band under the shirt's hem, ending in a row of teeth
		# where the legs' own woven texture begins.)
		var patch: Image = null; var best_dev := 1e9
		for v in region_name.size():
			if region_name[v] != "legs" or bpos[v].y < hip_y - 0.3: continue
			var cx := int(uv[v].x * W); var cy0 := int(uv[v].y * H)
			if cx < PATCH or cy0 < PATCH or cx >= W - PATCH or cy0 >= H - PATCH: continue
			var dev := 0.0
			for yy in range(-PATCH / 2, PATCH / 2, 4):
				for xx in range(-PATCH / 2, PATCH / 2, 4):
					var px := img.get_pixel(cx + xx, cy0 + yy)
					dev = maxf(dev, absf(px.r - trouser_col.r) + absf(px.g - trouser_col.g) + absf(px.b - trouser_col.b))
			if dev < best_dev:
				best_dev = dev; patch = img.get_region(Rect2i(cx - PATCH / 2, cy0 - PATCH / 2, PATCH, PATCH))
		# the patch brought to the shade the trousers have at their top, where the waist runs into them (the thighs it
		# was cut from are darker, and the join showed as a step in brightness along the edges of the triangles)
		if patch:
			var top := Color(0, 0, 0); var top_n := 0
			for v in region_name.size():
				if region_name[v] == "legs" and bpos[v].y > hip_y - 0.05:
					top += img.get_pixel(clampi(int(uv[v].x * W), 0, W - 1), clampi(int(uv[v].y * H), 0, H - 1)); top_n += 1
			var mean := Color(0, 0, 0)
			for yy in PATCH:
				for xx in PATCH: mean += patch.get_pixel(xx, yy)
			mean /= float(PATCH * PATCH)
			if top_n > 0:
				top /= float(top_n)
				var k := Vector3(top.r / maxf(mean.r, 0.01), top.g / maxf(mean.g, 0.01), top.b / maxf(mean.b, 0.01))
				for yy in PATCH:
					for xx in PATCH:
						var px := patch.get_pixel(xx, yy)
						patch.set_pixel(xx, yy, Color(minf(px.r * k.x, 1.0), minf(px.g * k.y, 1.0), minf(px.b * k.z, 1.0)))
				print("waist cloth: the thigh's ", mean, " brought to the trousers' top ", top)
		var painted := 0; var waist := 0
		var paintable: Array = (cfg.skin as Array) + ["hands", "neck"] + (["torso"] if cfg.get("waist", false) else [])
		for t in range(0, bix.size(), 3):
			var ok := true; var all_hands := true; var any_torso := false
			for q in 3:
				var rn: String = region_name[bix[t + q]]
				if not (rn in paintable): ok = false
				if rn != "hands": all_hands = false
				if rn == "torso": any_torso = true
			if not ok: continue
			var a := uv[bix[t]] * Vector2(W, H); var b := uv[bix[t + 1]] * Vector2(W, H); var c := uv[bix[t + 2]] * Vector2(W, H)
			if all_hands:
				# the old sleeve's cuff lies over the back of the wrist, on the hand's own triangles: where a hand
				# triangle is not skin-coloured (pale, greyish knit), it becomes skin
				var m := (a + b + c) / 3.0
				var px := img.get_pixel(clampi(int(m.x), 0, W - 1), clampi(int(m.y), 0, H - 1))
				var is_skin: bool = px.r - px.b > skin_col.r - skin_col.b - 0.12 and absf(px.get_luminance() - skin_col.get_luminance()) < 0.2
				if not is_skin:
					_fill_tri(img, a, b, c, skin_col); painted += 1
					if nimg: _fill_tri(nimg, a * nscale, b * nscale, c * nscale, Color(0.5, 0.5, 1.0), null, true)
				continue
			# under a loose shirt the old jumper would show: at the waist the trousers come up under the hem; everywhere
			# else (arms, armpits, collar, and wherever the shirt gapes) it is his own skin
			var cy := (bpos[bix[t]].y + bpos[bix[t + 1]].y + bpos[bix[t + 2]].y) / 3.0
			if any_torso and cy < hip_y + 0.17:
				_fill_tri(img, a, b, c, trouser_col, patch); waist += 1
			else:
				_fill_tri(img, a, b, c, skin_col); painted += 1
				if nimg: _fill_tri(nimg, a * nscale, b * nscale, c * nscale, Color(0.5, 0.5, 1.0), null, true)
		if nimg: nimg.save_jpg(ProjectSettings.globalize_path("res://assets/chars/%s_body_fit_n.jpg" % key), 0.95)
		print("waist and chest: ", waist, " triangles; trousers ", trouser_col, " skin ", skin_col)
		img.save_jpg(ProjectSettings.globalize_path("res://assets/chars/%s_body_fit.jpg" % key), 0.92)
		print("painted ", painted, " forearm triangles in skin colour ", skin_col)
	ResourceSaver.save(bmesh, "res://assets/chars/%s_body_fit.res" % key, ResourceSaver.FLAG_COMPRESS)
	print("saved garment: ", out_tris, " triangles (from ", total, "); body: dropped ", dropped, " of ", bix.size() / 3, " triangles; ", Time.get_ticks_msec() - t0, " ms")

## fill a triangle (pixel coords) with a colour, a little mottled like skin, slightly overdrawn to close seams
## The body under a short-sleeved garment is still shaped like the long sleeve it wore: a tube as wide at the wrist as
## at the elbow, ending in the ridge of a cuff. Each bare arm is drawn in round its bones so that it narrows from the
## elbow to the wrist the hand already has; above the elbow it eases back to the body's own width, which the short
## sleeve covers. (Vertices are moved where they stand on the resting body and put back through their own skinning.)
func _bare_arms(barr: Array, bbo: PackedInt32Array, bwe: PackedFloat32Array, bnb: int) -> void:
	var vs: PackedVector3Array = barr[Mesh.ARRAY_VERTEX]
	var M := []; var rest := PackedVector3Array(); rest.resize(vs.size())
	var main := PackedInt32Array(); main.resize(vs.size())
	for v in vs.size():
		var bx := Vector3.ZERO; var by := Vector3.ZERO; var bz := Vector3.ZERO; var o := Vector3.ZERO
		var tot := 0.0; var bw := -1.0
		for k in bnb:
			var w := bwe[v * bnb + k]
			if w <= 0.0: continue
			var b := bbo[v * bnb + k]
			var t: Transform3D = sk.get_bone_global_rest(bind_bone[b]) * skin.get_bind_pose(b)
			bx += t.basis.x * w; by += t.basis.y * w; bz += t.basis.z * w; o += t.origin * w; tot += w
			if w > bw: bw = w; main[v] = bind_bone[b]
		var m := Transform3D(Basis(bx / tot, by / tot, bz / tot), o / tot)
		M.append(m); rest[v] = m * vs[v]
	var moved := 0
	for side in ["L", "R"]:
		var ui := sk.find_bone("Bip01 %s UpperArm" % side); var fi := sk.find_bone("Bip01 %s Forearm" % side); var hi := sk.find_bone("Bip01 %s Hand" % side)
		var sh := sk.get_bone_global_rest(ui).origin; var el := sk.get_bone_global_rest(fi).origin; var wp := sk.get_bone_global_rest(hi).origin
		var ax := (wp - el).normalized(); var flen := el.distance_to(wp)
		var ux := (el - sh).normalized(); var ulen := sh.distance_to(el)
		# the wrist the hand has: how far its vertices just past the joint stand from the arm's line (the slimmer of them:
		# some are the old cuff lying over the hand)
		var wr := []
		for v in vs.size():
			var bn := sk.get_bone_name(main[v])
			if not (bn.contains(" %s Hand" % side) or bn.contains(" %s Finger" % side)): continue
			var al := (rest[v] - el).dot(ax)
			if al < flen + 0.03: wr.append(((rest[v] - el) - ax * al).length())
		wr.sort()
		var wrist: float = wr[wr.size() * 3 / 10] if wr.size() > 3 else 0.028
		# the forearm as it is: its mean radius in eight stretches from elbow to wrist
		var sum := PackedFloat32Array(); sum.resize(8); var cnt := PackedInt32Array(); cnt.resize(8)
		for v in vs.size():
			if main[v] != fi: continue
			var al := (rest[v] - el).dot(ax)
			var bi := clampi(int(al / flen * 8.0), 0, 7)
			sum[bi] += ((rest[v] - el) - ax * al).length(); cnt[bi] += 1
		var rad := []
		for i in 8: rad.append(sum[i] / cnt[i] if cnt[i] > 0 else 0.045)
		var at_elbow: float = rad[0] * 0.96
		var want := func(t: float) -> float: return lerpf(at_elbow, wrist * 1.05, pow(clampf(t, 0.0, 1.0), 1.2)) + 0.003 * sin(PI * clampf(t, 0.0, 1.0))
		var have := func(t: float) -> float:
			var x := clampf(t * 8.0 - 0.5, 0.0, 7.0)
			return lerpf(rad[int(x)], rad[mini(int(x) + 1, 7)], x - int(x))
		for v in vs.size():
			var p := rest[v]
			if main[v] == fi:
				var al := (p - el).dot(ax); var t := al / flen
				var r := (p - el) - ax * al
				var k := clampf(want.call(t) / maxf(have.call(t), 0.001), 0.45, 1.05)
				# toward the wrist the cuff's ridge goes too: every vertex to the same roundness
				var round_ := smoothstep(0.65, 0.92, t)
				var nr: float = lerpf(r.length() * k, want.call(t), round_)
				p = el + ax * al + r.normalized() * nr
			elif main[v] == ui:
				var al := (p - sh).dot(ux); var t := al / ulen
				var r := (p - sh) - ux * al
				p = sh + ux * al + r * lerpf(1.0, at_elbow / maxf(rad[0], 0.001) * 0.98, smoothstep(0.4, 1.0, t))
			elif sk.get_bone_name(main[v]).contains(" %s Hand" % side):
				# the cuff where it lay over the wrist
				var al := (p - el).dot(ax)
				var r := (p - el) - ax * al
				if al < flen + 0.012 and r.length() > wrist * 1.08: p = el + ax * al + r.normalized() * wrist * 1.08
			else: continue
			if p.distance_to(rest[v]) > 0.0002:
				vs[v] = (M[v] as Transform3D).affine_inverse() * p; moved += 1
		print("arm ", side, ": elbow ", snappedf(rad[0] * 100.0, 0.1), " cm, cuff ", snappedf(rad[7] * 100.0, 0.1), " cm, the hand's wrist ", snappedf(wrist * 100.0, 0.1), " cm")
	barr[Mesh.ARRAY_VERTEX] = vs
	print("bare arms: ", moved, " vertices drawn in")

const PATCH := 40
func _fill_tri(img: Image, a: Vector2, b: Vector2, c: Vector2, col: Color, patch: Image = null, plain := false) -> void:
	var lo := a.min(b).min(c).floor() - Vector2(2, 2); var hi := a.max(b).max(c).ceil() + Vector2(2, 2)
	var area := (b - a).cross(c - a)
	if absf(area) < 0.5: return
	for y in range(maxi(0, int(lo.y)), mini(img.get_height(), int(hi.y) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(img.get_width(), int(hi.x) + 1)):
			var p := Vector2(x + 0.5, y + 0.5)
			var w0 := (b - p).cross(c - p) / area; var w1 := (c - p).cross(a - p) / area; var w2 := 1.0 - w0 - w1
			if w0 < -0.08 or w1 < -0.08 or w2 < -0.08: continue
			if patch:
				# the patch laid like tiles, every other one turned over, so that no edge of it shows
				var tx := x % (PATCH * 2); var ty := y % (PATCH * 2)
				img.set_pixel(x, y, patch.get_pixel(tx if tx < PATCH else PATCH * 2 - 1 - tx, ty if ty < PATCH else PATCH * 2 - 1 - ty))
				continue
			var k := 1.0 if plain else 0.95 + 0.05 * sin(x * 0.7) * sin(y * 0.9)
			img.set_pixel(x, y, Color(col.r * k, col.g * k, col.b * k))

func _sample(parts: Array, n: int) -> Array:
	var all := []
	for p in parts: all.append(p.arr[Mesh.ARRAY_VERTEX])
	var tot := 0
	for a in all: tot += (a as PackedVector3Array).size()
	var step := maxi(1, tot / n)
	var out := []
	var i := 0
	for a in all:
		for v in (a as PackedVector3Array):
			if i % step == 0: out.append(v)
			i += 1
	return out

## the soldier scan stands on a mannequin with a head and a cap: cut everything above the collar
func _cut_head(parts: Array, frac: float) -> void:
	var b := _bounds(parts)
	var cut := b.position.y + b.size.y * frac
	var removed := 0
	for p in parts:
		var vs: PackedVector3Array = p.arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = p.arr[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			if vs[ix[t]].y > cut or vs[ix[t + 1]].y > cut or vs[ix[t + 2]].y > cut: removed += 1; continue
			kept.append(ix[t]); kept.append(ix[t + 1]); kept.append(ix[t + 2])
		p.arr[Mesh.ARRAY_INDEX] = kept
	print("cut above ", cut, ": removed ", removed, " triangles")
