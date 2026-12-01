class_name BatteryWork
extends PanelWork
## Wiring the battery crate with your hands in the world instead of on a drawn panel.
## The crate stands open: its lid is propped up behind, and on the lid's inside are the two galvanometers, the three
## knife switches, the fuse in its holder, a clip of spare fuses and a requisition slip. In the crate stand the four
## glass jars, two to a bank, each with a binding post either side of its lid; the leads and the copper jumpers lie
## across them. The rag and the canteen, when you have them, hang on nails on the crate's front.
## Everything is placed so that it shows on screen exactly where the battery panel in puzzles.gd has it, so the
## mouse goes straight to that (hidden) panel; this script only builds the crate and follows the state.

const K := 0.0012
const CENTRE := Vector2(360, 220)
const LID_Z := -0.11              # the lid's inner face, behind the jars
const FRONT_Z := 0.13             # the crate's front face
const JAR_FLOOR := 340.0          # the panel height of the crate's floor, under the jars

var _world_crate: Node3D
var gauges := {}                  # "b"/"d" -> needle pivot
var knives := {}                  # "main"/"b"/"d" -> blade pivot
var fuse: Node3D
var fuse_good: Node3D
var fuse_bad: Node3D
var spares: Array[Node3D] = []
var jars := []                    # per jar: {"acid", "plates", "salt", "tag"}
var crust: Array[MeshInstance3D] = []
var wires := {}                   # wire id -> MeshInstance3D
var lugs := {}                    # wire id + end key -> Node3D
var rag: Node3D
var canteen: Node3D
var _wire_sig := ""
var lid: Node3D
var front: Node3D

func _setup() -> void:
	title = "THE BATTERY CRATE"; px_m = K; centre_px = CENTRE; keep_models = true
	var more := {"crate": Mats.get_mat("crate"), "jar": Mats.get_mat("jar"), "rubber": Mats.get_mat("rubber"),
			"acid": Mats.col(0x3f7d70, 0.08, 0.1), "plate": Mats.col(0x77736c, 0.7, 0.4), "plate_dry": Mats.col(0xd8d3c6, 0.9),
			"slate": Mats.col(0x2c2a28, 0.8), "black": Mats.col(0x141210, 0.4), "copper": Mats.get_mat("copper"),
			"salt": Mats.col(0xe8e6da, 0.75), "glass": Mats.col(0xe0ecee, 0.05, 0.1), "soot": Mats.col(0x1b1410, 0.6),
			"cloth": Mats.col(0xb9ad94, 0.95), "canteen": Mats.col(0x556048, 0.6, 0.2), "lid_in": Mats.col(0x2a221b, 0.85)}
	for k in more: mats[k] = more[k]
	var ac: StandardMaterial3D = mats.acid
	ac.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; ac.albedo_color.a = 0.8
	var gl: StandardMaterial3D = mats.glass
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gl.albedo_color.a = 0.45
	for col in [["red", Color("#b5452e")], ["blk", Color("#1d1915")], ["cu", Color("#b87333")]]:
		mats["wire_" + col[0]] = Mats.col(col[1].to_rgba32() >> 8, 0.45 if col[0] != "cu" else 0.3, 0.0 if col[0] != "cu" else 0.8)
	var paper := StandardMaterial3D.new(); paper.albedo_texture = _slip_tex(); paper.roughness = 0.95; mats.slip = paper

func _view() -> Array: return [Vector3(0.0, 0.1, 1.12), Vector3(0.0, -0.11, 0.0)]

func _cleanup() -> void:
	if _world_crate and is_instance_valid(_world_crate): _world_crate.visible = true
	gauges.clear(); knives.clear(); spares.clear(); jars.clear(); crust.clear(); wires.clear(); lugs.clear()
	_wire_sig = ""

## a layer at another depth, scaled about the eye so what is built on it in panel units lines up on screen
func _layer(z: float) -> Node3D:
	var eye: Vector3 = _view()[0]
	var t := (z - eye.z) / (0.0 - eye.z)
	var n := Node3D.new(); rig.add_child(n)
	n.position = eye * (1.0 - t); n.scale = Vector3.ONE * t
	return n

