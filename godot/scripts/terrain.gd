class_name Terrain
## "A small, deep, sandy valley, closed in on all sides by barren slopes": the same height function as the browser
## build, meshed finer and shaded with wind ripples, strata and grit instead of a flat vertex colour.

const TEA_Z := 60.0
const TEA_Y := -3.0
static var harbour_px = null   # set once the pier is built

static func path_x(z: float) -> float:
	return sin((z - 10.0) * 0.075) * 3.5 if z > 10.0 else 0.0

static func path_y(z: float) -> float:
	if z < 12.0: return 0.0
	if z < 28.0: return 2.2 * U.ss(12, 28, z)
	return 2.2 - 5.2 * U.ss(28, 50, z)

static func noise(x: float, z: float) -> float:
	return sin(x * 0.31 + z * 0.17) * 0.6 + sin(x * 0.07 - z * 0.11) * 1.4 + sin(x * 1.3 + z * 0.9) * 0.12

static func tea_x() -> float:
	return sin(50.0 * 0.075) * 3.5 - 9.5

static func H(x: float, z: float) -> float:
	var tx := tea_x()
	if absf(x - tx) < 3.7 and absf(z - TEA_Z) < 4.7: return TEA_Y
	var r := sqrt(x * x + z * z)
	var inner := 12.0 * U.ss(12.5, 21.5, r) + (noise(x, z) * U.ss(14, 20, r) if r > 14.0 else 0.0)
	var outer := 13.0 + noise(x, z) * (1.0 - 0.85 * U.ss(40, 55, z)) - 16.0 * U.ss(26, 50, z)
	outer = maxf(outer, -3.0 + 12.0 * U.ss(26, 62, absf(x)))
	var h := minf(inner, outer)
	if z > 72.0: h = minf(h, -3.0 - 5.0 * U.ss(72, 84, z))
	if z > 8.0:
		var dx := absf(x - path_x(z))
		h = minf(h, path_y(z) + maxf(0.0, dx - 2.0) * 2.4)
	return h

static func ground_at(x: float, z: float) -> float:
	if harbour_px != null and absf(x - harbour_px) < 1.1 and z > 72.5 and z < 95.0:
		return maxf(height_final(x, z), -3.075)
	return height_final(x, z)

## extra relief for the slopes: erosion gullies and ledges carved into the rock, kept off the valley floor and the path
static func relief(x: float, z: float, h: float) -> float:
	var r := sqrt(x * x + z * z)
	var w := U.ss(13.5, 19.0, r) * U.ss(-1.0, 3.0, h)
	if z > 8.0: w *= U.ss(2.5, 5.0, absf(x - path_x(z)))
	if absf(x - tea_x()) < 6.0 and absf(z - TEA_Z) < 7.0: w = 0.0
	if z > 46.0: w *= 1.0 - U.ss(46.0, 52.0, z)
	if w <= 0.0: return 0.0
	var ang := atan2(z, x)
	var gully := pow(absf(sin(ang * 38.0 + sin(h * 0.6) * 1.4)), 6.0)
	var hh := h + sin(x * 0.23 + z * 0.31) * 0.9 + sin(x * 0.71 - z * 0.53) * 0.35
	var ledge := floorf(hh * 0.8) / 0.8 - hh
	return w * (-gully * 0.6 + ledge * 0.18 + sin(x * 2.1 + z * 1.7) * 0.1 + sin(x * 4.3 - z * 3.1) * 0.04)

static func height_final(x: float, z: float) -> float:
	var h := H(x, z)
	return h + relief(x, z, h)

## How high the ground is DRAWN at (x, z): the terrain is a net of points two thirds of a metre apart with flat
## triangles between them, and on the slopes, where the height changes fast (gullies, ledges), a triangle can lie
## decimetres over or under the height height_final gives for a point inside it. Whatever is set down on the slopes
## (plants, stones, rocks) is set on this, or it floats over its own shadow or sinks. Before the terrain is built
## (and in tools that never build it) it is height_final.
static var _drawn: PackedFloat32Array
static var _drawn_n := 0
static var _drawn_step := 1.0
static var _drawn_x0 := 0.0
static var _drawn_z0 := 0.0
static func drawn_at(x: float, z: float) -> float:
	if _drawn_n < 2: return height_final(x, z)
	var fx := (x - _drawn_x0) / _drawn_step; var fz := (z - _drawn_z0) / _drawn_step
	var i := int(floor(fx)); var j := int(floor(fz))
	if i < 0 or j < 0 or i >= _drawn_n - 1 or j >= _drawn_n - 1: return height_final(x, z)
	var u := fx - i; var v := fz - j
	var a := _drawn[j * _drawn_n + i]; var b := _drawn[j * _drawn_n + i + 1]
	var c := _drawn[(j + 1) * _drawn_n + i]; var d := _drawn[(j + 1) * _drawn_n + i + 1]
	# (each square is cut the way build() cuts it: a-b-c and b-d-c)
	if u + v <= 1.0: return a + (b - a) * u + (c - a) * v
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)

