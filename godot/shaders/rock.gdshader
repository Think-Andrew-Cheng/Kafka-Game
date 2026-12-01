shader_type spatial;
// Weathered sandstone boulders: triplanar strata and grit, sand settled on every upward face.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform vec3 tint : source_color = vec3(0.49, 0.38, 0.28);
uniform vec3 sand_col : source_color = vec3(0.78, 0.64, 0.47);

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 opos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	opos = VERTEX;
}

vec3 unpack(vec3 n) { return n * 2.0 - 1.0; }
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
float tri(sampler2D t, vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= (w.x + w.y + w.z);
	return texture(t, p.zy * sc).r * w.x + texture(t, p.xz * sc).r * w.y + texture(t, p.xy * sc).r * w.z;
}

void fragment() {
	vec3 n = normalize(wnrm);
	float big = tri(noise_tex, wpos, n, 0.15);
	float fine = tri(noise_tex, wpos, n, 1.9);
	float strata = 0.5 + 0.5 * sin(wpos.y * 9.0 + big * 9.0);
	vec3 rock = tint * (0.72 + 0.32 * strata) * (0.75 + 0.45 * fine);
	vec3 nn = tri_normal(normal_tex, wpos, n, 0.35);
	nn = normalize(mix(nn, tri_normal(detail_normal, wpos, nn, 2.2), 0.5));
	// sand dusted on the tops
	float up = smoothstep(0.55, 0.85, nn.y + (big - 0.5) * 0.4);
	vec3 albedo = mix(rock, sand_col * (0.85 + 0.25 * fine), up * 0.85);
	// dark cavities: low detail value reads as a crack
	albedo *= 0.8 + 0.2 * smoothstep(0.2, 0.6, fine);
	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(nn, n, up * 0.5), 0.0)).xyz);
	ROUGHNESS = 0.92;
	SPECULAR = 0.3;
}
