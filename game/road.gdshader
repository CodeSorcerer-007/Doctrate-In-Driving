shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

// Multi-channel procedural surface texture:
// R = fine granite aggregate, G = mid tar patches/cracks, B = organic puddle mask, A = concrete/bump noise
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool curve = true;
uniform float curve_amp = 12.0;
uniform float curve_amp2 = 6.0;
uniform vec3 fog_color : source_color = vec3(1.0, 0.72, 0.48);
uniform vec3 sun_dir = vec3(-0.51, 0.175, -1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.84, 0.58);
uniform vec3 ambient_tint : source_color = vec3(0.42, 0.45, 0.56);
uniform float fog_density = 0.0036;
uniform float wetness = 0.24;
uniform float rain_amt = 0.0;
uniform float night_amt = 0.0;
uniform float canyon_amt = 0.0;
uniform float coast_amt = 0.0;
uniform float curve_z_offset = 0.0;
uniform float player_z = 0.0;
uniform float player_x = 0.0;
uniform float headlights_on = 0.0;
uniform float player_braking = 0.0;
uniform vec3 underglow_col : source_color = vec3(0.0, 0.0, 0.0);
uniform float underglow_on = 0.0;
uniform float police_z = 9999.0;
uniform float police_beacon = 0.0;
uniform float traffic_tail_z = 9999.0;
uniform float traffic_tail_x = 0.0;
uniform float traffic_tail_on = 0.0;
uniform float time_sec = 0.0;

varying vec3 wp;
varying vec3 wn;
varying float cam_dist;

