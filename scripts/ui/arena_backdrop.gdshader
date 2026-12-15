shader_type canvas_item;
render_mode unshaded;

// Keep the photographed arena visible through the centre of the menu.
// The side fades protect the lettering even in the Foundry.
void fragment() {
	vec2 p = UV;
	vec3 scene = texture(TEXTURE, p).rgb;
	vec3 night = vec3(0.019, 0.032, 0.056);
	float edge = smoothstep(0.0, 0.46, p.x) * (1.0 - smoothstep(0.55, 0.99, p.x));
	float mask = (0.12 + 0.82 * edge) * smoothstep(-0.07, 0.31, p.y);
	mask *= 1.0 - smoothstep(0.58, 1.0, p.y);
	vec3 color = mix(night, scene, mask);
	// Ground the turntable in a soft pool of light.
	vec2 deck = (p - vec2(0.477, 0.78)) * vec2(5.4, 16.0);
	color += vec3(0.11, 0.16, 0.21) * exp(-dot(deck,deck));
	color *= 1.0 - 0.9 * exp(-dot(deck * vec2(2.0, 3.0), deck * vec2(2.0, 3.0)));
	COLOR = vec4(color, 1.0);
}
