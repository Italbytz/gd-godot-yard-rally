class_name GhostManager
extends RefCounted
## Speichert und lädt Bestzeiten sowie Ghost-Aufzeichnungen pro Strecke (user://ghosts/).

const GHOST_DIR := "user://ghosts"

static func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(GHOST_DIR):
		DirAccess.make_dir_recursive_absolute(GHOST_DIR)

static func _safe_name(track_name: String) -> String:
	var out := track_name.strip_edges().to_lower()
	for ch in [" ", "/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		out = out.replace(ch, "_")
	return out if not out.is_empty() else "track"

static func get_ghost_path(track_name: String) -> String:
	return GHOST_DIR.path_join(_safe_name(track_name) + ".json")

static func load_best_lap(track_name: String) -> Dictionary:
	var path := get_ghost_path(track_name)
	if not FileAccess.file_exists(path):
		return {"best_time": -1.0, "samples": []}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"best_time": -1.0, "samples": []}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"best_time": -1.0, "samples": []}
	var d := parsed as Dictionary
	return {
		"best_time": float(d.get("best_time", -1.0)),
		"samples": d.get("samples", [])
	}

static func save_best_lap(track_name: String, lap_time: float, samples: Array) -> void:
	_ensure_dir()
	var path := get_ghost_path(track_name)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	var payload := {
		"track": track_name,
		"best_time": snappedf(lap_time, 0.001),
		"samples": samples
	}
	f.store_string(JSON.stringify(payload))

static func format_time(sec: float) -> String:
	if sec <= 0.0:
		return "--:--.--"
	var mins := int(sec) / 60
	var rem := fmod(sec, 60.0)
	return "%02d:%05.2f" % [mins, rem]

static func sample_at(samples: Array, t: float) -> Dictionary:
	if samples.is_empty():
		return {}
	if samples.size() == 1 or t <= float(samples[0][0]):
		var s0: Array = samples[0]
		return {"x": float(s0[1]), "z": float(s0[2]), "y": float(s0[3]), "yaw": float(s0[4]), "pitch": float(s0[5])}
	var last: Array = samples[samples.size() - 1]
	if t >= float(last[0]):
		return {"x": float(last[1]), "z": float(last[2]), "y": float(last[3]), "yaw": float(last[4]), "pitch": float(last[5])}

	# Binary search for surrounding samples
	var lo := 0
	var hi := samples.size() - 1
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if float(samples[mid][0]) <= t:
			lo = mid
		else:
			hi = mid
	var a: Array = samples[lo]
	var b: Array = samples[hi]
	var t0 := float(a[0])
	var t1 := float(b[0])
	var alpha := clampf((t - t0) / maxf(0.0001, t1 - t0), 0.0, 1.0)
	return {
		"x": lerpf(float(a[1]), float(b[1]), alpha),
		"z": lerpf(float(a[2]), float(b[2]), alpha),
		"y": lerpf(float(a[3]), float(b[3]), alpha),
		"yaw": lerp_angle(float(a[4]), float(b[4]), alpha),
		"pitch": lerpf(float(a[5]), float(b[5]), alpha)
	}
