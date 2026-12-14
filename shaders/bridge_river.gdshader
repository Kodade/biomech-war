shader_type spatial;

uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec2 wind = vec2(0.019, -0.063) * TIME;
	vec2 eddy = texture(weather, p * vec2(0.046, 0.23) + wind).rg;
	float crosswind = texture(weather, p * vec2(0.21, 0.07) - wind * 0.58).r;
	float tide = texture(weather, p * 0.013 + wind * 0.18).r;
	vec2 waves = vec2(eddy.r, crosswind) - 0.5;
	NORMAL_MAP = vec3(vec2(0.5) + waves * vec2(0.37, 0.26), 1.0);
	ALBEDO = vec3(0.026, 0.064, 0.095) * (tide + 0.21);
	METALLIC = 0.62;
	ROUGHNESS = 0.135 + 0.11 * crosswind;
	// Bands of broken light under the burning docks and the east floodlights.
	float shore = smoothstep(10.0, 46.0, abs(p.x));
	float broken = smoothstep(0.53, 0.76, eddy.r + waves.y * 0.42);
	vec3 fire = p.x < 0.0 ? vec3(1.3, 0.23, 0.045) : vec3(0.12, 0.41, 0.61);
	float band = abs(sin((p.y + 2.0 * waves.x) * 0.135 + 0.6));
	EMISSION = fire * shore * broken * pow(band, 7.0);
}
