class_name DesignerWork
extends PanelWork
## Repairing the Designer with your hands on the machine itself instead of on a drawn panel.
## The view moves to stand at the Designer's front. Its inspection hatch hangs open on its hinge, and behind it is the
## real gear train: the drive with its crank, the big cog, the empty axle, the drum gear with its red mark and the
## paper drum beside it, and the engaging lever. Below runs a tool ledge with the loose cogs, the oil can, the old
## Commandant's drawing, and two things that are not cogs. You lift cogs off and onto axles, turn the crank, carry the
## oil can over the dry bearings (each has a small card tied to it), lay the drawing on the drum and pull the lever.
##
## The rules stay in puzzles.gd: its gears panel is opened as usual but kept out of sight, and every press, move and
## release here is passed to it in its own coordinates. This script only draws its state in the world, and maps
## the mouse onto the plate behind the cogs (or onto the ledge, for things lying there).

const K := 0.0018                 # metres per panel unit
const CENTRE := Vector2(320, 200) # the panel point at the middle of the hatch
const PLATE_Z := 0.65             # the gear train's plane, in front of the Designer's face
const LEDGE_PIVOT := Vector3(0, -0.4, -0.04)   # the ledge's back edge, below the hatch (in the rig's frame)
const LEDGE_TILT := 0.62          # it slopes down toward you, like a tool tray, so what lies on it shows
const PICK_PX := 34.0
var _hidden_gears: Array = []
var _press_item := ""             # a ledge item being carried (its press went in at its ledge spot)
# the world pieces
var cogs := {}                    # cog id -> Node3D (one of each; shown where the state says it is)
var axle_caps := {}               # axle -> {"cap": MeshInstance3D, "tag": Node3D, "glow": MeshInstance3D}
var drive: Node3D
var drum_gear: Node3D
var drum: Node3D
var sleeve: MeshInstance3D
var lever: Node3D
var can: Node3D
var can_level: MeshInstance3D
var paper: Node3D
var apple: Node3D
var spool: Node3D
var note: Label3D
var drops: Array[MeshInstance3D] = []
var fill: MeshInstance3D
var _fill_step := -1

func _setup() -> void:
	title = "THE DESIGNER"; px_m = K; centre_px = CENTRE
	var more := {"rust": Mats.col(0x6a3518, 0.95, 0.2), "oiled": Mats.col(0x1e1710, 0.12, 0.7), "worn": Mats.col(0x8a6a34, 0.55, 0.85),
			"tin": Mats.col(0x5d6a4a, 0.45, 0.35), "tin_dark": Mats.col(0x3a4230, 0.6, 0.3),
			"core": Mats.col(0x6b4a2a, 0.9), "thread": Mats.col(0x8a7a62, 0.85)}
	for k in more: mats[k] = more[k]
	var paper_m := StandardMaterial3D.new(); paper_m.albedo_texture = _drawing_tex(); paper_m.roughness = 0.95
	paper_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats.paper = paper_m
	var oil := StandardMaterial3D.new(); oil.albedo_color = Color(0.85, 0.55, 0.15); oil.metallic = 0.2; oil.roughness = 0.05
	oil.emission_enabled = true; oil.emission = Color(0.6, 0.35, 0.05); oil.emission_energy_multiplier = 0.6
	mats.oil = oil

func _cleanup() -> void:
	for g in _hidden_gears: if is_instance_valid(g): g.visible = true
	_hidden_gears.clear()
	cogs.clear(); axle_caps.clear(); drops.clear()

# ------------------------------------------------------------------------------------------------ coordinates

func _axle(k: String) -> Vector2: return Vector2(PZ.AX[k].x, PZ.AX[k].y)

func _view() -> Array: return [Vector3(0.0, -0.1, 1.62), Vector3(0.0, -0.27, 0.0)]

# -------------------------------------------------------------------------------------------------- the pieces

