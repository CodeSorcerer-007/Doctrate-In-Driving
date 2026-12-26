shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.22, 0.82, 1.0, 0.65);

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float fres = pow(1.0 - abs(dot(n, v)), 2.2);
	float scan = 0.72 + 0.28 * sin(FRAGCOORD.y * 0.42 - TIME * 9.0);
	float pulse = 0.85 + 0.15 * sin(TIME * 4.5);
	ALBEDO = tint.rgb * (0.32 + 1.15 * fres) * scan * pulse;
	ALPHA = clamp((0.14 + 0.56 * fres) * tint.a * scan, 0.0, 0.85);
}
