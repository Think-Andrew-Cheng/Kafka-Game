extends SceneTree
## Smooths the Rocketbox bodies for characters that wear MetaHuman heads: one level of Loop subdivision of the body
## surface, computed on welded positions so UV seams stay closed, with UVs, colours and skin weights interpolated.
## The head surfaces (hidden under the MetaHuman) and the face blendshapes are dropped.
## Godot --headless --path . -s tools/rb_smooth.gd [-- --key=officer]

func _init():
	var keys := ["officer", "soldier", "condemned", "w1", "w2", "w3"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): keys = [a.substr(6)]
	for k in keys:
		var t0 := Time.get_ticks_msec()
		var m: Node3D = load("res://assets/chars/%s.fbx" % k).instantiate()
		for c in m.find_children("*", "MeshInstance3D", true, false):
			var src: ArrayMesh = c.mesh
			var out := ArrayMesh.new()
			for s in src.get_surface_count():
				var mat := src.surface_get_material(s)
				var nm := (mat.resource_name if mat else "").to_lower()
				if not nm.contains("body"): continue
				var arr := _loop(src.surface_get_arrays(s))
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				out.surface_set_material(out.get_surface_count() - 1, mat)
				print(k, " ", nm, ": ", src.surface_get_array_len(s), " -> ", (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), " verts")
			if out.get_surface_count() > 0:
				ResourceSaver.save(out, "res://assets/chars/%s_body_smooth.res" % k, ResourceSaver.FLAG_COMPRESS)
		m.free()
		print(k, " done in ", Time.get_ticks_msec() - t0, " ms")
	quit()

