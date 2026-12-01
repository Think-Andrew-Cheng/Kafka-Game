class_name MHHead
## MetaHuman heads (built in Unreal, baked by tools/mh_bake.gd): a face mesh with the 52 ARKit blendshapes plus two
## visemes and its hair cards, skinned only to neck and head joints so it can ride a Rocketbox body.

const ROOT := "res://assets/metahuman/"
# hair, eyebrow and beard colours per character (the card atlases carry only coverage)
const HAIR := {
	"officer": {"Hair": Color(0.62, 0.58, 0.54), "Eyebrows": Color(0.24, 0.21, 0.19), "Mustache": Color(0.6, 0.57, 0.53)},
	"soldier": {"Hair": Color(0.16, 0.12, 0.09), "Eyebrows": Color(0.14, 0.1, 0.08), "Beard": Color(0.16, 0.12, 0.09)},
	"condemned": {"Hair": Color(0.11, 0.08, 0.06), "Eyebrows": Color(0.1, 0.07, 0.05), "Beard": Color(0.12, 0.09, 0.07)},
	"w1": {"Hair": Color(0.45, 0.42, 0.38), "Eyebrows": Color(0.3, 0.26, 0.22), "Beard": Color(0.5, 0.47, 0.43)},
	"w2": {"Hair": Color(0.22, 0.19, 0.17), "Eyebrows": Color(0.2, 0.17, 0.15), "Beard": Color(0.66, 0.64, 0.6)},
	"w3": {"Hair": Color(0.1, 0.08, 0.07), "Eyebrows": Color(0.1, 0.08, 0.07), "Goatee": Color(0.12, 0.1, 0.08)},
}

static var _mats := {}

static func has(key: String) -> bool:
	return ResourceLoader.exists(ROOT + key + "/face.res")

static func mesh(key: String) -> ArrayMesh:
	var runtime := ROOT + key + "/face_runtime.res"
	if ResourceLoader.exists(runtime) and ResourceLoader.exists(ROOT + key + "/hair_runtime.res"):
		return load(runtime)
	return load(ROOT + key + "/face.res")

static func _maps(key: String) -> String:
	var d := ROOT + key + "/dcc/"
	for sub in DirAccess.get_directories_at(d):
		if DirAccess.dir_exists_absolute(d + sub + "/Maps"): return d + sub + "/Maps/"
	return d

static func material(key: String, surface: String) -> Material:
	var ck := key + "/" + surface
	if _mats.has(ck): return _mats[ck]
	var maps := _maps(key)
	var m: Material
	var s := surface.to_lower()
	if s.begins_with("cards_"):
		# hair cards: strand coverage in the atlas alpha, tinted per character
		var g := surface.substr(6)
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = load(ROOT + key + "/cards/" + g + "_cards.png")
		var col := Color(0.3, 0.27, 0.24)
		for kind in HAIR.get(key, {}):
			if g.begins_with(kind): col = HAIR[key][kind]
		sm.albedo_color = col
		# The strands are blended (their soft edges drawn as soft edges), over a first pass that fixes the depth of the
		# solid part of each card. Until 2026-11-30 they were cut out at a threshold and smoothed by coverage; with
		# two samples a pixel that leaves three shades of "covered", and at the size a head has in the video (100 to
		# 150 pixels across) the fine strands broke into dots: the user saw the Officer's grey hair as "rather
		# grainy". Compared on stills at the film's settings: cut out at 0.4 or 0.25, with 2x or 4x multisampling,
		# all speckled (4x sparkled more); blended, the hair reads as combed strands. (Hashed alpha, tried long
		# before, sparkled into grey noise.) --hair=scissor draws it the old way, for comparing.
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		if "--hair=scissor" in OS.get_cmdline_user_args():
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			sm.alpha_scissor_threshold = 0.3 if g.begins_with("Eyebrows") else 0.4
			sm.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE_AND_TO_ONE
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.roughness = 0.68
		sm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		sm.anisotropy_enabled = true; sm.anisotropy = 0.6
		m = sm
	elif s.contains("skin"):
		var sm := StandardMaterial3D.new()
		# the tone-matched copy (tools/mh_tone.py) so the face agrees with the Rocketbox hands
		var bc := maps + "Head_Basecolor_tuned.png"
		sm.albedo_texture = load(bc if ResourceLoader.exists(bc) else maps + "Head_Basecolor.png")
		sm.normal_enabled = true; sm.normal_texture = load(maps + "Head_Normal.png")
		# skin: no clearcoat or rim (they made it read as wax); pores in the roughness, gentle scattering
		sm.roughness = 0.72
		# Bound pore variation: a full black-to-white noise map made patches mirror-smooth.
		var pores: NoiseTexture2D = Mats.noise(803, 0.35, 4, 256).duplicate()
		var pore_range := Gradient.new()
		pore_range.set_color(0, Color(0.72, 0.72, 0.72))
		pore_range.set_color(1, Color(1, 1, 1))
		pores.color_ramp = pore_range
		sm.roughness_texture = pores
		sm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		sm.metallic_specular = 0.3
		sm.subsurf_scatter_enabled = true; sm.subsurf_scatter_strength = 0.15; sm.subsurf_scatter_skin_mode = true
		m = sm
	elif s.contains("teeth"):
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = load(maps + "Teeth_Color.png")
		sm.normal_enabled = true; sm.normal_texture = load(maps + "Teeth_Normal.png")
		sm.roughness = 0.35
		sm.subsurf_scatter_enabled = true; sm.subsurf_scatter_strength = 0.2
		m = sm
	elif s.contains("eyel_") or s.contains("eyer_"):
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = load(maps + "Eyes_Color.png")
		sm.normal_enabled = true; sm.normal_texture = load(maps + "Eyes_Normal.png"); sm.normal_scale = 0.5
		sm.roughness = 0.25
		sm.subsurf_scatter_enabled = true; sm.subsurf_scatter_strength = 0.15
		m = sm
	elif s.contains("eyeshell"):
		# the wet cornea over the eye: only reflections
		var sm := StandardMaterial3D.new()
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(1, 1, 1, 0.0)
		sm.roughness = 0.02; sm.metallic_specular = 1.0
		m = sm
	elif s.contains("eyelash"):
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = load(maps + "Eyelashes_Color.png")
		sm.albedo_color = Color(0.12, 0.1, 0.09)
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.roughness = 0.6
		m = sm
	else:
		# tear film along the lids: a faint wet line
		var sm := StandardMaterial3D.new()
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(1, 0.95, 0.95, 0.04)
		sm.roughness = 0.05
		m = sm
	_mats[ck] = m
	return m

## A MeshInstance3D of the head with its materials, unskinned (for previews).
static func instance(key: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(key)
	for i in mi.mesh.get_surface_count():
		mi.set_surface_override_material(i, material(key, mi.mesh.surface_get_name(i)))
	if mi.mesh.has_meta("performance_static_hair_vertices"):
		var hair := MeshInstance3D.new()
		hair.name = "ScalpHair"
		hair.mesh = load(ROOT + key + "/hair_runtime.res")
		for i in hair.mesh.get_surface_count():
			hair.set_surface_override_material(i, material(key, hair.mesh.surface_get_name(i)))
		mi.add_child(hair)
	return mi
