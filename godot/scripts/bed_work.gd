class_name BedWork
extends Node3D
## Strapping the condemned man down, done with your hands in the world instead of on a panel.
## The view moves to stand over the Bed. Each strap is a leather band round his ankle, wrist or neck, with a brass
## buckle on top and a loose end. Drag the loose end up into its buckle, then pull it along to a hole; click the
## buckle to slide a finger under it and feel whether it is right. When the rotten neck strap tears, the Soldier's
## chain lies coiled on the cotton by his shoulder: carry its end round his neck twice (each turn lies there, link by
## link, as you go), through the iron ring on the Bed's edge, then press the padlock shut.
## It drives the same state as the panel version (G.S.prep), so the story and its outcomes are unchanged.

signal finished(result: String)

const ON_VEIL := Color("#efe7d6")
const RUST_LIGHT := Color("#e2876f")
const HOLE_STEP := 0.014          # metres between holes along a strap's loose end
const HOLE_PX := 22.0             # how far the mouse moves for each hole when pulling a strap through
const PICK_PX := 30.0
const COIL_LINKS := 24
const SLACK_LINKS := 48
const COTTON_Y := 1.022            # the top of the cotton wool under him
const RADIUS := {"la": 0.066, "ra": 0.066, "lw": 0.056, "rw": 0.056, "nk": 0.08}
const WALK_SPEED := 1.25
const WALK_EYE := 1.85
const WALK_RADIUS := 4.2
const WALK_CLEARANCE := 0.14      # room to lean into the narrow aisle between the Bed and its drain

var G: Node
var PZ                            # the Puzzles object (holds the rules and the state)
var cam: Camera3D
var _prev_cam: Camera3D
var _host_filter := Control.MOUSE_FILTER_STOP
var straps := {}                  # id -> {"root", "buckle", "tongue", "r"}
var drag = null                   # {"what": "tongue"|"chain", "id", "start", "hole", "pos", "a", "acc", "base"}
var _sim := false                 # a self-test is driving: the real mouse must not disturb it
var hover := ""                   # the strap id (or "padlock") under the cursor, for the highlight
var _hover_key := ""
var running := false
var closing := false
# the chain
var chain_root: Node3D
var chain_tip := Vector3.ZERO
var heap := Vector3.ZERO
var ring_pos := Vector3.ZERO
var coil_links: Array[MeshInstance3D] = []
var slack_links: Array[MeshInstance3D] = []
var padlock: Node3D
var shackle: MeshInstance3D
var link_mesh: Mesh
var steel: Material
var leather: Material
var brass: Material
var _glow_mats := {}
var hole_mat: Material
var _cam_tw: Tween
var _walk_ready := false
var _looking := false
var _focused := true
# the HUD
var hud: CanvasLayer
var hint_l: Label
var steps_l: Label

func setup(game: Node) -> void:
	G = game; PZ = game.puzzles
	steel = Mats.get_mat("steel"); brass = Mats.get_mat("brass_bright"); leather = Mats.get_mat("leather")
	link_mesh = U.torus(0.0105, 0.0032, 6, 14)
	hole_mat = Mats.col(0x120b07, 0.95)

# ---------------------------------------------------------------------------------------------------------------- run

func run() -> String:
	var p: Dictionary = PZ.P()
	if not p.has("st"):
		var st := {}
		for d in PZ.STRAP_DEFS: st[d.id] = {"buckled": false, "hole": 0, "ok": false, "felt": ""}
		p.st = st
	if not p.has("neck"): p.neck = "leather"
	PanelWork.settle_return()        # (straps left over from a step back a moment ago are cleared away first)
	running = true; closing = false; drag = null; hover = ""; _hover_key = ""
	_hide_bed_straps(true)
	_build()
	_enter_view()
	_hud_build()
	_refresh()
	if p.neck == "chain":
		hint("The Soldier’s chain lies coiled on the cotton by his shoulder. Drag its end round and round his neck, twice. Then through the iron ring on the Bed’s edge, then press the padlock shut.")
	else:
		hint("The Officer’s rule: one finger under each strap, no more, no less. Drag a strap’s loose end up into its brass buckle, then pull it along to a hole. Click the buckle to slide a finger under it.")
	var r: String = await finished
	return r

var _lens_k := 1.0
func _process(dt: float) -> void:
	if not running or cam == null: return
	if _lens_k >= 1.0: PanelWork.fit_fov(cam)
	if not _walk_ready:
		if _cam_tw and _cam_tw.is_running(): return
		_walk_ready = true
		_sync_player_view()
	if _sim or not _focused or closing or drag != null or G.ui.modal.visible or G.ui.pause.visible: return
	var direction := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): direction.y += 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): direction.y -= 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): direction.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): direction.x += 1
	if direction != Vector2.ZERO:
		_walk(direction, minf(dt, 0.1))
		if not _looking: _motion(get_viewport().get_mouse_position())

## The work camera walks with the same ground and obstacle rules as the player. Keep the player's position in
## step, so leaving the puzzle returns control where you are standing instead of flying back across the Bed.
func _sync_player_view() -> void:
	G.player.pos = Vector3(cam.global_position.x, 0, cam.global_position.z)
	G.player.yaw = cam.rotation.y; G.player.pitch = cam.rotation.x
	G.player.seated = false; G.player.up = false

