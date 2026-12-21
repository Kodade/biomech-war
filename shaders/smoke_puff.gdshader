shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform vec4 tint : source_color;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying flat vec3 center;
varying flat float radius;

void vertex() {
	// Puffs and haze particles both use uniformly scaled, centered spheres.
	center = MODELVIEW_MATRIX[3].xyz;
	radius = length((MODELVIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	// Only enlarge the raster mesh. Keep the analytic sphere unchanged.
	// The extra margin keeps its exit face beyond the camera near plane
	// until the last visible smoke has faded, even between coarse vertices.
	VERTEX *= 1.09 + 0.16 / max(radius, 0.001);
}

void fragment() {
	// Rasterize just the exit surface. The entry surface can cross the eye
	// without clipping away the layer of smoke still ahead of the camera.
	vec3 ray = normalize(VERTEX);
	float along = dot(center, ray);
	vec3 offset = center - ray * along;
	float half_chord = sqrt(max(radius * radius - dot(offset, offset), 0.0));
	float entry = max(0.0, along - half_chord);
	float exit_distance = along + half_chord;

	// A wall or actor can lie between entry and exit. Stop at opaque geometry
	// instead of letting the back face fail the depth test for the whole puff.
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0,
		mix(CLIP_SPACE_FAR, 1.0, depth), 1.0);
	float opaque_distance = length(point.xyz) / point.w;
	float visible = min(exit_distance, opaque_distance) - entry;
	// Inside a puff, very little smoke separates the eye from the gun.
	// Ramp up to full density over the first metre of view depth.
	float density = smoothstep(0.15, 1.1, opaque_distance);
	density = max(density, smoothstep(0.0, 0.05, entry));
	// Ease out at the far surface independently of close opaque targets.
	float edge = smoothstep(0.10, 0.55, exit_distance);
	ALPHA = tint.a * density * edge * smoothstep(0.0, 0.04, visible);
	ALBEDO = tint.rgb * (0.75 + 0.4 * half_chord / max(radius, 0.001));
}
