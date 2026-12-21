extends Node
## AudioManager (Autoload: /root/AudioManager)
##
## Plays every sound effect and arena ambience in BioMech War.
##
## v0.4.0 (Slice 4C) — studio audio pack + permanent procedural fallback:
##   - At startup we first look for studio-mastered 48 kHz .ogg files in
##     res://assets/audio/sfx/<clip>_01.ogg, <clip>_02.ogg, ... (several variants
##     per sound, picked so the same variant never plays twice in a row).
##   - Any clip with NO .ogg file is synthesized from math exactly like before, so
##     the game still runs (and sounds right) with the audio folder deleted.
##   - Each sound is routed to a mixer bus from default_bus_layout.tres
##     (Weapons / Foley / Impacts -> World reverb, Feedback, Ambience, UI).
##   - set_arena_acoustics(map_id) tunes the World reverb per arena and starts that
##     arena's looping ambient bed (res://assets/audio/ambience/<map_id>.ogg).
##   - The .ogg files are rebuilt by assets/audio/tools/generate_audio_pack.py.
##
## How the procedural fallback works (beginner overview):
##   1. In _ready() we "render" every missing effect into a list of float samples
##      (skipped on headless / dedicated servers, which never play sound —
##      call ensure_clips_built() to synthesize on demand, e.g. from tests)
##      (numbers between -1.0 and 1.0, 22050 of them per second of audio).
##   2. Each effect is made by stacking simple LAYERS:
##        - filtered noise  -> cracks, blasts, footsteps, whooshes
##        - pitched tones   -> thumps, booms, chimes, ear-ringing
##        - metal "pings"   -> clicks, clacks, armor plates, hitmarkers
##   3. The float samples are converted to signed 16-bit PCM bytes and wrapped
##      in an AudioStreamWAV resource, which Godot can play directly.
##   4. A small POOL of AudioStreamPlayer / AudioStreamPlayer3D nodes is created
##      once and reused, so firing 900 rounds per minute never creates nodes
##      mid-fight (no frame drops, no garbage).
##
## Usage from any script:
##   AudioManager.play_gunshot("AR-15")
##   AudioManager.play_explosion(global_position)
##   AudioManager.play_hitmarker(true)
##
## Want real recorded sounds? Drop <clip>_01.ogg, <clip>_02.ogg ... into
## assets/audio/sfx/ — callers never need to change.

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

const SmokeManager := preload("res://scripts/smoke_manager.gd")

## Samples per second. 22050 Hz is plenty for punchy game SFX and keeps the
## generated clips small and fast to build.
const MIX_RATE: int = 22050

## How many sounds can overlap at once. When every player is busy the oldest
## one is reused (voice stealing), which is what most games do.
const POOL_2D_SIZE: int = 16
const POOL_3D_SIZE: int = 24
const DEFAULT_MAX_DISTANCE_3D: float = 80.0

const Combat := preload("res://scripts/combat_authority.gd")
const ImpactFX := preload("res://scripts/fx_manager.gd")

## Studio pack locations. Variants are numbered from 01 with no gaps.
const STUDIO_SFX_PATH: String = "res://assets/audio/sfx/%s_%02d.ogg"
const AMBIENCE_PATH: String = "res://assets/audio/ambience/%s.ogg"
const MAX_STUDIO_VARIANTS: int = 8

## Per-arena acoustics: World-bus reverb wet mix plus a matching room shape.
## Profiles can share a stereo bed while keeping their own spatial sources.
const ARENA_ACOUSTICS: Dictionary = {
	"switchyard_12": {"wet": 0.06, "room_size": 0.48, "damping": 0.5, "bed": "sector7_ruins"},
	"sector7_ruins": {"wet": 0.05, "room_size": 0.55, "damping": 0.55},   # open night ruins
	"deadlock_bridge": {"wet": 0.03, "room_size": 0.45, "damping": 0.7},  # wide open span, dry
	"foundry_09": {"wet": 0.13, "room_size": 0.78, "damping": 0.35},      # big steel hall
	"bio_vault": {"wet": 0.17, "room_size": 0.62, "damping": 0.3},        # hard concrete corridors
}
const DEFAULT_ARENA_ID: String = "sector7_ruins"
const Soundscape := preload("res://scripts/arena_soundscape.gd")
const DETAIL_BUS := {"strap": &"Foley", "settle": &"Foley", "select": &"UI", "engage": &"UI"}

## Which mixer bus each clip plays on (from default_bus_layout.tres). Clips not
## listed use "SFX". Missing buses fall back to SFX, then Master.
const CLIP_BUS: Dictionary = {
	"gun_r6": &"Weapons", "gun_ar15": &"Weapons", "gun_mp5": &"Weapons", "gun_1911": &"Weapons",
	"gun_rpg": &"Weapons", "gun_shotgun": &"Weapons", "gun_sniper": &"Weapons",
	"gun_plasma": &"Weapons",
	"rifle_release": &"Foley", "rifle_out": &"Foley", "rifle_seat": &"Foley",
	"rifle_bolt": &"Foley", "rifle_grip": &"Foley", "case_tick": &"Foley",
	"reload": &"Foley", "empty_click": &"Foley", "smoke_hiss": &"Foley",
	"footstep": &"Foley", "footstep_metal": &"Foley", "footstep_rubble": &"Foley",
	"bot_step_standard": &"Foley", "bot_step_enforcer": &"Foley", "bot_step_juggernaut": &"Foley",
	"impact_flesh": &"Impacts", "impact_metal": &"Impacts", "impact_concrete": &"Impacts", "explosion": &"Impacts",
	"flash_crack": &"Impacts", "smoke_pop": &"Impacts", "armor_hit": &"Impacts",
	"armor_break": &"Impacts",
	"hit_body": &"Feedback", "hit_head": &"Feedback", "kill_confirm": &"Feedback",
	"flash_ring": &"Feedback",
	"pickup_ammo": &"UI", "pickup_vest": &"UI", "pickup_rpg": &"UI",
}

## Footstep surfaces recognised from a floor collider's "audio_surface" metadata.
const FOOTSTEP_SURFACES: Array[String] = ["concrete", "metal", "rubble"]
const DEFAULT_SURFACE: String = "concrete"

## Fixed seed so the synthesized sounds are identical on every launch and on
## every machine (nice for multiplayer consistency and for debugging).
const SYNTH_SEED: int = 2029

## Global volume offset for every effect (in decibels). 0 = unchanged.
@export var sfx_volume_db: float = 0.0
## Load studio .ogg clips when present. false = procedural synth only (handy for A/B).
@export var use_studio_pack: bool = true

# ---------------------------------------------------------------------------
# Internal state
# ---------------------------------------------------------------------------

## clip name (String) -> Array of AudioStream variations (AudioStreamOggVorbis from
## the studio pack, or procedural AudioStreamWAV fallbacks).
## Several variations of the same sound (e.g. footsteps) avoid the robotic
## "machine-gun effect" of hearing the exact same clip over and over.
var _clips: Dictionary = {}
## True once _build_all_clips() has run. Headless / dedicated servers skip the
## (~900 ms) synthesis at startup; ensure_clips_built() builds on demand.
var _clips_built: bool = false
var _clips_skipped_headless: bool = false
var _studio_clip_count: int = 0
var _synth_clip_count: int = 0
## clip name -> index of the variant played last (so it is not repeated next time).
var _last_variant: Dictionary = {}

## Arena ambience & acoustics state.
var _ambience_player: AudioStreamPlayer = null
var _ambience_map_id: String = ""
var _soundscape: Soundscape
var _arena_acoustics_id: String = ""

var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _next_2d: int = 0
var _next_3d: int = 0

## Used while BUILDING sounds (seeded -> deterministic).
var _synth_rng := RandomNumberGenerator.new()
## Used while PLAYING sounds (random pitch/variant picks each shot).
var _play_rng := RandomNumberGenerator.new()

## Default bus for clips without a CLIP_BUS entry. Uses "SFX" if the project has one.
var _bus: StringName = &"Master"

var _smoke := SmokeManager.new()


func _init() -> void:
	_smoke.name = "SmokeManager"
	_smoke.presented.connect(play_smoke_hiss)
	add_child(_smoke)


func _ready() -> void:
	# Keep playing sounds even if the game tree is paused (e.g. pause menu clicks).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_synth_rng.seed = SYNTH_SEED
	_play_rng.randomize()
	if AudioServer.get_bus_index(&"SFX") != -1:
		_bus = &"SFX"

	_build_player_pools()
	_build_ambience_player()
	_soundscape = Soundscape.new()
	add_child(_soundscape)
	_soundscape.set_process(false)
	if should_skip_clip_synthesis():
		# Dedicated hosts have no speakers: start instantly instead of rendering
		# every effect. Playback calls quietly do nothing until ensure_clips_built().
		_clips_skipped_headless = true
		print("AudioManager: headless/dedicated server — skipped clip loading & synthesis")
	else:
		ensure_clips_built()


