class_name Apparatus
extends Node3D
## The machine: the Bed below, the Designer above, the glass Harrow hanging between them on four brass posts,
## with the ladder, battery crate, pit, steering wheel, oil can and the cane chair. Dimensions follow the browser build.

var app: Node3D
var bed: Node3D
var harrow: Node3D
var designer: Node3D
var cotton: MeshInstance3D
var gears := []            # {g, speed, front, r, loose}
var straps := []           # {band, flap}
var strap_chain: Node3D
var ribbons := []
var harrow_cables := []
var cable_y := -1.0
var wheel_base: Node3D
var wheel: Node3D
var battery: Node3D
var pit: Node3D
var oil: Node3D
var chair: Node3D
var ladder_proxy: Node3D
var ladder: Node3D
var flywheel: Node3D
var cuffs := []            # sets of {g, a, b, r}
var _tr_seed := 5
var interact_bodies := []  # StaticBody3D proxies with meta "key"

func tr_() -> float:
	_tr_seed = (_tr_seed * 16807) % 2147483647
	return float(_tr_seed) / 2147483647.0

func M(n: String) -> Material: return Mats.get_mat(n)

func mesh(parent: Node, m: Mesh, mat_name, x := 0.0, y := 0.0, z := 0.0) -> MeshInstance3D:
	var mat: Material = Mats.get_mat(mat_name) if mat_name is String else mat_name
	return U.add(parent, m, mat, Vector3(x, y, z))

## an invisible box the crosshair can find, tagged with what it is
func proxy(parent: Node3D, key: String, size: Vector3, pos: Vector3, shape: Shape3D = null) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 2; b.collision_mask = 0
	b.set_meta("key", key)
	var cs := CollisionShape3D.new()
	if shape == null:
		var bs := BoxShape3D.new(); bs.size = size; shape = bs
	cs.shape = shape
	b.add_child(cs)
	b.position = pos
	parent.add_child(b)
	interact_bodies.append(b)
	return b