## a panel point below the jars, put where you would see it there: lying on the crate's floor in front of them,
## or (lower still) against the crate's front face. Higher points stay on the working plane.
func _on_crate(q: Vector2, dz := 0.0) -> Vector3:
	if q.y <= JAR_FLOOR - 4: return _plate(q, dz)
	var eye: Vector3 = _view()[0]
	var on := _plate(q)
	var fy := _plate(Vector2(0, JAR_FLOOR)).y
	var d := on - eye
	var t := (fy - eye.y) / d.y
	var hit := eye + d * t
	if hit.z <= FRONT_Z: return hit + Vector3(0, 0.006, 0)
	t = (FRONT_Z - eye.z) / d.z
	return eye + d * t + Vector3(0, 0, 0.008)

# -------------------------------------------------------------------------------------------------- the pieces

func _build() -> void:
	_world_crate = G.app.battery
	rig = Node3D.new(); rig.name = "BatteryWork"; G.app.add_child(rig)
	rig.global_position = _world_crate.global_position + Vector3(0, 0.62, 0)
	_world_crate.visible = false
	var lamp := OmniLight3D.new(); lamp.position = Vector3(0.15, 0.3, 0.8); lamp.omni_range = 2.4; lamp.light_energy = 1.2
	lamp.light_color = Color(1.0, 0.94, 0.84); lamp.light_specular = 0.2; lamp.shadow_enabled = true; rig.add_child(lamp)
	# the crate: its body, its floor under the jars, the side walls, the divider between the banks
	var floor_y := _plate(Vector2(0, JAR_FLOOR)).y
	_m(U.box(0.96, 0.62 + floor_y, 0.3 + 0.0), mats.crate, Vector3(0, (floor_y - 0.62) * 0.5, FRONT_Z - 0.15))
	for x in [-0.47, 0.47]: _m(U.box(0.02, 0.2, 0.3), mats.crate, Vector3(x, floor_y + 0.1, -0.02))
	_m(U.box(8 * K, 170 * K, 0.18), mats.crate, _plate(Vector2(360, 261), -0.02))
	# the lid, propped up behind, its inside lined dark, with everything mounted on it
	lid = _layer(LID_Z)
	_m(U.box(720 * K, 210 * K, 0.02), mats.crate, _plate(Vector2(360, 100), -0.012), lid)
	_m(U.box(700 * K, 196 * K, 0.004), mats.lid_in, _plate(Vector2(360, 100), 0.0), lid)
	for x in [120, 600]: _m(U.cyl(0.008, 0.008, 0.05, 10), mats.bright, _plate(Vector2(x, 205), 0.0), lid).rotation.z = PI / 2
	for g in [["b", 150, "BED"], ["d", 570, "DESIGNER"]]: _build_gauge(g[0], g[1], g[2])
	_build_knife("main", 360, 86, "MAIN"); _build_knife("b", 70, 158, "BED"); _build_knife("d", 650, 158, "DESIGN.")
	# the fuse holder, and the fuse
	_m(U.box(72 * K, 24 * K, 0.014), mats.slate, _plate(Vector2(360, 128), 0.006), lid)
	for x in [334, 386]: _m(U.box(12 * K, 20 * K, 0.02), mats.bright, _plate(Vector2(x, 128), 0.014), lid)
	_plate_label("FUSE", _plate(Vector2(360, 154), 0.004), lid)
	fuse = _fuse_node(); lid.add_child(fuse)
	# the clip of spares
	_m(U.box(68 * K, 34 * K, 0.012), mats.slate, _plate(Vector2(272, 44), 0.006), lid)
	_plate_label("SPARES", _plate(Vector2(272, 72), 0.004), lid)
	for i in 4:
		var sp := _fuse_node(true); sp.rotation.z = PI / 2; lid.add_child(sp); spares.append(sp)
	# the requisition slip, tucked under a corner
	var slip := _m(QuadMesh.new(), mats.slip, _plate(Vector2(672, 64), 0.008), lid)
	(slip.mesh as QuadMesh).size = Vector2(52 * K, 68 * K); slip.rotation.z = -0.1
	# the jars
	for j in 4: jars.append(_build_jar(j))
	# a crust of white salt round the crusted terminal: flat, faceted crystals heaped round the post and over its cap
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var tp: Vector2 = PZ.term_pos("J1+")
	for k in 18:
		var a := rng.randf() * TAU
		var r := (0.004 if k < 6 else 0.009 + rng.randf() * 0.006)
		var at := _plate(tp + Vector2(0, -4 if k < 6 else 2)) + Vector3(cos(a) * r, rng.randf() * 0.004, sin(a) * r + 0.002)
		var c := _m(U.sphere(0.0035 + rng.randf() * 0.0035, 5, 3), mats.salt, at)
		c.scale = Vector3(1.0 + rng.randf() * 0.6, 0.45 + rng.randf() * 0.3, 1.0 + rng.randf() * 0.5); c.rotation.y = rng.randf() * TAU
		crust.append(c)
	# the front wall, with the banks' plates and the nails the rag and canteen hang on
	front = _layer(FRONT_Z)
	for bt in [[190, "BED BANK"], [530, "DESIGNER BANK"]]: _plate_label(bt[1], _plate(Vector2(bt[0], 384), 0.004), front)
	for x in [140, 240]: _m(U.cyl(0.003, 0.003, 0.03, 6), mats.steel, _plate(Vector2(x, 400), 0.012), front).rotation.x = PI / 2
	rag = Node3D.new(); front.add_child(rag)
	var cloth := PackedVector2Array([Vector2(-16, 10), Vector2(12, 14), Vector2(18, -6), Vector2(2, -14), Vector2(-18, -8)])
	var cl := PackedVector2Array()
	for q in cloth: cl.append(q * K * 1.3)
	_m(_extrude(cl, 0.006), mats.cloth, Vector3.ZERO, rag)
	canteen = Node3D.new(); front.add_child(canteen)
	var body := _m(U.cyl(0.024, 0.024, 0.02, 24), mats.canteen, Vector3.ZERO, canteen); body.rotation.x = PI / 2
	_m(U.cyl(0.005, 0.006, 0.012, 10), mats.steel, Vector3(0, 0.028, 0), canteen)
	# the leads' anchors on the crate's sides
	for w in PZ.battery_state().wires:
		if w.has("lead"): _m(U.box(18 * K, 16 * K, 0.02), mats.bright, _plate(w.anchor, 0.0))
	# a lug on every wire end
	for w in PZ.battery_state().wires:
		for k in PZ.wire_ends(w):
			var lug := Node3D.new(); rig.add_child(lug)
			_m(U.torus(0.0085, 0.0028, 6, 16), mats.bright, Vector3.ZERO, lug)
			var ring := _m(U.torus(0.0125, 0.0018, 6, 20), mats.glow, Vector3(0, 0, 0.002), lug); ring.visible = false; ring.name = "Sel"
			lugs[w.id + ":" + k] = lug

