extends Node3D
## Manages all weapon & tactical slots for BioMech War:
## [1] AR-15, [2] MP5, [3] 1911 .45, [4] RPG, [5] Frag Grenade, [6] Flashbang,
## [7] M870 Shotgun, [8] M24 Sniper, [9] Phase-40 Plasma, [0]/[F] Smoke Grenade (slot 10).

const RocketScript := preload("res://scripts/projectile_rocket.gd")
const GrenadeScript := preload("res://scripts/projectile_grenade.gd")
const ArcClamp := preload("res://scripts/arc_clamp.gd")
const FxManagerScript := preload("res://scripts/fx_manager.gd")
const SwitchResources := preload("res://scripts/realism/switch_resources.gd")
const VaultLight := preload("res://scripts/realism/vault_light.gd")
const RiflePose := preload("res://scripts/rifle_pose.gd")
const Pump := preload("res://scripts/realism/pump.gd")
const PowerKit := preload("res://scripts/realism/power_kit.gd")
const Throwables := preload("res://scripts/realism/throwables.gd")
const Carbines := preload("res://scripts/realism/carbines.gd")
const GripRuntime := preload("res://scripts/realism/grip_runtime.gd")
const RifleRuntime := preload("res://scripts/realism/rifle_runtime.gd")
const WeaponModelsScript := preload("res://scripts/weapon_models.gd")

## v0.1.5 projectiles are owned by a parallel branch (V015-A). They are loaded at runtime
## with ResourceLoader.exists() + load() so this script still compiles and boots cleanly
## before those files are merged (plasma falls back to a hitscan bolt, smoke is skipped).
const PLASMA_PROJECTILE_PATH: String = "res://scripts/projectile_plasma.gd"
const SMOKE_PROJECTILE_PATH: String = "res://scripts/projectile_smoke.gd"

## Slot numbers for the v0.1.5 arsenal (slot 10 is bound to the [0] key).
const SLOT_SHOTGUN: int = 7
const SLOT_SNIPER: int = 8
const SLOT_PLASMA: int = 9
const SLOT_SMOKE: int = 10

## Phase-40 heat model: each bolt adds heat; the gun vents ~28% per second while the
## trigger rests. Hitting 100% locks the weapon for OVERHEAT_TIME seconds.
const PLASMA_HEAT_PER_SHOT: float = 7.5
const PLASMA_COOL_RATE: float = 28.0
const PLASMA_COOL_DELAY: float = 0.25   # brief pause after the last shot before venting starts
const PLASMA_OVERHEAT_TIME: float = 2.2

## Shotgun pellets deal full damage up close and fall off linearly with distance.
const SHOTGUN_FULL_DMG_RANGE: float = 8.0
const SHOTGUN_MIN_DMG_RANGE: float = 30.0
const SHOTGUN_MIN_DMG_MULT: float = 0.4
const SHOTGUN_MAX_RANGE: float = 45.0
## Cosmetic batching for multi-pellet blasts (v0.2.3). Damage is still resolved per pellet;
## only the presentation is aggregated so one trigger pull is cheap to draw and replicate.
## Max impact spark/dust effects drawn per blast (target hits are drawn first).
const SHOTGUN_MAX_IMPACT_FX: int = 4
## Max tracer RPCs sent to remote peers per blast (instead of one per pellet).
const SHOTGUN_REMOTE_TRACERS: int = 3

# --- Physics layers used by hitscan (Godot layer N = bit value 1 << (N - 1)) ---
## Layer 1: world geometry + character movement capsules (bodies).
const WORLD_BODY_MASK: int = 1 << 0
## Layer 5: dedicated damage hit-regions (the "head_hitbox" Area3Ds on players & bots).
## Hitscan queries this layer separately so the overlapping movement capsule can never
## swallow a headshot. (Heads also stay on layer 1 so plasma bolts still see them.)
const HITBOX_LAYER: int = 1 << 4
## Layer 6: non-combat pickups. Never included in any weapon ray mask.
const PICKUP_LAYER: int = 1 << 5

## Hitscan result codes returned by _fire_hitscan().
const HIT_BLOCKED: int = -1   # struck a damageable target that rejected the damage
const HIT_MISS: int = 0
const HIT_BODY: int = 1
const HIT_HEAD: int = 2

signal weapon_updated(weapon_name: String, mag: int, reserve: int, is_reloading: bool)
signal hit_confirmed(is_headshot: bool)
## Emitted when a shot connects with a target that rejected the damage (spawn shield,
## friendly-fire immunity, already dead...). Drives non-confirming HUD feedback.
signal hit_blocked()
signal weapon_fired(recoil_amount: float)
## Emitted when ADS starts/stops on a weapon with "scoped": true (the M24 Sniper).
signal scope_toggled(is_scoped: bool)

const Combat := preload("res://scripts/combat_authority.gd")
var _host_proxy := false
var _next_fire := 0.0
var camera: Node3D
var owner_player: CharacterBody3D

# Share the slot index with observers without sending strings in every snapshot.
const SLOT_MODELS := ["", "ar15", "mp5", "pistol_1911", "rpg7", "frag", "flashbang",
		"shotgun_m870", "sniper_m24", "plasma_rifle", "smoke"]

