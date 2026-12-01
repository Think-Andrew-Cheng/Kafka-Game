class_name SteerWork
extends PanelWork
## Steering the Harrow onto him with your hands on the machine instead of on a drawn panel.
## The view stands behind the brass wheel, looking past it at the Harrow over the man on the Bed. On the Harrow's
## top, where its four steel ribbons hang it from the Designer, are four knurled corner screws and a round bubble
## level; beside its head end stands a brass depth rule with the needles' pointer against it (mark 3, scratched red,
## is "on his skin"). Under the wheel a small brass plate carries the clamp lever and the carriage slide that moves
## the Harrow toward his head or his feet.
## Twist a screw round (a quarter turn raises or lowers its corner), turn the wheel by its rim (an eighth of a turn
## is a mark), slide the carriage, throw the clamp. The rules and the outcomes are the steering panel's in
## puzzles.gd, which stays open out of sight; this script does what that panel's controls do.

const SCREWS := [[-1, -1], [1, -1], [1, 1], [-1, 1]]
const STEP_X := 0.034             # the carriage slide's notch spacing
const RULE := Vector3(1.32, 0.0, -0.86)
const PICK_PX := 26.0
const MAX_TURN := 60.0            # the most a hand believably turns a control between two mouse moves, in degrees

var on_harrow: Array[Node3D] = [] # things built onto the Harrow (they move with it); freed when done
var screws := {}                  # "sx,sz" -> Node3D
var bubble: Node3D
var plate: Node3D                 # the clamp-and-carriage plate under the wheel
var clamp_lever: Node3D
var knob: Node3D
var drag = null
var _wheel_rot0 := 0.0

func _setup() -> void:
	title = "THE BRASS WHEEL"; hud_side = "left"; show_people = true
	var more := {"glass": Mats.col(0xcfe3b0, 0.05, 0.0), "black": Mats.col(0x141210, 0.4), "green": Mats.col(0x6fae5a, 0.5),
			"red_mark": Mats.col(0xc8452c, 0.5), "bubble": Mats.col(0xffffff, 0.05)}
	for k in more: mats[k] = more[k]
	var gl: StandardMaterial3D = mats.glass
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gl.albedo_color.a = 0.75

func _view() -> Array: return [Vector3(3.9, 3.4, 0.66), Vector3(0.95, 1.5, 0.42)]

func _cleanup() -> void:
	if G.app.ladder: G.app.ladder.visible = true
	for n in on_harrow: if is_instance_valid(n): n.queue_free()
	on_harrow.clear(); screws.clear()
	drag = null

func _h() -> Node3D: return G.app.harrow
func _wheel() -> Node3D: return G.app.wheel

# -------------------------------------------------------------------------------------------------- the pieces

