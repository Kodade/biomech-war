extends "res://scripts/realism/rifle_runtime.gd"
const Rifle := preload("res://scripts/realism/rifle_runtime.gd")
const GripMotion := preload("res://scripts/realism/grip_motion.gd")
const Kit := preload("res://scripts/realism/throw_kit.gd")
const CUES := {"release": .09, "out": .23, "grip": .39}
var kit := Kit.new()
var id: String
var throwing := false
var quick := false
var anchor: Vector3
var pitch: float
var cant: float


static func equip(model: String, actor: CharacterBody3D, assets: Pair.Assets, slot: Dictionary):
	if model not in ["frag", "flashbang", "smoke", "echo"]:
		return null
	var base = Rifle.create("ar15", actor, assets)
	if not base:
		return null
	var runtime := new()
	runtime.id = "arc" if slot.name == "ARC CLAMP" else model
	runtime.pair = base.pair
	runtime.pair.rifle.free()
	runtime.pair.rifle = runtime.kit.build(runtime.id)
	runtime.pair.add_child(runtime.pair.rifle)
	runtime.pair.name = "WeaponModel_" + runtime.id
	runtime.anchor = runtime.kit.pin.position
	runtime.reload_duration = slot.fire_rate
	runtime.cant = {"frag": -.19, "flashbang": -.31, "smoke": -.12, "echo": -.43, "arc": -.25}[runtime.id]
	runtime.pitch = {"frag": .91, "flashbang": 1.17, "smoke": .78, "echo": 1.42, "arc": .66}[runtime.id]
	return runtime


func ready() -> void:
	motion = GripMotion.new(pair, false)
	contact.connect(sound)
	reset()


# Reuse the local contact pool at a fixed pitch without touching gameplay RNG.
func sound(cue: String) -> void:
	AudioManager._play_2d("rifle_" + cue, -12, pitch)


func reset() -> void:
	throwing = false
	_elapsed = 0
	pose(0)


func pose(t: float) -> void:
	# Recover below frame before drawing the next available item.
	var draw := 0.0
	if t >= .73:
		draw = 1 - smoothstep(.73, 1, t)
		t = 0
	var pull := smoothstep(.09,.23,t)
	var cast := smoothstep(.22,.42,t)
	var open := smoothstep(.37,.49,t)
	var down := smoothstep(.48,.73,t)
	# Counter the upward arc from rolling the wrist. The support cuff and
	# the pin must pass below the target, including the taller flash cap.
	var reach := Vector3(-.125, -.154 if id in ["echo", "arc"] else -.135, .014) * pull
	kit.pin.position = anchor + reach + Vector3(-.09,-.21,0)*cast
	kit.pin.visible = t < .34
	kit.shell.visible = t < .39
	motion.tree.set("parameters/blend_position", 3*open)
	motion.tree.advance(.4)
	motion.place("R", Vector3.ZERO, 22 + 25*open)
	motion.place("L", kit.pin.position + Vector3(-.015,.017,0), 0)
	pair.fit_support_sleeve(1)
	var roll := cant - .22*pull + (.44-cant)*cast
	var travel := Vector3(.047,.013,.04)*pull + Vector3(-.082,.036,-.18)*cast
	travel += Vector3(.1,-.46,.12)*down
	travel.y -= .37*draw
	if quick:
		travel.y -= .18*(1-smoothstep(0,.09,t))
	pair.transform = Transform3D(Basis(Vector3.BACK, roll), travel)


# The projectile has already left on the input tick. Read the manager's
# remaining lockout only. No deferred input, timer or gameplay callbacks.
func start(manager: Node3D, overlay: bool) -> void:
	quick = overlay
	throwing = true
	_elapsed = 0
	present(manager, 0, false)


func present(manager: Node3D, delta: float, ads: bool) -> void:
	var t := 0.0
	if throwing:
		t = clampf(1 - manager._cooldown / reload_duration, 0, 1)
		for cue in CUES:
			var at: float = CUES[cue]
			if _elapsed < at and at <= t:
				contact.emit(cue)
		_elapsed = t
		if t >= (.73 if quick else 1.0):
			throwing = false
			t = 0
	pair.visible = (throwing and t < .73) or (not quick and manager.weapons[manager.current_slot].mag > 0)
	if not pair.visible:
		return
	pose(t)
	var offset := Vector3(.145,-.218,-.405)
	if not quick:
		offset += manager.owner_player.realism_carry(delta, ads)
		offset += (manager._base_pos - manager._hip_pos)*.32
	# Keep the hands below the reticle when a gun is still zoomed in.
	offset.z -= .10 * (1 - smoothstep(50, 78, manager.camera.fov))
	var angle: Vector3 = manager._view_lag * GameConfig.get_camera_shake_scale() if not ads else Vector3.ZERO
	# Keep even the extended hand inside the player's cover radius.
	var frame := Transform3D(Basis.from_euler(angle), offset).scaled(Vector3.ONE*.46)
	pair.transform = manager.transform.affine_inverse() * frame * pair.transform
