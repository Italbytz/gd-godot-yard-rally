class_name StadiumTrack
extends Node3D

const OffroadConfig = preload("res://scripts/offroad_config.gd")
const OffroadPickup = preload("res://scripts/pickup.gd")
const OffroadTruck = preload("res://scripts/offroad_truck.gd")
const TrackDefinition = preload("res://scripts/track_definition.gd")

const ITEM_EMPTY: int = 0
const ITEM_FOREST: int = 1
const ITEM_TENTS: int = 2
const ITEM_CORNER: int = 3
const ITEM_FINISH: int = 4
const ITEM_RAMP: int = 5
const ITEM_STRAIGHT: int = 6

var arena_type: int = TrackDefinition.ArenaType.OVAL_CLASSIC
var arena_name: String = "CLASSIC STADIUM OVAL"
var arena_description: String = ""
var arena_mode: String = "offroad"
var arena_biome: String = "temperate"
var is_landmap_track: bool = false
var default_surface: OffroadConfig.SurfaceType = OffroadConfig.SurfaceType.DIRT

var grid_map: GridMap
var pickup_container: Node3D
var pickup_spawn_timer: float = 0.0

var spawn_positions: Array[Vector3] = []
var start_yaw: float = PI * 0.5
var ai_waypoints: Array[Vector3] = []
var pickup_spots: Array[Vector3] = []
var grid_width: int = 7
var grid_height: int = 6
var _road_bounds: Rect2 = Rect2(1.0, 1.0, 5.0, 4.0)
var _shortcut_gates: Array[Dictionary] = []
var _gate_timer: float = 0.0
var _mark_image: Image
var _mark_texture: ImageTexture
var _marks_dirty: bool = false
var _mark_upload_timer: float = 0.0
var _heightmap_m: PackedFloat32Array = PackedFloat32Array()
var _surface_map: PackedByteArray = PackedByteArray()
var _water_y: float = -99.0
const MARK_TEX_SCALE: int = 24

func _init(type: int = TrackDefinition.ArenaType.OVAL_CLASSIC) -> void:
	arena_type = type
	_apply_arena_metadata(TrackDefinition.get_arena_data(type))


func _apply_arena_metadata(data: Dictionary) -> void:
	arena_name = data["name"]
	arena_description = data["desc"]
	arena_mode = str(data.get("mode", "offroad"))
	arena_biome = str(data.get("biome", "temperate"))
	is_landmap_track = data.has("landmap_image")
	if data.has("default_surface"):
		default_surface = data["default_surface"]
	elif arena_mode == "sprint":
		default_surface = OffroadConfig.SurfaceType.ASPHALT
	elif arena_mode == "badlands":
		default_surface = OffroadConfig.SurfaceType.WASTELAND
	else:
		default_surface = OffroadConfig.SurfaceType.DIRT
	start_yaw = data["start_yaw"]

func _ready() -> void:
	_build_from_definition(arena_type)

func _build_from_definition(type: int) -> void:
	var data: Dictionary = TrackDefinition.get_arena_data(type)
	_apply_arena_metadata(data)
	_heightmap_m = data.get("heightmap_m", PackedFloat32Array())
	_surface_map = data.get("surface_map", PackedByteArray())
	_water_y = float(data.get("water_y", -99.0))

	var rows: Array = data["grid"]
	grid_height = rows.size()
	grid_width = rows[0].length() if grid_height > 0 else 7
	_compute_road_bounds(rows)

	_build_ground_plane()
	_build_tire_mark_overlay()
	if is_landmap_track:
		_build_generally_track(data)
	else:
		_render_landmap_image(SplineTrackBuilder.build_grid_landmap(data))
		_build_procedural_track(rows)
		_build_grid_scenery(rows)
	_build_spawn_and_waypoints(data)
	_build_surface_zones(data)
	_build_tire_stacks(data)
	_build_checkpoints(data)

	pickup_container = Node3D.new()
	pickup_container.name = "Pickups"
	add_child(pickup_container)

	_spawn_initial_pickups()

func _cell_to_world(gx: float, gz: float) -> Vector3:
	return Vector3((gx + 0.5) * OffroadConfig.TILE_SIZE, 0.0, (gz + 0.5) * OffroadConfig.TILE_SIZE)

func _build_ground_plane() -> void:
	var body = StaticBody3D.new()
	body.name = "GroundPlane"
	body.collision_layer = OffroadConfig.COLLISION_LAYER_WORLD
	body.collision_mask = 0

	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(grid_width * OffroadConfig.TILE_SIZE + 40.0, 2.0, grid_height * OffroadConfig.TILE_SIZE + 40.0)
	col.shape = box
	col.position = Vector3(grid_width * 0.5 * OffroadConfig.TILE_SIZE, -1.0, grid_height * 0.5 * OffroadConfig.TILE_SIZE)
	body.add_child(col)
	add_child(body)

	# Durchgehender Stadion-Rasen unterhalb der GridMap, damit Baum-/Zelt-Tiles nicht als Rechtecke schweben
	var grass = MeshInstance3D.new()
	grass.name = "StadiumGroundVisual"
	var pmesh = PlaneMesh.new()
	pmesh.size = Vector2(320.0, 320.0)
	grass.mesh = pmesh
	var floor_y := -2.8 if is_landmap_track else -0.02
	grass.position = Vector3(grid_width * 0.5 * OffroadConfig.TILE_SIZE, floor_y, grid_height * 0.5 * OffroadConfig.TILE_SIZE)
	var gmat = StandardMaterial3D.new()
	if is_landmap_track:
		var data: Dictionary = TrackDefinition.get_arena_data(arena_type)
		var limg: Image = data.get("landmap_image")
		if limg:
			gmat.albedo_color = limg.get_pixel(2, 2)
		else:
			gmat.albedo_color = Color(0.28, 0.50, 0.20)
	elif arena_mode == "sprint":
		gmat.albedo_color = Color(0.24, 0.48, 0.24)
	elif arena_mode == "badlands":
		gmat.albedo_color = Color(0.46, 0.26, 0.16)
	else:
		gmat.albedo_color = Color(0.45, 0.33, 0.19)
	gmat.roughness = 0.92
	var ntex := _make_ground_noise_texture()
	if ntex:
		gmat.albedo_texture = ntex
		gmat.uv1_scale = Vector3(28.0, 28.0, 1.0)
	grass.material_override = gmat
	add_child(grass)

func _is_road_char(ch: String) -> bool:
	return ch in ["-", "|", "F", "R", "r", "+", "G", "1", "2", "3", "4", "a", "b", "c", "d"]


func _cell_char(rows: Array, gx: int, gz: int) -> String:
	if gz < 0 or gz >= rows.size():
		return "."
	var row_str: String = rows[gz]
	if gx < 0 or gx >= row_str.length():
		return "."
	return row_str[gx]


