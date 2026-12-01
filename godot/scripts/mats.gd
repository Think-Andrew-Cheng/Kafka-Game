class_name Mats
## The material library: gleaming brass and gold, rusted iron, oiled wood, leather, glass, plaster and tile.
## Every texture is generated here (noise, brushed streaks, panel seams and rivets), so the project needs no downloads.

static var _cache := {}

static func noise(seed: int, freq := 0.02, octaves := 5, size := 512, as_normal := false, bump := 8.0, kind := FastNoiseLite.TYPE_SIMPLEX_SMOOTH, fractal := FastNoiseLite.FRACTAL_FBM) -> NoiseTexture2D:
	var key := "n%d_%f_%d_%d_%s_%f_%d_%d" % [seed, freq, octaves, size, as_normal, bump, kind, fractal]
	if _cache.has(key): return _cache[key]
	var fn := FastNoiseLite.new()
	fn.seed = seed; fn.frequency = freq; fn.fractal_octaves = octaves; fn.noise_type = kind; fn.fractal_type = fractal
	var t := NoiseTexture2D.new()
	t.width = size; t.height = size; t.seamless = true; t.noise = fn
	t.as_normal_map = as_normal; t.bump_strength = bump
	t.generate_mipmaps = true
	_cache[key] = t
	return t

