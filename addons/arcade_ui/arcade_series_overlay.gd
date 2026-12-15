class_name ArcadeSeriesOverlay
extends Control

## Einheitliches Zwischenrunden-/Standings-Overlay für Turniere, Cups und Grand-Prix-Serien.

const ArcadeTheme = preload("res://addons/arcade_ui/arcade_theme.gd")
const ArcadeNav = preload("res://addons/arcade_ui/arcade_nav.gd")
const ArcadeI18n = preload("res://addons/arcade_ui/arcade_i18n.gd")

signal next_round_pressed
signal lobby_pressed

var title_label: Label
var subtitle_label: Label
var standings_box: VBoxContainer
var next_btn: Button
var lobby_btn: Button
var _accent_color: Color = Color(1.0, 0.78, 0.2)


func _init() -> void:
	name = "ArcadeSeriesOverlay"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	theme = ArcadeTheme.build(_accent_color)
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.03, 0.07, 0.78)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	resized.connect(func() -> void:
		var vw := size.x if size.x > 0.0 else get_viewport_rect().size.x
		if vw > 0.0:
			card.custom_minimum_size.x = minf(520.0, maxf(290.0, vw - 24.0))
	)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 28)
	title_label.add_theme_color_override("font_color", _accent_color.lightened(0.1))
	vbox.add_child(title_label)

	subtitle_label = Label.new()
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.add_theme_font_size_override("font_size", 16)
	subtitle_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.94))
	vbox.add_child(subtitle_label)

	standings_box = VBoxContainer.new()
	standings_box.add_theme_constant_override("separation", 6)
	vbox.add_child(standings_box)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_row)

	next_btn = Button.new()
	next_btn.text = ArcadeI18n.t("SERIES_NEXT_ROUND")
	next_btn.custom_minimum_size = Vector2(220, 48)
	next_btn.pressed.connect(func() -> void:
		visible = false
		next_round_pressed.emit()
	)
	btn_row.add_child(next_btn)

	lobby_btn = Button.new()
	lobby_btn.text = ArcadeI18n.t("OVER_LOBBY")
	lobby_btn.custom_minimum_size = Vector2(200, 48)
	lobby_btn.pressed.connect(func() -> void:
		visible = false
		lobby_pressed.emit()
	)
	btn_row.add_child(lobby_btn)

	ArcadeNav.wire_row_focus([next_btn, lobby_btn], true)


func set_arcade_accent(accent: Color) -> void:
	_accent_color = accent
	theme = ArcadeTheme.build(accent)
	if title_label:
		title_label.add_theme_color_override("font_color", accent.lightened(0.1))


static func populate_standings(box: VBoxContainer, standings: Array[Dictionary], accent: Color) -> void:
	if box == null:
		return
	for ch in box.get_children():
		ch.queue_free()
	for i in range(standings.size()):
		var row_data: Dictionary = standings[i]
		var row := Label.new()
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_theme_font_size_override("font_size", 18)
		var medal := "🥇 " if i == 0 else ("🥈 " if i == 1 else ("🥉 " if i == 2 else "   "))
		var detail := str(row_data.get("detail", ""))
		row.text = "%s%d. %s — %d PKT%s" % [medal, i + 1, str(row_data.get("name", "")), int(row_data.get("score", 0)), ("  (%s)" % detail) if detail != "" else ""]
		if i == 0:
			row.add_theme_color_override("font_color", accent.lightened(0.15))
		box.add_child(row)


func open(round_num: int, standings: Array[Dictionary], subtitle: String = "") -> void:
	if title_label:
		title_label.text = ArcadeI18n.t("SERIES_ROUND_OVER_FMT") % round_num
	if subtitle_label:
		subtitle_label.text = subtitle
		subtitle_label.visible = subtitle != ""
	populate_standings(standings_box, standings, _accent_color)
	if next_btn:
		next_btn.text = ArcadeI18n.t("SERIES_NEXT_ROUND")
	if lobby_btn:
		lobby_btn.text = ArcadeI18n.t("OVER_LOBBY")
	visible = true
	for ch in get_children():
		if ch is CenterContainer and ch.get_child_count() > 0:
			ArcadeNav.pop_in(ch.get_child(0) as Control)
	if next_btn:
		next_btn.call_deferred("grab_focus")


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not ArcadeNav.is_primary_joypad_event(event):
		get_viewport().set_input_as_handled()
		return
	if ArcadeNav.is_back(event):
		get_viewport().set_input_as_handled()
		visible = false
		lobby_pressed.emit()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A and not event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()
		visible = false
		next_round_pressed.emit()
