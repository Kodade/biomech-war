extends CharacterBody3D
## First-person Tactical-Arcade Player Controller for BioMech War.
## Equal hitbox & movement speed regardless of Man/Woman or Skin choice.

const PBR = preload("res://scripts/pbr_materials.gd")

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
const GAMEPAD_SENSITIVITY_DEFAULT: float = 2.6
const GAMEPAD_DEADZONE_DEFAULT: float = 0.16
const RESPAWN_DELAY: float = 3.0
const SPAWN_PROTECT_DURATION: float = 2.5
const NET_SYNC_INTERVAL: float = 0.05  # ~20 Hz transform sync in multiplayer
const Combat := preload("res://scripts/combat_authority.gd")
## v0.2.1: minimum seconds between client vest-pickup reports the host will honour.
const VEST_REPORT_COOLDOWN: float = 1.0
## v0.3.1: a client may only report a vest the host granted it within this window
## (pickup.gd tells the host-side proxy via host_note_pickup_grant()).
const VEST_GRANT_WINDOW_MSEC: int = 5000

# ---------------------------------------------------------------------------
# v0.3.1 host-side movement validation (Astra review Finding #9). Owners still drive their
# own movement, but the host clamps each incoming transform to what the fair-PvP movement
# rules allow and snaps the owner back if it strays too far.
# ---------------------------------------------------------------------------
## Fastest legitimate planar speed (sprint 9.2 m/s plus a little slack for slopes / pushes).
const NET_MAX_PLANAR_SPEED: float = 10.5
## Movement credit (metres) that absorbs packet jitter / bursts without raising the
## sustained speed cap.
const NET_MOVE_BURST: float = 3.0
## Vertical allowance per second (jumps up, falls down) with a finite jitter reserve.
const NET_MAX_VERTICAL_SPEED: float = 30.0
const NET_VERTICAL_SLACK: float = 1.0
## Longest gap between packets we credit movement for (bigger gaps are lag, not speed).
const NET_MAX_SYNC_GAP: float = 1.0
## Rescue only at a known spawn after an actual fall.
const NET_FALL_RESCUE_Y := -8.0
## Snap the owner back when its claimed position is this far from the validated one.
const NET_CORRECTION_THRESHOLD: float = 0.35
const NET_CORRECTION_COOLDOWN_MSEC: int = 400

const REMOTE_HEAD_HEIGHT: float = 1.62
## Weapon viewmodel hip position (mirrors weapon_manager.gd _hip_pos). The first-person
## sleeves are authored relative to this so they ride along with ADS / recoil / reload.
const FP_HIP_POS: Vector3 = Vector3(0.26, -0.22, -0.45)

# ---------------------------------------------------------------------------
# v0.2.2 stance (Bug #12). Crouching really shrinks the fair-PvP capsule (identical for every
# gender / skin / team) and lowers the head hit-region; standing back up first checks there
# is head room so you can't clip into low cover.
# ---------------------------------------------------------------------------
const CAPSULE_RADIUS: float = 0.4
const STAND_HEIGHT: float = 1.8
const CROUCH_HEIGHT: float = 1.2
const STAND_EYE_HEIGHT: float = 1.6
const CROUCH_EYE_HEIGHT: float = 1.05
## Remote rigs are squashed vertically by this factor while crouched (the rig has no crouch
## animation), and their head hitbox drops by the same factor so visuals and hits agree.
const CROUCH_RIG_SCALE: float = CROUCH_HEIGHT / STAND_HEIGHT
const CROUCH_HEAD_HEIGHT: float = REMOTE_HEAD_HEIGHT * CROUCH_RIG_SCALE

# v0.2.2 camera feel (Design #6). Smoothing speeds are used as 1 - exp(-speed * delta), so
# they behave the same at 30, 60 or 240 FPS. Every motion effect is multiplied by
# GameConfig.camera_shake_scale (0 = off).
const EYE_SMOOTH_SPEED: float = 12.0
const FOV_SMOOTH_SPEED: float = 12.0
const REMOTE_SMOOTH_SPEED: float = 15.0
const LAND_MIN_FALL_SPEED: float = 3.0     # softer landings than this get no dip
const LAND_DIP_PER_MPS: float = 0.022      # metres of camera dip per m/s of fall speed
const LAND_DIP_MAX: float = 0.12
const LAND_RECOVER_SPEED: float = 9.0
const SPRINT_BOB_HEIGHT: float = 0.022
const SPRINT_ROLL_DEG: float = 0.55
const HIT_KICK_DEG: float = 1.4            # max camera roll from a side hit
const HIT_SHOVE: float = 0.035             # metres the camera is shoved back by a frontal hit
const HIT_KICK_RECOVER_SPEED: float = 10.0

# v0.2.2 smart respawn (Design #7b) scoring weights.
const SPAWN_LOS_PENALTY: float = 40.0      # per enemy that can see the spawn point
const SPAWN_NEAR_ENEMY_RADIUS: float = 14.0
const SPAWN_NEAR_ENEMY_PENALTY: float = 50.0
const SPAWN_OCCUPIED_RADIUS: float = 1.6   # another body standing on the point
const SPAWN_OCCUPIED_PENALTY: float = 200.0
const SPAWN_DEATH_RADIUS: float = 10.0     # avoid where we (or anyone) just died
const SPAWN_DEATH_PENALTY: float = 25.0
const SPAWN_DEATH_MEMORY_MSEC: int = 30000
const SPAWN_IDEAL_ENEMY_DIST: float = 28.0 # past this, extra distance stops adding score
## Recent death positions shared by every operator on this machine (the host decides spawns).
static var _recent_deaths: Array[Dictionary] = []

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
const Stride := preload("res://scripts/realism/stride.gd")
var _stride := Stride.new()
var _stride_origin := Vector3.INF
var _view_fill: OmniLight3D
var realism_active := false:
	set(active):
		if active != realism_active:
			_reset_stride()
			realism_active = active
			if _view_fill and get_parent().has_method("set_vault_view_light"):
				get_parent().set_vault_view_light(_view_fill, _flashlight, active)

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
var _aim_latched := false
var _crouch_latched := false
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
## v0.3.1 host-side anti-cheat state (see the NET_* constants above).
var _vest_grant_msec: int = -100000
var _host_weapons: WeaponManagerScript
var _net_last_sync_msec: int = -1
var _net_move_credit: float = NET_MOVE_BURST
var _net_vertical_credit := NET_VERTICAL_SLACK
var _net_last_correction_msec := -100000
var _pending_move: Array = []
var _movement_seq := 0
var _snapshot_seq := 0
var _life := 0
var _last_host_position := Vector3.ZERO
## v0.2.2: replicated crouch stance (local: our own; remote: last value the owner sent).
var _crouched: bool = false
var _net_crouched: bool = false