func _exit_tree() -> void:
	# The children have stopped, but the mixer still owns the previous block.
	# Allow it to release Ogg playback on final desktop shutdown only. No wait
	# on arena changes, silent servers or unused test instances.
	if should_skip_clip_synthesis() or not _clips_built:
		return
	var used := false
	for voice in get_children() + _soundscape.get_children():
		if (voice is AudioStreamPlayer or voice is AudioStreamPlayer3D) and voice.stream != null:
			voice.stop()
			voice.stream = null
			used = true
	if not used:
		return
	var block := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	OS.delay_msec(clampi(ceili(block * 2000.0), 20, 200))


## True when this process cannot (or should not) play audio: the headless display
## server, a dedicated_server export feature, or a `--dedicated-server` argument.
static func should_skip_clip_synthesis() -> bool:
	if DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server"):
		return true
	return OS.get_cmdline_args().has("--dedicated-server") \
			or OS.get_cmdline_user_args().has("--dedicated-server")


## Loads the studio pack and synthesizes any missing clip, if that has not happened
## yet. Desktop clients do this in _ready(); headless tests that exercise audio can
## call it explicitly. Idempotent.
func ensure_clips_built() -> void:
	if _clips_built:
		return
	_synth_rng.seed = SYNTH_SEED
	var start_ms: int = Time.get_ticks_msec()
	if use_studio_pack:
		_load_studio_clips()
		_load_detail_clips()
	_build_all_clips()
	print("AudioManager: %d studio clips + %d synthesized fallback clips in %d ms" % [
		_studio_clip_count, _synth_clip_count, Time.get_ticks_msec() - start_ms])
	_clips_built = true
	_clips_skipped_headless = false


## True once every clip (studio or procedural) is available for playback.
func are_clips_ready() -> bool:
	return _clips_built


## Number of playable variants for `clip_name` (0 if unknown or not built yet).
func get_clip_variant_count(clip_name: String) -> int:
	return (_clips.get(clip_name, []) as Array).size()


## True when `clip_name` plays studio .ogg files rather than procedural fallbacks.
func is_studio_clip(clip_name: String) -> bool:
	var variants: Array = _clips.get(clip_name, [])
	return not variants.is_empty() and not (variants[0] is AudioStreamWAV)


## Loads every res://assets/audio/sfx/<clip>_NN.ogg variant for the known clip names.
## ResourceLoader.exists() also works inside exported .pck files (where the raw .ogg
## is replaced by its imported resource), unlike listing the folder with DirAccess.
func _load_studio_clips() -> void:
	for clip_name: String in CLIP_BUS.keys():
		var variants: Array[AudioStream] = []
		for i in range(1, MAX_STUDIO_VARIANTS + 1):
			var path: String = STUDIO_SFX_PATH % [clip_name, i]
			if not ResourceLoader.exists(path):
				break
			var stream := load(path) as AudioStream
			if stream != null:
				variants.append(stream)
		if not variants.is_empty():
			_clips[clip_name] = variants
			_studio_clip_count += 1


## Optional accents sit over the existing surface sounds. The procedural
## fallback pack and dedicated hosts need no additional assets.
func _load_detail_clips() -> void:
	for family: String in DETAIL_BUS:
		var variants: Array[AudioStream] = []
		for i in (3 if family == "strap" else 1):
			var stem := "strap_%d" % i if family == "strap" else family
			var path := Soundscape.DETAIL_PATH % stem
			if ResourceLoader.exists(path):
				var stream := load(path) as AudioStream
				if stream != null:
					variants.append(stream)
		if not variants.is_empty():
			_clips[family] = variants
			_studio_clip_count += 1


## Synthesizes `count` procedural variants of `clip_name` unless the studio pack
## already supplied it. `builder` returns one AudioStreamWAV per call.
func _synth_clip(clip_name: String, builder: Callable, count: int) -> void:
	if _clips.has(clip_name):
		return
	var variants: Array[AudioStream] = []
	for i in count:
		variants.append(builder.call())
	_clips[clip_name] = variants
	_synth_clip_count += 1


## Mixer bus for `clip_name`, falling back to SFX / Master if the layout lacks it.
func get_clip_bus(clip_name: String) -> StringName:
	var wanted: StringName = CLIP_BUS.get(clip_name, DETAIL_BUS.get(clip_name, _bus))
	if AudioServer.get_bus_index(wanted) != -1:
		return wanted
	return _bus


# ===========================================================================
# ARENA ACOUSTICS & AMBIENCE
# ===========================================================================

## Tunes the World-bus reverb for `map_id` (smooth fade) and starts that arena's
## looping ambient bed. Unknown ids use Sector 7. Call stop_arena_ambience() (or
## let ArenaSession do it on exit) when returning to the menu.
func set_arena_acoustics(map_id: String) -> void:
	var id: String = map_id if ARENA_ACOUSTICS.has(map_id) else DEFAULT_ARENA_ID
	_arena_acoustics_id = id
	var preset: Dictionary = ARENA_ACOUSTICS[id]
	var reverb: AudioEffectReverb = _get_world_reverb()
	if reverb != null:
		reverb.room_size = float(preset["room_size"])
		reverb.damping = float(preset["damping"])
	if should_skip_clip_synthesis():
		return
	_start_ambience(id, reverb)


func _start_ambience(id: String, reverb: AudioEffectReverb) -> void:
	var preset: Dictionary = ARENA_ACOUSTICS[id]
	var bed_path := AMBIENCE_PATH % preset.get("bed", id)
	if not use_studio_pack or not ResourceLoader.exists(bed_path):
		stop_arena_ambience()
		if reverb != null:
			reverb.wet = preset.wet
		return
	if id == _ambience_map_id and _ambience_player.playing:
		return
	var stream := load(bed_path) as AudioStream
	if stream == null:
		stop_arena_ambience()
		return
	_ambience_map_id = id
	_ambience_player.stream = stream
	_ambience_player.volume_db = Soundscape.SILENCE
	_ambience_player.play()
	_soundscape.start(id, _ambience_player, reverb, preset.wet)


## Arena id whose acoustics are active ("" before the first arena loads).
func get_arena_acoustics_id() -> String:
	return _arena_acoustics_id


## Target World reverb wet mix for `map_id` (0..1).
static func get_arena_reverb_wet(map_id: String) -> float:
	var id: String = map_id if ARENA_ACOUSTICS.has(map_id) else DEFAULT_ARENA_ID
	return float(ARENA_ACOUSTICS[id]["wet"])


## Arena id of the ambient bed currently playing ("" when silent).
func get_ambience_map_id() -> String:
	return _ambience_map_id


## Fades the arena ambience out and stops it. Pass a map id to stop only if that
## arena's bed is the one playing (so a newly loaded arena is never cut off).
func stop_arena_ambience(only_map_id: String = "") -> void:
	if only_map_id != "" and only_map_id != _ambience_map_id:
		return
	_ambience_map_id = ""
	_soundscape.fade_out()


func _build_ambience_player() -> void:
	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbienceBed"
	_ambience_player.bus = &"Ambience" if AudioServer.get_bus_index(&"Ambience") != -1 else _bus
	_ambience_player.volume_db = Soundscape.SILENCE
	add_child(_ambience_player)


## The World bus reverb effect, or null if the bus layout does not provide one.
func _get_world_reverb() -> AudioEffectReverb:
	var idx: int = AudioServer.get_bus_index(&"World")
	if idx == -1:
		return null
	for e in AudioServer.get_bus_effect_count(idx):
		var fx: AudioEffect = AudioServer.get_bus_effect(idx, e)
		if fx is AudioEffectReverb:
			return fx
	return null


# ===========================================================================
# SURFACE LOOKUP
# ===========================================================================

## Footstep surface ("concrete", "metal", "rubble") under `body`, read from the
## "audio_surface" metadata the arena scripts put on floor colliders. Uses the
## body's last floor contact when it has one, else a short ray down from its feet
## (remote replicas never run floor physics). Defaults to "concrete".
static func resolve_footstep_surface(body: Node3D) -> String:
	if body == null or not body.is_inside_tree():
		return DEFAULT_SURFACE
	var floor_collider: Object = null
	if body is CharacterBody3D:
		var cb := body as CharacterBody3D
		for i in cb.get_slide_collision_count():
			var col: KinematicCollision3D = cb.get_slide_collision(i)
			if col != null and col.get_normal().dot(cb.up_direction) > 0.6:
				floor_collider = col.get_collider()
				break
	if floor_collider == null:
		var world: World3D = body.get_world_3d()
		if world == null or world.direct_space_state == null:
			return DEFAULT_SURFACE
		var origin: Vector3 = body.global_position
		var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.4, origin + Vector3.DOWN * 0.7)
		if body is CollisionObject3D:
			query.exclude = [(body as CollisionObject3D).get_rid()]
		var hit: Dictionary = world.direct_space_state.intersect_ray(query)
		floor_collider = hit.get("collider")
	return surface_of(floor_collider)


## Reads "audio_surface" metadata from `collider` (or a parent up to two levels).
static func surface_of(collider: Object) -> String:
	var node := collider as Node
	for _depth in 3:
		if node == null:
			break
		if node.has_meta("audio_surface"):
			var surface: String = str(node.get_meta("audio_surface")).to_lower()
			return surface if FOOTSTEP_SURFACES.has(surface) else DEFAULT_SURFACE
		node = node.get_parent()
	return DEFAULT_SURFACE


