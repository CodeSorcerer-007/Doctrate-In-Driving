shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool curve = true;
varying vec3 wp;
varying float mist;

void vertex() {
	if (curve) {
		float a = -VERTEX.z * 0.009817477;
		VERTEX.x += 12.0*sin(a)-6.0*sin(2.0*a);
	}
	wp = VERTEX;
	float d = length(CAMERA_POSITION_WORLD - wp);
	mist = 1.0 - exp(-d*0.004);
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (COLOR.a < 0.2) {
		vec2 p = wp.xz;
		float grit = texture(grain,p*0.13).r + texture(grain,p*0.75).r*0.6;
		float patchiness = texture(grain,p*0.005).r;
		float u = p.x - 12.0*sin(-p.y*0.009817477)+6.0*sin(-p.y*0.019634954);
		float tire = smoothstep(0.14,0.44,abs(abs(mod(u+1.9,3.8)-1.9)-0.91));
		float sheen = pow(max(0.0,dot(normalize(wp-CAMERA_POSITION_WORLD),normalize(vec3(-0.51,0.0,-1.0)))),8.0);
		col += vec3((grit-0.8)*0.14 + (patchiness-0.5)*0.048 + 0.033*tire);
		col += vec3(0.27,0.15,0.072)*sheen*(0.7+grit);
		col *= 1.0-0.27*smoothstep(5.6,7.2,abs(u));
	} else if (COLOR.a < 0.45) {
		col += (texture(grain,wp.xz*0.13).r-0.5)*0.10;
	} else if (COLOR.a < 0.7) {
		vec3 view_dir = normalize(wp-CAMERA_POSITION_WORLD);
		vec2 pane = floor(vec2(wp.z/2.08,wp.y/3.3));
		float blinds = texture(grain,pane/256.0).r;
		float warm = smoothstep(0.03,0.45,view_dir.y);
		col *= 0.77 + 0.4*blinds;
		col += mix(vec3(0.24,0.11,0.04),vec3(0.0,0.17,0.26),warm);
		if (blinds > 0.83) col = vec3(0.92,0.72,0.49);
	}
	ALBEDO = mix(col,vec3(1.0,0.783,0.663),mist);
}
