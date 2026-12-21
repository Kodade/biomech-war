extends SceneTree
## Seed once before deployment. GPU particle creation and restart consume global
## randomness, so headless runs cannot verify the original shot sequence.
const Fx := preload("res://scripts/fx_manager.gd")
# v0.5.0 (595c93b), Godot 4.7.2 Forward+, measured relative to the eye.
const EXPECTED := [
	Vector3(-3.327283, 11.98473, -159.5158),
	Vector3(3.498537, 19.19007, -158.8065),
	Vector3(3.53908, 30.30448, -157.064),
]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("A rendered display is required")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var invalid := PackedScene.new()
	if args.has("--invalid-rifle"):
		var empty := Node3D.new()
		invalid.pack(empty)
		empty.free()
		invalid.take_over_path("res://assets/realism/rifle/ar15.glb")
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config := root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	config.character_skin = "Human Resistance"
	config.controls.options.toggle_ads = false
	var actor = load("res://scenes/player.tscn").instantiate()
	seed(59)
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var gun = actor.weapon_manager
	gun.set_process(false)
	await process_frame
	await process_frame
	var pool := Fx._get_impact_pool(arena)
	var imported := not (args.has("--legacy-presentation") or args.has("--invalid-rifle")
			or args.has("--expect-fallback") or args.has("--baseline"))
	var ok: bool = (actor.get("realism_active") == true) == imported and pool.get_child_count() == 0
	if args.has("--invalid-rifle"):
		ok = ok and gun._rifle_assets.gun == invalid
	elif args.has("--expect-fallback"):
		ok = ok and (gun._rifle_assets.gun == null or gun._rifle_assets.sleeves == null)
	print("Imported ", actor.get("realism_active"), " initial emitters ", pool.get_child_count())
	gun.switch_slot(8)
	ok = ok and gun.current_slot == 8 and not gun._is_scoped
	if not args.has("--baseline"):
		ok = ok and (gun._rifle != null) == imported and actor.realism_active == imported
		if imported:
			ok = ok and gun._rifle.pair.rig != null and not gun._rifle.pistol
	var target := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = .25
	shape.shape = sphere
	target.add_child(shape)
	arena.add_child(target)
	var eye: Vector3 = gun.camera.global_position
	target.global_position = eye + Vector3(.00124, .048728, -.998811) * 20
	await physics_frame
	await physics_frame
	# Confirm that the target really intercepts the old regression's ray.
	ok = ok and gun.resolve_hitscan(eye, target.global_position).get("collider") == target
	for step in 3:
		if step > 0:
			pool.emit_impact(Vector3.ZERO, Vector3.UP, step == 1, false)
		gun._fire_once(gun.weapons[8])
		# The unit tracer is centered halfway between the muzzle and the hit.
		var beam: MeshInstance3D = arena.get_child(-1).get_child(0)
		var end := beam.to_global(Vector3(0, 0, -.5))
		print("Shot ", step, " endpoint ", end - eye, " range ", eye.distance_to(end))
		ok = ok and (end - eye).distance_to(EXPECTED[step]) < .001
	ok = ok and pool._metal_emitters.size() == 1 and pool._dust_emitters.size() == 1
	print("PASS rendered spread" if ok else "FAIL rendered spread")
	quit(0 if ok else 1)