func _ready() -> void:
	name = "Apparatus"
	app = U.grp(self, Vector3.ZERO, "App")
	var rivets_app := []
	var rivets_harrow := []

	# ---- the four upright brass rods that glitter in the sun ----
	for xz in [[-1.25, -0.62], [1.25, -0.62], [-1.25, 0.62], [1.25, 0.62]]:
		var x: float = xz[0]; var z: float = xz[1]
		mesh(app, U.cyl(0.042, 0.042, 3.5, 32), "brass_bright", x, 2.3, z)
		for y in [0.62, 2.3, 3.98]:
			mesh(app, U.torus(0.05, 0.014, 10, 32), "gold", x, y, z).rotation.x = PI / 2
		mesh(app, U.cyl(0.07, 0.08, 0.08, 24), "brass", x, 0.58, z)
		mesh(app, U.cyl(0.08, 0.07, 0.08, 24), "brass", x, 4.02, z)

	# ---- the Bed ----
	bed = U.grp(app, Vector3.ZERO, "Bed"); U.dyn(bed)
	mesh(bed, U.box(2.5, 0.32, 1.1), "brass_plate", 0, 0.63, 0)
	for z in [-0.552, 0.552]:
		for y in [0.5, 0.76]: rivet_line(rivets_app, Vector3(-1.22, y, z), Vector3(1.22, y, z), 26, Vector3(0, 0, signf(z)))
	for x in [-1.252, 1.252]:
		for y in [0.5, 0.76]: rivet_line(rivets_app, Vector3(x, y, -0.5), Vector3(x, y, 0.5), 11, Vector3(signf(x), 0, 0))
	mesh(bed, U.box(2.3, 0.14, 1.05), "brass", 0, 0.86, 0)
	for z in [-0.53, 0.53]: mesh(bed, U.box(2.32, 0.03, 0.02), "gold", 0, 0.93, z)
	cotton = mesh(bed, _quilt(2.2, 0.08, 0.95), "cotton", 0, 0.97, 0); U.dyn(cotton)
	for s in [-1, 1]:
		for x in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			gear_at(bed, 0.155, 14, 0.07, x, 0.22, s * 0.66, -0.5, "iron_plain")
			mesh(bed, U.cyl(0.022, 0.022, 0.2, 12), "steel", x, 0.22, s * 0.6).rotation.x = PI / 2
	# tank-tread track shoes running round the wheels
	var shoes := []
	for s in [-1, 1]:
		var x := -1.0
		while x <= 1.0001:
			shoes.append(Transform3D(Basis(), Vector3(x, 0.395, s * 0.66)))
			shoes.append(Transform3D(Basis(), Vector3(x, 0.045, s * 0.66)))
			x += 0.095
		for e in [-1, 1]:
			for k in range(1, 6):
				var a := float(k) / 6.0 * PI
				shoes.append(Transform3D(Basis(Vector3(0, 0, 1), -e * a), Vector3(e * (1.0 + sin(a) * 0.175), 0.22 + cos(a) * 0.175, s * 0.66)))
	U.multimesh(bed, U.box(0.085, 0.024, 0.12), M("iron_plain"), shoes)
	mesh(bed, U.box(0.8, 0.3, 0.7), "iron_plain", -0.15, 0.3, 0)
	for i in 9: mesh(bed, U.box(0.012, 0.26, 0.66), "iron", -0.5 + i * 0.085, 0.31, 0)
	for z in [-0.18, 0.18]: mesh(bed, U.torus(0.1, 0.035, 10, 28), "copper", 0.38, 0.3, z)
	mesh(bed, U.box(0.82, 0.03, 0.72), "gold", -0.15, 0.46, 0)
	flywheel = gear_at(bed, 0.3, 30, 0.06, -1.36, 0.5, 0, 0.9, "brass_bright")
	flywheel.rotation.y = PI / 2
	mesh(bed, U.cyl(0.03, 0.03, 0.24, 12), "steel", -1.27, 0.5, 0).rotation.z = PI / 2
	var strap_m := ShaderMaterial.new(); strap_m.shader = load("res://shaders/strap.gdshader")
	strap_m.set_shader_parameter("grain", Mats.noise(161, 0.08, 4, 256))
	for x in [-0.75, 0.05, 0.72]:
		var band := mesh(bed, U.box(0.07, 0.012, 0.98), strap_m, x, 1.018, 0)
		# an open brass buckle: a rectangular frame with a centre bar and a steel prong through the strap
		var bk := U.grp(bed, Vector3(x, 1.03, 0.38))
		for e in [[0.0, 0.03, 0.09, 0.008], [0.0, -0.03, 0.09, 0.008], [0.041, 0.0, 0.008, 0.068], [-0.041, 0.0, 0.008, 0.068], [0.0, 0.0, 0.09, 0.006]]:
			mesh(bk, U.box(e[2], 0.008, e[3]), "brass_bright", e[0], 0.0, e[1])
		var prong := mesh(bk, U.cyl(0.0025, 0.0025, 0.034, 6), "steel", 0, 0.004, 0.014); prong.rotation.x = PI / 2
		# the keeper loop just past the buckle
		var keeper := mesh(bed, U.box(0.078, 0.016, 0.014), strap_m, x, 1.024, 0.46)
		var flap := mesh(bed, U.box(0.07, 0.42, 0.012), strap_m, x, 0.83, 0.57)
		flap.visible = false
		U.dyn(band); U.dyn(flap); U.dyn(bk); U.dyn(keeper)
		straps.append({"band": band, "flap": flap, "buckle": bk, "keeper": keeper})
	# the chain that stands in for the rotten neck strap
	strap_chain = U.grp(bed, Vector3.ZERO, "StrapChain"); strap_chain.visible = false; U.dyn(strap_chain)
	for k in 19:
		var a := float(k) / 18.0 * PI
		var l := mesh(strap_chain, U.torus(0.022, 0.007, 6, 12), "steel", 0.72, 1.02 + sin(a) * 0.26, -cos(a) * 0.5)
		l.rotation = Vector3(a, PI / 2 if k % 2 else 0.0, 0)
	# straps over his ankles, wrists and neck, fitted to the bones each frame
	var cuff_sets := [
		[["Bip01 L Calf", "Bip01 L Foot", 0.068], ["Bip01 R Calf", "Bip01 R Foot", 0.068]],
		[["Bip01 L Forearm", "Bip01 L Hand", 0.058], ["Bip01 R Forearm", "Bip01 R Hand", 0.058]],
		[["Bip01 Neck", "Bip01 Head", 0.082]]]
	for set_ in cuff_sets:
		var out := []
		for c in set_:
			var g := U.grp(self, Vector3.ZERO); g.visible = false
			var arch := mesh(g, U.torus(c[2], 0.009, 6, 32, PI * 1.36), "leather")
			arch.rotation.z = -PI * 0.18; arch.scale.z = 3.2
			mesh(g, U.box(0.036, 0.012, 0.03), "brass_bright", 0, c[2] + 0.008, 0)
			mesh(g, U.box(0.006, 0.014, 0.03), "steel", 0.008, c[2] + 0.012, 0)
			out.append({"g": g, "a": c[0], "b": c[1], "r": c[2]})
		cuffs.append(out)
	for xz in [[-1.05, -0.45], [1.05, -0.45], [-1.05, 0.45], [1.05, 0.45]]:
		mesh(bed, U.helix(0.03, 0.12, 5, 0.006), "steel", xz[0], 0.78, xz[1])
	mesh(bed, U.cyl(0.045, 0.05, 0.13, 16), "rust", 0.98, 1.08, 0).rotation.z = PI / 2   # the felt stub
	mesh(bed, U.cyl(0.11, 0.08, 0.08, 24), "brass", 1.0, 1.06, 0.32)                     # the basin
	var pap := mesh(bed, U.polygon(U.circle_pts(0.095, 24)), Mats.col(0xeee6d0, 1.0), 1.0, 1.105, 0.32)
	pap.rotation.x = -PI / 2
	var crank := U.grp(bed, Vector3(1.26, 0.62, 0.3))
	mesh(crank, U.cyl(0.02, 0.02, 0.1, 10), "steel", 0.05, 0, 0).rotation.z = PI / 2
	mesh(crank, U.box(0.02, 0.16, 0.03), "iron", 0.1, -0.07, 0)
	mesh(crank, U.cyl(0.016, 0.016, 0.07, 10), "wood", 0.14, -0.14, 0).rotation.z = PI / 2
	proxy(bed, "bed", Vector3(2.6, 1.1, 1.3), Vector3(0, 0.55, 0))

	# ---- the Harrow ----
	harrow = U.grp(app, Vector3(0, 2.2, 0), "Harrow"); U.dyn(harrow)
	var glass := mesh(harrow, U.box(2.0, 0.28, 0.9), "glass")
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-0.47, 0.47]:
		for y in [-0.155, 0.155]: mesh(harrow, U.box(2.1, 0.045, 0.045), "gold", 0, y, z)
	for x in [-1.03, 1.03]:
		mesh(harrow, U.box(0.045, 0.34, 1.0), "brass_plate", x, 0, 0)
		for y in [-0.12, 0.12]:
			rivet_line(rivets_harrow, Vector3(x + signf(x) * 0.024, y, -0.42), Vector3(x + signf(x) * 0.024, y, 0.42), 8, Vector3(signf(x), 0, 0))
	mesh(harrow, U.box(2.12, 0.06, 0.08), "brass_bright", 0, 0.2, 0)
	for x in [-0.9, 0.0, 0.9]: mesh(harrow, U.box(0.07, 0.05, 0.98), "brass", x, 0.2, 0)
	var needles := []
	var NX := 26; var NZ := 9
	for i in NX:
		for j in NZ:
			var len_ := 0.1 if (i + j) % 2 else 0.2
			needles.append(Transform3D(Basis().scaled(Vector3(1, len_, 1)), Vector3(-0.94 + i * (1.88 / (NX - 1)), -0.14 - len_ / 2.0, -0.38 + j * (0.76 / (NZ - 1)))))
	U.multimesh(harrow, U.cyl(0.002, 0.005, 1.0, 6), M("steel"), needles)
	# spring-loaded writing heads along both long sides
	var head_mesh := _writing_head()
	for side in [-1, 1]:
		for i in 7:
			var h := head_mesh.duplicate()
			h.position = Vector3(-0.84 + i * 0.28, 0.03, side * 0.55)
			h.rotation.x = side * 0.38
			harrow.add_child(h)
	head_mesh.free()
	for z in [-0.22, 0.22]:
		mesh(harrow, U.cyl(0.014, 0.014, 1.9, 12), "copper", 0, 0.17, z).rotation.z = PI / 2
		var x := -0.75
		while x <= 0.76:
			mesh(harrow, U.cyl(0.018, 0.018, 0.04, 12), "brass_bright", x, 0.17, z)
			mesh(harrow, U.torus(0.02, 0.005, 6, 16), "steel", x, 0.2, z).rotation.x = PI / 2
			x += 0.3
	mesh(harrow, U.cyl(0.09, 0.09, 0.32, 24), "brass", 0.7, 0.3, 0).rotation.z = PI / 2
	var dome := mesh(harrow, U.hemi(0.09, 20, 10), "brass", 0.86, 0.3, 0); dome.rotation.z = -PI / 2
	proxy(harrow, "harrow", Vector3(2.1, 0.45, 1.05), Vector3.ZERO)
	for xz in [[-0.95, -0.38], [0.95, -0.38], [-0.95, 0.38], [0.95, 0.38]]:
		ribbons.append(U.dyn(mesh(app, U.box(0.02, 1.0, 0.06), "steel_band", xz[0], 3.1, xz[1])))

	# ---- the Designer ----
	designer = U.grp(app, Vector3(0, 4.45, 0), "Designer"); U.dyn(designer)
	mesh(designer, U.box(2.4, 0.9, 1.15), "brass_plate")
	mesh(designer, U.box(2.24, 0.74, 0.02), "iron_plain", 0, -0.01, 0.585)
	for y in [-0.45, 0.45]:
		for z in [-0.58, 0.58]: mesh(designer, U.box(2.44, 0.045, 0.045), "gold", 0, y, z)
	for x in [-1.2, 1.2]:
		for z in [-0.58, 0.58]: mesh(designer, U.box(0.045, 0.94, 0.045), "gold", x, 0, z)
	for z in [-0.578, 0.578]:
		for y in [-0.4, 0.4]: rivet_line(rivets_app, Vector3(-1.12, 4.45 + y, z), Vector3(1.12, 4.45 + y, z), 24, Vector3(0, 0, signf(z)))
	for x in [-1.202, 1.202]:
		for y in [-0.4, 0.4]: rivet_line(rivets_app, Vector3(x, 4.45 + y, -0.5), Vector3(x, 4.45 + y, 0.5), 11, Vector3(signf(x), 0, 0))
	for gd in [[0.28, 24, -0.72, 0.05, 0.35, "brass"], [0.17, 15, -0.33, 0.22, -0.58, "steel"], [0.34, 28, 0.16, -0.02, 0.29, "brass"], [0.12, 11, -0.33, -0.21, 0.82, "brass"], [0.2, 18, 0.72, 0.18, -0.5, "steel"], [0.1, 9, 0.64, -0.22, 1.0, "brass"], [0.08, 8, -0.98, -0.22, 1.2, "steel"]]:
		gear_at(designer, gd[0], gd[1], 0.04, gd[2], gd[3], 0.62 + (0.02 if gd[5] == "steel" else 0.0), gd[4], "gold" if gd[5] == "brass" else "brass_bright")
	# gauges
	var face := Paint.texture(Vector2i(256, 256), _gauge_face)
	var face_mat := StandardMaterial3D.new(); face_mat.albedo_texture = face; face_mat.roughness = 0.35
	face_mat.clearcoat_enabled = true; face_mat.clearcoat = 0.8; face_mat.clearcoat_roughness = 0.05
	for g in [[0.98, 0.24, 0.1], [0.98, -0.06, 0.075], [-0.98, 0.24, 0.075]]:
		var disc := mesh(designer, _disc_uv(g[2], 40), face_mat, g[0], g[1], 0.6)
		mesh(designer, U.torus(g[2], 0.012, 10, 40), "brass_bright", g[0], g[1], 0.6)
	for la in [[-1.06, 0.35], [-0.9, -0.25]]:
		var lv := U.grp(designer, Vector3(la[0], -0.12, 0.6)); lv.rotation.z = la[1]
		mesh(lv, U.cyl(0.009, 0.009, 0.26, 10), "steel", 0, 0.13, 0)
		mesh(lv, U.sphere(0.022, 16, 10), "rubber", 0, 0.27, 0)
		mesh(lv, U.cyl(0.02, 0.02, 0.03, 14), "brass", 0, 0, 0).rotation.x = PI / 2
	# the drum that reads the old Commandant's drawing
	var drum := U.grp(designer, Vector3(0, 0.56, 0.36)); drum.rotation.y = PI / 2; U.dyn(drum)
	mesh(drum, U.cyl(0.12, 0.12, 1.7, 40), "wood").rotation.x = PI / 2
	var pins := []
	for i in 420:
		var a := tr_() * TAU
		var zz := (tr_() - 0.5) * 1.6
		var nrm := Vector3(cos(a), sin(a), 0)
		pins.append(Transform3D(U.basis_up_to(nrm), nrm * 0.13 + Vector3(0, 0, zz)))
	U.multimesh(drum, U.cyl(0.004, 0.004, 0.025, 6), M("steel"), pins)
	for zz in [-0.87, 0.87]: mesh(drum, U.gear(0.14, 16, 0.03, 0), "brass", 0, 0, zz)
	gears.append({"g": drum, "speed": 0.12, "front": false, "r": 0.12, "loose": false})
	for x in [-0.92, 0.92]: mesh(designer, U.box(0.04, 0.18, 0.06), "iron", x, 0.5, 0.36)
	mesh(designer, U.cyl(0.14, 0.14, 0.7, 28), "brass", -0.35, 0.62, -0.3).rotation.z = PI / 2
	mesh(designer, U.cyl(0.11, 0.11, 0.5, 28), "copper", 0.45, 0.6, -0.32).rotation.z = PI / 2
	for x in [-0.72, 0.02]: mesh(designer, U.torus(0.145, 0.012, 8, 32), "iron", x, 0.62, -0.3).rotation.y = PI / 2
	mesh(designer, U.cyl(0.05, 0.06, 0.42, 20), "iron_plain", -0.95, 0.66, -0.25)
	mesh(designer, U.cyl(0.075, 0.05, 0.06, 20), "iron_plain", -0.95, 0.9, -0.25)
	for k in 6: mesh(designer, U.torus(0.09, 0.012, 8, 28), "rubber", 0.9, 0.47 + k * 0.024, 0.1).rotation.x = PI / 2
	tube_along([Vector3(-0.7, 5.07, -0.3), Vector3(-0.7, 5.22, -0.05), Vector3(-0.2, 5.24, 0.05), Vector3(0.45, 5.2, -0.05), Vector3(0.45, 5.05, -0.32)], 0.018, "copper")
	tube_along([Vector3(1.0, 5.05, -0.4), Vector3(1.3, 5.0, -0.45), Vector3(1.32, 4.6, -0.5), Vector3(1.3, 4.2, -0.48)], 0.016, "copper")
	tube_along([Vector3(-1.1, 5.0, -0.45), Vector3(-1.32, 4.9, -0.4), Vector3(-1.34, 4.3, -0.35)], 0.02, "iron_plain")
	var vw := U.grp(app, Vector3(-0.2, 5.31, 0.05))
	mesh(vw, U.torus(0.07, 0.01, 8, 28), "brass_bright").rotation.x = PI / 2
	for k in 3: mesh(vw, U.box(0.13, 0.008, 0.008), "brass").rotation.y = k * PI / 3
	mesh(vw, U.cyl(0.008, 0.008, 0.08, 8), "steel", 0, -0.04, 0)
	var hw := U.grp(app, Vector3(1.23, 4.42, 0.15)); hw.rotation.y = PI / 2
	var hwi := U.grp(hw); U.dyn(hwi)
	mesh(hwi, U.torus(0.2, 0.016, 10, 44), "brass_bright")
	for k in 5: mesh(hwi, U.box(0.4, 0.014, 0.014), "brass").rotation.z = k * PI / 5
	mesh(hwi, U.cyl(0.03, 0.03, 0.06, 16), "steel").rotation.x = PI / 2
	gears.append({"g": hwi, "speed": 0.06, "front": false, "r": 0.2, "loose": false})
	for i in 9: mesh(designer, U.cyl(0.018, 0.022, 0.05, 12), "brass", -0.8 + i * 0.2, -0.47, -0.2 if i % 2 else 0.2)
	for k in 7:   # a tangle of wires down the back corner
		var x0 := 1.05 + tr_() * 0.12
		var z0 := -0.48 - tr_() * 0.08
		tube_along([Vector3(x0, 4.05, z0), Vector3(x0 + 0.12 + tr_() * 0.1, 3.6 - tr_() * 0.3, z0 - 0.08), Vector3(1.2 + tr_() * 0.1, 3.0 - tr_() * 0.5, -0.6 - tr_() * 0.1), Vector3(1.24, 2.4 - tr_() * 0.6, -0.66)], 0.006 + tr_() * 0.006, "braid" if k % 3 else "copper")
	proxy(designer, "designer", Vector3(2.5, 1.0, 1.25), Vector3.ZERO)

	# cables from the Designer down to the Harrow heads (they stretch when the Harrow lowers)
	for i in 16:
		var x := -0.85 + (i % 8) * 0.243
		var z := 0.32 if i < 8 else -0.32
		harrow_cables.append({"top": Vector3(x * 0.95, 4.0, z * 1.1), "bot": Vector3(x, 0.23, z * 0.7), "sag": 0.06 + tr_() * 0.18, "r": 0.0055 + tr_() * 0.004, "mat": "copper" if i % 4 == 0 else "braid", "mesh": null})
	update_harrow_cables()

	# the ladder (its own group, so a close view can set it aside)
	ladder = U.grp(app, Vector3.ZERO, "Ladder"); U.dyn(ladder)
	for z in [0.47, 0.83]: mesh(ladder, U.box(0.04, 4.1, 0.04), "iron_plain", 1.47, 2.05, z)
	var y := 0.35
	while y < 4.1:
		mesh(ladder, U.cyl(0.013, 0.013, 0.36, 10), "steel", 1.47, y, 0.65).rotation.x = PI / 2
		y += 0.36
	for yy in [1.2, 3.0]: mesh(ladder, U.box(0.24, 0.03, 0.03), "iron", 1.36, yy, 0.65)
	ladder_proxy = U.grp(app)
	proxy(ladder_proxy, "ladder", Vector3(0.45, 4.2, 0.55), Vector3(1.5, 2.1, 0.65))
	build_rivets(rivets_app, app)
	build_rivets(rivets_harrow, harrow)

	# the battery crate
	battery = U.grp(self, Vector3(-2.1, 0, -0.6), "Battery")
	mesh(battery, U.box(0.7, 0.45, 0.45), "crate", 0, 0.225, 0)
	for i in 4:
		mesh(battery, U.cyl(0.07, 0.07, 0.2, 16), "jar", -0.24 + i * 0.16, 0.55, 0)
		mesh(battery, U.cyl(0.05, 0.05, 0.17, 12), Mats.col(0x5e8e78, 0.2), -0.24 + i * 0.16, 0.53, 0)
		for s in [-1, 1]: mesh(battery, U.cyl(0.012, 0.012, 0.05, 8), "brass", -0.24 + i * 0.16 + s * 0.03, 0.67, 0)
	mesh(self, U.tube_through([Vector3(-1.85, 0.5, -0.6), Vector3(-1.6, 0.05, -0.5), Vector3(-1.3, 0.05, -0.4), Vector3(-1.1, 0.8, -0.45)], 0.012, 32, 6), "rubber")
	mesh(self, U.tube_through([Vector3(-2.2, 0.5, -0.6), Vector3(-1.6, 0.04, -0.75), Vector3(-1.26, 0.4, -0.66), Vector3(-1.26, 3.9, -0.66), Vector3(-1.15, 4.1, -0.6)], 0.012, 32, 6), "rubber")
	proxy(battery, "battery", Vector3(0.75, 0.75, 0.5), Vector3(0, 0.37, 0))

	# the pit, freshly dug, its earth heaped on the far side
	pit = U.grp(self, Vector3(0, 0, -2.05), "Pit")
	var hole := mesh(pit, _pit_mesh(2.5, 1.15, 1.4), Mats.col(0x2c2016, 1.0), 0, 0.02, 0)
	hole.material_override = Mats.get_mat("sand_heap")
	for pz in [0.6, -0.6]: mesh(pit, U.box(2.6, 0.06, 0.1), "plank", 0, 0.03, pz)
	for px in [1.3, -1.3]: mesh(pit, U.box(0.1, 0.06, 1.3), "plank", px, 0.03, 0)
	var heap := mesh(pit, U.sphere(1.0, 48, 24), "sand_heap", 0, -0.05, -1.5); heap.scale = Vector3(1.8, 0.55, 0.75)
	mesh(pit, U.box(0.04, 1.1, 0.04), "crate", 1.7, 0.45, -1.3).rotation.z = 0.5
	# an old supply crate left by the heap, its lid ajar
	var cr := U.model("old_military_crate"); pit.add_child(cr); cr.position = Vector3(-1.9, 0, -1.2); cr.rotation.y = 0.35; cr.scale = Vector3.ONE * 0.8
	var spade := U.grp(pit, Vector3(1.7, 0.45, -1.3)); spade.rotation.z = 0.5
	mesh(spade, U.box(0.2, 0.26, 0.012), "iron_plain", 0, -0.65, 0)
	proxy(pit, "pit", Vector3(2.6, 0.4, 1.3), Vector3(0, 0.1, 0))

	# the brass steering wheel on its iron post
	wheel_base = U.grp(self, Vector3(1.85, 0, 1.0), "WheelBase")
	# a cast-iron pedestal: a square foot bolted to the sand, a moulded base, a slim tapering column, a collar under
	# the wheel's bearing (it was a plain cone in riveted-plate iron, which rendered as a black silhouette)
	var ci := Mats.worn(Color(0.3, 0.29, 0.27), 0.5, {"seed": 31, "metallic": 0.75, "tarnish": 0.4, "tarnish_col": Color(0.42, 0.25, 0.14), "smudge": 0.4, "streaks": 0.35, "dust": 0.45, "tex_scale": 4.0})
	mesh(wheel_base, U.box(0.34, 0.06, 0.34), ci, 0, 0.03, 0)
	for bx in [-0.13, 0.13]:
		for bz in [-0.13, 0.13]: mesh(wheel_base, U.cyl(0.015, 0.015, 0.03, 6), ci, bx, 0.075, bz)
	mesh(wheel_base, U.cyl(0.12, 0.15, 0.1, 20), ci, 0, 0.11, 0)
	mesh(wheel_base, U.torus(0.12, 0.022, 8, 24), ci, 0, 0.17, 0)
	mesh(wheel_base, U.cyl(0.045, 0.07, 0.82, 16), ci, 0, 0.6, 0)
	mesh(wheel_base, U.torus(0.05, 0.015, 8, 20), ci, 0, 1.0, 0)
	mesh(wheel_base, U.cyl(0.065, 0.05, 0.08, 16), ci, 0, 1.06, 0)
	wheel = U.grp(wheel_base, Vector3(0, 1.15, 0)); U.dyn(wheel)
	mesh(wheel, U.torus(0.24, 0.022, 12, 48), "brass").rotation.y = PI / 2
	for i in 4: mesh(wheel, U.box(0.02, 0.48, 0.02), "brass").rotation.x = i * PI / 4
	mesh(wheel, U.sphere(0.04, 16, 12), "iron")
	for i in 8:
		var a := float(i) / 8.0 * TAU
		mesh(wheel, U.sphere(0.03, 10, 6), "brass_bright", 0, sin(a) * 0.255, cos(a) * 0.255)
	proxy(wheel_base, "wheel", Vector3(0.4, 1.4, 0.6), Vector3(0, 0.7, 0))

	# the oil can
	oil = U.grp(self, Vector3(2.0, 0, -0.25), "Oil")
	var tin := U.model("oil_tin"); oil.add_child(tin); tin.scale = Vector3.ONE * 1.1
	proxy(oil, "oil", Vector3(0.3, 0.35, 0.3), Vector3(0, 0.15, 0))

	# the cane chair, set out in the full sun, facing the machine
	chair = U.grp(self, Vector3(0.4, 0, 4.4), "Chair"); chair.rotation.y = PI
	chair.add_child(Props.cane_chair())
	proxy(chair, "chair", Vector3(0.65, 1.2, 0.65), Vector3(0, 0.6, 0))

