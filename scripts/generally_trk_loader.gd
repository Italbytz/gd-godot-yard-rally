class_name GenerallyTrkLoader
extends RefCounted

## GeneRally .trk binary parser and Clanbomber-style user://tracks loader.
## Scans user://tracks and optional external directories for .trk files.

const OffroadConfig = preload("res://scripts/offroad_config.gd")

const USER_TRACK_DIR := "user://tracks"
const SETTINGS_PATH := "user://offroad_settings.cfg"
const ARENA_WIDTH_M := 120.0
const ARENA_HEIGHT_M := 70.0
const LANDMAP_SIZE := 512

# GeneRally 16-color landmap palette -> [Color, SurfaceType]
const GR_PALETTE: Array = [
	[Color(0.34, 0.35, 0.37), OffroadConfig.SurfaceType.ASPHALT],   # 0: Light Tarmac
	[Color(0.24, 0.25, 0.27), OffroadConfig.SurfaceType.ASPHALT],   # 1: Tarmac
	[Color(0.28, 0.50, 0.20), OffroadConfig.SurfaceType.DIRT],      # 2: Grass
	[Color(0.66, 0.56, 0.42), OffroadConfig.SurfaceType.DIRT],      # 3: Gravel / Dirt
	[Color(0.76, 0.68, 0.42), OffroadConfig.SurfaceType.DIRT],      # 4: Sand
	[Color(0.45, 0.37, 0.31), OffroadConfig.SurfaceType.MUD],       # 5: Mud
	[Color(0.32, 0.24, 0.18), OffroadConfig.SurfaceType.MUD],       # 6: Dark Mud / Ruts
	[Color(0.88, 0.92, 0.96), OffroadConfig.SurfaceType.SNOW],      # 7: Snow
	[Color(0.88, 0.88, 0.88), OffroadConfig.SurfaceType.ASPHALT],   # 8: White line/curb
	[Color(0.82, 0.18, 0.16), OffroadConfig.SurfaceType.ASPHALT],   # 9: Red curb
	[Color(0.90, 0.78, 0.18), OffroadConfig.SurfaceType.ASPHALT],   # 10: Yellow line
	[Color(0.16, 0.17, 0.19), OffroadConfig.SurfaceType.ASPHALT],   # 11: Dark tarmac
	[Color(0.68, 0.86, 0.96), OffroadConfig.SurfaceType.ICE],       # 12: Ice
	[Color(0.18, 0.36, 0.15), OffroadConfig.SurfaceType.DIRT],      # 13: Dark grass
	[Color(0.06, 0.05, 0.08), OffroadConfig.SurfaceType.OIL],       # 14: Oil
	[Color(0.18, 0.52, 0.82), OffroadConfig.SurfaceType.WATER],     # 15: Water
]

static func ensure_user_track_dir() -> void:
	if not DirAccess.dir_exists_absolute(USER_TRACK_DIR):
		DirAccess.make_dir_recursive_absolute(USER_TRACK_DIR)

static func load_external_track_dir_setting() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return ""
	return str(cfg.get_value("tracks", "external_track_dir", ""))

