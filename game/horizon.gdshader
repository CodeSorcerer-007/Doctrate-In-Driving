shader_type sky;
render_mode use_debanding;

// Pre-baked seamless cloud noise texture (zero stipple/aliasing + 4x faster on Adreno 615!)
uniform sampler2D clouds_tex : repeat_enable, filter_linear_mipmap;
uniform int biome = 0;
uniform float rain_amt = 0.0;
uniform float lightning = 0.0;
uniform float time_sec = 0.0;

vec3 aces(vec3 x) {
	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3(0.0), vec3(1.0));
}

void sky() {
	vec3 v = normalize(EYEDIR);
	vec3 horizon;
	vec3 mid_sky;
	vec3 zenith;
	vec3 sun_dir;
	vec3 sun_glow;
	vec3 cloud_lit;
	vec3 cloud_dark;
	float cloud_amt = 0.72;
	float sun_pow = 1.0;

	if (biome == 1) {
		// Metro Day — crisp Mediterranean cerulean sky
		horizon = vec3(0.68, 0.84, 1.0);
		mid_sky = vec3(0.16, 0.50, 0.96);
		zenith = vec3(0.04, 0.18, 0.62);
		sun_dir = normalize(vec3(-0.38, 0.50, -0.82));
		sun_glow = vec3(1.0, 0.95, 0.84);
		cloud_lit = vec3(1.16, 1.14, 1.12);
		cloud_dark = vec3(0.46, 0.58, 0.74);
		cloud_amt = 0.58;
	} else if (biome == 2) {
		// Night City — deep electric indigo twilight + neon horizon dome
		horizon = vec3(0.18, 0.10, 0.34);
		mid_sky = vec3(0.022, 0.045, 0.155);
		zenith = vec3(0.005, 0.010, 0.045);
		sun_dir = normalize(vec3(-0.44, 0.28, -1.0));
		sun_glow = vec3(0.62, 0.78, 1.0);
		cloud_lit = vec3(0.24, 0.26, 0.48);
		cloud_dark = vec3(0.035, 0.042, 0.10);
		cloud_amt = 0.42;
		sun_pow = 0.0;
	} else if (biome == 3) {
		// Canyon Dusk — dramatic fiery amber-violet dusk
		horizon = vec3(1.18, 0.46, 0.20);
		mid_sky = vec3(0.56, 0.20, 0.42);
		zenith = vec3(0.075, 0.085, 0.28);
		sun_dir = normalize(vec3(-0.58, 0.14, -1.0));
		sun_glow = vec3(1.38, 0.56, 0.16);
		cloud_lit = vec3(1.38, 0.70, 0.34);
		cloud_dark = vec3(0.24, 0.11, 0.22);
		cloud_amt = 0.70;
	} else {
		// Sunset Coast — rich Pacific coral-gold into royal cobalt
		horizon = vec3(1.18, 0.52, 0.24);
		mid_sky = vec3(0.28, 0.42, 0.82);
		zenith = vec3(0.035, 0.14, 0.46);
		sun_dir = normalize(vec3(-0.51, 0.175, -1.0));
		sun_glow = vec3(1.36, 0.68, 0.24);
		cloud_lit = vec3(1.34, 0.76, 0.42);
		cloud_dark = vec3(0.24, 0.22, 0.42);
		cloud_amt = 0.68;
	}

	float storm_scale = biome == 2 ? 0.38 : 0.86;
	horizon = mix(horizon, vec3(0.18, 0.24, 0.32) * storm_scale, rain_amt * 0.74);
	mid_sky = mix(mid_sky, vec3(0.09, 0.14, 0.22) * storm_scale, rain_amt * 0.78);
	zenith = mix(zenith, vec3(0.04, 0.065, 0.12) * storm_scale, rain_amt * 0.84);
	cloud_lit = mix(cloud_lit, vec3(0.28, 0.34, 0.42) * storm_scale, rain_amt * 0.82);
	cloud_dark = mix(cloud_dark, vec3(0.07, 0.10, 0.15) * storm_scale, rain_amt * 0.80);
	cloud_amt = mix(cloud_amt, 0.96, rain_amt);

	float up = max(0.0, v.y);
	float mu = max(0.0, dot(v, sun_dir));
	vec3 col = mix(horizon, mid_sky, smoothstep(0.0, 0.26, up));
	col = mix(col, zenith, smoothstep(0.20, 0.82, up));

	// Fast Mie forward sun glow
	float mu2 = mu * mu;
	float mu4 = mu2 * mu2;
	float mu16 = mu4 * mu4 * mu4 * mu4;
	float hbelt = max(0.0, 1.0 - abs(v.y) * 5.0);
	hbelt *= hbelt;
	col += sun_glow * (mu4 * 0.36 + mu16 * 0.56) * (0.28 + 0.48 * hbelt) * (1.0 - rain_amt * 0.78) * (biome == 2 ? 0.16 : 0.65);

	// Night city magenta/cyan horizon bounce
	if (biome == 2) {
		float dome = max(0.0, 1.0 - abs(v.y) * 6.5);
		dome *= dome;
		float az = 0.5 + 0.5 * sin(atan(v.x, v.z) * 2.0 + 0.8);
		col += mix(vec3(0.30, 0.07, 0.36), vec3(0.05, 0.28, 0.44), az) * dome * (0.70 - rain_amt * 0.20);
	}

	if (rain_amt > 0.25 && lightning > 0.01) {
		col += vec3(0.68, 0.82, 1.18) * lightning * smoothstep(0.02, 0.38, up) * 0.58;
	}

	// Smooth mipmapped cumulus + wispy cirrus (2 fast texture reads, ZERO speckling!)
	if (v.y > 0.008) {
		float tc = time_sec * 0.0055;
		vec2 cuv = v.xz / (up + 0.16) * vec2(0.11, 0.19) + vec2(tc, tc * 0.25);
		vec2 cs_samp = texture(clouds_tex, cuv).rg;
		float c_sun = texture(clouds_tex, cuv + sun_dir.xz * 0.035).r;

		float cirrus = smoothstep(0.62, 0.96, cs_samp.g) * smoothstep(0.08, 0.34, up) * (1.0 - rain_amt * 0.76);
		col = mix(col, cloud_lit * 0.88, cirrus * 0.18);

		float c_mask = smoothstep(mix(0.46, 0.22, rain_amt), 0.78, cs_samp.r) * cloud_amt * smoothstep(0.012, 0.15, up);
		float lit = clamp((cs_samp.r - c_sun) * 3.8 + 0.50 + mu * 0.40, 0.0, 1.0);
		vec3 cc = mix(cloud_dark, cloud_lit, smoothstep(0.18, 0.88, lit));
		float rim = (1.0 - smoothstep(0.48, 0.75, cs_samp.r)) * mu4 * mu2 * (1.0 - rain_amt * 0.82);
		cc += sun_glow * rim * 1.15 * (biome == 2 ? 0.14 : 0.78);
		col = mix(col, cc, c_mask * mix(0.88, 0.96, rain_amt));
	}

	if (sun_pow > 0.01) {
		float storm_vis = 1.0 - smoothstep(0.18, 0.72, rain_amt);
		float sun_disc = smoothstep(0.9991, 0.99955, mu);
		float sun_corona = smoothstep(0.985, 0.99955, mu);
		float sun_halo = smoothstep(0.945, 0.999, mu);
		col += sun_glow * (sun_halo * 0.26 + sun_corona * 0.62 + sun_disc * 3.2) * storm_vis;
	} else {
		float moon_vis = 1.0 - smoothstep(0.22, 0.76, rain_amt);
		float moon = smoothstep(0.9990, 0.99945, mu);
		float moon_glow = smoothstep(0.986, 0.9994, mu);
		col += vec3(0.86, 0.92, 1.0) * (moon_glow * 0.20 + moon * 1.45) * moon_vis;
		if (v.y > 0.07 && rain_amt < 0.7) {
			float band = max(0.0, 1.0 - abs(v.x * 0.7 + v.z * 0.4 - v.y * 0.5) * 2.6);
			band *= band;
			col += vec3(0.04, 0.06, 0.14) * band * smoothstep(0.07, 0.42, v.y) * (1.0 - rain_amt);
			vec2 s1 = floor(v.xz / (up + 0.18) * 72.0);
			float st = fract(sin(dot(s1, vec2(127.1, 311.7))) * 43758.5453);
			float tw = 0.74 + 0.26 * sin(time_sec * 3.0 + st * 90.0);
			col += vec3(0.94, 0.97, 1.0) * step(0.9945, st) * tw * smoothstep(0.08, 0.28, v.y) * (1.0 - rain_amt);
		}
	}

	if (v.y < 0.0) {
		vec3 below = mix(horizon * 0.46, vec3(0.02, 0.03, 0.06), biome == 2 ? 0.78 : 0.35);
		col = mix(horizon, below, smoothstep(0.0, -0.24, v.y));
	}

	COLOR = aces(col * 0.96);
}
