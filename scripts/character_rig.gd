class_name CharacterRig
extends Node3D
## Articulated third-person model shared by the operator preview, bots and peers.
## The origin is at the feet. Characters face -Z. FieldSuit builds the shells
## and LimbMotion bends the joints to reach the hands and feet.
##
## FAIR PvP INVARIANT: this rig is VISUAL ONLY. It never creates or edits collision
## shapes. Man / Woman and Human Resistance / Biomech Infiltrator choices preserve
## identical standing height (1.80 m) and head centre (1.62 m), never altering the
## CapsuleShape3D body collider or head SphereShape3D owned by the player or bot.
##
## Optional .glb upgrade path: drop a rigged model at
##   res://assets/models/characters/<gender>_<skin>.glb
## (or biomech_enforcer.glb / biomech_juggernaut.glb for tiered wave bots) and setup()
## will use it while keeping every combat readability cue active.

const WeaponModels := preload("res://scripts/weapon_models.gd")
const PBR = preload("res://scripts/pbr_materials.gd")

const FieldSuit := preload("res://scripts/characters/field_suit.gd")
const LimbMotion := preload("res://scripts/characters/limb_motion.gd")

const WorldProp := preload("res://scripts/realism/world_prop.gd")
const WorldMotion := preload("res://scripts/realism/world_motion.gd")
const Rollout := preload("res://scripts/realism/vault_light.gd")
var _world := Rollout.enabled()
var _prop: WorldProp
var _feet: WorldMotion
var _belt: Node3D
var _details: Array[Node3D] = []
var _finish: StandardMaterial3D
var _remote_raise := 0.0
var _remote_kick := 0.0
var _remote_pitch := 0.0
var _remote_hit := 0.0

const MIXAMO_PATH := "res://assets/models/characters/%s_%s.glb"
const TIER_GLB_PATH := "res://assets/models/characters/biomech_%s.glb"

## Total standing height is identical for every gender/skin (matches the 1.8 m capsule).
const HIP_HEIGHT: float = 0.95
const NECK_HEIGHT: float = 0.55         # neck pivot above the waist pivot
const HEAD_CENTER_OFFSET: float = 0.12  # head mesh centre above neck pivot -> 1.62 m world

# --- Articulated pivots (public so other scripts can read them) ---
var torso: Node3D
var head_pivot: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_forearm: Node3D
var right_forearm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_shin: Node3D
var right_shin: Node3D
var left_hand: Node3D
var right_hand: Node3D
var left_foot: Node3D
var right_foot: Node3D
var _motion: LimbMotion
var _last_position := Vector3.ZERO
var rifle: Node3D
var _equipped_model := ""

var gender: String = "Man"
var skin: String = "Human Resistance"
## Bot tier silhouette ("", "standard", "enforcer", or "juggernaut").
## Players always stay "" so PvP silhouettes remain strictly fair.
var bot_tier: String = ""
## Signature accent colour for the current skin (amber visor or crimson optics).
var accent_color: Color = Color(1.0, 0.62, 0.2)

# Materials. "Flashable" materials get a short emissive pulse on hit; the
# eye/visor/core materials are deliberately kept OUT of that list so their glow
# never gets overwritten or switched off by a damage flash.
var _flash_materials: Array[StandardMaterial3D] = []
var _glow_materials: Array[StandardMaterial3D] = []
var _flash_timer: float = 0.0
var _flash_duration: float = 0.12
var _flash_color: Color = Color.WHITE

# Animation state
var _walk_phase: float = 0.0
var _stun_time: float = 0.0
var _anim_time: float = 0.0
var _is_dead: bool = false
var _death_tween: Tween

# --- Combat readability overlays (VISUAL ONLY, never touch simulation) ---
# These layer on top of the walk / idle pose computed in update_locomotion():
#   aim     -> acquisition stance: shoulders squared, rifle raised to eye line, head sighting
#   windup  -> pre-attack telegraph: glowing muzzle charge + eye/core emissive pulse
#   recover -> short post-burst pose: rifle dips, torso settles
#   flinch  -> directional upper-body snap when a hit is CONFIRMED by the host
#   hitstop -> the rig's own pose easing freezes for a few frames (simulation keeps ticking)
var _aim_target: float = 0.0        # 1 while acquiring / firing, 0 otherwise
var _aim_weight: float = 0.0        # smoothed version of _aim_target
var _windup_timer: float = 0.0
var _windup_duration: float = 0.3
var _recover_timer: float = 0.0
var _recover_duration: float = 0.3
var _recoil: float = 0.0            # decays quickly after each shot
var _flinch_rot: Vector3 = Vector3.ZERO  # additive torso offset (pitch, yaw, roll)
var _flinch_head: Vector3 = Vector3.ZERO
var _hitstop_timer: float = 0.0
var _combat_fx_root: Node3D
var _muzzle_charge: MeshInstance3D
var _muzzle_charge_mat: StandardMaterial3D
var _glb_telegraph_beacon: MeshInstance3D
var _glb_telegraph_mat: StandardMaterial3D
# Juggernaut identity: heavy stride and enraged ("overclocked") emissive phase.
var _heavy_gait: bool = false
var _overclock: float = 0.0         # smoothed 0..1
var _overclock_target: float = 0.0
var _telegraph_timer: float = 0.0
var _telegraph_duration: float = 1.0
const OVERCLOCK_COLOR := Color(1.0, 0.55, 0.08)

# Procedural body root (hidden when an optional .glb replaces it)
var _body_root: Node3D
var _mixamo_pivot: Node3D
var _mixamo_model: Node3D
var _mixamo_anim: AnimationPlayer
var _glb_has_emissive: bool = false

# Base arm pose: holding the rifle at the ready in front of the chest.
const RIFLE_BASE := Vector3(0.082, 0.296, -0.335)
const RIFLE_MUZZLE_LOCAL := Vector3(0.0, 0.015, -0.52)