# v0.2.2 camera feel state (local operator only).
var _eye_height: float = STAND_EYE_HEIGHT
var _was_on_floor: bool = true
var _land_offset: float = 0.0
var _sprint_weight: float = 0.0
var _breath := 0.0
var _walk_weight := 0.0
var _sprint_phase: float = 0.0
var _hit_kick: Vector2 = Vector2.ZERO   # x = back/forward shove (m), y = roll (radians)

# ---------------------------------------------------------------------------
# v0.2.1 authority model (multiplayer)
#   - The HOST owns every operator's hp / armor / death / respawn and all scoring.
#     Clients send fire input. The host traces shots and simulates projectiles.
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


## Face inward on multiplayer spawns, keeping both the camera and remote interpolation level.
func _face_arena_center() -> void:
	var center := Vector3(0.0, global_position.y, 0.0)
	if not global_position.is_equal_approx(center):
		look_at(center)
	_net_target_yaw = rotation.y
	if head_pivot != null:
		head_pivot.rotation.x = 0.0


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("player")
	spawn_position = global_position
	if _is_multiplayer():
		_face_arena_center()
	_net_target_pos = global_position
	_last_host_position = global_position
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
		if _is_server_side():
			_host_weapons = WeaponManagerScript.new()
			add_child(_host_weapons)
			_host_weapons.setup_host(self)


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


## Standardized fair PvP capsule collider (identical for all genders, skins and teams).
## Its own Shape resource per operator, so crouching resizes only this operator.
func _build_collider() -> void:
	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = CAPSULE_RADIUS
	cap.height = STAND_HEIGHT
	_collider.shape = cap
	_collider.position = Vector3(0, STAND_HEIGHT * 0.5, 0)
	add_child(_collider)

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


func _build_remote_nodes() -> void:
	_build_collider()

	# Articulated third-person character rig configured with this peer's cosmetics.
	_remote_rig = CharacterRigScript.new()
	_remote_rig.name = "CharacterRig"
	add_child(_remote_rig)
	_remote_rig.setup(remote_gender, remote_skin)
	_remote_rig.set_weapon_model(WeaponManagerScript.SLOT_MODELS[1])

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
	_build_collider()

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, STAND_EYE_HEIGHT, 0)
	add_child(head_pivot)

	camera = Camera3D.new()
	camera.fov = _get_base_fov()
	head_pivot.add_child(camera)

	# Tactical weapon-mounted flashlight (starts ON; toggle with [L])
	_flashlight = SpotLight3D.new()
	_flashlight.name = "TacticalFlashlight"
	_flashlight.light_color = Color(0.88, 0.95, 1.0)
	_flashlight.light_energy = 4.8
	_flashlight.spot_range = 34.0
	_flashlight.spot_angle = 26.0
	_flashlight.spot_angle_attenuation = 2.6
	_flashlight.spot_attenuation = 1.1
	_flashlight.shadow_enabled = true
	_flashlight.position = Vector3(0.12, -0.09, -0.18)
	_flashlight.visible = _flashlight_on
	camera.add_child(_flashlight)
	# A narrow fill reaches only the viewmodel, keeping dark finishes legible.
	var bounce := OmniLight3D.new()
	bounce.light_cull_mask = PBR.VIEWMODEL_LAYER
	bounce.position = Vector3(-0.15, 0.28, -0.1)
	bounce.light_color = Color("c8dfff")
	bounce.light_energy = 2.8
	bounce.omni_range = 1.4
	camera.add_child(bounce)
	_view_fill = bounce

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
		led_mat = StandardMaterial3D.new()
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

	# Raised seam bands, wrist strap and individual padded knuckles.
	for distance in [0.04, 0.105, 0.16, 0.21]:
		var seam := CylinderMesh.new()
		seam.radial_segments = 12
		seam.height = 0.012
		seam.top_radius = radius * (1.21 if distance < 0.11 else 1.14)
		seam.bottom_radius = seam.top_radius
		_fp_part(arm, seam, Vector3(0, 0, -distance), Vector3(-PI * 0.5, 0, 0), hand_mat if distance < 0.11 else sleeve_mat)
	for finger in 4:
		var pad := CapsuleMesh.new()
		pad.radius = radius * 0.23
		pad.height = radius * 1.25
		pad.radial_segments = 8
		pad.rings = 3
		_fp_part(arm, pad, Vector3((finger - 1.5) * radius * 0.45, radius * 0.72, 0.016), Vector3(1.2, 0, 0), hand_mat)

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
	var kind := "gunmetal" if metallic >= 0.4 else "fabric"
	if metallic < 0.4 and color.v < 0.10:
		kind = "glove"
	return PBR.surface(kind, color.lightened(0.065), metallic, roughness)


func _process(delta: float) -> void:
	# A peer can already be back in the lobby while this results screen is open.
	# Stop sending transforms to actor paths that are about to disappear.
	if _match_ended or NetworkManager.match_state == NetworkManager.MatchState.POST_MATCH:
		return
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
	var blend: float = exp_blend(REMOTE_SMOOTH_SPEED, delta)
	var previous := global_position
	if _is_server_side():
		if not _pending_move.is_empty():
			_accept_move.callv(_pending_move)
			_pending_move.clear()
		previous = _last_host_position
		_last_host_position = _net_target_pos
		_net_sync_timer += delta
		if _net_sync_timer >= NET_SYNC_INTERVAL:
			_net_sync_timer = 0.0
			_publish_state(_net_target_yaw, _net_target_pitch, _net_move_speed, _net_crouched)
	var teleport := previous.distance_to(_net_target_pos) > 8.0
	if teleport:
		global_position = _net_target_pos
	else:
		global_position = global_position.lerp(_net_target_pos, blend)
	rotation.y = lerp_angle(rotation.y, _net_target_yaw, blend)

	# Observers mirror the countdown for visuals only.
	if not _is_server_side() and _spawn_protect_timer > 0.0 and not _dead:
		_spawn_protect_timer = maxf(0.0, _spawn_protect_timer - delta)

	if _remote_rig != null and not _dead:
		# v0.2.2: ease the rig into / out of its crouched squash (the capsule + head hitbox
		# already switched instantly in _apply_remote_stance).
		var target_scale_y: float = CROUCH_RIG_SCALE if _net_crouched else 1.0
		_remote_rig.scale.y = lerpf(_remote_rig.scale.y, target_scale_y, exp_blend(14.0, delta))
		# Require actual travel too, in case state packets stop.
		var travel := global_position - previous
		var moving := Vector2(travel.x, travel.z).length() > 0.8 * delta
		_update_footsteps(delta, moving and not teleport and _net_move_speed > 0.8,
			_net_move_speed > WALK_SPEED + 0.1, _net_crouched, true)
		_remote_rig.remote_view(delta, _net_target_pitch)
		_remote_rig.update_locomotion(delta, _net_move_speed, false)
		_sync_remote_head_hitbox()


