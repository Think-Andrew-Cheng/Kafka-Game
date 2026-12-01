class_name Atmos
extends Node3D
## Sky, sun, moon, fog and the camera's lens. The in-game clock starts at 11am and runs eight times faster than
## real time; the sun crosses east to west a little to the south, sets at 6pm, and moonlight takes over.

var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var fill: DirectionalLight3D
var sky_mat: ShaderMaterial
var cam_attr: CameraAttributesPractical
var tod := 11.0
var elapsed := 0.0          # real seconds since the clock started
var night := 0.0
var dusk := 0.0
var sun_dir := Vector3(0.28, 1, 0.32).normalized()
var was_up := true
var clock_running := true
var quality := 1            # 0 low, 1 medium, 2 high, 3 ultra
var _last_light_elapsed := -INF
signal sun_set

const SKY_DAY_TOP := Color(0.48, 0.6, 0.71)
const SKY_DAY_BOT := Color(0.88, 0.82, 0.72)
const SKY_DUSK_TOP := Color(0.36, 0.42, 0.56)
const SKY_DUSK_BOT := Color(0.88, 0.55, 0.32)
const SKY_NIGHT_TOP := Color(0.012, 0.02, 0.045)
const SKY_NIGHT_BOT := Color(0.04, 0.05, 0.075)
const SUN_NOON := Color(1.0, 0.97, 0.92)
const SUN_WARM := Color(1.0, 0.58, 0.3)

func _ready() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky.sky_material = sky_mat
	sky_mat.set_shader_parameter("hdri", load("res://assets/hdri/goegap_1k.hdr"))
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.64
	env.tonemap_white = 16.0

	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2

	env.ssao_enabled = true
	env.ssao_radius = 0.75
	env.ssao_intensity = 1.35
	env.ssao_power = 1.2
	env.ssao_detail = 0.35
	env.ssao_light_affect = 0.15
	env.ssao_ao_channel_affect = 0.4

	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 1.2

	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_bounce_feedback = 0.45
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.15
	env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	env.sdfgi_energy = 1.0

	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.4
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i in 7: env.set_glow_level(i, [0.0, 0.0, 1.0, 1.0, 0.8, 0.5, 0.3][i])

	# distance haze: aerial perspective that keeps the far slopes and the sea pale with dust
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.86, 0.78, 0.66)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0012
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.15
	env.fog_height = 6.0
	env.fog_height_density = 0.008

	# dust hanging in the air of the valley, lit by the sun: shafts through the machine and past the rim
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0022
	env.volumetric_fog_albedo = Color(0.93, 0.85, 0.72)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 96.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_temporal_reprojection_enabled = true

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.06
	env.adjustment_color_correction = _grade_lut()

	world_env = WorldEnvironment.new()
	world_env.environment = env
	cam_attr = CameraAttributesPractical.new()
	cam_attr.dof_blur_far_enabled = true
	cam_attr.dof_blur_far_distance = 32.0
	cam_attr.dof_blur_far_transition = 70.0
	cam_attr.dof_blur_amount = 0.03
	cam_attr.dof_blur_near_enabled = false
	cam_attr.auto_exposure_enabled = false
	cam_attr.auto_exposure_scale = 0.35
	cam_attr.auto_exposure_speed = 0.6
	cam_attr.auto_exposure_min_sensitivity = 60.0
	cam_attr.auto_exposure_max_sensitivity = 1600.0
	world_env.camera_attributes = cam_attr
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_energy = 3.2
	sun.light_angular_distance = 0.55
	sun.shadow_enabled = true
	sun.shadow_bias = 0.15
	sun.shadow_normal_bias = 2.0
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_split_1 = 0.04
	sun.directional_shadow_split_2 = 0.12
	sun.directional_shadow_split_3 = 0.35
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_pancake_size = 30.0
	sun.light_volumetric_fog_energy = 1.4
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	add_child(sun)

	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.62, 0.71, 0.86)
	moon.light_energy = 0.0
	moon.shadow_enabled = false
	moon.light_angular_distance = 0.5
	moon.directional_shadow_max_distance = 80.0
	moon.light_volumetric_fog_energy = 0.6
	add_child(moon)
	moon.global_basis = Basis.looking_at(-Vector3(-20, 40, -12).normalized(), Vector3.FORWARD)

	# Broad sand bounce from a fixed world direction, so faces keep their form as the camera turns.
	fill = DirectionalLight3D.new()
	fill.name = "FaceFill"
	fill.light_color = Color(1.0, 0.94, 0.84)
	fill.light_energy = 0.18
	fill.shadow_enabled = false
	fill.light_specular = 0.1
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	fill.light_volumetric_fog_energy = 0.0
	add_child(fill)
	apply_quality(quality)
	update_daylight(0.0, Vector3.ZERO, Vector3.FORWARD)

