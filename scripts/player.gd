extends CharacterBody3D
## First-person Tactical-Arcade Player Controller for BioMech War.
## Equal hitbox & movement speed regardless of Man/Woman or Skin choice.

const WeaponManagerScript := preload("res://scripts/weapon_manager.gd")
const HudScript := preload("res://scripts/hud.gd")
const CharacterRigScript := preload("res://scripts/character_rig.gd")

const WALK_SPEED: float = 6.2
const SPRINT_SPEED: float = 9.2
const CROUCH_SPEED: float = 3.6
const JUMP_VELOCITY: float = 5.4
const MOUSE_SENSITIVITY: float = 0.0022
## Camera field of view per aim state, plus the mouse slow-down while looking through the M24 scope.
const HIP_FOV: float = 78.0
const ADS_FOV: float = 56.0
const SCOPED_FOV: float = 22.0
const SCOPED_SENSITIVITY_MULT: float = 0.35
const ADS_SENSITIVITY_MULT: float = 0.60
const GAMEPAD_SENSITIVITY_DEFAULT: float = 2.6
const GAMEPAD_DEADZONE_DEFAULT: float = 0.16
const RESPAWN_DELAY: float = 3.0
const SPAWN_PROTECT_DURATION: float = 2.5
const NET_SYNC_INTERVAL: float = 0.05  # ~20 Hz transform sync in multiplayer
## v0.2.1: largest single hit the host accepts from a client (RPG direct hit = 125).
const MAX_NET_HIT_DAMAGE: float = 130.0
## v0.2.1: minimum seconds between client vest-pickup reports the host will honour.
const VEST_REPORT_COOLDOWN: float = 1.0
const REMOTE_HEAD_HEIGHT: float = 1.62
## Weapon viewmodel hip position (mirrors weapon_manager.gd _hip_pos). The first-person
## sleeves are authored relative to this so they ride along with ADS / recoil / reload.
const FP_HIP_POS: Vector3 = Vector3(0.26, -0.22, -0.45)

# Multiplayer identity (configured by arena map script before add_child)
var peer_id: int = 1
var display_name: String = "YOU"
var remote_gender: String = "Man"
var remote_skin: String = "Human Resistance"
## Team ID for Team Deathmatch ("resistance" or "biomech"). Empty string = FFA mode.
var team_id: String = ""

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var hp: float = 100.0
var armor: float = 0.0
var spawn_position: Vector3 = Vector3(0, 2, 18)

var head_pivot: Node3D
var camera: Camera3D
var weapon_manager: Node3D
var hud: CanvasLayer
var _collider: CollisionShape3D
var _footstep_timer: float = 0.0
var _last_attack_weapon: String = "AR-15"
var _last_attack_headshot: bool = false
var _fp_sleeves: Node3D  # cosmetic first-person forearms (Milestone 3B)
var _dead: bool = false
var _respawn_timer: float = 0.0
var _coop_can_respawn: bool = true
var _last_killer_name: String = "BIOMECH"
var _paused: bool = false
var _match_ended: bool = false
var _is_scoped: bool = false  # true while ADS through the M24 Sniper scope
var _flashlight: SpotLight3D = null
var _flashlight_on: bool = true
var _spawn_protect_timer: float = SPAWN_PROTECT_DURATION
## Tracks whether the player's most recent input came from a gamepad (drives dynamic HUD hints).
var using_gamepad: bool = false

# Remote-player visual rig & network interpolation state (Milestone 5B)
var _remote_rig: CharacterRigScript = null
var _remote_head_area: Area3D = null
var _remote_head_shape: CollisionShape3D = null
var _name_label: Label3D = null
var _net_sync_timer: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_target_pitch: float = 0.0
var _net_move_speed: float = 0.0
var _last_vest_report_msec: int = -100000

# ---------------------------------------------------------------------------
# v0.2.1 authority model (multiplayer)
#   - The HOST owns every operator's hp / armor / death / respawn and all scoring.
#     Damage dealt on a client is sent to the host as a request (rpc_take_damage); the
#     host resolves the attacker from the sender's peer id, clamps the amount, applies the
#     armor / HP rules, and tells the victim's machine the result (_rpc_owner_hit).
#   - Every death is processed exactly once, on the host: it records the kill, spends a
#     Co-op squad life (replicated to every peer), and sends the respawn-or-defeat decision
#     to the victim (_rpc_owner_die). The host also times and triggers the respawn.
#   - Each owner still drives its own movement / aim and plays its own hit flash, sounds
#     and HUD effects locally, so the game stays responsive.
#   - Host -> owner RPCs live on this node, whose multiplayer authority is the OWNER, so they
#     are "any_peer" and verify multiplayer.get_remote_sender_id() == 1 themselves.
# ---------------------------------------------------------------------------


func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func is_local_authority() -> bool:
	if not _is_multiplayer():
		return true
	return peer_id == multiplayer.get_unique_id()


## True where combat outcomes are decided: the solo game or the multiplayer host.
func _is_server_side() -> bool:
	return not _is_multiplayer() or multiplayer.is_server()


## True when a host -> owner RPC really came from the host (peer 1).
func _sent_by_host() -> bool:
	return multiplayer.get_remote_sender_id() == 1


## v0.2.1: stable scoreboard id for this operator ("peer:<id>"). The callsign is display-only.
func get_entity_id() -> String:
	return "peer:%d" % peer_id


func is_dead() -> bool:
	return _dead


func get_team_id() -> String:
	return team_id


func _is_tdm() -> bool:
	return GameConfig.has_method("is_tdm") and bool(GameConfig.call("is_tdm"))


func _is_coop() -> bool:
	return GameConfig.has_method("is_coop") and bool(GameConfig.call("is_coop"))


func _is_friendly_fire() -> bool:
	var raw_ff: Variant = GameConfig.get("friendly_fire")
	if raw_ff is bool:
		return bool(raw_ff)
	return false