func _build_procedural_track(rows: Array) -> void:
	var is_badlands := (arena_mode == "badlands")
	var is_sprint := (arena_mode == "sprint")

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.24, 0.20, 0.22) if is_badlands else (Color(0.92, 0.92, 0.92) if is_sprint else Color(0.36, 0.22, 0.12))
	wall_mat.roughness = 0.65 if is_badlands else 0.90

	var accent_mat := StandardMaterial3D.new()
	if is_badlands:
		accent_mat.albedo_color = Color(1.0, 0.45, 0.08)
		accent_mat.emission_enabled = true
		accent_mat.emission = Color(1.0, 0.40, 0.05)
		accent_mat.emission_energy_multiplier = 1.4
	else:
		accent_mat.albedo_color = Color(0.88, 0.25, 0.18)
		accent_mat.roughness = 0.7

	var body := StaticBody3D.new()
	body.name = "ProceduralTrackWalls"
	body.collision_layer = OffroadConfig.COLLISION_LAYER_WORLD
	body.collision_mask = 0
	add_child(body)

	var tile := OffroadConfig.TILE_SIZE
	var half := tile * 0.5
	for gz in range(rows.size()):
		var row_str: String = rows[gz]
		for gx in range(row_str.length()):
			var ch: String = row_str[gx]
			var center := _cell_to_world(gx, gz)
			if not _is_road_char(ch):
				continue

			if ch == "F":
				_add_procedural_finish(center, is_badlands)
			elif ch == "R":
				_add_ramp_trigger(center, true)
			elif ch == "r":
				_add_ramp_trigger(center, false)
			elif ch == "+":
				_add_procedural_cross_markings(center, is_badlands)
			elif ch == "G":
				_add_shortcut_gate(center)

			if ch in ["a", "b", "c", "d"]:
				_add_diagonal_barrier(body, center, ch, tile, wall_mat, accent_mat, (gx + gz) % 2 == 0)
			else:
				for dir in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
					if not _is_road_char(_cell_char(rows, gx + dir.x, gz + dir.y)):
						_add_edge_barrier(body, center, dir, tile, half, wall_mat, accent_mat, (gx + gz) % 2 == 0)


func _add_diagonal_barrier(body: StaticBody3D, center: Vector3, ch: String, tile: float, wall_mat: Material, accent_mat: Material, is_accent: bool) -> void:
	# a = S+E open (wall on NW), b = S+W open (wall on NE), c = N+W open (wall on SE), d = N+E open (wall on SW)
	var rot_y := PI * 0.25 if (ch == "a" or ch == "c") else -PI * 0.25
	var offset := Vector3.ZERO
	match ch:
		"a": offset = Vector3(-0.35, 0.0, -0.35)
		"b": offset = Vector3(0.35, 0.0, -0.35)
		"c": offset = Vector3(0.35, 0.0, 0.35)
		"d": offset = Vector3(-0.35, 0.0, 0.35)
	var diag_len := tile * 1.4142
	var pos := center + offset + Vector3(0.0, 0.45, 0.0)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(diag_len, 2.5, 0.65)
	col.shape = shape
	col.position = Vector3(pos.x, 1.25, pos.z)
	col.rotation.y = rot_y
	body.add_child(col)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(diag_len, 0.9, 0.65)
	mesh.mesh = box
	mesh.position = pos
	mesh.rotation.y = rot_y
	mesh.material_override = accent_mat if is_accent else wall_mat
	add_child(mesh)


func _add_edge_barrier(body: StaticBody3D, center: Vector3, dir: Vector2i, tile: float, half: float, wall_mat: Material, accent_mat: Material, is_accent: bool) -> void:
	var horizontal := (dir.y != 0)
	var wall_size := Vector3(tile, 0.9, 0.65) if horizontal else Vector3(0.65, 0.9, tile)
	var pos := center + Vector3(dir.x * (half - 0.325), 0.45, dir.y * (half - 0.325))

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(wall_size.x, 2.5, wall_size.z)
	col.shape = shape
	col.position = Vector3(pos.x, 1.25, pos.z)
	body.add_child(col)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = wall_size
	mesh.mesh = box
	mesh.position = pos
	mesh.material_override = accent_mat if is_accent else wall_mat
	add_child(mesh)


func _add_procedural_finish(center: Vector3, is_badlands: bool) -> void:
	var strip := MeshInstance3D.new()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(1.6, 0.03, OffroadConfig.TILE_SIZE * 0.86)
	strip.mesh = smesh
	strip.position = center + Vector3(0.0, 0.025, 0.0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.95, 0.55, 0.10) if is_badlands else Color(0.95, 0.95, 0.95)
	strip.material_override = smat
	add_child(strip)

	var arch_mat := StandardMaterial3D.new()
	if is_badlands:
		arch_mat.albedo_color = Color(0.95, 0.40, 0.05)
		arch_mat.emission_enabled = true
		arch_mat.emission = Color(0.95, 0.35, 0.05)
		arch_mat.emission_energy_multiplier = 1.2
	else:
		arch_mat.albedo_color = Color(0.88, 0.22, 0.16)

	for z_off in [-OffroadConfig.TILE_SIZE * 0.42, OffroadConfig.TILE_SIZE * 0.42]:
		var pillar := MeshInstance3D.new()
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(0.7, 3.6, 0.7)
		pillar.mesh = pmesh
		pillar.position = center + Vector3(0.0, 1.8, z_off)
		pillar.material_override = arch_mat
		add_child(pillar)

	var beam := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(1.1, 0.9, OffroadConfig.TILE_SIZE * 0.92)
	beam.mesh = bmesh
	beam.position = center + Vector3(0.0, 3.6, 0.0)
	beam.material_override = arch_mat
	add_child(beam)


func _add_procedural_prop(center: Vector3, gx: int, gz: int, is_badlands: bool) -> void:
	if (gx + gz) % 2 != 0:
		return
	var prop := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	if is_badlands:
		var m := BoxMesh.new()
		m.size = Vector3(2.2, 1.6 + float((gx * 3 + gz) % 3) * 0.8, 2.2)
		prop.mesh = m
		prop.position = center + Vector3(0.0, m.size.y * 0.5, 0.0)
		mat.albedo_color = Color(0.28, 0.18, 0.14) if (gx + gz) % 4 == 0 else Color(0.20, 0.22, 0.24)
		mat.roughness = 0.85
	else:
		var m := CylinderMesh.new()
		m.top_radius = 1.1
		m.bottom_radius = 1.4
		m.height = 1.3
		prop.mesh = m
		prop.position = center + Vector3(0.0, 0.65, 0.0)
		mat.albedo_color = Color(0.55, 0.42, 0.24) if (gx + gz) % 4 == 0 else Color(0.45, 0.36, 0.28)
		mat.roughness = 0.95
	prop.material_override = mat
	add_child(prop)


func _add_procedural_cross_markings(center: Vector3, is_badlands: bool) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.55, 0.15, 0.75) if is_badlands else Color(0.95, 0.90, 0.75, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for rot_y in [0.0, PI * 0.5]:
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(6.4, 0.02, 0.45)
		stripe.mesh = box
		stripe.position = center + Vector3(0.0, 0.02, 0.0)
		stripe.rotation.y = rot_y
		stripe.material_override = mat
		add_child(stripe)


func _add_shortcut_gate(center: Vector3) -> void:
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.25, 0.28, 0.34)
	for z_off in [-3.4, 3.4]:
		var post := MeshInstance3D.new()
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(0.7, 1.8, 0.7)
		post.mesh = pmesh
		post.position = center + Vector3(0.0, 0.9, z_off)
		post.material_override = post_mat
		add_child(post)

	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 2.2, 6.2)
	col.shape = shape
	col.position = center + Vector3(0.0, 1.1, 0.0)
	body.add_child(col)
	add_child(body)

	var bar := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.45, 0.45, 6.2)
	bar.mesh = bmesh
	bar.position = center + Vector3(0.0, 2.2, 0.0)
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(0.15, 0.90, 0.30)
	bar_mat.emission_enabled = true
	bar_mat.emission = Color(0.15, 0.90, 0.30)
	bar.material_override = bar_mat
	add_child(bar)

	_shortcut_gates.append({
		"body": body,
		"bar": bar,
		"mat": bar_mat,
		"base_y": center.y,
		"open": true
	})


