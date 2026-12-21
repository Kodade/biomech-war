extends SceneTree
## Keep the first rig alive until its replacement is equipped in the same frame.
const SIGHTS := {2: "FrontTritiumDot", 3: "Action/FrontTritiumDot",
		7: "FrontTritiumBead", 8: "ScopeReticleGlow"}
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Run switch preparation with a display.")
		quit(1)
		return
	var resources = load("res://scripts/realism/switch_resources.gd")
	seed(59)
	var expected := randi()
	seed(59)
	resources.prepare()
	resources.prepare()
	_check(randi() == expected, "preparation changed gameplay RNG")
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config := root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		config.character_skin = skin
		var actor = load("res://scenes/player.tscn").instantiate()
		arena.add_child(actor)
		actor.set_physics_process(false)
		var manager = actor.weapon_manager
		manager.set_process(false)
		for slot in SIGHTS:
			manager.weapons[slot].unlocked = true
			manager.switch_slot(slot)
			var old = manager._rifle.pair
			var sight: MeshInstance3D = old.rifle.get_node(SIGHTS[slot])
			manager.switch_slot(1)
			manager.switch_slot(slot)
			var fresh = manager._rifle.pair
			var next: MeshInstance3D = fresh.rifle.get_node(SIGHTS[slot])
			_check(old.rig != fresh.rig and old.rifle != fresh.rifle, "shared rig")
			_check(sight.mesh == next.mesh, "geometry rebuilt")
			_check(sight.material_override != next.material_override, "shared mutable sight")
			var pose: Transform3D = fresh.rig.get_bone_pose(0)
			old.rig.set_bone_pose_position(0, Vector3.ONE)
			old.rifle.hide()
			_check(fresh.rifle.visible and fresh.rig.get_bone_pose(0) == pose, "state leaked")
			manager.switch_slot(1)
		await process_frame
		actor.free()
	if not failed:
		print("PASS switch resources")
	quit(1 if failed else 0)
