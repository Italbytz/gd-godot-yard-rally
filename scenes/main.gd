class_name MainOffroadGame
extends Node3D

const OffroadConfig = preload("res://scripts/offroad_config.gd")
const OffroadTruck = preload("res://scripts/offroad_truck.gd")
const StadiumTrack = preload("res://scripts/stadium_track.gd")
const TrackDefinition = preload("res://scripts/track_definition.gd")
const OffroadHUD = preload("res://scripts/hud.gd")
const OffroadSpeedShop = preload("res://scripts/speed_shop.gd")
const OffroadSoundManager = preload("res://scripts/sound_manager.gd")

const ArcadeNav = preload("res://addons/arcade_ui/arcade_nav.gd")
const ArcadeArenaPicker = preload("res://addons/arcade_ui/arcade_arena_picker.gd")
const ArcadeTheme = preload("res://addons/arcade_ui/arcade_theme.gd")
const ArcadePauseOverlay = preload("res://addons/arcade_ui/arcade_pause_overlay.gd")
const ArcadeTouchOverlay = preload("res://addons/arcade_ui/arcade_touch_overlay.gd")
const ArcadePlayerCard = preload("res://addons/arcade_ui/arcade_player_card.gd")
const ArcadeMenuShell = preload("res://addons/arcade_ui/arcade_menu_shell.gd")
const ArcadeDefaults = preload("res://addons/arcade_ui/arcade_defaults.gd")
const ArcadeMatchOverOverlay = preload("res://addons/arcade_ui/arcade_match_over_overlay.gd")
const ArcadeRankings = preload("res://addons/arcade_ui/arcade_rankings.gd")
const ArcadeNameModal = preload("res://addons/arcade_ui/arcade_name_modal.gd")

enum GamePhase {
	LOBBY,
	WARMUP,
	RACING,
	SPEED_SHOP,
	MATCH_OVER
}

var current_phase: GamePhase = GamePhase.LOBBY
var warmup_timer: float = 0.0
var selected_arena_idx: int = 0
var arena_pool: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
var random_arena_order: bool = true
var _arena_rng := RandomNumberGenerator.new()
var grand_prix_races: int = 3 # 1 = Single Race, 3 = Mini GP, 6 = Full GP
var current_gp_race: int = 1
var total_laps: int = OffroadConfig.DEFAULT_TOTAL_LAPS
var bot_difficulty_idx: int = 0 # 0 = Normal (1.0), 1 = Hard (1.12), 2 = Easy (0.88)

var track: StadiumTrack
var hud: OffroadHUD
var speed_shop: OffroadSpeedShop
var sound_manager: OffroadSoundManager
var camera: Camera3D
var _base_cam_pos: Vector3 = Vector3.ZERO
var _cam_trauma: float = 0.0

var trucks: Array[OffroadTruck] = []
var series_points: Dictionary = {} # truck_id -> int
var finish_counter: int = 0

# Couch UI
var ui_canvas: CanvasLayer
var ui_shell: ArcadeMenuShell
var ui_slot_cards: Array[ArcadePlayerCard] = []
var ui_arena_picker: ArcadeArenaPicker
var ui_mode_btn: Button
var ui_laps_btn: Button
var ui_diff_btn: Button
var ui_leaderboard_btn: Button
var ui_leaderboard_label: Label
var ui_pause_overlay: ArcadePauseOverlay
var ui_match_over_overlay: ArcadeMatchOverOverlay
var ui_name_modal: ArcadeNameModal
var ui_touch_overlay: ArcadeTouchOverlay
var couch_lb: ArcadeRankings
var rankings_eternal := false

func _ready() -> void:
	TrackDefinition.reload_custom_tracks()
	_setup_environment()
	sound_manager = OffroadSoundManager.new()
	sound_manager.name = "SoundManager"
	add_child(sound_manager)

	hud = OffroadHUD.new()
	hud.name = "HUD"
	add_child(hud)

	_spawn_trucks()
	_arena_rng.randomize()
	_load_arena(selected_arena_idx)
	_setup_couch_ui()
	_enter_lobby()

func _setup_environment() -> void:
	var env_node = WorldEnvironment.new()
	var env_res = load("res://scenes/main-environment.tres") as Environment
	if env_res:
		env_node.environment = env_res
	add_child(env_node)

	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.shadow_enabled = true
	sun.light_energy = 1.1
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 42.0
	camera.far = 220.0
	camera.current = true
	add_child(camera)

