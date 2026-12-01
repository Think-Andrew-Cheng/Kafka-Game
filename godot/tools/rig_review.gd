extends SceneTree
var failures := 0
var checks := 0
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS: ", label)
	else: failures += 1; push_error("FAIL: " + label)
func _run() -> void:
	print("RIG REVIEW: loading original animation assets")
	Character.load_library()
	check(Character.WALK_MPS > 0.1 and Character.WALK_MPS < 3.0, "walk cadence is measured from the source clip")
	for key in ["officer", "soldier", "condemned", "w1", "w2", "w3"]:
		print("RIG REVIEW: loading ", key)
		var c := Character.new(); root.add_child(c); c.setup(key)
		check(c.mh != null, key + " retains its MetaHuman head")
		if key != "w1":
			var hair: MeshInstance3D = c.mh.get_node("ScalpHair")
			check(hair.skin == c.mh.skin and hair.get_node(hair.skeleton) == c.skel and hair.layers == c.mh.layers and hair.mesh.get_blend_shape_count() == 0, key + " scalp hair follows the original skeleton without facial buffers")
		check((c.garment != null) == ResourceLoader.exists("res://assets/garments/%s.res" % key), key + " keeps its existing garment configuration")
		c.eye_target = Vector3(0.5, 1.7, 3)
		var finite := true
		for clip in ["idle", "walk", "talk_n1", "talk_proud", "talk_sad"]:
			c.play(clip, 0.3)
			for i in 12:
				c.anim.advance(1.0 / 30.0)
				c.look_at_point(c.eye_target, 0.85, 0.08, 1.0 / 30.0)
				c.update_face(1.0 / 30.0, {"jaw": 0.2, "aa": 0.2})
				await process_frame
				for bone in c.skel.get_bone_count():
					if not c.skel.get_bone_global_pose(bone).is_finite(): finite = false
		check(finite, key + " bones stay finite through idle, walk, speech and clip transitions")
		c.update_visual_distance(Vector3(0, 0, Character.visual_range + 20.0))      # (well beyond where he is still posed)
		c.play("walk", 0.2)
		check(not c.anim.active and not c.rig.active, key + " stays asleep when its story animation changes in the distance")
		c.update_visual_distance(Vector3(0, 0, 3))
		c.anim.advance(0.1)
		await process_frame
		check(c.anim.active and c.rig.active and c.skel.get_bone_global_pose(0).is_finite(), key + " resumes a valid pose on approach")
		var bounded := true
		for i in c.face_mesh.mesh.get_blend_shape_count():
			var w := c.face_mesh.get_blend_shape_value(i)
			if w < -0.00001 or w > 1.00001: bounded = false
		check(bounded, key + " face and eye shapes remain in range")
		var skin: StandardMaterial3D = MHHead.material(key, "skin")
		var pores: NoiseTexture2D = skin.roughness_texture
		check(pores.color_ramp.get_color(0).r * skin.roughness >= 0.5, key + " skin roughness cannot become mirror-smooth")
		c.queue_free(); await process_frame
	print("RIG REVIEW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
