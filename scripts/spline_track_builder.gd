class_name SplineTrackBuilder
extends RefCounted

## Generates smooth 512x512 landmap textures, checkpoints, AI waypoints,
## and perimeter 3D scenery from a closed Catmull-Rom spline.

const OffroadConfig = preload("res://scripts/offroad_config.gd")

const ARENA_WIDTH_M := 120.0
const ARENA_HEIGHT_M := 70.0
const TEX_SIZE := 512

static func build_track(cfg: Dictionary) -> Dictionary:
	var ctrl_pts: Array = cfg["control_points"]
	var road_half_w: float = float(cfg.get("road_half_width", 5.8))
	var theme: String = str(cfg.get("theme", "offroad"))
	var biome: String = str(cfg.get("biome", "temperate"))
	var name_str: String = str(cfg.get("name", "SPLINE CIRCUIT"))
	var desc_str: String = str(cfg.get("desc", "Prozedurale 16:9-Spline-Strecke mit weichen Kurven."))

	# Sample closed Catmull-Rom spline
	var dense_pts: Array[Vector2] = _sample_closed_spline(ctrl_pts, 10)

	# Theme & Biome colors
	var bg_col := Color(0.27, 0.49, 0.20)
	var road_col := Color(0.45, 0.36, 0.28)
	var border_col := Color(0.64, 0.54, 0.38)
	var default_surf := OffroadConfig.SurfaceType.DIRT
	if biome == "snow":
		bg_col = Color(0.84, 0.90, 0.95)
		road_col = Color(0.66, 0.78, 0.88)
		border_col = Color(0.52, 0.72, 0.88)
		default_surf = OffroadConfig.SurfaceType.SNOW
	elif biome == "desert":
		bg_col = Color(0.76, 0.64, 0.40)
		road_col = Color(0.56, 0.42, 0.26)
		border_col = Color(0.68, 0.52, 0.30)
		default_surf = OffroadConfig.SurfaceType.DIRT
	elif theme == "sprint":
		bg_col = Color(0.24, 0.48, 0.22)
		road_col = Color(0.24, 0.25, 0.28)
		border_col = Color(0.84, 0.20, 0.16)
		default_surf = OffroadConfig.SurfaceType.ASPHALT
	elif theme == "badlands":
		bg_col = Color(0.48, 0.27, 0.16)
		road_col = Color(0.30, 0.22, 0.17)
		border_col = Color(0.62, 0.40, 0.22)
		default_surf = OffroadConfig.SurfaceType.WASTELAND

	var landmap := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	landmap.fill(bg_col)

	var road_r_px := (road_half_w / ARENA_WIDTH_M) * float(TEX_SIZE)
	var border_r_px := road_r_px + 6.5

	# Rasterize spline segments onto 512x512 landmap with smooth AA edges
	var n_pts := dense_pts.size()
	var seg_px: Array[Vector2] = []
	for p in dense_pts:
		seg_px.append(Vector2((p.x / ARENA_WIDTH_M) * float(TEX_SIZE), (p.y / ARENA_HEIGHT_M) * float(TEX_SIZE)))

	var pad := int(ceil(border_r_px)) + 3
	# Pass 1: border/curb around segments (with 1.5px AA outer edge)
	for i in range(n_pts):
		var a := seg_px[i]
		var b := seg_px[(i + 1) % n_pts]
		var x0 := maxi(0, int(minf(a.x, b.x)) - pad)
		var x1 := mini(TEX_SIZE - 1, int(maxf(a.x, b.x)) + pad)
		var y0 := maxi(0, int(minf(a.y, b.y)) - pad)
		var y1 := mini(TEX_SIZE - 1, int(maxf(a.y, b.y)) + pad)
		for py in range(y0, y1 + 1):
			for px in range(x0, x1 + 1):
				var d := sqrt(_dist_sq_segment(Vector2(float(px), float(py)), a, b))
				if d <= border_r_px + 1.5:
					var t_out := clampf((border_r_px + 1.5 - d) / 1.5, 0.0, 1.0)
					var bcol := Color(0.92, 0.92, 0.92) if (theme == "sprint" and ((px + py) / 8) % 2 == 0) else border_col
					var cur := landmap.get_pixel(px, py)
					landmap.set_pixel(px, py, cur.lerp(bcol, t_out))

	# Pass 2: road surface on top (with 1.5px AA edge)
	for i in range(n_pts):
		var a := seg_px[i]
		var b := seg_px[(i + 1) % n_pts]
		var x0 := maxi(0, int(minf(a.x, b.x)) - pad)
		var x1 := mini(TEX_SIZE - 1, int(maxf(a.x, b.x)) + pad)
		var y0 := maxi(0, int(minf(a.y, b.y)) - pad)
		var y1 := mini(TEX_SIZE - 1, int(maxf(a.y, b.y)) + pad)
		for py in range(y0, y1 + 1):
			for px in range(x0, x1 + 1):
				var d := sqrt(_dist_sq_segment(Vector2(float(px), float(py)), a, b))
				if d <= road_r_px + 1.5:
					var t_in := clampf((road_r_px + 1.5 - d) / 1.5, 0.0, 1.0)
					var cur := landmap.get_pixel(px, py)
					landmap.set_pixel(px, py, cur.lerp(road_col, t_in))

	# Build 4 evenly spaced checkpoints (index 3 = Start/Finish)
	var checkpoints_world: Array = []
	for k in range(4):
		var idx := int((float(k + 1) / 4.0) * float(n_pts)) % n_pts
		var p_cur := dense_pts[idx]
		var p_next := dense_pts[(idx + 2) % n_pts]
		var dir := (p_next - p_cur).normalized()
		var yaw := atan2(dir.x, dir.y) + PI * 0.5
		checkpoints_world.append({
			"pos": Vector3(p_cur.x, 0.0, p_cur.y),
			"yaw": yaw,
			"length": road_half_w * 2.4
		})

	# Waypoints every 4th dense sample starting right after Start/Finish (index 0)
	var waypoints_world: Array[Vector3] = []
	for i in range(0, n_pts, 4):
		var p := dense_pts[i]
		waypoints_world.append(Vector3(p.x, 0.0, p.y))

	var start_pos: Vector3 = checkpoints_world[3]["pos"]
	var start_dir := (dense_pts[2] - dense_pts[0]).normalized()
	var start_yaw := atan2(start_dir.x, start_dir.y)

	# Scatter perimeter 3D scenery outside the road
	var gr_entities: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name_str)
	for _s in range(95):
		var rx := rng.randf_range(4.0, ARENA_WIDTH_M - 4.0)
		var rz := rng.randf_range(4.0, ARENA_HEIGHT_M - 4.0)
		var cand := Vector2(rx, rz)
		var min_road_d := 1e9
		for p in dense_pts:
			min_road_d = minf(min_road_d, cand.distance_to(p))
		if min_road_d > road_half_w + 3.2:
			var etype := "tree"
			if theme == "sprint":
				etype = "grandstand" if rng.randf() < 0.16 else ("bush" if rng.randf() < 0.5 else "tree")
			elif theme == "badlands":
				etype = "wall" if rng.randf() < 0.45 else "house"
			else:
				etype = "bush" if rng.randf() < 0.32 else "tree"
			gr_entities.append({"type": etype, "pos": Vector3(rx, 0.0, rz)})

	if biome == "snow":
		_paint_grid_puddles(landmap, cfg.get("ice_cells", []), 12, 7, Color(0.58, 0.82, 0.96), 0.52)

	return {
		"id": -1,
		"name": name_str,
		"desc": desc_str,
		"mode": theme,
		"biome": biome,
		"format": "spline",
		"default_surface": default_surf,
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
		"mud_cells": cfg.get("mud_cells", []),
		"water_cells": cfg.get("water_cells", []),
		"oil_cells": cfg.get("oil_cells", []),
		"snow_cells": cfg.get("snow_cells", []),
		"ice_cells": cfg.get("ice_cells", []),
		"tire_stacks": cfg.get("tire_stacks", []),
		"gr_entities": gr_entities,
		"pickup_cells": cfg.get("pickup_cells", [Vector2(5.0, 5.0), Vector2(8.0, 3.0), Vector2(5.0, 1.0), Vector2(2.0, 3.0)])
	}