func _spawn_trucks() -> void:
	var slot_defaults := ArcadeDefaults.detect_slot_modes(4)
	for i in range(4):
		var is_ai_init: bool = (i > 0)
		var truck = OffroadTruck.new(i, is_ai_init)
		truck.name = "Truck_%d" % i
		if i < slot_defaults.size():
			var cfg: Dictionary = slot_defaults[i]
			if cfg["kind"] == "gamepad":
				var dev: int = cfg["device"]
				truck.set_control_type((OffroadTruck.ControlType.GAMEPAD_0 + dev) as OffroadTruck.ControlType)
			elif cfg["kind"] == "keyboard":
				truck.set_control_type(OffroadTruck.ControlType.HUMAN_KB1 if i == 0 else OffroadTruck.ControlType.HUMAN_KB2)
			else:
				truck.set_control_type(OffroadTruck.ControlType.AI_BOT)
		truck.lap_completed.connect(_on_truck_lap_completed)
		truck.race_finished.connect(_on_truck_race_finished)
		truck.checkpoint_passed.connect(func(tr: OffroadTruck, _cp: int):
			if not tr.is_ai and sound_manager:
				sound_manager.play_tone(740.0, 0.06)
		)
		truck.checkpoint_missed.connect(func(tr: OffroadTruck, _cp: int):
			if not tr.is_ai:
				if sound_manager:
					sound_manager.play_tone(260.0, 0.14)
				if hud:
					hud.show_banner("P%d: CHECKPOINT VERPASST!" % (tr.truck_id + 1), 1.2, Color(1.0, 0.42, 0.25))
		)
		truck.bump_occurred.connect(_on_truck_bump)
		truck.pickup_collected_sfx.connect(func(_t): if sound_manager: sound_manager.play_tone(880.0, 0.10))
		truck.tire_mark_requested.connect(func(pos: Vector3, heading: float, intensity: float, surface: int):
			if track and is_instance_valid(track):
				track.stamp_tire_mark(pos, heading, intensity, surface)
		)
		add_child(truck)
		trucks.append(truck)
	for t in trucks:
		t.other_trucks = trucks

func _load_arena(arena_idx: int) -> void:
	selected_arena_idx = posmod(arena_idx, TrackDefinition.get_arena_count())
	if track and is_instance_valid(track):
		track.queue_free()
		remove_child(track)

	track = StadiumTrack.new(selected_arena_idx)
	track.name = "StadiumTrack"
	add_child(track)

	_base_cam_pos = track.get_camera_position()
	if camera:
		camera.look_at_from_position(_base_cam_pos, track.get_camera_focus(), Vector3.UP)

	for i in range(trucks.size()):
		var t = trucks[i]
		t.ai_waypoints = track.ai_waypoints
		t.pickup_container = track.pickup_container
		t.track_ref = track
		t.apply_arena_mode(track.arena_mode)
		if i < track.spawn_positions.size():
			t.global_position = track.spawn_positions[i]
		t.heading_angle = track.start_yaw
		t.ai_waypoint_index = 0
		t.base_surface = track.default_surface
		t.current_surface = track.default_surface
		t.weapons_enabled = (track.arena_mode == "badlands")
		t.ammo_remaining = OffroadConfig.BADLANDS_STARTING_AMMO if t.weapons_enabled else 0
		t.weapon_cooldown = 0.0
		t.stun_timer = 0.0

	_update_arena_ui()

