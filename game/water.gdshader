shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

uniform float time_sec = 0.0;
uniform vec3 sun_dir = vec3(-0.51, 0.175, -1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.76, 0.42);
uniform vec3 fog_color : source_color = vec3(1.0, 0.62, 0.36);
uniform float fog_density = 0.0036;
uniform float night_amt = 0.0;
uniform float rain_amt = 0.0;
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

	// Distance-filtered non-collinear multi-wave normals (zero stripe repeat, zero shimmer!)
	float d_filt = 1.0 - smoothstep(45.0, 210.0, cam_dist);
	float w1 = sin(wp.x * 0.27 + wp.z * 0.17 + time_sec * 1.15);
	float w2 = cos(wp.x * 0.19 - wp.z * 0.41 + time_sec * 0.92);
	float w3 = sin(wp.x * 0.83 - wp.z * 0.61 + time_sec * 1.95) * d_filt;
	float w4 = cos(wp.x * 1.62 + wp.z * 1.24 - time_sec * 2.40) * d_filt;
	float nx = w1 * 0.048 + w2 * 0.025 + w3 * 0.026 + w4 * 0.014;
	float nz = w2 * 0.056 - w1 * 0.022 + w3 * 0.024 - w4 * 0.014;
	vec3 n = normalize(vec3(nx, 1.0, nz));
	vec3 refl = reflect(vdir, n);
	float om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
	float fres = om * om * om * om;

	// Deep Pacific cobalt-to-teal depth absorption gradient
	vec3 deep = mix(vec3(0.005, 0.048, 0.19), vec3(0.004, 0.016, 0.055), night_amt);
	vec3 shallow = mix(vec3(0.012, 0.22, 0.32), vec3(0.008, 0.05, 0.11), night_amt);
	float depth_t = smoothstep(0.0, 28.0, dist_shore);
	vec3 base = mix(shallow, deep, depth_t);
	// Subtle translucent turquoise trough glow near shore
	base += vec3(0.015, 0.15, 0.22) * smoothstep(0.35, 0.95, w1 * w2) * (1.0 - depth_t * 0.68) * (1.0 - night_amt * 0.75);

	// Rich deep cobalt/twilight sky reflection (preserves ocean color instead of washing out to beige!)
	vec3 sky_low = mix(vec3(0.14, 0.24, 0.44), vec3(0.06, 0.08, 0.20), night_amt);
	vec3 sky_hi = mix(vec3(0.04, 0.14, 0.40), vec3(0.012, 0.030, 0.10), night_amt);
	vec3 sky_ref = mix(sky_low, sky_hi, smoothstep(0.02, 0.40, refl.y));
	vec3 col = mix(base, sky_ref, 0.12 + 0.34 * fres);

	// Tight golden molten sun glitter path (narrow column right below sun!)
	float rs = max(0.0, dot(refl, sdir));
	float rs2 = rs * rs;
	float rs4 = rs2 * rs2;
	float rs8 = rs4 * rs4;
	float rs16 = rs8 * rs8;
	float rs32 = rs16 * rs16;
	float glitter = rs32 * 0.65 + (rs32 * rs32) * 2.4;
	col += sun_tint * glitter * (0.20 + 0.80 * (1.0 - night_amt)) * (1.0 - rain_amt * 0.75);

	// Soft broken surf foam band hugging the sandbar
	float shore = smoothstep(8.5, 0.0, dist_shore);
	float surf = smoothstep(0.48, 0.95, sin(dist_shore * 1.15 - time_sec * 1.8 + w2 * 1.8 + w3 * 0.6));
	float foam_edge = smoothstep(1.8, 0.0, dist_shore) * 0.52;
	col = mix(col, mix(vec3(0.90, 0.88, 0.84), vec3(0.26, 0.34, 0.48), night_amt), clamp(shore * surf * 0.48 + foam_edge, 0.0, 0.76));

	float mist = 1.0 - exp(-max(cam_dist - 42.0, 0.0) * fog_density * 0.52);
	ALBEDO = aces(mix(col, fog_color * 0.78, clamp(mist, 0.0, 0.72)) * 0.94);
}
