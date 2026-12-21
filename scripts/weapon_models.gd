class_name WeaponModels
extends RefCounted
## Builds stylized dark-industrial 3D weapon viewmodels for BioMech War (Godot 4.3+).
##
## Supports automatic `.glb` asset overrides: drop any matching file into
## `res://assets/models/weapons/<weapon_id>.glb` and it will be loaded instead
## of the procedural model without any code changes.
##
## Coordinate convention (standard Godot first-person viewmodel space):
##   -Z : forward (barrel / muzzle pointing away from the camera)
##   +Z : backward (buttstock / grip toward the player)
##   +Y : up (top rail, optics, iron sights)
##   +X : right
##
## Every firearm includes a child Marker3D named "Muzzle" at the barrel tip so
## WeaponManager can anchor muzzle flashes and bullet tracers accurately.

const PBR = preload("res://scripts/pbr_materials.gd")

const OVERRIDE_DIR := "res://assets/models/weapons/"

# Fallback muzzle offsets used if a custom `.glb` override omits a "Muzzle" Marker3D.
const DEFAULT_MUZZLE_OFFSETS: Dictionary = {
	"ar15": Vector3(0.0, 0.014, -0.53),
	"mp5": Vector3(0.0, 0.012, -0.43),
	"pistol_1911": Vector3(0.0, 0.024, -0.155),
	"rpg7": Vector3(0.0, 0.0, -0.68),
	"shotgun_m870": Vector3(0.0, 0.024, -0.56),
	"sniper_m24": Vector3(0.0, 0.020, -0.74),
	"plasma_rifle": Vector3(0.0, 0.016, -0.58),
}


## Static factory returning a ready-to-attach Node3D viewmodel for the given weapon_id.
## Supported IDs: "ar15", "mp5", "pistol_1911", "rpg7", "frag", "flashbang",
## "shotgun_m870", "sniper_m24", "plasma_rifle", "smoke".
static func build_weapon_model(weapon_id: String) -> Node3D:
	var custom := load_override(weapon_id)
	return custom if custom else build_procedural(weapon_id)


static func load_override(weapon_id: String, local_view := false) -> Node3D:
	var path := OVERRIDE_DIR + weapon_id + ".glb"
	if not ResourceLoader.exists(path):
		return null
	return _load_glb_override(path, weapon_id, local_view)


static func build_procedural(weapon_id: String) -> Node3D:
	match weapon_id:
		"echo":
			var disc := preload("res://scripts/echo_puck.gd").model(0.65)
			for piece in disc.get_children():
				piece.layers = PBR.VIEWMODEL_LAYER
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return disc
		"r6":
			return preload("res://scripts/r6_carbine.gd").model(_build_ar15())
		"ar15":
			return _build_ar15()
		"mp5":
			return _build_mp5()
		"pistol_1911":
			return _build_pistol_1911()
		"rpg7":
			return _build_rpg7()
		"frag":
			return _build_frag()
		"flashbang":
			return _build_flashbang()
		"shotgun_m870":
			return _build_shotgun_m870()
		"sniper_m24":
			return _build_sniper_m24()
		"plasma_rifle":
			return _build_plasma_rifle()
		"smoke":
			return _build_smoke()
		_:
			push_warning("WeaponModels: Unknown weapon_id '%s', falling back to AR-15." % weapon_id)
			return _build_ar15()


## Loads and instantiates a custom `.glb` weapon override if present.
## Ensures a "Muzzle" Marker3D exists for firearms so tracers & flashes still work.
static func _load_glb_override(glb_path: String, weapon_id: String, local_view := false) -> Node3D:
	var scene := ResourceLoader.load(glb_path) as PackedScene
	if not scene or not scene.can_instantiate():
		return null
	var root := scene.instantiate()
	if not root is Node3D or not _prepare_visual(root, local_view):
		if root:
			root.free()
		return null
	root.name = "WeaponModel_%s" % weapon_id

	# Guarantee a "Muzzle" Marker3D on firearms if the imported GLB does not define one.
	if DEFAULT_MUZZLE_OFFSETS.has(weapon_id) and root.find_child("Muzzle", true, false) == null:
		_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS[weapon_id])

	return root


# Validate the entire detached scene, including the root and siblings after a valid mesh.
static func _prepare_visual(root: Node3D, local_view: bool) -> bool:
	var has_geometry := false
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is CollisionObject3D or node is CollisionShape3D or node is CollisionPolygon3D:
			return false
		if node is Node3D and not node.transform.is_finite():
			return false
		if node is GeometryInstance3D:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if local_view:
				node.layers = PBR.VIEWMODEL_LAYER
		if node is MeshInstance3D and node.mesh and node.mesh.get_surface_count() > 0:
			var bounds: AABB = node.mesh.get_aabb()
			if not bounds.is_finite():
				return false
			has_geometry = has_geometry or bounds.has_surface()
		pending.append_array(node.get_children())
	return has_geometry


# ------------------------------------------------------------------------------
# Weapon Builders
# ------------------------------------------------------------------------------

## [1] AR-15: Dark tactical carbine with ventilated handguard, angled STANAG mag,
## top rail, and an open reflex red-dot optic with glowing crimson dot.
## Sight center: (0.0, 0.082, 0.002)
static func _build_ar15() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_ar15"

	var gunmetal := _make_mat(Color(0.14, 0.15, 0.17), 0.78, 0.36)
	var steel := _make_mat(Color(0.24, 0.26, 0.30), 0.88, 0.28)
	var polymer := _make_mat(Color(0.08, 0.09, 0.10), 0.15, 0.74)
	var red_dot := _make_emissive_mat(Color(1.0, 0.12, 0.12), Color(1.0, 0.08, 0.08), 5.5)

	# Upper & lower receivers
	_add_box(root, Vector3(0.048, 0.044, 0.22), Vector3(0.0, 0.014, 0.02), gunmetal, Vector3.ZERO, "UpperReceiver")
	_add_box(root, Vector3(0.044, 0.042, 0.16), Vector3(0.0, -0.020, 0.03), gunmetal, Vector3.ZERO, "LowerReceiver")
	_add_box(root, Vector3(0.008, 0.016, 0.065), Vector3(0.025, 0.016, -0.01), steel, Vector3.ZERO, "DustCover")
	_add_box(_pivot(root, "Action"), Vector3(0.032, 0.010, 0.028), Vector3(0.0, 0.034, 0.135), steel, Vector3.ZERO, "ChargingHandle")

	# Full-length top Picatinny rail
	_add_box(root, Vector3(0.024, 0.010, 0.38), Vector3(0.0, 0.040, -0.08), steel, Vector3.ZERO, "TopRail")

	# Ventilated M-LOK / quad-rail handguard
	# Leave genuine gaps between the webs, exposing the inner barrel.
	_add_cylinder(root, 0.012, 0.012, 0.25, Vector3(0, 0.012, -0.21), steel, Vector3(-90, 0, 0))
	for y in [-0.006, 0.028]:
		_add_box(root, Vector3(0.052, 0.018, 0.24), Vector3(0, y, -0.21), gunmetal)
	for i in 7:
		_add_box(root, Vector3(0.052, 0.024, 0.012), Vector3(0, 0.01, -0.096 - i * 0.038), gunmetal)
	_add_box(root, Vector3(0.022, 0.010, 0.22), Vector3(0, -0.018, -0.21), polymer)

	# Barrel, gas block, and fluted flash hider (rotated -90 deg on X so cylinder points along -Z)
	_add_cylinder(root, 0.011, 0.011, 0.20, Vector3(0.0, 0.014, -0.38), steel, Vector3(-90.0, 0.0, 0.0), 16, "Barrel")
	_add_box(root, Vector3(0.020, 0.024, 0.024), Vector3(0.0, 0.024, -0.34), steel, Vector3.ZERO, "GasBlock")
	_add_cylinder(root, 0.015, 0.014, 0.055, Vector3(0.0, 0.014, -0.495), gunmetal, Vector3(-90.0, 0.0, 0.0), 16, "FlashHider")
	_add_cylinder(root, 0.0165, 0.0165, 0.010, Vector3(0.0, 0.014, -0.515), steel, Vector3(-90.0, 0.0, 0.0), 16, "FlashHiderRing")

	_magazine(root, Vector3(0, -0.035, -0.035), 0.026, 0.062, 0.14, 0.45, steel, polymer)

	# Trigger guard & ergonomic pistol grip
	_add_box(root, Vector3(0.018, 0.006, 0.055), Vector3(0.0, -0.052, 0.045), gunmetal, Vector3.ZERO, "TriggerGuard")
	_add_box(root, Vector3(0.032, 0.105, 0.044), Vector3(0.0, -0.082, 0.102), polymer, Vector3(-22.0, 0.0, 0.0), "PistolGrip")

	# Buffer tube & collapsible tactical buttstock
	_add_cylinder(root, 0.016, 0.016, 0.16, Vector3(0.0, 0.016, 0.20), gunmetal, Vector3(-90.0, 0.0, 0.0), 16, "BufferTube")
	_add_box(root, Vector3(0.040, 0.095, 0.12), Vector3(0.0, -0.008, 0.265), polymer, Vector3.ZERO, "Buttstock")
	_add_box(root, Vector3(0.042, 0.102, 0.018), Vector3(0.0, -0.010, 0.328), polymer, Vector3.ZERO, "Buttpad")

	# Reflex red-dot optic with open sight window + glowing crimson reticle dot
	_add_box(root, Vector3(0.030, 0.018, 0.052), Vector3(0.0, 0.052, 0.01), gunmetal, Vector3.ZERO, "OpticMount")
	_add_box(root, Vector3(0.036, 0.008, 0.060), Vector3(0.0, 0.063, 0.01), gunmetal, Vector3.ZERO, "OpticBase")
	_add_box(root, Vector3(0.006, 0.034, 0.056), Vector3(-0.017, 0.082, 0.01), gunmetal, Vector3.ZERO, "OpticLeft")
	_add_box(root, Vector3(0.006, 0.034, 0.056), Vector3(0.017, 0.082, 0.01), gunmetal, Vector3.ZERO, "OpticRight")
	_add_box(root, Vector3(0.040, 0.006, 0.056), Vector3(0.0, 0.100, 0.01), gunmetal, Vector3.ZERO, "OpticTop")
	_sight_wear(root, Vector3(-0.012, 0.1025, 0.0375), 0.013)
	_add_sphere(root, 0.0022, Vector3(0.0, 0.082, 0.002), red_dot, Vector3.ONE, "RedDotReticle")

	# Blue anti-reflective glass, raised rail teeth and beveled edge highlights.
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.20, 0.68, 0.87, 0.24)
	_add_box(root, Vector3(0.028, 0.030, 0.001), Vector3(0, 0.082, -0.012), glass)
	for tooth in 15:
		_add_box(root, Vector3(0.03, 0.005, 0.009), Vector3(0, 0.047, 0.095 - tooth * 0.025), gunmetal)
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(0.006, 0.006, 0.218), Vector3(side * 0.023, 0.034, 0.02), steel, Vector3(0, 0, 45))
		_add_box(root, Vector3(0.004, 0.009, 0.035), Vector3(side * 0.014, 0.014, -0.492), polymer)
	_ring(root, Vector3(0, 0.082, 0.003), 0.008, 0.00055, red_dot)
	for side in [-1, 1]:
		_add_box(root, Vector3(0.009, 0.009, 0.052), Vector3(side * 0.015, 0.096, 0.01), steel, Vector3(0, 0, 45))
		_add_cylinder(root, 0.005, 0.005, 0.004, Vector3(side * 0.021, 0.059, 0.024), steel, Vector3(0, 0, 90), 6)
	_case_exit(root, Vector3(0.031, 0.016, -0.01))
	_gloves(root, "PistolGrip", Vector3(0, 0.006, -0.213))
	_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS["ar15"])
	return root


