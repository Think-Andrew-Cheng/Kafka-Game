shader_type sky;
// A dusty desert sky that runs through the day: pale glare at noon, apricot dusk, a starry night with a moon.
render_mode use_debanding;

uniform vec3 zenith : source_color = vec3(0.56, 0.66, 0.74);
uniform vec3 horizon : source_color = vec3(0.90, 0.84, 0.74);
uniform vec3 ground : source_color = vec3(0.45, 0.36, 0.26);
uniform float night = 0.0;
uniform float dusk = 0.0;
uniform float energy = 1.0;
uniform float sun_size = 0.9;   // degrees, the visible disc
uniform float moon_size = 1.4;
uniform sampler2D hdri : filter_linear_mipmap, repeat_enable;
uniform float hdri_mix = 0.0;       // 0 procedural, 1 the photographed desert sky
uniform float hdri_energy = 1.0;
uniform vec3 hdri_sun = vec3(0.426, 0.684, -0.592);   // where the sun sits in the photograph (see atmos.gd)

const float HDRI_SUN_PHI = 0.675;

vec3 sample_hdri(vec3 d, vec3 sun) {
	// turn the photograph about the vertical so its sun stands where the game's sun is
	float phi = atan(d.x, -d.z) - atan(sun.x, -sun.z) + HDRI_SUN_PHI;
	vec2 uv = vec2(phi / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 c = textureLod(hdri, uv, 0.0).rgb;
	// keep its sky, lose its sun: the game draws its own
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c *= min(1.0, 2.2 / max(l, 1e-4));
	return c * hdri_energy;
}

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }

float stars(vec3 d) {
	// point stars on a fine grid over the sphere
	vec3 q = d * 260.0;
	vec3 c = floor(q);
	float h = hash(c);
	vec3 f = fract(q) - 0.5;
	float s = smoothstep(0.12, 0.0, length(f)) * step(0.992, h);
	return s * (0.4 + 0.6 * hash(c + 3.1));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(h * 1.4, 0.0, 1.0), 0.75));
	// a bright, hazy band right on the horizon
	col = mix(col, horizon * 1.08, exp(-max(h, 0.0) * 18.0) * 0.5);
	if (h < 0.0) col = mix(horizon, ground, 1.0 - exp(h * 6.0));
	if (hdri_mix > 0.001 && LIGHT0_ENABLED) col = mix(col, sample_hdri(d, LIGHT0_DIRECTION), hdri_mix);
	if (LIGHT0_ENABLED) {
		float cs = max(dot(d, LIGHT0_DIRECTION), 0.0);
		vec3 sc = LIGHT0_COLOR;
		float up = smoothstep(-0.15, 0.05, LIGHT0_DIRECTION.y);
		// forward scattering in the dust: a broad warm glow and a tight halo
		col += sc * up * (pow(cs, 6.0) * (0.18 + 0.5 * dusk) + pow(cs, 60.0) * 0.5) * energy;
		if (!AT_CUBEMAP_PASS) {
			float disc = smoothstep(cos(radians(sun_size * 0.5)), cos(radians(sun_size * 0.42)), cs);
			col += sc * disc * 40.0 * up;
		} else {
			col += sc * pow(cs, 900.0) * 6.0 * up;
		}
	}
	if (LIGHT1_ENABLED && night > 0.01) {
		float cm = dot(d, LIGHT1_DIRECTION);
		float disc = smoothstep(cos(radians(moon_size * 0.5)), cos(radians(moon_size * 0.44)), cm);
		vec3 mn = normalize(d - LIGHT1_DIRECTION * cm);
		float mottling = 0.85 + 0.15 * sin(mn.x * 900.0) * sin(mn.y * 700.0 + mn.z * 300.0);
		col += vec3(0.9, 0.92, 1.0) * disc * 3.0 * night * mottling;
		col += vec3(0.25, 0.3, 0.45) * pow(max(cm, 0.0), 30.0) * 0.4 * night;
	}
	col += stars(d) * smoothstep(0.0, 0.15, h) * night * 2.5;
	COLOR = col * energy;
}
