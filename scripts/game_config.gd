extends Node
## Global match & character configuration (Autoload: GameConfig).
## Also registers all InputMap actions programmatically so controls work
## cleanly across any Godot 4.x version.
##
## v0.1.6: operator choices, settings and career stats are persisted to user://profile.cfg
## by the ProfileManager autoload (scripts/profile_manager.gd), which loads them into the
## variables below on startup.

## Game version shown in the menu badge and compared against GitHub releases by
## scripts/update_checker.gd. Keep in sync with export_presets.cfg.
const APP_VERSION: String = "0.4.7"
const MapRegistryScript := preload("res://scripts/map_registry.gd")

var character_gender: String = "Man"          # "Man" or "Woman" (cosmetic only)
var character_skin: String = "Human Resistance"  # "Human Resistance" or "Biomech Infiltrator"
var starting_primary: String = "AR-15"        # "AR-15", "MP5", "M870" or "M24"
var selected_map_id: String = "sector7_ruins" # Arena map ID from scripts/map_registry.gd

# Milestone 5 multiplayer lobby settings (used by NetworkManager + main menu).
var player_name: String = "OPERATOR"          # Callsign shown in the lobby roster / scoreboard
var include_bots_in_mp: bool = true           # Host choice: fill multiplayer matches with Biomech AI bots

# Milestone 6 internet room codes (used by NetworkManager + RoomCodeClient + main menu).
var room_server_url: String = "https://biomechwar.kodade.com"  # Default public room-code server URL
var active_room_code: String = ""             # Room code we are currently hosting (e.g. "S7-4829"); "" = none

# v0.1.6 player settings (edited in the Start Menu SETTINGS panel, saved by ProfileManager).
var mouse_sensitivity: float = 0.0022         # Radians of camera turn per pixel of mouse motion
var master_volume: float = 1.0                # 0.0 (muted) .. 1.0 (full) — applied to the Master bus
var base_fov: float = 78.0                    # Hip-fire camera field of view in degrees
var graphics := preload("res://scripts/graphics_settings.gd").new()
var bodycam_filter: bool = true
var fullscreen: bool = false                  # Window mode on desktop builds

var kills: int = 0
var deaths: int = 0

# v0.1.7 game modes + teams.
#   Free-For-All ("ffa"): everyone for themselves, first to MatchManager.get_kill_limit() wins.
#   Team Deathmatch ("tdm"): Resistance vs. Biomech, first team to TDM_KILL_LIMIT wins.
#   Co-op Wave Survival ("coop", v0.1.8): all humans on Resistance vs. 10 Biomech waves.
# Fair PvP reminder: a team is only a side + a colour. Hitbox, HP and speed are identical
# for both teams (exactly like Man/Woman and the two skins).
const MODE_FFA: String = "ffa"
const MODE_TDM: String = "tdm"
## v0.1.8 Co-op Wave Survival: every human operator fights together on the Resistance side
## against 10 escalating Biomech waves (the waves themselves are run by WaveDirector).
const MODE_COOP: String = "coop"
const TEAM_NONE: String = ""
const TEAM_RESISTANCE: String = "resistance"
const TEAM_BIOMECH: String = "biomech"

var game_mode: String = MODE_FFA              # MODE_FFA, MODE_TDM or MODE_COOP (synced from the host in multiplayer)
var player_team: String = TEAM_RESISTANCE     # Our side in Team Deathmatch (ignored in FFA)
var friendly_fire: bool = false               # TDM: may teammates damage each other?

# v0.1.9 Biomech bot difficulty presets. The host's choice is synced to every client by
# NetworkManager (exactly like game_mode / selected_map) and read by biomech_bot.gd through
# get_difficulty_profile(). Difficulty only ever changes AI bots — never human players —
# so the Fair PvP invariant (identical hitbox / HP / speed for every human) is untouched.
const DIFF_RECRUIT: String = "recruit"        # Easy: slower, softer, less accurate bots
const DIFF_VETERAN: String = "veteran"        # Standard: the original v0.1.8 tuning
const DIFF_TERMINATOR: String = "terminator"  # Brutal: tougher, faster, sharper bots
# Practice reads Recruit without assigning it to the player's choice. In a
# GDScript getter, the property name itself reads the stored value.
var bot_difficulty: String = DIFF_VETERAN:
	get:
		return DIFF_RECRUIT if is_practice() else bot_difficulty

