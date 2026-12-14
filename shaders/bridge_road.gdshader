shader_type spatial;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float stripe(float x, float width) {
	float aa = clamp(fwidth(x)*0.58, 0.001, 0.12);
	return 1.0 - smoothstep(width-aa, width+aa, abs(x));
}

void fragment() {
	vec2 p = world.xz;
	vec2 a = abs(p);
	vec2 uv = p * 0.28;
	float scale = texture(weather, p * 0.022).r;
	float grit = texture(wear, uv * 0.63).r;
	float grit2 = texture(wear, p * 0.057).r;
	// Double yellow line, broken lane lines and the old emergency shoulder.
	float amber = stripe(a.x - 0.127, 0.051) + stripe(a.x - 7.92, 0.095);
	float white = stripe(a.x - 3.65, 0.075) * stripe(mod(p.y+1.4, 5.1)-2.55, 1.07);
	white += stripe(a.y-28.3, 0.19) * step(a.x, 7.93);
	float hatching = stripe(mod(p.y + a.x*0.87, 1.21)-0.6, 0.26);
	amber += step(8.1, a.x) * hatching + step(9.5, a.x)*stripe(a.y-30.8, 0.71)*hatching;
	float paint = smoothstep(0.37, 0.79, grit*0.68 + grit2*0.48) * step(a.y, 29.82);
	paint += step(9.5, a.x)*stripe(a.y-30.8, 0.71) * grit;
	vec3 color = texture(asphalt, uv).rgb * (0.63 + grit2*0.85);
	color = mix(color, vec3(0.76, 0.43, 0.071), clamp(amber*paint, 0.0, 1.0));
	color = mix(color, vec3(0.71, 0.73, 0.73), clamp(white*paint, 0.0, 1.0));
	float ruts = stripe(abs(a.x-5.9)-0.85, 0.29) + stripe(abs(a.x-1.87)-0.82, 0.25);
	float wet = smoothstep(0.575, 0.665, scale * 0.66 + grit*0.153 + grit2*0.215 + 0.087*ruts);
	float truck = max(abs(a.x-3.5)-1.28, a.y-3.47);
	float barrier = max(a.x-2.0, abs(a.y-20.0)-0.3);
	float parapet = a.y < 30.0 ? 8.5-a.x : min(38.0-a.y, 19.0-a.x);
	float shade = mix(0.13, 1.0, smoothstep(-0.07, 0.54, min(truck, min(barrier, parapet))));
	ALBEDO = color * shade * (1.0-0.61*wet);
	METALLIC = mix(0.035, 0.44, wet);
	ROUGHNESS = mix(0.52+0.31*grit, 0.068+grit*0.053, wet);
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.72, 0.028, wet);
}
