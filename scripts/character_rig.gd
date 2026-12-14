class_name CharacterRig
extends Node3D
## Articulated, fully procedural third-person character rig for BioMech War (v0.4.0).
##
## Builds a detailed 2029 tactical & biomechanical humanoid arranged on a tree of
## articulated pivot nodes so each limb can be animated in code:
##
##   CharacterRig (this node, origin = feet on the floor, facing -Z)
##   ├── ProceduralBody
##   │   ├── torso        (waist pivot)  ── plate-carrier / armored carapace, core vents, back-reactor
##   │   │   ├── head_pivot  (neck pivot) ── beveled amber-visor helmet / crimson-slit endoskeleton skull
##   │   │   ├── left_arm    (shoulder)   ── articulated pauldron, upper arm ── left_forearm ── gloved hand
##   │   │   ├── right_arm   (shoulder)   ── articulated pauldron, upper arm ── right_forearm ── gloved hand
##   │   │   └── rifle prop  (held in front of the chest)
##   │   ├── left_leg     (hip pivot)    ── thigh, knee pad / piston ── left_shin ── combat boot
##   │   └── right_leg    (hip pivot)    ── thigh, knee pad / piston ── right_shin ── combat boot
##   ├── CombatFxOverlay (always visible — preserves telegraph/muzzle charge even for .glb overrides)
##   └── MixamoPivot     (optional .glb override; inherits flinch, recovery, flash & emissive pulse)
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
const ARM_READY_PITCH: float = 1.05
const FOREARM_READY_PITCH: float = 0.55
const RIFLE_BASE := Vector3(0.04, 0.27, -0.36)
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
#  PROCEDURAL RIG BUILDER (v0.4.0 HIGH-CRAFT 2029 SILHOUETTES)
# =========================================================================

func _build_procedural_body() -> void:
	var is_woman := gender == "Woman"
	var is_biomech := skin == "Biomech Infiltrator"
	var is_enforcer := is_biomech and bot_tier == "enforcer"
	var is_juggernaut := is_biomech and bot_tier == "juggernaut"

	# --- Cosmetic silhouette proportions (NEVER touch collision) ---
	var shoulder_half: float = 0.215 if is_woman else 0.25
	var chest_w: float = 0.40 if is_woman else 0.47
	var waist_w: float = 0.29 if is_woman else 0.36
	var hip_half: float = 0.115 if is_woman else 0.112
	var limb_r: float = 0.055 if is_woman else 0.064
	var leg_r: float = 0.070 if is_woman else 0.078

	# --- Skin palettes (duplicated per rig so damage flashes never bleed across units) ---
	var palette := _build_palette(is_biomech, is_enforcer, is_juggernaut)

	# ---------------- TORSO (waist pivot) ----------------
	torso = _pivot(_body_root, "torso", Vector3(0, HIP_HEIGHT, 0))
	_build_torso(torso, is_woman, is_biomech, is_enforcer, is_juggernaut, chest_w, waist_w, palette)

	# ---------------- HEAD (neck pivot) ----------------
	head_pivot = _pivot(torso, "head_pivot", Vector3(0, NECK_HEIGHT, 0))
	_build_head(head_pivot, is_woman, is_biomech, is_enforcer, is_juggernaut, palette)

	# ---------------- ARMS (shoulder + elbow pivots) ----------------
	var arm_y := NECK_HEIGHT - 0.07
	left_arm = _pivot(torso, "left_arm", Vector3(-shoulder_half, arm_y, 0))
	right_arm = _pivot(torso, "right_arm", Vector3(shoulder_half, arm_y, 0))
	_build_arm(left_arm, -1.0, is_biomech, is_enforcer, is_juggernaut, limb_r, palette)
	_build_arm(right_arm, 1.0, is_biomech, is_enforcer, is_juggernaut, limb_r, palette)

	# ---------------- RIFLE PROP (held in front of chest) ----------------
	rifle = _pivot(torso, "rifle", RIFLE_BASE)
	_equipped_model = ""
	_build_rifle(_pivot(rifle, "BotProp", Vector3.ZERO), is_biomech, is_juggernaut, palette)

	# ---------------- LEGS (hip + knee pivots) ----------------
	left_leg = _pivot(_body_root, "left_leg", Vector3(-hip_half, HIP_HEIGHT, 0))
	right_leg = _pivot(_body_root, "right_leg", Vector3(hip_half, HIP_HEIGHT, 0))
	_build_leg(left_leg, -1.0, is_biomech, is_enforcer, is_juggernaut, leg_r, palette)
	_build_leg(right_leg, 1.0, is_biomech, is_enforcer, is_juggernaut, leg_r, palette)