# v0.1.9 gamepad settings (edited in the Start Menu SETTINGS panel, saved by ProfileManager).
var gamepad_sensitivity: float = 2.6          # Right-stick look speed multiplier (1.0 .. 5.0)
var gamepad_deadzone: float = 0.16            # Stick deadzone; smaller tilts are ignored (0.05 .. 0.35)
var invert_y: bool = false                    # Invert vertical look (mouse + right stick)

# v0.2.2 camera motion setting (edited in SETTINGS, saved by ProfileManager).
# Scales every "feel" camera effect in player.gd: landing compression, sprint sway and the
# directional damage nudge. 0.0 = rock-steady camera (motion-sensitive players), 1.0 = full.
# It never changes aim, recoil, hitboxes or movement — purely presentation.
const CAMERA_SHAKE_MIN: float = 0.0
const CAMERA_SHAKE_MAX: float = 1.0
var camera_shake_scale: float = 1.0           # 0.0 (off) .. 1.0 (full camera motion)


# These sessions reuse FFA physics. Keep the menu choices across retries and
# Practice -> Skirmish, including when the pause menu saves graphics settings.
enum SoloSession { NONE, PRACTICE, SKIRMISH, ECHO, R6, LAST_SIGNAL }
# A coded route is a quiet Practice variant, never part of the saved profile.
var route_code := ""
var _solo_session := SoloSession.NONE
var _previous_operator: Dictionary = {}


func operator_for_profile() -> Dictionary:
	if not _previous_operator.is_empty():
		return _previous_operator.duplicate()
	return {
		"callsign": player_name,
		"gender": character_gender,
		"skin": character_skin,
		"starting_primary": starting_primary,
		"selected_map": selected_map_id,
		"matchmaker_url": room_server_url,
		"game_mode": game_mode,
		"player_team": player_team,
		"bot_difficulty": bot_difficulty,
	}


## Trial variants share the short round, replay and profile safeguards.
func begin_field_trial(session: SoloSession) -> bool:
	if session not in [SoloSession.ECHO, SoloSession.R6]:
		return false
	if NetworkManager.is_multiplayer_active() or NetworkManager.is_join_pending():
		return false
	_begin_solo_session(session)
	return true


func field_trial() -> SoloSession:
	if _solo_session in [SoloSession.ECHO, SoloSession.R6] and _solo_rules_allowed() and not NetworkManager.is_join_pending():
		return _solo_session
	return SoloSession.NONE


func begin_practice() -> void:
	_begin_solo_session(SoloSession.PRACTICE)


func begin_local_challenge(code: String) -> bool:
	if NetworkManager.is_multiplayer_active() or NetworkManager.is_join_pending():
		return false
	if not preload("res://scripts/route_rules.gd").valid(code):
		return false
	begin_practice()
	route_code = code
	starting_primary = "AR-15"
	return true


func begin_skirmish() -> void:
	_begin_solo_session(SoloSession.SKIRMISH)


func begin_last_signal() -> bool:
	if NetworkManager.is_multiplayer_active() or NetworkManager.is_join_pending():
		return false
	_begin_solo_session(SoloSession.LAST_SIGNAL)
	selected_map_id = "bio_vault"
	return true


func _begin_solo_session(session: SoloSession) -> void:
	clear_solo_session()
	_previous_operator = operator_for_profile()
	_solo_session = session
	selected_map_id = "sector7_ruins"
	game_mode = MODE_FFA


## A direct scene change can bypass menu cleanup. Discard the old snapshot
## without restoring it over the new arena's mode, difficulty or operator.
func validate_solo_session(arena_path: String) -> void:
	if _solo_session == SoloSession.NONE:
		return
	if arena_path == MapRegistryScript.get_scene_path("sector7_ruins") and _solo_rules_allowed():
		return
	route_code = ""
	_solo_session = SoloSession.NONE
	_previous_operator.clear()
	# Continue and career results need the actual map when the selection is stale.
	if selected_map_id == "sector7_ruins" and not NetworkManager.is_multiplayer_active():
		var map_id := arena_path.get_file().get_basename()
		if MapRegistryScript.is_valid_map(map_id):
			selected_map_id = map_id


func _solo_rules_allowed() -> bool:
	return game_mode == MODE_FFA and selected_map_id == "sector7_ruins" and not NetworkManager.is_multiplayer_active()


func is_practice() -> bool:
	return _solo_session == SoloSession.PRACTICE and _solo_rules_allowed()


func is_last_signal() -> bool:
	return _solo_session == SoloSession.LAST_SIGNAL and not NetworkManager.is_multiplayer_active()


func is_skirmish() -> bool:
	return _solo_session in [SoloSession.SKIRMISH, SoloSession.ECHO, SoloSession.R6] and _solo_rules_allowed()