# ===========================================================================
# PUBLIC API
# ===========================================================================

## Plays a synthesized clip at `world_pos` using the pooled AudioStreamPlayer3D
## system with inverse-distance attenuation and distant low-pass muffling.
func play_3d(
	clip_name: String,
	world_pos: Vector3,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	max_distance: float = DEFAULT_MAX_DISTANCE_3D
) -> void:
	var safe_max_dist: float = maxf(max_distance, 5.0)
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	# 3D audio needs an active Camera3D (the "ears").
	if cam == null:
		if DisplayServer.get_name() == "headless":
			return
		_play_2d(clip_name, volume_db - 6.0, pitch_scale)
		return
	# Cull far-away sounds before stealing a 3D pool voice.
	if cam.global_position.distance_to(world_pos) > safe_max_dist * 1.15:
		return
	var clip: AudioStream = _pick_clip(clip_name)
	if clip == null:
		return
	var p: AudioStreamPlayer3D = _get_3d_player()
	p.stream = clip
	p.bus = get_clip_bus(clip_name)
	# Our parent is a plain Node (not Node3D), so global_position is world space.
	p.global_position = world_pos
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.max_distance = safe_max_dist
	p.unit_size = clampf(safe_max_dist * 0.14, 4.0, 22.0)
	p.volume_db = volume_db + sfx_volume_db
	p.max_db = maxf(p.volume_db + 3.0, 6.0)
	p.pitch_scale = clampf(pitch_scale, 0.25, 4.0)
	p.play()


## Gunshot for the given weapon name (matches weapon_manager.gd names).
## Pass `world_pos` to play in 3D spatial audio; omit for flat 2D first-person audio.
func play_gunshot(weapon_name: String, world_pos: Vector3 = Vector3.INF) -> void:
	if world_pos.is_finite():
		play_gunshot_3d(weapon_name, world_pos)
		return
	var spec: Dictionary = _gunshot_spec(weapon_name)
	_play_2d(String(spec["clip"]), float(spec["vol_2d"]), _jitter(float(spec["jitter"])))


## Plays a weapon gunshot in 3D space with weapon-appropriate carry distance.
func play_gunshot_3d(weapon_name: String, world_pos: Vector3) -> void:
	var spec: Dictionary = _gunshot_spec(weapon_name)
	play_3d(
		String(spec["clip"]),
		world_pos,
		float(spec["vol_3d"]),
		_jitter(float(spec["jitter"])),
		float(spec["max_dist"])
	)


## Broadcasts a spatial 3D gunshot to all other peers in multiplayer.
func broadcast_gunshot_3d(weapon_name: String, world_pos: Vector3, shooter: int = 1) -> void:
	if _is_multiplayer() and multiplayer.is_server():
		_rpc_play_gunshot_3d.rpc(weapon_name, world_pos, shooter)


func play_case_tick(point: Vector3, shell: bool) -> void:
	# Quiet local detail must never steal an active combat voice.
	for voice in _pool_3d:
		if not voice.playing:
			play_3d("case_tick", point, -21 if shell else -17, .69 if shell else 1.0, 6)
			return


func play_impact_3d(world_pos: Vector3, category: String) -> void:
	match category:
		"metal":
			play_3d("impact_metal", world_pos, -4.0, _jitter(0.08), 48.0)
		"armor":
			play_3d("impact_metal", world_pos, -7.0, 0.78 * _jitter(0.05), 38.0)
		"flesh":
			play_3d("impact_flesh", world_pos, -6.0, _jitter(0.08), 28.0)
		"rubble":
			play_3d("impact_concrete", world_pos, -6.0, 0.72 * _jitter(0.08), 38.0)
		"concrete":
			play_3d("impact_concrete", world_pos, -6.0, _jitter(0.10), 42.0)


## One spatial sound per shot, even when multiple pellets land.
func broadcast_impacts(impacts: Array, limit: int = 1) -> void:
	if not _is_host() or impacts.is_empty():
		return
	var batch := ImpactFX.select_impacts(impacts, clampi(limit, 1, 4))
	_present_impacts(batch)
	if _is_multiplayer():
		_rpc_impacts.rpc(batch)


func _present_impacts(batch: Array) -> void:
	if batch.is_empty() or batch.size() > 4:
		return
	ImpactFX.spawn_impact_batch(get_tree().current_scene, batch)
	play_impact_3d(batch[0].position, batch[0].category)


const CONTACT_LEVELS := {"release": -10.0, "out": -12.0, "seat": -6.0, "bolt": -7.0, "grip": -15.0}


## The local rifle timeline owns contact times, including cancel and empty.
func play_rifle_contact(cue: String) -> void:
	if CONTACT_LEVELS.has(cue):
		_play_2d("rifle_" + cue, CONTACT_LEVELS[cue], 1.0)


## Magazine out / magazine in "click-clack".
func play_reload() -> void:
	_play_2d("reload", -4.0, _jitter(0.03))


## Dry trigger click when the magazine is empty.
func play_empty_click() -> void:
	_play_2d("empty_click", -6.0, _jitter(0.04))


## Hit confirmation: soft tick for body shots, bright metallic ping for headshots.
func play_hitmarker(is_headshot: bool) -> void:
	if is_headshot:
		_play_2d("hit_head", -5.0, _jitter(0.02))
	else:
		_play_2d("hit_body", -8.0, _jitter(0.05))


## Elimination confirmation cue: punchy tactile thump + crisp ascending chime.
func play_kill_confirm(is_headshot: bool = false) -> void:
	var pitch: float = 1.08 if is_headshot else 1.0
	_play_2d("kill_confirm", -2.5, pitch * _jitter(0.015))


## Big explosion. Pass the world position to hear it in 3D (louder when close).
## With no position (Vector3.ZERO) it plays as a flat 2D sound instead.
func play_explosion(pos: Vector3 = Vector3.ZERO) -> void:
	if pos == Vector3.ZERO:
		_play_2d("explosion", 0.0, _jitter(0.05))
	else:
		play_3d("explosion", pos, 6.0, _jitter(0.05), 140.0)


## Plays a 3D explosion locally and broadcasts it to remote peers in multiplayer.
func broadcast_explosion_3d(world_pos: Vector3) -> void:
	play_explosion(world_pos)
	if _is_multiplayer() and multiplayer.is_server():
		_rpc_play_explosion_3d.rpc(world_pos)


## Flashbang: a sharp crack plus a high "ear-ringing" tone.
## intensity 0..1 scales how loud the ringing is (1.0 = staring right at it).
func play_flashbang(intensity: float = 1.0) -> void:
	var amount: float = clampf(intensity, 0.0, 1.0)
	_play_2d("flash_crack", -1.0, _jitter(0.03))
	if amount > 0.01:
		# linear_to_db converts a 0..1 loudness into decibels (1.0 -> 0 dB).
		_play_2d("flash_ring", -6.0 + linear_to_db(amount), 1.0)


## Smoke canister valve pop. Plays in 3D when a world position is given.
func play_smoke_pop(pos: Vector3 = Vector3.ZERO) -> void:
	if pos == Vector3.ZERO:
		_play_2d("smoke_pop", -2.0, _jitter(0.05))
	else:
		play_3d("smoke_pop", pos, 2.5, _jitter(0.05), 70.0)


## Smoke grenade pressurized pop + gas hiss. Plays in 3D when a world position is given.
func play_smoke_hiss(pos: Vector3 = Vector3.ZERO) -> void:
	if pos == Vector3.ZERO:
		_play_2d("smoke_pop", -2.5, _jitter(0.05))
		_play_2d("smoke_hiss", -3.0, _jitter(0.04))
	else:
		play_3d("smoke_pop", pos, 2.5, _jitter(0.05), 70.0)
		play_3d("smoke_hiss", pos, 3.0, _jitter(0.04), 55.0)


## Bullet striking body armor. broke = true adds a distinct ceramic/steel shatter.
func play_armor_hit(broke: bool = false) -> void:
	_play_2d("armor_hit", -4.0, _jitter(0.06))
	if broke:
		_play_2d("armor_break", -1.5, _jitter(0.03))


## Spatial 3D armor hit / break feedback for nearby observers.
func play_armor_hit_3d(world_pos: Vector3, broke: bool = false) -> void:
	play_3d("armor_hit", world_pos, -1.0, _jitter(0.06), 45.0)
	if broke:
		play_3d("armor_break", world_pos, 1.5, _jitter(0.03), 55.0)


## First-person footstep on `surface` ("concrete", "metal", "rubble").
## Sprinting steps are a bit louder and snappier.
func play_footstep(sprinting: bool = false, surface: String = DEFAULT_SURFACE, crouched := false, rifle := false) -> void:
	var clip_name: String = _surface_clip(surface)
	var vol: float = -8.0 if sprinting else (-17.0 if crouched else -12.0)
	if clip_name == "footstep_metal":
		vol += 0.5
	if sprinting:
		_play_2d(clip_name, vol, 1.08 + _play_rng.randf_range(-0.05, 0.05))
	else:
		_play_2d(clip_name, vol, _jitter(0.06))
	# Clothing brushes the harness just after contact. Its onset is baked into
	# each variation so it cannot fire late on a pause or scene change.
	if crouched and rifle:
		_play_2d("strap", -29.0, _jitter(0.05))
	elif not crouched:
		_play_2d("strap", -16.0 if sprinting else -23.0, _jitter(0.08))