func merge_all() -> void:
	for g in gears: U.merge(g.g)
	U.merge(harrow); U.merge(designer); U.merge(bed); U.merge(app); U.merge(ladder)
	U.merge(wheel); U.merge(wheel_base); U.merge(battery); U.merge(pit); U.merge(chair); U.merge(oil)

func rivet_line(list: Array, a: Vector3, b: Vector3, n: int, normal: Vector3) -> void:
	for i in n:
		list.append([a.lerp(b, 0.5 if n == 1 else float(i) / (n - 1)), normal])

func build_rivets(list: Array, parent: Node3D) -> void:
	var xf := []
	for r in list: xf.append(Transform3D(U.basis_up_to(r[1]), r[0]))
	var mmi := U.multimesh(parent, U.hemi(0.011, 10, 4), M("brass_bright"), xf)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func gear_at(parent: Node3D, r: float, teeth: int, th: float, x: float, y: float, z: float, speed: float, mat := "brass") -> Node3D:
	var front := parent == designer and z >= 0.6
	var g := U.grp(parent, Vector3(x, y, z))
	U.dyn(g)
	mesh(g, U.gear(r, teeth, th), mat)
	mesh(g, U.cyl(r * 0.16, r * 0.16, th + 0.03, 24), "steel").rotation.x = PI / 2
	for k in 6:
		var a := float(k) / 6.0 * TAU
		mesh(g, U.cyl(0.007, 0.007, th + 0.016, 8), "iron", cos(a) * r * 0.26, sin(a) * r * 0.26, 0).rotation.x = PI / 2
	gears.append({"g": g, "speed": speed, "front": front, "r": r, "loose": false})
	return g

