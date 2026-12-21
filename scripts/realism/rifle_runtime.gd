extends RefCounted
## One local presentation per equip. WeaponManager retains the shot transform.
signal contact(cue: String)

const Pair := preload("res://scripts/realism/rifle_pair.gd")
const MOTION_PATH := "res://scripts/realism/rifle_motion.gd"

var pair: Pair
var motion: RefCounted
var glass := ShaderMaterial.new()
var clearance := 2.0
var _distance_scale := 1.0
var _elapsed := 0.0
var _empty := false


static func create(model: String, actor: CharacterBody3D):
	if model != "ar15" or not OS.get_cmdline_user_args().has("--realism"):
		return null
	if not actor or not actor.has_method("realism_carry") or not actor.is_local_authority():
		return null
	if GameConfig.character_skin != "Human Resistance" or not ResourceLoader.exists(MOTION_PATH):
		return null
	var imported := Pair.create() as Pair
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


func set_aim(aiming: bool) -> void:
	var comfort = ProfileManager.comfort
	glass.set_shader_parameter("tint", comfort.COLORS[comfort.reticle])
	glass.set_shader_parameter("radius", 3.0 if comfort.bold else 1.8)
	glass.set_shader_parameter("aiming", aiming)


func reset() -> void:
	_elapsed = 0.0
	motion.sample(0.0, false)


# Cross every contact even on a long frame, including the completion frame.
func reload_at(seconds: float, empty: bool) -> void:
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


func present(manager: Node3D, delta: float, ads: bool) -> void:
	var actor: CharacterBody3D = manager.owner_player
	var shake := GameConfig.get_camera_shake_scale()
	var carry: Vector3 = actor.realism_carry(delta, ads)
	var angle: Vector3 = manager._recoil_rot.limit_length(.04 if ads else .085) * shake
	if not ads:
		angle += manager._view_lag * shake
	var offset: Vector3 = manager._base_pos + carry + manager._recoil_offset.limit_length(.024) * shake
	# Scale about the eye to pull the muzzle in without changing the sight line.
	var target := clampf((clearance - .08) / 1.08, .18, 1.0)
	_distance_scale = lerpf(_distance_scale, target, 1.0 - exp(-22.0 * delta))
	var pose := Transform3D(Basis.from_euler(angle), offset).scaled(Vector3.ONE * _distance_scale)
	# Keep the rear of the stock ahead of the 50 mm near plane during kick.
	var receiver: AABB = pose * pair.transform * Pair.BOUNDS.Receiver
	pose.origin.z -= maxf(0, receiver.end.z + .054)
	manager._viewmodel_root.transform = manager.transform.affine_inverse() * pose
	set_aim(ads)
	actor.hud.set_reflex_aim(ads)