func _build() -> void:
	rig = Node3D.new(); rig.name = "SteerWork"; G.app.add_child(rig)
	G.app.ladder.visible = false            # it stands between you and the Harrow, and plays no part here
	# the Officer gives you the wheel: if he is standing at it, he steps round to the far side of the Bed to watch
	var op: Vector3 = G.chars.officer.position
	var wp: Vector3 = G.app.wheel_base.global_position
	if Vector2(op.x - wp.x, op.z - wp.z).length() < 1.7 or (op.x > 1.5 and absf(op.z - 0.5) < 1.6): G.officer.go_to(0.25, -1.12)
	var lamp := OmniLight3D.new(); lamp.position = Vector3(1.6, 2.9, 1.6); lamp.omni_range = 3.5; lamp.light_energy = 0.9
	lamp.light_color = Color(1.0, 0.95, 0.86); rig.add_child(lamp)
	var h := _h()
	# the corner screws, where the ribbons meet the Harrow's top
	for c in SCREWS:
		var s := Node3D.new(); h.add_child(s); on_harrow.append(s)
		s.position = Vector3(c[0] * 0.95, 0.235, c[1] * 0.38)
		_m(U.cyl(0.045, 0.045, 0.034, 20), mats.bright, Vector3(0, 0.017, 0), s)
		for i in 14:
			var a := i / 14.0 * TAU
			_m(U.box(0.008, 0.032, 0.008), mats.brass, Vector3(cos(a) * 0.045, 0.017, sin(a) * 0.045), s).rotation.y = -a
		_m(U.box(0.07, 0.01, 0.01), mats.black, Vector3(0, 0.035, 0), s)
		_m(U.cyl(0.012, 0.012, 0.03, 10), mats.steel, Vector3(0, 0.045, 0), s)
		screws["%d,%d" % c] = s
	# the bubble level in the middle of its top
	var lv := Node3D.new(); h.add_child(lv); on_harrow.append(lv); lv.position = Vector3(0.0, 0.235, 0.0)
	_m(U.cyl(0.15, 0.15, 0.024, 40), mats.bright, Vector3(0, 0.012, 0), lv)
	_m(U.cyl(0.13, 0.13, 0.006, 40), mats.glass, Vector3(0, 0.026, 0), lv)
	_m(U.torus(0.036, 0.003, 6, 28), mats.black, Vector3(0, 0.03, 0), lv).rotation.x = PI / 2
	for a in 4: _m(U.box(0.004, 0.002, 0.02), mats.black, Vector3(cos(a * PI / 2), 0, sin(a * PI / 2)) * 0.105 + Vector3(0, 0.03, 0), lv).rotation.y = -a * PI / 2
	bubble = Node3D.new(); lv.add_child(bubble)
	var b := _m(U.sphere(0.026, 16, 8), mats.bubble, Vector3(0, 0.031, 0), bubble); b.scale = Vector3(1, 0.3, 1)
	# the pointer at the needles' points, reaching out from the head end to the depth rule
	var ptr := Node3D.new(); h.add_child(ptr); on_harrow.append(ptr)
	ptr.position = Vector3(1.05, -0.34, -0.47)
	var reach := Vector3(RULE.x - 1.05, 0, RULE.z + 0.47)
	var arm := _m(U.box(reach.length(), 0.008, 0.012), mats.bright, reach * 0.5, ptr); arm.rotation.y = -atan2(reach.z, reach.x)
	var tip := _m(U.cyl(0.0, 0.012, 0.03, 4), mats.red_mark, reach + Vector3(0.0, 0.0, 0.0), ptr); tip.rotation.z = PI / 2
	# the depth rule: a brass strip on a stand, marks 0 to 6, 3 scratched red
	var rule := Node3D.new(); rig.add_child(rule); rule.position = Vector3(RULE.x + 0.03, 0, RULE.z - 0.02); rule.rotation.y = 1.3
	_m(U.cyl(0.012, 0.016, 1.8, 10), mats.iron, Vector3(0, 0.9, -0.012), rule)
	_m(U.box(0.075, 0.86, 0.008), mats.bright, Vector3(0, 1.35, 0), rule)
	for k in 7:
		var y := 1.72 - k * 0.127
		var red := k == 3
		_m(U.box(0.05 if red else 0.03, 0.006 if red else 0.004, 0.003), mats.red_mark if red else mats.black, Vector3(-0.01 if red else -0.02, y, 0.006), rule)
		var l := Label3D.new(); l.text = str(k); l.font = Paint.font("mono"); l.font_size = 44; l.pixel_size = 0.0013
		l.modulate = Color(0.75, 0.15, 0.08) if red else Color(0.15, 0.1, 0.05); l.position = Vector3(0.02, y, 0.006); rule.add_child(l)
	var rl := Label3D.new(); rl.text = "DEPTH"; rl.font = Paint.font("mono"); rl.font_size = 36; rl.pixel_size = 0.0006
	rl.modulate = Color(0.15, 0.1, 0.05); rl.position = Vector3(0, 1.8, 0.006); rule.add_child(rl)
	# the plate under the wheel, turned to face where you stand: the clamp lever, and the carriage slide
	var wb: Node3D = G.app.wheel_base
	plate = Node3D.new(); rig.add_child(plate)
	plate.global_position = wb.global_position + Vector3(0.1, 1.08, -0.5); plate.rotation.y = 1.72; plate.scale = Vector3.ONE * 1.3
	_m(U.box(0.36, 0.2, 0.012), mats.brass, Vector3.ZERO, plate)
	_m(U.box(0.34, 0.18, 0.004), mats.iron, Vector3(0, 0, 0.007), plate)
	for x in [-0.17, 0.17]:
		for y in [-0.09, 0.09]: _m(U.sphere(0.006, 8, 6), mats.bright, Vector3(x, y, 0.008), plate)
	# an iron stay from the plate's back down to the column, below the wheel's rim
	_m(U.tube_through([rig.to_local(plate.global_transform * Vector3(0, -0.04, -0.01)), rig.to_local(wb.global_position + Vector3(0.0, 0.82, 0.0))], 0.012, 8, 8), mats.iron, Vector3.ZERO)
	# the clamp: a lever on a pivot at the left, loose standing up, tight lying flat
	var piv := _m(U.cyl(0.014, 0.014, 0.02, 14), mats.steel, Vector3(-0.13, -0.04, 0.012), plate); piv.rotation.x = PI / 2
	clamp_lever = Node3D.new(); plate.add_child(clamp_lever); clamp_lever.position = Vector3(-0.13, -0.04, 0.022)
	_m(U.box(0.1, 0.012, 0.008), mats.bright, Vector3(0.05, 0, 0), clamp_lever)
	_m(U.sphere(0.014, 12, 8), mats.black, Vector3(0.1, 0, 0.004), clamp_lever)
	_label_on(plate, "CLAMP", Vector3(-0.115, 0.06, 0.01))
	# the carriage: a slot with seven notches, the middle one green, a brass block that slides along it
	_m(U.box(STEP_X * 6 + 0.03, 0.012, 0.004), mats.black, Vector3(0.06, 0.02, 0.01), plate)
	for i in range(-3, 4):
		_m(U.box(0.003, 0.026 if i == 0 else 0.016, 0.003), mats.green if i == 0 else mats.bright, Vector3(0.06 + i * STEP_X, 0.044, 0.011), plate)
	knob = Node3D.new(); plate.add_child(knob)
	_m(U.box(0.026, 0.036, 0.016), mats.bright, Vector3(0, 0, 0.016), knob)
	_m(U.box(0.003, 0.03, 0.003), mats.black, Vector3(0, 0, 0.025), knob)
	_label_on(plate, "CARRIAGE", Vector3(0.06, 0.075, 0.01))
	_label_on(plate, "feet", Vector3(0.06 - STEP_X * 3, -0.032, 0.01), 26)
	_label_on(plate, "head", Vector3(0.06 + STEP_X * 3, -0.032, 0.01), 26)

