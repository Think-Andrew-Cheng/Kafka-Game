extends SceneTree
## Tints the skin on each Rocketbox body texture (the hands) to the tone of the MetaHuman face it now wears.
## The faces were chosen for the characters, not for the bodies, so a man's hands could be far paler than his face
## (the boatman's by half). Each hand triangle of the body's UV layout is multiplied, per channel, by
## (median face skin) / (median hand skin). The untouched textures are kept in assets_src/skin_backup/ and every run
## starts again from those, so it can be repeated.
##   Godot --headless --path . -s tools/skin_match.gd [-- --key=w1] [--restore]
const KEYS := ["officer", "soldier", "condemned", "w1", "w2", "w3"]
## which body textures carry the hands (the Officer's shirt-sleeves and undershirt textures share his UV layout)
const EXTRA := {"officer": ["officer_shirt", "officer_under"]}
## the second townsman wears leather work gloves: his "hands" are not skin (matching them bleached the gloves cream)
const GLOVED := ["w2"]

func _init():
	var only := ""; var restore := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): only = a.substr(6)
		if a == "--restore": restore = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets_src/skin_backup"))
	for key in KEYS:
		if only != "" and key != only: continue
		var names: Array = ["%s_body" % key] + EXTRA.get(key, [])
		if key in GLOVED:
			for nm in names:
				var backup0 := ProjectSettings.globalize_path("res://assets_src/skin_backup/%s.jpg" % nm)
				if FileAccess.file_exists(backup0): DirAccess.copy_absolute(backup0, ProjectSettings.globalize_path("res://assets/chars/%s.jpg" % nm))
			print(key, ": gloved, left as he was"); continue
		var face := _face_tone(key)
		if face == Color.BLACK:
			print(key, ": no MetaHuman face texture, left alone"); continue
		var m: Node3D = load("res://assets/chars/%s.fbx" % key).instantiate(); root.add_child(m)
		var sk: Skeleton3D = m.get_node("Skeleton3D")
		var mi: MeshInstance3D
		for c in sk.get_children(): if c is MeshInstance3D: mi = c
		for nm in names:
			var path := ProjectSettings.globalize_path("res://assets/chars/%s.jpg" % nm)
			if not FileAccess.file_exists(path): continue
			var backup := ProjectSettings.globalize_path("res://assets_src/skin_backup/%s.jpg" % nm)
			if not FileAccess.file_exists(backup): DirAccess.copy_absolute(path, backup)
			if restore:
				DirAccess.copy_absolute(backup, path); print(nm, ": restored"); continue
			var img := Image.load_from_file(backup)
			var mask := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_L8)
			var tris := _hand_tris(mi, sk)
			var W := img.get_width(); var H := img.get_height()
			for t in tris: _mark(mask, t[0] * Vector2(W, H), t[1] * Vector2(W, H), t[2] * Vector2(W, H))
			# the hands' own tone: the median of the marked pixels that look like skin
			var rs := []; var gs := []; var bs := []
			for y in range(0, H, 2):
				for x in range(0, W, 2):
					if mask.get_pixel(x, y).r < 0.5: continue
					var c := img.get_pixel(x, y)
					if c.r > c.g and c.g > c.b and c.get_luminance() > 0.12: rs.append(c.r); gs.append(c.g); bs.append(c.b)
			if rs.size() < 50:
				print(nm, ": no hand skin found, left alone"); continue
			rs.sort(); gs.sort(); bs.sort()
			var hand := Color(rs[rs.size() / 2], gs[gs.size() / 2], bs[bs.size() / 2])
			var k := Vector3(clampf(face.r / hand.r, 0.4, 1.35), clampf(face.g / hand.g, 0.4, 1.35), clampf(face.b / hand.b, 0.4, 1.35))
			var n := 0
			for y in H:
				for x in W:
					if mask.get_pixel(x, y).r < 0.5: continue
					var c := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(c.r * k.x, c.g * k.y, c.b * k.z)); n += 1
			img.save_jpg(path, 0.93)
			print("%s: hands %s -> face %s, multiplied by %s over %d pixels" % [nm, _c(hand), _c(face), str(k.snapped(Vector3.ONE * 0.01)), n])
		m.free()
	quit()

func _c(c: Color) -> String: return "(%.2f, %.2f, %.2f)" % [c.r, c.g, c.b]

## the median skin colour of the face the game shows (the tuned base colour where there is one)
func _face_tone(key: String) -> Color:
	var dir := "res://assets/metahuman/%s/dcc" % key
	var d := DirAccess.open(dir)
	if d == null: return Color.BLACK
	for sub in d.get_directories():
		for nm in ["Head_Basecolor_tuned.png", "Head_Basecolor.png"]:
			var p := ProjectSettings.globalize_path("%s/%s/Maps/%s" % [dir, sub, nm])
			if not FileAccess.file_exists(p): continue
			var img := Image.load_from_file(p)
			img.resize(256, 256, Image.INTERPOLATE_BILINEAR)
			var rs := []; var gs := []; var bs := []
			for y in 256:
				for x in 256:
					var c := img.get_pixel(x, y)
					var lum := c.get_luminance()
					if lum > 0.12 and lum < 0.9 and c.r > c.g and c.g > c.b and c.r - c.b > 0.05 and c.r - c.b < 0.5: rs.append(c.r); gs.append(c.g); bs.append(c.b)
			if rs.size() < 100: continue
			rs.sort(); gs.sort(); bs.sort()
			return Color(rs[rs.size() / 2], gs[gs.size() / 2], bs[bs.size() / 2])
	return Color.BLACK

## the body's triangles that belong to the hands and fingers, as UV triples
func _hand_tris(mi: MeshInstance3D, sk: Skeleton3D) -> Array:
	var out := []
	var skin := mi.skin
	for s in mi.mesh.get_surface_count():
		if not mi.mesh.surface_get_material(s).resource_name.to_lower().contains("body"): continue
		var arr := mi.mesh.surface_get_arrays(s)
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var nb := bo.size() / uv.size()
		var hand := PackedByteArray(); hand.resize(uv.size())
		for v in uv.size():
			var bi := 0; var bw := -1.0
			for k in nb:
				if we[v * nb + k] > bw: bw = we[v * nb + k]; bi = bo[v * nb + k]
			var bn := skin.get_bind_name(bi)
			if bn == &"": bn = sk.get_bone_name(skin.get_bind_bone(bi))
			hand[v] = 1 if (str(bn).contains("Hand") or str(bn).contains("Finger")) else 0
		for t in range(0, ix.size(), 3):
			if hand[ix[t]] + hand[ix[t + 1]] + hand[ix[t + 2]] == 3: out.append([uv[ix[t]], uv[ix[t + 1]], uv[ix[t + 2]]])
	return out

func _mark(mask: Image, a: Vector2, b: Vector2, c: Vector2) -> void:
	var lo := a.min(b).min(c).floor() - Vector2(1, 1); var hi := a.max(b).max(c).ceil() + Vector2(1, 1)
	var area := (b - a).cross(c - a)
	if absf(area) < 0.25: return
	for y in range(maxi(0, int(lo.y)), mini(mask.get_height(), int(hi.y) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(mask.get_width(), int(hi.x) + 1)):
			var p := Vector2(x + 0.5, y + 0.5)
			var w0 := (b - p).cross(c - p) / area; var w1 := (c - p).cross(a - p) / area; var w2 := 1.0 - w0 - w1
			if w0 < -0.06 or w1 < -0.06 or w2 < -0.06: continue
			mask.set_pixel(x, y, Color.WHITE)
