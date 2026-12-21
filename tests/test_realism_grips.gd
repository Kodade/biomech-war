extends SceneTree
## Run through the actual local inventory and one camera. Physics and input
## are advanced explicitly so a slow CI machine samples the same contacts.
const SkinTest := preload("res://tests/test_resistance_rig.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	config.controls.options.toggle_ads = false
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		for body in ["Man", "Woman"]:
			config.character_skin = skin
			config.character_gender = body
			print(skin, " ", body)
			await inventory(arena)
	quit(1 if failures else 0)


func inventory(arena: Node3D) -> void:
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)
	if OS.get_cmdline_user_args().has("--missing-arms"):
		manager._rifle_assets.sleeves = null
	for slot in [3, 8]:
		manager.weapons[slot].unlocked = true
		manager.switch_slot(slot)
		await process_frame
		if OS.get_cmdline_user_args().has("--legacy-presentation") or OS.get_cmdline_user_args().has("--missing-arms"):
			check(not manager._rifle and manager._viewmodel_root.get_child(0).has_node("Gloves"), "legacy %d" % slot)
			continue
		check(manager._rifle != null, "paired %d" % slot)
		if not manager._rifle:
			continue
		var runtime = manager._rifle
		var pair = runtime.pair
		var armored: bool = root.get_node("GameConfig").character_skin == "Biomech Infiltrator"
		check(pair.rig.has_node("Carapace" if armored else "Ripstop"), "selected faction arms")
		check(not actor._fp_sleeves.get_child(0).visible and not pair.rifle.has_node("Gloves")
				and pair.find_children("*", "Skeleton3D", true, false).size() == 1, "one skeleton")
		var clean: bool = pair.find_children("*", "CollisionObject3D", true, false).is_empty()
		for mesh in pair.find_children("*", "MeshInstance3D", true, false):
			clean = clean and mesh.layers == 2
		check(clean, "local layer and no physics")
		runtime.clearance = 2
		manager._process(1)
		contacts(pair, slot)
		check_clearance(runtime, slot)
		aim(actor, manager, slot)
		if slot == 8:
			scope_handoff(actor, manager)
		cycle(manager, slot)
		reloads(manager, slot)
		empty_reload(manager, slot)
		interrupt_extraction(actor, manager, slot)
		runtime = manager._rifle
		manager._reloading = true
		manager._reload_remaining = manager.weapons[slot].reload_time
		manager._process(.36)
		manager.switch_slot(5)
		check(not manager._reloading and runtime.pair.transform.is_equal_approx(Transform3D.IDENTITY), "swap cancellation")
		check(not manager._rifle and manager._viewmodel_root.visible and not manager.is_scoped(), "swap")
	arena.remove_child(actor)
	actor.free()


# Skin the vertices with actual imported bind weights. Check distance to
# the oriented grip faces separately for each hand, in unscaled metres.
func contacts(pair, slot: int) -> void:
	var mesh: MeshInstance3D = pair.rig.get_node("Glove")
	var points := SkinTest.deform(mesh, pair.rig)
	var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for left in [false, true]:
		var part := "GripPanelLeft" if left else "GripPanelRight"
		if slot == 8:
			part = "StockForend" if left else "StockGrip"
		var box: MeshInstance3D = pair.rifle.get_node(part)
		var half := box.mesh.get_aabb().size*.5
		var nearest := INF
		var deepest := INF
		var slide := INF
		for i in points.size():
			if (vertices[i].z < -.10) != left:
				continue
			var point := points[i]
			var q := (box.transform.affine_inverse()*point).abs()-half
			var distance := q.max(Vector3.ZERO).length() + minf(0, q[q.max_axis_index()])
			nearest = minf(nearest, absf(distance))
			deepest = minf(deepest, distance)
			if absf(point.x) < .016 and point.z < .121 and point.z > -.132:
				slide = minf(slide, .005-point.y)
		check(deepest >= -.0012, "%s compression %.3f mm" % [part, maxf(-deepest, 0)*1000])
		check(nearest <= .005, "%s surface %.3f mm" % [part, nearest*1000])
		if slot == 3:
			check(slide > 0, "clear slide")


