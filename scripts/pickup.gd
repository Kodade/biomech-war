extends Area3D
## Contested map pickup crate (RPG, Bulletproof Vest, or Ammo Crate).
## Rotates and glows when active; hides and respawns on a timer after collection.
##
## Collision: pickups live on their own non-combat physics layer (layer 6) so weapon
## raycasts and projectiles never hit them, and their shape + monitoring are switched off
## entirely while collected/respawning.
##
## Multiplayer: claims are HOST-AUTHORITATIVE. A client that walks into a crate only
## *requests* it; the host atomically awards the crate to the first request, broadcasts
## the consumption to everyone, then tells the winner to apply the benefit. Two players
## touching the crate on the same frame can therefore never both collect it.

const PBR = preload("res://scripts/pbr_materials.gd")

enum PickupType { RPG, VEST, AMMO, ROCKET_ONLY, PLASMA_ONLY }

@export var pickup_type: PickupType = PickupType.AMMO
@export var respawn_time: float = 20.0

var _active: bool = true
var _mesh: MeshInstance3D
var _light: OmniLight3D
var _respawn_gen: int = 0
var _shape: CollisionShape3D
## Client-side: true while our claim request is in flight (prevents request spam).
var _claim_pending: bool = false
## Host-side: peer id that won the current claim (only it may hand the crate back).
var _claim_winner: int = 0
## Host-side: msec of each peer's last claim request (spam guard).
var _last_claim_msec: Dictionary = {}

## v0.3.1 (Finding #13): the host only honours a claim from a peer whose LIVING operator is
## standing at the crate in the host's own copy of the world. The trigger box is 1.2 m and
## the capsule radius 0.4 m; the rest is slack for ~20 Hz transform sync and interpolation.
const CLAIM_MAX_DISTANCE: float = 3.5
const CLAIM_COOLDOWN_MSEC: int = 250

## Layer 6 = pickups (non-combat). Must match WeaponManager.PICKUP_LAYER.
const PICKUP_LAYER: int = 1 << 5
## Pickups only need to *detect* player capsules, which live on layer 1.
const PLAYER_BODY_MASK: int = 1 << 0


func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func _is_host() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_host"):
		return nm.is_host()
	return true


func _ready() -> void:
	collision_layer = PICKUP_LAYER
	collision_mask = PLAYER_BODY_MASK
	monitorable = false  # nothing needs to detect the crate itself
	body_entered.connect(_on_body_entered)
	_build_visuals()


func _process(delta: float) -> void:
	if _active and _mesh:
		_mesh.rotate_y(delta * 1.4)


func _build_visuals() -> void:
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.2, 1.2)
	_shape.shape = box
	add_child(_shape)

	_mesh = MeshInstance3D.new()
	var mesh_box := BoxMesh.new()
	_mesh.mesh = mesh_box
	_mesh.position = Vector3(0, 0.55, 0)

	var mat := StandardMaterial3D.new()
	var glow_color := Color(0.25, 0.85, 0.45)
	match pickup_type:
		PickupType.PLASMA_ONLY:
			glow_color = Color("b480ff")
			respawn_time = 60.0
		PickupType.RPG, PickupType.ROCKET_ONLY:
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
	_mesh.material_override = PBR.surface("polymer", Color("515760"), 0.48, 0.58)
	# All trim rotates and hides with the body. Keep both signal bands
	# visible from every side, even when the silhouette turns edge-on.
	var shell := _mesh.material_override
	match pickup_type:
		PickupType.PLASMA_ONLY:
			mesh_box.size = Vector3(0.38, 0.7, 0.38)
			for y in [-0.24, 0.0, 0.24]:
				_trim(_box(Vector3(0.52, 0.07, 0.52)), Vector3(0, y, 0), shell)
		PickupType.RPG, PickupType.ROCKET_ONLY:
			mesh_box.size = Vector3(0.4, 0.62, 0.4)
			var nose := CylinderMesh.new()
			nose.radial_segments = 8
			nose.bottom_radius = 0.28
			nose.top_radius = 0.045
			nose.height = 0.3
			_trim(nose, Vector3(0, 0.46, 0), shell)
			_trim(_box(Vector3(0.76, 0.16, 0.19)), Vector3(0, -0.3, 0), shell)
			_trim(_box(Vector3(0.19, 0.15, 0.76)), Vector3(0, -0.3, 0), shell)
		PickupType.VEST:
			mesh_box.size = Vector3(0.72, 0.56, 0.44)
			var strap := _box(Vector3(0.17, 0.2, 0.4))
			for x in [-0.22, 0.22]:
				_trim(strap, Vector3(x, 0.38, 0), shell)
		PickupType.AMMO:
			mesh_box.size = Vector3(0.94, 0.36, 0.62)
			_trim(_box(Vector3(1, 0.07, 0.68)), Vector3(0, 0.215, 0), shell)
			_trim(_box(Vector3(0.38, 0.08, 0.13)), Vector3(0, 0.29, 0), shell)
	var band := _box(Vector3(mesh_box.size.x + 0.008, 0.04, mesh_box.size.z + 0.008))
	for side in [-1, 1]:
		_trim(band, Vector3(0, side * mesh_box.size.y * 0.32, 0), mat)
	add_child(_mesh)

	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.8, 0)
	_light.light_color = glow_color
	_light.light_energy = 0.48
	_light.light_cull_mask = 1
	_light.omni_range = 5.0
	add_child(_light)


func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