func _build_palette(is_biomech: bool, is_enforcer: bool, is_juggernaut: bool) -> Dictionary:
	var p: Dictionary = {}
	if is_biomech:
		accent_color = Color(1.0, 0.07, 0.05)
		var armor_tint := Color(0.08, 0.085, 0.095) if is_juggernaut else (Color(0.095, 0.10, 0.11) if is_enforcer else Color(0.10, 0.105, 0.115))
		var plate_tint := Color(0.15, 0.155, 0.17) if is_juggernaut else (Color(0.17, 0.18, 0.195) if is_enforcer else Color(0.16, 0.165, 0.18))
		p["primary"] = _mat(armor_tint, 0.62, 0.48, "gunmetal")          # dark weathered gunmetal carapace
		p["secondary"] = _mat(plate_tint, 0.72, 0.40, "gunmetal")        # beveled heavy armor plates
		p["armor"] = _mat(Color(0.13, 0.135, 0.15), 0.78, 0.36, "gunmetal")
		p["joint"] = _mat(Color(0.50, 0.53, 0.58), 0.94, 0.22, "gunmetal")  # brushed titanium endoskeleton
		p["cable"] = _mat(Color(0.045, 0.048, 0.055), 0.22, 0.64, "glove")  # dark braided hydraulic cables
		p["head"] = _mat(Color(0.46, 0.49, 0.54), 0.92, 0.24, "gunmetal")   # dark-chrome endoskeleton skull
		p["helmet"] = _mat(Color(0.11, 0.115, 0.13), 0.70, 0.42, "gunmetal")
		p["boot"] = _mat(Color(0.24, 0.26, 0.29), 0.86, 0.30, "gunmetal")
		p["trim"] = _mat(Color(0.32, 0.34, 0.37), 0.88, 0.28, "gunmetal")
		p["glow"] = _glow_mat(accent_color, 5.2)
		p["core_glow"] = _glow_mat(Color(1.0, 0.28, 0.06), 4.5)          # hot amber-crimson reactor core
	else:
		accent_color = Color(1.0, 0.62, 0.2)
		p["primary"] = _mat(Color(0.11, 0.125, 0.135), 0.02, 0.88, "fabric")  # dark charcoal tactical BDU
		p["secondary"] = _mat(Color(0.18, 0.22, 0.17), 0.08, 0.76, "fabric")  # olive-drab Kevlar plate carrier
		p["armor"] = _mat(Color(0.14, 0.155, 0.165), 0.28, 0.56, "polymer")   # hard ballistic pads & helmet plates
		p["joint"] = _mat(Color(0.065, 0.07, 0.075), 0.05, 0.82, "glove")     # tactical straps, gloves, pads
		p["cable"] = p["joint"]
		p["head"] = _mat(Color(0.52, 0.39, 0.31), 0.0, 0.72, "fabric")        # human lower face / jaw
		p["helmet"] = _mat(Color(0.13, 0.15, 0.155), 0.25, 0.58, "polymer")   # dark tactical gunmetal-olive helmet
		p["boot"] = _mat(Color(0.055, 0.052, 0.05), 0.06, 0.78, "glove")      # rugged combat boot leather/rubber
		p["trim"] = _mat(Color(0.24, 0.26, 0.28), 0.65, 0.38, "gunmetal")     # buckles, helmet rails, visor bezel
		p["glow"] = _glow_mat(Color(1.0, 0.72, 0.26), 2.8)                    # brand-matched warm amber visor
		p["core_glow"] = p["glow"]

	var seen := {}
	for k in ["primary", "secondary", "armor", "joint", "cable", "head", "helmet", "boot", "trim"]:
		var m: StandardMaterial3D = p[k]
		if not seen.has(m):
			seen[m] = true
			_flash_materials.append(m)
	return p