func _get_node_team(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node.has_method("get_team_id"):
		return String(node.call("get_team_id"))
	if "team_id" in node:
		return String(node.get("team_id"))
	return ""


func _resolve_team_id() -> void:
	if _is_coop():
		team_id = "resistance"
		return
	if not _is_tdm():
		team_id = ""
		return
	if _is_multiplayer():
		var nm: Node = get_node_or_null("/root/NetworkManager")
		if nm != null and nm.has_method("get_player_team"):
			var raw_net_team: Variant = nm.call("get_player_team", peer_id)
			if raw_net_team is String and String(raw_net_team) != "":
				team_id = String(raw_net_team)
				return
	if is_local_authority() and team_id == "":
		var raw_cfg_team: Variant = GameConfig.get("player_team")
		if raw_cfg_team is String and String(raw_cfg_team) != "":
			team_id = String(raw_cfg_team)
		else:
			team_id = "resistance"


func is_flashlight_on() -> bool:
	return _flashlight_on


func is_spawn_protected() -> bool:
	return _spawn_protect_timer > 0.0 and not _dead


func get_spawn_protect_remaining() -> float:
	return _spawn_protect_timer if not _dead else 0.0


func _get_mouse_sensitivity() -> float:
	var sens: Variant = GameConfig.get("mouse_sensitivity")
	if sens is float or sens is int:
		return clampf(float(sens), 0.0004, 0.01)
	return MOUSE_SENSITIVITY


func _get_base_fov() -> float:
	var cfg_fov: Variant = GameConfig.get("base_fov")
	if cfg_fov is float or cfg_fov is int:
		return clampf(float(cfg_fov), 60.0, 110.0)
	return HIP_FOV


func _get_gamepad_sensitivity() -> float:
	var sens: Variant = GameConfig.get("gamepad_sensitivity")
	if sens is float or sens is int:
		return clampf(float(sens), 0.4, 8.0)
	return GAMEPAD_SENSITIVITY_DEFAULT


func _get_gamepad_deadzone() -> float:
	var dz: Variant = GameConfig.get("gamepad_deadzone")
	if dz is float or dz is int:
		return clampf(float(dz), 0.04, 0.45)
	return GAMEPAD_DEADZONE_DEFAULT


func _is_invert_y() -> bool:
	var raw_inv: Variant = GameConfig.get("invert_y")
	if raw_inv is bool:
		return bool(raw_inv)
	return false


func _rumble(weak: float, strong: float, duration: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var joypads: PackedInt32Array = Input.get_connected_joypads()
	if joypads.is_empty():
		return
	Input.start_joy_vibration(
		int(joypads[0]),
		clampf(weak, 0.0, 1.0),
		clampf(strong, 0.0, 1.0),
		maxf(0.01, duration)
	)


func _on_weapon_fired(_recoil_amount: float) -> void:
	_rumble(0.12, 0.22, 0.06)


func _toggle_flashlight() -> void:
	_flashlight_on = not _flashlight_on
	if _flashlight != null:
		_flashlight.visible = _flashlight_on and not _dead


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("player")
	spawn_position = global_position
	_net_target_pos = global_position
	_net_target_yaw = rotation.y
	_spawn_protect_timer = SPAWN_PROTECT_DURATION
	_resolve_team_id()
	_register_scoreboard_entity()

	if is_local_authority():
		_build_player_nodes()
		_connect_match_manager()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_build_remote_nodes()


func _exit_tree() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.match_ended.is_connected(_on_match_ended):
		mm.match_ended.disconnect(_on_match_ended)


func _connect_match_manager() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm == null:
		return
	if not mm.is_match_active():
		mm.start_match()
		_register_scoreboard_entity()
	if not mm.match_ended.is_connected(_on_match_ended):
		mm.match_ended.connect(_on_match_ended)


## v0.2.1: every operator node (local AND remote) registers its own scoreboard row keyed by
## peer id, so two operators sharing a callsign get two rows on every peer.
func _register_scoreboard_entity() -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm == null:
		return
	if mm.has_method("register_entity"):
		mm.call("register_entity", get_entity_id(), display_name, team_id, peer_id)
	else:
		mm.call("register_combatant", display_name, team_id)


## Scoreboard display label for this operator (disambiguated, e.g. "OPERATOR #2").
func _get_scoreboard_label() -> String:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("get_entity_display_name"):
		var label: String = String(mm.call("get_entity_display_name", get_entity_id()))
		if label != "":
			return label
	return display_name


func _build_remote_nodes() -> void:
	# Standardized fair PvP capsule collider (identical for all genders & skins).
	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	_collider.shape = cap
	_collider.position = Vector3(0, 0.9, 0)
	add_child(_collider)

	# Articulated third-person character rig configured with this peer's cosmetics.
	_remote_rig = CharacterRigScript.new()
	_remote_rig.name = "CharacterRig"
	add_child(_remote_rig)
	_remote_rig.setup(remote_gender, remote_skin)

	# Dedicated headshot Area3D (2x damage, bypasses vest armor).
	# Must remain a DIRECT child of Player so weapon_manager's get_parent().apply_damage() works.
	# Lives on the dedicated hitbox layer 5 (WeaponManager.HITBOX_LAYER) so hitscan can query
	# it separately from the movement capsule that overlaps it; also kept on layer 1 so
	# plasma bolts (which sweep layer 1) still register headshots. It never monitors.
	_remote_head_area = Area3D.new()
	_remote_head_area.name = "HeadHitbox"
	_remote_head_area.add_to_group("head_hitbox")
	_remote_head_area.collision_layer = (1 << 0) | (1 << 4)
	_remote_head_area.collision_mask = 0
	_remote_head_area.monitoring = false
	_remote_head_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.26
	_remote_head_shape.shape = sphere
	_remote_head_area.position = Vector3(0, REMOTE_HEAD_HEIGHT, 0)
	_remote_head_area.add_child(_remote_head_shape)
	add_child(_remote_head_area)

	# Floating callsign above the remote player's head.
	_name_label = Label3D.new()
	_name_label.name = "CallsignLabel"
	_name_label.text = _get_scoreboard_label()
	_name_label.position = Vector3(0, 2.08, 0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = false
	_name_label.font_size = 36
	_name_label.pixel_size = 0.005
	_name_label.outline_size = 8
	if team_id == "resistance":
		_name_label.modulate = Color(0.278, 0.761, 1.0)  # #47C2FF Resistance blue
	elif team_id == "biomech":
		_name_label.modulate = Color(1.0, 0.165, 0.122)  # #FF2A1F Biomech crimson
	else:
		_name_label.modulate = Color(0.85, 0.95, 1.0)
	add_child(_name_label)


func _build_player_nodes() -> void:
	# Standardized fair PvP capsule collider
	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	_collider.shape = cap
	_collider.position = Vector3(0, 0.9, 0)
	add_child(_collider)

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, 1.6, 0)
	add_child(head_pivot)

	camera = Camera3D.new()
	camera.fov = _get_base_fov()
	head_pivot.add_child(camera)

	# Tactical weapon-mounted flashlight (starts ON; toggle with [L])
	_flashlight = SpotLight3D.new()
	_flashlight.name = "TacticalFlashlight"
	_flashlight.light_color = Color(0.88, 0.95, 1.0)
	_flashlight.light_energy = 3.2
	_flashlight.spot_range = 34.0
	_flashlight.spot_angle = 32.0
	_flashlight.spot_attenuation = 1.1
	_flashlight.shadow_enabled = false
	_flashlight.visible = _flashlight_on
	camera.add_child(_flashlight)

	weapon_manager = Node3D.new()
	weapon_manager.set_script(WeaponManagerScript)
	camera.add_child(weapon_manager)

	hud = CanvasLayer.new()
	hud.set_script(HudScript)
	add_child(hud)

	weapon_manager.weapon_updated.connect(hud.update_weapon)
	weapon_manager.hit_confirmed.connect(hud.show_hitmarker)
	weapon_manager.weapon_fired.connect(hud.bloom_crosshair)
	weapon_manager.weapon_fired.connect(_on_weapon_fired)
	weapon_manager.scope_toggled.connect(_on_scope_toggled)
	hud.resume_requested.connect(_on_resume_requested)
	weapon_manager.setup(camera, self)
	_last_attack_weapon = weapon_manager.get_current_weapon_name()
	hud.update_vitals(hp, armor)

	_build_fp_sleeves()


# ---------------------------------------------------------------------------
# First-person forearm sleeves (Milestone 3B) — COSMETIC ONLY.
# Two forearms sit at the lower-left / lower-right of the screen, below the weapon
# viewmodel, styled from GameConfig.character_gender / character_skin. They have no
# collision and never touch the fair-PvP capsule above.
# ---------------------------------------------------------------------------
func _build_fp_sleeves() -> void:
	_fp_sleeves = Node3D.new()
	_fp_sleeves.name = "FPSleeves"
	camera.add_child(_fp_sleeves)

	var is_woman := GameConfig.character_gender == "Woman"
	var is_biomech := GameConfig.character_skin == "Biomech Infiltrator"
	var radius: float = 0.042 if is_woman else 0.05  # slimmer forearm silhouette for Woman

	var sleeve_mat: StandardMaterial3D
	var cuff_mat: StandardMaterial3D
	var hand_mat: StandardMaterial3D
	var led_mat: StandardMaterial3D = null
	if is_biomech:
		sleeve_mat = _fp_mat(Color(0.74, 0.76, 0.8), 1.0, 0.18)   # chrome cybernetic forearm
		cuff_mat = _fp_mat(Color(0.1, 0.1, 0.11), 0.45, 0.55)    # dark synthetic plating
		hand_mat = _fp_mat(Color(0.6, 0.62, 0.66), 1.0, 0.25)    # chrome fingers
		led_mat = _fp_mat(Color(1.0, 0.08, 0.06), 0.0, 0.5)
		led_mat.emission_enabled = true
		led_mat.emission = Color(1.0, 0.08, 0.06)
		led_mat.emission_energy_multiplier = 3.5
	else:
		sleeve_mat = _fp_mat(Color(0.24, 0.27, 0.2), 0.0, 0.9)    # tactical olive sleeve
		cuff_mat = _fp_mat(Color(0.2, 0.23, 0.27), 0.0, 0.85)    # slate cuff
		hand_mat = _fp_mat(Color(0.07, 0.07, 0.07), 0.0, 0.8)    # black tactical glove

	# Right hand on the pistol grip, elbow dropping to the lower-right corner.
	_add_fp_forearm(Vector3(0.26, -0.28, -0.36), Vector3(0.38, -0.44, -0.1),
		radius, sleeve_mat, cuff_mat, hand_mat, led_mat, is_biomech)
	# Left hand under the handguard, elbow dropping to the lower-left.
	_add_fp_forearm(Vector3(0.24, -0.27, -0.62), Vector3(0.0, -0.46, -0.4),
		radius, sleeve_mat, cuff_mat, hand_mat, led_mat, is_biomech)


func _add_fp_forearm(hand_pos: Vector3, elbow_pos: Vector3, radius: float,
		sleeve_mat: StandardMaterial3D, cuff_mat: StandardMaterial3D,
		hand_mat: StandardMaterial3D, led_mat: StandardMaterial3D, is_biomech: bool) -> void:
	var arm := Node3D.new()
	# Local -Z points from the hand back toward the elbow.
	arm.transform = Transform3D(Basis.looking_at(elbow_pos - hand_pos, Vector3.UP), hand_pos)
	_fp_sleeves.add_child(arm)
	var length := hand_pos.distance_to(elbow_pos) + 0.08  # runs slightly off-screen

	var fore := CylinderMesh.new()
	fore.top_radius = radius * (0.8 if is_biomech else 1.0)
	fore.bottom_radius = radius * (0.95 if is_biomech else 1.15)
	fore.height = length
	fore.radial_segments = 12
	_fp_part(arm, fore, Vector3(0, 0, -length * 0.5), Vector3(-PI * 0.5, 0, 0), sleeve_mat)

	# Cuff / synthetic plate ring near the wrist.
	var cuff := CylinderMesh.new()
	cuff.top_radius = radius * 1.18
	cuff.bottom_radius = radius * 1.18
	cuff.height = 0.07 if not is_biomech else 0.12
	cuff.radial_segments = 12
	_fp_part(arm, cuff, Vector3(0, 0, -0.07 if not is_biomech else -0.14), Vector3(-PI * 0.5, 0, 0), cuff_mat)

	# Hand / glove block wrapping the grip.
	var hand := BoxMesh.new()
	hand.size = Vector3(radius * 1.9, radius * 1.5, 0.09)
	_fp_part(arm, hand, Vector3(0, 0, 0.01), Vector3.ZERO, hand_mat)

	# Subtle crimson wrist LED for Biomech Infiltrators.
	if led_mat != null:
		var led := BoxMesh.new()
		led.size = Vector3(0.018, 0.008, 0.03)
		_fp_part(arm, led, Vector3(0, radius * 1.2, -0.06), Vector3.ZERO, led_mat)


## M24 scope on/off: show the HUD optic overlay and hide the first-person sleeves.
## (weapon_manager hides its own viewmodel; FOV + mouse sensitivity react in the input/physics code.)
func _on_scope_toggled(scoped: bool) -> void:
	_is_scoped = scoped
	if hud != null:
		hud.set_sniper_scope(scoped)
	if _fp_sleeves != null:
		_fp_sleeves.visible = not scoped and not _dead


func _fp_part(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _fp_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _process(delta: float) -> void:
	if not is_local_authority():
		_process_remote(delta)
		return

	# Sleeves ride rigidly with the weapon viewmodel (hip / ADS / recoil / reload tilt)
	# by copying its transform relative to the hip pose. Read-only: weapon_manager is
	# never modified from here.
	if _fp_sleeves != null and weapon_manager != null:
		var hip_offset: Vector3 = weapon_manager.get("_hip_pos") if "_hip_pos" in weapon_manager else FP_HIP_POS
		_fp_sleeves.transform = weapon_manager.transform * Transform3D(Basis.IDENTITY, -hip_offset)

	# 3-second respawn countdown while eliminated (disabled in Co-op when squad lives are exhausted).
	# Solo / host: this timer is authoritative and triggers the respawn. Client: the host
	# decides when we respawn (_rpc_owner_respawn); the local timer only drives the banner.
	if _dead and not _match_ended:
		if not _is_coop() or _coop_can_respawn:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0 and _is_server_side():
				_server_respawn()
			elif hud != null:
				hud.show_respawn_banner(_last_killer_name, maxf(0.0, _respawn_timer))

	# Broadcast local player transform & state ~20 Hz in multiplayer
	if _is_multiplayer():
		_net_sync_timer += delta
		if _net_sync_timer >= NET_SYNC_INTERVAL:
			_net_sync_timer = 0.0
			_broadcast_state()


func _process_remote(delta: float) -> void:
	# v0.2.1 host: run the authoritative spawn-protection and respawn timers for this
	# remote operator (its owner only mirrors them for HUD purposes).
	if _is_server_side():
		if _spawn_protect_timer > 0.0 and not _dead:
			_spawn_protect_timer = maxf(0.0, _spawn_protect_timer - delta)
		if _dead and not _match_ended and (not _is_coop() or _coop_can_respawn):
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_server_respawn()

	# Smoothly interpolate remote player position & yaw; snap on long teleports (respawn).
	var blend: float = clampf(delta * 15.0, 0.0, 1.0)
	if global_position.distance_to(_net_target_pos) > 8.0:
		global_position = _net_target_pos
	else:
		global_position = global_position.lerp(_net_target_pos, blend)
	rotation.y = lerp_angle(rotation.y, _net_target_yaw, blend)

	# Mirror the owner's spawn-shield countdown so apply_damage() can report blocked hits.
	if _spawn_protect_timer > 0.0 and not _dead:
		_spawn_protect_timer = maxf(0.0, _spawn_protect_timer - delta)

	if _remote_rig != null and not _dead:
		_remote_rig.update_locomotion(delta, _net_move_speed, false)
		_sync_remote_head_hitbox()


func _sync_remote_head_hitbox() -> void:
	if _remote_rig == null or _remote_head_area == null:
		return
	var local_head: Vector3 = to_local(_remote_rig.get_head_world_position())
	var standard: Vector3 = Vector3(0, REMOTE_HEAD_HEIGHT, 0)
	var offset: Vector3 = local_head - standard
	if offset.length() > 0.15:
		offset = offset.normalized() * 0.15
	_remote_head_area.position = standard + offset


func _broadcast_state() -> void:
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length() if not _dead else 0.0
	var pitch: float = head_pivot.rotation.x if head_pivot != null else 0.0
	_rpc_sync_state.rpc(global_position, rotation.y, pitch, horiz_speed, _dead)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_state(pos: Vector3, yaw: float, pitch: float, move_speed: float, dead_state: bool) -> void:
	if is_local_authority():
		return
	_net_target_pos = pos
	_net_target_yaw = yaw
	_net_target_pitch = pitch
	_net_move_speed = move_speed

	# v0.2.1: the host owns life and death. It ignores the owner's dead flag so a client
	# can never revive itself (or fake a death); other clients mirror it for visuals.
	if _is_server_side():
		return
	if dead_state and not _dead:
		_set_remote_dead_visual(true)
	elif not dead_state and _dead:
		global_position = pos
		_set_remote_dead_visual(false)


## Collapses / restores a REMOTE operator's third-person rig and hitboxes.
func _set_remote_dead_visual(dead_state: bool) -> void:
	_dead = dead_state
	if _collider != null:
		_collider.set_deferred("disabled", dead_state)
	if _remote_head_shape != null:
		_remote_head_shape.set_deferred("disabled", dead_state)
	if dead_state:
		if _remote_rig != null:
			_remote_rig.play_death_collapse()
	else:
		_spawn_protect_timer = SPAWN_PROTECT_DURATION
		if _remote_rig != null:
			_remote_rig.reset_pose()
		if _remote_head_area != null:
			_remote_head_area.position = Vector3(0, REMOTE_HEAD_HEIGHT, 0)
	if _name_label != null:
		_name_label.visible = not dead_state


func broadcast_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	if _is_multiplayer() and is_local_authority():
		_rpc_spawn_remote_tracer.rpc(from_pos, to_pos)


@rpc("authority", "call_remote", "unreliable")
func _rpc_spawn_remote_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var dist: float = from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.018, 0.018, dist)
	beam.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.25)
	mat.emission_energy_multiplier = 3.0
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(beam)
	beam.global_position = from_pos.lerp(to_pos, 0.5)
	if absf(from_pos.direction_to(to_pos).dot(Vector3.UP)) < 0.99:
		beam.look_at(to_pos, Vector3.UP)
	get_tree().create_timer(0.045).timeout.connect(beam.queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_authority():
		return

	# Track whether the player is actively using a gamepad or keyboard+mouse.
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			using_gamepad = true
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > _get_gamepad_deadzone():
			using_gamepad = true
	elif event is InputEventKey:
		if (event as InputEventKey).pressed:
			using_gamepad = false
	elif event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed:
			using_gamepad = false
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length_squared() > 0.25:
			using_gamepad = false

	if event is InputEventMouseMotion:
		if not _dead and not _paused and not _match_ended and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mouse_ev: InputEventMouseMotion = event as InputEventMouseMotion
			var base_sens: float = _get_mouse_sensitivity()
			var sens: float = base_sens * (SCOPED_SENSITIVITY_MULT if _is_scoped else 1.0)
			var y_sign: float = 1.0 if _is_invert_y() else -1.0
			rotate_y(-mouse_ev.relative.x * sens)
			head_pivot.rotate_x(mouse_ev.relative.y * y_sign * sens)
			head_pivot.rotation.x = clampf(head_pivot.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif not _match_ended and (
		(event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE)
		or (InputMap.has_action("pause_menu") and event.is_action_pressed("pause_menu"))
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START)
	):
		_set_paused(not _paused)
		get_viewport().set_input_as_handled()
	elif not _dead and not _paused and not _match_ended and (
		(InputMap.has_action("toggle_flashlight") and event.is_action_pressed("toggle_flashlight"))
		or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_L)
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_DPAD_UP)
	):
		_toggle_flashlight()
		get_viewport().set_input_as_handled()
	elif not _dead and not _paused and not _match_ended and weapon_manager != null and weapon_manager.has_method("cycle_weapon"):
		if (
			(InputMap.has_action("weapon_next") and event.is_action_pressed("weapon_next"))
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER)
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN)
		):
			weapon_manager.call("cycle_weapon", 1)
			get_viewport().set_input_as_handled()
		elif (
			(InputMap.has_action("weapon_prev") and event.is_action_pressed("weapon_prev"))
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_LEFT_SHOULDER)
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP)
		):
			weapon_manager.call("cycle_weapon", -1)
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_local_authority():
		return
	if _dead or _paused or _match_ended:
		return

	if _spawn_protect_timer > 0.0:
		_spawn_protect_timer = maxf(0.0, _spawn_protect_timer - delta)

	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var crouching := Input.is_action_pressed("crouch")
	var is_ads := Input.is_action_pressed("ads")
	var sprinting := Input.is_action_pressed("sprint") and not crouching and not is_ads
	var speed := CROUCH_SPEED if crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)

	# Dual-stick gamepad look (right stick with radial deadzone + 1.5 response curve).
	var joypads: PackedInt32Array = Input.get_connected_joypads()
	if not joypads.is_empty():
		var joy_id: int = int(joypads[0])
		var rx: float = Input.get_joy_axis(joy_id, JOY_AXIS_RIGHT_X)
		var ry: float = Input.get_joy_axis(joy_id, JOY_AXIS_RIGHT_Y)
		var stick: Vector2 = Vector2(rx, ry)
		var mag: float = stick.length()
		var deadzone: float = _get_gamepad_deadzone()
		if mag > deadzone:
			using_gamepad = true
			var norm_mag: float = clampf((mag - deadzone) / maxf(1.0 - deadzone, 0.01), 0.0, 1.0)
			var curved: float = pow(norm_mag, 1.5)
			var dir: Vector2 = stick / mag
			var aim_mult: float = SCOPED_SENSITIVITY_MULT if _is_scoped else (ADS_SENSITIVITY_MULT if is_ads else 1.0)
			var look_speed: float = _get_gamepad_sensitivity() * aim_mult
			var y_sign: float = 1.0 if _is_invert_y() else -1.0
			rotate_y(-dir.x * curved * look_speed * delta)
			head_pivot.rotate_x(dir.y * y_sign * curved * look_speed * delta)
			head_pivot.rotation.x = clampf(head_pivot.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))

	# Smooth camera height for crouch & FOV for ADS
	var target_eye_y := 1.05 if crouching else 1.6
	head_pivot.position.y = lerp(head_pivot.position.y, target_eye_y, delta * 12.0)
	var base_fov: float = _get_base_fov()
	var target_fov: float = SCOPED_FOV if _is_scoped else (ADS_FOV if is_ads else base_fov)
	camera.fov = lerpf(camera.fov, target_fov, delta * 12.0)
	hud.set_ads(is_ads)

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_dir := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	if move_dir != Vector3.ZERO:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 10.0 * delta)

	move_and_slide()

	# Footstep cadence while moving on the floor
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.8:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			var am := get_node_or_null("/root/AudioManager")
			if am != null:
				am.play_footstep(sprinting)
			_footstep_timer = 0.32 if sprinting else (0.58 if crouching else 0.45)
	else:
		_footstep_timer = min(_footstep_timer, 0.1)


