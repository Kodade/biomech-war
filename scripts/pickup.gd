extends Area3D
## Contested map pickup crate (RPG, Bulletproof Vest, or Ammo Crate).
## Rotates and glows when active; hides and respawns on a timer after collection.

enum PickupType { RPG, VEST, AMMO }

@export var pickup_type: PickupType = PickupType.AMMO
@export var respawn_time: float = 20.0

var _active: bool = true
var _mesh: MeshInstance3D
var _light: OmniLight3D
var _respawn_gen: int = 0


func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func _is_host() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_host"):
		return nm.is_host()
	return true


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_build_visuals()


func _process(delta: float) -> void:
	if _active and _mesh:
		_mesh.rotate_y(delta * 1.4)


func _build_visuals() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.2, 1.2)
	shape.shape = box
	add_child(shape)

	_mesh = MeshInstance3D.new()
	var mesh_box := BoxMesh.new()
	mesh_box.size = Vector3(0.75, 0.45, 0.75)
	_mesh.mesh = mesh_box
	_mesh.position = Vector3(0, 0.55, 0)

	var mat := StandardMaterial3D.new()
	var glow_color := Color(0.25, 0.85, 0.45)
	match pickup_type:
		PickupType.RPG:
			glow_color = Color(1.0, 0.25, 0.18)
			respawn_time = 60.0
		PickupType.VEST:
			glow_color = Color(0.2, 0.65, 1.0)
			respawn_time = 35.0
		PickupType.AMMO:
			glow_color = Color(1.0, 0.78, 0.2)
			respawn_time = 20.0

	mat.albedo_color = glow_color * 0.5
	mat.metallic = 0.7
	mat.roughness = 0.3
	mat.emission_enabled = true
	mat.emission = glow_color
	mat.emission_energy_multiplier = 1.6
	_mesh.material_override = mat
	add_child(_mesh)

	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.8, 0)
	_light.light_color = glow_color
	_light.light_energy = 1.8
	_light.omni_range = 5.0
	add_child(_light)


func _on_body_entered(body: Node3D) -> void:
	if not _active:
		return
	if not body.has_method("collect_pickup"):
		return
	# In multiplayer, only the locally-controlled player triggers collection for themselves.
	if body.has_method("is_local_authority") and not body.is_local_authority():
		return
	var type_key: String = ["rpg", "vest", "ammo"][pickup_type]
	if body.collect_pickup(type_key):
		if _is_multiplayer():
			_rpc_set_active.rpc(false)
		else:
			_set_active(false)
			_schedule_respawn()


@rpc("any_peer", "call_local", "reliable")
func _rpc_set_active(state: bool) -> void:
	_set_active(state)
	# Host owns the authoritative respawn timer so pickups still respawn if a client disconnects.
	if not state and _is_multiplayer() and _is_host():
		_schedule_respawn()


func _schedule_respawn() -> void:
	_respawn_gen += 1
	var gen: int = _respawn_gen
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = respawn_time
	t.autostart = true
	t.timeout.connect(_on_respawn_timeout.bind(gen, t))
	add_child(t)


func _on_respawn_timeout(gen: int, t: Timer) -> void:
	t.queue_free()
	if not _active and _respawn_gen == gen:
		if _is_multiplayer():
			_rpc_set_active.rpc(true)
		else:
			_set_active(true)


func _set_active(state: bool) -> void:
	_active = state
	if _mesh:
		_mesh.visible = state
	if _light:
		_light.visible = state
