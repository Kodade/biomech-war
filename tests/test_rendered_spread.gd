extends SceneTree
## H isolates impact randomness. Compare both runs with the F no-impact control.
## Godot 4.7.2 Forward+, seed 59, measured relative to the eye.
const Fx := preload("res://scripts/fx_manager.gd")
const EXPECTED := [
	Vector3(-3.327283, 11.98473, -159.5158),
	Vector3(-0.95102, 23.60964, -158.2456),
	Vector3(-3.716012, 25.16157, -157.9655),
]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	# A headless diagnostic must never satisfy the rendered release gate.
	var diagnostic := args.has("--headless-spread")
	if diagnostic != (DisplayServer.get_name() == "headless"):
		printerr("--headless-spread requires headless mode" if diagnostic else "A rendered display is required")
		quit(1)
		return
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
	# The first legacy M24 used to build its primitive meshes during equip.
	var check_cache := args.has("--legacy-presentation") and not diagnostic and not args.has("--baseline")
	var before := _mesh_count() if check_cache else 0
	gun.switch_slot(8)
	if check_cache and _mesh_count() != before:
		printerr("Legacy M24 built new geometry on first switch")
		ok = false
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
		if not args.has("--dry"):
			if step == 1:
				pool.emit_impact(Vector3.ZERO, Vector3.UP, "metal", false)
				ok = ok and pool._metal_emitters.size() == 1 and pool._dust_emitters.is_empty()
			if step == 2:
				# Force both rings through construction and reuse without reseeding.
				var first := pool._metal_emitters[0]
				for i in Fx.IMPACT_EMITTERS_PER_KIND + 1:
					for kind in ["metal", "concrete"]:
						pool.emit_impact(Vector3.ZERO, Vector3.UP, kind, true)
					pool._process(.04)
				ok = ok and pool._metal_emitters[0] == first and pool._next_dust == 1
				Fx.spawn_explosion_fx(arena, Vector3.UP * 4, 5.5)
				pool._process(.04)
		gun._fire_once(gun.weapons[8])
		# The unit tracer is centered halfway between the muzzle and the hit.
		var beam: MeshInstance3D = arena.get_child(-1).get_child(0)
		var end := beam.to_global(Vector3(0, 0, -.5))
		print("Shot ", step, " endpoint ", end - eye, " range ", eye.distance_to(end))
		ok = ok and (end - eye).distance_to(EXPECTED[step]) < .001
	var count := 0 if args.has("--dry") else Fx.IMPACT_EMITTERS_PER_KIND
	ok = ok and pool._metal_emitters.size() == count and pool._dust_emitters.size() == count
	var label := "headless spread" if diagnostic else "rendered spread"
	print("PASS " if ok else "FAIL ", label)
	quit(0 if ok else 1)


func _mesh_count() -> int:
	var models = load("res://scripts/weapon_models.gd")
	return models._boxes.size() + models._cylinders.size() + models._spheres.size() + models._rings.size()
