extends RefCounted
## Build one indexed mesh per moving part. Dimensions in the costume drawings
## are millimetres. Only the final vertices use Godot's metres.
enum Finish { SHELL, SOFT, LIGHT }
var _surfaces := {}


func _surface(finish: int) -> SurfaceTool:
	if not _surfaces.has(finish):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[finish] = tool
	return _surfaces[finish]


func bake() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for finish in _surfaces:
		var tool: SurfaceTool = _surfaces[finish]
		tool.index()
		tool.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, Finish.keys()[finish])
	_surfaces.clear()
	return mesh


## A stack of horizontal rings, bottom to top. Each row gives height,
## half width, half depth, then optional depth and sideways offsets.
func shell(
	color: Color, rows: Array, finish := Finish.SHELL, sides := 12, square := 1.0, pose := Transform3D.IDENTITY
) -> void:
	var tool := _surface(finish)
	var rings: Array[PackedVector3Array] = []
	for row in rows:
		var ring := PackedVector3Array()
		var center := Vector3(row[4] if row.size() > 4 else 0, row[0], row[3] if row.size() > 3 else 0)
		for i in sides:
			var a := TAU * i / sides
			var x := cos(a)
			var z := sin(a)
			# A superellipse rounds the corners of a rectangular section.
			var offset := Vector3(
				signf(x) * pow(absf(x), square) * row[1], 0, signf(z) * pow(absf(z), square) * row[2]
			)
			ring.append((pose * (center + offset)) * 0.001)
		rings.append(ring)
	for k in rings.size() - 1:
		var lower := rings[k]
		var upper := rings[k + 1]
		var normals := PackedVector3Array()
		for i in sides:
			var around := lower[(i + 1) % sides] - lower[i - 1]
			normals.append((upper[i] - lower[i]).cross(around).normalized())
		# Dark undersides and worn, lighter top bevels survive at low render scales.
		var bevel := normals[0].dot(pose.basis.y)
		tool.set_color(color.lightened(maxf(bevel, 0) * 0.16).darkened(maxf(-bevel, 0) * 0.34))
		for i in sides:
			var j := (i + 1) % sides
			_vertex(tool, lower[i], normals[i])
			_vertex(tool, lower[j], normals[j])
			_vertex(tool, upper[i], normals[i])
			_vertex(tool, upper[i], normals[i])
			_vertex(tool, lower[j], normals[j])
			_vertex(tool, upper[j], normals[j])
	tool.set_color(color)
	for i in range(1, sides - 1):
		for j in [0, i + 1, i]:
			_vertex(tool, rings[0][j], -pose.basis.y)
		for j in [0, i, i + 1]:
			_vertex(tool, rings[-1][j], pose.basis.y)


func _vertex(tool: SurfaceTool, point: Vector3, normal: Vector3) -> void:
	tool.set_normal(normal)
	tool.add_vertex(point)


## Small stamped parts and straps with a chamfer on both edges.
func pad(
	color: Color, center: Vector3, size: Vector3, rot := Vector3.ZERO, finish := Finish.SHELL, roundness := 0.38
) -> void:
	var h := size * 0.5
	var b := minf(h.y * 0.32, minf(h.x, h.z) * 0.23)
	shell(
		color,
		[[-h.y, h.x - b, h.z - b], [-h.y + b, h.x, h.z], [h.y - b, h.x, h.z], [h.y, h.x - b, h.z - b]],
		finish,
		8,
		roundness,
		Transform3D(Basis.from_euler(rot), center)
	)


func tube(color: Color, start: Vector3, end: Vector3, r: float, finish := Finish.SHELL) -> void:
	var pose := Transform3D(Basis(Quaternion(Vector3.UP, (end - start).normalized())), start)
	shell(color, [[0, r, r], [start.distance_to(end), r, r]], finish, 8, 1.0, pose)