func _setup_couch_ui() -> void:
	ui_canvas = CanvasLayer.new()
	ui_canvas.layer = 30
	add_child(ui_canvas)

	couch_lb = ArcadeRankings.new("super_offroad")

	ui_shell = ArcadeMenuShell.new("COUCH RALLY")
	if ui_shell.audio:
		ui_shell.audio.stop_lobby_music()
		ui_shell.audio.music_enabled = false
	ui_shell.auto_lobby_music = false
	ui_shell.apply_theme_preset(ArcadeTheme.Preset.CRIMSON)
	ui_canvas.add_child(ui_shell)
	ui_shell.start_requested.connect(_on_start_requested)
	ui_shell.music_volume_changed.connect(func(v: float): if sound_manager: sound_manager.set_music_volume(v))

	# --- PLAYERS PAGE ---
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 12)
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ui_shell.players_box.add_child(p_row)

	for i in range(4):
		var card := ArcadePlayerCard.new(i, OffroadConfig.TRUCK_COLORS[i], false)
		card.set_player_name(trucks[i].player_name)
		_sync_card_from_truck(card, trucks[i])
		var idx := i
		card.control_cycled.connect(func(_s): _cycle_slot_control(idx))
		card.name_clicked.connect(func(_s): _open_name_modal(idx))
		p_row.add_child(card)
		ui_slot_cards.append(card)
	ui_shell.wire_players_cards(ui_slot_cards)

	# --- ARENA PAGE ---
	var arena_box := ui_shell.arena_box

	ui_arena_picker = ArcadeArenaPicker.new()
	ui_arena_picker.min_enabled = 0
	var arena_items: Array[Dictionary] = []
	for i in range(TrackDefinition.get_arena_count()):
		var d: Dictionary = TrackDefinition.get_arena_data(i)
		var mode_str := str(d.get("mode", "offroad"))
		var mode_tag := "Super Sprint" if mode_str == "sprint" else ("Badlands" if mode_str == "badlands" else ("Rally" if mode_str == "rally" else "Offroad"))
		var tags: Array[String] = [mode_tag]
		var g_str := "\n".join(d.get("grid", []))
		if "R" in g_str or "r" in g_str:
			tags.append("Sprünge")
		if not (d.get("mud_cells", []) as Array).is_empty():
			tags.append("Schlamm")
		if tags.size() == 1:
			tags.append("Klassik")
		arena_items.append({
			"id": str(i),
			"title": str(d.get("name", "ARENA %d" % (i + 1))),
			"subtitle": str(d.get("desc", "")),
			"tags": tags,
			"enabled": arena_pool.has(i),
		})
	ui_arena_picker.set_arenas(arena_items)
	ui_arena_picker.set_extra_actions([
		{"id": "order", "label": "REIHENFOLGE: ZUFÄLLIG" if random_arena_order else "REIHENFOLGE: DER REIHE NACH"},
	])
	ui_arena_picker.action_pressed.connect(func(action_id: String) -> void:
		if action_id == "order":
			random_arena_order = not random_arena_order
			ui_arena_picker.update_extra_action_label("order", "REIHENFOLGE: ZUFÄLLIG" if random_arena_order else "REIHENFOLGE: DER REIHE NACH")
			_update_menu_summary()
	)
	ui_arena_picker.arena_focused.connect(func(aid: String) -> void:
		_load_arena(int(aid))
	)
	ui_arena_picker.pool_changed.connect(func(ids: Array[String]) -> void:
		arena_pool.clear()
		for s in ids:
			arena_pool.append(int(s))
		if not arena_pool.is_empty() and not arena_pool.has(selected_arena_idx):
			_load_arena(arena_pool[0])
		else:
			_update_menu_summary()
	)
	arena_box.add_child(ui_arena_picker)
	ui_shell.wire_arena_picker(ui_arena_picker, ArcadeMenuShell.Page.ARENA)

	# --- MATCH PAGE ---
	var match_box := ui_shell.match_box

	ui_mode_btn = Button.new()
	ui_mode_btn.custom_minimum_size = Vector2(420, 44)
	ui_mode_btn.pressed.connect(_cycle_gp_mode)
	match_box.add_child(ui_mode_btn)

	ui_laps_btn = Button.new()
	ui_laps_btn.custom_minimum_size = Vector2(420, 44)
	ui_laps_btn.pressed.connect(_cycle_laps)
	match_box.add_child(ui_laps_btn)

	ui_diff_btn = Button.new()
	ui_diff_btn.custom_minimum_size = Vector2(420, 44)
	ui_diff_btn.pressed.connect(_cycle_difficulty)
	match_box.add_child(ui_diff_btn)
	ui_shell.wire_subpage_focus(ArcadeMenuShell.Page.MATCH, [ui_mode_btn, ui_laps_btn, ui_diff_btn])

	# --- EXTRA PAGE (LEADERBOARD) ---
	var extra_box := ui_shell.extra_box

	var lb_row := HBoxContainer.new()
	lb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lb_row.add_theme_constant_override("separation", 12)
	extra_box.add_child(lb_row)

	ui_leaderboard_btn = Button.new()
	ui_leaderboard_btn.text = "ANSICHT: HIGHSCORES"
	ui_leaderboard_btn.custom_minimum_size = Vector2(220, 40)
	ui_leaderboard_btn.pressed.connect(func():
		rankings_eternal = not rankings_eternal
		_refresh_leaderboard_text()
	)
	lb_row.add_child(ui_leaderboard_btn)

	var lb_reset := Button.new()
	lb_reset.text = "RESET STATS"
	lb_reset.custom_minimum_size = Vector2(180, 40)
	lb_reset.pressed.connect(func():
		couch_lb.reset_all()
		_refresh_leaderboard_text()
	)
	lb_row.add_child(lb_reset)

	ui_leaderboard_label = Label.new()
	ui_leaderboard_label.custom_minimum_size = Vector2(560, 180)
	ui_leaderboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	extra_box.add_child(ui_leaderboard_label)
	ArcadeNav.wire_row_focus([ui_leaderboard_btn, lb_reset], true)
	ui_shell.wire_subpage_focus(ArcadeMenuShell.Page.EXTRA, [ui_leaderboard_btn])

	# --- OVERLAYS ---
	ui_pause_overlay = ArcadePauseOverlay.new()
	ui_canvas.add_child(ui_pause_overlay)
	ui_pause_overlay.resumed.connect(func(): get_tree().paused = false)
	ui_pause_overlay.restarted.connect(func():
		get_tree().paused = false
		_start_series()
	)
	ui_pause_overlay.returned_to_lobby.connect(func():
		get_tree().paused = false
		_enter_lobby()
	)
	ui_pause_overlay.music_volume_changed.connect(func(v: float): if sound_manager: sound_manager.set_music_volume(v))
	ui_pause_overlay.music_toggled.connect(func(m: bool): if sound_manager: sound_manager.set_music_muted(m))

	ui_match_over_overlay = ArcadeMatchOverOverlay.new()
	ui_canvas.add_child(ui_match_over_overlay)
	ui_match_over_overlay.rematch_pressed.connect(_start_series)
	ui_match_over_overlay.lobby_pressed.connect(_enter_lobby)

	ui_name_modal = ArcadeNameModal.new()
	ui_canvas.add_child(ui_name_modal)
	ui_name_modal.name_confirmed.connect(func(s_idx: int, new_name: String):
		if s_idx >= 0 and s_idx < trucks.size():
			trucks[s_idx].player_name = new_name
			trucks[s_idx].truck_name = new_name
			ui_slot_cards[s_idx].set_player_name(new_name)
			_update_menu_summary()
	)

	ui_touch_overlay = ArcadeTouchOverlay.new()
	ui_canvas.add_child(ui_touch_overlay)
	ui_touch_overlay.set_gameplay_active(false)

	_update_arena_ui()
	_update_match_ui()
	_refresh_leaderboard_text()
	_update_menu_summary()