static func build(parent: Node3D, segs := 360) -> Node3D:
	var size := 240.0
	var n := segs + 1
	var step := size / segs
	var x0 := -size * 0.5
	var z0 := -size * 0.5 + 30.0
	var hs := PackedFloat32Array(); hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = height_final(x0 + i * step, z0 + j * step)
	_drawn = hs; _drawn_n = n; _drawn_step = step; _drawn_x0 = x0; _drawn_z0 = z0
	var verts := PackedVector3Array(); verts.resize(n * n)
	var norms := PackedVector3Array(); norms.resize(n * n)
	var cols := PackedColorArray(); cols.resize(n * n)
	var uvs := PackedVector2Array(); uvs.resize(n * n)
	var c_sand := U.hexc(0xc8a77c); var c_rock := U.hexc(0x987654); var c_dark := U.hexc(0x6a5138)
	var c_path := U.hexc(0xa98a63); var c_wet := U.hexc(0x8a7258); var c_gully := U.hexc(0x6f5640)
	for j in n:
		for i in n:
			var k := j * n + i
			var x := x0 + i * step
			var z := z0 + j * step
			var y := hs[k]
			var hl := hs[j * n + maxi(i - 1, 0)]; var hr := hs[j * n + mini(i + 1, n - 1)]
			var hd := hs[maxi(j - 1, 0) * n + i]; var hu := hs[mini(j + 1, n - 1) * n + i]
			var nrm := Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			verts[k] = Vector3(x, y, z); norms[k] = nrm
			uvs[k] = Vector2(x, z)
			var slope := 1.0 - nrm.y
			var c := c_sand.lerp(c_rock, U.ss(0.08, 0.35, slope)).lerp(c_dark, U.ss(0.35, 0.75, slope) * 0.9)
			if slope > 0.12:
				var gl := pow(absf(sin(atan2(z, x) * 38.0 + sin(y * 0.6) * 1.4)), 6.0)
				c = c.lerp(c_gully, gl * U.ss(0.12, 0.5, slope) * 0.85)
			if z > 8.0:
				var dx := absf(x - path_x(z))
				c = c.lerp(c_path, (1.0 - U.ss(1.0, 2.2, dx)) * 0.55 * (1.0 - U.ss(0.08, 0.3, slope)))
			if y < -3.3: c = c.lerp(c_wet, U.ss(-3.3, -3.9, y))
			var patch := 0.5 + 0.5 * sin(x * 0.21 + sin(z * 0.13) * 2.1) * cos(z * 0.17 - x * 0.07)
			var f := 0.74 + 0.34 * patch + float((k * 7919) % 17) / 17.0 * 0.04
			# the alpha channel carries how trodden the ground is (the path and the floor round the machine)
			var trod := 0.0
			if z > 8.0: trod = 1.0 - U.ss(1.0, 2.4, absf(x - path_x(z)))
			trod = maxf(trod, 1.0 - U.ss(3.0, 7.0, Vector2(x, z - 1.0).length()))
			cols[k] = Color(c.r * f, c.g * f, c.b * f, trod)
	# Keep the original grid, normals and colours, but give the renderer bounded
	# patches. A single valley-wide AABB kept all 259,200 triangles in every
	# camera/shadow pass even when most of the valley was outside that view.
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	parent.add_child(terrain)
	var material := Mats.terrain()
	const PATCH_SEGMENTS := 60
	for row in range(0, segs, PATCH_SEGMENTS):
		for col in range(0, segs, PATCH_SEGMENTS):
			var width := mini(PATCH_SEGMENTS, segs - col)
			var depth := mini(PATCH_SEGMENTS, segs - row)
			var patch_verts := PackedVector3Array()
			var patch_norms := PackedVector3Array()
			var patch_cols := PackedColorArray()
			var patch_uvs := PackedVector2Array()
			for j in depth + 1:
				var first := (row + j) * n + col
				patch_verts.append_array(verts.slice(first, first + width + 1))
				patch_norms.append_array(norms.slice(first, first + width + 1))
				patch_cols.append_array(cols.slice(first, first + width + 1))
				patch_uvs.append_array(uvs.slice(first, first + width + 1))
			var indices := PackedInt32Array(); indices.resize(width * depth * 6)
			var cursor := 0
			for j in depth:
				for i in width:
					var a := j * (width + 1) + i
					var b := a + 1; var c := a + width + 1; var d := c + 1
					indices[cursor] = a; indices[cursor + 1] = b; indices[cursor + 2] = c
					indices[cursor + 3] = b; indices[cursor + 4] = d; indices[cursor + 5] = c
					cursor += 6
			var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = patch_verts; arrays[Mesh.ARRAY_NORMAL] = patch_norms
			arrays[Mesh.ARRAY_COLOR] = patch_cols; arrays[Mesh.ARRAY_TEX_UV] = patch_uvs
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var patch := MeshInstance3D.new()
			patch.name = "Patch_%d_%d" % [col, row]
			patch.mesh = mesh; patch.material_override = material
			patch.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			terrain.add_child(patch)
	return terrain