## [2] MP5: Compact close-quarters SMG with ribbed foregrip, curved banana mag,
## shrouded suppressor barrel, collapsible twin-rail stock, and tritium sights.
## Sight center: (0.0, 0.058, -0.224)
static func _build_mp5(local := false) -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_mp5"

	var gunmetal := _make_mat(Color(0.11, 0.12, 0.14), 0.76, 0.38)
	var steel := _make_mat(Color(0.21, 0.23, 0.26), 0.86, 0.30)
	var polymer := _make_mat(Color(0.07, 0.08, 0.09), 0.12, 0.78)
	var tritium := _make_emissive_mat(Color(0.25, 1.0, 0.45), Color(0.18, 1.0, 0.38), 4.5)

	# Compact receiver & upper cocking tube
	_add_cylinder(root, 0.022, 0.022, 0.22, Vector3(0.0, 0.022, 0.0), gunmetal, Vector3(-90.0, 0.0, 0.0), 16, "UpperTube")
	_add_box(root, Vector3(0.044, 0.048, 0.21), Vector3(0.0, -0.006, 0.01), gunmetal, Vector3.ZERO, "ReceiverBody")
	_add_cylinder(root, 0.012, 0.012, 0.14, Vector3(0.0, 0.034, -0.15), steel, Vector3(-90.0, 0.0, 0.0), 14, "CockingTube")

	# Ribbed tactical foregrip / handguard
	_add_box(root, Vector3(0.048, 0.046, 0.15), Vector3(0.0, 0.002, -0.16), polymer, Vector3.ZERO, "Foregrip")
	for z_rib in [-0.105, -0.135, -0.165, -0.195]:
		_add_box(root, Vector3(0.052, 0.049, 0.010), Vector3(0.0, 0.002, z_rib), polymer)

	# Cylindrical suppressor / shrouded barrel
	_add_cylinder(root, 0.021, 0.021, 0.022, Vector3(0.0, 0.012, -0.24), steel, Vector3(-90.0, 0.0, 0.0), 16, "BarrelCollar")
	_add_cylinder(root, 0.019, 0.019, 0.19, Vector3(0.0, 0.012, -0.325), gunmetal, Vector3(-90.0, 0.0, 0.0), 18, "Suppressor")

	_magazine(root, Vector3(0, -0.025, -0.058), 0.022, 0.034, 0.16, 0.73, steel, polymer)

	# Pistol grip & trigger guard
	_add_box(root, Vector3(0.018, 0.006, 0.045), Vector3(0.0, -0.044, 0.025), polymer, Vector3.ZERO, "TriggerGuard")
	_add_box(root, Vector3(0.030, 0.095, 0.040), Vector3(0.0, -0.072, 0.072), polymer, Vector3(-20.0, 0.0, 0.0), "PistolGrip")

	# Collapsible twin-rail stock
	_add_box(root, Vector3(0.006, 0.010, 0.16), Vector3(-0.024, 0.006, 0.185), steel, Vector3.ZERO, "StockRailLeft")
	_add_box(root, Vector3(0.006, 0.010, 0.16), Vector3(0.024, 0.006, 0.185), steel, Vector3.ZERO, "StockRailRight")
	_add_box(root, Vector3(0.048, 0.088, 0.020), Vector3(0.0, -0.008, 0.265), polymer, Vector3.ZERO, "Buttplate")

	# Rear drum sight with glowing tritium dots
	_add_box(root, Vector3(0.028, 0.016, 0.024), Vector3(0.0, 0.048, 0.075), steel, Vector3.ZERO, "RearSightBase")
	_sight_wear(root, Vector3(-0.012, 0.055, 0.0865), 0.004)
	_add_sphere(root, 0.0022, Vector3(-0.009, 0.056, 0.087), tritium)
	_add_sphere(root, 0.0022, Vector3(0.009, 0.056, 0.087), tritium)

	# Hooded front sight + glowing tritium front post
	_add_box(root, Vector3(0.016, 0.024, 0.018), Vector3(0.0, 0.044, -0.225), steel, Vector3.ZERO, "FrontSightBase")
	_add_box(root, Vector3(0.004, 0.022, 0.014), Vector3(-0.010, 0.058, -0.225), steel)
	_add_box(root, Vector3(0.004, 0.022, 0.014), Vector3(0.010, 0.058, -0.225), steel)
	_add_box(root, Vector3(0.024, 0.004, 0.014), Vector3(0.0, 0.068, -0.225), steel)
	_add_box(root, Vector3(0.003, 0.012, 0.004), Vector3(0.0, 0.054, -0.225), steel)
	_add_sphere(root, 0.0022, Vector3(0.0, 0.059, -0.224), tritium, Vector3.ONE, "FrontTritiumDot")

	for i in 6:
		_ring(root, Vector3(0, 0.012, -0.278 - i * 0.023), 0.019, 0.0013, steel)
	var handle := _pivot(root, "Action") if local else root
	_add_box(handle, Vector3(0.034, 0.01, 0.014), Vector3(-0.021, 0.034, -0.14), steel, Vector3(0, -18, 0))
	_add_box(root, Vector3(0.007, 0.016, 0.046), Vector3(0.021, 0.016, -0.02), polymer)
	_case_exit(root, Vector3(0.026, 0.016, -0.02))
	if local:
		# Collapse the rails for eye relief and leave the rear notch clear.
		for side in ["StockRailLeft", "StockRailRight"]:
			var rail: MeshInstance3D = root.get_node(side)
			rail.position.z -= .044
			rail.scale.z = .45
		root.get_node("Buttplate").position.z -= .088
		root.get_node("Buttplate").position.y = -.026
		for i in 9:
			_add_box(root, Vector3(.039, .003, .003), Vector3(0, -.057+i*.008, .187), polymer)
		# The handle stays forward during automatic fire. The recessed bolt cycles independently.
		var bolt := _pivot(root, "Bolt")
		_add_box(bolt, Vector3(.003, .012, .042), Vector3(.025, .016, -.02), steel)
		_add_box(handle, Vector3(.019, .015, .021), Vector3(-.037, .034, -.137), polymer, Vector3.ZERO, "Latch")
		for i in 4:
			_add_box(handle, Vector3(.002, .010, .018), Vector3(-.044+i*.004, .039, -.137), steel)
		_add_box(root, Vector3(.034, .024, .049), Vector3(0, -.034, -.058), gunmetal)
		_add_box(root, Vector3(.038, .005, .052), Vector3(0, -.042, -.058), steel, Vector3.ZERO, "MagWellLip")
		_add_box(root, Vector3(.006, .018, .008), Vector3(0, -.035, .025), steel, Vector3(-20, 0, 0))
		for side in [-1, 1]:
			_add_box(root, Vector3(.004, .009, .16), Vector3(.022*side, .003, .013), steel)
			for z in [-.074, .081]:
				_add_cylinder(root, .004, .004, .006, Vector3(.023*side, -.014, z), steel, Vector3(0, 0, 90))
		for dot in root.get_children():
			if dot is MeshInstance3D and dot.material_override == tritium:
				if dot.name == "FrontTritiumDot":
					dot.position.y = .058
				else:
					dot.scale = Vector3.ONE * .58
		_pivot(root, "Sight").position = Vector3(0, .058, -.224)
		_pivot(root, "MagWell").position = Vector3(0, -.046, -.058)
	else:
		_gloves(root, "PistolGrip", Vector3(0, 0.002, -0.166))
	_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS["mp5"])
	return root