func _build() -> void:
	var designer: Node3D = G.app.designer
	rig = Node3D.new(); rig.name = "DesignerWork"; designer.add_child(rig); rig.position = Vector3(0, 0, PLATE_Z)
	# the decorative train on the face would sit where the hatch opens
	_hidden_gears.clear()
	for e in G.app.gears:
		var g: Node3D = e.g
		if e.front and g.visible and not e.loose: g.visible = false; _hidden_gears.append(g)
	# light thrown up into the open hatch off the bright sand below (the Designer's face is otherwise in its own shade)
	var lamp := OmniLight3D.new(); lamp.position = Vector3(0.1, -0.1, 0.9); lamp.omni_range = 2.6; lamp.light_energy = 1.6
	lamp.light_color = Color(1.0, 0.92, 0.8); lamp.shadow_enabled = true; rig.add_child(lamp)
	var fill_l := OmniLight3D.new(); fill_l.position = Vector3(-0.5, 0.3, 0.7); fill_l.omni_range = 2.0; fill_l.light_energy = 0.5
	fill_l.light_color = Color(0.85, 0.9, 1.0); rig.add_child(fill_l)
	# the hatch: a dark recess with the cover swung open on its hinge
	var w := 640.0 * K; var top := 0.31; var bot := -0.2
	_m(U.box(w + 0.03, top - bot + 0.03, 0.012), mats.iron, Vector3(0, (top + bot) * 0.5, -0.05))
	for y in [top + 0.012, bot - 0.012]: _m(U.box(w + 0.06, 0.02, 0.03), mats.gold, Vector3(0, y, -0.04))
	for x in [-w * 0.5 - 0.02, w * 0.5 + 0.02]: _m(U.box(0.02, top - bot + 0.06, 0.03), mats.gold, Vector3(x, (top + bot) * 0.5, -0.04))
	var hinge := Node3D.new(); rig.add_child(hinge); hinge.position = Vector3(-w * 0.5 - 0.03, (top + bot) * 0.5, -0.03)
	hinge.rotation.y = -1.95
	var cover := _m(U.box(w * 0.5, top - bot + 0.02, 0.012), Mats.get_mat("brass_plate"), Vector3(w * 0.25, 0, 0), hinge)
	cover.position.z = 0.006
	for y in [-0.18, 0.0, 0.18]: _m(U.cyl(0.008, 0.008, 0.04, 10), mats.steel, Vector3(0, y, 0), hinge)
	# the axles and their bearings: a cap on each axle's end, rust in it while it is dry
	for k in ["D", "A", "B", "R"]:
		var c := _plate(_axle(k))
		var pin := _m(U.cyl(0.007, 0.007, 0.09, 12), mats.steel, c + Vector3(0, 0, -0.01)); pin.rotation.x = PI / 2
		var cap := _m(U.cyl(0.016, 0.016, 0.012, 20), mats.rust, c + Vector3(0, 0, 0.034)); cap.rotation.x = PI / 2
		var glow := _m(U.torus(0.03, 0.0035, 6, 32), mats.glow, c + Vector3(0, 0, 0.04)); glow.visible = false
		# a card tied to each dry bearing, "DRY" written on it in red pencil
		var tag := Node3D.new(); rig.add_child(tag); tag.position = c + Vector3(0.0, -0.02, 0.045)
		_m(U.cyl(0.0009, 0.0009, 0.026, 4), mats.card, Vector3(0, -0.013, 0), tag)
		_m(U.box(0.05, 0.026, 0.0015), mats.card, Vector3(0, -0.038, 0), tag)
		var tl := Label3D.new(); tl.text = "DRY"; tl.font = Paint.font("serif_italic"); tl.font_size = 48; tl.pixel_size = 0.00042
		tl.modulate = Color(0.6, 0.12, 0.06); tl.outline_size = 0; tl.position = Vector3(0, -0.038, 0.0012); tl.double_sided = false
		tag.add_child(tl); tag.rotation.z = 0.12
		axle_caps[k] = {"cap": cap, "tag": tag, "glow": glow}
	# the drive (12 teeth) with its crank, and the drum's gear (16) with its red mark
	drive = _cog_node(12, "", mats.brass); rig.add_child(drive)
	var arm := _m(U.box(58.0 * K, 0.012, 0.008), mats.steel, Vector3(29.0 * K, 0, 0.03), drive)
	var handle := _m(U.cyl(0.011, 0.011, 0.06, 12), mats.wood, Vector3(58.0 * K, 0, 0.06), drive); handle.rotation.x = PI / 2
	drum_gear = _cog_node(16, "", mats.worn); rig.add_child(drum_gear)
	var mk := Node3D.new(); drum_gear.add_child(mk); mk.rotation.z = -deg_to_rad(PZ.MARK)
	_m(U.box(60.0 * K, 0.008, 0.004), mats.red, Vector3(30.0 * K, 0, 0.018), mk)
	# the pointer for the first line, with its plate
	var tip := _plate(Vector2(384, 82), 0.01)
	var ptr := _m(U.cyl(0.0, 0.012, 0.024, 3), mats.bright, tip + Vector3(0, 0.012, 0)); ptr.rotation.z = PI
	_plate_label("FIRST LINE", _plate(Vector2(384, 58), -0.01))
	_plate_label("DRIVE", _plate(Vector2(110, 292), -0.01))
	_plate_label("ENGAGE", _plate(Vector2(606, 300), -0.01))
	# the paper drum, turned through a shaft from the drum gear
	var dc := _plate(Vector2(540, 165), 0.02)
	drum = Node3D.new(); rig.add_child(drum); drum.position = dc
	_m(U.cyl(0.055, 0.055, 0.32, 32), mats.wood, Vector3.ZERO, drum)
	for y in [-0.165, 0.165]: _m(U.cyl(0.062, 0.062, 0.012, 32), mats.brass, Vector3(0, y, 0), drum)
	var sl := CylinderMesh.new(); sl.top_radius = 0.0575; sl.bottom_radius = 0.0575; sl.height = 0.29; sl.cap_top = false; sl.cap_bottom = false
	sl.radial_segments = 40
	sleeve = _m(sl, mats.paper, Vector3.ZERO, drum)
	var shaft_a := _plate(_axle("R"), 0.02); var shaft_b := dc + Vector3(-0.055, 0, 0)
	var shaft := _m(U.cyl(0.006, 0.006, shaft_a.distance_to(shaft_b), 10), mats.steel, (shaft_a + shaft_b) * 0.5); shaft.rotation.z = PI / 2
	_plate_label("DRUM", _plate(Vector2(530, 280), -0.01))
	# the engaging lever
	lever = Node3D.new(); rig.add_child(lever); lever.position = _plate(PZ.LEVER, 0.02)
	_m(U.box(0.04, 0.034, 0.02), mats.iron, lever.position + Vector3(0, 0, -0.012))
	_m(U.cyl(0.006, 0.006, 52.0 * K, 10), mats.bright, Vector3(26.0 * K, 0, 0), lever).rotation.z = PI / 2
	_m(U.sphere(0.014, 14, 8), Mats.get_mat("rubber"), Vector3(52.0 * K, 0, 0), lever)
	# the ledge, and what lies on it
	var ledge_n := Node3D.new(); rig.add_child(ledge_n); ledge_n.transform = Transform3D(_lb(), LEDGE_PIVOT)
	_m(U.box(1.98, 0.024, 0.3), mats.wood, Vector3(0, -0.012, 0.15), ledge_n)
	_m(U.box(1.98, 0.04, 0.014), mats.wood, Vector3(0, 0.008, 0.3), ledge_n)          # the lip along its front
	for x in [-0.8, 0.0, 0.8]: _m(U.box(0.02, 0.1, 0.16), mats.iron, Vector3(x, -0.07, 0.08), ledge_n)
	for id in PZ.GT: cogs[id] = _cog_node(PZ.GT[id], id, mats.gold if id == "s18" else (mats.worn if id == "w18" else mats.brass)); rig.add_child(cogs[id])
	can = _build_can(); rig.add_child(can)
	paper = Node3D.new(); rig.add_child(paper)
	_m(U.box(0.13, 0.17, 0.002), mats.paper, Vector3.ZERO, paper)
	apple = Node3D.new(); rig.add_child(apple)
	var ac := _m(U.sphere(0.018, 12, 8), mats.core, Vector3.ZERO, apple); ac.scale = Vector3(0.8, 1.15, 0.8)
	_m(U.cyl(0.0015, 0.0015, 0.016, 4), mats.core, Vector3(0, 0.024, 0), apple)
	spool = Node3D.new(); rig.add_child(spool)
	var star := PackedVector2Array()
	for i in 10: star.append(Vector2(cos(i / 10.0 * TAU), sin(i / 10.0 * TAU)) * (0.034 if i % 2 == 0 else 0.015))
	_m(_extrude(star, 0.012), mats.thread, Vector3.ZERO, spool)
	_m(U.cyl(0.003, 0.003, 0.07, 6), mats.wood, Vector3(0, 0, 0.008), spool).rotation.z = 0.5
	# where the oil can should be, when it is not here
	note = Label3D.new(); note.font = Paint.font("serif_italic"); note.font_size = 40; note.pixel_size = 0.0006
	note.text = "oil can:\non the sand"; note.modulate = Color(0.95, 0.92, 0.84, 0.9); note.outline_size = 0
	rig.add_child(note)
	# the oil, while it pours
	for i in 3:
		var dmi := _m(U.sphere(0.0045, 8, 6), mats.oil, Vector3.ZERO); dmi.visible = false; drops.append(dmi)
	fill = _m(U.torus(0.024, 0.0045, 6, 8, 0.1), mats.oil, Vector3.ZERO); fill.visible = false