func _build_gauge(id: String, cx: float, label: String) -> void:
	# a brass-framed dial with its paper scale, and the needle
	_m(U.box(140 * K, 80 * K, 0.02), mats.bright, _plate(Vector2(cx, 70), 0.01), lid)
	var face := _m(QuadMesh.new(), _gauge_mat(), _plate(Vector2(cx, 70), 0.0205), lid)
	(face.mesh as QuadMesh).size = Vector2(128 * K, 68 * K)
	var piv := Node3D.new(); lid.add_child(piv); piv.position = _plate(Vector2(cx, 100), 0.024)
	_m(U.box(0.0016, 54 * K, 0.001), mats.black, Vector3(0, 27 * K, 0), piv)
	_m(U.cyl(0.006, 0.006, 0.006, 12), mats.bright, Vector3.ZERO, piv).rotation.x = PI / 2
	gauges[id] = piv
	_plate_label(label, _plate(Vector2(cx, 124), 0.006), lid)
	_m(U.box(0.006, 0.006, 0.01), mats.black, _plate(Vector2(cx, 100), 0.024), lid)

func _gauge_mat() -> Material:
	if mats.has("gauge"): return mats.gauge
	var tex := Paint.texture(Vector2i(256, 136), func(n: Node2D):
		n.draw_rect(Rect2(0, 0, 256, 136), Color("#f2ead4"))
		var c := Vector2(128, 128)
		for i in 21:
			var a := -1.3 + i / 20.0 * 2.5
			var big := i % 5 == 0
			n.draw_line(c + Vector2(sin(a), -cos(a)) * 112, c + Vector2(sin(a), -cos(a)) * (90.0 if big else 101.0), Color("#2a1d12"), 3.0 if big else 1.6, true)
		var red := PackedVector2Array()
		for i in 11: red.append(c + Vector2(sin(lerpf(0.5, 0.95, i / 10.0)), -cos(lerpf(0.5, 0.95, i / 10.0))) * 112)
		n.draw_polyline(red, Color("#a02a17"), 12.0, true)
		n.draw_string(Paint.font("serif_italic"), Vector2(0, 84), "Galvanometer", HORIZONTAL_ALIGNMENT_CENTER, 256, 20, Color("#3a2a1c")))
	var m := StandardMaterial3D.new(); m.albedo_texture = tex; m.roughness = 0.6; mats.gauge = m
	return m