## [3] 1911 .45: Iconic heavy sidearm with brushed-steel slide, dark frame,
## angled walnut/polymer grip panels, and glowing 3-dot tritium iron sights.
## Sight center: (0.0, 0.052, -0.118)
static func _build_pistol_1911(local := false) -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_pistol_1911"

	var brushed_steel := _make_mat(Color(0.68, 0.71, 0.75), 0.92, 0.22)
	var dark_frame := _make_mat(Color(0.14, 0.15, 0.17), 0.80, 0.36)
	var grip_wood := _make_mat(Color(0.24, 0.14, 0.09), 0.08, 0.68)
	var tritium := _make_emissive_mat(Color(0.25, 1.0, 0.45), Color(0.18, 1.0, 0.38), 4.8)

	# Brushed-steel slide with rounded crown & recessed ejection port
	var action := _pivot(root, "Action")
	_add_box(action, Vector3(0.032, 0.034, 0.215), Vector3(0.0, 0.022, -0.025), brushed_steel, Vector3.ZERO, "Slide")
	_add_cylinder(action, 0.0155, 0.0155, 0.215, Vector3(0.0, 0.034, -0.025), brushed_steel, Vector3(-90.0, 0.0, 0.0), 16, "SlideCrown")
	_add_box(action, Vector3(0.010, 0.012, 0.038), Vector3(0.013, 0.030, -0.015), dark_frame, Vector3.ZERO, "EjectionPort")

	# Barrel tip & dark lower frame
	# Keep the muzzle face fixed. The local slide exposes 38 mm more barrel
	# at lock, so carry the tube back into the receiver at full travel.
	var length := .095 if local else .024
	_add_cylinder(root, .0085, .0085, length, Vector3(0, .024, -.150 + length * .5),
			dark_frame, Vector3(-90, 0, 0), 14, "BarrelTip")
	_add_box(root, Vector3(0.030, 0.024, 0.185), Vector3(0.0, -0.004, -0.010), dark_frame, Vector3.ZERO, "Frame")

	# Trigger guard, trigger, and rear hammer
	if local:
		# Leave room between the frame and guard for the gloved fingertip.
		_add_box(root, Vector3(.015, .004, .063), Vector3(0, -.042, .001), dark_frame, Vector3.ZERO, "TriggerGuard")
		_add_box(root, Vector3(.015, .029, .005), Vector3(0, -.028, -.028), dark_frame, Vector3.ZERO, "GuardFront")
		_add_box(root, Vector3(.009, .022, .008), Vector3(0, -.026, .011), brushed_steel, Vector3.ZERO, "Trigger")
	else:
		_add_box(root, Vector3(0.016, 0.005, 0.044), Vector3(0.0, -0.036, 0.008), dark_frame)
		_add_box(root, Vector3(0.016, 0.022, 0.005), Vector3(0.0, -0.024, -0.012), dark_frame)
		_add_box(root, Vector3(0.006, 0.016, 0.008), Vector3(0.0, -0.022, 0.012), brushed_steel, Vector3(10.0, 0.0, 0.0), "Trigger")
	_add_box(root, Vector3(0.008, 0.016, 0.016), Vector3(0.0, 0.022, 0.088), brushed_steel, Vector3(25.0, 0.0, 0.0), "Hammer")

	# Angled grip & dark walnut/polymer side panels
	_add_box(root, Vector3(0.028, 0.105, 0.046), Vector3(0.0, -0.062, 0.056), dark_frame, Vector3(-18.0, 0.0, 0.0), "GripFrame")
	_add_box(root, Vector3(0.006, 0.086, 0.038), Vector3(-0.015, -0.062, 0.056), grip_wood, Vector3(-18.0, 0.0, 0.0), "GripPanelLeft")
	_add_box(root, Vector3(0.006, 0.086, 0.038), Vector3(0.015, -0.062, 0.056), grip_wood, Vector3(-18.0, 0.0, 0.0), "GripPanelRight")

	if local:
		# Recessed firing pin plate and hammer spur on the rear face.
		_add_box(action, Vector3(.019,.022,.003), Vector3(0,.032,.083), dark_frame)
		_add_cylinder(action,.004,.004,.003,Vector3(0,.034,.085),brushed_steel,Vector3(90,0,0))
		var hammer := root.get_node("Hammer") as Node3D
		hammer.position = Vector3(0, .008, .093)
		hammer.rotation_degrees.x = 55
		_add_box(hammer, Vector3(.014,.005,.012), Vector3(0,.009,0), dark_frame)
		# All three blades ride the slide. The rear gap leaves daylight at full stroke.
		for side in [-1, 1]:
			_add_box(action, Vector3(.009,.012,.012), Vector3(.008*side,.051,.07), dark_frame)
			_add_sphere(action, .001, Vector3(.008*side,.053,.076), tritium)
		_add_box(action, Vector3(.005,.012,.009), Vector3(0,.051,-.122), dark_frame)
		_add_sphere(action, .0016, Vector3(0,.054,-.117), tritium, Vector3.ONE, "FrontTritiumDot")
		_pivot(action, "Sight").position = Vector3(0,.054,-.117)
		_case_exit(action, Vector3(.02,.03,-.015))
		_pivot(root, "MagWell").position = Vector3(0,-.112,.072)
		var mag := _pivot(root, "Magazine")
		_add_box(mag, Vector3(.016,.092,.029), Vector3(0,-.07,.059), brushed_steel, Vector3(-18,0,0))
		_add_box(mag, Vector3(.031,.008,.044), Vector3(0,-.115,.073), dark_frame, Vector3(-18,0,0))
	else:
		# Glowing 3-dot tritium iron sights
		_sight_wear(root, Vector3(-0.008, 0.0546, 0.0745), 0.006)
		_add_box(root, Vector3(0.007, 0.010, 0.010), Vector3(-0.008, 0.050, 0.070), dark_frame)
		_add_box(root, Vector3(0.007, 0.010, 0.010), Vector3(0.008, 0.050, 0.070), dark_frame)
		_add_sphere(root, 0.0020, Vector3(-0.008, 0.052, 0.076), tritium)
		_add_sphere(root, 0.0020, Vector3(0.008, 0.052, 0.076), tritium)
		_add_box(root, Vector3(0.004, 0.011, 0.010), Vector3(0.0, 0.050, -0.122), dark_frame)
		_add_sphere(root, 0.0022, Vector3(0.0, 0.052, -0.118), tritium, Vector3.ONE, "FrontTritiumDot")

	for side in [-1, 1]:
		for i in 9:
			_add_box(action if local else root, Vector3(0.002, 0.024, 0.002), Vector3(side * 0.016, 0.022, 0.04 + i * 0.004), dark_frame, Vector3(-17, 0, 0))
		for y in [-0.092, -0.032]:
			_add_cylinder(root, 0.004, 0.004, 0.003, Vector3(side * 0.018, y, 0.056 - (y + 0.062) * 0.32), brushed_steel, Vector3(0, 0, 90), 8)
	if not local:
		_case_exit(root, Vector3(0.02, 0.03, -0.015))
		_gloves(root, "GripFrame")
	_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS["pistol_1911"])
	return root


## [4] RPG-7: Heavy anti-armor launcher with flared exhaust cone, wood heatshield,
## protruding tapered warhead with glowing red band, dual grips, and side optic.
## Sight center (side PGO-7 optic): (-0.058, 0.068, -0.03)
static func _build_rpg7() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_rpg7"

	var olive_metal := _make_mat(Color(0.24, 0.29, 0.20), 0.45, 0.52)
	var gunmetal := _make_mat(Color(0.16, 0.18, 0.20), 0.78, 0.38)
	var wood_shield := _make_mat(Color(0.32, 0.19, 0.11), 0.10, 0.68)
	var warhead_red := _make_mat(Color(0.92, 0.14, 0.12), 0.30, 0.35, Color(0.85, 0.12, 0.08), 2.0)
	var optic_glow := _make_emissive_mat(Color(1.0, 0.35, 0.15), Color(1.0, 0.30, 0.10), 3.8)

	# Main launch tube, wooden heatshield, front collar, and flared rear exhaust cone
	_add_cylinder(root, 0.032, 0.032, 0.68, Vector3(0.0, 0.0, 0.02), gunmetal, Vector3(-90.0, 0.0, 0.0), 18, "LaunchTube")
	_add_cylinder(root, 0.038, 0.038, 0.26, Vector3(0.0, 0.0, 0.04), wood_shield, Vector3(-90.0, 0.0, 0.0), 18, "Heatshield")
	_add_cylinder(root, 0.038, 0.038, 0.035, Vector3(0.0, 0.0, -0.32), gunmetal, Vector3(-90.0, 0.0, 0.0), 18, "FrontCollar")
	# Rotated -90 deg on X: top_radius faces -Z (front), bottom_radius faces +Z (rear flare)
	_add_cylinder(root, 0.032, 0.054, 0.16, Vector3(0.0, 0.0, 0.42), gunmetal, Vector3(-90.0, 0.0, 0.0), 18, "ExhaustCone")

	# Tapered PG-7V warhead protruding from the front of the tube
	_add_cylinder(root, 0.024, 0.024, 0.07, Vector3(0.0, 0.0, -0.36), olive_metal, Vector3(-90.0, 0.0, 0.0), 16, "WarheadNeck")
	_add_cylinder(root, 0.056, 0.024, 0.10, Vector3(0.0, 0.0, -0.44), olive_metal, Vector3(-90.0, 0.0, 0.0), 18, "WarheadRearCone")
	_add_cylinder(root, 0.0575, 0.0575, 0.022, Vector3(0.0, 0.0, -0.495), warhead_red, Vector3(-90.0, 0.0, 0.0), 18, "WarheadRedBand")
	_add_cylinder(root, 0.010, 0.056, 0.14, Vector3(0.0, 0.0, -0.57), olive_metal, Vector3(-90.0, 0.0, 0.0), 18, "WarheadNoseCone")
	_add_cylinder(root, 0.008, 0.008, 0.045, Vector3(0.0, 0.0, -0.655), gunmetal, Vector3(-90.0, 0.0, 0.0), 12, "WarheadFuse")

	# Dual forward/rear grips
	_add_box(root, Vector3(0.028, 0.11, 0.038), Vector3(0.0, -0.075, -0.14), wood_shield, Vector3(-16.0, 0.0, 0.0), "FrontGrip")
	_add_box(root, Vector3(0.028, 0.10, 0.036), Vector3(0.0, -0.072, 0.12), wood_shield, Vector3(10.0, 0.0, 0.0), "RearGrip")

	# Side-mounted PGO-7 optical sight
	_add_box(root, Vector3(0.038, 0.016, 0.045), Vector3(-0.042, 0.025, -0.06), gunmetal, Vector3.ZERO, "OpticBracket")
	_add_box(root, Vector3(0.016, 0.048, 0.040), Vector3(-0.058, 0.048, -0.06), gunmetal, Vector3.ZERO, "OpticRiser")
	_sight_wear(root, Vector3(-0.0655, 0.052, -0.0405), 0.002)
	_add_cylinder(root, 0.018, 0.018, 0.13, Vector3(-0.058, 0.068, -0.06), olive_metal, Vector3(-90.0, 0.0, 0.0), 16, "SideOptic")
	_add_sphere(root, 0.0030, Vector3(-0.058, 0.068, 0.010), optic_glow, Vector3.ONE, "OpticReticle")

	for z in [-0.083, 0.04, 0.161]:
		_ring(root, Vector3(0, 0, z), 0.038, 0.003, gunmetal)
		_add_box(root, Vector3(0.012, 0.016, 0.013), Vector3(-0.038, 0, z), olive_metal)
	_ring(root, Vector3(-0.058, 0.068, 0.006), 0.018, 0.003, gunmetal)
	_add_sphere(root, 0.015, Vector3(-0.058, 0.068, 0.006), _make_mat(Color("123847"), 0.58, 0.1), Vector3(1, 1, 0.16))
	_gloves(root, "RearGrip", Vector3.ZERO, "FrontGrip")
	_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS["rpg7"])
	return root