vec3 aces(vec3 x) {
	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3(0.0), vec3(1.0));
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	if (curve) {
		float s_pos = -VERTEX.z + curve_z_offset;
		float a = s_pos * 0.009817477;
		VERTEX.x += curve_amp * sin(a) - curve_amp2 * sin(2.0 * a);
	}
	wp = VERTEX;
	wn = NORMAL;
	cam_dist = length(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 vdir = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 sdir = normalize(sun_dir);
	float code = COLOR.a;
	// Separate real dry roads from wet/rainy surfaces so standing water reads unmistakably!
	float base_wet = max(0.0, (wetness - 0.18) * 0.92);
	float wet = clamp(base_wet + rain_amt * 0.88, 0.0, 0.96);
	float s_pos = -wp.z + curve_z_offset;
	float fog_scale = 1.0;

	if (code < 0.20) {
		// === CALIBRATED CHARCOAL ASPHALT (dry matte granite vs real standing puddles!) ===
		vec2 p = wp.xz;
		vec4 g_fine = texture(grain, p * 0.90);
		vec4 g_mid = texture(grain, p * 0.105 + vec2(0.23, 0.17));
		float fine = g_fine.r;
		float mid = g_mid.g;
		float puddle_raw = g_mid.b * 0.78 + g_fine.b * 0.22;
		float wet_gate = smoothstep(0.08, 0.35, wet);
		float puddle = smoothstep(0.62 - wet * 0.20, 0.78 - wet * 0.16, puddle_raw) * wet_gate;
		float damp_halo = smoothstep(0.48 - wet * 0.18, 0.65 - wet * 0.14, puddle_raw) * wet_gate;

		float road_cx = curve ? (curve_amp * sin(s_pos * 0.009817477) - curve_amp2 * sin(s_pos * 0.019634954)) : 0.0;
		float u = wp.x - road_cx;
		float lane_offset = mod(u + 1.9, 3.8) - 1.9;
		float lane_pos = abs(abs(lane_offset) - 0.88);
		float tire_rut = smoothstep(0.10, 0.48, lane_pos);
		float oil_center = max(0.0, 1.0 - abs(lane_offset) * 1.65);
		oil_center *= oil_center;
		float shoulder = smoothstep(5.4, 7.6, abs(u));
		// Subtle dark gutter AO hugging both curbs so edges feel physically seated
		float gutter_ao = 1.0 - smoothstep(6.65, 7.95, abs(u)) * 0.42;

		// Softened natural tar cracks (suppressed inside standing water)
		float crack = smoothstep(0.013, 0.0, abs(mid - 0.50)) * (1.0 - puddle * 0.80);

		// Crisp painted shoulder rumble-strip ribs
		float rumble_mask = step(5.86, abs(u)) * step(abs(u), 6.38);
		float rumble_shade = rumble_mask * sin(s_pos * 8.2) * 0.036;

		// Distance-filtered micro-bump normal (prevents distant specular sparkle!)
		float bump_fade = 1.0 - smoothstep(22.0, 95.0, cam_dist);
		float b_str = 0.24 * bump_fade * (1.0 - puddle * 0.92);
		vec3 bump_n = normalize(vec3((fine - 0.5) * b_str, 1.0, (g_fine.a - 0.5) * b_str));
		vec3 refl = reflect(vdir, bump_n);
		float om = clamp(1.0 + vdir.y, 0.0, 1.0);
		float fresnel = om * om * om;

		// True charcoal asphalt albedo (rich mid-dark granite, NOT crushed black or milky grey!)
		vec3 base_a = col * 0.88;
		base_a = mix(base_a, base_a * 0.62, night_amt * 0.68);
		base_a = mix(base_a, base_a * 0.72, rain_amt * 0.40);
		base_a *= 1.0 - damp_halo * 0.22 - puddle * 0.24;
		float grit = (fine - 0.5) * 0.068 + (mid - 0.5) * 0.044;
		col = base_a + vec3(grit + 0.022 * tire_rut * (1.0 - night_amt * 0.4) - 0.018 * oil_center - crack * 0.016 + rumble_shade);

		// Subtle sky/sun diffuse base so asphalt keeps rich natural hue
		vec3 surf_amb = mix(ambient_tint * 1.15, sun_tint * 0.92, max(0.0, sdir.y) * 0.72);
		col *= mix(vec3(1.0), surf_amb * 1.08, 0.46);

		// Tight anisotropic wet sun specular (matte when dry, sparkling in wet puddles!)
		float rs = max(0.0, dot(refl, sdir));
		float rs2 = rs * rs;
		float rs4 = rs2 * rs2;
		float rs8 = rs4 * rs4;
		float sun_spec = mix(rs8 * 0.22, rs8 * rs8 * 1.35, clamp(wet * 0.45 + puddle * 0.55, 0.0, 1.0));
		float glint = smoothstep(0.80, 0.96, fine) * (0.20 + 0.80 * wet) * bump_fade;
		col += sun_tint * sun_spec * (0.14 + 0.46 * wet + 0.62 * puddle) * (0.72 + glint * 0.45) * (1.0 - night_amt * 0.82);

		// Warm/cool roadside lamp pools
		float lamp_z = mod(s_pos + 16.0, 32.0) - 16.0;
		float ldx = (u - 5.1) * 0.14;
		float ldz = lamp_z * 0.092;
		float pool = max(0.0, 1.0 - (ldx * ldx + ldz * ldz));
		pool *= pool;
		pool *= (0.08 + 0.92 * max(night_amt, rain_amt * 0.45));
		vec3 lamp_tint = mix(vec3(1.0, 0.74, 0.42), vec3(0.56, 0.82, 1.0), night_amt * 0.44);
		col += lamp_tint * pool * (0.14 + 0.26 * wet + 0.24 * puddle);

		// Smooth puddle sky + subtle sodium/cool reflection (eliminates magenta camo splotches!)
		float puddle_s = smoothstep(0.42 - wet * 0.16, 0.80 - wet * 0.14, puddle_raw) * wet_gate;
		float neon_phase = sin(s_pos * 0.07) * 0.5 + 0.5;
		vec3 night_ref = mix(vec3(0.06, 0.14, 0.26), vec3(0.20, 0.15, 0.11), neon_phase * 0.55);
		vec3 ref_sky = mix(fog_color * 0.44 + sun_tint * 0.08 * max(0.0, dot(vdir.xz, sdir.xz)), night_ref + vec3(0.03, 0.05, 0.10), night_amt);
		float ref_w = (wet * 0.06 + puddle_s * 0.42) * (0.18 + 0.82 * fresnel);
		col = mix(col, ref_sky * 0.95, clamp(puddle_s * 0.42 * fresnel, 0.0, 0.42));
		col += ref_sky * ref_w * 0.28;

		// Expanding raindrop ripples inside puddles
		if (rain_amt > 0.10 && puddle > 0.08) {
			vec2 cell = floor(p * 1.35);
			vec2 lf = fract(p * 1.35) - 0.5;
			float rnd = hash21(cell);
			float age = fract(time_sec * 1.6 + rnd * 5.0);
			float dist = length(lf - (vec2(rnd, fract(rnd * 17.3)) - 0.5) * 0.35);
			float ring = smoothstep(0.016, 0.0, abs(dist - age * 0.42)) * (1.0 - age);
			col += vec3(0.76, 0.88, 1.0) * ring * puddle * rain_amt * 0.18;
		}

		col *= (1.0 - 0.24 * shoulder) * gutter_ao;

		// Player dynamic asymmetric dipped headlight cones (smooth origin fade!)
		if (headlights_on > 0.01) {
			float dz = (player_z - wp.z) - 1.8;
			float env_z = smoothstep(-0.2, 2.2, dz) * smoothstep(54.0, 12.0, dz);
			if (env_z > 0.002) {
				float inv_s = 1.0 / (1.35 + max(dz, 0.0) * 0.17);
				float qL = max(0.0, 1.0 - abs(wp.x - (player_x - 0.72)) * inv_s);
				float qR = max(0.0, 1.0 - abs(wp.x - (player_x + 0.72)) * inv_s);
				float cone = (qL * qL + qR * qR) * env_z;
				col += vec3(1.16, 1.04, 0.78) * cone * headlights_on * (0.36 + 0.34 * night_amt + 0.14 * wet);
			}
		}

		// Smooth twin-taillight / brake-light crimson sheen (ZERO hard horizontal cutoff!)
		float pdz = wp.z - player_z;
		float env_b = smoothstep(0.8, 2.55, pdz) * smoothstep(9.5, 2.6, pdz);
		if (env_b > 0.002) {
			float rxL = (wp.x - (player_x - 0.64)) * 0.78;
			float rxR = (wp.x - (player_x + 0.64)) * 0.78;
			float t_glow = exp(-rxL * rxL * 2.2) + exp(-rxR * rxR * 2.2);
			float vis_str = mix(0.05 + 0.16 * night_amt + 0.14 * wet, 0.48 + 0.42 * wet + 0.24 * night_amt, player_braking);
			col += vec3(1.15, 0.08, 0.03) * t_glow * env_b * vis_str * (0.55 + 0.65 * puddle);
		}

		// Nearest ahead traffic car twin brake glow
		if (traffic_tail_on > 0.01) {
			float tdz = wp.z - traffic_tail_z;
			float env_t = smoothstep(0.8, 2.5, tdz) * smoothstep(9.0, 2.6, tdz);
			if (env_t > 0.002) {
				float txL = (wp.x - (traffic_tail_x - 0.64)) * 0.85;
				float txR = (wp.x - (traffic_tail_x + 0.64)) * 0.85;
				float tr_glow = exp(-txL * txL * 2.4) + exp(-txR * txR * 2.4);
				col += vec3(1.10, 0.08, 0.03) * tr_glow * env_t * traffic_tail_on * (0.14 + 0.42 * wet);
			}
		}

		// Underglow shines subtly OUTWARD from side sills (keeps center underbody dark & grounded!)
		if (underglow_on > 0.01) {
			float dx_ug = abs(wp.x - player_x);
			float dz_ug = abs(wp.z - player_z);
			float sill_ring = smoothstep(0.68, 1.05, dx_ug) * smoothstep(2.05, 1.08, dx_ug) * smoothstep(2.25, 1.25, dz_ug);
			col += underglow_col * sill_ring * underglow_on * (0.20 + 0.42 * max(night_amt, rain_amt * 0.38));
		}

		// Police siren alternating red/blue wet-asphalt wash
		if (abs(police_beacon) > 0.01) {
			float pdx = (u - player_x) * 0.042;
			float pdz2 = (wp.z - police_z) * 0.042;
			float pglow = max(0.0, 1.0 - (pdx * pdx + pdz2 * pdz2));
			if (pglow > 0.0) {
				vec3 pcol = police_beacon > 0.0 ? vec3(1.25, 0.08, 0.14) : vec3(0.08, 0.40, 1.25);
				col += pcol * pglow * pglow * (0.26 + 0.58 * max(night_amt, rain_amt * 0.5)) * (0.45 + 0.55 * abs(police_beacon));
			}
		}
	} else if (code < 0.45) {
		// === SIDEWALKS, SAND, LANE MARKINGS ===
		float tex = (texture(grain, wp.xz * 0.28).r - 0.5) * 0.075;
		float ndl = max(0.0, dot(normalize(wn), sdir));
		vec3 base = col + vec3(tex);
		if (coast_amt > 0.5 && wp.y < -0.5) {
			float rip = sin(wp.x * 3.2 + sin(wp.z * 0.42) * 2.0) * 0.025;
			float shore_wet = smoothstep(-18.5, -26.5, wp.x - (curve ? curve_amp * sin(s_pos * 0.009817477) : 0.0));
			base = base * mix(0.86, 0.46, shore_wet) + vec3(rip);
		}
		if (wp.y < 0.25 && abs(wn.y) > 0.7 && wp.x > 8.0) {
			base *= 1.0 - step(0.94, fract(s_pos * 0.35)) * 0.14;
		}
		// Darken concrete sidewalk base slightly relative to bright white lane markings
		bool is_mark = col.r > 0.88 && col.g > 0.65 && wp.y < 0.08;
		if (!is_mark) {
			base *= 0.72;
		}
		vec3 lit = mix(ambient_tint * 1.02, sun_tint * 1.04, ndl * 0.76 + 0.24);
		col = base * lit;
		col *= mix(1.0, is_mark ? 0.58 : 0.34, night_amt * 0.72);
		col *= 1.0 - rain_amt * 0.22;
		float lamp_z = mod(s_pos + 16.0, 32.0) - 16.0;
		float lp = max(0.0, 1.0 - abs(lamp_z) * 0.14);
		col += vec3(0.95, 0.70, 0.40) * lp * lp * night_amt * 0.22;
	} else if (code < 0.72) {
		// === ARCHITECTURAL CURTAIN-WALL GLASS FACADES (curved coast.gd towers) ===
		vec2 pane_uv = vec2(wp.z / 2.20, wp.y / 3.30);
		vec2 pane = floor(pane_uv);
		vec2 cell = fract(pane_uv);
		vec4 rtex = texture(grain, pane * 0.041 + vec2(0.17, 0.41));
		float room_rnd = rtex.r;
		float floor_lit = step(0.48, rtex.g);
		float blinds = smoothstep(0.14, 0.76, cell.y + room_rnd * 0.26);
		float spandrel = smoothstep(0.10, 0.16, cell.y) * smoothstep(0.92, 0.86, cell.y);
		float frame_mask = smoothstep(0.06, 0.11, cell.x) * smoothstep(0.94, 0.89, cell.x) * spandrel;
		float mullion = smoothstep(0.46, 0.49, cell.x) * smoothstep(0.54, 0.51, cell.x);
		float glass_mask = frame_mask * (1.0 - mullion * 0.72);
		float sky_ref = smoothstep(-0.08, 0.50, vdir.y);
		vec3 ref_col = mix(fog_color * 0.72, mix(vec3(0.12, 0.34, 0.58), vec3(0.03, 0.07, 0.19), night_amt), sky_ref);
		float is_ground = step(wp.y, 4.2);
		vec3 glass_base = mix(col * mix(0.32, 0.72, room_rnd) * 0.48, ref_col, mix(0.54, 0.28, night_amt));
		float ceiling_bar = smoothstep(0.70, 0.86, cell.y) * (1.0 - smoothstep(0.86, 0.90, cell.y));
		float is_lit = max(step(mix(0.88, 0.62, night_amt), room_rnd * 0.7 + floor_lit * 0.3), is_ground * 0.42) * glass_mask;
		float cool_room = step(0.64, rtex.b);
		vec3 warm_int = mix(vec3(0.72, 0.42, 0.18), vec3(1.00, 0.74, 0.42), blinds);
		vec3 cool_int = mix(vec3(0.18, 0.44, 0.68), vec3(0.40, 0.76, 1.02), blinds);
		vec3 win_col = mix(warm_int, cool_int, cool_room) * (mix(0.28, 0.68, blinds) + ceiling_bar * 0.34);
		vec3 concrete_col = col * mix(0.32, 0.16, night_amt);
		col = mix(concrete_col, glass_base * mix(1.0, 0.24, night_amt * 0.85), frame_mask);
		col = mix(col, win_col, is_lit * mix(0.20, 0.76, night_amt));
		float ao = smoothstep(0.0, 8.0, wp.y) * 0.26 + 0.74;
		col *= ao;
		float ndl = max(0.0, dot(normalize(wn), sdir));
		col += sun_tint * ndl * 0.08 * (1.0 - night_amt);
	} else if (code < 0.90) {
		// === GLOWING SIGNAGE, NEON STRIPS, TRAFFIC LIGHTS, STREETLAMPS ===
		col = col * (1.28 + 0.80 * night_amt);
		fog_scale = 0.36;
	} else {
		// === FOLIAGE, TRUNKS, STRATIFIED CANYON MESAS, MOUNTAINS, PROPS ===
		vec3 n = normalize(wn);
		vec3 base = col;
		if (canyon_amt > 0.5 && abs(wp.x) > 11.5 && wp.y > 0.3) {
			float n_str = texture(grain, vec2(wp.z * 0.035, wp.y * 0.09)).r;
			float strata = sin(wp.y * 1.15 + n_str * 2.8);
			float band2 = sin(wp.y * 3.1 + n_str * 1.4);
			base = mix(base * vec3(0.68, 0.58, 0.56), base * vec3(1.18, 0.98, 0.78), smoothstep(-0.35, 0.75, strata));
			base *= 0.90 + 0.12 * band2;
			// Soft talus base darkening where canyon rock meets the ground
			base *= smoothstep(-0.2, 4.0, wp.y) * 0.28 + 0.72;
		}
		float ndl = max(0.0, dot(n, sdir));
		float wrap_ndl = clamp((dot(n, sdir) + 0.38) / 1.38, 0.0, 1.0);
		float hemi = n.y * 0.5 + 0.5;
		float r_om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
		float rim = r_om * r_om;
		vec3 lit = mix(ambient_tint * (0.72 + 0.36 * hemi), sun_tint * 1.14, wrap_ndl * 0.76 + ndl * 0.24);
		col = base * lit + sun_tint * rim * 0.16 * (1.0 - night_amt * 0.72);
		col *= mix(1.0, 0.34, night_amt * 0.70);
	}

	// Directional sun-tinted Mie aerial perspective fog
	float mist = 1.0 - exp(-max(cam_dist - 18.0, 0.0) * fog_density * fog_scale);
	float ms = max(0.0, dot(vdir, sdir));
	float ms2 = ms * ms;
	float sun_scatter = ms2 * ms2 * (1.0 - night_amt * 0.75) * (1.0 - rain_amt * 0.80);
	vec3 fog_c = mix(fog_color * 0.88, sun_tint * 1.04, sun_scatter * 0.34);
	vec3 final_col = mix(col, fog_c, clamp(mist, 0.0, 1.0));
	float dither = (hash21(FRAGCOORD.xy) - 0.5) * 0.004;
	ALBEDO = clamp(aces(final_col * 0.98) + vec3(dither), vec3(0.0), vec3(1.0));
}