## a cog cut from the same tooth profile the rules use, three teeth sheared off the worn one
func _cog_node(n: int, id: String, mat: Material) -> Node3D:
	var g := Node3D.new()
	var prof: PackedVector2Array = PZ._gear_path(n, [2, 3, 4] if id == "w18" else [])
	var pts := PackedVector2Array()
	for q in prof: pts.append(Vector2(q.x * K, -q.y * K))
	_m(_extrude(pts, 0.016), mat, Vector3.ZERO, g)
	var r := n * 4.0 * K
	_m(U.cyl(maxf(0.016, r * 0.32), maxf(0.016, r * 0.32), 0.026, 24), mat, Vector3.ZERO, g).rotation.x = PI / 2
	if n >= 12:
		for h in 5:
			var a := h / 5.0 * TAU
			_m(U.cyl(0.004, 0.004, 0.02, 8), mats.iron, Vector3(cos(a), sin(a), 0) * r * 0.58, g).rotation.x = PI / 2
	return g

func _build_can() -> Node3D:
	var c := Node3D.new()
	_m(U.cyl(0.022, 0.048, 0.07, 24), mats.tin, Vector3(0, 0.035, 0), c)
	_m(U.cyl(0.05, 0.05, 0.008, 24), mats.tin_dark, Vector3(0, 0.004, 0), c)
	_m(U.cyl(0.014, 0.018, 0.016, 16), mats.tin_dark, Vector3(0, 0.076, 0), c)
	var sp := _m(U.cyl(0.0035, 0.006, 0.15, 8), mats.steel, Vector3(0.07, 0.11, 0), c); sp.rotation.z = -1.0
	var hd := _m(U.torus(0.026, 0.005, 6, 16, PI * 1.1), mats.tin_dark, Vector3(-0.045, 0.05, 0), c); hd.rotation.z = PI * 0.45
	can_level = _m(U.box(0.012, 0.04, 0.004), mats.oil, Vector3(0, 0.03, 0.036), c); can_level.rotation.x = -0.32
	return c

