extends RefCounted
## BioMech War — Arena Map Catalog & Lookup Helpers.
##
## Single source of truth for playable arena maps, display names, descriptions,
## and scene paths. Loaded everywhere via `preload("res://scripts/map_registry.gd")`
## (no bare `class_name` references) so fresh clones always compile cleanly.

const DEFAULT_MAP_ID: String = "sector7_ruins"

const MAPS: Array[Dictionary] = [
	{
		"id": "sector7_ruins",
		"name": "Sector 7 Ruins",
		"subtitle": "2029 Future-War Night",
		"scene_path": "res://scenes/sector7_ruins.tscn",
		"summary": "Scorched concrete ruins, broken highway overpass, sweeping searchlights & crimson bunker tunnel.",
	},
	{
		"id": "foundry_09",
		"name": "Foundry 09",
		"subtitle": "Cybernetics Assembly Plant",
		"scene_path": "res://scenes/foundry_09.tscn",
		"summary": "Multi-level steel catwalks, glowing crimson assembly vats & central RPG pedestal.",
	},
	{
		"id": "bio_vault",
		"name": "Sub-Level Bio-Vault",
		"subtitle": "Underground Research Lab",
		"scene_path": "res://scenes/bio_vault.tscn",
		"summary": "Claustrophobic server corridors, cyan cryo-tubes & tight close-quarters flanks.",
	},
	{
		"id": "deadlock_bridge",
		"name": "Deadlock Bridge",
		"subtitle": "Collapsed Highway Span",
		"scene_path": "res://scenes/deadlock_bridge.tscn",
		"summary": "Long ruined bridge sightlines, burnt-out convoy cover & under-bridge flank catwalks.",
	},
]


## Returns the catalog dictionary for `map_id`, falling back to `sector7_ruins` if unknown.
static func get_map(map_id: String) -> Dictionary:
	for entry: Dictionary in MAPS:
		if str(entry.get("id", "")) == map_id:
			return entry
	return MAPS[0]


## Returns the `.tscn` scene path for `map_id` (defaults to Sector 7 Ruins).
static func get_scene_path(map_id: String) -> String:
	var entry: Dictionary = get_map(map_id)
	return str(entry.get("scene_path", "res://scenes/sector7_ruins.tscn"))


## Returns the human-readable display name for `map_id`.
static func get_display_name(map_id: String) -> String:
	var entry: Dictionary = get_map(map_id)
	return str(entry.get("name", "Sector 7 Ruins"))


## Returns all valid map IDs in catalog order.
static func get_all_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry: Dictionary in MAPS:
		ids.append(str(entry.get("id", "")))
	return ids


## Returns true if `map_id` matches an entry in MAPS.
static func is_valid_map(map_id: String) -> bool:
	for entry: Dictionary in MAPS:
		if str(entry.get("id", "")) == map_id:
			return true
	return false
