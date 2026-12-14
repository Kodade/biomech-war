shader_type spatial;

// Use one projection scale across the mill, including nonuniformly scaled instances.
uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D patina : source_color, filter_linear_mipmap, repeat_enable;
uniform int surface;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float stripe(float d, float width) {
	float aa = max(0.003, fwidth(d) * 0.6);
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}

void fragment() {
	vec3 n = abs(face);
	vec2 uv = n.y > max(n.x,n.z) ? world.xz : vec2(n.x > n.z ? world.z : world.x, -world.y);
	vec2 st = uv / (surface == 1 ? 3.85 : 2.35);
	vec3 grain = texture(base_map, st).rgb;
	float rough = texture(rough_map, st).r;
	float soot = texture(patina, uv * 0.106 + 0.1).r;
	vec3 tint = COLOR.rgb;
	vec2 p = abs(world.xz);
	float radial = length(vec2(p.x - 21.0, p.y));
	vec3 light = vec3(0.0);
	if (surface == 1) {
		// Saw cuts, cart lanes, worn paint and black scale at the casting pits.
		vec2 joint = abs(fract(uv / 3.5 + 0.5) - 0.5);
		float cut = stripe(min(joint.x,joint.y), 0.0016);
		float lane = stripe(p.x - 3.7, 0.066);
		float traffic = stripe(abs(p.x - 3.7) - 0.135, 0.022);
		float hatch = step(0.45, fract((uv.x+uv.y)*1.7));
		float rim = stripe(radial-3.38, 0.18) * hatch + stripe(radial-3.1, 0.038);
		float paint = max(lane + traffic, rim);
		paint = max(paint, stripe(p.x-11.6,0.06) * (1.0-step(6.8,p.y)));
		paint = max(paint, stripe(p.y-18.1,0.08) * step(6.0,p.x));
		float wear = smoothstep(0.045,0.23,grain.r + 0.53 * soot);
		float track = stripe(p.x-1.51,0.20) * (0.36+0.45*soot);
		float oil = smoothstep(0.23,0.51,soot + 0.13*rough);
		float wet = max(oil,track);
		vec3 concrete = grain * (0.53 + 0.61*soot) * (1.0 - 0.48*wet);
		ALBEDO = mix(concrete, vec3(0.88,0.42,0.044),min(1.0,paint)*wear) * (1.0-0.7*cut);
		ROUGHNESS = mix(0.62 + rough*0.21,0.16,wet);
		METALLIC = 0.08;
		// Soft contact shadow under each axis-aligned support, conveyor and vat.
		vec2 post = vec2(min(abs(p.x-5.0),abs(p.x-14.0)),abs(p.y-14.0));
		float edge = min(max(post.x,post.y)-0.30,max(abs(p.x-3.5),abs(p.y-3.5))-0.35);
		edge = min(edge,min(radial-2.4,max(abs(p.x-10.0)-0.8,p.y-6.0)));
		edge = min(edge, max(abs(p.x-16.0),abs(p.y-21.0))-2.0);
		edge = min(edge, max(abs(p.x-5.0),abs(p.y-21.5))-0.75);
		edge = min(edge,27.25-max(p.x,p.y));
		ALBEDO *= mix(0.21,1.0,smoothstep(-0.06,0.49,edge));
	} else if (surface == 2) {
		float streak = texture(patina, uv*vec2(0.28,0.045)).r;
		vec3 band = world.z > 0.0 ? vec3(0.055,0.31,0.36) : vec3(0.68,0.22,0.048);
		float worn = smoothstep(0.02,0.17,grain.r+soot*0.12);
		float trim = 1.0-smoothstep(1.86,1.905,world.y);
		ALBEDO = grain * mix(vec3(0.88),band,trim*worn) * (0.32 + 1.4*streak);
		ALBEDO *= 0.44+0.56*smoothstep(0.0,1.14,world.y);
		ROUGHNESS = clamp(rough,0.53,0.98);
	} else {
		float pitting = texture(patina, uv*vec2(0.95,0.54)).r;
		float flake = smoothstep(0.29,0.54,pitting + grain.r*0.38);
		vec3 iron = mix(tint * (0.32 + 2.35*grain + pitting*0.65), vec3(0.27,0.085,0.026)*grain.r, flake);
		ALBEDO = iron;
		METALLIC = mix(0.57,0.09,flake);
		ROUGHNESS = clamp(rough*0.67 + 0.14 + 0.23*flake,0.23,0.95);
	}
	// Warm secondary spill on the steel facing the bath and cooler overhead fill.
	vec3 delta = vec3(sign(world.x)*21.0,1.97,0.0)-world;
	float heat = 1.0/(1.0+dot(delta,delta)*0.093);
	light = vec3(1.0,0.205,0.038)*heat*(0.29 + 0.89*max(dot(face,normalize(delta)),0.0));
	EMISSION = ALBEDO * (light + vec3(0.045,0.074,0.102)*(0.6+0.4*face.y));
	NORMAL_MAP = texture(bump_map,st).rgb;
	NORMAL_MAP_DEPTH = surface == 1 ? 0.42 : 0.73;
}