func _build_knife(id: String, x: float, y: float, label: String) -> void:
	_m(U.box(64 * K, 18 * K, 0.014), mats.slate, _plate(Vector2(x, y), 0.007), lid)
	for jx in [x - 20, x + 20]:
		_m(U.box(8 * K, 10 * K, 0.022), mats.bright, _plate(Vector2(jx, y - 11), 0.016), lid)
	var piv := Node3D.new(); lid.add_child(piv); piv.position = _plate(Vector2(x - 20, y - 11), 0.026)
	_m(U.box(42 * K, 6 * K, 0.004), mats.copper, Vector3(21 * K, 0, 0), piv)
	_m(U.cyl(0.006, 0.006, 0.024, 12), mats.black, Vector3(42 * K, 0, 0.012), piv).rotation.x = PI / 2
	_m(U.sphere(0.009, 12, 8), mats.black, Vector3(42 * K, 0, 0.026), piv)
	_m(U.cyl(0.004, 0.004, 0.012, 10), mats.bright, Vector3.ZERO, piv).rotation.x = PI / 2
	knives[id] = piv
	_plate_label(label, _plate(Vector2(x, y + 20 if id != "main" else y - 34), 0.004), lid)

func _fuse_node(small := false) -> Node3D:
	var f := Node3D.new()
	var length := (24 if small else 40) * K; var r := (5 if small else 7) * K
	var g := Node3D.new(); g.name = "Good"; f.add_child(g)
	_m(U.cyl(r, r, length, 14), mats.glass, Vector3.ZERO, g).rotation.z = PI / 2
	_m(U.cyl(0.0006, 0.0006, length, 4), mats.steel, Vector3.ZERO, g).rotation.z = PI / 2
	var b := Node3D.new(); b.name = "Bad"; f.add_child(b); b.visible = false
	_m(U.cyl(r, r, length, 14), mats.soot, Vector3.ZERO, b).rotation.z = PI / 2
	for s in [-1, 1]: _m(U.cyl(r * 1.15, r * 1.15, length * 0.2, 14), mats.bright, Vector3(s * length * 0.55, 0, 0), f).rotation.z = PI / 2
	return f

