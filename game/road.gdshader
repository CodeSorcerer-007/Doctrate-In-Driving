shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool curve = true;
uniform float curve_amp = 12.0;
uniform float curve_amp2 = 6.0;
uniform vec3 fog_color : source_color = vec3(1.0, 0.74, 0.56);
uniform vec3 sun_dir = vec3(-0.51, 0.175, -1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.85, 0.62);
uniform vec3 ambient_tint : source_color = vec3(0.42, 0.45, 0.56);
uniform float fog_density = 0.0036;
uniform float wetness = 0.24;
uniform float rain_amt = 0.0;
uniform float night_amt = 0.0;
uniform float curve_z_offset = 0.0;
uniform float player_z = 0.0;
uniform float player_x = 0.0;
uniform float headlights_on = 0.0;
uniform vec3 underglow_col : source_color = vec3(0.0, 0.0, 0.0);
uniform float underglow_on = 0.0;
uniform float police_z = 9999.0;
uniform float police_beacon = 0.0;
uniform float time_sec = 0.0;

varying vec3 wp;
varying vec3 wn;
varying float mist;

void vertex() {
	if (curve) {
		float s_pos = -VERTEX.z + curve_z_offset;
		float a = s_pos * 0.009817477;
		VERTEX.x += curve_amp * sin(a) - curve_amp2 * sin(2.0 * a);
	}
	wp = VERTEX;
	wn = NORMAL;
	float d = length(CAMERA_POSITION_WORLD - wp);
	mist = 1.0 - exp(-max(d - 14.0, 0.0) * fog_density);
}

