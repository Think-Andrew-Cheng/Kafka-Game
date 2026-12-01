class_name OfficerCtl
extends RefCounted
## The Officer's movements: walking with the conversation, turning to you, gestures (pointing, calling, wiping his
## hands on the rag, presenting and pocketing the drawings), the wheel, gaze and expressions. Ported from the browser.

var G   # the game
var q := []                 # queued steps: {walk:[x,z]} {wait:t} {fn:Callable} {mode:String}
var mode := "wheel"
var pose = null             # Dictionary or null
var pose_w := 0.0
var wheel_w := 0.0
var expr = null             # {name, until, after}
var follow = null           # {dist, onArrive, aim}
var arms := {}
var driven := {}
var dt := 1.0 / 60.0
var step_t := 0.0
var sac_t := 0.0
var sac := Vector3.ZERO
var gaze_at = null
var walking := false
var talking := false
var preview_talking := OS.get_cmdline_user_args().has("--talk")
var at_wheel := false
var cur_v := 0.0
var body_turning := false
var rag: MeshInstance3D
var papers: MeshInstance3D

const EXPR := {
	"wince": {"browDown": 0.85, "eyeSquint": 0.75, "press": 0.6, "frown": 0.3, "smile": 0.0, "squint": 0.35},
	"pleased": {"smile": 0.68, "squint": 0.42, "browUp": 0.1},
	"hopeful": {"browUp": 0.85, "smile": 0.5, "squint": 0.25, "upperUpL": 0.1, "upperUpR": 0.1},
	"convert": {"smile": 0.8, "squint": 0.5, "browUp": 0.15},
	"sad": {"browUp": 0.85, "frown": 0.7, "smile": 0.0, "lookDown": 0.2},
	"worried": {"browUp": 0.9, "press": 0.6, "frown": 0.35, "smile": 0.0},
	"calling": {"browUp": 0.45, "smile": 0.2},
	"excited": {"smile": 1.0, "squint": 0.9, "upperUpL": 0.55, "upperUpR": 0.55, "lowerDown": 0.45, "stretch": 0.2, "dimpleL": 0.3, "dimpleR": 0.3, "browUp": 0.55, "browOuter": 0.8, "wide": 0.55},
	"proud": {"smile": 0.85, "squint": 0.5, "upperUpL": 0.15, "upperUpR": 0.15, "browOuter": 0.35, "eyeSquint": 0.1},
	"rapture": {"smile": 0.8, "squint": 0.8, "upperUpL": 0.25, "upperUpR": 0.25, "lowerDown": 0.15, "browUp": 0.85, "browOuter": 0.5, "eyeSquint": 0.35},
	"delighted": {"smile": 1.0, "squint": 0.9, "upperUpL": 0.45, "upperUpR": 0.45, "lowerDown": 0.3, "dimpleL": 0.25, "dimpleR": 0.25, "browUp": 0.35, "browOuter": 0.5},
	"disdain": {"sneerL": 1.0, "upperUpL": 1.0, "dimpleL": 0.8, "shrugUpper": 0.3, "browDown": 0.45, "eyeSquint": 0.25, "press": 0.25, "smile": 0.0, "browUp": 0.0},
	"disappointed": {"browUp": 1.0, "frown": 1.0, "press": 0.4, "shrugLower": 0.6, "lookDown": 0.25, "smile": 0.0},
	"disdainSoft": {"browDown": 0.5, "press": 0.45, "eyeSquint": 0.2, "sneerL": 0.25, "upperUpL": 0.2, "smile": 0.0, "browUp": 0.0},
	"stern": {"browDown": 1.0, "press": 0.8, "eyeSquint": 0.45, "frown": 0.25, "smile": 0.0, "browUp": 0.0},
	"determined": {"browDown": 0.6, "press": 0.65, "eyeSquint": 0.25, "smile": 0.05, "browUp": 0.0},
	"calm": {"smile": 0.4, "squint": 0.25, "eyeSquint": 0.2, "browUp": 0.1},
}
const AT := {"battery": [-2.1, 0.55, -0.6], "ladder": [1.47, 2.2, 0.65], "bed": [0.1, 1.1, 0.35], "felt": [0.98, 1.1, 0], "basin": [1.0, 1.1, 0.32], "designer": [0, 4.45, 0.6], "harrow": [0, 2.1, 0.5], "machine": [0, 2.5, 0.4], "chair": [0.4, 0.55, 4.4], "slopes": [-9, 7, -6], "children": [-7, 1.5, -3], "wheel": [1.85, 1.2, 1.0], "jacket": [1.75, 0.1, 2.05]}
const APPROACH := {"battery": 1, "bed": 1, "felt": 1, "basin": 1, "designer": 1, "harrow": 1, "chair": 1, "wheel": 1}
const SEAT_FRONT := Vector2(1.25, 2.4)   # ~2.2 m in front of the chair: close enough to talk, not filling the view
const WHEEL_SPOT := Vector2(2.2, 1.0)