func _build_torso(parent: Node3D, is_woman: bool, is_biomech: bool, is_enforcer: bool,
		is_juggernaut: bool, chest_w: float, waist_w: float, p: Dictionary) -> void:
	var primary: StandardMaterial3D = p["primary"]
	var secondary: StandardMaterial3D = p["secondary"]
	var armor: StandardMaterial3D = p["armor"]
	var joint: StandardMaterial3D = p["joint"]
	var cable: StandardMaterial3D = p["cable"]
	var trim: StandardMaterial3D = p["trim"]
	var glow: StandardMaterial3D = p["glow"]
	var core_glow: StandardMaterial3D = p["core_glow"]

	# Core torso chassis (abdomen, chest, pelvis)
	_box(parent, Vector3(waist_w, 0.20, 0.22), Vector3(0, 0.11, 0), primary)
	_box(parent, Vector3(chest_w, 0.30, 0.25), Vector3(0, 0.36, 0), primary)
	_box(parent, Vector3(waist_w + 0.06, 0.12, 0.24), Vector3(0, -0.02, 0), secondary if not is_biomech else armor)

	if is_biomech:
		# --- BIOMECH ENDOSKELETON & ARMORED CARAPACE ---
		# Sculpted beveled pectoral armor plates framing the central reactor core.
		var plate_w: float = chest_w * 0.42
		_box_rot(parent, Vector3(plate_w, 0.22, 0.06), Vector3(-chest_w * 0.25, 0.37, -0.135),
			Vector3(0.08, 0.18, 0.04), secondary)
		_box_rot(parent, Vector3(plate_w, 0.22, 0.06), Vector3(chest_w * 0.25, 0.37, -0.135),
			Vector3(0.08, -0.18, -0.04), secondary)
		# Upper collar plate & dorsal armor spine.
		_box(parent, Vector3(chest_w * 0.78, 0.07, 0.27), Vector3(0, 0.50, 0.0), armor)
		_box(parent, Vector3(0.065, 0.38, 0.065), Vector3(0, 0.25, 0.135), joint)  # articulated titanium spine
		for s in 4:
			_box(parent, Vector3(0.11, 0.032, 0.045), Vector3(0, 0.12 + s * 0.09, 0.155), armor)
		# Exposed titanium endoskeleton ribs along the abdomen/flanks.
		for r in 3:
			var ry: float = 0.12 + r * 0.055
			_box_rot(parent, Vector3(0.11, 0.024, 0.035), Vector3(-waist_w * 0.36, ry, -0.11),
				Vector3(0.0, 0.25, -0.12), joint)
			_box_rot(parent, Vector3(0.11, 0.024, 0.035), Vector3(waist_w * 0.36, ry, -0.11),
				Vector3(0.0, -0.25, 0.12), joint)

		# Chest Core Vents: recessed glowing amber-crimson reactor behind horizontal dark slats.
		_box(parent, Vector3(0.15, 0.15, 0.045), Vector3(0, 0.36, -0.138), armor)
		_cyl(parent, 0.052, 0.052, 0.032, Vector3(0, 0.36, -0.152), core_glow, Vector3(PI * 0.5, 0, 0))
		for v in 3:
			_box(parent, Vector3(0.125, 0.015, 0.022), Vector3(0, 0.32 + v * 0.04, -0.168), trim)

		# Exposed dark hydraulic cables running from shoulders/collar to waist and dorsal spine.
		for side in [-1.0, 1.0]:
			_cyl(parent, 0.015, 0.015, 0.26, Vector3(side * (waist_w * 0.44), 0.20, -0.09),
				cable, Vector3(0.18, 0.0, side * 0.22))
			_cyl(parent, 0.014, 0.014, 0.28, Vector3(side * (chest_w * 0.36), 0.34, 0.135),
				cable, Vector3(-0.14, 0.0, -side * 0.16))
			# Abdominal hydraulic pistons.
			_cyl(parent, 0.013, 0.013, 0.18, Vector3(side * 0.075, 0.14, -0.115), joint)
			_cyl(parent, 0.020, 0.020, 0.09, Vector3(side * 0.075, 0.10, -0.115), armor)

		# --- TIER-SPECIFIC BIOMECH HARDWARE (unmistakable at a glance) ---
		if is_enforcer:
			# Armored neck gorget & twin chest cowl vents.
			_box_rot(parent, Vector3(chest_w * 0.72, 0.085, 0.05), Vector3(0, 0.525, -0.12),
				Vector3(-0.35, 0, 0), secondary)
			_box_rot(parent, Vector3(chest_w * 0.76, 0.09, 0.05), Vector3(0, 0.535, 0.12),
				Vector3(0.32, 0, 0), secondary)
			for side in [-1.0, 1.0]:
				_box(parent, Vector3(0.022, 0.09, 0.02), Vector3(side * 0.145, 0.36, -0.165), glow)
			# Compact dorsal Back-Reactor pack with glowing fuel cell & angled exhaust fins.
			_box(parent, Vector3(0.28, 0.28, 0.14), Vector3(0, 0.35, 0.19), secondary)
			_cyl(parent, 0.042, 0.042, 0.20, Vector3(0, 0.35, 0.255), core_glow)
			for side in [-1.0, 1.0]:
				_box_rot(parent, Vector3(0.05, 0.24, 0.08), Vector3(side * 0.15, 0.36, 0.21),
					Vector3(0, side * 0.3, side * 0.12), armor)
				_cyl(parent, 0.018, 0.018, 0.20, Vector3(side * 0.12, 0.46, 0.14),
					cable, Vector3(0.55, 0, side * 0.25))

		elif is_juggernaut:
			# Heavy ballistic siege gorget framing the helmet + twin auxiliary chest vents.
			_box_rot(parent, Vector3(chest_w * 0.88, 0.11, 0.06), Vector3(0, 0.54, -0.135),
				Vector3(-0.38, 0, 0), secondary)
			_box_rot(parent, Vector3(chest_w * 0.94, 0.13, 0.07), Vector3(0, 0.55, 0.135),
				Vector3(0.30, 0, 0), secondary)
			for side in [-1.0, 1.0]:
				_box_rot(parent, Vector3(0.06, 0.12, 0.24), Vector3(side * (chest_w * 0.44), 0.54, 0.0),
					Vector3(0, 0, side * 0.24), armor)
				_box(parent, Vector3(0.028, 0.11, 0.024), Vector3(side * 0.165, 0.36, -0.172), core_glow)
			# Massive twin-core dorsal Back-Reactor with twin vertical exhaust stacks & manifold hoses.
			_box(parent, Vector3(0.38, 0.36, 0.20), Vector3(0, 0.36, 0.22), secondary)
			_box(parent, Vector3(0.24, 0.22, 0.06), Vector3(0, 0.36, 0.32), armor)
			_cyl(parent, 0.065, 0.065, 0.04, Vector3(0, 0.36, 0.345), core_glow, Vector3(PI * 0.5, 0, 0))
			for g_bar in 3:
				_box(parent, Vector3(0.18, 0.018, 0.025), Vector3(0, 0.31 + g_bar * 0.05, 0.36), trim)
			for side in [-1.0, 1.0]:
				# Twin vertical exhaust/turbine stacks rising behind the shoulders.
				_cyl(parent, 0.052, 0.062, 0.36, Vector3(side * 0.16, 0.52, 0.22), armor,
					Vector3(-0.12, 0, -side * 0.10))
				_cyl(parent, 0.044, 0.044, 0.04, Vector3(side * 0.175, 0.69, 0.20), core_glow,
					Vector3(-0.12, 0, -side * 0.10))
				# Heavy curved hydraulic manifold conduits arching over the shoulders.
				_cyl(parent, 0.024, 0.024, 0.24, Vector3(side * 0.18, 0.53, 0.08),
					cable, Vector3(0.75, 0, side * 0.22))
				# Side reactor heat-sink fins.
				for fin in 3:
					_box(parent, Vector3(0.06, 0.022, 0.14), Vector3(side * 0.21, 0.26 + fin * 0.075, 0.23), trim)
	else:
		# --- HUMAN RESISTANCE: TACTICAL PLATE-CARRIER CHEST RIG ---
		# Front & back ballistic plate carrier with beveled upper bib.
		_box(parent, Vector3(chest_w * 0.80, 0.31, 0.065), Vector3(0, 0.33, -0.142), secondary)
		_box_rot(parent, Vector3(chest_w * 0.62, 0.10, 0.05), Vector3(0, 0.48, -0.128),
			Vector3(0.24, 0, 0), armor)
		_box(parent, Vector3(chest_w * 0.80, 0.32, 0.06), Vector3(0, 0.33, 0.142), secondary)
		# Padded shoulder straps connecting front and back plates.
		for side in [-1.0, 1.0]:
			_box(parent, Vector3(0.072, 0.045, 0.29), Vector3(side * (chest_w * 0.30), 0.515, 0.0), secondary)
			_box(parent, Vector3(0.048, 0.022, 0.05), Vector3(side * (chest_w * 0.30), 0.525, -0.115), trim)
		# Cummerbund side straps + tactical utility belt with buckle & hip pouches.
		_box(parent, Vector3(waist_w + 0.08, 0.065, 0.265), Vector3(0, 0.03, 0), joint)
		_box(parent, Vector3(0.07, 0.055, 0.03), Vector3(0, 0.03, -0.14), trim)  # belt buckle
		for side in [-1.0, 1.0]:
			_box(parent, Vector3(0.055, 0.095, 0.11), Vector3(side * (waist_w * 0.5 + 0.045), 0.04, 0.02), secondary)
		# 3 front rifle-mag pouches with retention flaps + upper admin pouch + amber chest IFF light.
		for i in 3:
			var px: float = -0.105 + i * 0.105
			_box(parent, Vector3(0.082, 0.105, 0.052), Vector3(px, 0.20, -0.182), primary)
			_box(parent, Vector3(0.086, 0.034, 0.058), Vector3(px, 0.242, -0.186), secondary)
			_box(parent, Vector3(0.022, 0.05, 0.015), Vector3(px, 0.215, -0.212), joint)
		_box(parent, Vector3(0.16, 0.075, 0.038), Vector3(0.03, 0.37, -0.18), primary)  # admin pouch
		_box(parent, Vector3(0.038, 0.022, 0.022), Vector3(-0.125, 0.425, -0.178), trim)
		_sphere(parent, 0.014, Vector3(-0.125, 0.425, -0.192), glow)  # warm amber chest lamp/IFF
		# Compact tactical back hydration/comm pack + whip antenna.
		_box(parent, Vector3(chest_w * 0.56, 0.26, 0.09), Vector3(0, 0.34, 0.195), primary)
		_box(parent, Vector3(chest_w * 0.48, 0.07, 0.03), Vector3(0, 0.42, 0.245), secondary)
		_cyl(parent, 0.005, 0.007, 0.22, Vector3(-chest_w * 0.26, 0.56, 0.175), trim, Vector3(-0.10, 0, 0.08))

	if is_woman:
		# Subtle cosmetic torso taper (strictly visual, zero hitbox change).
		_box(parent, Vector3(chest_w * 0.78, 0.09, 0.265), Vector3(0, 0.30, 0), primary)


