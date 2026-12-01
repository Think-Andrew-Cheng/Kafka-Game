shader_type spatial;
// Lime-washed plaster on the colony's houses: photographed plaster (world triplanar), tinted, with rising damp and
// grime at the foot of the wall, rain and dust streaks running down from the eaves and sills, and the upper wall
// bleached by the sun.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.95, 0.92, 0.86);
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rgh : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float scale = 0.4;
uniform float spall_amount = 1.0;
instance uniform float ground_y = 0.0;
instance uniform float top_y = 4.0;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec4 tri(sampler2D t, vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= (w.x + w.y + w.z);
	return texture(t, p.zy * scale) * w.x + texture(t, p.xz * scale) * w.y + texture(t, p.xy * scale) * w.z;
}

void fragment() {
	vec3 a = tri(alb, wpos, wn).rgb;
	float lum = dot(a, vec3(0.299, 0.587, 0.114));
	// keep the photo's detail but not its own colour: the wash decides the colour
	vec3 col = tint * mix(1.0, lum / 0.62, 0.75);
	float h = wpos.y - ground_y;
	float side = 1.0 - abs(wn.y);
	// rising damp and kicked-up dirt along the base, with a ragged edge
	float g = texture(grain, wpos.xz * 0.35 + wpos.y * 0.05).r;
	float damp = (1.0 - smoothstep(0.15, 0.85 + g * 0.5, h)) * side;
	col = mix(col, col * vec3(0.62, 0.56, 0.48), damp * 0.75);
	// streaks: grime washed down from the eaves, thin and vertical, fading downward
	float sx = texture(grain, vec2((wpos.x + wpos.z) * 1.7, wpos.y * 0.06)).r;
	float fromtop = clamp((top_y - wpos.y) / max(top_y - ground_y, 0.5), 0.0, 1.0);
	float streak = smoothstep(0.58, 0.82, sx) * (1.0 - fromtop * 0.85) * side;
	col = mix(col, col * vec3(0.7, 0.66, 0.6), streak * 0.55);
	// sun-bleached higher up, a few blotches of fresher wash
	float bleach = smoothstep(0.4, 1.0, 1.0 - fromtop) * 0.12 + (texture(grain, wpos.xz * 0.08 + wpos.yy * 0.08).r - 0.5) * 0.12;
	col *= 1.0 + bleach;
	// spalling: where the wash and render have fallen away the brick shows, mostly low down and in big blotches
	vec2 along = abs(wn.x) > 0.5 ? wpos.zy : wpos.xy;
	float sp = texture(grain, along * 0.07 + 0.3).r * 0.8 + texture(grain, along * 0.45).r * 0.2;
	float spall = smoothstep(0.7, 0.74, sp + damp * 0.18 - h * 0.035) * side * spall_amount;
	vec2 bp = along * vec2(4.4, 13.0);                  // 23 x 7.7 cm bricks
	bp.x += step(1.0, mod(floor(bp.y), 2.0)) * 0.5;      // running bond
	vec2 bf = fract(bp);
	float mortar = 1.0 - smoothstep(0.0, 0.06, bf.x) * smoothstep(1.0, 0.94, bf.x) * smoothstep(0.0, 0.1, bf.y) * smoothstep(1.0, 0.9, bf.y);
	float bvar = fract(sin(dot(floor(bp), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 brick = mix(vec3(0.55, 0.27, 0.17), vec3(0.68, 0.4, 0.26), bvar) * mix(1.0, 0.82, texture(grain, along * 2.0).r);
	brick = mix(brick, vec3(0.62, 0.58, 0.5), mortar);
	// the edge of the broken render: a slightly darker, raised lip
	float lip = smoothstep(0.64, 0.7, sp + damp * 0.18 - h * 0.035) * (1.0 - spall) * side * spall_amount;
	col = mix(col * (1.0 - lip * 0.25), brick, spall);
	ALBEDO = col;
	ROUGHNESS = clamp(tri(rgh, wpos, wn).r * 0.4 + 0.62 + damp * 0.1 + spall * 0.15, 0.0, 1.0);
	vec3 nm = tri(nrm, wpos, wn).xyz;
	nm = mix(nm, vec3(0.5, 0.5 + mortar * 0.25, 1.0), spall * 0.8);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 1.0;
}
