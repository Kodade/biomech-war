extends "res://scripts/realism/rifle_runtime.gd"
## Local-only adapter. Reuse Stage B validation and Stage D wall probes.
const RifleRuntime := preload("res://scripts/realism/rifle_runtime.gd")
const Models := preload("res://scripts/weapon_models.gd")
const Motion := preload("res://scripts/realism/grip_motion.gd")
var pistol := false
var duration: float
var shot := 2.0
var locked := false
var raise := 0.0
var surfaces: Array[Node]
var pending_case: RefCounted
var front: MeshInstance3D
var _reload_delay := 0.0
var _last_fade := -1.0
var ocular: MeshInstance3D
var glow: MeshInstance3D
var _manager: Node3D


static func equip(id: String, actor: CharacterBody3D, assets: Pair.Assets, slot: Dictionary):
	if id not in ["pistol_1911", "sniper_m24"]:
		return null
	# Keep the same cosmetic refresh, authority and validation path as the AR.
	var base = RifleRuntime.create("ar15", actor, assets)
	if not base:
		return null
	var imported: Pair = base.pair
	var runtime := new()
	runtime.pair = imported
	runtime.pistol = id == "pistol_1911"
	runtime.duration = slot.reload_time
	runtime.locked = runtime.pistol and slot.mag == 0
	imported.rifle.free()
	imported.rifle = Models._build_pistol_1911(true) if runtime.pistol else Models._build_sniper_m24(true)
	imported.add_child(imported.rifle)
	return runtime


func ready() -> void:
	contact.connect(Callable(AudioManager, "play_rifle_contact"))
	motion = Motion.new(pair, pistol)
	if pistol:
		front = pair.rifle.get_node("Action/FrontTritiumDot")
		front.material_override = front.material_override.duplicate()
		front.material_override.emission_energy_multiplier = 1
	else:
		surfaces = pair.find_children("*", "MeshInstance3D", true, false)
		glow = pair.rifle.get_node("ScopeReticleGlow")
		# The local glass is an unnamed quad. Match its shader, not child order.
		for part in surfaces:
			var material = part.material_override
			if material is ShaderMaterial and material.shader == preload("res://assets/realism/optics/ocular.gdshader"):
				ocular = part
				break
	reset()
	if pistol:
		preload("res://scripts/realism/grip_palm.gd").fit(pair)


func reset() -> void:
	_elapsed = 0
	shot = 2
	_reload_delay = 0
	pending_case = null
	motion.sample(0, shot, locked)


func equip_pose(manager: Node3D) -> void:
	# A swap can arrive after present() and inherit the prior gun's position.
	_manager = manager
	present(manager, 0, false)


func set_aim(_aiming: bool) -> void:
	raise = 0
	# clear_scope also runs on death while the independent FX pool keeps ticking.
	reset()
	# Pause can stop processing on this frame. Restore both pose and finish.
	if not pistol and _manager:
		present(_manager, 0, false)


func _fade_scope(ads: bool) -> void:
	# The glow can shine through transparent glass. Yield it immediately on
	# ADS and only bring it back behind the glass at the end of lowering.
	glow.transparency = 1.0 if ads else smoothstep(0, .08, raise)
	glow.visible = glow.transparency < 1
	ocular.transparency = smoothstep(0, .16, raise)
	ocular.visible = ocular.transparency < 1
	# Finish the handoff while the bell is still at the edge of the mask.
	var fade := smoothstep(0, .32, raise)
	if fade != _last_fade:
		_last_fade = fade
		pair.visible = fade < 1
		for part in surfaces:
			if part != ocular and part != glow:
				part.transparency = fade


func reload_at(seconds: float, empty: bool) -> void:
	# A reload is accepted even during extraction. Keep one hand on the
	# stock and fit the exchange into the remaining countdown.
	if _elapsed == 0 and not pistol:
		_reload_delay = maxf(0, 1.12 - shot)
	var cues := {"release": .29, "out": .40, "seat": .70,
			"bolt": .77 if pistol else .945, "grip": .93 if pistol else .995}
	for cue in cues:
		var when: float = lerpf(_reload_delay, duration, cues[cue])
		if _elapsed < when and seconds >= when and (cue != "bolt" or empty or not pistol):
			contact.emit(cue)
	_elapsed = seconds


func fire(last: bool) -> void:
	shot = 0
	locked = pistol and last


func present(manager: Node3D, delta: float, ads: bool) -> void:
	var actor: CharacterBody3D = manager.owner_player
	var prior := shot
	shot += delta
	if not pistol and prior < .86 and shot >= .86:
		contact.emit("bolt")
	var reload_phase := maxf(0, _elapsed - _reload_delay) / (duration - _reload_delay)
	motion.sample(reload_phase, shot, locked and shot >= .04)
	var shake := GameConfig.get_camera_shake_scale()
	var angle: Vector3 = manager._recoil_rot.limit_length(.012 if ads else .085) * shake
	var offset: Vector3 = actor.realism_carry(delta, ads)
	offset += manager._recoil_offset.limit_length(.025) * shake
	if not ads:
		angle += manager._view_lag * shake
	raise = move_toward(raise, 1 if ads else 0, delta * 4.8)
	var blend := smoothstep(0, 1.0 if pistol else .76, raise)
	offset += manager._hip_pos.lerp(manager._ads_pos, blend)
	if pistol:
		offset += Vector3(-.089, .064, -.052) * (1-blend) + Vector3(0, -.002, -.105)*blend
		var comfort = ProfileManager.comfort
		front.material_override.albedo_color = comfort.COLORS[comfort.reticle]
		front.material_override.emission = comfort.COLORS[comfort.reticle]
		front.scale = Vector3.ONE * (1.25 if comfort.bold else 1.0)
		actor.hud.set_reflex_aim(ads and raise == 1)
	else:
		offset += Vector3(-.083, .055, -.05) * (1-blend) + Vector3(0, -.002, 0)*blend
		actor.hud.set_eye_relief(1-blend if ads else 0)
		_fade_scope(ads)
	# The manager remains at the original replicated shot source.
	var reach := .72 if pistol else 1.38
	var target := clampf((clearance - .08)/reach, .18, 1)
	_distance_scale = minf(lerpf(_distance_scale, target, 1-exp(-22*delta)), target+.025)
	var pose := Transform3D(Basis.from_euler(angle), offset).scaled(Vector3.ONE*_distance_scale)
	manager._viewmodel_root.transform = manager.transform.affine_inverse() * pose
	pair.fit_sleeves(pose * pair.transform)
	# Keep the pool's flash immediate. Only release the reserved brass
	# when the port opens, using the current action position on that tick.
	if pending_case and shot >= (.034 if pistol else .445):
		# An expired slot no longer receives physics updates from the pool.
		if not pending_case.expired():
			pending_case.casing.global_position = manager._port.global_position
			pending_case.casing.show()
		pending_case = null
