extends Node

## T16: Procedural Sci-Fi Synth Audio Manager.
## Zero external audio files required — uses a pool of AudioStreamPlayer nodes
## driven by AudioStreamGenerator to synthesize crisp sci-fi SFX.
## Safely no-ops in headless mode so automated tests remain silent and crash-free.

const POOL_SIZE: int = 8
const MIX_RATE: float = 22050.0
const VOICE_BUS_NAME: String = "Voice"

const VO_CLIPS: Dictionary = {
	"campaign_intro": "res://packs/base_campaign/assets/audio/vo/vo_campaign_intro.wav",
	"harvester_taunt": "res://packs/base_campaign/assets/audio/vo/vo_harvester_taunt.wav",
	"landmark_discovered": "res://packs/base_campaign/assets/audio/vo/vo_landmark_discovered.wav",
	"state_liberated": "res://packs/base_campaign/assets/audio/vo/vo_state_liberated.wav",
	"mimic_ambush": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_mimic_ambush.wav",
	"popup_ad": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_popup_ad.wav",
	"president_drop": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_president_drop.wav",
	"weapon_intern": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_weapon_intern.wav",
	"weapon_butler": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_weapon_butler.wav",
	"disco_beacon": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_disco_beacon.wav",
}

const VO_WACKY_DIR: String = "res://packs/base_campaign/assets/audio/vo_wacky/"
const VO_WACKY_CLIPS: Dictionary = {
	"mimic_ambush": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_mimic_ambush.wav",
	"popup_ad": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_popup_ad.wav",
	"president_drop": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_president_drop.wav",
	"weapon_intern": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_weapon_intern.wav",
	"weapon_butler": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_weapon_butler.wav",
	"disco_beacon": "res://packs/base_campaign/assets/audio/vo_wacky/vo_wacky_disco_beacon.wav",
}

const MUSIC_MAIN_MENU_PATH: String = "res://packs/base_campaign/assets/audio/music/music_main_menu.ogg"
const MUSIC_EXPLORATION_PATH: String = "res://packs/base_campaign/assets/audio/music/music_exploration.ogg"
const MUSIC_COMBAT_PATH: String = "res://packs/base_campaign/assets/audio/music/music_combat.ogg"
const MUSIC_BOSS_PATH: String = "res://packs/base_campaign/assets/audio/music/music_boss.ogg"
const MUSIC_VICTORY_PATH: String = "res://packs/base_campaign/assets/audio/music/music_victory.ogg"
const MUSIC_CROSSFADE_DURATION: float = 1.5
const MUSIC_SILENT_DB: float = -60.0
const MUSIC_BUS_NAME: String = "Music"
const ADAPTIVE_MUSIC_POLL_INTERVAL: float = 0.5
const COMBAT_MUSIC_RANGE: float = 30.0
const BOSS_MUSIC_RANGE: float = 65.0

const ADAPTIVE_TRACK_PATHS: Dictionary = {
	"menu": MUSIC_MAIN_MENU_PATH,
	"exploration": MUSIC_EXPLORATION_PATH,
	"combat": MUSIC_COMBAT_PATH,
	"boss": MUSIC_BOSS_PATH,
	"victory": MUSIC_VICTORY_PATH,
}

const HARVESTER_TIER_VO: Array[String] = [
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_01_scrapper.wav",
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_02_drone.wav",
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_03_ripper.wav",
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_04_warden.wav",
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_05_dreadnought.wav",
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_06_overseer.wav",
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_07_behemoth.wav",
	"res://packs/base_campaign/assets/audio/vo/vo_harvester_08_apex.wav",
]

const CORP_PA_VO: Dictionary = {
	"omnisynergy": "res://packs/base_campaign/assets/audio/vo/vo_corp_omnisynergy_pa.wav",
	"vektorcore": "res://packs/base_campaign/assets/audio/vo/vo_corp_vektorcore_pa.wav",
	"nullforge": "res://packs/base_campaign/assets/audio/vo/vo_corp_nullforge_pa.wav",
}

