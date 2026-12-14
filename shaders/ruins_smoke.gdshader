shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float phase;
uniform float heat = 1.0;

void vertex() {
	// Keep the plume upright while following the viewer around the wreck.
	vec3 to_eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 across = normalize(vec3(to_eye.z,0.0,-to_eye.x));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(across,0.0), vec4(0.0,1.0,0.0,0.0),
		vec4(cross(across,vec3(0.0,1.0,0.0)),0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float y = 1.0-UV.y;
	float t = TIME*0.064 + phase;
	vec2 uv = UV*vec2(0.84,1.36);
	float curl = texture(turbulence,uv*0.67 + vec2(phase,t)).r - 0.5;
	float mist = texture(turbulence,uv + vec2(curl*0.23,t*1.27)).r;
	float detail = texture(turbulence,uv*2.83+vec2(curl*0.49,t*2.04)).r;
	float x = abs(UV.x-0.41 - y*0.20 + curl*(0.18+y*0.27));
	float edge = x - (0.025+y*0.18+0.12*mist);
	float fade = smoothstep(0.0,0.07,y) * (1.0-smoothstep(0.53,0.97,y));
	float density = smoothstep(0.17,0.73,mist*0.79+detail*0.42-edge*1.34);
	float flame = max(0.0,1.0-y*4.7-x*3.6 + (mist+detail-0.84)*0.85)*heat;
	vec3 soot = mix(vec3(0.008,0.008,0.011),vec3(0.075,0.086,0.10),mist*mist);
	ALBEDO = soot+vec3(2.45,0.23,0.014)*flame*flame+vec3(2.5,0.88,0.055)*pow(flame,5.0);
	ALPHA = fade*density*(1.0-smoothstep(-0.08,0.14,edge))*
		smoothstep(0.0,0.14,min(UV.x,1.0-UV.x)) * 0.91;
}
