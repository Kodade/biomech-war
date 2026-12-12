class_name CharacterRig
extends Node3D
## Articulated, fully procedural third-person character rig for BioMech War (Milestone 3B).
##
## Builds a stylized humanoid out of simple primitive meshes (boxes, capsules, spheres)
## arranged on a tree of pivot nodes so each limb can be animated in code:
##
##   CharacterRig (this node, origin = feet on the floor, facing -Z)
##   ├── torso        (waist pivot)  ── chest, vest / plating, power core
##   │   ├── head_pivot  (neck pivot) ── head, helmet / skull, visor / eyes
##   │   ├── left_arm    (shoulder)   ── upper arm ── left_forearm (elbow)
##   │   ├── right_arm   (shoulder)   ── upper arm ── right_forearm (elbow)
##   │   └── rifle prop  (held in front of the chest)
##   ├── left_leg     (hip pivot)    ── thigh ── left_shin (knee) ── boot
##   └── right_leg    (hip pivot)    ── thigh ── right_shin (knee) ── boot
##
## FAIR PvP INVARIANT: this rig is VISUAL ONLY. It never creates or edits collision
## shapes. Man / Woman and skin choices change silhouettes and materials, never the
## CapsuleShape3D body collider or head SphereShape3D owned by the player/bot.
##
## Optional Mixamo upgrade path: drop a rigged model at
##   res://assets/models/characters/<gender>_<skin>.glb
## (e.g. "man_biomech_infiltrator.glb") and setup() will use it instead of the
## procedural body. See assets/models/characters/README.md.

const MIXAMO_PATH := "res://assets/models/characters/%s_%s.glb"

## Total standing height is identical for every gender/skin (matches the 1.8 m capsule).
const HIP_HEIGHT: float = 0.95
const NECK_HEIGHT: float = 0.55       # neck pivot above the waist pivot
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

var gender: String = "Man"
var skin: String = "Human Resistance"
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

# Procedural body root (hidden when a Mixamo .glb replaces it)
var _body_root: Node3D
var _mixamo_model: Node3D
var _mixamo_anim: AnimationPlayer

# Base arm pose: holding the rifle at the ready in front of the chest.
const ARM_READY_PITCH: float = 1.05
const FOREARM_READY_PITCH: float = 0.55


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
	# Gentle pulse on the crimson eyes / power core / amber visor.
	var pulse := 1.0 + 0.18 * sin(_anim_time * 3.2)
	for g in _glow_materials:
		g.emission_energy_multiplier = g.get_meta("base_energy", 3.0) * pulse


# =========================================================================
#  SETUP
# =========================================================================

## Builds (or rebuilds) the rig for the given cosmetic choices.
## gender: "Man" or "Woman". skin: "Human Resistance" or "Biomech Infiltrator".
## Safe to call repeatedly (the start menu preview re-calls it on every toggle).
func setup(p_gender: String, p_skin: String) -> void:
	gender = p_gender if p_gender in ["Man", "Woman"] else "Man"
	skin = p_skin if p_skin in ["Human Resistance", "Biomech Infiltrator"] else "Human Resistance"
	_clear()

	_body_root = Node3D.new()
	_body_root.name = "ProceduralBody"
	add_child(_body_root)
	_build_procedural_body()

	# Optional Mixamo .glb hook: use the real model when it exists, keep the
	# procedural pivots around (hidden) so the animation API keeps working.
	var path := MIXAMO_PATH % [gender.to_lower(), skin.to_lower().replace(" ", "_")]
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			_mixamo_model = packed.instantiate() as Node3D
			if _mixamo_model != null:
				_mixamo_model.name = "MixamoModel"
				add_child(_mixamo_model)
				_body_root.visible = false
				_mixamo_anim = _find_animation_player(_mixamo_model)

	reset_pose()