func _process(delta: float) -> void:
	_anim_time += delta
	# Fade the damage flash back to normal plating.
	if _flash_timer > 0.0:
		_flash_timer = max(0.0, _flash_timer - delta)
		var k := _flash_timer / _flash_duration
		for mat in _flash_materials:
			if k > 0.0:
				mat.emission_enabled = true
				mat.emission = _flash_color
				mat.emission_energy_multiplier = 2.5 * k
			else:
				mat.emission_enabled = false
	_update_combat_timers(delta)
	# Gentle pulse on the crimson optics / power core / amber visor. During a wind-up
	# the pulse speeds up and brightens sharply so the shot is readable in advance;
	# the overclocked boss phase shifts the glow toward a hot orange.
	_overclock = move_toward(_overclock, _overclock_target, delta * 2.0)
	var pulse_rate: float = 3.2 + 5.0 * _overclock
	var pulse := 1.0 + (0.18 + 0.2 * _overclock) * sin(_anim_time * pulse_rate)
	var windup_k: float = get_windup_progress()
	if windup_k > 0.0:
		pulse += windup_k * (1.6 + 0.6 * sin(_anim_time * (18.0 + 30.0 * windup_k)))
	if _telegraph_timer > 0.0:
		pulse += 2.5 * (0.5 + 0.5 * sin(_anim_time * 14.0))
	for g in _glow_materials:
		var base_col: Color = g.get_meta("base_color", g.emission)
		g.emission = base_col.lerp(OVERCLOCK_COLOR, _overclock)
		g.emission_energy_multiplier = g.get_meta("base_energy", 3.0) * (1.0 + 0.6 * _overclock) * pulse
	_update_muzzle_charge(windup_k)
	_update_glb_telegraph_beacon(windup_k, pulse)


# =========================================================================
#  SETUP
# =========================================================================