## fine directional streaks, like metal polished by a rag always in the same direction
static func brushed(seed: int, size := 512) -> ImageTexture:
	var key := "brushed%d" % seed
	if _cache.has(key): return _cache[key]
	var fn := FastNoiseLite.new(); fn.seed = seed; fn.frequency = 0.35; fn.fractal_octaves = 3
	var img := fn.get_seamless_image(size, 8)
	img.resize(size, size, Image.INTERPOLATE_BILINEAR)
	var fn2 := FastNoiseLite.new(); fn2.seed = seed + 7; fn2.frequency = 0.012; fn2.fractal_octaves = 4
	var blot := fn2.get_seamless_image(size, size)
	# blend: streaks modulated by larger smudges
	for y in range(0, size):
		for x in range(0, size, 1):
			var a := img.get_pixel(x, y).r
			var b := blot.get_pixel(x, y).r
			var v := clampf(0.35 + (a - 0.5) * 0.45 + (b - 0.5) * 0.7, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t

## an engraved plate: grime blots, seams between panels and a double row of domed rivets beside each seam
static func plate_textures(base: Color, panels: int, seed: int, size := 1024, rust := false) -> Array:
	var key := "plate%s_%d_%d_%s" % [base.to_html(), panels, seed, rust]
	if _cache.has(key): return _cache[key]
	var fn := FastNoiseLite.new(); fn.seed = seed; fn.frequency = 0.006; fn.fractal_octaves = 5
	var grime := fn.get_seamless_image(size, size)
	var alb := Image.create(size, size, true, Image.FORMAT_RGBA8)
	var hgt := Image.create(size, size, false, Image.FORMAT_RGBA8)
	hgt.fill(Color(0.5, 0.5, 0.5))
	# albedo: base colour darkened in the blots
	for y in size:
		for x in size:
			var g := grime.get_pixel(x, y).r
			var k := clampf(0.94 + (g - 0.5) * 0.2, 0.75, 1.05)
			alb.set_pixel(x, y, Color(base.r * k, base.g * k, base.b * k))
	if rust:
		var rng := RandomNumberGenerator.new(); rng.seed = seed
		for i in 46:
			var x := rng.randi_range(0, size - 8); var y := rng.randi_range(0, size - 40)
			var l := rng.randi_range(40, 300); var w := rng.randi_range(3, 9)
			for k in l:
				if y + k >= size: break
				var f := 1.0 - float(k) / l
				var col := alb.get_pixel(x, y + k).lerp(Color(0.53, 0.23, 0.09), 0.38 * f)
				alb.fill_rect(Rect2i(x, y + k, w, 1), col)
	var step := size / panels
	var rivet := _rivet_stamp(10)
	var rivet_h := _rivet_height(12)
	for k in panels + 1:
		var p := k * step
		alb.fill_rect(Rect2i(p - 2, 0, 4, size), Color(0.04, 0.03, 0.02))
		alb.fill_rect(Rect2i(0, p - 2, size, 4), Color(0.04, 0.03, 0.02))
		hgt.fill_rect(Rect2i(p - 3, 0, 6, size), Color(0.16, 0.16, 0.16))
		hgt.fill_rect(Rect2i(0, p - 3, size, 6), Color(0.16, 0.16, 0.16))
		var q := int(step * 0.08)
		while q < size:
			for c in [Vector2i(p + 14, q), Vector2i(p - 14, q), Vector2i(q, p + 14), Vector2i(q, p - 14)]:
				alb.blend_rect(rivet, Rect2i(0, 0, 10, 10), c - Vector2i(5, 5))
				hgt.blend_rect(rivet_h, Rect2i(0, 0, 12, 12), c - Vector2i(6, 6))
			q += step / 6
	alb.generate_mipmaps()
	var nrm := hgt.duplicate()
	nrm.bump_map_to_normal_map(6.0)
	nrm.generate_mipmaps()
	var out := [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(nrm)]
	_cache[key] = out
	return out

static func _rivet_stamp(n: int) -> Image:
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			if d > 1.0: im.set_pixel(x, y, Color(0, 0, 0, 0)); continue
			var hl := clampf(1.0 - Vector2(x - n * 0.35, y - n * 0.35).length() / (n * 0.6), 0.0, 1.0)
			im.set_pixel(x, y, Color(0.12 + hl * 0.8, 0.09 + hl * 0.7, 0.06 + hl * 0.5, 0.9))
	return im

static func _rivet_height(n: int) -> Image:
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var h := sqrt(maxf(0.0, 1.0 - d * d))
			im.set_pixel(x, y, Color(0.5 + h * 0.5, 0.5 + h * 0.5, 0.5 + h * 0.5, 1.0 if d <= 1.0 else 0.0))
	return im

## wood grain: noise stretched along the board
static func wood_tex(seed: int, base: Color, size := 512) -> Array:
	var key := "wood%d%s" % [seed, base.to_html()]
	if _cache.has(key): return _cache[key]
	var fn := FastNoiseLite.new(); fn.seed = seed; fn.frequency = 0.08; fn.fractal_octaves = 4
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var img := fn.get_seamless_image(size, 24)
	img.resize(size, size, Image.INTERPOLATE_CUBIC)
	var alb := Image.create(size, size, true, Image.FORMAT_RGBA8)
	var hgt := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var g := img.get_pixel(x, y).r
			var ring := 0.5 + 0.5 * sin(g * 38.0)
			var k := 0.62 + ring * 0.42 + (g - 0.5) * 0.3
			alb.set_pixel(x, y, Color(base.r * k, base.g * k, base.b * k))
			hgt.set_pixel(x, y, Color(ring, ring, ring))
	alb.generate_mipmaps()
	hgt.bump_map_to_normal_map(3.0); hgt.generate_mipmaps()
	var out := [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(hgt)]
	_cache[key] = out
	return out

## a woven-cloth normal map (2/2 twill), tiling
static func weave_normal(size := 256, threads := 32) -> ImageTexture:
	var key := "weave%d" % threads
	if _cache.has(key): return _cache[key]
	var h := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var per := float(size) / threads
	for y in size:
		for x in size:
			var tx := int(x / per); var ty := int(y / per)
			var fx := fmod(x, per) / per; var fy := fmod(y, per) / per
			# twill: the warp floats over two wefts, shifted by one each row
			var warp_up := ((tx + ty) % 4) < 2
			var hw := sin(fx * PI)          # rounded warp thread across x
			var hf := sin(fy * PI)          # rounded weft thread across y
			var v := (0.55 + 0.45 * hw) if warp_up else (0.55 + 0.45 * hf)
			v *= 0.85 + 0.15 * sin((fy if warp_up else fx) * TAU * 3.0)   # fibre twist
			h.set_pixel(x, y, Color(v, v, v))
	h.bump_map_to_normal_map(2.5); h.generate_mipmaps()
	var t := ImageTexture.create_from_image(h)
	_cache[key] = t
	return t

static func _ramp(seed: int, a: Color, b: Color) -> NoiseTexture2D:
	var t: NoiseTexture2D = noise(seed, 0.008, 5, 512).duplicate()
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0.2, 0.8]); g.colors = PackedColorArray([a, b])
	t.color_ramp = g
	return t