func _build_head(parent: Node3D, is_woman: bool, is_biomech: bool, is_enforcer: bool,
		is_juggernaut: bool, p: Dictionary) -> void:
	var head_mat: StandardMaterial3D = p["head"]
	var helmet_mat: StandardMaterial3D = p["helmet"]
	var armor: StandardMaterial3D = p["armor"]
	var joint: StandardMaterial3D = p["joint"]
	var cable: StandardMaterial3D = p["cable"]
	var trim: StandardMaterial3D = p["trim"]
	var glow: StandardMaterial3D = p["glow"]
	var core_glow: StandardMaterial3D = p["core_glow"]

	var head_size := Vector3(0.20, 0.24, 0.22) if is_woman else Vector3(0.215, 0.25, 0.235)
	_capsule(parent, 0.048, 0.12, Vector3(0, 0.0, 0), joint)  # neck column
	_box(parent, head_size, Vector3(0, HEAD_CENTER_OFFSET, 0), head_mat)

	if is_biomech:
		# --- BIOMECH CRANIUM & GLOWING VISOR SLIT ---
		# Exposed neck hydraulic pistons & dark cables.
		for side in [-1.0, 1.0]:
			_cyl(parent, 0.011, 0.011, 0.11, Vector3(side * 0.055, 0.01, -0.025),
				joint, Vector3(0.12, 0, -side * 0.18))
			_cyl(parent, 0.010, 0.010, 0.11, Vector3(side * 0.062, 0.01, 0.035),
				cable, Vector3(-0.15, 0, side * 0.15))

		# Weathered gunmetal cranial helmet / brow cowl (height stays <= 1.80 m total).
		_box(parent, Vector3(head_size.x + 0.035, 0.095, head_size.z + 0.035),
			Vector3(0, HEAD_CENTER_OFFSET + 0.095, 0.012), helmet_mat)
		_box_rot(parent, Vector3(head_size.x + 0.04, 0.048, 0.075),
			Vector3(0, HEAD_CENTER_OFFSET + 0.068, -head_size.z * 0.45), Vector3(0.22, 0, 0), armor)
		# Armored cheek & mandible jaw guards.
		for side in [-1.0, 1.0]:
			_box_rot(parent, Vector3(0.055, 0.11, 0.14),
				Vector3(side * (head_size.x * 0.46), HEAD_CENTER_OFFSET - 0.025, -0.02),
				Vector3(0, side * 0.14, 0), helmet_mat)
		_box(parent, Vector3(head_size.x * 0.72, 0.052, 0.05),
			Vector3(0, HEAD_CENTER_OFFSET - 0.088, -head_size.z * 0.46), armor)
		# Recessed dark optic housing + sharp glowing crimson/amber visor slit.
		_box(parent, Vector3(head_size.x * 0.88, 0.052, 0.032),
			Vector3(0, HEAD_CENTER_OFFSET + 0.022, -head_size.z * 0.49), cable)
		_box(parent, Vector3(head_size.x * 0.78, 0.022, 0.024),
			Vector3(0, HEAD_CENTER_OFFSET + 0.022, -head_size.z * 0.525), glow)
		for side in [-1.0, 1.0]:
			_box_rot(parent, Vector3(0.055, 0.020, 0.022),
				Vector3(side * (head_size.x * 0.44), HEAD_CENTER_OFFSET + 0.026, -head_size.z * 0.44),
				Vector3(0, side * 0.55, side * 0.14), glow)
			_sphere(parent, 0.017, Vector3(side * 0.048, HEAD_CENTER_OFFSET + 0.022, -head_size.z * 0.535), core_glow)

		# Tier head accents (visual only, keeps head centre fixed at 1.62 m).
		if is_enforcer:
			_box(parent, Vector3(0.055, 0.035, head_size.z + 0.04),
				Vector3(0, HEAD_CENTER_OFFSET + 0.15, 0.015), armor)
			for side in [-1.0, 1.0]:
				_box_rot(parent, Vector3(0.022, 0.08, 0.07),
					Vector3(side * (head_size.x * 0.58), HEAD_CENTER_OFFSET + 0.05, 0.02),
					Vector3(-0.2, 0, side * 0.18), trim)
		elif is_juggernaut:
			# Heavy siege brow crest + twin angular sensor horns.
			_box(parent, Vector3(0.09, 0.045, head_size.z + 0.05),
				Vector3(0, HEAD_CENTER_OFFSET + 0.155, 0.01), armor)
			for side in [-1.0, 1.0]:
				_box_rot(parent, Vector3(0.034, 0.095, 0.11),
					Vector3(side * (head_size.x * 0.58), HEAD_CENTER_OFFSET + 0.08, -0.02),
					Vector3(-0.28, side * 0.15, side * 0.22), armor)
	else:
		# --- HUMAN RESISTANCE: TACTICAL HELMET WITH BEVELED 3-SEGMENT AMBER VISOR ---
		# Lower tactical balaclava / respirator guard.
		_box(parent, Vector3(head_size.x * 0.90, 0.095, 0.065),
			Vector3(0, HEAD_CENTER_OFFSET - 0.072, -head_size.z * 0.36), joint)
		# Sculpted tactical helmet dome + rear occipital shell + central ridge rail.
		_box(parent, Vector3(head_size.x + 0.055, 0.115, head_size.z + 0.055),
			Vector3(0, HEAD_CENTER_OFFSET + 0.092, 0.012), helmet_mat)
		_box(parent, Vector3(head_size.x * 0.78, 0.038, head_size.z * 0.86),
			Vector3(0, HEAD_CENTER_OFFSET + 0.152, 0.012), armor)
		_box(parent, Vector3(0.048, 0.026, head_size.z + 0.03),
			Vector3(0, HEAD_CENTER_OFFSET + 0.165, 0.012), trim)  # top NVG/rail ridge
		# Rear neck/occipital helmet guard + side ear-comm pods & ARC rails.
		_box(parent, Vector3(head_size.x + 0.03, 0.10, 0.055),
			Vector3(0, HEAD_CENTER_OFFSET + 0.015, head_size.z * 0.50), helmet_mat)
		for side in [-1.0, 1.0]:
			_box(parent, Vector3(0.035, 0.085, 0.11),
				Vector3(side * (head_size.x * 0.56), HEAD_CENTER_OFFSET + 0.02, 0.01), armor)
			_cyl(parent, 0.026, 0.026, 0.026,
				Vector3(side * (head_size.x * 0.62), HEAD_CENTER_OFFSET - 0.005, 0.01),
				trim, Vector3(0, 0, PI * 0.5))
		# Angled helmet brow hood framing the beveled 3-segment amber visor (brand icon!).
		_box_rot(parent, Vector3(head_size.x + 0.048, 0.042, 0.075),
			Vector3(0, HEAD_CENTER_OFFSET + 0.074, -head_size.z * 0.48), Vector3(0.24, 0, 0), armor)
		_box(parent, Vector3(head_size.x + 0.022, 0.068, 0.030),
			Vector3(0, HEAD_CENTER_OFFSET + 0.026, -head_size.z * 0.50), trim)  # dark visor bezel
		# 3-segment beveled amber visor: center bar + angled left/right beveled wings.
		_box(parent, Vector3(head_size.x * 0.52, 0.044, 0.024),
			Vector3(0, HEAD_CENTER_OFFSET + 0.026, -head_size.z * 0.535), glow)
		for side in [-1.0, 1.0]:
			_box_rot(parent, Vector3(head_size.x * 0.28, 0.040, 0.024),
				Vector3(side * (head_size.x * 0.39), HEAD_CENTER_OFFSET + 0.028, -head_size.z * 0.49),
				Vector3(0, side * 0.42, 0), glow)

	if is_woman:
		# Ponytail (Human) or armored braided cable-tail (Biomech).
		var tail_mat := _mat(Color(0.12, 0.08, 0.06), 0.0, 0.8, "fabric") if not is_biomech else cable
		if not is_biomech:
			_flash_materials.append(tail_mat)
		_capsule(parent, 0.032, 0.19, Vector3(0, HEAD_CENTER_OFFSET - 0.03, 0.155), tail_mat)


