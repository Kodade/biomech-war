extends Node
## BioMech War — Persistent Operator Profile (Autoload: ProfileManager).
##
## v0.1.6: remembers your choices between launches by saving them to
## `user://profile.cfg` with Godot's ConfigFile (a simple INI-style text file).
##
## Where is user:// ?
##   macOS:   ~/Library/Application Support/Godot/app_userdata/BioMech War/
##   Windows: %APPDATA%\Godot\app_userdata\BioMech War\
##   Linux:   ~/.local/share/godot/app_userdata/BioMech War/
##
## Profile sections:
##   [kits], [practice]  local setups, timer preference and latest unguided time
##   [operator]  callsign, gender, skin, starting_primary, selected_map, matchmaker_url,
##               game_mode, player_team (v0.1.7), bot_difficulty (v0.1.9)
##   [settings]  mouse_sensitivity, master_volume, base_fov, fullscreen,
##               gamepad_sensitivity, gamepad_deadzone, invert_y (v0.1.9),
##               camera_shake_scale (v0.2.2)
##   [graphics]  scale_percent, msaa, show_fps
##   [career]    total_kills, total_deaths, matches_played, matches_won, last_map_id,
##               highest_wave (v0.1.8 Co-op best wave reached)
##
## Operator + settings values live in GameConfig (so every other script keeps reading
## GameConfig as before). Career stats live here, because only the menu needs them.
##
## This autoload is registered right after GameConfig in project.godot, so GameConfig is
## already in the tree when our _ready() copies the saved values into it.
##
## Fair PvP reminder: gender and skin are purely cosmetic — saving them changes nothing
## about hitbox, speed or HP.

var comfort := preload("res://scripts/comfort_settings.gd").new()

const PROFILE_PATH: String = "user://profile.cfg"

## Allowed ranges (the Settings panel sliders use the same limits).
const SENSITIVITY_MIN: float = 0.0005
const SENSITIVITY_MAX: float = 0.0060
const FOV_MIN: float = 65.0
const FOV_MAX: float = 105.0
## v0.1.9 gamepad ranges (the Settings panel sliders use the same limits).
const GAMEPAD_SENS_MIN: float = 1.0
const GAMEPAD_SENS_MAX: float = 5.0
const DEADZONE_MIN: float = 0.05
const DEADZONE_MAX: float = 0.35

const VALID_GENDERS: Array[String] = ["Man", "Woman"]
const VALID_SKINS: Array[String] = ["Human Resistance", "Biomech Infiltrator"]
const VALID_PRIMARIES: Array[String] = ["AR-15", "MP5", "M870", "M24"]
## v0.1.7: allowed game modes / teams (same strings as GameConfig.MODE_* / TEAM_*).
## v0.1.8 adds "coop" (GameConfig.MODE_COOP).
const VALID_MODES: Array[String] = ["ffa", "tdm", "coop"]
const VALID_TEAMS: Array[String] = ["resistance", "biomech"]
## v0.1.9: allowed bot difficulties (same strings as GameConfig.DIFF_*).
const VALID_DIFFICULTIES: Array[String] = ["recruit", "veteran", "terminator"]
const DEFAULT_MATCHMAKER_URL: String = "https://biomechwar.kodade.com"

var deployment_options := preload("res://scripts/deployment_options.gd").new()

# Lifetime career stats (saved under [career]).
var total_kills: int = 0
var total_deaths: int = 0
var matches_played: int = 0
var matches_won: int = 0
# Short rounds never advance Classic career records or Continue.
var short_results := {"kills": 0, "deaths": 0, "played": 0, "wins": 0, "best_wave": 0}
var last_map_id: String = ""  # "" until the first solo/multiplayer match is recorded
var highest_wave: int = 0     # v0.1.8: best Co-op Wave Survival wave ever reached (0 = never played)


func _ready() -> void:
	load_profile()
	GameConfig.graphics.apply(get_tree().root)
	apply_settings()


