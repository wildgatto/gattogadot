extends Node

## T16: Procedural Sci-Fi Synth Audio Manager.
## Zero external audio files required — uses a pool of AudioStreamPlayer nodes
## driven by AudioStreamGenerator to synthesize crisp sci-fi SFX.
## Safely no-ops in headless mode so automated tests remain silent and crash-free.

const POOL_SIZE: int = 8
const MIX_RATE: float = 22050.0

var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _enabled: bool = true


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_enabled = false
		return
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = MIX_RATE
		gen.buffer_length = 0.35
		player.stream = gen
		player.volume_db = -8.0
		add_child(player)
		_players.append(player)


func _play_tone(freq_start: float, freq_end: float, duration: float, volume: float = 0.35, noise_mix: float = 0.08) -> void:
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
		var sample := sin(phase) * (1.0 - noise_mix) + randf_range(-1.0, 1.0) * noise_mix
		var v := sample * env * volume
		pb.push_frame(Vector2(v, v))


func play_weapon_fire(element: int = 0) -> void:
	var base := 320.0 + float(element % 6) * 75.0
	_play_tone(base, 75.0, 0.11, 0.30, 0.28)


func play_reload() -> void:
	_play_tone(240.0, 520.0, 0.14, 0.22, 0.06)


func play_dash() -> void:
	_play_tone(180.0, 640.0, 0.16, 0.26, 0.35)


func play_grapple() -> void:
	_play_tone(580.0, 260.0, 0.18, 0.24, 0.18)


func play_shield_crack() -> void:
	_play_tone(920.0, 180.0, 0.22, 0.34, 0.45)


func play_explosion() -> void:
	_play_tone(130.0, 32.0, 0.32, 0.42, 0.65)


func play_loot_drop(rarity: int = 0) -> void:
	var pitch := 520.0 + float(clampi(rarity, 0, 5)) * 110.0
	_play_tone(pitch, pitch * 1.45, 0.22, 0.25, 0.02)


func play_mission_complete() -> void:
	_play_tone(440.0, 880.0, 0.32, 0.30, 0.0)
