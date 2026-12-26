shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

// PEAK v4.0 Dedicated City Architecture & Prop Shader (uses pre-baked 512x512 facade_v4.png + asphalt_v4.png!)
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
	float wet = clamp(wetness + rain_amt * 0.62, 0.0, 0.96);
	float fog_scale = 1.0;

	if (code < 0.20) {
		// === CITY ASPHALT (2D grid friendly: puddles, ripples, headlights, brake glow, underglow!) ===
		vec2 p = wp.xz;
		vec4 gf = texture(grain_tex, p * 0.65);
		vec4 gm = texture(grain_tex, p * 0.095 + vec2(0.19, 0.37));
		float fine = gf.r;
		float mid = gm.g;
		float pr = gm.b * 0.72 + gf.b * 0.28;
		float puddle = smoothstep(0.55 - wet * 0.15, 0.74 - wet * 0.12, pr) * wet;
		float damp = smoothstep(0.45 - wet * 0.15, 0.59 - wet * 0.12, pr) * wet;

		vec3 bn = normalize(vec3((fine - 0.5) * 0.18 * (1.0 - puddle * 0.88), 1.0, (gf.a - 0.5) * 0.18 * (1.0 - puddle * 0.88)));
		vec3 refl = reflect(vdir, bn);
		float om = clamp(1.0 + vdir.y, 0.0, 1.0);
		float fres = om * om * om;

		col = mix(col, col * 0.52, night_amt * 0.74);
		col = mix(col, col * 0.68, rain_amt * 0.45);
		col *= 1.0 - damp * 0.20 - puddle * 0.20;
		col += vec3((fine - 0.5) * 0.075 + (mid - 0.5) * 0.055);

		float rs = max(0.0, dot(refl, sdir));
		float rs2 = rs * rs;
		float rs4 = rs2 * rs2;
		float spec = mix(rs4 * rs2, rs4 * rs4 * rs4, clamp(wet * 0.6 + puddle * 0.4, 0.0, 1.0));
		col += sun_tint * spec * (0.18 + 0.40 * wet + 0.46 * puddle) * (1.0 - night_amt * 0.78);

		// Streetlamp pools near intersections & avenues (72m grid!)
		float gx = mod(wp.x + 36.0, 72.0) - 36.0;
		float gz = mod(wp.z + 36.0, 72.0) - 36.0;
		float j_d = length(vec2(gx, gz));
		float lp = max(0.0, 1.0 - j_d * 0.055);
		vec3 lamp_c = mix(vec3(1.0, 0.76, 0.44), vec3(0.54, 0.82, 1.0), night_amt * 0.42);
		col += lamp_c * lp * lp * (0.08 + 0.34 * max(night_amt, rain_amt * 0.42)) * (0.65 + 0.55 * puddle);

		// Sky + neon reflection in wet puddles
		vec3 ref_sky = mix(fog_color * 0.48, vec3(0.10, 0.26, 0.44), night_amt);
		col = mix(col, ref_sky, clamp(puddle * 0.48 * fres, 0.0, 0.48));
		col += ref_sky * (wet * 0.08 + puddle * 0.36) * fres * 0.45;

		// Subtle raindrop ripples inside puddles
		if (rain_amt > 0.12 && puddle > 0.10) {
			vec2 cell = floor(p * 1.25);
			vec2 lf = fract(p * 1.25) - 0.5;
			float rnd = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
			float age = fract(time_sec * 1.5 + rnd * 5.0);
			float dist = length(lf - (vec2(rnd, fract(rnd * 17.3)) - 0.5) * 0.32);
			float ring = smoothstep(0.014, 0.0, abs(dist - age * 0.42)) * (1.0 - age);
			col += vec3(0.76, 0.88, 1.0) * ring * puddle * rain_amt * 0.15;
		}

		// Heading-aware dynamic twin headlight cones!
		if (headlights_on > 0.01) {
			vec2 dp = wp.xz - vec2(player_x, player_z);
			float fwd = dp.x * player_fwd_x + dp.y * player_fwd_z;
			float side = dp.x * (-player_fwd_z) + dp.y * player_fwd_x;
			if (fwd > 1.2 && fwd < 46.0) {
				float inv_s = 1.0 / (1.5 + fwd * 0.19);
				float qL = max(0.0, 1.0 - abs(side + 0.78) * inv_s);
				float qR = max(0.0, 1.0 - abs(side - 0.78) * inv_s);
				float fall = max(0.0, 1.0 - fwd * 0.0217);
				col += vec3(1.12, 1.02, 0.80) * (qL * qL + qR * qR) * fall * fall * smoothstep(1.2, 3.0, fwd) * headlights_on * (0.42 + 0.32 * night_amt + 0.12 * wet);
			}
		}

		// Heading-aware brake-light crimson wash behind player
		vec2 bdp = wp.xz - vec2(player_x, player_z);
		float bfwd = bdp.x * player_fwd_x + bdp.y * player_fwd_z;
		float bside = bdp.x * (-player_fwd_z) + bdp.y * player_fwd_x;
		if (bfwd < -1.2 && bfwd > -10.5) {
			float bx = bside * 0.36;
			float bz = (bfwd + 2.4) * 0.14;
			float tg = max(0.0, 1.0 - (bx * bx + bz * bz));
			col += vec3(1.22, 0.10, 0.05) * tg * tg * mix(0.20 + 0.28 * night_amt, 1.05, player_braking) * (0.28 + 0.56 * wet);
		}

		// Neon underglow pool
		if (underglow_on > 0.01) {
			float u1 = (bdp.x * (-player_fwd_z) + bdp.y * player_fwd_x) * 0.52;
			float u2 = bfwd * 0.28;
			float ug = max(0.0, 1.0 - (u1 * u1 + u2 * u2));
			col += underglow_col * ug * ug * underglow_on * (0.44 + 0.62 * max(night_amt, rain_amt * 0.45));
		}
	} else if (code < 0.45) {
		// === SIDEWALKS, CURBS, CROSSWALKS, LANE ARROWS, PLANTERS ===
		float tex = (texture(grain_tex, wp.xz * 0.30).r - 0.5) * 0.08;
		float ndl = max(0.0, dot(n, sdir));
		vec3 base = col + vec3(tex);
		if (abs(n.y) > 0.7 && wp.y > 0.08) {
			float tile = step(0.94, fract(wp.x * 0.35)) + step(0.94, fract(wp.z * 0.35));
			base *= 1.0 - min(1.0, tile) * 0.14;
		}
		vec3 lit = mix(ambient_tint * 1.05, sun_tint * 1.10, ndl * 0.72 + 0.28);
		col = base * lit * mix(1.0, 0.36, night_amt * 0.74) * (1.0 - rain_amt * 0.22);
	} else if (code < 0.72) {
		// === TEXTURED 512x512 ARCHITECTURAL FACADES (crisp windows, mullions, sills & night glow!) ===
		vec2 f_uv = abs(n.x) > 0.5 ? vec2(wp.z / 20.0, -wp.y / 24.0) : vec2(wp.x / 20.0, -wp.y / 24.0);
		vec4 ft = texture(facade_tex, f_uv);
		float ndl = max(0.0, dot(n, sdir));
		float ao = smoothstep(0.0, 9.5, wp.y) * 0.34 + 0.66;
		// Soften pure black mullions into refined anodized slate architecture
		vec3 arch_rgb = mix(ft.rgb, vec3(0.24, 0.29, 0.38), step(ft.r, 0.16) * 0.72);
		vec3 wall_col = col * arch_rgb * mix(ambient_tint * 0.92, sun_tint * 1.24, ndl * 0.84 + 0.16) * ao;
		if (ft.a < 0.15) {
			// Concrete spandrel & subtle anodized frame
			col = wall_col * mix(1.0, 0.36, night_amt * 0.78);
		} else {
			// Recessed reflective curtain-wall glass + rich sky tint & warm/cool night glow
			float sky_r = smoothstep(-0.12, 0.46, vdir.y);
			vec3 ref_c = mix(fog_color * 0.88, mix(vec3(0.14, 0.42, 0.82), vec3(0.04, 0.09, 0.24), night_amt), sky_r);
			vec3 glass = mix(arch_rgb * col * 0.82, ref_c, mix(0.62, 0.32, night_amt));
			float lit_p = ft.a;
			float is_lit = step(mix(0.92, 0.56, night_amt), lit_p);
			float warm_flag = step(0.17, ft.r);
			vec3 interior = mix(vec3(0.42, 0.80, 1.15), vec3(1.16, 0.82, 0.42), warm_flag) * (0.45 + 0.62 * lit_p);
			col = mix(glass * mix(1.0, 0.36, night_amt), interior, is_lit * mix(0.16, 0.88, night_amt));
		}
	} else if (code < 0.90) {
		// === GLOWING TRAFFIC LIGHTS, NEON SIGNS, BARRICADE BEACONS, TURN CHEVRONS ===
		col = col * (1.35 + 0.90 * night_amt);
		fog_scale = 0.34;
	} else {
		// === TREES, FOLIAGE, PROPS, AWNINGS, ROOFTOP DETAILS ===
		float ndl = max(0.0, dot(n, sdir));
		float wrap = clamp((dot(n, sdir) + 0.35) / 1.35, 0.0, 1.0);
		float r_om = clamp(1.0 - max(0.0, dot(n, -vdir)), 0.0, 1.0);
		vec3 lit = mix(ambient_tint * 0.92, sun_tint * 1.24, wrap * 0.78 + ndl * 0.22);
		col = col * lit + sun_tint * r_om * r_om * 0.16 * (1.0 - night_amt * 0.72);
		col *= mix(1.0, 0.34, night_amt * 0.72);
	}

	float mist = 1.0 - exp(-max(cam_dist - 18.0, 0.0) * fog_density * fog_scale);
	ALBEDO = aces(mix(col, fog_color * 0.90, clamp(mist, 0.0, 1.0)) * 0.98);
}
