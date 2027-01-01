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
uniform float fast_mode = 0.0;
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

		// True charcoal asphalt albedo (wet asphalt gets darker & richer, never milky grey!)
		vec3 base_a = col * 0.84;
		base_a = mix(base_a, base_a * 0.60, night_amt * 0.68);
		base_a = mix(base_a, base_a * 0.58, rain_amt * 0.52);
		base_a *= 1.0 - damp_halo * 0.24 - puddle * 0.28;
		float grit = (fine - 0.5) * 0.064 + (mid - 0.5) * 0.040;
		col = base_a + vec3(grit + 0.020 * tire_rut * (1.0 - night_amt * 0.4) - 0.016 * oil_center - crack * 0.015 + rumble_shade);

		// Subtle sky/sun diffuse base so asphalt keeps rich natural hue
		vec3 surf_amb = mix(ambient_tint * 1.12, sun_tint * 0.88, max(0.0, sdir.y) * 0.72);
		col *= mix(vec3(1.0), surf_amb * 1.04, 0.42);

		// Tight anisotropic wet sun specular (matte when dry, crisp in wet puddles!)
		float rs = max(0.0, dot(refl, sdir));
		float rs2 = rs * rs;
		float rs4 = rs2 * rs2;
		float rs8 = rs4 * rs4;
		float sun_spec = mix(rs8 * 0.16, rs8 * rs8 * 1.15, clamp(wet * 0.45 + puddle * 0.55, 0.0, 1.0));
		float glint = smoothstep(0.84, 0.97, fine) * (0.14 + 0.60 * wet) * bump_fade;
		col += sun_tint * sun_spec * (0.09 + 0.30 * wet + 0.40 * puddle) * (0.72 + glint * 0.35) * (1.0 - night_amt * 0.84) * (1.0 - rain_amt * 0.55);

		// Warm/cool roadside lamp pools
		float lamp_z = mod(s_pos + 16.0, 32.0) - 16.0;
		float ldx = (u - 5.1) * 0.14;
		float ldz = lamp_z * 0.092;
		float pool = max(0.0, 1.0 - (ldx * ldx + ldz * ldz));
		pool *= pool;
		pool *= (0.06 + 0.94 * max(night_amt, rain_amt * 0.42));
		vec3 lamp_tint = mix(vec3(1.0, 0.74, 0.42), vec3(0.56, 0.82, 1.0), night_amt * 0.44);
		col += lamp_tint * pool * (0.12 + 0.22 * wet + 0.22 * puddle);

		// Restrained slate/sky puddle reflection (preserves dark wet asphalt depth!)
		float puddle_s = smoothstep(0.52 - wet * 0.14, 0.84 - wet * 0.10, puddle_raw) * wet_gate;
		float neon_phase = sin(s_pos * 0.07) * 0.5 + 0.5;
		vec3 night_ref = mix(vec3(0.04, 0.10, 0.22), vec3(0.16, 0.12, 0.10), neon_phase * 0.55);
		vec3 day_ref = mix(vec3(0.16, 0.22, 0.32), fog_color * 0.36, 0.42 * (1.0 - rain_amt * 0.65));
		vec3 ref_sky = mix(day_ref + sun_tint * 0.05 * max(0.0, dot(vdir.xz, sdir.xz)) * (1.0 - rain_amt * 0.7), night_ref + vec3(0.02, 0.04, 0.09), night_amt);
		float ref_w = (wet * 0.04 + puddle_s * 0.28) * (0.16 + 0.84 * fresnel);
		col = mix(col, ref_sky, clamp(puddle_s * 0.34 * fresnel, 0.0, 0.32));
		col += ref_sky * ref_w * 0.22;

		// Dual staggered jittered raindrop ripples (single octave in mobile fast_mode!)
		float rip_fade = 1.0 - smoothstep(14.0, fast_mode > 0.5 ? 26.0 : 42.0, cam_dist);
		if (rain_amt > 0.12 && puddle > 0.14 && rip_fade > 0.02) {
			vec2 c1 = floor(p * 1.15);
			vec2 f1 = fract(p * 1.15) - 0.5;
			float r1 = hash21(c1);
			float a1 = fract(time_sec * 1.35 + r1 * 6.7);
			float d1 = length(f1 - (vec2(fract(r1 * 13.7), fract(r1 * 29.1)) - 0.5) * 0.52);
			float ring_sum = smoothstep(0.028, 0.004, abs(d1 - a1 * 0.30)) * (1.0 - a1) * (1.0 - a1) * step(0.42, r1);
			if (fast_mode < 0.5) {
				vec2 p2 = p * 1.73 + vec2(3.17, 7.41);
				vec2 c2 = floor(p2);
				vec2 f2 = fract(p2) - 0.5;
				float r2 = hash21(c2 + 17.3);
				float a2 = fract(time_sec * 1.65 + r2 * 8.3);
				float d2 = length(f2 - (vec2(fract(r2 * 19.3), fract(r2 * 7.7)) - 0.5) * 0.52);
				ring_sum += smoothstep(0.024, 0.004, abs(d2 - a2 * 0.26)) * (1.0 - a2) * (1.0 - a2) * step(0.48, r2);
			}
			col += vec3(0.72, 0.84, 0.96) * ring_sum * puddle * rain_amt * rip_fade * 0.085;
		}

		col *= (1.0 - 0.24 * shoulder) * gutter_ao;

		// Player dynamic asymmetric dipped headlight cones (refined non-milky textured beams!)
		float hl_vis = headlights_on * clamp(night_amt * 0.86 + rain_amt * 0.42 + 0.06, 0.0, 1.0);
		if (hl_vis > 0.02) {
			float dz = (player_z - wp.z) - 2.0;
			float env_z = smoothstep(0.2, 3.2, dz) * smoothstep(42.0, 9.5, dz);
			if (env_z > 0.002) {
				float inv_s = 1.0 / (0.94 + max(dz, 0.0) * 0.13);
				float qL = max(0.0, 1.0 - abs(wp.x - (player_x - 0.70)) * inv_s);
				float qR = max(0.0, 1.0 - abs(wp.x - (player_x + 0.70)) * inv_s);
				float cone = (qL * qL + qR * qR) * env_z * (0.64 + 0.48 * fine);
				col += vec3(1.00, 0.92, 0.74) * cone * hl_vis * (0.13 + 0.17 * night_amt + 0.05 * wet);
			}
		}

		// Restrained twin-taillight sheen (subtle when cruising; crimson bloom when braking!)
		float pdz = wp.z - player_z;
		float env_b = smoothstep(1.3, 2.7, pdz) * smoothstep(mix(5.2, 7.6, player_braking), 2.5, pdz);
		if (env_b > 0.002) {
			float rxL = (wp.x - (player_x - 0.64)) * 1.12;
			float rxR = (wp.x - (player_x + 0.64)) * 1.12;
			float t_glow = exp(-rxL * rxL * 2.8) + exp(-rxR * rxR * 2.8);
			float vis_str = mix(0.015 + 0.055 * night_amt + 0.045 * wet, 0.28 + 0.22 * wet + 0.16 * night_amt, player_braking);
			col += vec3(1.05, 0.07, 0.03) * t_glow * env_b * vis_str * (0.52 + 0.55 * puddle);
		}

		// Nearest ahead traffic car twin brake glow
		if (traffic_tail_on > 0.01) {
			float tdz = wp.z - traffic_tail_z;
			float env_t = smoothstep(1.2, 2.6, tdz) * smoothstep(7.2, 2.6, tdz);
			if (env_t > 0.002) {
				float txL = (wp.x - (traffic_tail_x - 0.64)) * 1.08;
				float txR = (wp.x - (traffic_tail_x + 0.64)) * 1.08;
				float tr_glow = exp(-txL * txL * 2.8) + exp(-txR * txR * 2.8);
				col += vec3(1.02, 0.07, 0.03) * tr_glow * env_t * traffic_tail_on * (0.08 + 0.24 * wet);
			}
		}

		// Underglow hugs side sills tightly (zero cyan clouds bleeding out the rear!)
		if (underglow_on > 0.01) {
			float dx_ug = abs(wp.x - player_x);
			float dz_ug = abs(wp.z - player_z);
			float sill_ring = smoothstep(0.76, 1.02, dx_ug) * smoothstep(1.62, 1.04, dx_ug) * smoothstep(1.85, 1.05, dz_ug);
			col += underglow_col * sill_ring * underglow_on * (0.14 + 0.30 * max(night_amt, rain_amt * 0.35));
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
		// === ARCHITECTURAL CURTAIN-WALL GLASS FACADES (curved coast.gd towers, zero T-slits!) ===
		vec2 pane_uv = vec2(wp.z / 3.00, wp.y / 3.40);
		vec2 pane = floor(pane_uv);
		vec2 cell = fract(pane_uv);
		vec4 rtex = texture(grain, pane * 0.041 + vec2(0.17, 0.41));
		float room_rnd = rtex.r;
		float floor_lit = step(0.46, rtex.g);
		float blinds = smoothstep(0.18, 0.78, cell.y + room_rnd * 0.24);
		float spandrel = smoothstep(0.16, 0.22, cell.y) * smoothstep(0.88, 0.82, cell.y);
		float frame_mask = smoothstep(0.08, 0.13, cell.x) * smoothstep(0.92, 0.87, cell.x) * spandrel;
		float mullion = smoothstep(0.48, 0.50, cell.x) * (1.0 - smoothstep(0.50, 0.52, cell.x));
		float glass_mask = frame_mask * (1.0 - mullion * 0.45);
		float sky_ref = smoothstep(-0.08, 0.52, vdir.y);
		vec3 ref_col = mix(fog_color * 0.68, mix(vec3(0.14, 0.36, 0.62), vec3(0.03, 0.07, 0.19), night_amt), sky_ref);
		float is_ground = step(wp.y, 3.8);
		float om_g = clamp(1.0 - max(0.0, dot(normalize(wn), -vdir)), 0.0, 1.0);
		vec3 glass_base = mix(col * vec3(0.24, 0.32, 0.42) * mix(0.68, 1.05, room_rnd), ref_col, mix(0.42 + 0.32 * om_g, 0.24, night_amt));
		float ceiling_bar = smoothstep(0.72, 0.83, cell.y) * (1.0 - smoothstep(0.83, 0.88, cell.y));
		float is_lit = max(step(mix(0.88, 0.58, night_amt), room_rnd * 0.72 + floor_lit * 0.28), is_ground * 0.38) * glass_mask;
		float cool_room = step(0.64, rtex.b);
		vec3 warm_int = mix(vec3(0.62, 0.40, 0.20), vec3(0.98, 0.74, 0.44), blinds);
		vec3 cool_int = mix(vec3(0.20, 0.42, 0.64), vec3(0.42, 0.76, 1.02), blinds);
		vec3 win_col = mix(warm_int, cool_int, cool_room) * (mix(0.32, 0.68, blinds) + ceiling_bar * 0.26);
		vec3 concrete_col = mix(vec3(0.56, 0.54, 0.52), col * 0.72, 0.42) * mix(1.0, 0.26, night_amt * 0.82);
		col = mix(concrete_col, glass_base * mix(1.0, 0.26, night_amt * 0.82), glass_mask);
		col = mix(col, win_col, is_lit * mix(0.18, 0.78, night_amt));
		float ao = smoothstep(0.0, 9.0, wp.y) * 0.28 + 0.72;
		col *= ao;
		float ndl = max(0.0, dot(normalize(wn), sdir));
		col += sun_tint * ndl * 0.09 * (1.0 - night_amt);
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