## [5] Frag Grenade: Segmented olive canister body, metallic fuse assembly,
## curved safety spoon, and pull ring.
static func _build_frag() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_frag"

	var olive_body := _make_mat(Color(0.20, 0.30, 0.18), 0.35, 0.58)
	var dark_seam := _make_mat(Color(0.11, 0.16, 0.10), 0.40, 0.62)
	var metal_fuse := _make_mat(Color(0.58, 0.62, 0.66), 0.85, 0.32)
	var spoon_mat := _make_mat(Color(0.30, 0.34, 0.28), 0.72, 0.40)
	var yellow_band := _make_mat(Color(0.90, 0.74, 0.15), 0.25, 0.45, Color(0.60, 0.45, 0.05), 0.6)

	# Segmented canister body
	_add_sphere(root, 0.048, Vector3.ZERO, olive_body, Vector3(0.95, 1.18, 0.95), "CanisterBody")
	_add_cylinder(root, 0.045, 0.045, 0.007, Vector3(0.0, -0.024, 0.0), dark_seam, Vector3.ZERO, 16)
	_add_cylinder(root, 0.048, 0.048, 0.007, Vector3(0.0, 0.0, 0.0), dark_seam, Vector3.ZERO, 16)
	_add_cylinder(root, 0.045, 0.045, 0.007, Vector3(0.0, 0.024, 0.0), dark_seam, Vector3.ZERO, 16)
	_add_box(root, Vector3(0.094, 0.088, 0.007), Vector3.ZERO, dark_seam)
	_add_box(root, Vector3(0.007, 0.088, 0.094), Vector3.ZERO, dark_seam)
	_add_cylinder(root, 0.030, 0.030, 0.009, Vector3(0.0, 0.048, 0.0), yellow_band, Vector3.ZERO, 16, "ExplosiveBand")

	# Metallic fuse neck & striker head
	_add_cylinder(root, 0.017, 0.017, 0.026, Vector3(0.0, 0.064, 0.0), metal_fuse, Vector3.ZERO, 14, "FuseNeck")
	_add_box(root, Vector3(0.024, 0.018, 0.028), Vector3(0.0, 0.080, 0.004), metal_fuse, Vector3.ZERO, "FuseHead")

	# Curved safety spoon
	_add_box(root, Vector3(0.018, 0.006, 0.022), Vector3(0.018, 0.084, 0.004), spoon_mat, Vector3(0.0, 0.0, -25.0), "SpoonTop")
	_add_box(root, Vector3(0.006, 0.072, 0.018), Vector3(0.048, 0.040, 0.004), spoon_mat, Vector3(0.0, 0.0, 12.0), "SpoonLever")
	_add_box(root, Vector3(0.006, 0.024, 0.016), Vector3(0.044, -0.004, 0.004), spoon_mat, Vector3(0.0, 0.0, -18.0), "SpoonTip")

	# Pull pin & pull ring
	_add_cylinder(root, 0.003, 0.003, 0.030, Vector3(-0.014, 0.078, 0.004), metal_fuse, Vector3(0.0, 0.0, 90.0), 10, "PullPin")
	_add_pull_ring(root, Vector3(-0.038, 0.074, 0.004), 0.015, metal_fuse)

	return root


## [6] Flashbang: Perforated steel stun canister with silver & glowing blue
## tactical bands, top fuse assembly, safety spoon, and pull pin.
static func _build_flashbang() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_flashbang"

	var steel_body := _make_mat(Color(0.62, 0.66, 0.72), 0.88, 0.28)
	var dark_port := _make_mat(Color(0.08, 0.09, 0.11), 0.50, 0.65)
	var blue_band := _make_mat(Color(0.15, 0.55, 1.0), 0.35, 0.30, Color(0.12, 0.52, 1.0), 2.6)
	var metal_cap := _make_mat(Color(0.24, 0.26, 0.30), 0.85, 0.35)
	var silver_trim := _make_mat(Color(0.85, 0.88, 0.92), 0.94, 0.18)

	# Main steel cylinder & top/bottom caps
	_add_cylinder(root, 0.030, 0.030, 0.118, Vector3.ZERO, steel_body, Vector3.ZERO, 18, "CanisterBody")
	_add_cylinder(root, 0.032, 0.032, 0.014, Vector3(0.0, 0.056, 0.0), metal_cap, Vector3.ZERO, 18, "TopCap")
	_add_cylinder(root, 0.032, 0.032, 0.014, Vector3(0.0, -0.056, 0.0), metal_cap, Vector3.ZERO, 18, "BottomCap")

	# Perforation blast ports (upper and lower radial rings)
	for row_y in [0.032, -0.030]:
		for i in range(6):
			var angle := deg_to_rad(float(i) * 60.0)
			var port_pos := Vector3(cos(angle) * 0.029, row_y, sin(angle) * 0.029)
			_add_sphere(root, 0.0055, port_pos, dark_port)

	# Glowing blue tactical band framed by bright silver rings
	_add_cylinder(root, 0.0315, 0.0315, 0.016, Vector3(0.0, 0.004, 0.0), blue_band, Vector3.ZERO, 18, "BlueTacticalBand")
	_add_cylinder(root, 0.0312, 0.0312, 0.006, Vector3(0.0, 0.016, 0.0), silver_trim, Vector3.ZERO, 18)
	_add_cylinder(root, 0.0312, 0.0312, 0.006, Vector3(0.0, -0.008, 0.0), silver_trim, Vector3.ZERO, 18)

	# Top fuse, safety spoon, and pull pin
	_add_cylinder(root, 0.014, 0.014, 0.022, Vector3(0.0, 0.072, 0.0), metal_cap, Vector3.ZERO, 14, "FuseNeck")
	_add_box(root, Vector3(0.020, 0.014, 0.024), Vector3(0.0, 0.086, 0.0), metal_cap, Vector3.ZERO, "FuseHead")
	_add_box(root, Vector3(0.016, 0.005, 0.020), Vector3(0.015, 0.090, 0.0), silver_trim, Vector3(0.0, 0.0, -20.0), "SpoonTop")
	_add_box(root, Vector3(0.005, 0.076, 0.016), Vector3(0.036, 0.044, 0.0), silver_trim, Vector3(0.0, 0.0, 5.0), "SpoonLever")
	_add_cylinder(root, 0.0028, 0.0028, 0.026, Vector3(-0.012, 0.084, 0.0), silver_trim, Vector3(0.0, 0.0, 90.0), 10, "PullPin")
	_add_pull_ring(root, Vector3(-0.034, 0.080, 0.0), 0.013, silver_trim)

	return root