## Only a missing profile gets display-specific defaults. Older profiles without
## a graphics section still use the settings they had before the upgrade.
func load_profile() -> void:
	GameConfig.controls.reset()
	if not FileAccess.file_exists(PROFILE_PATH):
		if DisplayServer.get_name() != "headless":
			var screen := DisplayServer.window_get_current_screen()
			var scale := DisplayServer.screen_get_scale(screen)
			GameConfig.graphics.set_new_profile_defaults(OS.has_feature("macos"), scale)
		return

	var cfg := ConfigFile.new()
	var err: Error = cfg.load(PROFILE_PATH)
	if err != OK:
		return

	deployment_options.read_config(cfg)
	GameConfig.controls.read_config(cfg)
	comfort.read_config(cfg)
	# --- [operator] ---
	var callsign: String = str(cfg.get_value("operator", "callsign", GameConfig.player_name)).strip_edges()
	GameConfig.player_name = callsign if callsign != "" else "OPERATOR"

	var gender: String = str(cfg.get_value("operator", "gender", GameConfig.character_gender))
	if VALID_GENDERS.has(gender):
		GameConfig.character_gender = gender

	var skin: String = str(cfg.get_value("operator", "skin", GameConfig.character_skin))
	if VALID_SKINS.has(skin):
		GameConfig.character_skin = skin

	var primary: String = str(cfg.get_value("operator", "starting_primary", GameConfig.starting_primary))
	if VALID_PRIMARIES.has(primary):
		GameConfig.starting_primary = primary

	var map_id: String = str(cfg.get_value("operator", "selected_map", GameConfig.selected_map_id))
	if map_id != "":
		GameConfig.selected_map_id = map_id

	var url: String = str(cfg.get_value("operator", "matchmaker_url", GameConfig.room_server_url)).strip_edges()
	GameConfig.room_server_url = url if url != "" else DEFAULT_MATCHMAKER_URL

	# v0.1.7: game mode + team. Unknown values (hand-edited file, older build) are ignored.
	var mode: String = str(cfg.get_value("operator", "game_mode", GameConfig.game_mode))
	if VALID_MODES.has(mode):
		GameConfig.game_mode = mode
	var team: String = str(cfg.get_value("operator", "player_team", GameConfig.player_team))
	if VALID_TEAMS.has(team):
		GameConfig.player_team = team

	# v0.1.9: bot difficulty preset. Unknown values keep the default (Veteran).
	var diff: String = str(cfg.get_value("operator", "bot_difficulty", GameConfig.bot_difficulty)).to_lower()
	if VALID_DIFFICULTIES.has(diff):
		GameConfig.bot_difficulty = diff

	GameConfig.graphics.read_config(cfg)
	# --- [settings] ---
	var sens: float = float(cfg.get_value("settings", "mouse_sensitivity", GameConfig.mouse_sensitivity))
	GameConfig.mouse_sensitivity = clampf(sens, SENSITIVITY_MIN, SENSITIVITY_MAX)
	var vol: float = float(cfg.get_value("settings", "master_volume", GameConfig.master_volume))
	GameConfig.master_volume = clampf(vol, 0.0, 1.0)
	var fov: float = float(cfg.get_value("settings", "base_fov", GameConfig.base_fov))
	GameConfig.base_fov = clampf(fov, FOV_MIN, FOV_MAX)
	GameConfig.fullscreen = bool(cfg.get_value("settings", "fullscreen", GameConfig.fullscreen))
	GameConfig.bodycam_filter = bool(cfg.get_value("settings", "bodycam_filter", GameConfig.bodycam_filter))
	# v0.1.9 gamepad settings.
	var pad_sens: float = float(cfg.get_value("settings", "gamepad_sensitivity", GameConfig.gamepad_sensitivity))
	GameConfig.gamepad_sensitivity = clampf(pad_sens, GAMEPAD_SENS_MIN, GAMEPAD_SENS_MAX)
	var deadzone: float = float(cfg.get_value("settings", "gamepad_deadzone", GameConfig.gamepad_deadzone))
	GameConfig.gamepad_deadzone = clampf(deadzone, DEADZONE_MIN, DEADZONE_MAX)
	GameConfig.invert_y = bool(cfg.get_value("settings", "invert_y", GameConfig.invert_y))
	# v0.2.2 camera motion intensity (0.0 = off .. 1.0 = full).
	var shake: float = float(cfg.get_value("settings", "camera_shake_scale", GameConfig.camera_shake_scale))
	GameConfig.camera_shake_scale = clampf(shake, 0.0, 1.0)

	# --- [career] ---
	total_kills = maxi(0, int(cfg.get_value("career", "total_kills", 0)))
	total_deaths = maxi(0, int(cfg.get_value("career", "total_deaths", 0)))
	matches_played = maxi(0, int(cfg.get_value("career", "matches_played", 0)))
	matches_won = maxi(0, int(cfg.get_value("career", "matches_won", 0)))
	last_map_id = str(cfg.get_value("career", "last_map_id", ""))
	highest_wave = maxi(0, int(cfg.get_value("career", "highest_wave", 0)))
	for key in short_results:
		short_results[key] = maxi(0, int(cfg.get_value("short", key, 0)))