func play_landing(surface: String, fall_speed: float) -> void:
	var weight := smoothstep(3.0, 11.0, fall_speed)
	_play_2d(_surface_clip(surface), lerpf(-13.0, -6.0, weight), 0.88)
	_play_2d("settle", lerpf(-16.0, -6.0, weight), lerpf(1.12, 0.87, weight))


## Audition the same mix as live play without changing the active map or
## stealing a gameplay voice. Stop the looping bed even if Settings closes.
var _sample: AudioStreamPlayer
var _sample_timer: Timer


func play_sample(bus: String) -> void:
	if _sample == null:
		_sample = AudioStreamPlayer.new()
		add_child(_sample)
		_sample_timer = Timer.new()
		_sample_timer.one_shot = true
		_sample_timer.timeout.connect(stop_sample)
		add_child(_sample_timer)
	stop_sample()
	match bus:
		"Ambience":
			_sample.stream = load(AMBIENCE_PATH % DEFAULT_ARENA_ID)
			_sample.volume_db = -10.0
		"Feedback":
			_sample.stream = _pick_clip("hit_head")
			_sample.volume_db = -5.0 + sfx_volume_db
		"UI":
			_sample.stream = _pick_clip("select")
			_sample.volume_db = -19.0 + sfx_volume_db
		_:
			return
	if _sample.stream != null:
		_sample.bus = bus
		_sample.play()
		_sample_timer.start(3.0)


func stop_sample() -> void:
	if _sample != null:
		_sample_timer.stop()
		_sample.stop()
		_sample.stream = null


func play_menu_cue(deploy := false) -> void:
	_play_2d("engage" if deploy else "select", -14.0 if deploy else -19.0, 1.0)


## Two short radio tones with a squelch tail. Build once, only for the trial.
func play_signal_warning() -> void:
	if _clips_skipped_headless:
		return
	if not _clips.has("signal_warning"):
		var b := _new_buffer(0.5)
		_add_noise(b, 0.0, 0.48, 0.13, 0.22, 3200.0, 1100.0)
		_add_tone(b, 0.04, 0.14, 820.0, 820.0, 1.0, 0.6, 0.005, 0.09)
		_add_tone(b, 0.23, 0.16, 1200.0, 1200.0, 1.0, 0.55, 0.005, 0.09)
		_clips["signal_warning"] = [_to_wav(b, 0.6, 1.0)]
	_play_2d("signal_warning", -12.0, 1.0)


## Human footstep clip for a surface name (aliases like "grate"/"gravel" accepted).
static func _surface_clip(surface: String) -> String:
	match surface.to_lower():
		"metal", "grate", "steel":
			return "footstep_metal"
		"rubble", "gravel", "debris":
			return "footstep_rubble"
	return "footstep"


## Spatial 3D footstep with distinct bot tier signatures ("standard", "enforcer",
## "juggernaut") and subtle surface variation ("concrete", "metal", "rubble").
func play_footstep_3d(
	world_pos: Vector3,
	tier: String = "",
	surface: String = "concrete",
	sprinting: bool = false
) -> void:
	var surface_key: String = surface.to_lower()
	var surface_pitch: float = 1.0
	var surface_vol: float = 0.0
	match surface_key:
		"metal", "grate", "steel":
			surface_pitch = 1.06
			surface_vol = 1.0
		"rubble", "gravel", "debris":
			surface_pitch = 0.94
			surface_vol = -0.5

	var sprint_vol: float = 2.5 if sprinting else 0.0
	var sprint_pitch: float = 1.06 if sprinting else 1.0
	var clip_name: String = "footstep"
	var base_vol: float = -6.0
	var max_dist: float = 26.0

	match tier.to_lower():
		"juggernaut":
			clip_name = "bot_step_juggernaut"
			base_vol = 3.0
			max_dist = 58.0
		"enforcer":
			clip_name = "bot_step_enforcer"
			base_vol = -1.5
			max_dist = 42.0
		"standard":
			clip_name = "bot_step_standard"
			base_vol = -5.0
			max_dist = 32.0
		_:
			match surface_key:
				"metal", "grate", "steel":
					clip_name = "footstep_metal"
				"rubble", "gravel", "debris":
					clip_name = "footstep_rubble"
				_:
					clip_name = "footstep"

	play_3d(
		clip_name,
		world_pos,
		base_vol + surface_vol + sprint_vol,
		surface_pitch * sprint_pitch * _jitter(0.06),
		max_dist
	)
	# Biomech tiers keep their own servo/stomp signature; layer a quiet surface
	# contact underneath (clang on catwalks, crunch on rubble) so floors still read.
	if clip_name.begins_with("bot_step_") and surface_key != DEFAULT_SURFACE:
		play_3d(_surface_clip(surface_key), world_pos, base_vol - 7.0, _jitter(0.06), max_dist * 0.8)


## Pickup chime. pickup_type matches pickup.gd keys: "ammo", "vest", "rpg".
func play_pickup(pickup_type: String) -> void:
	match pickup_type.to_lower():
		"vest", "armor":
			_play_2d("pickup_vest", -6.0, 1.0)
		"rpg", "rocket":
			_play_2d("pickup_rpg", -6.0, 1.0)
		_:
			_play_2d("pickup_ammo", -6.0, 1.0)


# ===========================================================================
# HOST-AUTHORITATIVE SMOKE VOLUME REPLICATION & SPATIAL AUDIO RPCS
# ===========================================================================

## Compatibility entry points for existing projectiles and RPC callers.
func replicate_smoke_volume(origin: Vector3, radius := 5.5, duration := 10.0) -> void:
	_smoke.spawn_smoke_volume(origin, radius, duration)


func get_active_smoke_volumes() -> Array[Dictionary]:
	return _smoke.get_active_smoke_volumes()


@rpc("authority", "call_local", "reliable")
func _rpc_spawn_smoke_volume(origin: Vector3, radius: float, duration: float, server_expiry_msec: int) -> void:
	_smoke._rpc_spawn_smoke_volume(origin, radius, duration, server_expiry_msec)


@rpc("authority", "call_remote", "unreliable")
func _rpc_play_gunshot_3d(weapon_name: String, world_pos: Vector3, shooter: int) -> void:
	if multiplayer.get_unique_id() != shooter and Combat.in_arena(world_pos):
		play_gunshot_3d(weapon_name, world_pos)


@rpc("authority", "call_remote", "unreliable")
func _rpc_impacts(batch: Array) -> void:
	_present_impacts(batch)


@rpc("authority", "call_remote", "unreliable")
func _rpc_play_explosion_3d(world_pos: Vector3) -> void:
	if Combat.in_arena(world_pos):
		play_explosion(world_pos)


func _is_multiplayer() -> bool:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and bool(nm.call("is_multiplayer_active"))


func _is_host() -> bool:
	return not _is_multiplayer() or multiplayer.is_server()


func _gunshot_spec(weapon_name: String) -> Dictionary:
	match weapon_name:
		"R-6":
			return {"clip": "gun_r6", "vol_2d": -2.0, "vol_3d": 2.0, "jitter": 0.02, "max_dist": 95.0}
		"AR-15":
			return {"clip": "gun_ar15", "vol_2d": -2.0, "vol_3d": 2.0, "jitter": 0.04, "max_dist": 95.0}
		"MP5":
			return {"clip": "gun_mp5", "vol_2d": -4.0, "vol_3d": -0.5, "jitter": 0.05, "max_dist": 68.0}
		"1911 .45":
			return {"clip": "gun_1911", "vol_2d": -1.0, "vol_3d": 1.5, "jitter": 0.03, "max_dist": 80.0}
		"RPG-7", "RPG":
			return {"clip": "gun_rpg", "vol_2d": 0.0, "vol_3d": 4.5, "jitter": 0.02, "max_dist": 130.0}
		"M870 SHOTGUN":
			return {"clip": "gun_shotgun", "vol_2d": 0.0, "vol_3d": 3.5, "jitter": 0.03, "max_dist": 100.0}
		"M24 SNIPER":
			return {"clip": "gun_sniper", "vol_2d": 0.5, "vol_3d": 4.5, "jitter": 0.02, "max_dist": 135.0}
		"PHASE-40 PLASMA":
			return {"clip": "gun_plasma", "vol_2d": -1.5, "vol_3d": 2.0, "jitter": 0.03, "max_dist": 85.0}
		_:
			return {"clip": "gun_ar15", "vol_2d": -3.0, "vol_3d": 1.0, "jitter": 0.05, "max_dist": 85.0}


# ===========================================================================
# PLAYER POOLS
# ===========================================================================

