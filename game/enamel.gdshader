shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 paint : source_color = vec3(0.07,0.53,1.0);
uniform bool braking;
uniform float beacon;
varying vec3 world_normal;
varying vec3 pos;

void vertex() {
	world_normal = mat3(MODEL_MATRIX) * NORMAL;
	pos = VERTEX;
}
void fragment() {
	vec3 n = normalize(world_normal);
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	n = faceforward(n,-eye,n);
	vec3 r = reflect(-eye,n);
	float edge = pow(1.0 - max(0.0,dot(n,eye)),3.0);
	vec3 col = COLOR.rgb;
	float code = COLOR.a;
	if (code < 0.6) {
		float glint = pow(max(0.0,dot(r,normalize(vec3(-0.51,0.165,-1.0)))),50.0);
		float sun = max(0.0,dot(n,normalize(vec3(-0.86,0.36,0.22))));
		vec3 light = mix(vec3(0.26,0.29,0.43),vec3(1.0,0.85,0.65),sun);
		float sky = smoothstep(-0.05,0.32,r.y);
		vec3 reflection = mix(vec3(0.09,0.11,0.16),vec3(0.51,0.70,0.9),sky);
		reflection += vec3(0.48,0.35,0.23) * exp(-abs(r.y-0.31)*7.0);
		if (code < 0.3) {
			col = vec3(0.018,0.048,0.085)+reflection*(0.16+0.40*edge+max(pos.y-1.15,0.0)*0.43);
			col += vec3(0.25,0.16,0.12)*max(0.0,-r.x)*sky;
		} else {
			col = paint*(light+sky*0.43+max(n.y,0.0)*0.2);
			col += reflection*(0.04+0.38*edge+0.12*sky);
			col *= smoothstep(-0.22,0.68,pos.y);
		}
		col += vec3(1.0,0.9,0.67)*glint;
	} else if (code < 0.74) {
		col = braking ? vec3(1.0,0.46,0.32) : vec3(1.0,0.035,0.03);
	} else if (code < 0.9) {
		col = mix(col,vec3(1.0),step(0.0,pos.x*beacon)*0.85);
	}
	float d = length(VERTEX);
	ALBEDO = mix(col,vec3(1.0,0.783,0.663),1.0-exp(-max(d-9.0,0.0)*0.006));
}