func _build_jar(j: int) -> Dictionary:
	var x: float = PZ.JX[j]
	var c := _plate(Vector2(x, 269))
	var glass := _m(U.cyl(44 * K, 44 * K, 134 * K, 32), mats.jar, c)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var acid := _m(U.cyl(40 * K, 40 * K, 109 * K, 28), mats.acid, _plate(Vector2(x, 278.5)))
	var plates := []
	for px in [x - 24, x + 24]: plates.append(_m(U.box(12 * K, 128 * K, 0.06), mats.plate, _plate(Vector2(px, 264))))
	_m(U.box(92 * K, 12 * K, 92 * K), mats.slate, _plate(Vector2(x, 202)))
	for t in ["+", "-"]:
		var id := "J%d%s" % [j, t]
		var tp: Vector2 = PZ.term_pos(id)
		_m(U.cyl(6 * K, 7 * K, 14 * K, 12), mats.bright, _plate(tp + Vector2(0, 3)))
		var cap := _m(U.cyl(10.5 * K, 10.5 * K, 5 * K, 18), Mats.col(0xa83224 if t == "+" else 0x1a1714, 0.5), _plate(tp + Vector2(0, -4)))
		var sign_l := Label3D.new(); sign_l.text = "+" if t == "+" else "−"; sign_l.font = Paint.font("mono"); sign_l.font_size = 40
		sign_l.pixel_size = 0.0004; sign_l.modulate = Color(0.95, 0.9, 0.8); sign_l.position = _plate(tp + Vector2(0, 14), 46 * K + 0.001)
		rig.add_child(sign_l)
	var salt := Node3D.new(); rig.add_child(salt)
	for k in 8: _m(U.sphere(0.004 + (k % 3) * 0.002, 8, 6), mats.salt, _plate(Vector2(x - 30 + (k * 23) % 60, 326 + (k % 3) * 3), -0.02 + (k % 4) * 0.012), salt)
	var tag := _card_tag("DRY", _plate(Vector2(x, 214), 46 * K + 0.004))
	return {"acid": acid, "plates": plates, "salt": salt, "tag": tag}

func _slip_tex() -> Texture2D:
	return Paint.texture(Vector2i(104, 136), func(n: Node2D):
		n.draw_rect(Rect2(0, 0, 104, 136), Color("#e9dfc6"))
		n.draw_rect(Rect2(0, 0, 104, 136), Color("#8a7458"), false, 2.0)
		for i in 6: n.draw_line(Vector2(12, 24 + i * 16), Vector2(88 - (i % 3) * 12, 24 + i * 16), Color(0.17, 0.125, 0.086, 0.5), 2.0)
		for c in [Vector2(42, 104), Vector2(68, 94), Vector2(52, 84)]: n.draw_arc(c, 14, 0, TAU, 24, Color(0.6, 0.17, 0.1, 0.6), 3.0, true))

# ---------------------------------------------------------------------------------------------- following the state

func _sync() -> void:
	var p: Dictionary = PZ.P()
	var B: Dictionary = PZ.battery_state()
	var e: Dictionary = PZ.battery_eval(B)
	# the needles swing toward their readings
	for id in gauges:
		var val: float = (e.rb if id == "b" else e.rd) / 2.0
		var want := clampf(-1.0 + val * 1.68, -1.3, 1.2)
		var piv: Node3D = gauges[id]
		piv.rotation.z = lerpf(piv.rotation.z, -want, 1.0 - exp(-get_process_delta_time() * 9.5))
	# the knife switches: closed lies flat, open stands up
	for id in knives:
		var closed: bool = B.main if id == "main" else B.sw[id]
		var a := 0.0 if closed else -1.1
		# (in your hand it follows the hand; let go, it falls home or springs open: it is not put there)
		if PZ.bp_knife != null and PZ.bp_knife.id == id: (knives[id] as Node3D).rotation.z = -PZ.bp_knife.a
		else: (knives[id] as Node3D).rotation.z = lerpf((knives[id] as Node3D).rotation.z, -a, 1.0 - exp(-get_process_delta_time() * 20.0))
	# the fuse, in its holder or in your hand
	fuse.visible = not B.fuse_out
	var fp := Vector2(360, 128)
	if PZ.bp_item != null and PZ.bp_item.what == "fuse": fp = PZ.bp_item.p
	fuse.position = _plate(fp, 0.03)
	fuse.get_node("Good").visible = B.fuse; fuse.get_node("Bad").visible = not B.fuse
	for i in spares.size():
		var sp: Node3D = spares[i]
		sp.visible = i < B.spares
		var sc := Vector2(272 - 18 + i * 18, 44)
		if PZ.bp_item != null and PZ.bp_item.what == "spare" and i == B.spares - 1: sc = PZ.bp_item.p
		sp.position = _plate(sc, 0.022)
	# the jars
	for j in jars.size():
		var dry: bool = j == 2 and not p.get("jarFull", false)
		var jd: Dictionary = jars[j]
		(jd.acid as Node3D).visible = not dry
		(jd.salt as Node3D).visible = dry
		(jd.tag as Node3D).visible = dry
		for pl in jd.plates: (pl as MeshInstance3D).material_override = mats.plate_dry if dry else mats.plate
	for k in crust.size(): crust[k].visible = k < B.crust * 6
	# the wires and their lugs
	var sig := ""
	for w in B.wires:
		for k in PZ.wire_ends(w): sig += str(w[k]) + ";"
	if PZ.bp_dragging != null: sig += str(PZ.bp_dragging.p)
	if sig != _wire_sig:
		_wire_sig = sig
		for w in B.wires: _lay_wire(w)
	for w in B.wires:
		for k in PZ.wire_ends(w):
			var lug: Node3D = lugs[w.id + ":" + k]
			var pos: Vector2 = PZ._end_pos(w[k]) + (Vector2(0, -14) if PZ.on_term(w[k]) else Vector2.ZERO)
			if PZ.bp_dragging != null and is_same(PZ.bp_dragging.w, w) and PZ.bp_dragging.k == k: pos = PZ.bp_dragging.p
			lug.position = _on_crate(pos, 0.018) if pos.y > JAR_FLOOR - 4 else _plate(pos, 0.018)
			lug.get_node("Sel").visible = PZ.bp_sel != null and is_same(PZ.bp_sel.w, w) and PZ.bp_sel.k == k
	# what you have to hand
	rag.visible = p.get("rag", false)
	canteen.visible = p.get("canteen", false) and not p.get("jarFull", false)
	_hang(rag, "rag", Vector2(140, 416))
	_hang(canteen, "canteen", Vector2(240, 416))