func _sync_card_from_truck(card: ArcadePlayerCard, t: OffroadTruck) -> void:
	match t.control_type:
		OffroadTruck.ControlType.HUMAN_KB1:
			card.ctrl_btn.text = "HUMAN (WASD + Space)"
		OffroadTruck.ControlType.HUMAN_KB2:
			card.ctrl_btn.text = "HUMAN (Arrows + Enter)"
		OffroadTruck.ControlType.GAMEPAD_0, OffroadTruck.ControlType.GAMEPAD_1, OffroadTruck.ControlType.GAMEPAD_2, OffroadTruck.ControlType.GAMEPAD_3:
			var pad := int(t.control_type) - int(OffroadTruck.ControlType.GAMEPAD_0) + 1
			card.ctrl_btn.text = "GAMEPAD %d" % pad
		OffroadTruck.ControlType.AI_BOT:
			card.ctrl_btn.text = "AI BOT"
		OffroadTruck.ControlType.OFF:
			card.ctrl_btn.text = "OFF (INACTIVE)"

func _cycle_slot_control(slot_idx: int) -> void:
	var t := trucks[slot_idx]
	var order := [
		OffroadTruck.ControlType.HUMAN_KB1,
		OffroadTruck.ControlType.HUMAN_KB2,
		OffroadTruck.ControlType.GAMEPAD_0,
		OffroadTruck.ControlType.GAMEPAD_1,
		OffroadTruck.ControlType.AI_BOT,
		OffroadTruck.ControlType.OFF
	]
	var cur_i := order.find(t.control_type)
	var next_t: OffroadTruck.ControlType = order[(cur_i + 1) % order.size()]
	t.set_control_type(next_t)
	_sync_card_from_truck(ui_slot_cards[slot_idx], t)
	_update_menu_summary()