func _trim(mesh: Mesh, offset: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = offset
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.add_child(part)


func _type_key() -> String:
	return ["rpg", "vest", "ammo", "rocket_only", "plasma_only"][pickup_type]


func _on_body_entered(body: Node3D) -> void:
	if not _active:
		return
	if not body.has_method("collect_pickup"):
		return
	# Only the locally-controlled player triggers collection for themselves.
	if body.has_method("is_local_authority") and not body.is_local_authority():
		return
	# Don't burn a vest on someone already at full armor (collect_pickup would refuse).
	if pickup_type == PickupType.VEST and "armor" in body and float(body.get("armor")) >= 100.0:
		return

	if not _is_multiplayer():
		if body.collect_pickup(_type_key()):
			_set_active(false)
			_schedule_respawn()
		return

	if _is_host():
		_host_try_claim(multiplayer.get_unique_id())
	elif not _claim_pending:
		_claim_pending = true
		_rpc_request_claim.rpc_id(1)


## Client -> Host: "I touched this crate, may I have it?"
@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_claim() -> void:
	if not _is_multiplayer() or not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	var now: int = Time.get_ticks_msec()
	if now - int(_last_claim_msec.get(sender, -100000)) < CLAIM_COOLDOWN_MSEC:
		_rpc_claim_rejected.rpc_id(sender)
		return
	_last_claim_msec[sender] = now
	if not _host_claim_plausible(sender):
		_rpc_claim_rejected.rpc_id(sender)
		return
	_host_try_claim(sender)


## Host only: true when `peer`'s operator exists, is alive, the match is running, and it is
## standing at this crate (host-side position, not anything the client claims).
func _host_claim_plausible(peer: int) -> bool:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("is_match_active") and not mm.is_match_active():
		return false
	var player: Node3D = _find_player_for_peer(peer)
	if player == null:
		return false
	if player.has_method("is_dead") and bool(player.call("is_dead")):
		return false
	if pickup_type == PickupType.VEST and "armor" in player and float(player.get("armor")) >= 100.0:
		return false
	return player.global_position.distance_to(global_position) <= CLAIM_MAX_DISTANCE


func _find_player_for_peer(peer: int) -> Node3D:
	for node in get_tree().get_nodes_in_group("player"):
		if node is Node3D and "peer_id" in node and int(node.get("peer_id")) == peer:
			return node as Node3D
	return null


## Host only. The single place a crate changes hands: the first claim while active wins,
## every later claim (including a simultaneous one) is rejected.
func _host_try_claim(peer: int) -> void:
	if not _active:
		if peer != multiplayer.get_unique_id():
			_rpc_claim_rejected.rpc_id(peer)
		return
	# Consume atomically on the host first, then replicate to every peer.
	_claim_winner = peer
	_rpc_set_active.rpc(false)
	if peer == multiplayer.get_unique_id():
		_rpc_grant_claim()
	else:
		# v0.3.1: tell the winner's host-side proxy what it was awarded, so the host only
		# accepts the follow-up armor report for a vest it actually granted.
		var winner: Node3D = _find_player_for_peer(peer)
		if winner != null and winner.has_method("host_note_pickup_grant"):
			winner.call("host_note_pickup_grant", _type_key())
		_rpc_grant_claim.rpc_id(peer)


## Host -> winning peer: apply the pickup benefit to your local player.
@rpc("authority", "call_remote", "reliable")
func _rpc_grant_claim() -> void:
	# Defence in depth: "authority" already limits this to the host (the crate's authority).
	if _is_multiplayer() and not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return
	_claim_pending = false
	var me := _find_local_player()
	if me != null and me.collect_pickup(_type_key()):
		return
	# Claim won but the benefit couldn't be applied (died in transit...): hand it back.
	if _is_host():
		_host_release_claim()
	else:
		_rpc_release_claim.rpc_id(1)


## Host -> losing peer: someone else got there first.
@rpc("authority", "call_remote", "reliable")
func _rpc_claim_rejected() -> void:
	_claim_pending = false


## Winner -> Host: the benefit could not be applied, put the crate back.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_release_claim() -> void:
	if _is_host() and multiplayer.get_remote_sender_id() == _claim_winner:
		_host_release_claim()


func _host_release_claim() -> void:
	if not _active:
		_claim_winner = 0
		_respawn_gen += 1  # cancel the pending respawn timer
		_rpc_set_active.rpc(true)


func _find_local_player() -> Node:
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("is_local_authority") and node.is_local_authority() \
				and node.has_method("collect_pickup"):
			return node
	return null


## Host -> everyone (including itself): crate consumed / respawned.
@rpc("authority", "call_local", "reliable")
func _rpc_set_active(state: bool) -> void:
	# Only the host may consume / respawn crates (sender 0 = the host's own call_local).
	var sender: int = multiplayer.get_remote_sender_id()
	if _is_multiplayer() and sender != 0 and sender != 1:
		return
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
			if _is_host():
				_rpc_set_active.rpc(true)
		else:
			_set_active(true)


func _set_active(state: bool) -> void:
	_active = state
	if not state:
		_claim_pending = false
	if _mesh:
		_mesh.visible = state
	if _light:
		_light.visible = state
	# Fully switch off detection while inactive. Deferred because this can run inside a
	# physics callback (body_entered). Re-enabling also re-fires body_entered for anyone
	# already standing on the spawn point.
	if _shape:
		_shape.set_deferred("disabled", not state)
	set_deferred("monitoring", state)