func _walk(direction: Vector2, dt: float) -> void:
	if not running or cam == null or not _walk_ready or closing or drag != null: return
	var axes := direction.limit_length()
	var yaw := cam.rotation.y
	var step := Vector3(cos(yaw) * axes.x - sin(yaw) * axes.y, 0, -sin(yaw) * axes.x - cos(yaw) * axes.y) * WALK_SPEED * dt
	var next := cam.global_position + step
	if Vector2(next.x, next.z).length() > WALK_RADIUS: return
	_sync_player_view()
	var before: Vector3 = G.player.pos
	var at := before
	for delta in [step, Vector3(step.x, 0, 0), Vector3(0, 0, step.z)]:
		if delta.length_squared() < 0.000001: continue
		var candidate := _walk_collision(before + delta)
		if not _walk_clear(candidate): continue
		if absf(Terrain.ground_at(candidate.x, candidate.z) - Terrain.ground_at(before.x, before.z)) > delta.length() * 0.62: continue
		at = candidate; break
	G.player.pos = at
	cam.global_position = Vector3(at.x, Terrain.ground_at(at.x, at.z) + WALK_EYE, at.z)
	var distance := Vector2(at.x - before.x, at.z - before.z).length()
	var old_bob: float = G.player.bob
	G.player.bob += distance * 4.0
	if floor(old_bob / PI) != floor(G.player.bob / PI): G._footstep(at, 0.5)

func _walk_collision(p: Vector3) -> Vector3:
	# Resolve more than once: a round prop can push the camera back into a box beside it.
	for pass_index in 4:
		for box in G.BOXES: p = G._box_push(p, box, WALK_CLEARANCE)
		for obstacle in G.COLLIDE.values():
			if obstacle.r <= 0.0: continue
			var offset := Vector2(p.x - obstacle.x, p.z - obstacle.z)
			var radius: float = obstacle.r + WALK_CLEARANCE
			if offset.length() < radius:
				if offset.length_squared() < 0.000001: offset = Vector2.RIGHT
				offset = offset.normalized() * radius
				p.x = obstacle.x + offset.x; p.z = obstacle.z + offset.y
	return p

func _walk_clear(p: Vector3) -> bool:
	if Vector2(p.x, p.z).length() > WALK_RADIUS + 0.001: return false
	for box in G.BOXES:
		if absf(p.x - box.x) < box.hx + WALK_CLEARANCE - 0.001 and absf(p.z - box.z) < box.hz + WALK_CLEARANCE - 0.001: return false
	for obstacle in G.COLLIDE.values():
		if obstacle.r > 0.0 and Vector2(p.x - obstacle.x, p.z - obstacle.z).length() < obstacle.r + WALK_CLEARANCE - 0.001: return false
	return true

func _set_look(on: bool) -> void:
	if on and (not _walk_ready or closing or drag != null): return
	_looking = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if on:
		hover = ""; _hover_key = ""; _refresh()
		G.ui.show_prompt("")
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_focused = false
		if _looking: _set_look(false)
		if running and drag != null: drag = null; hover = ""; _hover_key = ""; _refresh()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_focused = true

## Handle looking before the normal game camera or the HUD can consume the mouse. Left-button dragging stays
## in _unhandled_input so clicking Step back still belongs to the button.
func _input(event: InputEvent) -> void:
	if not running or cam == null or _sim: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_set_look(event.pressed)
		get_viewport().set_input_as_handled()
	elif _looking and event is InputEventMouseMotion:
		cam.rotation.y -= event.relative.x * G.mouse_sensitivity
		cam.rotation.x = clampf(cam.rotation.x - event.relative.y * G.mouse_sensitivity, -1.35, 0.45)
		_sync_player_view()
		get_viewport().set_input_as_handled()
	elif _looking and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()

func step_back() -> void:
	if running and not closing: _finish("torn" if PZ.P().neck == "torn" else "")

func _finish(r: String) -> void:
	if not running: return
	if _looking: _set_look(false)
	if cam and _walk_ready: _sync_player_view()
	running = false
	# These straps stay until the camera has stepped back; the Bed's own plainer ones are set right at once (the
	# story may go on to change them) but kept out of sight until then, by render layer and not by `visible`,
	# which is the story's to set.
	var olds := []
	for c in get_children():
		if c == cam: continue
		if c == hud: c.queue_free()
		else: olds.append(c)
	_hide_bed_straps(false)
	var masked := []
	var own: Array = [G.app.strap_chain]
	for st in G.app.straps: own.append_array([st.band, st.flap, st.buckle, st.keeper])
	for n in own:
		if n == null or not is_instance_valid(n): continue
		for v in [n] + n.find_children("*", "VisualInstance3D", true, false):
			if v is VisualInstance3D and v.layers != 0: masked.append([v, v.layers]); v.layers = 0
	var swap := func() -> void:
		for c in olds: if is_instance_valid(c): c.queue_free()
		for e in masked: if is_instance_valid(e[0]): e[0].layers = e[1]
	_leave_view(swap)
	straps.clear(); coil_links.clear(); slack_links.clear(); chain_root = null; padlock = null; hud = null
	hint_l = null; steps_l = null
	_glow_mats.clear()
	G.ui.show_prompt("")
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	finished.emit(r)

## the Bed's own strap models stand in for these while you are not working on them
func _hide_bed_straps(on: bool) -> void:
	for i in G.app.straps.size(): G.app.strap_state(i, "open")
	if on:
		for s in G.app.straps: s.band.visible = false; s.flap.visible = false
		G.app.strap_chain.visible = false
	else:
		PZ._straps_world()
	for s in G.app.straps:
		s.buckle.visible = not on; s.keeper.visible = not on

# ---------------------------------------------------------------------------------------------------------- the view