func _open_name_modal(slot_idx: int) -> void:
	var t := trucks[slot_idx]
	ui_name_modal.open(slot_idx, t.player_name)

func _cycle_gp_mode() -> void:
	match grand_prix_races:
		1: grand_prix_races = 3
		3: grand_prix_races = 6
		_: grand_prix_races = 1
	_update_match_ui()
	_update_menu_summary()

func _cycle_laps() -> void:
	total_laps = 5 if total_laps == 3 else 3
	_update_match_ui()
	_update_menu_summary()

func _cycle_difficulty() -> void:
	bot_difficulty_idx = (bot_difficulty_idx + 1) % 3
	var mults := [1.0, 1.12, 0.88]
	for t in trucks:
		t.bot_difficulty = mults[bot_difficulty_idx]
	_update_match_ui()
	_update_menu_summary()

func _update_arena_ui() -> void:
	_update_menu_summary()

func _update_match_ui() -> void:
	if ui_mode_btn:
		var mtext := "SINGLE RACE" if grand_prix_races == 1 else "GRAND PRIX (%d RACES)" % grand_prix_races
		ui_mode_btn.text = "MODE: %s" % mtext
	if ui_laps_btn:
		ui_laps_btn.text = "LAPS PER RACE: %d" % total_laps
	if ui_diff_btn:
		var dnames := ["NORMAL", "HARD", "EASY"]
		ui_diff_btn.text = "AI DIFFICULTY: %s" % dnames[bot_difficulty_idx]

func _update_menu_summary() -> void:
	if not ui_shell:
		return
	var active_count := 0
	for t in trucks:
		if t.control_type != OffroadTruck.ControlType.OFF:
			active_count += 1
	var mode_str := "1 Race" if grand_prix_races == 1 else "%d-Race GP" % grand_prix_races
	var aname := track.arena_name if track else "Oval"
	ui_shell.set_summary("%d Drivers | %s | %d Laps | %s" % [active_count, mode_str, total_laps, aname])

func _refresh_leaderboard_text() -> void:
	if ui_shell and couch_lb:
		ui_leaderboard_btn.text = "ANSICHT: EWIG" if rankings_eternal else "ANSICHT: HIGHSCORES"
		var lb_box := ui_shell.extra_box.find_child("LbBox", true, false) as VBoxContainer
		if lb_box == null:
			var lb_scroll := ScrollContainer.new()
			lb_scroll.custom_minimum_size = Vector2(680, 220)
			lb_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			lb_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			ui_shell.extra_box.add_child(lb_scroll)
			lb_box = VBoxContainer.new()
			lb_box.name = "LbBox"
			lb_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb_box.add_theme_constant_override("separation", 6)
			lb_scroll.add_child(lb_box)
		if ui_leaderboard_label:
			ui_leaderboard_label.visible = false
		couch_lb.populate_view(lb_box, "wins", {"wins": "SIEGE", "points": "PUNKTE", "races": "RENNEN"}, rankings_eternal, -1, "points")

func _enter_lobby() -> void:
	current_phase = GamePhase.LOBBY
	if speed_shop and is_instance_valid(speed_shop):
		speed_shop.queue_free()
	if sound_manager:
		sound_manager.play_music("shop")
		speed_shop = null
	if ui_match_over_overlay:
		ui_match_over_overlay.visible = false
	if ui_shell:
		ui_shell.visible = true
		ui_shell.show_page(ArcadeMenuShell.Page.MAIN)
	if ui_touch_overlay:
		ui_touch_overlay.set_gameplay_active(false)
	for t in trucks:
		t.is_race_frozen = true
	if sound_manager:
		sound_manager.update_engine_and_skid(0.0, false, false)
		sound_manager.play_music("lobby")

