extends "res://scripts/realism/rifle_runtime.gd"
## Local M870. The slot owns every round, including interrupted tube fills.
const Rifle := preload("res://scripts/realism/rifle_runtime.gd")
const Models := preload("res://scripts/weapon_models.gd")
const Motion := preload("res://scripts/realism/pump_motion.gd")
var ammo: Dictionary
var shot := 1.0
var pending_case: RefCounted
var count := 0
var start := 0.0
var bead: MeshInstance3D


static func equip(id: String, actor: CharacterBody3D, assets: Pair.Assets, slot: Dictionary):
	if id != "shotgun_m870":
		return null
	var base = Rifle.create("ar15", actor, assets)
	if not base:
		return null
	var runtime := new()
	runtime.ammo = slot
	runtime.reload_duration = slot.reload_time
	runtime.pair = base.pair
	runtime.pair.rifle.free()
	runtime.pair.rifle = runtime.build()
	runtime.pair.add_child(runtime.pair.rifle)
	runtime.pair.name = "WeaponModel_" + id
	return runtime


# Fit the project model on a fresh instance. Never edit the shared remote prop.
func build() -> Node3D:
	var gun := Models._build_shotgun_m870()
	gun.get_node("Gloves").free()
	gun.get_node("StockBody").scale.z = .44
	gun.get_node("StockBody").position = Vector3(0, .004, .15)
	gun.get_node("Buttpad").position = Vector3(0, -.003, .206)
	gun.get_node("Buttpad").scale = Vector3(1, .82, .76)
	gun.get_node("StockGrip").position = Pair.MARKERS.GripRight
	gun.get_node("StockGrip").rotation_degrees.x = -22
	gun.get_node("StockGrip").scale = Vector3(.94, 1.1, 1)
	var steel = gun.get_node("BoltCarrier").material_override
	var dark = gun.get_node("TopRail").material_override
	Models._add_box(gun, Vector3(.032, .027, .044), Vector3(0, -.026, .079), dark)
	Models._add_box(gun, Vector3(.003, .024, .083), Vector3(.025, .018, -.010), dark)
	for i in 7:
		Models._add_box(gun, Vector3(.036, .002, .002), Vector3(0, .022-.009*i, .215), dark)
	var bolt := Models._pivot(gun, "Bolt")
	gun.get_node("BoltCarrier").reparent(bolt, false)
	for side in [-1, 1]:
		Models._add_box(gun.get_node("Action"), Vector3(.004, .009, .155), Vector3(.017*side, -.005, -.128), steel)
		Models._add_box(gun, Vector3(.005, .009, .082), Vector3(.015*side, -.019, -.046), dark)
	Models._add_box(gun, Vector3(.023, .003, .075), Vector3(0, -.017, -.046), steel, Vector3.ZERO, "Carrier")
	var shell := Models._pivot(gun, "Shell")
	var red := Models._make_mat(Color("ed3a1f"), .08, .48)
	var brass := Models._make_mat(Color("e4ad51"), .76, .28)
	red.emission_enabled = true
	red.emission = Color(.16, .018, .004)
	var axis := Vector3(90, 0, 0)
	Models._add_cylinder(shell, .010, .010, .056, Vector3.ZERO, red, axis)
	Models._add_cylinder(shell, .011, .011, .010, Vector3(0, 0, .031), brass, axis)
	Models._add_cylinder(shell, .004, .004, .002, Vector3(0, 0, .036), steel, axis)
	bead = gun.get_node("FrontTritiumBead")
	bead.material_override = bead.material_override.duplicate()
	bead.material_override.emission_energy_multiplier = 1
	Models._pivot(gun, "Sight").position = bead.position
	Models._pivot(gun, "MagWell").position = Vector3(0, -.041, -.046)
	return gun


func ready() -> void:
	contact.connect(Callable(AudioManager, "play_rifle_contact"))
	motion = Motion.new(pair)
	if AudioManager.is_studio_clip("gun_shotgun"):
		motion.back = .40
		motion.lock = .55
	reset()


func set_aim(_aiming: bool) -> void:
	var comfort = ProfileManager.comfort
	bead.material_override.emission = comfort.COLORS[comfort.reticle]
	bead.scale = Vector3.ONE * (1.4 if comfort.bold else 1.0)


func _clear_aperture(camera: Camera3D) -> bool:
	var point := camera.to_local(bead.global_position)
	return Vector2(point.x, point.y).length() < -.003 * point.z


func reset() -> void:
	_elapsed = 0
	count = 0
	shot = 1
	pending_case = null
	motion.pose(0, shot, 0, 0)


func extract(effect: RefCounted) -> void:
	shot = 0
	pending_case = effect
	effect.casing.hide()


func reload_at(seconds: float, _empty_mag: bool) -> void:
	if _elapsed == 0:
		count = mini(ammo.mag_size - ammo.mag, ammo.reserve)
		# A reload accepted on the firing frame must leave the hand on the slide.
		start = maxf(0, motion.lock - shot)
	for i in count:
		var when: float = Motion.seat(start, i, count)
		if _elapsed < when and seconds >= when:
			contact.emit("seat")
	if _elapsed < 2.10 and seconds >= 2.10:
		contact.emit("grip")
	_elapsed = seconds


func equip_pose(manager: Node3D) -> void:
	present(manager, 0, false)


func framing_offset(manager: Node3D) -> Vector3:
	var hip := clampf(manager._base_pos.x / manager._hip_pos.x, 0, 1)
	return Vector3(0, .016, 0).lerp(Vector3(-.077, .043, 0), hip)


func present(manager: Node3D, delta: float, ads: bool) -> void:
	shot += delta
	motion.pose(_elapsed, shot, start, count)
	super.present(manager, delta, ads)
	if pending_case and shot >= motion.back:
		if not pending_case.expired():
			pending_case.casing.global_position = manager._port.global_position
			pending_case.casing.show()
		pending_case = null