func _enter_view() -> void:
	PanelWork.settle_return()
	_prev_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new(); cam.near = 0.04; cam.far = 200.0
	cam.rotation_order = EULER_ORDER_YXZ
	cam.cull_mask = 0xFFFFF       # people remain visible as you walk around them
	_walk_ready = false; _looking = false
	add_child(cam); PanelWork.fit_fov(cam)
	# (the lens narrows as the camera glides in, as in the other repair views)
	var lens_to := cam.fov; var lens_from: float = _prev_cam.fov if _prev_cam else cam.fov
	cam.fov = lens_from; _lens_k = 0.0
	if _prev_cam:
		cam.attributes = _prev_cam.attributes; cam.compositor = _prev_cam.compositor
	var from: Vector3 = _prev_cam.global_position if _prev_cam else Vector3(0.6, 1.7, 2.2)
	var look_from: Vector3 = from + (-_prev_cam.global_basis.z if _prev_cam else Vector3(0, -0.3, -1))
	var to_pos: Vector3 = G.collide(Vector3(0.65, 0.0, 1.35)); var to_look := Vector3(0.0, 0.98, 0.04)
	var standing: Vector3 = G.player.pos
	if Vector2(standing.x, standing.z).length() <= WALK_RADIUS: to_pos = G.collide(standing)
	to_pos.y = Terrain.ground_at(to_pos.x, to_pos.z) + WALK_EYE
	cam.look_at_from_position(from, look_from)
	cam.make_current()
	_cam_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tw.tween_method(func(k: float):
		_lens_k = k
		if cam:
			cam.look_at_from_position(from.lerp(to_pos, k), look_from.lerp(to_look, k)); cam.fov = lerpf(lens_from, lens_to, k), 0.0, 1.0, 0.9)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# the world stops taking walking and interaction input while you work (puzzle_host is what it checks)
	var host: Control = G.ui.puzzle_host
	for c in host.get_children(): c.queue_free()
	_host_filter = host.mouse_filter
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.visible = true
	get_viewport().disable_3d = false

func _leave_view(on_arrival := Callable()) -> void:
	var host: Control = G.ui.puzzle_host
	host.visible = false; host.mouse_filter = _host_filter
	if _cam_tw: _cam_tw.kill()
	PanelWork.glide_back(cam, _prev_cam, G, on_arrival)     # (reparented to the game, so it outlives this view)
	cam = null
	G._capture(true)

# -------------------------------------------------------------------------------------------------------- the props

## where a strap goes on him, and the frame to build it in: x across, y up, z along the limb (as the Bed's cuffs)
func _frame(id: String) -> Transform3D:
	var b: Array = PZ.STRAP_BONES[id]
	var C: Character = G.chars.condemned
	var a: Vector3; var c: Vector3; var p: Vector3
	if id == "nk":
		a = C.bone_world("Bip01 Neck"); c = C.bone_world("Bip01 Head"); p = a.lerp(c, 0.3)
	else:
		a = C.bone_world(b[1]); c = C.bone_world(b[0]); p = c.lerp(a, 0.1)
	var d := (c - a).normalized()
	var x := Vector3.UP.cross(d).normalized()
	var y := d.cross(x)
	return Transform3D(Basis(x, y, d), p)

func _build() -> void:
	for c in get_children(): if c != cam and c != hud: c.queue_free()
	straps.clear(); coil_links.clear(); slack_links.clear(); chain_root = null; padlock = null
	_glow_mats.clear()
	var p: Dictionary = PZ.P()
	for d in PZ.STRAP_DEFS:
		if d.id == "nk" and p.neck != "leather": continue
		var r: float = RADIUS[d.id]
		var root := Node3D.new(); add_child(root)
		root.global_transform = _frame(d.id)
		# the band: a flattened ring of leather round the limb
		var band := MeshInstance3D.new(); band.mesh = U.torus(r, 0.0085, 6, 36); band.material_override = leather
		band.scale = Vector3(1, 1, 3.0); root.add_child(band)
		# the buckle on top: a frame of rounded brass bars standing proud of the band, a centre bar, a steel prong
		var buckle := Node3D.new(); root.add_child(buckle); buckle.position = Vector3(0, r + 0.0155, 0)
		for z in [-0.021, 0.021]:
			U.add(buckle, U.cyl(0.0028, 0.0028, 0.046, 10), brass, Vector3(0, 0, z)).rotation.z = PI / 2
		for x in [-0.022, 0.022]:
			U.add(buckle, U.cyl(0.0028, 0.0028, 0.046, 10), brass, Vector3(x, -0.002, 0)).rotation.x = PI / 2
		for c in [[-0.022, -0.021], [-0.022, 0.021], [0.022, -0.021], [0.022, 0.021]]:
			U.add(buckle, U.sphere(0.0031, 10, 6), brass, Vector3(c[0], -0.001, c[1]))
		U.add(buckle, U.cyl(0.0024, 0.0024, 0.044, 10), brass, Vector3(0, -0.0015, 0)).rotation.x = PI / 2
		# Lay each limb's loose end away from the body. A fixed camera-facing side buried the far wrist's end
		# under his sleeve and torso, even when the player walked to the other side of the Bed.
		var outward := -1.0 if d.id != "nk" and root.global_position.z < 0.0 else 1.0
		var side := 1.0 if root.global_basis.x.z * outward >= 0.0 else -1.0
		# the prong lies from the centre bar over the strap toward the far bar
		var prong := U.add(buckle, U.cyl(0.0017, 0.0012, 0.023, 8), steel, Vector3(-side * 0.011, 0.0012, 0)); prong.rotation.z = PI / 2
		# the loose end: a strip of leather laid along a curve (rebuilt as it moves), punched with holes;
		# the tongue node marks its free tip
		var tongue := Node3D.new(); root.add_child(tongue)
		var ribbon := MeshInstance3D.new(); ribbon.material_override = leather; ribbon.top_level = true; root.add_child(ribbon)
		var holes: Array[MeshInstance3D] = []
		for h in 7:
			var hm := MeshInstance3D.new(); hm.mesh = U.cyl(0.0027, 0.0027, 0.0062, 10); hm.material_override = hole_mat
			hm.top_level = true; root.add_child(hm); holes.append(hm)
		straps[d.id] = {"root": root, "band": band, "buckle": buckle, "tongue": tongue, "ribbon": ribbon, "holes": holes, "key": "", "r": r, "side": side}
	if p.neck in ["chain", "locked"]: _build_chain()

