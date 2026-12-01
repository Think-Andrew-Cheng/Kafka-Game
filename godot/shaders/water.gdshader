shader_type spatial;
// The harbour: turquoise over the sand by the pier, deepening to dark blue where the steamer lies.
// Small swell in the vertices, two scrolling ripple layers, fresnel sky reflection, refraction and shore foam.
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D ripple_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform vec3 shallow : source_color = vec3(0.13, 0.38, 0.38);
uniform vec3 mid : source_color = vec3(0.05, 0.22, 0.30);
uniform vec3 deep : source_color = vec3(0.018, 0.09, 0.16);
uniform float night = 0.0;
// the rowing boat's footprint (centre x, z; half width, half length) and heading: no water inside the hull
uniform vec4 hole = vec4(0.0, -9999.0, 0.6, 1.75);
uniform float hole_yaw = 0.0;
// the distant ring: no swell, and it gives way to the detailed sheet wherever that covers the water
uniform bool far_sea = false;

varying vec3 wpos;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	float h = far_sea ? 0.0 : sin(w.x * 0.35 + t * 0.9) * 0.035 + sin(w.z * 0.27 - t * 0.7 + w.x * 0.1) * 0.05 + sin((w.x + w.z) * 0.9 + t * 1.6) * 0.012;
	VERTEX.y += h;
	wpos = w;
	wpos.y += h;
}

void fragment() {
	float t = TIME;
	vec2 p = wpos.xz;
	// the far ring sits just under the detailed sheet (600 x 300 m round z = 230): drawn only beyond it
	if (far_sea && abs(p.x) < 298.0 && p.y > 82.0 && p.y < 378.0) discard;
	vec2 hp = p - hole.xy;
	hp = vec2(cos(hole_yaw) * hp.x - sin(hole_yaw) * hp.y, sin(hole_yaw) * hp.x + cos(hole_yaw) * hp.y);
	if (length(hp / hole.zw) < 0.97) discard;
	vec3 na = texture(ripple_a, p * 0.06 + vec2(t * 0.012, t * 0.007)).xyz * 2.0 - 1.0;
	vec3 nb = texture(ripple_b, p * 0.17 - vec2(t * 0.02, -t * 0.013)).xyz * 2.0 - 1.0;
	vec3 nc = texture(ripple_b, p * 0.45 + vec2(t * 0.05, t * 0.031)).xyz * 2.0 - 1.0;
	vec3 nw = normalize(vec3(na.x + nb.x * 0.7 + nc.x * 0.35, 1.7, na.y + nb.y * 0.7 + nc.y * 0.35));
	// colour by distance from the shore, like the browser build
	float zw = wpos.z;
	vec3 col = mix(shallow, mid, clamp((zw - 84.0) / 18.0, 0.0, 1.0));
	col = mix(col, deep, clamp((zw - 102.0) / 80.0, 0.0, 1.0));

	// depth below the surface, for transparency over the sand and for foam
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec4 vp = INV_PROJECTION_MATRIX * ndc; vp.xyz /= vp.w;
	float under = clamp(-vp.z - (-VERTEX.z), 0.0, 50.0);
	float clear = exp(-under * 0.55);
	vec2 refr = SCREEN_UV + nw.xz * 0.02 * (1.0 - clear * 0.5);
	vec3 below = textureLod(screen_tex, refr, 0.0).rgb;
	vec3 body = mix(col, below * mix(vec3(1.0), col * 2.2, 0.55), clear * 0.85);

	// a thin, broken line of foam where the water meets something (wider, it lay on the boat's hull like a white blob)
	float foam = (1.0 - smoothstep(0.0, 0.14, under)) * smoothstep(0.45, 0.75, texture(foam_noise, p * 0.4 + t * 0.03).r + 0.2) * 0.6;
	ALBEDO = mix(body, vec3(0.92, 0.95, 0.95), foam * 0.8) * (1.0 - night * 0.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ROUGHNESS = mix(0.04, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.55;
}
