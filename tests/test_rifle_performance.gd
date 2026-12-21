extends SceneTree
## Run with -- --realism. Verify lifetimes instead of asserting hardware timings.
const Pair := preload("res://scripts/realism/rifle_pair.gd")
const Fx := preload("res://scripts/fx_manager.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	# An assertion can stop this coroutine without quitting the scene tree.
	create_timer(5).timeout.connect(func(): quit(1))
	var config = root.get_node("GameConfig")
	config.character_skin = "Human Resistance"
	config.starting_primary = "MP5"
	for round_index in 3:
		var arena := Node3D.new()
		root.add_child(arena)
		current_scene = arena
		var actor = load("res://scenes/player.tscn").instantiate()
		arena.add_child(actor)
		actor.set_physics_process(false)
		var manager = actor.weapon_manager
		manager.set_process(false)
		await process_frame
		assert(manager.current_slot == 2 and not actor.realism_active)
		# The first slot key must not be responsible for loading either GLB.
		assert(ResourceLoader.has_cached(Pair.RIFLE) and ResourceLoader.has_cached(Pair.ARMS))
		var gun := weakref(manager._rifle_assets.gun) as WeakRef
		var arms := weakref(manager._rifle_assets.sleeves) as WeakRef
		for swap in 6:
			manager.switch_slot(1)
			assert(actor.realism_active and manager._rifle.pair.transform == Transform3D.IDENTITY)
			var previous := weakref(manager._rifle.pair) as WeakRef
			manager._rifle.motion.sample(.88, true)
			manager.switch_slot(2)
			await process_frame
			assert(not previous.get_ref() and not actor.realism_active)
			assert(gun.get_ref() and arms.get_ref())

		var pool := Fx._get_impact_pool(arena)
		pool.prepare_emitters()
		pool.prepare_emitters()
		assert(pool.get_child_count() == 2)
		for metal in [true, false]:
			var first := pool._acquire_emitter(metal)
			assert(not first.emitting and pool.get_child_count() <= Fx.IMPACT_EMITTERS_PER_KIND + 1)
			for i in range(1, Fx.IMPACT_EMITTERS_PER_KIND):
				assert(pool._acquire_emitter(metal) != first)
			assert(pool._acquire_emitter(metal) == first)
		assert(pool.get_child_count() == 2 * Fx.IMPACT_EMITTERS_PER_KIND)
		unload_current_scene()
		await process_frame
		await process_frame
		assert(not is_instance_valid(pool) and not is_instance_valid(manager))
		assert(not gun.get_ref() and not arms.get_ref())
		print("PASS round ", round_index + 1, " equip, reuse and teardown")
	quit(0)
