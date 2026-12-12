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

const OVERRIDE_DIR := "res://assets/models/weapons/"

# Fallback muzzle offsets used if a custom `.glb` override omits a "Muzzle" Marker3D.
const DEFAULT_MUZZLE_OFFSETS: Dictionary = {
	"ar15": Vector3(0.0, 0.014, -0.53),
	"mp5": Vector3(0.0, 0.012, -0.43),
	"pistol_1911": Vector3(0.0, 0.024, -0.155),
	"rpg7": Vector3(0.0, 0.0, -0.68),
}


## Static factory returning a ready-to-attach Node3D viewmodel for the given weapon_id.
## Supported IDs: "ar15", "mp5", "pistol_1911", "rpg7", "frag", "flashbang".
static func build_weapon_model(weapon_id: String) -> Node3D:
	var glb_path := "%s%s.glb" % [OVERRIDE_DIR, weapon_id]
	if ResourceLoader.exists(glb_path):
		var loaded := _load_glb_override(glb_path, weapon_id)
		if loaded != null:
			return loaded

	match weapon_id:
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
		_:
			push_warning("WeaponModels: Unknown weapon_id '%s', falling back to AR-15." % weapon_id)
			return _build_ar15()


## Loads and instantiates a custom `.glb` weapon override if present.
## Ensures a "Muzzle" Marker3D exists for firearms so tracers & flashes still work.
static func _load_glb_override(glb_path: String, weapon_id: String) -> Node3D:
	var scene_res := ResourceLoader.load(glb_path)
	if not (scene_res is PackedScene):
		push_warning("WeaponModels: Override '%s' is not a PackedScene." % glb_path)
		return null

	var instance := (scene_res as PackedScene).instantiate()
	var root: Node3D
	if instance is Node3D:
		root = instance as Node3D
	else:
		root = Node3D.new()
		root.add_child(instance)
	root.name = "WeaponModel_%s" % weapon_id

	# Disable shadow casting on first-person viewmodel meshes to avoid floating shadows.
	_disable_shadows_recursive(root)

	# Guarantee a "Muzzle" Marker3D on firearms if the imported GLB does not define one.
	if DEFAULT_MUZZLE_OFFSETS.has(weapon_id) and root.find_child("Muzzle", true, false) == null:
		_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS[weapon_id])

	return root


static func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows_recursive(child)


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
	_add_box(root, Vector3(0.032, 0.010, 0.028), Vector3(0.0, 0.034, 0.135), steel, Vector3.ZERO, "ChargingHandle")

	# Full-length top Picatinny rail
	_add_box(root, Vector3(0.024, 0.010, 0.38), Vector3(0.0, 0.040, -0.08), steel, Vector3.ZERO, "TopRail")

	# Ventilated M-LOK / quad-rail handguard
	_add_box(root, Vector3(0.052, 0.050, 0.24), Vector3(0.0, 0.010, -0.21), gunmetal, Vector3.ZERO, "Handguard")
	_add_box(root, Vector3(0.022, 0.010, 0.22), Vector3(0.0, -0.018, -0.21), polymer, Vector3.ZERO, "BottomRail")
	for z_vent in [-0.135, -0.180, -0.225, -0.270]:
		_add_box(root, Vector3(0.055, 0.011, 0.024), Vector3(0.0, 0.012, z_vent), polymer)
		_add_box(root, Vector3(0.026, 0.053, 0.016), Vector3(0.0, 0.010, z_vent), polymer)

	# Barrel, gas block, and fluted flash hider (rotated -90 deg on X so cylinder points along -Z)
	_add_cylinder(root, 0.011, 0.011, 0.20, Vector3(0.0, 0.014, -0.38), steel, Vector3(-90.0, 0.0, 0.0), 16, "Barrel")
	_add_box(root, Vector3(0.020, 0.024, 0.024), Vector3(0.0, 0.024, -0.34), steel, Vector3.ZERO, "GasBlock")
	_add_cylinder(root, 0.015, 0.014, 0.055, Vector3(0.0, 0.014, -0.495), gunmetal, Vector3(-90.0, 0.0, 0.0), 16, "FlashHider")
	_add_cylinder(root, 0.0165, 0.0165, 0.010, Vector3(0.0, 0.014, -0.515), steel, Vector3(-90.0, 0.0, 0.0), 16, "FlashHiderRing")

	# Angled STANAG magazine & floorplate
	_add_box(root, Vector3(0.026, 0.145, 0.062), Vector3(0.0, -0.095, -0.035), steel, Vector3(14.0, 0.0, 0.0), "Magazine")
	_add_box(root, Vector3(0.029, 0.012, 0.066), Vector3(0.0, -0.165, -0.052), polymer, Vector3(14.0, 0.0, 0.0), "MagFloorplate")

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
	_add_sphere(root, 0.0022, Vector3(0.0, 0.082, 0.002), red_dot, Vector3.ONE, "RedDotReticle")

	_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS["ar15"])
	return root


