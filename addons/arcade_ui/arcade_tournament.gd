class_name ArcadeTournament
extends RefCounted

## Einheitliche Turnier-/Serien-Logik für Einzelmatches, First-to-N und feste Cup-/Grand-Prix-Runden.

enum Mode {
	SINGLE,
	FIRST_TO,
	FIXED_ROUNDS,
}

var mode: int = Mode.SINGLE
var target: int = 1
var random_order: bool = true
var round_index: int = 0
var participants: Array[String] = []
var scores: Dictionary = {}
var wins: Dictionary = {}
var arena_pool: Array[String] = []
var _rotation_queue: Array[String] = []
var _current_arena: String = ""
var last_round_winner: String = ""


func start(
	p_participants: Array[String],
	p_arena_pool: Array[String] = [],
	p_mode: int = Mode.SINGLE,
	p_target: int = 1,
	p_random_order: bool = true
) -> void:
	mode = p_mode
	target = maxi(1, p_target)
	if mode == Mode.SINGLE:
		target = 1
	random_order = p_random_order
	round_index = 1
	last_round_winner = ""
	participants.clear()
	scores.clear()
	wins.clear()
	for raw_name in p_participants:
		var pname := raw_name.strip_edges()
		if pname == "" or scores.has(pname):
			continue
		participants.append(pname)
		scores[pname] = 0
		wins[pname] = 0
	arena_pool.clear()
	for a in p_arena_pool:
		if a != "":
			arena_pool.append(a)
	_rotation_queue.clear()
	_refill_rotation()
	_current_arena = _pop_next_arena()


func _refill_rotation() -> void:
	_rotation_queue = arena_pool.duplicate()
	if random_order and _rotation_queue.size() > 1:
		_rotation_queue.shuffle()


func _pop_next_arena() -> String:
	if arena_pool.is_empty():
		return ""
	if _rotation_queue.is_empty():
		_refill_rotation()
	return _rotation_queue.pop_front()


func current_arena() -> String:
	return _current_arena


func advance_round() -> String:
	round_index += 1
	_current_arena = _pop_next_arena()
	return _current_arena


func record_round_winner(winner_name: String, points: int = 1) -> Dictionary:
	var clean := winner_name.strip_edges()
	last_round_winner = clean
	if clean != "":
		if not scores.has(clean):
			participants.append(clean)
			scores[clean] = 0
			wins[clean] = 0
		scores[clean] = int(scores[clean]) + maxi(0, points)
		wins[clean] = int(wins[clean]) + 1
	return _summary_dict()


func record_round_placements(ordered_names: Array[String], point_table: Array[int] = [10, 6, 4, 2]) -> Dictionary:
	last_round_winner = ordered_names[0].strip_edges() if not ordered_names.is_empty() else ""
	for i in range(ordered_names.size()):
		var pname := ordered_names[i].strip_edges()
		if pname == "":
			continue
		if not scores.has(pname):
			participants.append(pname)
			scores[pname] = 0
			wins[pname] = 0
		var pts := point_table[i] if i < point_table.size() else 0
		scores[pname] = int(scores[pname]) + maxi(0, pts)
		if i == 0:
			wins[pname] = int(wins[pname]) + 1
	return _summary_dict()


