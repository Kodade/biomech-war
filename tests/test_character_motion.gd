extends SceneTree
## Headless checks for the shared operator preview, bots and remote players.
const RIG := "res://scripts/character_rig.gd"
const DT := 1.0 / 60.0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func run() -> void:
	var actor: Node3D = load(RIG).new()
	root.add_child(actor)
	actor.set_process(false)
	for gender in ["Man", "Woman"]:
		for skin in ["Human Resistance", "Biomech Infiltrator"]:
			actor.setup(gender, skin)
			check(actor.get_child_count() == 2, "rebuilding replaces the old body and overlay")
			check(actor.find_children("*", "CollisionObject3D", true, false).is_empty(), "cosmetic only")
			check(actor.get_head_world_position().is_equal_approx(Vector3.UP * 1.62), "standing head")
			check(actor.left_foot.global_position.is_equal_approx(Vector3(-.155, .09, -.068)), "resting left boot")
			test_stance(actor)
			test_stride(actor)
			actor.position = Vector3.ZERO
	for tier in ["standard", "enforcer", "juggernaut"]:
		actor.setup("Man", "Biomech Infiltrator", tier)
		actor.set_heavy_gait(tier == "juggernaut")
		actor.scale = Vector3.ONE * (1.25 if tier == "juggernaut" else 1.0)
		actor.play_entry_telegraph(.8)
		for i in 60:
			tick(actor, 0)
		check(absf(actor.left_foot.global_position.y - .09 * actor.scale.y) < .0001, "tier scale and contact")
		actor.scale = Vector3.ONE
		actor.set_heavy_gait(false)
	test_effects(actor)
	print("Character motion failures: ", failures)
	quit(1 if failures else 0)


func tick(actor: Node3D, speed: float) -> void:
	actor._process(DT)
	actor.update_locomotion(DT, speed, false)


func test_stance(actor: Node3D) -> void:
	var standing: float = actor.left_shin.quaternion.get_angle()
	actor.scale.y = 2.0 / 3.0
	actor.set_aiming(true)
	for i in 30:
		tick(actor, 0)
	# A crouch must bend the legs without shrinking the helmet or shifting
	# the tracked centre away from the original scaled torso and neck pivots.
	check(actor.left_shin.quaternion.get_angle() > standing + .8, "crouch bends the knee")
	check(actor.head_pivot.global_basis.get_scale().is_equal_approx(Vector3.ONE), "helmet proportions")
	check(absf(actor.left_foot.global_position.y - .09) < .0001, "crouching foot contact")
	actor.play_hit_flinch(Vector3.FORWARD, .9, true)
	for i in 20:
		tick(actor, 0)
		# Transform the offset in head space before translating into the world.
		var point := Vector3.UP * 0.12
		var reference: Vector3 = actor.global_transform * actor.torso.transform * actor.head_pivot.transform * point
		check(reference.distance_to(actor.get_head_world_position()) < .00001, "crouched flinch head tracking")
	actor.scale = Vector3.ONE
	actor.reset_pose()


func test_stride(actor: Node3D) -> void:
	for direction in [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]:
		var left_lift := false
		var right_lift := false
		var support := false
		for frame in 80:
			actor.position += direction * DT * 3.0
			tick(actor, 3.0)
			var a: Vector3 = actor.left_foot.global_position
			var b: Vector3 = actor.right_foot.global_position
			check(a.x < b.x and minf(a.y, b.y) > .089, "boots clear the floor and each other")
			left_lift = left_lift or a.y > .16
			right_lift = right_lift or b.y > .16
			support = support or minf(a.y, b.y) < .091
			var grip: Vector3 = actor.rifle.to_local(actor.right_hand.global_position)
			check(grip.distance_to(Vector3(.017, -.065, .067)) < .001, "hand follows prop")
		check(left_lift and right_lift and support, "alternating strides " + str(direction))
	actor.position += Vector3(20, 0, 0)
	for i in 60:
		tick(actor, 4)
	check(absf(actor.right_foot.global_position.y - .09) < .001, "stationary replica settles despite stale speed")


func test_effects(actor: Node3D) -> void:
	var other: Node3D = load(RIG).new()
	root.add_child(other)
	other.setup(actor.gender, actor.skin, actor.bot_tier)
	check(actor.torso.get_node("Suit").mesh == other.torso.get_node("Suit").mesh, "reused mesh")
	actor.flash_damage(false)
	actor.start_windup(.5)
	tick(actor, 0)
	check(actor._muzzle_charge.visible and actor._glow_materials[0].emission_enabled, "charge and optics")
	check(
		actor._flash_materials[0].emission_enabled and not other._flash_materials[0].emission_enabled,
		"private flash"
	)
	actor.play_death_collapse()
	actor._death_tween.custom_step(1.0)
	check(actor.is_dead() and actor.torso.position.y < .25 and not actor._muzzle_charge.visible, "collapse")
	actor.reset_pose()
	check(not actor.is_dead() and not actor._flash_materials[0].emission_enabled, "no stale effect")
	check(actor.get_head_world_position().is_equal_approx(Vector3.UP * 1.62), "respawn restores head")
	check(actor.left_leg.position.z == 0.0, "respawn restores hips")