# Weapon definitions matching docs/DESIGN.md
var weapons: Dictionary = {
	1: {
		"name": "AR-15",
		"type": "hitscan",
		"auto": true,
		"damage": 28.0,
		"fire_rate": 60.0 / 650.0,
		"mag_size": 30,
		"mag": 30,
		"reserve": 120,
		"reload_time": 1.9,
		"recoil": 0.018,
		"unlocked": true,
		"model_id": SLOT_MODELS[1],
		"hip_pos": Vector3(0.24, -0.20, -0.44),
		"ads_pos": Vector3(0.0, -0.082, -0.28),
	},
	2: {
		"name": "MP5",
		"type": "hitscan",
		"auto": true,
		"damage": 20.0,
		"fire_rate": 60.0 / 850.0,
		"mag_size": 30,
		"mag": 30,
		"reserve": 150,
		"reload_time": 1.6,
		"recoil": 0.012,
		"unlocked": true,
		"model_id": SLOT_MODELS[2],
		"hip_pos": Vector3(0.23, -0.19, -0.40),
		"ads_pos": Vector3(0.0, -0.058, -0.26),
	},
	3: {
		"name": "1911 .45",
		"type": "hitscan",
		"auto": false,
		"damage": 38.0,
		"fire_rate": 60.0 / 320.0,
		"mag_size": 8,
		"mag": 8,
		"reserve": 40,
		"reload_time": 1.3,
		"recoil": 0.024,
		"unlocked": true,
		"model_id": SLOT_MODELS[3],
		"hip_pos": Vector3(0.22, -0.18, -0.38),
		"ads_pos": Vector3(0.0, -0.052, -0.32),
	},
	4: {
		"name": "RPG-7",
		"type": "rocket",
		"auto": false,
		"damage": 125.0,
		"fire_rate": 1.4,
		"mag_size": 1,
		"mag": 0,
		"reserve": 0,
		"reload_time": 2.4,
		"recoil": 0.06,
		"unlocked": false,
		"model_id": SLOT_MODELS[4],
		"hip_pos": Vector3(0.28, -0.21, -0.44),
		"ads_pos": Vector3(0.058, -0.068, -0.26),
	},
	5: {
		"name": "FRAG GRENADE",
		"type": "frag",
		"auto": false,
		"damage": 105.0,
		"fire_rate": 0.9,
		"mag_size": 1,
		"mag": 1,
		"reserve": 0,
		"reload_time": 0.4,
		"recoil": 0.01,
		"unlocked": true,
		"model_id": SLOT_MODELS[5],
		"hip_pos": Vector3(0.24, -0.22, -0.40),
		"ads_pos": Vector3(0.14, -0.16, -0.34),
	},
	6: {
		"name": "FLASHBANG",
		"type": "flash",
		"auto": false,
		"damage": 0.0,
		"fire_rate": 0.9,
		"mag_size": 1,
		"mag": 1,
		"reserve": 0,
		"reload_time": 0.4,
		"recoil": 0.01,
		"unlocked": true,
		"model_id": SLOT_MODELS[6],
		"hip_pos": Vector3(0.24, -0.22, -0.40),
		"ads_pos": Vector3(0.14, -0.16, -0.34),
	},
	# --- v0.1.5 arsenal -------------------------------------------------------
	7: {
		"name": "M870 SHOTGUN",
		"type": "shotgun",
		"auto": false,
		"damage": 14.0,            # per pellet: 8 x 14 = 112 max up close
		"pellets": 8,
		"spread_deg": 4.2,
		"fire_rate": 0.85,         # pump cycle
		"mag_size": 6,
		"mag": 6,
		"reserve": 24,
		"reload_time": 2.2,
		"recoil": 0.05,
		"unlocked": true,
		"model_id": SLOT_MODELS[7],
		"hip_pos": Vector3(0.25, -0.21, -0.46),
		"ads_pos": Vector3(0.0, -0.074, -0.30),
	},
	8: {
		"name": "M24 SNIPER",
		"type": "hitscan",
		"auto": false,
		"damage": 85.0,            # headshots double to 170 (one-shot kill)
		"fire_rate": 1.25,         # bolt cycle
		"mag_size": 5,
		"mag": 5,
		"reserve": 20,
		"reload_time": 2.6,
		"recoil": 0.055,
		"scoped": true,
		"hip_spread_deg": 2.5,     # unscoped shots wander; scope in for pinpoint accuracy
		"unlocked": true,
		"model_id": SLOT_MODELS[8],
		"hip_pos": Vector3(0.25, -0.21, -0.48),
		"ads_pos": Vector3(0.0, -0.086, -0.30),
	},
	9: {
		"name": "PHASE-40 PLASMA",
		"type": "plasma",
		"auto": true,
		"damage": 24.0,
		"fire_rate": 60.0 / 420.0,
		"projectile_speed": 72.0,
		"mag_size": 100,           # heat gauge, not a magazine
		"mag": 0,
		"reserve": 100,
		"reload_time": 0.0,
		"recoil": 0.014,
		"heat": 0.0,
		"overheated": false,
		"unlocked": false,         # granted with the RPG by the contested Power Crate
		"model_id": SLOT_MODELS[9],
		"hip_pos": Vector3(0.25, -0.21, -0.45),
		"ads_pos": Vector3(0.0, -0.078, -0.28),
	},
	10: {
		"name": "SMOKE GRENADE",
		"type": "smoke",
		"auto": false,
		"damage": 0.0,
		"fire_rate": 0.9,
		"mag_size": 1,
		"mag": 1,
		"reserve": 0,
		"reload_time": 0.4,
		"recoil": 0.01,
		"unlocked": true,
		"model_id": SLOT_MODELS[10],
		"hip_pos": Vector3(0.24, -0.22, -0.40),
		"ads_pos": Vector3(0.14, -0.16, -0.34),
	},
}

## Slot -> InputMap action. Slot 10 (Smoke) lives on the [0] key.
const SLOT_ACTIONS: Dictionary = {
	1: "slot_1", 2: "slot_2", 3: "slot_3", 4: "slot_4", 5: "slot_5",
	6: "slot_6", 7: "slot_7", 8: "slot_8", 9: "slot_9", 10: "slot_0",
}
## Starting-primary choice from the Start Menu -> slot number.
const STARTING_PRIMARY_SLOTS: Dictionary = {"AR-15": 1, "MP5": 2, "M870": 7, "M24": 8}

var current_slot: int = 1
var _last_firearm := 0
var _before_throw := 0
var _cooldown: float = 0.0
var _reloading: bool = false
var _reload_remaining: float = 0.0
var _viewmodel_root: Node3D
var _shot_pool: FxManagerScript.ShotPool
var _port: Node3D
var _active_muzzle: Node3D = null
var _previous_view := Basis.IDENTITY
var _view_lag := Vector3.ZERO
var _muzzle_light: OmniLight3D
var _muzzle_flash_timer: float = 0.0
var _hip_pos: Vector3 = Vector3(0.24, -0.20, -0.44)
var _ads_pos: Vector3 = Vector3(0.0, -0.082, -0.28)
var _base_pos: Vector3 = Vector3(0.24, -0.20, -0.44)
var _recoil_offset: Vector3 = Vector3.ZERO
var _recoil_rot: Vector3 = Vector3.ZERO
var _reload_pose: WeaponModelsScript.ReloadPose
var _held: Throwables
var _quick: Throwables
var _rifle: RifleRuntime
var _rifle_assets: RifleRuntime.Pair.Assets
var _is_scoped: bool = false
var _plasma_cool_delay: float = 0.0
var _plasma_heat_shown: int = -1
var _plasma_script: Script = null
var _smoke_script: Script = null

# Shotgun pellet batching state. While _pellet_batch_active is true, _fire_hitscan()
# queues its cosmetic output here instead of spawning FX / sending RPCs per pellet.
var _pellet_batch_active: bool = false
var _pellet_impacts: Array = []
var _pellet_tracer_ends: PackedVector3Array = PackedVector3Array()
## Parallel to _pellet_tracer_ends: true when that pellet struck a damageable target.
var _pellet_tracer_hit_target: Array[bool] = []


## A remote player on the server needs inventory and physics, but no camera,
## input polling or first-person model. This node doubles as the aim transform.
func setup_host(player: CharacterBody3D) -> void:
	_host_proxy = true
	owner_player = player
	camera = self
	_plasma_script = load(PLASMA_PROJECTILE_PATH)
	_smoke_script = load(SMOKE_PROJECTILE_PATH)


func _send_input(action: String, slot: int) -> void:
	if not _host_proxy and is_instance_valid(owner_player) and owner_player.has_method("send_weapon_input"):
		owner_player.send_weapon_input(action, slot, -camera.global_basis.z, _aiming())