func apply_recoil(amount: float) -> void:
	if head_pivot == null:
		return
	head_pivot.rotation.x = clampf(head_pivot.rotation.x + amount, deg_to_rad(-85.0), deg_to_rad(85.0))


## Returns true when the damage was accepted (drives the shooter's hitmarker), false when
## rejected: dead, match over, co-op/team friendly fire, or spawn shield.
func apply_damage(amount: float, is_headshot: bool, is_explosive: bool, attacker: Node3D) -> bool:
	if _dead or _match_ended:
		return false
	if _attack_blocked_by_team_rules(attacker):
		return false

	var attacker_name: String = "BIOMECH"
	var weapon_name: String = "ELIMINATION"
	if attacker != null:
		if "display_name" in attacker and String(attacker.get("display_name")) != "":
			attacker_name = String(attacker.get("display_name"))
		elif "bot_name" in attacker and String(attacker.get("bot_name")) != "":
			attacker_name = String(attacker.get("bot_name"))
		if "_last_attack_weapon" in attacker and String(attacker.get("_last_attack_weapon")) != "":
			weapon_name = String(attacker.get("_last_attack_weapon"))
		elif attacker.is_in_group("biomech_bot"):
			weapon_name = "Plasma Burst"
	if is_explosive and weapon_name == "ELIMINATION":
		weapon_name = "EXPLOSIVE"

	var has_attacker_pos: bool = attacker != null and is_instance_valid(attacker) and attacker is Node3D
	var attacker_pos: Vector3 = (attacker as Node3D).global_position if has_attacker_pos else Vector3.ZERO
	# v0.2.1: on a client, damage is only a REQUEST to the host. Play the hit flash locally
	# for responsiveness if not spawn-protected; the host validates and applies it (see rpc_take_damage).
	if not _is_server_side():
		var likely_accepted: bool = not is_spawn_protected()
		if _remote_rig != null and likely_accepted:
			_remote_rig.flash_damage(is_headshot)
		rpc_take_damage.rpc_id(1, amount, is_headshot, is_explosive, attacker_name, weapon_name, attacker_pos, has_attacker_pos)
		return likely_accepted

	if _spawn_protect_timer > 0.0:
		return false

	_server_apply_damage(amount, is_headshot, is_explosive, _attacker_entity_id(attacker), attacker_name, weapon_name, attacker_pos, has_attacker_pos)
	return true


