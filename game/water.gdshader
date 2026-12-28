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

	// Non-collinear domain-warped multi-directional wave normals (zero zebra-stripe bands!)
	float d_filt = 1.0 - smoothstep(38.0, 185.0, cam_dist);
	float warp = sin(wp.x * 0.09 + wp.z * 0.07 + time_sec * 0.35) * 1.6;
	float w1 = sin(wp.x * 0.23 + wp.z * 0.14 + warp + time_sec * 0.95);
	float w2 = sin(wp.x * -0.17 + wp.z * 0.31 - warp * 0.7 + time_sec * 0.78);
	float w3 = cos(wp.x * 0.49 - wp.z * 0.43 + warp * 0.4 + time_sec * 1.42) * d_filt;
	float w4 = sin(wp.x * 0.97 + wp.z * 0.71 - time_sec * 1.85) * d_filt;
	float nx = w1 * 0.036 + w2 * 0.028 + w3 * 0.022 + w4 * 0.014;
	float nz = w2 * 0.038 - w1 * 0.024 + w3 * 0.024 - w4 * 0.014;
	vec3 n = normalize(vec3(nx, 1.0, nz));
	vec3 refl = reflect(vdir, n);
	float om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
	float fres = om * om * om * om;

	// Deep Pacific cobalt-to-teal depth absorption gradient
	vec3 deep = mix(vec3(0.006, 0.052, 0.185), vec3(0.004, 0.016, 0.055), night_amt);
	vec3 shallow = mix(vec3(0.014, 0.21, 0.30), vec3(0.008, 0.05, 0.11), night_amt);
	float depth_t = smoothstep(0.0, 26.0, dist_shore);
	vec3 base = mix(shallow, deep, depth_t);
	// Soft turquoise subsurface glow near shore crests
	base += vec3(0.014, 0.14, 0.20) * smoothstep(0.25, 0.95, (w1 + w2) * 0.5) * (1.0 - depth_t * 0.65) * (1.0 - night_amt * 0.75);

	// Rich sky/horizon reflection blending smoothly near horizon
	vec3 sky_low = mix(mix(vec3(0.22, 0.30, 0.48), fog_color * 0.52, 0.38 * (1.0 - rain_amt * 0.7)), vec3(0.06, 0.08, 0.20), night_amt);
	vec3 sky_hi = mix(vec3(0.05, 0.15, 0.42), vec3(0.012, 0.030, 0.10), night_amt);
	vec3 sky_ref = mix(sky_low, sky_hi, smoothstep(0.02, 0.38, refl.y));
	vec3 col = mix(base, sky_ref, 0.14 + 0.42 * fres);

	// Tight golden molten sun glitter path right below sun
	float rs = max(0.0, dot(refl, sdir));
	float rs2 = rs * rs;
	float rs4 = rs2 * rs2;
	float rs8 = rs4 * rs4;
	float rs16 = rs8 * rs8;
	float rs32 = rs16 * rs16;
	float glitter = rs32 * 0.48 + (rs32 * rs32) * 2.1;
	col += sun_tint * glitter * (0.18 + 0.82 * (1.0 - night_amt)) * (1.0 - rain_amt * 0.88);

	// Organic broken surf foam band hugging the shoreline
	float shore = smoothstep(9.0, 0.0, dist_shore);
	float surf = smoothstep(0.45, 0.92, sin(dist_shore * 0.95 - time_sec * 1.55 + warp * 0.85 + w2 * 1.4));
	float foam_edge = smoothstep(1.9, 0.0, dist_shore) * 0.55;
	col = mix(col, mix(vec3(0.90, 0.88, 0.84), vec3(0.26, 0.34, 0.48), night_amt), clamp(shore * surf * 0.42 + foam_edge, 0.0, 0.72));

	float mist = 1.0 - exp(-max(cam_dist - 42.0, 0.0) * fog_density * 0.52);
	ALBEDO = aces(mix(col, fog_color * 0.78, clamp(mist, 0.0, 0.72)) * 0.94);
}