static func std(albedo: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo; m.roughness = rough; m.metallic = metal
	m.metallic_specular = 0.5
	return m

static func get_mat(name: String) -> Material:
	if _cache.has("mat_" + name): return _cache["mat_" + name]
	var m: Material = _make(name)
	_cache["mat_" + name] = m
	return m

static func _metal(albedo: Color, rough: float, rough_var: float, seed: int, normal_strength := 0.25, aniso := 0.0, scale := 2.0) -> StandardMaterial3D:
	var m := std(albedo, 1.0, 1.0)
	m.roughness = rough
	m.roughness_texture = brushed(seed) if aniso > 0.0 else noise(seed, 0.01, 5, 512)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	# the texture is centred on .35, so roughness ends up around `rough`, spreading by rough_var
	m.roughness = rough / 0.45 * (1.0 + rough_var)
	m.normal_enabled = true
	m.normal_texture = noise(seed + 101, 0.02, 4, 512, true, 6.0)
	m.normal_scale = normal_strength
	if aniso > 0.0:
		m.anisotropy_enabled = true; m.anisotropy = aniso
	m.uv1_triplanar = true; m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * scale
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return m

## worn metal: see shaders/worn.gdshader
static func worn(col: Color, rough: float, o := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/worn.gdshader")
	m.set_shader_parameter("base_color", col)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metallic", o.get("metallic", 1.0))
	m.set_shader_parameter("noise_tex", noise(o.get("seed", 21), 0.01, 5, 512))
	m.set_shader_parameter("detail_tex", noise(o.get("seed", 21) + 1, 0.06, 4, 512))
	m.set_shader_parameter("brush_tex", brushed(o.get("seed", 21) + 2))
	for k in ["tarnish", "smudge", "streaks", "dust", "aniso", "tex_scale", "normal_strength"]:
		if o.has(k): m.set_shader_parameter(k, o[k])
	if o.has("tarnish_col"): m.set_shader_parameter("tarnish_col", o.tarnish_col)
	if o.has("albedo"):
		m.set_shader_parameter("use_albedo", true); m.set_shader_parameter("albedo_tex", o.albedo)
	if o.has("normal"):
		m.set_shader_parameter("use_normal", true); m.set_shader_parameter("normal_tex", o.normal)
	return m

static func _make(name: String) -> Material:
	match name:
		# real brass reflects at about (0.91, 0.78, 0.42) linear; the Officer keeps it polished, the sand keeps arriving
		"brass": return worn(Color(0.8, 0.62, 0.36), 0.3, {"seed": 21, "tarnish": 0.4, "smudge": 0.5, "dust": 0.35, "aniso": 0.4, "tex_scale": 3.0})
		"brass_bright": return worn(Color(0.88, 0.7, 0.42), 0.15, {"seed": 22, "tarnish": 0.12, "smudge": 0.45, "dust": 0.15, "aniso": 0.55, "tex_scale": 4.0})
		"gold": return worn(Color(1.0, 0.8, 0.38), 0.1, {"seed": 23, "tarnish": 0.08, "smudge": 0.3, "dust": 0.15, "tex_scale": 4.0})
		"brass_plate":
			var tx := plate_textures(Color(0.86, 0.68, 0.4), 4, 51, 1024)
			return worn(Color(1.0, 1.0, 1.0), 0.25, {"seed": 24, "tarnish": 0.35, "smudge": 0.5, "dust": 0.3, "tex_scale": 3.0, "albedo": tx[0], "normal": tx[1], "normal_strength": 0.7})
		"iron":
			var tx := plate_textures(Color(0.24, 0.21, 0.185), 4, 61, 1024, true)
			return worn(Color(0.55, 0.5, 0.46), 0.55, {"seed": 25, "metallic": 0.7, "tarnish": 0.6, "tarnish_col": Color(0.45, 0.24, 0.12), "smudge": 0.2, "streaks": 0.7, "dust": 0.4, "tex_scale": 3.0, "albedo": tx[0], "normal": tx[1], "normal_strength": 0.8})
		"iron_plain": return worn(Color(0.2, 0.18, 0.165), 0.6, {"seed": 26, "metallic": 0.65, "tarnish": 0.6, "tarnish_col": Color(0.5, 0.27, 0.13), "smudge": 0.2, "streaks": 0.5, "dust": 0.12, "tex_scale": 3.0})
		"steel": return worn(Color(0.62, 0.64, 0.66), 0.25, {"seed": 27, "tarnish": 0.25, "tarnish_col": Color(0.4, 0.33, 0.25), "smudge": 0.4, "dust": 0.3, "aniso": 0.35, "tex_scale": 5.0})
		"copper": return worn(Color(0.8, 0.47, 0.3), 0.3, {"seed": 28, "tarnish": 0.3, "tarnish_col": Color(0.36, 0.38, 0.3), "smudge": 0.3, "dust": 0.3, "tex_scale": 4.0})
		"wood":
			var tx := wood_tex(101, Color(0.27, 0.18, 0.12))
			var m := std(Color.WHITE, 0.62)
			m.albedo_texture = tx[0]; m.normal_enabled = true; m.normal_texture = tx[1]; m.normal_scale = 0.6
			m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 2.0
			return m
		"rust":
			var m := std(Color(0.6, 0.17, 0.1), 0.85)
			m.albedo_texture = noise(111, 0.03, 4, 256); m.uv1_triplanar = true
			return m
		"steel_band": return worn(Color(0.42, 0.42, 0.4), 0.48, {"seed": 29, "tarnish": 0.55, "tarnish_col": Color(0.3, 0.25, 0.2), "smudge": 0.5, "streaks": 0.3, "dust": 0.2, "aniso": 0.5, "tex_scale": 6.0})
		"braid":
			# cloth-braided wire insulation, the period kind: dark cotton over-braid, tarred, a diagonal weave
			var n := 64
			var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
			for y in n:
				for x in n:
					var a := fposmod(float(x + y) / 8.0, 1.0); var b := fposmod(float(x - y) / 8.0, 1.0)
					var over := (int((x + y) / 8) + int((x - y + 64) / 8)) % 2 == 0
					var h := sin(PI * (a if over else b))
					img.set_pixel(x, y, Color(h, h, h))
			var nrm := img.duplicate(); nrm.bump_map_to_normal_map(3.0); nrm.generate_mipmaps()
			var m := std(Color(0.11, 0.085, 0.065), 0.85)
			m.normal_enabled = true; m.normal_texture = ImageTexture.create_from_image(nrm); m.normal_scale = 1.0
			m.uv1_scale = Vector3(6, 40, 1)
			return m
		"rubber":
			return std(Color(0.1, 0.09, 0.08), 0.72)
		"leather":
			var m := std(Color(0.36, 0.22, 0.13), 0.55)
			m.normal_enabled = true; m.normal_texture = noise(121, 0.12, 4, 512, true, 3.0, FastNoiseLite.TYPE_CELLULAR); m.normal_scale = 0.4
			m.albedo_texture = noise(122, 0.02, 4, 256); m.albedo_color = Color(0.6, 0.38, 0.22)
			m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 8.0
			return m
		"cotton":
			# cotton wool, years on the Bed: off-white, yellowed, with old brown stains soaked in and lumpy tufts
			var n := 256
			var alb := Image.create(n, n, true, Image.FORMAT_RGBA8)
			var fa := FastNoiseLite.new(); fa.seed = 131; fa.frequency = 0.012; fa.fractal_octaves = 4
			var fb := FastNoiseLite.new(); fb.seed = 132; fb.frequency = 0.09; fb.fractal_octaves = 3
			for y in n:
				for x in n:
					var yel := 0.5 + 0.5 * fa.get_noise_2d(x, y)
					var stain := clampf((fa.get_noise_2d(x * 0.7 + 400, y * 0.7) - 0.28) * 4.0, 0.0, 1.0)
					var tuft := 0.5 + 0.5 * fb.get_noise_2d(x, y)
					var c := Color(0.86, 0.83, 0.76).lerp(Color(0.8, 0.74, 0.6), yel * 0.6)
					c = c.lerp(Color(0.52, 0.36, 0.26), stain * 0.55)
					c *= 0.92 + 0.1 * tuft
					alb.set_pixel(x, y, c)
			alb.generate_mipmaps()
			var m := std(Color.WHITE, 1.0)
			m.albedo_texture = ImageTexture.create_from_image(alb)
			m.normal_enabled = true; m.normal_texture = noise(133, 0.09, 4, 256, true, 3.5, FastNoiseLite.TYPE_CELLULAR); m.normal_scale = 0.9
			m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 1.6
			m.subsurf_scatter_enabled = true; m.subsurf_scatter_strength = 0.5
			m.rim_enabled = true; m.rim = 0.4; m.rim_tint = 0.3   # fibres catch the light at grazing angles
			return m
		"glass":
			var m := StandardMaterial3D.new()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.86, 0.95, 0.94, 0.16)
			m.roughness = 0.03; m.metallic = 0.0; m.metallic_specular = 0.8
			m.refraction_enabled = true; m.refraction_scale = 0.02
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"jar":
			var m := StandardMaterial3D.new()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.78, 0.87, 0.76, 0.5); m.roughness = 0.1
			return m
		"crate":
			var tx := wood_tex(141, Color(0.42, 0.32, 0.21))
			var m := std(Color.WHITE, 0.85)
			m.albedo_texture = tx[0]; m.normal_enabled = true; m.normal_texture = tx[1]; m.normal_scale = 0.8
			m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 1.5
			return m
		"plank":
			var tx := wood_tex(151, Color(0.48, 0.38, 0.28))
			var m := std(Color.WHITE, 0.95)
			m.albedo_texture = tx[0]; m.normal_enabled = true; m.normal_texture = tx[1]
			m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 1.2
			return m
		"cane":
			# rattan: sun-bleached fibres, the grain of the photographed planks run fine
			var m := std(Color(0.95, 0.8, 0.55), 0.75)
			m.albedo_texture = load("res://assets/tex/weathered_planks_diff.jpg")
			m.normal_enabled = true; m.normal_texture = load("res://assets/tex/weathered_planks_nor.jpg"); m.normal_scale = 1.2
			m.roughness_texture = load("res://assets/tex/weathered_planks_rough.jpg")
			m.uv1_triplanar = true; m.uv1_scale = Vector3(6, 6, 6)
			return m
		"rock":
			var m := ShaderMaterial.new(); m.shader = load("res://shaders/rock.gdshader")
			m.set_shader_parameter("noise_tex", noise(171, 0.01, 6, 512))
			m.set_shader_parameter("normal_tex", noise(172, 0.03, 6, 1024, true, 10.0))
			m.set_shader_parameter("detail_normal", noise(173, 0.12, 4, 512, true, 6.0, FastNoiseLite.TYPE_CELLULAR))
			return m
		"sand_heap":
			var m := ShaderMaterial.new(); m.shader = load("res://shaders/terrain.gdshader")
			_terrain_params(m)
			m.set_shader_parameter("use_vertex_color", false)
			return m
	push_warning("unknown material " + name)
	return std(Color.MAGENTA)