## on its nail, or in your hand (then on the working plane, a little in front)
func _hang(n: Node3D, what: String, home: Vector2) -> void:
	if PZ.bp_item != null and PZ.bp_item.what == what:
		if n.get_parent() != rig: n.reparent(rig, true); n.scale = Vector3.ONE
		_carry(n, _plate(PZ.bp_item.p, 0.05), Vector3(0, 0, 0.3))
	else:
		if n.get_parent() != front: n.reparent(front, true); n.scale = Vector3.ONE
		_carry(n, _plate(home, 0.016), Vector3.ZERO)

## taken up and hung back in a quick movement, not from one frame to the next
func _carry(n: Node3D, to: Vector3, turn: Vector3) -> void:
	var k := 1.0 - exp(-get_process_delta_time() * 22.0)
	n.position = n.position.lerp(to, k)
	n.quaternion = n.quaternion.slerp(Quaternion.from_euler(turn), k)

## a lead or a jumper: a rubber or copper cable along the panel's curve, sagging out in front of the jars
func _lay_wire(w: Dictionary) -> void:
	var pts: PackedVector2Array = PZ._wire_pts(w)
	var p3 := []
	for i in pts.size():
		var u := float(i) / (pts.size() - 1)
		p3.append(_on_crate(pts[i]) if pts[i].y > JAR_FLOOR - 4 else _plate(pts[i], 0.012 + sin(u * PI) * 0.05))
	var mi: MeshInstance3D = wires.get(w.id)
	if mi == null:
		mi = MeshInstance3D.new(); rig.add_child(mi); wires[w.id] = mi
		mi.material_override = mats.wire_cu if not w.has("lead") else (mats.wire_red if w.pol == "+" else mats.wire_blk)
	mi.mesh = U.tube_through(p3, 0.0042 if w.has("lead") else 0.0032, 40, 8)

# -------------------------------------------------------------------------------------------------- input