## One reliable message per trigger event, including misses. Limit cadence
## across slots and targets, allowing one frame of jitter without accumulating it.
func host_input(action: String, slot: int, aim: Vector3, ads: bool) -> String:
	if not _host_proxy or owner_player.is_dead() or not MatchManager.is_match_active():
		return "inactive"
	if not aim.is_finite() or absf(aim.length_squared() - 1.0) > 0.001:
		return "aim"
	if not weapons.has(slot) or not weapons[slot].unlocked:
		return "slot"
	var w: Dictionary = weapons[slot]
	if action == "equip":
		switch_slot(slot)
		return ""
	var quick := action == "quick" and slot in [5, 6, SLOT_SMOKE]
	if not quick and slot != current_slot:
		return "unequipped"
	if action == "reload":
		if _reloading or w.type in ["plasma", "frag", "flash", "smoke"] or w.mag >= w.mag_size or w.reserve <= 0:
			return "reload"
		_reloading = true
		_reload_remaining = w.reload_time
		return ""
	if action == "cancel_reload":
		_cancel_reload()
		return ""
	if not Combat.available(owner_player):
		return "protected"
	if not quick and (action != "fire" or _reloading):
		return "action"
	if w.type not in ["hitscan", "shotgun", "rocket", "plasma", "frag", "flash", "smoke"]:
		return "action"
	var now := Time.get_ticks_usec() / 1000000.0
	if now + 0.025 < _next_fire:
		return "rate"
	if w.type == "plasma":
		if w.overheated:
			return "heat"
		_add_heat(w)
	elif w.mag <= 0:
		return "empty"
	else:
		w.mag -= 1
	_cancel_reload()
	_next_fire = maxf(now, _next_fire) + float(w.fire_rate)
	position = Vector3.UP * (owner_player.CROUCH_EYE_HEIGHT if owner_player.is_crouched() else owner_player.STAND_EYE_HEIGHT)
	global_basis = Basis.looking_at(aim, Vector3.RIGHT if absf(aim.y) > 0.999 else Vector3.UP)
	if w.type in ["hitscan", "shotgun", "rocket", "plasma"]:
		AudioManager.play_gunshot_3d(w.name, global_position)
		AudioManager.broadcast_gunshot_3d(w.name, global_position, owner_player.peer_id)
	match w.type:
		"hitscan":
			_fire_hitscan(w.damage, w.name, 0.0 if ads else float(w.get("hip_spread_deg", 0.0)))
		"shotgun":
			_fire_shotgun(w, ads)
		"flash":
			_throw_grenade(true)
		"smoke":
			_throw_smoke()
		"rocket":
			_fire_rocket()
		"frag":
			_throw_grenade(false)
		"plasma":
			_spawn_plasma_bolt(w)
	return ""


func setup(p_camera: Camera3D, p_player: CharacterBody3D) -> void:
	camera = p_camera
	_previous_view = camera.global_basis
	owner_player = p_player
	if GameConfig.support_enabled(GameConfig.SupportTrial.ARC):
		weapons[5].name = "ARC CLAMP"
	# Weapon managers are local-only. Give every playing peer the same arena RPC path.
	_install_detonation_effects.call_deferred()

	# Equip the player's chosen starting primary (AR-15 / MP5 / M870 / M24)
	current_slot = int(STARTING_PRIMARY_SLOTS.get(GameConfig.starting_primary, 1))
	# Only the local offline inventory changes. Never alter host proxy slots.
	match GameConfig.field_trial():
		GameConfig.SoloSession.R6:
			preload("res://scripts/r6_carbine.gd").equip(weapons[1])
			current_slot = 1
		GameConfig.SoloSession.ECHO:
			weapons[6].merge({"name": "ECHO PUCK", "model_id": "echo"}, true)
	# Pay for both imports during deployment even when opening with another gun.
	if RifleRuntime.eligible("ar15", owner_player):
		_rifle_assets = RifleRuntime.Pair.load_assets()
		SwitchResources.prepare()
	elif VaultLight.mode() == VaultLight.Mode.LEGACY:
		SwitchResources.prepare(SLOT_MODELS.slice(1))
	_send_input.call_deferred("equip", current_slot)

	# Optional v0.1.5 projectile scripts (see PLASMA_PROJECTILE_PATH note above)
	if ResourceLoader.exists(PLASMA_PROJECTILE_PATH):
		_plasma_script = load(PLASMA_PROJECTILE_PATH) as Script
	if ResourceLoader.exists(SMOKE_PROJECTILE_PATH):
		_smoke_script = load(SMOKE_PROJECTILE_PATH) as Script

	# Container node that holds the active multi-part weapon model (or .glb override)
	_viewmodel_root = Node3D.new()
	_viewmodel_root.name = "ViewmodelRoot"
	add_child(_viewmodel_root)

	_shot_pool = FxManagerScript.ShotPool.new()
	add_child(_shot_pool)

	# Muzzle flash light attached to the weapon rig (flashes briefly on hitscan fire)
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	_muzzle_light.light_energy = 13.0
	_muzzle_light.omni_range = 7.0
	_muzzle_light.position = Vector3(0.0, 0.04, -0.45)
	_muzzle_light.visible = false
	add_child(_muzzle_light)

	# Non-confirming "blocked" marker (spawn shield / friendly-fire immunity).
	var hud: Variant = p_player.get("hud") if p_player != null else null
	if hud is Object and (hud as Object).has_method("show_blocked_hitmarker"):
		hit_blocked.connect(Callable(hud, "show_blocked_hitmarker"))

	_refresh_viewmodel()
	_base_pos = _hip_pos
	position = _hip_pos
	if _rifle:
		_rifle.equip_pose(self)
	_emit_state()


func _install_detonation_effects() -> void:
	var arena := get_tree().current_scene
	if arena != null:
		GrenadeScript.effects_for(arena)


func _aiming() -> bool:
	return is_instance_valid(owner_player) and owner_player.has_method("is_aiming") and owner_player.is_aiming()


func _physics_process(_delta: float) -> void:
	if _rifle and is_processing():
		_rifle.probe(camera, owner_player)


func _process(delta: float) -> void:
	if _reloading:
		_reload_remaining -= delta
		if _rifle:
			var slot: Dictionary = weapons[current_slot]
			_rifle.reload_at(slot.reload_time - maxf(0, _reload_remaining),
					slot.mag == 0)
		if _reload_remaining <= 0.0:
			_finish_reload()
	if _host_proxy:
		_update_plasma_heat(delta)
		return
	if _cooldown > 0.0:
		_cooldown -= delta

	# Turn off muzzle flash light after its ~0.05s burst
	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		_muzzle_light.light_energy = 13.0 * maxf(0.0, _muzzle_flash_timer / 0.05)
		if _muzzle_flash_timer <= 0.0 and _muzzle_light:
			_muzzle_light.visible = false

	# Smooth ADS interpolation, recoil recovery, and reload animation
	var is_ads := _aiming() and not _reloading
	var target_pos := _ads_pos if is_ads else _hip_pos
	_base_pos = _base_pos.lerp(target_pos, 1.0 - exp(-delta * 14.0))

	_recoil_offset = _recoil_offset.lerp(Vector3.ZERO, 1.0 - exp(-delta * 16.0))
	_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, 1.0 - exp(-delta * 14.0))

	if _reloading and _reload_pose:
		_reload_pose.sample(1.0 - _reload_remaining / float(weapons[current_slot].reload_time))

	position = _base_pos + _recoil_offset
	if _reload_pose is RiflePose and is_instance_valid(owner_player):
		_viewmodel_root.position = owner_player.rifle_carry()
	# Local view delta covers both mouse and controller. Only move the model.
	if is_instance_valid(camera):
		var view := camera.global_basis
		var turn := (view.inverse() * _previous_view).get_euler()
		_previous_view = view
		# Smooth angular velocity so a constant turn feels the same at any FPS.
		var target_lag := turn * (0.32 / (12.0 * maxf(delta, 0.00001)))
		_view_lag = _view_lag.lerp(target_lag, 1.0 - exp(-12.0 * delta)).limit_length(0.065)
	rotation = _recoil_rot + _view_lag * (0.0 if is_ads else GameConfig.get_camera_shake_scale())
	if _rifle:
		_rifle.present(self, delta, is_ads)

	# Sniper scope: holding ADS on a "scoped" weapon swaps to the full-screen optic overlay
	var cur: Dictionary = weapons[current_slot]
	_set_scoped(is_ads and bool(cur.get("scoped", false)))
	if _rifle is GripRuntime and not _rifle.pistol:
		_viewmodel_root.visible = _rifle.raise < 1

	if _held:
		_held.present(self, delta, is_ads)
	if _quick:
		_quick.present(self, delta, is_ads)
		if not _quick.throwing or _is_scoped or _reloading:
			_end_quick()
		else:
			_viewmodel_root.hide()
			owner_player.hud.set_reflex_aim(false)
	_update_plasma_heat(delta)
	_handle_slot_keys()
	_handle_quick_throws()
	_handle_reload()
	_handle_firing()


