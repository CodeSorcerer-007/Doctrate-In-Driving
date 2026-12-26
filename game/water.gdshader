shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

uniform float curve_amp = 12.0;
uniform float curve_amp2 = 6.0;
uniform float curve_z_offset = 0.0;
uniform vec3 shallow_color : source_color = vec3(0.12, 0.56, 0.64);
uniform vec3 deep_color : source_color = vec3(0.05, 0.24, 0.44);
uniform vec3 fog_color : source_color = vec3(1.0, 0.77, 0.63);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.84, 0.54);
uniform float night_amt = 0.0;
uniform float time_sec = 0.0;

varying vec3 wp;
varying float road_dist;

float wave(vec2 p, float t) {
	return sin(p.x * 0.23 + t * 1.1) * 0.5 + sin(p.y * 0.17 - t * 0.85) * 0.3 + sin((p.x + p.y) * 0.34 + t * 1.45) * 0.2;
}

void vertex() {
	float s_pos = -VERTEX.z + curve_z_offset;
	float a = s_pos * 0.009817477;
	float cx = curve_amp * sin(a) - curve_amp2 * sin(2.0 * a);
	road_dist = abs(VERTEX.x);
	VERTEX.x += cx;
	VERTEX.y += wave(VERTEX.xz, time_sec) * 0.12;
	wp = VERTEX;
}

void fragment() {
	vec3 vdir = normalize(wp - CAMERA_POSITION_WORLD);
	float w1 = wave(wp.xz * 1.8, time_sec);
	float w2 = wave(wp.xz * 4.7 + vec2(3.1, -1.9), time_sec * 1.3);
	float fres = pow(1.0 - clamp(-vdir.y, 0.0, 1.0), 3.0);
	vec3 col = mix(shallow_color, deep_color, smoothstep(14.0, 72.0, road_dist));
	col = mix(col, fog_color * 0.9, fres * 0.55);
	col *= mix(1.0, 0.32, night_amt * 0.75);
	// Crisp shoreline foam strip hugging the coastal wall.
	float foam = smoothstep(16.0, 11.2, road_dist) * (0.55 + 0.45 * sin(wp.z * 0.42 + time_sec * 2.2 + w1 * 2.4));
	float crest = smoothstep(0.62, 0.96, w1 * 0.5 + w2 * 0.5);
	col = mix(col, vec3(0.95, 0.96, 0.97) * mix(1.0, 0.45, night_amt), clamp(foam * 0.75 + crest * 0.22, 0.0, 0.85));
	// Golden sun sparkle reflection ribbon.
	float sparkle = pow(max(0.0, dot(normalize(vec3(vdir.x, 0.0, vdir.z)), normalize(vec3(-0.51, 0.0, -1.0)))), 12.0);
	col += sun_tint * sparkle * (0.35 + 0.85 * max(0.0, w2)) * (1.0 - night_amt * 0.65);
	float d = length(CAMERA_POSITION_WORLD - wp);
	float mist = 1.0 - exp(-max(d - 16.0, 0.0) * 0.0040);
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(1.3)), fog_color, clamp(mist, 0.0, 1.0));
}
