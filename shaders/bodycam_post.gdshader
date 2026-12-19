shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;

uniform float grain_strength : hint_range(0.0, 1.0) = 1.0;
uniform float fringe_strength : hint_range(0.0, 1.0) = 1.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	float radius = dot(p, p);
	// Keep the optical center fixed and the outermost samples within the frame.
	vec2 uv = 0.5 + p * (0.465 + 0.017 * radius);
	vec2 fringe = SCREEN_PIXEL_SIZE * p * radius * 0.65 * fringe_strength;
	vec3 rgb = vec3(texture(frame, uv + fringe).r, texture(frame, uv).g,
		texture(frame, uv - fringe).b);
	float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	rgb = mix(vec3(luma), rgb, 0.72) * vec3(0.98, 1.02, 1.045);
	// Increase midtone separation without crushing the darkest silhouettes.
	float contrast = smoothstep(0.02, 0.24, luma) * (1.0 - smoothstep(0.6, 1.0, luma));
	rgb += (rgb - 0.30) * 0.15 * contrast;
	rgb *= 1.0 - 0.25 * vignette_strength * smoothstep(0.38, 1.95, radius);
	vec2 pixel = floor(FRAGCOORD.xy) + floor(TIME * 30.0);
	float grain = fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.00584))));
	rgb += grain_strength * ((grain - 0.5) * 0.024 + sin(FRAGCOORD.y * 3.14159) * 0.004);
	COLOR = vec4(rgb, 1.0);
}