## [7] M870 Tactical Shotgun: Twin-tube barrel + underbarrel magazine tube,
## ribbed pump forend, gunmetal receiver, ghost-ring tritium sights, and stock.
## Sight center: (0.0, 0.056, -0.495)
static func _build_shotgun_m870() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_shotgun_m870"

	var gunmetal_dark: StandardMaterial3D = _make_mat(Color(0.11, 0.13, 0.17), 0.35, 0.68)  # #1C222C
	var gunmetal: StandardMaterial3D = _make_mat(Color(0.18, 0.21, 0.25), 0.80, 0.34)       # #2E3540
	var chrome: StandardMaterial3D = _make_mat(Color(0.62, 0.66, 0.72), 0.90, 0.24)         # #9EA8B8
	var cyan_tritium: StandardMaterial3D = _make_emissive_mat(
		Color(0.55, 0.85, 1.0), Color(0.55, 0.85, 1.0), 4.6
	)  # #8CD9FF
	var amber_bead: StandardMaterial3D = _make_emissive_mat(
		Color(1.0, 0.78, 0.35), Color(1.0, 0.78, 0.35), 4.8
	)  # #FFC759

	# Heavy gunmetal receiver, recessed ejection port, and chrome bolt face
	_add_box(root, Vector3(0.050, 0.056, 0.21), Vector3(0.0, 0.012, 0.01), gunmetal, Vector3.ZERO, "Receiver")
	_add_box(root, Vector3(0.008, 0.022, 0.068), Vector3(0.023, 0.018, -0.015), chrome, Vector3.ZERO, "BoltCarrier")
	_add_box(root, Vector3(0.024, 0.008, 0.14), Vector3(0.0, 0.044, -0.01), gunmetal_dark, Vector3.ZERO, "TopRail")

	# Twin-tube front: upper 12-gauge barrel + underbarrel tubular magazine
	_add_cylinder(root, 0.0145, 0.0145, 0.48, Vector3(0.0, 0.024, -0.31), gunmetal, Vector3(-90.0, 0.0, 0.0), 18, "Barrel")
	_add_cylinder(root, 0.0165, 0.0165, 0.022, Vector3(0.0, 0.024, -0.545), gunmetal_dark, Vector3(-90.0, 0.0, 0.0), 18, "MuzzleCrown")
	_add_cylinder(root, 0.0135, 0.0135, 0.43, Vector3(0.0, -0.006, -0.285), gunmetal_dark, Vector3(-90.0, 0.0, 0.0), 16, "MagTube")
	_add_cylinder(root, 0.015, 0.015, 0.018, Vector3(0.0, -0.006, -0.50), chrome, Vector3(-90.0, 0.0, 0.0), 16, "MagTubeCap")
	# Chrome barrel-to-magazine clamp near the muzzle
	_add_box(root, Vector3(0.036, 0.056, 0.026), Vector3(0.0, 0.009, -0.455), chrome, Vector3.ZERO, "TubeClamp")

	# Ribbed tactical pump forend wrapping the underbarrel magazine tube
	var action := _pivot(root, "Action")
	_add_cylinder(action, 0.024, 0.024, 0.19, Vector3(0.0, -0.006, -0.26), gunmetal_dark, Vector3(-90.0, 0.0, 0.0), 16, "PumpForend")
	var pump_ribs: Array[float] = [-0.190, -0.218, -0.246, -0.274, -0.302, -0.330]
	for z_rib: float in pump_ribs:
		_add_cylinder(action, 0.0265, 0.0265, 0.010, Vector3(0.0, -0.006, z_rib), gunmetal, Vector3(-90.0, 0.0, 0.0), 16)

	# Trigger guard, angled tactical grip, and full shotgun stock with recoil pad
	_add_box(root, Vector3(0.018, 0.006, 0.055), Vector3(0.0, -0.042, 0.045), gunmetal_dark, Vector3.ZERO, "TriggerGuard")
	_add_box(root, Vector3(0.034, 0.095, 0.044), Vector3(0.0, -0.064, 0.118), gunmetal_dark, Vector3(-28.0, 0.0, 0.0), "StockGrip")
	_add_box(root, Vector3(0.042, 0.072, 0.21), Vector3(0.0, -0.022, 0.235), gunmetal_dark, Vector3(-6.0, 0.0, 0.0), "StockBody")
	_add_box(root, Vector3(0.044, 0.096, 0.022), Vector3(0.0, -0.032, 0.342), gunmetal, Vector3.ZERO, "Buttpad")

	# Rear ghost-ring sight with glowing cyan tritium side dots
	_add_box(root, Vector3(0.028, 0.010, 0.022), Vector3(0.0, 0.048, 0.055), gunmetal, Vector3.ZERO, "GhostRingBase")
	_sight_wear(root, Vector3(-0.008, 0.0695, 0.0595), 0.009)
	_add_box(root, Vector3(0.004, 0.020, 0.010), Vector3(-0.011, 0.058, 0.055), gunmetal)
	_add_box(root, Vector3(0.004, 0.020, 0.010), Vector3(0.011, 0.058, 0.055), gunmetal)
	_add_box(root, Vector3(0.026, 0.004, 0.010), Vector3(0.0, 0.068, 0.055), gunmetal)
	_add_sphere(root, 0.0020, Vector3(-0.011, 0.058, 0.061), cyan_tritium, Vector3.ONE, "RearTritiumLeft")
	_add_sphere(root, 0.0020, Vector3(0.011, 0.058, 0.061), cyan_tritium, Vector3.ONE, "RearTritiumRight")

	# Winged front sight post with glowing amber tritium bead
	_add_box(root, Vector3(0.020, 0.016, 0.022), Vector3(0.0, 0.042, -0.50), gunmetal, Vector3.ZERO, "FrontSightBase")
	_add_box(root, Vector3(0.0035, 0.018, 0.014), Vector3(-0.010, 0.054, -0.50), gunmetal)
	_add_box(root, Vector3(0.0035, 0.018, 0.014), Vector3(0.010, 0.054, -0.50), gunmetal)
	_add_box(root, Vector3(0.0035, 0.012, 0.006), Vector3(0.0, 0.052, -0.50), gunmetal)
	_add_sphere(root, 0.0024, Vector3(0.0, 0.058, -0.495), amber_bead, Vector3.ONE, "FrontTritiumBead")

	# Side saddle with exposed red hulls and contrasting brass caps.
	var red := _make_mat(Color("93231e"), 0.08, 0.56)
	var brass := _make_mat(Color("c59038"), 0.84, 0.32)
	_add_box(root, Vector3(0.012, 0.034, 0.124), Vector3(-0.028, 0.009, 0), gunmetal_dark)
	for i in 5:
		var z := 0.048 - i * 0.024
		_add_cylinder(root, 0.01, 0.01, 0.054, Vector3(-0.037, 0.006, z), red)
		_add_cylinder(root, 0.011, 0.011, 0.009, Vector3(-0.037, 0.037, z), brass)
	_add_box(root, Vector3(0.006, 0.018, 0.124), Vector3(-0.046, 0.01, 0), gunmetal)
	_case_exit(root, Vector3(0.029, 0.018, -0.015))
	_gloves(root, "StockGrip", Vector3(0, -0.006, -0.26))
	var muzzle_offset: Vector3 = DEFAULT_MUZZLE_OFFSETS["shotgun_m870"]
	_add_muzzle(root, muzzle_offset)
	return root