## v0.2.2: frame-rate-independent smoothing factor. lerp(a, b, exp_blend(speed, delta))
## covers the same fraction of the gap per second whatever the frame rate.
static func exp_blend(speed: float, delta: float) -> float:
	return 1.0 - exp(-speed * maxf(delta, 0.0))


## Head hit-region height for the current replicated stance.
func _remote_head_base_height() -> float:
	return CROUCH_HEAD_HEIGHT if _net_crouched else REMOTE_HEAD_HEIGHT


func _sync_remote_head_hitbox() -> void:
	if _remote_rig == null or _remote_head_area == null:
		return
	var local_head: Vector3 = to_local(_remote_rig.get_head_world_position())
	var standard: Vector3 = Vector3(0, _remote_head_base_height(), 0)
	var offset: Vector3 = local_head - standard
	if offset.length() > 0.15:
		offset = offset.normalized() * 0.15
	_remote_head_area.position = standard + offset


func _broadcast_state() -> void:
	# This speed drives remote strides and footsteps. Replicas never run floor physics.
	var horiz_speed := 0.0
	if is_on_floor() and not (_dead or _paused or _match_ended):
		horiz_speed = Vector2(velocity.x, velocity.z).length()
	var pitch: float = head_pivot.rotation.x if head_pivot != null else 0.0
	if multiplayer.is_server():
		_publish_state(rotation.y, pitch, horiz_speed, _crouched)
	elif not _dead:
		_movement_seq += 1
		_rpc_move.rpc_id(1, _movement_seq, _life, global_position, rotation.y, pitch, horiz_speed, _crouched)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_move(seq: int, life: int, pos: Vector3, yaw: float, pitch: float, speed: float, crouch: bool) -> void:
	# A queued packet can arrive after the lobby has detached the old arena.
	if not is_inside_tree():
		return
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == peer_id:
		# Coalesce bursts so at most one capsule sweep runs per host frame.
		if life == _life and seq > _movement_seq and (_pending_move.is_empty() or seq > _pending_move[0]):
			_pending_move = [seq, life, pos, yaw, pitch, speed, crouch]


func _accept_move(seq: int, life: int, pos: Vector3, yaw: float, pitch: float, speed: float, crouch: bool) -> void:
	if _dead or life != _life or seq <= _movement_seq or not Combat.in_arena(pos) \
			or not is_finite(yaw) or not is_finite(pitch) or not is_finite(speed):
		return
	_movement_seq = seq
	if crouch and not _net_crouched:
		_apply_remote_stance(true)
	var safe := _host_validate_client_position(pos)
	global_position = safe
	if _net_crouched and not crouch:
		crouch = test_move(global_transform, Vector3.UP * (STAND_HEIGHT - CROUCH_HEIGHT))
	_rpc_sync_state(safe, yaw, pitch, clampf(speed, 0.0, NET_MAX_PLANAR_SPEED), false, crouch)


# Publish even when the owner is silent (death, packet loss or respawn).
func _publish_state(yaw: float, pitch: float, speed: float, crouch: bool) -> void:
	_snapshot_seq += 1
	# Repeat the host-approved model for late joiners and dropped snapshots.
	var manager := _host_weapons if _host_weapons != null else weapon_manager
	var slot: int = manager.current_slot if manager else 0
	_sync_remote_model(slot)
	_rpc_snapshot.rpc(_snapshot_seq, global_position, yaw, pitch, speed, _dead, crouch, slot)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_snapshot(seq: int, pos: Vector3, yaw: float, pitch: float, speed: float, dead: bool, crouch: bool, slot := 0) -> void:
	if _sent_by_host() and not is_local_authority():
		_apply_snapshot(seq, pos, yaw, pitch, speed, dead, crouch, slot)


func _apply_snapshot(seq: int, pos: Vector3, yaw: float, pitch: float, speed: float, dead: bool, crouch: bool, slot := 0) -> void:
	if seq <= _snapshot_seq:
		return
	_snapshot_seq = seq
	_sync_remote_model(slot)
	if dead != _dead:
		global_position = pos
		_set_remote_dead_visual(dead)
	_rpc_sync_state(pos, yaw, pitch, speed, dead, crouch)


func _sync_remote_model(slot: int) -> void:
	if _remote_rig and slot > 0 and slot < WeaponManagerScript.SLOT_MODELS.size():
		_remote_rig.set_weapon_model(WeaponManagerScript.SLOT_MODELS[slot])


# Internal only. Player nodes belong to their owners, so this cannot be an authority RPC.
func _rpc_sync_state(pos: Vector3, yaw: float, pitch: float, move_speed: float, _dead_state: bool, crouched: bool = false) -> void:
	_net_target_pos = pos
	_net_target_yaw = yaw
	_net_target_pitch = pitch
	_net_move_speed = move_speed
	# v0.2.2 (Bug #12): mirror the owner's stance on every peer (host included) so the
	# capsule, head hit-region and rig all match a crouched operator.
	if not _dead and crouched != _net_crouched:
		_apply_remote_stance(crouched)


