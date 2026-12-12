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
const APP_VERSION: String = "0.1.8"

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
var fullscreen: bool = false                  # Window mode on desktop builds

var kills: int = 0
var deaths: int = 0

# v0.1.7 game modes + teams.
#   Free-For-All ("ffa"): everyone for themselves, first to MatchManager.KILL_LIMIT wins.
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


func _ready() -> void:
	_ensure_input_actions()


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
