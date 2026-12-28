class_name ProceduralSFX
extends Node

## Milestone 10: Procedural AudioStreamGenerator SFX synthesizer.
## Synthesizes crisp sci-fi SFX with zero external audio files:
## - Laser / plasma weapon shots
## - Shield crack / shatter
## - Critical hit ding
## - Loot beam chime
## - Ability cast (Hijack / EMP / Ping)
## - Continuous hover-bike hum modulation
## Safely no-ops audio playback in headless mode so automated tests stay silent.

const POOL_SIZE: int = 8
const MIX_RATE: float = 22050.0

var is_initialized: bool = false
var _enabled: bool = true
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _hover_player: AudioStreamPlayer = null
var _hover_phase: float = 0.0
var _hover_active: bool = false
var _hover_speed_ratio: float = 0.0


func _ready() -> void:
	add_to_group("procedural_sfx")
	initialize()


func initialize() -> void:
	if is_initialized:
		return
	is_initialized = true
	if DisplayServer.get_name() == "headless":
		_enabled = false
		return
	for _i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = MIX_RATE
		gen.buffer_length = 0.35
		player.stream = gen
		player.volume_db = -8.0
		add_child(player)
		_players.append(player)
	_hover_player = AudioStreamPlayer.new()
	var hgen := AudioStreamGenerator.new()
	hgen.mix_rate = MIX_RATE
	hgen.buffer_length = 0.15
	_hover_player.stream = hgen
	_hover_player.volume_db = -18.0
	add_child(_hover_player)


func is_audio_enabled() -> bool:
	return _enabled


func _play_tone(freq_start: float, freq_end: float, duration: float, volume: float = 0.32, noise_mix: float = 0.08, square_mix: float = 0.0) -> void:
	if not _enabled or _players.is_empty():
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stop()
	player.play()
	var pb := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames := mini(int(duration * MIX_RATE), pb.get_frames_available())
	var phase := 0.0
	for i in range(frames):
		var t := float(i) / maxf(1.0, float(frames))
		var freq := lerpf(freq_start, freq_end, t)
		var env := (1.0 - t) * (1.0 - t)
		phase += TAU * freq / MIX_RATE
		var s := sin(phase)
		var sq := 1.0 if s >= 0.0 else -1.0
		var wave := lerpf(s, sq, square_mix)
		var sample := wave * (1.0 - noise_mix) + randf_range(-1.0, 1.0) * noise_mix
		var v := sample * env * volume
		pb.push_frame(Vector2(v, v))


func play_laser_shot(element: int = 0) -> void:
	var base := 420.0 + float(element % 6) * 85.0
	_play_tone(base, 95.0, 0.10, 0.28, 0.22, 0.35)


func play_plasma_shot(element: int = 0) -> void:
	var base := 260.0 + float(element % 6) * 55.0
	_play_tone(base, 68.0, 0.15, 0.34, 0.32, 0.15)


func play_shield_crack() -> void:
	_play_tone(1100.0, 160.0, 0.24, 0.36, 0.48, 0.2)


func play_crit_ding() -> void:
	_play_tone(1320.0, 1980.0, 0.14, 0.28, 0.02, 0.0)


func play_loot_beam_chime(rarity: int = 0) -> void:
	var pitch := 580.0 + float(clampi(rarity, 0, 5)) * 120.0
	_play_tone(pitch, pitch * 1.5, 0.26, 0.24, 0.01, 0.0)


func play_ability_cast(ability_id: String = "emp") -> void:
	match ability_id.to_lower():
		"hijack":
			_play_tone(320.0, 1180.0, 0.28, 0.30, 0.12, 0.4)
		"emp":
			_play_tone(920.0, 65.0, 0.32, 0.38, 0.40, 0.25)
		"ping":
			_play_tone(740.0, 1480.0, 0.22, 0.26, 0.04, 0.0)
		_:
			_play_tone(440.0, 880.0, 0.20, 0.26, 0.10, 0.1)


func play_explosion(is_boss: bool = false) -> void:
	if is_boss:
		_play_tone(150.0, 32.0, 0.34, 0.44, 0.72, 0.35)
		_play_tone(420.0, 58.0, 0.22, 0.26, 0.55, 0.15)
	else:
		_play_tone(210.0, 42.0, 0.28, 0.38, 0.68, 0.25)


func set_hover_bike_hum(active: bool, speed_ratio: float = 0.0) -> void:
	_hover_active = active
	_hover_speed_ratio = clampf(speed_ratio, 0.0, 1.0)
	if not _enabled or _hover_player == null:
		return
	if active and not _hover_player.playing:
		_hover_player.play()
	elif not active and _hover_player.playing:
		_hover_player.stop()


func _process(_delta: float) -> void:
	if not _enabled or not _hover_active or _hover_player == null or not _hover_player.playing:
		return
	var pb := _hover_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var available := pb.get_frames_available()
	var freq := lerpf(62.0, 148.0, _hover_speed_ratio)
	for _i in range(available):
		_hover_phase += TAU * freq / MIX_RATE
		var sample := (sin(_hover_phase) * 0.65 + sin(_hover_phase * 2.01) * 0.35) * 0.18
		pb.push_frame(Vector2(sample, sample))