func _label_on(parent: Node3D, t: String, pos: Vector3, size := 30) -> void:
	var l := Label3D.new(); l.text = t; l.font = Paint.font("mono"); l.font_size = size; l.pixel_size = 0.00085
	l.modulate = Color(0.96, 0.9, 0.72); l.outline_size = 0; l.position = pos; parent.add_child(l)

# ---------------------------------------------------------------------------------------------- following the state

func _sync() -> void:
	var p: Dictionary = PZ.P()
	bubble.position = Vector3(-p.tx * 0.024, 0, -p.tz * 0.024)
	var ca := 55.0 if not p.clamp else 0.0
	if drag != null and drag.what == "clamp": ca = drag.a
	clamp_lever.rotation.z = deg_to_rad(ca)
	var kx: float = 0.06 + p.xs * STEP_X
	if drag != null and drag.what == "carriage": kx = clampf(drag.x, 0.06 - STEP_X * 3.3, 0.06 + STEP_X * 3.3)
	knob.position = Vector3(kx, 0.02, 0)
	for key in screws:
		var s: Node3D = screws[key]
		var spin := 0.0
		if drag != null and drag.what == "screw" and drag.key == key: spin = deg_to_rad(drag.acc)
		s.rotation.y = -spin

# -------------------------------------------------------------------------------------------------- input