## Co-op and Team Deathmatch friendly-fire rules (also re-checked by the host for requests).
func _attack_blocked_by_team_rules(attacker: Node) -> bool:
	if attacker == null or not is_instance_valid(attacker) or attacker == self:
		return false
	# Co-op Survival: always ignore friendly fire between human players.
	if _is_coop() and attacker.is_in_group("player"):
		return true
	# Friendly-fire guard in TDM: ignore damage from teammates unless friendly fire is enabled.
	if team_id != "" and not _is_friendly_fire():
		var attacker_team: String = _get_node_team(attacker)
		if attacker_team != "" and attacker_team == team_id:
			return true
	return false


func _attacker_entity_id(attacker: Node) -> String:
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("get_entity_id"):
		return String(attacker.call("get_entity_id"))
	return ""


func _find_player_by_peer(pid: int) -> Node3D:
	if pid <= 0:
		return null
	for node in get_tree().get_nodes_in_group("player"):
		if node is Node3D and "peer_id" in node and int(node.get("peer_id")) == pid:
			return node as Node3D
	return null


## Client -> Host damage request. The host never trusts the claimed attacker: the attacker
## is always the SENDER's own operator (clients can only hurt others with their own
## weapons, since bots and their shots run on the host). Damage is clamped per hit and the
## friendly-fire rules are re-checked before the authoritative armor / HP rules run.
@rpc("any_peer", "call_remote", "reliable")
func rpc_take_damage(
	amount: float,
	is_headshot: bool,
	is_explosive: bool,
	_claimed_attacker_name: String,
	weapon_name: String,
	attacker_pos: Vector3 = Vector3.ZERO,
	has_attacker_pos: bool = false
) -> void:
	if not _is_multiplayer() or not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var attacker: Node3D = _find_player_by_peer(sender)
	if attacker == null:
		return
	if _dead or _match_ended or _attack_blocked_by_team_rules(attacker):
		return
	var safe_amount: float = clampf(amount, 0.0, MAX_NET_HIT_DAMAGE)
	var safe_weapon: String = weapon_name.strip_edges().left(24)
	if safe_weapon.is_empty():
		safe_weapon = "ELIMINATION"
	var attacker_name: String = String(attacker.get("display_name"))
	_server_apply_damage(safe_amount, is_headshot, is_explosive, _attacker_entity_id(attacker), attacker_name, safe_weapon, attacker_pos, has_attacker_pos)