static func save_external_track_dir_setting(path: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("tracks", "external_track_dir", path.strip_edges())
	cfg.save(SETTINGS_PATH)

static func expand_path(path: String) -> String:
	var value := path.strip_edges()
	var home := OS.get_environment("HOME") if OS.has_environment("HOME") else OS.get_environment("USERPROFILE")
	if not home.is_empty():
		if value == "~":
			return home
		if value.begins_with("~/") or value.begins_with("~\\"):
			return home.path_join(value.substr(2))
	return value

static func load_from_dirs(extra_dirs: Array[String] = []) -> Array[Dictionary]:
	ensure_user_track_dir()
	var dirs: Array[String] = [USER_TRACK_DIR]
	var ext := expand_path(load_external_track_dir_setting())
	if not ext.is_empty():
		dirs.append(ext)
	for d in extra_dirs:
		var exp := expand_path(d)
		if not exp.is_empty() and not dirs.has(exp):
			dirs.append(exp)

	var results: Array[Dictionary] = []
	var seen_paths: Dictionary = {}
	for dir_path in dirs:
		_scan_dir_recursive(dir_path, seen_paths, results)
	return results

static func _scan_dir_recursive(dir_path: String, seen_paths: Dictionary, results: Array[Dictionary]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		if fname.begins_with("."):
			fname = da.get_next()
			continue
		var full_path := dir_path.path_join(fname)
		if da.current_is_dir():
			_scan_dir_recursive(full_path, seen_paths, results)
		elif fname.to_lower().ends_with(".trk"):
			if not seen_paths.has(full_path):
				seen_paths[full_path] = true
				var parsed := parse_trk_file(full_path)
				if not parsed.is_empty():
					results.append(parsed)
		fname = da.get_next()
	da.list_dir_end()

static func parse_trk_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var bytes := f.get_buffer(f.get_length())
	var base_name := path.get_file().get_basename().replace("_", " ").to_upper()
	var data := parse_trk_bytes(bytes, base_name)
	if not data.is_empty():
		data["source_path"] = path
	return data

static func parse_trk_bytes(bytes: PackedByteArray, track_name: String = "GENERALLY TRACK") -> Dictionary:
	if bytes.size() < 24:
		return {}
	# Magic header: GR 1.x uses [ver, sub, 'G', 'R'] (e.g. 0x20 0x01 'G' 'R'), or " GR"
	var is_gr := (bytes[2] == 0x47 and bytes[3] == 0x52) or (bytes[0] == 0x20 and bytes[1] == 0x47 and bytes[2] == 0x52)
	if not is_gr:
		return {}

	var pos := 8 # 4 bytes header + 4 bytes unknown0
	var world_size := maxi(25, int(bytes[pos]))
	pos += 1
	var water_level := int(bytes[pos])
	pos += 1
	pos += 6 # view_angle(2) + rotation(2) + zoom(1) + sf_line(1)

	# Texture lines (RLE-encoded 512x512 landmap)
	if pos + 4 > bytes.size():
		return {}
	var tex_line_count := _u32(bytes, pos)
	pos += 4
	if pos + tex_line_count * 2 > bytes.size():
		return {}

	var landmap := Image.create(LANDMAP_SIZE, LANDMAP_SIZE, false, Image.FORMAT_RGBA8)
	var cost_grid: Array[int] = []
	cost_grid.resize(64 * 64)
	cost_grid.fill(40)
	var surf_grid_w := 11
	var surf_grid_h := 7
	var mud_votes: Array[int] = []
	var water_votes: Array[int] = []
	var oil_votes: Array[int] = []
	var grass_votes: Array[int] = []
	var snow_votes: Array[int] = []
	var ice_votes: Array[int] = []
	mud_votes.resize(surf_grid_w * surf_grid_h)
	water_votes.resize(surf_grid_w * surf_grid_h)
	oil_votes.resize(surf_grid_w * surf_grid_h)
	grass_votes.resize(surf_grid_w * surf_grid_h)
	snow_votes.resize(surf_grid_w * surf_grid_h)
	ice_votes.resize(surf_grid_w * surf_grid_h)
	var surface_map := PackedByteArray()
	surface_map.resize(128 * 128)
	surface_map.fill(OffroadConfig.SurfaceType.DIRT)

	var pixel_idx := 0
	var total_pixels := LANDMAP_SIZE * LANDMAP_SIZE
	var tarmac_px := 0
	var gravel_mud_px := 0
	var sand_px := 0
	var snow_ice_px := 0
	for _i in range(tex_line_count):
		var packed := _u16(bytes, pos)
		pos += 2
		var col_idx := packed & 0x0F
		var run_len := (packed >> 4) & 0x0FFF
		if run_len <= 0:
			run_len = 1
		var entry: Array = GR_PALETTE[col_idx % GR_PALETTE.size()]
		var col: Color = entry[0]
		var stype: int = entry[1]
		var is_road_col := col_idx in [0, 1, 3, 4, 5, 6, 8, 9, 10, 11, 12]
		var actual_run := mini(run_len, maxi(0, total_pixels - pixel_idx))
		if col_idx in [0, 1, 8, 9, 10, 11]:
			tarmac_px += actual_run
		elif col_idx in [3, 5, 6]:
			gravel_mud_px += actual_run
		elif col_idx == 4:
			sand_px += actual_run
		elif col_idx in [7, 12]:
			snow_ice_px += actual_run
		for _r in range(run_len):
			if pixel_idx >= total_pixels:
				break
			var px := pixel_idx % LANDMAP_SIZE
			var py_raw := pixel_idx / LANDMAP_SIZE
			var py := (LANDMAP_SIZE - 1) - py_raw
			landmap.set_pixel(px, py, col)
			var sx := mini(127, (px * 128) / LANDMAP_SIZE)
			var sy := mini(127, (py * 128) / LANDMAP_SIZE)
			var surf_byte := OffroadConfig.SurfaceType.GRASS if (col_idx in [2, 13]) else stype
			surface_map[sy * 128 + sx] = surf_byte
			var cx := mini(63, (px * 64) / LANDMAP_SIZE)
			var cy := mini(63, (py * 64) / LANDMAP_SIZE)
			if is_road_col:
				cost_grid[cy * 64 + cx] = 1
			elif stype == OffroadConfig.SurfaceType.WATER:
				cost_grid[cy * 64 + cx] = 4000
			var gx := mini(surf_grid_w - 1, (px * surf_grid_w) / LANDMAP_SIZE)
			var gz := mini(surf_grid_h - 1, (py * surf_grid_h) / LANDMAP_SIZE)
			var cell_i := gz * surf_grid_w + gx
			if stype == OffroadConfig.SurfaceType.MUD:
				mud_votes[cell_i] += 1
			elif stype == OffroadConfig.SurfaceType.WATER:
				water_votes[cell_i] += 1
			elif stype == OffroadConfig.SurfaceType.OIL:
				oil_votes[cell_i] += 1
			elif stype == OffroadConfig.SurfaceType.SNOW:
				snow_votes[cell_i] += 1
			elif stype == OffroadConfig.SurfaceType.ICE:
				ice_votes[cell_i] += 1
			elif col_idx in [2, 13]:
				grass_votes[cell_i] += 1
			pixel_idx += 1

	# Heightmap (64x64): render water where height < water_level + hillshading + store 3D heights
	var deep_water_points: Array = []
	var heightmap_m := PackedFloat32Array()
	var water_y := -99.0
	if pos + 2 > bytes.size():
		return {}
	var hm_size := _u16(bytes, pos)
	pos += 2
	if pos + hm_size > bytes.size():
		return {}
	if hm_size == 4096:
		heightmap_m.resize(4096)
		var base_h := 128.0
		var h_scale := 0.062
		water_y = clampf((float(water_level) - base_h) * h_scale, -2.5, 8.0) if water_level > 0 else -99.0
		for hy in range(64):
			var cy := 63 - hy
			for hx in range(64):
				var h_raw := float(bytes[pos + hy * 64 + hx])
				var y_m := clampf((h_raw - base_h) * h_scale, -2.5, 8.0)
				if water_level > 0 and h_raw < float(water_level):
					y_m = water_y
				heightmap_m[cy * 64 + hx] = y_m

		var water_col := Color(0.24, 0.58, 0.86)
		var wl_f := float(water_level)
		for py in range(LANDMAP_SIZE):
			var fy := clampf(63.0 - (float(py) / float(LANDMAP_SIZE - 1)) * 63.0, 0.0, 63.0)
			var y0 := int(floor(fy))
			var y1 := mini(63, y0 + 1)
			var ty := fy - float(y0)
			var gz := mini(surf_grid_h - 1, (py * surf_grid_h) / LANDMAP_SIZE)
			for px in range(LANDMAP_SIZE):
				var fx := clampf((float(px) / float(LANDMAP_SIZE - 1)) * 63.0, 0.0, 63.0)
				var x0 := int(floor(fx))
				var x1 := mini(63, x0 + 1)
				var tx := fx - float(x0)
				var h00 := float(bytes[pos + y0 * 64 + x0])
				var h10 := float(bytes[pos + y0 * 64 + x1])
				var h01 := float(bytes[pos + y1 * 64 + x0])
				var h11 := float(bytes[pos + y1 * 64 + x1])
				var h_interp := lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), ty)
				if water_level > 0 and h_interp < wl_f:
					landmap.set_pixel(px, py, water_col)
					var gx := mini(surf_grid_w - 1, (px * surf_grid_w) / LANDMAP_SIZE)
					water_votes[gz * surf_grid_w + gx] += 1
				else:
					# Directional hillshade from heightmap gradient
					var dh_x := (h10 - h00) * (1.0 - ty) + (h11 - h01) * ty
					var dh_y := (h01 - h00) * (1.0 - tx) + (h11 - h10) * tx
					var shade := clampf(1.0 + (-dh_x + dh_y) * 0.018, 0.74, 1.24)
					if absf(shade - 1.0) > 0.01:
						var c := landmap.get_pixel(px, py)
						landmap.set_pixel(px, py, Color(clampf(c.r * shade, 0.0, 1.0), clampf(c.g * shade, 0.0, 1.0), clampf(c.b * shade, 0.0, 1.0), c.a))
		if water_level > 0:
			for cy in range(1, 63, 2):
				var hy := 63 - cy
				for cx in range(1, 63, 2):
					var idx_h := pos + hy * 64 + cx
					if int(bytes[idx_h]) < water_level:
						cost_grid[cy * 64 + cx] = 5000
						if int(bytes[idx_h - 1]) < water_level and int(bytes[idx_h + 1]) < water_level and int(bytes[idx_h - 64]) < water_level and int(bytes[idx_h + 64]) < water_level:
							deep_water_points.append(Vector3((float(cx) + 0.5) / 64.0 * ARENA_WIDTH_M, 0.0, (float(cy) + 0.5) / 64.0 * ARENA_HEIGHT_M))
	pos += hm_size

	# Entities (trees, tire stacks, buildings, walls)
	var tire_stacks: Array = []
	var gr_entities: Array = []
	if pos + 2 <= bytes.size():
		var entity_count := _u16(bytes, pos)
		pos += 2
		for _e in range(entity_count):
			if pos + 8 > bytes.size():
				break
			var eid := int(bytes[pos])
			var ex := _u16(bytes, pos + 2)
			var ey := _u16(bytes, pos + 4)
			pos += 8
			var wpos := _gr_to_arena(ex, ey, world_size)
			if eid in [1, 2, 3] and tire_stacks.size() < 16:
				tire_stacks.append(Vector2(wpos.x / OffroadConfig.TILE_SIZE - 0.5, wpos.z / OffroadConfig.TILE_SIZE - 0.5))
			elif gr_entities.size() < 600:
				var etype := ""
				if eid in [19, 20]:
					etype = "tree"
				elif eid in [6, 7]:
					etype = "bush"
				elif eid in [5, 8, 9, 10, 11, 13]:
					etype = "wall"
				elif eid == 14:
					etype = "grandstand"
				elif eid in [23, 25, 26, 27, 28, 29, 30, 32, 34, 36]:
					etype = "house"
				if not etype.is_empty():
					var ecx := clampi(int((wpos.x / ARENA_WIDTH_M) * 64.0), 0, 63)
					var ecy := clampi(int((wpos.z / ARENA_HEIGHT_M) * 64.0), 0, 63)
					var near_road := false
					for rdy in range(-1, 2):
						for rdx in range(-1, 2):
							var rnx := ecx + rdx
							var rny := ecy + rdy
							if rnx >= 0 and rnx < 64 and rny >= 0 and rny < 64 and cost_grid[rny * 64 + rnx] == 1:
								near_road = true
								break
						if near_road:
							break
					if (etype != "bush" and near_road) or cost_grid[ecy * 64 + ecx] == 1:
						continue
					gr_entities.append({"type": etype, "pos": wpos})
					for ody in range(-1, 2):
						for odx in range(-1, 2):
							var nx := ecx + odx
							var ny := ecy + ody
							if nx >= 0 and nx < 64 and ny >= 0 and ny < 64 and cost_grid[ny * 64 + nx] != 1:
								cost_grid[ny * 64 + nx] = 5000

	# Pitstops
	if pos + 1 <= bytes.size():
		var pit_count := int(bytes[pos])
		pos += 1
		pos = mini(bytes.size(), pos + pit_count * 6)

	# Checkpoints
	var checkpoints_world: Array = []
	if pos + 1 <= bytes.size():
		var cp_count := int(bytes[pos])
		pos += 1
		for _c in range(cp_count):
			if pos + 8 > bytes.size():
				break
			var x0 := _u16(bytes, pos)
			var y0 := _u16(bytes, pos + 2)
			var x1 := _u16(bytes, pos + 4)
			var y1 := _u16(bytes, pos + 6)
			pos += 8
			var p0 := _gr_to_arena(x0, y0, world_size)
			var p1 := _gr_to_arena(x1, y1, world_size)
			var mid := (p0 + p1) * 0.5
			var seg := p1 - p0
			var seg_len := maxf(18.0, seg.length())
			var yaw := atan2(seg.x, seg.z)
			checkpoints_world.append({"pos": mid, "yaw": yaw, "length": seg_len})

	# Limiters (optional walls)
	if pos + 1 <= bytes.size():
		var lim_count := int(bytes[pos])
		pos += 1
		if pos + lim_count * 8 <= bytes.size():
			pos += lim_count * 8

	# AI Line -> waypoints
	var waypoints_world: Array[Vector3] = []
	if pos + 2 <= bytes.size():
		var ai_count := _u16(bytes, pos)
		pos += 2
		if ai_count <= 256:
			for _a in range(ai_count):
				if pos + 4 > bytes.size():
					break
				var ax := _u16(bytes, pos)
				var ay := _u16(bytes, pos + 2)
				pos += 4
				waypoints_world.append(_gr_to_arena(ax, ay, world_size))

	if checkpoints_world.size() < 2:
		checkpoints_world = [
			{"pos": Vector3(55.0, 0.0, 55.0), "yaw": 0.0, "length": 16.0},
			{"pos": Vector3(92.0, 0.0, 35.0), "yaw": PI * 0.5, "length": 16.0},
			{"pos": Vector3(55.0, 0.0, 15.0), "yaw": 0.0, "length": 16.0},
			{"pos": Vector3(18.0, 0.0, 35.0), "yaw": PI * 0.5, "length": 16.0}
		]
	elif checkpoints_world.size() != 4:
		# Always preserve the last checkpoint (Start/Finish in GeneRally) as index 3
		var sf_cp: Dictionary = checkpoints_world[checkpoints_world.size() - 1]
		var normalized_cps: Array = []
		var others_count := checkpoints_world.size() - 1
		for k in range(3):
			var idx := mini(others_count - 1, int((float(k) / 3.0) * float(others_count)))
			normalized_cps.append(checkpoints_world[idx])
		normalized_cps.append(sf_cp)
		checkpoints_world = normalized_cps

	if waypoints_world.size() < 8:
		waypoints_world = _build_road_waypoints_from_checkpoints(checkpoints_world, cost_grid)
	else:
		# Rotate ai_line so index 0 is the closest waypoint to Start/Finish
		var sf_p: Vector3 = checkpoints_world[checkpoints_world.size() - 1]["pos"]
		var best_i := 0
		var best_d := 1e9
		for wi in range(waypoints_world.size()):
			var d := waypoints_world[wi].distance_to(sf_p)
			if d < best_d:
				best_d = d
				best_i = wi
		if best_i > 0:
			var rotated: Array[Vector3] = []
			for wi in range(waypoints_world.size()):
				rotated.append(waypoints_world[(best_i + wi) % waypoints_world.size()])
			waypoints_world = rotated

	# GeneRally's last checkpoint is Start/Finish; start there facing cp[0]
	var start_pos: Vector3 = checkpoints_world[checkpoints_world.size() - 1]["pos"]
	var next_wp: Vector3 = waypoints_world[0] if not waypoints_world.is_empty() else checkpoints_world[0]["pos"]
	if next_wp.distance_to(start_pos) <= 2.0 and waypoints_world.size() > 1:
		next_wp = waypoints_world[1]
	var start_yaw := atan2(next_wp.x - start_pos.x, next_wp.z - start_pos.z)

	var mud_cells: Array = []
	var water_cells: Array = []
	var oil_cells: Array = []
	var grass_cells: Array = []
	var snow_cells: Array = []
	var ice_cells: Array = []
	for gz in range(surf_grid_h):
		for gx in range(surf_grid_w):
			var idx := gz * surf_grid_w + gx
			if water_votes[idx] > 450:
				water_cells.append(Vector2(gx, gz))
			elif oil_votes[idx] > 350:
				oil_cells.append(Vector2(gx, gz))
			elif ice_votes[idx] > 350:
				ice_cells.append(Vector2(gx, gz))
			elif mud_votes[idx] > 450:
				mud_cells.append(Vector2(gx, gz))
			elif snow_votes[idx] > 900:
				snow_cells.append(Vector2(gx, gz))
			elif grass_votes[idx] > 1800:
				grass_cells.append(Vector2(gx, gz))

	var detected_mode := "sprint" if (tarmac_px > gravel_mud_px * 1.4 and tarmac_px > 18000 and snow_ice_px < 20000) else "rally"
	var detected_biome := "snow" if snow_ice_px > 28000 else ("desert" if sand_px > 45000 else "temperate")
	var default_surf := OffroadConfig.SurfaceType.ASPHALT if detected_mode == "sprint" else (OffroadConfig.SurfaceType.SNOW if detected_biome == "snow" else OffroadConfig.SurfaceType.DIRT)

	return {
		"id": -1,
		"name": track_name,
		"desc": "Importierter GeneRally-Track (.trk) aus user://tracks.",
		"mode": detected_mode,
		"biome": detected_biome,
		"default_surface": default_surf,
		"format": "generally_trk",
		"grid": [
			"............",
			"............",
			"............",
			"............",
			"............",
			"............",
			"............"
		],
		"start_pos": start_pos,
		"start_yaw": start_yaw,
		"waypoints_world": waypoints_world,
		"checkpoints_world": checkpoints_world,
		"landmap_image": landmap,
		"surface_map": surface_map,
		"heightmap_m": heightmap_m,
		"water_y": water_y,
		"mud_cells": mud_cells,
		"water_cells": water_cells,
		"oil_cells": oil_cells,
		"grass_cells": grass_cells,
		"snow_cells": snow_cells,
		"ice_cells": ice_cells,
		"tire_stacks": tire_stacks,
		"gr_entities": gr_entities,
		"deep_water_points": deep_water_points,
		"pickup_cells": [Vector2(5.0, 5.0), Vector2(8.0, 3.0), Vector2(5.0, 1.0), Vector2(2.0, 3.0)]
	}