func _world_screen(w: Vector3) -> Vector2: return cam.unproject_position(w) if cam else Vector2(-1e5, -1e5)

## the mouse on a node's own XY plane, in its frame
func _on_plane(m: Vector2, n: Node3D) -> Vector2:
	var o := cam.project_ray_origin(m); var d := cam.project_ray_normal(m)
	var inv := n.global_transform.affine_inverse()
	var ol := inv * o; var dl := inv.basis * d
	if absf(dl.z) < 1e-5: return Vector2.ZERO
	var q := ol + dl * (-ol.z / dl.z)
	return Vector2(q.x, q.y)

## the wheel's size on screen, measured from its mount (the rim itself turns)
func _wheel_rim_px() -> float:
	var w := _wheel(); var base: Transform3D = (w.get_parent() as Node3D).global_transform
	var c := _world_screen(w.global_position)
	return maxf(c.distance_to(_world_screen(base * (w.position + Vector3(0, 0.24, 0)))), c.distance_to(_world_screen(base * (w.position + Vector3(0, 0, 0.24)))))

func _clamp_tip() -> Vector3:
	var a := deg_to_rad(55.0 if not PZ.P().clamp else 0.0)
	return plate.global_transform * (Vector3(-0.13, -0.04, 0.022) + Vector3(cos(a), sin(a), 0) * 0.1)

func _target(m: Vector2) -> Dictionary:
	var best := {}; var bd := PICK_PX
	for key in screws:
		var d := _world_screen((screws[key] as Node3D).global_position).distance_to(m)
		if d < bd: bd = d; best = {"what": "screw", "key": key}
	for c in [["clamp", _clamp_tip()], ["carriage", knob.global_position]]:
		var d := _world_screen(c[1]).distance_to(m)
		if d < bd: bd = d; best = {"what": c[0]}
	if best.is_empty():
		var wc := _world_screen(_wheel().global_position)
		var r := _wheel_rim_px()
		if absf(m.distance_to(wc) - r) < maxf(18.0, r * 0.35) or m.distance_to(wc) < r: best = {"what": "wheel"}
	return best

func mouse_button(m: Vector2, pressed: bool) -> void:
	var p: Dictionary = PZ.P()
	if pressed:
		_down = true
		var t := _target(m)
		if t.is_empty(): return
		var closing: bool = PZ.st_closing
		match t.what:
			"screw":
				if closing or PZ._locked(): return
				var s: Node3D = screws[t.key]
				var c := _world_screen(s.global_position)
				var sx := int(t.key.split(",")[0]); var sz := int(t.key.split(",")[1])
				drag = {"what": "screw", "key": t.key, "sx": sx, "sz": sz, "c": c, "last": PanelView.ang(c, m), "acc": 0.0, "done": 0, "moved": false}
			"wheel":
				if closing or PZ._locked(): return
				var c := _world_screen(_wheel().global_position)
				_wheel_rot0 = _wheel().rotation.x
				drag = {"what": "wheel", "c": c, "last": PanelView.ang(c, m), "acc": 0.0, "done": 0, "moved": false}
			"clamp":
				if closing: return
				drag = {"what": "clamp", "a": 55.0 if not p.clamp else 0.0, "moved": false}
			"carriage":
				if closing or PZ._locked(): return
				drag = {"what": "carriage", "x": 0.06 + p.xs * STEP_X, "moved": false}
		return
	if not _down: return
	_down = false
	if drag == null: return
	var d: Dictionary = drag; drag = null
	match d.what:
		"screw":
			if not d.moved: PZ.hint("Take the screw and twist it round.")
		"wheel":
			if not d.moved: PZ.hint("Take the wheel by its rim and turn it."); return
			# let go at the right depth with the clamp open, and it slips a mark: that is why it wandered
			if p.m == 3 and PZ._level() and p.xs == 0 and not p.clamp and not p.get("slipped", false):
				p.slipped = true; p.m = 4; PZ._push(); PZ.flinch(1.6); PZ.face("stern", 3)
				PZ.hint("As you let go of the wheel the Harrow slips a mark, and the needles prick his back. The clamp. That is why it wandered off in the first place.")
				PZ._steer_steps()
		"clamp":
			if not d.moved: PZ.hint("Take the lever and throw it."); return
			var tight: bool = d.a < 27.5
			if tight != p.clamp:
				p.clamp = tight; G.audio.clank(0.6)
				if tight:
					PZ.hint("You throw the clamp lever. The Harrow is held fast."); PZ._clamp_thrown()
				else: PZ.hint("You loosen the clamp. The Harrow can move again.")
			PZ._steer_steps()
		"carriage":
			pass

