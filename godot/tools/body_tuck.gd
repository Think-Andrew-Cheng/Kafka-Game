extends SceneTree
## Tidies what is left of a body under its fitted garment, where the garment has since been altered:
##   Godot --headless --path . -s tools/body_tuck.gd -- --key=soldier        his shirt cuffs go inside the tunic's sleeves
##   Godot --headless --path . -s tools/body_tuck.gd -- --key=condemned      a waistband fills the gap under the shirt's new hem
##
## tools/garment_fit.gd leaves a body only the triangles its garment does not cover. tools/garment_tailor.gd then
## moved the cloth: the Soldier's sleeves were brought round his arms, and his body's own shirt cuffs, a little
## thicker than the sleeve's end on one side, stood through the cloth; the condemned man's shirt was cut level, above
## where its teeth had hung, and the body had no triangles there (they had been under the teeth): a gap one could see
## through, between the hem and the top of his trousers.
##   cuffs      every vertex of a forearm, from half-way to the wrist on, is drawn in toward the bone until it is
##              no further from it than --wrist metres (0.03): the cuff becomes a wrist inside the sleeve.
##   waistband  a band of the trousers' cloth is added round the hips, from 7 cm below the shirt's hem to 3.5 cm
##              above it, as wide as the trousers are there.
## The body as it was is kept as KEY_body_fit.untucked.res; every run starts from that.

func _init():
	var key := "soldier"; var wrist_r := 0.03
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): key = a.substr(6)
		if a.begins_with("--wrist="): wrist_r = float(a.substr(8))
	var path := "res://assets/chars/%s_body_fit.res" % key
	var kept := "res://assets/chars/%s_body_fit.untucked.res" % key
	if not ResourceLoader.exists(kept): DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept))
	var body: ArrayMesh = load(kept)
	# the bones' names and places, from the character's own skin (the body's mesh stands with z up)
	var fbx: Node3D = load("res://assets/chars/%s.fbx" % key).instantiate(); root.add_child(fbx)
	var sk: Skeleton3D = fbx.get_node("Skeleton3D")
	var mi: MeshInstance3D
	for c in sk.get_children(): if c is MeshInstance3D: mi = c
	var skin := mi.skin
	var bone := []; var place := {}
	for i in skin.get_bind_count():
		var bn := skin.get_bind_name(i)
		var name_ := str(bn) if bn != &"" else sk.get_bone_name(skin.get_bind_bone(i))
		bone.append(name_); place[name_] = skin.get_bind_pose(i).affine_inverse().origin
	var out := ArrayMesh.new()
	for s in body.get_surface_count():
		var arr := body.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / vs.size()
		if key == "condemned": arr = _waistband(arr, bone, place, key)
		else:
			var moved := 0
			for sd in ["L", "R"]:
				var elbow: Vector3 = place["Bip01 %s Forearm" % sd]; var wrist: Vector3 = place["Bip01 %s Hand" % sd]
				var axis := (wrist - elbow).normalized(); var flen := elbow.distance_to(wrist)
				for i in vs.size():
					var wf := 0.0
					for k in per:
						if bone[bo[i * per + k]] == "Bip01 %s Forearm" % sd: wf += we[i * per + k]
					if wf < 0.05: continue
					var rel := vs[i] - elbow; var u := rel.dot(axis) / flen
					if u < 0.45: continue
					var rad := rel - axis * rel.dot(axis)
					var t := clampf((u - 0.45) / 0.3, 0.0, 1.0); t = t * t * (3.0 - 2.0 * t)
					var cap := lerpf(maxf(rad.length(), wrist_r), wrist_r, t)
					if rad.length() <= cap: continue
					vs[i] = vs[i].lerp(elbow + axis * (u * flen) + rad * (cap / rad.length()), wf); moved += 1
			arr[Mesh.ARRAY_VERTEX] = vs
			print(key, ": ", moved, " vertices of his forearms drawn in to ", wrist_r, " m of the bone")
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		out.surface_set_material(s, body.surface_get_material(s)); out.surface_set_name(s, body.surface_get_name(s))
	for k in body.get_meta_list(): out.set_meta(k, body.get_meta(k))
	ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
	print("saved ", path)
	fbx.free(); quit()