static func _terrain_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("grain_tex", noise(201, 0.25, 3, 512))
	m.set_shader_parameter("blot_tex", noise(202, 0.004, 5, 512))
	m.set_shader_parameter("ripple_noise", noise(203, 0.03, 3, 512))
	m.set_shader_parameter("rock_normal", noise(204, 0.03, 6, 1024, true, 10.0))
	m.set_shader_parameter("rock_detail", noise(205, 0.15, 4, 512, true, 6.0, FastNoiseLite.TYPE_CELLULAR))
	m.set_shader_parameter("sand_normal", noise(206, 0.2, 3, 1024, true, 4.0))
	m.set_shader_parameter("sand_alb", load("res://assets/tex/aerial_sand_diff.jpg"))
	m.set_shader_parameter("sand_nrm", load("res://assets/tex/aerial_sand_nor.jpg"))
	m.set_shader_parameter("sand_rgh", load("res://assets/tex/aerial_sand_rough.jpg"))
	m.set_shader_parameter("rock_alb", load("res://assets/tex/rocky_terrain_02_diff.jpg"))
	m.set_shader_parameter("rock_nrm", load("res://assets/tex/rocky_terrain_02_nor.jpg"))
	m.set_shader_parameter("rock_rgh", load("res://assets/tex/rocky_terrain_02_rough.jpg"))

