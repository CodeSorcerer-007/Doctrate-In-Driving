shader_type sky;
render_mode use_debanding;

uniform int biome = 0;
uniform float rain_amt = 0.0;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 v) {
	vec2 p = floor(v);
	vec2 r = fract(v);
	r = r * r * (3.0 - 2.0 * r);
	return mix(mix(hash(p), hash(p + vec2(1.0, 0.0)), r.x),
		mix(hash(p + vec2(0.0, 1.0)), hash(p + vec2(1.0, 1.0)), r.x), r.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.15;
		a *= 0.48;
	}
	return v;
}

void sky() {
	vec3 v = EYEDIR;
	vec3 horizon;
	vec3 mid_sky;
	vec3 zenith;
	vec3 sun_dir;
	vec3 sun_glow;
	vec3 cloud_col;
	float cloud_amt = 0.72;

	if (biome == 1) {
		horizon = vec3(0.84, 0.90, 0.97);
		mid_sky = vec3(0.32, 0.64, 0.94);
		zenith = vec3(0.09, 0.30, 0.68);
		sun_dir = normalize(vec3(-0.38, 0.48, -0.82));
		sun_glow = vec3(1.0, 0.94, 0.78);
		cloud_col = vec3(1.0, 0.99, 0.97);
		cloud_amt = 0.60;
	} else if (biome == 2) {
		horizon = vec3(0.14, 0.13, 0.27);
		mid_sky = vec3(0.038, 0.062, 0.165);
		zenith = vec3(0.012, 0.022, 0.072);
		sun_dir = normalize(vec3(-0.44, 0.28, -1.0));
		sun_glow = vec3(0.68, 0.79, 1.0);
		cloud_col = vec3(0.15, 0.18, 0.32);
		cloud_amt = 0.40;
	} else if (biome == 3) {
		horizon = vec3(1.0, 0.60, 0.36);
		mid_sky = vec3(0.66, 0.34, 0.44);
		zenith = vec3(0.16, 0.15, 0.36);
		sun_dir = normalize(vec3(-0.58, 0.14, -1.0));
		sun_glow = vec3(1.0, 0.54, 0.22);
		cloud_col = vec3(1.0, 0.72, 0.50);
		cloud_amt = 0.66;
	} else {
		horizon = vec3(1.0, 0.72, 0.52);
		mid_sky = vec3(0.42, 0.64, 0.85);
		zenith = vec3(0.08, 0.27, 0.56);
		sun_dir = normalize(vec3(-0.51, 0.175, -1.0));
		sun_glow = vec3(1.0, 0.68, 0.30);
		cloud_col = vec3(1.0, 0.86, 0.70);
		cloud_amt = 0.70;
	}

	// Overcast dramatic storm mood when Rain is enabled
	horizon = mix(horizon, vec3(0.28, 0.34, 0.42) * (biome == 2 ? 0.45 : 1.0), rain_amt * 0.65);
	mid_sky = mix(mid_sky, vec3(0.16, 0.21, 0.28) * (biome == 2 ? 0.45 : 1.0), rain_amt * 0.72);
	zenith = mix(zenith, vec3(0.09, 0.12, 0.18) * (biome == 2 ? 0.45 : 1.0), rain_amt * 0.78);
	cloud_amt = mix(cloud_amt, 0.96, rain_amt);

	float up = max(0.0, v.y);
	vec3 col = mix(horizon, mid_sky, smoothstep(0.0, 0.26, up));
	col = mix(col, zenith, smoothstep(0.22, 0.84, up));

	if (v.y > 0.01) {
		vec2 cuv = v.xz / max(0.08, v.y) * vec2(1.15, 2.8) + vec2(TIME * 0.005, TIME * 0.0015);
		float c = fbm(cuv);
		float c_mask = smoothstep(mix(0.48, 0.26, rain_amt), 0.82, c) * cloud_amt * smoothstep(0.01, 0.15, v.y);
		float c_lit = smoothstep(0.42, 0.75, c) * max(0.25, dot(v, sun_dir) * 0.6 + 0.5);
		vec3 cc = mix(cloud_col * 0.70, cloud_col * 1.12, c_lit);
		cc = mix(cc, vec3(0.18, 0.22, 0.28), rain_amt * 0.68);
		col = mix(col, cc, c_mask);
	}

	if (biome == 2 && rain_amt < 0.3 && v.y > 0.03) {
		vec2 suv = floor(vec2(atan(v.z, v.x) * 90.0, v.y * 130.0));
		float st = hash(suv);
		if (st > 0.992) {
			float twinkle = 0.65 + 0.35 * sin(TIME * 2.5 + st * 400.0);
			col += vec3(0.85, 0.92, 1.0) * twinkle * smoothstep(0.03, 0.25, v.y) * (st - 0.992) * 140.0 * (1.0 - rain_amt * 3.0);
		}
	}

	float d = distance(v, sun_dir);
	if (biome == 2) {
		col += vec3(0.28, 0.38, 0.65) * (0.045 / (d + 0.09)) * (1.0 - rain_amt * 0.65);
		col = mix(col, vec3(0.92, 0.95, 1.0), (1.0 - smoothstep(0.030, 0.034, d)) * (1.0 - rain_amt * 0.75));
		col += vec3(0.18, 0.07, 0.24) * exp(-abs(v.y) * 16.0);
	} else {
		col += sun_glow * (0.12 / (d + 0.10)) * (1.0 - rain_amt * 0.72);
		col = mix(col, vec3(1.0, 0.99, 0.90), (1.0 - smoothstep(0.038, 0.044, d)) * (1.0 - rain_amt * 0.85));
	}

	if (v.y < 0.0) {
		vec3 below = biome == 2 ? vec3(0.03, 0.04, 0.09) : (biome == 3 ? vec3(0.45, 0.26, 0.18) : vec3(0.10, 0.38, 0.54));
		col = mix(below, horizon * 0.92, exp(v.y * 11.0));
	}
	COLOR = col;
}
