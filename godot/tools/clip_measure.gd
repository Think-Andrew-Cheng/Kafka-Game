extends SceneTree
## Measures the travelling clips: length, how far and how fast the root goes, how much it turns, and where in the
## clip each foot comes down. The left-foot strikes are what Character.LEFT_STRIKE holds.
##   Godot --headless --path . -s tools/clip_measure.gd
var ref_scene: Node
var frames := 0
func _initialize():
	ref_scene = load("res://assets/chars/officer.fbx").instantiate(); root.add_child(ref_scene)
func _process(_d: float) -> bool:
	frames += 1
	if frames == 3: _run(); quit()
	return false
func _run():
	var sk: Skeleton3D = ref_scene.get_node("Skeleton3D")
	var lf := sk.find_bone("Bip01 L Foot"); var rf := sk.find_bone("Bip01 R Foot"); var rt := sk.find_bone("Bip01")
	for path in ["chars/a_walk", "anims/m_walk_fast_01", "anims/m_run_slow_01", "anims/m_walk_start", "anims/m_walk_stop", "anims/m_turn_left_90", "anims/m_turn_right_90"]:
		var sc: Node = load("res://assets/%s.fbx" % path).instantiate()
		var ap: AnimationPlayer = sc.get_node("AnimationPlayer")
		var a: Animation = ap.get_animation(ap.get_animation_list()[0])
		var n := 48
		var rows := []
		for i in n + 1:
			var t := a.length * i / n
			sk.reset_bone_poses()
			for tr in a.get_track_count():
				var p := str(a.track_get_path(tr))
				if not p.begins_with("Skeleton3D:"): continue
				var b := sk.find_bone(p.substr(11))
				if b < 0: continue
				var ty := a.track_get_type(tr)
				if ty == Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(b, a.position_track_interpolate(tr, t))
				elif ty == Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(b, a.rotation_track_interpolate(tr, t))
			var r := sk.get_bone_global_pose(rt)
			rows.append([t, r.origin, atan2(r.basis.y.x, r.basis.y.z), sk.get_bone_global_pose(lf).origin, sk.get_bone_global_pose(rf).origin])
		var r0: Vector3 = rows[0][1]; var r1: Vector3 = rows[n][1]
		var travel := Vector2(r1.x - r0.x, r1.z - r0.z)
		var yaw := rad_to_deg(wrapf(rows[n][2] - rows[0][2], -PI, PI))
		# left-foot strikes: moments its ankle comes down to within 2 cm of its lowest
		var lmin := 1e9; var rmin := 1e9
		for e in rows: lmin = minf(lmin, (e[3] as Vector3).y); rmin = minf(rmin, (e[4] as Vector3).y)
		var strikes := []
		for i in range(1, n + 1):
			for f in [[3, lmin, "L"], [4, rmin, "R"]]:
				var was: bool = (rows[i - 1][f[0]] as Vector3).y < f[1] + 0.02; var isd: bool = (rows[i][f[0]] as Vector3).y < f[1] + 0.02
				if isd and not was: strikes.append("%s@%.2f" % [f[2], rows[i][0] / a.length])
		# root speed through the clip, in tenths
		var prof := []
		for k in 8:
			var i0 := k * n / 8; var i1 := (k + 1) * n / 8
			var d := Vector2((rows[i1][1] as Vector3).x - (rows[i0][1] as Vector3).x, (rows[i1][1] as Vector3).z - (rows[i0][1] as Vector3).z).length()
			prof.append(snappedf(d / (rows[i1][0] - rows[i0][0]), 0.01))
		print("%s: %.2f s, root travels %.2f m (%.2f m/s) toward (%.2f, %.2f), turns %.0f deg, root height %.3f..%.3f; strikes %s; speed by eighths %s; loop %s" % [path.get_file(), a.length, travel.length(), travel.length() / a.length, travel.x, travel.y, yaw, r0.y, r1.y, str(strikes), str(prof), str(a.loop_mode)])
		sc.free()