func clear_solo_session() -> void:
	if _solo_session == SoloSession.NONE:
		return
	player_name = _previous_operator.callsign
	character_gender = _previous_operator.gender
	character_skin = _previous_operator.skin
	starting_primary = _previous_operator.starting_primary
	selected_map_id = _previous_operator.selected_map
	room_server_url = _previous_operator.matchmaker_url
	game_mode = _previous_operator.game_mode
	player_team = _previous_operator.player_team
	bot_difficulty = _previous_operator.bot_difficulty
	_previous_operator.clear()
	route_code = ""
	_solo_session = SoloSession.NONE


func _ready() -> void:
	_ensure_input_actions()


## v0.2.2: the camera-motion multiplier, always clamped to 0.0 .. 1.0 (safe if a profile
## file was hand-edited to something silly).
func get_camera_shake_scale() -> float:
	return clampf(camera_shake_scale, CAMERA_SHAKE_MIN, CAMERA_SHAKE_MAX)


## True while the current / upcoming match is Team Deathmatch.
func is_tdm() -> bool:
	return game_mode == MODE_TDM


## v0.1.8: True while the current / upcoming match is Co-op Wave Survival.
func is_coop() -> bool:
	return game_mode == MODE_COOP


## "RESISTANCE" / "BIOMECH" for HUD banners and the winner screen; "SOLO" for no team.
func get_team_display_name(team_id: String) -> String:
	if team_id == TEAM_RESISTANCE:
		return "RESISTANCE"
	if team_id == TEAM_BIOMECH:
		return "BIOMECH"
	return "SOLO"


## Team colour used by the lobby roster, HUD and nameplates.
func get_team_color(team_id: String) -> Color:
	if team_id == TEAM_RESISTANCE:
		return Color(0.28, 0.76, 1.0)    # ice blue
	if team_id == TEAM_BIOMECH:
		return Color(1.0, 0.165, 0.122)  # crimson
	return Color(0.9, 0.93, 0.97)        # neutral off-white


## v0.1.9: true for every bot difficulty ID this build understands.
func is_valid_difficulty(diff_id: String) -> bool:
	return diff_id == DIFF_RECRUIT or diff_id == DIFF_VETERAN or diff_id == DIFF_TERMINATOR


## v0.1.9: "RECRUIT" / "VETERAN" / "TERMINATOR" for HUD + lobby text.
## An empty diff_id means "the current GameConfig.bot_difficulty".
func get_difficulty_display_name(diff_id: String = "") -> String:
	var id: String = diff_id if diff_id != "" else bot_difficulty
	if id == DIFF_RECRUIT:
		return "RECRUIT"
	if id == DIFF_TERMINATOR:
		return "TERMINATOR"
	return "VETERAN"


## v0.1.9: multipliers a Biomech bot applies to its base stats. 1.0 = original tuning.
##   hp_mult       bot max health
##   damage_mult   damage each bot hit deals
##   spread_mult   aim spread (bigger = less accurate)
##   reaction_mult time before a bot reacts / opens fire (bigger = slower)
##   cooldown_mult time between bot shots (bigger = fires less often)
##   speed_mult    bot movement speed
## An empty (or unknown) diff_id uses the current GameConfig.bot_difficulty.
func get_difficulty_profile(diff_id: String = "") -> Dictionary:
	var id: String = diff_id if diff_id != "" else bot_difficulty
	if id == DIFF_RECRUIT:
		return {
			"hp_mult": 0.78,
			"damage_mult": 0.65,
			"spread_mult": 1.55,
			"reaction_mult": 1.45,
			"cooldown_mult": 1.35,
			"speed_mult": 0.88,
		}
	if id == DIFF_TERMINATOR:
		return {
			"hp_mult": 1.25,
			"damage_mult": 1.30,
			"spread_mult": 0.62,
			"reaction_mult": 0.65,
			"cooldown_mult": 0.75,
			"speed_mult": 1.12,
		}
	return {
		"hp_mult": 1.0,
		"damage_mult": 1.0,
		"spread_mult": 1.0,
		"reaction_mult": 1.0,
		"cooldown_mult": 1.0,
		"speed_mult": 1.0,
	}


