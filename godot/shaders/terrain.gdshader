shader_type spatial;
// Sand and rock for the valley: wind ripples on the flat sand, trodden ground on the path, strata and grit on
// the slopes, damp sand by the water. Normals are perturbed in world space, so there are no UV seams anywhere.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform bool use_vertex_color = true;
uniform vec3 base_sand : source_color = vec3(0.80, 0.66, 0.49);
uniform sampler2D grain_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blot_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripple_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_detail : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_rgh : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_rgh : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_scans = true;
uniform vec2 wind = vec2(0.82, 0.57);
uniform float ripple_strength = 0.55;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 unpack(vec3 n) { return n * 2.0 - 1.0; }

// triplanar normal in world space (whiteout blend)
vec3 tri_normal(sampler2D t, vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= (w.x + w.y + w.z);
	vec3 tx = unpack(texture(t, p.zy * sc).xyz);
	vec3 ty = unpack(texture(t, p.xz * sc).xyz);
	vec3 tz = unpack(texture(t, p.xy * sc).xyz);
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

float tri_sample(sampler2D t, vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= (w.x + w.y + w.z);
	return texture(t, p.zy * sc).r * w.x + texture(t, p.xz * sc).r * w.y + texture(t, p.xy * sc).r * w.z;
}

vec3 tri_color(sampler2D t, vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= (w.x + w.y + w.z);
	return texture(t, p.zy * sc).rgb * w.x + texture(t, p.xz * sc).rgb * w.y + texture(t, p.xy * sc).rgb * w.z;
}

void fragment() {
	vec3 n = normalize(wnrm);
	float slope = 1.0 - n.y;
	vec3 base = use_vertex_color ? COLOR.rgb : base_sand;
	float trod = use_vertex_color ? COLOR.a : 0.0;

	// ---- sand ----
	vec2 p = wpos.xz;
	float g1 = texture(grain_tex, p * 1.7).r;
	float g2 = texture(grain_tex, p * 9.0).r;
	float blot = texture(blot_tex, p * 0.05).r;
	vec3 sand = base * (0.82 + 0.28 * g1) * (0.9 + 0.2 * g2) * (0.86 + 0.32 * blot);
	vec3 scan_sand_n = vec3(0.0, 1.0, 0.0);
	float scan_sand_r = 0.9;
	if (use_scans) {
		// photographed sand, at two scales so it never visibly tiles, tinted by the valley's own palette
		const vec3 LUM = vec3(0.299, 0.587, 0.114);
		float sa = dot(texture(sand_alb, p * 0.33).rgb, LUM);
		float sb = dot(texture(sand_alb, p * 0.047 + 0.37).rgb, LUM);
		float s_avg = dot(textureLod(sand_alb, vec2(0.5), 10.0).rgb, LUM);
		float detail = (sa * 0.6 + sb * 0.4) / max(s_avg, 0.05);
		sand = base * 0.72 * mix(1.0, detail, 0.9) * (0.88 + 0.24 * blot);
		vec3 tn = texture(sand_nrm, p * 0.33).xyz * 2.0 - 1.0;
		scan_sand_n = normalize(vec3(tn.x, 1.0, -tn.y));
		scan_sand_r = texture(sand_rgh, p * 0.33).r;
	}

	// wind ripples: long crests across the wind, bent by noise, gone on steep or trodden ground
	vec2 wd = normalize(wind);
	vec2 across = vec2(-wd.y, wd.x);
	float bend = texture(ripple_noise, p * 0.035).r * 6.0;
	float phase = dot(p, wd) * 7.0 + bend + sin(dot(p, across) * 0.6) * 0.8;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float rip_fade = (1.0 - smoothstep(0.08, 0.3, slope)) * (1.0 - trod * 0.85) * (1.0 - smoothstep(25.0, 60.0, dist));
	// asymmetric ripple profile: a gentle windward slope and a steep lee face
	float s = sin(phase), c = cos(phase);
	float dh = (c + 0.45 * cos(2.0 * phase)) * ripple_strength * rip_fade;
	vec3 rn = normalize(vec3(-wd.x * dh * 0.35, 1.0, -wd.y * dh * 0.35));
	// the lee faces sit in shadow a touch darker, crest lines catch the light
	sand *= 1.0 - 0.06 * rip_fade * smoothstep(0.2, 1.0, -s);

	// sand micro-normal
	vec3 sn = unpack(texture(sand_normal, p * 2.3).xyz);
	vec3 sand_n = normalize(n + vec3(sn.x, 0.0, sn.y) * (use_scans ? 0.12 : 0.35) + (rn - vec3(0.0, 1.0, 0.0)) + (scan_sand_n - vec3(0.0, 1.0, 0.0)) * 0.8);

	// ---- rock on the slopes ----
	float strata = 0.5 + 0.5 * sin(wpos.y * 5.0 + tri_sample(blot_tex, wpos, n, 0.08) * 7.0);
	float rgrain = tri_sample(grain_tex, wpos, n, 0.6);
	vec3 rock = base * (0.78 + 0.3 * strata) * (0.8 + 0.35 * rgrain);
	vec3 rock_n = tri_normal(rock_normal, wpos, n, 0.09);
	rock_n = normalize(mix(rock_n, tri_normal(rock_detail, wpos, rock_n, 0.6), 0.45));
	if (use_scans) {
		const vec3 LUM2 = vec3(0.299, 0.587, 0.114);
		float ra = dot(tri_color(rock_alb, wpos, n, 0.22), LUM2);
		float rb = dot(tri_color(rock_alb, wpos, n, 0.041), LUM2);
		float r_avg = max(dot(textureLod(rock_alb, vec2(0.5), 10.0).rgb, LUM2), 0.05);
		rock = base * vec3(1.12, 1.0, 0.88) * ((ra * 0.65 + rb * 0.35) / r_avg) * (0.85 + 0.25 * strata);
		rock_n = normalize(mix(tri_normal(rock_nrm, wpos, n, 0.22), tri_normal(rock_normal, wpos, n, 0.09), 0.35));
	}

	// sand gathers on ledges and the gentler parts of the slopes
	float sandy = 1.0 - smoothstep(0.18, 0.42, slope + (blot - 0.5) * 0.25);
	vec3 albedo = mix(rock, sand, sandy);
	vec3 nw = normalize(mix(rock_n, sand_n, sandy));

	// damp sand at the waterline, darker and glossier
	float wet = smoothstep(-3.25, -3.8, wpos.y);
	albedo *= 1.0 - 0.32 * wet;

	// trodden path: flattened, a little darker and smoother
	albedo *= 1.0 - 0.05 * trod;

	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.82, 0.96, sandy), 0.38, wet);
	SPECULAR = 0.35 + 0.25 * wet;
	// a scatter of glints where single quartz grains catch the sun
	float glint = step(0.985, texture(grain_tex, p * 23.0).r) * sandy * (1.0 - smoothstep(4.0, 18.0, dist));
	ROUGHNESS = mix(ROUGHNESS, 0.15, glint);
	SPECULAR = mix(SPECULAR, 1.0, glint);
}