func tube_along(pts: Array, r: float, mat: String, parent: Node = null) -> MeshInstance3D:
	return mesh(parent if parent else app, U.tube_through(pts, r, maxi(16, pts.size() * 12)), mat)

func _writing_head() -> Node3D:
	var head := Node3D.new()
	head.rotation_order = EULER_ORDER_XYZ
	mesh(head, U.cyl(0.03, 0.03, 0.12, 20), "brass", 0, -0.02, 0)
	mesh(head, U.cyl(0.035, 0.035, 0.03, 28), "steel", 0, 0.055, 0)
	for k in 12:
		var a := float(k) / 12.0 * TAU
		mesh(head, U.box(0.004, 0.03, 0.006), "iron", cos(a) * 0.036, 0.055, sin(a) * 0.036).rotation.y = -a
	mesh(head, U.helix(0.016, 0.08, 7, 0.003), "steel", 0, -0.165, 0)
	mesh(head, U.cyl(0.007, 0.007, 0.05, 10), "steel", 0, -0.11, 0)
	mesh(head, U.cyl(0.005, 0.0015, 0.2, 8), "steel", 0, -0.27, 0)
	mesh(head, U.cyl(0.012, 0.012, 0.03, 12), "brass_bright", 0.035, -0.03, 0).rotation.z = PI / 2
	return head

