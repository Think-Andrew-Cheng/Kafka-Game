extends SceneTree
const ChainVisual = preload("res://scripts/chain_visual.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS: ", label)
	else: failures += 1; push_error(label)
func run() -> void:
	var chain := ChainVisual.new(); root.add_child(chain)
	var mesh_id := chain.multimesh.mesh.get_instance_id()
	var instances_id := chain.multimesh.get_instance_id()
	var finite := true
	var enclosed := true
	for frame in 120:
		var curves := []
		for j in 5:
			var a := Vector3(j * 0.2, 1.0, sin(frame * 0.1) * 0.3)
			var b := Vector3(j * 0.2 + 0.1, 0.4, 0.3)
			var c := Vector3(j * 0.2 + 0.5, 1.2, 0.1)
			curves.append([[a, b, c], 0.014])
		chain.update_curves(curves)
		for curve in curves:
			var points := U.catmull(curve[0], ChainVisual.SEGMENTS)
			for i in ChainVisual.SEGMENTS:
				var pose := ChainVisual.segment_transform(points[i], points[i + 1], curve[1])
				finite = finite and pose.is_finite() and pose.basis.determinant() > 0.0
				enclosed = enclosed and chain.multimesh.custom_aabb.has_point(pose.origin)
	check(finite, "chain transforms stay finite and correctly oriented while moving")
	check(enclosed, "moving chains remain inside their culling bounds")
	check(chain.multimesh.visible_instance_count == 80, "all five chains remain present")
	check(chain.multimesh.get_instance_id() == instances_id and chain.multimesh.mesh.get_instance_id() == mesh_id, "chain updates reuse the same mesh resources")
	var collapsed := []
	for j in 5: collapsed.append([[Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], 0.01])
	chain.update_curves(collapsed)
	check(ChainVisual.segment_transform(Vector3.ZERO, Vector3.ZERO, 0.01).is_finite(), "coincident chain anchors do not generate invalid transforms")
	chain.free()

	var c := Character.new(); root.add_child(c)
	c.anim = AnimationPlayer.new(); c.add_child(c.anim)
	c.rig = CharRig.new()
	# (by the range itself, not by metres written here: these two stood at 50 and 35 m for a range of 32, and failed
	# unnoticed from the day the range became 55 so that nobody is seen standing frozen from the path)
	c.update_visual_distance(Vector3(0, 0, Character.visual_range + 18.0))
	check(not c.visual_active and not c.anim.active and not c.rig.active, "distant animation and pose updates sleep")
	c.update_visual_distance(Vector3(0, 0, Character.visual_range + 3.0))
	check(not c.visual_active, "distance hysteresis avoids repeated wake-ups")
	c.update_visual_distance(Vector3(0, 0, 25))
	check(c.visual_active and c.anim.active and c.rig.active, "nearby animation and poses resume")
	c.rig.free(); c.free()

	var a := Atmos.new(); root.add_child(a); a.clock_running = false
	a.set_time(11); a.update_daylight(0, Vector3.ZERO, Vector3.FORWARD)
	var initial := a._last_light_elapsed
	a.clock_running = true
	for i in 10: a.update_daylight(0.01, Vector3.ZERO, Vector3.FORWARD)
	check(is_equal_approx(a._last_light_elapsed, initial) and a.tod > 11, "clock advances without rebuilding the sky every frame")
	a.update_daylight(0.2, Vector3.ZERO, Vector3.FORWARD)
	check(a._last_light_elapsed > initial, "daylight refreshes within its update interval")
	a.set_time(22); a.update_daylight(0, Vector3.ZERO, Vector3.FORWARD)
	check(a.night > 0.99, "time jumps refresh night lighting immediately")
	a.apply_quality(1)
	if OS.get_name() == "macOS":
		# MetalFX needs the Metal driver; run headless (or through Vulkan) the game falls back to FSR2 by design, so the
		# check asks for whichever of the two this run can actually use
		var metal := RenderingServer.get_current_rendering_driver_name() == "metal"
		check(root.scaling_3d_mode == (Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if metal else Viewport.SCALING_3D_MODE_FSR2), "Mac Medium retains its temporal upscaler (%s)" % ("MetalFX" if metal else "FSR2: no Metal driver in this run"))
		check(a.env.ssr_enabled, "Mac Medium retains screen-space reflections")
	else:
		check(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2, "other platforms retain the existing Medium upscaler")
		check(a.env.ssr_enabled, "other platforms retain Medium screen-space reflections")
	a.apply_quality(2)
	check(a.env.ssr_enabled and root.use_taa, "High retains reflections and temporal antialiasing")
	a.apply_quality(0); a.update_daylight(0, Vector3.ZERO, Vector3.FORWARD)
	check(not a.moon.shadow_enabled, "quality changes refresh lighting while the clock is paused")
	a.free()
	print("PERFORMANCE CHECK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
