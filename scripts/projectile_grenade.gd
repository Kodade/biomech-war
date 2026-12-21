extends RigidBody3D

const Kit := preload("res://scripts/realism/throw_kit.gd")
const Rollout := preload("res://scripts/realism/rollout.gd")
const Combat := preload("res://scripts/combat_authority.gd")
## Physical throwable for Frag Grenade (splash damage) and Flashbang (blind/stun).

const FxManagerScript := preload("res://scripts/fx_manager.gd")

var is_flashbang: bool = false
var fuse_time: float = 2.5
var blast_radius: float = 5.5
var max_damage: float = 105.0
var thrower: Node3D = null


func _ready() -> void:
	mass = 0.6
	_build_visuals()
	get_tree().create_timer(fuse_time).timeout.connect(_detonate)


func _build_visuals() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.12
	shape.shape = sphere
	add_child(shape)

	if Rollout.enabled():
		add_child(_airborne_model())
		return

	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.07
	cyl.bottom_radius = 0.07
	cyl.height = 0.18
	mesh.mesh = cyl

	var mat := StandardMaterial3D.new()
	if is_flashbang:
		mat.albedo_color = Color(0.85, 0.9, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.4, 0.75, 1.0)
		mat.emission_energy_multiplier = 1.5
	else:
		mat.albedo_color = Color(0.22, 0.35, 0.2)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.25, 0.1)
		mat.emission_energy_multiplier = 1.2
	mesh.material_override = mat
	add_child(mesh)


func _airborne_model() -> Node3D:
	if is_flashbang:
		return Kit.airborne("flashbang", Color(.4, .75, 1), 1.5)
	return Kit.airborne("frag", Color(1, .25, .1), 1.2)


# Only presentation crosses the network. Damage and blindness stay on their
# existing gameplay paths. Projectiles themselves have no matching remote node.
class DetonationEffects extends Node:
	func broadcast(origin: Vector3, radius: float, flash: bool) -> void:
		if not multiplayer.is_server() or not Combat.in_arena(origin):
			return
		present(origin, radius, flash)
		var network := get_node_or_null("/root/NetworkManager")
		if network == null or not network.is_multiplayer_active():
			return
		# Dedicated servers have no local player or presentation node.
		for peer in multiplayer.get_peers():
			if network.players.has(peer):
				present.rpc_id(peer, origin, radius, flash)

	@rpc("authority", "call_remote", "unreliable")
	func present(origin: Vector3, radius: float, flash: bool) -> void:
		if not Combat.in_arena(origin) or not is_finite(radius):
			return
		var scene := get_tree().current_scene
		if scene == null:
			return
		var audio := get_node_or_null("/root/AudioManager")
		if flash:
			var light := OmniLight3D.new()
			light.light_color = Color(0.95, 0.98, 1.0)
			# Local presentation only. Keep the same radius and 200 ms cue.
			var comfort = get_node("/root/ProfileManager").comfort
			light.light_energy = 0.6 if comfort.dark_flash else 12.0
			light.omni_range = 18.0
			scene.add_child(light)
			light.global_position = origin
			get_tree().create_timer(0.2).timeout.connect(light.queue_free)
			if audio != null:
				audio.play_3d("flash_crack", origin, 2.0, 1.0, 80.0)
		else:
			FxManagerScript.spawn_explosion_fx(scene, origin, clampf(radius, 0.1, 6.0))
			if audio != null:
				audio.play_3d("explosion", origin, 6.0, 1.0, 140.0)


static func effects_for(arena: Node) -> DetonationEffects:
	var effects := arena.get_node_or_null("DetonationEffects") as DetonationEffects
	if effects == null:
		effects = DetonationEffects.new()
		effects.name = "DetonationEffects"
		arena.add_child(effects)
	return effects


# Layer 1 includes movement capsules and other grenades. Skip dynamic bodies
# and continue the same ray so they can neither shield a target nor mask a wall.
static func has_cover(source: Node3D, origin: Vector3, point: Vector3) -> bool:
	var space := source.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, point, 1)
	var excluded: Array[RID] = []
	while true:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return false
		if not (hit.collider is CharacterBody3D or hit.collider is RigidBody3D):
			return true
		excluded.append(hit.rid)
		query.exclude = excluded
	return false


func _detonate() -> void:
	var origin := global_position
	var effects := effects_for(get_tree().current_scene)
	effects.broadcast(origin, blast_radius, is_flashbang)
	if is_flashbang:
		_apply_flashbang(origin)
	else:
		_apply_frag(origin)
	queue_free()


func _apply_frag(origin: Vector3) -> void:
	var shot := Combat.ShotResult.new()
	for target in get_tree().get_nodes_in_group("damageable"):
		if not target is Node3D:
			continue
		var point: Vector3 = target.global_position + Vector3.UP
		var dist := origin.distance_to(point)
		if dist <= blast_radius and not has_cover(self, origin, point):
			var falloff := 1.0 - (dist / blast_radius) * 0.75
			if target.has_method("apply_damage"):
				if thrower and thrower.has_method("set_last_attack_context"):
					thrower.set_last_attack_context("FRAG GRENADE", false)
				shot.apply(target, max_damage * falloff, false, true, thrower)
	shot.finish(thrower)


func _apply_flashbang(origin: Vector3) -> void:
	for target in get_tree().get_nodes_in_group("damageable"):
		if not target is Node3D:
			continue
		var point: Vector3 = target.global_position + Vector3.UP * 1.4
		var dist := origin.distance_to(point)
		if dist <= 16.0 and target.has_method("apply_flashbang") and not has_cover(self, origin, point):
			var intensity: float = clampf(1.0 - (dist / 16.0) * 0.65, 0.25, 1.0)
			target.apply_flashbang(origin, intensity)
