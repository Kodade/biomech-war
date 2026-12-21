extends RefCounted
## The rifle glove has a narrow palm along the side of the receiver.
## Tailor its thenar pad and thumb web around the 1911's curved backstrap.
## Sections in grip-local mm from the heel up to the grip safety.
## Fields are height, center X, half width, inner Z and outer Z.
const SECTIONS := [
	[-43, 7, 3, 31, 36],
	[-40, 7, 13, 26, 41],
	[-33, 8, 21, 24, 48],
	[-22, 8, 25, 23.5, 56],
	[-8, 9, 28, 23.4, 61],
	[6, 9, 30, 23.4, 61],
	[20, 8, 30, 23.4, 55],
	[29, 6, 28, 23.4, 48],
	[35, 4, 24, 23.6, 38],
	[38, 2, 18, 24, 31],
	[39, 2, 12, 25, 27],
]
const STEPS := 32
static var fitted := {}


# Bind to the same wrist and reuse the original glove material. Build once
# per imported skin, never mutate a mesh shared by another equipped weapon.
static func fit(pair) -> void:
	var glove := pair.rig.get_node("Glove") as MeshInstance3D
	if fitted.has(glove.mesh):
		glove.mesh = fitted[glove.mesh]
		return
	var joint := -1
	for i in glove.skin.get_bind_count():
		if glove.skin.get_bind_name(i) == &"Wrist_R":
			joint = i
	var wrist: Transform3D = pair.rig.get_bone_global_pose(pair.rig.find_bone("Wrist_R"))
	var to_rest := (wrist * glove.skin.get_bind_pose(joint)).affine_inverse()
	var grip: Transform3D = pair.rifle.get_node("GripFrame").transform
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in SECTIONS.size():
		var profile: Array = SECTIONS[row]
		for j in STEPS + 1:
			var angle := TAU * j / STEPS
			var x: float = profile[1] + profile[2] * cos(angle)
			# Flatten the pressure face against the steel.
			var depth := .5 + .5 * sin(angle)
			var z := lerpf(profile[3], profile[4], smoothstep(0, 1, depth))
			var p := Vector3(x, profile[0], z)
			surface.set_uv(Vector2(j * .04, p.y * .01))
			surface.set_bones(PackedInt32Array([joint, 0, 0, 0]))
			surface.set_weights(PackedFloat32Array([1, 0, 0, 0]))
			surface.add_vertex(to_rest * (grip * (p * .001)))
			if row and j:
				var a := row * (STEPS + 1) + j
				var b := a - STEPS - 1
				for index in [b - 1, b, a, b - 1, a, a - 1]:
					surface.add_index(index)
	var top := (SECTIONS.size() - 1) * (STEPS + 1)
	for j in range(1, STEPS - 1):
		for index in [0, j + 1, j, top, top + j, top + j + 1]:
			surface.add_index(index)
	surface.generate_normals()
	surface.generate_tangents()
	var pad := surface.commit_to_arrays()
	var arrays := glove.mesh.surface_get_arrays(0)
	var offset: int = arrays[Mesh.ARRAY_VERTEX].size()
	for i in pad[Mesh.ARRAY_INDEX].size():
		pad[Mesh.ARRAY_INDEX][i] += offset
	for channel in arrays.size():
		if pad[channel] != null:
			arrays[channel].append_array(pad[channel])
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, glove.mesh.surface_get_material(0))
	fitted[glove.mesh] = result
	glove.mesh = result
