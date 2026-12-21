extends RefCounted
## Populate the existing primitive and PBR caches once per process. Build
## detached so no pose, animation, visibility or gameplay state survives.
const Models := preload("res://scripts/weapon_models.gd")
static var _prepared := false


static func prepare() -> void:
	if _prepared or DisplayServer.get_name() == "headless":
		return
	_prepared = true
	Models._build_mp5(true).free()
	Models._build_pistol_1911(true).free()
	preload("res://scripts/realism/pump.gd").new().build().free()
	Models._build_sniper_m24(true).free()