func _ensure_input_actions() -> void:
	_add_key_action("move_forward", [KEY_W, KEY_UP])
	_add_key_action("move_back", [KEY_S, KEY_DOWN])
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("sprint", [KEY_SHIFT])
	_add_key_action("crouch", [KEY_CTRL, KEY_C])
	_add_key_action("jump", [KEY_SPACE])
	_add_key_action("reload", [KEY_R])
	_add_key_action("quick_frag", [KEY_G])
	_add_key_action("quick_flash", [KEY_Q])
	_add_key_action("slot_1", [KEY_1])
	_add_key_action("slot_2", [KEY_2])
	_add_key_action("slot_3", [KEY_3])
	_add_key_action("slot_4", [KEY_4])
	_add_key_action("slot_5", [KEY_5])
	_add_key_action("slot_6", [KEY_6])
	# v0.1.5 arsenal: [7] M870, [8] M24, [9] Phase-40 Plasma, [0] / [F] Smoke Grenade
	_add_key_action("slot_7", [KEY_7])
	_add_key_action("slot_8", [KEY_8])
	_add_key_action("slot_9", [KEY_9])
	_add_key_action("slot_0", [KEY_0])
	_add_key_action("quick_smoke", [KEY_F])
	_add_key_action("scoreboard", [KEY_TAB])
	# v0.1.6: weapon-mounted flashlight toggle.
	_add_key_action("toggle_flashlight", [KEY_L])

	_add_mouse_action("fire", MOUSE_BUTTON_LEFT)
	_add_mouse_action("ads", MOUSE_BUTTON_RIGHT)

	# v0.1.9: standard gamepad bindings, added ALONGSIDE the keyboard / mouse events above
	# (both input methods always work). Right-stick look is read directly by player.gd
	# using GameConfig.gamepad_sensitivity / gamepad_deadzone / invert_y.
	_add_joy_axis_action("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_add_joy_axis_action("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_add_joy_axis_action("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_joy_axis_action("move_right", JOY_AXIS_LEFT_X, 1.0)

	# Some desktop input maps only provide keyboard events for UI confirmation.
	_add_joy_button_action("ui_accept", JOY_BUTTON_A)
	_add_joy_button_action("jump", JOY_BUTTON_A)
	_add_joy_button_action("crouch", JOY_BUTTON_B)
	_add_joy_button_action("sprint", JOY_BUTTON_LEFT_STICK)
	_add_joy_button_action("reload", JOY_BUTTON_X)
	_add_joy_button_action("scoreboard", JOY_BUTTON_BACK)
	_add_joy_button_action("toggle_flashlight", JOY_BUTTON_DPAD_UP)
	# v0.2.2 (Bug #11): grenades bind to the SAME quick_* actions weapon_manager.gd reads,
	# so the D-pad throws exactly like [G] / [Q] / [F] on the keyboard. (They used to bind to
	# throw_* actions that nothing listened to, so controller grenades did nothing.)
	_add_joy_button_action("quick_frag", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button_action("quick_flash", JOY_BUTTON_DPAD_LEFT)
	_add_joy_button_action("quick_smoke", JOY_BUTTON_DPAD_DOWN)
	# New v0.1.9 actions (gamepad-only for now): cycle weapons + open the pause menu.
	_add_joy_button_action("weapon_next", JOY_BUTTON_RIGHT_SHOULDER)
	_add_joy_button_action("weapon_prev", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_button_action("pause_menu", JOY_BUTTON_START)

	# Triggers are analog axes: Right Trigger fires, Left Trigger aims down sights.
	_add_joy_axis_action("fire", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_joy_axis_action("ads", JOY_AXIS_TRIGGER_LEFT, 1.0)


func _add_key_action(action_name: String, keys: Array[Key]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key in keys:
		var ev := InputEventKey.new()
		ev.keycode = key
		if not InputMap.action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)


func _add_mouse_action(action_name: String, button: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	if not InputMap.action_has_event(action_name, ev):
		InputMap.action_add_event(action_name, ev)


## v0.1.9: bind a gamepad button to an action (creating the action if needed).
## device = -1 means "any connected controller".
func _add_joy_button_action(action_name: String, button: JoyButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var ev := InputEventJoypadButton.new()
	ev.device = -1
	ev.button_index = button
	if not InputMap.action_has_event(action_name, ev):
		InputMap.action_add_event(action_name, ev)


## v0.1.9: bind one direction of a gamepad axis (stick or trigger) to an action.
## axis_value is -1.0 or 1.0: which way the stick / trigger must move to press the action.
func _add_joy_axis_action(action_name: String, axis: JoyAxis, axis_value: float) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var ev := InputEventJoypadMotion.new()
	ev.device = -1
	ev.axis = axis
	ev.axis_value = axis_value
	if not InputMap.action_has_event(action_name, ev):
		InputMap.action_add_event(action_name, ev)
