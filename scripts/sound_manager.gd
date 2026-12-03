class_name OffroadSoundManager
extends Node

var _is_headless: bool = false
var _engine_player: AudioStreamPlayer
var _skid_player: AudioStreamPlayer
var _impact_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _sfx_tracks: Dictionary = {}
var _music_player: AudioStreamPlayer
var _music_tracks: Dictionary = {}
var _current_music_key: String = ""
var _music_vol: float = 0.8
var _music_muted: bool = false
var _smoothed_skid: float = 0.0

func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless") or (AudioServer.get_driver_name() == "Dummy")
	if _is_headless:
		return

	_engine_player = _make_loop_player("res://audio/engine.ogg", -14.0)
	_skid_player = _make_loop_player("res://audio/skid.ogg", -18.0)
	_impact_player = AudioStreamPlayer.new()
	_impact_player.stream = load("res://audio/impact.ogg")
	_impact_player.volume_db = -8.0
	add_child(_impact_player)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = -10.0
	add_child(_sfx_player)

	_setup_sfx()
	_setup_music()

func _setup_sfx() -> void:
	for _i in range(4):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_pool.append(p)
	var sfx_paths := {
		"checkpoint": "res://audio/sfx_checkpoint.ogg",
		"miss": "res://audio/sfx_miss.ogg",
		"pickup": "res://audio/sfx_pickup.ogg",
		"go": "res://audio/sfx_go.ogg",
		"lap": "res://audio/sfx_lap.ogg",
		"finish": "res://audio/sfx_finish.ogg",
	}
	for k in sfx_paths:
		if ResourceLoader.exists(sfx_paths[k]):
			_sfx_tracks[k] = load(sfx_paths[k])

func play_sfx(key: String, pitch_jitter: float = 0.04, vol_db: float = -4.0) -> void:
	if _is_headless or _sfx_pool.is_empty():
		return
	var st = _sfx_tracks.get(key)
	if st == null:
		return
	var p := _sfx_pool[_sfx_pool_idx]
	_sfx_pool_idx = (_sfx_pool_idx + 1) % _sfx_pool.size()
	p.stream = st
	p.volume_db = vol_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	p.play()

func _setup_music() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	add_child(_music_player)
	_apply_music_volume()
	var paths := {
		"lobby": "res://audio/music_lobby.wav",
		"race": "res://audio/music_race.wav",
		"shop": "res://audio/music_shop.wav"
	}
	for k in paths.keys():
		if ResourceLoader.exists(paths[k]):
			var st = load(paths[k])
			if st is AudioStreamWAV:
				st.loop_mode = AudioStreamWAV.LOOP_FORWARD
				st.loop_begin = 0
				st.loop_end = st.data.size() / 2
			_music_tracks[k] = st

func play_music(track_key: String) -> void:
	if _is_headless or not _music_player:
		return
	if track_key == "none" or track_key.is_empty():
		_current_music_key = ""
		_music_player.stop()
		return
	if _current_music_key == track_key and _music_player.playing:
		return
	var st = _music_tracks.get(track_key)
	if st == null:
		return
	_current_music_key = track_key
	_music_player.stream = st
	_music_player.play()

func set_music_volume(linear: float) -> void:
	_music_vol = clampf(linear, 0.0, 1.0)
	_apply_music_volume()

func set_music_muted(muted: bool) -> void:
	_music_muted = muted
	_apply_music_volume()

func _apply_music_volume() -> void:
	if not _music_player:
		return
	if _music_muted or _music_vol <= 0.01:
		_music_player.volume_db = -80.0
	else:
		_music_player.volume_db = linear_to_db(_music_vol) - 10.0

func _make_loop_player(path: String, vol_db: float) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = vol_db
	add_child(p)
	return p

func update_engine_and_skid(avg_speed_ratio: float, skid_intensity: Variant, race_active: bool) -> void:
	if _is_headless:
		return
	if _engine_player and _engine_player.stream:
		if race_active:
			if not _engine_player.playing:
				_engine_player.play()
			_engine_player.pitch_scale = clampf(0.85 + avg_speed_ratio * 0.75, 0.8, 1.75)
		elif _engine_player.playing:
			_engine_player.stop()

	var target_skid := 0.0
	if typeof(skid_intensity) == TYPE_BOOL:
		target_skid = 1.0 if skid_intensity else 0.0
	else:
		target_skid = clampf(float(skid_intensity), 0.0, 1.0)
	_smoothed_skid = lerpf(_smoothed_skid, target_skid, 0.18)

	if _skid_player and _skid_player.stream:
		if race_active and _smoothed_skid > 0.12:
			if not _skid_player.playing:
				_skid_player.play()
			_skid_player.volume_db = lerpf(-32.0, -12.0, _smoothed_skid)
			_skid_player.pitch_scale = lerpf(0.88, 1.18, _smoothed_skid)
		elif _skid_player.playing:
			_skid_player.stop()

func play_impact(force: float = 10.0) -> void:
	if _is_headless or not _impact_player or not _impact_player.stream:
		return
	_impact_player.pitch_scale = randf_range(0.88, 1.15)
	_impact_player.volume_db = clampf(-16.0 + force * 0.5, -18.0, -4.0)
	_impact_player.play()

func play_tone(freq_hz: float, duration_sec: float = 0.14) -> void:
	if _is_headless or not _sfx_player:
		return
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = duration_sec + 0.05
	_sfx_player.stream = gen
	_sfx_player.play()
	var pb := _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb:
		var frames := int(gen.mix_rate * duration_sec)
		for i in range(frames):
			var t := float(i) / gen.mix_rate
			var env := 1.0 - (float(i) / float(frames))
			var sample := sin(TAU * freq_hz * t) * 0.35 * env
			pb.push_frame(Vector2(sample, sample))
