shader_type spatial;
render_mode cull_back, world_vertex_coords, diffuse_burley, specular_schlick_ggx;

// Doctrate Driving v5.0 — True Physically Based Wet/Dry Urban Road & Sidewalk Shader
// Uses real scanned CC0 Asphalt033 (1024px) & Concrete048/PavingStones152 (512px) PBR maps!
// Receives real DirectionalLight3D PCF shadows, HDRI sky IBL, ReflectionProbe & HDR Bloom!

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_orm : filter_linear_mipmap, repeat_enable;
uniform sampler2D walk_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D walk_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D puddle_mask : filter_linear_mipmap, repeat_enable;

uniform float grid_pitch = 140.0;
uniform float road_half = 10.0;
uniform float wetness = 0.14;
uniform float rain_amt = 0.0;
uniform float night_amt = 0.0;
uniform float canyon_amt = 0.0;
uniform float time_sec = 0.0;
uniform float fast_mode = 0.0;

// Car-relative dynamic optical cues (wet reflection sheen + crisp headlight beam fill)
uniform float player_x = 0.0;
uniform float player_z = 0.0;
uniform float player_fwd_x = 0.0;
uniform float player_fwd_z = -1.0;
uniform float headlights_on = 0.0;
uniform float player_braking = 0.0;
uniform vec3 underglow_col : source_color = vec3(0.0);
uniform float underglow_on = 0.0;

