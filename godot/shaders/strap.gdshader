shader_type spatial;
// A leather strap (a box, long along local z): dark tanned leather, darker and glossier where hands and buckles rub,
// a row of saddle stitching inset from each long edge, the cut edges burnished.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 leather : source_color = vec3(0.30, 0.17, 0.09);
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float half_width = 0.035;

varying vec3 lp;
varying vec3 ln;

void vertex() { lp = VERTEX; ln = NORMAL; }

void fragment() {
	float g = texture(grain, lp.xz * 9.0 + lp.yy).r;
	float g2 = texture(grain, lp.xz * 40.0).r;
	vec3 col = leather * (0.8 + 0.35 * g);
	float top = step(0.5, ln.y);
	// wear: polished darker band in the middle of the length, where the buckle and fingers work
	float wear = smoothstep(0.25, 0.0, abs(lp.z - 0.35)) * top;
	col *= 1.0 - wear * 0.25;
	// stitching: dashes 3 mm long every 5 mm, 6 mm in from each edge, on the top face
	float ex = abs(abs(lp.x) - (half_width - 0.006));
	float dash = step(0.4, fract(lp.z / 0.005));
	float stitch = (1.0 - smoothstep(0.0006, 0.0012, ex)) * dash * top;
	col = mix(col, vec3(0.62, 0.52, 0.36), stitch * 0.8);
	// burnished cut edges (the side faces)
	float side = 1.0 - top - step(0.5, -ln.y);
	col = mix(col, leather * 0.55, clamp(side, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = mix(0.62, 0.38, wear) - g2 * 0.08 + side * -0.1;
	SPECULAR = 0.45;
	// a little relief for the grain and the stitch holes
	NORMAL_MAP = normalize(vec3((g2 - 0.5) * 0.25, (g - 0.5) * 0.25 - stitch * 0.2, 1.0)) * 0.5 + 0.5;
}