## Solo / host only: the authoritative armor + HP calculation for this operator.
func _server_apply_damage(
	amount: float,
	is_headshot: bool,
	is_explosive: bool,
	attacker_id: String,
	attacker_name: String,
	weapon_name: String,
	attacker_pos: Vector3,
	has_attacker_pos: bool
) -> void:
	if _dead or _match_ended or _spawn_protect_timer > 0.0:
		return

	var dmg: float = amount * (2.0 if is_headshot else 1.0)
	var absorbed: float = 0.0
	if not is_headshot and armor > 0.0:
		var absorb_ratio: float = 0.40 if is_explosive else 0.65
		absorbed = minf(armor, dmg * absorb_ratio)
		armor -= absorbed
		dmg -= absorbed
	var armor_broke: bool = absorbed > 0.0 and armor <= 0.0
	hp = maxf(0.0, hp - dmg)

	if is_local_authority():
		_play_local_hit_feedback(absorbed > 0.0, armor_broke, attacker_pos, has_attacker_pos)
	else:
		if _remote_rig != null:
			_remote_rig.flash_damage(is_headshot)
		_rpc_owner_hit.rpc_id(peer_id, hp, armor, absorbed > 0.0, armor_broke, attacker_pos, has_attacker_pos)

	if hp <= 0.0:
		_server_process_death(attacker_id, attacker_name, weapon_name, is_headshot)