func _init(game) -> void:
	G = game

func ch() -> Character: return G.chars.officer

func t() -> float: return G.t

func resolve_at(a) -> Vector3:
	if a is Array: return Vector3(a[0], a[1], a[2])
	if a is Vector3: return a
	if AT.has(a): return Vector3(AT[a][0], AT[a][1], AT[a][2])
	match a:
		"player": return G.cam.global_position
		"hand": return Vector3(clampf(G.cam.global_position.x, -1, 1), 1.02, 0.55)
		"soldier": return G.chars.soldier.head_pos()
		"condemned": return G.chars.condemned.head_pos()
	return G.cam.global_position

func face(n: String, secs := 3.0) -> void:
	expr = {"name": n, "until": t() + secs, "after": null}

func set_pose(spec) -> void:
	if pose and pose.get("arm", "") == "wipe" and not (spec and spec.get("arm", "") == "wipe"):
		pose = {"arm": "tuck", "t0": t(), "until": t() + 0.9, "next": spec, "ph": pose.get("ph", 0.0)}
		return
	if pose and pose.get("arm", "") == "tuck" and t() < pose.until:
		pose.next = spec
		return
	rag.visible = false; papers.visible = false
	if spec:
		pose = spec.duplicate()
		pose.t0 = t()
	else:
		pose = null
	if spec and spec.has("expr"): expr = {"name": spec.expr, "until": t() + spec.get("dur", 3.0), "after": spec.get("after", null)}
	if spec and spec.get("squeak", false): G.audio.squeak(1.2)

# ---------- arms ----------

func drive(side: String, target: Vector3, w: float, pole_out = null, key = null) -> void:
	driven[side] = true
	# (u runs evenly from 0 to 1 as the arm takes the gesture up; the weight the arm is given is u eased at both ends,
	# so the arm gathers way and settles. It used to be u itself: the arm set off at full speed and stopped dead.)
	if not arms.has(side): arms[side] = {"key": null, "u": 0.0, "w": 0.0, "sw": 0.0, "t": null, "pole": 0.32}
	var st: Dictionary = arms[side]
	var k = key if key != null else pose
	if not _same(st.key, k):
		if st.u > 0.04 and st.t != null:
			st.u = maxf(0.0, st.u - dt * 4.5)
			st.sw = st.w * U.ss(0.0, 1.0, st.u)
			ch().ik_safe(side, st.t, st.sw, st.pole)
			return
		st.key = k; st.u = 0.0
	# The player can turn instantly; the wrist should follow with a short, continuous reach.
	# (gathering speed and losing it: closing a fixed share of the gap every frame, a mark that moved took the hand a
	# third of the way there in the first frame)
	if st.t == null:
		st.t = target; st.tv = Vector3.ZERO
	else:
		var now: Vector3 = st.t; var vel: Vector3 = st.get("tv", Vector3.ZERO)
		for ax in 3:
			var d := U.damp(now[ax], target[ax], vel[ax], 0.085, dt)
			now[ax] = d[0]; vel[ax] = d[1]
		st.t = now; st.tv = vel
	st.pole = pole_out if pole_out != null else 0.32
	st.u = minf(1.0, st.u + dt * 3.2); st.w = w
	st.sw = w * U.ss(0.0, 1.0, st.u)
	ch().ik_safe(side, st.t, st.sw, st.pole)

var _pose_wv := 0.0
var _wheel_held := false
var _wheel_base := 0.0
var _wheel_wv := 0.0
## toward `target`, gathering speed and losing it again: [the new value, the new speed]
func _damp(cur: float, target: float, vel: float, smooth: float, delta: float) -> Array:
	var om := 2.0 / maxf(smooth, 0.01); var x := om * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - target
	var temp := (vel + om * change) * delta
	return [target + (change + temp) * e, (vel - om * temp) * e]

func _same(a, b) -> bool:
	if a is Dictionary and b is Dictionary: return is_same(a, b)
	return a == b

## called from the skeleton modifier: the head has turned, now the arms
func pose_modify(c: Character, delta: float) -> void:
	driven = {}; dt = maxf(delta, 1e-4)
	_pose_inner()
	if c.lying: return
	for side in ["L", "R"]:
		if driven.has(side) or not arms.has(side): continue
		var st: Dictionary = arms[side]
		st.u = maxf(0.0, st.u - dt * 3.0); st.key = null
		st.sw = st.w * U.ss(0.0, 1.0, st.u)
		if st.sw > 0.01 and st.t != null: c.ik_safe(side, st.t, st.sw, st.pole)