static func _sample_closed_spline(pts: Array, samples_per_seg: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var n := pts.size()
	for i in range(n):
		var p0: Vector2 = pts[(i - 1 + n) % n]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var p3: Vector2 = pts[(i + 2) % n]
		for s in range(samples_per_seg):
			var t := float(s) / float(samples_per_seg)
			var t2 := t * t
			var t3 := t2 * t
			var pos := 0.5 * (
				(2.0 * p1) +
				(-p0 + p2) * t +
				(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
				(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			out.append(pos)
	return out

static func _dist_sq_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq <= 0.0001:
		return p.distance_squared_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	var proj := a + ab * t
	return p.distance_squared_to(proj)

static func build_grid_landmap(data: Dictionary) -> Image:
	var rows: Array = data.get("grid", [])
	var gh := rows.size()
	var gw := (rows[0] as String).length() if gh > 0 else 12
	var mode: String = str(data.get("mode", "offroad"))
	var bg_col := Color(0.45, 0.33, 0.19)
	var road_col := Color(0.56, 0.36, 0.21)
	if mode == "sprint":
		bg_col = Color(0.24, 0.48, 0.24)
		road_col = Color(0.24, 0.25, 0.28)
	elif mode == "badlands":
		bg_col = Color(0.46, 0.26, 0.16)
		road_col = Color(0.22, 0.19, 0.18)

	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(bg_col)
	if gh == 0 or gw == 0:
		return img

	var road_chars := ["-", "|", "F", "R", "r", "+", "G", "1", "2", "3", "4", "a", "b", "c", "d"]
	for py in range(TEX_SIZE):
		var gy_f := (float(py) + 0.5) / float(TEX_SIZE) * float(gh)
		var gy := clampi(int(gy_f), 0, gh - 1)
		var fy := gy_f - float(gy)
		var row_str: String = rows[gy]
		for px in range(TEX_SIZE):
			var gx_f := (float(px) + 0.5) / float(TEX_SIZE) * float(gw)
			var gx := clampi(int(gx_f), 0, gw - 1)
			var fx := gx_f - float(gx)
			var ch: String = row_str[gx]
			if not (ch in road_chars):
				continue
			var on_road := true
			if ch == "a":
				on_road = (fx + fy >= 0.95)
			elif ch == "b":
				on_road = ((1.0 - fx) + fy >= 0.95)
			elif ch == "c":
				on_road = (fx + fy <= 1.05)
			elif ch == "d":
				on_road = ((1.0 - fx) + fy <= 1.05)
			if on_road:
				img.set_pixel(px, py, road_col)

	var mud_col := Color(0.08, 0.08, 0.10) if mode == "badlands" else Color(0.28, 0.18, 0.10)
	var water_col := Color(0.25, 0.88, 0.22) if mode == "badlands" else Color(0.18, 0.55, 0.85)
	var oil_col := Color(0.04, 0.03, 0.06)
	_paint_grid_puddles(img, data.get("mud_cells", []), gw, gh, mud_col, 0.42)
	_paint_grid_puddles(img, data.get("water_cells", []), gw, gh, water_col, 0.42)
	_paint_grid_puddles(img, data.get("oil_cells", []), gw, gh, oil_col, 0.36)
	return img

static func _paint_grid_puddles(img: Image, cells: Array, gw: int, gh: int, col: Color, cell_r: float) -> void:
	for c in cells:
		var cx := (float(c.x) + 0.5) / float(gw) * float(TEX_SIZE)
		var cy := (float(c.y) + 0.5) / float(gh) * float(TEX_SIZE)
		var rx := (cell_r / float(gw)) * float(TEX_SIZE)
		var ry := (cell_r / float(gh)) * float(TEX_SIZE)
		var x0 := maxi(0, int(cx - rx - 3.0))
		var x1 := mini(TEX_SIZE - 1, int(cx + rx + 3.0))
		var y0 := maxi(0, int(cy - ry - 3.0))
		var y1 := mini(TEX_SIZE - 1, int(cy + ry + 3.0))
		for py in range(y0, y1 + 1):
			for px in range(x0, x1 + 1):
				var dx := (float(px) - cx) / maxf(1.0, rx)
				var dy := (float(py) - cy) / maxf(1.0, ry)
				var d := sqrt(dx * dx + dy * dy)
				if d <= 1.0:
					var t := clampf((1.0 - d) * 4.5, 0.0, 1.0)
					img.set_pixel(px, py, img.get_pixel(px, py).lerp(col, t))