func aim(actor, manager, slot: int) -> void:
	var camera: Camera3D = actor.camera
	var sight: Node3D = manager._rifle.pair.rifle.find_child("Sight", true, false)
	Input.action_press("ads")
	manager._process(.016)
	check(manager.is_scoped() == (slot == 8) and manager._viewmodel_root.visible, "first ADS tick")
	camera.fov = 22 if slot == 8 else 56
	manager._process(1)
	check(manager._viewmodel_root.visible == (slot == 3) and actor.hud._sniper_scoped == (slot == 8), "hold")
	for distance in [1, 15, 150]:
		var ray := camera.unproject_position(camera.global_position-camera.global_basis.z*distance)
		var error := ray.distance_to(camera.unproject_position(sight.global_position))
		check(error < 1, "sight %d m %.4f px" % [distance, error])
	if slot == 3:
		var comfort = root.get_node("ProfileManager").comfort
		for color in comfort.COLORS.size():
			comfort.reticle = color
			comfort.bold = color % 2 == 1
			manager._process(.016)
			var front = manager._rifle.front
			check(front.material_override.emission == comfort.COLORS[color]
					and (front.scale.x > 1) == comfort.bold and not actor.hud._ch_top.visible, "post %d" % color)
	else:
		check(actor.SCOPED_FOV == 22 and actor.hud._eye_relief == 0, "settled scope")
	var id: String = manager.weapons[slot].model_id
	check(manager._get_muzzle_world_position().is_equal_approx(manager.to_global(manager.WeaponModelsScript.DEFAULT_MUZZLE_OFFSETS[id])), "shot source")
	Input.action_release("ads")
	manager._process(.016)
	check(not manager.is_scoped() and manager._viewmodel_root.visible, "immediate release")
	camera.fov = 78
	manager._process(1)


# Sample the real manager and HUD at each refresh rate, including direction
# changes before either endpoint. The display probe measures the actual pixels.
func scope_handoff(actor, manager) -> void:
	var runtime = manager._rifle
	for hz in [30, 60, 120]:
		var delta: float = 1.0 / hz
		var half := roundi(.104 * hz)
		for count in [half, -half, 1, -1, 1, -1, 3 * half, -3 * half]:
			var ads: bool = count > 0
			if ads:
				Input.action_press("ads")
			else:
				Input.action_release("ads")
			var valid := true
			for tick in absi(count):
				manager._process(delta)
				valid = valid and manager.is_scoped() == ads and actor.hud._scope_root.visible == ads
				if ads:
					valid = valid and not runtime.glow.is_visible_in_tree() and not actor.hud._crosshair_root.visible
				if runtime.raise >= .16:
					valid = valid and not runtime.ocular.is_visible_in_tree()
				if runtime.raise >= .32:
					valid = valid and not runtime.pair.is_visible_in_tree()
				if runtime.raise == 0:
					valid = valid and runtime.ocular.is_visible_in_tree() and runtime.glow.is_visible_in_tree()
					for part in runtime.surfaces:
						valid = valid and part.transparency == 0
			check(valid, "M24 handoff %d Hz, %d frames" % [hz, count])
		Input.action_press("ads")
		manager._process(.12)
		Input.action_release("ads")
		manager.clear_scope()
		check(runtime.raise == 0 and runtime.ocular.is_visible_in_tree()
				and runtime.glow.transparency == 0 and not actor.hud._scope_root.visible,
				"interrupt restores hip before next process pass")


