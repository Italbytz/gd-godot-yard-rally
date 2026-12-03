extends SceneTree

const OffroadConfig = preload("res://scripts/offroad_config.gd")
const OffroadTruck = preload("res://scripts/offroad_truck.gd")
const StadiumTrack = preload("res://scripts/stadium_track.gd")
const TrackDefinition = preload("res://scripts/track_definition.gd")
const OffroadPickup = preload("res://scripts/pickup.gd")
const OffroadSpeedShop = preload("res://scripts/speed_shop.gd")
const GenerallyTrkLoader = preload("res://scripts/generally_trk_loader.gd")
const MainOffroadGame = preload("res://scenes/main.gd")

func _init() -> void:
	print("\n========================================================")
	print("  TEST SUITE: Super Off Road 3D Gameplay & Couch UI")
	print("========================================================\n")
	var ok := true
	ok = ok and _test_config()
	ok = ok and _test_track_definitions()
	ok = ok and _test_truck_kinematics()
	ok = ok and _test_nitro_boost()
	ok = ok and _test_ramp_jump()
	ok = ok and _test_surfaces()
	ok = ok and _test_pickups()
	ok = ok and _test_checkpoints()
	ok = ok and _test_speed_shop()
	ok = ok and _test_main_orchestration()
	ok = ok and _test_generally_trk_import()

	if ok:
		print("=== ALL SUPER OFF ROAD 3D TESTS PASSED! ===\n")
		quit(0)
	else:
		printerr("=== SOME TESTS FAILED! ===")
		quit(1)

func _test_config() -> bool:
	print("[1/10] OffroadConfig Parameters...")
	assert(OffroadConfig.TILE_SIZE == 10.0)
	assert(OffroadConfig.BASE_MAX_SPEED > 0.0)
	assert(OffroadConfig.TRUCK_MODEL_PATHS.size() == 4)
	print("  -> OK.")
	return true

func _test_track_definitions() -> bool:
	print("[2/10] TrackDefinition 14 Arenas (7 Offroad + 4 Super Sprint + 3 Badlands)...")
	assert(TrackDefinition.get_arena_count() >= 14)
	for i in range(14):
		var data := TrackDefinition.get_arena_data(i)
		assert(data.has("grid") and data["grid"].size() >= 5)
		assert(data.get("waypoints_grid", data.get("waypoints_world", [])).size() >= 8)
		assert(data.get("checkpoints_grid", data.get("checkpoints_world", [])).size() == 4)
		# Validate that every grid waypoint lies on a valid road cell
		if data.has("waypoints_grid") and not data.has("landmap_image"):
			var rows: Array = data["grid"]
			for wp: Vector2 in data["waypoints_grid"]:
				var gx := clampi(int(round(wp.x)), 0, rows[0].length() - 1)
				var gz := clampi(int(round(wp.y)), 0, rows.size() - 1)
				var ch: String = rows[gz][gx]
				assert(ch != ".")
		var track := StadiumTrack.new(i)
		root.add_child(track)
		track._ready()
		assert(track.spawn_positions.size() == 4)
		assert(track.ai_waypoints.size() >= 8)
		track.free()
	print("  -> OK.")
	return true

func _test_truck_kinematics() -> bool:
	print("[3/10] Truck 3D Kinematics & Drift...")
	var t := OffroadTruck.new(0, false)
	root.add_child(t)
	t._ready()
	assert(t is CharacterBody3D)
	assert(t.visual_pivot != null)
	assert(t.get_effective_max_speed() == OffroadConfig.BASE_MAX_SPEED)
	t.free()
	print("  -> OK.")
	return true

func _test_nitro_boost() -> bool:
	print("[4/10] Nitro Boost System...")
	var t := OffroadTruck.new(0, false)
	root.add_child(t)
	var before := t.nitros_remaining
	t.activate_nitro()
	assert(t.nitro_active)
	assert(t.nitros_remaining == before - 1)
	t.free()
	print("  -> OK.")
	return true

func _test_ramp_jump() -> bool:
	print("[5/10] Ramp Jump & Z-Elevation Landing...")
	var t := OffroadTruck.new(0, false)
	root.add_child(t)
	t.current_speed = OffroadConfig.BASE_MAX_SPEED
	t.launch_ramp()
	assert(t.z_velocity > 0.0)
	t.is_race_frozen = false
	for _i in range(15):
		t._physics_process(0.016)
	assert(t.z_height > 0.0)
	t.free()
	print("  -> OK.")
	return true