func _build_chain() -> void:
	var f := _frame("nk")
	chain_root = Node3D.new(); add_child(chain_root)
	ring_pos = Vector3(f.origin.x + 0.04, 1.06, 0.47)
	heap = Vector3(f.origin.x - 0.3, 1.035, 0.3)
	# the eye bolt on the Bed's edge
	var ring := U.add(chain_root, U.torus(0.026, 0.0055, 8, 24), Mats.get_mat("iron_plain"), ring_pos)
	ring.rotation.y = PI / 2
	U.add(chain_root, U.cyl(0.006, 0.006, 0.05, 8), Mats.get_mat("iron_plain"), ring_pos + Vector3(0, -0.045, 0))
	# the coil on the cotton
	for k in 4:
		var n := 12 + k * 3
		for i in n:
			var t := i / float(n) * TAU
			var rr := 0.03 + k * 0.011
			var rad := Vector3(cos(t), 0, sin(t)); var tn := Vector3(-sin(t), 0, cos(t))
			var l := _link(chain_root)
			l.global_transform = Transform3D(_link_basis(tn, rad, i), heap + rad * rr + Vector3(0, k * 0.007, 0))
	# links laid round his neck, shown as far as he has been wound
	for k in 2:
		for i in COIL_LINKS:
			var t := i / float(COIL_LINKS) * TAU
			var r := 0.088 + k * 0.012
			var rad := f.basis * Vector3(cos(t), sin(t), 0); var tn := f.basis * Vector3(-sin(t), cos(t), 0)
			var l := _link(chain_root)
			l.global_transform = Transform3D(_link_basis(tn, rad, i), f.origin + rad * r + f.basis.z * ((k - 0.5) * 0.02))
			l.visible = false
			coil_links.append(l)
	for i in SLACK_LINKS:
		var l := _link(chain_root); l.visible = false; slack_links.append(l)
	# the padlock: a brass body and a steel shackle that drops shut
	padlock = Node3D.new(); chain_root.add_child(padlock)
	U.add(padlock, U.box(0.032, 0.028, 0.012), Mats.get_mat("brass"), Vector3.ZERO)
	U.add(padlock, U.cyl(0.003, 0.003, 0.013, 8), Mats.col(0x111111, 0.6), Vector3(0, -0.004, 0)).rotation.x = PI / 2
	shackle = MeshInstance3D.new(); shackle.mesh = U.torus(0.0105, 0.0026, 6, 16, PI); shackle.material_override = steel
	padlock.add_child(shackle)
	padlock.global_position = ring_pos + Vector3(0.0, -0.035, 0.03)
	var p: Dictionary = PZ.P()
	var step: String = p.get("chainStep", "")
	if p.neck == "locked" or step == "threaded": chain_tip = ring_pos
	elif step == "wound": chain_tip = _rest_tip()
	else: chain_tip = heap + Vector3(0.05, 0.02, 0.04)

## a link that lies along the chain's direction, every other one turned a quarter so they interlock
func _link_basis(tn: Vector3, rad: Vector3, i: int) -> Basis:
	var t := tn.normalized(); var r := rad.normalized()
	var z := t.cross(r).normalized()
	r = z.cross(t)
	return Basis(r, t * 1.45, z) if i % 2 == 0 else Basis(z, t * 1.45, -r)

func _link(parent: Node) -> MeshInstance3D:
	var l := MeshInstance3D.new(); l.mesh = link_mesh; l.material_override = steel; parent.add_child(l)
	return l

func _rest_tip() -> Vector3:
	return _frame("nk").origin + Vector3(0, 0.03, 0.12)

## the chain from the heap to the neck coil, and from the coil's end to where you hold it
func _lay_chain() -> void:
	if not chain_root: return
	var p: Dictionary = PZ.P()
	var wraps: float = 2.0 if (p.get("chainStep", "") != "" or p.neck == "locked") else p.get("chainWraps", 0.0)
	var shown := int(wraps * COIL_LINKS)
	for i in coil_links.size(): coil_links[i].visible = i < shown
	var paths := []
	if shown == 0:
		paths.append(_sag(heap, chain_tip))
	else:
		paths.append(_sag(heap, coil_links[0].global_position))
		paths.append(_sag(coil_links[shown - 1].global_position, chain_tip))
	var used := 0
	for path in paths:
		var acc := 0.0; var nxt := 0.0
		for i in path.size() - 1:
			var a: Vector3 = path[i]; var b: Vector3 = path[i + 1]
			var seg := a.distance_to(b)
			while nxt <= acc + seg and used < slack_links.size():
				var q := a.lerp(b, (nxt - acc) / maxf(seg, 1e-5))
				var dir := (b - a).normalized()
				var side := dir.cross(Vector3.UP)
				if side.length_squared() < 1e-6: side = Vector3.RIGHT
				var l := slack_links[used]
				l.visible = true
				l.global_transform = Transform3D(_link_basis(dir, side, used), q)
				used += 1; nxt += 0.024
			acc += seg
	for i in range(used, slack_links.size()): slack_links[i].visible = false

func _sag(a: Vector3, b: Vector3) -> PackedVector3Array:
	var mid := (a + b) * 0.5
	mid.y = maxf(minf(a.y, b.y) - 0.03, 1.03)
	return U.catmull([a, mid, b], 20)

# ----------------------------------------------------------------------------------------------- visual state