## [8] M24 Precision Sniper Rifle: Long fluted barrel + muzzle brake, matte tactical
## stock, bolt handle, top rail, and large sniper scope with cyan objective lens glint.
## Sight center (scope axis): (0.0, 0.088, -0.04)
static func _build_sniper_m24(local := false) -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_sniper_m24"

	var matte_stock: StandardMaterial3D = _make_mat(Color(0.11, 0.13, 0.17), 0.20, 0.78)    # #1C222C
	var gunmetal: StandardMaterial3D = _make_mat(Color(0.18, 0.21, 0.25), 0.82, 0.32)       # #2E3540
	var chrome: StandardMaterial3D = _make_mat(Color(0.62, 0.66, 0.72), 0.92, 0.22)         # #9EA8B8
	var cyan_lens: StandardMaterial3D = _make_mat(
		Color(0.35, 0.68, 0.88), 0.85, 0.12, Color(0.55, 0.85, 1.0), 2.4
	)  # #8CD9FF subtle objective glint
	var crimson_dot: StandardMaterial3D = _make_emissive_mat(
		Color(1.0, 0.16, 0.12), Color(1.0, 0.16, 0.12), 4.0
	)  # #FF2A1F

	# Cylindrical bolt-action receiver & internal box magazine floorplate
	_add_cylinder(root, 0.022, 0.022, 0.22, Vector3(0.0, 0.020, 0.0), gunmetal, Vector3(-90.0, 0.0, 0.0), 18, "ReceiverTube")
	_add_box(root, Vector3(0.032, 0.024, 0.085), Vector3(0.0, -0.032, -0.03), gunmetal, Vector3.ZERO, "InternalMag")

	# Chrome bolt body + protruding right-side tactical bolt handle & knob
	var action := _pivot(root, "Action")
	_add_cylinder(action, 0.011, 0.011, 0.12, Vector3(0.010, 0.024, 0.03), chrome, Vector3(-90.0, 0.0, 0.0), 14, "BoltBody")
	_add_cylinder(action, 0.005, 0.005, 0.052, Vector3(0.034, 0.016, 0.075), chrome, Vector3(0.0, 0.0, 72.0), 12, "BoltHandle")
	_add_sphere(action, 0.011, Vector3(0.060, 0.007, 0.075), matte_stock, Vector3.ONE, "BoltKnob")

	# Long free-floated fluted barrel + slotted tactical muzzle brake
	_add_cylinder(root, 0.0115, 0.0135, 0.54, Vector3(0.0, 0.020, -0.38), gunmetal, Vector3(-90.0, 0.0, 0.0), 18, "FlutedBarrel")
	# Longitudinal fluting ribs along the barrel
	_add_box(root, Vector3(0.026, 0.003, 0.40), Vector3(0.0, 0.020, -0.38), matte_stock, Vector3.ZERO, "BarrelFlutesH")
	_add_box(root, Vector3(0.003, 0.026, 0.40), Vector3(0.0, 0.020, -0.38), matte_stock, Vector3.ZERO, "BarrelFlutesV")
	# Tactical muzzle brake with chrome collar & side baffle vents
	_add_cylinder(root, 0.015, 0.015, 0.014, Vector3(0.0, 0.020, -0.655), chrome, Vector3(-90.0, 0.0, 0.0), 16, "BrakeCollar")
	_add_box(root, Vector3(0.026, 0.022, 0.072), Vector3(0.0, 0.020, -0.698), matte_stock, Vector3.ZERO, "MuzzleBrake")
	_add_box(root, Vector3(0.029, 0.009, 0.014), Vector3(0.0, 0.020, -0.682), gunmetal)
	_add_box(root, Vector3(0.029, 0.009, 0.014), Vector3(0.0, 0.020, -0.712), gunmetal)

	# Matte tactical stock: forend bed, pistol grip swell, cheek riser, buttstock & buttpad
	_add_box(root, Vector3(0.048, 0.044, 0.46), Vector3(0.0, -0.008, -0.09), matte_stock, Vector3.ZERO, "StockForend")
	_add_box(root, Vector3(0.018, 0.006, 0.050), Vector3(0.0, -0.044, 0.050), gunmetal, Vector3.ZERO, "TriggerGuard")
	_add_box(root, Vector3(0.036, 0.088, 0.048), Vector3(0.0, -0.056, 0.130), matte_stock, Vector3(-24.0, 0.0, 0.0), "StockGrip")
	_add_box(root, Vector3(0.044, 0.086, 0.22), Vector3(0.0, -0.016, 0.255), matte_stock, Vector3.ZERO, "Buttstock")
	_add_box(root, Vector3(0.046, 0.024, 0.13), Vector3(0.0, 0.032, 0.245), gunmetal, Vector3.ZERO, "CheekRiser")
	_add_box(root, Vector3(0.046, 0.098, 0.020), Vector3(0.0, -0.018, 0.370), gunmetal, Vector3.ZERO, "Buttpad")

	# Top Picatinny rail + dual heavy scope rings
	_add_box(root, Vector3(0.024, 0.010, 0.20), Vector3(0.0, 0.044, -0.01), gunmetal, Vector3.ZERO, "TopRail")
	_add_box(root, Vector3(0.034, 0.038, 0.022), Vector3(0.0, 0.068, -0.07), gunmetal, Vector3.ZERO, "FrontScopeRing")
	_add_box(root, Vector3(0.034, 0.038, 0.022), Vector3(0.0, 0.068, 0.04), gunmetal, Vector3.ZERO, "RearScopeRing")

	# Large precision sniper scope tube, flared bells, turrets, and cyan objective lens glint
	_add_cylinder(root, 0.018, 0.018, 0.24, Vector3(0.0, 0.088, -0.02), matte_stock, Vector3(-90.0, 0.0, 0.0), 18, "ScopeMainTube")
	_add_cylinder(root, 0.028, 0.018, 0.065, Vector3(0.0, 0.088, -0.155), matte_stock, Vector3(-90.0, 0.0, 0.0), 20, "ScopeObjectiveBell")
	_add_cylinder(root, 0.029, 0.029, 0.028, Vector3(0.0, 0.088, -0.195), gunmetal, Vector3(-90.0, 0.0, 0.0), 20, "ScopeSunshade")
	_add_cylinder(root, 0.024, 0.024, 0.006, Vector3(0.0, 0.088, -0.206), cyan_lens, Vector3(-90.0, 0.0, 0.0), 20, "ObjectiveLensGlint")
	_add_cylinder(root, 0.018, 0.024, 0.075, Vector3(0.0, 0.088, 0.120), matte_stock, Vector3(-90.0, 0.0, 0.0), 18, "ScopeOcularBell")
	_sight_wear(root, Vector3(-0.005, 0.105, 0.157), 0.007)
	# Elevation & windage adjustment turrets
	_add_cylinder(root, 0.011, 0.011, 0.018, Vector3(0.0, 0.112, -0.015), chrome, Vector3.ZERO, 14, "ElevationTurret")
	_add_cylinder(root, 0.010, 0.010, 0.018, Vector3(0.024, 0.088, -0.015), chrome, Vector3(0.0, 0.0, 90.0), 14, "WindageTurret")
	_add_sphere(root, 0.0020, Vector3(0.0, 0.088, 0.05), crimson_dot, Vector3.ONE, "ScopeReticleGlow")

	for z in [0.04, -0.07]:
		_ring(root, Vector3(0, 0.088, z), 0.019, 0.003, gunmetal)
	for i in 5:
		_ring(root, Vector3(0, 0.088, 0.134 + i * 0.006), 0.024, 0.0018, gunmetal)
	if local:
		# Slim the local grip and relieve the underside for the thumb web.
		root.get_node("StockGrip").mesh = _beveled_box(Vector3(.030,.088,.045))
		var stock := root.get_node("Buttstock") as MeshInstance3D
		stock.mesh = _beveled_box(Vector3(.04,.05,.22))
		stock.position.y = .0015
		var finish := matte_stock.duplicate() as StandardMaterial3D
		finish.normal_scale = .22
		finish.uv1_scale = Vector3.ONE * 14
		stock.material_override = finish
		root.get_node("Buttpad").material_override = finish
		_pivot(root, "Sight").position = Vector3(0,.088,.163)
		_pivot(root, "MagWell").position = Vector3(0,-.032,-.03)
		root.get_node("InternalMag").reparent(_pivot(root, "Magazine"), false)
		var coat := ShaderMaterial.new()
		coat.shader = preload("res://assets/realism/optics/ocular.gdshader")
		var glass := MeshInstance3D.new()
		glass.mesh = QuadMesh.new()
		glass.mesh.size = Vector2(.043,.043)
		glass.position = Vector3(0,.088,.16)
		glass.material_override = coat
		glass.layers = 2
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(glass)
		_ring(root, Vector3(0,.088,.161), .0235, .0035, matte_stock)
		_ring(root, Vector3(0,.088,.164), .0215, .0008, chrome)
		for i in 24:
			var angle := TAU * i / 24
			var radial := Vector3.UP.rotated(Vector3.BACK, angle)
			_add_box(root, Vector3(.0015,.001,.014), Vector3(0,.088,.145) + radial*.025,
					gunmetal, Vector3(0,0,rad_to_deg(angle)))
	else:
		var lens := _make_mat(Color("124058"), 0.58, 0.1)
		_add_sphere(root, 0.021, Vector3(0, 0.088, 0.158), lens, Vector3(1, 1, 0.18))
		_add_sphere(root, 0.006, Vector3(-0.009, 0.098, 0.161), cyan_lens, Vector3(1, 0.44, 0.12))
	_case_exit(root, Vector3(0.025, 0.024, 0.005))
	if not local:
		_gloves(root, "StockGrip", Vector3(0, -0.008, -0.216))
	var muzzle_offset: Vector3 = DEFAULT_MUZZLE_OFFSETS["sniper_m24"]
	_add_muzzle(root, muzzle_offset)
	return root


## [9] Phase-40 Plasma Rifle: Angular chrome/gunmetal biomechanical chassis,
## twin cooling fins, glowing cyan plasma chamber, and crimson optic indicator.
## Sight center: (0.0, 0.086, 0.01)
static func _build_plasma_rifle() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_plasma_rifle"

	var dark_chassis: StandardMaterial3D = _make_mat(Color(0.11, 0.13, 0.17), 0.72, 0.36)   # #1C222C
	var gunmetal: StandardMaterial3D = _make_mat(Color(0.18, 0.21, 0.25), 0.84, 0.30)       # #2E3540
	var chrome: StandardMaterial3D = _make_mat(Color(0.62, 0.66, 0.72), 0.94, 0.18)         # #9EA8B8
	var plasma_cyan: StandardMaterial3D = _make_emissive_mat(
		Color(0.55, 0.85, 1.0), Color(0.55, 0.85, 1.0), 5.2
	)  # #8CD9FF
	var crimson_optic: StandardMaterial3D = _make_emissive_mat(
		Color(1.0, 0.16, 0.12), Color(1.0, 0.16, 0.12), 5.5
	)  # #FF2A1F

	# Angular biomechanical main chassis & chrome upper armor shroud
	_add_box(root, Vector3(0.062, 0.058, 0.30), Vector3(0.0, 0.010, -0.02), dark_chassis, Vector3.ZERO, "CoreChassis")
	_add_box(root, Vector3(0.054, 0.024, 0.34), Vector3(0.0, 0.044, -0.05), chrome, Vector3.ZERO, "ChromeUpperShroud")
	_add_box(root, Vector3(0.048, 0.036, 0.26), Vector3(0.0, 0.006, -0.29), gunmetal, Vector3.ZERO, "ForwardCowling")
	# Beveled angular nose cowling plates
	_add_box(root, Vector3(0.046, 0.020, 0.16), Vector3(0.0, 0.034, -0.36), chrome, Vector3(-8.0, 0.0, 0.0), "NoseShroudTop")
	_add_box(root, Vector3(0.040, 0.020, 0.16), Vector3(0.0, -0.018, -0.35), dark_chassis, Vector3(10.0, 0.0, 0.0), "NoseShroudBottom")

	# Glowing cyan plasma containment chamber visible along both flanks & top slot
	_add_cylinder(root, 0.018, 0.018, 0.18, Vector3(0.0, 0.016, -0.10), plasma_cyan, Vector3(-90.0, 0.0, 0.0), 16, "PlasmaChamber")
	_add_box(root, Vector3(0.066, 0.012, 0.15), Vector3(0.0, 0.016, -0.10), plasma_cyan, Vector3.ZERO, "PlasmaSideGlow")
	# Containment ribs framing the glowing chamber
	var rib_positions: Array[float] = [-0.045, -0.085, -0.125, -0.165]
	for z_rib: float in rib_positions:
		_add_box(root, Vector3(0.070, 0.044, 0.012), Vector3(0.0, 0.016, z_rib), gunmetal)

	# Twin lateral cooling fins along the forward accelerator barrel
	var fin_positions: Array[float] = [-0.23, -0.27, -0.31, -0.35, -0.39]
	for z_fin: float in fin_positions:
		_add_box(root, Vector3(0.022, 0.048, 0.010), Vector3(-0.034, 0.016, z_fin), chrome)
		_add_box(root, Vector3(0.022, 0.048, 0.010), Vector3(0.034, 0.016, z_fin), chrome)

	# Dual-prong magnetic plasma emitter rails & glowing accelerator core
	_add_box(root, Vector3(0.010, 0.014, 0.15), Vector3(-0.018, 0.016, -0.49), chrome, Vector3.ZERO, "EmitterRailLeft")
	_add_box(root, Vector3(0.010, 0.014, 0.15), Vector3(0.018, 0.016, -0.49), chrome, Vector3.ZERO, "EmitterRailRight")
	_add_cylinder(root, 0.008, 0.008, 0.16, Vector3(0.0, 0.016, -0.48), plasma_cyan, Vector3(-90.0, 0.0, 0.0), 12, "PlasmaCoreTube")

	# Energy cell pack, ergonomic grip, and compact cybernetic stock
	_add_box(root, Vector3(0.034, 0.125, 0.068), Vector3(0.0, -0.078, -0.06), gunmetal, Vector3(16.0, 0.0, 0.0), "PowerCell")
	_add_box(root, Vector3(0.037, 0.075, 0.012), Vector3(0.0, -0.076, -0.06), plasma_cyan, Vector3(16.0, 0.0, 0.0), "PowerCellStrip")
	_add_box(root, Vector3(0.032, 0.100, 0.044), Vector3(0.0, -0.076, 0.092), dark_chassis, Vector3(-20.0, 0.0, 0.0), "PistolGrip")
	_add_box(root, Vector3(0.044, 0.076, 0.18), Vector3(0.0, -0.002, 0.215), dark_chassis, Vector3.ZERO, "StockBody")
	_add_box(root, Vector3(0.048, 0.014, 0.16), Vector3(0.0, 0.036, 0.210), chrome, Vector3.ZERO, "StockSpine")

	# Top holographic optic housing + glowing crimson Terminator optic indicator
	_add_box(root, Vector3(0.036, 0.012, 0.076), Vector3(0.0, 0.062, 0.01), gunmetal, Vector3.ZERO, "OpticBase")
	_add_box(root, Vector3(0.006, 0.034, 0.066), Vector3(-0.018, 0.084, 0.01), dark_chassis, Vector3.ZERO, "OpticFrameLeft")
	_add_box(root, Vector3(0.006, 0.034, 0.066), Vector3(0.018, 0.084, 0.01), dark_chassis, Vector3.ZERO, "OpticFrameRight")
	_add_box(root, Vector3(0.042, 0.007, 0.066), Vector3(0.0, 0.102, 0.01), chrome, Vector3.ZERO, "OpticHood")
	_sight_wear(root, Vector3(-0.013, 0.105, 0.0425), 0.011)
	_add_sphere(root, 0.0026, Vector3(0.0, 0.086, 0.01), crimson_optic, Vector3.ONE, "CrimsonOpticReticle")
	_add_box(root, Vector3(0.012, 0.005, 0.006), Vector3(0.022, 0.076, 0.038), crimson_optic, Vector3.ZERO, "CrimsonStatusLED")

	for i in 8:
		var radius := 0.014 + 0.003 * sin(i * PI / 7)
		_ring(root, Vector3(0, 0.016, -0.433 - i * 0.016), radius, 0.002, plasma_cyan)
	_ring(root, Vector3(0, 0.084, 0.012), 0.009, 0.0007, crimson_optic)
	_gloves(root, "PistolGrip", Vector3(0, 0, -0.205))
	var muzzle_offset: Vector3 = DEFAULT_MUZZLE_OFFSETS["plasma_rifle"]
	_add_muzzle(root, muzzle_offset)
	return root


