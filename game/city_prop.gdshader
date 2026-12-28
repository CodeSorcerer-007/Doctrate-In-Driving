shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

// Dedicated City Architecture & Prop Shader (uses 512x512 facade_v4.png + asphalt_v4.png)
uniform sampler2D facade_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 fog_color : source_color = vec3(0.76, 0.86, 1.0);
uniform vec3 sun_dir = vec3(-0.42, 0.42, -0.82);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.92, 0.78);
uniform vec3 ambient_tint : source_color = vec3(0.38, 0.44, 0.56);
uniform float fog_density = 0.0040;
uniform float night_amt = 0.0;
uniform float rain_amt = 0.0;
uniform float wetness = 0.20;
uniform float player_x = 0.0;
uniform float player_z = 0.0;
uniform float player_fwd_x = 0.0;
uniform float player_fwd_z = -1.0;
uniform float headlights_on = 0.0;
uniform float player_braking = 0.0;
uniform vec3 underglow_col : source_color = vec3(0.0, 0.0, 0.0);
uniform float underglow_on = 0.0;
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
	wp = VERTEX;
	wn = NORMAL;
	cam_dist = length(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 n = normalize(wn);
	vec3 vdir = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 sdir = normalize(sun_dir);
	float code = COLOR.a;
	// Dry city stays crisp matte asphalt; wet puddles emerge clearly in Night/Rain!
	float base_wet = max(0.0, (wetness - 0.16) * 0.90);
	float wet = clamp(base_wet + rain_amt * 0.88, 0.0, 0.96);
	float fog_scale = 1.0;

	if (code < 0.20) {
		// === CALIBRATED CITY ASPHALT (2D 72m grid: puddles, ripples, gutter AO, smooth lights!) ===
		vec2 p = wp.xz;
		vec4 gf = texture(grain_tex, p * 0.72);
		vec4 gm = texture(grain_tex, p * 0.095 + vec2(0.19, 0.37));
		float fine = gf.r;
		float mid = gm.g;
		float pr = gm.b * 0.78 + gf.b * 0.22;
		float wet_gate = smoothstep(0.08, 0.35, wet);
		float puddle = smoothstep(0.46 - wet * 0.18, 0.80 - wet * 0.15, pr) * wet_gate;
		float damp = smoothstep(0.36 - wet * 0.16, 0.66 - wet * 0.14, pr) * wet_gate;

		float bump_fade = 1.0 - smoothstep(22.0, 95.0, cam_dist);
		float b_str = 0.22 * bump_fade * (1.0 - puddle * 0.88);
		vec3 bn = normalize(vec3((fine - 0.5) * b_str, 1.0, (gf.a - 0.5) * b_str));
		vec3 refl = reflect(vdir, bn);
		float om = clamp(1.0 + vdir.y, 0.0, 1.0);
		float fres = om * om * om;

		// Realistic dark charcoal urban asphalt (wet asphalt gets darker & richer, never milky!)
		vec3 base_a = col * 0.82;
		base_a = mix(base_a, base_a * 0.58, night_amt * 0.66);
		base_a = mix(base_a, base_a * 0.56, rain_amt * 0.48);
		base_a *= 1.0 - damp * 0.22 - puddle * 0.26;
		col = base_a + vec3((fine - 0.5) * 0.052 + (mid - 0.5) * 0.036);

		// Subtle gutter AO hugging every curb on the 72m grid (grounds kerbs into asphalt!)
		float gx = mod(wp.x + 36.0, 72.0) - 36.0;
		float gz = mod(wp.z + 36.0, 72.0) - 36.0;
		float in_ns = step(abs(gx), 7.2) * step(7.2, abs(gz));
		float in_ew = step(abs(gz), 7.2) * step(7.2, abs(gx));
		float curb_d = max(in_ns * smoothstep(5.9, 7.05, abs(gx)), in_ew * smoothstep(5.9, 7.05, abs(gz)));
		col *= 1.0 - curb_d * 0.42;

		float rs = max(0.0, dot(refl, sdir));
		float rs2 = rs * rs;
		float rs4 = rs2 * rs2;
		float rs8 = rs4 * rs4;
		float spec = mix(rs8 * 0.14, rs8 * rs8 * 1.15, clamp(wet * 0.45 + puddle * 0.55, 0.0, 1.0));
		col += sun_tint * spec * (0.09 + 0.34 * wet + 0.44 * puddle) * (1.0 - night_amt * 0.82) * (1.0 - rain_amt * 0.55);

		// Streetlamp pools near intersections & mid-block avenues (72m grid!)
		float j_d = length(vec2(gx, gz));
		float lp = max(0.0, 1.0 - j_d * 0.052);
		vec3 lamp_c = mix(vec3(1.0, 0.78, 0.48), vec3(0.56, 0.82, 1.0), night_amt * 0.40);
		col += lamp_c * lp * lp * (0.04 + 0.26 * max(night_amt, rain_amt * 0.38)) * (0.65 + 0.55 * puddle);

		// Restrained slate-indigo / warm streetlamp puddle reflections
		float neon_t = sin(wp.x * 0.08 + wp.z * 0.06) * 0.5 + 0.5;
		vec3 night_ref = mix(vec3(0.04, 0.10, 0.20), vec3(0.15, 0.12, 0.10), neon_t * 0.55);
		vec3 day_ref = mix(vec3(0.16, 0.22, 0.30), fog_color * 0.36, 0.40 * (1.0 - rain_amt * 0.65));
		vec3 ref_sky = mix(day_ref, night_ref, night_amt);
		col = mix(col, ref_sky, clamp(puddle * 0.28 * fres, 0.0, 0.28));
		col += ref_sky * (wet * 0.04 + puddle * 0.20) * fres * 0.24;

		// Dual staggered jittered raindrop ripples (soft & organic, zero polka-dot grid!)
		float rip_fade = 1.0 - smoothstep(14.0, 42.0, cam_dist);
		if (rain_amt > 0.12 && puddle > 0.14 && rip_fade > 0.02) {
			vec2 c1 = floor(p * 1.15);
			vec2 f1 = fract(p * 1.15) - 0.5;
			float r1 = hash21(c1);
			float a1 = fract(time_sec * 1.35 + r1 * 6.7);
			float d1 = length(f1 - (vec2(fract(r1 * 13.7), fract(r1 * 29.1)) - 0.5) * 0.52);
			float ring1 = smoothstep(0.028, 0.004, abs(d1 - a1 * 0.30)) * (1.0 - a1) * (1.0 - a1) * step(0.42, r1);
			vec2 p2 = p * 1.73 + vec2(3.17, 7.41);
			vec2 c2 = floor(p2);
			vec2 f2 = fract(p2) - 0.5;
			float r2 = hash21(c2 + 17.3);
			float a2 = fract(time_sec * 1.65 + r2 * 8.3);
			float d2 = length(f2 - (vec2(fract(r2 * 19.3), fract(r2 * 7.7)) - 0.5) * 0.52);
			float ring2 = smoothstep(0.024, 0.004, abs(d2 - a2 * 0.26)) * (1.0 - a2) * (1.0 - a2) * step(0.48, r2);
			col += vec3(0.72, 0.84, 0.96) * (ring1 + ring2) * puddle * rain_amt * rip_fade * 0.085;
		}

		// Heading-aware dynamic twin headlight cones (night/rain-gated, smooth origin!)
		vec2 dp = wp.xz - vec2(player_x, player_z);
		float fwd = dp.x * player_fwd_x + dp.y * player_fwd_z;
		float side = dp.x * (-player_fwd_z) + dp.y * player_fwd_x;
		float hl_vis = headlights_on * clamp(night_amt * 0.88 + rain_amt * 0.48 + 0.08, 0.0, 1.0);
		if (hl_vis > 0.02) {
			float env_f = smoothstep(1.4, 3.8, fwd) * smoothstep(46.0, 10.0, fwd);
			if (env_f > 0.002) {
				float inv_s = 1.0 / (1.28 + max(fwd, 0.0) * 0.16);
				float qL = max(0.0, 1.0 - abs(side + 0.70) * inv_s);
				float qR = max(0.0, 1.0 - abs(side - 0.70) * inv_s);
				col += vec3(1.10, 1.00, 0.78) * (qL * qL + qR * qR) * env_f * hl_vis * (0.28 + 0.28 * night_amt + 0.10 * wet);
			}
		}

		// Restrained twin-taillight sheen (subtle when cruising; crimson bloom when braking!)
		float env_b = smoothstep(-1.4, -2.75, fwd) * smoothstep(mix(-5.0, -7.8, player_braking), -2.6, fwd);
		if (env_b > 0.002) {
			float rxL = (side + 0.64) * 1.12;
			float rxR = (side - 0.64) * 1.12;
			float tg = exp(-rxL * rxL * 2.8) + exp(-rxR * rxR * 2.8);
			float vis_str = mix(0.015 + 0.055 * night_amt + 0.045 * wet, 0.28 + 0.22 * wet + 0.16 * night_amt, player_braking);
			col += vec3(1.05, 0.07, 0.03) * tg * env_b * vis_str * (0.52 + 0.55 * puddle);
		}

		// Neon underglow hugs side sills tightly (zero cyan puffs bleeding behind rear wheel arches!)
		if (underglow_on > 0.01) {
			float sill = smoothstep(0.76, 1.02, abs(side)) * smoothstep(1.62, 1.04, abs(side)) * smoothstep(1.85, 1.05, abs(fwd));
			col += underglow_col * sill * underglow_on * (0.14 + 0.30 * max(night_amt, rain_amt * 0.35));
		}
	} else if (code < 0.45) {
		// === SIDEWALKS, CURBS, CROSSWALKS, LANE ARROWS ===
		float tex = (texture(grain_tex, wp.xz * 0.30).r - 0.5) * 0.065;
		float ndl = max(0.0, dot(n, sdir));
		vec3 base = col + vec3(tex);
		bool is_walk = abs(n.y) > 0.7 && wp.y > 0.08 && wp.y < 0.20;
		if (is_walk) {
			float tile = step(0.955, fract(wp.x * 0.35)) + step(0.955, fract(wp.z * 0.35));
			base *= 0.82 * (1.0 - min(1.0, tile) * 0.15);
			// Soft ambient occlusion beneath building edges & corner street trees!
			float gx = abs(mod(wp.x + 36.0, 72.0) - 36.0);
			float gz = abs(mod(wp.z + 36.0, 72.0) - 36.0);
			float d_tree = length(vec2(gx - 10.2, gz - 10.2));
			base *= 1.0 - smoothstep(2.8, 0.9, d_tree) * 0.38;
			float d_wall = max(smoothstep(11.6, 13.4, gx), smoothstep(11.6, 13.4, gz));
			base *= 1.0 - d_wall * 0.16;
		}
		bool is_mark = col.r > 0.85 && col.g > 0.65 && wp.y < 0.08;
		vec3 lit = mix(ambient_tint * 1.02, sun_tint * 1.06, ndl * 0.72 + 0.28);
		col = base * lit * mix(1.0, is_mark ? 0.58 : 0.34, night_amt * 0.72) * (1.0 - rain_amt * 0.20);
	} else if (code < 0.72) {
		// === ARCHITECTURAL 512x512 CURTAIN-WALL FACADES (smooth mip borders + storefront ground floor!) ===
		vec2 f_uv = abs(n.x) > 0.5 ? vec2(wp.z / 20.0, -wp.y / 24.0) : vec2(wp.x / 20.0, -wp.y / 24.0);
		vec4 ft = texture(facade_tex, f_uv);
		// Deterministic per-building hue & occupancy variation so neighbors never match!
		vec2 bid = floor(wp.xz / 24.0);
		float b_rnd = hash21(bid);
		float ndl = max(0.0, dot(n, sdir));
		float ao = smoothstep(0.0, 10.5, wp.y) * 0.32 + 0.68;

		// Soft spandrel concrete vs smooth-blended glass mask (zero black aliasing edges!)
		vec3 concrete_tone = col * ft.rgb * mix(0.84, 1.04, b_rnd);
		vec3 wall_lit = concrete_tone * mix(ambient_tint * 0.90, sun_tint * 1.14, ndl * 0.80 + 0.20) * ao;
		vec3 wall_col = wall_lit * mix(1.0, 0.24, night_amt * 0.82);

		// Ground-floor podium retail storefront glazing with crisp mullions & natural warm depth!
		float is_podium = 1.0 - smoothstep(3.8, 4.3, wp.y);
		float s_coord = abs(n.x) > 0.5 ? wp.z : wp.x;
		float shop_bay = fract(s_coord / 4.2);
		float bay_id = floor(s_coord / 4.2);
		float sub_pane = fract(s_coord / 1.4);
		float sub_mull = smoothstep(0.05, 0.11, sub_pane) * smoothstep(0.95, 0.89, sub_pane);
		float shop_glass = smoothstep(0.08, 0.14, shop_bay) * smoothstep(0.92, 0.86, shop_bay) * smoothstep(0.55, 0.72, wp.y) * smoothstep(3.48, 3.22, wp.y) * sub_mull;
		float shop_rnd = hash21(vec2(bay_id + b_rnd * 17.0, bid.x * 3.1 + bid.y * 5.7));
		float shop_open = step(0.45, shop_rnd);
		float shop_grad = 0.36 + 0.64 * smoothstep(0.6, 3.2, wp.y);
		// Subtle interior shelf/display horizon shadow inside shopfront
		float shelf_ao = 0.62 + 0.38 * smoothstep(0.8, 2.0, wp.y);
		vec3 shop_tint = mix(vec3(0.88, 0.64, 0.34), vec3(0.42, 0.68, 0.90), step(0.76, shop_rnd));
		vec3 shop_dark = mix(vec3(0.06, 0.09, 0.14), fog_color * 0.38, 0.28 * (1.0 - night_amt));
		vec3 shop_col = mix(shop_dark, shop_tint * shop_grad * shelf_ao * 0.74, shop_open * (0.16 + 0.76 * night_amt));
		wall_col = mix(wall_col, mix(col * 0.22 * mix(1.0, 0.32, night_amt), shop_col, shop_glass), is_podium * 0.92);

		// Upper-floor reflective curtain-wall glass (cell-hashed lighting = ZERO glowing hollow outlines!)
		float sky_r = smoothstep(-0.14, 0.48, vdir.y);
		vec3 ref_c = mix(fog_color * 0.72, mix(vec3(0.14, 0.36, 0.68), vec3(0.03, 0.08, 0.22), night_amt), sky_r);
		float om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
		float g_fres = 0.28 + 0.50 * om * om;
		vec3 dark_glass = mix(vec3(0.09, 0.13, 0.20) + col * 0.08, ref_c, g_fres);
		vec2 cell_id = floor(f_uv * 8.0);
		float floor_v = fract(-f_uv.y * 8.0);
		float cell_rnd = hash21(cell_id + bid * 7.31);
		float floor_rnd = hash21(vec2(cell_id.y, b_rnd * 19.3));
		float occ_score = cell_rnd * 0.72 + floor_rnd * 0.28;
		float is_lit = step(mix(0.90, 0.56, night_amt), occ_score);
		float warm_flag = step(0.32, hash21(cell_id * 1.7 + bid * 3.1));
		vec3 int_tint = mix(vec3(0.40, 0.74, 1.02), vec3(1.08, 0.76, 0.40), warm_flag);
		float ceiling_glow = 0.36 + 0.64 * smoothstep(0.0, 0.85, 1.0 - floor_v);
		float blind_shade = 1.0 - step(0.62 + cell_rnd * 0.30, 1.0 - floor_v) * 0.38;
		vec3 interior = int_tint * ceiling_glow * blind_shade * (0.46 + 0.48 * cell_rnd);
		vec3 upper_glass = mix(dark_glass * mix(1.0, 0.24, night_amt), interior, is_lit * mix(0.12, 0.86, night_amt));
		upper_glass *= (0.78 + 0.22 * ao);

		col = mix(wall_col, upper_glass, smoothstep(0.22, 0.56, ft.a) * (1.0 - is_podium));
		// Subtle warm street-level bounce along lower facade at night
		float low_bounce = exp(-wp.y * 0.14) * night_amt;
		col += vec3(0.92, 0.68, 0.40) * low_bounce * 0.08;
	} else if (code < 0.90) {
		// === GLOWING TRAFFIC LIGHTS, NEON SIGNS, BARRICADE BEACONS ===
		col = col * (1.28 + 0.84 * night_amt);
		fog_scale = 0.34;
	} else {
		// === TREES, FOLIAGE, PROPS, AWNINGS, ROOFTOP DETAILS ===
		float ndl = max(0.0, dot(n, sdir));
		float wrap = clamp((dot(n, sdir) + 0.38) / 1.38, 0.0, 1.0);
		float hemi = n.y * 0.5 + 0.5;
		float r_om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
		vec3 lit = mix(ambient_tint * (0.76 + 0.36 * hemi), sun_tint * 1.18, wrap * 0.78 + ndl * 0.22);
		// Subtle warm street-level fill at night so trees aren't dead black silhouettes!
		vec3 night_fill = vec3(0.14, 0.18, 0.24) * hemi + vec3(0.16, 0.12, 0.08) * (1.0 - hemi);
		col = col * mix(lit, lit * 0.34 + night_fill, night_amt * 0.86);
		col += sun_tint * r_om * r_om * 0.14 * (1.0 - night_amt * 0.72);
	}

	float mist = 1.0 - exp(-max(cam_dist - 18.0, 0.0) * fog_density * fog_scale);
	ALBEDO = aces(mix(col, fog_color * 0.90, clamp(mist, 0.0, 1.0)) * 0.98);
}