## warm highlights, slightly cool deep shadows: a per-channel curve fed to the tonemapper's colour correction
func _grade_lut() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 0.8, 1.0])
	g.colors = PackedColorArray([Color(0.0, 0.006, 0.02), Color(0.16, 0.175, 0.2), Color(0.51, 0.5, 0.47), Color(0.83, 0.8, 0.73), Color(1.0, 0.98, 0.93)])
	var t := GradientTexture1D.new(); t.gradient = g; t.width = 256
	return t

func apply_quality(q: int) -> void:
	_last_light_elapsed = -INF
	quality = q
	get_viewport().set_meta("render_quality", q)
	get_tree().call_group("render_quality_views", "apply_quality", q)
	env.sdfgi_enabled = q >= 2
	env.ssil_enabled = q >= 2
	env.ssr_enabled = q >= 1
	env.volumetric_fog_enabled = q >= 1
	env.ssao_enabled = true
	# four cascades only on High and Ultra; on Medium two, the first kept tight so faces and hands stay sharp
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.12 if q < 2 else 0.1
	sun.directional_shadow_blend_splits = true
	# SSAO and depth of field at half resolution below High
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW if q < 2 else RenderingServer.ENV_SSAO_QUALITY_HIGH, q < 2, 0.5, 2, 50.0, 300.0)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_LOW if q < 2 else RenderingServer.DOF_BLUR_QUALITY_MEDIUM, q >= 2)
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192, 8192][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA][q])
	RenderingServer.environment_set_volumetric_fog_volume_size(64 if q < 3 else 128, 64 if q < 3 else 128)
	cam_attr.dof_blur_far_enabled = q >= 1
	sun.directional_shadow_max_distance = [50.0, 70.0, 120.0, 160.0][q]
	var vp := get_viewport()
	if vp:
		# MetalFX requires the Metal driver; macOS can also run through Vulkan.
		var up := Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if RenderingServer.get_current_rendering_driver_name() == "metal" else Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_mode = up if q <= 1 else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = [0.6, 0.77, 1.0, 1.0][q]
		max_scale = vp.scaling_3d_scale
		_cap_output()
		# big windows (an ultrawide or a Retina panel is 4-5 million pixels) would make the 3D render far heavier than
		# the presets assume: start from a scale that keeps the internal render near a fixed pixel budget
		var px := float(vp.get_visible_rect().size.x * vp.get_visible_rect().size.y)
		var budget: float = [0.9e6, 1.4e6, 2.2e6, 3.5e6][q]
		vp.scaling_3d_scale = clampf(minf(max_scale, sqrt(budget / maxf(px, 1.0))), minf(0.55, max_scale), max_scale)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--upscale="):   # testing: --upscale=MODE,SCALE with MODE fsr2|fsr1|metalfx_s|metalfx_t|bilinear
				var p := a.substr(10).split(",")
				vp.scaling_3d_mode = {"fsr2": Viewport.SCALING_3D_MODE_FSR2, "fsr1": Viewport.SCALING_3D_MODE_FSR, "metalfx_s": Viewport.SCALING_3D_MODE_METALFX_SPATIAL, "metalfx_t": Viewport.SCALING_3D_MODE_METALFX_TEMPORAL, "bilinear": Viewport.SCALING_3D_MODE_BILINEAR}[p[0]]
				vp.scaling_3d_scale = float(p[1])
		vp.use_taa = q >= 2
		vp.mesh_lod_threshold = [10.0, 8.0, 6.0, 3.0][q]
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q < 2 else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.msaa_3d = Viewport.MSAA_2X if q == 3 else Viewport.MSAA_DISABLED

## The whole frame (3D, post effects and UI) is drawn at no more than a pixel budget per preset and scaled up to the
## window. An ultrawide or Retina window is 4-5 million pixels; the full-resolution passes alone cost ~25 ms there on
## an M2, before any of the scene is drawn.
const OUTPUT_BUDGET := [1.2e6, 1.8e6, 2.8e6, 1e12]
var _cap_hooked := false
var fixed_output := false        # the showcase film sets the window's scaling itself (film.gd)
func _cap_output() -> void:
	if fixed_output: return
	var win := get_tree().root
	if not _cap_hooked:
		_cap_hooked = true
		win.size_changed.connect(_cap_output)
	var wsize := Vector2(DisplayServer.window_get_size())
	var px := wsize.x * wsize.y
	var k := minf(1.0, sqrt(OUTPUT_BUDGET[quality] / maxf(px, 1.0)))
	if k >= 0.999:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	else:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		win.content_scale_size = Vector2i(wsize * k)

