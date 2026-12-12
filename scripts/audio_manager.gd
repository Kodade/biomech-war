extends Node
## AudioManager (Autoload: /root/AudioManager)
##
## A tiny procedural sound-effects synthesizer. Instead of loading .wav/.ogg
## files from disk, every sound in the game is BUILT FROM MATH when the game
## starts, so BioMech War works with zero downloaded audio assets.
##
## How it works (beginner overview):
##   1. In _ready() we "render" every effect into a list of float samples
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
## Want real recorded sounds later? Keep this public API and swap the clip
## inside _clips for a loaded AudioStream — callers never need to change.

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

## Samples per second. 22050 Hz is plenty for punchy game SFX and keeps the
## generated clips small and fast to build.
const MIX_RATE: int = 22050

## How many sounds can overlap at once. When every player is busy the oldest
## one is reused (voice stealing), which is what most games do.
const POOL_2D_SIZE: int = 16
const POOL_3D_SIZE: int = 8

## Fixed seed so the synthesized sounds are identical on every launch and on
## every machine (nice for multiplayer consistency and for debugging).
const SYNTH_SEED: int = 2029

## Global volume offset for every effect (in decibels). 0 = unchanged.
@export var sfx_volume_db: float = 0.0

# ---------------------------------------------------------------------------
# Internal state
# ---------------------------------------------------------------------------

## clip name (String) -> Array of AudioStreamWAV variations.
## Several variations of the same sound (e.g. footsteps) avoid the robotic
## "machine-gun effect" of hearing the exact same clip over and over.
var _clips: Dictionary = {}

var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _next_2d: int = 0
var _next_3d: int = 0

## Used while BUILDING sounds (seeded -> deterministic).
var _synth_rng := RandomNumberGenerator.new()
## Used while PLAYING sounds (random pitch/variant picks each shot).
var _play_rng := RandomNumberGenerator.new()

## Audio bus the players output to. Uses an "SFX" bus if the project has one.
var _bus: StringName = &"Master"


func _ready() -> void:
	# Keep playing sounds even if the game tree is paused (e.g. pause menu clicks).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_synth_rng.seed = SYNTH_SEED
	_play_rng.randomize()
	if AudioServer.get_bus_index(&"SFX") != -1:
		_bus = &"SFX"

	_build_player_pools()
	_build_all_clips()


# ===========================================================================
# PUBLIC API
# ===========================================================================

## Gunshot for the given weapon name (matches weapon_manager.gd names).
func play_gunshot(weapon_name: String) -> void:
	match weapon_name:
		"AR-15":
			_play_2d("gun_ar15", -2.0, _jitter(0.04))
		"MP5":
			_play_2d("gun_mp5", -4.0, _jitter(0.05))
		"1911 .45":
			_play_2d("gun_1911", -1.0, _jitter(0.03))
		"RPG-7", "RPG":
			_play_2d("gun_rpg", 0.0, _jitter(0.02))
		"M870 SHOTGUN":
			_play_2d("gun_shotgun", 0.0, _jitter(0.03))
		"M24 SNIPER":
			_play_2d("gun_sniper", 0.5, _jitter(0.02))
		"PHASE-40 PLASMA":
			_play_2d("gun_plasma", -1.5, _jitter(0.03))
		_:
			# Unknown weapon: fall back to a generic rifle shot.
			_play_2d("gun_ar15", -3.0, _jitter(0.05))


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


## Big explosion. Pass the world position to hear it in 3D (louder when close).
## With no position (Vector3.ZERO) it plays as a flat 2D sound instead.
func play_explosion(pos: Vector3 = Vector3.ZERO) -> void:
	if pos == Vector3.ZERO:
		_play_2d("explosion", 0.0, _jitter(0.05))
	else:
		_play_3d("explosion", pos, 6.0, _jitter(0.05))


## Flashbang: a sharp crack plus a high "ear-ringing" tone.
## intensity 0..1 scales how loud the ringing is (1.0 = staring right at it).
func play_flashbang(intensity: float = 1.0) -> void:
	var amount: float = clampf(intensity, 0.0, 1.0)
	_play_2d("flash_crack", -1.0, _jitter(0.03))
	if amount > 0.01:
		# linear_to_db converts a 0..1 loudness into decibels (1.0 -> 0 dB).
		_play_2d("flash_ring", -6.0 + linear_to_db(amount), 1.0)


## Smoke grenade pressurized gas hiss. Plays in 3D when a world position is given.
func play_smoke_hiss(pos: Vector3 = Vector3.ZERO) -> void:
	if pos == Vector3.ZERO:
		_play_2d("smoke_hiss", -3.0, _jitter(0.04))
	else:
		_play_3d("smoke_hiss", pos, 3.0, _jitter(0.04))


