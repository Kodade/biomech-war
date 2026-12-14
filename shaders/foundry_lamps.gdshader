shader_type spatial;
render_mode unshaded;
uniform float power = 1.0;
uniform sampler2D deposits : filter_linear_mipmap, repeat_enable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Streaked upper windows use the same batch as the switch indicators.
	vec3 color = COLOR.rgb * power;
	if (power < 1.0 && world.y > 6.7 && max(abs(world.x),abs(world.z)) > 26.8) {
		vec2 wall = vec2(world.x + world.z, world.y);
		float grime = texture(deposits, wall * vec2(0.52,0.19)).r;
		float trim = min(min(UV.x,1.0-UV.x),min(UV.y,1.0-UV.y));
		color *= (0.36 + 1.24*grime) * smoothstep(0.0,0.058,trim);
	}
	ALBEDO = color;
}