## close the fingers round something held (each joint bends a little more than the one before)
# measured on the Rocketbox hand: fingers run along +x, the palm faces +y, so +z bends a finger in toward the palm
const CURL_AXIS := Vector3(0, 0, 1)
static var curl_sign := 1.0
func curl_fingers(side: String, amount: float) -> void:
	var Of := ch()
	for f in ["1", "2", "3", "4"]:
		for j in [["Bip01 %s Finger%s" % [side, f], 0.45], ["Bip01 %s Finger%s1" % [side, f], 0.6], ["Bip01 %s Finger%s2" % [side, f], 0.4]]:
			var b: int = Of.bones.get(j[0], -1)
			if b < 0: continue
			Of.skel.set_bone_pose_rotation(b, Of.skel.get_bone_pose_rotation(b) * Quaternion(CURL_AXIS, curl_sign * j[1] * amount))
	for j in [["Bip01 %s Finger01" % side, 0.2], ["Bip01 %s Finger02" % side, 0.25]]:
		var b: int = Of.bones.get(j[0], -1)
		if b >= 0: Of.skel.set_bone_pose_rotation(b, Of.skel.get_bone_pose_rotation(b) * Quaternion(CURL_AXIS, curl_sign * j[1] * amount))

func _grip(side: String) -> Vector3:
	return ch().gp("Bip01 %s Finger01" % side).lerp(ch().gp("Bip01 %s Finger11" % side), 0.5)