func _refresh() -> void:
	var p: Dictionary = PZ.P()
	for id in straps:
		var s: Dictionary = p.st[id]
		var e: Dictionary = straps[id]
		var r: float = e.r
		var side: float = e.side
		var dragging: bool = drag != null and drag.what == "tongue" and drag.id == id
		var root: Node3D = e.root
		var X := root.global_transform
		var out := X.basis.x.normalized() * side
		if dragging and not s.buckled and drag.has("pos"):
			# carried in the hand toward the buckle: the leather leaves the band's side and sags between there and your fingers
			var a0 := X * Vector3(side * (r + 0.002), 0.0, 0.0)
			var tip: Vector3 = drag.pos
			var mid := a0.lerp(tip, 0.5) + out * 0.02
			mid.y = minf(a0.y, tip.y) - 0.03
			_lay_strap(e, U.catmull([a0, a0 + out * 0.015 + Vector3(0, -0.01, 0), mid, tip], 8), out, "")
		elif s.buckled:
			# up through the buckle and on over the top of the band, away from you: the tighter the hole, the more shows
			var hole: int = drag.hole if dragging else s.hole
			var R := r + 0.0105
			var length := 0.05 + hole * HOLE_STEP
			var pts := PackedVector3Array(); var n := 22
			for i in n + 1:
				var th := -0.42 + float(i) / n * (length / R)
				pts.append(X * Vector3(-side * R * sin(th), R * cos(th), 0))
			_lay_strap(e, pts, Vector3.ZERO, "b%d" % hole, X.origin, length - 0.045)
		else:
			# loose: it slips off the side of the band and lies on the cotton beside him, curving toward his foot, hand or ear
			var ctrl := []
			for q in [Vector3(side * (r + 0.002), 0.0, 0.0), Vector3(side * (r + 0.014), -r * 0.6, 0.012), Vector3(side * (r + 0.032), -r, 0.055), Vector3(side * (r + 0.045), -r, 0.12), Vector3(side * (r + 0.035), -r, 0.185)]:
				var w: Vector3 = X * q
				w.y = maxf(w.y, COTTON_Y + 0.003)
				ctrl.append(w)
			_lay_strap(e, U.catmull(ctrl, 16), out, "loose")
		_glow(e.buckle, hover == id or dragging, s.ok)
	if chain_root:
		_lay_chain()
		var threaded: bool = p.get("chainStep", "") == "threaded"
		padlock.visible = threaded or p.neck == "locked"
		shackle.position = Vector3(0, 0.012 if p.neck == "locked" else 0.022, 0)
		_glow(padlock, hover == "padlock", p.neck == "locked")
	_steps()

## lays a strap's leather along pts (base to free tip). `out` is the side the strip faces where it leaves the band
## (it turns to face up where it lies on the cotton); with Vector3.ZERO it faces away from `centre` (round the band).
## Holes are punched from the free tip back, up to `holes_upto` metres along.
func _lay_strap(e: Dictionary, pts: PackedVector3Array, out: Vector3, key: String, centre := Vector3.ZERO, holes_upto := 1.0) -> void:
	(e.tongue as Node3D).global_position = pts[pts.size() - 1]
	if key != "" and e.key == key: return
	e.key = key
	var ups := PackedVector3Array()
	for i in pts.size():
		if out == Vector3.ZERO: ups.append((pts[i] - centre).normalized())
		else: ups.append(out.lerp(Vector3.UP, smoothstep(COTTON_Y + 0.03, COTTON_Y + 0.006, pts[i].y)).normalized())
	var frames := []
	(e.ribbon as MeshInstance3D).mesh = _ribbon(pts, ups, 0.03, 0.0042, frames)
	# the holes, from the tip back
	var acc := 0.0; var h := 0; var want := 0.022
	var holes: Array = e.holes
	for i in range(pts.size() - 1, 0, -1):
		var seg := pts[i].distance_to(pts[i - 1])
		while h < holes.size() and want <= acc + seg:
			var q := pts[i].lerp(pts[i - 1], (want - acc) / maxf(seg, 1e-5))
			var hm: MeshInstance3D = holes[h]
			hm.visible = want < holes_upto
			hm.global_transform = Transform3D(U.basis_up_to(frames[i][1]), q)
			h += 1; want += HOLE_STEP
		acc += seg
	for k in range(h, holes.size()): (holes[k] as MeshInstance3D).visible = false

## a flat strip of leather with some thickness along pts; ups gives the face normal wanted at each point.
## fills frames with [side, normal] per point
func _ribbon(pts: PackedVector3Array, ups: PackedVector3Array, width: float, thick: float, frames: Array) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var rows := []
	var length := 0.0
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var sd := t.cross(ups[i])
		if sd.length_squared() < 1e-8: sd = t.cross(Vector3.RIGHT)
		sd = sd.normalized()
		var nm := sd.cross(t).normalized()
		if nm.dot(ups[i]) < 0.0: nm = -nm
		frames.append([sd, nm])
		var hw := width * 0.5 * (0.72 if i == n - 1 else 1.0)
		var c := pts[i]
		if i > 0: length += c.distance_to(pts[i - 1])
		rows.append([c + sd * hw + nm * thick * 0.5, c - sd * hw + nm * thick * 0.5, c - sd * hw - nm * thick * 0.5, c + sd * hw - nm * thick * 0.5, c, length])
	for i in n - 1:
		var A: Array = rows[i]; var B: Array = rows[i + 1]
		for k in 4:
			var k2 := (k + 1) % 4
			var mid: Vector3 = (A[k] + A[k2] + B[k] + B[k2]) * 0.25
			var nrm: Vector3 = (mid - (A[4] + B[4]) * 0.5).normalized()
			var quad := [A[k], B[k], B[k2], A[k2]]
			var uv := [Vector2(A[5] * 6.0, k * 0.25), Vector2(B[5] * 6.0, k * 0.25), Vector2(B[5] * 6.0, k * 0.25 + 0.25), Vector2(A[5] * 6.0, k * 0.25 + 0.25)]
			# wind each quad so it faces outward
			var order := [0, 1, 2, 0, 2, 3]
			if ((quad[1] - quad[0]) as Vector3).cross(quad[2] - quad[0]).dot(nrm) > 0.0: order = [0, 2, 1, 0, 3, 2]
			for o in order:
				st.set_normal(nrm); st.set_uv(uv[o]); st.add_vertex(quad[o])
	st.generate_tangents()
	return st.commit()

