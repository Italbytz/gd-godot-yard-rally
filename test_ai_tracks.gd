extends SceneTree

const OffroadConfig = preload("res://scripts/offroad_config.gd")
const OffroadTruck = preload("res://scripts/offroad_truck.gd")
const StadiumTrack = preload("res://scripts/stadium_track.gd")
const TrackDefinition = preload("res://scripts/track_definition.gd")

var _arena_idx: int = 0
var _total_arenas: int = 0
var _track: StadiumTrack
var _truck: OffroadTruck
var _sim_time: float = 0.0
var _max_lap_time: float = 95.0
var _passed: int = 0
var _failed: Array[String] = []
var _lap_done: bool = false

var _started: bool = false

func _initialize() -> void:
	Engine.physics_ticks_per_second = 20
	TrackDefinition.reload_custom_tracks()
	_total_arenas = TrackDefinition.get_arena_count()
	print("\n=== AI TRACK FEASIBILITY CHECK (%d Arenas, 1-Lap Sim) ===" % _total_arenas)

func _start_arena(idx: int) -> void:
	if _track and is_instance_valid(_track):
		_track.queue_free()
		root.remove_child(_track)
	if _truck and is_instance_valid(_truck):
		_truck.queue_free()
		root.remove_child(_truck)

	_arena_idx = idx
	_sim_time = 0.0
	_lap_done = false
	seed(42)

	_track = StadiumTrack.new(idx)
	root.add_child(_track)

	_truck = OffroadTruck.new(0, true)
	_truck.set_control_type(OffroadTruck.ControlType.AI_BOT)
	_truck.position = _track.spawn_positions[0]
	_truck.heading_angle = _track.start_yaw
	_truck.ai_waypoints = _track.ai_waypoints
	_truck.ai_lane_offset = 0.0
	_truck.nitros_remaining = 0
	_truck.base_surface = _track.default_surface
	_truck.current_surface = _track.default_surface
	_truck.is_race_frozen = false
	_truck.lap_completed.connect(func(_t, _lap): _lap_done = true)
	root.add_child(_truck)

func _physics_process(delta: float) -> bool:
	if not _started:
		_started = true
		_start_arena(0)
		return false
	_sim_time += delta
	if _lap_done:
		_passed += 1
		print("  [PASS] [%d/%d] %s (%.1fs)" % [_arena_idx + 1, _total_arenas, _track.arena_name, _sim_time])
		return _next_or_quit()
	if _sim_time >= _max_lap_time:
		var msg := "[%d/%d] %s (stuck at lap=%d cp=%d pos=(%.1f,%.1f))" % [
			_arena_idx + 1, _total_arenas, _track.arena_name,
			_truck.current_lap, _truck.next_checkpoint, _truck.position.x, _truck.position.z
		]
		_failed.append(msg)
		print("  [FAIL] " + msg)
		return _next_or_quit()
	return false

func _next_or_quit() -> bool:
	if _arena_idx + 1 < _total_arenas:
		_start_arena(_arena_idx + 1)
		return false
	print("\n=== SUMMARY: %d/%d PASSED, %d FAILED ===" % [_passed, _total_arenas, _failed.size()])
	quit(0 if _failed.is_empty() else 1)
	return true
