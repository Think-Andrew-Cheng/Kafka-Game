extends SceneTree
## Marks the part of a fitted garment that hangs free (a tunic's skirt, a shirt's tail), so that it can swing:
##   Godot --headless --path . -s tools/garment_hang.gd -- --key=officer [--inspect] [--top=0.06] [--arm=0.2]
##
## A fitted garment is skinned to the body's bones and nothing else, so its skirt moved as one piece with the hips: a
## man who set off, turned or stopped did so inside a tin skirt. Cloth that hangs free trails behind when he starts,
## swings on when he stops and comes round late when he turns (Character._hang, which leads a shader that moves the
## marked cloth). What that needs from the garment is a number for every vertex: 0 where the cloth lies on the body
## and 1 at the hem. It is written here into the vertex colours' red (nothing else uses them):
##   - only the surface called "coat" (the tunic), or a garment's only surface (the shirt), is marked;
##   - the mark runs from 0 at the waist (the bottom of the belt; with no belt, --top metres above the hip joints) to 1
##     at the hem, eased. The hem is the lowest cloth that hangs from the hips (not cloth carried by a shin or a foot);
##   - cloth that belongs to an arm (more than --arm of its weight on arm bones) is left out: cuffs hang by the hips
##     too. So is cloth carried by a shin or a foot.
## Triangles of no area are dropped on the way, with the vertices only they used (the Officer's tunic had 27,000 of
## them, 38,000 vertices; a hundred joined points skinned to different bones and opened into slivers when he moved).
## The surfaces are otherwise written back as they were, with their levels of detail made again. Running it twice
## changes nothing more.