var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _vo_player: AudioStreamPlayer = null
var _ambience_player: AudioStreamPlayer = null
var _current_biome: String = ""
var _enabled: bool = true
var voice_volume_db: float = 0.0
var music_muted: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_enabled = false
		return
	_ensure_voice_bus()
	_ensure_music_bus()
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = MIX_RATE
		gen.buffer_length = 0.35
		player.stream = gen
		player.volume_db = -8.0
		add_child(player)
		_players.append(player)

	_vo_player = AudioStreamPlayer.new()
	_vo_player.bus = VOICE_BUS_NAME
	_vo_player.volume_db = voice_volume_db
	add_child(_vo_player)

	_ambience_player = AudioStreamPlayer.new()
	var amb_gen := AudioStreamGenerator.new()
	amb_gen.mix_rate = MIX_RATE
	amb_gen.buffer_length = 1.0
	_ambience_player.stream = amb_gen
	_ambience_player.volume_db = -18.0
	add_child(_ambience_player)


func _ensure_voice_bus() -> void:
	if AudioServer.get_bus_index(VOICE_BUS_NAME) == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, VOICE_BUS_NAME)


func _ensure_music_bus() -> int:
	var idx := AudioServer.get_bus_index(MUSIC_BUS_NAME)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, MUSIC_BUS_NAME)
	return idx


func is_music_muted() -> bool:
	return music_muted


func set_music_muted(muted: bool) -> void:
	music_muted = muted
	var idx := _ensure_music_bus()
	AudioServer.set_bus_mute(idx, music_muted)


func toggle_music_mute() -> bool:
	set_music_muted(not music_muted)
	return music_muted


func set_voice_volume_db(db: float) -> void:
	voice_volume_db = clampf(db, -60.0, 6.0)
	var idx := AudioServer.get_bus_index(VOICE_BUS_NAME)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, voice_volume_db)
	if _vo_player != null:
		_vo_player.volume_db = voice_volume_db