func _handle_slot_keys() -> void:
	for slot: int in SLOT_ACTIONS:
		if Input.is_action_just_pressed(String(SLOT_ACTIONS[slot])):
			switch_slot(slot)


## Shows/hides the sniper scope. The viewmodel is hidden while scoped so the overlay is clean.
func _set_scoped(scoped: bool) -> void:
	if scoped == _is_scoped:
		return
	_is_scoped = scoped
	if _viewmodel_root != null:
		_viewmodel_root.visible = not scoped
	scope_toggled.emit(scoped)


## Force the scope off (called by player.gd on death / pause / match end, when this node
## stops processing and would otherwise leave the overlay stuck on screen).
func clear_scope() -> void:
	_end_quick()
	if _held:
		_held.reset()
		_held.present(self, 0, false)
	_cancel_reload()
	if _rifle:
		if weapons[current_slot].model_id == "ar15" or _rifle is Carbines or _rifle is Pump or _rifle is PowerKit:
			_rifle.reset()
			_muzzle_flash_timer = 0
			_muzzle_light.hide()
		_rifle.set_aim(false)
		_viewmodel_root.show()
		owner_player.hud.set_reflex_aim(false)
	_set_scoped(false)


func is_scoped() -> bool:
	return _is_scoped


## Vents Phase-40 heat over time and refreshes the HUD gauge when the whole-percent value changes.
func _update_plasma_heat(delta: float) -> void:
	var p: Dictionary = weapons[SLOT_PLASMA]
	var heat: float = float(p["heat"])
	if heat > 0.0:
		if _plasma_cool_delay > 0.0:
			_plasma_cool_delay -= delta
		else:
			heat = maxf(0.0, heat - PLASMA_COOL_RATE * delta)
			p["heat"] = heat
	if current_slot == SLOT_PLASMA:
		var shown: int = int(ceil(heat))
		if shown != _plasma_heat_shown:
			_emit_state()


func switch_slot(slot: int) -> void:
	if not weapons.has(slot):
		return
	var w: Dictionary = weapons[slot]
	if not w["unlocked"]:
		return
	if slot == current_slot:
		return
	_cancel_reload()
	# Grenades temporarily hide the most recent gun without displacing
	# the previous one. Returning to that gun keeps the swap pair intact.
	if _is_firearm(current_slot):
		_before_throw = current_slot
	if _is_firearm(slot) and slot != _before_throw:
		_last_firearm = _before_throw
	current_slot = slot
	_send_input("equip", slot)
	_set_scoped(false)
	_refresh_viewmodel()
	if _rifle:
		_rifle.equip_pose(self)
	_emit_state()


func _is_firearm(slot: int) -> bool:
	return weapons[slot].type not in ["frag", "flash", "smoke"]


func select_last_firearm() -> void:
	switch_slot(_last_firearm if _is_firearm(current_slot) else _before_throw)


## Cycles through all currently unlocked weapon slots (+1 next, -1 previous),
## wrapping around cleanly for controller shoulder buttons (LB/RB) and mouse wheel.
func cycle_weapon(direction: int, guns_only := false) -> void:
	if direction == 0:
		return
	var step: int = 1 if direction > 0 else -1
	var slot_order: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
	var unlocked_slots: Array[int] = []
	for slot: int in slot_order:
		if not weapons.has(slot):
			continue
		var w: Dictionary = weapons[slot] as Dictionary
		if not bool(w.get("unlocked", false)):
			continue
		if not _is_firearm(slot) and slot != current_slot and (guns_only or int(w.get("mag", 0)) <= 0):
			continue
		unlocked_slots.append(slot)
	if unlocked_slots.size() <= 1:
		return
	var idx: int = unlocked_slots.find(current_slot)
	if idx < 0:
		switch_slot(unlocked_slots[0])
		return
	var next_idx: int = (idx + step + unlocked_slots.size()) % unlocked_slots.size()
	switch_slot(unlocked_slots[next_idx])


func _handle_quick_throws() -> void:
	if Input.is_action_just_pressed("quick_frag") and weapons[5].mag > 0:
		_quick_tactical(5)
	elif Input.is_action_just_pressed("quick_flash") and weapons[6].mag > 0:
		_quick_tactical(6)
	elif Input.is_action_just_pressed("quick_smoke") and weapons[SLOT_SMOKE].mag > 0:
		_quick_tactical(SLOT_SMOKE)


func _quick_tactical(slot: int) -> void:
	if _cooldown > 0.0 or owner_player.is_spawn_protected():
		return
	_cancel_reload()
	if _rifle and weapons[current_slot].model_id == "ar15":
		_rifle.reset()
	_send_input("quick", slot)
	if owner_player._is_server_side():
		if slot in [5, 6]:
			_throw_grenade(slot == 6)
		elif not _throw_smoke():
			return
	_cooldown = weapons[slot].fire_rate
	weapons[slot].mag -= 1
	if slot == current_slot and _held:
		_held.start(self, false)
	elif not _is_scoped and _rifle_assets:
		var w: Dictionary = weapons[slot]
		# A custom throwable keeps the original instant throw and current viewmodel.
		var custom := WeaponModelsScript.load_override(w.model_id)
		if custom:
			custom.free()
		else:
			_quick = Throwables.equip(w.model_id, owner_player, _rifle_assets, w)
		if _quick:
			add_child(_quick.pair)
			_quick.ready()
			_viewmodel_root.hide()
			_sync_sleeves()
			owner_player.hud.set_reflex_aim(false)
			_quick.start(self, true)
	if current_slot == slot:
		_emit_state()


func _end_quick() -> void:
	if _quick:
		_quick.pair.hide()
		_quick.pair.queue_free()
		_quick = null
		_viewmodel_root.visible = not _is_scoped
		_sync_sleeves()