func _build_player_pools() -> void:
	for i in POOL_2D_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "SFX2D_%d" % i
		p.bus = _bus
		add_child(p)
		_pool_2d.append(p)

	for i in POOL_3D_SIZE:
		var p3 := AudioStreamPlayer3D.new()
		p3.name = "SFX3D_%d" % i
		p3.bus = _bus
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.unit_size = 11.0          # Distance (m) at which the sound is at full volume.
		p3.max_distance = DEFAULT_MAX_DISTANCE_3D
		p3.max_db = 6.0
		p3.attenuation_filter_cutoff_hz = 5500.0  # Far sounds get naturally muffled.
		p3.attenuation_filter_db = -18.0
		p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p3)
		_pool_3d.append(p3)


## Picks a free player, or steals the next one round-robin if all are busy.
func _get_2d_player() -> AudioStreamPlayer:
	for i in POOL_2D_SIZE:
		var idx: int = (_next_2d + i) % POOL_2D_SIZE
		if not _pool_2d[idx].playing:
			_next_2d = (idx + 1) % POOL_2D_SIZE
			return _pool_2d[idx]
	var stolen: AudioStreamPlayer = _pool_2d[_next_2d]
	_next_2d = (_next_2d + 1) % POOL_2D_SIZE
	return stolen


func _get_3d_player() -> AudioStreamPlayer3D:
	for i in POOL_3D_SIZE:
		var idx: int = (_next_3d + i) % POOL_3D_SIZE
		if not _pool_3d[idx].playing:
			_next_3d = (idx + 1) % POOL_3D_SIZE
			return _pool_3d[idx]
	var stolen: AudioStreamPlayer3D = _pool_3d[_next_3d]
	_next_3d = (_next_3d + 1) % POOL_3D_SIZE
	return stolen


## Random variant of `clip_name`, never the same one twice in a row (when the clip
## has 2+ variants) so rapid fire and footsteps never sound like a loop.
func _pick_clip(clip_name: String) -> AudioStream:
	if _clips_skipped_headless:
		return null  # Dedicated/headless: synthesis was skipped on purpose; stay silent.
	var variants: Array = _clips.get(clip_name, [])
	if variants.is_empty():
		if DETAIL_BUS.has(clip_name):
			return null
		push_warning("AudioManager: unknown clip '%s'" % clip_name)
		return null
	var idx: int = pick_variant_index(variants.size(), int(_last_variant.get(clip_name, -1)), _play_rng)
	_last_variant[clip_name] = idx
	return variants[idx]


## Non-repeating random index in 0..count-1 that differs from `last` when count > 1.
static func pick_variant_index(count: int, last: int, rng: RandomNumberGenerator) -> int:
	if count <= 1:
		return 0
	if last < 0 or last >= count:
		return rng.randi() % count
	# Pick from the other count-1 slots, then skip over `last`.
	var idx: int = rng.randi() % (count - 1)
	return idx + 1 if idx >= last else idx


func _play_2d(clip_name: String, volume_db: float, pitch: float) -> void:
	var clip: AudioStream = _pick_clip(clip_name)
	if clip == null:
		return
	var p: AudioStreamPlayer = _get_2d_player()
	p.stream = clip
	p.bus = get_clip_bus(clip_name)
	p.volume_db = volume_db + sfx_volume_db
	p.pitch_scale = pitch
	p.play()


func _play_3d(clip_name: String, pos: Vector3, volume_db: float, pitch: float, max_distance: float = DEFAULT_MAX_DISTANCE_3D) -> void:
	play_3d(clip_name, pos, volume_db, pitch, max_distance)


## Small random pitch change (e.g. 0.04 -> 0.96..1.04) so repeats sound natural.
func _jitter(amount: float) -> float:
	return 1.0 + _play_rng.randf_range(-amount, amount)


# ===========================================================================
# CLIP DESIGN — each function below "composes" one sound from layers.
# Times and lengths are in seconds; frequencies in Hz.
# ===========================================================================

## Synthesizes every clip the studio pack did not provide (all of them when the
## assets/audio/sfx folder is missing). Variant counts are the procedural ones.
func _build_all_clips() -> void:
	_synth_clip("gun_ar15", _make_ar15, 2)
	_synth_clip("gun_mp5", _make_mp5, 2)
	_synth_clip("gun_1911", _make_1911, 2)
	_synth_clip("gun_rpg", _make_rpg, 1)
	_synth_clip("gun_shotgun", _make_shotgun, 2)
	_synth_clip("gun_sniper", _make_sniper, 2)
	_synth_clip("gun_plasma", _make_plasma, 2)
	_synth_clip("smoke_pop", _make_smoke_pop, 2)
	_synth_clip("smoke_hiss", _make_smoke_hiss, 2)
	_synth_clip("impact_flesh", _make_impact_flesh, 2)
	_synth_clip("impact_metal", _make_impact_metal, 2)
	_synth_clip("impact_concrete", _make_impact_concrete, 2)
	_synth_clip("reload", _make_reload, 1)
	_synth_clip("empty_click", _make_empty_click, 1)
	_synth_clip("hit_body", _make_hit_body, 1)
	_synth_clip("hit_head", _make_hit_head, 1)
	_synth_clip("kill_confirm", _make_kill_confirm, 1)
	_synth_clip("explosion", _make_explosion, 2)
	_synth_clip("flash_crack", _make_flash_crack, 1)
	_synth_clip("flash_ring", _make_flash_ring, 1)
	_synth_clip("armor_hit", _make_armor_hit, 2)
	_synth_clip("armor_break", _make_armor_break, 1)
	_synth_clip("footstep", _make_footstep, 4)
	_synth_clip("footstep_metal", _make_footstep_metal, 3)
	_synth_clip("footstep_rubble", _make_footstep_rubble, 3)
	_synth_clip("bot_step_standard", _make_bot_step_standard, 3)
	_synth_clip("bot_step_enforcer", _make_bot_step_enforcer, 3)
	_synth_clip("bot_step_juggernaut", _make_bot_step_juggernaut, 3)
	_synth_clip("pickup_ammo", _make_chime.bind([880.0, 1318.5], 0.07, false), 1)
	_synth_clip("pickup_vest", _make_chime.bind([659.3, 987.8, 1318.5], 0.06, false), 1)
	_synth_clip("pickup_rpg", _make_chime.bind([523.3, 784.0], 0.09, true), 1)
	_synth_clip("gun_r6", preload("res://scripts/r6_carbine.gd").shot.bind(self), 1)
	# Append so the deterministic noise in legacy clips stays identical.
	for cue in CONTACT_LEVELS:
		_synth_clip("rifle_" + cue, _make_rifle_contact.bind(cue), 1)

	_synth_clip("case_tick", _make_case_tick, 1)


func _make_case_tick() -> AudioStreamWAV:
	var b := _new_buffer(.115)
	_add_noise(b, 0, .013, .36, .003, 8900, 3500)
	_add_metal(b, 0, .105, 2850, .55, .022)
	_add_metal(b, .004, .075, 3870, .23, .016)
	return _to_wav(b, .62, 1.2)


## AR-15 (5.56): very sharp supersonic crack + punchy low thump + short room echo.
func _make_ar15() -> AudioStreamWAV:
	var b := _new_buffer(0.5)
	_add_noise(b, 0.0, 0.04, 1.0, 0.006, 9500.0, 2500.0)       # supersonic crack
	_add_noise(b, 0.0, 0.25, 0.8, 0.04, 3500.0, 250.0)         # muzzle blast body
	_add_tone(b, 0.0, 0.25, 170.0, 55.0, 0.03, 0.9, 0.0005, 0.07)  # chest thump
	_add_noise(b, 0.015, 0.48, 0.2, 0.14, 1200.0, 80.0, 0.01)   # room / ruins echo
	return _to_wav(b, 0.95, 2.5)


## MP5 (9mm SMG): tight, compact, slightly suppressed "pop" with bolt clatter.
func _make_mp5() -> AudioStreamWAV:
	var b := _new_buffer(0.28)
	_add_noise(b, 0.0, 0.12, 0.9, 0.018, 2600.0, 400.0)        # muffled pop
	_add_tone(b, 0.0, 0.12, 230.0, 95.0, 0.015, 0.6, 0.0005, 0.03)
	_add_metal(b, 0.012, 0.05, 2400.0, 0.15, 0.01)             # bolt clatter
	_add_noise(b, 0.01, 0.26, 0.12, 0.05, 900.0, 80.0, 0.005)   # short tail
	return _to_wav(b, 0.85, 1.8)


## 1911 .45 ACP: slower, heavier subsonic round — big low-mid "boom".
func _make_1911() -> AudioStreamWAV:
	var b := _new_buffer(0.65)
	_add_noise(b, 0.0, 0.04, 0.6, 0.008, 6000.0, 1500.0)       # small crack
	_add_noise(b, 0.0, 0.3, 1.0, 0.065, 2000.0, 150.0)          # heavy blast body
	_add_tone(b, 0.0, 0.4, 125.0, 45.0, 0.05, 1.0, 0.0008, 0.12)  # .45 boom
	_add_noise(b, 0.02, 0.62, 0.25, 0.2, 800.0, 60.0, 0.01)     # echo tail
	return _to_wav(b, 0.95, 3.0)