## [10] Smoke Grenade: Cylindrical tactical smoke canister with steel/amber bands,
## top vent ports, safety spoon, and pull ring.
static func _build_smoke() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_smoke"

	var canister_body: StandardMaterial3D = _make_mat(Color(0.18, 0.21, 0.25), 0.78, 0.38)  # #2E3540
	var dark_cap: StandardMaterial3D = _make_mat(Color(0.11, 0.13, 0.17), 0.72, 0.44)       # #1C222C
	var chrome_steel: StandardMaterial3D = _make_mat(Color(0.62, 0.66, 0.72), 0.90, 0.24)   # #9EA8B8
	var amber_band: StandardMaterial3D = _make_mat(
		Color(1.0, 0.78, 0.35), 0.30, 0.35, Color(1.0, 0.78, 0.35), 1.8
	)  # #FFC759

	# Cylindrical canister body + heavy dark end caps
	_add_cylinder(root, 0.032, 0.032, 0.132, Vector3.ZERO, canister_body, Vector3.ZERO, 18, "CanisterBody")
	_add_cylinder(root, 0.034, 0.034, 0.014, Vector3(0.0, 0.062, 0.0), dark_cap, Vector3.ZERO, 18, "TopCap")
	_add_cylinder(root, 0.034, 0.034, 0.014, Vector3(0.0, -0.062, 0.0), dark_cap, Vector3.ZERO, 18, "BottomCap")

	# Steel and amber identification bands
	_add_cylinder(root, 0.0332, 0.0332, 0.018, Vector3(0.0, 0.014, 0.0), amber_band, Vector3.ZERO, 18, "AmberBand")
	_add_cylinder(root, 0.0330, 0.0330, 0.007, Vector3(0.0, 0.028, 0.0), chrome_steel, Vector3.ZERO, 18, "SteelBandUpper")
	_add_cylinder(root, 0.0330, 0.0330, 0.007, Vector3(0.0, -0.018, 0.0), chrome_steel, Vector3.ZERO, 18, "SteelBandLower")

	# Top smoke emission vent holes
	for i: int in range(4):
		var angle: float = deg_to_rad(float(i) * 90.0 + 45.0)
		var vent_pos := Vector3(cos(angle) * 0.020, 0.069, sin(angle) * 0.020)
		_add_cylinder(root, 0.0045, 0.0045, 0.004, vent_pos, dark_cap, Vector3.ZERO, 10)

	# Fuse neck, striker head, safety spoon, pull pin & pull ring
	_add_cylinder(root, 0.014, 0.014, 0.022, Vector3(0.0, 0.078, 0.0), chrome_steel, Vector3.ZERO, 14, "FuseNeck")
	_add_box(root, Vector3(0.022, 0.014, 0.024), Vector3(0.0, 0.092, 0.0), chrome_steel, Vector3.ZERO, "FuseHead")
	_add_box(root, Vector3(0.016, 0.005, 0.020), Vector3(0.016, 0.096, 0.0), chrome_steel, Vector3(0.0, 0.0, -20.0), "SpoonTop")
	_add_box(root, Vector3(0.005, 0.082, 0.016), Vector3(0.038, 0.048, 0.0), chrome_steel, Vector3(0.0, 0.0, 5.0), "SpoonLever")
	_add_cylinder(root, 0.0028, 0.0028, 0.026, Vector3(-0.013, 0.090, 0.0), chrome_steel, Vector3(0.0, 0.0, 90.0), 10, "PullPin")
	_add_pull_ring(root, Vector3(-0.035, 0.086, 0.0), 0.013, chrome_steel)

	return root


# ------------------------------------------------------------------------------
# Primitive & Material Helpers
# ------------------------------------------------------------------------------

static func _make_mat(
	color: Color,
	metallic: float = 0.7,
	roughness: float = 0.35,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> StandardMaterial3D:
	if emission_energy > 0.0:
		return _make_emissive_mat(color, emission, emission_energy)
	var kind := "gunmetal" if metallic >= 0.4 else "polymer"
	return PBR.surface(kind, color.lightened(0.17), metallic * 0.82, roughness)


static func _make_emissive_mat(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


## Exposed metal along a short section of the rear lip, clear of the reticle.
static func _sight_wear(root: Node3D, pos: Vector3, width: float) -> void:
	var steel := _make_mat(Color("969284"), 0.74, 0.5)
	_add_box(root, Vector3(width, 0.0015, 0.002), pos, steel, Vector3.ZERO, "SightWear")


static func _add_box(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	part_name: String = ""
) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	if part_name != "":
		mesh_inst.name = part_name
	mesh_inst.mesh = _beveled_box(size)
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	if rot_deg != Vector3.ZERO:
		mesh_inst.rotation_degrees = rot_deg
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.layers = PBR.VIEWMODEL_LAYER
	parent.add_child(mesh_inst)
	return mesh_inst


static func _add_cylinder(
	parent: Node3D,
	top_radius: float,
	bottom_radius: float,
	height: float,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	radial_segments: int = 16,
	part_name: String = ""
) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	if part_name != "":
		mesh_inst.name = part_name
	var key := Vector4(top_radius, bottom_radius, height, radial_segments)
	if not _cylinders.has(key):
		var cyl := CylinderMesh.new()
		cyl.top_radius = top_radius
		cyl.bottom_radius = bottom_radius
		cyl.height = height
		cyl.radial_segments = radial_segments
		_cylinders[key] = cyl
	mesh_inst.mesh = _cylinders[key]
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	if rot_deg != Vector3.ZERO:
		mesh_inst.rotation_degrees = rot_deg
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.layers = PBR.VIEWMODEL_LAYER
	parent.add_child(mesh_inst)
	return mesh_inst


static func _add_sphere(
	parent: Node3D,
	radius: float,
	pos: Vector3,
	mat: Material,
	scale_vec: Vector3 = Vector3.ONE,
	part_name: String = ""
) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	if part_name != "":
		mesh_inst.name = part_name
	if not _spheres.has(radius):
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		sphere.radial_segments = 16
		sphere.rings = 10
		_spheres[radius] = sphere
	mesh_inst.mesh = _spheres[radius]
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	if scale_vec != Vector3.ONE:
		mesh_inst.scale = scale_vec
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.layers = PBR.VIEWMODEL_LAYER
	parent.add_child(mesh_inst)
	return mesh_inst


## Builds a crisp 6-segment metal pull ring centered at `center` in the XY plane.
static func _add_pull_ring(parent: Node3D, center: Vector3, radius: float, mat: Material) -> void:
	var segments := 6
	var seg_len := 2.0 * radius * sin(PI / float(segments))
	for i in range(segments):
		var a0 := (TAU / float(segments)) * float(i)
		var a1 := (TAU / float(segments)) * float(i + 1)
		var mid := center + Vector3(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), 0.0) * radius
		var tangent_deg := rad_to_deg((a0 + a1) * 0.5) + 90.0
		_add_box(parent, Vector3(seg_len, 0.0032, 0.0032), mid, mat, Vector3(0.0, 0.0, tangent_deg))


static func _add_muzzle(parent: Node3D, pos: Vector3) -> Marker3D:
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = pos
	parent.add_child(muzzle)
	return muzzle


# Share immutable geometry across equips. Poses and nodes stay
# on the individual model so a reload or skin change can't affect another rig.
static var _cylinders: Dictionary = {}
static var _spheres: Dictionary = {}
static var _rings: Dictionary = {}
static var _boxes: Dictionary = {}


# A single equip can need dozens of sizes. Read the identical cube once
# per batch, then release its CPU arrays when the deferred queue drains.
static var _box_source: Array = []


static func _clear_box_source() -> void:
	_box_source.clear()


## Move the inner rows of a subdivided cube to the edges, then project its
## perimeter onto a rounded core. Adjacent faces share matching edge normals.
static func _beveled_box(size: Vector3) -> ArrayMesh:
	if _boxes.has(size):
		return _boxes[size]
	if _box_source.is_empty():
		var cube := BoxMesh.new()
		cube.subdivide_width = 2
		cube.subdivide_height = 2
		cube.subdivide_depth = 2
		_box_source = cube.get_mesh_arrays()
		_clear_box_source.call_deferred()
	# Each size edits its own packed vertices and normals.
	var arrays := _box_source.duplicate(true)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var radius := minf(0.006, size[size.min_axis_index()] * 0.21)
	var core := size * 0.5 - Vector3.ONE * radius
	for i in vertices.size():
		var point := vertices[i] * 2.0
		var edge := Vector3.ZERO
		for axis in 3:
			if absf(point[axis]) > 0.9:
				edge[axis] = signf(point[axis])
		normals[i] = edge.normalized()
		vertices[i] = point.sign() * core + normals[i] * radius
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_boxes[size] = mesh
	return mesh


static func _ring(root: Node3D, pos: Vector3, radius: float, thickness: float, mat: Material) -> void:
	var key := Vector2(radius, thickness)
	if not _rings.has(key):
		var ring := TorusMesh.new()
		ring.inner_radius = radius - thickness
		ring.outer_radius = radius + thickness
		ring.rings = 24
		ring.ring_segments = 8
		_rings[key] = ring
	var part := MeshInstance3D.new()
	part.mesh = _rings[key]
	part.position = pos
	part.rotation.x = PI / 2
	part.layers = PBR.VIEWMODEL_LAYER
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)


