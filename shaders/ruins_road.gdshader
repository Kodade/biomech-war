shader_type spatial;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D cracks : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D basins : filter_linear_mipmap, repeat_enable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

float line(float x, float half_width) {
	float aa = clamp(fwidth(x)*0.55,0.002,0.16);
	return 1.0-smoothstep(half_width-aa,half_width+aa,abs(x));
}

void fragment() {
	vec2 p = world.xz;
	vec2 q = abs(p);
	vec2 uv = p*0.32;
	vec3 gravel = texture(asphalt,uv).rgb;
	float patch = texture(erosion,p*0.039).r;
	float grit = texture(erosion,uv*1.41).r;
	float fracture = texture(cracks,p*0.17).r;
	float rut = line(q.x-2.94,0.23)+line(q.x-1.22,0.22);
	// Shallow water gathers in depressions and tyre tracks. Let aggregate
	// break through the waterline, then flatten the normal inside the pool.
	float height = texture(basins,p*0.027).r;
	float water = smoothstep(0.62,0.673,height*0.78 + patch*0.24 + grit*0.08 + fracture*0.17 + rut*0.094);
	float wet = mix(0.11,1.0,water);
	// Double centre stripe, outer edge lines, worn stripes before each tunnel mouth.
	float lane = line(q.x-0.135,0.044) + line(q.x-4.5,0.072);
	float stripes = line(mod(p.x+p.y*0.62,0.91)-0.45,0.22)*line(q.y-5.2,0.51);
	float mask = step(q.x,8.0) * step(4.55,q.y);
	float paint = clamp(lane+stripes,0.0,1.0)*mask*smoothstep(0.36,0.78,grit+fracture*0.63);
	float border = line(q.y-9.7,0.064)*step(5.3,q.x);
	paint = max(paint,border*step(0.3,grit));
	vec3 base = gravel*(0.37+fracture+0.6*patch);
	base = mix(base,vec3(0.81,0.48,0.11),paint);
	// Contact around the pillars and the old traffic barriers.
	float pier = max(min(abs(q.x-5.0),abs(q.x-14.0)),abs(q.y-3.0))-0.70;
	float block = min(max(q.x-2.0,abs(q.y-15.0)-0.60),max(abs(q.x-12.0)-2.75,abs(q.y-13.0)-0.50));
	float dist = min(29.25-max(q.x,q.y),min(block,pier));
	float shade = mix(0.18,1.0,smoothstep(-0.07,0.56,dist));
	ALBEDO = base*(1.0-0.56*wet)*shade;
	METALLIC = mix(0.04,0.51,wet);
	ROUGHNESS = mix(0.64+0.24*grit,0.053+grit*0.044,wet);
	NORMAL_MAP = texture(bump,uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.61,0.013,wet);
}