func _build_arm(arm: Node3D, side: float, is_biomech: bool, is_enforcer: bool,
		is_juggernaut: bool, limb_r: float, p: Dictionary) -> void:
	var primary: StandardMaterial3D = p["primary"]
	var secondary: StandardMaterial3D = p["secondary"]
	var armor: StandardMaterial3D = p["armor"]
	var joint: StandardMaterial3D = p["joint"]
	var cable: StandardMaterial3D = p["cable"]
	var boot: StandardMaterial3D = p["boot"]
	var trim: StandardMaterial3D = p["trim"]
	var glow: StandardMaterial3D = p["glow"]
	var core_glow: StandardMaterial3D = p["core_glow"]

	# --- Shoulder joint & articulated pauldrons ---
	_sphere(arm, limb_r * 1.25, Vector3.ZERO, joint)
	if is_biomech:
		# Base Biomech articulated angular pauldron + hydraulic shoulder strut.
		_box_rot(arm, Vector3(limb_r * 2.3, 0.065, limb_r * 2.4),
			Vector3(side * 0.03, 0.055, 0.0), Vector3(0, 0, -side * 0.22), secondary)
		_box_rot(arm, Vector3(0.045, 0.13, limb_r * 2.2),
			Vector3(side * (limb_r + 0.025), -0.02, 0.0), Vector3(0, 0, side * 0.14), armor)
		_cyl(arm, 0.012, 0.012, 0.18, Vector3(side * (limb_r * 0.9), -0.14, 0.03), cable)

		if is_enforcer:
			# Tiered dual-layer Enforcer pauldron with crimson chevron trim.
			_box_rot(arm, Vector3(limb_r * 2.8, 0.075, limb_r * 2.9),
				Vector3(side * 0.055, 0.085, 0.0), Vector3(0, 0, -side * 0.28), secondary)
			_box_rot(arm, Vector3(0.055, 0.16, limb_r * 2.6),
				Vector3(side * (limb_r + 0.055), -0.01, 0.0), Vector3(0, 0, side * 0.18), armor)
			_box_rot(arm, Vector3(0.018, 0.024, limb_r * 2.2),
				Vector3(side * (limb_r + 0.082), 0.02, 0.0), Vector3(0, 0, side * 0.18), glow)
		elif is_juggernaut:
			# Massive multi-tiered Juggernaut siege pauldron with ridge fin & heat vents.
			_box_rot(arm, Vector3(limb_r * 3.4, 0.095, limb_r * 3.5),
				Vector3(side * 0.075, 0.105, 0.0), Vector3(0, 0, -side * 0.30), secondary)
			_box_rot(arm, Vector3(0.075, 0.21, limb_r * 3.1),
				Vector3(side * (limb_r + 0.085), -0.02, 0.0), Vector3(0, 0, side * 0.20), armor)
			_box_rot(arm, Vector3(0.035, 0.08, limb_r * 2.9),
				Vector3(side * 0.04, 0.16, 0.0), Vector3(0, 0, -side * 0.20), trim)
			_box_rot(arm, Vector3(0.022, 0.032, limb_r * 2.4),
				Vector3(side * (limb_r + 0.122), 0.03, 0.0), Vector3(0, 0, side * 0.20), core_glow)
	else:
		# Human Resistance: articulated layered tactical shoulder pad + retention strap.
		_box_rot(arm, Vector3(limb_r * 2.1, 0.055, limb_r * 2.2),
			Vector3(side * 0.02, 0.045, 0.0), Vector3(0, 0, -side * 0.25), armor)
		_box_rot(arm, Vector3(0.036, 0.135, limb_r * 2.15),
			Vector3(side * (limb_r + 0.016), -0.045, 0.0), Vector3(0, 0, side * 0.10), secondary)
		_box(arm, Vector3(limb_r * 2.05, 0.024, limb_r * 2.05), Vector3(0, -0.115, 0), joint)

	# Upper arm
	_capsule(arm, limb_r, 0.30, Vector3(0, -0.15, 0), primary if not is_biomech else joint)
	if is_biomech:
		_box(arm, Vector3(limb_r * 1.9, 0.14, limb_r * 1.9), Vector3(side * 0.01, -0.15, 0), primary)

	# --- Forearm (elbow pivot) ---
	var fore := _pivot(arm, "forearm", Vector3(0, -0.29, 0))
	_sphere(fore, limb_r * 1.12, Vector3.ZERO, joint)
	if not is_biomech:
		# Hard-shell tactical elbow pad.
		_box(fore, Vector3(limb_r * 1.6, 0.075, 0.038), Vector3(0, 0.0, limb_r * 0.95), armor)
	_capsule(fore, limb_r * 0.90, 0.26, Vector3(0, -0.135, 0), primary if not is_biomech else joint)

	if is_biomech:
		# Armored forearm bracer + hydraulic linkage.
		var bracer_w: float = limb_r * (2.5 if is_juggernaut else (2.25 if is_enforcer else 2.05))
		_box(fore, Vector3(bracer_w, 0.16, limb_r * 2.15), Vector3(side * 0.01, -0.11, 0), secondary)
		_cyl(fore, 0.010, 0.010, 0.16, Vector3(-side * (limb_r * 0.75), -0.12, 0.02), cable)
	else:
		# Tactical forearm cuff/bracer.
		_box(fore, Vector3(limb_r * 1.95, 0.09, limb_r * 1.95), Vector3(0, -0.19, 0), armor)

	# --- Gloved weapon-holding hand (wrist cuff, palm, knuckle guard, curled fingers, thumb) ---
	var glove_mat := boot if not is_biomech else armor
	var knuckle_mat := trim if is_biomech else joint
	_cyl(fore, limb_r * 0.88, limb_r * 0.82, 0.045, Vector3(0, -0.255, 0), joint)  # wrist cuff
	_box(fore, Vector3(limb_r * 1.50, 0.078, limb_r * 1.65), Vector3(0, -0.295, 0), glove_mat)  # palm
	_box(fore, Vector3(limb_r * 1.58, 0.026, limb_r * 1.10), Vector3(0, -0.322, -0.02), knuckle_mat)  # knuckle guard
	_box_rot(fore, Vector3(limb_r * 1.38, 0.052, limb_r * 0.95),
		Vector3(0, -0.345, -0.028), Vector3(0.45, 0, 0), glove_mat)  # curled gripping fingers
	_box_rot(fore, Vector3(limb_r * 0.55, 0.048, limb_r * 0.65),
		Vector3(-side * (limb_r * 0.85), -0.305, -0.032), Vector3(0.35, 0, side * 0.45), glove_mat)  # thumb

	if side < 0.0:
		left_forearm = fore
	else:
		right_forearm = fore