void fragment() {
	float f_mist = mist;
	vec3 col = COLOR.rgb;
	vec3 vdir = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 sdir = normalize(sun_dir);
	float code = COLOR.a;
	float wet = clamp(wetness + rain_amt * 0.62, 0.0, 0.96);

	if (code < 0.20) {
		// Rich multi-octave asphalt with tire tracks, puddles, neon reflections & dynamic lights.
		vec2 p = wp.xz;
		float fine = texture(grain, p * 0.95).r;
		float mid = texture(grain, p * 0.14).r;
		float macro = texture(grain, p * 0.007).r;
		float puddle = smoothstep(0.56, 0.78, texture(grain, p * 0.045 + vec2(0.11, 0.37)).r) * wet;
		float s_pos = -wp.z + curve_z_offset;
		float road_cx = curve ? (curve_amp * sin(s_pos * 0.009817477) - curve_amp2 * sin(s_pos * 0.019634954)) : 0.0;
		float u = wp.x - road_cx;
		float lane_pos = abs(abs(mod(u + 1.9, 3.8) - 1.9) - 0.88);
		float tire_rut = smoothstep(0.12, 0.46, lane_pos);
		float shoulder = smoothstep(5.55, 7.65, abs(u));
		// Subtle shoulder rumble strip texture ribs
		float rumble = step(5.95, abs(u)) * step(abs(u), 6.38) * sin(s_pos * 7.8) * 0.045;
		float sheen = pow(max(0.0, dot(vdir, normalize(vec3(sdir.x, 0.05, sdir.z)))), mix(10.0, 34.0, wet));
		float grit = (fine - 0.5) * 0.095 + (mid - 0.5) * 0.095 + (macro - 0.5) * 0.055;
		col = mix(col, col * 0.58, night_amt * 0.74);
		col = mix(col, col * 0.76, rain_amt * 0.45);
		col += vec3(grit + 0.025 * tire_rut * (1.0 - night_amt * 0.4) + rumble);
		col += sun_tint * sheen * (0.18 + 0.34 * wet + 0.24 * puddle) * (0.65 + fine * 0.55) * (1.0 - night_amt * 0.68);
		// Warm roadside lamp light pools every 32m.
		float lamp_z = mod(s_pos + 16.0, 32.0) - 16.0;
		float lamp_d = length(vec2((u - 5.1) * 0.92, lamp_z * 0.66));
		float pool = exp(-lamp_d * lamp_d * 0.105) * (0.12 + 0.88 * max(night_amt, rain_amt * 0.35));
		col += vec3(1.0, 0.78, 0.48) * pool * (0.24 + 0.26 * wet + 0.16 * puddle);
		// Wet sky / neon reflection streaks on puddles
		vec3 ref_sky = mix(fog_color * 0.46, mix(vec3(0.08, 0.20, 0.34), vec3(0.24, 0.12, 0.34), sin(s_pos * 0.06) * 0.5 + 0.5), night_amt);
		col += ref_sky * (wet * 0.10 + puddle * 0.24) * (0.18 + 0.72 * (1.0 - abs(vdir.y)));
		// Subtle raindrop ripple sparkle on wet asphalt
		if (rain_amt > 0.1) {
			float rip = sin(p.x * 16.0 + time_sec * 18.0) * sin(p.y * 16.0 - time_sec * 14.0);
			col += vec3(0.75, 0.86, 1.0) * smoothstep(0.92, 0.99, rip) * puddle * rain_amt * 0.32;
		}
		col *= 1.0 - 0.22 * shoulder;
		// Player dynamic headlight beams ahead on road.
		if (headlights_on > 0.01) {
			float dz = (player_z - wp.z) - 1.5;
			if (dz > 0.0 && dz < 46.0) {
				float spread = 1.65 + dz * 0.16;
				float dxL = wp.x - (player_x - 0.76);
				float dxR = wp.x - (player_x + 0.76);
				float cone = exp(-(dxL * dxL) / (spread * 0.62)) + exp(-(dxR * dxR) / (spread * 0.62));
				float falloff = exp(-dz * 0.048) * smoothstep(0.0, 2.0, dz);
				col += vec3(1.0, 0.95, 0.80) * cone * falloff * headlights_on * (0.44 + 0.18 * night_amt);
			}
		}
		// Player neon underglow pool beneath car
		if (underglow_on > 0.01) {
			float ug_d = length(vec2((wp.x - player_x) * 1.28, (wp.z - player_z) * 0.62));
			col += underglow_col * exp(-ug_d * ug_d * 0.52) * underglow_on * (0.38 + 0.58 * max(night_amt, rain_amt * 0.45));
		}
		// Police siren red/blue lightbar glow bouncing off asphalt
		float pd = wp.z - police_z;
		float pdist = length(vec2(u - player_x, pd));
		if (pdist < 26.0) {
			float pglow = exp(-pdist * pdist * 0.015);
			vec3 pcol = police_beacon > 0.0 ? vec3(1.0, 0.08, 0.14) : vec3(0.08, 0.38, 1.0);
			col += pcol * pglow * (0.36 + 0.58 * max(night_amt, rain_amt * 0.5)) * (0.5 + 0.5 * abs(police_beacon));
		}
	} else if (code < 0.45) {
		// Concrete, sidewalks, sand, lane markings, sandstone, curbstone.
		float tex = (texture(grain, wp.xz * 0.24).r - 0.5) * 0.08;
		float ndl = max(0.0, dot(normalize(wn), sdir));
		col = (col + vec3(tex)) * mix(ambient_tint * 1.12, vec3(1.05, 0.98, 0.90), ndl * 0.72 + 0.28);
		col *= mix(1.0, 0.42, night_amt * 0.74);
		float s_pos = -wp.z + curve_z_offset;
		float lamp_z = mod(s_pos + 16.0, 32.0) - 16.0;
		col += vec3(0.85, 0.66, 0.40) * exp(-(lamp_z * lamp_z) * 0.04) * night_amt * 0.28;
	} else if (code < 0.72) {
		// Refined architectural curtain-wall facade (soft varied interior tones, NO solid yellow blocks!).
		vec2 pane_uv = vec2(wp.z / 2.25, wp.y / 3.3);
		vec2 pane = floor(pane_uv);
		vec2 cell = fract(pane_uv);
		float room_rnd = texture(grain, pane * 0.037 + vec2(0.17, 0.41)).r;
		float blinds = smoothstep(0.15, 0.72, cell.y + room_rnd * 0.25);
		float frame_mask = step(0.09, cell.x) * step(cell.x, 0.91) * step(0.13, cell.y) * step(cell.y, 0.89);
		float mullion = step(0.47, cell.x) * step(cell.x, 0.53);
		float glass_mask = frame_mask * (1.0 - mullion * 0.65);
		float sky_ref = smoothstep(-0.08, 0.48, vdir.y);
		vec3 ref_col = mix(fog_color * 0.88, mix(vec3(0.14, 0.36, 0.58), vec3(0.05, 0.10, 0.22), night_amt), sky_ref);
		vec3 glass_base = col * mix(0.62, 1.02, room_rnd);
		glass_base = mix(glass_base * 0.62, ref_col, mix(0.46, 0.28, night_amt));
		// Night interiors: sparse varied warm/cool soft rooms with blind gradients (realistic skyline!).
		float is_lit = step(mix(0.88, 0.62, night_amt), room_rnd) * glass_mask;
		float cool_room = step(0.72, texture(grain, pane * 0.083 + vec2(0.5, 0.2)).r);
		vec3 warm_int = mix(vec3(0.88, 0.62, 0.34), vec3(1.0, 0.82, 0.54), blinds);
		vec3 cool_int = mix(vec3(0.32, 0.54, 0.72), vec3(0.58, 0.82, 0.96), blinds);
		vec3 win_col = mix(warm_int, cool_int, cool_room) * mix(0.42, 0.78, blinds);
		vec3 dark_pane = glass_base * mix(1.0, 0.34, night_amt * 0.82);
		col = mix(col * 0.42, dark_pane, frame_mask);
		col = mix(col, win_col, is_lit * mix(0.28, 0.82, night_amt));
	} else if (code < 0.90) {
		// Glowing signage, traffic lights, streetlamps, neon strips.
		col = col * (1.16 + 0.52 * night_amt);
		f_mist *= 0.42;
	} else {
		// Foliage, trunks, canyon rock, bollards, props with crisp directional lighting & rim.
		float ndl = max(0.0, dot(normalize(wn), sdir));
		float rim = pow(1.0 - max(0.0, dot(normalize(wn), -vdir)), 2.4);
		vec3 lit = mix(ambient_tint, sun_tint * 1.16, ndl * 0.84 + 0.16);
		col = col * lit + sun_tint * rim * 0.18 * (1.0 - night_amt * 0.72);
		col *= mix(1.0, 0.34, night_amt * 0.72);
	}

	ALBEDO = mix(clamp(col, vec3(0.0), vec3(1.35)), fog_color, clamp(f_mist, 0.0, 1.0));
}