## Bullet striking body armor. broke = true adds a metallic shatter on top.
func play_armor_hit(broke: bool = false) -> void:
	_play_2d("armor_hit", -4.0, _jitter(0.06))
	if broke:
		_play_2d("armor_break", -2.0, _jitter(0.03))


## Short gritty concrete footstep. Sprinting steps are a bit louder and snappier.
func play_footstep(sprinting: bool = false) -> void:
	if sprinting:
		_play_2d("footstep", -8.0, 1.08 + _play_rng.randf_range(-0.05, 0.05))
	else:
		_play_2d("footstep", -12.0, _jitter(0.06))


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
		p3.unit_size = 12.0          # Distance (m) at which the sound is at full volume.
		p3.max_distance = 150.0      # Beyond this it is silent.
		p3.max_db = 6.0
		p3.attenuation_filter_cutoff_hz = 6000.0  # Far sounds get muffled.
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


func _pick_clip(clip_name: String) -> AudioStreamWAV:
	var variants: Array = _clips.get(clip_name, [])
	if variants.is_empty():
		push_warning("AudioManager: unknown clip '%s'" % clip_name)
		return null
	return variants[_play_rng.randi() % variants.size()]


func _play_2d(clip_name: String, volume_db: float, pitch: float) -> void:
	var clip: AudioStreamWAV = _pick_clip(clip_name)
	if clip == null:
		return
	var p: AudioStreamPlayer = _get_2d_player()
	p.stream = clip
	p.volume_db = volume_db + sfx_volume_db
	p.pitch_scale = pitch
	p.play()


func _play_3d(clip_name: String, pos: Vector3, volume_db: float, pitch: float) -> void:
	# 3D audio needs an active Camera3D (the "ears"). Without one, play flat 2D.
	if get_viewport() == null or get_viewport().get_camera_3d() == null:
		_play_2d(clip_name, volume_db - 6.0, pitch)
		return
	var clip: AudioStreamWAV = _pick_clip(clip_name)
	if clip == null:
		return
	var p: AudioStreamPlayer3D = _get_3d_player()
	p.stream = clip
	# Our parent is a plain Node (not Node3D), so global_position is world space.
	p.global_position = pos
	p.volume_db = volume_db + sfx_volume_db
	p.pitch_scale = pitch
	p.play()


## Small random pitch change (e.g. 0.04 -> 0.96..1.04) so repeats sound natural.
func _jitter(amount: float) -> float:
	return 1.0 + _play_rng.randf_range(-amount, amount)


# ===========================================================================
# CLIP DESIGN — each function below "composes" one sound from layers.
# Times and lengths are in seconds; frequencies in Hz.
# ===========================================================================

func _build_all_clips() -> void:
	var start_ms: int = Time.get_ticks_msec()

	_clips["gun_ar15"] = [_make_ar15(), _make_ar15()]
	_clips["gun_mp5"] = [_make_mp5(), _make_mp5()]
	_clips["gun_1911"] = [_make_1911(), _make_1911()]
	_clips["gun_rpg"] = [_make_rpg()]
	_clips["gun_shotgun"] = [_make_shotgun(), _make_shotgun()]
	_clips["gun_sniper"] = [_make_sniper(), _make_sniper()]
	_clips["gun_plasma"] = [_make_plasma(), _make_plasma()]
	_clips["smoke_hiss"] = [_make_smoke_hiss(), _make_smoke_hiss()]
	_clips["reload"] = [_make_reload()]
	_clips["empty_click"] = [_make_empty_click()]
	_clips["hit_body"] = [_make_hit_body()]
	_clips["hit_head"] = [_make_hit_head()]
	_clips["explosion"] = [_make_explosion(), _make_explosion()]
	_clips["flash_crack"] = [_make_flash_crack()]
	_clips["flash_ring"] = [_make_flash_ring()]
	_clips["armor_hit"] = [_make_armor_hit(), _make_armor_hit()]
	_clips["armor_break"] = [_make_armor_break()]
	_clips["footstep"] = [_make_footstep(), _make_footstep(), _make_footstep(), _make_footstep()]
	_clips["pickup_ammo"] = [_make_chime([880.0, 1318.5], 0.07, false)]
	_clips["pickup_vest"] = [_make_chime([659.3, 987.8, 1318.5], 0.06, false)]
	_clips["pickup_rpg"] = [_make_chime([523.3, 784.0], 0.09, true)]

	print("AudioManager: synthesized %d sound clips in %d ms" % [_clips.size(), Time.get_ticks_msec() - start_ms])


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