func _hover(m: Vector2) -> void:
	var q := _to_panel(m)
	var B: Dictionary = PZ.battery_state()
	var label := ""
	for k in [["main", 360, 86, "The main switch"], ["b", 70, 158, "The Bed switch"], ["d", 650, 158, "The Designer switch"]]:
		var closed: bool = B.main if k[0] == "main" else B.sw[k[0]]
		var a := 0.0 if closed else -1.1
		if q.distance_to(Vector2(k[1] - 20, k[2] - 11) + Vector2(cos(a), sin(a)) * 42) < 16: label = k[3]
	if label == "":
		for w in B.wires:
			for kk in PZ.wire_ends(w):
				var pos: Vector2 = PZ._end_pos(w[kk]) + (Vector2(0, -14) if PZ.on_term(w[kk]) else Vector2.ZERO)
				if q.distance_to(pos) < 12: label = ("The Bed’s " if w.get("lead", "") == "b" else ("The Designer’s " if w.has("lead") else "A copper jumper")) + ((" + lead" if w.pol == "+" else " − lead") if w.has("lead") else "")
	if label == "":
		if q.distance_to(Vector2(360, 128)) < 20 and not B.fuse_out: label = "The fuse"
		elif Rect2(236, 26, 72, 38).has_point(q): label = "The spare fuses"
		elif Rect2(644, 26, 58, 74).has_point(q): label = "A slip of paper"
		elif q.distance_to(Vector2(140, 416)) < 22 and PZ.P().get("rag", false): label = "The Officer’s rag"
		elif q.distance_to(Vector2(240, 416)) < 22 and PZ.P().get("canteen", false) and not PZ.P().get("jarFull", false): label = "The Soldier’s canteen"
		else:
			for t in PZ.TERMS:
				if q.distance_to(PZ.term_pos(t)) < 12: label = "A terminal (%s)" % ("+" if t[2] == "+" else "−")
	_prompt(label)

# --------------------------------------------------------------------------------- testing (run with --batterytest)

func _at(q: Vector2) -> Vector2: return _screen(_plate(q))

func _lug_q(id: String, k: String) -> Vector2:
	for w in PZ.battery_state().wires:
		if w.id == id: return PZ._end_pos(w[k]) + (Vector2(0, -14) if PZ.on_term(w[k]) else Vector2.ZERO)
	return Vector2.ZERO

func selftest(prefix: String) -> void:
	var tree := get_tree()
	await _wait_running()
	var p: Dictionary = PZ.P(); var B: Dictionary = PZ.battery_state()
	await _snap(prefix, "1_open")
	# open the main switch: its handle from flat to standing
	var mp := Vector2(340, 75)
	await _drag([_at(mp + Vector2(42, 0)), _at(mp + Vector2(cos(-1.1), sin(-1.1)) * 42)])
	print("[bat] main=", B.main)
	# the canteen into the dry jar, the rag over the crusted terminal
	p.canteen = true; p.rag = true; PZ.pv.refresh()
	for i in 3: await tree.process_frame
	await _drag([_at(Vector2(240, 416)), _at(Vector2(470, 270))])
	print("[bat] jarFull=", p.get("jarFull", false))
	var t1: Vector2 = PZ.term_pos("J1+")
	var rub := [_at(Vector2(140, 416)), _at(t1)]
	for i in 40: rub.append(_at(t1 + Vector2(14 if i % 2 == 0 else -14, 0)))
	await _drag(rub)
	print("[bat] crust=", B.crust)
	await _snap(prefix, "2_cleaned")
	# the wiring: each end to its terminal
	for mv in [["j1", "b", "J1+"], ["b-", "end", "J1-"], ["d+", "end", "J2+"], ["j2", "a", "J2-"], ["j2", "b", "J3+"], ["d-", "end", "J3-"]]:
		await _drag([_at(_lug_q(mv[0], mv[1])), _at(PZ.term_pos(mv[2]))])
	var e: Dictionary = PZ.battery_eval(B)
	print("[bat] bed v=", e.b.v, " designer v=", e.d.v)
	await _snap(prefix, "3_wired")
	# the Bed and Designer switches down, then the main
	for k in [[70, 158], [650, 158]]:
		var piv := Vector2(k[0] - 20, k[1] - 11)
		await _drag([_at(piv + Vector2(cos(-1.1), sin(-1.1)) * 42), _at(piv + Vector2(42, 0))])
	await _drag([_at(mp + Vector2(cos(-1.1), sin(-1.1)) * 42), _at(mp + Vector2(42, 0))])
	await tree.create_timer(0.8).timeout
	await _snap(prefix, "4_live")
	print("[bat] hint: ", PZ.hint_l.text)
	await tree.create_timer(2.0).timeout
	print("[bat] PASS" if PZ.result == "wired" else "[bat] FAIL (result %s)" % str(PZ.result))
	tree.quit()