func _loop(arr: Array) -> Array:
	var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var UV: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var COL = arr[Mesh.ARRAY_COLOR]
	var BO: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var WE: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nb := BO.size() / V.size()
	# weld by position
	var weld := PackedInt32Array(); weld.resize(V.size())
	var wpos := PackedVector3Array()
	var seen := {}
	for v in V.size():
		var key := Vector3i((V[v] * 100000.0).round())
		if not seen.has(key):
			seen[key] = wpos.size(); wpos.append(V[v])
		weld[v] = seen[key]
	var nw := wpos.size()
	# welded edges -> opposite welded vertices; welded neighbours
	var edges := {}
	var nbrs := []; nbrs.resize(nw)
	for w in nw: nbrs[w] = {}
	for t in range(0, I.size(), 3):
		for e in 3:
			var a := weld[I[t + e]]; var b := weld[I[t + (e + 1) % 3]]; var c := weld[I[t + (e + 2) % 3]]
			var ek := Vector2i(mini(a, b), maxi(a, b))
			if not edges.has(ek): edges[ek] = []
			edges[ek].append(c)
			nbrs[a][b] = true; nbrs[b][a] = true
	# boundary vertices and their boundary neighbours
	var bnd := {}
	for ek in edges:
		if edges[ek].size() == 1:
			for p in [ek.x, ek.y]:
				if not bnd.has(p): bnd[p] = []
			bnd[ek.x].append(ek.y); bnd[ek.y].append(ek.x)
	# new positions of the original (welded) vertices
	var vpos := PackedVector3Array(); vpos.resize(nw)
	for w in nw:
		if bnd.has(w):
			var bn: Array = bnd[w]
			if bn.size() == 2: vpos[w] = wpos[w] * 0.75 + (wpos[bn[0]] + wpos[bn[1]]) * 0.125
			else: vpos[w] = wpos[w]
		else:
			var ks: Array = nbrs[w].keys()
			var n := ks.size()
			if n < 3: vpos[w] = wpos[w]; continue
			var beta := 3.0 / 16.0 if n == 3 else 3.0 / (8.0 * n)
			var sum := Vector3.ZERO
			for q in ks: sum += wpos[q]
			vpos[w] = wpos[w] * (1.0 - n * beta) + sum * beta
	# edge points
	var epos := {}
	for ek in edges:
		var opp: Array = edges[ek]
		if opp.size() == 2: epos[ek] = (wpos[ek.x] + wpos[ek.y]) * 0.375 + (wpos[opp[0]] + wpos[opp[1]]) * 0.125
		else: epos[ek] = (wpos[ek.x] + wpos[ek.y]) * 0.5
	# output: original corners keep their attributes; edge points blend the two corners' attributes
	var oV := PackedVector3Array(); var oUV := PackedVector2Array(); var oC := PackedColorArray()
	var oB := PackedInt32Array(); var oW := PackedFloat32Array(); var oI := PackedInt32Array()
	var has_col: bool = COL != null and (COL as PackedColorArray).size() == V.size()
	var welds := PackedInt32Array()
	for v in V.size():
		oV.append(vpos[weld[v]]); oUV.append(UV[v]); welds.append(weld[v])
		if has_col: oC.append(COL[v])
		for k in 4:
			oB.append(BO[v * nb + k] if k < nb else 0); oW.append(WE[v * nb + k] if k < nb else 0.0)
	var emap := {}
	for t in range(0, I.size(), 3):
		var mids := []
		for e in 3:
			var i0 := I[t + e]; var i1 := I[t + (e + 1) % 3]
			var key := Vector2i(mini(i0, i1), maxi(i0, i1))
			if not emap.has(key):
				var a := weld[i0]; var b := weld[i1]
				emap[key] = oV.size()
				oV.append(epos[Vector2i(mini(a, b), maxi(a, b))]); oUV.append((UV[i0] + UV[i1]) * 0.5); welds.append(-1)
				if has_col: oC.append(COL[i0].lerp(COL[i1], 0.5))
				var acc := {}
				for src in [i0, i1]:
					for k in nb:
						var w := WE[src * nb + k]
						if w > 0.0: acc[BO[src * nb + k]] = acc.get(BO[src * nb + k], 0.0) + w * 0.5
				var bs := acc.keys(); bs.sort_custom(func(x, y): return acc[x] > acc[y])
				var tot := 0.0
				for k in mini(4, bs.size()): tot += acc[bs[k]]
				for k in 4:
					oB.append(bs[k] if k < bs.size() else 0); oW.append(acc[bs[k]] / tot if k < bs.size() else 0.0)
			mids.append(emap[key])
		var c0 := I[t]; var c1 := I[t + 1]; var c2 := I[t + 2]
		var m01: int = mids[0]; var m12: int = mids[1]; var m20: int = mids[2]
		for tri in [[c0, m01, m20], [m01, c1, m12], [m20, m12, c2], [m01, m12, m20]]:
			oI.append(tri[0]); oI.append(tri[1]); oI.append(tri[2])
	# smooth normals across seams: accumulate by position
	var nacc := {}
	for t in range(0, oI.size(), 3):
		var a := oV[oI[t]]; var b := oV[oI[t + 1]]; var c := oV[oI[t + 2]]
		var fn := (c - a).cross(b - a)   # Godot's clockwise front faces
		for q in 3:
			var key := Vector3i((oV[oI[t + q]] * 100000.0).round())
			nacc[key] = nacc.get(key, Vector3.ZERO) + fn
	var oN := PackedVector3Array(); oN.resize(oV.size())
	for v in oV.size(): oN[v] = (nacc[Vector3i((oV[v] * 100000.0).round())] as Vector3).normalized()
	var out := []; out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = oV; out[Mesh.ARRAY_NORMAL] = oN; out[Mesh.ARRAY_TEX_UV] = oUV
	if has_col: out[Mesh.ARRAY_COLOR] = oC
	out[Mesh.ARRAY_BONES] = oB; out[Mesh.ARRAY_WEIGHTS] = oW; out[Mesh.ARRAY_INDEX] = oI
	# tangents for the normal maps
	var st := SurfaceTool.new(); st.create_from_arrays(out); st.generate_tangents()
	var res := st.commit_to_arrays()
	return res