func _pose_inner() -> void:
	var Of := ch()
	if Of.lying: return
	var p = pose
	if p and p.has("until") and t() > p.until:
		if p.get("arm", "") == "tuck":
			pose = null; set_pose(p.get("next", null))
		else: set_pose(null)
	var ps = pose
	var active: bool = ps != null and ps.get("arm", "") != "" and not walking
	if ps and ps.get("arm", "") == "tuck" and walking:
		pose = null; set_pose(ps.get("next", null)); return
	# (how much of him a gesture has: gathered and given up, like a turn. It used to lose a fixed share every frame, so
	# an arm coming off the wheel or out of a point set off at its fastest: his hands left the wheel at 1.8 m/s)
	var pw := _damp(pose_w, 1.0 if active else 0.0, _pose_wv, 0.24, dt); pose_w = clampf(pw[0], 0.0, 1.0); _pose_wv = pw[1]
	var gpos := Of.position
	var wheel_on := mode == "wheel" and not walking and not talking and not active and Vector2(gpos.x - 2.2, gpos.z - 1.0).length() < 0.12
	var ww := _damp(wheel_w, 1.0 if wheel_on else 0.0, _wheel_wv, 0.4, dt); wheel_w = clampf(ww[0], 0.0, 1.0); _wheel_wv = ww[1]
	if wheel_w > 0.01:
		# (from wherever the wheel stands when he takes hold of it: it used to jump to his rocking of it)
		if not _wheel_held:
			_wheel_held = true; _wheel_base = G.app.wheel.rotation.x - sin(t() * 0.55) * 0.55
		G.app.wheel.rotation.x = _wheel_base + sin(t() * 0.55) * 0.55
		for sa in [["R", PI * 0.68], ["L", PI * 0.32]]:
			var a: float = sa[1] + sin(t() * 0.55) * 0.55          # (his hands rock with it from where they took hold)
			drive(sa[0], Vector3(1.89, 1.15 + 0.24 * sin(a), 1.0 + 0.24 * cos(a)), wheel_w, null, "wheel")
	if wheel_w <= 0.01: _wheel_held = false
	if ps == null or pose_w < 0.01: return
	var gy := Of.rotation.y
	var fwd := Vector3(sin(gy), 0, cos(gy))
	var left := Vector3(cos(gy), 0, -sin(gy))
	var chest := Of.gp("Bip01 Spine2")
	var el: float = t() - ps.t0
	var w: float = pose_w * ps.get("weight", 1.0)
	match ps.get("arm", ""):
		"point", "call":
			var tgt: Vector3 = G.cam.global_position if ps.arm == "call" else resolve_at(ps.get("at", "player"))
			# point with the arm on the target's side, never across the chest
			var rel := tgt - chest; rel.y = 0
			var side_dot := rel.dot(left) / maxf(rel.length(), 1e-3)
			if not ps.has("armSide"): ps.armSide = "L" if side_dot > 0.05 else "R"
			elif ps.armSide == "R" and side_dot > 0.3: ps.armSide = "L"
			elif ps.armSide == "L" and side_dot < -0.3: ps.armSide = "R"
			var sh := Of.gp("Bip01 %s UpperArm" % ps.armSide)
			var dir := (tgt - sh).normalized()
			if ps.arm == "call":
				dir.y += 0.55; dir = dir.normalized()
			# never reach behind: anything further round than ~57 degrees gets an open gesture out to that side instead
			var hl := Vector2(dir.x, dir.z).length()
			if hl > 1e-3:
				var hx := dir.x / hl; var hz := dir.z / hl
				var a := atan2(fwd.z * hx - fwd.x * hz, fwd.x * hx + fwd.z * hz)
				if absf(a) > 1.0:
					# (and the nearer it is to straight behind him, the nearer that gesture comes to straight ahead: as
					# he turned with the thing passing behind his back, the gesture used to change sides in one frame,
					# and his hand jumped 40 cm)
					var na := signf(a) * (1.0 - U.ss(1.9, 2.9, absf(a)))
					var c := cos(na); var sn := sin(na)
					dir = Vector3((fwd.x * c + fwd.z * sn) * hl, minf(dir.y, 0.25), (-fwd.x * sn + fwd.z * c) * hl).normalized()
			# pointing low (at a chair, the sand): lean the hand forward so it stays in front of the body
			if dir.y < -0.25:
				dir += fwd * (-dir.y * 0.6); dir = dir.normalized()
			var rise := U.ss(0, 0.55, el)
			var reach := 0.5 + 0.04 * U.ss(0.3, 0.9, el) + sin(el * 1.3) * 0.008
			# a point is a moment, not a pose: after ~3 s the arm comes down while he goes on talking
			var hold := 1.0 if ps.arm == "call" or ps.get("hold", false) else 1.0 - U.ss(2.8, 3.8, el)
			drive(ps.armSide, sh + dir * reach + Vector3(0, (1.0 - rise) * -0.12 + sin(el * 2.1) * 0.006, 0), w * hold)
		"wipe":
			ps.ph = ps.get("ph", 0.0) + dt * (5.2 + 1.6 * sin(el * 0.9) + 0.8 * sin(el * 2.3))
			var ph: float = ps.ph
			var to_fingers := U.ss(0.3, 0.7, 0.5 + 0.5 * sin(el * 1.4))
			# left hand held still in front of the belt; the right works the rag over it
			var base := chest + fwd * 0.53; base.y -= 0.26
			var lh := base + left * 0.07 + fwd * (0.02 * to_fingers)
			lh.y += sin(el * 1.7) * 0.008
			drive("L", lh, w, 0.5)
			var rh := lh + left * (-0.02 + 0.035 * cos(ph)) + fwd * (0.055 + 0.02 * to_fingers)
			rh.y += 0.08 + 0.014 * sin(ph)
			drive("R", rh, w, 0.55)
			rag.visible = true
			rag.global_position = _grip("R") + fwd * 0.05 + Vector3(0, -0.01, 0)
			rag.rotation = Vector3(0.15 + sin(ph) * 0.08, gy, cos(ph) * 0.18)
		"tuck":
			var hip := Of.gp("Bip01 Pelvis") - left * 0.27 + fwd * 0.06
			hip.y += 0.02
			var k := U.ss(0, 0.55, el)
			drive("R", hip, w * (1.0 if el < 0.6 else 1.0 - U.ss(0.6, 0.9, el)))
			rag.visible = el < 0.55
			rag.global_position = _grip("R") + fwd * 0.05
			rag.rotation = Vector3(0.1, gy, 0.1 * k)
		"present":
			var pocket_at := chest + left * 0.1 + fwd * 0.14; pocket_at.y = chest.y + 0.05
			if el < 0.8: drive("R", pocket_at, w)
			else:
				var to_p: Vector3 = G.cam.global_position - chest; to_p.y = 0; to_p = to_p.normalized()
				var out: Vector3 = chest + to_p * 0.5 - left * 0.06; out.y = chest.y - 0.18
				drive("R", pocket_at.lerp(out, U.ss(0.8, 1.5, el)), w)
				var gpp := _grip("R")
				var tc: Vector3 = G.cam.global_position - gpp; tc.y = 0
				papers.visible = true
				curl_fingers("R", 1.0)
				# held by its lower corner, thumb in front: the sheet sits up and in from the hand
				papers.global_position = gpp + tc.normalized() * 0.018 + Vector3(0, 0.088, 0) + left * 0.045
				papers.look_at(G.cam.global_position, Vector3.UP)
				papers.rotate_object_local(Vector3.UP, PI)
		"pocket":
			var at := chest + left * 0.1 + fwd * 0.13; at.y = chest.y + 0.05
			drive("R", at, w)
			if el < 1.1:
				curl_fingers("R", 1.0)
				papers.visible = true; papers.global_position = _grip("R") + Vector3(0, 0.1, 0) + left * 0.05; papers.rotation = Vector3(0, gy, 0)
			else: papers.visible = false
			if el > 1.9: set_pose(null)

# ---------- walking ----------

func _seg_hits_box(a: Vector2, b: Vector2, bx: Dictionary) -> bool:
	var ex: float = bx.hx + 0.45; var ez: float = bx.hz + 0.45
	var dx := b.x - a.x; var dz := b.y - a.y
	var t0 := 0.0; var t1 := 1.0
	for e in [[a.x, dx, bx.x - ex, bx.x + ex], [a.y, dz, bx.z - ez, bx.z + ez]]:
		var pp: float = e[0]; var d: float = e[1]; var lo: float = e[2]; var hi: float = e[3]
		if absf(d) < 1e-9:
			if pp < lo or pp > hi: return false
		else:
			var u := (lo - pp) / d; var v := (hi - pp) / d
			if u > v: var tmp := u; u = v; v = tmp
			t0 = maxf(t0, u); t1 = minf(t1, v)
			if t0 > t1: return false
	return true