## dynamic resolution: every half second, nudge the 3D render scale to hold ~50 fps (never above the preset's scale)
var max_scale := 1.0
var _dr_t := 0.0
var _dr_acc := 0.0
var _dr_n := 0
# (Godot consumes --write-movie before the game sees its arguments: ask the engine whether it is recording)
var dynamic_res := not OS.get_cmdline_user_args().has("--fixedres") and Engine.get_write_movie_path() == ""
func dynamic_resolution(dt: float) -> void:
	var vp := get_viewport()
	if not dynamic_res or vp == null or vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and quality >= 2: return
	_dr_acc += dt; _dr_n += 1; _dr_t += dt
	if _dr_t < 0.5: return
	var ms := _dr_acc / _dr_n * 1000.0
	_dr_t = 0.0; _dr_acc = 0.0; _dr_n = 0
	var s := vp.scaling_3d_scale
	if ms > 22.0: s -= 0.05 if ms > 30.0 else 0.025
	elif ms < 16.5: s += 0.02
	vp.scaling_3d_scale = clampf(s, minf(0.55, max_scale), max_scale)

func set_time(hour: float) -> void:
	elapsed = (hour - 11.0) * 3600.0 / 8.0

func update_daylight(dt: float, _cam_pos: Vector3, _cam_dir: Vector3) -> void:
	if clock_running: elapsed += dt
	tod = 11.0 + elapsed * 8.0 / 3600.0
	# The sun moves only 0.008 degrees in this interval. Let incremental sky
	# filtering finish instead of invalidating its radiance cubemap every frame.
	if absf(elapsed - _last_light_elapsed) < 0.25: return
	_last_light_elapsed = elapsed
	var ha := (tod - 12.0) / 12.0 * PI
	var lat := 0.35
	sun_dir = Vector3(-sin(ha), cos(ha) * cos(lat), cos(ha) * sin(lat) * 0.8 + 0.05).normalized()
	var elev := sun_dir.y
	var up := U.ss(-0.03, 0.12, elev)
	var golden := 1.0 - U.ss(0.08, 0.45, elev)
	night = 1.0 - U.ss(-0.18, 0.02, elev)
	dusk = (1.0 - U.ss(0.05, 0.35, elev)) * (1.0 - night)
	sun.light_energy = 2.7 * up
	sun.light_color = SUN_NOON.lerp(SUN_WARM, golden * 0.85)
	sun.visible = up > 0.001
	var d := sun_dir if sun_dir.y > -0.2 else Vector3(sun_dir.x, -0.2, sun_dir.z).normalized()
	sun.global_basis = Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	var top := SKY_DAY_TOP.lerp(SKY_DUSK_TOP, dusk).lerp(SKY_NIGHT_TOP, night)
	var bot := SKY_DAY_BOT.lerp(SKY_DUSK_BOT, dusk * 0.8).lerp(SKY_NIGHT_BOT, night)
	sky_mat.set_shader_parameter("zenith", top)
	sky_mat.set_shader_parameter("horizon", bot)
	sky_mat.set_shader_parameter("ground", Color(0.45, 0.36, 0.26).lerp(Color(0.03, 0.03, 0.04), night))
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("dusk", dusk)
	sky_mat.set_shader_parameter("energy", 1.6 - night * 0.9)
	sky_mat.set_shader_parameter("hdri_mix", U.ss(0.12, 0.4, elev) * 0.92)
	env.fog_light_color = Color(0.86, 0.78, 0.66).lerp(Color(0.9, 0.6, 0.4), dusk * 0.6).lerp(Color(0.06, 0.07, 0.1), night)
	env.volumetric_fog_albedo = Color(0.93, 0.85, 0.72).lerp(Color(0.5, 0.55, 0.7), night)
	# A little cool ambient light keeps dialogue faces readable after sunset.
	env.ambient_light_color = Color(0.45, 0.52, 0.65)
	env.ambient_light_sky_contribution = 1.0 - 0.35 * night
	moon.light_energy = 0.35 * night
	moon.visible = night > 0.01
	moon.shadow_enabled = night > 0.6 and quality >= 1
	sun.shadow_enabled = up > 0.01
	fill.light_energy = lerpf(0.18, 0.22, night)
	fill.light_color = Color(1.0, 0.94, 0.84).lerp(Color(0.55, 0.64, 0.85), night)
	env.tonemap_exposure = 0.64 - 0.12 * U.ss(0.55, 0.95, elev) + dusk * 0.15 + night * 0.8
	# The bounce follows the sun's azimuth, never the viewer. A shallow upward ray
	# lifts the eye sockets without behaving like a camera-mounted spotlight.
	var bounce := Vector3(sun_dir.x, 0.22, sun_dir.z).normalized()
	fill.global_basis = Basis.looking_at(bounce, Vector3.UP)
	var is_up := elev > 0.0
	if was_up and not is_up: sun_set.emit()
	was_up = is_up

func clock_text() -> String:
	var h := int(floor(tod)) % 24
	var m := int(floor((tod - floor(tod)) * 60.0))
	return "%02d:%02d" % [h, m]