func _build_grid_map(rows: Array) -> void:
	grid_map = GridMap.new()
	grid_map.name = "TrackGridMap"
	grid_map.mesh_library = load("res://models/Library/mesh-library.tres")
	grid_map.cell_size = Vector3(OffroadConfig.TILE_SIZE, 1.0, OffroadConfig.TILE_SIZE)
	grid_map.cell_center_x = true
	grid_map.cell_center_y = false
	grid_map.cell_center_z = true
	grid_map.collision_layer = OffroadConfig.COLLISION_LAYER_WORLD
	grid_map.collision_mask = 0
	add_child(grid_map)

	var ori_0 := grid_map.get_orthogonal_index_from_basis(Basis(Vector3.UP, 0.0))
	var ori_90 := grid_map.get_orthogonal_index_from_basis(Basis(Vector3.UP, PI * 0.5))
	var ori_neg90 := grid_map.get_orthogonal_index_from_basis(Basis(Vector3.UP, -PI * 0.5))
	var ori_180 := grid_map.get_orthogonal_index_from_basis(Basis(Vector3.UP, PI))

	for z in range(rows.size()):
		var row_str: String = rows[z]
		for x in range(row_str.length()):
			var ch: String = row_str[x]
			var cell := Vector3i(x, 0, z)
			match ch:
				"-":
					grid_map.set_cell_item(cell, ITEM_STRAIGHT, ori_90)
				"|":
					grid_map.set_cell_item(cell, ITEM_STRAIGHT, ori_0)
				"F":
					grid_map.set_cell_item(cell, ITEM_FINISH, ori_90)
				"R":
					grid_map.set_cell_item(cell, ITEM_RAMP, ori_90)
					_add_ramp_trigger(_cell_to_world(x, z), true)
				"r":
					grid_map.set_cell_item(cell, ITEM_RAMP, ori_0)
					_add_ramp_trigger(_cell_to_world(x, z), false)
				"+":
					if ResourceLoader.exists("res://models/track-cross.glb"):
						var cross_scene := load("res://models/track-cross.glb") as PackedScene
						if cross_scene:
							var cross_inst := cross_scene.instantiate()
							cross_inst.position = _cell_to_world(x, z)
							add_child(cross_inst)
				"G":
					grid_map.set_cell_item(cell, ITEM_STRAIGHT, ori_90)
					_add_shortcut_gate(_cell_to_world(x, z))
				"1":
					grid_map.set_cell_item(cell, ITEM_CORNER, ori_90)
				"2":
					grid_map.set_cell_item(cell, ITEM_CORNER, ori_0)
				"3":
					grid_map.set_cell_item(cell, ITEM_CORNER, ori_neg90)
				"4":
					grid_map.set_cell_item(cell, ITEM_CORNER, ori_180)
				"a", "b", "c", "d":
					if ResourceLoader.exists("res://models/track-diag-corner.glb"):
						var diag_scene := load("res://models/track-diag-corner.glb") as PackedScene
						if diag_scene:
							var diag_inst := diag_scene.instantiate()
							diag_inst.position = _cell_to_world(x, z)
							match ch:
								"a": diag_inst.rotation.y = PI * 0.5
								"b": diag_inst.rotation.y = 0.0
								"c": diag_inst.rotation.y = -PI * 0.5
								"d": diag_inst.rotation.y = PI
							add_child(diag_inst)
				_:
					var deco := ITEM_EMPTY
					if (x == 0 or x == row_str.length() - 1 or z == 0 or z == rows.size() - 1):
						deco = ITEM_FOREST if ((x + z) % 3 != 0) else ITEM_TENTS
					elif ((x + z) % 4 == 0):
						deco = ITEM_TENTS
					grid_map.set_cell_item(cell, deco, ori_0)

	# Äußeren Rand des 16:9-Bildschirms nahtlos mit Kenney-Umgebungs-Tiles füllen
	var pad_x := 4
	var pad_z := 2
	for pz in range(-pad_z, grid_height + pad_z):
		for px in range(-pad_x, grid_width + pad_x):
			if px >= 0 and px < grid_width and pz >= 0 and pz < grid_height:
				continue
			var pcell := Vector3i(px, 0, pz)
			var h := posmod(px * 7 + pz * 13, 6)
			var pdeco := ITEM_FOREST if h <= 3 else (ITEM_TENTS if h == 4 else ITEM_EMPTY)
			grid_map.set_cell_item(pcell, pdeco, ori_0)


func _add_asphalt_overlay(gx: int, gz: int, ch: String) -> void:
	var patch := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(OffroadConfig.TILE_SIZE * 0.86, OffroadConfig.TILE_SIZE * 0.86)
	patch.mesh = plane
	patch.position = _cell_to_world(gx, gz) + Vector3(0.0, 0.02, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.20, 0.24)
	mat.roughness = 0.72
	patch.material_override = mat
	add_child(patch)
	if ch in ["1", "2", "3", "4"]:
		var curb := MeshInstance3D.new()
		var cmesh := BoxMesh.new()
		cmesh.size = Vector3(OffroadConfig.TILE_SIZE * 0.22, 0.05, OffroadConfig.TILE_SIZE * 0.22)
		curb.mesh = cmesh
		var corner_offset := Vector3.ZERO
		match ch:
			"1": corner_offset = Vector3(1.0, 0.0, 1.0)
			"2": corner_offset = Vector3(-1.0, 0.0, 1.0)
			"3": corner_offset = Vector3(-1.0, 0.0, -1.0)
			"4": corner_offset = Vector3(1.0, 0.0, -1.0)
		curb.position = _cell_to_world(gx, gz) + corner_offset * (OffroadConfig.TILE_SIZE * 0.36) + Vector3(0.0, 0.025, 0.0)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.88, 0.20, 0.20) if (gx + gz) % 2 == 0 else Color(0.94, 0.94, 0.94)
		curb.material_override = cmat
		add_child(curb)


func _add_wasteland_overlay(gx: int, gz: int, ch: String) -> void:
	var patch := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(OffroadConfig.TILE_SIZE * 0.86, OffroadConfig.TILE_SIZE * 0.86)
	patch.mesh = plane
	patch.position = _cell_to_world(gx, gz) + Vector3(0.0, 0.02, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.26, 0.21, 0.19)
	mat.roughness = 0.88
	patch.material_override = mat
	add_child(patch)
	if ch in ["1", "2", "3", "4"]:
		var pylon := MeshInstance3D.new()
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(0.8, 0.35, 0.8)
		pylon.mesh = pmesh
		var corner_offset := Vector3.ZERO
		match ch:
			"1": corner_offset = Vector3(1.0, 0.0, 1.0)
			"2": corner_offset = Vector3(-1.0, 0.0, 1.0)
			"3": corner_offset = Vector3(-1.0, 0.0, -1.0)
			"4": corner_offset = Vector3(1.0, 0.0, -1.0)
		pylon.position = _cell_to_world(gx, gz) + corner_offset * (OffroadConfig.TILE_SIZE * 0.36) + Vector3(0.0, 0.18, 0.0)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.95, 0.45, 0.10)
		pmat.emission_enabled = true
		pmat.emission = Color(0.95, 0.40, 0.05)
		pmat.emission_energy_multiplier = 1.4
		pylon.material_override = pmat
		add_child(pylon)