func _handle_reload() -> void:
	if not Input.is_action_just_pressed("reload") or _reloading:
		return
	var w: Dictionary = weapons[current_slot]
	if w["type"] in ["frag", "flash", "smoke", "plasma"]:
		return
	if w["mag"] >= w["mag_size"] or w["reserve"] <= 0:
		return
	_end_quick()
	if _rifle and w.model_id == "ar15":
		_rifle.reset()
	_send_input("reload", current_slot)
	_reload_remaining = float(w["reload_time"])
	_reloading = true
	var am := get_node_or_null("/root/AudioManager")
	if am != null and not _rifle:
		am.play_reload()
	_emit_state()


# A single countdown cannot deliver a stale timeout after switching away and back.
func _cancel_reload() -> void:
	if _reloading:
		if _rifle:
			if _rifle is GripRuntime:
				_rifle.locked = _rifle.pistol and weapons[current_slot].mag == 0
			_rifle.reset()
		if _reload_pose:
			_reload_pose.sample(0.0)
		_reloading = false
		_reload_remaining = 0.0
		_emit_state()


func _finish_reload() -> void:
	if not _reloading:
		return
	var w: Dictionary = weapons[current_slot]
	var needed: int = int(w["mag_size"]) - int(w["mag"])
	var loaded: int = mini(needed, int(w["reserve"]))
	w["mag"] = int(w["mag"]) + loaded
	w["reserve"] = int(w["reserve"]) - loaded
	_cancel_reload()


func _handle_firing() -> void:
	var w: Dictionary = weapons[current_slot]
	var automatic := bool(w["auto"])
	var trigger := Input.is_action_pressed("fire") if automatic else Input.is_action_just_pressed("fire")
	if _reloading or not trigger or owner_player.is_spawn_protected():
		_cooldown = maxf(0.0, _cooldown)
		return
	# Only sustained automatic fire carries overshoot. Bound catch-up after a stall.
	if not automatic or Input.is_action_just_pressed("fire"):
		_cooldown = maxf(0.0, _cooldown)
	for shot in range(4):
		if _cooldown > 0.0:
			return
		var before := _cooldown
		_fire_once(w)
		if _cooldown == before or not automatic:
			break
	_cooldown = maxf(0.0, _cooldown)


func _fire_once(w: Dictionary) -> void:
	if w["type"] == "plasma":
		_fire_plasma(w)
		return
	if w["mag"] <= 0:
		# Play dry-fire click only on fresh trigger press so automatic weapons don't spam audio
		if Input.is_action_just_pressed("fire"):
			var am_empty := get_node_or_null("/root/AudioManager")
			if am_empty != null:
				am_empty.play_empty_click()
		return

	# Smoke needs its V015-A projectile script; don't burn the grenade if it isn't loaded yet.
	if w["type"] == "smoke" and _smoke_script == null:
		return

	_send_input("fire", current_slot)
	w["mag"] -= 1
	_cooldown += float(w["fire_rate"])

	var ads_mult := 0.55 if _aiming() else 1.0
	var recoil_amount: float = w["recoil"] * ads_mult

	# Smooth viewmodel recoil kickback (position + upward pitch kick)
	_recoil_offset.z += 0.055 * (0.7 if _aiming() else 1.0)
	_recoil_offset.y += 0.012
	_recoil_rot.x += clamp(recoil_amount * 7.5, 0.06, 0.28)
	_recoil_rot.z += randf_range(-0.025, 0.025)

	if owner_player and owner_player.has_method("apply_recoil"):
		owner_player.apply_recoil(recoil_amount)

	weapon_fired.emit(recoil_amount)

	var am := get_node_or_null("/root/AudioManager")
	var muzzle_pos: Vector3 = _get_muzzle_world_position()
	match w["type"]:
		"hitscan":
			if _rifle is GripRuntime:
				_rifle.fire(w.mag == 0)
			elif _rifle and w.model_id == "ar15":
				_rifle.accepted_shot()
			_trigger_muzzle_flash()
			if am != null:
				am.play_gunshot(w["name"])
				if am.has_method("broadcast_gunshot_3d"):
					am.broadcast_gunshot_3d(w["name"], muzzle_pos)
			var spread: float = 0.0 if _is_scoped else float(w.get("hip_spread_deg", 0.0))
			_fire_hitscan(w["damage"], w["name"], spread)
		"shotgun":
			_trigger_muzzle_flash()
			if am != null:
				am.play_gunshot(w["name"])
				if am.has_method("broadcast_gunshot_3d"):
					am.broadcast_gunshot_3d(w["name"], muzzle_pos)
			_fire_shotgun(w, _aiming())
		"rocket":
			_trigger_muzzle_flash()
			if am != null:
				am.play_gunshot(w["name"])
				if am.has_method("broadcast_gunshot_3d"):
					am.broadcast_gunshot_3d(w["name"], muzzle_pos)
			if owner_player._is_server_side():
				_fire_rocket()
		"frag":
			if owner_player._is_server_side():
				_throw_grenade(false)
		"flash":
			if owner_player._is_server_side():
				_throw_grenade(true)
		"smoke":
			if owner_player._is_server_side():
				_throw_smoke()
	if _held:
		_held.start(self, false)

	_emit_state()


## Phase-40 Plasma: no magazine — every bolt adds heat; at 100% the rifle overheats and
## locks for PLASMA_OVERHEAT_TIME seconds (node-owned Timer).
func _fire_plasma(w: Dictionary) -> void:
	if bool(w["overheated"]):
		if Input.is_action_just_pressed("fire"):
			var am_hot := get_node_or_null("/root/AudioManager")
			if am_hot != null:
				am_hot.play_empty_click()
		return

	_cooldown += float(w["fire_rate"])
	_send_input("fire", current_slot)
	_add_heat(w)

	var ads_held: bool = _aiming()
	var recoil_amount: float = float(w["recoil"]) * (0.55 if ads_held else 1.0)
	_recoil_offset.z += 0.04
	_recoil_offset.y += 0.008
	_recoil_rot.x += clamp(recoil_amount * 7.5, 0.05, 0.2)
	_recoil_rot.z += randf_range(-0.02, 0.02)
	if owner_player and owner_player.has_method("apply_recoil"):
		owner_player.apply_recoil(recoil_amount)
	weapon_fired.emit(recoil_amount)

	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		am.play_gunshot(w["name"])
		if am.has_method("broadcast_gunshot_3d"):
			am.broadcast_gunshot_3d(w["name"], _get_muzzle_world_position())
	_trigger_muzzle_flash()
	_spawn_plasma_bolt(w)
	_emit_state()


func _add_heat(w: Dictionary) -> void:
	_plasma_cool_delay = PLASMA_COOL_DELAY
	w["heat"] = minf(100.0, float(w["heat"]) + PLASMA_HEAT_PER_SHOT)

	if float(w["heat"]) >= 100.0:
		w["overheated"] = true
		var vent_timer := Timer.new()
		vent_timer.one_shot = true
		vent_timer.wait_time = PLASMA_OVERHEAT_TIME
		vent_timer.autostart = true
		vent_timer.timeout.connect(_finish_overheat.bind(vent_timer))
		add_child(vent_timer)
		_plasma_cool_delay = 0.0  # vent immediately while locked out