## [2] MP5: Compact close-quarters SMG with ribbed foregrip, curved banana mag,
## shrouded suppressor barrel, collapsible twin-rail stock, and tritium sights.
## Sight center: (0.0, 0.058, -0.224)
static func _build_mp5() -> Node3D:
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

	# Curved 9mm magazine (two angled segments for classic banana silhouette)
	_add_box(root, Vector3(0.022, 0.085, 0.034), Vector3(0.0, -0.068, -0.062), steel, Vector3(14.0, 0.0, 0.0), "MagUpper")
	_add_box(root, Vector3(0.022, 0.085, 0.034), Vector3(0.0, -0.142, -0.088), steel, Vector3(26.0, 0.0, 0.0), "MagLower")

	# Pistol grip & trigger guard
	_add_box(root, Vector3(0.018, 0.006, 0.045), Vector3(0.0, -0.044, 0.025), polymer, Vector3.ZERO, "TriggerGuard")
	_add_box(root, Vector3(0.030, 0.095, 0.040), Vector3(0.0, -0.072, 0.072), polymer, Vector3(-20.0, 0.0, 0.0), "PistolGrip")

	# Collapsible twin-rail stock
	_add_box(root, Vector3(0.006, 0.010, 0.16), Vector3(-0.024, 0.006, 0.185), steel, Vector3.ZERO, "StockRailLeft")
	_add_box(root, Vector3(0.006, 0.010, 0.16), Vector3(0.024, 0.006, 0.185), steel, Vector3.ZERO, "StockRailRight")
	_add_box(root, Vector3(0.048, 0.088, 0.020), Vector3(0.0, -0.008, 0.265), polymer, Vector3.ZERO, "Buttplate")

	# Rear drum sight with glowing tritium dots
	_add_box(root, Vector3(0.028, 0.016, 0.024), Vector3(0.0, 0.048, 0.075), steel, Vector3.ZERO, "RearSightBase")
	_add_sphere(root, 0.0022, Vector3(-0.009, 0.056, 0.087), tritium)
	_add_sphere(root, 0.0022, Vector3(0.009, 0.056, 0.087), tritium)

	# Hooded front sight + glowing tritium front post
	_add_box(root, Vector3(0.016, 0.024, 0.018), Vector3(0.0, 0.044, -0.225), steel, Vector3.ZERO, "FrontSightBase")
	_add_box(root, Vector3(0.004, 0.022, 0.014), Vector3(-0.010, 0.058, -0.225), steel)
	_add_box(root, Vector3(0.004, 0.022, 0.014), Vector3(0.010, 0.058, -0.225), steel)
	_add_box(root, Vector3(0.024, 0.004, 0.014), Vector3(0.0, 0.068, -0.225), steel)
	_add_box(root, Vector3(0.003, 0.012, 0.004), Vector3(0.0, 0.054, -0.225), steel)
	_add_sphere(root, 0.0022, Vector3(0.0, 0.059, -0.224), tritium, Vector3.ONE, "FrontTritiumDot")

	_add_muzzle(root, DEFAULT_MUZZLE_OFFSETS["mp5"])
	return root


