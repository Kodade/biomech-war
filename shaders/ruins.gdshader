shader_type spatial;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D patina : source_color, filter_linear_mipmap, repeat_enable;
uniform int surface;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = abs(face);
	vec2 uv = n.y > max(n.x,n.z) ? world.xz : vec2(n.x > n.z ? world.z : world.x, -world.y);
	vec2 st = uv / (surface == 2 ? 3.5 : 2.45);
	vec3 grain = texture(base_map,st).rgb;
	float grime = texture(patina,uv*vec2(0.18,0.055)).r;
	float rust = texture(patina,uv*0.68).r;
	float rough = texture(rough_map,st).r;
	vec3 color = COLOR.rgb;
	if (surface == 2) {
		// Rain shadows, chipped pigmented concrete and mould around the water line.
		color *= (0.27 + grain*2.2) * (0.41+grime*2.05);
		color *= mix(0.32,1.0,smoothstep(0.0,1.24,world.y+rust*0.45));
		ROUGHNESS = 0.54+0.35*rough;
	} else {
		float wear = smoothstep(0.30,0.56,rust+0.23*rough);
		color *= (0.44+2.1*grain) * (0.58+grime*1.4);
		color = mix(color, vec3(0.26,0.087,0.025)*(0.35+grain.r), wear*0.77);
		METALLIC = mix(0.53,0.12,wear);
		ROUGHNESS = clamp(0.16+0.49*rough+0.19*wear,0.18,0.96);
	}
	ALBEDO = color;
	NORMAL_MAP = texture(bump_map,st).rgb;
	NORMAL_MAP_DEPTH = 0.68;
	// Indirect light from the fires outside the blast wall.
	EMISSION = color * (vec3(0.022,0.047,0.078) + vec3(0.48,0.085,0.01)
		* smoothstep(25.0,46.0,world.x-world.z*0.4));
}
