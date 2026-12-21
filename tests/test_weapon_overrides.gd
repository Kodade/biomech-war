extends SceneTree
## Shadow only this process's resource cache. Never write into the user's model folder.
const TIP := Vector3(.01, .02, -.33)
var models: Script
var failures := 0
var fixtures: Array[PackedScene] = []


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func install(id: String, model: Node) -> void:
	var scene := PackedScene.new()
	check(scene.pack(model) == OK, "pack " + id)
	model.free()
	scene.take_over_path(models.OVERRIDE_DIR + id + ".glb")
	fixtures.append(scene)


func visual(marker: bool) -> Node3D:
	var model := Node3D.new()
	var part := MeshInstance3D.new()
	part.name = "Custom"
	part.mesh = BoxMesh.new()
	part.mesh.size = Vector3(.045, .08, .28)
	part.position.z = -.14
	model.add_child(part)
	part.owner = model
	if marker:
		var tip := Node3D.new()
		tip.name = "Muzzle"
		part.add_child(tip)
		tip.owner = model
		tip.position = TIP - part.position
	return model


func run() -> void:
	models = load("res://scripts/weapon_models.gd")
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	var legacy := OS.get_cmdline_user_args().has("--legacy-presentation")
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		config.character_skin = skin
		var actor = load("res://scenes/player.tscn").instantiate()
		arena.add_child(actor)
		actor.set_physics_process(false)
		actor._spawn_protect_timer = 0
		var m = actor.weapon_manager
		m.set_process(false)
		check((m._rifle == null) == legacy, "missing override " + skin)
		var bad := visual(true)
		var body := StaticBody3D.new()
		bad.get_child(0).add_child(body)
		body.owner = bad
		for invalid in [bad, Node3D.new(), Node.new(), MeshInstance3D.new()]:
			install("mp5", invalid)
			m.switch_slot(2)
			var model: Node3D = m._viewmodel_root.get_child(0)
			check((m._rifle == null) == legacy and not model.has_node("Custom")
					and model.find_children("*", "CollisionObject3D", true, false).is_empty()
					and m._active_muzzle != null, "invalid local fallback")
			var prop: Node3D = models.build_weapon_model("mp5")
			check(prop.has_node("Gloves") and prop.has_node("Muzzle"), "invalid prop fallback")
			prop.free()
			m.switch_slot(1)
		# A rejected power override must not disable the imported kit either.
		install("rpg7", Node3D.new())
		m.grant_rpg()
		m.switch_slot(4)
		check((m._rifle == null) == legacy and m._active_muzzle != null, "power fallback")
		for slot in range(1, 11):
			m.weapons[slot].unlocked = true
			install(m.weapons[slot].model_id, visual(slot not in [3, 5, 6, 10]))
		for slot in [2, 3, 4, 5, 6, 7, 8, 9, 10, 1, 2]:
			m.switch_slot(slot)
			await process_frame
			var model: Node3D = m._viewmodel_root.get_child(0)
			var part := model.get_node_or_null("Custom") as MeshInstance3D
			var id: String = m.weapons[slot].model_id
			check(part != null and part.layers == 2 and part.cast_shadow == 0
					and not m._held and not m._rifle and actor._fp_sleeves.get_child(0).visible,
					skin + " custom " + id)
			if models.DEFAULT_MUZZLE_OFFSETS.has(id):
				var offset: Vector3 = models.DEFAULT_MUZZLE_OFFSETS[id] if slot == 3 else TIP
				check(m._active_muzzle != null and m._get_muzzle_world_position().is_equal_approx(
						model.to_global(offset)), "muzzle " + id)
			else:
				check(m._active_muzzle == null, "no stale muzzle " + id)
		m.weapons[5].mag = 2
		m._quick_tactical(5)
		check(m.weapons[5].mag == 1 and not m._quick and m._viewmodel_root.visible, "custom quick")
		var gloved := visual(true)
		gloved.get_child(0).name = "Gloves"
		install("pistol_1911", gloved)
		m.switch_slot(3)
		await process_frame
		check(not m._rifle and not actor._fp_sleeves.get_child(0).visible, "no double sleeves")
		actor.free()
		fixtures.clear()
		await process_frame
	print("override failures ", failures)
	quit(1 if failures else 0)