func cycle(manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	var before: int = w.mag
	var runtime = manager._rifle
	var action: Node3D = runtime.pair.rifle.get_node("Action")
	manager._fire_once(w)
	var casing: Node3D = runtime.pending_case.casing
	check(w.mag == before-1 and is_equal_approx(manager._cooldown, w.fire_rate) and not casing.visible, "accepted shot")
	manager._process(.02 if slot == 3 else .32)
	check(not casing.visible and not action.transform.is_equal_approx(Transform3D.IDENTITY), "opening")
	manager._process(.022 if slot == 3 else .17)
	check(casing.visible and action.position.z > .03, "extraction")
	if slot == 8:
		var pair = runtime.pair
		var knob: Vector3 = action.transform * action.get_node("BoltKnob").position
		var points := SkinTest.deform(pair.rig.get_node("Glove"), pair.rig)
		var gap := INF
		for point in points:
			gap = minf(gap, point.distance_to(knob)-.011)
		print("Knob gap mm ", gap*1000)
		check(absf(gap) <= .005, "bolt contact")
	manager._process(w.fire_rate)
	check(action.transform.is_equal_approx(Transform3D.IDENTITY), "battery")


func reloads(manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	var runtime = manager._rifle
	var mag: Node3D = runtime.pair.rifle.get_node("Magazine")
	for fraction in [.12, .5, .91, 1.0]:
		var reserve: int = w.reserve
		manager._reloading = true
		manager._reload_remaining = w.reload_time
		manager._process(w.reload_time*fraction)
		if fraction < 1:
			check(manager._reloading and w.mag == w.mag_size-1 and w.reserve == reserve, "no early transfer")
			if fraction == .5:
				check(mag.position.y < -.16, "magazine drawn")
				mag_contact(runtime.pair, mag)
				var count: int = manager.weapons[5].mag
				manager._quick_tactical(5)
				check(manager.weapons[5].mag == count-1, "quick frag")
			else:
				manager._cancel_reload()
		else:
			check(w.mag == w.mag_size and w.reserve == reserve-1, "completion")
		check(not manager._reloading and mag.position == Vector3.ZERO and runtime.pair.transform.is_equal_approx(Transform3D.IDENTITY), "rest %.2f" % fraction)


func empty_reload(manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	var runtime = manager._rifle
	var action: Node3D = runtime.pair.rifle.get_node("Action")
	manager._cooldown = 0
	w.mag = 1
	manager._fire_once(w)
	manager._process(.12)
	if slot == 3:
		check(action.position.z > .035, "empty slide lock")
		var barrel: MeshInstance3D = runtime.pair.rifle.get_node("BarrelTip")
		var slide: MeshInstance3D = action.get_node("Slide")
		var tube := barrel.transform * barrel.get_aabb()
		var housing := action.transform * slide.transform * slide.get_aabb()
		check(is_equal_approx(tube.position.z, -.150) and tube.intersection(housing).size.z > .01,
				"fixed muzzle and continuous barrel at slide lock")
	manager._reloading = true
	manager._reload_remaining = w.reload_time
	manager._process(.4)
	manager._cancel_reload()
	check(w.mag == 0 and (action.position.z > .035) == (slot == 3), "cancel empty")
	var cues: Array[String] = []
	runtime.contact.connect(func(cue): cues.append(cue))
	manager._reloading = true
	manager._reload_remaining = w.reload_time
	manager._process(w.reload_time)
	check(cues == ["release", "out", "seat", "bolt", "grip"], "contact order on long frame")
	check(w.mag == w.mag_size and action.transform.is_equal_approx(Transform3D.IDENTITY), "empty return")


func mag_contact(pair, mag: Node3D) -> void:
	var mesh: MeshInstance3D = pair.rig.get_node("Glove")
	var points := SkinTest.deform(mesh, pair.rig)
	var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var gap := INF
	for part in mag.get_children():
		var half: Vector3 = part.mesh.get_aabb().size*.5
		var inverse: Transform3D = (mag.transform*part.transform).affine_inverse()
		for i in points.size():
			if vertices[i].z < -.10:
				var q := (inverse*points[i]).abs()-half
				gap = minf(gap, q.max(Vector3.ZERO).length() + minf(0, q[q.max_axis_index()]))
	check(gap >= -.0012 and gap <= .005, "magazine contact %.3f mm" % (gap*1000))


# Test the deformed surfaces. Proximity to a grip marker alone cannot
# detect two fingers passing through each other during the seating stroke.
func check_clearance(runtime, slot: int) -> void:
	var pair = runtime.pair
	var glove: MeshInstance3D = pair.rig.get_node("Glove")
	var arrays := glove.mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var left := PackedInt32Array()
	var right := PackedInt32Array()
	for vertex in indices:
		if glove.skin.get_bind_name(joints[4*vertex]).ends_with("_L"):
			left.append(vertex)
		else:
			right.append(vertex)
	var parts := ["GripFrame", "GripPanelLeft", "GripPanelRight", "Frame", "GuardFront", "TriggerGuard", "Trigger"]
	if slot == 8:
		parts = ["Buttstock", "StockGrip", "StockForend"]
	var phases := [0.0, .35, .50, .68, .70, .81]
	if slot == 8:
		# Negative values sample the shot clock in seconds.
		phases.append_array([.29, .30, .796, .988, -5.0/60, -.10, -64.0/60, -65.0/60])
	else:
		phases.append_array([-.016, -.05, -.12, .04, .045, .97])
	for phase: float in phases:
		runtime.motion.sample(maxf(0, phase), -phase if phase < 0 else 2, false)
		var points := SkinTest.deform(glove, pair.rig)
		# Millimetres keep small triangles above the intersection epsilon.
		var firing := PackedVector3Array()
		var support := PackedVector3Array()
		for i in right:
			firing.append(points[i] * 1000)
		for i in left:
			support.append(points[i] * 1000)
		var target := TriangleMesh.new()
		if slot == 3:
			check(target.create_from_faces(firing) and clear_edges(support, target), "separate gloves %.2f" % phase)
			if phase == 0:
				check_brace(pair.rifle.get_node("GripFrame"), target, support)
			check_trigger(pair, points, joints, phase)
		check(target.create_from_faces(firing + support), "skin surface %.2f" % phase)
		for label in parts:
			var part: MeshInstance3D = pair.rifle.get_node(label)
			var faces := part.transform.scaled(Vector3.ONE * 1000) * part.mesh.get_faces()
			check(clear_edges(faces, target), "%s clear %.3f" % [label, phase])
			if slot == 3 and label in ["Trigger", "GuardFront", "TriggerGuard"]:
				var solid := TriangleMesh.new()
				check(solid.create_from_faces(faces) and clear_edges(firing, solid),
						"index clear of %s %.3f" % [label, phase])
			if slot == 8 and (phase < 0 or phase in [.29, .30, .70, .796, .988]):
				var stock := TriangleMesh.new()
				var edges := support if label == "StockForend" else firing
				check(stock.create_from_faces(faces) and clear_edges(edges, stock),
						"glove clear of %s %.3f" % [label, phase])
	runtime.reset()


func clear_edges(faces: PackedVector3Array, target: TriangleMesh) -> bool:
	for start in range(0, faces.size(), 3):
		for edge in 3:
			if target.intersect_segment(faces[start + edge], faces[start + (edge + 1) % 3]):
				return false
	return true


func interrupt_extraction(actor, manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	for reason in ["cancel", "swap", "death", "expired"]:
		var runtime = manager._rifle
		manager._cooldown = 0
		manager._fire_once(w)
		var shot = runtime.pending_case
		manager._process(.016)
		match reason:
			"cancel":
				manager._reloading = true
				manager._reload_remaining = w.reload_time
				manager._cancel_reload()
			"swap":
				manager.switch_slot(2)
				manager.switch_slot(slot)
			"death":
				actor._die("test")
			"expired":
				pass
		if reason != "expired":
			check(not runtime.pending_case, reason + " clears pending case")
		for tick in 180:
			manager._shot_pool._process(1.0 / 60)
		if reason == "death":
			actor._respawn(Vector3.ZERO)
			actor._spawn_protect_timer = 0
			manager.set_process(false)
		manager._process(1.3)
		check(not shot.casing.visible and not runtime.pending_case, reason + " no stale brass")
		check(manager._rifle.pair.is_visible_in_tree() and manager.current_slot == slot, reason + " visible gun")
	# Verify that cleanup only invalidated the old extraction.
	manager._fire_once(w)
	var fresh = manager._rifle.pending_case
	manager._process(.50)
	check(fresh.casing.visible, "fresh case after interruptions")
	manager._process(1.0)


# Trace the backstrap from its actual rear face to the skinned palm.
# A clear ray here would mean the fingers wrap an empty grip.
func check_brace(frame: MeshInstance3D, firing: TriangleMesh, support: PackedVector3Array) -> void:
	var worst := 0.0
	for y in [-25, -10, 0, 15, 25, 35]:
		for x in [-5, 0, 5]:
			var start := (frame.transform * Vector3(x * .001, y * .001, frame.get_aabb().end.z)) * 1000
			var hit := firing.intersect_segment(start, start + frame.basis.z * 5)
			if not hit:
				check(false, "open backstrap at %d, %d mm" % [x, y])
				return
			worst = maxf(worst, start.distance_to(hit.position))
	check(worst < 2, "palm and web within %.2f mm" % worst)
	# Check that a support knuckle actually braces the firing glove.
	for point in support:
		if point.z < 40 and firing.intersect_segment(point, point + Vector3.BACK * 2):
			check(true, "support contact")
			return
	check(false, "support contact")


# Measure the distal firing index in the moving trigger's local frame.
func check_trigger(pair, points: PackedVector3Array, joints: PackedInt32Array, phase: float) -> void:
	var shoe: MeshInstance3D = pair.rifle.get_node("Trigger")
	var skin: Skin = pair.rig.get_node("Glove").skin
	var inverse := shoe.transform.affine_inverse()
	var half := shoe.get_aabb().size * .5
	var gap := INF
	for i in points.size():
		if skin.get_bind_name(joints[i * 4]) == &"Index3_R":
			var q := (inverse * points[i]).abs() - half
			gap = minf(gap, q.max(Vector3.ZERO).length() + minf(0, q[q.max_axis_index()]))
	if phase <= 0:
		check(gap >= 0 and gap < .001, "trigger contact %.3f mm" % (gap * 1000))
		if phase >= -.055:
			var expected := .011 if phase == 0 else .0131
			check(is_equal_approx(shoe.position.z, expected), "trigger travel %.3f" % phase)
	elif phase >= .08 and phase <= .94:
		check(gap > .01, "straight index during reload")
