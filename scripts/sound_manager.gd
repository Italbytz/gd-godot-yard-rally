class_name OffroadSoundManager
extends Node

var _is_headless: bool = false
var _engine_player: AudioStreamPlayer
var _skid_player: AudioStreamPlayer
var _impact_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer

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

func _make_loop_player(path: String, vol_db: float) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = vol_db
	add_child(p)
	return p

func update_engine_and_skid(avg_speed_ratio: float, any_skidding: bool, race_active: bool) -> void:
	if _is_headless:
		return
	if _engine_player and _engine_player.stream:
		if race_active:
			if not _engine_player.playing:
				_engine_player.play()
			_engine_player.pitch_scale = clampf(0.85 + avg_speed_ratio * 0.75, 0.8, 1.75)
		elif _engine_player.playing:
			_engine_player.stop()

	if _skid_player and _skid_player.stream:
		if race_active and any_skidding:
			if not _skid_player.playing:
				_skid_player.play()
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