func _build_spawn_and_waypoints(data: Dictionary) -> void:
	spawn_positions.clear()
	if data.has("waypoints_world") and data.has("start_pos"):
		var base: Vector3 = data["start_pos"]
		var fwd := Vector3(sin(start_yaw), 0.0, cos(start_yaw))
		var right := Vector3(cos(start_yaw), 0.0, -sin(start_yaw))
		spawn_positions.append(base - fwd * 1.6 - right * 1.6)
		spawn_positions.append(base - fwd * 1.6 + right * 1.6)
		spawn_positions.append(base - fwd * 3.6 - right * 1.6)
		spawn_positions.append(base - fwd * 3.6 + right * 1.6)
		ai_waypoints.clear()
		for wp in data["waypoints_world"]:
			ai_waypoints.append(wp)
		pickup_spots.clear()
		for pc in data["pickup_cells"]:
			pickup_spots.append(_cell_to_world(pc.x, pc.y))
		return
	var sc: Vector2i = data["start_cell"]
	var base := _cell_to_world(sc.x, sc.y)
	var offsets := [
		Vector3(-1.4, 0.0, -1.6),
		Vector3(-1.4, 0.0, 1.6),
		Vector3(-3.2, 0.0, -1.6),
		Vector3(-3.2, 0.0, 1.6)
	]
	for off in offsets:
		spawn_positions.append(base + off)

	ai_waypoints.clear()
	for wp in data["waypoints_grid"]:
		ai_waypoints.append(_cell_to_world(wp.x, wp.y))

	pickup_spots.clear()
	for ps in data["pickup_cells"]:
		pickup_spots.append(_cell_to_world(ps.x, ps.y))

func _add_ramp_trigger(world_pos: Vector3, is_east_west: bool = true) -> void:
	var area = Area3D.new()
	area.collision_layer = 0
	area.collision_mask = OffroadConfig.COLLISION_LAYER_TRUCKS
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(5.5, 3.0, 7.5)
	col.shape = box
	col.position = world_pos + Vector3(0.0, 1.0, 0.0)
	area.add_child(col)
	area.body_entered.connect(func(b):
		if b is OffroadTruck:
			b.launch_ramp()
	)
	add_child(area)

	# Deutlich sichtbare 3D-Sprungschanze (Holz-/Warn-Rampenkeil + Pfeilstreifen)
	var ramp_vis = Node3D.new()
	ramp_vis.position = world_pos + Vector3(0.0, 0.05, 0.0)
	ramp_vis.rotation.y = 0.0 if is_east_west else PI * 0.5

	var base_mi = MeshInstance3D.new()
	var prism = PrismMesh.new()
	prism.left_to_right = 0.5
	prism.size = Vector3(4.6, 0.9, 6.2)
	base_mi.mesh = prism
	base_mi.position = Vector3(0.0, 0.45, 0.0)
	var rmat = StandardMaterial3D.new()
	rmat.albedo_color = Color(0.85, 0.52, 0.16)
	rmat.roughness = 0.75
	base_mi.material_override = rmat
	ramp_vis.add_child(base_mi)

	for stripe_z in [-1.8, 0.0, 1.8]:
		var stripe = MeshInstance3D.new()
		var sbox = BoxMesh.new()
		sbox.size = Vector3(4.7, 0.08, 0.75)
		stripe.mesh = sbox
		stripe.position = Vector3(0.0, 0.52, stripe_z)
		var smat = StandardMaterial3D.new()
		smat.albedo_color = Color(1.0, 0.9, 0.15)
		smat.emission_enabled = true
		smat.emission = Color(0.95, 0.8, 0.1)
		smat.emission_energy_multiplier = 0.45
		stripe.material_override = smat
		ramp_vis.add_child(stripe)

	add_child(ramp_vis)

func _build_surface_zones(data: Dictionary) -> void:
	if _surface_map.size() == 16384:
		return
	var show_vis := false
	var mud_col := Color(0.08, 0.08, 0.10, 0.90) if arena_mode == "badlands" else Color(0.28, 0.18, 0.10, 0.88)
	var water_col := Color(0.25, 0.88, 0.22, 0.78) if arena_mode == "badlands" else Color(0.18, 0.55, 0.85, 0.72)
	var oil_col := Color(0.04, 0.03, 0.06, 0.92)
	for mc in data["mud_cells"]:
		_create_surface_zone(_cell_to_world(mc.x, mc.y), OffroadConfig.SurfaceType.MUD, mud_col, show_vis)
	for wc in data["water_cells"]:
		_create_surface_zone(_cell_to_world(wc.x, wc.y), OffroadConfig.SurfaceType.WATER, water_col, show_vis)
	for oc in data.get("oil_cells", []):
		_create_surface_zone(_cell_to_world(oc.x, oc.y), OffroadConfig.SurfaceType.OIL, oil_col, show_vis)
	for sc in data.get("snow_cells", []):
		_create_surface_zone(_cell_to_world(sc.x, sc.y), OffroadConfig.SurfaceType.SNOW, Color(0.88, 0.92, 0.96, 0.6), show_vis)
	for ic in data.get("ice_cells", []):
		_create_surface_zone(_cell_to_world(ic.x, ic.y), OffroadConfig.SurfaceType.ICE, Color(0.68, 0.86, 0.96, 0.6), show_vis)
	for gc in data.get("grass_cells", []):
		_create_surface_zone(_cell_to_world(gc.x, gc.y), OffroadConfig.SurfaceType.GRASS, Color(0.2, 0.45, 0.2, 0.6), false)

func _create_surface_zone(world_pos: Vector3, surface_type: OffroadConfig.SurfaceType, color: Color, show_visual: bool = true) -> void:
	var area = Area3D.new()
	area.collision_layer = 0
	area.collision_mask = OffroadConfig.COLLISION_LAYER_TRUCKS
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(6.8, 3.0, 6.8)
	col.shape = box
	col.position = world_pos + Vector3(0.0, 1.0, 0.0)
	area.add_child(col)

	if show_visual:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = color
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if surface_type == OffroadConfig.SurfaceType.OIL:
			mat.roughness = 0.08
			mat.metallic = 0.55
		elif surface_type == OffroadConfig.SurfaceType.WATER:
			mat.roughness = 0.2
		else:
			mat.roughness = 0.95
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(int(world_pos.x * 10.0), int(world_pos.z * 10.0)))
		for lobe in range(3):
			var patch = MeshInstance3D.new()
			var cyl = CylinderMesh.new()
			var rad := rng.randf_range(2.2, 3.4)
			cyl.top_radius = rad
			cyl.bottom_radius = rad
			cyl.height = 0.05
			patch.mesh = cyl
			patch.scale = Vector3(rng.randf_range(0.85, 1.2), 1.0, rng.randf_range(0.85, 1.2))
			var off_x := 0.0 if lobe == 0 else rng.randf_range(-1.4, 1.4)
			var off_z := 0.0 if lobe == 0 else rng.randf_range(-1.4, 1.4)
			patch.position = world_pos + Vector3(off_x, 0.038 + lobe * 0.002, off_z)
			patch.material_override = mat
			add_child(patch)

	area.body_entered.connect(func(b):
		if b is OffroadTruck:
			b.current_surface = surface_type
	)
	area.body_exited.connect(func(b):
		if b is OffroadTruck and b.current_surface == surface_type:
			b.current_surface = b.base_surface
	)
	add_child(area)