## how far the cursor has turned round the control's centre since last time, in degrees. A turn is only believed when
## the cursor is a sensible distance from the centre (close to it the angle swings wildly, far off it means nothing)
## and has not leapt round in one step: a jump must never lower the needles into him.
func _turned(m: Vector2, inner: float, outer: float) -> float:
	var a := PanelView.ang(drag.c, m)
	var d := PanelView.dang(drag.last, a)
	drag.last = a
	var dist: float = m.distance_to(drag.c)
	if dist < inner or dist > outer or absf(d) > MAX_TURN: return 0.0
	return d

func mouse_move(m: Vector2) -> void:
	if drag == null:
		if not _down: _hover(m)
		return
	var p: Dictionary = PZ.P()
	drag.moved = true
	match drag.what:
		"screw":
			drag.acc += _turned(m, 8.0, 260.0)
			var steps: int = int(drag.acc / 90.0) - drag.done
			if steps != 0:
				drag.done += steps
				var dd := signi(steps)
				for i in absi(steps):
					p.tx = clampi(p.tx - dd * drag.sx, -4, 4); p.tz = clampi(p.tz - dd * drag.sz, -4, 4)
				PZ._push(); G.audio.squeak(0.25)
				PZ.hint("The bubble settles in the middle of the ring. Level." if PZ._level() else "You turn the screw. The bubble creeps.")
				PZ._steer_steps()
		"wheel":
			var rim := _wheel_rim_px()
			drag.acc += _turned(m, maxf(14.0, rim * 0.25), rim * 3.0)
			var steps: int = int(drag.acc / 45.0) - drag.done
			if steps != 0:
				drag.done += steps
				for i in absi(steps): PZ._move(signi(steps), 0)
			# the rim follows your hand (seen from this side, turning it clockwise lowers the Harrow)
			_wheel().rotation.x = _wheel_rot0 - deg_to_rad(drag.acc)
		"clamp":
			var q := _on_plane(m, plate) - Vector2(-0.13, -0.04)
			drag.a = clampf(rad_to_deg(atan2(q.y, q.x)), 0.0, 55.0)
		"carriage":
			var q := _on_plane(m, plate)
			drag.x = q.x
			var want := clampi(roundi((q.x - 0.06) / STEP_X), -3, 3)
			if want != p.xs:
				var keep := _wheel().rotation.x
				PZ._move(0, want - p.xs)
				_wheel().rotation.x = keep

func _hover(m: Vector2) -> void:
	var t := _target(m)
	var label := ""
	match t.get("what", ""):
		"screw": label = "A corner screw: twist it"
		"wheel": label = "The brass wheel: turn it by its rim"
		"clamp": label = "The clamp: " + ("tight" if PZ.P().clamp else "loose")
		"carriage": label = "The carriage: slide it toward his head or his feet"
	_prompt(label)