## Only the visual child changes. The rig keeps its existing pose and hit regions.
func set_weapon_model(model_id: String) -> void:
	if model_id == _equipped_model or not WeaponModels.DEFAULT_MUZZLE_OFFSETS.has(model_id):
		return
	_equipped_model = model_id
	for child in rifle.get_children():
		rifle.remove_child(child)
		child.queue_free()
	var model := WeaponModels.build_weapon_model(model_id)
	var gloves := model.get_node_or_null("Gloves")
	if gloves:
		gloves.free()
	rifle.add_child(model)


func _build_rifle(parent: Node3D, is_biomech: bool, is_juggernaut: bool, p: Dictionary) -> void:
	var glow: StandardMaterial3D = p["glow"]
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


func _build_leg(leg: Node3D, side: float, is_biomech: bool, is_enforcer: bool,
		is_juggernaut: bool, leg_r: float, p: Dictionary) -> void:
	var primary: StandardMaterial3D = p["primary"]
	var secondary: StandardMaterial3D = p["secondary"]
	var armor: StandardMaterial3D = p["armor"]
	var joint: StandardMaterial3D = p["joint"]
	var cable: StandardMaterial3D = p["cable"]
	var boot: StandardMaterial3D = p["boot"]
	var trim: StandardMaterial3D = p["trim"]

	# --- Thigh ---
	_capsule(leg, leg_r, 0.46, Vector3(0, -0.23, 0), primary if not is_biomech else joint)
	if is_biomech:
		var thigh_w: float = leg_r * (2.35 if is_juggernaut else (2.15 if is_enforcer else 1.95))
		_box(leg, Vector3(thigh_w, 0.26, leg_r * 2.05), Vector3(side * 0.01, -0.22, -0.008), primary)
		_box_rot(leg, Vector3(0.045, 0.24, leg_r * 1.85),
			Vector3(side * (leg_r + 0.02), -0.21, 0), Vector3(0, 0, side * 0.08), secondary)
		_cyl(leg, 0.013, 0.013, 0.24, Vector3(side * (leg_r * 0.85), -0.24, 0.045), cable)
	else:
		# Human Resistance: thigh utility strap + drop-leg holster/pouch on right thigh.
		_box(leg, Vector3(leg_r * 2.08, 0.042, leg_r * 2.08), Vector3(0, -0.22, 0), joint)
		if side > 0.0:
			_box(leg, Vector3(0.052, 0.135, 0.095), Vector3(leg_r + 0.022, -0.23, -0.01), secondary)
		else:
			_box(leg, Vector3(0.040, 0.10, 0.08), Vector3(-(leg_r + 0.018), -0.23, 0.0), secondary)

	# --- Shin (knee pivot) ---
	var shin := _pivot(leg, "shin", Vector3(0, -0.46, 0))
	_sphere(shin, leg_r * 1.12, Vector3.ZERO, joint)
	if is_biomech:
		# Armored mechanical knee cap + rear hydraulic piston.
		_box_rot(shin, Vector3(leg_r * 1.85, 0.11, 0.055),
			Vector3(0, 0.005, -(leg_r + 0.016)), Vector3(-0.14, 0, 0), secondary)
		_cyl(shin, 0.014, 0.014, 0.22, Vector3(0, -0.10, leg_r * 0.88), joint, Vector3(0.12, 0, 0))
		if is_juggernaut:
			_cyl(shin, 0.015, 0.015, 0.24, Vector3(side * (leg_r * 0.95), -0.10, 0.02), trim)
	else:
		# Human Resistance: contoured hard-shell tactical knee pad + twin retention straps.
		_box_rot(shin, Vector3(leg_r * 1.75, 0.105, 0.048),
			Vector3(0, 0.005, -(leg_r + 0.012)), Vector3(-0.12, 0, 0), armor)
		_box(shin, Vector3(leg_r * 1.98, 0.022, leg_r * 1.98), Vector3(0, 0.042, 0), joint)
		_box(shin, Vector3(leg_r * 1.95, 0.022, leg_r * 1.95), Vector3(0, -0.042, 0), joint)

	# Lower leg shaft + armored shin greave (Biomech) / bloused trouser cuff (Human).
	_capsule(shin, leg_r * 0.86, 0.40, Vector3(0, -0.20, 0), primary if not is_biomech else joint)
	if is_biomech:
		var greave_w: float = leg_r * (2.35 if is_juggernaut else (2.15 if is_enforcer else 1.95))
		_box_rot(shin, Vector3(greave_w, 0.24, leg_r * 1.95),
			Vector3(0, -0.20, -0.018), Vector3(0.05, 0, 0), secondary)
		_box(shin, Vector3(leg_r * 0.9, 0.22, 0.032), Vector3(0, -0.20, -(leg_r + 0.022)), armor)
	else:
		_cyl(shin, leg_r * 0.96, leg_r * 0.90, 0.06, Vector3(0, -0.33, 0), primary)

	# --- Multi-part Combat Boot / Mechanical Sabaton (sole sits flush at y = 0.0) ---
	# Hip is at 0.95, knee is -0.46 (0.49 above floor), so boot sole bottom is at y = -0.49.
	_cyl(shin, leg_r * 0.88, leg_r * 0.94, 0.10, Vector3(0, -0.39, 0.0), boot)            # ankle shaft
	_box(shin, Vector3(0.118, 0.068, 0.225), Vector3(0, -0.436, -0.035), boot)            # boot upper/vamp
	_box_rot(shin, Vector3(0.112, 0.048, 0.095), Vector3(0, -0.442, -0.125),
		Vector3(0.24, 0, 0), armor if is_biomech else boot)                               # armored toe cap
	_box(shin, Vector3(0.124, 0.030, 0.252), Vector3(0, -0.475, -0.040),
		trim if is_biomech else joint)                                                    # lugged sole (bottom = -0.49)
	_box(shin, Vector3(0.116, 0.075, 0.055), Vector3(0, -0.435, 0.062),
		armor if is_biomech else joint)                                                   # heel counter

	if side < 0.0:
		left_shin = shin
	else:
		right_shin = shin