varying vec3 wp;
varying vec3 wn;
varying float cam_dist;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	cam_dist = length(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	vec2 p = wp.xz;
	float half_g = grid_pitch * 0.5;
	float gx = mod(wp.x + half_g, grid_pitch) - half_g;
	float gz = mod(wp.z + half_g, grid_pitch) - half_g;
	float agx = abs(gx);
	float agz = abs(gz);
	float wet = clamp(wetness + rain_amt * 0.86, 0.0, 0.96);

	bool is_road = (agx < road_half + 0.02) || (agz < road_half + 0.02);

	if (is_road) {
		// Real scanned CC0 granular asphalt (sampled at true world-meter scale ~4.5m repeat!)
		vec2 uv_a = p * 0.22;
		vec3 alb = texture(asphalt_albedo, uv_a).rgb;
		vec3 nrm = texture(asphalt_normal, uv_a).rgb;
		vec3 orm = texture(asphalt_orm, uv_a).rgb;
		float macro = 0.5;
		if (fast_mode < 0.5 || cam_dist < 42.0) {
			macro = texture(puddle_mask, p * 0.035).r;
		}

		// Subtle macro variation breaks tiling across long 140m avenues
		alb *= 0.86 + 0.24 * macro;
		// Deep cool-slate asphalt calibration counters warm sunset/canyon HDR bounce
		alb *= mix(vec3(0.38, 0.40, 0.44), vec3(0.24, 0.27, 0.32), canyon_amt);

		// Dr. Driving 140m lane markings (anti-aliased crisp thermoplastics!)
		float in_ns = step(road_half + 0.2, agz) * step(agx, road_half);
		float in_ew = step(road_half + 0.2, agx) * step(agz, road_half);
		float aa = max(0.022, fwidth(gx) * 1.15);

		// Center double yellow lines flanking the 0.44m median (±0.34m)
		float yel_ns = in_ns * (1.0 - smoothstep(0.045, 0.045 + aa, abs(agx - 0.36)));
		float yel_ew = in_ew * (1.0 - smoothstep(0.045, 0.045 + aa, abs(agz - 0.36)));
		float yellow_m = max(yel_ns, yel_ew);

		// Dashed 3-lane dividers (±3.2m & ±6.4m) with 3.0m paint / 3.8m gap
		float dash_z = step(mod(agz, 6.8), 3.0) * step(13.8, agz);
		float dash_x = step(mod(agx, 6.8), 3.0) * step(13.8, agx);
		float w_ns = in_ns * dash_z * (1.0 - smoothstep(0.055, 0.055 + aa, min(abs(agx - 3.2), abs(agx - 6.4))));
		float w_ew = in_ew * dash_x * (1.0 - smoothstep(0.055, 0.055 + aa, min(abs(agz - 3.2), abs(agz - 6.4))));

		// Stop bars (at ±13.6m) & zebra crosswalks (±10.2..±12.8m)
		float stop_ns = in_ns * (1.0 - smoothstep(0.20, 0.20 + aa, abs(agz - 13.6))) * step(0.4, agx) * step(agx, road_half - 0.2);
		float stop_ew = in_ew * (1.0 - smoothstep(0.20, 0.20 + aa, abs(agx - 13.6))) * step(0.4, agz) * step(agz, road_half - 0.2);
		float zebra_ns = step(10.0, agz) * step(agz, 12.6) * step(agx, road_half - 0.4) * step(mod(agx + 0.32, 1.24), 0.60);
		float zebra_ew = step(10.0, agx) * step(agx, 12.6) * step(agz, road_half - 0.4) * step(mod(agz + 0.32, 1.24), 0.60);
		float white_m = clamp(max(max(w_ns, w_ew), max(max(stop_ns, stop_ew), max(zebra_ns, zebra_ew))), 0.0, 1.0);

		// Worn weathered road paint blends naturally with asphalt aggregate
		float wear = 0.78 + 0.22 * orm.r;
		alb = mix(alb, vec3(0.84, 0.83, 0.79) * wear, white_m * 0.90);
		alb = mix(alb, vec3(0.86, 0.56, 0.08) * wear, yellow_m * 0.92);

		// Curb gutter AO & median shadow seating (grounds curbs physically into asphalt!)
		float curb_ao = max(in_ns * smoothstep(road_half - 1.3, road_half, agx), in_ew * smoothstep(road_half - 1.3, road_half, agz));
		float med_ao = max(in_ns * smoothstep(0.95, 0.22, agx), in_ew * smoothstep(0.95, 0.22, agz));
		alb *= (1.0 - curb_ao * 0.34 - med_ao * 0.24);

		// Subtle dual-tire track polish along each lane center (±1.6, ±4.8, ±8.0)
		float lane_u = mix(agz, agx, step(road_half, agz));
		float td = min(abs(lane_u - 1.6), min(abs(lane_u - 4.8), abs(lane_u - 8.0)));
		float rut = (1.0 - smoothstep(0.18, 0.75, abs(td - 0.68))) * max(in_ns, in_ew);

		// Physical standing water puddles (rain lowers roughness to mirror 0.05 & darkens porous asphalt!)
		float wet_gate = smoothstep(0.16, 0.38, wet);
		float puddle = 0.0;
		float damp = 0.0;
		if (wet_gate > 0.01) {
			float pud_raw = texture(puddle_mask, p * 0.055 + vec2(0.17, 0.41)).r * 0.72 + macro * 0.28;
			puddle = smoothstep(0.58 - wet * 0.20, 0.76 - wet * 0.16, pud_raw) * wet_gate;
			damp = smoothstep(0.40 - wet * 0.18, 0.66 - wet * 0.14, pud_raw) * wet_gate;
		}
		alb *= 1.0 - damp * 0.34 - puddle * 0.26;

		float base_rough = clamp(orm.g * 1.08 - rut * 0.10, 0.56, 0.96);
		base_rough = mix(base_rough, 0.42, max(white_m, yellow_m) * 0.55);
		float final_rough = mix(base_rough, 0.24, damp * 0.72);
		final_rough = mix(final_rough, 0.05, puddle);

		// Rain flattens normal bump inside puddles & adds dynamic ripple ring normals
		vec3 flat_n = vec3(0.5, 0.5, 1.0);
		vec3 final_n = mix(nrm, flat_n, puddle * 0.92);
		if (rain_amt > 0.12 && puddle > 0.18 && cam_dist < (fast_mode > 0.5 ? 28.0 : 48.0)) {
			vec2 rc = floor(p * 1.25);
			vec2 rf = fract(p * 1.25) - 0.5;
			float rr = fract(sin(dot(rc, vec2(127.1, 311.7))) * 43758.5453);
			float age = fract(time_sec * 1.45 + rr * 7.3);
			vec2 d_off = rf - (vec2(fract(rr * 13.7), fract(rr * 29.1)) - 0.5) * 0.46;
			float dl = length(d_off);
			float ring = smoothstep(0.032, 0.005, abs(dl - age * 0.30)) * (1.0 - age) * (1.0 - age) * step(0.38, rr);
			vec2 r_dir = dl > 0.001 ? (d_off / dl) : vec2(0.0);
			final_n.xy += r_dir * ring * puddle * rain_amt * 0.18;
		}

		// Emissive subtle car cues (wet brake-light streak + headlight fill + underglow)
		vec3 em = vec3(0.0);
		vec2 dp = p - vec2(player_x, player_z);
		float fwd = dp.x * player_fwd_x + dp.y * player_fwd_z;
		float side = dp.x * (-player_fwd_z) + dp.y * player_fwd_x;
		float hl_vis = headlights_on * clamp(night_amt * 0.90 + rain_amt * 0.40 + 0.04, 0.0, 1.0);
		if (hl_vis > 0.02) {
			float ef = smoothstep(2.2, 5.4, fwd) * smoothstep(46.0, 12.0, fwd);
			float inv_s = 1.0 / (0.68 + max(fwd, 0.0) * 0.14);
			float qL = max(0.0, 1.0 - abs(side + 0.72) * inv_s);
			float qR = max(0.0, 1.0 - abs(side - 0.72) * inv_s);
			em += vec3(1.0, 0.92, 0.74) * (qL * qL + qR * qR) * ef * hl_vis * (0.06 + 0.10 * night_amt + 0.04 * puddle);
		}
		float eb = smoothstep(-1.5, -2.5, fwd) * smoothstep(mix(-4.2, -7.0, player_braking), -2.4, fwd);
		if (eb > 0.002) {
			float rxL = (side + 0.62) * 1.45;
			float rxR = (side - 0.62) * 1.45;
			float tg = exp(-rxL * rxL * 3.0) + exp(-rxR * rxR * 3.0);
			em += vec3(1.0, 0.06, 0.02) * tg * eb * mix(0.08 + 0.16 * puddle, 0.55 + 0.65 * puddle, player_braking);
		}
		if (underglow_on > 0.01) {
			float sill = smoothstep(0.75, 1.04, abs(side)) * smoothstep(1.70, 1.06, abs(side)) * smoothstep(1.90, 1.05, abs(fwd));
			em += underglow_col * sill * underglow_on * (0.25 + 0.55 * max(night_amt, rain_amt * 0.3));
		}

		// Warm streetlamp puddle pools at night (real emissive light bounce matching curved LED luminaires!)
		if (night_amt > 0.05 || rain_amt > 0.25) {
			float dxl = agx - (road_half - 1.0);
			float dzl = agz - (road_half - 1.0);
			float dsq = min(
				min(dxl * dxl + (agz - 26.0) * (agz - 26.0), dxl * dxl + (agz - 52.0) * (agz - 52.0)),
				min((agx - 26.0) * (agx - 26.0) + dzl * dzl, (agx - 52.0) * (agx - 52.0) + dzl * dzl)
			);
			float lt = max(0.0, 1.0 - dsq / 196.0);
			float jp = max(0.0, 1.0 - (gx * gx + gz * gz) / 361.0);
			em += vec3(1.0, 0.78, 0.48) * (lt * lt + jp * jp * 0.45) * (0.14 * night_amt + 0.06 * rain_amt) * (0.7 + 0.8 * puddle);
		}

		ALBEDO = alb;
		NORMAL_MAP = final_n;
		NORMAL_MAP_DEPTH = mix(0.88, 0.22, puddle);
		ROUGHNESS = final_rough;
		METALLIC = 0.0;
		SPECULAR = mix(0.20, 0.72, wet * 0.52 + puddle * 0.48);
		AO = mix(0.75, 1.0, orm.r);
		EMISSION = em;
	} else {
		// Concrete urban sidewalk (or subtle warm stone sidewalk in Canyon Dusk!)
		vec2 uv_w = p * 0.32;
		vec3 wa = texture(walk_albedo, uv_w).rgb;
		vec3 wn_t = texture(walk_normal, uv_w).rgb;
		wa = mix(wa * 0.60, wa * vec3(0.84, 0.64, 0.48), canyon_amt * 0.72);
		wa *= mix(1.0, 0.42, night_amt);
		wa *= 1.0 - wet * 0.24;
		ALBEDO = wa;
		NORMAL_MAP = wn_t;
		NORMAL_MAP_DEPTH = 0.75;
		ROUGHNESS = mix(0.86, 0.48, wet);
		METALLIC = 0.0;
		SPECULAR = 0.24;
		AO = 1.0;
		EMISSION = vec3(0.0);
	}
}
