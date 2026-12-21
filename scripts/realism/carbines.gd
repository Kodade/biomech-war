extends "res://scripts/realism/rifle_runtime.gd"
## Stage F. No independent timers for ammo, shooting or reload completion.
const Rifle := preload("res://scripts/realism/rifle_runtime.gd")
const Models := preload("res://scripts/weapon_models.gd")
const Motion := preload("res://scripts/realism/carbine_motion.gd")
const RECEIVER := "res://assets/realism/rifle/r6.glb"
# Each mesh must fit its own socket, even when all five names are present.
const PARTS := {
	"Receiver": AABB(Vector3(-.0285, -.136, -.523), Vector3(.0604, .181, .662)),
	"UpperReceiver": AABB(Vector3(-.0265, -.0075, -.09), Vector3(.0505, .0438, .22)),
	"Bolt": AABB(Vector3(0, .005, -.0435), Vector3(.02, .02, .069)),
	"Optic": AABB(Vector3(-.0275, .044, -.053), Vector3(.055, .059, .131)),
	"Buttstock": AABB(Vector3(-.02, -.0565, .124), Vector3(.04, .087, .0566)),
}
var mp5: bool
var shot := 1.0
var front: MeshInstance3D
var pending_case: RefCounted


static func equip(id: String, actor: CharacterBody3D, assets: Pair.Assets, slot: Dictionary):
	if id not in ["mp5", "r6"]:
		return null
	var base = Rifle.create("ar15", actor, assets)
	if not base:
		return null
	var runtime := new()
	runtime.pair = base.pair
	runtime.mp5 = id == "mp5"
	runtime.reload_duration = slot.reload_time
	if runtime.mp5:
		runtime.pair.rifle.free()
		runtime.pair.rifle = Models._build_mp5(true)
		runtime.pair.add_child(runtime.pair.rifle)
	else:
		# Load once per trial inventory. No additional import for ordinary rounds.
		if not assets.carbine:
			assets.carbine = Pair._scene(RECEIVER)
		if not runtime.adapt(assets.carbine):
			runtime.pair.free()
			return null
	runtime.pair.name = "WeaponModel_" + id
	return runtime


# Replace only the welded shell. Keep the validated lens, moving parts and anchors.
func adapt(scene: PackedScene) -> bool:
	if not scene or not scene.can_instantiate():
		return false
	var kit := scene.instantiate()
	if not kit is Node3D or kit.get_child_count() != PARTS.size():
		kit.free()
		return false
	for label in PARTS:
		var part := kit.get_node_or_null(label) as MeshInstance3D
		if (not part or not part.mesh or not part.mesh.get_surface_count()
				or part.layers != 2 or part.get_child_count() or part.top_level
				or not part.visible or not part.transform.is_equal_approx(Transform3D.IDENTITY)):
			kit.free()
			return false
		var box := part.mesh.get_aabb()
		var expected: AABB = PARTS[label]
		if (not box.is_finite() or box.position.distance_to(expected.position) > .001
				or box.end.distance_to(expected.end) > .001):
			kit.free()
			return false
	var shell: MeshInstance3D = pair.rifle.get_node("Receiver")
	var finish := shell.get_active_material(0)
	shell.free()
	for label in PARTS:
		var part: MeshInstance3D = kit.get_node(label)
		part.material_override = finish
		part.owner = null
		part.reparent(pair.rifle, false)
	kit.free()
	return true


func ready() -> void:
	contact.connect(Callable(AudioManager, "play_rifle_contact"))
	motion = Motion.new(pair, mp5)
	if mp5:
		front = pair.rifle.get_node("FrontTritiumDot")
		front.material_override = front.material_override.duplicate()
		front.material_override.emission_energy_multiplier = 1
	else:
		glass.shader = preload("res://scripts/realism/reflex.gdshader")
		pair.rifle.get_node("Lens").material_override = glass
	reset()
	set_aim(false)


func set_aim(aiming: bool) -> void:
	var comfort = ProfileManager.comfort
	if mp5:
		front.material_override.albedo_color = comfort.COLORS[comfort.reticle]
		front.material_override.emission = comfort.COLORS[comfort.reticle]
		front.scale = Vector3.ONE * (1.25 if comfort.bold else 1)
	else:
		super.set_aim(aiming)
		if comfort.reticle == 0:
			glass.set_shader_parameter("tint", Color.CYAN)


func reset() -> void:
	_elapsed = 0
	_empty = false
	shot = 1
	pending_case = null
	motion.pose(0, shot, false)


func reload_at(seconds: float, empty: bool) -> void:
	_empty = empty
	for cue in Motion.CUES:
		var when: float = reload_duration * Motion.CUES[cue]
		if _elapsed < when and seconds >= when and (empty or cue != "bolt"):
			contact.emit(cue)
	_elapsed = seconds


# Catch-up fire can accept multiple rounds before the next rendered frame.
func extract(effect: RefCounted) -> void:
	if pending_case and not pending_case.expired():
		pending_case.casing.show()
	shot = 0
	pending_case = effect
	effect.casing.hide()


func equip_pose(manager: Node3D) -> void:
	present(manager, 0, false)


func framing_offset(manager: Node3D) -> Vector3:
	var hip := clampf(manager._base_pos.x / manager._hip_pos.x, 0, 1)
	var t := _elapsed / reload_duration
	var handle := smoothstep(.63, .76, t) - smoothstep(.85, .98, t) if _empty else 0.0
	return Vector3(-.058, .033, 0)*hip + Vector3(.04, -.025, -.075)*handle


func present(manager: Node3D, delta: float, ads: bool) -> void:
	shot += delta
	motion.pose(_elapsed / reload_duration, shot, _empty)
	super.present(manager, delta, ads)
	if pending_case and shot >= (.023 if mp5 else .045):
		if not pending_case.expired():
			pending_case.casing.global_position = manager._port.global_position
			pending_case.casing.show()
		pending_case = null


func _clear_aperture(camera: Camera3D) -> bool:
	if mp5:
		var post := camera.to_local(front.global_position)
		return Vector2(post.x, post.y).length() < -.003 * post.z
	var eye := pair.rifle.global_transform.affine_inverse() * camera.global_transform
	var ray := -eye.basis.z
	if ray.z >= -.001:
		return false
	for depth: float in [-.047, .070]:
		var distance := (depth - eye.origin.z) / ray.z
		var hit := eye.origin + ray * distance
		if distance <= 0 or Vector2(hit.x, hit.y - .082).length() > .010:
			return false
	return true
