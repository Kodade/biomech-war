extends RefCounted


# Child zero is the pull tab. Check the canister in the palm, since the
# shell container can stay visible while all of its meshes are hidden.
static func canister(runtime, camera: Camera3D) -> bool:
	if not runtime or runtime.kit.shell.get_child_count() < 2:
		return false
	var body := runtime.kit.shell.get_child(1) as MeshInstance3D
	return body != null and body.mesh != null and body.is_visible_in_tree() \
			and (body.layers & camera.cull_mask) != 0
