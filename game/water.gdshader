shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

uniform float time_sec = 0.0;
uniform vec3 sun_dir = vec3(-0.51, 0.175, -1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.76, 0.42);
uniform vec3 fog_color : source_color = vec3(1.0, 0.62, 0.36);
uniform float fog_density = 0.0036;
uniform float night_amt = 0.0;
uniform float curve_amp = 12.0;
uniform float curve_amp2 = 6.0;
uniform float curve_z_offset = 0.0;

varying vec3 wp;
varying float cam_dist;

vec3 aces(vec3 x) {
	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3(0.0), vec3(1.0));
}

void vertex() {
	wp = VERTEX;
	cam_dist = length(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	vec3 vdir = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 sdir = normalize(sun_dir);
	float s_pos = -wp.z + curve_z_offset;
	float road_cx = curve_amp * sin(s_pos * 0.009817477) - curve_amp2 * sin(s_pos * 0.019634954);
	float dist_shore = max(0.0, (road_cx - 21.0) - wp.x);

	float w1 = sin(wp.x * 0.42 + wp.z * 0.24 + time_sec * 1.45);
	float w2 = cos(wp.x * 0.22 - wp.z * 0.55 + time_sec * 1.05);
	float w3 = sin(wp.x * 1.25 - wp.z * 0.90 + time_sec * 2.3);
	vec3 n = normalize(vec3(w1 * 0.065 + w3 * 0.032, 1.0, w2 * 0.075 + w3 * 0.028));
	vec3 refl = reflect(vdir, n);
	float om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
	float fres = om * om * om;

	vec3 deep = mix(vec3(0.008, 0.08, 0.24), vec3(0.006, 0.025, 0.075), night_amt);
	vec3 shallow = mix(vec3(0.02, 0.34, 0.46), vec3(0.015, 0.08, 0.15), night_amt);
	float depth_t = smoothstep(0.0, 26.0, dist_shore);
	vec3 base = mix(shallow, deep, depth_t);
	base += vec3(0.04, 0.30, 0.38) * smoothstep(0.2, 0.9, w1 * w2) * (1.0 - depth_t * 0.55) * (1.0 - night_amt * 0.72);

	vec3 sky_ref = mix(mix(vec3(0.28, 0.34, 0.62), vec3(0.08, 0.28, 0.62), smoothstep(-0.04, 0.44, refl.y)), vec3(0.03, 0.06, 0.18), night_amt);
	vec3 col = mix(base, sky_ref, 0.20 + 0.56 * fres);

	// Molten golden sunset glitter column on water!
	float rs = max(0.0, dot(refl, sdir));
	float rs2 = rs * rs;
	float rs4 = rs2 * rs2;
	float glitter = rs4 * rs4 * 0.42 + (rs4 * rs4 * rs4 * rs4) * 2.6;
	col += sun_tint * glitter * (0.28 + 0.72 * (1.0 - night_amt));

	// Lacy breaking surf foam near shoreline
	float shore = smoothstep(9.0, 0.0, dist_shore);
	float surf = smoothstep(0.28, 0.92, sin(dist_shore * 1.15 - time_sec * 2.1 + w2 * 2.0));
	col = mix(col, mix(vec3(0.95, 0.96, 0.98), vec3(0.32, 0.40, 0.54), night_amt), shore * surf * 0.65);

	float mist = 1.0 - exp(-max(cam_dist - 22.0, 0.0) * fog_density);
	ALBEDO = aces(mix(col, fog_color * 0.90, clamp(mist, 0.0, 1.0)) * 0.96);
}