## a soft highlight on what the cursor is over: brighter brass, a green tint once it is right
func _glow(n: Node, on: bool, done: bool) -> void:
	if n == null: return
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var key: int = mi.get_instance_id()
		if not _glow_mats.has(key): _glow_mats[key] = mi.material_override
		if on or done:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(1.0, 0.82, 0.42) if on else Color(0.62, 0.86, 0.5)
			m.metallic = 0.8; m.roughness = 0.25
			m.emission_enabled = true; m.emission = m.albedo_color; m.emission_energy_multiplier = 0.55 if on else 0.18
			mi.material_override = m
		else:
			mi.material_override = _glow_mats[key]

## testing the fit: the band gives a little under your finger, then settles
func _squeeze(id: String) -> void:
	var band: Node3D = straps[id].band
	var tw := create_tween()
	tw.tween_property(band, "scale", Vector3(1.06, 1.06, 3.0), 0.16).set_trans(Tween.TRANS_SINE)
	tw.tween_property(band, "scale", Vector3(1, 1, 3.0), 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	G.audio.squeak(0.15)

# ----------------------------------------------------------------------------------------------------- the HUD

func _hud_build() -> void:
	hud = CanvasLayer.new(); hud.layer = 5; add_child(hud)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", G.ui.panel_style(Color(0.06, 0.045, 0.035, 0.84), Color("#9a2c1b"), 3, Vector4(20, 12, 20, 12)))
	box.anchor_left = 0.5; box.anchor_right = 0.5; box.anchor_top = 1.0; box.anchor_bottom = 1.0
	box.offset_left = -480; box.offset_right = 480; box.offset_top = -190; box.offset_bottom = -18
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.add_child(box)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 6); box.add_child(vb)
	var top := HBoxContainer.new(); vb.add_child(top)
	var t: Label = G.ui.lbl("THE STRAPS", "mono", 12, RUST_LIGHT, top)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back: Button = G.ui._menu_button("Step back  (Esc)", top)
	back.add_theme_font_size_override("font_size", 16)
	back.pressed.connect(step_back)
	G.ui.lbl("WASD / arrows: walk around the Bed   ·   Hold right mouse: look   ·   Left mouse: handle straps", "mono", 11, ON_VEIL, vb)
	hint_l = G.ui.lbl("", "serif_italic", 18, ON_VEIL, vb)
	hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hint_l.custom_minimum_size = Vector2(920, 0)
	steps_l = G.ui.lbl("", "mono", 12, Color("#b8ab94"), vb)
	steps_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; steps_l.custom_minimum_size = Vector2(920, 0)

func hint(t: String) -> void:
	if hint_l: hint_l.text = t

func _steps() -> void:
	if not steps_l: return
	var p: Dictionary = PZ.P(); var parts := []
	for d in PZ.STRAP_DEFS:
		var s: Dictionary = p.st[d.id]
		var done: bool; var tag: String
		if d.id == "nk" and p.neck != "leather":
			done = p.neck == "locked"
			tag = "chained" if done else "torn: chain it"
		else:
			done = s.ok
			tag = s.felt if s.felt != "" else ("hole %d" % s.hole if s.buckled else "open")
		parts.append((("●  " if done else "○  ") + d.name + ": " + tag).replace(" ", "\u00A0"))
	steps_l.text = "    ".join(parts)

# --------------------------------------------------------------------------------------------------- input

func _screen(p: Vector3) -> Vector2:
	return cam.unproject_position(p) if cam else Vector2(-1e5, -1e5)

func _plane_point(mouse: Vector2, y: float) -> Vector3:
	var o := cam.project_ray_origin(mouse); var d := cam.project_ray_normal(mouse)
	if absf(d.y) < 1e-4: return o
	return o + d * ((y - o.y) / d.y)

## the free end of the strap, wherever it lies
func _tip(id: String) -> Vector3: return (straps[id].tongue as Node3D).global_position
func _buckle(id: String) -> Vector3: return (straps[id].buckle as Node3D).global_position

## the screen direction you pull a buckled strap's loose end to tighten it
func _pull_dir(id: String) -> Vector2:
	var e: Dictionary = straps[id]; var root: Node3D = e.root
	return (_screen(root.global_transform * Vector3(-0.12 * e.side, e.r, 0)) - _screen(root.global_transform * Vector3(0, e.r, 0))).normalized()

## what is under the cursor: a strap's loose end, a buckle, the chain's end, the padlock
func _pick(mouse: Vector2) -> Dictionary:
	var best := {}; var bd := PICK_PX
	var p: Dictionary = PZ.P()
	for id in straps:
		for cand in [["tongue", _tip(id)], ["buckle", _buckle(id)]]:
			if not cam.is_position_in_frustum(cand[1]): continue
			var d := _screen(cand[1]).distance_to(mouse)
			if d < bd: bd = d; best = {"what": cand[0], "id": id}
	if chain_root and p.neck != "locked":
		if p.get("chainStep", "") != "threaded":
			var d := _screen(chain_tip).distance_to(mouse)
			if d < bd + 8: bd = d; best = {"what": "chain", "id": "chain"}
		elif padlock.visible:
			var d := _screen(padlock.global_position).distance_to(mouse)
			if d < bd + 8: bd = d; best = {"what": "padlock", "id": "padlock"}
	return best

func _label(t: Dictionary) -> String:
	if t.is_empty(): return ""
	var p: Dictionary = PZ.P()
	match t.what:
		"tongue": return PZ._def(t.id).name + ": " + ("pull along to a hole" if p.st[t.id].buckled else "the loose end")
		"buckle": return PZ._def(t.id).name + ": " + ("feel the fit" if p.st[t.id].buckled else "the buckle")
		"chain": return "The chain’s end"
		"padlock": return "The padlock"
	return ""