## RPG-7: launch thump + rocket motor whoosh that sweeps away.
func _make_rpg() -> AudioStreamWAV:
	var b := _new_buffer(1.4)
	_add_tone(b, 0.0, 0.5, 95.0, 35.0, 0.08, 1.0, 0.001, 0.15)   # launch thump
	_add_noise(b, 0.0, 0.15, 0.8, 0.03, 3000.0, 200.0)           # ejection pop
	_add_whoosh(b, 0.03, 1.35, 0.7, 4500.0, 700.0, 0.06, 0.45)   # rocket motor
	_add_noise(b, 0.05, 1.3, 0.15, 0.4, 300.0, 40.0, 0.05)       # low rumble
	return _to_wav(b, 0.95, 2.0)


## M870 Tactical Shotgun: heavy wide-band 12-gauge boom + metallic pump-rack click tail.
func _make_shotgun() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.85)
	_add_noise(b, 0.0, 0.06, 1.0, 0.012, 9000.0, 1400.0)            # sharp wide-band blast transient
	_add_noise(b, 0.0, 0.36, 1.15, 0.075, 2800.0, 90.0)             # heavy wide-band shotgun boom
	_add_tone(b, 0.0, 0.42, 115.0, 36.0, 0.055, 1.2, 0.0008, 0.14)  # deep chest-thumping sub punch
	_add_noise(b, 0.02, 0.65, 0.28, 0.18, 950.0, 55.0, 0.01)        # ruins reverberation tail
	# Subtle metallic pump-rack "chk-chk" tail after the blast clears
	_add_noise(b, 0.34, 0.04, 0.28, 0.009, 6500.0, 1800.0)
	_add_metal(b, 0.34, 0.09, 1650.0, 0.22, 0.018)                  # pump back
	_add_noise(b, 0.48, 0.04, 0.34, 0.010, 5800.0, 1400.0)
	_add_metal(b, 0.48, 0.11, 1320.0, 0.28, 0.022)                  # pump forward lock
	return _to_wav(b, 0.98, 3.2)


## M24 Precision Sniper Rifle: sharp supersonic crack + deep resonant thump + canyon echo.
func _make_sniper() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(1.15)
	_add_noise(b, 0.0, 0.055, 1.2, 0.008, 10800.0, 3000.0)          # piercing supersonic crack
	_add_noise(b, 0.0, 0.32, 0.95, 0.055, 3400.0, 180.0)            # high-pressure muzzle bark
	_add_tone(b, 0.0, 0.48, 140.0, 40.0, 0.045, 1.15, 0.0005, 0.14) # deep resonant rifle thump
	_add_metal(b, 0.0, 0.12, 2100.0, 0.18, 0.025)                   # crisp receiver ring
	_add_noise(b, 0.03, 1.08, 0.30, 0.34, 1400.0, 90.0, 0.015)      # long Sector 7 echo tail
	return _to_wav(b, 0.98, 2.8)


## Phase-40 Plasma Rifle: Terminator-style high-energy descending plasma zap + sub-bass pulse.
func _make_plasma() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.48)
	# Primary high-energy descending sci-fi plasma sweep
	_add_tone(b, 0.0, 0.34, 2400.0, 260.0, 0.048, 0.95, 0.001, 0.095)
	# Bright harmonic overtone sweep for futuristic metallic zing
	_add_tone(b, 0.0, 0.26, 4800.0, 540.0, 0.036, 0.45, 0.0006, 0.065)
	# Crisp ionized electric crackle transient at muzzle discharge
	_add_noise(b, 0.0, 0.12, 0.72, 0.022, 9200.0, 2400.0, 0.0004)
	# Punchy sub-bass containment pulse underneath the zap
	_add_tone(b, 0.0, 0.32, 150.0, 44.0, 0.04, 1.05, 0.001, 0.09)
	# Faint decaying energy tail
	_add_noise(b, 0.04, 0.40, 0.18, 0.12, 2600.0, 600.0, 0.01)
	return _to_wav(b, 0.94, 2.4)


## Smoke Canister Hiss: pressurized pin pop followed by sustained filtered white-noise hiss.
func _make_smoke_hiss() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(2.4)
	# Initial pressurized valve pop
	_add_noise(b, 0.0, 0.08, 0.85, 0.018, 5200.0, 600.0, 0.001)
	_add_metal(b, 0.0, 0.09, 2200.0, 0.30, 0.02)
	# Sustained pressurized gas hiss (band-passed white noise with slow decay)
	_add_noise(b, 0.03, 2.35, 0.95, 0.95, 5800.0, 1100.0, 0.08)
	# Turbulent mid-frequency rush that tapers off smoothly
	_add_whoosh(b, 0.05, 2.25, 0.55, 3800.0, 1200.0, 0.12, 0.85)
	return _to_wav(b, 0.82, 1.4)


func _make_rifle_contact(cue: String) -> AudioStreamWAV:
	var b := _new_buffer(0.18)
	match cue:
		"release": # Spring catch.
			_add_noise(b, 0, .018, .5, .004, 8500, 3000)
			_add_metal(b, 0, .08, 2150, .4, .012)
		"out": # Magazine dragging along the well.
			_add_whoosh(b, 0, .14, .5, 3400, 650, .006, .055)
			_add_metal(b, .06, .07, 920, .1, .014)
		"seat":
			_add_noise(b, 0, .04, .7, .009, 4900, 700)
			_add_tone(b, 0, .11, 240, 115, .02, .6, .001, .022)
			_add_metal(b, .012, .13, 1060, .4, .024)
		"bolt": # Steel slide followed by the stop.
			_add_whoosh(b, 0, .048, .6, 950, 6400, .002, .04)
			_add_noise(b, .036, .04, .9, .007, 8400, 1400)
			_add_metal(b, .036, .14, 1380, .6, .028)
		"grip":
			_add_noise(b, 0, .09, .4, .02, 920)
			_add_whoosh(b, .008, .14, .25, 2200, 400, .012, .045)
	return _to_wav(b, .78, 1.4)


## Reload: "click" (mag out) ... "clack" (mag seated, slightly heavier).
func _make_reload() -> AudioStreamWAV:
	var b := _new_buffer(0.55)
	# Mag release click
	_add_noise(b, 0.0, 0.02, 0.6, 0.003, 9000.0, 3000.0)
	_add_metal(b, 0.0, 0.12, 1800.0, 0.5, 0.02)
	# Mag seated clack
	_add_noise(b, 0.28, 0.03, 0.9, 0.006, 6000.0, 900.0)
	_add_metal(b, 0.28, 0.2, 1200.0, 0.8, 0.035)
	_add_tone(b, 0.28, 0.08, 190.0, 120.0, 0.01, 0.4, 0.0005, 0.02)
	return _to_wav(b, 0.8, 1.5)


## Empty: a tiny, dry, high click with almost no ring.
func _make_empty_click() -> AudioStreamWAV:
	var b := _new_buffer(0.08)
	_add_noise(b, 0.0, 0.02, 1.0, 0.0025, 10000.0, 3500.0)
	_add_metal(b, 0.0, 0.05, 3200.0, 0.3, 0.008)
	return _to_wav(b, 0.6, 1.0)


## Body hitmarker: short subtle tick.
func _make_hit_body() -> AudioStreamWAV:
	var b := _new_buffer(0.07)
	_add_noise(b, 0.0, 0.01, 0.5, 0.002, 10000.0, 5000.0)
	_add_metal(b, 0.0, 0.06, 2600.0, 0.6, 0.012)
	return _to_wav(b, 0.55, 1.0)


## Headshot hitmarker: bright metallic "ping" that rings briefly.
func _make_hit_head() -> AudioStreamWAV:
	var b := _new_buffer(0.4)
	_add_noise(b, 0.0, 0.01, 0.4, 0.002, 10000.0, 5000.0)
	_add_metal(b, 0.0, 0.38, 3400.0, 0.8, 0.11)
	_add_tone(b, 0.0, 0.3, 5100.0, 5100.0, 1.0, 0.25, 0.0005, 0.07)
	return _to_wav(b, 0.7, 1.0)


## Explosion: crack, deep pitch-dropping boom, rumble, falling debris.
func _make_explosion() -> AudioStreamWAV:
	var b := _new_buffer(2.6)
	_add_noise(b, 0.0, 0.1, 1.0, 0.02, 8000.0, 500.0)              # initial crack
	_add_tone(b, 0.0, 1.5, 75.0, 28.0, 0.25, 1.2, 0.002, 0.45)     # deep boom
	_add_noise(b, 0.0, 1.5, 1.0, 0.33, 900.0, 30.0, 0.003)          # blast body
	_add_noise(b, 0.0, 2.6, 0.9, 0.85, 180.0, 0.0, 0.05)            # long rumble
	# Debris: lots of tiny random gritty ticks scattered in time.
	for _i in 28:
		var t: float = _synth_rng.randf_range(0.15, 1.6)
		var amp: float = _synth_rng.randf_range(0.04, 0.18) * (1.0 - t / 2.0)
		_add_noise(b, t, 0.02, amp, 0.004, 7000.0, 1800.0)
	return _to_wav(b, 0.98, 2.5)


