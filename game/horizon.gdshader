shader_type sky;
render_mode use_debanding;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx)*0.1031);
	p3 += dot(p3, p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}

float noise(vec2 v) {
	vec2 p = floor(v);
	vec2 r = fract(v);
	r = r*r*(3.0-2.0*r);
	return mix(mix(hash(p),hash(p+vec2(1,0)),r.x),
		mix(hash(p+vec2(0,1)),hash(p+vec2(1,1)),r.x),r.y);
}

void sky() {
	vec3 v = EYEDIR;
	vec3 sun = normalize(vec3(-0.51,0.165,-1.0));
	float d = distance(v,sun);
	vec3 horizon = vec3(1.0,0.745,0.566);
	vec3 blue = mix(vec3(0.35,0.696,0.842),vec3(0.073,0.306,0.57),smoothstep(0.3,0.92,v.y));
	vec3 col = mix(horizon,blue,smoothstep(0.0,0.39,v.y));
	vec2 uv = v.xz / max(0.045,v.y) * vec2(1.4,4.5);
	float wisps = noise(uv)*0.52 + noise(uv*2.4)*0.33 + noise(uv*5.3)*0.15;
	col = mix(col,vec3(1.0,0.86,0.72),smoothstep(0.53,0.8,wisps)*0.68*smoothstep(0.02,0.2,v.y));
	col += vec3(1.0,0.65,0.28)*(0.10/(d+0.11));
	col = mix(col,vec3(1.0,0.998,0.925),1.0-smoothstep(0.040,0.043,d));
	if (v.y < 0.0) {
		vec2 w = v.xz/max(0.002,-v.y);
		float ripples = noise(w*vec2(12.0,83.0));
		col = mix(vec3(0.10,0.41,0.55),vec3(0.93,0.71,0.58),exp(v.y*13.0));
		col += 0.13*ripples + vec3(1.0,0.78,0.40)*smoothstep(0.2,0.9,ripples)*exp(-abs(v.x+0.45)*9.0);
	}
	COLOR = col;
}
