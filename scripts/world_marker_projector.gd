extends RefCounted
## Map world points into the same pixel space as the post-processed scene.
static func project(camera: Camera3D, point: Vector3, view: Vector2, bodycam: bool) -> Vector2:
	if camera.is_position_behind(point) or view.x <= 0 or view.y <= 0:
		return Vector2.INF
	var pixel := camera.unproject_position(point)
	return bodycam_marker_position(pixel, view) if bodycam else pixel


## bodycam_post samples the scene at p * (0.93 + 0.034 * |p|²) in centered
## coordinates. Invert that cubic along the same ray with Newton's method.
static func bodycam_marker_position(projected: Vector2, view: Vector2) -> Vector2:
	var source := projected / view * 2.0 - Vector2.ONE
	var cubic := 0.034 * source.length_squared()
	var scale := 1.0
	# Solve 0.93 * scale + cubic * scale³ = 1 to subpixel precision.
	for step in range(3):
		var term := cubic * scale * scale
		scale -= (scale * (0.93 + term) - 1.0) / (0.93 + 3.0 * term)
	return (source * scale + Vector2.ONE) * 0.5 * view