func obstacles() -> Array:
	var o: Array = G.BOXES.duplicate()
	for k in ["chair", "wheel", "battery", "oil", "condemned", "soldier"]:
		var c: Dictionary = G.COLLIDE[k]
		if c.r > 0: o.append({"x": c.x, "z": c.z, "hx": c.r * 0.8, "hz": c.r * 0.8})
	# and the player: he walks round you, not through you
	var P: Vector3 = G.cam.global_position
	o.append({"x": P.x, "z": P.z, "hx": 0.3, "hz": 0.3})
	return o

func _in_zone(p: Vector2, b: Dictionary) -> bool:
	return absf(p.x - b.x) < b.hx + 0.45 and absf(p.y - b.z) < b.hz + 0.45

## shortest clear route over a visibility graph of corners around every obstacle (Dijkstra)
func plan_path(from: Vector2, to: Vector2) -> Array:
	var obs := obstacles().filter(func(b): return not _in_zone(from, b) and not _in_zone(to, b))
	var clear := func(a: Vector2, b: Vector2) -> bool:
		for bx in obs:
			if _seg_hits_box(a, b, bx): return false
		return true
	if clear.call(from, to): return [to]
	var nodes := [from, to]
	for bx in obs:
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				var c := Vector2(bx.x + sx * (bx.hx + 0.7), bx.z + sz * (bx.hz + 0.7))
				if not obs.any(func(o): return _in_zone(c, o)): nodes.append(c)
	for k in 16:
		var an := k / 16.0 * TAU
		var c := Vector2(cos(an) * 3.4, -1.4 + sin(an) * 3.9)
		if not obs.any(func(o): return _in_zone(c, o)): nodes.append(c)
	var n := nodes.size()
	var dist := []; var prev := []; var done := []
	for i in n: dist.append(INF); prev.append(-1); done.append(false)
	dist[0] = 0.0
	for it in n:
		var u := -1
		for i in n:
			if not done[i] and (u < 0 or dist[i] < dist[u]): u = i
		if u < 0 or dist[u] == INF: break
		done[u] = true
		if u == 1: break
		for v in n:
			if done[v]: continue
			var nd: float = dist[u] + (nodes[u] as Vector2).distance_to(nodes[v])
			if nd < dist[v] and clear.call(nodes[u], nodes[v]):
				dist[v] = nd; prev[v] = u
	if prev[1] < 0: return [to]
	var route := []
	var v := 1
	while v > 0:
		route.push_front(nodes[v]); v = prev[v]
	return route

func push_out(p: Vector2) -> Vector2:
	for pass_ in 3:
		for k in ["condemned", "soldier", "chair", "wheel", "battery", "oil"]:
			var c: Dictionary = G.COLLIDE[k]
			if c.r <= 0: continue
			var d := p - Vector2(c.x, c.z)
			var dd := d.length(); var rr: float = c.r + 0.4
			if dd < rr and dd > 1e-4: p = Vector2(c.x, c.z) + d / dd * rr
		for b in G.BOXES:
			var bx: float = b.hx + 0.55; var bz: float = b.hz + 0.55
			var dx: float = p.x - b.x; var dz: float = p.y - b.z
			if absf(dx) < bx and absf(dz) < bz:
				if bx - absf(dx) < bz - absf(dz): p.x = b.x + (signf(dx) if dx != 0 else 1.0) * bx
				else: p.y = b.z + (signf(dz) if dz != 0 else 1.0) * bz
	var r := p.length()
	if r > 11.0: p *= 11.0 / r
	return p

func go_to(x: float, z: float) -> Vector2:
	var g := ch().position
	# never stop on top of the player: keep the destination 1.3 m from them, on his side
	var P: Vector3 = G.cam.global_position
	var you := Vector2(P.x, P.z); var dest := Vector2(x, z)
	if dest.distance_to(you) < 1.3:
		var away := dest - you
		if away.length() < 1e-3: away = Vector2(g.x, g.z) - you
		if away.length() < 1e-3: away = Vector2(1, 0)
		dest = you + away.normalized() * 1.3
		x = dest.x; z = dest.y
	var steps := plan_path(Vector2(g.x, g.z), Vector2(x, z))
	q = q.filter(func(st): return not st.has("walk"))
	var w := []
	for s in steps: w.append({"walk": [s.x, s.y]})
	q = w + q
	return Vector2(x, z)

func walk_to(x: float, z: float) -> void:
	var destination := go_to(x, z)
	while true:
		var g := ch().position
		if not q.any(func(st): return st.has("walk")) and Vector2(g.x, g.z).distance_to(destination) < 0.15: return
		await G.get_tree().create_timer(0.1).timeout