## the spout's end, in the can's frame
const SPOUT_TIP := Vector3(0.134, 0.153, 0)

func _drawing_tex() -> Texture2D:
	return Paint.texture(Vector2i(256, 320), func(n: Node2D):
		n.draw_rect(Rect2(0, 0, 256, 320), Color("#efe6d0"))
		for i in 13:
			var pts := PackedVector2Array()
			for s in 41:
				var u := s / 40.0
				pts.append(Vector2(14 + u * 228, 24 + i * 22 + sin(u * TAU * (1.0 + i % 3)) * (5 + i % 4) + sin(u * 37.0 + i) * 2.0))
			n.draw_polyline(pts, Color(0.17, 0.125, 0.086, 0.6), 1.6, true))

# ---------------------------------------------------------------------------------------------- following the state

## where each thing on the ledge lies (in the rig's frame): cogs along the back, the rest along the front right
func _ledge_layout() -> Dictionary:
	var p: Dictionary = PZ.P()
	var out := {}
	var x := -0.9
	for g in p.tray:
		var r: float = PZ.GT[g] * 4.0 * K + 0.008
		x += r
		out["cog:" + g] = _on_ledge(Vector3(x, 0.01, 0.12))
		x += r + 0.02
	out["apple"] = _on_ledge(Vector3(0.4, 0.02, 0.2))
	out["spool"] = _on_ledge(Vector3(0.51, 0.008, 0.19))
	out["oil"] = _on_ledge(Vector3(0.66, 0.001, 0.16))
	out["drawing"] = _on_ledge(Vector3(0.85, 0.003, 0.15))
	return out