func update_harrow_cables() -> void:
	if absf(harrow.position.y - cable_y) < 0.004: return
	cable_y = harrow.position.y
	for c in harrow_cables:
		if c.mesh: c.mesh.queue_free()
		var b: Vector3 = c.bot + Vector3(harrow.position.x, harrow.position.y, 0)
		var m: Vector3 = c.top.lerp(b, 0.5)
		m.x += c.sag * 0.4; m.z += c.sag * 0.3 * signf(c.top.z)
		c.mesh = mesh(app, U.tube(U.catmull([c.top, m, b], 20), c.r, 6), c.mat); U.dyn(c.mesh)

func strap_state(i: int, st: String) -> void:
	var s = straps[i]
	s.band.visible = st == "closed"
	s.flap.visible = st in ["open", "torn", "chain"]
	s.flap.scale.y = 1.0 if st == "open" else 0.4
	s.flap.position.y = 0.83 if st == "open" else 0.93
	if i == 2: strap_chain.visible = st == "chain"

func straps_reset() -> void:
	for i in straps.size(): strap_state(i, "closed")

## the cotton wool: a soft quilted slab, a little uneven
func _quilt(w: float, h: float, d: float) -> ArrayMesh:
	var bm := BoxMesh.new(); bm.size = Vector3(w, h, d); bm.subdivide_width = 44; bm.subdivide_depth = 20; bm.subdivide_height = 1
	var arr := bm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var p := v[i]
		if p.y > 0.0:
			var edge := minf(minf(w * 0.5 - absf(p.x), d * 0.5 - absf(p.z)) / 0.05, 1.0)
			p.y += (0.012 * sin(p.x * 31.0) * sin(p.z * 27.0) + 0.008 * sin(p.x * 73.0 + p.z * 41.0)) * edge - (1.0 - edge) * 0.02
			v[i] = p
	arr[Mesh.ARRAY_VERTEX] = v
	var st := SurfaceTool.new()
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(am, 0); st.generate_normals(); st.generate_tangents()
	return st.commit()

