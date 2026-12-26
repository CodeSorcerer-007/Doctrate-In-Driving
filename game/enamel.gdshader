shader_type spatial;
render_mode unshaded, cull_disabled;

// PEAK v4.0 Automotive Enamel Shader — Equirectangular Environment Reflections + Dual-Lobe Clearcoat!
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(0.07, 0.53, 1.0);
uniform vec3 accent : source_color = vec3(0.76, 1.0, 0.29);
uniform vec3 rim_color : source_color = vec3(0.78, 0.82, 0.88);
uniform vec3 fog_color : source_color = vec3(1.0, 0.72, 0.48);
uniform vec3 sun_dir = vec3(-0.51, 0.24, -1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.84, 0.60);
uniform float fog_density = 0.0040;
uniform float night_amt = 0.0;
uniform float wetness = 0.0;
uniform float metallic = 0.86;
uniform float damage = 0.0;
uniform float stripe = 0.0;
uniform bool braking = false;
uniform bool reversing = false;
uniform bool headlights = false;
uniform int signal_dir = 0;
uniform float blink_phase = 0.0;
uniform float beacon = 0.0;

varying vec3 world_normal;
varying vec3 obj_pos;
varying float view_dist;

vec3 aces(vec3 x) {
	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3(0.0), vec3(1.0));
}

vec3 sample_env(vec3 r) {
	vec3 d = normalize(r);
	float u = atan(d.x, -d.z) * 0.15915494 + 0.5;
	float v = 0.5 - asin(clamp(d.y, -1.0, 1.0)) * 0.31830989;
	return texture(env_map, vec2(u, v)).rgb;
}

