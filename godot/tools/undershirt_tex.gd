extends SceneTree
## Under the condemned man's shirt: paints what is left of his body's trunk the colour of the shirt.
##   Godot --headless --path . -s tools/undershirt_tex.gd [-- --key=condemned]      then  Godot --headless --path . --import
##
## A scanned shirt has gaps where the scanner could not see: under the arms, along the hem. The body under a fitted
## garment keeps only the triangles the garment does not cover (tools/garment_fit.gd), so exactly those gaps are what
## is left of his trunk, and they were painted as skin: a torn-looking hole under each sleeve, flecks at the hip. And
## at the waist the body's own white vest showed in teeth, triangle by triangle, between the shirt and the trousers.
## Here the trunk is painted by height, pixel by pixel:
##   - from the shirt's hem (tools/garment_tailor.gd cuts it level; the height is in the garment) up to the armpits:
##     the shirt's own white, so a gap in the shirt shows shirt;
##   - in the hand's breadth below the hem: whatever is still light there becomes the trousers' cloth.
##   - each upper arm, as far down as the sleeve reaches: the shirt's white too. In his resting pose the arm comes
##     through the cloth under the sleeve, and that jagged patch of skin read as a tear.
## Above the armpits (the open collar) and below the sleeves nothing is touched. Running it twice changes nothing more.

