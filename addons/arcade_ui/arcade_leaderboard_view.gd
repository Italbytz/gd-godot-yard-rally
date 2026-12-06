class_name ArcadeLeaderboardView
extends VBoxContainer

## Einheitliche Bestenlisten-Ansicht (Highscores / Ewig + Reset) für `shell.extra_box`.

const ArcadeNav = preload("res://addons/arcade_ui/arcade_nav.gd")

var toggle_btn: Button
var reset_btn: Button
var scroll: ScrollContainer
var list_box: VBoxContainer

var _rankings: RefCounted
var _lb: RefCounted
var _columns: Dictionary = {}
var _metric: String = "wins"
var _tie_breaker: String = ""
var _eternal: bool = false
var _mode_configs: Dictionary = {}


func _init() -> void:
	name = "ArcadeLeaderboardView"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_build_ui()


func _build_ui() -> void:
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	add_child(btn_row)

	toggle_btn = Button.new()
	toggle_btn.text = "ANSICHT: HIGHSCORES"
	toggle_btn.custom_minimum_size = Vector2(220, 40)
	toggle_btn.pressed.connect(func() -> void:
		_eternal = not _eternal
		toggle_btn.text = "ANSICHT: EWIG" if _eternal else "ANSICHT: HIGHSCORES"
		refresh()
	)
	btn_row.add_child(toggle_btn)

	reset_btn = Button.new()
	reset_btn.text = "BESTENLISTE ZURÜCKSETZEN"
	reset_btn.custom_minimum_size = Vector2(260, 40)
	reset_btn.pressed.connect(func() -> void:
		if _rankings and _rankings.has_method("reset_all"):
			_rankings.reset_all()
		if _lb and _lb.has_method("reset_all"):
			_lb.reset_all()
		refresh()
	)
	btn_row.add_child(reset_btn)

	ArcadeNav.wire_row_focus([toggle_btn, reset_btn], true)

	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(680, 220)
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)

	list_box = VBoxContainer.new()
	list_box.name = "LbBox"
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(list_box)


func setup(
	p_rankings: RefCounted,
	p_columns: Dictionary,
	p_metric: String = "wins",
	p_tie_breaker: String = "",
	p_lb: RefCounted = null,
	p_allow_reset: bool = true,
	p_mode_configs: Dictionary = {}
) -> void:
	_rankings = p_rankings
	_columns = p_columns
	_metric = p_metric
	_tie_breaker = p_tie_breaker
	_lb = p_lb
	_mode_configs = p_mode_configs.duplicate(true)
	if toggle_btn:
		toggle_btn.visible = _rankings != null
	if reset_btn:
		reset_btn.visible = p_allow_reset
	refresh()


func refresh() -> void:
	if list_box == null:
		return
	if _rankings and _rankings.has_method("populate_view"):
		var mode_key := "eternal" if _eternal else "highscores"
		var cfg: Dictionary = _mode_configs.get(mode_key, {})
		var metric := str(cfg.get("metric", _metric))
		var columns: Dictionary = cfg.get("columns", _columns)
		var tie_breaker := str(cfg.get("tie_breaker", _tie_breaker))
		var options: Dictionary = cfg.get("options", {})
		_rankings.populate_view(list_box, metric, columns, _eternal, 10, tie_breaker, options)
	elif _lb and _lb.has_method("populate_view"):
		_lb.populate_view(list_box, "Pkt", 8)