func _lb() -> Basis: return Basis(Vector3.RIGHT, LEDGE_TILT)
func _on_ledge(v: Vector3) -> Vector3: return LEDGE_PIVOT + _lb() * v

## the panel point each ledge item answers to (where the rules keep it in the tray)
func _ledge_panel(item: String) -> Vector2:
	var p: Dictionary = PZ.P()
	if item.begins_with("cog:"):
		var i: int = p.tray.find(item.substr(4))
		return Vector2(60 + i * 64, PZ.SHELF_Y + 4)
	match item:
		"oil": return PZ.OIL_HOME
		"drawing": return Vector2(590, PZ.SHELF_Y)
		"apple": return Vector2(60 + p.tray.size() * 64 + 6, PZ.SHELF_Y + 2)
		"spool": return Vector2(60 + p.tray.size() * 64 + 58, PZ.SHELF_Y + 2)
	return Vector2(-999, -999)

func _sync() -> void:
	var p: Dictionary = PZ.P()
	var drag = PZ.gp_drag
	var t := U.now_ms() / 1000.0
	# the drive and the drum gear
	drive.position = _plate(_axle("D"))
	drive.rotation.z = -deg_to_rad(p.spin.D)
	drum_gear.position = _plate(_axle("R"))
	drum_gear.rotation.z = -deg_to_rad(p.spin.R)
	drum.rotation.y = -deg_to_rad(p.spin.R) * 0.6
	sleeve.visible = p.get("clipped", false)
	# every cog: on an axle, in your hand, on the ledge, or nowhere (it is not in this game)
	var ledge := _ledge_layout()
	var placed := {}
	for k in ["A", "B"]:
		var id = p.ax[k]
		if id == null: continue
		if drag != null and drag.what == "cog" and drag.get("from", "") == k: continue
		var g: Node3D = cogs[id]
		g.position = _plate(_axle(k)); g.rotation = Vector3(0, 0, -deg_to_rad(p.spin[k])); placed[id] = true
	for id in cogs:
		var g: Node3D = cogs[id]
		if drag != null and drag.what == "cog" and drag.id == id:
			g.position = _plate(drag.p, 0.06); g.rotation = Vector3(0, 0, sin(t * 2.0) * 0.05); placed[id] = true
		elif not placed.has(id) and ledge.has("cog:" + id):
			g.transform = Transform3D(_lb() * Basis(Vector3.RIGHT, -PI / 2), ledge["cog:" + id]); placed[id] = true
		g.visible = placed.has(id)
	# the bearings
	var holding_can: bool = drag != null and drag.what == "oil"
	for k in axle_caps:
		var e: Dictionary = axle_caps[k]
		var dry: bool = p.dry.get(k, false)
		(e.cap as MeshInstance3D).material_override = mats.rust if dry else mats.oiled
		(e.tag as Node3D).visible = dry
		(e.tag as Node3D).rotation.z = 0.12 + sin(t * 1.3 + k.unicode_at(0)) * 0.04
		var gl: MeshInstance3D = e.glow
		gl.visible = dry and holding_can
		if gl.visible: gl.scale = Vector3.ONE * (1.0 + 0.12 * (0.5 + 0.5 * sin(t * 6.0)))
	# the lever
	var la := -60.0
	if drag != null and drag.what == "lever": la = drag.a
	elif PZ.gp_closing: la = 20.0
	lever.rotation.z = -deg_to_rad(la)
	# the drawing
	if p.get("clipped", false): paper.visible = false
	else:
		paper.visible = true
		if drag != null and drag.what == "drawing":
			paper.position = _plate(drag.p, 0.07); paper.rotation = Vector3(0, 0, 0.1)
		else:
			paper.transform = Transform3D(_lb() * Basis(Vector3.UP, 0.2) * Basis(Vector3.RIGHT, -PI / 2), ledge["drawing"])
	apple.transform = Transform3D(_lb(), ledge["apple"])
	spool.transform = Transform3D(_lb() * Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, -PI / 2), ledge["spool"])
	# the oil can
	_oil_can(p, drag, ledge, t)

