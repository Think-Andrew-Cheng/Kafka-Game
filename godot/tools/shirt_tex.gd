extends SceneTree
## Builds the Officer's shirt-sleeves texture, officer_shirt.jpg: what his body wears once the long tunic is off.
##   Godot --headless --path . -s tools/shirt_tex.gd
##
## The body under the tunic is the Rocketbox officer, modelled in a hip-length jacket over trousers. Its texture is
## laid out in islands (the jacket's trunk, each sleeve, each cuff, each leg, each shoe, each hand), and each island
## is painted whole: everything that is jacket becomes plain linen (a long shirt worn loose, ending where the jacket's
## own hem is modelled), the legs keep the navy uniform trousers of officer_body.jpg, and shoes and hands stay as
## they are. So the shirt ends at a real edge of the body's shape.
## (It used to end at a height: triangles with a corner below 0.98 m went navy, which cut across the jacket's skirt
## in a row of teeth. A level line at that height would be no better: the skirt below it is still jacket-shaped.)
## Running this again changes nothing: linen is put back wherever the shirt had been painted over.

func _init():
	var m: Node3D = load("res://assets/chars/officer.fbx").instantiate(); root.add_child(m)
	var sk: Skeleton3D = m.get_node("Skeleton3D")
	var mi: MeshInstance3D
	for c in sk.get_children(): if c is MeshInstance3D: mi = c
	var path := ProjectSettings.globalize_path("res://assets/chars/officer_shirt.jpg")
	var shirt: Image = Image.load_from_file(path)
	var navy: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/chars/officer_body.jpg"))
	if navy.get_size() != shirt.get_size(): navy.resize(shirt.get_width(), shirt.get_height())
	var W := shirt.get_width(); var H := shirt.get_height()
	# the linen's own colour: the middle of what is light and unsaturated in the texture
	var sum := Vector3.ZERO; var n := 0
	for y in range(0, H, 8):
		for x in range(0, W, 8):
			var c := shirt.get_pixel(x, y)
			if c.get_luminance() > 0.6 and c.s < 0.2: sum += Vector3(c.r, c.g, c.b); n += 1
	var linen := Color(sum.x / n, sum.y / n, sum.z / n)
	var skin := mi.skin
	var count := {"linen": 0, "trousers": 0, "left": 0}
	for s in mi.mesh.get_surface_count():
		if not mi.mesh.surface_get_material(s).resource_name.to_lower().contains("body"): continue
		var arr := mi.mesh.surface_get_arrays(s)
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var nb := bo.size() / uv.size()
		# each vertex's main bone
		var main := []
		for v in uv.size():
			var bi := 0; var bw := -1.0
			for k in nb:
				if we[v * nb + k] > bw: bw = we[v * nb + k]; bi = bo[v * nb + k]
			var bn := skin.get_bind_name(bi)
			main.append(str(bn) if bn != &"" else sk.get_bone_name(skin.get_bind_bone(bi)))
		# islands: vertices that share a place in the texture, joined through triangles
		var at := {}; var place := PackedInt32Array(); place.resize(uv.size()); var np := 0
		for v in uv.size():
			var k := Vector2i((uv[v] * 8192.0).round())
			if not at.has(k): at[k] = np; np += 1
			place[v] = at[k]
		var par := PackedInt32Array(); par.resize(np)
		for i in np: par[i] = i
		var find := func(x: int) -> int:
			while par[x] != x:
				par[x] = par[par[x]]; x = par[x]
			return x
		for t in range(0, ix.size(), 3):
			var a: int = find.call(place[ix[t]])
			par[find.call(place[ix[t + 1]])] = a; par[find.call(place[ix[t + 2]])] = a
		var tally := {}          # island -> {legs, feet, fingers, n}
		for v in uv.size():
			var r: int = find.call(place[v])
			if not tally.has(r): tally[r] = {"legs": 0, "feet": 0, "fingers": 0, "n": 0}
			var b: String = main[v]
			tally[r].n += 1
			if b.contains("Thigh") or b.contains("Calf"): tally[r].legs += 1
			if b.contains("Foot") or b.contains("Toe"): tally[r].feet += 1
			if b.contains("Finger"): tally[r].fingers += 1
		for t in range(0, ix.size(), 3):
			var tl: Dictionary = tally[find.call(place[ix[t]])]
			var what := "linen"
			if tl.fingers > 0 or tl.feet * 2 > tl.n: what = "left"              # a hand, a shoe
			elif tl.legs * 2 > tl.n: what = "trousers"                           # a leg
			count[what] += 1
			if what != "left": _paint(shirt, navy, linen, uv[ix[t]] * Vector2(W, H), uv[ix[t + 1]] * Vector2(W, H), uv[ix[t + 2]] * Vector2(W, H), what == "trousers")
	shirt.save_jpg(path, 0.92)
	print("triangles: ", count, "; linen ", linen)
	m.free(); quit()

## one triangle of the texture: the uniform's navy, or linen wherever it is not linen already
func _paint(dst: Image, navy: Image, linen: Color, a: Vector2, b: Vector2, c: Vector2, trousers: bool) -> void:
	var lo := a.min(b).min(c).floor() - Vector2(2, 2); var hi := a.max(b).max(c).ceil() + Vector2(2, 2)
	var area := (b - a).cross(c - a)
	if absf(area) < 0.5: return
	for y in range(maxi(0, int(lo.y)), mini(dst.get_height(), int(hi.y) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(dst.get_width(), int(hi.x) + 1)):
			var p := Vector2(x + 0.5, y + 0.5)
			var w0 := (b - p).cross(c - p) / area; var w1 := (c - p).cross(a - p) / area; var w2 := 1.0 - w0 - w1
			if w0 < -0.1 or w1 < -0.1 or w2 < -0.1: continue
			if trousers: dst.set_pixel(x, y, navy.get_pixel(x, y))
			else:
				var was := dst.get_pixel(x, y)
				if was.get_luminance() < 0.6 or was.s > 0.2: dst.set_pixel(x, y, linen)