# =========================================================================
#  ANIMATION API
# =========================================================================

## Call every frame. move_speed is horizontal speed in m/s.
## Walk: legs swing opposite to arms, slight forward torso lean.
## Stunned (flashbang): arms thrown up to shield the eyes, head shakes, torso staggers.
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
		# Arms up shielding the face.
		_lerp_rot(left_arm, Vector3(2.5, -0.35, 0.25), blend)
		_lerp_rot(right_arm, Vector3(2.5, 0.35, -0.25), blend)
		_lerp_rot(left_forearm, Vector3(1.2, 0, 0), blend)
		_lerp_rot(right_forearm, Vector3(1.2, 0, 0), blend)
		# Wobbly knees.
		var wobble := sin(_stun_time * 7.0) * 0.15
		_lerp_rot(left_leg, Vector3(wobble, 0, 0), blend)
		_lerp_rot(right_leg, Vector3(-wobble, 0, 0), blend)
		_lerp_rot(left_shin, Vector3(-0.35, 0, 0), blend)
		_lerp_rot(right_shin, Vector3(-0.35, 0, 0), blend)
		if rifle:
			rifle.position = rifle.position.lerp(RIFLE_BASE, blend)
			rifle.rotation = rifle.rotation.lerp(Vector3.ZERO, blend)
		_sync_glb_combat_pose(Vector3(-0.10, 0.0, sin(_stun_time * 5.0) * 0.10), 0.0, blend)
		return

	_stun_time = 0.0
	# Visual-only hitstop: hold the freshly snapped flinch pose for a few frames.
	# Only this rig's pose easing pauses; movement, AI and networking keep ticking.
	if _hitstop_timer > 0.0:
		return

	if _telegraph_timer > 0.0:
		_apply_entry_telegraph_pose(blend)
		return

	# --- Walk cycle (Juggernaut: slower, longer, heavier stride) ---
	var cadence: float = 0.72 if _heavy_gait else 1.0
	var stride: float = 0.78 if _heavy_gait else 0.6
	var knee_amt: float = 0.9 if _heavy_gait else 0.7
	_walk_phase += delta * (2.0 + move_speed * 2.2) * cadence * (1.0 if moving > 0.05 else 0.0)
	var swing := sin(_walk_phase) * stride * moving
	var knee_l := maxf(0.0, -cos(_walk_phase)) * knee_amt * moving
	var knee_r := maxf(0.0, cos(_walk_phase)) * knee_amt * moving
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

	_lerp_rot(left_leg, Vector3(swing, 0, 0), blend)
	_lerp_rot(right_leg, Vector3(-swing, 0, 0), blend)
	_lerp_rot(left_shin, Vector3(-knee_l - 0.12 * windup, 0, 0), blend)
	_lerp_rot(right_shin, Vector3(-knee_r - 0.12 * windup, 0, 0), blend)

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

	# Arms stay on the rifle; they rise to the eye line while aiming and dip after a burst.
	var arm_bob := sin(_walk_phase * 2.0) * 0.05 * moving * walk_scale
	var arm_raise: float = 0.32 * aim - 0.28 * recover
	_lerp_rot(left_arm, Vector3(ARM_READY_PITCH + arm_bob + arm_raise, -0.45 + 0.12 * aim, 0.0), blend)
	_lerp_rot(right_arm, Vector3(ARM_READY_PITCH - arm_bob + arm_raise, 0.3 - 0.08 * aim, 0.0), blend)
	_lerp_rot(left_forearm, Vector3(FOREARM_READY_PITCH + 0.25 - 0.1 * aim, 0, 0), blend)
	_lerp_rot(right_forearm, Vector3(FOREARM_READY_PITCH - 0.1 * aim, 0, 0), blend)
	if rifle:
		var rifle_target: Vector3 = RIFLE_BASE + Vector3(0.0, 0.1 * aim - 0.07 * recover, 0.06 * aim + 0.05 * _recoil)
		rifle.position = rifle.position.lerp(rifle_target, blend)
		rifle.rotation = rifle.rotation.lerp(Vector3(-0.25 * recover + 0.12 * _recoil, 0, 0), blend)
	# Feet stay planted: lower the body a touch on each stride (and crouch into a wind-up).
	if torso:
		torso.position.y = lerpf(torso.position.y, HIP_HEIGHT - bob - 0.035 * windup, blend)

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