func _oil_can(p: Dictionary, drag, ledge: Dictionary, t: float) -> void:
	var have: bool = p.has("oil")
	note.visible = not have and PZ._any_dry()
	note.transform = Transform3D(_lb() * Basis(Vector3.RIGHT, -PI / 2), _on_ledge(Vector3(0.66, 0.003, 0.17)))
	can.visible = have
	for d in drops: d.visible = false
	fill.visible = false
	if not have: return
	can_level.scale.y = maxf(0.05, clampf(p.oil / 3.0, 0.0, 1.0))
	if drag == null or drag.what != "oil":
		can.transform = Transform3D(_lb() * Basis(Vector3.UP, -0.5), ledge["oil"])
		return
	var k: String = drag.get("over", "")
	if k == "":
		can.position = _plate(drag.p, 0.1) + Vector3(0, -0.04, 0); can.rotation = Vector3(0, 0, 0.15)
		return
	# over a bearing: tipped forward, the spout's end just above the cap
	var cap := _plate(_axle(k), 0.045)
	var tilt := -0.9
	var tip_local := Basis(Vector3(0, 0, 1), tilt) * SPOUT_TIP
	can.rotation = Vector3(0, 0, tilt)
	can.position = cap + Vector3(0, 0.05, 0.0) - tip_local
	if not (p.dry.get(k, false) and p.oil > 0): return
	var tip := cap + Vector3(0, 0.05, 0)
	for i in 3:
		var ph := fposmod(t * 2.6 + i / 3.0, 1.0)
		drops[i].visible = true; drops[i].position = tip.lerp(cap + Vector3(0, 0.012, 0), ph)
	var step := int(clampf(drag.get("pour", 0.0), 0.0, 1.0) * 16.0)
	if step != _fill_step:
		_fill_step = step
		fill.mesh = U.torus(0.024, 0.0045, 6, maxi(4, step * 2), maxf(0.05, TAU * step / 16.0))
	fill.visible = step > 0
	fill.position = cap; fill.rotation = Vector3(0, 0, PI / 2)

# -------------------------------------------------------------------------------------------------- input

## a ledge item under the cursor, by its place on screen
func _ledge_pick(m: Vector2) -> String:
	var p: Dictionary = PZ.P()
	var ledge := _ledge_layout()
	var best := ""; var bd := PICK_PX
	for item in ledge:
		if item == "oil" and not p.has("oil"): continue
		if item == "drawing" and p.get("clipped", false): continue
		var d: float = _screen(ledge[item]).distance_to(m)
		var reach := PICK_PX
		if item.begins_with("cog:"): reach = maxf(PICK_PX, PZ.GT[item.substr(4)] * 4.0 * K * 520.0)
		if d < reach and d < bd + (reach - PICK_PX): bd = d; best = item
	if best == "" and not p.has("oil") and _screen(ledge["oil"]).distance_to(m) < PICK_PX: best = "oil_missing"
	return best

func mouse_button(m: Vector2, pressed: bool) -> void:
	if pressed:
		_down = true
		var item := _ledge_pick(m)
		if item == "oil_missing":
			PZ.hint("The oil can is down on the sand, by the brass wheel. Climb down and fetch it."); return
		if item != "":
			_press_item = item
			PZ._ev_button(_ledge_panel(item), true)
			PZ._ev_move(_to_panel(m))
			return
		_press_item = ""
		PZ._ev_button(_to_panel(m), true)
	else:
		if not _down: return
		_down = false
		var q := _to_panel(m)
		# let go of a cog over the ledge and it goes back to the tray
		if _press_item.begins_with("cog:") or (PZ.gp_drag != null and PZ.gp_drag.what == "cog"):
			if _over_ledge(m): q = Vector2(320, PZ.SHELF_Y)
		PZ._ev_button(q, false)
		_press_item = ""

func mouse_move(m: Vector2) -> void:
	PZ._ev_move(_to_panel(m))
	if not _down: _hover(m)

