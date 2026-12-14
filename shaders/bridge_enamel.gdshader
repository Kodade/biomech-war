shader_type spatial;

// Faded enamel, salt staining and localized rust below the doors.
// Keep the broad flat panels free of the bridge's corrugated steel finish.
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform sampler2D pitting : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = abs(face);
	vec2 uv = n.y > max(n.x,n.z) ? world.xz : vec2(n.x > n.z ? world.z : world.x, -world.y);
	float grime = texture(wear, uv * 0.37).r;
	float flecks = texture(wear, uv * 1.33).r;
	float skirt = 1.0 - smoothstep(0.25, 1.28, world.y);
	float rust = smoothstep(0.45, 0.65, 0.93 - grime*0.84 + 0.16*skirt - 0.29*flecks);
	vec3 pigment = COLOR.rgb * (0.57 + grime*0.72 + flecks*0.18);
	ALBEDO = mix(pigment, vec3(0.21,0.058,0.015)*(0.31+flecks), rust) * (1.0 - 0.46*skirt);
	ROUGHNESS = 0.24 + 0.27*grime + 0.35*rust;
	METALLIC = mix(0.42, 0.08, rust);
	NORMAL_MAP = texture(pitting,uv * 0.42).rgb;
	NORMAL_MAP_DEPTH = 0.079 + 0.75*rust;
}