## Flashbang bang: harsher and brighter than a gunshot.
func _make_flash_crack() -> AudioStreamWAV:
	var b := _new_buffer(0.5)
	_add_noise(b, 0.0, 0.06, 1.0, 0.012, 10500.0, 1500.0)
	_add_noise(b, 0.0, 0.3, 0.6, 0.08, 2500.0, 100.0)
	_add_tone(b, 0.0, 0.25, 210.0, 60.0, 0.03, 0.7, 0.0005, 0.06)
	_add_noise(b, 0.02, 0.48, 0.15, 0.15, 1000.0, 60.0, 0.01)
	return _to_wav(b, 0.95, 3.0)


## Tinnitus: two close high sines "beat" against each other, fading out slowly.
func _make_flash_ring() -> AudioStreamWAV:
	var b := _new_buffer(3.5)
	_add_tone(b, 0.0, 3.5, 3900.0, 3900.0, 1.0, 0.6, 0.15, 1.0)
	_add_tone(b, 0.0, 3.5, 3947.0, 3947.0, 1.0, 0.35, 0.25, 1.3)
	_add_tone(b, 0.0, 3.5, 7800.0, 7800.0, 1.0, 0.06, 0.2, 0.7)
	return _to_wav(b, 0.5, 1.0)


## Armor hit: dull padded thud + short ring of a ceramic/steel plate.
func _make_armor_hit() -> AudioStreamWAV:
	var b := _new_buffer(0.3)
	_add_tone(b, 0.0, 0.15, 145.0, 80.0, 0.02, 1.0, 0.0005, 0.05)
	_add_noise(b, 0.0, 0.12, 0.7, 0.03, 1500.0, 100.0)
	_add_metal(b, 0.0, 0.28, _synth_rng.randf_range(850.0, 1000.0), 0.35, 0.06)
	return _to_wav(b, 0.85, 2.0)


## Armor break: several metal shards ringing + crunchy grinding noise.
func _make_armor_break() -> AudioStreamWAV:
	var b := _new_buffer(0.7)
	_add_noise(b, 0.0, 0.4, 0.8, 0.08, 7000.0, 1200.0)          # crunch
	for _i in 5:
		var t: float = _synth_rng.randf_range(0.0, 0.15)
		_add_metal(b, t, 0.5, _synth_rng.randf_range(1500.0, 4500.0), _synth_rng.randf_range(0.25, 0.5), _synth_rng.randf_range(0.05, 0.12))
	for _i in 16:  # tiny fragments skittering away
		var t2: float = _synth_rng.randf_range(0.03, 0.45)
		_add_noise(b, t2, 0.015, _synth_rng.randf_range(0.08, 0.25), 0.003, 9000.0, 2500.0)
	return _to_wav(b, 0.9, 2.0)


## Smoke Canister Pop: crisp pressurized valve rupture + hollow canister thump.
func _make_smoke_pop() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.26)
	_add_tone(b, 0.0, 0.14, 290.0, 85.0, 0.018, 0.95, 0.0005, 0.045)
	_add_noise(b, 0.0, 0.09, 1.0, 0.022, 6200.0, 750.0, 0.0005)
	_add_metal(b, 0.0, 0.16, _synth_rng.randf_range(1900.0, 2350.0), 0.42, 0.032)
	return _to_wav(b, 0.9, 2.0)


## Bullet impact on metal / chassis: sharp ricochet ping + brief metallic clank.
func _make_impact_metal() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.28)
	_add_noise(b, 0.0, 0.03, 0.9, 0.006, 9500.0, 2200.0)
	_add_metal(b, 0.0, 0.24, _synth_rng.randf_range(1600.0, 2400.0), 0.7, 0.055)
	# Subtle descending ricochet zip
	_add_tone(b, 0.008, 0.14, _synth_rng.randf_range(3400.0, 4400.0), 1150.0, 0.045, 0.28, 0.001, 0.045)
	return _to_wav(b, 0.78, 1.8)


func _make_impact_flesh() -> AudioStreamWAV:
	var b := _new_buffer(0.12)
	_add_tone(b, 0.0, 0.09, 130.0, 50.0, 0.015, 0.8, 0.001, 0.026)
	_add_noise(b, 0.0, 0.08, 0.65, 0.018, 1400.0, 250.0)
	return _to_wav(b, 0.7, 1.3)


## Bullet impact on concrete / stone: dry crunch + scattered grit debris.
func _make_impact_concrete() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.24)
	_add_tone(b, 0.0, 0.09, 165.0, 62.0, 0.015, 0.85, 0.0005, 0.028)
	_add_noise(b, 0.0, 0.11, 0.95, 0.026, 3600.0, 350.0, 0.0005)
	for _i in 7:
		var t: float = _synth_rng.randf_range(0.015, 0.16)
		_add_noise(b, t, 0.014, _synth_rng.randf_range(0.08, 0.24), 0.003, 7500.0, 1900.0)
	return _to_wav(b, 0.75, 1.8)


## Elimination confirmation: punchy sub-thump + crisp ascending two-note confirmation cue.
func _make_kill_confirm() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.36)
	# Tactile low-mid thump so a kill feels immediately weighty
	_add_tone(b, 0.0, 0.14, 155.0, 68.0, 0.022, 0.85, 0.0008, 0.045)
	_add_noise(b, 0.0, 0.025, 0.55, 0.005, 9500.0, 3200.0)
	# Crisp ascending confirmation interval (E5 -> B5) with subtle metallic sheen
	_add_tone(b, 0.0, 0.18, 659.25, 659.25, 1.0, 0.55, 0.002, 0.065)
	_add_tone(b, 0.055, 0.28, 987.77, 987.77, 1.0, 0.72, 0.002, 0.105)
	_add_tone(b, 0.055, 0.22, 1975.54, 1975.54, 1.0, 0.20, 0.002, 0.055)
	return _to_wav(b, 0.82, 1.3)


## Footstep on metal grating / steel catwalk: hollow metallic ring + light heel tap.
func _make_footstep_metal() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.22)
	_add_tone(b, 0.0, 0.09, _synth_rng.randf_range(135.0, 165.0), 82.0, 0.015, 0.55, 0.001, 0.025)
	_add_metal(b, 0.0, 0.18, _synth_rng.randf_range(720.0, 920.0), 0.45, 0.042)
	_add_noise(b, 0.0, 0.07, 0.5, 0.015, 4800.0, 900.0, 0.001)
	return _to_wav(b, 0.72, 1.4)


## Footstep on loose rubble / gravel: softer heel + prominent crunching debris.
func _make_footstep_rubble() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.22)
	_add_tone(b, 0.0, 0.07, _synth_rng.randf_range(85.0, 108.0), 58.0, 0.018, 0.45, 0.001, 0.02)
	_add_noise(b, 0.0, 0.15, 0.75, 0.038, 3800.0, 650.0, 0.002)
	for _i in 11:
		var t: float = _synth_rng.randf_range(0.005, 0.13)
		_add_noise(b, t, 0.012, _synth_rng.randf_range(0.10, 0.28), 0.0025, 8500.0, 2200.0)
	return _to_wav(b, 0.72, 1.5)


## Standard Biomech Bot footstep: nimble servo whine + crisp metallic boot tap.
func _make_bot_step_standard() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.22)
	# Light ankle actuator servo chirp
	_add_tone(b, 0.0, 0.07, _synth_rng.randf_range(520.0, 620.0), 340.0, 0.025, 0.26, 0.004, 0.028)
	# Metallic endoskeleton foot strike
	_add_tone(b, 0.018, 0.10, _synth_rng.randf_range(120.0, 145.0), 68.0, 0.018, 0.72, 0.001, 0.032)
	_add_metal(b, 0.018, 0.16, _synth_rng.randf_range(980.0, 1180.0), 0.42, 0.036)
	_add_noise(b, 0.018, 0.08, 0.55, 0.02, 3400.0, 450.0, 0.001)
	return _to_wav(b, 0.78, 1.6)


## Enforcer Biomech Bot footstep: heavier hydraulic thud + resonant chassis clank.
func _make_bot_step_enforcer() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.32)
	# Hydraulic servo whirr + brief pneumatic vent
	_add_tone(b, 0.0, 0.10, _synth_rng.randf_range(340.0, 400.0), 210.0, 0.035, 0.32, 0.005, 0.04)
	_add_noise(b, 0.01, 0.09, 0.25, 0.03, 4600.0, 1400.0, 0.004)
	# Heavy armored boot strike
	_add_tone(b, 0.022, 0.18, _synth_rng.randf_range(98.0, 115.0), 46.0, 0.028, 1.0, 0.001, 0.058)
	_add_metal(b, 0.022, 0.24, _synth_rng.randf_range(580.0, 720.0), 0.55, 0.055)
	_add_noise(b, 0.022, 0.12, 0.70, 0.032, 2200.0, 180.0, 0.001)
	return _to_wav(b, 0.88, 2.0)