func _host_validate_client_position(safe: Vector3) -> Vector3:
	var now := Time.get_ticks_msec()
	var ref := _net_target_pos
	if _dead or not Combat.in_arena(safe):
		return ref
	var elapsed := 0.0
	if _net_last_sync_msec >= 0:
		elapsed = clampf((now - _net_last_sync_msec) / 1000.0, 0.0, NET_MAX_SYNC_GAP)
	_net_last_sync_msec = now

	# Mirror ArenaSession's nearest-spawn rule. Never accept an arbitrary
	# destination merely because the last sample was below the map.
	if ref.y <= NET_FALL_RESCUE_Y and safe.y > NET_FALL_RESCUE_Y:
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("get_player_spawn_points"):
			var nearest := ref
			var best := INF
			for point: Vector3 in scene.get_player_spawn_points():
				var distance := Vector2(point.x - ref.x, point.z - ref.z).length_squared()
				if distance < best:
					best = distance
					nearest = point
			if safe.distance_to(nearest) < 1.0 and Combat.in_arena(nearest) \
					and not _spawn_blocked(get_world_3d().direct_space_state, nearest):
				return nearest

	# Planar speed budget: credit refills at the max legal speed. The cap is a small burst
	# (absorbs packet jitter) plus whatever could legally be covered since the last packet,
	# so a lag spike is not mistaken for speed but saved-up credit cannot be banked.
	var refill: float = NET_MAX_PLANAR_SPEED * elapsed
	_net_move_credit = minf(NET_MOVE_BURST + refill, _net_move_credit + refill)
	var planar: Vector2 = Vector2(safe.x - ref.x, safe.z - ref.z)
	var planar_len: float = planar.length()
	if planar_len > _net_move_credit:
		planar = planar * (_net_move_credit / planar_len)
		planar_len = _net_move_credit
	_net_move_credit = maxf(0.0, _net_move_credit - planar_len)

	var vertical_refill := NET_MAX_VERTICAL_SPEED * elapsed
	_net_vertical_credit = minf(NET_VERTICAL_SLACK + vertical_refill, _net_vertical_credit + vertical_refill)
	var dy := clampf(safe.y - ref.y, -_net_vertical_credit, _net_vertical_credit)
	_net_vertical_credit -= absf(dy)
	# Sweep the actual stance capsule. A second sweep allows sliding along floors and walls.
	var motion := Vector3(planar.x, dy, planar.y)
	var collision := move_and_collide(motion, true)
	var validated := ref + motion
	if collision:
		validated = ref + collision.get_travel()
		var slide := collision.get_remainder().slide(collision.get_normal())
		var start := global_transform
		start.origin = validated
		if not test_move(start, slide):
			validated += slide
	if not Combat.in_arena(validated):
		validated = ref
	if validated.distance_to(safe) > NET_CORRECTION_THRESHOLD and peer_id in multiplayer.get_peers() \
			and now - _net_last_correction_msec >= NET_CORRECTION_COOLDOWN_MSEC:
		_net_last_correction_msec = now
		_rpc_owner_correct_position.rpc_id(peer_id, validated)
	return validated


## Host -> owner: your reported position was implausible; snap back to `pos`.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_owner_correct_position(pos: Vector3) -> void:
	if not _sent_by_host() or not is_local_authority() or _dead:
		return
	global_position = pos
	velocity = Vector3.ZERO


# ---------------------------------------------------------------------------
# v0.2.2 stance helpers (Bug #12)
# ---------------------------------------------------------------------------

## True while this operator is crouched (local: our own stance; remote: replicated stance).
func is_crouched() -> bool:
	return _net_crouched if not is_local_authority() else _crouched


## Resizes the movement / body-hit capsule for a stance. The bottom stays at the feet
## (origin), so crouching never lifts you off the floor.
func _apply_capsule_stance(crouched: bool) -> void:
	if _collider == null:
		return
	var cap: CapsuleShape3D = _collider.shape as CapsuleShape3D
	if cap == null:
		return
	var h: float = CROUCH_HEIGHT if crouched else STAND_HEIGHT
	cap.height = h
	if _remote_head_area != null:
		_remote_head_area.position.y = CROUCH_HEAD_HEIGHT if crouched else REMOTE_HEAD_HEIGHT
	_collider.position = Vector3(0, h * 0.5, 0)


## True when there is head room to grow from the crouched capsule back to full height:
## sweeps the current (crouched) capsule straight up by the height difference.
func _can_stand_up() -> bool:
	if not _crouched or not is_inside_tree() or _collider == null:
		return true
	return not test_move(global_transform, Vector3(0, STAND_HEIGHT - CROUCH_HEIGHT, 0))


## Local operator: try to enter / leave crouch. Standing up is refused under low cover,
## so you stay crouched until you move out from under it. Returns the resulting stance.
func _set_local_crouch(want_crouch: bool) -> bool:
	if want_crouch and not _crouched:
		_crouched = true
		_apply_capsule_stance(true)
	elif not want_crouch and _crouched and _can_stand_up():
		_crouched = false
		_apply_capsule_stance(false)
	return _crouched


## Remote proxy: apply the owner's stance to the capsule and head hit-region instantly.
func _apply_remote_stance(crouched: bool) -> void:
	_net_crouched = crouched
	_apply_capsule_stance(crouched)
	if _remote_head_area != null:
		_remote_head_area.position = Vector3(0, _remote_head_base_height(), 0)


## Collapses / restores a REMOTE operator's third-person rig and hitboxes.
func _set_remote_dead_visual(dead_state: bool) -> void:
	_dead = dead_state
	# Every death / respawn resets to a standing stance (normal collapse + fresh spawn).
	_apply_remote_stance(false)
	if _remote_rig != null:
		_remote_rig.scale = Vector3.ONE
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
	if _is_multiplayer() and multiplayer.is_server():
		if _remote_rig:
			_remote_rig.remote_shot()
		_rpc_spawn_remote_tracer.rpc(from_pos, to_pos)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_spawn_remote_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	if not _sent_by_host() or is_local_authority() or not Combat.in_arena(from_pos) \
			or not to_pos.is_finite() or from_pos.distance_to(to_pos) > 165.0:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var dist: float = from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	if _remote_rig:
		_remote_rig.remote_shot()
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
			var sens: float = base_sens * _look_multiplier(false)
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
	elif not _dead and not _paused and not _match_ended and weapon_manager != null:
		# Use the source event so a mouse wheel notch always cycles the full kit,
		# even when a controller is connected or the stick is still moving.
		for action in ["weapon_prev", "weapon_next"]:
			if event.is_action_pressed(action):
				if event is InputEventJoypadMotion and not Input.is_action_just_pressed_by_event(action, event):
					return
				var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
				weapon_manager.cycle_weapon(1 if action == "weapon_next" else -1,
					pad and GameConfig.controls.options.guns_only)
				get_viewport().set_input_as_handled()
				return


func _reset_stride() -> void:
	_stride = Stride.new()
	_stride_origin = Vector3.INF


func realism_carry(delta: float, aiming: bool) -> Vector3:
	if not realism_active or not is_local_authority():
		return Vector3.ZERO
	return _stride.carry(delta, aiming) * _get_camera_shake_scale()