func _init():
	var key := "condemned"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): key = a.substr(6)
	var garment: ArrayMesh = load("res://assets/garments/%s.res" % key)
	var gn: Array = garment.get_meta("bind_names"); var gp: Array = garment.get_meta("bind_poses")
	var g_at := {}
	for i in gn.size(): g_at[str(gn[i])] = (gp[i] as Transform3D).affine_inverse().origin
	var g_hip: float = ((g_at["Bip01 L Thigh"] as Vector3).y + (g_at["Bip01 R Thigh"] as Vector3).y) * 0.5
	var hem_above_hip: float = float((garment.get_meta("hang", {"hem": g_hip + 0.1}) as Dictionary).hem) - g_hip
	var arm_above_hip: float = ((g_at["Bip01 L UpperArm"] as Vector3).y + (g_at["Bip01 R UpperArm"] as Vector3).y) * 0.5 - g_hip - 0.07
	# the body: its mesh stands with z up; its bones are named by the character's own skin
	var fbx: Node3D = load("res://assets/chars/%s.fbx" % key).instantiate(); root.add_child(fbx)
	var sk: Skeleton3D = fbx.get_node("Skeleton3D")
	var mi: MeshInstance3D
	for c in sk.get_children(): if c is MeshInstance3D: mi = c
	var skin := mi.skin
	var bone := []; var hip_z := 0.0; var hips := 0
	for i in skin.get_bind_count():
		var bn := skin.get_bind_name(i)
		var name_ := str(bn) if bn != &"" else sk.get_bone_name(skin.get_bind_bone(i))
		bone.append(name_)
		if name_.ends_with(" Thigh"):
			hip_z += skin.get_bind_pose(i).affine_inverse().origin.z; hips += 1
	var body: ArrayMesh = load("res://assets/chars/%s_body_fit.res" % key)
	var arr := body.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]; var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var per := bo.size() / vs.size()
	# (which way is up in the body's mesh, and how high its hips are: taken from the mesh itself)
	var up := 2
	var lo := Vector3.ONE * 1e9; var hi := -Vector3.ONE * 1e9
	for v in vs:
		lo = lo.min(v); hi = hi.max(v)
	if hi.y - lo.y > hi.z - lo.z: up = 1
	hip_z = hip_z / maxf(hips, 1) if up == 2 else 0.0
	if hips == 0 or absf(hip_z) < 0.3 or up == 1:
		# the skin's poses are in another frame: take the hips at the same share of the height as in the garment
		hip_z = lo[up] + (hi[up] - lo[up]) * (g_hip / 1.585)
	var hem_z := hip_z + hem_above_hip; var arm_z := hip_z + arm_above_hip
	print(key, ": the body's mesh has ", "z" if up == 2 else "y", " up; hips at ", snappedf(hip_z, 0.001), ", the shirt's hem at ", snappedf(hem_z, 0.001), ", armpits at ", snappedf(arm_z, 0.001))
	# what each vertex is: trunk, leg or other (arm, neck, head)
	var trunk := PackedFloat32Array(); var leg := PackedFloat32Array(); trunk.resize(vs.size()); leg.resize(vs.size())
	for i in vs.size():
		for k in per:
			var n: String = bone[bo[i * per + k]]
			if n.contains("Spine") or n.contains("Pelvis") or n == "Bip01": trunk[i] += we[i * per + k]
			elif n.contains("Thigh") or n.contains("Calf"): leg[i] += we[i * per + k]
	# (a body whose garment came with no repainted texture of its own starts from the body's plain one)
	var path := ProjectSettings.globalize_path("res://assets/chars/%s_body_fit.jpg" % key)
	var img: Image = Image.load_from_file(path if FileAccess.file_exists(path) else path.replace("_body_fit.jpg", "_body.jpg"))
	var npath := ProjectSettings.globalize_path("res://assets/chars/%s_body_fit_n.jpg" % key)
	var nfrom := npath if FileAccess.file_exists(npath) else npath.replace("_body_fit_n.jpg", "_body_n.jpg")
	var nimg: Image = Image.load_from_file(nfrom) if FileAccess.file_exists(nfrom) else null
	var W := img.get_width(); var H := img.get_height()
	# the shirt's white (the middle of what is bright in its own texture), a little shaded: it is the inside
	var white := Color(0.9, 0.89, 0.86)
	var smat := garment.surface_get_material(0)
	var tunic := garment.get_surface_count() > 1
	if tunic and smat is BaseMaterial3D: white = (smat as BaseMaterial3D).albedo_color          # (a tunic is one colour, with no picture)
	if tunic: arm_z = hip_z + (g_at["Bip01 Neck"] as Vector3).y - g_hip + 0.03                   # (and covers him to the collar)
	if smat is BaseMaterial3D and (smat as BaseMaterial3D).albedo_texture != null:
		var si := (smat as BaseMaterial3D).albedo_texture.get_image()
		if si != null:
			if si.is_compressed(): si.decompress()
			var sum := Vector3.ZERO; var n := 0
			for y in range(0, si.get_height(), 16):
				for x in range(0, si.get_width(), 16):
					var c := si.get_pixel(x, y)
					if c.get_luminance() > 0.55: sum += Vector3(c.r, c.g, c.b); n += 1
			if n > 50: white = Color(sum.x / n * 0.95, sum.y / n * 0.95, sum.z / n * 0.95)
	# the trousers' cloth: the middle of the thighs' texels
	var cloth_sum := Vector3.ZERO; var cloth_n := 0
	for t in range(0, ix.size(), 3):
		if leg[ix[t]] < 0.8 or leg[ix[t + 1]] < 0.8 or leg[ix[t + 2]] < 0.8: continue
		var cz := (vs[ix[t]][up] + vs[ix[t + 1]][up] + vs[ix[t + 2]][up]) / 3.0
		if cz > hip_z - 0.12 or cz < hip_z - 0.4: continue
		var cuv := (uv[ix[t]] + uv[ix[t + 1]] + uv[ix[t + 2]]) / 3.0
		var c := img.get_pixel(clampi(int(cuv.x * W), 0, W - 1), clampi(int(cuv.y * H), 0, H - 1))
		cloth_sum += Vector3(c.r, c.g, c.b); cloth_n += 1
	var cloth := Color(0.36, 0.33, 0.25)
	if cloth_n > 20: cloth = Color(cloth_sum.x / cloth_n, cloth_sum.y / cloth_n, cloth_sum.z / cloth_n)
	print("   shirt ", white, "; trousers ", cloth)
	var count := {"shirt": 0, "trousers": 0}
	for t in range(0, ix.size(), 3):
		var a := ix[t]; var b := ix[t + 1]; var c := ix[t + 2]
		if (trunk[a] + trunk[b] + trunk[c] + leg[a] + leg[b] + leg[c]) / 3.0 < 0.6: continue          # an arm, the neck
		var zlo := minf(vs[a][up], minf(vs[b][up], vs[c][up])); var zhi := maxf(vs[a][up], maxf(vs[b][up], vs[c][up]))
		if zhi < hem_z - 0.1 or zlo > arm_z: continue
		var pa := uv[a] * Vector2(W, H); var pb := uv[b] * Vector2(W, H); var pc := uv[c] * Vector2(W, H)
		var area := (pb - pa).cross(pc - pa)
		if absf(area) < 0.5: continue
		var plo := pa.min(pb).min(pc).floor() - Vector2(2, 2); var phi := pa.max(pb).max(pc).ceil() + Vector2(2, 2)
		for y in range(maxi(0, int(plo.y)), mini(H, int(phi.y) + 1)):
			for x in range(maxi(0, int(plo.x)), mini(W, int(phi.x) + 1)):
				var p := Vector2(x + 0.5, y + 0.5)
				var w0 := (pb - p).cross(pc - p) / area; var w1 := (pc - p).cross(pa - p) / area; var w2 := 1.0 - w0 - w1
				if w0 < -0.08 or w1 < -0.08 or w2 < -0.08: continue
				var z: float = vs[a][up] * w0 + vs[b][up] * w1 + vs[c][up] * w2
				if z >= hem_z + 0.012 and z <= arm_z:
					img.set_pixel(x, y, white); count.shirt += 1
					if nimg != null: nimg.set_pixel(x * nimg.get_width() / W, y * nimg.get_height() / H, Color(0.5, 0.5, 1.0))
				elif z < hem_z + 0.012 and z > hem_z - 0.1:
					# (and a finger's breadth above the hem too: where the body stands out past the shirt's edge it is
					# the top of his trousers that shows, not a white tooth)
					var was := img.get_pixel(x, y)
					if was.get_luminance() > 0.45 and was.s < 0.35:
						img.set_pixel(x, y, cloth); count.trousers += 1
	# the upper arms, as far as the sleeves reach
	var garr := garment.surface_get_arrays(0)
	var gv: PackedVector3Array = garr[Mesh.ARRAY_VERTEX]; var gb: PackedInt32Array = garr[Mesh.ARRAY_BONES]; var gw: PackedFloat32Array = garr[Mesh.ARRAY_WEIGHTS]
	var gper := gb.size() / gv.size()
	for sd in ["L", "R"]:
		# how far down the arm the sleeve reaches (as a share of shoulder to elbow), from the garment
		var gs: Vector3 = g_at["Bip01 %s UpperArm" % sd]; var ge: Vector3 = g_at["Bip01 %s Forearm" % sd]
		var reach := []
		for i in gv.size():
			var on := 0.0
			for k in gper:
				if str(gn[gb[i * gper + k]]) == "Bip01 %s UpperArm" % sd: on += gw[i * gper + k]
			if on > 0.5: reach.append((gv[i] - gs).dot((ge - gs).normalized()) / gs.distance_to(ge))
		reach.sort()
		if reach.size() < 20: continue
		var sleeve: float = reach[int(reach.size() * 0.9)] - 0.04
		# the same arm in the body's mesh
		var ms := Vector3.ZERO; var me := Vector3.ZERO
		for i in bone.size():
			if bone[i] == "Bip01 %s UpperArm" % sd: ms = skin.get_bind_pose(i).affine_inverse().origin
			if bone[i] == "Bip01 %s Forearm" % sd: me = skin.get_bind_pose(i).affine_inverse().origin
		if ms.distance_to(me) < 0.1: continue
		var ax := (me - ms).normalized(); var alen := ms.distance_to(me)
		var on_arm := PackedFloat32Array(); on_arm.resize(vs.size())
		for i in vs.size():
			for k in per:
				var n: String = bone[bo[i * per + k]]
				if n == "Bip01 %s UpperArm" % sd or n == "Bip01 %s Clavicle" % sd: on_arm[i] += we[i * per + k]
		var painted := 0
		for t in range(0, ix.size(), 3):
			var a := ix[t]; var b := ix[t + 1]; var c := ix[t + 2]
			if (on_arm[a] + on_arm[b] + on_arm[c]) / 3.0 < 0.5: continue
			var ua := (vs[a] - ms).dot(ax) / alen; var ub := (vs[b] - ms).dot(ax) / alen; var uc := (vs[c] - ms).dot(ax) / alen
			if minf(ua, minf(ub, uc)) > sleeve: continue
			var pa := uv[a] * Vector2(W, H); var pb := uv[b] * Vector2(W, H); var pc := uv[c] * Vector2(W, H)
			var area := (pb - pa).cross(pc - pa)
			if absf(area) < 0.5: continue
			var plo := pa.min(pb).min(pc).floor() - Vector2(2, 2); var phi := pa.max(pb).max(pc).ceil() + Vector2(2, 2)
			for y in range(maxi(0, int(plo.y)), mini(H, int(phi.y) + 1)):
				for x in range(maxi(0, int(plo.x)), mini(W, int(phi.x) + 1)):
					var p := Vector2(x + 0.5, y + 0.5)
					var w0 := (pb - p).cross(pc - p) / area; var w1 := (pc - p).cross(pa - p) / area; var w2 := 1.0 - w0 - w1
					if w0 < -0.08 or w1 < -0.08 or w2 < -0.08: continue
					if ua * w0 + ub * w1 + uc * w2 > sleeve: continue
					img.set_pixel(x, y, white); painted += 1
					if nimg != null: nimg.set_pixel(x * nimg.get_width() / W, y * nimg.get_height() / H, Color(0.5, 0.5, 1.0))
		print("   %s arm: the sleeve reaches %.2f of the way to the elbow; %d pixels of the arm under it painted" % [sd, sleeve + 0.04, painted])
	img.save_jpg(path, 0.93)
	if nimg != null: nimg.save_jpg(npath, 0.93)
	print("   painted: ", count, " pixels; now: Godot --headless --path . --import")
	fbx.free(); quit()