func _over_ledge(m: Vector2) -> bool:
	var a := _screen(_on_ledge(Vector3(-0.99, 0, 0.0))); var b := _screen(_on_ledge(Vector3(0.99, 0, 0.0)))
	return m.y > minf(a.y, b.y) - 20

func _hover(m: Vector2) -> void:
	var item := _ledge_pick(m)
	var label := ""
	match item:
		"oil": label = "The oil can"
		"oil_missing": label = "Where the oil can goes"
		"drawing": label = "The old Commandant’s drawing"
		"apple", "spool": label = "Something that is not a cog"
		"": pass
		_: label = "A %d-tooth cog" % PZ.GT[item.substr(4)]
	if item == "":
		var q := _to_panel(m)
		var D := _axle("D"); var ca := deg_to_rad(PZ.P().spin.D)
		if q.distance_to(D + Vector2(cos(ca), sin(ca)) * 58) < 18: label = "The crank"
		elif q.distance_to(PZ.LEVER + Vector2(cos(deg_to_rad(-60.0)), sin(deg_to_rad(-60.0))) * 52) < 18: label = "The engaging lever"
		else:
			for k in ["A", "B"]:
				if PZ.P().ax[k] != null and q.distance_to(_axle(k)) < PZ._teeth(k) * 4.0: label = "Lift the cog off"
	_prompt(label)

# --------------------------------------------------------------------------------- testing (run with --designtest)

## the whole repair, with the mouse moved over the real projected positions
func selftest(prefix: String) -> void:
	var tree := get_tree()
	await _wait_running()
	var p: Dictionary = PZ.P()
	await _snap(prefix, "1_open")
	# the 8-tooth pinion from the ledge onto the empty axle
	var g8 := _screen(_ledge_layout()["cog:g8"])
	await _drag([g8, _screen(_plate(_axle("B")))])
	print("[des] B=", p.ax.B, " meshes=", PZ._meshes().ok)
	# the oil can (fetched from the sand), held over each dry bearing
	p.oil = 3; PZ.pv.refresh()
	for i in 3: await tree.process_frame
	for k in ["B", "R"]:
		var from := _screen(_ledge_layout()["oil"] + Vector3(0, 0.04, 0))
		var over := _screen(_plate(_axle(k)))
		var path := [from, over]
		mouse_button(from, true)
		for i in 8: mouse_move(from.lerp(over, (i + 1) / 8.0)); await tree.process_frame
		var t0 := Time.get_ticks_msec()
		var shot := false
		while (Time.get_ticks_msec() - t0) / 1000.0 < 1.25:
			mouse_move(over); await tree.process_frame
			if not shot and (Time.get_ticks_msec() - t0) > 550: shot = true; await _snap(prefix, "2_pour_" + k)
		mouse_button(over, false); await tree.process_frame
		print("[des] oiled ", k, " dry=", p.dry, " oil=", p.oil)
	# the drawing onto the drum
	await _drag([_screen(_ledge_layout()["drawing"]), _screen(_plate(Vector2(540, 165)))])
	print("[des] clipped=", p.get("clipped", false))
	await _snap(prefix, "3_ready")
	# the crank: round by its handle
	var D := _axle("D")
	var a0: float = p.spin.D
	var path := []
	for i in 25:
		var a := deg_to_rad(a0 + i * 9.0)
		path.append(_screen(_plate(D + Vector2(cos(a), sin(a)) * 58)))
	await _drag(path)
	print("[des] spin=", p.spin)
	# the lever, right down
	var lt: Vector2 = PZ.LEVER + Vector2(cos(deg_to_rad(-60.0)), sin(deg_to_rad(-60.0))) * 52
	await _drag([_screen(_plate(lt)), _screen(_plate(PZ.LEVER + Vector2(52, 20)))])
	await tree.create_timer(0.6).timeout
	await _snap(prefix, "4_engage")
	print("[des] hint: ", PZ.hint_l.text)
	var ok: bool = p.ax.B == "g8" and not PZ._any_dry() and p.get("clipped", false) and PZ.hint_l.text.contains("teeth")
	print("[des] PASS" if ok else "[des] FAIL")
	tree.quit()
