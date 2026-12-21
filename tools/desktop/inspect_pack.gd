extends SceneTree
## Run outside the project with --main-pack so every resource comes from the export.
func _initialize() -> void:
	# Keep development probes out of all three desktop packages.
	if DirAccess.dir_exists_absolute("res://tools"):
		push_error("Development tools found in export")
		quit(1)
		return
	print("Version ", load("res://scripts/game_config.gd").APP_VERSION)
	var pair = load("res://scripts/realism/rifle_pair.gd").create()
	if not pair:
		quit(1)
		return
	var valid: bool = pair.rig.get_bone_count() == 38
	for pose in ["Grip", "Magazine", "Open", "Release", "StraightTrigger", "Twist"]:
		var clip = pair.player.get_animation(pose)
		valid = valid and clip != null and clip.get_track_count() == 114
	pair.free()
	if valid:
		print("PASS imported rig and poses")
	quit(0 if valid else 1)
