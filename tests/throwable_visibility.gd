extends RefCounted
const Grenade := preload("res://scripts/projectile_grenade.gd")


# Child zero is the pull tab. Check the canister in the palm, since the
# shell container can stay visible while all of its meshes are hidden.
static func canister(runtime, camera: Camera3D) -> bool:
	if not runtime or runtime.kit.shell.get_child_count() < 2:
		return false
	var body := runtime.kit.shell.get_child(1) as MeshInstance3D
	return drawn(body, camera)


static func drawn(part: MeshInstance3D, camera: Camera3D) -> bool:
	return part != null and part.mesh != null and part.is_visible_in_tree() \
			and part.transparency < 1 and (part.layers & camera.cull_mask) != 0


# A stray cap or ring also counts as a duplicate, even if the body is hidden.
static func empty_hand(runtime, camera: Camera3D) -> bool:
	if not runtime or not drawn(runtime.pair.rig.get_node_or_null("Glove"), camera):
		return false
	for part in runtime.kit.shell.find_children("*", "MeshInstance3D", true, false):
		if drawn(part, camera):
			return false
	return true


static func projectile_count(scene: Node, slot: int) -> int:
	var count := 0
	for node in scene.get_children():
		if slot == 10 and node is ProjectileSmoke:
			count += 1
		elif slot in [5, 6] and node is Grenade and node.is_flashbang == (slot == 6):
			count += 1
		elif slot == 6 and node.get_script() and node.get_script().resource_path == "res://scripts/echo_puck.gd":
			count += 1
	return count