func _test_surfaces() -> bool:
	print("[6/10] Surfaces (Mud, Water, Oil) & Tire Marks...")
	var t := OffroadTruck.new(0, false)
	root.add_child(t)
	t.current_surface = OffroadConfig.SurfaceType.MUD
	assert(t.current_surface == OffroadConfig.SurfaceType.MUD)
	t.current_surface = OffroadConfig.SurfaceType.WATER
	assert(t.current_surface == OffroadConfig.SurfaceType.WATER)
	t.current_surface = OffroadConfig.SurfaceType.OIL
	assert(t.current_surface == OffroadConfig.SurfaceType.OIL)
	t.free()

	var tr := StadiumTrack.new(TrackDefinition.ArenaType.SERPENTINE)
	root.add_child(tr)
	tr._ready()
	assert(tr.get_node_or_null("TireMarkOverlay") != null)
	assert(tr.get_node_or_null("TireStack") != null)
	tr.stamp_tire_mark(Vector3(45.0, 0.0, 55.0), 1.5, 0.8, OffroadConfig.SurfaceType.DIRT)
	assert(tr._marks_dirty)
	tr.free()
	print("  -> OK.")
	return true

func _test_pickups() -> bool:
	print("[7/10] Dynamic 3D Pickups (Cash & Nitro)...")
	var t := OffroadTruck.new(0, false)
	root.add_child(t)
	var c0 := t.cash
	var n0 := t.nitros_remaining
	t.collect_pickup(OffroadPickup.PickupType.CASH)
	t.collect_pickup(OffroadPickup.PickupType.NITRO)
	assert(t.cash == c0 + 2500)
	assert(t.nitros_remaining == n0 + 1)
	t.free()
	print("  -> OK.")
	return true

func _test_checkpoints() -> bool:
	print("[8/10] Checkpoint Order & Lap Progression...")
	var t := OffroadTruck.new(0, false)
	root.add_child(t)
	assert(t.current_lap == 1)
	t.trigger_checkpoint(2) # out of order -> ignored
	assert(t.next_checkpoint == 0)
	for cp in range(4):
		t.trigger_checkpoint(cp)
	assert(t.current_lap == 2)
	t.free()
	print("  -> OK.")
	return true

func _test_speed_shop() -> bool:
	print("[9/10] Speed Shop Multi-Player & AI Auto-Buy...")
	var t1 := OffroadTruck.new(0, false)
	var t2 := OffroadTruck.new(1, false)
	var ai := OffroadTruck.new(2, true)
	root.add_child(t1)
	root.add_child(t2)
	root.add_child(ai)
	assert(t1.buy_upgrade("top_speed"))
	assert(t1.upgrades["top_speed"] == 2)
	ai.cash = 25000
	ai.auto_buy_ai_upgrades()
	assert(ai.cash < 25000)

	var shop := OffroadSpeedShop.new()
	root.add_child(shop)
	shop._ready()
	shop.setup_shop_for_players([t1, t2])
	assert(shop.target_truck == t1)
	shop._on_next_pressed()
	assert(shop.target_truck == t2)
	shop.free()
	t1.free()
	t2.free()
	ai.free()
	print("  -> OK.")
	return true