## Owner-side hit effects: HUD vitals, damage flash, direction marker, rumble, armor sound.
func _play_local_hit_feedback(armor_hit: bool, armor_broke: bool, attacker_pos: Vector3, has_attacker_pos: bool) -> void:
	if armor_hit:
		var am := get_node_or_null("/root/AudioManager")
		if am != null:
			am.play_armor_hit(armor_broke)
	_rumble(0.25, 0.55, 0.16)
	if hud != null:
		if has_attacker_pos and hud.has_method("show_damage_direction"):
			hud.call("show_damage_direction", attacker_pos)
		hud.update_vitals(hp, armor)
		hud.trigger_damage_flash()


## Host -> owner: the authoritative result of a hit on us.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_owner_hit(
	new_hp: float,
	new_armor: float,
	armor_hit: bool,
	armor_broke: bool,
	attacker_pos: Vector3,
	has_attacker_pos: bool
) -> void:
	if not _sent_by_host() or not is_local_authority():
		return
	hp = clampf(new_hp, 0.0, 100.0)
	armor = clampf(new_armor, 0.0, 100.0)
	_play_local_hit_feedback(armor_hit, armor_broke, attacker_pos, has_attacker_pos)


## Solo / host only: process this operator's death exactly once. Records the kill,
## spends a Co-op squad life (MatchManager replicates the new total to every peer), then
## sends the respawn-or-defeat decision to the victim's machine.
func _server_process_death(killer_id: String, killer_name: String, weapon_name: String, is_headshot: bool) -> void:
	if _dead:
		return
	_dead = true
	_respawn_timer = RESPAWN_DELAY
	velocity = Vector3.ZERO

	var mm: Node = get_node_or_null("/root/MatchManager")
	var killer_label: String = killer_name
	if mm != null:
		if killer_id != "" and mm.has_method("record_kill_by_id"):
			var resolved: String = String(mm.call("get_entity_display_name", killer_id))
			if resolved != "":
				killer_label = resolved
			mm.call("record_kill_by_id", killer_id, get_entity_id(), weapon_name, is_headshot)
		else:
			mm.record_kill(killer_name, get_entity_id(), weapon_name, is_headshot)

	var can_respawn: bool = true
	if _is_coop() and mm != null and mm.has_method("consume_squad_life"):
		can_respawn = bool(mm.call("consume_squad_life"))
	_coop_can_respawn = can_respawn
	_last_killer_name = killer_label

	if is_local_authority():
		_die(killer_label, is_headshot, weapon_name, can_respawn)
	else:
		_set_remote_dead_visual(true)
		_rpc_owner_die.rpc_id(peer_id, killer_label, is_headshot, weapon_name, can_respawn)


