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
	float wet = clamp(wetness + rain_amt * 0.62, 0.0, 0.96);
	float s_pos = -wp.z + curve_z_offset;
	float fog_scale = 1.0;

	if (code < 0.20) {
		// === OPTIMIZED PHOTOREALISTIC ASPHALT (2 texture fetches, zero pow/exp stalls!) ===
		vec2 p = wp.xz;
		vec4 g_fine = texture(grain, p * 0.85);
		vec4 g_mid = texture(grain, p * 0.11 + vec2(0.23, 0.17));
		float fine = g_fine.r;
		float mid = g_mid.g;
		float puddle_raw = g_mid.b * 0.72 + g_fine.b * 0.28;
		float puddle = smoothstep(0.56 - wet * 0.16, 0.74 - wet * 0.12, puddle_raw) * wet;
		float damp_halo = smoothstep(0.46 - wet * 0.15, 0.60 - wet * 0.12, puddle_raw) * wet;

		float road_cx = curve ? (curve_amp * sin(s_pos * 0.009817477) - curve_amp2 * sin(s_pos * 0.019634954)) : 0.0;
		float u = wp.x - road_cx;
		float lane_offset = mod(u + 1.9, 3.8) - 1.9;
		float lane_pos = abs(abs(lane_offset) - 0.88);
		float tire_rut = smoothstep(0.10, 0.48, lane_pos);
		float oil_center = max(0.0, 1.0 - abs(lane_offset) * 1.65);
		oil_center *= oil_center;
		float shoulder = smoothstep(5.55, 7.65, abs(u));

		// Subtle natural tar cracks (softened by 55% vs v3.0!)
		float crack = smoothstep(0.014, 0.0, abs(mid - 0.50)) * (1.0 - puddle * 0.70);

		// Crisp painted shoulder rumble-strip ribs
		float rumble_mask = step(5.86, abs(u)) * step(abs(u), 6.38);
		float rumble_shade = rumble_mask * sin(s_pos * 8.2) * 0.05;

		// Fast micro-bump reflection & algebraic Fresnel
		vec3 bump_n = normalize(vec3((fine - 0.5) * 0.20 * (1.0 - puddle * 0.88), 1.0, (g_fine.a - 0.5) * 0.20 * (1.0 - puddle * 0.88)));
		vec3 refl = reflect(vdir, bump_n);
		float om = clamp(1.0 + vdir.y, 0.0, 1.0);
		float fresnel = om * om * om;

		// Rich base asphalt darkening in rain, night & puddle rims
		float grit = (fine - 0.5) * 0.088 + (mid - 0.5) * 0.068;
		col = mix(col, col * 0.52, night_amt * 0.76);
		col = mix(col, col * 0.66, rain_amt * 0.48);
		col *= 1.0 - damp_halo * 0.22 - puddle * 0.22;
		col += vec3(grit + 0.024 * tire_rut * (1.0 - night_amt * 0.45) - 0.024 * oil_center * (1.0 - night_amt * 0.35) - crack * 0.016 + rumble_shade);

		// Fast anisotropic wet sun specular + stone sparkle
		float rs = max(0.0, dot(refl, sdir));
		float rs2 = rs * rs;
		float rs4 = rs2 * rs2;
		float sun_spec = mix(rs4 * rs2, rs4 * rs4 * rs4, clamp(wet * 0.6 + puddle * 0.4, 0.0, 1.0));
		float glint = smoothstep(0.76, 0.96, fine) * (0.35 + 0.65 * wet);
		col += sun_tint * sun_spec * (0.20 + 0.42 * wet + 0.48 * puddle) * (0.65 + glint * 0.68) * (1.0 - night_amt * 0.76);

		// Balanced roadside lamp pools (quadratic falloff, moody dark-glossy night asphalt!)
		float lamp_z = mod(s_pos + 16.0, 32.0) - 16.0;
		float ldx = (u - 5.1) * 0.145;
		float ldz = lamp_z * 0.095;
		float pool = max(0.0, 1.0 - (ldx * ldx + ldz * ldz));
		pool *= pool;
		pool *= (0.12 + 0.88 * max(night_amt, rain_amt * 0.42));
		vec3 lamp_tint = mix(vec3(1.0, 0.74, 0.42), vec3(0.56, 0.82, 1.0), night_amt * 0.48);
		col += lamp_tint * pool * (0.16 + 0.22 * wet + 0.22 * puddle);

		// Crisp puddle sky + neon building reflections
		float neon_phase = sin(s_pos * 0.085) * 0.5 + 0.5;
		vec3 neon_ref = mix(vec3(0.08, 0.36, 0.52), vec3(0.48, 0.12, 0.38), neon_phase) * smoothstep(2.2, 7.6, abs(u));
		vec3 ref_sky = mix(fog_color * 0.50 + sun_tint * 0.10 * max(0.0, dot(vdir.xz, sdir.xz)), neon_ref + vec3(0.04, 0.08, 0.18), night_amt);
		float ref_w = (wet * 0.10 + puddle * 0.50) * (0.20 + 0.80 * fresnel);
		col = mix(col, ref_sky * 1.05, clamp(puddle * 0.52 * fresnel, 0.0, 0.52));
		col += ref_sky * ref_w * 0.38;

		// Delicate expanding raindrop ripples inside puddles
		if (rain_amt > 0.10 && puddle > 0.08) {
			vec2 cell = floor(p * 1.25);
			vec2 lf = fract(p * 1.25) - 0.5;
			float rnd = hash21(cell);
			float age = fract(time_sec * 1.55 + rnd * 5.0);
			float dist = length(lf - (vec2(rnd, fract(rnd * 17.3)) - 0.5) * 0.35);
			float ring = smoothstep(0.015, 0.0, abs(dist - age * 0.44)) * (1.0 - age);
			col += vec3(0.72, 0.84, 0.98) * ring * puddle * rain_amt * 0.15;
		}

		col *= 1.0 - 0.22 * shoulder;

		// Player dynamic asymmetric dipped headlight cones (fast quadratic falloff)
		if (headlights_on > 0.01) {
			float dz = (player_z - wp.z) - 1.6;
			if (dz > 0.0 && dz < 54.0) {
				float inv_s = 1.0 / (1.45 + dz * 0.18);
				float qL = max(0.0, 1.0 - abs(wp.x - (player_x - 0.78)) * inv_s);
				float qR = max(0.0, 1.0 - abs(wp.x - (player_x + 0.78)) * inv_s);
				float fall = max(0.0, 1.0 - dz * 0.0185);
				float cone = (qL * qL + qR * qR) * fall * fall * smoothstep(0.0, 1.8, dz);
				col += vec3(1.12, 1.02, 0.78) * cone * headlights_on * (0.42 + 0.26 * night_amt + 0.10 * wet);
			}
		}

		// Player crimson taillight / brake-light wet-asphalt bleed
		float pdz = wp.z - player_z;
		if (pdz > 1.0 && pdz < 11.0) {
			float pdx = (wp.x - player_x) * 0.36;
			float pdy = (pdz - 2.4) * 0.14;
			float t_glow = max(0.0, 1.0 - (pdx * pdx + pdy * pdy));
			float brk_m = mix(0.22 + 0.28 * night_amt, 1.05, player_braking);
			col += vec3(1.20, 0.10, 0.05) * t_glow * t_glow * brk_m * (0.28 + 0.56 * wet);
		}

		// Nearest traffic car brake-light pool washing onto wet road
		if (traffic_tail_on > 0.01) {
			float tdz = wp.z - traffic_tail_z;
			if (tdz > 0.5 && tdz < 10.0) {
				float tdx = (wp.x - traffic_tail_x) * 0.42;
				float tdy = (tdz - 2.0) * 0.16;
				float tr_glow = max(0.0, 1.0 - (tdx * tdx + tdy * tdy));
				col += vec3(1.15, 0.09, 0.05) * tr_glow * tr_glow * traffic_tail_on * (0.32 + 0.58 * wet);
			}
		}

		// Player neon underglow pool beneath chassis
		if (underglow_on > 0.01) {
			float ugx = (wp.x - player_x) * 0.52;
			float ugz = (wp.z - player_z) * 0.27;
			float ug = max(0.0, 1.0 - (ugx * ugx + ugz * ugz));
			col += underglow_col * ug * ug * underglow_on * (0.44 + 0.62 * max(night_amt, rain_amt * 0.45));
		}

		// Police siren alternating red/blue wet-asphalt wash
		if (abs(police_beacon) > 0.01) {
			float pdx = (u - player_x) * 0.042;
			float pdz2 = (wp.z - police_z) * 0.042;
			float pglow = max(0.0, 1.0 - (pdx * pdx + pdz2 * pdz2));
			if (pglow > 0.0) {
				vec3 pcol = police_beacon > 0.0 ? vec3(1.25, 0.08, 0.14) : vec3(0.08, 0.40, 1.25);
				col += pcol * pglow * pglow * (0.34 + 0.62 * max(night_amt, rain_amt * 0.5)) * (0.45 + 0.55 * abs(police_beacon));
			}
		}
	} else if (code < 0.45) {
		// === SIDEWALKS, SAND, LANE MARKINGS ===
		float tex = (texture(grain, wp.xz * 0.28).r - 0.5) * 0.09;
		float ndl = max(0.0, dot(normalize(wn), sdir));
		vec3 base = col + vec3(tex);
		if (coast_amt > 0.5 && wp.y < -0.5) {
			float rip = sin(wp.x * 3.8 + sin(wp.z * 0.45) * 2.0) * 0.032;
			float shore_wet = smoothstep(-20.0, -28.0, wp.x - (curve ? curve_amp * sin(s_pos * 0.009817477) : 0.0));
			base = base * mix(1.0, 0.62, shore_wet) + vec3(rip);
		}
		if (wp.y < 0.25 && abs(wn.y) > 0.7 && wp.x > 8.0) {
			base *= 1.0 - step(0.95, fract(s_pos * 0.35)) * 0.15;
		}
		vec3 lit = mix(ambient_tint * 1.05, sun_tint * 1.04, ndl * 0.76 + 0.24);
		col = base * lit;
		col *= mix(1.0, 0.36, night_amt * 0.74);
		col *= 1.0 - rain_amt * 0.24;
		float lamp_z = mod(s_pos + 16.0, 32.0) - 16.0;
		float lp = max(0.0, 1.0 - abs(lamp_z) * 0.14);
		col += vec3(0.95, 0.70, 0.40) * lp * lp * night_amt * 0.26;
	// Architectural 512x512 facade fallback compatibility for curved coast.gd towers
	} else if (code < 0.72) {
		// === ARCHITECTURAL CURTAIN-WALL GLASS FACADES (sleek dark moody towers!) ===
		vec2 pane_uv = vec2(wp.z / 2.20, wp.y / 3.30);
		vec2 pane = floor(pane_uv);
		vec2 cell = fract(pane_uv);
		vec4 rtex = texture(grain, pane * 0.041 + vec2(0.17, 0.41));
		float room_rnd = rtex.r;
		float floor_lit = step(0.45, rtex.g);
		float blinds = smoothstep(0.14, 0.74, cell.y + room_rnd * 0.28);
		float spandrel = step(0.13, cell.y) * step(cell.y, 0.89);
		float frame_mask = step(0.08, cell.x) * step(cell.x, 0.92) * spandrel;
		float mullion = step(0.47, cell.x) * step(cell.x, 0.53);
		float glass_mask = frame_mask * (1.0 - mullion * 0.72);
		float sky_ref = smoothstep(-0.08, 0.50, vdir.y);
		vec3 ref_col = mix(fog_color * 0.82, mix(vec3(0.12, 0.36, 0.62), vec3(0.03, 0.07, 0.20), night_amt), sky_ref);
		float is_ground = step(wp.y, 4.2);
		vec3 glass_base = mix(col * mix(0.50, 0.96, room_rnd) * 0.54, ref_col, mix(0.48, 0.26, night_amt));
		float ceiling_bar = smoothstep(0.70, 0.86, cell.y) * (1.0 - step(0.89, cell.y));
		float is_lit = max(step(mix(0.86, 0.60, night_amt), room_rnd * 0.7 + floor_lit * 0.3), is_ground * 0.48) * glass_mask;
		float cool_room = step(0.62, rtex.b);
		vec3 warm_int = mix(vec3(0.76, 0.46, 0.20), vec3(1.00, 0.72, 0.40), blinds);
		vec3 cool_int = mix(vec3(0.20, 0.48, 0.72), vec3(0.42, 0.78, 1.05), blinds);
		vec3 win_col = mix(warm_int, cool_int, cool_room) * (mix(0.32, 0.70, blinds) + ceiling_bar * 0.38);
		vec3 concrete_col = col * mix(0.34, 0.18, night_amt);
		col = mix(concrete_col, glass_base * mix(1.0, 0.26, night_amt * 0.85), frame_mask);
		col = mix(col, win_col, is_lit * mix(0.22, 0.78, night_amt));
		float ndl = max(0.0, dot(normalize(wn), sdir));
		col += sun_tint * ndl * 0.08 * (1.0 - night_amt);
	} else if (code < 0.90) {
		// === GLOWING SIGNAGE, NEON STRIPS, TRAFFIC LIGHTS, STREETLAMPS ===
		col = col * (1.28 + 0.78 * night_amt);
		fog_scale = 0.36;
	} else {
		// === FOLIAGE, TRUNKS, STRATIFIED CANYON MESAS, PROPS ===
		vec3 n = normalize(wn);
		vec3 base = col;
		if (canyon_amt > 0.5 && abs(wp.x) > 11.5 && wp.y > 0.3) {
			float strata = sin(wp.y * 1.45 + texture(grain, vec2(wp.z * 0.04, wp.y * 0.12)).r * 2.4);
			base = mix(base * vec3(0.76, 0.68, 0.64), base * vec3(1.20, 1.02, 0.82), smoothstep(-0.3, 0.8, strata));
		}
		float ndl = max(0.0, dot(n, sdir));
		float wrap_ndl = clamp((dot(n, sdir) + 0.35) / 1.35, 0.0, 1.0);
		float r_om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
		float rim = r_om * r_om;
		vec3 lit = mix(ambient_tint * 0.88, sun_tint * 1.18, wrap_ndl * 0.78 + ndl * 0.22);
		col = base * lit + sun_tint * rim * 0.18 * (1.0 - night_amt * 0.72);
		col *= mix(1.0, 0.32, night_amt * 0.72);
	}

	// Directional sun-tinted Mie aerial perspective fog
	float mist = 1.0 - exp(-max(cam_dist - 16.0, 0.0) * fog_density * fog_scale);
	float ms = max(0.0, dot(vdir, sdir));
	float ms2 = ms * ms;
	float sun_scatter = ms2 * ms2 * (1.0 - night_amt * 0.75) * (1.0 - rain_amt * 0.80);
	vec3 fog_c = mix(fog_color * 0.90, sun_tint * 1.06, sun_scatter * 0.38);
	vec3 final_col = mix(col, fog_c, clamp(mist, 0.0, 1.0));
	float dither = (hash21(FRAGCOORD.xy) - 0.5) * 0.004;
	ALBEDO = clamp(aces(final_col * 0.98) + vec3(dither), vec3(0.0), vec3(1.0));
}
