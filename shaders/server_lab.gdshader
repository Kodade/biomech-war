shader_type spatial;

// World projection keeps the scan scale independent of the size of each part.
uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bounce : filter_linear, repeat_disable;
uniform sampler2D patina : source_color, filter_linear_mipmap, repeat_enable;
uniform int surface; // 0 structural steel, 1 floor, 2 plaster, 3 cabinet mesh
varying vec3 world;
varying vec3 axis;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = abs(MODEL_NORMAL_MATRIX * NORMAL);
}

// Four slices in a single linear atlas. Stay half a texel inside each slice.
vec3 indirect(vec3 p) {
	vec2 st = clamp((p.xz - vec2(-18.0, 9.0)) / vec2(36.0, 15.0),
		vec2(0.007, 0.017), vec2(0.993, 0.983));
	float h = clamp((p.y - 0.15) / 1.4, 0.0, 3.0);
	st.y = (st.y + floor(h)) * 0.25;
	vec3 a = texture(bounce, st).rgb;
	vec3 b = texture(bounce, st + vec2(0.0, 0.25)).rgb;
	vec3 v = mix(a, b, fract(h));
	return v * v;
}

void fragment() {
	vec2 plane = axis.y > max(axis.x, axis.z) ? world.xz :
		vec2(axis.x > axis.z ? world.z : world.x, -world.y);
	vec2 st = plane / (surface == 1 ? 2.9 : 2.1);
	vec3 grain = texture(base_map, st).rgb;
	float rough = texture(rough_map, st).r;
	vec3 bump = texture(bump_map, st).rgb;
	float dirt = texture(rough_map, plane * 0.135 + vec2(0.31, 0.0)).r;
	vec3 tint = COLOR.rgb;
	float gloss = 0.0;
	if (surface == 1) {
		// Coolant follows the low spot from N-04 across to the trench drain.
		vec2 offset = world.xz - vec2(-2.8, 17.35);
		float dist = length(offset * vec2(0.26, 0.55));
		float pool = 0.88 - dist + 1.6 * (dirt - 0.72) + 1.3 * (grain.r - 0.21);
		gloss = smoothstep(0.10, 0.23, pool);
		vec2 seam = abs(fract((plane + 0.012 * bump.rg) / 2.4 + 0.5) - 0.5);
		float joint = smoothstep(0.001, 0.0035, min(seam.x, seam.y));
		float edge = abs(abs(world.x) - 1.57);
		float stripe = (1.0 - smoothstep(0.027, 0.032, edge)) * smoothstep(0.065, 0.21, grain.r);
		// Short worn hazard bars and a splash spreading from the leaking coupling.
		float chevron = abs(fract((world.z + 0.68 * abs(world.x)) * 2.4) - 0.5);
		float apron = smoothstep(1.31, 1.33, abs(world.x)) * (1.0 - smoothstep(1.52, 1.54, abs(world.x)));
		float mark = apron * (1.0 - smoothstep(0.21, 0.24, chevron)) * smoothstep(0.07, 0.23, grain.r);
		tint = mix(tint, vec3(1.45, 0.74, 0.09), max(stripe, mark));
		vec2 drip = world.xz - vec2(-3.71, 16.68);
		float radial = length(drip);
		float wave = fract(TIME * 1.4) - radial * 1.7;
		bump.rg += drip * sin(wave * 29.0) * smoothstep(0.0, 0.045, wave)
			* (1.0 - smoothstep(0.05, 0.44, wave)) * (1.0 - smoothstep(0.2, 0.55, radial));
		ALBEDO = grain * tint * mix(0.26, 1.0, joint) * mix(1.27, 0.60, gloss);
		ROUGHNESS = mix(clamp(rough * 0.88, 0.42, 0.94), 0.15, gloss);
		METALLIC = 0.04;
	} else if (surface == 2) {
		// Worn lower paint band and vertical mineral deposits below joints.
		float drip = texture(rough_map, plane * vec2(1.35, 0.072)).r;
		float water = (1.0 - smoothstep(0.0, 1.6, world.y)) * smoothstep(0.41, 0.8, drip);
		float paint = step(world.y, 1.31) * smoothstep(0.04, 0.27, grain.r);
		tint *= mix(vec3(1.0), vec3(0.14, 0.44, 0.43), paint);
		ALBEDO = grain * tint * (1.0 - 0.65 * water);
		ROUGHNESS = clamp(rough - water * 0.5, 0.25, 1.0);
	} else {
		float wear = texture(patina, plane * 0.64).r;
		float scuff = smoothstep(0.45, 0.82, rough) * smoothstep(0.30, 0.85, dirt);
		ALBEDO = tint * (0.44 + 0.59 * grain.r + 1.8 * wear) + 0.35 * grain * scuff * wear;
		ROUGHNESS = clamp(0.23 + rough * 0.47, 0.28, 0.86);
		METALLIC = 0.36;
		if (surface == 3) {
			// Subpixel grille holes fade out before they alias.
			vec2 cells = plane * 74.0;
			float holes = 1.0 - smoothstep(0.24, 0.38, length(fract(cells) - 0.5));
			float fade = smoothstep(0.22, 0.8, length(fwidth(cells)));
			ALBEDO *= 1.0 - 0.90 * mix(holes, 0.32, fade);
		}
	}
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = mix(surface == 1 ? 0.78 : 0.49, 0.16, gloss);
	EMISSION = ALBEDO * (indirect(world) * 0.83 + vec3(0.038, 0.045, 0.064));
}
