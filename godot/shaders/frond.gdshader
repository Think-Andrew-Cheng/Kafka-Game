shader_type spatial;
// A palm frond: the strip is cut into leaflets by alpha, dry olive-green, backlit by the sun.
render_mode cull_disabled, diffuse_burley;

uniform vec3 base_col : source_color = vec3(0.40, 0.45, 0.27);
uniform vec3 dry_col : source_color = vec3(0.60, 0.52, 0.32);

// The fronds stir in the wind: each nods from its stem, more toward the tip, and no two palms together
// (the frond's length runs along UV.x).
void vertex() {
	float along = UV.x * UV.x;
	float mine = dot(NODE_POSITION_WORLD, vec3(0.7, 0.3, 1.1)) + VERTEX.x * 1.7 + VERTEX.z * 2.3;
	VERTEX.y += (sin(TIME * 1.2 + mine) * 0.07 + sin(TIME * 2.7 + mine * 1.9) * 0.025) * along;
	VERTEX.xz += vec2(sin(TIME * 0.9 + mine * 1.3), cos(TIME * 1.1 + mine * 0.7)) * 0.035 * along;
}

void fragment() {
	float u = UV.x, v = UV.y;
	float across = abs(v - 0.5) * 2.0;
	// leaflets: slanted strips along the frond, separated by thin gaps, tapering to points
	float strip = fract(u * 46.0 + across * 1.6);
	float leaf = step(0.18, strip) * step(strip, 0.92);
	float rib = step(across, 0.05);
	float tip = smoothstep(1.0, 0.82, across + (1.0 - strip) * 0.15);
	float a = max(rib, leaf * tip);
	if (a < 0.5) discard;
	float dry = smoothstep(0.55, 1.0, across) * 0.6 + smoothstep(0.8, 1.0, u) * 0.5;
	ALBEDO = mix(base_col, dry_col, clamp(dry, 0.0, 1.0)) * (0.85 + 0.15 * strip);
	ROUGHNESS = 0.75;
	BACKLIGHT = vec3(0.35, 0.38, 0.18);
	SSS_STRENGTH = 0.0;
}