## Small camera-relative counter-motion for the local rifle study only.
func rifle_carry() -> Vector3:
	if is_aiming():
		return Vector3.ZERO
	var phase := _sprint_phase - 0.35
	return Vector3(-0.003 * sin(phase), -0.0035 * cos(2.0 * phase), 0) * _walk_weight * GameConfig.get_camera_shake_scale()


func is_aiming() -> bool:
	return _aim_latched if GameConfig.controls.options.toggle_ads else Input.is_action_pressed("ads")


func _look_multiplier(stick: bool) -> float:
	var options: Dictionary = GameConfig.controls.options
	if _is_scoped:
		return options.stick_scope if stick else options.mouse_scope
	if is_aiming():
		return options.stick_ads if stick else options.mouse_ads
	return 1.0


func _update_actions() -> void:
	# Sample edges once per physics tick, including analog trigger crossings.
	if GameConfig.controls.options.toggle_ads and Input.is_action_just_pressed("ads"):
		_aim_latched = not _aim_latched
	if GameConfig.controls.options.toggle_crouch and Input.is_action_just_pressed("crouch"):
		_crouch_latched = not _crouch_latched
	if Input.is_action_just_pressed("toggle_flashlight"):
		_toggle_flashlight()
	if weapon_manager == null:
		return
	if Input.is_action_just_pressed("last_firearm"):
		weapon_manager.select_last_firearm()


func _physics_process(delta: float) -> void:
	if not is_local_authority():
		return
	if _dead or _match_ended:
		return

	# Solo pauses the whole tree. Multiplayer pauses only input, so shields still expire.
	if _spawn_protect_timer > 0.0:
		_spawn_protect_timer = maxf(0.0, _spawn_protect_timer - delta)
	if _paused:
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	_update_actions()
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# v0.2.2: crouch really changes the capsule; releasing crouch under low cover keeps
	# you crouched until there is head room (see _set_local_crouch / _can_stand_up).
	var crouching: bool = _set_local_crouch(_crouch_latched if GameConfig.controls.options.toggle_crouch else Input.is_action_pressed("crouch"))
	var is_ads := is_aiming()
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
			var aim_mult: float = _look_multiplier(true)
			var look_speed: float = _get_gamepad_sensitivity() * aim_mult
			var y_sign: float = 1.0 if _is_invert_y() else -1.0
			rotate_y(-dir.x * curved * look_speed * delta)
			head_pivot.rotate_x(dir.y * y_sign * curved * look_speed * delta)
			head_pivot.rotation.x = clampf(head_pivot.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))

	# Smooth camera height for crouch & FOV for ADS (frame-rate independent).
	var target_eye_y: float = CROUCH_EYE_HEIGHT if crouching else STAND_EYE_HEIGHT
	_eye_height = lerpf(_eye_height, target_eye_y, exp_blend(EYE_SMOOTH_SPEED, delta))
	var base_fov: float = _get_base_fov()
	var target_fov: float = SCOPED_FOV if _is_scoped else (ADS_FOV if is_ads else base_fov)
	if is_ads and weapon_manager != null:
		target_fov = weapon_manager.weapons[weapon_manager.current_slot].get("ads_fov", target_fov)
	camera.fov = lerpf(camera.fov, target_fov, exp_blend(FOV_SMOOTH_SPEED, delta))
	if hud != null:
		hud.set_ads(is_ads)

	# v0.2.2: analog movement. A half-tilted stick walks at half speed; keyboard input
	# (and full stick tilt) is clamped to length 1.0 so diagonals are never faster.
	var input_dir: Vector2 = read_move_input()
	var planar: Vector3 = compute_move_velocity(input_dir, speed)

	if input_dir != Vector2.ZERO:
		velocity.x = planar.x
		velocity.z = planar.z
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 10.0 * delta)

	var fall_speed: float = -velocity.y
	var start := global_position
	if realism_active and _stride_origin != Vector3.INF and not start.is_equal_approx(_stride_origin):
		_reset_stride()
		_was_on_floor = true # A position correction is not a landing.
	move_and_slide()

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var landed := is_on_floor() and not _was_on_floor and fall_speed > LAND_MIN_FALL_SPEED
	_update_camera_motion(delta, fall_speed, sprinting and horiz_speed > 1.0)

	if realism_active:
		_footstep_timer = maxf(0.0, _footstep_timer - delta)
		_stride_origin = global_position
		var travel := global_basis.inverse() * (global_position - start)
		if _stride.advance(delta, travel, is_on_floor(), fall_speed if landed else 0.0,
				WALK_SPEED, SPRINT_SPEED, crouching):
			var audio := get_node_or_null("/root/AudioManager")
			if audio != null:
				audio.play_footstep(sprinting, audio.resolve_footstep_surface(self), crouching, true)
			_footstep_timer = 0.1 # Avoid a second contact on an immediate swap.
	else:
		_update_footsteps(delta, is_on_floor() and horiz_speed > 0.8, sprinting, crouching, false)


func _update_footsteps(delta: float, moving: bool, sprinting: bool, crouching: bool, spatial: bool) -> void:
	if moving:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			var am := get_node_or_null("/root/AudioManager")
			if am != null:
				# v0.4.0: read the floor's "audio_surface" tag (concrete / metal / rubble).
				var surface: String = am.resolve_footstep_surface(self)
				if spatial:
					am.play_footstep_3d(global_position, "", surface, sprinting)
				else:
					am.play_footstep(sprinting, surface, crouching)
			_footstep_timer = 0.32 if sprinting else (0.58 if crouching else 0.45)
	else:
		_footstep_timer = min(_footstep_timer, 0.1)


## v0.2.2: movement input as a Vector2 (x = strafe, y = forward/back), length <= 1.0.
## Uses the player's gamepad deadzone (rescaled so motion starts smoothly just past it)
## instead of the 0.5 default action deadzone, so gentle stick tilts are honoured.
func read_move_input() -> Vector2:
	var v: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back", _get_gamepad_deadzone())
	return v.limit_length(1.0)


## v0.2.2: world-space horizontal velocity for an input vector. Magnitude is preserved
## (NOT normalized) so partial stick deflection gives proportional speed; clamped to 1.0.
func compute_move_velocity(input_dir: Vector2, speed: float) -> Vector3:
	var clamped: Vector2 = input_dir.limit_length(1.0)
	var dir: Vector3 = transform.basis * Vector3(clamped.x, 0.0, clamped.y)
	dir.y = 0.0
	return dir * speed


