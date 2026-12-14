shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D scale_map : repeat_enable, filter_linear_mipmap;
uniform bool cooling = false;
uniform bool stream = false;

void vertex() {
	if (stream) {
		float t = TIME*8.0 + VERTEX.y*6.0;
		VERTEX.xz *= 1.0+0.062*sin(t)+0.075*sin(t*2.1);
		VERTEX.x += sin(t*0.42)*0.012;
	}
}

void fragment() {
	vec2 pos = UV-0.5;
	float r = length(pos);
	vec2 flow = UV*vec2(2.4,0.95)+vec2(0.0,-TIME*1.6);
	if (!stream) {
		flow = pos*(1.96+0.08*sin(24.0*r-TIME*2.6)) + vec2(0.029,-0.051)*TIME;
	}
	float grain = texture(scale_map,flow).r;
	float scum = texture(scale_map,flow*2.8+vec2(TIME*0.08,0.0)).r;
	float heat = smoothstep(0.12,0.67,grain*0.77+scum*0.46);
	heat = stream ? 0.53+heat*0.47 : clamp(heat + 0.52 - 1.75*r,0.0,1.0);
	if (cooling) { heat *= 0.62; }
	vec3 color = mix(vec3(0.19,0.018,0.004),vec3(3.7,0.24,0.012),smoothstep(0.04,0.48,heat));
	ALBEDO = mix(color,vec3(6.7,2.05,0.21),smoothstep(0.42,0.95,heat));
}
