class_name OffroadHUD
extends CanvasLayer

var hud_bar: ArcadeHudBar
var announcement: ArcadeAnnouncement
var _slot_names: Array[String] = ["P1", "P2", "P3", "IRON"]

func _ready() -> void:
	layer = 10

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	hud_bar = ArcadeHudBar.new()
	var colors: Array[Color] = []
	for c in OffroadConfig.TRUCK_COLORS:
		colors.append(c)
	hud_bar.setup_slots(_slot_names, colors, 4)
	hud_bar.set_arcade_accent(Color(1.0, 0.82, 0.2))
	hud_bar.set_center_text("LAP 1/3")
	root_ctrl.add_child(hud_bar)

	announcement = ArcadeAnnouncement.new()
	root_ctrl.add_child(announcement)

func show_banner(text: String, duration: float = 2.5, color: Color = Color(1.0, 0.9, 0.2)) -> void:
	if announcement:
		announcement.show_banner(text, "", color, duration)

func update_trucks_info(trucks: Array[OffroadTruck], max_laps: int = 3) -> void:
	var leader_lap := 1
	for i in range(trucks.size()):
		var t: OffroadTruck = trucks[i]
		if hud_bar and i < hud_bar._slots.size():
			var name_tag := "P%d" % (t.truck_id + 1)
			if t.is_ai and t.truck_id == 3:
				name_tag = "IRON"
			var res_count := t.ammo_remaining if t.weapons_enabled else t.nitros_remaining
			var res_tag := ("A:%d" % res_count) if t.weapons_enabled else ("N:%d" % res_count)
			var cp_dots := ""
			for c_i in range(4):
				cp_dots += "●" if c_i < t.next_checkpoint else "○"
			var name_lbl: Label = hud_bar._slots[i]["name"]
			name_lbl.text = "%s L%d %s · %s" % [name_tag, mini(t.current_lap, max_laps), cp_dots, res_tag]
			hud_bar.set_score(i, t.cash)
			hud_bar.set_meter(i, clampf(float(res_count) / 5.0, 0.0, 1.0), true)
		if t.current_lap > leader_lap:
			leader_lap = t.current_lap

	if hud_bar:
		hud_bar.set_center_text("LAP %d/%d" % [mini(leader_lap, max_laps), max_laps])