func _get_camera_shake_scale() -> float:
	if GameConfig.has_method("get_camera_shake_scale"):
		return float(GameConfig.call("get_camera_shake_scale"))
	return 1.0


## v0.2.2 camera feel (Design #6): landing compression, sprint sway and the decaying
## directional hit kick. All of it is cosmetic camera offset — aim direction, recoil and
## hitboxes are untouched — and scaled by GameConfig.camera_shake_scale.
func _update_camera_motion(delta: float, fall_speed: float, sprint_moving: bool) -> void:
	var on_floor: bool = is_on_floor()
	var shake: float = _get_camera_shake_scale()

	# Landing compression: a quick dip proportional to how hard we hit the ground.
	if on_floor and not _was_on_floor and fall_speed > LAND_MIN_FALL_SPEED:
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.play_landing(audio.resolve_footstep_surface(self), fall_speed)
		# The first floor contact already supplied this step.
		_footstep_timer = 0.24
		var dip: float = minf((fall_speed - LAND_MIN_FALL_SPEED) * LAND_DIP_PER_MPS, LAND_DIP_MAX)
		_land_offset = minf(_land_offset, -dip * shake)
		if shake > 0.0 and fall_speed > 8.0:
			_rumble(0.1, 0.25 * shake, 0.08)
	_was_on_floor = on_floor
	_land_offset = lerpf(_land_offset, 0.0, exp_blend(LAND_RECOVER_SPEED, delta))

	# Subtle sprint sway: a small vertical bob + roll, faded in / out.
	var sprint_target: float = 1.0 if (sprint_moving and on_floor) else 0.0
	_sprint_weight = lerpf(_sprint_weight, sprint_target, exp_blend(8.0, delta))
	var pace := clampf(Vector2(velocity.x, velocity.z).length() / WALK_SPEED, 0.0, 1.0)
	_walk_weight = lerpf(_walk_weight, pace if on_floor else 0.0, exp_blend(8.0, delta))
	_sprint_phase = fmod(_sprint_phase + delta * lerpf(6.0, 9.5, _sprint_weight), TAU)
	_breath = fmod(_breath + delta * 1.65, TAU)
	var bob_y: float = -absf(sin(_sprint_phase)) * SPRINT_BOB_HEIGHT * _sprint_weight * shake
	var roll: float = sin(_sprint_phase) * deg_to_rad(SPRINT_ROLL_DEG) * _sprint_weight * shake

	# Directional hit kick decays back to level.
	_hit_kick = _hit_kick.lerp(Vector2.ZERO, exp_blend(HIT_KICK_RECOVER_SPEED, delta))

	if head_pivot != null:
		head_pivot.position.y = _eye_height + _land_offset
	if camera != null:
		var motion := shake * (0.18 if is_aiming() else 1.0)
		var stride := _walk_weight * motion * (1.0 - _sprint_weight)
		camera.position.x = 0.012 * stride * sin(_sprint_phase)
		camera.position.y = bob_y + 0.008 * stride * cos(2.0 * _sprint_phase) + 0.004 * motion * sin(_breath)
		roll += 0.006 * stride * sin(_sprint_phase)
		camera.position.z = _hit_kick.x
		camera.rotation.z = roll + _hit_kick.y


## v0.2.2: nudge the camera away from where a hit came from (a frontal hit shoves it back,
## a hit from the right rolls it left). Only roll + position change, never pitch / yaw, so
## the crosshair stays exactly where you aimed. Scaled by camera_shake_scale; 0 = off.
func _apply_damage_kick(attacker_pos: Vector3, has_attacker_pos: bool) -> void:
	var shake: float = _get_camera_shake_scale()
	if shake <= 0.0:
		return
	var kick: float = deg_to_rad(HIT_KICK_DEG) * shake
	var shove: float = HIT_SHOVE * shake
	if not has_attacker_pos:
		_hit_kick += Vector2(shove * 0.5, 0.0)
		return
	var to_attacker: Vector3 = attacker_pos - global_position
	to_attacker.y = 0.0
	if to_attacker.length_squared() < 0.0001:
		return
	to_attacker = to_attacker.normalized()
	var fwd: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	var front: float = fwd.dot(to_attacker)
	var side: float = right.dot(to_attacker)
	_hit_kick.x = clampf(_hit_kick.x + front * shove, -shove * 2.0, shove * 2.0)
	_hit_kick.y = clampf(_hit_kick.y + side * kick, -kick * 2.0, kick * 2.0)


func apply_recoil(amount: float) -> void:
	if head_pivot == null:
		return
	head_pivot.rotation.x = clampf(head_pivot.rotation.x + amount, deg_to_rad(-85.0), deg_to_rad(85.0))


## Returns true when the damage was accepted (drives the shooter's hitmarker), false when
## rejected: dead, match over, co-op/team friendly fire, or spawn shield.
func apply_damage(amount: float, is_headshot: bool, is_explosive: bool, attacker: Node3D) -> bool:
	if _match_ended or not Combat.accepts(self, attacker, amount):
		return false
	if not _is_server_side():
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
	_server_apply_damage(amount, is_headshot, is_explosive, _attacker_entity_id(attacker), attacker_name, weapon_name, attacker_pos, has_attacker_pos)
	return true


func _attacker_entity_id(attacker: Node) -> String:
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("get_entity_id"):
		return String(attacker.call("get_entity_id"))
	return ""


## Reliable input stream on the shooter's node. No target, origin, damage or
## hit region crosses the wire. The sender must own this exact operator.
func send_weapon_input(action: String, slot: int, aim: Vector3, ads: bool) -> void:
	if not _is_server_side() and is_local_authority():
		_rpc_weapon_input.rpc_id(1, action, slot, aim, ads)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_weapon_input(action: String, slot: int, aim: Vector3, ads: bool) -> void:
	if _host_weapons == null or multiplayer.get_remote_sender_id() != peer_id:
		return
	var reason := _host_weapons.host_input(action, slot, aim, ads)
	if reason != "":
		MatchManager.note_rejected_net_hit(peer_id, reason)


func confirm_shot(head: bool, armor_hit: bool, broke: bool, killed: bool) -> void:
	if not _is_server_side():
		return
	if is_local_authority():
		weapon_manager.present_hit(head, armor_hit, broke, killed)
	elif peer_id in multiplayer.get_peers():
		_rpc_confirm_shot.rpc_id(peer_id, head, armor_hit, broke, killed)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_confirm_shot(head: bool, armor_hit: bool, broke: bool, killed: bool) -> void:
	if _sent_by_host() and is_local_authority():
		weapon_manager.present_hit(head, armor_hit, broke, killed)