## moving with the conversation: walk to whatever he is talking about, or closer to you
func line_move(l: Dictionary) -> void:
	if G.S.stage in ["arrive", "descending"] or G.ended or G.S.get("ending", null) != null: return
	follow = null
	if G.player.seated:
		var g := ch().position
		if Vector2(g.x - SEAT_FRONT.x, g.z - SEAT_FRONT.y).length() > 0.35: go_to(SEAT_FRONT.x, SEAT_FRONT.y)
		return
	var ps: Dictionary = l.get("pose", {}) if l.get("pose", null) != null else {}
	var key = ps.get("at", ps.get("look", null))
	if ps.get("arm", "") in ["call", "wipe", "pocket"] or ps.get("face", false): return
	var g := ch().position
	var P := Vector2(G.cam.global_position.x, G.cam.global_position.z)
	var tx := 0.0; var tz := 0.0
	if key is String and APPROACH.has(key):
		var T := resolve_at(key)
		if Vector2(g.x - T.x, g.z - T.z).length() < (2.2 if key == "designer" else 1.7): return
		var dx := P.x - T.x; var dz := P.y - T.z
		if Vector2(dx, dz).length() < 0.3: dx = 1; dz = 0
		var sd := signf((g.x - T.x) * dz - (g.z - T.z) * dx)
		if sd == 0: sd = 1
		var ang := atan2(dx, dz) - sd * 0.85
		var R := 1.5 if key == "designer" else (1.7 if key == "machine" else 1.05)
		var sp := push_out(Vector2(T.x + sin(ang) * R, T.z + cos(ang) * R))
		tx = sp.x; tz = sp.y
	elif l.who == "officer" and (key == null or key == "player"):
		var near := 1.15 if ps.get("arm", "") == "present" else 1.45
		if Vector2(g.x - P.x, g.z - P.y).length() < (1.4 if ps.get("arm", "") == "present" else 2.1): return
		q = q.filter(func(st): return not st.has("walk"))
		follow = {"dist": near}
		return
	else: return
	var pd := Vector2(tx - P.x, tz - P.y).length()
	if pd < 1.0:
		var k := 1.0 / maxf(pd, 1e-3)
		var qq := push_out(P + Vector2(tx - P.x, tz - P.y) * k)
		tx = qq.x; tz = qq.y
	if Vector2(tx - g.x, tz - g.z).length() < 0.4: return
	# nobody walks off mid-sentence: if the thing is a long walk away, he gestures from where he stands
	var route := plan_path(Vector2(g.x, g.z), Vector2(tx, tz))
	var len_ := 0.0; var prev := Vector2(g.x, g.z)
	for r in route:
		len_ += prev.distance_to(r); prev = r
	if len_ > 3.0: return
	go_to(tx, tz)
	if pose and pose.get("arm", "") == "tuck": q.push_front({"wait": pose.until})

## turn someone toward `yaw` at about `rate` a second, gathering speed and losing it again (see Character.ease_yaw).
## (It used to cover a fixed share of what was left every frame: the fastest moment of a turn was its first frame.)
func turn_to(g: Node3D, yaw: float, rate: float, delta: float) -> void:
	if g is Character: (g as Character).ease_yaw(yaw, 1.25 / maxf(rate, 0.1), delta)
	else: g.rotation.y += U.wrapa(yaw - g.rotation.y) * (1.0 - exp(-maxf(rate * delta, 0.0)))

