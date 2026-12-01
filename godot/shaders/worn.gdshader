shader_type spatial;
// Worn metal for the Apparatus: a base metal with brushing, tarnish blooming in blotches, fingerprints and smudges
// on the polished parts, grime streaks running down the iron, and fine sand settled on every upward face.
// Textures are sampled triplanar in object space, so moving parts carry their wear with them.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.9, 0.72, 0.42);
uniform float metallic = 1.0;
uniform float roughness = 0.28;
uniform float tex_scale = 3.0;
uniform bool use_albedo = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_normal = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength = 0.4;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;     // large blotches
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;    // fine grain / smudges
uniform sampler2D brush_tex : filter_linear_mipmap, repeat_enable;     // directional streaks
uniform float tarnish = 0.35;          // dark oxidised blooms
uniform vec3 tarnish_col : source_color = vec3(0.32, 0.27, 0.16);
uniform float smudge = 0.4;            // fingerprints and wiped patches on the roughness
uniform float streaks = 0.0;           // rust and grime running downward
uniform vec3 streak_col : source_color = vec3(0.35, 0.16, 0.07);
uniform float dust = 0.3;
uniform vec3 dust_col : source_color = vec3(0.74, 0.62, 0.46);
uniform float aniso = 0.0;

varying vec3 opos;
varying vec3 onrm;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec4 tri(sampler2D t, vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(6.0)); w /= (w.x + w.y + w.z);
	return texture(t, p.zy * sc) * w.x + texture(t, p.xz * sc) * w.y + texture(t, p.xy * sc) * w.z;
}

vec4 tri_a(vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(6.0)); w /= (w.x + w.y + w.z);
	return texture(albedo_tex, p.zy * sc) * w.x + texture(albedo_tex, p.xz * sc) * w.y + texture(albedo_tex, p.xy * sc) * w.z;
}
vec4 tri_n(vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(6.0)); w /= (w.x + w.y + w.z);
	return texture(normal_tex, p.zy * sc) * w.x + texture(normal_tex, p.xz * sc) * w.y + texture(normal_tex, p.xy * sc) * w.z;
}

void fragment() {
	vec3 n = normalize(onrm);
	float big = tri(noise_tex, opos, n, tex_scale * 0.35).r;
	float fine = tri(detail_tex, opos, n, tex_scale * 2.5).r;
	float brush = tri(brush_tex, opos, n, tex_scale).r;
	vec3 col = base_color;
	if (use_albedo) { vec3 a = tri_a(opos, n, tex_scale * 0.28).rgb; col *= a / max(dot(a, vec3(0.333)), 0.05) * dot(a, vec3(0.333)) * 1.15; }
	// tarnish: dark, slightly greenish brown blooms where nobody polishes
	// (soft-edged, broken up by the fine grain, and gathered toward recesses rather than in big blots)
	float tn = smoothstep(0.35, 0.95, big * 0.7 + fine * 0.3 + (1.0 - abs(wnrm.y)) * 0.05) * tarnish;
	tn *= 0.65 + 0.35 * fine;
	col = mix(col, col * tarnish_col * 2.0, tn * 0.8);
	// streaks running down from edges and rivets: world-vertical noise
	float st = texture(detail_tex, vec2(wpos.x * 3.0 + wpos.z * 3.0, wpos.y * 0.25)).r;
	float stk = smoothstep(0.55, 0.85, st) * streaks * (1.0 - abs(wnrm.y));
	col = mix(col, streak_col, stk);
	float r = roughness * (0.75 + 0.5 * brush) + tn * 0.25 + stk * 0.4;
	// smudges and fingerprints: patches wiped glossier, patches greasier
	r += (fine - 0.5) * smudge * 0.35 + (big - 0.5) * smudge * 0.2;
	// dust settled on what faces the sky, gathered thicker in the noise's hollows
	float up = smoothstep(0.35, 0.95, wnrm.y);
	float dm = clamp(up * dust * (0.55 + 0.9 * fine) * smoothstep(0.25, 0.65, big + 0.25), 0.0, 1.0);
	float m = metallic * (1.0 - dm);
	col = mix(col, dust_col * (0.85 + 0.3 * fine), dm);
	r = mix(r, 0.95, dm);
	ALBEDO = col;
	METALLIC = m;
	ROUGHNESS = clamp(r, 0.04, 1.0);
	SPECULAR = 0.5;
	if (use_normal) {
		NORMAL_MAP = tri_n(opos, n, tex_scale * 0.28).xyz;
		NORMAL_MAP_DEPTH = normal_strength * (1.0 - dm * 0.7);
	}
	ANISOTROPY = aniso * (1.0 - dm);
}