func _build_checkpoints(data: Dictionary) -> void:
	if data.has("checkpoints_world"):
		var wcps: Array = data["checkpoints_world"]
		for i in range(wcps.size()):
			var cfg: Dictionary = wcps[i]
			var cp := Area3D.new()
			cp.collision_layer = OffroadConfig.COLLISION_LAYER_CHECKPOINTS
			cp.collision_mask = OffroadConfig.COLLISION_LAYER_TRUCKS
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			var gate_len := float(cfg.get("length", 14.0))
			box.size = Vector3(3.2, 4.0, gate_len)
			col.shape = box
			col.position = Vector3(0.0, 1.5, 0.0)
			cp.position = cfg["pos"]
			cp.rotation.y = float(cfg.get("yaw", 0.0))
			cp.add_child(col)
			var cp_idx := i
			cp.body_entered.connect(func(b):
				if b is OffroadTruck:
					b.trigger_checkpoint(cp_idx)
			)
			add_child(cp)
			_add_checkpoint_marker(cp.position, cp.rotation.y, gate_len, cp_idx == wcps.size() - 1)
		return
	var cps: Array = data["checkpoints_grid"]
	for i in range(cps.size()):
		var cfg: Dictionary = cps[i]
		var cp = Area3D.new()
		cp.collision_layer = OffroadConfig.COLLISION_LAYER_CHECKPOINTS
		cp.collision_mask = OffroadConfig.COLLISION_LAYER_TRUCKS
		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = cfg["size"]
		col.shape = box
		col.position = _cell_to_world(cfg["cell"].x, cfg["cell"].y) + Vector3(0.0, 1.5, 0.0)
		cp.add_child(col)

		var cp_idx = i
		cp.body_entered.connect(func(b):
			if b is OffroadTruck:
				b.trigger_checkpoint(cp_idx)
		)
		add_child(cp)
		var gsz: Vector3 = cfg["size"]
		var is_ew := gsz.x >= gsz.z
		_add_checkpoint_marker(_cell_to_world(cfg["cell"].x, cfg["cell"].y), PI * 0.5 if is_ew else 0.0, minf(9.0, maxf(gsz.x, gsz.z)), cp_idx == 3)

func _add_checkpoint_marker(pos: Vector3, yaw: float, span: float, is_finish: bool) -> void:
	var center_gh := get_ground_height(pos)
	var marker := Node3D.new()
	marker.position = Vector3(pos.x, center_gh, pos.z)
	marker.rotation.y = yaw

	var z_axis := Vector3(sin(yaw), 0.0, cos(yaw))
	var h_neg := get_ground_height(pos - z_axis * (span * 0.425))
	var h_pos := get_ground_height(pos + z_axis * (span * 0.425))

	var col_rgb := Color(1.0, 0.82, 0.22) if is_finish else Color(0.28, 0.85, 1.0)
	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = Color(col_rgb.r, col_rgb.g, col_rgb.b, 0.55)
	strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	strip_mat.render_priority = 10
	strip_mat.emission_enabled = true
	strip_mat.emission = col_rgb
	strip_mat.emission_energy_multiplier = 0.65

	var strip := MeshInstance3D.new()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.65, 0.04, span * 0.85)
	strip.mesh = smesh
	strip.position = Vector3(0.0, maxf(center_gh, (h_neg + h_pos) * 0.5) - center_gh + 0.06, 0.0)
	strip.rotation.x = -atan2(h_pos - h_neg, maxf(0.5, span * 0.85))
	strip.material_override = strip_mat
	marker.add_child(strip)

	var pylon_mat := StandardMaterial3D.new()
	pylon_mat.albedo_color = col_rgb
	pylon_mat.emission_enabled = true
	pylon_mat.emission = col_rgb
	pylon_mat.emission_energy_multiplier = 0.8
	var half_span := span * 0.44
	for side_z: float in [-half_span, half_span]:
		var pylon := MeshInstance3D.new()
		var pmesh := CylinderMesh.new()
		pmesh.top_radius = 0.16
		pmesh.bottom_radius = 0.22
		pmesh.height = 0.65
		pylon.mesh = pmesh
		var pylon_gh := get_ground_height(pos + z_axis * side_z)
		pylon.position = Vector3(0.0, pylon_gh - center_gh + 0.32, side_z)
		pylon.material_override = pylon_mat
		marker.add_child(pylon)

	add_child(marker)

func _compute_road_bounds(rows: Array) -> void:
	var min_x := grid_width
	var max_x := -1
	var min_z := grid_height
	var max_z := -1
	for gz in range(rows.size()):
		var row_str: String = rows[gz]
		for gx in range(row_str.length()):
			if _is_road_char(row_str[gx]):
				min_x = mini(min_x, gx)
				max_x = maxi(max_x, gx)
				min_z = mini(min_z, gz)
				max_z = maxi(max_z, gz)
	if max_x >= min_x and max_z >= min_z:
		_road_bounds = Rect2(min_x, min_z, max_x - min_x + 1, max_z - min_z + 1)
	else:
		_road_bounds = Rect2(0, 0, grid_width, grid_height)


func get_camera_focus() -> Vector3:
	var cx := (_road_bounds.position.x + _road_bounds.size.x * 0.5) * OffroadConfig.TILE_SIZE
	var cz := (_road_bounds.position.y + _road_bounds.size.y * 0.5) * OffroadConfig.TILE_SIZE - 0.5
	return Vector3(cx, 0.0, cz)

func get_camera_position() -> Vector3:
	var focus := get_camera_focus()
	var road_w := _road_bounds.size.x * OffroadConfig.TILE_SIZE
	var road_h := _road_bounds.size.y * OffroadConfig.TILE_SIZE
	var span := maxf(road_w / 1.72, road_h * 1.12) if is_landmap_track else maxf(road_w / 1.55, road_h * 1.24)
	return focus + Vector3(0.0, span * 1.18, span * 0.48)

func _spawn_initial_pickups() -> void:
	for i in range(mini(3, pickup_spots.size())):
		var ptype := OffroadPickup.PickupType.CASH if i % 2 == 0 else OffroadPickup.PickupType.NITRO
		spawn_pickup(pickup_spots[i], ptype)

func _process(delta: float) -> void:
	if _marks_dirty and _mark_texture and _mark_image:
		_mark_upload_timer += delta
		if _mark_upload_timer >= 0.05:
			_mark_upload_timer = 0.0
			_marks_dirty = false
			_mark_texture.update(_mark_image)
	if not _shortcut_gates.is_empty():
		_gate_timer = fmod(_gate_timer + delta, 6.0)
		var should_open := (_gate_timer < 3.5)
		for g in _shortcut_gates:
			if bool(g["open"]) == should_open:
				continue
			g["open"] = should_open
			var body: StaticBody3D = g["body"]
			var bar: MeshInstance3D = g["bar"]
			var mat: StandardMaterial3D = g["mat"]
			body.collision_layer = 0 if should_open else OffroadConfig.COLLISION_LAYER_WORLD
			bar.position.y = float(g["base_y"]) + (2.2 if should_open else 0.75)
			var col := Color(0.15, 0.90, 0.30) if should_open else Color(0.95, 0.20, 0.15)
			mat.albedo_color = col
			mat.emission = col
	pickup_spawn_timer += delta
	if pickup_spawn_timer >= 6.0:
		pickup_spawn_timer = 0.0
		_spawn_random_pickup()