func update(delta: float) -> void:
	var Of := ch()
	if Of.lying:
		walking = false; talking = false; at_wheel = false; return
	var P: Vector3 = G.cam.global_position
	var g := Of
	var to_you := Vector2(g.position.x - P.x, g.position.z - P.z).length()
	if follow == null and not G.D.active and G.S.get("ending", null) == null and G.S.stage in ["greeted", "tourBed", "tourDesigner", "tourHarrow"] and to_you > 3.2:
		follow = {"dist": 1.9}
	if follow != null and not (pose and pose.get("arm", "") == "tuck"):
		var f: Dictionary = follow
		if to_you <= f.dist + 0.2:
			q = q.filter(func(st): return not st.has("walk")); follow = null
			if f.has("onArrive"): f.onArrive.call()
		else:
			var want := push_out(Vector2(P.x + (g.position.x - P.x) / to_you * f.dist, P.z + (g.position.z - P.z) / to_you * f.dist))
			if not f.has("aim") or (f.aim as Vector2).distance_to(want) > 0.45 or not q.any(func(st): return st.has("walk")):
				go_to(want.x, want.y); f.aim = want
	# back to his place at the wheel, unless you are standing in it (he waits beside you instead of walking into you)
	if mode == "wheel" and not G.D.active and q.is_empty() and Vector2(g.position.x - 2.2, g.position.z - 1.0).length() > 0.1 \
			and Vector2(P.x - 2.2, P.z - 1.0).length() > 1.4: go_to(2.2, 1.0)
	walking = false
	var path_turning := false
	var yaw0 := g.rotation.y
	# Consume reached corners in this frame, preserving momentum into the next segment.
	while not q.is_empty() and q[0].has("walk"):
		var corner := Vector2(q[0].walk[0], q[0].walk[1])
		if corner.distance_to(Vector2(g.position.x, g.position.z)) >= 0.04: break
		q.pop_front()
	if q.is_empty() or not q[0].has("walk"):
		# His walk has been called off under him (you came close enough, he was sent somewhere else, a line began):
		# he does not stop dead. He takes the half step it needs to pull up, the way he is facing.
		if cur_v > 0.12:
			cur_v = maxf(0.0, cur_v - 2.6 * delta)
			var roll := cur_v * delta
			g.position.x += sin(g.rotation.y) * roll; g.position.z += cos(g.rotation.y) * roll
			walking = roll > 0.000001; path_turning = walking; body_turning = false
			Of.gait_phase = ""; Of.walk_speed = cur_v / Character.WALK_MPS
		else: cur_v = 0.0
	if not q.is_empty():
		var st: Dictionary = q[0]
		if st.has("walk"):
			var dx: float = st.walk[0] - g.position.x; var dz: float = st.walk[1] - g.position.z
			var d := Vector2(dx, dz).length()
			if d >= 0.04:
				# never walk through the player: step round them, keeping 0.75 m away
				var me := Vector2(g.position.x, g.position.z); var you := Vector2(P.x, P.z)
				var dir := Vector2(dx, dz) / d
				var to_p := you - me
				var along := to_p.dot(dir)
				var side := to_p - dir * along
				if along > 0.0 and along < d + 0.3 and side.length() < 1.0:
					var off := (-side.normalized() if side.length() > 1e-3 else Vector2(-dir.y, dir.x)) * (1.0 - side.length())
					var steer := (dir * minf(along, 1.0) + off).normalized()
					dx = steer.x * d; dz = steer.y * d
				# ease into the stride and slow before arriving, instead of starting and stopping at full pace
				var remaining := d
				var previous := Vector2(st.walk[0], st.walk[1])
				for i in range(1, q.size()):
					if not q[i].has("walk"): break
					var next_corner := Vector2(q[i].walk[0], q[i].walk[1])
					remaining += previous.distance_to(next_corner); previous = next_corner
				var v_want := 1.15 if remaining > 3.0 else 0.85
				var heading := atan2(dx, dz)
				turn_to(g, heading, 6.0, delta)
				# Turn toward a new route before taking a stride. Translating at full pace while
				# facing the old direction looked like a sideways slide after a sharp reversal.
				var alignment := maxf(0.0, cos(U.wrapa(heading - g.rotation.y)))
				# he sets off and comes to a stop with their own clips, at the pace those clips keep; between them
				# (and whenever a clip cannot be used) his speed is eased as before
				if Of.gait_phase == "start": cur_v = Of.start_speed()
				elif Of.gait_phase == "stop": cur_v = Of.stop_speed(remaining)
				elif cur_v < 0.1 and remaining > 2.2 and alignment > 0.85 and Of.begin_start(v_want): cur_v = Of.start_speed()
				elif cur_v > 0.6 and remaining <= Of.stop_need(cur_v) and alignment > 0.85 and Of.begin_stop(remaining): cur_v = Of.stop_speed(remaining)
				else:
					v_want = minf(v_want, maxf(0.06, remaining * 1.6))
					cur_v = lerpf(cur_v, v_want, 1.0 - exp(-delta * 3.0))
				var sp := minf(d, cur_v * delta * alignment)
				g.position.x += dx / d * sp; g.position.z += dz / d * sp
				walking = sp > 0.000001
				path_turning = true
				body_turning = false
				Of.walk_speed = sp / maxf(delta, 1e-5) / Character.WALK_MPS
		elif st.has("wait"):
			if t() >= st.wait: q.pop_front()
		elif st.has("fn"):
			q.pop_front(); st.fn.call()
		elif st.has("mode"):
			mode = st.mode; q.pop_front()
	g.position.y = Terrain.ground_at(g.position.x, g.position.z)
	talking = G.D.active and G.D.cur != null and G.D.cur.who == "officer" and (G.D.typing or G.audio.voice_playing() or preview_talking)
	at_wheel = mode == "wheel" and not walking and Vector2(g.position.x - 2.2, g.position.z - 1.0).length() < 0.1
	if not walking and not path_turning:
		if at_wheel and not talking:
			body_turning = false
			turn_to(g, -PI / 2, 2.5, delta)
		elif G.S.stage != "arrive":
			var f: Vector3 = resolve_at(pose.at) if pose and pose.get("face", false) else P
			var yaw := atan2(f.x - g.position.x, f.z - g.position.z)
			if pose and pose.get("arm", "") == "point" and not pose.get("face", false) and pose.has("at"):
				var tg := resolve_at(pose.at)
				var yT := atan2(tg.x - g.position.x, tg.z - g.position.z)
				var diff := U.wrapa(yT - yaw)
				if pose.has("turn"): yaw += clampf(diff * pose.turn, -0.8, 0.8)
				elif absf(diff) > 0.6: yaw += clampf(diff * 0.42, -0.8, 0.8)
			# Small conversational glances belong to the head and eyes. Keep the feet planted
			# until a larger angle needs a body turn, then settle before turning again.
			var yaw_error := absf(U.wrapa(yaw - g.rotation.y))
			if yaw_error > deg_to_rad(38.0): body_turning = true
			elif yaw_error < deg_to_rad(10.0): body_turning = false
			if body_turning and not Of.turn_toward(yaw, delta): body_turning = false
	# turning on the spot: shuffle the feet instead of gliding round
	var turn_rate := absf(U.wrapa(g.rotation.y - yaw0)) / maxf(delta, 1e-3)
	step_t = 0.35 if turn_rate > 0.9 else maxf(0.0, step_t - delta)
	if walking or not body_turning: Of.turning_clip = ""
	var turning: bool = Of.turning_clip != ""
	var stepping := not walking and step_t > 0.0 and not turning
	if not walking: Of.gait_phase = ""
	if walking:
		if Of.gait_phase == "": Of.set_pace(Of.walk_speed * Character.WALK_MPS)
	elif stepping: Of.set_stepping()
	elif not turning: Of.set_standing()
	# (a turn on the spot is a whole-body clip: it is finished before he goes back to gesturing)
	var clip: String = G.idle_anim("officer")
	if walking: clip = Of.walk_clip()
	elif turning: clip = Of.turning_clip
	elif stepping: clip = "walk"
	elif talking: clip = G.talk_anim()
	Of.play(clip, 0.25 if walking else 0.35)
	G.COLLIDE.officer.x = g.position.x; G.COLLIDE.officer.z = g.position.z

