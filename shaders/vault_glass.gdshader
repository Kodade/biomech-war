shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D deposits : filter_linear_mipmap, repeat_enable;
uniform vec3 liquid : source_color;
varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = vec2(UV.x * 2.0, pos.y * 0.45);
	float mineral = texture(deposits, uv).r;
	float streak = texture(deposits, uv * vec2(4.6, 0.28)).r;
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.8);
	float ice = smoothstep(0.75, 1.44, abs(pos.y - 1.88) + mineral * 0.47 + streak * 0.24);
	// Narrow travelling bubbles and a wavering meniscus along the top of the fluid.
	float waterline = 3.02 + 0.017 * sin(uv.x * 18.85 + TIME * 1.7);
	float band = 1.0 - smoothstep(0.003, 0.018, abs(pos.y - waterline));
	vec2 stream = uv * vec2(25.0, 8.0);
	float seed = fract(sin(floor(stream.x) * 37.9) * 1432.71);
	stream.y -= TIME * (0.25 + 0.6 * seed) + seed * 9.0;
	vec2 cell = fract(stream) - vec2(0.5, 0.5);
	float air = (1.0 - smoothstep(0.022, 0.067, length(cell * vec2(1.0, 2.1)))) * step(0.64, seed);
	air *= step(pos.y, waterline);
	ALBEDO = 0.47 * mix(liquid, vec3(0.86, 0.94, 0.98), ice * 0.82);
	ROUGHNESS = 0.18 + 0.38 * ice + mineral * 0.11;
	METALLIC = 0.16;
	EMISSION = liquid * (0.18 + edge + 0.35 * ice + 1.6 * band + air * 1.9);
	ALPHA = clamp(0.14 + 0.44 * edge + 0.36 * ice + 0.15 * streak + band + air, 0.0, 0.92);
}
