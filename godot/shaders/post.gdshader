shader_type canvas_item;
// The lens: heat shimmer low over the hot sand at midday, a faint chromatic fringe toward the edges,
// vignette, and fine film grain. Drawn over the 3D view, under the interface.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float heat = 0.0;
uniform float grain = 0.018;
uniform float vignette = 0.24;
uniform float fringe = 0.0004;
uniform float horizon_y = 0.5;    // where the horizon crosses the screen, for the shimmer band

void fragment() {
	vec2 uv = SCREEN_UV;
	float t = TIME;
	// shimmer: strongest just below the horizon, where you look across the far sand
	float band = exp(-pow((uv.y - horizon_y - 0.03) * 14.0, 2.0)) * heat;
	vec2 wob = (texture(noise, uv * vec2(2.5, 5.0) + vec2(0.0, -t * 0.25)).rg - 0.5) * 0.0009 * band;
	uv += wob;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 off = c * r2 * fringe * 4.0;
	vec3 col;
	col.r = textureLod(screen, uv + off, 0.0).r;
	col.g = textureLod(screen, uv, 0.0).g;
	col.b = textureLod(screen, uv - off, 0.0).b;
	col *= 1.0 - vignette * smoothstep(0.08, 0.55, r2);
	float g = fract(sin(dot(FRAGCOORD.xy + fract(t * 7.0) * 400.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	col += g * grain * (1.0 - dot(col, vec3(0.33)) * 0.6);
	COLOR = vec4(col, 1.0);
}