static func terrain() -> ShaderMaterial:
	if _cache.has("terrain"): return _cache["terrain"]
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/terrain.gdshader")
	_terrain_params(m)
	_cache["terrain"] = m
	return m

## plain coloured materials, cached by colour
static func col(h: int, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var key := "col%x_%f_%f" % [h, rough, metal]
	if _cache.has(key): return _cache[key]
	var m := std(U.hexc(h), rough, metal)
	_cache[key] = m
	return m


# ---------- a standard material that also moves ----------
## `src` as a shader material whose vertex shader begins with `code` (and declares `uniforms`): for cloth that swings,
## a flag, an awning. The engine does not let a script read the shader it writes for a standard material, so the
## material is written out again here from its settings, for the settings these materials use: colour and its
## texture, roughness and its texture, specular, a normal map, rim, emission, backlight, the UV scale, which faces
## are drawn, growing along the normal. A material that uses anything else comes back as it is, and does not move.
static var _moved := {}
static func moved(src: BaseMaterial3D, uniforms: String, code: String) -> Material:
	if DisplayServer.get_name() == "headless": return src
	if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or src.detail_enabled or src.ao_enabled or src.heightmap_enabled or src.clearcoat_enabled \
			or src.anisotropy_enabled or src.subsurf_scatter_enabled or src.refraction_enabled or src.uv1_triplanar or src.vertex_color_use_as_albedo \
			or src.metallic_texture != null or src.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL or src.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		push_warning("Mats.moved: a material that uses more than it can write out again (" + src.resource_name + "); left as it is")
		return src
	var cull: String = ["cull_back", "cull_front", "cull_disabled"][src.cull_mode]
	var has := {"albedo": src.albedo_texture != null, "rough": src.roughness_texture != null, "normal": src.normal_enabled and src.normal_texture != null,
		"rim": src.rim_enabled, "emit": src.emission_enabled, "emit_tex": src.emission_enabled and src.emission_texture != null,
		"emit_mul": src.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY, "back": src.backlight_enabled, "grow": src.grow}
	var id := cull + str(has) + uniforms + code
	if not _moved.has(id):
		var c := "shader_type spatial;\nrender_mode blend_mix, depth_draw_opaque, %s, diffuse_burley, specular_schlick_ggx;\n" % cull
		c += "uniform vec4 albedo : source_color = vec4(1.0);\nuniform float roughness = 1.0;\nuniform float specular = 0.5;\nuniform float metallic = 0.0;\n"
		c += "uniform vec3 uv1_scale = vec3(1.0);\nuniform vec3 uv1_offset = vec3(0.0);\n"
		if has.albedo: c += "uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;\n"
		if has.rough: c += "uniform sampler2D texture_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;\nuniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);\n"
		if has.normal: c += "uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap, repeat_enable;\nuniform float normal_scale = 1.0;\n"
		if has.rim: c += "uniform float rim = 0.0;\nuniform float rim_tint = 0.5;\n"
		if has.emit: c += "uniform vec4 emission : source_color = vec4(0.0);\nuniform float emission_energy = 1.0;\n"
		if has.emit_tex: c += "uniform sampler2D texture_emission : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;\n"
		if has.back: c += "uniform vec4 backlight : source_color = vec4(0.0);\n"
		if has.grow: c += "uniform float grow = 0.0;\n"
		c += uniforms + "\nvoid vertex() {\n" + code + "\n\tUV = UV * uv1_scale.xy + uv1_offset.xy;\n"
		if has.grow: c += "\tVERTEX += NORMAL * grow;\n"
		c += "}\n\nvoid fragment() {\n\tALBEDO = albedo.rgb%s;\n\tMETALLIC = metallic;\n\tSPECULAR = specular;\n" % (" * texture(texture_albedo, UV).rgb" if has.albedo else "")
		c += "\tROUGHNESS = roughness%s;\n" % (" * dot(texture(texture_roughness, UV), roughness_channel)" if has.rough else "")
		if has.normal: c += "\tNORMAL_MAP = texture(texture_normal, UV).rgb;\n\tNORMAL_MAP_DEPTH = normal_scale;\n"
		if has.rim: c += "\tRIM = rim;\n\tRIM_TINT = rim_tint;\n"
		if has.emit:
			if has.emit_tex: c += "\tEMISSION = (emission.rgb %s texture(texture_emission, UV).rgb) * emission_energy;\n" % ("*" if has.emit_mul else "+")
			else: c += "\tEMISSION = emission.rgb * emission_energy;\n"
		if has.back: c += "\tBACKLIGHT = backlight.rgb;\n"
		c += "}\n"
		var sh := Shader.new(); sh.code = c
		_moved[id] = sh
	var sm := ShaderMaterial.new(); sm.shader = _moved[id]
	sm.set_shader_parameter("albedo", src.albedo_color); sm.set_shader_parameter("roughness", src.roughness)
	sm.set_shader_parameter("specular", src.metallic_specular); sm.set_shader_parameter("metallic", src.metallic)
	sm.set_shader_parameter("uv1_scale", src.uv1_scale); sm.set_shader_parameter("uv1_offset", src.uv1_offset)
	if has.albedo: sm.set_shader_parameter("texture_albedo", src.albedo_texture)
	if has.rough:
		sm.set_shader_parameter("texture_roughness", src.roughness_texture)
		var ch := [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.3333, 0.3333, 0.3333, 0)]
		sm.set_shader_parameter("roughness_channel", ch[src.roughness_texture_channel])
	if has.normal:
		sm.set_shader_parameter("texture_normal", src.normal_texture); sm.set_shader_parameter("normal_scale", src.normal_scale)
	if has.rim:
		sm.set_shader_parameter("rim", src.rim); sm.set_shader_parameter("rim_tint", src.rim_tint)
	if has.emit:
		sm.set_shader_parameter("emission", src.emission); sm.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
	if has.emit_tex: sm.set_shader_parameter("texture_emission", src.emission_texture)
	if has.back: sm.set_shader_parameter("backlight", src.backlight)
	if has.grow: sm.set_shader_parameter("grow", src.grow_amount)
	sm.render_priority = src.render_priority
	return sm
