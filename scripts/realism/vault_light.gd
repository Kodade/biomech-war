extends RefCounted
## One switch for the room and local presentation. Legacy always wins.
const PBR := preload("res://scripts/pbr_materials.gd")
const Kit := preload("res://scripts/vault/kit.gd")
enum Mode { LEGACY, STUDY, REALISM }


static func mode(args := OS.get_cmdline_user_args()) -> Mode:
	if args.has("--legacy-presentation"):
		return Mode.LEGACY
	if args.has("--rifle-study") and not args.has("--realism"):
		return Mode.STUDY
	return Mode.REALISM


static func enabled(args := OS.get_cmdline_user_args()) -> bool:
	return mode(args) == Mode.REALISM


# North lab spots already include layer 2. Trade the global blue keys for
# the existing cool fixtures on the approach and beneath the containment iris.
static func equip(arena: Node, fill: OmniLight3D, beam: SpotLight3D, active: bool) -> void:
	fill.light_energy = 0.68 if active else 2.8
	fill.light_color = Color("efe8d9") if active else Color("c8dfff")
	_include_view(beam, not active)
	for child in arena.get_children():
		if child is DirectionalLight3D:
			_include_view(child, not active)
		elif child is Kit:
			for lamp in child.get_children():
				if lamp is Light3D and lamp.light_color == Kit.BLUE:
					_include_view(lamp, active)


static func _include_view(light: Light3D, include: bool) -> void:
	if include:
		light.light_cull_mask |= PBR.VIEWMODEL_LAYER
	else:
		light.light_cull_mask &= ~PBR.VIEWMODEL_LAYER