func play_vo_clip(clip_key: String) -> bool:
	if not _enabled or _vo_player == null:
		return false
	var path := str(VO_CLIPS.get(clip_key, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var stream := load(path) as AudioStream
	if stream == null:
		return false
	_vo_player.stop()
	_vo_player.stream = stream
	_vo_player.play()
	return true


func play_vo_campaign_intro() -> bool:
	return play_vo_clip("campaign_intro")


func play_vo_harvester_taunt() -> bool:
	return play_vo_clip("harvester_taunt")


func play_vo_landmark_discovered() -> bool:
	return play_vo_clip("landmark_discovered")


func play_vo_state_liberated() -> bool:
	return play_vo_clip("state_liberated")


func play_vo_wacky(clip_key: String) -> bool:
	if not _enabled or _vo_player == null:
		return false
	var path := str(VO_WACKY_CLIPS.get(clip_key, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var stream := load(path) as AudioStream
	if stream == null:
		return false
	_vo_player.stop()
	_vo_player.stream = stream
	_vo_player.play()
	return true


func play_vo_wacky_mimic_ambush() -> bool:
	return play_vo_wacky("mimic_ambush")


func play_vo_wacky_popup_ad() -> bool:
	return play_vo_wacky("popup_ad")


func play_vo_wacky_president_drop() -> bool:
	return play_vo_wacky("president_drop")


func play_vo_wacky_weapon_intern() -> bool:
	return play_vo_wacky("weapon_intern")


func play_vo_wacky_weapon_butler() -> bool:
	return play_vo_wacky("weapon_butler")


func play_vo_wacky_disco_beacon() -> bool:
	return play_vo_wacky("disco_beacon")


const PITCH_JITTER_MIN: float = 0.92
const PITCH_JITTER_MAX: float = 1.08


func _random_pitch_jitter() -> float:
	return randf_range(PITCH_JITTER_MIN, PITCH_JITTER_MAX)


func _play_tone(freq_start: float, freq_end: float, duration: float, volume: float = 0.35, noise_mix: float = 0.08, pitch_jitter: float = 1.0) -> void:
	if not _enabled or _players.is_empty():
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stop()
	player.pitch_scale = 1.0
	player.play()
	var pb := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var jitter := maxf(pitch_jitter, 0.25)
	var f0 := freq_start * jitter
	var f1 := freq_end * jitter
	var frames := mini(int(duration * MIX_RATE), pb.get_frames_available())
	var phase := 0.0
	for i in range(frames):
		var t := float(i) / maxf(1.0, float(frames))
		var freq := lerpf(f0, f1, t)
		var env := (1.0 - t) * (1.0 - t)
		phase += TAU * freq / MIX_RATE
		var sample := sin(phase) * (1.0 - noise_mix) + randf_range(-1.0, 1.0) * noise_mix
		var v := sample * env * volume
		pb.push_frame(Vector2(v, v))


func play_weapon_fire(element: int = 0) -> void:
	var base := 320.0 + float(element % 6) * 75.0
	_play_tone(base, 75.0, 0.11, 0.30, 0.28, _random_pitch_jitter())


func play_hit_impact(element: int = 0, is_crit: bool = false) -> void:
	var base := 460.0 + float(element % 6) * 45.0
	if is_crit:
		_play_tone(base * 1.45, 220.0, 0.09, 0.26, 0.22, _random_pitch_jitter())
	else:
		_play_tone(base, 130.0, 0.065, 0.18, 0.34, _random_pitch_jitter())


func play_hitmarker(is_crit: bool = false, is_kill: bool = false) -> void:
	if is_kill:
		_play_tone(980.0 if is_crit else 760.0, 1480.0 if is_crit else 1080.0, 0.11, 0.24, 0.04, _random_pitch_jitter())
	elif is_crit:
		_play_tone(1040.0, 620.0, 0.06, 0.22, 0.05, _random_pitch_jitter())
	else:
		_play_tone(820.0, 460.0, 0.04, 0.14, 0.06, _random_pitch_jitter())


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


func play_corp_weapon_fire(corp_name: String, element: int = 0) -> void:
	var key := corp_name.to_lower()
	var elem_offset := float(element % 6) * 45.0
	var jitter := _random_pitch_jitter()
	if "omni" in key:
		# OmniSynergy Dynamics: crisp plasma pulse
		_play_tone(640.0 + elem_offset, 190.0, 0.10, 0.28, 0.14, jitter)
	elif "vektor" in key:
		# VektorCore: kinetic punch
		_play_tone(290.0 + elem_offset, 68.0, 0.12, 0.34, 0.38, jitter)
	elif "null" in key:
		# NullForge: heavy rail / sub-bass thump
		_play_tone(180.0 + elem_offset * 0.5, 42.0, 0.18, 0.38, 0.22, jitter)
	else:
		play_weapon_fire(element)


func play_codex_chime() -> void:
	# Crisp harmonic chime for Landmark History Plaque / Explorer Codex unlock
	_play_tone(587.33, 880.0, 0.26, 0.24, 0.0)
	_play_tone(1174.66, 1318.51, 0.30, 0.16, 0.0)


func play_mantle_servo() -> void:
	_play_tone(190.0, 460.0, 0.16, 0.22, 0.14)


func play_jump_pad() -> void:
	_play_tone(240.0, 1080.0, 0.26, 0.28, 0.10)


func play_recharge_chime() -> void:
	_play_tone(440.0, 660.0, 0.22, 0.24, 0.0)
	_play_tone(660.0, 990.0, 0.28, 0.20, 0.0)


func play_radar_scan() -> void:
	_play_tone(680.0, 1360.0, 0.28, 0.24, 0.04)


func play_biome_ambience(region: String) -> void:
	if not _enabled or _ambience_player == null:
		return
	var norm := region.to_lower()
	if norm == _current_biome:
		return
	_current_biome = norm
	var base_freq := 95.0
	var noise_mix := 0.55
	match norm:
		"east_coast", "coastal":
			base_freq = 110.0
			noise_mix = 0.65
		"heartland", "plains":
			base_freq = 140.0
			noise_mix = 0.50
		"southwest", "desert":
			base_freq = 82.0
			noise_mix = 0.45
		"pacific_west", "mountain":
			base_freq = 128.0
			noise_mix = 0.60
	_ambience_player.stop()
	_ambience_player.play()
	var pb := _ambience_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames := mini(int(0.8 * MIX_RATE), pb.get_frames_available())
	var phase := 0.0
	for i in range(frames):
		var t := float(i) / maxf(1.0, float(frames))
		var env := sin(t * PI) * 0.12
		phase += TAU * base_freq / MIX_RATE
		var sample := sin(phase) * (1.0 - noise_mix) + randf_range(-1.0, 1.0) * noise_mix
		var v := sample * env
		pb.push_frame(Vector2(v, v))


var _music_player: AudioStreamPlayer = null
var _music_player_a: AudioStreamPlayer = null
var _music_player_b: AudioStreamPlayer = null
var _active_music_player: AudioStreamPlayer = null
var _music_crossfade_tween: Tween = null
var _current_music_state: String = ""
var _current_music_path: String = ""
var _music_poll_accum: float = 0.0
var _adaptive_music_enabled: bool = false
var music_volume_db: float = -6.0


func _ensure_music_players() -> void:
	_ensure_music_bus()
	if _music_player_a == null:
		_music_player_a = AudioStreamPlayer.new()
		_music_player_a.name = "MusicPlayerA"
		_music_player_a.bus = MUSIC_BUS_NAME
		_music_player_a.volume_db = music_volume_db
		add_child(_music_player_a)
	if _music_player_b == null:
		_music_player_b = AudioStreamPlayer.new()
		_music_player_b.name = "MusicPlayerB"
		_music_player_b.bus = MUSIC_BUS_NAME
		_music_player_b.volume_db = MUSIC_SILENT_DB
		add_child(_music_player_b)
	if _active_music_player == null:
		_active_music_player = _music_player_a
	_music_player = _active_music_player


func set_music_volume_db(db: float) -> void:
	music_volume_db = clampf(db, -60.0, 6.0)
	var bus_idx := _ensure_music_bus()
	AudioServer.set_bus_volume_db(bus_idx, music_volume_db)
	if _active_music_player != null:
		_active_music_player.volume_db = music_volume_db
	elif _music_player != null:
		_music_player.volume_db = music_volume_db


func play_main_menu_music() -> bool:
	_adaptive_music_enabled = false
	if not _enabled or not ResourceLoader.exists(MUSIC_MAIN_MENU_PATH):
		return false
	return crossfade_to_track("menu", 0.5)


func play_victory_music() -> bool:
	if not _enabled:
		return false
	if not ResourceLoader.exists(MUSIC_VICTORY_PATH) and not FileAccess.file_exists(MUSIC_VICTORY_PATH):
		return false
	return crossfade_to_track("victory", 0.65)


func set_adaptive_music_enabled(enabled: bool) -> void:
	_adaptive_music_enabled = enabled
	_music_poll_accum = 0.0


func get_current_music_state() -> String:
	return _current_music_state


func set_adaptive_music_state(state: String) -> bool:
	return crossfade_to_track(state, MUSIC_CROSSFADE_DURATION)


## Dual-player 1.5s crossfade between exploration, combat, boss, and menu tracks.
## Gracefully keeps the active track playing if the requested file is absent on disk.
func crossfade_to_track(track_key: String, duration: float = MUSIC_CROSSFADE_DURATION) -> bool:
	if not _enabled:
		return false
	var key := track_key.to_lower()
	var path := str(ADAPTIVE_TRACK_PATHS.get(key, ""))
	if path.is_empty() or (not ResourceLoader.exists(path) and not FileAccess.file_exists(path)):
		# Gracefully fall back to the active track without interrupting playback.
		return false
	if path == _current_music_path and _active_music_player != null and _active_music_player.playing:
		_current_music_state = key
		return true

	_ensure_music_players()
	if not ResourceLoader.exists(path):
		return false
	var stream := load(path) as AudioStream
	if stream == null:
		return false

	var old_player := _active_music_player
	var new_player := _music_player_b if old_player == _music_player_a else _music_player_a
	new_player.stop()
	new_player.stream = stream

	if _music_crossfade_tween != null and _music_crossfade_tween.is_valid():
		_music_crossfade_tween.kill()

	var fade_time := maxf(duration, 0.05)
	if old_player == null or not old_player.playing:
		new_player.volume_db = music_volume_db
		new_player.play()
	else:
		new_player.volume_db = MUSIC_SILENT_DB
		new_player.play()
		_music_crossfade_tween = create_tween()
		_music_crossfade_tween.set_parallel(true)
		_music_crossfade_tween.tween_property(new_player, "volume_db", music_volume_db, fade_time)
		_music_crossfade_tween.tween_property(old_player, "volume_db", MUSIC_SILENT_DB, fade_time)
		var stopping_player := old_player
		_music_crossfade_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(stopping_player) and stopping_player != _active_music_player:
				stopping_player.stop()
		)

	_active_music_player = new_player
	_music_player = new_player
	_current_music_state = key
	_current_music_path = path
	return true


func _process(delta: float) -> void:
	if not _enabled or not _adaptive_music_enabled:
		return
	_music_poll_accum += delta
	if _music_poll_accum < ADAPTIVE_MUSIC_POLL_INTERVAL:
		return
	_music_poll_accum = 0.0
	var desired := _detect_adaptive_music_state()
	if desired != _current_music_state:
		crossfade_to_track(desired, MUSIC_CROSSFADE_DURATION)


func _detect_adaptive_music_state() -> String:
	var tree := get_tree()
	if tree == null:
		return "exploration"
	var player := tree.get_first_node_in_group("player") as Node3D
	if player == null or not is_instance_valid(player):
		return "exploration"
	var ppos := player.global_position

	for node in tree.get_nodes_in_group("evil_ai_harvesters"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if ppos.distance_to((node as Node3D).global_position) <= BOSS_MUSIC_RANGE:
			return "boss"

	for node in tree.get_nodes_in_group("enemies"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if str(node.get("faction")) != "HOSTILE":
			continue
		var is_aggro := false
		if node.has_method("is_aggroed"):
			is_aggro = bool(node.call("is_aggroed"))
		if is_aggro or ppos.distance_to((node as Node3D).global_position) <= COMBAT_MUSIC_RANGE:
			return "combat"

	return "exploration"


func play_harvester_tier_vo(tier: int) -> bool:
	if not _enabled or _vo_player == null:
		return false
	var idx := clampi(tier - 1, 0, HARVESTER_TIER_VO.size() - 1)
	var path := HARVESTER_TIER_VO[idx]
	if not ResourceLoader.exists(path):
		return play_vo_harvester_taunt()
	var stream := load(path) as AudioStream
	if stream == null:
		return false
	_vo_player.stop()
	_vo_player.stream = stream
	_vo_player.play()
	return true


func play_corp_pa(corp_name: String) -> bool:
	if not _enabled or _vo_player == null:
		return false
	var key := corp_name.to_lower()
	if "omni" in key:
		key = "omnisynergy"
	elif "vektor" in key:
		key = "vektorcore"
	elif "null" in key:
		key = "nullforge"
	else:
		return false
	var path := str(CORP_PA_VO.get(key, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var stream := load(path) as AudioStream
	if stream == null:
		return false
	_vo_player.stop()
	_vo_player.stream = stream
	_vo_player.play()
	return true