func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for pname in participants:
		rows.append({
			"name": pname,
			"score": int(scores.get(pname, 0)),
			"wins": int(wins.get(pname, 0)),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		return int(a["wins"]) > int(b["wins"])
	)
	return rows


func is_series_over() -> bool:
	match mode:
		Mode.SINGLE:
			return round_index >= 1 and (last_round_winner != "" or _any_score_positive())
		Mode.FIXED_ROUNDS:
			return round_index >= target
		Mode.FIRST_TO:
			for pname in participants:
				if int(scores.get(pname, 0)) >= target:
					return true
			return false
	return true


func _any_score_positive() -> bool:
	for pname in participants:
		if int(scores.get(pname, 0)) > 0:
			return true
	return false


func champion() -> String:
	var rows := standings()
	if rows.is_empty():
		return ""
	return str(rows[0]["name"])


func progress_label() -> String:
	match mode:
		Mode.FIXED_ROUNDS:
			return "RUNDE %d / %d" % [round_index, target]
		Mode.FIRST_TO:
			return "RUNDE %d  •  ZIEL: %d" % [round_index, target]
		_:
			return "EINZELMATCH"


func apply_to_leaderboard(lb: RefCounted) -> void:
	if lb == null or not lb.has_method("record_match"):
		return
	var champ := champion()
	var winners: Array[String] = []
	if champ != "":
		winners.append(champ)
	lb.record_match(participants, winners, mode != Mode.SINGLE, scores)


func _summary_dict() -> Dictionary:
	return {
		"round": round_index,
		"is_series_over": is_series_over(),
		"champion": champion(),
		"standings": standings(),
	}


## Erzeugt die einheitliche 2-Zeilen-Steuerung (MODUS + editierbares ZIEL/RUNDEN) für `shell.match_box`.
## Gibt ein Dictionary mit {"mode_btn": Button, "target_btn": Button, "get_mode": Callable, "get_target": Callable, "refresh": Callable} zurück.
static func build_match_controls(
	parent: Control,
	initial_mode: int = Mode.FIRST_TO,
	initial_target: int = 3,
	min_target: int = 2,
	max_target: int = 10,
	on_changed: Callable = Callable()
) -> Dictionary:
	var ArcadeI18n := preload("res://addons/arcade_ui/arcade_i18n.gd")
	var state := {
		"mode": initial_mode,
		"target": clampi(initial_target, min_target, max_target),
	}

	var mode_btn := Button.new()
	mode_btn.custom_minimum_size = Vector2(440, 44)
	mode_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(mode_btn)

	var target_btn := Button.new()
	target_btn.custom_minimum_size = Vector2(440, 44)
	target_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(target_btn)

	var refresh := func() -> void:
		var m := int(state["mode"])
		var tgt := int(state["target"])
		match m:
			Mode.SINGLE:
				mode_btn.text = ArcadeI18n.t("SERIES_MODE_SINGLE")
				target_btn.visible = false
			Mode.FIRST_TO:
				mode_btn.text = ArcadeI18n.t("SERIES_MODE_FIRST_TO")
				target_btn.text = ArcadeI18n.t("SERIES_TARGET_WINS_FMT") % tgt
				target_btn.visible = true
			Mode.FIXED_ROUNDS:
				mode_btn.text = ArcadeI18n.t("SERIES_MODE_CUP")
				target_btn.text = ArcadeI18n.t("SERIES_TARGET_ROUNDS_FMT") % tgt
				target_btn.visible = true

	var step_target := func(delta: int) -> void:
		var cur := int(state["target"]) + delta
		if cur > max_target:
			cur = min_target
		elif cur < min_target:
			cur = max_target
		state["target"] = cur
		refresh.call()
		if on_changed.is_valid():
			on_changed.call(int(state["mode"]), int(state["target"]))

	mode_btn.pressed.connect(func() -> void:
		state["mode"] = (int(state["mode"]) + 1) % 3
		refresh.call()
		if on_changed.is_valid():
			on_changed.call(int(state["mode"]), int(state["target"]))
	)

	target_btn.pressed.connect(func() -> void:
		step_target.call(1)
	)

	target_btn.gui_input.connect(func(ev: InputEvent) -> void:
		if ev.is_action_pressed("ui_left"):
			step_target.call(-1)
			target_btn.accept_event()
		elif ev.is_action_pressed("ui_right"):
			step_target.call(1)
			target_btn.accept_event()
	)

	refresh.call()
	return {
		"mode_btn": mode_btn,
		"target_btn": target_btn,
		"get_mode": func() -> int: return int(state["mode"]),
		"get_target": func() -> int: return 1 if int(state["mode"]) == Mode.SINGLE else int(state["target"]),
		"refresh": refresh,
	}