func _spawn_random_pickup() -> void:
	if not pickup_container or pickup_container.get_child_count() >= 5 or pickup_spots.is_empty():
		return
	var pos = pickup_spots[randi() % pickup_spots.size()]
	var ptype = OffroadPickup.PickupType.CASH if randf() < 0.65 else OffroadPickup.PickupType.NITRO
	spawn_pickup(pos, ptype)

func _render_landmap_image(landmap_img: Image) -> void:
	if not landmap_img:
		return
	var total_w := grid_width * OffroadConfig.TILE_SIZE
	var total_h := grid_height * OffroadConfig.TILE_SIZE
	var noisy_img := landmap_img.duplicate() as Image
	noisy_img.resize(noisy_img.get_width() * 2, noisy_img.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	_apply_micro_noise_to_image(noisy_img, 0.045)
	_feather_image_edges(noisy_img, 18)
	var ltex := ImageTexture.create_from_image(noisy_img)
	var lmesh := MeshInstance3D.new()
	lmesh.name = "GenerallyLandmap"
	if _heightmap_m.size() == 4096:
		lmesh.mesh = _build_heightmap_mesh(total_w, total_h, 0.015)
	else:
		var pmesh := PlaneMesh.new()
		pmesh.size = Vector2(total_w, total_h)
		lmesh.mesh = pmesh
		lmesh.position = Vector3(total_w * 0.5, 0.015, total_h * 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ltex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.92
	lmesh.material_override = mat
	add_child(lmesh)

func _build_generally_track(data: Dictionary) -> void:
	var total_w := grid_width * OffroadConfig.TILE_SIZE
	var total_h := grid_height * OffroadConfig.TILE_SIZE
	_render_landmap_image(data.get("landmap_image"))

	# Invisible screen-edge perimeter colliders (no visible artificial frame)
	var body := StaticBody3D.new()
	body.name = "GenerallyPerimeterWalls"
	body.collision_layer = OffroadConfig.COLLISION_LAYER_WORLD
	body.collision_mask = 0
	var walls := [
		[Vector3(total_w * 0.5, 0.32, 0.35), Vector3(total_w, 0.65, 0.7)],
		[Vector3(total_w * 0.5, 0.32, total_h - 0.35), Vector3(total_w, 0.65, 0.7)],
		[Vector3(0.35, 0.32, total_h * 0.5), Vector3(0.7, 0.65, total_h)],
		[Vector3(total_w - 0.35, 0.32, total_h * 0.5), Vector3(0.7, 0.65, total_h)]
	]
	for w in walls:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(w[1].x, 2.5, w[1].z)
		col.shape = box
		col.position = Vector3(w[0].x, 1.25, w[0].z)
		body.add_child(col)
	add_child(body)

	_spawn_generally_entities(data.get("gr_entities", []))
	if data.has("start_pos"):
		_add_generally_start_banner(data["start_pos"], float(data.get("start_yaw", 0.0)))

func _add_generally_start_banner(pos: Vector3, yaw: float) -> void:
	var gh := get_ground_height(pos)
	var banner := Node3D.new()
	banner.position = Vector3(pos.x, gh, pos.z)
	banner.rotation.y = yaw
	var strip := MeshInstance3D.new()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(8.5, 0.04, 1.0)
	strip.mesh = smesh
	strip.position = Vector3(0.0, 0.03, 0.0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.95, 0.95, 0.95)
	strip.material_override = smat
	banner.add_child(strip)
	for side_x in [-4.5, 4.5]:
		var post := MeshInstance3D.new()
		var pmesh := CylinderMesh.new()
		pmesh.top_radius = 0.22
		pmesh.bottom_radius = 0.25
		pmesh.height = 3.2
		post.mesh = pmesh
		post.position = Vector3(side_x, 1.6, 0.0)
		banner.add_child(post)
	var top_bar := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(9.4, 0.65, 0.25)
	top_bar.mesh = bmesh
	top_bar.position = Vector3(0.0, 3.1, 0.0)
	top_bar.material_override = smat
	banner.add_child(top_bar)
	add_child(banner)

func _make_flat_mat(col: Color, rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m

func _spawn_generally_entities(entities: Array) -> void:
	if entities.is_empty():
		return
	var obs_body := StaticBody3D.new()
	obs_body.name = "GenerallyEntities"
	obs_body.collision_layer = OffroadConfig.COLLISION_LAYER_WORLD
	obs_body.collision_mask = 0

	var is_badlands := (arena_mode == "badlands")
	var is_sprint := (arena_mode == "sprint")
	var is_rally := (arena_mode == "rally")
	var is_snow := (arena_biome == "snow")
	var is_desert := (arena_biome == "desert")

	# Shared materials per Grundcharakter & Biome
	var trunk_mat := _make_flat_mat(Color(0.36, 0.24, 0.14), 0.92)
	var foliage_a := _make_flat_mat(
		Color(0.76, 0.85, 0.92) if is_snow else (Color(0.54, 0.50, 0.26) if is_desert else (Color(0.46, 0.48, 0.22) if is_badlands else (Color(0.14, 0.42, 0.18) if is_sprint else (Color(0.13, 0.36, 0.17) if is_rally else Color(0.22, 0.44, 0.18))))),
		0.88
	)
	var foliage_b := _make_flat_mat(
		Color(0.90, 0.94, 0.98) if is_snow else (Color(0.68, 0.56, 0.34) if is_desert else (Color(0.55, 0.42, 0.24) if is_badlands else (Color(0.18, 0.50, 0.22) if is_sprint else (Color(0.17, 0.44, 0.20) if is_rally else Color(0.28, 0.52, 0.22))))),
		0.88
	)
	var wall_mat := _make_flat_mat(
		Color(0.54, 0.32, 0.20) if is_badlands else (Color(0.85, 0.20, 0.18) if is_sprint else (Color(0.48, 0.36, 0.24) if is_rally else Color(0.68, 0.66, 0.62))),
		0.82
	)
	var wall_accent := _make_flat_mat(Color(0.92, 0.92, 0.92) if is_sprint else Color(0.34, 0.24, 0.16), 0.80)
	var bldg_body_mat := _make_flat_mat(
		Color(0.84, 0.72, 0.54) if is_desert else (Color(0.44, 0.32, 0.26) if is_badlands else (Color(0.84, 0.86, 0.88) if is_sprint else (Color(0.88, 0.84, 0.76) if is_rally else Color(0.78, 0.76, 0.72)))),
		0.78
	)
	var bldg_roof_mat := _make_flat_mat(
		Color(0.86, 0.90, 0.95) if is_snow else (Color(0.62, 0.42, 0.26) if is_desert else (Color(0.30, 0.20, 0.16) if is_badlands else (Color(0.16, 0.34, 0.72) if is_sprint else (Color(0.68, 0.22, 0.18) if is_rally else Color(0.80, 0.26, 0.18))))),
		0.75
	)

	# Shared primitive meshes
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.30
	trunk_mesh.height = 1.4
	var cone_low := CylinderMesh.new()
	cone_low.top_radius = 0.15
	cone_low.bottom_radius = 1.45
	cone_low.height = 2.2
	cone_low.radial_segments = 7
	var cone_high := CylinderMesh.new()
	cone_high.top_radius = 0.0
	cone_high.bottom_radius = 1.05
	cone_high.height = 1.8
	cone_high.radial_segments = 7
	var crown_sphere := SphereMesh.new()
	crown_sphere.radius = 1.25
	crown_sphere.height = 2.2
	crown_sphere.radial_segments = 8
	crown_sphere.rings = 5
	var bush_sphere := SphereMesh.new()
	bush_sphere.radius = 1.15
	bush_sphere.height = 1.4
	bush_sphere.radial_segments = 7
	bush_sphere.rings = 4
	var hedge_box := BoxMesh.new()
	hedge_box.size = Vector3(2.2, 1.1, 1.4)

	for ent in entities:
		var etype: String = str(ent.get("type", "tree"))
		var pos_raw: Vector3 = ent["pos"]
		var pos := Vector3(pos_raw.x, get_ground_height(pos_raw), pos_raw.z)
		var yaw := fmod(pos.x * 1.3 + pos.z * 0.7, TAU)
		var sc := 0.85 + fmod(absf(pos.x * 0.19 + pos.z * 0.31), 0.35)

		if etype == "tree":
			var col := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 1.15
			cyl.height = 3.5
			col.shape = cyl
			col.position = pos + Vector3(0.0, 1.75, 0.0)
			obs_body.add_child(col)

			var root_n := Node3D.new()
			root_n.position = pos
			root_n.rotation.y = yaw
			root_n.scale = Vector3(sc, sc, sc)
			if is_badlands:
				var stem := MeshInstance3D.new()
				var sm := CylinderMesh.new()
				sm.top_radius = 0.28
				sm.bottom_radius = 0.34
				sm.height = 2.8
				stem.mesh = sm
				stem.position = Vector3(0.0, 1.4, 0.0)
				stem.material_override = foliage_a
				root_n.add_child(stem)
			elif is_sprint:
				var tr := MeshInstance3D.new()
				tr.mesh = trunk_mesh
				tr.position = Vector3(0.0, 0.7, 0.0)
				tr.material_override = trunk_mat
				root_n.add_child(tr)
				var cr := MeshInstance3D.new()
				cr.mesh = crown_sphere
				cr.position = Vector3(0.0, 2.2, 0.0)
				cr.material_override = foliage_a
				root_n.add_child(cr)
			else:
				var tr := MeshInstance3D.new()
				tr.mesh = trunk_mesh
				tr.position = Vector3(0.0, 0.7, 0.0)
				tr.material_override = trunk_mat
				root_n.add_child(tr)
				var c1 := MeshInstance3D.new()
				c1.mesh = cone_low
				c1.position = Vector3(0.0, 2.0, 0.0)
				c1.material_override = foliage_a
				root_n.add_child(c1)
				var c2 := MeshInstance3D.new()
				c2.mesh = cone_high
				c2.position = Vector3(0.0, 3.2, 0.0)
				c2.material_override = foliage_b
				root_n.add_child(c2)
			add_child(root_n)
		elif etype == "bush":
			var col := CollisionShape3D.new()
			var sph := SphereShape3D.new()
			sph.radius = 1.1
			col.shape = sph
			col.position = pos + Vector3(0.0, 0.8, 0.0)
			obs_body.add_child(col)

			var bush := MeshInstance3D.new()
			bush.mesh = hedge_box if is_sprint else bush_sphere
			bush.position = pos + Vector3(0.0, 0.55, 0.0)
			bush.rotation.y = yaw
			bush.material_override = foliage_b
			add_child(bush)
		elif etype == "wall":
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.8, 2.5, 1.8)
			col.shape = box
			col.position = pos + Vector3(0.0, 1.25, 0.0)
			obs_body.add_child(col)

			var wmesh := MeshInstance3D.new()
			var wbox := BoxMesh.new()
			wbox.size = Vector3(1.8, 1.35 if is_badlands else 0.95, 1.8)
			wmesh.mesh = wbox
			wmesh.position = pos + Vector3(0.0, wbox.size.y * 0.5, 0.0)
			wmesh.rotation.y = yaw if is_badlands else 0.0
			wmesh.material_override = wall_mat if int(pos.x + pos.z) % 2 == 0 or not is_sprint else wall_accent
			add_child(wmesh)
		else:
			var is_stand := (etype == "grandstand")
			var sz := Vector3(5.0, 2.6, 3.6) if is_stand else Vector3(3.6, 2.1, 3.2)
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(sz.x, 3.0, sz.z)
			col.shape = box
			col.position = pos + Vector3(0.0, 1.5, 0.0)
			obs_body.add_child(col)

			var bnode := Node3D.new()
			bnode.position = pos
			bnode.rotation.y = yaw if is_badlands else 0.0
			var base_m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(sz.x, sz.y * 0.72, sz.z)
			base_m.mesh = bm
			base_m.position = Vector3(0.0, bm.size.y * 0.5, 0.0)
			base_m.material_override = bldg_body_mat
			bnode.add_child(base_m)

			var roof_m := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(sz.x + 0.35, 0.42, sz.z + 0.35)
			roof_m.mesh = rm
			roof_m.position = Vector3(0.0, bm.size.y + 0.21, 0.0)
			roof_m.material_override = bldg_roof_mat
			bnode.add_child(roof_m)
			add_child(bnode)

	add_child(obs_body)

func _build_grid_scenery(rows: Array) -> void:
	var entities: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(arena_name)
	for gz in range(rows.size()):
		var row_str: String = rows[gz]
		for gx in range(row_str.length()):
			if row_str[gx] != ".":
				continue
			# Place 1-2 props inside empty '.' cells (away from road borders)
			var count := 2 if rng.randf() < 0.45 else 1
			for _p in range(count):
				var wx := (float(gx) + rng.randf_range(0.25, 0.75)) * OffroadConfig.TILE_SIZE
				var wz := (float(gz) + rng.randf_range(0.25, 0.75)) * OffroadConfig.TILE_SIZE
				var etype := "tree"
				if arena_mode == "sprint":
					etype = "grandstand" if rng.randf() < 0.28 else ("bush" if rng.randf() < 0.55 else "tree")
				elif arena_mode == "badlands":
					etype = "wall" if rng.randf() < 0.55 else "house"
				else:
					etype = "bush" if rng.randf() < 0.35 else "tree"
				entities.append({"type": etype, "pos": Vector3(wx, 0.0, wz)})
	_spawn_generally_entities(entities)

func _build_tire_mark_overlay() -> void:
	var w := maxi(64, grid_width * MARK_TEX_SCALE)
	var h := maxi(64, grid_height * MARK_TEX_SCALE)
	_mark_image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	_mark_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	_mark_texture = ImageTexture.create_from_image(_mark_image)

	var overlay := MeshInstance3D.new()
	overlay.name = "TireMarkOverlay"
	if _heightmap_m.size() == 4096:
		overlay.mesh = _build_heightmap_mesh(grid_width * OffroadConfig.TILE_SIZE, grid_height * OffroadConfig.TILE_SIZE, 0.036)
	else:
		var pmesh := PlaneMesh.new()
		pmesh.size = Vector2(grid_width * OffroadConfig.TILE_SIZE, grid_height * OffroadConfig.TILE_SIZE)
		overlay.mesh = pmesh
		overlay.position = Vector3(grid_width * 0.5 * OffroadConfig.TILE_SIZE, 0.032, grid_height * 0.5 * OffroadConfig.TILE_SIZE)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _mark_texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.95
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay.material_override = mat
	add_child(overlay)

func stamp_tire_mark(world_pos: Vector3, heading: float, intensity: float, surface: int) -> void:
	if not _mark_image:
		return
	var total_w := grid_width * OffroadConfig.TILE_SIZE
	var total_h := grid_height * OffroadConfig.TILE_SIZE
	if total_w <= 0.0 or total_h <= 0.0:
		return
	var alpha := clampf(intensity * 0.12, 0.025, 0.15)
	var col := Color(0.24, 0.16, 0.09, alpha)
	match surface:
		OffroadConfig.SurfaceType.ASPHALT:
			col = Color(0.05, 0.05, 0.06, alpha)
		OffroadConfig.SurfaceType.MUD:
			col = Color(0.18, 0.11, 0.05, minf(0.22, alpha + 0.04))
		OffroadConfig.SurfaceType.OIL:
			col = Color(0.03, 0.03, 0.04, minf(0.22, alpha + 0.04))
		OffroadConfig.SurfaceType.WASTELAND:
			col = Color(0.30, 0.16, 0.08, alpha)
		OffroadConfig.SurfaceType.GRASS:
			col = Color(0.22, 0.16, 0.08, alpha)

	var img_w := _mark_image.get_width()
	var img_h := _mark_image.get_height()
	var right := Vector3(cos(heading), 0.0, -sin(heading))
	var back := Vector3(-sin(heading), 0.0, -cos(heading))
	for side: float in [-0.72, 0.72]:
		var wp: Vector3 = world_pos + right * side + back * 0.95
		var px := int((wp.x / total_w) * img_w)
		var pz := int((wp.z / total_h) * img_h)
		if px >= 0 and px < img_w and pz >= 0 and pz < img_h:
			var existing := _mark_image.get_pixel(px, pz)
			var blended := existing.blend(col)
			blended.a = minf(0.32, blended.a)
			_mark_image.set_pixel(px, pz, blended)
	_marks_dirty = true

func _build_tire_stacks(data: Dictionary) -> void:
	var stacks: Array = data.get("tire_stacks", [])
	if stacks.is_empty():
		return
	var tire_scene := load("res://models/prop-tire-stack.glb") as PackedScene

	for sc in stacks:
		var raw_p := _cell_to_world(sc.x, sc.y)
		var pos := Vector3(raw_p.x, get_ground_height(raw_p) + 0.6, raw_p.z)
		var rb := RigidBody3D.new()
		rb.name = "TireStack"
		rb.position = pos
		rb.mass = 0.9
		rb.linear_damp = 2.8
		rb.angular_damp = 3.2
		rb.collision_layer = OffroadConfig.COLLISION_LAYER_WORLD
		rb.collision_mask = OffroadConfig.COLLISION_LAYER_WORLD | OffroadConfig.COLLISION_LAYER_TRUCKS

		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.75
		cyl.height = 1.2
		col.shape = cyl
		rb.add_child(col)

		if tire_scene:
			var tinst := tire_scene.instantiate()
			tinst.position = Vector3(0.0, -0.58, 0.0)
			rb.add_child(tinst)
		add_child(rb)

func _make_ground_noise_texture() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 1337
	noise.frequency = 0.14
	for y in range(128):
		for x in range(128):
			var v := clampf(1.0 + noise.get_noise_2d(float(x), float(y)) * 0.09, 0.85, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)

func _feather_image_edges(img: Image, margin_px: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var bg_col := img.get_pixel(mini(2, w - 1), mini(2, h - 1))
	for y in range(h):
		var dy := mini(y, h - 1 - y)
		for x in range(w):
			var dx := mini(x, w - 1 - x)
			var edge_d := mini(dx, dy)
			if edge_d < margin_px:
				var c := img.get_pixel(x, y)
				if absf(c.r - bg_col.r) + absf(c.g - bg_col.g) + absf(c.b - bg_col.b) < 0.22:
					c.a *= float(edge_d) / float(margin_px)
					img.set_pixel(x, y, c)

func _apply_micro_noise_to_image(img: Image, strength: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var noise := FastNoiseLite.new()
	noise.seed = 4242
	noise.frequency = 0.22
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			var n := noise.get_noise_2d(float(x), float(y)) * strength
			img.set_pixel(x, y, Color(clampf(c.r + n, 0.0, 1.0), clampf(c.g + n, 0.0, 1.0), clampf(c.b + n, 0.0, 1.0), c.a))

func get_ground_height(world_pos: Vector3) -> float:
	if _heightmap_m.size() != 4096:
		return 0.0
	var total_w := float(grid_width) * OffroadConfig.TILE_SIZE
	var total_h := float(grid_height) * OffroadConfig.TILE_SIZE
	if total_w <= 0.0 or total_h <= 0.0:
		return 0.0
	var fx := clampf((world_pos.x / total_w) * 63.0, 0.0, 63.0)
	var fz := clampf((world_pos.z / total_h) * 63.0, 0.0, 63.0)
	var x0 := int(floor(fx))
	var x1 := mini(63, x0 + 1)
	var z0 := int(floor(fz))
	var z1 := mini(63, z0 + 1)
	var tx := fx - float(x0)
	var tz := fz - float(z0)
	var h00 := _heightmap_m[z0 * 64 + x0]
	var h10 := _heightmap_m[z0 * 64 + x1]
	var h01 := _heightmap_m[z1 * 64 + x0]
	var h11 := _heightmap_m[z1 * 64 + x1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

func is_water_at(world_pos: Vector3) -> bool:
	if _water_y <= -50.0 or _heightmap_m.size() != 4096:
		return false
	return get_ground_height(world_pos) <= _water_y + 0.08

func get_surface_at(world_pos: Vector3) -> int:
	if _surface_map.size() != 16384:
		return -1
	var total_w := float(grid_width) * OffroadConfig.TILE_SIZE
	var total_h := float(grid_height) * OffroadConfig.TILE_SIZE
	if total_w <= 0.0 or total_h <= 0.0:
		return -1
	var sx := clampi(int((world_pos.x / total_w) * 128.0), 0, 127)
	var sy := clampi(int((world_pos.z / total_h) * 128.0), 0, 127)
	return int(_surface_map[sy * 128 + sx])

func get_ground_slope(world_pos: Vector3, heading: float) -> float:
	if _heightmap_m.size() != 4096:
		return 0.0
	var fwd := Vector3(sin(heading), 0.0, cos(heading))
	var h_ahead := get_ground_height(world_pos + fwd * 1.5)
	var h_behind := get_ground_height(world_pos - fwd * 1.5)
	return (h_ahead - h_behind) / 3.0

func _build_heightmap_mesh(total_w: float, total_h: float, y_offset: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for gz in range(63):
		for gx in range(63):
			var u0 := float(gx) / 63.0
			var u1 := float(gx + 1) / 63.0
			var v0 := float(gz) / 63.0
			var v1 := float(gz + 1) / 63.0
			var p00 := Vector3(u0 * total_w, _heightmap_m[gz * 64 + gx] + y_offset, v0 * total_h)
			var p10 := Vector3(u1 * total_w, _heightmap_m[gz * 64 + (gx + 1)] + y_offset, v0 * total_h)
			var p01 := Vector3(u0 * total_w, _heightmap_m[(gz + 1) * 64 + gx] + y_offset, v1 * total_h)
			var p11 := Vector3(u1 * total_w, _heightmap_m[(gz + 1) * 64 + (gx + 1)] + y_offset, v1 * total_h)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()

func spawn_pickup(pos: Vector3, type: OffroadPickup.PickupType) -> OffroadPickup:
	var item = OffroadPickup.new(type)
	item.position = Vector3(pos.x, get_ground_height(pos), pos.z)
	pickup_container.add_child(item)
	return item