static func _case_exit(root: Node3D, pos: Vector3) -> void:
	var port := Marker3D.new()
	port.name = "CaseExit"
	port.position = pos
	root.add_child(port)


## Identity pivots preserve the authored mesh coordinates.
static func _pivot(parent: Node3D, label: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = label
	parent.add_child(pivot)
	return pivot


## Step along an arc so the base and the raised ribs follow the body.
static func _magazine(root: Node3D, start: Vector3, width: float, depth: float,
		length: float, bend: float, metal: Material, trim: Material) -> void:
	var magazine := _pivot(root, "Magazine")
	var pos := start
	var step := length / 8.0
	for i in 8:
		var angle := bend * (i + 0.5) / 8.0
		var rot := Vector3(rad_to_deg(angle), 0, 0)
		var down := Vector3.DOWN.rotated(Vector3.RIGHT, angle)
		var center := pos + down * step * 0.5
		_add_box(magazine, Vector3(width, step + 0.005, depth), center, metal, rot)
		for side in [-1, 1]:
			var offset := Vector3(0, 0, side * depth * 0.29).rotated(Vector3.RIGHT, angle)
			_add_box(magazine, Vector3(width + 0.003, step + 0.003, 0.004), center + offset, trim, rot)
		pos += down * step
	_add_box(magazine, Vector3(width + 0.004, 0.012, depth + 0.004), pos, trim, Vector3(rad_to_deg(bend), 0, 0))


## Sample from the original transforms so interrupted animations never accumulate drift.
class ReloadPose:
	var model: Node3D
	var rest: Transform3D
	var hand: Node3D
	var hand_rest: Vector3
	var magazine: Node3D
	var action: Node3D

	func _init(root: Node3D) -> void:
		model = root
		rest = root.transform
		hand = root.get_node_or_null("Gloves/Left")
		if hand:
			hand_rest = hand.position
		magazine = root.get_node_or_null("Magazine")
		action = root.get_node_or_null("Action")

	func sample(t: float) -> void:
		var lift := smoothstep(0.0, 0.2, t) - smoothstep(0.8, 1.0, t)
		var reach := smoothstep(0.04, 0.24, t) - smoothstep(0.6, 0.76, t)
		var dip := smoothstep(0.24, 0.41, t) - smoothstep(0.44, 0.61, t)
		var kick := smoothstep(0.68, 0.76, t) - smoothstep(0.76, 0.86, t)
		model.transform = rest
		model.position += Vector3(-0.08, -0.04, 0.05) * lift
		model.rotate_object_local(Vector3.BACK, lift * 0.45)
		var offset := Vector3(-0.035, -0.19, 0.02) * dip
		if magazine:
			magazine.position = offset
		if action:
			action.position = Vector3.BACK * 0.055 * kick
		if hand:
			hand.position = hand_rest.lerp(Vector3(0, -0.105, -0.04), reach) + offset
			hand.position += Vector3.BACK * 0.055 * kick


## Each hand lives in its grip's coordinate system. Roll the support hand
## under long fore-ends, or brace it around the firing hand on the sidearm.
static func _gloves(root: Node3D, grip: String, support := Vector3.ZERO, second_grip := "") -> void:
	var gloves := Node3D.new()
	gloves.name = "Gloves"
	root.add_child(gloves)
	var rear := root.get_node(grip) as Node3D
	_hand(gloves, rear.transform, 1, false)
	if second_grip != "":
		_hand(gloves, (root.get_node(second_grip) as Node3D).transform, -1, false)
	elif support != Vector3.ZERO:
		_hand(gloves, Transform3D(Basis(Vector3.RIGHT, -PI / 2), support), -1, true)
	else:
		_hand(gloves, rear.transform.translated_local(Vector3(-0.014, -0.008, -0.014)), -1, false)


static func _hand(parent: Node3D, pose: Transform3D, side: int, horizontal: bool) -> void:
	var cyber := GameConfig.character_skin == "Biomech Infiltrator"
	var leather := PBR.surface("glove", Color("24272a"), 0.06, 0.79)
	var pad := PBR.surface("glove", Color("42474a"), 0.12, 0.59)
	var cloth := PBR.surface("fabric", Color("535841"), 0.0, 0.91)
	if cyber:
		cloth = _make_mat(Color("858c95"), 1.0, 0.23)
		pad = _make_mat(Color("606871"), 0.93, 0.34)
	var hand := Node3D.new()
	hand.name = "Left" if side < 0 else "Right"
	hand.transform = pose
	parent.add_child(hand)
	var x := side * (0.036 if horizontal else 0.026)
	var front := -0.036 if horizontal else -0.03
	_add_sphere(hand, 0.04, Vector3(x, 0, 0.005), leather, Vector3(0.44, 1.13, 0.91), "Palm")
	_add_box(hand, Vector3(0.014, 0.067, 0.044), Vector3(x * 1.46, 0, 0.003), pad)
	# Raised binding along the outside of the glove and both cuff edges.
	var binding := pad if cyber else PBR.surface("fabric", Color("807968"), 0.0, 0.86)
	_add_box(hand, Vector3(0.002, 0.058, 0.003), Vector3(x * 1.46 + side * 0.007, 0, 0.018),
			binding, Vector3.ZERO, "PalmSeam")
	# Taper each digit toward the tip. Separate knuckle pads leave dark seams.
	for i in 4:
		var y := 0.03 - i * 0.02
		var r := 0.0105 - i * 0.00045
		var base := Vector3(x, y, -0.009)
		var joint := Vector3(x * 0.83, y, front)
		var tip := Vector3(-x * 0.52, y, front + 0.004)
		if i == 0 and side > 0:
			tip = Vector3(0.006, y + 0.004, -0.059)
		_link(hand, base, joint, r, leather)
		_link(hand, joint, tip, r * 0.94, leather)
		_add_sphere(hand, r, joint, pad)
		_add_sphere(hand, r * 0.91, tip, leather)
		_add_box(hand, Vector3(0.013, 0.016, 0.019), base + Vector3(side * 0.012, 0, -0.008), pad)
	var thumb := Vector3(x * 0.74, 0.037, 0.033)
	var thumb_tip := Vector3(-x * 0.51, 0.042, 0.018)
	if horizontal:
		thumb_tip = Vector3(x * 0.58, 0.067, 0.03)
	_link(hand, Vector3(x, 0.012, 0.021), thumb, 0.015, leather)
	_link(hand, thumb, thumb_tip, 0.013, pad)
	_add_sphere(hand, 0.013, thumb_tip, leather)
	var wrist := pose * Vector3(x, -0.012, 0.029)
	if horizontal:
		wrist = pose.origin + Vector3(-0.046, -0.025, 0.052)
		var bridge := _link(parent, pose.origin + Vector3(x, -0.008, 0.02), wrist, 0.032, leather)
		bridge.name = "Wrist"
	var elbow := Vector3(side * 0.33, -0.34, 0.27)
	var radius := 0.046 if GameConfig.character_gender == "Woman" else 0.053
	var arm := Node3D.new()
	arm.name = hand.name + "Sleeve"
	parent.add_child(arm)
	arm.transform = Transform3D(Basis.looking_at(elbow - wrist, Vector3.UP), wrist)
	var length := wrist.distance_to(elbow)
	_add_cylinder(arm, radius * 1.22, radius * 0.72, length, Vector3(0, 0, -length / 2), cloth, Vector3(-90, 0, 0))
	_add_cylinder(arm, radius * 0.89, radius * 0.81, 0.046, Vector3(0, 0, -0.027), leather, Vector3(-90, 0, 0))
	for end: int in [-1, 1]:
		var edge := radius * (0.86 - 0.036 * end)
		_add_cylinder(arm, edge, edge, 0.0025, Vector3(0, 0, -0.027 + end * 0.019),
				binding, Vector3(-90, 0, 0))
	for i in 4:
		_ring(arm, Vector3(0, 0, -0.065 - i * 0.037), radius * (0.78 + i * 0.045), 0.004, cloth)
	_add_box(arm, Vector3(0.043, 0.012, 0.033), Vector3(0, radius * 0.84, -0.027), pad)
	var stripe := _make_emissive_mat(Color.RED, Color.RED, 2.0) if cyber else cloth
	_add_box(arm, Vector3(0.028, 0.003, 0.005), Vector3(0, radius * 0.84 + 0.006, -0.027), stripe)


static func _link(hand: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var link := _add_cylinder(hand, radius * 0.92, radius, a.distance_to(b), (a + b) / 2, mat, Vector3.ZERO, 10)
	link.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	return link
