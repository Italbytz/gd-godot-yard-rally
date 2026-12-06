class_name ArcadeRankings
extends RefCounted

## Separate from the legacy leaderboard: results begin when this API is adopted.
var save_path: String
var results: Array[Dictionary] = []
var load_error: Error = OK


func _init(game_id: String) -> void:
	save_path = "user://arcade_rankings_%s.json" % game_id
	load_error = load_data()


func load_data() -> Error:
	if not FileAccess.file_exists(save_path):
		return OK
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		push_error("Cannot open rankings for reading: %s" % save_path)
		return FileAccess.get_open_error()
	var json := JSON.new()
	var error := json.parse(file.get_as_text())
	if error != OK or not json.data is Dictionary:
		push_error("Invalid rankings file: %s" % save_path)
		return ERR_FILE_CORRUPT
	var loaded: Dictionary = json.data
	if not loaded.get("results") is Array:
		push_error("Missing rankings results: %s" % save_path)
		return ERR_FILE_CORRUPT
	var parsed: Array[Dictionary] = []
	for item in loaded["results"]:
		if not item is Dictionary or not item.get("name") is String or not item.get("stats") is Dictionary:
			push_error("Invalid ranking entry: %s" % save_path)
			return ERR_FILE_CORRUPT
		for value in item["stats"].values():
			if not value is int and not value is float:
				push_error("Invalid ranking statistic: %s" % save_path)
				return ERR_FILE_CORRUPT
		parsed.append(item.duplicate(true))
	results = parsed
	return OK


func record_result(player_name: String, stats: Dictionary) -> Error:
	if load_error != OK:
		push_error("Cannot update rankings after a load error: %s" % save_path)
		return load_error
	var clean := player_name.strip_edges()
	if clean.is_empty():
		push_error("Cannot record a ranking result without a player name")
		return ERR_INVALID_PARAMETER
	for key in stats:
		if not key is String or key == "matches" or (not stats[key] is int and not stats[key] is float):
			push_error("Ranking statistics must have string keys and numeric values")
			return ERR_INVALID_PARAMETER
	results.append({"name": clean, "stats": stats.duplicate(true)})
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		results.pop_back()
		push_error("Cannot open rankings for writing: %s" % save_path)
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"results": results}, "\t"))
	var error := file.get_error()
	file.close()
	if error != OK:
		results.pop_back()
		push_error("Cannot save rankings: %s" % save_path)
	return error


func reset_all() -> Error:
	if FileAccess.file_exists(save_path):
		var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
		if error != OK:
			push_error("Cannot reset rankings: %s" % save_path)
			return error
	results.clear()
	load_error = OK
	return OK


static func _stat_value(stats: Dictionary, key: String) -> float:
	if stats.has(key):
		return float(stats[key])
	match key:
		"win_rate":
			var m := float(stats.get("matches", 0))
			return float(stats.get("wins", 0)) / m if m > 0.0 else 0.0
		"damped_win_rate":
			var m := float(stats.get("matches", 0))
			return (float(stats.get("wins", 0)) + 1.0) / (m + 2.0)
		"kill_rate":
			var denom := maxf(1.0, float(stats.get("rounds", 1))) * maxf(1.0, float(stats.get("opponents", 1)))
			return float(stats.get("kills", 0)) / denom
		"ko_rate":
			var denom := maxf(1.0, float(stats.get("rounds", 1))) * maxf(1.0, float(stats.get("opponents", 1)))
			return float(stats.get("knockouts", 0)) / denom
		"points_per_round":
			return float(stats.get("points", 0)) / maxf(1.0, float(stats.get("rounds", 1)))
		"points_per_race":
			return float(stats.get("points", 0)) / maxf(1.0, float(stats.get("races", 1)))
		"goal_diff":
			return float(stats.get("team_goals", 0)) - float(stats.get("opp_goals", 0))
	return 0.0


static func _format_stat(key: String, stats: Dictionary) -> String:
	var val := _stat_value(stats, key)
	if key == "win_rate":
		return "%d %%" % roundi(val * 100.0)
	if key in ["kill_rate", "ko_rate", "points_per_round", "points_per_race"]:
		return "%.2f" % val
	if val == floor(val):
		return str(int(val))
	return str(val)


func get_entries(metric: String, cumulative: bool, limit: int = -1, tie_breaker: String = "", options: Dictionary = {}) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if cumulative:
		var profiles := {}
		for result in results:
			var clean: String = result["name"].strip_edges()
			var key := clean.to_lower()
			if not profiles.has(key):
				profiles[key] = {"name": clean, "stats": {"matches": 0}}
			var profile: Dictionary = profiles[key]
			profile["stats"]["matches"] += 1
			for stat in result["stats"]:
				profile["stats"][stat] = profile["stats"].get(stat, 0) + result["stats"][stat]
		for profile in profiles.values():
			entries.append(profile)
	else:
		entries = results.duplicate(true)
	var min_wins := int(options.get("min_wins", 0))
	var min_matches := int(options.get("min_matches", 0))
	if min_wins > 0 or min_matches > 0:
		var filtered: Array[Dictionary] = []
		for entry in entries:
			var st: Dictionary = entry["stats"]
			if min_wins > 0 and int(st.get("wins", 0)) < min_wins:
				continue
			if min_matches > 0 and int(st.get("matches", 0)) < min_matches:
				continue
			filtered.append(entry)
		entries = filtered
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left: float = _stat_value(a["stats"], metric)
		var right: float = _stat_value(b["stats"], metric)
		if not is_equal_approx(left, right):
			return left > right
		if not tie_breaker.is_empty():
			var left_tie: float = _stat_value(a["stats"], tie_breaker)
			var right_tie: float = _stat_value(b["stats"], tie_breaker)
			if not is_equal_approx(left_tie, right_tie):
				return left_tie > right_tie
		return str(a["name"]).to_lower() < str(b["name"]).to_lower()
	)
	if limit >= 0 and entries.size() > limit:
		entries.resize(limit)
	return entries


func populate_view(container: VBoxContainer, metric: String, columns: Dictionary, cumulative: bool, limit: int = 10, tie_breaker: String = "", options: Dictionary = {}) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	var entries := get_entries(metric, cumulative, limit, tie_breaker, options)
	if entries.is_empty():
		var empty := Label.new()
		empty.text = "Noch keine Einträge."
		container.add_child(empty)
		return
	var headings: Array[String] = ["#", "SPIELER"]
	for label in columns.values():
		headings.append(str(label))
	if cumulative:
		headings.append("SPIELE")
	container.add_child(_make_row(headings, true))
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		var values: Array[String] = [str(i + 1), str(entry["name"])]
		for key in columns:
			values.append(_format_stat(str(key), entry["stats"]))
		if cumulative:
			values.append(str(entry["stats"]["matches"]))
		container.add_child(_make_row(values, false))


static func _make_row(values: Array[String], heading: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for i in range(values.size()):
		var label := Label.new()
		label.text = values[i]
		label.custom_minimum_size.x = 40 if i == 0 else (150 if i == 1 else 90)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 1 else HORIZONTAL_ALIGNMENT_RIGHT
		if heading:
			label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.28))
		row.add_child(label)
	return row