func _finish_overheat(vent_timer: Timer) -> void:
	vent_timer.queue_free()
	weapons[SLOT_PLASMA]["overheated"] = false
	if current_slot == SLOT_PLASMA:
		_emit_state()


func _spawn_plasma_bolt(w: Dictionary) -> void:
	var weapon_name: String = String(w["name"])
	if owner_player != null and owner_player.has_method("set_last_attack_context"):
		owner_player.set_last_attack_context(weapon_name, false)
	if _plasma_script == null:
		# V015-A not merged yet: behave as a hitscan energy rifle so the slot is still usable.
		_fire_hitscan(float(w["damage"]), weapon_name, 0.6)
		return
	var dir: Vector3 = -camera.global_transform.basis.z
	var bolt := Area3D.new()
	bolt.set_script(_plasma_script)
	bolt.set("direction", dir)
	bolt.set("speed", float(w.get("projectile_speed", 72.0)))
	bolt.set("damage", float(w["damage"]))
	bolt.set("shooter", owner_player)
	bolt.set("weapon_name", weapon_name)
	get_tree().current_scene.add_child(bolt)
	var spawn_pos: Vector3 = _launch_position(dir, 0.9)
	var muzzle_pos: Vector3 = _get_muzzle_world_position()
	if _active_muzzle != null and muzzle_pos.distance_to(camera.global_position) < 2.0:
		spawn_pos = muzzle_pos + dir * 0.15
	bolt.global_position = spawn_pos


## Throws a smoke grenade. Returns false (nothing consumed) if the smoke script isn't loaded.
## On fuse expiry, ProjectileSmoke replicates the host-owned smoke volume + 3D hiss to all peers.
func _throw_smoke() -> bool:
	if _smoke_script == null:
		return false
	var can := RigidBody3D.new()
	can.set_script(_smoke_script)
	can.set("fuse_time", 1.2)
	can.set("cloud_radius", 6.0)
	can.set("cloud_duration", 14.0)
	can.set("thrower", owner_player)
	get_tree().current_scene.add_child(can)
	var forward := -camera.global_transform.basis.z
	can.global_position = _launch_position(forward, 0.9)
	can.linear_velocity = forward * 15.0 + Vector3(0, 4.5, 0)
	return true


## M870: fires `pellets` hitscan rays in a cone. Damage falls off with distance, and hit
## feedback (hitmarker + sound) is aggregated so one blast = one hitmarker.
func _fire_shotgun(w: Dictionary, ads: bool) -> void:
	var spread := float(w.spread_deg) * (0.75 if ads else 1.0)
	var blocked := false
	var blast := Combat.ShotResult.new()
	_begin_pellet_batch()
	for pellet in range(w.pellets):
		if _fire_hitscan(w.damage, w.name, spread, blast) == HIT_BLOCKED:
			blocked = true
	_flush_pellet_batch()
	blast.finish(owner_player)
	if blocked and not blast.hit and not _host_proxy:
		hit_blocked.emit()


func _spread_direction(forward: Vector3, spread_deg: float) -> Vector3:
	if spread_deg <= 0.0:
		return forward
	var cam_basis: Basis = camera.global_transform.basis
	var angle: float = deg_to_rad(spread_deg) * sqrt(randf())  # uniform over the disc
	var theta: float = randf() * TAU
	var offset: Vector3 = cam_basis.x * cos(theta) + cam_basis.y * sin(theta)
	return (forward + offset * tan(angle)).normalized()


func _trigger_muzzle_flash() -> void:
	if _muzzle_light == null:
		return
	if _rifle is PowerKit:
		_rifle.discharge()
	_sync_muzzle_light_position()
	var id: String = weapons[current_slot]["model_id"]
	_muzzle_light.light_color = Color(0.24, 0.85, 1.0) if id == "plasma_rifle" else Color(1.0, 0.78, 0.35)
	if _shot_pool != null and is_inside_tree():
		var port := _port.global_position if is_instance_valid(_port) else to_global(Vector3(0.03, 0.02, 0))
		var floor_y := owner_player.global_position.y if is_instance_valid(owner_player) else global_position.y - 1.4
		var flash := _active_muzzle.global_position if _rifle else _get_muzzle_world_position()
		var index := _shot_pool.cursor
		_shot_pool.emit_shot("ar15" if id == "r6" and _rifle else id, flash, port, global_basis, floor_y)
		if _rifle is Carbines or _rifle is Pump:
			_rifle.extract(_shot_pool.slots[index])
		elif _rifle is GripRuntime:
			_rifle.pending_case = _shot_pool.slots[index]
			_rifle.pending_case.casing.hide()
	_muzzle_light.visible = true
	_muzzle_light.light_energy = 13.0
	_muzzle_flash_timer = 0.05


func _get_muzzle_world_position() -> Vector3:
	if _rifle:
		var id: String = weapons[current_slot].model_id
		return to_global(WeaponModelsScript.DEFAULT_MUZZLE_OFFSETS["ar15" if id == "r6" else id])
	if _active_muzzle != null and is_instance_valid(_active_muzzle) and _active_muzzle.is_inside_tree():
		# Carry is local. Keep replicated tracers and sound at the original source.
		if _reload_pose is RiflePose:
			return _active_muzzle.global_position - global_basis * _viewmodel_root.position
		return _active_muzzle.global_position
	return global_position


func _sync_muzzle_light_position() -> void:
	if _muzzle_light == null:
		return
	if _active_muzzle != null and is_instance_valid(_active_muzzle):
		if is_inside_tree() and _active_muzzle.is_inside_tree():
			_muzzle_light.position = to_local(_active_muzzle.global_position)
		else:
			_muzzle_light.position = _active_muzzle.position
	else:
		_muzzle_light.position = Vector3(0.0, 0.04, -0.45)