func _waistband(arr: Array, bone: Array, place: Dictionary, key: String) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bo.size() / vs.size()
	var garment: ArrayMesh = load("res://assets/garments/%s.res" % key)
	var gn: Array = garment.get_meta("bind_names"); var gp: Array = garment.get_meta("bind_poses")
	var g_hip := 0.0
	for i in gn.size():
		if str(gn[i]).ends_with(" Thigh"): g_hip += (gp[i] as Transform3D).affine_inverse().origin.y * 0.5
	var hip_z: float = ((place["Bip01 L Thigh"] as Vector3).z + (place["Bip01 R Thigh"] as Vector3).z) * 0.5
	var hem_z: float = hip_z + float((garment.get_meta("hang") as Dictionary).hem) - g_hip
	var z0 := hem_z - 0.07; var z1 := hem_z + 0.035
	# how wide the trousers are just below the gap, all the way round
	var leg := PackedFloat32Array(); leg.resize(vs.size())
	var pelvis := bone.find("Bip01 Pelvis")
	var mid := Vector2.ZERO; var n := 0
	var ring := []
	for i in vs.size():
		for k in per:
			var b: String = bone[bo[i * per + k]]
			if b.contains("Thigh") or b.contains("Pelvis") or b.contains("Spine"): leg[i] += we[i * per + k]
		if leg[i] > 0.6 and vs[i].z > z0 - 0.05 and vs[i].z < z0 + 0.02:
			ring.append(i); mid += Vector2(vs[i].x, vs[i].y); n += 1
	if n < 12:
		print("   too little of the body at the waist to measure: nothing added"); return arr
	mid /= n
	const N := 48
	var wide := PackedFloat32Array(); wide.resize(N)
	for i in ring:
		var d := Vector2(vs[i].x, vs[i].y) - mid
		var sct := int(fposmod(atan2(d.y, d.x), TAU) / TAU * N) % N
		wide[sct] = maxf(wide[sct], d.length())
	for pass_ in 3:                                   # (a sector with nothing in it takes its neighbours'; then evened out)
		var w2 := wide.duplicate()
		for i in N:
			var a := wide[(i + N - 1) % N]; var b := wide[(i + 1) % N]
			w2[i] = maxf(wide[i], (a + b) * 0.5) if wide[i] < 0.02 else (wide[i] * 2.0 + a + b) * 0.25
		wide = w2
	# a vertex of the trousers to take the cloth's place in the texture from
	var ref := -1
	for i in vs.size():
		var on_thigh := 0.0
		for k in per:
			if (bone[bo[i * per + k]] as String).contains("Thigh"): on_thigh += we[i * per + k]
		if on_thigh > 0.9 and absf(vs[i].z - (hip_z - 0.2)) < 0.03: ref = i; break
	if ref < 0 or pelvis < 0:
		print("   no thigh to take the cloth from: nothing added"); return arr
	var first := vs.size()
	for a in Mesh.ARRAY_MAX:
		if arr[a] == null or a == Mesh.ARRAY_INDEX: continue
		var each: int = arr[a].size() / first
		for i in N * 2:
			for e in each: arr[a].append(arr[a][ref * each + e])
	vs = arr[Mesh.ARRAY_VERTEX]; bo = arr[Mesh.ARRAY_BONES]; we = arr[Mesh.ARRAY_WEIGHTS]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in N:
		var ang := (i + 0.5) / N * TAU
		var dir := Vector2(cos(ang), sin(ang))
		for row in 2:
			var v := first + i * 2 + row
			var r: float = wide[i] * (1.0 if row == 0 else 0.97)
			vs[v] = Vector3(mid.x + dir.x * r, mid.y + dir.y * r, z0 if row == 0 else z1)
			ns[v] = Vector3(dir.x, dir.y, 0)
			for k in per:
				bo[v * per + k] = pelvis if k == 0 else 0; we[v * per + k] = 1.0 if k == 0 else 0.0
	arr[Mesh.ARRAY_VERTEX] = vs; arr[Mesh.ARRAY_NORMAL] = ns; arr[Mesh.ARRAY_BONES] = bo; arr[Mesh.ARRAY_WEIGHTS] = we
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in N:
		var a := first + i * 2; var b := first + ((i + 1) % N) * 2
		for t in [a, b, a + 1, b, b + 1, a + 1, a, a + 1, b, b, a + 1, b + 1]: ix.append(t)        # (both ways round: seen from either side)
	arr[Mesh.ARRAY_INDEX] = ix
	print(key, ": a waistband from ", snappedf(z0, 0.001), " to ", snappedf(z1, 0.001), " high, ", snappedf(wide[0], 0.001), " to the side of the middle")
	return arr