func _on_start_requested() -> void:
	var active := _get_active_trucks()
	if active.size() < 2:
		return
	_start_series()

func _get_active_trucks() -> Array[OffroadTruck]:
	var res: Array[OffroadTruck] = []
	for t in trucks:
		if t.control_type != OffroadTruck.ControlType.OFF:
			res.append(t)
	return res

func _start_series() -> void:
	current_gp_race = 1
	series_points.clear()
	for t in trucks:
		series_points[t.truck_id] = 0
		t.cash = 15000
		t.nitros_remaining = OffroadConfig.STARTING_NITROS
		t.upgrades = {"shocks": 1, "tires": 1, "accel": 1, "top_speed": 1}

	if ui_shell:
		if ui_shell.audio:
			ui_shell.audio.stop_lobby_music()
		ui_shell.visible = false
	if ui_match_over_overlay:
		ui_match_over_overlay.visible = false
	_start_race()

func _start_race() -> void:
	finish_counter = 0
	current_phase = GamePhase.WARMUP
	warmup_timer = OffroadConfig.WARMUP_DURATION_SECONDS

	for i in range(trucks.size()):
		var t = trucks[i]
		if i < track.spawn_positions.size():
			t.global_position = track.spawn_positions[i]
		t.heading_angle = track.start_yaw
		t.current_speed = 0.0
		t.drift_velocity = Vector2.ZERO
		t.z_height = 0.0
		t.z_velocity = 0.0
		t.current_lap = 1
		t.next_checkpoint = 0
		t.has_finished = false
		t.finish_rank = 0
		t.ai_waypoint_index = 0
		t.is_race_frozen = true

	if ui_touch_overlay:
		ui_touch_overlay.set_gameplay_active(true)
	if hud:
		hud.show_banner("RACE %d/%d — %s" % [current_gp_race, grand_prix_races, track.arena_name], 1.8, Color(1.0, 0.9, 0.25))
	if sound_manager:
		sound_manager.play_music("race")

func _process(delta: float) -> void:
	if _cam_trauma > 0.0 and camera:
		_cam_trauma = maxf(0.0, _cam_trauma - delta * 2.2)
		var shake := _cam_trauma * _cam_trauma * 0.65
		camera.position = _base_cam_pos + Vector3(randf_range(-shake, shake), randf_range(-shake, shake), 0.0)
	elif camera and _base_cam_pos != Vector3.ZERO:
		camera.position = _base_cam_pos

	if current_phase == GamePhase.WARMUP:
		warmup_timer -= delta
		if warmup_timer <= 0.0:
			current_phase = GamePhase.RACING
			for t in trucks:
				t.is_race_frozen = false
			if hud:
				hud.show_banner("🏁 GO! 🏁", 1.2, Color(0.2, 0.95, 0.35))
			if sound_manager:
				sound_manager.play_tone(660.0, 0.18)

	if hud and trucks.size() > 0:
		hud.update_trucks_info(trucks, total_laps)

	if sound_manager:
		var racing := (current_phase == GamePhase.RACING)
		var max_ratio := 0.0
		var max_skid := 0.0
		for t in trucks:
			if t.control_type != OffroadTruck.ControlType.OFF:
				max_ratio = maxf(max_ratio, absf(t.current_speed) / OffroadConfig.BASE_MAX_SPEED)
				max_skid = maxf(max_skid, t.lateral_slip_ratio)
		sound_manager.update_engine_and_skid(max_ratio, max_skid, racing)

func _unhandled_input(event: InputEvent) -> void:
	if (current_phase == GamePhase.RACING or current_phase == GamePhase.WARMUP) and event.is_action_pressed("ui_cancel"):
		get_tree().paused = true
		if ui_pause_overlay:
			ui_pause_overlay.open()

func _on_truck_bump(force: float, _pos: Vector3) -> void:
	_cam_trauma = minf(1.0, _cam_trauma + clampf(force / 35.0, 0.1, 0.45))
	if sound_manager:
		sound_manager.play_impact(force)

func _on_truck_lap_completed(truck: OffroadTruck, lap: int) -> void:
	if lap == total_laps and not truck.is_ai and hud:
		hud.show_banner("🏳 FINAL LAP! 🏳", 1.8, Color.WHITE)

