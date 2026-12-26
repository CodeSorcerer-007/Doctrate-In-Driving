shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 paint : source_color = vec3(0.07, 0.53, 1.0);
uniform vec3 accent : source_color = vec3(0.76, 1.0, 0.29);
uniform vec3 rim_color : source_color = vec3(0.78, 0.82, 0.88);
uniform vec3 fog_color : source_color = vec3(1.0, 0.74, 0.56);
uniform vec3 sun_dir = vec3(-0.51, 0.24, -1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.86, 0.66);
uniform float fog_density = 0.0042;
uniform float night_amt = 0.0;
uniform float wetness = 0.0;
uniform float metallic = 0.72;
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

void vertex() {
	world_normal = mat3(MODEL_MATRIX) * NORMAL;
	obj_pos = VERTEX;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	n = faceforward(n, -eye, n);
	vec3 r = reflect(-eye, n);
	vec3 sdir = normalize(sun_dir);
	float ndv = clamp(dot(n, eye), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.0);
	float clearcoat = pow(1.0 - ndv, 4.8);
	float sun_dot = max(0.0, dot(n, sdir));
	float spec_pow = mix(48.0, 110.0, clamp(metallic + wetness * 0.25, 0.0, 1.0));
	float spec = pow(max(0.0, dot(r, sdir)), spec_pow);
	float sky_t = smoothstep(-0.08, 0.34, r.y);
	vec3 sky_low = mix(vec3(0.95, 0.68, 0.50), vec3(0.09, 0.14, 0.28), night_amt);
	vec3 sky_high = mix(vec3(0.36, 0.66, 0.94), vec3(0.04, 0.08, 0.18), night_amt);
	vec3 refl = mix(vec3(0.08, 0.09, 0.13), mix(sky_low, sky_high, sky_t), smoothstep(-0.20, 0.14, r.y));
	refl += sun_tint * exp(-abs(r.y - 0.18) * 9.0) * 0.44 * (1.0 - night_amt * 0.62);
	// Overhead city light-band reflection for crisp Forza-style paint ribbons!
	float band = smoothstep(0.55, 0.88, sin(r.x * 6.0 + r.z * 3.0)) * smoothstep(-0.05, 0.3, r.y);
	refl += mix(vec3(0.22, 0.20, 0.16), vec3(0.24, 0.38, 0.55), night_amt) * band * 0.26;

	vec3 col = COLOR.rgb;
	float code = COLOR.a;

	if (code < 0.22) {
		// Deep smoked automotive glass with subtle interior silhouette hint & crisp sky mirror.
		col = vec3(0.012, 0.028, 0.055) + refl * (0.30 + 0.60 * fresnel);
		col += sun_tint * spec * 1.15;
	} else if (code < 0.38) {
		// Matte rubber / tire / carbon trim / diffuser.
		vec3 amb = mix(vec3(0.26, 0.28, 0.34), vec3(0.11, 0.13, 0.19), night_amt);
		col = col * (amb + sun_tint * sun_dot * 0.55);
		col += refl * (0.04 + 0.06 * wetness) * fresnel;
	} else if (code < 0.58) {
		// Metallic clearcoat enamel with twin racing stripe, crisp bevel rim & damage scuffs.
		vec3 base = paint;
		if (stripe > 0.5 && obj_pos.y > 0.50 && abs(abs(obj_pos.x) - 0.16) < 0.085) {
			base = accent;
		}
		float end_mask = smoothstep(1.45, 2.28, abs(obj_pos.z));
		float scrape = fract(sin(dot(floor(vec2(obj_pos.z * 9.0, obj_pos.y * 55.0)), vec2(12.9898, 78.233))) * 43758.5453);
		float streak = fract(sin(dot(floor(vec2(obj_pos.x * 26.0, obj_pos.y * 62.0)), vec2(41.13, 19.77))) * 43758.5453);
		float dmg_mark = damage * end_mask * smoothstep(0.68, 0.92, scrape * 0.6 + streak * 0.4);
		base = mix(base, vec3(0.14, 0.13, 0.14), dmg_mark * 0.65);
		// Subtle metallic flake shimmer on close-up camera
		float flake = fract(sin(dot(floor(obj_pos * 180.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		vec3 amb = mix(vec3(0.30, 0.34, 0.46), vec3(0.14, 0.18, 0.30), night_amt);
		vec3 diffuse = base * (amb + sun_tint * sun_dot * 0.88 + max(n.y, 0.0) * 0.22);
		float refl_w = mix(0.22, 0.52, clamp(metallic + wetness * 0.2, 0.0, 1.0)) * (1.0 - dmg_mark * 0.72);
		col = diffuse + refl * (refl_w * fresnel + 0.16 * sky_t + 0.12 * clearcoat);
		col += base * (flake - 0.5) * 0.045 * metallic;
		col *= smoothstep(-0.18, 0.44, obj_pos.y);
		col += sun_tint * spec * (0.72 + 0.65 * metallic) * (1.0 - dmg_mark * 0.7);
	} else if (code < 0.70) {
		// LED Taillights & bright Brake bars.
		col = braking ? vec3(1.55, 0.32, 0.20) : vec3(1.0, 0.04, 0.04) * (0.88 + 0.48 * night_amt);
	} else if (code < 0.78) {
		// Headlights / DRL blades / reverse lamps.
		if (obj_pos.z > 0.0) {
			col = reversing ? vec3(1.4, 1.4, 1.3) : vec3(0.28, 0.28, 0.30);
		} else {
			col = headlights ? vec3(1.55, 1.48, 1.18) : vec3(0.88, 0.85, 0.78);
		}
	} else if (code < 0.86) {
		bool lit = signal_dir < 0 && blink_phase > 0.0;
		col = lit ? vec3(1.5, 0.76, 0.06) : vec3(0.32, 0.17, 0.04);
	} else if (code < 0.92) {
		bool lit = signal_dir > 0 && blink_phase > 0.0;
		col = lit ? vec3(1.5, 0.76, 0.06) : vec3(0.32, 0.17, 0.04);
	} else if (code < 0.96) {
		float active = step(0.0, obj_pos.x * beacon);
		vec3 base = obj_pos.x > 0.0 ? vec3(1.0, 0.05, 0.08) : vec3(0.06, 0.38, 1.0);
		col = mix(base * 0.20, base * 1.65, active);
	} else {
		// Metallic chrome / brushed alloy / painted cargo panels.
		vec3 amb = mix(vec3(0.36, 0.38, 0.45), vec3(0.18, 0.22, 0.30), night_amt);
		col = col * (amb + sun_tint * sun_dot * 0.78) + refl * (0.30 + 0.38 * fresnel);
		col += sun_tint * spec * 0.65;
	}

	float d = length(VERTEX);
	float fog_amt = 1.0 - exp(-max(d - 12.0, 0.0) * fog_density);
	if (code >= 0.58 && code < 0.96) {
		fog_amt *= 0.40;
	}
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(1.5)), fog_color, clamp(fog_amt, 0.0, 1.0));
}
