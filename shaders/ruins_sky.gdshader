shader_type sky;

uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;

// A break in a low storm ceiling. Project onto the cloud plane instead of
// wrapping longitude so there is no seam over the south loading dock.
void sky() {
	vec3 ray = EYEDIR;
	vec3 lunar = normalize(vec3(-0.21, 0.475, -1.0));
	float d = distance(ray, lunar);
	vec2 uv = ray.xz / (max(ray.y, 0.0) + 0.16);
	float depth = texture(cloud, uv * vec2(0.28,0.39)).r;
	depth = depth * 0.68 + texture(cloud, uv * 0.86 + 0.16).r * 0.32;
	float clouds = smoothstep(0.26,0.73,depth);
	vec3 horizon = mix(vec3(0.25,0.34,0.45),vec3(0.62,0.245,0.11),
		pow(max(dot(ray.xz,vec2(0.86,-0.51)),0.0),8.0));
	vec3 storm = mix(horizon, vec3(0.024,0.054,0.115), smoothstep(0.0,0.62,ray.y));
	vec3 silver = vec3(0.69,0.86,1.0);
	storm *= 1.12 - 0.81 * clouds;
	storm += silver * (0.034/(0.026+d*d)) * (1.0-clouds*0.94);
	storm += silver * (1.0 - smoothstep(0.036,0.038,d)) * (7.0-5.5*clouds);
	COLOR = storm;
}