static func _build_road_waypoints_from_checkpoints(cps: Array, cost_grid: Array[int]) -> Array[Vector3]:
	# Prefer road centerline over road edges adjacent to grass/trees
	var nav_cost: Array[int] = cost_grid.duplicate()
	for cy in range(1, 63):
		for cx in range(1, 63):
			var idx := cy * 64 + cx
			if cost_grid[idx] == 1:
				if cost_grid[idx - 1] != 1 or cost_grid[idx + 1] != 1 or cost_grid[idx - 64] != 1 or cost_grid[idx + 64] != 1:
					nav_cost[idx] = 8
	var result: Array[Vector3] = []
	var order := [3, 0, 1, 2, 3]
	var snapped_cps: Array[Vector3] = []
	for cp in cps:
		snapped_cps.append(_snap_to_nearest_road(cp["pos"], cost_grid))
	for seg_i in range(order.size() - 1):
		var a_pos: Vector3 = snapped_cps[order[seg_i]]
		var b_pos: Vector3 = snapped_cps[order[seg_i + 1]]
		var seg_pts := _dijkstra_64(a_pos, b_pos, nav_cost)
		for k in range(0, seg_pts.size(), 2):
			result.append(seg_pts[k])
		result.append(b_pos)
	return result

static func _snap_to_nearest_road(world_pos: Vector3, cost_grid: Array[int]) -> Vector3:
	var cx := clampi(int((world_pos.x / ARENA_WIDTH_M) * 64.0), 0, 63)
	var cy := clampi(int((world_pos.z / ARENA_HEIGHT_M) * 64.0), 0, 63)
	if cost_grid[cy * 64 + cx] == 1:
		return world_pos
	var best_dist := 999999
	var best_x := cx
	var best_y := cy
	for r in range(1, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var nx := cx + dx
				var ny := cy + dy
				if nx >= 0 and nx < 64 and ny >= 0 and ny < 64 and cost_grid[ny * 64 + nx] == 1:
					var d2 := dx * dx + dy * dy
					if d2 < best_dist:
						best_dist = d2
						best_x = nx
						best_y = ny
		if best_dist < 999999:
			break
	return Vector3((float(best_x) + 0.5) / 64.0 * ARENA_WIDTH_M, 0.0, (float(best_y) + 0.5) / 64.0 * ARENA_HEIGHT_M)

static func _dijkstra_64(start_w: Vector3, goal_w: Vector3, cost_grid: Array[int]) -> Array[Vector3]:
	var sx := clampi(int((start_w.x / ARENA_WIDTH_M) * 64.0), 0, 63)
	var sy := clampi(int((start_w.z / ARENA_HEIGHT_M) * 64.0), 0, 63)
	var gx := clampi(int((goal_w.x / ARENA_WIDTH_M) * 64.0), 0, 63)
	var gy := clampi(int((goal_w.z / ARENA_HEIGHT_M) * 64.0), 0, 63)
	var start_i := sy * 64 + sx
	var goal_i := gy * 64 + gx
	if start_i == goal_i:
		return [goal_w]

	var dist: Array[int] = []
	var prev: Array[int] = []
	dist.resize(4096)
	prev.resize(4096)
	dist.fill(99999999)
	prev.fill(-1)
	dist[start_i] = 0

	var queue: Array[int] = [start_i]
	var dirs := [-1, 1, -64, 64]
	while not queue.is_empty():
		var best_q := 0
		var best_d := dist[queue[0]]
		for qi in range(1, queue.size()):
			var d := dist[queue[qi]]
			if d < best_d:
				best_d = d
				best_q = qi
		var u := queue[best_q]
		queue.remove_at(best_q)
		if u == goal_i:
			break
		var ux := u % 64
		var uy := u / 64
		for d_off: int in dirs:
			var nx: int = ux + (d_off if absi(d_off) == 1 else 0)
			var ny: int = uy + (1 if d_off == 64 else (-1 if d_off == -64 else 0))
			if nx < 0 or nx >= 64 or ny < 0 or ny >= 64:
				continue
			var v: int = ny * 64 + nx
			var alt := best_d + cost_grid[v]
			if alt < dist[v]:
				dist[v] = alt
				prev[v] = u
				queue.append(v)

	var path: Array[Vector3] = []
	var cur := goal_i
	var guard := 0
	while cur != -1 and cur != start_i and guard < 4096:
		var cx := cur % 64
		var cy := cur / 64
		path.append(Vector3((float(cx) + 0.5) / 64.0 * ARENA_WIDTH_M, 0.0, (float(cy) + 0.5) / 64.0 * ARENA_HEIGHT_M))
		cur = prev[cur]
		guard += 1
	path.reverse()
	return path

static func _gr_to_arena(raw_x: int, raw_y: int, _world_size: int) -> Vector3:
	# GeneRally stores entity/checkpoint/AI coordinates in 0..1024 space (Y=0 is bottom, Y=1024 is top)
	var nx := clampf(float(raw_x) / 1024.0, 0.04, 0.96)
	var nz := clampf(1.0 - float(raw_y) / 1024.0, 0.04, 0.96)
	return Vector3(nx * ARENA_WIDTH_M, 0.0, nz * ARENA_HEIGHT_M)

static func _u16(b: PackedByteArray, off: int) -> int:
	return int(b[off]) | (int(b[off + 1]) << 8)

static func _u32(b: PackedByteArray, off: int) -> int:
	return int(b[off]) | (int(b[off + 1]) << 8) | (int(b[off + 2]) << 16) | (int(b[off + 3]) << 24)