## Juggernaut Boss footstep: seismic sub-bass stomp + heavy piston hiss + deep iron clang.
func _make_bot_step_juggernaut() -> AudioStreamWAV:
	var b: PackedFloat32Array = _new_buffer(0.55)
	# Deep hydraulic piston compression before impact
	_add_tone(b, 0.0, 0.12, 220.0, 110.0, 0.045, 0.35, 0.008, 0.05)
	_add_noise(b, 0.01, 0.14, 0.35, 0.05, 3400.0, 900.0, 0.008)
	# Ground-shaking sub-bass stomp
	_add_tone(b, 0.03, 0.42, _synth_rng.randf_range(72.0, 84.0), 26.0, 0.06, 1.35, 0.0015, 0.14)
	_add_noise(b, 0.03, 0.30, 0.95, 0.085, 950.0, 35.0, 0.002)
	# Massive iron chassis clang
	_add_metal(b, 0.03, 0.38, _synth_rng.randf_range(320.0, 410.0), 0.65, 0.095)
	# Concrete grit rattle from the stomp
	for _i in 10:
		var t: float = _synth_rng.randf_range(0.05, 0.32)
		_add_noise(b, t, 0.018, _synth_rng.randf_range(0.08, 0.22), 0.004, 6000.0, 1500.0)
	return _to_wav(b, 0.96, 2.6)


## Footstep on gritty concrete: heel thud + scuff + tiny grit crackles.
func _make_footstep() -> AudioStreamWAV:
	var b := _new_buffer(0.18)
	_add_tone(b, 0.0, 0.08, _synth_rng.randf_range(100.0, 125.0), 70.0, 0.015, 0.6, 0.001, 0.02)
	_add_noise(b, 0.0, 0.12, 0.8, _synth_rng.randf_range(0.02, 0.03), 3000.0, 300.0, 0.002)
	for _i in 6:
		var t: float = _synth_rng.randf_range(0.005, 0.08)
		_add_noise(b, t, 0.01, _synth_rng.randf_range(0.08, 0.2), 0.0015, 8000.0, 2500.0)
	return _to_wav(b, 0.7, 1.5)


## Sci-fi chime: quick rising sequence of bell-like notes with a soft shimmer.
## add_sub = true adds a low "heavy item" body under the chime (used for RPG).
func _make_chime(notes: Array, gap: float, add_sub: bool) -> AudioStreamWAV:
	var b := _new_buffer(0.25 + gap * notes.size())
	_add_noise(b, 0.0, 0.02, 0.15, 0.003, 9000.0, 4000.0)  # tactile tick
	for i in notes.size():
		var f: float = notes[i]
		var t: float = gap * i
		_add_tone(b, t, 0.3, f, f, 1.0, 0.5, 0.003, 0.12)
		_add_tone(b, t, 0.3, f * 2.003, f * 2.003, 1.0, 0.12, 0.003, 0.06)  # shimmer
	if add_sub:
		_add_tone(b, 0.0, 0.2, 140.0, 110.0, 0.05, 0.35, 0.002, 0.06)
	return _to_wav(b, 0.6, 1.0)


# ===========================================================================
# SYNTH BUILDING BLOCKS
# Every layer ADDS (+=) into the shared float buffer, like mixing tracks.
# ===========================================================================

## Empty buffer of silence, `seconds` long.
func _new_buffer(seconds: float) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(seconds * MIX_RATE))
	buf.fill(0.0)
	return buf


## Coefficient for a one-pole low-pass filter at cutoff_hz.
## Filter step: smooth += coef * (input - smooth). Bigger coef = brighter.
func _one_pole_coef(cutoff_hz: float) -> float:
	return 1.0 - exp(-TAU * cutoff_hz / float(MIX_RATE))


## Volume shape over time: quick linear fade-in (attack), then exponential
## fade-out (decay = seconds to fall to ~37%). Also fades the last 5 ms of the
## layer to zero so a layer never ends with an audible "click".
func _envelope(t: float, length: float, attack: float, decay: float) -> float:
	var env: float = 1.0
	if attack > 0.0:
		env = minf(t / attack, 1.0)
	env *= exp(-t / decay)
	env *= clampf((length - t) / 0.005, 0.0, 1.0)
	return env


## Filtered white noise layer. lowpass_hz removes hiss above it; highpass_hz
## (0 = off) removes rumble below it. Together they shape the noise's "color".
func _add_noise(buf: PackedFloat32Array, start: float, length: float, amp: float,
		decay: float, lowpass_hz: float, highpass_hz: float = 0.0, attack: float = 0.0005) -> void:
	var first: int = int(start * MIX_RATE)
	var count: int = int(length * MIX_RATE)
	var lp_a: float = _one_pole_coef(lowpass_hz)
	var hp_a: float = _one_pole_coef(highpass_hz) if highpass_hz > 0.0 else 0.0
	# Low-passing noise makes it quieter; this restores roughly equal loudness
	# so `amp` means about the same thing for any cutoff.
	var gain: float = sqrt((2.0 - lp_a) / lp_a) * 0.5
	var lp: float = 0.0
	var hp_state: float = 0.0
	for i in count:
		var idx: int = first + i
		if idx >= buf.size():
			break
		var t: float = float(i) / MIX_RATE
		lp += lp_a * (_synth_rng.randf_range(-1.0, 1.0) - lp)
		var s: float = lp
		if hp_a > 0.0:
			hp_state += hp_a * (s - hp_state)
			s -= hp_state  # input minus its low part = high part
		buf[idx] += s * gain * amp * _envelope(t, length, attack, decay)


## Noise whose low-pass cutoff glides from hz_start to hz_end — a "whoosh".
func _add_whoosh(buf: PackedFloat32Array, start: float, length: float, amp: float,
		hz_start: float, hz_end: float, attack: float, decay: float) -> void:
	var first: int = int(start * MIX_RATE)
	var count: int = int(length * MIX_RATE)
	var lp: float = 0.0
	var hp_state: float = 0.0
	var hp_a: float = _one_pole_coef(250.0)
	for i in count:
		var idx: int = first + i
		if idx >= buf.size():
			break
		var t: float = float(i) / MIX_RATE
		var progress: float = t / length
		var cutoff: float = lerpf(hz_start, hz_end, sqrt(progress))
		var lp_a: float = _one_pole_coef(cutoff)
		lp += lp_a * (_synth_rng.randf_range(-1.0, 1.0) - lp)
		hp_state += hp_a * (lp - hp_state)
		var s: float = (lp - hp_state) * sqrt((2.0 - lp_a) / lp_a) * 0.5
		# A slow wobble makes the rocket motor sound "alive".
		s *= 0.85 + 0.15 * sin(TAU * 23.0 * t)
		buf[idx] += s * amp * _envelope(t, length, attack, decay)


## Sine tone whose pitch glides exponentially from freq_start to freq_end.
## sweep_time = how fast the glide happens. Great for thumps and booms
## (fast drop) or steady notes (freq_start == freq_end).
func _add_tone(buf: PackedFloat32Array, start: float, length: float,
		freq_start: float, freq_end: float, sweep_time: float, amp: float,
		attack: float, decay: float) -> void:
	var first: int = int(start * MIX_RATE)
	var count: int = int(length * MIX_RATE)
	var phase: float = 0.0
	for i in count:
		var idx: int = first + i
		if idx >= buf.size():
			break
		var t: float = float(i) / MIX_RATE
		var freq: float = freq_end + (freq_start - freq_end) * exp(-t / sweep_time)
		# Accumulate phase (instead of sin(freq * t)) so the glide stays smooth.
		phase += TAU * freq / MIX_RATE
		buf[idx] += sin(phase) * amp * _envelope(t, length, attack, decay)


## Metallic ping: several sines at INHARMONIC ratios (like a struck metal bar),
## higher partials dying faster. This is what makes clicks sound like metal.
func _add_metal(buf: PackedFloat32Array, start: float, length: float,
		base_hz: float, amp: float, decay: float) -> void:
	var ratios: Array[float] = [1.0, 2.76, 5.40, 8.93]
	var levels: Array[float] = [1.0, 0.6, 0.4, 0.25]
	for p in ratios.size():
		var f: float = base_hz * ratios[p]
		if f >= MIX_RATE * 0.45:
			continue  # Skip partials above what 22050 Hz audio can represent.
		_add_tone(buf, start, length, f, f, 1.0, amp * levels[p], 0.0003, decay / (1.0 + p * 0.6))


## Converts the float buffer to a playable 16-bit AudioStreamWAV.
##   peak       - final loudness (0..1) after normalizing.
##   saturation - >1 adds soft "tape" distortion (tanh), making shots punchier.
func _to_wav(buf: PackedFloat32Array, peak: float, saturation: float) -> AudioStreamWAV:
	# 1) Find the loudest sample so we can normalize.
	var max_abs: float = 0.0
	for v in buf:
		max_abs = maxf(max_abs, absf(v))
	var norm: float = 1.0 / max_abs if max_abs > 0.00001 else 1.0
	var sat_norm: float = tanh(saturation) if saturation > 1.0 else 1.0

	# 2) Write each sample as signed 16-bit little-endian (low byte first).
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		var s: float = buf[i] * norm
		if saturation > 1.0:
			s = tanh(s * saturation) / sat_norm
		var value: int = int(clampf(s * peak, -1.0, 1.0) * 32767.0)
		bytes[i * 2] = value & 0xFF
		bytes[i * 2 + 1] = (value >> 8) & 0xFF

	# 3) Wrap the bytes in a stream resource.
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