func _init():
	var key := "officer"; var inspect := false; var top := 0.17; var arm := 0.2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): key = a.substr(6)
		if a == "--inspect": inspect = true
		if a.begins_with("--top="): top = float(a.substr(6))
		if a.begins_with("--arm="): arm = float(a.substr(6))
	var path := "res://assets/garments/%s.res" % key
	var m: ArrayMesh = load(path)
	var names: Array = m.get_meta("bind_names"); var poses: Array = m.get_meta("bind_poses")
	var at := {}                                     # bone name -> where its joint is in the fitted pose
	for i in names.size(): at[str(names[i])] = (poses[i] as Transform3D).affine_inverse().origin
	var hip_y: float = ((at["Bip01 L Thigh"] as Vector3).y + (at["Bip01 R Thigh"] as Vector3).y) * 0.5
	var knee_y: float = (at["Bip01 L Calf"] as Vector3).y
	var kind := []                                   # per bone: "arm", "shin", "hip" or ""
	for n in names:
		var s := str(n)
		if s.contains("Clavicle") or s.contains("UpperArm") or s.contains("Forearm") or s.contains("Hand") or s.contains("Finger"): kind.append("arm")
		elif s.contains("Calf") or s.contains("Foot") or s.contains("Toe"): kind.append("shin")
		elif s.contains("Pelvis") or s.contains("Spine") or s == "Bip01": kind.append("hip")
		else: kind.append("")
	# the waist: the bottom of the belt, if the garment has one
	var waist := hip_y + top
	var cloth_s := -1
	for s in m.get_surface_count():
		var nm := m.surface_get_name(s).to_lower()
		if nm.contains("belt") and not nm.contains("button"):
			var lo := 1e9
			for v in (m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array): lo = minf(lo, v.y)
			waist = lo
		if nm.contains("coat") or m.get_surface_count() == 1: cloth_s = s
	print(key, ": hip joints at ", snappedf(hip_y, 0.001), ", knees at ", snappedf(knee_y, 0.001), ", waist taken at ", snappedf(waist, 0.001))
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / vs.size()
		# triangles of no area go, and the vertices only they used
		var keep_ix := PackedInt32Array(); var used := PackedInt32Array(); used.resize(vs.size()); used.fill(-1)
		var flat := 0
		for t in range(0, ix.size(), 3):
			if (vs[ix[t + 1]] - vs[ix[t]]).cross(vs[ix[t + 2]] - vs[ix[t]]).length() < 2e-9: flat += 1
			else:
				for k in 3: keep_ix.append(ix[t + k])
		var n_new := 0
		for i in keep_ix.size():
			if used[keep_ix[i]] < 0: used[keep_ix[i]] = n_new; n_new += 1
			keep_ix[i] = used[keep_ix[i]]
		var out_arr := []; out_arr.resize(Mesh.ARRAY_MAX)
		for a in Mesh.ARRAY_MAX:
			if arr[a] == null or a == Mesh.ARRAY_INDEX or a == Mesh.ARRAY_COLOR: continue
			var each: int = arr[a].size() / vs.size()
			var dst = arr[a].duplicate(); dst.resize(n_new * each)
			for i in vs.size():
				if used[i] < 0: continue
				for k in each: dst[used[i] * each + k] = arr[a][i * each + k]
			out_arr[a] = dst
		out_arr[Mesh.ARRAY_INDEX] = keep_ix
		var nv: PackedVector3Array = out_arr[Mesh.ARRAY_VERTEX]
		var nbo: PackedInt32Array = out_arr[Mesh.ARRAY_BONES]; var nwe: PackedFloat32Array = out_arr[Mesh.ARRAY_WEIGHTS]
		var col := PackedColorArray(); col.resize(n_new); col.fill(Color(0, 0, 0, 1))
		var marked := 0; var hem := waist; var sleeved := 0
		if s == cloth_s:
			# what each vertex's weight is on: arms, shins, hips
			var on := []
			var hangs := []                  # heights of cloth that hangs from the hips
			for i in n_new:
				var w := {"arm": 0.0, "shin": 0.0, "hip": 0.0, "": 0.0}
				for k in per: w[kind[nbo[i * per + k]]] += nwe[i * per + k]
				on.append(w)
				if nv[i].y < waist and w.shin < 0.02 and w.arm < 0.02 and w.hip > 0.3: hangs.append(nv[i].y)
			hangs.sort()
			# (the lowest of it, a few stray vertices aside; never below the knee: that is a trouser leg)
			if hangs.size() > 20: hem = maxf(hangs[int(hangs.size() * 0.01)], knee_y + 0.02)
			for i in n_new:
				var w: Dictionary = on[i]
				var k := clampf((waist - nv[i].y) / maxf(waist - hem, 0.01), 0.0, 1.0)
				k = k * k * (3.0 - 2.0 * k)
				# (eased out toward the arms and shins rather than cut: a hard edge would show as a crease)
				k *= (1.0 - clampf(w.arm / arm, 0.0, 1.0)) * (1.0 - clampf(w.shin * 4.0, 0.0, 1.0))
				if nv[i].y < hem - 0.03: k = 0.0
				# the sleeves: how free each vertex of a sleeve is to hang (green: the left arm's, blue: the right's), and
				# how much of it goes with the forearm (alpha). Nothing at the shoulder, where it is sewn in; most from the
				# middle of the upper arm to the elbow and beyond; less again toward a cuff, which sits at the wrist.
				var g := 0.0; var bl := 0.0; var fore := 1.0
				for sd in ["L", "R"]:
					var wu := 0.0; var wf := 0.0
					for q in per:
						var bn := str(names[nbo[i * per + q]])
						if not bn.contains(" %s " % sd): continue
						if bn.contains("UpperArm"): wu += nwe[i * per + q]
						elif bn.contains("Forearm") or bn.contains("Hand"): wf += nwe[i * per + q]
					if wu + wf < 0.5: continue
					var sh: Vector3 = at["Bip01 %s UpperArm" % sd]; var el: Vector3 = at["Bip01 %s Forearm" % sd]; var wr: Vector3 = at["Bip01 %s Hand" % sd]
					var uu := clampf((nv[i] - sh).dot((el - sh).normalized()) / sh.distance_to(el), 0.0, 1.0)
					var uf := clampf((nv[i] - el).dot((wr - el).normalized()) / el.distance_to(wr), 0.0, 1.2)
					var free_up := clampf((uu - 0.15) / 0.45, 0.0, 1.0); free_up = free_up * free_up * (3.0 - 2.0 * free_up)
					var to_cuff := clampf((uf - 0.45) / 0.55, 0.0, 1.0); to_cuff = to_cuff * to_cuff * (3.0 - 2.0 * to_cuff)
					fore = wf / (wu + wf)
					var free := lerpf(free_up, 1.0 - 0.7 * to_cuff, fore) * clampf((wu + wf - 0.5) / 0.4, 0.0, 1.0)
					if sd == "L": g = free
					else: bl = free
				col[i] = Color(k, g, bl, fore)
				if k > 0.02: marked += 1
				if g + bl > 0.02: sleeved += 1
		out_arr[Mesh.ARRAY_COLOR] = col
		print("   surface %d '%s': %d triangles of no area dropped (%d left), %d of %d vertices kept%s" % [s, m.surface_get_name(s), flat, keep_ix.size() / 3, n_new, vs.size(),
			"; hem at %.3f, %.2f m of cloth hangs below the waist, %d vertices marked, %d of the sleeves" % [hem, waist - hem, marked, sleeved] if s == cloth_s else ""])
		if s == cloth_s: im.set_meta("hang", {"waist": waist, "hem": hem})
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, out_arr, [], {}, m.surface_get_material(s), m.surface_get_name(s))
	if inspect: quit(); return
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	out.set_meta("bind_names", names); out.set_meta("bind_poses", poses)
	if im.has_meta("hang"): out.set_meta("hang", im.get_meta("hang"))
	ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
	print("saved ", path)
	quit()