func _test_main_orchestration() -> bool:
	print("[10/10] Main Game 3D Orchestration & Couch UI...")
	var game := MainOffroadGame.new()
	root.add_child(game)
	game._ready()
	assert(game.trucks.size() == 4)
	assert(game.ui_shell != null)
	assert(game.ui_slot_cards.size() == 4)
	assert(game.current_phase == MainOffroadGame.GamePhase.LOBBY)
	assert(game.random_arena_order == true)
	game.ui_arena_picker.action_pressed.emit("order")
	assert(game.random_arena_order == false)
	assert(game._next_arena_idx() == 1)
	game.ui_arena_picker.action_pressed.emit("order")
	assert(game.random_arena_order == true)
	game.ui_arena_picker.set_filter("Super Sprint")
	assert(game.ui_arena_picker.get_filtered_arenas().size() >= 4)
	game.ui_arena_picker.set_filter("Offroad")
	assert(game.ui_arena_picker.get_filtered_arenas().size() == 7)
	game.ui_arena_picker.set_filter("Rally")
	assert(game.ui_arena_picker.get_filtered_arenas().size() >= 1)
	game.ui_arena_picker.set_filter("Badlands")
	assert(game.ui_arena_picker.get_filtered_arenas().size() == 3)
	game.ui_arena_picker.set_filter("ALLE")
	assert(game.ui_arena_picker.get_filtered_arenas()[0].get("preview") != null)
	game._cycle_time_trial()
	assert(game.time_trial_mode == true)
	assert(game._get_active_trucks().size() == 1)
	game._cycle_time_trial()
	assert(game.time_trial_mode == false)
	var gm := load("res://scripts/ghost_manager.gd")
	var test_samples := [[0.0, 10.0, 20.0, 0.0, 0.0, 0.0], [1.0, 20.0, 20.0, 0.5, 1.5, 0.1]]
	gm.save_best_lap("TEST_GHOST_ARENA", 12.345, test_samples)
	var loaded: Dictionary = gm.load_best_lap("TEST_GHOST_ARENA")
	assert(absf(float(loaded["best_time"]) - 12.345) < 0.01)
	var interp: Dictionary = gm.sample_at(loaded["samples"], 0.5)
	assert(absf(float(interp["x"]) - 15.0) < 0.01)
	DirAccess.remove_absolute(gm.get_ghost_path("TEST_GHOST_ARENA"))
	game._load_arena(TrackDefinition.ArenaType.SPRINT_SPEEDWAY)
	assert(game.track.default_surface == OffroadConfig.SurfaceType.ASPHALT)
	assert(game.trucks[0].current_surface == OffroadConfig.SurfaceType.ASPHALT)
	assert(game.trucks[0].weapons_enabled == false)
	game._load_arena(TrackDefinition.ArenaType.BADLANDS_CANYON)
	assert(game.track.default_surface == OffroadConfig.SurfaceType.WASTELAND)
	assert(game.trucks[0].weapons_enabled == true)
	assert(game.trucks[0].ammo_remaining == OffroadConfig.BADLANDS_STARTING_AMMO)
	assert(game.trucks[0].fire_weapon() == true)
	assert(game.trucks[0].ammo_remaining == OffroadConfig.BADLANDS_STARTING_AMMO - 1)
	game.trucks[1].apply_weapon_hit()
	assert(game.trucks[1].stun_timer > 0.0)
	game._start_series()
	assert(game.current_phase == MainOffroadGame.GamePhase.WARMUP)
	game.couch_lb = load("res://addons/arcade_ui/arcade_rankings.gd").new("test_offroad_%d" % Time.get_ticks_usec())
	var active: Array = game._get_active_trucks()
	for truck in active:
		game.series_points[truck.truck_id] = 0
	game.series_points[active[0].truck_id] = 10
	game._show_match_over()
	var entries: Array = game.couch_lb.get_entries("wins", false)
	var ranking_ok: bool = entries.size() == active.size() and entries[0]["name"] == active[0].player_name and entries[0]["stats"]["wins"] == 1 and entries[0]["stats"]["points"] == 10
	game.couch_lb.reset_all()
	game.free()
	if not ranking_ok:
		push_error("Offroad rankings must record the series winner and points.")
		return false
	print("  -> OK.")
	return true

func _test_generally_trk_import() -> bool:
	print("[11/11] GeneRally .trk Binary Parser & StadiumTrack Integration...")
	var buf := PackedByteArray()
	buf.append_array([0x20, 0x47, 0x52, 0x00, 0x00, 0x00, 0x00, 0x00])
	buf.append_array([100, 0, 0, 0, 0, 0, 1, 0])
	buf.append_array([64, 0, 0, 0])
	for _i in range(64):
		var packed := 1 | (4095 << 4)
		buf.append(packed & 0xFF)
		buf.append((packed >> 8) & 0xFF)
	buf.append_array([0, 0])
	# entity_count = 1 (id=1 tire stack at 512, 512)
	buf.append_array([1, 0, 1, 0, 0x00, 0x02, 0x00, 0x02, 0, 0])
	buf.append(0)
	buf.append(2)
	buf.append_array([0x00, 0x02, 0x80, 0x01, 0x00, 0x02, 0x80, 0x02])
	buf.append_array([0x00, 0x01, 0x80, 0x01, 0x00, 0x01, 0x80, 0x02])
	buf.append(0)
	buf.append_array([4, 0])
	buf.append_array([0x00, 0x03, 0x00, 0x03, 0x00, 0x03, 0x00, 0x01, 0x00, 0x01, 0x00, 0x01, 0x00, 0x01, 0x00, 0x03])

	var parsed := GenerallyTrkLoader.parse_trk_bytes(buf, "TEST GR TRACK")
	assert(not parsed.is_empty())
	assert(parsed["name"] == "TEST GR TRACK")
	assert(parsed["mode"] in ["rally", "sprint"])
	assert(parsed["checkpoints_world"].size() == 4)
	assert(parsed["waypoints_world"].size() >= 4)
	assert(parsed["tire_stacks"].size() == 1)

	TrackDefinition._custom_arenas = [parsed]
	var base_cnt := TrackDefinition.ArenaType.size()
	assert(TrackDefinition.get_arena_count() == base_cnt + 1)
	var tr := StadiumTrack.new(base_cnt)
	root.add_child(tr)
	tr._ready()
	assert(tr.get_node_or_null("GenerallyLandmap") != null)
	assert(tr.get_node_or_null("TireStack") != null)
	assert(tr.ai_waypoints.size() >= 4)
	tr.free()
	TrackDefinition._custom_arenas.clear()
	print("  -> OK.")
	return true
