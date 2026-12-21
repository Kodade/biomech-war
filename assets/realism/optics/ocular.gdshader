shader_type spatial;
render_mode unshaded;

// The eye sees a crescent of the inner tube until it reaches the exit pupil.
varying vec3 eye;

void vertex() {
	eye = normalize((inverse(MODELVIEW_MATRIX) * vec4(0.,0.,0.,1.)).xyz);
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	if (length(p) > 1.) { discard; }
	float shadow = smoothstep(.62, .98, length(p + eye.xy * 1.45));
	float glint = pow(max(0., 1. - length((p - vec2(-.38,.42)) * vec2(.75,2.1))), 5.);
	vec3 coat = mix(vec3(.012,.06,.085),vec3(.08,.16,.21), UV.y);
	ALBEDO = mix(coat, vec3(.002,.004,.009), shadow) + vec3(.18,.35,.4)*glint;
}
