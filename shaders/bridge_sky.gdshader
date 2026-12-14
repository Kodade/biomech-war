shader_type sky;

uniform sampler2D weather : repeat_enable, filter_linear_mipmap;

// Low moon at the south anchorage. The western cloud bank picks up the fires.
void sky() {
	vec3 dir = EYEDIR;
	float h = max(dir.y, 0.0);
	vec2 uv = dir.xz / (h + 0.14) * vec2(0.15, 0.26);
	float cirrus = texture(weather, uv * 0.65).r;
	float detail = texture(weather, uv * 1.84 + 0.45).r;
	float depth = smoothstep(0.29, 0.68, cirrus * 0.72 + detail * 0.28);
	float west = pow(max(0.0, dot(dir, normalize(vec3(-1.0, 0.04, -0.28)))), 4.0);
	vec3 horizon = mix(vec3(0.22, 0.32, 0.53), vec3(1.35, 0.315, 0.09), west);
	vec3 sky = mix(horizon, vec3(0.022, 0.035, 0.10), smoothstep(0.0, 0.51, h));
	float d = distance(dir, normalize(vec3(0.15, 0.245, -1.0)));
	sky *= 1.07 - 0.82 * depth;
	sky += vec3(0.59, 0.8, 1.0) * (0.038 / (d*d + 0.014)) * (1.0 - depth * 0.94);
	sky += vec3(1.0, 0.94, 0.81) * (1.0 - smoothstep(0.034, 0.037, d)) * (8.0 - 6.9 * depth);
	COLOR = sky;
}