func _unhandled_input(e: InputEvent) -> void:
	if not running or cam == null or _sim or _looking: return
	if e is InputEventMouseMotion: _motion(e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: _press(e.position)
		else: _release(e.position)

func _press(m: Vector2) -> void:
	if closing: return
	var t := _pick(m)
	if t.is_empty(): return
	var p: Dictionary = PZ.P()
	match t.what:
		"tongue":
			drag = {"what": "tongue", "id": t.id, "start": m, "hole": p.st[t.id].hole}
			if t.id == "nk" and p.neck == "leather" and not p.get("sawJK", false):
				p.sawJK = true; hint("Scratched into the leather beside the buckle, small and careful: “J. K.” Someone else has worn this strap.")
		"buckle":
			var s: Dictionary = p.st[t.id]
			if s.buckled: _squeeze(t.id); _feel(s, PZ._def(t.id))
			else: hint("The loose end first: drag it up into the buckle.")
		"chain":
			var c := _screen(_frame("nk").origin)
			drag = {"what": "chain", "id": "chain", "a": rad_to_deg((m - c).angle()), "acc": 0.0, "base": float(p.get("chainWraps", 0.0))}
		"padlock":
			p.neck = "locked"; G.audio.clank(0.8)
			hint("The padlock snaps shut. The Soldier pockets the key without looking at you.")
			_check()
	_refresh()

func _motion(m: Vector2) -> void:
	if drag == null:
		var t := _pick(m)
		var h: String = t.get("id", "")
		var key: String = h + str(t.get("what", ""))
		if key != _hover_key:
			_hover_key = key; hover = h; _refresh()
			G.ui.show_prompt(_label(t))
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if h != "" else Input.CURSOR_ARROW)
		return
	var p: Dictionary = PZ.P()
	if drag.what == "tongue":
		var s: Dictionary = p.st[drag.id]
		if not s.buckled:
			drag.pos = _plane_point(m, _buckle(drag.id).y + 0.012)
		else:
			# pulling it through: how far the mouse goes along the strap's free end, on screen, picks the hole
			var pulled := (m - (drag.start as Vector2)).dot(_pull_dir(drag.id))
			var h := clampi(s.hole + int(round(pulled / HOLE_PX)), 1, 7)
			if h != drag.hole: G.audio.squeak(0.12)
			drag.hole = h
			G.ui.show_prompt("Hole %d" % h)
	elif drag.what == "chain":
		chain_tip = _plane_point(m, 1.1)
		var c := _screen(_frame("nk").origin)
		if p.get("chainStep", "") == "":
			var d := m.distance_to(c)
			if d > 18 and d < 260:
				var a1 := rad_to_deg((m - c).angle())
				var swept := PanelView.dang(drag.a, a1)
				if absf(swept) <= 60.0: drag.acc += swept      # a leap of the cursor winds no chain
				var before := int(p.get("chainWraps", 0.0))
				p.chainWraps = clampf(drag.base + absf(drag.acc) / 360.0, 0.0, 2.0)
				if int(p.chainWraps) > before:
					G.audio.clank(0.5)
					hint("One turn round his neck. Once more." if int(p.chainWraps) == 1 else "Twice round. It is heavier than leather, and colder. Now through the iron ring on the Bed’s edge.")
					if p.chainWraps >= 2.0: p.chainStep = "wound"
		drag.a = rad_to_deg((m - c).angle())
	_refresh()

func _release(m: Vector2) -> void:
	if drag == null: return
	var p: Dictionary = PZ.P()
	var d: Dictionary = drag; drag = null
	G.ui.show_prompt("")
	if d.what == "tongue":
		var s: Dictionary = p.st[d.id]
		if not s.buckled:
			if _screen(_buckle(d.id)).distance_to(m) < PICK_PX * 1.6:
				s.buckled = true; G.audio.squeak(0.3)
				_set_hole(s, PZ._def(d.id), 1)
				hint("Through the buckle at the first hole. Now pull the loose end along the strap to tighten it, a hole at a time.")
			else: hint("Bring the loose end right up to the brass buckle.")
		else:
			_set_hole(s, PZ._def(d.id), d.hole)
	elif d.what == "chain":
		if _screen(ring_pos).distance_to(m) < PICK_PX * 1.6 or chain_tip.distance_to(ring_pos) < 0.07:
			if p.get("chainStep", "") == "wound":
				p.chainStep = "threaded"; chain_tip = ring_pos; G.audio.clank(0.6)
				hint("You thread the end through the iron ring and pull the slack tight. Now press the padlock shut.")
			else: hint("Round his neck first: carry the end round in circles, twice.")
		elif p.get("chainStep", "") == "" and p.get("chainWraps", 0.0) < 0.3:
			hint("Carry the end round his neck in circles, as if winding a scarf. Twice.")
		var step: String = p.get("chainStep", "")
		if step == "wound": chain_tip = _rest_tip()
		elif step == "": chain_tip = _plane_point(m, 1.05)
	_refresh()

# ------------------------------------------------------------------------------------------- the rules (as the panel)

func _set_hole(s: Dictionary, d: Dictionary, h: int) -> void:
	var p: Dictionary = PZ.P()
	h = clampi(h, 1, 7)
	if h == s.hole: return
	s.hole = h; s.ok = false; s.felt = ""
	if d.id == "nk" and h >= 2:
		p.neck = "torn"; s.buckled = false; closing = true
		PZ.face("wince", 2); G.flash(); G.audio.tear()
		hint("The leather gives with a dry little sound. It has rotted clean through at the buckle.")
		_steps()
		get_tree().create_timer(1.7).timeout.connect(func(): _finish("torn"))
		return
	G.audio.squeak(0.2)
	if s.hole > 1: hint("Hole %d. Click the buckle to slide a finger under it." % h)
	_refresh()

func _feel(s: Dictionary, d: Dictionary) -> void:
	var gap: int = d.want - s.hole
	if gap >= 2:
		s.felt = "loose"; hint("Two fingers slide under it easily. He could twist free at the sixth hour. Pull it tighter.")
	elif gap == 1:
		s.felt = "loose"; hint("A finger and a half. Still loose: one more hole.")
	elif gap == 0:
		s.felt = "one finger"; s.ok = true; hint("One finger, just. The Officer nods."); PZ.face("pleased", 2.5)
	else:
		s.felt = "too tight"; PZ.flinch(); PZ.face("stern", 3)
		hint("No room for a finger. His " + d.part + " is going white. Let it out a hole." if gap == -1 else "The leather bites into him, and he makes a sound. “Not so tight,” the Officer says. “He must feel everything.”")
	_check()

