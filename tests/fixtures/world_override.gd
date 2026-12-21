extends "res://scripts/character_rig.gd"
## Use a cached test scene in place of an optional imported character.

func _resolve_glb_path() -> String:
	return "user://world_override.tscn"