## Traces one hitscan ray from the camera. `spread_deg` adds random cone inaccuracy.
## When `pellet_mode` is true (shotgun), damage falls off with distance and hit feedback is
## NOT emitted here — the caller aggregates it.
## Returns HIT_MISS (0), HIT_BODY (1), HIT_HEAD (2) or HIT_BLOCKED (-1).
func _fire_hitscan(damage: float, weapon_name: String, spread_deg: float = 0.0,
		blast: Combat.ShotResult = null) -> int:
	var pellet_mode := blast != null
	var origin := camera.global_position
	var forward := _spread_direction(-camera.global_transform.basis.z, spread_deg)
	var end_point := origin + forward * (SHOTGUN_MAX_RANGE if pellet_mode else 160.0)
	var result := HIT_MISS
	var hit := resolve_hitscan(origin, end_point)
	if not hit.is_empty():
		end_point = hit.position
	# Clients predict the beam only. The host resolves spread, contact and damage.
	if not hit.is_empty() and owner_player._is_server_side():
		var target: Object = hit.target
		var category := FxManagerScript.impact_category(hit.collider, target)
		if target != null:
			var shot := blast if pellet_mode else Combat.ShotResult.new()
			if pellet_mode:
				var dist := origin.distance_to(end_point)
				var t := inverse_lerp(SHOTGUN_FULL_DMG_RANGE, SHOTGUN_MIN_DMG_RANGE, dist)
				damage *= lerpf(1.0, SHOTGUN_MIN_DMG_MULT, clampf(t, 0.0, 1.0))
			owner_player.set_last_attack_context(weapon_name, hit.is_headshot)
			if _deal_damage(target, damage, hit.is_headshot, shot):
				result = HIT_HEAD if hit.is_headshot else HIT_BODY
				if not pellet_mode:
					shot.finish(owner_player)
			else:
				result = HIT_BLOCKED
				if not pellet_mode and not _host_proxy:
					hit_blocked.emit()
		if result != HIT_BLOCKED:
			var impact := {"position": end_point, "normal": hit.normal, "category": category}
			if pellet_mode:
				_pellet_impacts.append(impact)
			else:
				AudioManager.broadcast_impacts([impact])

	if _pellet_batch_active:
		_pellet_tracer_ends.append(end_point)
		_pellet_tracer_hit_target.append(result == HIT_BODY or result == HIT_HEAD)
		return result

	var muzzle_pos: Vector3 = _get_muzzle_world_position()
	_spawn_tracer(muzzle_pos, end_point)
	if owner_player != null and owner_player.has_method("broadcast_tracer"):
		owner_player.broadcast_tracer(muzzle_pos, end_point)
	return result


## Starts queueing cosmetic pellet output (tracers, impact FX). Call before a pellet loop.
func _begin_pellet_batch() -> void:
	_pellet_batch_active = true
	_pellet_impacts.clear()
	_pellet_tracer_ends.clear()
	_pellet_tracer_hit_target.clear()


## Presents every queued pellet at once:
##   * all local tracers share one container, mesh and material (one cleanup timer);
##   * at most SHOTGUN_MAX_IMPACT_FX impact effects and a single flash light;
##   * at most SHOTGUN_REMOTE_TRACERS tracer RPCs, preferring pellets that hit a target,
##     so remote players still see where the blast landed without 8 packets per shot.
func _flush_pellet_batch() -> void:
	_pellet_batch_active = false
	var scene: Node = get_tree().current_scene if is_inside_tree() else null
	if scene != null:
		AudioManager.broadcast_impacts(_pellet_impacts, SHOTGUN_MAX_IMPACT_FX)
		if not _pellet_tracer_ends.is_empty():
			var muzzle_pos: Vector3 = _get_muzzle_world_position()
			FxManagerScript.spawn_tracers(scene, muzzle_pos, _pellet_tracer_ends)
			if owner_player != null and owner_player.has_method("broadcast_tracer"):
				for idx in _pick_remote_tracer_indices():
					owner_player.broadcast_tracer(muzzle_pos, _pellet_tracer_ends[idx])
	_pellet_impacts.clear()
	_pellet_tracer_ends.clear()
	_pellet_tracer_hit_target.clear()


## Chooses which queued pellet tracers to replicate: target hits first, then the rest
## spread evenly across the pattern, capped at SHOTGUN_REMOTE_TRACERS.
func _pick_remote_tracer_indices() -> Array[int]:
	var picked: Array[int] = []
	var total: int = _pellet_tracer_ends.size()
	var cap: int = mini(SHOTGUN_REMOTE_TRACERS, total)
	for i in range(total):
		if picked.size() >= cap:
			return picked
		if _pellet_tracer_hit_target[i]:
			picked.append(i)
	var remaining: int = cap - picked.size()
	if remaining <= 0:
		return picked
	var step: float = float(total) / float(remaining)
	var cursor: float = 0.0
	while picked.size() < cap:
		var i: int = int(cursor) % total
		while picked.has(i):
			i = (i + 1) % total
		picked.append(i)
		cursor += step
	return picked


func present_hit(
	is_headshot: bool,
	armor_hit: bool,
	armor_broke: bool,
	killed_target: bool
) -> void:
	hit_confirmed.emit(is_headshot)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am == null:
		return
	am.play_hitmarker(is_headshot)
	if killed_target and am.has_method("play_kill_confirm"):
		am.play_kill_confirm(is_headshot)
	elif armor_hit and am.has_method("play_armor_hit"):
		am.play_armor_hit(armor_broke)