## Host -> owner: we died; `can_respawn` is the host's Co-op squad-life decision.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_owner_die(killer_name: String, is_headshot: bool, weapon_name: String, can_respawn: bool) -> void:
	if not _sent_by_host() or not is_local_authority():
		return
	_die(killer_name, is_headshot, weapon_name, can_respawn)


## Owner-side death presentation (the outcome was already decided by the host / solo game).
func _die(killer_name: String, is_headshot: bool = false, weapon_name: String = "ELIMINATION", can_respawn: bool = true) -> void:
	_dead = true
	hp = 0.0
	_respawn_timer = RESPAWN_DELAY
	_coop_can_respawn = can_respawn
	_last_killer_name = killer_name
	GameConfig.deaths += 1
	velocity = Vector3.ZERO

	if weapon_manager != null:
		weapon_manager.clear_scope()
		weapon_manager.set_process(false)
		weapon_manager.visible = false
	if _fp_sleeves != null:
		_fp_sleeves.visible = false
	if _flashlight != null:
		_flashlight.visible = false

	if hud != null:
		hud.update_vitals(hp, armor)
		if _is_coop() and not _coop_can_respawn:
			if hud.has_method("show_eliminated_no_lives"):
				hud.call("show_eliminated_no_lives", _last_killer_name)
			else:
				hud.show_toast("SQUAD LIVES EXHAUSTED", 4.0)
		else:
			hud.show_respawn_banner(_last_killer_name, _respawn_timer)

	if _is_multiplayer():
		# Immediately notify remote peers so our rig collapses without waiting for the next tick.
		# (The kill itself was already recorded by the host.)
		_broadcast_state()
	elif hud != null:
		hud.add_kill_feed_entry(killer_name, weapon_name, "YOU", is_headshot)


## Solo / host only: bring this operator back (authoritative), then tell its owner.
func _server_respawn() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if _match_ended or (mm != null and not mm.is_match_active()):
		return
	if _is_coop() and not _coop_can_respawn:
		return
	if not _dead:
		return
	var pos: Vector3 = _pick_respawn_position()
	_dead = false
	_spawn_protect_timer = SPAWN_PROTECT_DURATION
	hp = 100.0
	armor = 0.0
	if is_local_authority():
		_respawn(pos)
	else:
		global_position = pos
		_net_target_pos = pos
		_set_remote_dead_visual(false)
		_rpc_owner_respawn.rpc_id(peer_id, pos)


## Host -> owner: respawn now at `pos`.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_owner_respawn(pos: Vector3) -> void:
	if not _sent_by_host() or not is_local_authority():
		return
	_respawn(pos)


## Owner-side respawn (position chosen by the host / solo game).
func _respawn(pos: Vector3) -> void:
	_dead = false
	_spawn_protect_timer = SPAWN_PROTECT_DURATION
	hp = 100.0
	armor = 0.0
	velocity = Vector3.ZERO
	global_position = pos

	if weapon_manager != null:
		weapon_manager.visible = true
		weapon_manager.set_process(not _paused and not _match_ended)
	if _fp_sleeves != null:
		_fp_sleeves.visible = true
	if _flashlight != null:
		_flashlight.visible = _flashlight_on

	if hud != null:
		hud.hide_respawn_banner()
		hud.update_vitals(hp, armor)
		hud.show_toast("RESPAWNED IN SECTOR 7", 2.0)

	if _is_multiplayer():
		_broadcast_state()


func _pick_respawn_position() -> Vector3:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("get_player_spawn_points"):
		return spawn_position

	var points: Array = scene.get_player_spawn_points()
	if points.is_empty():
		return spawn_position

	# Collect active enemy positions so we can pick the safest/farthest spawn point
	var enemy_positions: Array[Vector3] = []
	for node in get_tree().get_nodes_in_group("damageable"):
		if node == self or not (node is Node3D):
			continue
		if node.has_method("is_dead") and node.is_dead():
			continue
		if "_dead" in node and bool(node.get("_dead")):
			continue
		if team_id != "":
			var other_team: String = _get_node_team(node as Node)
			if other_team == team_id:
				continue
		enemy_positions.append((node as Node3D).global_position)

	if enemy_positions.is_empty():
		return points[0] as Vector3

	var best_point: Vector3 = points[0] as Vector3
	var best_min_dist: float = -1.0
	for raw_pt in points:
		var pt: Vector3 = raw_pt as Vector3
		var nearest_enemy_dist: float = INF
		for enemy_pos in enemy_positions:
			nearest_enemy_dist = minf(nearest_enemy_dist, pt.distance_to(enemy_pos))
		if nearest_enemy_dist > best_min_dist:
			best_min_dist = nearest_enemy_dist
			best_point = pt
	return best_point


func _set_paused(paused: bool) -> void:
	if _match_ended:
		return
	_paused = paused
	if hud != null:
		hud.show_pause_menu(_paused)
	if weapon_manager != null:
		if _paused:
			weapon_manager.clear_scope()
		weapon_manager.set_process(not _paused and not _dead and not _match_ended)
	if _paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Pause the scene tree ONLY in solo play so multiplayer networking keeps running.
	if not _is_multiplayer():
		get_tree().paused = _paused