## Retired v0.4.0 endpoint. Fail closed for stale clients.
@rpc("any_peer", "call_remote", "reliable")
func rpc_take_damage(_amount: float, _head: bool, _explosive: bool, _name: String,
		_weapon: String, _pos := Vector3.ZERO, _has_pos := false) -> void:
	if multiplayer.is_server():
		MatchManager.note_rejected_net_hit(multiplayer.get_remote_sender_id(), "legacy_damage")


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

	if _is_multiplayer():
		_rpc_damage_flash.rpc(is_headshot)
	if is_local_authority():
		_play_local_hit_feedback(absorbed > 0.0, armor_broke, attacker_pos, has_attacker_pos)
	else:
		if _remote_rig != null:
			_remote_rig.remote_hit()
			_remote_rig.flash_damage(is_headshot)
		_rpc_owner_hit.rpc_id(peer_id, hp, armor, absorbed > 0.0, armor_broke, attacker_pos, has_attacker_pos)

	if hp <= 0.0:
		_server_process_death(attacker_id, attacker_name, weapon_name, is_headshot)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_damage_flash(head: bool) -> void:
	if _sent_by_host() and _remote_rig != null and not _dead:
		_remote_rig.remote_hit()
		_remote_rig.flash_damage(head)


## Owner-side hit effects: HUD vitals, damage flash, direction marker, rumble, armor sound.
func _play_local_hit_feedback(armor_hit: bool, armor_broke: bool, attacker_pos: Vector3, has_attacker_pos: bool) -> void:
	if armor_hit:
		var am := get_node_or_null("/root/AudioManager")
		if am != null:
			am.play_armor_hit(armor_broke)
	_rumble(0.25, 0.55, 0.16)
	_apply_damage_kick(attacker_pos, has_attacker_pos)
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
	_aim_latched = false
	_crouch_latched = false
	_dead = true
	if _host_weapons != null:
		_host_weapons.clear_scope()
	_respawn_timer = RESPAWN_DELAY
	velocity = Vector3.ZERO
	record_death_position(global_position, peer_id)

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
	_aim_latched = false
	_crouch_latched = false
	_dead = true
	_remote_head_shape.set_deferred("disabled", true)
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
		_face_arena_center()
		_net_target_pos = pos
		_life += 1
		_net_vertical_credit = NET_VERTICAL_SLACK
		_net_move_speed = 0.0
		_net_target_yaw = rotation.y
		_net_move_credit = NET_MOVE_BURST
		_net_last_sync_msec = -1
		_set_remote_dead_visual(false)
		_rpc_owner_respawn.rpc_id(peer_id, pos, _life)


## Host -> owner: respawn now at `pos`.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_owner_respawn(pos: Vector3, life: int) -> void:
	if not _sent_by_host() or not is_local_authority():
		return
	_life = life
	_respawn(pos)


## Owner-side respawn (position chosen by the host / solo game).
func _respawn(pos: Vector3) -> void:
	_dead = false
	_remote_head_shape.set_deferred("disabled", false)
	_spawn_protect_timer = SPAWN_PROTECT_DURATION
	hp = 100.0
	armor = 0.0
	velocity = Vector3.ZERO
	global_position = pos
	if _is_multiplayer():
		_face_arena_center()
	_reset_stance_and_camera()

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


# ---------------------------------------------------------------------------
# v0.2.2 smart respawn (Design #7b). Solo / host only. Every candidate spawn point gets a
# score; the highest wins. The score rewards distance from enemies (up to a "far enough"
# cap, so we don't always pick the same far corner) and punishes:
#   - enemies with a clear line of sight to the point (spawning in someone's crosshair),
#   - enemies close by,
#   - the point being occupied / blocked (another body or geometry in the standing capsule),
#   - recent death positions (ours most of all), so you don't respawn into the same fight.
# ---------------------------------------------------------------------------

## Remembers where an operator died so the next few respawns steer away from it.
static func record_death_position(pos: Vector3, victim_peer: int) -> void:
	_recent_deaths.append({"pos": pos, "msec": Time.get_ticks_msec(), "peer": victim_peer})
	while _recent_deaths.size() > 24:
		_recent_deaths.pop_front()


static func clear_recent_deaths() -> void:
	_recent_deaths.clear()


func _recent_death_entries() -> Array[Dictionary]:
	var now: int = Time.get_ticks_msec()
	var fresh: Array[Dictionary] = []
	for entry in _recent_deaths:
		if now - int(entry.get("msec", 0)) <= SPAWN_DEATH_MEMORY_MSEC:
			fresh.append(entry)
	_recent_deaths = fresh
	return fresh


## Living hostile bodies (Node3D) for respawn scoring. Teammates are skipped in TDM / Co-op.
func _collect_respawn_enemies() -> Array[Node3D]:
	var enemies: Array[Node3D] = []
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
		enemies.append(node as Node3D)
	return enemies


## Every other living body (friend or foe) — used for the occupancy check.
func _collect_respawn_bodies() -> Array[Node3D]:
	var bodies: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("damageable"):
		if node == self or not (node is Node3D):
			continue
		if node.has_method("is_dead") and node.is_dead():
			continue
		bodies.append(node as Node3D)
	return bodies


## True when a ray from the enemy's eyes to a standing operator's chest at `pt` is not
## blocked by world geometry (other characters never count as cover).
func _spawn_visible_from(space: PhysicsDirectSpaceState3D, eye: Vector3, pt: Vector3, exclude: Array[RID]) -> bool:
	if space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, pt + Vector3(0, 1.4, 0))
	query.exclude = exclude
	query.collide_with_areas = false
	return space.intersect_ray(query).is_empty()


## True when a standing capsule at `pt` would overlap world geometry or another body.
func _spawn_blocked(space: PhysicsDirectSpaceState3D, pt: Vector3) -> bool:
	if space == null:
		return false
	var probe := CapsuleShape3D.new()
	probe.radius = CAPSULE_RADIUS * 0.95
	probe.height = STAND_HEIGHT - 0.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	# Lifted slightly so the floor the point sits on doesn't count as "blocked".
	query.transform = Transform3D(Basis.IDENTITY, pt + Vector3(0, STAND_HEIGHT * 0.5 + 0.08, 0))
	query.collision_mask = collision_mask
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	return not space.intersect_shape(query, 1).is_empty()