## Builds (or rebuilds) the rig for the given cosmetic choices.
## gender: "Man" or "Woman". skin: "Human Resistance" or "Biomech Infiltrator".
## p_tier: optional bot tier ("standard", "enforcer", "juggernaut"). When omitted,
## auto-detects `bot_tier` from a parent BiomechBot while leaving players at "".
## Safe to call repeatedly (the start menu preview re-calls it on every toggle).
func setup(p_gender: String, p_skin: String, p_tier: String = "") -> void:
	gender = p_gender if p_gender in ["Man", "Woman"] else "Man"
	skin = p_skin if p_skin in ["Human Resistance", "Biomech Infiltrator"] else "Human Resistance"
	bot_tier = _resolve_bot_tier(p_tier)
	_clear()

	_body_root = Node3D.new()
	_body_root.name = "ProceduralBody"
	add_child(_body_root)
	_build_procedural_body()

	# Always-visible combat telegraph overlay (muzzle charge + fallback .glb beacon).
	_build_combat_fx_overlay()

	# Optional .glb override: use the external model when it exists, keep the
	# procedural pivots updating (hidden) so head tracking and combat cues stay exact.
	var glb_path := _resolve_glb_path()
	if glb_path != "":
		var packed := load(glb_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				_mixamo_pivot = Node3D.new()
				_mixamo_pivot.name = "MixamoPivot"
				add_child(_mixamo_pivot)
				_mixamo_model = inst
				_mixamo_model.name = "MixamoModel"
				_mixamo_pivot.add_child(_mixamo_model)
				_body_root.visible = false
				_mixamo_anim = _find_animation_player(_mixamo_model)
				_bind_glb_combat_materials(_mixamo_model)

	reset_pose()


func _resolve_bot_tier(p_tier: String) -> String:
	var candidate := p_tier.strip_edges().to_lower()
	if candidate == "":
		var p := get_parent()
		if p != null and "bot_tier" in p:
			candidate = str(p.get("bot_tier")).strip_edges().to_lower()
	if candidate in ["standard", "enforcer", "juggernaut"]:
		return candidate
	return ""


func _resolve_glb_path() -> String:
	if skin == "Biomech Infiltrator" and bot_tier in ["enforcer", "juggernaut"]:
		var tier_path := TIER_GLB_PATH % bot_tier
		if ResourceLoader.exists(tier_path):
			return tier_path
	var base_path := MIXAMO_PATH % [gender.to_lower(), skin.to_lower().replace(" ", "_")]
	if ResourceLoader.exists(base_path):
		return base_path
	return ""


func _clear() -> void:
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_flash_materials.clear()
	_glow_materials.clear()
	_feet = null
	_prop = null
	_details.clear()
	_body_root = null
	_combat_fx_root = null
	_mixamo_pivot = null
	_mixamo_model = null
	_mixamo_anim = null
	_glb_has_emissive = false
	_flash_timer = 0.0
	_muzzle_charge = null
	_muzzle_charge_mat = null
	_glb_telegraph_beacon = null
	_glb_telegraph_mat = null
	clear_combat_pose()


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


## Duplicates surface materials on an optional .glb override so damage flashes and
## emissive windup/overclock pulses work without mutating shared imported resources.
func _bind_glb_combat_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			var dup := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			mi.material_override = dup
			_register_glb_material(dup)
		elif mi.mesh != null:
			for surf_idx in mi.mesh.get_surface_count():
				var src_mat: Material = mi.get_surface_override_material(surf_idx)
				if src_mat == null:
					src_mat = mi.mesh.surface_get_material(surf_idx)
				if src_mat is StandardMaterial3D:
					var dup := (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					mi.set_surface_override_material(surf_idx, dup)
					_register_glb_material(dup)
	for child in node.get_children():
		_bind_glb_combat_materials(child)


func _register_glb_material(mat: StandardMaterial3D) -> void:
	if mat.emission_enabled:
		mat.set_meta("base_energy", maxf(mat.emission_energy_multiplier, 1.5))
		mat.set_meta("base_color", mat.emission if mat.emission != Color.BLACK else accent_color)
		_glow_materials.append(mat)
		_glb_has_emissive = true
	else:
		_flash_materials.append(mat)


func _build_combat_fx_overlay() -> void:
	_combat_fx_root = Node3D.new()
	_combat_fx_root.name = "CombatFxOverlay"
	add_child(_combat_fx_root)

	# Wind-up telegraph orb at the muzzle (always visible in CombatFxOverlay so .glb
	# overrides never suppress the pre-attack muzzle charge cue).
	_muzzle_charge_mat = StandardMaterial3D.new()
	_muzzle_charge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_charge_mat.albedo_color = accent_color
	_muzzle_charge_mat.emission_enabled = true
	_muzzle_charge_mat.emission = accent_color
	_muzzle_charge_mat.emission_energy_multiplier = 6.0
	_muzzle_charge = _sphere(_combat_fx_root, 0.05, RIFLE_BASE + RIFLE_MUZZLE_LOCAL, _muzzle_charge_mat)
	_muzzle_charge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_charge.visible = false

	# Fallback emissive visor/core telegraph strip for non-emissive .glb overrides.
	_glb_telegraph_mat = StandardMaterial3D.new()
	_glb_telegraph_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glb_telegraph_mat.albedo_color = accent_color
	_glb_telegraph_mat.emission_enabled = true
	_glb_telegraph_mat.emission = accent_color
	_glb_telegraph_mat.emission_energy_multiplier = 5.0
	_glb_telegraph_beacon = _box(_combat_fx_root, Vector3(0.18, 0.032, 0.035),
		Vector3(0.0, HIP_HEIGHT + NECK_HEIGHT + HEAD_CENTER_OFFSET + 0.02, -0.145), _glb_telegraph_mat)
	_glb_telegraph_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glb_telegraph_beacon.visible = false


# =========================================================================
#  PROCEDURAL RIG BUILDER
# =========================================================================

func _build_procedural_body() -> void:
	var slim := gender == "Woman"
	var machine := skin == "Biomech Infiltrator"
	var boss := machine and bot_tier == "juggernaut"
	accent_color = Color(1.0, 0.07, 0.05) if machine else Color(1.0, 0.62, 0.2)
	var glow := _glow_mat(accent_color, 4.5 if machine else 2.3)
	var shell := _mat(Color.WHITE, 0.48 if machine else 0.18, 0.59, "polymer")
	var fabric := _mat(Color.WHITE, 0.08, 0.82, "fabric")
	for material: StandardMaterial3D in [shell, fabric]:
		material.uv1_scale = Vector3.ONE * 13.0
		material.normal_scale = 0.56
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		_flash_materials.append(material)
	var suit := FieldSuit.new(slim, machine, bot_tier, [shell, fabric, glow])

	suit.detailed = _world
	torso = _pivot(_body_root, "torso", Vector3.UP * HIP_HEIGHT)
	head_pivot = _pivot(torso, "head_pivot", Vector3.UP * NECK_HEIGHT)
	suit.dress(torso, suit.chest)
	suit.dress(head_pivot, suit.helmet)
	if _world:
		_belt = _pivot(torso, "Pelvis", Vector3.ZERO)
		suit.dress(_belt, suit.belt)
	var shoulder := .232 if _world else (.218 if slim else .249)
	for side: int in [-1, 1]:
		var prefix := "left_" if side < 0 else "right_"
		var arm := _pivot(torso, prefix + "arm", Vector3(shoulder * side, 0.455, 0))
		var forearm := _pivot(arm, prefix + "forearm", Vector3.DOWN * LimbMotion.ARM)
		var hand := _pivot(forearm, prefix + "hand", Vector3.DOWN * LimbMotion.ARM)
		var thigh := _pivot(_body_root, prefix + "leg", Vector3(0.108 * side, HIP_HEIGHT, 0))
		var shin := _pivot(thigh, prefix + "shin", Vector3.DOWN * LimbMotion.LEG)
		var foot := _pivot(shin, prefix + "foot", Vector3.DOWN * LimbMotion.LEG)
		suit.dress(arm, suit.upper, side)
		suit.dress(forearm, suit.forearm, side)
		suit.dress(hand, suit.hand, side)
		suit.dress(thigh, suit.thigh, side)
		suit.dress(shin, suit.shin, side)
		suit.dress(foot, suit.boot, side)
		if _world and machine:
			for joint: Node3D in [forearm, shin]:
				var seal := _pivot(joint, prefix + "Bellows", Vector3.ZERO)
				suit.dress(seal, suit.seal, side)
				var plate := _pivot(joint, prefix + "Cuff", Vector3.ZERO)
				suit.dress(plate, suit.cuff, side)
				_details.append_array([seal, plate])
		elif _world:
			var tail := _pivot(torso, prefix + "Strap", Vector3(side * (.11 if slim else .135), .393, -.176))
			suit.dress(tail, suit.tail, side)
			_details.append(tail)
		if side < 0:
			left_arm = arm
			left_forearm = forearm
			left_hand = hand
			left_leg = thigh
			left_shin = shin
			left_foot = foot
		else:
			right_arm = arm
			right_forearm = forearm
			right_hand = hand
			right_leg = thigh
			right_shin = shin
			right_foot = foot

	rifle = _pivot(torso, "rifle", RIFLE_BASE)
	_equipped_model = ""
	if _world:
		set_weapon_model("plasma_rifle" if machine and bot_tier != "" else "ar15")
		return
	_build_rifle(_pivot(rifle, "BotProp", Vector3.ZERO), machine, boss, glow)


## The comparison path always showed the original generic rifle.
func preview_weapon(model_id: String) -> void:
	if _world:
		set_weapon_model(model_id)


## Replace just the prop, leaving the rig and hit regions intact.
func set_weapon_model(model_id: String) -> void:
	var allowed := WorldProp.FIT if _world else WeaponModels.DEFAULT_MUZZLE_OFFSETS
	if model_id == _equipped_model or not allowed.has(model_id):
		return
	_equipped_model = model_id
	for child in rifle.get_children():
		rifle.remove_child(child)
		child.queue_free()
	if _world:
		_attach_world_prop(model_id)
		# A slot can change between locomotion ticks. Refit both hands now.
		if _feet:
			_fit_prop(rifle.position, rifle.rotation, 0)
		return
	var model := WeaponModels.build_weapon_model(model_id)
	var gloves := model.get_node_or_null("Gloves")
	if gloves:
		gloves.free()
	# Legacy and rifle study share the local factory. Reject the entire
	# detached override so sibling sleeve meshes cannot follow a skeleton.
	if not _static_weapon(model):
		model.free()
		_attach_world_prop(model_id)
		return
	rifle.add_child(model)


func _static_weapon(model: Node3D) -> bool:
	var pending: Array[Node] = [model]
	var has_mesh := false
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is Skeleton3D or node is AnimationMixer or node.name == "Gloves":
			return false
		if node is CollisionObject3D or node is CollisionShape3D or node is CollisionPolygon3D:
			return false
		if node is Node3D and not node.transform.is_finite():
			return false
		if node is MeshInstance3D:
			if node.skin:
				return false
			if node.mesh and node.mesh.get_surface_count() > 0:
				var bounds: AABB = node.mesh.get_aabb()
				if not bounds.is_finite():
					return false
				has_mesh = has_mesh or bounds.has_surface()
		pending.append_array(node.get_children())
	return has_mesh


func _attach_world_prop(model_id: String) -> void:
	if not _prop:
		_prop = WorldProp.new()
		_finish = _mat(Color.WHITE, .58, .46, "gunmetal")
		_finish.vertex_color_use_as_albedo = true
		_finish.vertex_color_is_srgb = true
		_flash_materials.append(_finish)
	var tip: Vector3 = WeaponModels.DEFAULT_MUZZLE_OFFSETS.get(model_id, Vector3.ZERO)
	rifle.add_child(_prop.build(model_id, tip, _finish))


func _build_rifle(parent: Node3D, is_biomech: bool, is_juggernaut: bool, glow: StandardMaterial3D) -> void:
	var gun_mat := _mat(Color(0.12, 0.13, 0.14), 0.68, 0.38, "gunmetal")
	var gun_accent := _mat(Color(0.22, 0.23, 0.22), 0.35, 0.58, "polymer")
	var barrel_mat := _mat(Color(0.28, 0.30, 0.32), 0.88, 0.26, "gunmetal")
	_flash_materials.append(gun_mat)
	_flash_materials.append(gun_accent)
	_flash_materials.append(barrel_mat)

	var bulk: float = 1.25 if is_juggernaut else 1.0
	_box(parent, Vector3(0.062 * bulk, 0.092 * bulk, 0.42), Vector3(0, 0, -0.05), gun_mat)       # receiver
	_box(parent, Vector3(0.048 * bulk, 0.024, 0.30), Vector3(0, 0.055 * bulk, -0.08), gun_accent) # top rail
	_box(parent, Vector3(0.056 * bulk, 0.065 * bulk, 0.22), Vector3(0, 0.005, -0.25), gun_accent) # vented handguard
	_cyl(parent, 0.015 * bulk, 0.015 * bulk, 0.26, Vector3(0, 0.015, -0.39), barrel_mat, Vector3(PI * 0.5, 0, 0))
	_cyl(parent, 0.022 * bulk, 0.018 * bulk, 0.055, Vector3(0, 0.015, -0.50), gun_mat, Vector3(PI * 0.5, 0, 0))
	_box(parent, Vector3(0.050, 0.085, 0.17), Vector3(0, -0.012, 0.22), gun_accent)               # stock
	_box_rot(parent, Vector3(0.036, 0.135, 0.055), Vector3(0, -0.095, -0.09), Vector3(0.18, 0, 0), gun_mat) # mag
	_box_rot(parent, Vector3(0.034, 0.095, 0.042), Vector3(0, -0.075, 0.07), Vector3(-0.28, 0, 0), gun_accent) # grip
	_box(parent, Vector3(0.034, 0.042, 0.105), Vector3(0, 0.078 * bulk, -0.02), gun_accent)       # optic housing
	_sphere(parent, 0.009, Vector3(0, 0.078 * bulk, -0.078), glow)                                # optic glint
	if is_biomech:
		# Subtle plasma rail accent along the receiver.
		_box(parent, Vector3(0.068 * bulk, 0.012, 0.16), Vector3(0, 0.022, -0.22), glow)


func _align_crouch() -> float:
	# Remote crouch scales the rig vertically. Undo that squash around the
	# tracked head centre, so the knees fold while the head stays in place.
	var ratio := scale.y / scale.x
	var center := torso.transform * head_pivot.transform * (Vector3.UP * HEAD_CENTER_OFFSET)
	_body_root.scale.y = 1.0 / ratio
	_body_root.position.y = center.y * (1.0 - _body_root.scale.y)
	return ratio


func _physics_process(_delta: float) -> void:
	if _feet and not _is_dead and _body_root.is_visible_in_tree():
		_feet.probe(self, left_foot, right_foot)


# Replica cues never enter the torso/head timers used for hit registration.
func remote_shot() -> void:
	_remote_raise = .62
	_remote_kick = 1.0


func remote_hit() -> void:
	_remote_hit = 1.0


func remote_view(delta: float, pitch: float) -> void:
	_remote_pitch = lerpf(_remote_pitch, clampf(pitch, -.48, .48), 1 - exp(-13 * delta))
	_remote_raise = maxf(0, _remote_raise - delta)
	_remote_kick = maxf(0, _remote_kick - delta * 8)
	_remote_hit = maxf(0, _remote_hit - delta * 5)


# Rotate around the butt pad. The comb sets the final height against the
# lower cheek guard. The pistol instead extends both arms on the centreline.
func _fit_prop(prop: Vector3, angles: Vector3, blend: float) -> void:
	var aim := maxf(_aim_weight, smoothstep(0, .21, _remote_raise))
	if _is_dead or _stun_time > 0 or _telegraph_timer > 0:
		aim = 0
	else:
		angles.y *= 1 - aim
		angles.z *= 1 - aim
		angles.x += .26 * (aim - _aim_weight) + aim * (_remote_pitch - torso.rotation.x)
		angles.x += .15 * _remote_kick - .21 * _remote_hit
		angles.z += .13 * _remote_hit
	var shoulder := Vector3(.094 - _prop.cheek.x, .59 - _prop.cheek.y + _prop.shoulder.y, -.114)
	if _prop.pistol:
		shoulder = Vector3(.13, .538, -.115)
		angles.y *= .32
		prop = Vector3(.032, .332, -.397) if not _is_dead else prop
	elif _prop.throwable:
		shoulder = Vector3(.153, .427, -.135)
	rifle.rotation = rifle.rotation.lerp(angles, blend)
	if _prop.throwable:
		aim *= .75
	var kick := maxf(_remote_kick, _recoil)
	var raised := shoulder - rifle.basis * _prop.shoulder + Vector3.BACK * kick * .026
	rifle.position = rifle.position.lerp(prop.lerp(raised, aim), blend)
	# The common shoulder spacing gives all four shells the same reach.
	for side in [-1, 1]:
		var arm := left_arm if side < 0 else right_arm
		var anchor := _prop.left if side < 0 else _prop.right
		var reach := rifle.transform * anchor - arm.position
		rifle.position += reach.limit_length(2 * LimbMotion.ARM - .001) - reach
	_feet.grip(left_arm, left_forearm, left_hand, rifle.transform, _prop.left, -1, _prop.pistol)
	_feet.grip(right_arm, right_forearm, right_hand, rifle.transform, _prop.right, 1, _prop.pistol)


func _secondary(delta: float, speed: float, rise: float) -> void:
	_feet.settle(delta, maxf(_aim_weight, smoothstep(0, .21, _remote_raise)), _walk_phase, minf(speed / 4, 1), rise)
	_belt.rotation.y = _feet.twist - torso.rotation.y
	_belt.position.y = _feet.pelvis
	for part in _details:
		part.visible = _feet.detail > 0
		if not part.visible:
			continue
		if part.get_parent() == torso:
			var swing := .09 + .035 * sin(_walk_phase) * minf(speed, 4) + .23 * _feet.landing
			part.rotation.x = lerpf(part.rotation.x, swing * _feet.detail, 1 - exp(-9 * delta))
		else:
			var bend := part.get_parent_node_3d().quaternion.get_angle()
			var travel := minf(bend, TAU - bend) * .011 * _feet.detail
			var rate := 13 if part.name.ends_with("Cuff") else 42
			part.position.y = lerpf(part.position.y, travel, 1 - exp(-rate * delta))


## Infer strafe and retreat from displacement. Ignore teleports.
func _pose_limbs(delta: float, speed: float, prop: Vector3, angles: Vector3, blend: float) -> void:
	if _world:
		_fit_prop(prop, angles, blend)
	else:
		rifle.position = rifle.position.lerp(prop, blend)
		rifle.rotation = rifle.rotation.lerp(angles, blend)
		var compact := _equipped_model == "pistol_1911"
		_motion.hold(left_arm, left_forearm, left_hand, rifle.transform, -1, compact)
		_motion.hold(right_arm, right_forearm, right_hand, rifle.transform, 1, compact)

	var ratio := _align_crouch()
	var floor_y := -_body_root.position.y * ratio
	var crouch := clampf((1.0 - ratio) * 3.0, 0.0, 1.0)
	var travel := Vector3.ZERO
	if is_inside_tree():
		travel = global_position - _last_position
		_last_position = global_position
		var rise := travel.y
		travel.y = 0.0
		if speed > 0.0 and delta > 0.0 and travel.length() < 8.0:
			travel = global_basis.orthonormalized().transposed() * travel
		else:
			travel = Vector3.ZERO
		if _world:
			_secondary(delta, speed, rise)
			_feet.estimate_grade(travel, rise)
		if delta > 0:
			travel = (travel / (delta * scale.x)).limit_length(speed / scale.x)
	_motion.advance(delta, travel, _walk_phase, _stride_rate(speed))
	var hip := torso.position.y
	var offset := 0.0
	if _world:
		hip += _feet.pelvis
		offset = .108 * sin(_feet.twist)
	_motion.step(left_leg, left_shin, left_foot, -1, hip, floor_y, crouch, torso.position.z, offset)
	_motion.step(right_leg, right_shin, right_foot, 1, hip, floor_y, crouch, torso.position.z, -offset)


## One cycle advances both the torso and feet. A heavy gait also scales
## the time between contacts, keeping the weight shift over the support foot.
func _stride_rate(speed: float) -> float:
	return (2.0 + speed * 2.2) * (0.72 if _heavy_gait else 1.0)


## Call every frame. move_speed is horizontal speed in m/s.
## Leg motion follows actual displacement in local coordinates.
## Stunned: guard drops, head shakes and torso staggers.
func update_locomotion(delta: float, move_speed: float, is_stunned: bool) -> void:
	if _is_dead:
		return
	var blend := clampf(delta * 10.0, 0.0, 1.0)
	var moving := clampf(move_speed / 4.0, 0.0, 1.0)

	if _mixamo_anim != null:
		_play_mixamo_clip(is_stunned, moving)

	if is_stunned:
		_stun_time += delta
		var shake := sin(_stun_time * 22.0)
		_lerp_rot(head_pivot, Vector3(0.25, shake * 0.35, shake * 0.12), blend)
		_lerp_rot(torso, Vector3(-0.18, 0.0, sin(_stun_time * 5.0) * 0.12), blend)
		_pose_limbs(delta, 0.0, Vector3(0.08, 0.24, -0.32), Vector3(-0.8, 0.62, shake * 0.14), blend)
		_sync_glb_combat_pose(Vector3(-0.10, 0.0, sin(_stun_time * 5.0) * 0.10), 0.0, blend)
		return

	_stun_time = 0.0
	# Visual-only hitstop: hold the freshly snapped flinch pose for a few frames.
	# Only this rig's pose easing pauses; movement, AI and networking keep ticking.
	if _hitstop_timer > 0.0:
		_align_crouch()
		return

	if _telegraph_timer > 0.0:
		_apply_entry_telegraph_pose(delta, blend)
		return

	# --- Walk cycle (Juggernaut: slower, longer, heavier stride) ---
	if moving > 0.05:
		_walk_phase += delta * _stride_rate(move_speed)
	var breathe := sin(_anim_time * 1.6) * 0.02  # idle breathing
	var sway_roll: float = 0.0
	var bob: float = absf(sin(_walk_phase)) * 0.03 * moving
	if _heavy_gait:
		# Weight transfer: the torso rolls over the planted leg and drops hard on
		# each footfall (sharp pow curve = "stomp" instead of a smooth bob).
		sway_roll = sin(_walk_phase) * 0.09 * moving
		bob = (0.02 * absf(sin(_walk_phase)) + 0.07 * pow(absf(sin(_walk_phase)), 4.0)) * moving

	# --- Combat overlay weights ---
	var aim: float = _aim_weight
	var windup: float = get_windup_progress()
	var recover: float = 0.0
	if _recover_timer > 0.0:
		recover = sin(PI * (1.0 - _recover_timer / _recover_duration))  # ease in, then out
	var walk_scale: float = 1.0 - 0.6 * aim  # aiming steadies the upper body

	# Torso: walk lean/twist fades out while aiming (shoulders square to the target),
	# leans into the shot during wind-up, settles back upright during recovery.
	var torso_pitch: float = (-0.1 * moving + breathe) * walk_scale - 0.05 * aim - 0.07 * windup \
		+ 0.06 * recover + 0.05 * _recoil
	var torso_yaw: float = sin(_walk_phase) * 0.06 * moving * walk_scale
	var torso_roll: float = sway_roll * (1.0 - 0.4 * aim)
	_lerp_rot(torso, Vector3(torso_pitch, torso_yaw, torso_roll) + _flinch_rot, blend)

	# Head: sights down the rifle while aiming (aligned with the shoulders), counter-rolls
	# against the heavy sway so the optics stay level.
	var head_pitch: float = 0.08 * moving * walk_scale - 0.1 * aim + 0.08 * recover
	_lerp_rot(head_pivot, Vector3(head_pitch, 0.0, -sway_roll * 0.6) + _flinch_head, blend)

	# Feet stay planted: lower the body a touch on each stride (and crouch into a wind-up).
	if torso:
		torso.position.y = lerpf(torso.position.y, HIP_HEIGHT - bob - 0.035 * windup, blend)

	# Keep the original torso and head trajectory for hit detection. The hands
	# follow the held prop as it settles across the chest or rises into aim.
	var settle := 1.0 - aim
	var breath := breathe * 0.4
	var bounce := sin(_walk_phase * 2.0) * moving * walk_scale
	var offset := Vector3(0.012 * sway_roll, 0.115 * aim - 0.047 * recover + breath + bounce * 0.018,
			0.03 * aim + 0.035 * _recoil)
	var angles := Vector3(-0.26 * settle - 0.23 * recover + 0.12 * _recoil + 0.06 * bounce,
			0.54 * settle, -0.14 * settle + 0.04 * bounce)
	_pose_limbs(delta, move_speed, RIFLE_BASE + offset, angles, blend)

	# Mirror directional flinch, windup lean, and recovery dip onto optional .glb overrides.
	var glb_rot := Vector3(-0.07 * windup + 0.08 * recover + 0.04 * _recoil, 0.0, 0.0) + _flinch_rot * 0.85
	var glb_drop: float = -0.04 * windup - 0.03 * recover
	_sync_glb_combat_pose(glb_rot, glb_drop, blend)


# =========================================================================
#  COMBAT READABILITY API (visual only — active on both procedural & .glb rigs)
# =========================================================================

## Acquisition stance on/off: shoulders square up, rifle rises to the eye line, head sights in.
func set_aiming(active: bool) -> void:
	_aim_target = 1.0 if active else 0.0


## Pre-attack telegraph: the muzzle charges and the eyes/core pulse for `duration` seconds.
## Also enters the aiming stance.
func start_windup(duration: float) -> void:
	_aim_target = 1.0
	_windup_duration = maxf(duration, 0.05)
	_windup_timer = _windup_duration
	_recover_timer = 0.0


## 0 when not winding up, rising to 1 right before the burst fires.
func get_windup_progress() -> float:
	if _windup_timer <= 0.0:
		return 0.0
	return clampf(1.0 - _windup_timer / _windup_duration, 0.0, 1.0)


## One shot left the barrel: ends any wind-up and adds a small recoil kick.
func mark_shot() -> void:
	_windup_timer = 0.0
	_recoil = 1.0


## Short post-burst recovery pose (rifle dips, torso settles) for `duration` seconds.
func start_recovery(duration: float) -> void:
	_windup_timer = 0.0
	_recover_duration = maxf(duration, 0.05)
	_recover_timer = _recover_duration


## Drops every combat overlay (target lost, stunned, died, respawned).
func clear_combat_pose() -> void:
	_aim_target = 0.0
	_windup_timer = 0.0
	_recover_timer = 0.0
	_recoil = 0.0


## Directional upper-body flinch for a host-CONFIRMED hit.
## `local_dir` points from this character toward the attacker in rig space
## (-Z = in front, +X = to the right). The torso is pushed away from the shot.
## Includes a tiny visual hitstop (pose easing freezes ~50-90 ms; never the simulation).
func play_hit_flinch(local_dir: Vector3, strength: float, is_headshot: bool) -> void:
	if _is_dead or torso == null:
		return
	var d := Vector3(local_dir.x, 0.0, local_dir.z)
	if d.length_squared() < 0.0001:
		d = Vector3(0, 0, -1)
	d = d.normalized()
	var s: float = clampf(strength, 0.2, 1.5)
	if _heavy_gait:
		s *= 0.55  # the Juggernaut barely rocks
	var kick := Vector3(-d.z * 0.32 * s, -d.x * 0.25 * s, d.x * 0.28 * s)
	_flinch_rot = (_flinch_rot + kick).limit_length(0.6)
	_flinch_head = Vector3(0.18 * s + (0.3 if is_headshot else 0.0), -d.x * 0.2 * s, 0.0)
	# Snap the offset in right now so the hitstop freezes the impact frame.
	torso.rotation += kick
	head_pivot.rotation += _flinch_head
	_align_crouch()
	if _mixamo_pivot != null:
		_mixamo_pivot.rotation += kick * 0.85
	_hitstop_timer = clampf(0.045 + 0.03 * s + (0.02 if is_headshot else 0.0), 0.04, 0.09)


## Juggernaut: slower, heavier stride with hip sway and footfall drop.
func set_heavy_gait(active: bool) -> void:
	_heavy_gait = active


## Juggernaut enraged phase: glow shifts to hot orange and pulses faster.
func set_overclock(active: bool) -> void:
	_overclock_target = 1.0 if active else 0.0


func is_overclocked() -> bool:
	return _overclock_target > 0.5


## Boss entry telegraph: crouched power-up that rises into a roar, glow surging.
func play_entry_telegraph(duration: float) -> void:
	_telegraph_duration = maxf(duration, 0.1)
	_telegraph_timer = _telegraph_duration
	clear_combat_pose()


func _apply_entry_telegraph_pose(delta: float, blend: float) -> void:
	var p: float = 1.0 - _telegraph_timer / _telegraph_duration
	var crouch: float = 1.0 - smoothstep(0.35, 0.85, p)
	var roar: float = smoothstep(0.6, 0.9, p) * (1.0 - smoothstep(0.95, 1.0, p))
	_lerp_rot(torso, Vector3(-0.45 * crouch + 0.15 * roar, 0, 0), blend)
	_lerp_rot(head_pivot, Vector3(-0.2 * crouch + 0.35 * roar, 0, 0), blend)
	if torso:
		torso.position.y = lerpf(torso.position.y, HIP_HEIGHT - 0.22 * crouch, blend)
	_pose_limbs(delta, 0.0, RIFLE_BASE + Vector3(0, -0.11 * crouch, 0),
			Vector3(-0.52 * crouch + 0.32 * roar, 0.55, -0.3 * roar), blend)
	_sync_glb_combat_pose(Vector3(-0.22 * crouch + 0.12 * roar, 0, 0), -0.18 * crouch, blend)


func _sync_glb_combat_pose(target_rot: Vector3, target_y: float, blend: float) -> void:
	if _mixamo_pivot == null:
		return
	_mixamo_pivot.rotation = _mixamo_pivot.rotation.lerp(target_rot, blend)
	_mixamo_pivot.position.y = lerpf(_mixamo_pivot.position.y, target_y, blend)


func _update_combat_timers(delta: float) -> void:
	_aim_weight = move_toward(_aim_weight, _aim_target, delta * 5.0)
	_windup_timer = maxf(0.0, _windup_timer - delta)
	_recover_timer = maxf(0.0, _recover_timer - delta)
	_telegraph_timer = maxf(0.0, _telegraph_timer - delta)
	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
		return  # flinch holds during the hitstop, then eases back
	var decay: float = clampf(delta * 6.0, 0.0, 1.0)
	_flinch_rot = _flinch_rot.lerp(Vector3.ZERO, decay)
	_flinch_head = _flinch_head.lerp(Vector3.ZERO, decay)


func _update_muzzle_charge(windup_k: float) -> void:
	if _muzzle_charge == null or not is_instance_valid(_muzzle_charge):
		return
	var show: bool = windup_k > 0.0 and not _is_dead
	_muzzle_charge.visible = show
	if not show:
		return
	if rifle != null and is_inside_tree():
		_muzzle_charge.position = to_local(rifle.to_global(_prop.muzzle if _world else RIFLE_MUZZLE_LOCAL))
	var flicker: float = 0.85 + 0.15 * sin(_anim_time * 40.0)
	_muzzle_charge.scale = Vector3.ONE * (0.25 + 1.1 * windup_k) * flicker
	var col: Color = accent_color.lerp(OVERCLOCK_COLOR, _overclock)
	_muzzle_charge_mat.albedo_color = col
	_muzzle_charge_mat.emission = col
	_muzzle_charge_mat.emission_energy_multiplier = 4.0 + 10.0 * windup_k


func _update_glb_telegraph_beacon(windup_k: float, pulse: float) -> void:
	if _glb_telegraph_beacon == null or not is_instance_valid(_glb_telegraph_beacon):
		return
	# Only needed when a .glb override has no emissive materials of its own.
	var needs_beacon: bool = _mixamo_model != null and not _glb_has_emissive and not _is_dead \
		and (windup_k > 0.0 or _telegraph_timer > 0.0 or _overclock > 0.05)
	_glb_telegraph_beacon.visible = needs_beacon
	if not needs_beacon:
		return
	if head_pivot != null and is_inside_tree():
		_glb_telegraph_beacon.position = to_local(head_pivot.to_global(Vector3(0.0, HEAD_CENTER_OFFSET + 0.02, -0.145)))
	var col: Color = accent_color.lerp(OVERCLOCK_COLOR, _overclock)
	_glb_telegraph_mat.albedo_color = col
	_glb_telegraph_mat.emission = col
	_glb_telegraph_mat.emission_energy_multiplier = 3.5 * pulse


## Brief emissive flash on hit: red for headshots, orange for body shots.
## Only plating/jacket materials flash; eye/visor/core glow is untouched.
func flash_damage(is_headshot: bool) -> void:
	flash_color(Color(1.0, 0.12, 0.1) if is_headshot else Color(1.0, 0.6, 0.2), 0.12)
	if head_pivot and is_headshot and not _is_dead:
		head_pivot.rotation.x -= 0.35  # A small snap that eases back during locomotion.
		_align_crouch()
		if _mixamo_pivot != null:
			_mixamo_pivot.rotation.x -= 0.14


## Keep the blue stun cue on bots and remote characters, with less emission
## in dark mode. Damage and attack telegraphs have their own colors.
func flash_stun() -> void:
	var tint := Color(0.6, 0.85, 1.0)
	if get_node("/root/ProfileManager").comfort.dark_flash:
		tint = tint.darkened(0.8)
	flash_color(tint, 0.4)


## Generic tint flash.
func flash_color(color: Color, duration: float) -> void:
	_flash_color = color
	_flash_duration = maxf(duration, 0.01)
	_flash_timer = _flash_duration


## Fold at the knees first, then let the shoulders and head settle.
func play_death_collapse() -> void:
	if _is_dead:
		return
	_is_dead = true
	clear_combat_pose()
	_telegraph_timer = 0.0
	_hitstop_timer = 0.0
	if _muzzle_charge != null and is_instance_valid(_muzzle_charge):
		_muzzle_charge.visible = false
	if _glb_telegraph_beacon != null and is_instance_valid(_glb_telegraph_beacon):
		_glb_telegraph_beacon.visible = false
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	_death_tween = create_tween()
	if _mixamo_model != null:
		if _mixamo_anim != null and _mixamo_anim.has_animation("Death"):
			_mixamo_anim.play("Death")
		else:
			_death_tween.set_parallel(true)
			_death_tween.tween_property(self, "rotation:x", PI * 0.5, 0.7)
			_death_tween.tween_property(self, "position:y", 0.12, 0.7)
		return
	_death_tween.tween_method(_collapse.bind(torso.position, torso.rotation, head_pivot.rotation), 0.0, 1.0, 0.82)


func _collapse(t: float, start: Vector3, lean: Vector3, look: Vector3) -> void:
	# Keep the torso on its pack and the legs connected to the moving hips.
	var drop := smoothstep(0.0, 0.79, t)
	var roll := smoothstep(0.22, 0.86, t)
	var settle := sin(PI * smoothstep(0.80, 1.0, t))
	torso.position = start.lerp(Vector3(0, 0.18, 0.73), drop)
	torso.rotation = lean.lerp(Vector3(1.43, 0.08, 0.12), roll)
	torso.rotation.x -= 0.28 * sin(drop * PI) + 0.055 * settle
	head_pivot.rotation = look.lerp(Vector3(-0.19, 0.54, 0.08), smoothstep(0.25, 1.0, t))
	_pose_limbs(get_process_delta_time(), 0.0, Vector3(0.08, 0.25, -0.27), Vector3(-0.45, 1.16, 0.12), drop)


## Instantly restores the neutral standing ready pose (call on respawn).
func reset_pose() -> void:
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	_is_dead = false
	_stun_time = 0.0
	_walk_phase = 0.0
	clear_combat_pose()
	_aim_weight = 0.0
	_flinch_rot = Vector3.ZERO
	_flinch_head = Vector3.ZERO
	_hitstop_timer = 0.0
	_telegraph_timer = 0.0
	rotation = Vector3.ZERO
	position = Vector3.ZERO
	if _mixamo_pivot != null:
		_mixamo_pivot.position = Vector3.ZERO
		_mixamo_pivot.rotation = Vector3.ZERO
	if torso == null:
		return
	torso.position = Vector3(0, HIP_HEIGHT, 0)
	torso.rotation = Vector3.ZERO
	head_pivot.rotation = Vector3.ZERO
	_flash_timer = 0.0
	for material in _flash_materials:
		material.emission_enabled = false
	_remote_raise = 0
	_remote_kick = 0
	_remote_pitch = 0
	_remote_hit = 0
	_feet = WorldMotion.new() if _world else null
	_motion = _feet if _world else LimbMotion.new()
	_last_position = global_position if is_inside_tree() else Vector3.ZERO
	_pose_limbs(0.0, 0.0, RIFLE_BASE, Vector3(-0.26, 0.54, -0.14), 1.0)
	if _mixamo_anim != null and _mixamo_anim.has_animation("Idle"):
		_mixamo_anim.play("Idle")


## World-space centre of the head mesh (used to keep head hitboxes aligned).
func get_head_world_position() -> Vector3:
	if head_pivot == null:
		return global_position + Vector3(0, HIP_HEIGHT + NECK_HEIGHT + HEAD_CENTER_OFFSET, 0)
	return head_pivot.to_global(Vector3(0, HEAD_CENTER_OFFSET, 0))


func is_dead() -> bool:
	return _is_dead


# =========================================================================
#  HELPERS
# =========================================================================

func _play_mixamo_clip(is_stunned: bool, moving: float) -> void:
	var clip := "Idle"
	if is_stunned and _mixamo_anim.has_animation("Stunned"):
		clip = "Stunned"
	elif moving > 0.1:
		clip = "Run"
	if _mixamo_anim.has_animation(clip) and _mixamo_anim.current_animation != clip:
		_mixamo_anim.play(clip, 0.2)


func _lerp_rot(node: Node3D, target: Vector3, t: float) -> void:
	if node == null:
		return
	node.rotation = node.rotation.lerp(target, t)


func _pivot(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material,
		rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add_mesh(parent, m, pos, mat)


func _box_rot(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add_mesh(parent, m, pos, mat, rot)


func _cyl(parent: Node3D, top_r: float, bottom_r: float, height: float, pos: Vector3,
		mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bottom_r
	m.height = height
	m.radial_segments = 12
	return _add_mesh(parent, m, pos, mat, rot)


func _sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _add_mesh(parent, m, pos, mat)


func _mat(color: Color, metallic: float, roughness: float, kind_override: String = "") -> StandardMaterial3D:
	var kind := kind_override
	if kind == "":
		kind = "gunmetal" if metallic >= 0.4 else "fabric"
		if metallic < 0.4 and color.v < 0.10:
			kind = "glove"
	# Duplicate the cached PBR surface so per-unit damage flashes never bleed to other rigs
	# while still sharing the underlying procedural noise/normal textures.
	return PBR.surface(kind, color.lightened(0.065), metallic, roughness).duplicate() as StandardMaterial3D


func _glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.set_meta("base_energy", energy)
	m.set_meta("base_color", color)
	_glow_materials.append(m)
	return m