func _clear() -> void:
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_flash_materials.clear()
	_glow_materials.clear()
	_mixamo_model = null
	_mixamo_anim = null
	_flash_timer = 0.0


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _build_procedural_body() -> void:
	var is_woman := gender == "Woman"
	var is_biomech := skin == "Biomech Infiltrator"

	# --- Cosmetic silhouette proportions (NEVER touch collision) ---
	var shoulder_half: float = 0.21 if is_woman else 0.245
	var chest_w: float = 0.40 if is_woman else 0.47
	var waist_w: float = 0.29 if is_woman else 0.36
	var hip_half: float = 0.115 if is_woman else 0.11
	var limb_r: float = 0.055 if is_woman else 0.065
	var leg_r: float = 0.07 if is_woman else 0.078

	# --- Skin palettes ---
	var primary: StandardMaterial3D    # jacket / synthetic plating
	var secondary: StandardMaterial3D  # vest plate / armour panels
	var joint: StandardMaterial3D      # knees, elbows, neck
	var head_mat: StandardMaterial3D   # face / skull
	var helmet_mat: StandardMaterial3D # helmet / cranial plate
	var boot_mat: StandardMaterial3D
	var glow: StandardMaterial3D       # visor or eyes

	if is_biomech:
		accent_color = Color(1.0, 0.07, 0.05)
		primary = _mat(Color(0.09, 0.09, 0.1), 0.45, 0.6)      # dark synthetic skin
		secondary = _mat(Color(0.16, 0.15, 0.16), 0.55, 0.5)   # battle-damaged plating
		joint = _mat(Color(0.78, 0.8, 0.84), 1.0, 0.16)        # brushed titanium/chrome
		head_mat = _mat(Color(0.7, 0.72, 0.76), 1.0, 0.2)      # chrome skull
		helmet_mat = _mat(Color(0.12, 0.12, 0.13), 0.5, 0.55)
		boot_mat = _mat(Color(0.55, 0.57, 0.6), 1.0, 0.25)
		glow = _glow_mat(accent_color, 5.0)
	else:
		accent_color = Color(1.0, 0.62, 0.2)
		primary = _mat(Color(0.11, 0.12, 0.12), 0.0, 0.92)     # matte tactical jacket
		secondary = _mat(Color(0.2, 0.23, 0.18), 0.05, 0.78)   # olive Kevlar vest
		joint = _mat(Color(0.07, 0.07, 0.08), 0.0, 0.85)       # knee/elbow pads
		head_mat = _mat(Color(0.56, 0.41, 0.32), 0.0, 0.7)     # face
		helmet_mat = _mat(Color(0.15, 0.17, 0.15), 0.1, 0.7)
		boot_mat = _mat(Color(0.06, 0.05, 0.05), 0.0, 0.8)
		glow = _glow_mat(accent_color, 2.2)
	for m in [primary, secondary, joint, head_mat, helmet_mat, boot_mat]:
		_flash_materials.append(m)

	# ---------------- TORSO (waist pivot) ----------------
	torso = _pivot(_body_root, "torso", Vector3(0, HIP_HEIGHT, 0))
	_box(torso, Vector3(waist_w, 0.2, 0.22), Vector3(0, 0.1, 0), primary)             # abdomen
	_box(torso, Vector3(chest_w, 0.3, 0.25), Vector3(0, 0.36, 0), primary)            # chest
	_box(torso, Vector3(waist_w + 0.06, 0.12, 0.24), Vector3(0, -0.02, 0), secondary) # belt / pelvis
	if is_biomech:
		# Torn synthetic plating with chrome endoskeleton ribs showing through.
		_box(torso, Vector3(chest_w * 0.7, 0.24, 0.05), Vector3(-0.03, 0.37, -0.13), secondary)
		for i in 3:
			_box(torso, Vector3(0.12, 0.025, 0.03), Vector3(0.12, 0.2 + i * 0.05, -0.12), joint)
		_box(torso, Vector3(0.05, 0.22, 0.05), Vector3(0, 0.16, 0.12), joint)  # spine column
		# Glowing crimson chest power core.
		var core_mat := _glow_mat(accent_color, 4.0)
		_sphere(torso, 0.05, Vector3(0, 0.38, -0.155), core_mat)
		_box(torso, Vector3(0.13, 0.13, 0.02), Vector3(0, 0.38, -0.14), joint)
	else:
		# Kevlar vest front/back plates + pouches + amber chest light.
		_box(torso, Vector3(chest_w * 0.82, 0.32, 0.06), Vector3(0, 0.33, -0.14), secondary)
		_box(torso, Vector3(chest_w * 0.82, 0.32, 0.05), Vector3(0, 0.33, 0.14), secondary)
		for i in 3:
			_box(torso, Vector3(0.08, 0.09, 0.05), Vector3(-0.1 + i * 0.1, 0.17, -0.18), primary)
		_sphere(torso, 0.018, Vector3(-0.12, 0.45, -0.18), glow)
	if is_woman:
		# Slightly narrower, tapered upper chest silhouette (cosmetic only).
		_box(torso, Vector3(chest_w * 0.8, 0.1, 0.27), Vector3(0, 0.3, 0), primary)

	# ---------------- HEAD (neck pivot) ----------------
	head_pivot = _pivot(torso, "head_pivot", Vector3(0, NECK_HEIGHT, 0))
	_capsule(head_pivot, 0.05, 0.12, Vector3(0, 0.0, 0), joint)                       # neck
	var head_size := Vector3(0.2, 0.25, 0.23) if is_woman else Vector3(0.22, 0.26, 0.24)
	_box(head_pivot, head_size, Vector3(0, HEAD_CENTER_OFFSET, 0), head_mat)
	if is_biomech:
		# Half-stripped cranial plate + glowing crimson Terminator eyes.
		_box(head_pivot, Vector3(head_size.x + 0.02, 0.1, head_size.z + 0.02),
			Vector3(0.02, HEAD_CENTER_OFFSET + 0.1, 0.01), helmet_mat)
		_box(head_pivot, Vector3(0.08, 0.12, 0.02), Vector3(-0.07, HEAD_CENTER_OFFSET - 0.02, -0.12), helmet_mat)
		_box(head_pivot, Vector3(0.16, 0.025, 0.02), Vector3(0, HEAD_CENTER_OFFSET - 0.08, -0.12), joint) # jaw
		_sphere(head_pivot, 0.024, Vector3(-0.05, HEAD_CENTER_OFFSET + 0.02, -0.125), glow)
		_sphere(head_pivot, 0.024, Vector3(0.05, HEAD_CENTER_OFFSET + 0.02, -0.125), glow)
	else:
		# Tactical helmet + warm amber visor strip.
		_box(head_pivot, Vector3(head_size.x + 0.05, 0.12, head_size.z + 0.05),
			Vector3(0, HEAD_CENTER_OFFSET + 0.1, 0.01), helmet_mat)
		_box(head_pivot, Vector3(head_size.x + 0.02, 0.06, 0.03),
			Vector3(0, HEAD_CENTER_OFFSET + 0.03, -0.125), glow)
	if is_woman:
		# Ponytail / cable bundle at the back of the head.
		var tail_mat := _mat(Color(0.12, 0.08, 0.06), 0.0, 0.8) if not is_biomech else joint
		if not is_biomech:
			_flash_materials.append(tail_mat)
		_capsule(head_pivot, 0.035, 0.2, Vector3(0, HEAD_CENTER_OFFSET - 0.02, 0.15), tail_mat)

	# ---------------- ARMS (shoulder + elbow pivots) ----------------
	var arm_y := NECK_HEIGHT - 0.07
	left_arm = _pivot(torso, "left_arm", Vector3(-shoulder_half, arm_y, 0))
	right_arm = _pivot(torso, "right_arm", Vector3(shoulder_half, arm_y, 0))
	for arm in [left_arm, right_arm]:
		var a := arm as Node3D
		_sphere(a, limb_r * 1.35, Vector3.ZERO, secondary if not is_biomech else joint)  # shoulder
		_capsule(a, limb_r, 0.3, Vector3(0, -0.15, 0), primary)                          # upper arm
		var fore := _pivot(a, "forearm", Vector3(0, -0.29, 0))
		_sphere(fore, limb_r * 1.1, Vector3.ZERO, joint)                                 # elbow
		_capsule(fore, limb_r * 0.92, 0.27, Vector3(0, -0.14, 0), primary if not is_biomech else joint)
		_box(fore, Vector3(limb_r * 1.6, 0.08, limb_r * 1.8), Vector3(0, -0.3, 0), boot_mat)  # hand/glove
		if is_biomech:
			# Synthetic sleeve plate partially covering the chrome forearm.
			_box(fore, Vector3(limb_r * 2.1, 0.12, limb_r * 2.1), Vector3(0, -0.08, 0), secondary)
		if a == left_arm:
			left_forearm = fore
		else:
			right_forearm = fore

	# ---------------- RIFLE PROP (held in front of chest) ----------------
	rifle = _pivot(torso, "rifle", Vector3(0.04, 0.27, -0.36))
	var gun_mat := _mat(Color(0.13, 0.14, 0.15), 0.6, 0.4)
	var gun_accent := _mat(Color(0.25, 0.26, 0.24), 0.3, 0.6)
	_flash_materials.append(gun_mat)
	_flash_materials.append(gun_accent)
	_box(rifle, Vector3(0.06, 0.09, 0.42), Vector3(0, 0, -0.05), gun_mat)        # receiver
	_box(rifle, Vector3(0.025, 0.025, 0.24), Vector3(0, 0.01, -0.37), gun_mat)   # barrel
	_box(rifle, Vector3(0.05, 0.08, 0.16), Vector3(0, -0.01, 0.22), gun_accent)  # stock
	_box(rifle, Vector3(0.035, 0.12, 0.05), Vector3(0, -0.09, -0.08), gun_mat)   # magazine
	_box(rifle, Vector3(0.03, 0.04, 0.1), Vector3(0, 0.065, -0.02), gun_accent)  # optic
	_sphere(rifle, 0.008, Vector3(0, 0.065, -0.075), glow)                       # optic glint

	# ---------------- LEGS (hip + knee pivots) ----------------
	left_leg = _pivot(_body_root, "left_leg", Vector3(-hip_half, HIP_HEIGHT, 0))
	right_leg = _pivot(_body_root, "right_leg", Vector3(hip_half, HIP_HEIGHT, 0))
	for leg in [left_leg, right_leg]:
		var l := leg as Node3D
		_capsule(l, leg_r, 0.46, Vector3(0, -0.23, 0), primary)                 # thigh
		var shin := _pivot(l, "shin", Vector3(0, -0.46, 0))
		_sphere(shin, leg_r * 1.15, Vector3.ZERO, joint)                         # knee
		_capsule(shin, leg_r * 0.88, 0.42, Vector3(0, -0.21, 0), primary if not is_biomech else joint)
		_box(shin, Vector3(0.11, 0.08, 0.24), Vector3(0, -0.45, -0.04), boot_mat)  # boot (sole at y~0)
		if is_biomech:
			_box(shin, Vector3(leg_r * 2.0, 0.18, leg_r * 2.1), Vector3(0, -0.18, -0.01), secondary)
		if l == left_leg:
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
		return

	_stun_time = 0.0
	_walk_phase += delta * (2.0 + move_speed * 2.2) * (1.0 if moving > 0.05 else 0.0)
	var swing := sin(_walk_phase) * 0.6 * moving
	var knee_l := maxf(0.0, -cos(_walk_phase)) * 0.7 * moving
	var knee_r := maxf(0.0, cos(_walk_phase)) * 0.7 * moving
	var breathe := sin(_anim_time * 1.6) * 0.02  # idle breathing

	_lerp_rot(left_leg, Vector3(swing, 0, 0), blend)
	_lerp_rot(right_leg, Vector3(-swing, 0, 0), blend)
	_lerp_rot(left_shin, Vector3(-knee_l, 0, 0), blend)
	_lerp_rot(right_shin, Vector3(-knee_r, 0, 0), blend)
	_lerp_rot(torso, Vector3(-0.1 * moving + breathe, sin(_walk_phase) * 0.06 * moving, 0), blend)
	_lerp_rot(head_pivot, Vector3(0.08 * moving, 0, 0), blend)
	# Arms stay on the rifle but bob slightly with the stride.
	var arm_bob := sin(_walk_phase * 2.0) * 0.05 * moving
	_lerp_rot(left_arm, Vector3(ARM_READY_PITCH + arm_bob, -0.45, 0.0), blend)
	_lerp_rot(right_arm, Vector3(ARM_READY_PITCH - arm_bob, 0.3, 0.0), blend)
	_lerp_rot(left_forearm, Vector3(FOREARM_READY_PITCH + 0.25, 0, 0), blend)
	_lerp_rot(right_forearm, Vector3(FOREARM_READY_PITCH, 0, 0), blend)
	# Feet stay planted: lower the body a touch on each stride.
	if torso:
		torso.position.y = lerpf(torso.position.y, HIP_HEIGHT - absf(sin(_walk_phase)) * 0.03 * moving, blend)


## Brief emissive flash on hit: red for headshots, orange for body shots.
## Only plating/jacket materials flash; eye/visor/core glow is untouched.
func flash_damage(is_headshot: bool) -> void:
	flash_color(Color(1.0, 0.12, 0.1) if is_headshot else Color(1.0, 0.6, 0.2), 0.12)
	if head_pivot and is_headshot and not _is_dead:
		head_pivot.rotation.x -= 0.35  # little head snap; update_locomotion eases it back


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
	rotation = Vector3.ZERO
	position = Vector3.ZERO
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


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add_mesh(parent, m, pos, mat)


func _capsule(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(height, radius * 2.0)
	m.radial_segments = 12
	m.rings = 4
	return _add_mesh(parent, m, pos, mat)


func _sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _add_mesh(parent, m, pos, mat)


func _mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.set_meta("base_energy", energy)
	_glow_materials.append(m)
	return m
