shader_type spatial;
// Photo-scanned rock (Poly Haven, CC0), warmed toward the valley's sandstone, with sand settled on its upper faces.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.68);
uniform vec3 sand_col : source_color = vec3(0.80, 0.66, 0.49);
uniform float sand_amount = 0.8;
instance uniform float variant = 0.0;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 a = texture(alb, UV).rgb;
	float l = dot(a, vec3(0.299, 0.587, 0.114));
	// keep the scan's detail but pull its colour toward warm sandstone
	vec3 rock = mix(a, vec3(l), 0.55) * tint * (1.25 + variant * 0.25);
	vec3 orm = texture(arm, UV).rgb;
	vec3 tn = texture(nrm, UV).xyz;
	NORMAL_MAP = tn;
	float g = texture(grain, wpos.xz * 0.35).r;
	float up = smoothstep(0.55, 0.9, wn.y + (g - 0.5) * 0.5) * sand_amount;
	vec3 sand = sand_col * (0.85 + 0.3 * texture(sand_alb, wpos.xz * 0.33).r);
	ALBEDO = mix(rock, sand, up);
	AO = orm.r; AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = mix(orm.g, 0.95, up);
	METALLIC = 0.0;
	SPECULAR = 0.4;
	NORMAL_MAP_DEPTH = mix(1.0, 0.3, up);
}