# --------------------------------------------------------------------------------- testing (run with --steertest)

## a circular drag around a screen point, from one angle to another (degrees, clockwise on screen)
func _circle(c: Vector2, r: float, a0: float, a1: float, n := 18) -> Array:
	var path := []
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		path.append(c + Vector2(cos(a), sin(a)) * r)
	return path

func _drag_fast(path: Array) -> void:
	mouse_button(path[0], true)
	for q in path: mouse_move(q)
	mouse_button(path[path.size() - 1], false)
	await get_tree().process_frame

func selftest(prefix: String) -> void:
	var tree := get_tree()
	await _wait_running()
	var p: Dictionary = PZ.P()
	await _snap(prefix, "1_open")
	print("[steer] start m=", p.m, " xs=", p.xs, " tx=", p.tx, " tz=", p.tz)
	# level it: a quarter turn on three corners
	for key in ["1,-1", "1,1", "1,-1"]:
		var c := _world_screen((screws[key] as Node3D).global_position)
		await _drag([c + Vector2(0, -4)] + _circle(c, 40.0, -90, 15))
	print("[steer] level: tx=", p.tx, " tz=", p.tz, " ", PZ._level())
	# square over him
	await _drag([_world_screen(knob.global_position), _world_screen(plate.global_transform * Vector3(0.06, 0.02, 0.016))])
	print("[steer] xs=", p.xs)
	await _snap(prefix, "2_level")
	# the wheel must not skip marks when the cursor jumps: wild leaps round the hub, past the hub, and far off screen
	var wc := _world_screen(_wheel().global_position); var r := _wheel_rim_px()
	var jump := [wc + Vector2(0, -r)]
	for i in range(1, 7):
		var ja := deg_to_rad(-90.0 + i * 170.0)
		jump.append(wc + Vector2(cos(ja), sin(ja)) * r)
	jump.append(wc + Vector2(2, 1)); jump.append(wc + Vector2(-2, -1)); jump.append(Vector2(-6000, -4000)); jump.append(wc + Vector2(r, 0))
	mouse_button(jump[0], true)
	for q in jump: mouse_move(q)
	mouse_button(jump[jump.size() - 1], false)
	print("[steer] marks moved by the jumps: ", p.m, " (want 0)")
	var jumped_ok: bool = p.m == 0
	# a quick real turn still counts: 140 degrees in 40-degree strides is three marks
	var fast := _circle(wc, r, -90, 50, 4)
	await _drag_fast(fast)
	print("[steer] marks moved by a fast turn: ", p.m, " (want 3, or 4 once it slips)")
	var fast_ok: bool = p.m >= 3
	p.m = 0; p.erase("slipped"); PZ._push()
	# down three marks; it slips on letting go; back up one
	await _drag(_circle(wc, r, -90, 50, 24))
	print("[steer] after the wheel m=", p.m, " slipped=", p.get("slipped", false))
	await _drag(_circle(wc, r, 0, -60, 12))
	print("[steer] m=", p.m)
	await _snap(prefix, "3_depth")
	# the clamp
	await _drag([_world_screen(_clamp_tip()), _world_screen(plate.global_transform * Vector3(-0.02, -0.04, 0.022))])
	await tree.create_timer(0.5).timeout
	await _snap(prefix, "4_clamped")
	print("[steer] hint: ", PZ.hint_l.text)
	await tree.create_timer(2.0).timeout
	print("[steer] PASS" if PZ.result == "set" and jumped_ok and fast_ok else "[steer] FAIL (result %s) m=%d xs=%d tx=%d tz=%d clamp=%s slipped=%s open=%s closing=%s hint=%s" % [str(PZ.result), p.m, p.xs, p.tx, p.tz, str(p.clamp), str(p.get("slipped", false)), str(PZ.open), str(PZ.st_closing), PZ.hint_l.text])
	tree.quit()
