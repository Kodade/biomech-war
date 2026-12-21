extends SceneTree
## Run after editor import. This exercises the shipped scene without equipping it.
const RIFLE := preload("res://assets/realism/rifle/ar15.glb")
const TARGETS := {
	"Muzzle": Vector3(0, 0.014, -0.53),
	"CaseExit": Vector3(0.031, 0.016, -0.01),
	"GripRight": Vector3(0, -0.082, 0.102),
	"GripLeft": Vector3(0, 0.006, -0.213),
	"Sight": Vector3(0, 0.082, 0.01),
	"MagWell": Vector3(0, -0.035, -0.035),
}
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _initialize() -> void:
	var gun := RIFLE.instantiate() as Node3D
	check(gun.transform.is_equal_approx(Transform3D.IDENTITY), "Root transform")
	check(gun.find_children("*", "CollisionObject3D", true, false).is_empty(), "Collision")
	for label: String in TARGETS:
		var angle := float({"GripRight": -22, "GripLeft": -90}.get(label, 0))
		var target := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(angle)), TARGETS[label])
		check(gun.get_node(label).transform.is_equal_approx(target), label)

	var triangles := 0
	for label in ["Receiver", "Magazine", "Action", "Lens"]:
		var part := gun.get_node(label) as MeshInstance3D
		check(part.transform.is_equal_approx(Transform3D.IDENTITY), label + " rest")
		check(part.layers == 2 and part.cast_shadow == 0, label + " visibility")
		var mesh := part.mesh
		var bounds := mesh.get_aabb()
		# Even at ADS (-0.28 m) keep the stock behind the near plane.
		check(bounds.end.z < 0.23 and bounds.position.z >= -0.53, label + " depth")
		var mat := mesh.surface_get_material(0) as StandardMaterial3D
		triangles += mesh.get_faces().size() / 3
		if label == "Lens":
			check(mat.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA,
					BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS], "Lens blending")
			check(mat.vertex_color_use_as_albedo, "Lens coating")
			check(mat.albedo_color.a < 0.2 and not mat.emission_enabled, "Clear lens")
			continue
		var arrays := mesh.surface_get_arrays(0)
		check(arrays[Mesh.ARRAY_TEX_UV] != null and arrays[Mesh.ARRAY_TANGENT] != null, "UVs")
		check(mat.vertex_color_use_as_albedo and arrays[Mesh.ARRAY_COLOR] != null, "Cavity tint")
		check(mat.normal_enabled and mat.normal_texture != null, "Normal map")
		check(mat.roughness_texture != null and mat.metallic_texture != null, "Finish map")
		check(mat.normal_texture.get_width() == 1024, "Texture budget")
		if label == "Magazine":
			check(bounds.size.y > 0.14 and bounds.position.z < -0.09, "Curved magazine")
		if label == "Receiver":
			check_openings(mesh)

	print("Rifle triangles=", triangles, " failures=", failures)
	gun.free()
	quit(int(failures > 0))


func check_openings(mesh: Mesh) -> void:
	var faces := mesh.get_faces()
	for ray in [
		[Vector3(0, 0.082, 0.07), Vector3(0, 0.082, -0.05), "Sight"],
		[Vector3(0.04, 0.016, -0.01), Vector3(0.021, 0.016, -0.01), "Port"],
		[Vector3(0, -0.06, -0.035), Vector3(0, -0.012, -0.035), "Well"],
		[Vector3(-0.04, 0.01, -0.115), Vector3(-0.012, 0.01, -0.115), "Vent"],
	]:
		for i in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(ray[0], ray[1],
					faces[i], faces[i + 1], faces[i + 2]) != null:
				check(false, ray[2] + " obstructed")
				break