## Resolves what a hitscan ray from `origin` to `target_point` strikes, with dedicated
## head hit-regions taking priority over the movement capsule that wraps them.
##
## Two queries are made:
##   1. a BODY-only ray on layer 1 (walls, floors, character capsules) — pickups (layer 6)
##      and every other Area3D are ignored, so they can never intercept bullets;
##   2. an AREA-only ray on the hitbox layer (head spheres).
## The head wins when it is struck before any wall/other character, OR when the body the
## first ray hit is the very character that owns that head (its capsule overlaps the head).
##
## Returns {} on a clean miss, otherwise a Dictionary with:
##   position, normal, collider, target (damageable Node or null), is_headshot.
## Side-effect-free (no damage, no FX) so headless tests can call it directly.
func resolve_hitscan(origin: Vector3, target_point: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if owner_player != null and owner_player is CollisionObject3D:
		exclude.append((owner_player as CollisionObject3D).get_rid())
		var head := owner_player.get_node_or_null("HeadHitbox") as Area3D
		if head != null:
			exclude.append(head.get_rid())

	var body_query := PhysicsRayQueryParameters3D.create(origin, target_point, WORLD_BODY_MASK, exclude)
	body_query.collide_with_bodies = true
	body_query.collide_with_areas = false
	var body_hit: Dictionary = space.intersect_ray(body_query)

	var head_query := PhysicsRayQueryParameters3D.create(origin, target_point, HITBOX_LAYER, exclude)
	head_query.collide_with_bodies = false
	head_query.collide_with_areas = true
	var head_hit: Dictionary = space.intersect_ray(head_query)

	if not head_hit.is_empty():
		var head_area: Object = head_hit["collider"]
		var head_owner: Node = null
		if head_area is Area3D and (head_area as Area3D).is_in_group("head_hitbox"):
			head_owner = (head_area as Area3D).get_parent()
		if head_owner != null and head_owner != owner_player and head_owner.has_method("apply_damage"):
			var head_dist: float = origin.distance_to(head_hit["position"])
			var head_wins: bool = body_hit.is_empty() \
					or body_hit["collider"] == head_owner \
					or head_dist <= origin.distance_to(body_hit["position"])
			if head_wins:
				return {
					"position": head_hit["position"],
					"normal": head_hit.get("normal", Vector3.UP),
					"collider": head_area,
					"target": head_owner,
					"is_headshot": true,
				}

	if body_hit.is_empty():
		return {}
	var collider: Object = body_hit["collider"]
	return {
		"position": body_hit["position"],
		"normal": body_hit.get("normal", Vector3.UP),
		"collider": collider,
		"target": collider if collider != null and collider.has_method("apply_damage") else null,
		"is_headshot": false,
	}


## Applies damage and reports whether the target accepted it. Players and bots return a
## bool from apply_damage(); for any legacy target that returns nothing we fall back to
## "it was alive when shot".
func _deal_damage(target: Object, damage: float, is_headshot: bool,
		shot: Combat.ShotResult = null) -> bool:
	if shot == null:
		shot = Combat.ShotResult.new()
	return shot.apply(target, damage, is_headshot, false, owner_player)


## Draws one local tracer beam using FxManager's shared tracer mesh/material.
func _spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	if not is_inside_tree():
		return
	FxManagerScript.spawn_tracers(get_tree().current_scene, from_pos, PackedVector3Array([to_pos]))


# The usual forward offset must not put a projectile through a nearby wall.
func _launch_position(forward: Vector3, distance: float) -> Vector3:
	var start := camera.global_position
	var end := start + forward * distance
	var query := PhysicsRayQueryParameters3D.create(start, end, WORLD_BODY_MASK, [owner_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return end
	return start + forward * maxf(0.0, start.distance_to(hit.position) - 0.18)


func _fire_rocket() -> void:
	var rocket := Area3D.new()
	rocket.set_script(RocketScript)
	rocket.direction = -camera.global_transform.basis.z
	rocket.shooter = owner_player
	get_tree().current_scene.add_child(rocket)
	rocket.global_position = _launch_position(rocket.direction, 1.1)


func _throw_grenade(is_flash: bool) -> void:
	if is_flash and weapons[6].model_id == "echo":
		var puck := preload("res://scripts/echo_puck.gd").new()
		get_tree().current_scene.add_child(puck)
		var aim := -camera.global_basis.z
		puck.global_position = _launch_position(aim, 0.9)
		puck.velocity = aim * 12.0 + Vector3.UP * 2.5
		return
	var nade := RigidBody3D.new()
	var arc := not is_flash and GameConfig.support_enabled(GameConfig.SupportTrial.ARC)
	nade.set_script(ArcClamp if arc else GrenadeScript)
	nade.is_flashbang = is_flash
	nade.fuse_time = 1.8 if is_flash else 2.5
	nade.thrower = owner_player
	get_tree().current_scene.add_child(nade)
	var forward := -camera.global_transform.basis.z
	nade.global_position = _launch_position(forward, 0.9)
	nade.linear_velocity = forward * 16.0 + Vector3(0, 4.5, 0)


## Contested Power Crate: grants the RPG-7 AND the Phase-40 Plasma Rifle (heat reset to 0).
func grant_rpg() -> void:
	_unlock_plasma()
	grant_rocket_only()


func grant_rocket_only() -> void:
	weapons[4]["unlocked"] = true
	weapons[4]["mag"] = 1
	weapons[4]["reserve"] = min(2, weapons[4]["reserve"] + 2)
	switch_slot(4)
	_emit_state()


func grant_plasma_only() -> void:
	_unlock_plasma()
	switch_slot(SLOT_PLASMA)
	_emit_state()


func _unlock_plasma() -> void:
	var p: Dictionary = weapons[SLOT_PLASMA]
	p["unlocked"] = true
	p["heat"] = 0.0
	p["overheated"] = false


func resupply_ammo() -> void:
	for slot in [1, 2, 3, SLOT_SHOTGUN, SLOT_SNIPER]:
		var w: Dictionary = weapons[slot]
		w["reserve"] = min(w["mag_size"] * 5, w["reserve"] + w["mag_size"] * 2)
	weapons[5]["mag"] = min(2, weapons[5]["mag"] + 1)
	weapons[6]["mag"] = min(2, weapons[6]["mag"] + 1)
	weapons[SLOT_SMOKE]["mag"] = min(2, weapons[SLOT_SMOKE]["mag"] + 1)
	_emit_state()


func _refresh_viewmodel() -> void:
	if _viewmodel_root == null:
		return

	_end_quick()
	if _held:
		owner_player.realism_active = false
		_held = null
	# Remove and free any previously equipped weapon model cleanly
	for child in _viewmodel_root.get_children():
		_viewmodel_root.remove_child(child)
		child.queue_free()

	var w: Dictionary = weapons[current_slot]
	var model_id: String = w["model_id"]
	if _rifle:
		_rifle.reset()
		_viewmodel_root.show()
		owner_player.realism_active = false
		owner_player.hud.set_reflex_aim(false)
	_viewmodel_root.transform = Transform3D.IDENTITY
	# A valid drop-in model owns the slot, including on re-equip.
	_rifle = null
	var model := WeaponModelsScript.load_override(model_id, true)
	if not model:
		for adapter in [GripRuntime, Carbines, Pump, PowerKit, Throwables]:
			_rifle = adapter.equip(model_id, owner_player, _rifle_assets, w)
			if _rifle:
				break
		if not _rifle:
			_rifle = RifleRuntime.create(model_id, owner_player, _rifle_assets)
		model = _rifle.pair if _rifle else WeaponModelsScript.build_procedural(model_id)
	# Equipment has no sight, muzzle, brass or firearm reload.
	if _rifle is Throwables:
		_held = _rifle
		_rifle = null
	if not _held and current_slot == 5 and GameConfig.support_enabled(GameConfig.SupportTrial.ARC):
		ArcClamp.add_coils(model)
	_viewmodel_root.add_child(model)
	if _held or _rifle:
		_reload_pose = null
		owner_player.realism_active = true
		var adapter: RifleRuntime = _held if _held else _rifle
		adapter.ready()
	elif model_id == "ar15" and model.has_node("Gloves/Wrist") and VaultLight.mode() == VaultLight.Mode.STUDY:
		_reload_pose = RiflePose.new(model)
	else:
		_reload_pose = WeaponModelsScript.ReloadPose.new(model)
	_port = model.find_child("CaseExit", true, false) as Node3D
	# Player creates FPSleeves just after setup. Keep its scope/death visibility
	# logic intact by toggling only the two legacy arm children.
	_sync_sleeves.call_deferred()

	# Locate the model's "Muzzle" Marker3D (also accepts Node3D empties from .glb overrides)
	var muzzle_node := model.find_child("Muzzle", true, false)
	_active_muzzle = muzzle_node as Node3D if muzzle_node is Node3D else null

	# Apply per-weapon hip & ADS alignment offsets so optics/sights line up with the crosshair
	_hip_pos = w["hip_pos"]
	_ads_pos = w["ads_pos"]
	if _held:
		_held.present(self, 0, false)
	_sync_muzzle_light_position()


func _sync_sleeves() -> void:
	if not is_instance_valid(camera):
		return
	var sleeves := camera.get_node_or_null("FPSleeves")
	if sleeves != null:
		var use_legacy := not _quick and not _held and not _rifle and _viewmodel_root.find_child("Gloves", true, false) == null
		for arm in sleeves.get_children():
			arm.visible = use_legacy


func get_current_weapon_name() -> String:
	return weapons[current_slot]["name"]


## For PHASE-40 PLASMA the HUD contract is: mag = heat %, reserve = 100,
## is_reloading = overheated (hud.gd renders "HEAT: XX%" / "OVERHEATED").
func _emit_state() -> void:
	var w: Dictionary = weapons[current_slot]
	if w["type"] == "plasma":
		_plasma_heat_shown = int(ceil(float(w["heat"])))
		weapon_updated.emit(w["name"], _plasma_heat_shown, 100, bool(w["overheated"]))
		return
	weapon_updated.emit(w["name"], w["mag"], w["reserve"], _reloading)