void vertex() {
	world_normal = mat3(MODEL_MATRIX) * NORMAL;
	obj_pos = VERTEX;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	view_dist = length(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	n = faceforward(n, -eye, n);
	vec3 r = reflect(-eye, n);
	vec3 sdir = normalize(sun_dir);
	float ndv = clamp(dot(n, eye), 0.0, 1.0);
	float om = 1.0 - ndv;
	float om2 = om * om;
	float fresnel = om2 * om;
	float clearcoat = om2 * om2 * om;
	float sun_dot = max(0.0, dot(n, sdir));
	float hemi = n.y * 0.5 + 0.5;

	// Fast dual-lobe specular highlights
	float rs = max(0.0, dot(r, sdir));
	float rs2 = rs * rs;
	float rs4 = rs2 * rs2;
	float rs8 = rs4 * rs4;
	float rs16 = rs8 * rs8;
	float spec_base = rs8 * rs4;
	float spec_coat = rs16 * rs16;

	// Liquid-glossy real equirectangular environment reflection!
	vec3 refl = sample_env(r);
	float rain_bead = smoothstep(0.45, 0.88, wetness);
	float wet_glint = rain_bead * smoothstep(0.96, 0.996, fract(sin(dot(floor(obj_pos.xz * 48.0), vec2(12.9898, 78.233))) * 43758.5453)) * max(n.y, 0.0);

	vec3 col = COLOR.rgb;
	float code = COLOR.a;
	float fog_scale = 1.0;

	if (code < 0.22) {
		// Deep smoked automotive glass with crisp HDR-like sky/building mirror reflection
		vec3 tint_glass = vec3(0.008, 0.020, 0.042);
		col = tint_glass + refl * (0.48 + 0.62 * fresnel) + sun_tint * spec_coat * 1.45;
		col += vec3(0.85, 0.92, 1.0) * wet_glint * 0.14;
	} else if (code < 0.38) {
		// Matte rubber / tire sidewall / forged carbon trim / wheel-well cavity
		vec3 amb = mix(vec3(0.28, 0.30, 0.36), vec3(0.14, 0.16, 0.24), night_amt);
		col = col * (amb + sun_tint * sun_dot * 0.62 + hemi * 0.18);
		col += refl * (0.05 + 0.08 * wetness) * fresnel;
	} else if (code < 0.58) {
		// Showroom dual-lobe metallic clearcoat automotive enamel
		vec3 base = paint;
		if (stripe > 0.5 && obj_pos.y > 0.50 && abs(abs(obj_pos.x) - 0.16) < 0.085) {
			base = accent;
		}
		float flake_mask = 1.0 - smoothstep(10.0, 26.0, view_dist);
		float flake = fract(sin(dot(floor(obj_pos * 180.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float end_mask = smoothstep(1.45, 2.24, abs(obj_pos.z));
		float sc1 = fract(sin(dot(floor(vec2(obj_pos.z * 7.0, obj_pos.y * 20.0)), vec2(12.9898, 78.233))) * 43758.5453);
		float sc2 = fract(sin(dot(floor(vec2(obj_pos.x * 11.0, obj_pos.y * 18.0)), vec2(41.13, 19.77))) * 43758.5453);
		float raw_dmg = sc1 * 0.55 + sc2 * 0.45;
		float dmg_mark = damage * end_mask * smoothstep(0.74, 0.90, raw_dmg);
		float primer = damage * end_mask * smoothstep(0.66, 0.76, raw_dmg) * (1.0 - dmg_mark);
		base = mix(base, vec3(0.46, 0.48, 0.52), primer * 0.50);
		base = mix(base, vec3(0.11, 0.10, 0.11), dmg_mark * 0.58);

		vec3 flop = mix(base * 1.12, mix(base, vec3(0.95, 0.98, 1.0), 0.18), fresnel * 0.52);
		vec3 amb = mix(vec3(0.32, 0.36, 0.48), vec3(0.16, 0.20, 0.34), night_amt);
		float ground_ao = smoothstep(-0.08, 0.48, obj_pos.y);
		vec3 diffuse = flop * (amb + sun_tint * sun_dot * 0.88 + hemi * 0.26) * (0.70 + 0.30 * ground_ao);
		float refl_w = mix(0.34, 0.72, clamp(metallic + wetness * 0.20, 0.0, 1.0)) * (1.0 - dmg_mark * 0.72);
		// Real environment reflections blended strongly via Fresnel + clearcoat lacquer!
		col = diffuse + refl * (refl_w * fresnel + 0.18 * hemi + 0.24 * clearcoat);
		col += base * (flake - 0.5) * 0.055 * metallic * flake_mask;
		col += sun_tint * (spec_base * 0.40 + spec_coat * 1.50) * (0.85 + 0.42 * metallic) * (1.0 - dmg_mark * 0.74);
		col += vec3(0.92, 0.96, 1.0) * wet_glint * 0.16;
		col += mix(sun_tint, vec3(0.56, 0.82, 1.0), night_amt) * om2 * om * 0.26;
	} else if (code < 0.70) {
		col = braking ? vec3(2.6, 0.32, 0.14) : vec3(1.30, 0.035, 0.03) * (0.90 + 0.65 * night_amt);
		fog_scale = 0.34;
	} else if (code < 0.78) {
		if (obj_pos.z > 0.0) {
			col = reversing ? vec3(2.2, 2.1, 1.9) : vec3(0.24, 0.24, 0.28);
		} else {
			col = headlights ? vec3(2.6, 2.38, 1.82) : vec3(0.94, 0.92, 0.86);
		}
		fog_scale = 0.34;
	} else if (code < 0.86) {
		bool lit = signal_dir < 0 && blink_phase > 0.0;
		col = lit ? vec3(2.3, 0.96, 0.06) : vec3(0.28, 0.14, 0.03);
		fog_scale = 0.34;
	} else if (code < 0.92) {
		bool lit = signal_dir > 0 && blink_phase > 0.0;
		col = lit ? vec3(2.3, 0.96, 0.06) : vec3(0.28, 0.14, 0.03);
		fog_scale = 0.34;
	} else if (code < 0.96) {
		float active = step(0.0, obj_pos.x * beacon);
		vec3 base = obj_pos.x > 0.0 ? vec3(1.0, 0.04, 0.08) : vec3(0.06, 0.42, 1.0);
		col = mix(base * 0.18, base * 2.65, active);
		fog_scale = 0.30;
	} else {
		// Mirror-finished brushed alloy wheels, calipers, chrome grilles & exhaust tips
		vec3 amb = mix(vec3(0.46, 0.50, 0.58), vec3(0.26, 0.30, 0.40), night_amt);
		col = col * (amb + sun_tint * sun_dot * 0.86 + hemi * 0.28) + refl * (0.50 + 0.46 * fresnel);
		col += sun_tint * (spec_base * 0.42 + spec_coat * 1.05);
	}

	float fog_amt = 1.0 - exp(-max(view_dist - 12.0, 0.0) * fog_density * fog_scale);
	ALBEDO = aces(mix(col, fog_color * 0.92, clamp(fog_amt, 0.0, 1.0)) * 1.04);
}