func _check() -> void:
	_refresh()
	var p: Dictionary = PZ.P()
	if closing: return
	if PZ._limbs_ok() and p.neck == "locked":
		closing = true
		hint("Every strap sits right: one finger under each, and the chain locked at his neck. He cannot move now.")
		PZ.face("pleased", 4)
		get_tree().create_timer(1.8).timeout.connect(func(): _finish("done"))

# --------------------------------------------------------------------------------- testing (run with --bedtest)

func _snap(prefix: String, name: String) -> void:
	if prefix == "" or DisplayServer.get_name() == "headless": return
	for i in 3: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(prefix + name + ".png"); print("[bed] saved ", prefix + name)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

## plays both visits with simulated mouse moves on the real projected positions; with a path prefix it saves frames
func selftest(prefix: String) -> void:
	_sim = true
	var tree := get_tree()
	var p: Dictionary = PZ.P()
	var res := ["", ""]
	var go1 := func(): res[0] = await PZ.straps_panel()
	go1.call()
	await _wait(1.3)
	for id in straps: print("[bed] ", id, " at ", (straps[id].root as Node3D).global_position, " screen ", _screen(_buckle(id)))
	print("[bed] cam ", cam.global_position, " viewport ", get_viewport().get_visible_rect().size)
	await _snap(prefix, "1_start")
	for d in PZ.STRAP_DEFS:
		if d.id == "nk": continue
		var a := _screen(_tip(d.id)); var b := _screen(_buckle(d.id))
		_press(a)
		for k in 8: _motion(a.lerp(b, (k + 1) / 8.0)); await tree.process_frame
		if d.id == "lw": await _snap(prefix, "2_carry")
		_release(b)
		print("[bed] ", d.id, " buckled ", p.st[d.id].buckled)
		# pull through to the right hole (one too far first on the right wrist, to test the feel)
		var want: int = d.want + (1 if d.id == "rw" else 0)
		var t0 := _screen(_tip(d.id)); var along := _pull_dir(d.id)
		_press(t0)
		for k in 6: _motion(t0 + along * HOLE_PX * (want - 1) * (k + 1) / 6.0); await tree.process_frame
		_release(t0 + along * HOLE_PX * (want - 1))
		_press(_screen(_buckle(d.id))); _release(_screen(_buckle(d.id)))
		print("[bed] ", d.id, " hole ", p.st[d.id].hole, " want ", d.want, " felt ", p.st[d.id].felt)
		if d.id == "rw":
			await _snap(prefix, "3_feel")
			var t1 := _screen(_tip(d.id))
			_press(t1); _motion(t1 - along * HOLE_PX); _release(t1 - along * HOLE_PX)
			_press(_screen(_buckle(d.id))); _release(_screen(_buckle(d.id)))
			print("[bed] rw let out: hole ", p.st.rw.hole, " felt ", p.st.rw.felt)
		await _wait(0.2)
	await _wait(0.5)
	await _snap(prefix, "4_limbs")
	# the neck: buckle it, then pull to the second hole and it tears
	var na := _screen(_tip("nk")); var nb := _screen(_buckle("nk"))
	_press(na); _motion(nb); _release(nb)
	var nt := _screen(_tip("nk")); var nal := _pull_dir("nk")
	_press(nt); _motion(nt + nal * HOLE_PX * 1.2); _release(nt + nal * HOLE_PX * 1.2)
	while running: await tree.process_frame
	await tree.process_frame
	print("[bed] first visit -> ", res[0], " neck ", p.neck, " limbs ok ", PZ._limbs_ok())
	# the second visit, with the Soldier's chain
	p.neck = "chain"
	await _wait(0.5)
	var go2 := func(): res[1] = await PZ.straps_panel()
	go2.call()
	await _wait(1.3)
	await _snap(prefix, "5_chain")
	var c := _screen(_frame("nk").origin)
	var start := _screen(chain_tip)
	_press(start)
	print("[bed] holding chain: ", drag != null)
	for k in 12: _motion(start.lerp(c + Vector2(95, 0), (k + 1) / 12.0)); await tree.process_frame
	var n := 90
	for k in n + 6:
		var ang := float(k) / n * TAU * 2.4
		_motion(c + Vector2(cos(ang), sin(ang)) * Vector2(95, 70))
		if k == n / 2: await _snap(prefix, "6_one_turn")
		await tree.process_frame
	print("[bed] wraps ", p.get("chainWraps", 0.0), " step ", p.get("chainStep", ""))
	_release(c + Vector2(95, 0))
	await _snap(prefix, "7_wound")
	var tip := _screen(chain_tip); var rp := _screen(ring_pos)
	_press(tip)
	for k in 10: _motion(tip.lerp(rp, (k + 1) / 10.0)); await tree.process_frame
	_release(rp)
	print("[bed] step ", p.get("chainStep", ""))
	await _wait(0.3)
	await _snap(prefix, "8_threaded")
	var pl := _screen(padlock.global_position)
	_press(pl); _release(pl)
	await _wait(0.4)
	await _snap(prefix, "9_locked")
	while running: await tree.process_frame
	await tree.process_frame
	print("[bed] second visit -> ", res[1], " neck ", p.neck)
	print("[bed] PASS" if res[0] == "torn" and res[1] == "done" else "[bed] FAIL")
	# Let the simulated drags and signal callbacks unwind, then release the scene before the renderer exits.
	# Quitting from this coroutine left rendering resources alive during headless engine shutdown.
	var shutdown := func():
		G.queue_free()
		tree.create_timer(0.25).timeout.connect(tree.quit)
	shutdown.call_deferred()