func _on_truck_race_finished(truck: OffroadTruck, _rank: int) -> void:
	finish_counter += 1
	truck.finish_rank = finish_counter

	var prize := 0
	var pts := 0
	match finish_counter:
		1:
			prize = 20000
			pts = 5
		2:
			prize = 10000
			pts = 3
		3:
			prize = 5000
			pts = 2
		_:
			prize = 1000
			pts = 1
	truck.cash += prize
	series_points[truck.truck_id] = series_points.get(truck.truck_id, 0) + pts

	if finish_counter == 1 and hud:
		hud.show_banner("🏆 1ST: %s! (+$%d)" % [truck.player_name, prize], 2.5, truck.truck_color)

	var active := _get_active_trucks()
	var all_humans_done := true
	for t in active:
		if not t.is_ai and not t.has_finished:
			all_humans_done = false
			break

	if all_humans_done or finish_counter >= active.size():
		if current_phase == GamePhase.RACING:
			_finish_current_race()

func _finish_current_race() -> void:
	if current_phase == GamePhase.SPEED_SHOP or current_phase == GamePhase.MATCH_OVER:
		return
	for t in trucks:
		t.is_race_frozen = true
	if sound_manager:
		sound_manager.update_engine_and_skid(0.0, false, false)

	if current_gp_race >= grand_prix_races:
		_show_match_over()
	else:
		_open_speed_shop()

func _open_speed_shop() -> void:
	current_phase = GamePhase.SPEED_SHOP
	for t in _get_active_trucks():
		if t.is_ai:
			t.auto_buy_ai_upgrades()

	var human_trucks: Array[OffroadTruck] = []
	for t in _get_active_trucks():
		if not t.is_ai:
			human_trucks.append(t)

	if human_trucks.is_empty():
		_on_next_race_from_shop()
		return

	if speed_shop and is_instance_valid(speed_shop):
		speed_shop.queue_free()
	if sound_manager:
		sound_manager.play_music("shop")
	speed_shop = OffroadSpeedShop.new()
	speed_shop.name = "SpeedShop"
	add_child(speed_shop)
	speed_shop.setup_shop_for_players(human_trucks)
	speed_shop.next_race_requested.connect(_on_next_race_from_shop)

func _next_arena_idx() -> int:
	if arena_pool.is_empty():
		return selected_arena_idx + 1
	if arena_pool.size() == 1:
		return arena_pool[0]
	if random_arena_order:
		var candidates := arena_pool.filter(func(a: int) -> bool: return a != selected_arena_idx)
		if candidates.is_empty():
			candidates = arena_pool
		return candidates[_arena_rng.randi_range(0, candidates.size() - 1)]
	var pos := arena_pool.find(selected_arena_idx)
	return arena_pool[(pos + 1) % arena_pool.size()]


func _on_next_race_from_shop() -> void:
	if speed_shop and is_instance_valid(speed_shop):
		speed_shop.queue_free()
		speed_shop = null
	current_gp_race += 1
	_load_arena(_next_arena_idx())
	_start_race()

func _show_match_over() -> void:
	current_phase = GamePhase.MATCH_OVER
	if ui_touch_overlay:
		ui_touch_overlay.set_gameplay_active(false)

	var active := _get_active_trucks()
	active.sort_custom(func(a, b):
		var pa: int = series_points.get(a.truck_id, 0)
		var pb: int = series_points.get(b.truck_id, 0)
		if pa != pb:
			return pa > pb
		return a.cash > b.cash
	)

	var winner: OffroadTruck = active[0] if not active.is_empty() else trucks[0]
	if couch_lb:
		for t in active:
			couch_lb.record_result(t.player_name, {"wins": int(t == winner), "points": int(series_points.get(t.truck_id, 0)), "races": current_gp_race})
		_refresh_leaderboard_text()

	var lines: Array[String] = []
	for idx_s in range(active.size()):
		var t: OffroadTruck = active[idx_s]
		lines.append("%d. %s — %d Pts ($%d)" % [idx_s + 1, t.player_name, series_points.get(t.truck_id, 0), t.cash])

	if ui_match_over_overlay:
		ui_match_over_overlay.open("🏆 %s WINS! 🏆" % winner.player_name, "\n".join(lines))
