shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 tint : source_color = vec4(1.0, 0.94, 0.76, 0.18);

void fragment() {
	float along = clamp(1.0 - UV.y, 0.0, 1.0);
	float across = abs(UV.x * 2.0 - 1.0);
	float edge = smoothstep(1.0, 0.12, across);
	float fade = pow(along, 1.8) * smoothstep(0.0, 0.12, UV.y);
	ALBEDO = tint.rgb * edge * fade;
	ALPHA = tint.a * edge * fade;
}
