extends RefCounted
## One local presentation per equip. WeaponManager retains the shot transform.
signal contact(cue: String)

const VaultLight := preload("res://scripts/realism/vault_light.gd")
const Pair := preload("res://scripts/realism/rifle_pair.gd")
const MOTION_PATH := "res://scripts/realism/rifle_motion.gd"

var pair: Pair
var motion: RefCounted
var glass := ShaderMaterial.new()
# Equip can run during input handling, outside a safe physics query.
# Assume the wall is at capsule distance until the first physics probe.
var clearance := .4
var _distance_scale := (.4 - .08) / 1.08
var _elapsed := 0.0
var reload_duration := 1.9
var _empty := false
var _press := 0.0


static func eligible(model: String, actor: CharacterBody3D) -> bool:
	if model != "ar15" or not VaultLight.enabled():
		return false
	if not actor or not actor.has_method("realism_carry") or not actor.is_local_authority():
		return false
	if not Pair.ARM_PATHS.has(GameConfig.character_skin) or not ResourceLoader.exists(MOTION_PATH):
		return false
	return true


static func create(model: String, actor: CharacterBody3D, assets: Pair.Assets):
	if not assets or not eligible(model, actor):
		return null
	# The inventory caches resources at deployment. A changed cosmetic needs
	# fresh sleeves on re-equip, never a live skeleton from another operator.
	if assets.skin != GameConfig.character_skin:
		assets.skin = GameConfig.character_skin
		assets.sleeves = Pair._scene(Pair.ARM_PATHS[assets.skin])
	var imported := Pair.create(assets) as Pair
	if not imported:
		return null
	var runtime := new()
	runtime.pair = imported
	return runtime


# The AnimationTree needs its AnimationPlayer in the scene before sampling.
func ready() -> void:
	contact.connect(Callable(AudioManager, "play_rifle_contact"))
	motion = load(MOTION_PATH).new(pair)
	reset()
	glass.shader = preload("res://scripts/realism/reflex.gdshader")
	pair.rifle.get_node("Lens").material_override = glass
	set_aim(false)


# The slot key can arrive after present() on this frame. Scale about the
# camera now, without advancing carry, changing the shot source or querying space.
func equip_pose(manager: Node3D) -> void:
	var pose := manager.transform.scaled(Vector3.ONE * _distance_scale)
	manager._viewmodel_root.transform = manager.transform.affine_inverse() * pose
	pair.fit_sleeves(pose * pair.transform)


func set_aim(aiming: bool) -> void:
	var comfort = ProfileManager.comfort
	glass.set_shader_parameter("tint", comfort.COLORS[comfort.reticle])
	glass.set_shader_parameter("radius", 3.0 if comfort.bold else 1.8)
	glass.set_shader_parameter("aiming", aiming)


# Only an accepted AR round starts a press. Held input alone can be dry,
# blocked by spawn protection or still waiting for the firing cooldown.
func accepted_shot() -> void:
	_press = 1.0
	motion.press_trigger(_press)


func reset() -> void:
	_press = 0.0
	_elapsed = 0.0
	motion.sample(0.0, false)


# Cross every contact even on a long frame, including the completion frame.
func reload_at(seconds: float, empty: bool) -> void:
	_press = 0.0
	if _elapsed == 0:
		_empty = empty
	for cue in motion.CONTACTS:
		var when: float = motion.CONTACTS[cue]
		if _elapsed < when and seconds >= when and (_empty or cue != "bolt"):
			contact.emit(cue)
	_elapsed = seconds
	motion.sample(seconds, _empty)


