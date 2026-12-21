extends SceneTree
## Run with --headless -s tools/realism/rifle/folds.gd after importing arms.
## Bake only the rifle's cloth. Keep the shared arm scene and armor untouched.
const Pair := preload("res://scripts/realism/rifle_pair.gd")


func _initialize() -> void:
	var arms := Pair._scene(Pair.ARMS).instantiate()
	var rig: Skeleton3D = arms.get_node("Resistance/Skeleton3D")
	var cloth: ArrayMesh = rig.get_node("Ripstop").mesh
	var arrays := cloth.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for side in ["L", "R"]:
		var wrist := rig.get_bone_global_rest(rig.find_bone("Wrist_" + side)).origin
		var elbow := rig.get_bone_global_rest(rig.find_bone("Forearm_" + side)).origin
		var axis := wrist.direction_to(elbow)
		var front := (Vector3.UP + Vector3.BACK).slide(axis).normalized()
		var across := axis.cross(front)
		for i in points.size():
			var local := points[i] - wrist
			var depth := local.dot(axis)
			if depth < .058 or depth > .116:
				continue
			var radial := local.slide(axis)
			if radial.length() > .06:
				continue
			# A pair of short, oblique ridges taper away from the buckle.
			var face := smoothstep(.002, .034, radial.dot(front))
			# Keep the stitched center strip anchored to its separate binding.
			var width := radial.dot(across)
			face *= smoothstep(.006, .020, absf(width))
			var distance := depth + .18 * width
			var phase := TAU * (distance - .066) / .021
			var envelope := face * smoothstep(.058, .069, depth) * (1 - smoothstep(.093, .116, depth))
			var amplitude := .0025 * envelope
			points[i] += radial.normalized() * amplitude * sin(phase)
			var slope := amplitude * TAU / .021 * cos(phase)
			normals[i] = (normals[i] - (axis + .18 * across) * slope).normalized()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var folded := ArrayMesh.new()
	folded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	arms.free()
	quit(ResourceSaver.save(folded, "res://assets/realism/rifle/cuffs.res", ResourceSaver.FLAG_COMPRESS))