## a disc in the XY plane facing +Z with UVs mapped across it, for the dial faces
func _disc_uv(r: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := float(i) / seg * TAU; var a1 := float(i + 1) / seg * TAU
		var pa := Vector3(cos(a0) * r, sin(a0) * r, 0); var pb := Vector3(cos(a1) * r, sin(a1) * r, 0)
		U.tri(st, Vector3.ZERO, pa, pb, Vector3(0, 0, 1), [Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 - sin(a0) * 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 - sin(a1) * 0.5)])
	st.generate_tangents()
	return st.commit()

## the hole itself: a rectangular pit with sloping earthen walls going down into the dark
func _pit_mesh(w: float, d: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5; var hd := d * 0.5; var inset := 0.18
	var top: Array[Vector3] = [Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), Vector3(hw, 0, hd), Vector3(-hw, 0, hd)]
	var bot: Array[Vector3] = [Vector3(-hw + inset, -depth, -hd + inset), Vector3(hw - inset, -depth, -hd + inset), Vector3(hw - inset, -depth, hd - inset), Vector3(-hw + inset, -depth, hd - inset)]
	for i in 4:
		var j := (i + 1) % 4
		var n := -((top[i] + top[j]) * 0.5).normalized()
		n.y = 0.3; n = n.normalized()
		U.quad(st, top[i], top[j], bot[j], bot[i], n)
	U.quad(st, bot[0], bot[1], bot[2], bot[3], Vector3.UP)
	st.generate_tangents()
	return st.commit()

func _gauge_face(n: Node2D) -> void:
	var c := Vector2(128, 128)
	n.draw_circle(c, 124, Color("#efe7d2"))
	n.draw_arc(c, 112, 0, TAU, 96, Color("#2a2018"), 3.0, true)
	for i in 41:
		var a := PI * 0.75 + float(i) / 40.0 * PI * 1.5
		var l := 10.0 if i % 5 else 22.0
		n.draw_line(c + Vector2(cos(a), sin(a)) * 108, c + Vector2(cos(a), sin(a)) * (108 - l), Color("#2a2018"), 2.0 if i % 5 else 4.0, true)
	Paint.arc_band(n, c, 96, 108, PI * 1.95, PI * 2.25, Color("#9a2c1b"))
	n.draw_line(c, c + Vector2(cos(-0.6), sin(-0.6)) * 90, Color("#1a1410"), 5.0, true)
	n.draw_circle(c, 10, Color("#1a1410"))
	n.draw_string(Paint.font("serif_italic"), Vector2(88, 182), "Volt", HORIZONTAL_ALIGNMENT_CENTER, 80, 18, Color("#3a2a1c"))