func probe(camera: Camera3D, actor: CharacterBody3D) -> void:
	var eye := camera.global_position
	var ray := PhysicsRayQueryParameters3D.create(eye, eye, 1, [actor.get_rid()])
	var space := camera.get_world_3d().direct_space_state
	var muzzle: Vector3 = pair.rifle.get_node("Muzzle").global_position
	# The hip barrel can cross a doorway edge before the center ray does.
	clearance = 2.0
	for direction in [-camera.global_basis.z, eye.direction_to(muzzle)]:
		ray.to = eye + direction * 1.5
		var hit := space.intersect_ray(ray)
		if hit:
			clearance = minf(clearance, eye.distance_to(hit.position))
	# A thin jamb can end before the diagonal ray reaches the hip barrel.
	# Trace both sides of the 48 mm fore-end parallel to the sight line.
	# Undo the previous pullback so the probe stays put as the rifle retracts.
	var barrel := camera.to_local(muzzle) / _distance_scale
	# The bottom rail sits 35 mm below the bore and can catch low cover.
	for offset: Vector3 in [Vector3(-.035, 0, 0), Vector3(.035, 0, 0), Vector3(0, -.035, 0)]:
		ray.from = camera.to_global(Vector3(barrel.x, barrel.y, 0) + offset)
		ray.to = ray.from - camera.global_basis.z * minf(1.5, clearance)
		var hit := space.intersect_ray(ray)
		if hit:
			clearance = minf(clearance, ray.from.distance_to(hit.position))


# Slot-specific eye relief and reload framing stay on the visual side.
func framing_offset(_manager: Node3D) -> Vector3:
	return Vector3.ZERO


func present(manager: Node3D, delta: float, ads: bool) -> void:
	# Once released, a blocked re-press cannot freeze a half-bent finger.
	if _press > 0 and (_press < 1 or not Input.is_action_pressed("fire")
			or manager.weapons[manager.current_slot].mag == 0):
		_press = move_toward(_press, 0, delta / .10)
		motion.press_trigger(smoothstep(0, 1, _press))
	var actor: CharacterBody3D = manager.owner_player
	var shake := GameConfig.get_camera_shake_scale()
	var carry: Vector3 = actor.realism_carry(delta, ads)
	var angle: Vector3 = manager._recoil_rot.limit_length(.04 if ads else .085) * shake
	if not ads:
		angle += manager._view_lag * shake
	var offset: Vector3 = manager._base_pos + framing_offset(manager) + carry + manager._recoil_offset.limit_length(.024) * shake
	# Holding aim keeps the camera narrow through reload. Move the entire
	# assembly together so neither wrist nor the world camera needs correction.
	var narrow := 1.0 - smoothstep(56.0, 78.0, manager.camera.fov)
	var phase := _elapsed / reload_duration
	var lift := smoothstep(0, .32/1.9, phase) - smoothstep(1.58/1.9, 1, phase)
	var framing := narrow * lift
	offset += Vector3(.035, .055, -.14) * framing
	# Scale about the eye to pull the muzzle in without changing the sight line.
	var reach := 1.08 + .14 * framing
	var target := clampf((clearance - .08) / reach, .18, 1.0)
	_distance_scale = lerpf(_distance_scale, target, 1.0 - exp(-22.0 * delta))
	# At running speed the eased pose can lag the probe by several frames.
	# Allow half the buffer for easing, then follow the wall until we slow.
	_distance_scale = minf(_distance_scale, maxf(.18, (clearance - .04) / reach))
	var pose := Transform3D(Basis.from_euler(angle), offset).scaled(Vector3.ONE * _distance_scale)
	# Keep the rear of the stock ahead of the 50 mm near plane during kick.
	var receiver: AABB = pose * pair.transform * Pair.BOUNDS.Receiver
	pose.origin.z -= maxf(0, receiver.end.z + .054)
	manager._viewmodel_root.transform = manager.transform.affine_inverse() * pose
	pair.fit_sleeves(pose * pair.transform)
	var aligned := ads and _clear_aperture(manager.camera)
	set_aim(aligned)
	actor.hud.set_reflex_aim(aligned)


# Keep the bars until the eye ray clears both ends of the chamfered hood.
# The 10 mm inner circle leaves room for the bold dot and its soft edge.
func _clear_aperture(camera: Camera3D) -> bool:
	var eye := pair.rifle.global_transform.affine_inverse() * camera.global_transform
	var ray := -eye.basis.z
	if ray.z >= -.001:
		return false
	for depth: float in [-.010, .038]:
		var distance := (depth - eye.origin.z) / ray.z
		var hit := eye.origin + ray * distance
		if distance <= 0 or Vector2(hit.x, hit.y - .082).length() > .010:
			return false
	return true
