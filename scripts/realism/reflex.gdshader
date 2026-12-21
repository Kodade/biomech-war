shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// The lens mesh clips the coating and the opaque hood depth-tests the dot.
// SCREEN_UV follows the camera ray even while the rifle moves underneath it.
uniform vec4 tint : source_color;
uniform float radius;
uniform bool aiming;
varying vec2 pane;

void vertex() {
	pane = (VERTEX.xy - vec2(0.0, 0.082)) / 0.015;
}

void fragment() {
	float edge = smoothstep(0.28, 1.0, length(pane));
	float pixels = length((SCREEN_UV - vec2(0.5)) * VIEWPORT_SIZE) * 720.0 / VIEWPORT_SIZE.y;
	float point = aiming ? 1.0 - smoothstep(radius - 0.6, radius + 0.6, pixels) : 0.0;
	ALBEDO = mix(vec3(0.055, 0.34, 0.46), tint.rgb, point);
	ALPHA = mix(0.035 + 0.16 * edge, 1.0, point);
}