## gaze and face, after the body has moved
func update_face(delta: float, mouth: float) -> void:
	var Of := ch()
	var cam: Vector3 = G.cam.global_position
	var tt := t()
	if tt > sac_t:
		sac_t = tt + 0.6 + randf() * 1.6
		sac = Vector3((randf() - 0.5) * 0.05, (randf() - 0.5) * 0.035, (randf() - 0.5) * 0.05)
	var your_eyes := cam + sac
	var ga = null
	var ps = pose
	if ps and ps.get("arm", "") == "wipe": Of.look_rest(-0.55, 0.08, delta)
	elif ps and ps.get("arm", "") == "call": ga = your_eyes
	elif ps and ps.has("glance"):
		var e: float = tt - ps.t0
		ga = resolve_at(ps.get("at", ps.get("look", "player"))) if (e > ps.glance[0] and e < ps.glance[1]) else your_eyes
	elif ps and ps.has("look"):
		# while he is speaking, a look at something is a glance: then back to your eyes. Narration holds the look.
		var e: float = tt - ps.t0
		ga = your_eyes if ps.look == "player" else (resolve_at(ps.look) if (not talking or (e > 0.3 and e < 1.8)) else your_eyes)
	elif ps and ps.has("at"):
		var e: float = tt - ps.t0
		var g1 := 2.0 if ps.get("face", false) else 1.6
		ga = resolve_at(ps.at) if (not talking or (e > 0.3 and e < g1)) else your_eyes
	elif talking or (G.D.active and not walking): ga = your_eyes
	elif wheel_w > 0.5: ga = Vector3(1.85, 1.15, 1.0)
	elif G.S.stage == "arrive": Of.look_rest(-0.15, 0.05, delta)
	else: ga = your_eyes
	# a neck turns about 70 degrees; past that the eyes do the rest (1.25 rad twisted the head nearly backwards)
	if ga != null: Of.look_at_point(ga, 0.85, 0.12 if talking else 0.08, delta)
	gaze_at = ga
	Of.eye_target = ga
	var calling: bool = pose != null and pose.get("arm", "") == "call"
	var of_ := {"jaw": (0.25 + absf(sin(tt * 9.0)) * 0.3) if calling else mouth * 0.5, "aa": mouth * 0.45, "oh": mouth * 0.15, "browUp": (0.15 + sin(tt * 1.7) * 0.08) if talking else 0.0, "smile": 0.26 if talking else 0.34}
	if calling: of_.merge(EXPR.calling, true)
	if expr and tt >= expr.until and expr.get("after", null): expr = {"name": expr.after, "until": tt + 5.0, "after": null}
	if expr and tt < expr.until:
		# contempt is for the prisoner: when his eyes come back to you, the sneer cools to sternness
		var nm: String = "disdainSoft" if expr.name == "disdain" and ga is Vector3 and (ga as Vector3).distance_to(your_eyes) < 0.01 else expr.name
		of_.merge(EXPR[nm], true)
	Of.update_face(delta, of_)