## Writes the current GameConfig values + career stats to user://profile.cfg.
func save_profile() -> void:
	var cfg := ConfigFile.new()

	var operator: Dictionary = GameConfig.operator_for_profile()
	# Keep the last standard setup across trial rounds and pause-menu saves.
	if GameConfig.private_yard or operator.game_mode == GameConfig.MODE_SIGNAL:
		var previous := ConfigFile.new()
		previous.load(PROFILE_PATH)
		var defaults := {"game_mode": "ffa", "selected_map": "sector7_ruins", "player_team": "resistance"}
		for key in defaults:
			operator[key] = previous.get_value("operator", key, defaults[key])
	for key in operator:
		cfg.set_value("operator", key, operator[key])

	deployment_options.write_config(cfg)
	comfort.write_config(cfg)
	GameConfig.graphics.write_config(cfg)
	GameConfig.controls.write_config(cfg)
	cfg.set_value("settings", "mouse_sensitivity", GameConfig.mouse_sensitivity)
	cfg.set_value("settings", "master_volume", GameConfig.master_volume)
	cfg.set_value("settings", "base_fov", GameConfig.base_fov)
	cfg.set_value("settings", "fullscreen", GameConfig.fullscreen)
	cfg.set_value("settings", "bodycam_filter", GameConfig.bodycam_filter)
	cfg.set_value("settings", "gamepad_sensitivity", GameConfig.gamepad_sensitivity)
	cfg.set_value("settings", "gamepad_deadzone", GameConfig.gamepad_deadzone)
	cfg.set_value("settings", "invert_y", GameConfig.invert_y)
	cfg.set_value("settings", "camera_shake_scale", GameConfig.camera_shake_scale)

	cfg.set_value("career", "total_kills", total_kills)
	cfg.set_value("career", "total_deaths", total_deaths)
	cfg.set_value("career", "matches_played", matches_played)
	cfg.set_value("career", "matches_won", matches_won)
	cfg.set_value("career", "last_map_id", last_map_id)
	cfg.set_value("career", "highest_wave", highest_wave)
	for key in short_results:
		cfg.set_value("short", key, short_results[key])

	var err: Error = cfg.save(PROFILE_PATH)
	if err != OK:
		push_warning("ProfileManager: could not save %s (%s)" % [PROFILE_PATH, error_string(err)])


## Pushes volume + window mode settings to the engine. Mouse sensitivity and FOV are
## read straight from GameConfig by the player script, so they need no work here.
func apply_settings() -> void:
	# Master volume: 0..1 slider -> decibels on the Master bus (bus 0). Mute at zero,
	# because linear_to_db(0.0) is -infinity.
	var bus: int = AudioServer.get_bus_index("Master")
	if bus < 0:
		bus = 0
	var vol: float = clampf(GameConfig.master_volume, 0.0, 1.0)
	AudioServer.set_bus_mute(bus, vol <= 0.001)
	if vol > 0.001:
		AudioServer.set_bus_volume_db(bus, linear_to_db(vol))

	# Window mode: never touch the window on a headless / dedicated server.
	if DisplayServer.get_name() != "headless":
		var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
		var is_full: bool = mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if GameConfig.fullscreen and not is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not GameConfig.fullscreen and is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


## Adds one finished match to the lifetime career totals and saves immediately.
func record_match_result(kills: int, deaths: int, won: bool, map_id: String) -> void:
	if GameConfig.is_practice() or GameConfig.is_skirmish() or GameConfig.is_last_signal() or GameConfig.is_solo_warmup():
		return
	if GameConfig.support_enabled() or GameConfig.is_switchyard() or GameConfig.is_signal_theft():
		return
	if GameConfig.is_short_round():
		short_results.kills += maxi(0, kills)
		short_results.deaths += maxi(0, deaths)
		short_results.played += 1
		short_results.wins += int(won)
		save_profile()
		return
	total_kills += maxi(0, kills)
	total_deaths += maxi(0, deaths)
	matches_played += 1
	if won:
		matches_won += 1
	if map_id != "":
		last_map_id = map_id
	save_profile()


## v0.1.8: remember the best Co-op wave reached. Only a new record is saved.
func record_coop_wave(wave_num: int) -> void:
	if GameConfig.support_enabled() or GameConfig.is_practice() or GameConfig.is_skirmish():
		return
	if GameConfig.is_short_round():
		var reached := mini(wave_num, GameConfig.wave_limit())
		if reached > short_results.best_wave:
			short_results.best_wave = reached
			save_profile()
		return
	if wave_num > highest_wave:
		highest_wave = wave_num
		save_profile()


## Career totals for the Start Menu. "kd" is kills / deaths (deaths of 0 count as 1).
func get_career_stats() -> Dictionary:
	var kd: float = float(total_kills) / float(maxi(1, total_deaths))
	return {
		"total_kills": total_kills,
		"total_deaths": total_deaths,
		"kd": kd,
		"matches_played": matches_played,
		"matches_won": matches_won,
		"last_map_id": last_map_id,
		"highest_wave": highest_wave,
	}


## Keep the explicit host save independent of automatic operator profile saves.
func load_rotation() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load("user://rotation.cfg") == OK:
		var order = cfg.get_value("host", "maps", [])
		if order is Array and preload("res://scripts/arena_rotation.gd").valid(order):
			return order
	return preload("res://scripts/arena_rotation.gd").CORE.slice(0, 3)


func save_rotation(order: Array) -> Error:
	if not preload("res://scripts/arena_rotation.gd").valid(order):
		return ERR_INVALID_PARAMETER
	var cfg := ConfigFile.new()
	cfg.set_value("host", "maps", order)
	return cfg.save("user://rotation.cfg")
