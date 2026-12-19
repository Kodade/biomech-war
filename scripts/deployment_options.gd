extends RefCounted
## Local-only profile data. Bindings and classic round limits always come from
## the running game so a saved slot cannot restore obsolete controls or rules.
const Maps := preload("res://scripts/map_registry.gd")
const NAME_LIMIT := 18
var kits: Array[Dictionary] = []
var show_timer := true
var last_crate_seconds := -1.0
# Only the entry button sets this. Retry keeps it until we return to the menu.
var unguided := false


func _init() -> void:
	read_config(ConfigFile.new())


func read_config(cfg: ConfigFile) -> void:
	kits.clear()
	_read_slot(cfg, "Breach", "bio_vault", "M870", "veteran")
	_read_slot(cfg, "Overwatch", "deadlock_bridge", "M24", "veteran")
	_read_slot(cfg, "Warm-up", "sector7_ruins", "AR-15", "recruit")
	var timer = cfg.get_value("practice", "show_timer", true)
	show_timer = timer if timer is bool else true
	var seconds = cfg.get_value("practice", "last_crate_seconds", -1.0)
	last_crate_seconds = seconds if seconds is float and is_finite(seconds) and seconds >= 0 else -1.0


func _read_slot(cfg: ConfigFile, title: String, arena: String, gun: String, difficulty: String) -> void:
	var kit := {"title": title, "selected_map": arena, "starting_primary": gun,
		"bot_difficulty": difficulty, "game_mode": "ffa", "player_team": "resistance",
		"friendly_fire": false}
	var saved = cfg.get_value("kits", str(kits.size()), {})
	if saved is Dictionary:
		var allowed := {
			"selected_map": Maps.get_all_ids(), "starting_primary": ProfileManager.VALID_PRIMARIES,
			"bot_difficulty": ProfileManager.VALID_DIFFICULTIES, "game_mode": ProfileManager.VALID_MODES,
			"player_team": ProfileManager.VALID_TEAMS, "friendly_fire": [true, false]}
		for key in allowed:
			if typeof(saved.get(key)) == typeof(kit[key]) and saved[key] in allowed[key]:
				kit[key] = saved[key]
		if saved.get("title") is String:
			kit.title = clean_title(saved.title, title)
	kits.append(kit)


static func clean_title(value: String, fallback: String) -> String:
	var title := value.strip_escapes().left(NAME_LIMIT).strip_edges()
	return fallback if title.is_empty() else title


func write_config(cfg: ConfigFile) -> void:
	for i in kits.size():
		cfg.set_value("kits", str(i), kits[i])
	cfg.set_value("practice", "show_timer", show_timer)
	cfg.set_value("practice", "last_crate_seconds", last_crate_seconds)


func current_setup() -> Dictionary:
	var operator := GameConfig.operator_for_profile()
	return {"selected_map": operator.selected_map, "starting_primary": operator.starting_primary,
		"game_mode": operator.game_mode, "bot_difficulty": operator.bot_difficulty,
		"player_team": operator.player_team, "friendly_fire": GameConfig.friendly_fire}


func overwrite(index: int) -> void:
	kits[index].merge(current_setup(), true)


func apply(index: int) -> void:
	var kit := kits[index]
	GameConfig.starting_primary = kit.starting_primary
	if NetworkManager.is_host():
		NetworkManager.set_selected_map(kit.selected_map)
		NetworkManager.set_game_mode(kit.game_mode)
		NetworkManager.set_bot_difficulty(kit.bot_difficulty)
		if kit.game_mode == "tdm":
			# Preserve the host-balanced roster when converting a co-op lobby.
			if not NetworkManager.is_multiplayer_active():
				NetworkManager.set_local_team(kit.player_team)
			NetworkManager.set_friendly_fire(kit.friendly_fire)
	NetworkManager.update_local_profile()


static func bindings(action: String) -> String:
	var names := PackedStringArray()
	for event in InputMap.action_get_events(action):
		var code := GameConfig.controls.encode(event)
		if code != "":
			names.append(GameConfig.controls.display(code))
	return " / ".join(names) if not names.is_empty() else "Unbound"


func preview(index: int) -> String:
	return describe(kits[index])


func describe(kit: Dictionary) -> String:
	var rules := "FFA • %d kills" % MatchManager.KILL_LIMIT
	if kit.game_mode == "tdm":
		rules = "TDM • %d kills • %s • Friendly fire %s" % [MatchManager.TDM_KILL_LIMIT,
			("Lobby teams" if NetworkManager.is_multiplayer_active() else kit.player_team.capitalize()), "on" if kit.friendly_fire else "off"]
	rules += " • %d min" % (MatchManager.MATCH_DURATION / 60)
	if kit.game_mode == "coop":
		rules = "Co-op • %d waves • No time limit" % MatchManager.COOP_MAX_WAVES
	var guns := PackedStringArray()
	for action in ["slot_1", "slot_2", "slot_7", "slot_8", "slot_3"]:
		guns.append("%s [%s]" % [GameConfig.controls.ACTIONS[action], bindings(action)])
	return "\n".join([
		"%s   /   %s" % [Maps.get_display_name(kit.selected_map), GameConfig.get_difficulty_display_name(kit.bot_difficulty)],
		rules, "Opening gun   %s     •     All five firearms available" % kit.starting_primary,
		"     ".join(guns),
		"Cycle   %s  •  %s     Last firearm   %s" % [bindings("weapon_prev"), bindings("weapon_next"), bindings("last_firearm")],
		"Frag   %s     •     Flash   %s     •     Smoke   %s" % [bindings("quick_frag"), bindings("quick_flash"), bindings("quick_smoke")],
	])