## Scores one candidate spawn point (higher = safer). Pure maths apart from the optional
## physics checks, so tests can call it directly.
func score_spawn_point(
	pt: Vector3,
	enemy_positions: Array[Vector3],
	body_positions: Array[Vector3],
	deaths: Array[Dictionary],
	space: PhysicsDirectSpaceState3D = null,
	los_exclude: Array[RID] = []
) -> float:
	var score: float = 0.0

	# Distance balance: reward the nearest-enemy distance up to a cap, plus a little for
	# being far from the enemy group overall.
	if enemy_positions.is_empty():
		score += SPAWN_IDEAL_ENEMY_DIST
	else:
		var nearest: float = INF
		var total: float = 0.0
		for e in enemy_positions:
			var d: float = pt.distance_to(e)
			nearest = minf(nearest, d)
			total += d
			if d < SPAWN_NEAR_ENEMY_RADIUS:
				score -= SPAWN_NEAR_ENEMY_PENALTY * (1.0 - d / SPAWN_NEAR_ENEMY_RADIUS)
			# Line-of-sight safety (only enemies close enough to matter).
			if space != null and d < 80.0 and _spawn_visible_from(space, e + Vector3(0, 1.5, 0), pt, los_exclude):
				score -= SPAWN_LOS_PENALTY
		score += minf(nearest, SPAWN_IDEAL_ENEMY_DIST)
		score += 0.1 * minf(total / float(enemy_positions.size()), 60.0)

	# Occupancy / clearance.
	for b in body_positions:
		if Vector2(pt.x - b.x, pt.z - b.z).length() < SPAWN_OCCUPIED_RADIUS and absf(pt.y - b.y) < 2.0:
			score -= SPAWN_OCCUPIED_PENALTY
			break
	if space != null and _spawn_blocked(space, pt):
		score -= SPAWN_OCCUPIED_PENALTY

	# Recent deaths (our own count fully, other operators' at 60%).
	for entry in deaths:
		var dpos: Vector3 = entry.get("pos", Vector3.ZERO)
		var dd: float = pt.distance_to(dpos)
		if dd < SPAWN_DEATH_RADIUS:
			var weight: float = 1.0 if int(entry.get("peer", -1)) == peer_id else 0.6
			score -= SPAWN_DEATH_PENALTY * weight * (1.0 - dd / SPAWN_DEATH_RADIUS)
	return score


## v0.2.2: respawn always stands you up with a level, settled camera.
func _reset_stance_and_camera() -> void:
	_reset_stride()
	_crouched = false
	_apply_capsule_stance(false)
	_eye_height = STAND_EYE_HEIGHT
	_land_offset = 0.0
	_footstep_timer = 0.0
	_sprint_weight = 0.0
	_hit_kick = Vector2.ZERO
	_was_on_floor = true
	if head_pivot != null:
		head_pivot.position.y = STAND_EYE_HEIGHT
	if camera != null:
		camera.position = Vector3.ZERO
		camera.rotation.z = 0.0


func _pick_respawn_position() -> Vector3:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("get_player_spawn_points"):
		return spawn_position

	var points: Array = scene.get_player_spawn_points()
	if points.is_empty():
		return spawn_position

	var enemy_nodes: Array[Node3D] = _collect_respawn_enemies()
	var enemy_positions: Array[Vector3] = []
	for n in enemy_nodes:
		enemy_positions.append(n.global_position)
	var body_positions: Array[Vector3] = []
	var los_exclude: Array[RID] = [get_rid()]
	for b in _collect_respawn_bodies():
		body_positions.append(b.global_position)
		if b is CollisionObject3D:
			los_exclude.append((b as CollisionObject3D).get_rid())
	var deaths: Array[Dictionary] = _recent_death_entries()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if is_inside_tree() else null

	var best_point: Vector3 = points[0] as Vector3
	var best_score: float = -INF
	for raw_pt in points:
		var pt: Vector3 = raw_pt as Vector3
		# Tiny jitter so equally-safe points rotate instead of always picking the first.
		var score: float = score_spawn_point(pt, enemy_positions, body_positions, deaths, space, los_exclude) + randf() * 1.5
		if score > best_score:
			best_score = score
			best_point = pt
	return best_point


func _set_paused(paused: bool) -> void:
	if _match_ended:
		return
	_paused = paused
	_aim_latched = false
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
	if _dead or _match_ended or not _is_server_side():
		return
	if _is_multiplayer() and not is_local_authority():
		if _remote_rig != null:
			_remote_rig.flash_stun()
		_rpc_apply_flashbang.rpc_id(peer_id, origin, intensity)
		return
	_apply_local_flashbang(origin, intensity)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_apply_flashbang(origin: Vector3, intensity: float) -> void:
	if _sent_by_host() and is_local_authority() and not _dead:
		_apply_local_flashbang(origin, clampf(intensity, 0.0, 1.0))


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
		"rocket_only", "plasma_only":
			if not GameConfig.is_switchyard() or not GameConfig.split_power:
				return false
			if pickup_type == "rocket_only":
				weapon_manager.grant_rocket_only()
				hud.show_toast("MAIL CAR  /  RPG-7 ACQUIRED")
			else:
				weapon_manager.grant_plasma_only()
				hud.show_toast("SERVICE TRENCH  /  PHASE-40 ACQUIRED")
			collected = true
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
	# v0.3.1 (Finding #13): only a vest the host actually awarded to this peer counts.
	if now - _vest_grant_msec > VEST_GRANT_WINDOW_MSEC:
		return
	_vest_grant_msec = -100000  # one grant = one vest
	_last_vest_report_msec = now
	armor = 100.0


## v0.3.1 host only: pickup.gd calls this on the winner's host-side proxy right before it
## grants a crate, so the matching client report (_rpc_report_vest) is accepted.
func host_note_pickup_grant(pickup_type: String) -> void:
	if not _is_server_side():
		return
	if pickup_type == "vest":
		_vest_grant_msec = Time.get_ticks_msec()
	elif _host_weapons != null:
		if pickup_type == "rpg":
			_host_weapons.grant_rpg()
		elif pickup_type == "rocket_only" and GameConfig.is_switchyard() and GameConfig.split_power:
			_host_weapons.grant_rocket_only()
		elif pickup_type == "plasma_only" and GameConfig.is_switchyard() and GameConfig.split_power:
			_host_weapons.grant_plasma_only()
		elif pickup_type == "ammo":
			_host_weapons.resupply_ammo()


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
