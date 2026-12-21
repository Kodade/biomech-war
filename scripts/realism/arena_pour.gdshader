shader_type spatial;
render_mode unshaded, cull_disabled;

// Restrict heat shimmer to the existing west stream. Distort the molten
// surface itself, never the scene behind the stream or a smoke volume.
uniform sampler2D scale_map : repeat_enable, filter_linear_mipmap;

void vertex() {
	float t = TIME * 8.0 + VERTEX.y * 6.0;
	VERTEX.xz *= 1.0 + 0.062 * sin(t) + 0.075 * sin(t * 2.1);
	VERTEX.x += sin(t * 0.42) * 0.012;
}

void fragment() {
	vec2 flow = UV * vec2(2.4, 0.95) + vec2(0.0, -TIME * 1.6);
	float grain = texture(scale_map, flow).r;
	float ripple = sin(UV.y * 49.0 + TIME * 6.5 + grain * 4.0);
	flow.x += ripple * 0.045;
	float crust = texture(scale_map, flow * 2.8 + vec2(TIME * 0.08, 0.0)).r;
	float core = smoothstep(0.22, 0.8, grain * 0.77 + crust * 0.46);
	ALBEDO = mix(vec3(3.7, 0.24, 0.012), vec3(6.7, 2.05, 0.21), core);
}