## [3] 1911 .45: Iconic heavy sidearm with brushed-steel slide, dark frame,
## angled walnut/polymer grip panels, and glowing 3-dot tritium iron sights.
## Sight center: (0.0, 0.052, -0.118)
static func _build_pistol_1911() -> Node3D:
	var root := Node3D.new()
	root.name = "WeaponModel_pistol_1911"

	var brushed_steel := _make_mat(Color(0.68, 0.71, 0.75), 0.92, 0.22)
	var dark_frame := _make_mat(Color(0.14, 0.15, 0.17), 0.80, 0.36)
	var grip_wood := _make_mat(Color(0.24, 0.14, 0.09), 0.08, 0.68)
	var tritium := _make_emissive_mat(Color(0.25, 1.0, 0.45), Color(0.18, 1.0, 0.38), 4.8)

	# Brushed-steel slide with rounded crown & recessed ejection port
	_add_box(root, Vector3(0.032, 0.034, 0.215), Vector3(0.0, 0.022, -0.025), brushed_steel, Vector3.ZERO, "Slide")
	_add_cylinder(root, 0.0155, 0.0155, 0.215, Vector3(0.0, 0.034, -0.025), brushed_steel, Vector3(-90.0, 0.0, 0.0), 16, "SlideCrown")
	_add_box(root, Vector3(0.010, 0.012, 0.038), Vector3(0.013, 0.030, -0.015), dark_frame, Vector3.ZERO, "EjectionPort")

	# Barrel tip & dark lower frame
	_add_cylinder(root, 0.0085, 0.0085, 0.024, Vector3(0.0, 0.024, -0.138), dark_frame, Vector3(-90.0, 0.0, 0.0), 14, "BarrelTip")
	_add_box(root, Vector3(0.030, 0.024, 0.185), Vector3(0.0, -0.004, -0.010), dark_frame, Vector3.ZERO, "Frame")

	# Trigger guard, trigger, and rear hammer
	_add_box(root, Vector3(0.016, 0.005, 0.044), Vector3(0.0, -0.036, 0.008), dark_frame)
	_add_box(root, Vector3(0.016, 0.022, 0.005), Vector3(0.0, -0.024, -0.012), dark_frame)
	_add_box(root, Vector3(0.006, 0.016, 0.008), Vector3(0.0, -0.022, 0.012), brushed_steel, Vector3(10.0, 0.0, 0.0), "Trigger")
	_add_box(root, Vector3(0.008, 0.016, 0.016), Vector3(0.0, 0.022, 0.088), brushed_steel, Vector3(25.0, 0.0, 0.0), "Hammer")

	# Angled grip & dark walnut/polymer side panels
	_add_box(root, Vector3(0.028, 0.105, 0.046), Vector3(0.0, -0.062, 0.056), dark_frame, Vector3(-18.0, 0.0, 0.0), "GripFrame")
	_add_box(root, Vector3(0.006, 0.086, 0.038), Vector3(-0.015, -0.062, 0.056), grip_wood, Vector3(-18.0, 0.0, 0.0), "GripPanelLeft")
	_add_box(root, Vector3(0.006, 0.086, 0.038), Vector3(0.015, -0.062, 0.056), grip_wood, Vector3(-18.0, 0.0, 0.0), "GripPanelRight")

	# Glowing 3-dot tritium iron sights
	_add_box(root, Vector3(0.007, 0.010, 0.010), Vector3(-0.008, 0.050, 0.070), dark_frame)
	_add_box(root, Vector3(0.007, 0.010, 0.010), Vector3(0.008, 0.050, 0.070), dark_frame)
	_add_sphere(root, 0.0020, Vector3(-0.008, 0.052, 0.076), tritium)
	_add_sphere(root, 0.0020, Vector3(0.008, 0.052, 0.076), tritium)
	_add_box(root, Vector3(0.004, 0.011, 0.010), Vector3(0.0, 0.050, -0.122), dark_frame)
	_add_sphere(root, 0.0022, Vector3(0.0, 0.052, -0.118), tritium, Vector3.ONE, "FrontTritiumDot")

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
	_add_cylinder(root, 0.018, 0.018, 0.13, Vector3(-0.058, 0.068, -0.06), olive_metal, Vector3(-90.0, 0.0, 0.0), 16, "SideOptic")
	_add_sphere(root, 0.0030, Vector3(-0.058, 0.068, -0.03), optic_glow, Vector3.ONE, "OpticReticle")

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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _make_emissive_mat(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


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
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	if rot_deg != Vector3.ZERO:
		mesh_inst.rotation_degrees = rot_deg
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_radius
	cyl.bottom_radius = bottom_radius
	cyl.height = height
	cyl.radial_segments = radial_segments
	mesh_inst.mesh = cyl
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	if rot_deg != Vector3.ZERO:
		mesh_inst.rotation_degrees = rot_deg
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 16
	sphere.rings = 10
	mesh_inst.mesh = sphere
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	if scale_vec != Vector3.ONE:
		mesh_inst.scale = scale_vec
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