func _on_resume_requested() -> void:
	_set_paused(false)


func _on_match_ended(winner_name: String, player_won: bool) -> void:
	_match_ended = true
	_paused = false
	if not _is_multiplayer():
		get_tree().paused = false
	velocity = Vector3.ZERO
	if weapon_manager != null:
		weapon_manager.clear_scope()
		weapon_manager.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if hud != null:
		hud.show_pause_menu(false)
		hud.hide_respawn_banner()

		var mm := get_node_or_null("/root/MatchManager")
		var board: Array[Dictionary] = mm.get_scoreboard_sorted() if mm != null else []
		hud.show_end_of_match(winner_name, player_won, board)


func apply_flashbang(origin: Vector3, intensity: float) -> void:
	if _dead or _match_ended:
		return
	if _is_multiplayer() and not is_local_authority():
		if _remote_rig != null:
			_remote_rig.flash_color(Color(0.6, 0.85, 1.0), 0.4)
		_rpc_apply_flashbang.rpc_id(peer_id, origin, intensity)
		return
	_apply_local_flashbang(origin, intensity)


@rpc("any_peer", "call_local", "reliable")
func _rpc_apply_flashbang(origin: Vector3, intensity: float) -> void:
	if not is_local_authority():
		return
	_apply_local_flashbang(origin, intensity)


func _apply_local_flashbang(origin: Vector3, intensity: float) -> void:
	if _dead or _match_ended or camera == null or hud == null:
		return
	var to_flash: Vector3 = (origin - camera.global_position).normalized()
	var look_dot: float = (-camera.global_transform.basis.z).dot(to_flash)
	var final_intensity: float = intensity if look_dot > 0.25 else intensity * 0.35
	hud.trigger_flashbang(final_intensity)
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		am.play_flashbang(final_intensity)


## Co-op Wave Survival: heals living operators between waves up to max 100 HP / 100 Armor.
## v0.2.1: applied to the host's authoritative copy, then the result is sent to the owner.
func heal_between_waves(hp_gain: float, armor_gain: float) -> void:
	if _dead or _match_ended or not _is_server_side():
		return
	hp = minf(100.0, hp + maxf(0.0, hp_gain))
	armor = minf(100.0, armor + maxf(0.0, armor_gain))
	if is_local_authority():
		_show_wave_heal(hp_gain, armor_gain)
	else:
		_rpc_owner_heal.rpc_id(peer_id, hp, armor, hp_gain, armor_gain)


## Host -> owner: authoritative vitals after a between-waves resupply.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_owner_heal(new_hp: float, new_armor: float, hp_gain: float, armor_gain: float) -> void:
	if not _sent_by_host() or not is_local_authority() or _dead:
		return
	hp = clampf(new_hp, 0.0, 100.0)
	armor = clampf(new_armor, 0.0, 100.0)
	_show_wave_heal(hp_gain, armor_gain)


func _show_wave_heal(hp_gain: float, armor_gain: float) -> void:
	if hud != null:
		hud.update_vitals(hp, armor)
		hud.show_toast("RESUPPLIED: +%d HP / +%d ARMOR" % [int(hp_gain), int(armor_gain)], 2.5)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_pickup"):
		am.call("play_pickup", "vest")


func collect_pickup(pickup_type: String) -> bool:
	if not is_local_authority():
		return false
	if _dead or _match_ended:
		return false
	var collected := false
	match pickup_type:
		"vest":
			if armor >= 100.0:
				return false
			armor = 100.0
			hud.update_vitals(hp, armor)
			hud.show_toast("BULLETPROOF VEST EQUIPPED (+100 ARMOR)")
			collected = true
			# v0.2.1: the host owns armor, so tell it about the vest.
			if not _is_server_side():
				_rpc_report_vest.rpc_id(1)
		"rpg":
			weapon_manager.grant_rpg()
			hud.show_toast("POWER WEAPONS ACQUIRED (RPG-7 + PHASE-40 PLASMA)!")
			collected = true
		"ammo":
			weapon_manager.resupply_ammo()
			hud.show_toast("AMMO & TACTICALS RESUPPLIED")
			collected = true
	if collected:
		var am := get_node_or_null("/root/AudioManager")
		if am != null:
			am.play_pickup(pickup_type)
	return collected


## Client -> Host: "I picked up a vest". The host only accepts it for the sender's own,
## living operator and rate-limits it (residual trust: pickups are still client-detected).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_report_vest() -> void:
	if not _is_multiplayer() or not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != peer_id or _dead or _match_ended:
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_vest_report_msec < int(VEST_REPORT_COOLDOWN * 1000.0):
		return
	_last_vest_report_msec = now
	armor = 100.0


## Records the weapon & headshot flag right before dealing damage so notify_kill()
## can populate the HUD Kill Feed even when called with only bot_name.
func set_last_attack_context(weapon_name: String, is_headshot: bool) -> void:
	_last_attack_weapon = weapon_name
	_last_attack_headshot = is_headshot


## Solo only: the local operator eliminated a bot. `victim_id` is the bot's entity id so
## kill credit lands on the right row even when several bots share a callsign.
func notify_kill(bot_name: String, weapon_name: String = "", is_headshot: bool = false, victim_id: String = "") -> void:
	if not is_local_authority():
		return
	GameConfig.kills += 1
	if hud != null:
		hud.update_score()
	var used_weapon: String = weapon_name if weapon_name != "" else _last_attack_weapon
	var was_headshot: bool = is_headshot if weapon_name != "" else _last_attack_headshot
	_last_attack_headshot = false
	if hud != null:
		hud.add_kill_feed_entry("YOU", used_weapon, bot_name, was_headshot)
		hud.show_toast("ELIMINATED %s" % bot_name, 2.0)

	var mm := get_node_or_null("/root/MatchManager")
	if mm != null:
		if victim_id != "" and mm.has_method("record_kill_by_id"):
			mm.call("record_kill_by_id", get_entity_id(), victim_id, used_weapon, was_headshot)
		else:
			mm.record_kill("YOU", bot_name, used_weapon, was_headshot)
