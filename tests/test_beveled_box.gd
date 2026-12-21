extends SceneTree
## Exercise several cache misses in one batch, then a hit after cleanup.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var models := load("res://scripts/weapon_models.gd")
	# Exercise both the 6 mm bevel cap and the thin-part radius.
	var sizes := [Vector3(0.12, 0.05, 0.31), Vector3(0.009, 0.08, 0.04)]
	seed(10299)
	var expected := randi()
	seed(10299)
	var first: ArrayMesh = models._beveled_box(sizes[0])
	var source: Array = models._box_source
	_check(not source.is_empty(), "keep the source during assembly")
	var original := var_to_bytes(source)
	for size: Vector3 in sizes:
		var mesh: ArrayMesh = models._beveled_box(size)
		_check(is_same(source, models._box_source), "reuse the batch source")
		_check(mesh.get_aabb().size.is_equal_approx(size), "dimensions %s" % size)
		_check_surface(mesh, size)
	_check(var_to_bytes(source) == original, "deformations leave the source untouched")
	_check(randi() == expected, "global random sequence")

	await process_frame
	await process_frame
	_check(models._box_source.is_empty(), "release the source after assembly")
	_check(models._beveled_box(sizes[0]) == first, "reuse the finished mesh")
	_check(models._box_source.is_empty(), "cache hits need no source")
	print("Beveled box failures = ", failures)
	quit(int(failures > 0))


func _check_surface(mesh: ArrayMesh, size: Vector3) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_check(vertices.size() == 96 and normals.size() == 96, "six 4x4 face grids")
	# Each point lies one radius outward from the nearest point on the core.
	var radius := minf(0.006, size[size.min_axis_index()] * 0.21)
	var core := size * 0.5 - Vector3.ONE * radius
	for i in vertices.size():
		var offset := vertices[i] - vertices[i].clamp(-core, core)
		_check(is_equal_approx(offset.length(), radius), "bevel radius")
		# Uploaded normals are quantized by the renderer.
		_check(offset.normalized().distance_to(normals[i]) < 0.001, "outward normal")