func _apply_entry_telegraph_pose(blend: float) -> void:
	var p: float = 1.0 - _telegraph_timer / _telegraph_duration
	var crouch: float = 1.0 - smoothstep(0.35, 0.85, p)
	var roar: float = smoothstep(0.6, 0.9, p) * (1.0 - smoothstep(0.95, 1.0, p))
	_lerp_rot(torso, Vector3(-0.45 * crouch + 0.15 * roar, 0, 0), blend)
	_lerp_rot(head_pivot, Vector3(-0.2 * crouch + 0.35 * roar, 0, 0), blend)
	_lerp_rot(left_leg, Vector3(0.55 * crouch, 0, -0.08 * crouch), blend)
	_lerp_rot(right_leg, Vector3(0.55 * crouch, 0, 0.08 * crouch), blend)
	_lerp_rot(left_shin, Vector3(-1.0 * crouch, 0, 0), blend)
	_lerp_rot(right_shin, Vector3(-1.0 * crouch, 0, 0), blend)
	_lerp_rot(left_arm, Vector3(lerpf(ARM_READY_PITCH, 0.4, crouch), -0.45, -0.9 * roar), blend)
	_lerp_rot(right_arm, Vector3(lerpf(ARM_READY_PITCH, 0.4, crouch), 0.3, 0.9 * roar), blend)
	if torso:
		torso.position.y = lerpf(torso.position.y, HIP_HEIGHT - 0.22 * crouch, blend)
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
		_muzzle_charge.position = to_local(rifle.to_global(RIFLE_MUZZLE_LOCAL))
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
		head_pivot.rotation.x -= 0.35  # little head snap; update_locomotion eases it back
		if _mixamo_pivot != null:
			_mixamo_pivot.rotation.x -= 0.14


## Generic tint flash (used for flashbang blue-white pulse).
func flash_color(color: Color, duration: float) -> void:
	_flash_color = color
	_flash_duration = maxf(duration, 0.01)
	_flash_timer = _flash_duration


## Tilts the whole rig backwards to the floor with limbs going limp.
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
	if _mixamo_anim != null and _mixamo_anim.has_animation("Death"):
		_mixamo_anim.play("Death")
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	_death_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_death_tween.tween_property(self, "rotation:x", PI * 0.5, 0.7)
	_death_tween.tween_property(self, "position:y", 0.12, 0.7)
	_death_tween.tween_property(self, "rotation:z", 0.25, 0.7)
	if left_arm:
		_death_tween.tween_property(left_arm, "rotation", Vector3(0.3, 0, -0.9), 0.5)
		_death_tween.tween_property(right_arm, "rotation", Vector3(0.2, 0, 1.0), 0.5)
		_death_tween.tween_property(head_pivot, "rotation", Vector3(-0.5, 0.4, 0), 0.6)
		_death_tween.tween_property(left_shin, "rotation", Vector3(-0.6, 0, 0), 0.5)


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
	left_arm.rotation = Vector3(ARM_READY_PITCH, -0.45, 0)
	right_arm.rotation = Vector3(ARM_READY_PITCH, 0.3, 0)
	left_forearm.rotation = Vector3(FOREARM_READY_PITCH + 0.25, 0, 0)
	right_forearm.rotation = Vector3(FOREARM_READY_PITCH, 0, 0)
	left_leg.rotation = Vector3.ZERO
	right_leg.rotation = Vector3.ZERO
	left_shin.rotation = Vector3.ZERO
	right_shin.rotation = Vector3.ZERO
	rifle.position = RIFLE_BASE
	rifle.rotation = Vector3.ZERO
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


func _capsule(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(height, radius * 2.0)
	m.radial_segments = 12
	m.rings = 4
	return _add_mesh(parent, m, pos, mat)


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
