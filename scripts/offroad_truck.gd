class_name OffroadTruck
extends CharacterBody3D

const OffroadConfig = preload("res://scripts/offroad_config.gd")
const OffroadPickup = preload("res://scripts/pickup.gd")

signal lap_completed(truck: OffroadTruck, lap: int)
signal race_finished(truck: OffroadTruck, rank: int)
signal checkpoint_passed(truck: OffroadTruck, cp_index: int)
signal checkpoint_missed(truck: OffroadTruck, cp_index: int)
signal bump_occurred(force: float, pos: Vector3)
signal pickup_collected_sfx(pickup_type: int)
signal tire_mark_requested(world_pos: Vector3, heading: float, intensity: float, surface: int)

enum ControlType {
	HUMAN_KB1,
	HUMAN_KB2,
	GAMEPAD_0,
	GAMEPAD_1,
	GAMEPAD_2,
	GAMEPAD_3,
	AI_BOT,
	OFF
}

@export var truck_id: int = 0
@export var is_ai: bool = false
var control_type: ControlType = ControlType.HUMAN_KB1
var bot_difficulty: float = 1.0
var player_name: String = "TRUCK"

var truck_color: Color = Color.RED
var truck_name: String = "TRUCK"

# Vehicle Kinematics (XZ-Ebene; yaw = 0 bedeutet +Z lokal nach vorne)
var heading_angle: float = PI * 0.5
var current_speed: float = 0.0
var drift_velocity: Vector2 = Vector2.ZERO
var steer_input_visual: float = 0.0
var lateral_slip_ratio: float = 0.0

# Z-Elevation Jump Physics (Y-Achse)
var z_height: float = 0.0
var z_velocity: float = 0.0

# Surface State
var base_surface: OffroadConfig.SurfaceType = OffroadConfig.SurfaceType.DIRT
var current_surface: OffroadConfig.SurfaceType = OffroadConfig.SurfaceType.DIRT
var _in_water: bool = false

# Nitro & Badlands Weapon State
var nitro_active: bool = false
var nitro_timer: float = 0.0
var nitros_remaining: int = OffroadConfig.STARTING_NITROS
var weapons_enabled: bool = false
var ammo_remaining: int = 0
var weapon_cooldown: float = 0.0
var stun_timer: float = 0.0
var _active_bolts: Array[Dictionary] = []

# Cash & Upgrades
var cash: int = 15000
var upgrades: Dictionary = {
	"shocks": 1,
	"tires": 1,
	"accel": 1,
	"top_speed": 1
}

# Race Progress
var current_lap: int = 1
var next_checkpoint: int = 0
var has_finished: bool = false
var finish_rank: int = 0
var is_race_frozen: bool = true

# Visual Nodes (Kenney 3D)
var shadow_mesh: MeshInstance3D
var visual_pivot: Node3D
var model_root: Node3D
var wheel_fl: Node3D
var wheel_fr: Node3D
var wheel_bl: Node3D
var wheel_br: Node3D
var smoke_particles: GPUParticles3D
var nitro_particles: GPUParticles3D
var splash_particles: GPUParticles3D

const BOOST_TRAIL_SHADER := preload("res://assets/shaders/boost_trail.gdshader")
var _trail_inst: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_points: Array[Dictionary] = []

# AI Navigation
var ai_waypoints: Array[Vector3] = []
var ai_waypoint_index: int = 0
var ai_lane_offset: float = 0.0
var _stuck_timer: float = 0.0
var _reverse_recovery_timer: float = 0.0
var _stuck_recoveries: int = 0
var other_trucks: Array = []
var pickup_container: Node3D
var track_ref: Node = null
var vehicle_mode: String = "offroad"

func _init(id: int = 0, ai: bool = false) -> void:
	truck_id = id
	is_ai = ai
	control_type = ControlType.AI_BOT if ai else ControlType.HUMAN_KB1
	ai_lane_offset = (float(id) - 1.5) * 1.1
	if truck_id >= 0 and truck_id < OffroadConfig.TRUCK_COLORS.size():
		truck_color = OffroadConfig.TRUCK_COLORS[truck_id]
		truck_name = OffroadConfig.TRUCK_NAMES[truck_id]
		player_name = truck_name

func _ready() -> void:
	collision_layer = OffroadConfig.COLLISION_LAYER_TRUCKS
	collision_mask = OffroadConfig.COLLISION_LAYER_WORLD | OffroadConfig.COLLISION_LAYER_TRUCKS

	var col = CollisionShape3D.new()
	var capsule = BoxShape3D.new()
	capsule.size = Vector3(1.3, 1.0, 2.2)
	col.shape = capsule
	col.position = Vector3(0.0, 0.55, 0.0)
	add_child(col)

	_setup_visuals()

func set_control_type(ctype: ControlType) -> void:
	control_type = ctype
	is_ai = (ctype == ControlType.AI_BOT)
	visible = (ctype != ControlType.OFF)
	if ctype == ControlType.OFF:
		collision_layer = 0
		collision_mask = 0
	else:
		collision_layer = OffroadConfig.COLLISION_LAYER_TRUCKS
		collision_mask = OffroadConfig.COLLISION_LAYER_WORLD | OffroadConfig.COLLISION_LAYER_TRUCKS

func _setup_visuals() -> void:
	# 1. Bodenschatten
	shadow_mesh = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 1.05
	cyl.bottom_radius = 1.05
	cyl.height = 0.02
	shadow_mesh.mesh = cyl
	shadow_mesh.position = Vector3(0.0, 0.03, 0.0)
	var smat = StandardMaterial3D.new()
	smat.albedo_color = Color(0.0, 0.0, 0.0, 0.35)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mesh.material_override = smat
	add_child(shadow_mesh)

	# 2. Visual Pivot (wird bei Sprüngen angehoben)
	visual_pivot = Node3D.new()
	add_child(visual_pivot)

	_rebuild_vehicle_mesh(vehicle_mode)

	# 3. Staub- & Nitro-Partikel
	smoke_particles = _create_particles(Color(0.65, 0.52, 0.36, 0.55), 0.35, 18)
	smoke_particles.position = Vector3(0.0, 0.15, -0.9)
	visual_pivot.add_child(smoke_particles)

	nitro_particles = _create_particles(Color(0.2, 0.85, 1.0, 0.85), 0.45, 24)
	nitro_particles.position = Vector3(0.0, 0.35, -1.1)
	nitro_particles.emitting = false
	visual_pivot.add_child(nitro_particles)

	_trail_mesh = ImmediateMesh.new()
	_trail_inst = MeshInstance3D.new()
	_trail_inst.mesh = _trail_mesh
	_trail_inst.top_level = true
	var tmat := ShaderMaterial.new()
	tmat.shader = BOOST_TRAIL_SHADER
	_trail_inst.material_override = tmat
	add_child(_trail_inst)

	splash_particles = _create_particles(Color(0.65, 0.88, 1.0, 0.85), 0.42, 26)
	splash_particles.position = Vector3(0.0, 0.18, -0.4)
	var splash_mat := splash_particles.process_material as ParticleProcessMaterial
	splash_mat.direction = Vector3(0.0, 0.9, -0.4)
	splash_mat.spread = 48.0
	splash_mat.initial_velocity_min = 2.5
	splash_mat.initial_velocity_max = 5.5
	splash_mat.gravity = Vector3(0.0, -9.8, 0.0)
	visual_pivot.add_child(splash_particles)

func _update_nitro_trail(_delta: float) -> void:
	if not _trail_mesh or not is_inside_tree():
		return
	if nitro_active:
		var fwd := Vector3(sin(heading_angle), 0.0, cos(heading_angle))
		var right := Vector3(cos(heading_angle), 0.0, -sin(heading_angle))
		var rear := global_position - fwd * 0.95 + Vector3(0.0, 0.28 + z_height, 0.0)
		if _trail_points.is_empty() or rear.distance_to(_trail_points[-1]["pos"]) > 0.18:
			_trail_points.append({"pos": rear, "right": right})
			if _trail_points.size() > 18:
				_trail_points.pop_front()
	elif not _trail_points.is_empty():
		_trail_points.pop_front()

	_trail_mesh.clear_surfaces()
	if _trail_points.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _trail_points.size()
	for i in range(n):
		var u := float(i) / float(n - 1)
		var pt: Vector3 = _trail_points[i]["pos"]
		var rvec: Vector3 = _trail_points[i]["right"] * (0.14 + 0.24 * u)
		_trail_mesh.surface_set_uv(Vector2(u, 0.0))
		_trail_mesh.surface_add_vertex(pt - rvec)
		_trail_mesh.surface_set_uv(Vector2(u, 1.0))
		_trail_mesh.surface_add_vertex(pt + rvec)
	_trail_mesh.surface_end()


func _create_particles(col: Color, pscale: float, amount: int) -> GPUParticles3D:
	var p = GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.45
	p.emitting = false
	var mat = ParticleProcessMaterial.new()
	mat.direction = Vector3(0.0, 0.4, -1.0)
	mat.spread = 22.0
	mat.initial_velocity_min = 1.5
	mat.initial_velocity_max = 3.5
	mat.gravity = Vector3(0.0, -2.0, 0.0)
	mat.scale_min = pscale * 0.6
	mat.scale_max = pscale
	mat.color = col
	p.process_material = mat

	var quad = QuadMesh.new()
	var qmat = StandardMaterial3D.new()
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.vertex_color_use_as_albedo = true
	var smoke_tex = load("res://sprites/smoke.png") as Texture2D
	if smoke_tex:
		qmat.albedo_texture = smoke_tex
	quad.material = qmat
	p.draw_pass_1 = quad
	return p

func get_effective_accel() -> float:
	var lvl = upgrades.get("accel", 1)
	return OffroadConfig.BASE_ACCEL * (1.0 + (lvl - 1) * 0.18)

func get_effective_max_speed() -> float:
	var lvl = upgrades.get("top_speed", 1)
	return OffroadConfig.BASE_MAX_SPEED * (1.0 + (lvl - 1) * 0.065)

func get_effective_grip() -> float:
	var lvl = upgrades.get("tires", 1)
	return minf(0.98, OffroadConfig.BASE_TIRE_GRIP + (lvl - 1) * 0.03)

func get_effective_shock_retention() -> float:
	var lvl = upgrades.get("shocks", 1)
	return minf(1.04, 0.42 + (lvl - 1) * 0.155)

func _physics_process(delta: float) -> void:
	_update_bolts(delta)
	if control_type == ControlType.OFF:
		return

	if has_finished or is_race_frozen:
		current_speed = move_toward(current_speed, 0.0, OffroadConfig.BASE_BRAKE_FORCE * delta)
		drift_velocity = drift_velocity.move_toward(Vector2.ZERO, OffroadConfig.BASE_BRAKE_FORCE * delta)
		_update_visuals(delta)
		return

	if weapon_cooldown > 0.0:
		weapon_cooldown = maxf(0.0, weapon_cooldown - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		current_speed = move_toward(current_speed, 0.0, OffroadConfig.BASE_BRAKE_FORCE * 0.6 * delta)
		heading_angle += 5.5 * delta
		var stun_vel := Vector2(sin(heading_angle), cos(heading_angle)) * current_speed
		velocity = Vector3(stun_vel.x, 0.0, stun_vel.y)
		move_and_slide()
		_update_visuals(delta)
		return

	var throttle := 0.0
	var steer := 0.0
	var wants_nitro := false

	if is_ai:
		var ai_ctrl = _process_ai(delta)
		throttle = ai_ctrl.x
		steer = ai_ctrl.y
		wants_nitro = ai_ctrl.z > 0.5
	else:
		var inp = _read_player_input()
		throttle = inp.x
		steer = inp.y
		wants_nitro = inp.z > 0.5

	steer_input_visual = steer

	if wants_nitro:
		if weapons_enabled:
			fire_weapon()
		elif nitros_remaining > 0 and not nitro_active:
			activate_nitro()

	if nitro_active:
		nitro_timer -= delta
		if nitro_timer <= 0.0:
			nitro_active = false
	_update_nitro_trail(delta)

	# Z-Elevation Sprungphysik (Y in 3D)
	if z_height > 0.0 or z_velocity > 0.0:
		z_height += z_velocity * delta
		z_velocity -= OffroadConfig.GRAVITY_Z * delta
		if z_height <= 0.0:
			z_height = 0.0
			z_velocity = 0.0
			var retention = get_effective_shock_retention()
			current_speed *= retention

	# Surface Modifiers
	var surface_drag := 1.0
	var surface_grip_mult := 1.0
	var tire_offroad_bonus := float(upgrades.get("tires", 1) - 1) * 0.06
	_in_water = false
	if z_height <= 0.05:
		var effective_surface := current_surface
		if track_ref != null and track_ref.has_method("get_surface_at"):
			var surf_override: int = track_ref.get_surface_at(global_position)
			if surf_override >= 0:
				effective_surface = surf_override as OffroadConfig.SurfaceType
		if track_ref != null and track_ref.has_method("is_water_at") and track_ref.is_water_at(global_position):
			effective_surface = OffroadConfig.SurfaceType.WATER
		_in_water = (effective_surface == OffroadConfig.SurfaceType.WATER)
		match effective_surface:
			OffroadConfig.SurfaceType.MUD:
				surface_drag = minf(0.96, 0.58 + tire_offroad_bonus)
				surface_grip_mult = 0.72
			OffroadConfig.SurfaceType.WATER:
				surface_drag = minf(0.65, 0.34 + tire_offroad_bonus * 0.5)
				surface_grip_mult = 0.45
			OffroadConfig.SurfaceType.ASPHALT:
				surface_drag = OffroadConfig.ASPHALT_SPEED_MULT
				surface_grip_mult = OffroadConfig.ASPHALT_GRIP_MULT
			OffroadConfig.SurfaceType.WASTELAND:
				surface_drag = OffroadConfig.WASTELAND_SPEED_MULT
				surface_grip_mult = OffroadConfig.WASTELAND_GRIP_MULT
			OffroadConfig.SurfaceType.OIL:
				surface_drag = 1.0
				surface_grip_mult = OffroadConfig.OIL_GRIP_MULT
				if drift_velocity.length() > 4.0:
					heading_angle += sin(float(Time.get_ticks_msec()) * 0.012 + float(truck_id) * 1.7) * 1.5 * delta
			OffroadConfig.SurfaceType.GRASS:
				surface_drag = minf(0.92, 0.58 + tire_offroad_bonus)
				surface_grip_mult = 0.68
			OffroadConfig.SurfaceType.SNOW:
				surface_drag = minf(0.95, OffroadConfig.SNOW_SPEED_MULT + tire_offroad_bonus * 0.4)
				surface_grip_mult = OffroadConfig.SNOW_GRIP_MULT
			OffroadConfig.SurfaceType.ICE:
				surface_drag = OffroadConfig.ICE_SPEED_MULT
				surface_grip_mult = OffroadConfig.ICE_GRIP_MULT

	# Mode-specific handling multipliers (offroad / rally / sprint / badlands)
	var m_speed := 1.0
	var m_accel := 1.0
	var m_steer := 1.0
	var m_grip := 1.0
	var m_hs_grip_min := 0.80
	match vehicle_mode:
		"rally":
			m_speed = 1.04
			m_accel = 1.08
			m_steer = 1.12
			m_grip = 0.88
			m_hs_grip_min = 0.76
		"sprint":
			m_speed = 1.08
			m_accel = 1.12
			m_steer = 1.18
			m_grip = 1.15
			m_hs_grip_min = 0.88
		"badlands":
			m_accel = 1.05
			m_steer = 1.05
			m_grip = 0.94

	var speed_ratio := clampf(absf(current_speed) / maxf(1.0, get_effective_max_speed() * m_speed), 0.0, 1.0)
	var hs_factor := clampf((speed_ratio - 0.60) / 0.40, 0.0, 1.0)
	var hs_steer := lerpf(1.0, 0.76, hs_factor)
	var hs_grip := lerpf(1.0, m_hs_grip_min, hs_factor)
	var trail_brake_mult := 1.12 if (current_speed > 4.0 and throttle < 0.0) else (1.05 if (current_speed > 4.0 and throttle <= 0.05) else 1.0)

	# Lenkung (heading_angle: 0 = +Z, +PI/2 = +X)
	if absf(current_speed) > 0.8:
		var turn_factor := clampf(absf(current_speed) / 8.0, 0.35, 1.0)
		var dir_sign := 1.0 if current_speed >= 0.0 else -1.0
		heading_angle -= steer * OffroadConfig.BASE_STEER_SPEED * m_steer * hs_steer * trail_brake_mult * turn_factor * dir_sign * delta
		# LiteRally-inspiriertes Straighten-Assist: fängt den Truck nach einem Drift sanft ab
		if absf(steer) < 0.05 and z_height <= 0.05 and current_surface != OffroadConfig.SurfaceType.OIL and current_speed > 2.5 and drift_velocity.length() > 3.0:
			var vel_angle := atan2(drift_velocity.x, drift_velocity.y)
			heading_angle = lerp_angle(heading_angle, vel_angle, clampf(2.4 * delta, 0.0, 1.0))

	var forward_2d := Vector2(sin(heading_angle), cos(heading_angle))

	var max_spd := get_effective_max_speed() * surface_drag * m_speed
	var accel := get_effective_accel() * m_accel
	if nitro_active:
		max_spd = maxf(max_spd + 6.5, OffroadConfig.NITRO_BOOST_SPEED)
		accel += OffroadConfig.NITRO_ACCEL_BOOST
	if is_ai:
		max_spd *= bot_difficulty
		accel *= bot_difficulty

	if throttle > 0.0:
		current_speed = move_toward(current_speed, max_spd * throttle, accel * delta)
	elif throttle < 0.0:
		if current_speed > 0.5:
			current_speed = move_toward(current_speed, 0.0, OffroadConfig.BASE_BRAKE_FORCE * delta)
		else:
			current_speed = move_toward(current_speed, -OffroadConfig.BASE_REVERSE_SPEED, accel * 0.7 * delta)
	else:
		current_speed = move_toward(current_speed, 0.0, OffroadConfig.BASE_ACCEL * 0.45 * delta)

	# Slope physics: uphill slows down, downhill accelerates slightly
	if track_ref and is_instance_valid(track_ref) and z_height <= 0.05 and track_ref.has_method("get_ground_slope"):
		var pos_for_slope := global_position if is_inside_tree() else position
		var slope: float = track_ref.get_ground_slope(pos_for_slope, heading_angle)
		if slope > 0.0:
			current_speed = maxf(0.0, current_speed - slope * 18.0 * delta)
		elif slope < 0.0:
			current_speed = minf(max_spd * 1.15, current_speed - slope * 10.0 * delta)

	var target_vel := forward_2d * current_speed
	var grip := get_effective_grip() * surface_grip_mult * m_grip * hs_grip
	if z_height > 0.05:
		grip = 0.15
	drift_velocity = drift_velocity.lerp(target_vel, clampf(grip * 10.0 * delta, 0.0, 1.0))

	var right_2d := Vector2(cos(heading_angle), -sin(heading_angle))
	var lateral_speed := absf(drift_velocity.dot(right_2d))
	lateral_slip_ratio = clampf(lateral_speed / 12.0, 0.0, 1.0) if z_height <= 0.05 else 0.0
	if z_height <= 0.05 and drift_velocity.length() > 3.5:
		if lateral_slip_ratio > 0.22 or nitro_active or current_surface == OffroadConfig.SurfaceType.MUD or current_surface == OffroadConfig.SurfaceType.OIL:
			var mark_intensity := maxf(lateral_slip_ratio, 0.55 if (current_surface == OffroadConfig.SurfaceType.MUD or current_surface == OffroadConfig.SurfaceType.OIL) else 0.35)
			tire_mark_requested.emit(global_position, heading_angle, mark_intensity, int(current_surface))

	velocity = Vector3(drift_velocity.x, 0.0, drift_velocity.y)
	if is_inside_tree():
		move_and_slide()

		# Kollisions-Reaktion & Abprall-Impuls zwischen Trucks / Reifenstapeln
		for i in range(get_slide_collision_count()):
			var col_info := get_slide_collision(i)
			var collider := col_info.get_collider()
			if collider is OffroadTruck and collider != self:
				var push_dir: Vector3 = global_position - collider.global_position
				push_dir.y = 0.0
				if push_dir.length_squared() > 0.001:
					var n2 := Vector2(push_dir.x, push_dir.z).normalized()
					drift_velocity += n2 * OffroadConfig.TRUCK_BUMP_IMPULSE * 0.5
					collider.drift_velocity -= n2 * OffroadConfig.TRUCK_BUMP_IMPULSE * 0.5
					bump_occurred.emit(drift_velocity.length(), global_position)
			elif collider is RigidBody3D:
				var hit_dir: Vector3 = collider.global_position - global_position
				hit_dir.y = 0.0
				if hit_dir.length_squared() > 0.001:
					hit_dir = hit_dir.normalized()
					var spd := drift_velocity.length()
					collider.apply_central_impulse(hit_dir * clampf(spd * 0.65, 3.0, 16.0) + Vector3(0.0, 1.8, 0.0))
					collider.apply_torque_impulse(Vector3(hit_dir.z, 0.4, -hit_dir.x) * 3.5)
					current_speed *= 0.94
					bump_occurred.emit(spd * 0.5, global_position)
			else:
				# Sanftes Abgleiten entlang der Leitplanke ohne kompletten Stillstand
				var normal_xz := Vector2(col_info.get_normal().x, col_info.get_normal().z)
				if normal_xz.length_squared() > 0.001:
					normal_xz = normal_xz.normalized()
					var into_wall := drift_velocity.dot(normal_xz)
					if into_wall < 0.0:
						drift_velocity -= normal_xz * into_wall * 1.15
						current_speed *= 0.88

	_update_visuals(delta)

func _read_player_input() -> Vector3:
	var throttle := 0.0
	var steer := 0.0
	var nitro := 0.0

	if control_type >= ControlType.GAMEPAD_0 and control_type <= ControlType.GAMEPAD_3:
		var dev := int(control_type) - int(ControlType.GAMEPAD_0)
		steer = PlayerInputSlot.get_move_for_device(PlayerInputSlot.DeviceType.JOYPAD, dev).x
		if PlayerInputSlot.is_action_for_device(PlayerInputSlot.DeviceType.JOYPAD, dev, "gas"):
			throttle += 1.0
		if PlayerInputSlot.is_action_for_device(PlayerInputSlot.DeviceType.JOYPAD, dev, "brake"):
			throttle -= 1.0
		if PlayerInputSlot.is_action_for_device(PlayerInputSlot.DeviceType.JOYPAD, dev, "nitro"):
			nitro = 1.0
		return Vector3(throttle, steer, nitro)

	var p_prefix := "p1_" if control_type == ControlType.HUMAN_KB1 else "p2_"
	if InputMap.has_action(p_prefix + "gas"):
		if Input.is_action_pressed(p_prefix + "gas"): throttle += 1.0
		if Input.is_action_pressed(p_prefix + "brake"): throttle -= 1.0
		if Input.is_action_pressed(p_prefix + "steer_right"): steer += 1.0
		if Input.is_action_pressed(p_prefix + "steer_left"): steer -= 1.0
		if Input.is_action_just_pressed(p_prefix + "nitro"): nitro = 1.0
	return Vector3(throttle, steer, nitro)

func _process_ai(delta: float) -> Vector3:
	if ai_waypoints.is_empty():
		return Vector3(1.0, 0.0, 0.0)

	# Stuck-Erkennung: kurz rückwärts freilenken (wechselnde Richtung)
	if _reverse_recovery_timer > 0.0:
		_reverse_recovery_timer -= delta
		return Vector3(-1.0, 0.85 if ((truck_id + _stuck_recoveries) % 2 == 0) else -0.85, 0.0)

	if drift_velocity.length() < 2.2:
		_stuck_timer += delta
		if _stuck_timer > 0.85:
			_stuck_timer = 0.0
			_stuck_recoveries += 1
			_reverse_recovery_timer = 0.55
			if _stuck_recoveries >= 2:
				ai_waypoint_index = (ai_waypoint_index + 1) % ai_waypoints.size()
			return Vector3(-1.0, 0.85 if ((truck_id + _stuck_recoveries) % 2 == 0) else -0.85, 0.0)
	else:
		_stuck_timer = 0.0
		if drift_velocity.length() > 8.0:
			_stuck_recoveries = 0

	var wp_base := ai_waypoints[ai_waypoint_index]
	var next_wp := ai_waypoints[(ai_waypoint_index + 1) % ai_waypoints.size()]
	var seg_dir := Vector2(next_wp.x - wp_base.x, next_wp.z - wp_base.z)
	var lane_vec := Vector2(-seg_dir.y, seg_dir.x).normalized() * ai_lane_offset if seg_dir.length_squared() > 0.01 else Vector2.ZERO
	var target_2d := Vector2(wp_base.x, wp_base.z) + lane_vec

	# Nahes Pickup mitnehmen, falls es auf dem Weg liegt
	if pickup_container:
		for child in pickup_container.get_children():
			if is_instance_valid(child):
				var ppos := Vector2(child.global_position.x, child.global_position.z)
				var my_2d := Vector2(global_position.x, global_position.z)
				if my_2d.distance_to(ppos) < 8.5 and my_2d.distance_to(ppos) < my_2d.distance_to(target_2d):
					var fwd := Vector2(sin(heading_angle), cos(heading_angle))
					if fwd.dot((ppos - my_2d).normalized()) > 0.55:
						target_2d = ppos
						break

	var my_pos_2d := Vector2(global_position.x, global_position.z)
	if my_pos_2d.distance_to(Vector2(wp_base.x, wp_base.z)) < 5.2:
		ai_waypoint_index = (ai_waypoint_index + 1) % ai_waypoints.size()
		wp_base = ai_waypoints[ai_waypoint_index]
		target_2d = Vector2(wp_base.x, wp_base.z) + lane_vec

	var desired_dir := (target_2d - my_pos_2d).normalized()
	# Ausweichen vor vorausfahrendem Truck
	for other in other_trucks:
		if is_instance_valid(other) and other != self and other.control_type != ControlType.OFF:
			var o2 := Vector2(other.global_position.x, other.global_position.z)
			var d := my_pos_2d.distance_to(o2)
			if d < 3.4 and d > 0.1:
				desired_dir = (desired_dir + (my_pos_2d - o2).normalized() * 0.65).normalized()

	var forward_2d := Vector2(sin(heading_angle), cos(heading_angle))
	var cross_val := forward_2d.x * desired_dir.y - forward_2d.y * desired_dir.x
	var dot_val := forward_2d.dot(desired_dir)
	var steer := clampf(cross_val * 2.4, -1.0, 1.0)
	var throttle := 1.0
	if dot_val < 0.0:
		throttle = -0.35
	elif dot_val < 0.72:
		throttle = 0.40
	elif seg_dir.length_squared() > 0.01 and my_pos_2d.distance_to(Vector2(wp_base.x, wp_base.z)) < 13.0:
		var next_dot := desired_dir.dot(seg_dir.normalized())
		if next_dot < 0.70:
			throttle = 0.45
	var wants_nitro := 0.0
	if weapons_enabled:
		if ammo_remaining > 0 and weapon_cooldown <= 0.0:
			for other in other_trucks:
				if not is_instance_valid(other) or other == self or other.control_type == ControlType.OFF:
					continue
				var rel := Vector2(other.global_position.x - global_position.x, other.global_position.z - global_position.z)
				var dist := rel.length()
				if dist > 1.0 and dist < 18.0 and forward_2d.dot(rel / dist) > 0.92:
					wants_nitro = 1.0
					break
	elif dot_val > 0.94 and nitros_remaining > 0 and not nitro_active and randf() < 0.035:
		if seg_dir.length() > 4.0 and forward_2d.dot(seg_dir.normalized()) > 0.94:
			wants_nitro = 1.0

	return Vector3(throttle, steer, wants_nitro)

func activate_nitro() -> void:
	if nitros_remaining <= 0 or nitro_active:
		return
	nitros_remaining -= 1
	nitro_active = true
	nitro_timer = OffroadConfig.NITRO_DURATION


func fire_weapon() -> bool:
	if not weapons_enabled or ammo_remaining <= 0 or weapon_cooldown > 0.0:
		return false
	ammo_remaining -= 1
	weapon_cooldown = OffroadConfig.BADLANDS_SHOT_COOLDOWN
	var dir := Vector3(sin(heading_angle), 0.0, cos(heading_angle)).normalized()
	var bolt := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.36
	sphere.height = 0.72
	bolt.mesh = sphere
	bolt.scale = Vector3(0.85, 0.85, 1.55)
	bolt.rotation.y = heading_angle
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.4, 0.05)
	mat.emission_energy_multiplier = 2.5
	bolt.material_override = mat
	var origin := global_position if is_inside_tree() else position
	bolt.position = origin + Vector3(0.0, 0.45, 0.0) + dir * 1.6
	if get_parent():
		get_parent().add_child(bolt)
	_active_bolts.append({"node": bolt, "dir": dir, "ttl": 1.3})
	return true


func apply_weapon_hit() -> void:
	if stun_timer > 0.0:
		return
	stun_timer = OffroadConfig.BADLANDS_STUN_DURATION
	current_speed *= 0.25
	bump_occurred.emit(16.0, global_position if is_inside_tree() else position)


func _update_bolts(delta: float) -> void:
	for i in range(_active_bolts.size() - 1, -1, -1):
		var b: Dictionary = _active_bolts[i]
		var node: MeshInstance3D = b["node"]
		b["ttl"] = float(b["ttl"]) - delta
		if not is_instance_valid(node) or float(b["ttl"]) <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			_active_bolts.remove_at(i)
			continue
		var dir: Vector3 = b["dir"]
		var prev_pos := node.position
		var next_pos := prev_pos + dir * OffroadConfig.BADLANDS_SHOT_SPEED * delta
		node.position = next_pos
		var hit := false
		for other in other_trucks:
			if not is_instance_valid(other) or other == self or other.control_type == ControlType.OFF:
				continue
			var target_pos: Vector3 = (other as Node3D).global_position + Vector3(0.0, 0.45, 0.0)
			var closest := Geometry3D.get_closest_point_to_segment(target_pos, prev_pos, next_pos)
			if closest.distance_to(target_pos) < 1.35:
				other.apply_weapon_hit()
				hit = true
				break
		if hit:
			node.queue_free()
			_active_bolts.remove_at(i)

func apply_arena_mode(mode: String) -> void:
	if vehicle_mode == mode and model_root != null:
		return
	vehicle_mode = mode
	if visual_pivot:
		_rebuild_vehicle_mesh(mode)

func _add_part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _make_wheel(parent: Node3D, pos: Vector3, radius: float, width: float, tire_mat: Material, rim_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = width
	cyl.radial_segments = 14
	_add_part(pivot, cyl, Vector3.ZERO, tire_mat, Vector3(0.0, 0.0, PI * 0.5))
	var rim := CylinderMesh.new()
	rim.top_radius = radius * 0.56
	rim.bottom_radius = radius * 0.56
	rim.height = width + 0.03
	rim.radial_segments = 10
	_add_part(pivot, rim, Vector3.ZERO, rim_mat, Vector3(0.0, 0.0, PI * 0.5))
	parent.add_child(pivot)
	return pivot

func _rebuild_vehicle_mesh(mode: String) -> void:
	if model_root and is_instance_valid(model_root):
		model_root.queue_free()
		visual_pivot.remove_child(model_root)
	model_root = Node3D.new()
	model_root.name = "VehicleMesh_" + mode
	visual_pivot.add_child(model_root)

	var pcol: Color = OffroadConfig.TRUCK_COLORS[truck_id % OffroadConfig.TRUCK_COLORS.size()]
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = pcol
	body_mat.roughness = 0.42
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.14, 0.15, 0.17)
	dark_mat.roughness = 0.72
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.16, 0.24, 0.32)
	glass_mat.roughness = 0.18
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.92, 0.92, 0.94)
	trim_mat.roughness = 0.35
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.10, 0.10, 0.12)
	tire_mat.roughness = 0.88

	if mode == "sprint":
		# Formula / Arcade Racer: low nose, front/rear wings, wide slicks
		var tub := BoxMesh.new()
		tub.size = Vector3(0.82, 0.28, 2.05)
		_add_part(model_root, tub, Vector3(0.0, 0.32, 0.0), body_mat)
		var nose := BoxMesh.new()
		nose.size = Vector3(0.46, 0.22, 0.75)
		_add_part(model_root, nose, Vector3(0.0, 0.28, 1.15), body_mat)
		var fwing := BoxMesh.new()
		fwing.size = Vector3(1.52, 0.08, 0.34)
		_add_part(model_root, fwing, Vector3(0.0, 0.19, 1.38), trim_mat)
		var rwing := BoxMesh.new()
		rwing.size = Vector3(1.55, 0.10, 0.38)
		_add_part(model_root, rwing, Vector3(0.0, 0.74, -1.02), body_mat)
		var rpost := BoxMesh.new()
		rpost.size = Vector3(0.42, 0.32, 0.12)
		_add_part(model_root, rpost, Vector3(0.0, 0.54, -1.02), dark_mat)
		var helmet := SphereMesh.new()
		helmet.radius = 0.22
		helmet.height = 0.42
		_add_part(model_root, helmet, Vector3(0.0, 0.56, -0.08), trim_mat)
		wheel_fl = _make_wheel(model_root, Vector3(0.76, 0.32, 0.85), 0.32, 0.30, tire_mat, trim_mat)
		wheel_fr = _make_wheel(model_root, Vector3(-0.76, 0.32, 0.85), 0.32, 0.30, tire_mat, trim_mat)
		wheel_bl = _make_wheel(model_root, Vector3(0.80, 0.35, -0.78), 0.35, 0.36, tire_mat, trim_mat)
		wheel_br = _make_wheel(model_root, Vector3(-0.80, 0.35, -0.78), 0.35, 0.36, tire_mat, trim_mat)
	elif mode == "rally":
		# Rally Car: sleek coupe, windshield, roof scoop, rear spoiler
		var chassis := BoxMesh.new()
		chassis.size = Vector3(1.26, 0.38, 2.30)
		_add_part(model_root, chassis, Vector3(0.0, 0.42, 0.0), body_mat)
		var cabin := BoxMesh.new()
		cabin.size = Vector3(1.06, 0.34, 1.15)
		_add_part(model_root, cabin, Vector3(0.0, 0.76, -0.08), glass_mat)
		var roof := BoxMesh.new()
		roof.size = Vector3(1.02, 0.08, 0.92)
		_add_part(model_root, roof, Vector3(0.0, 0.94, -0.10), body_mat)
		var scoop := BoxMesh.new()
		scoop.size = Vector3(0.30, 0.12, 0.32)
		_add_part(model_root, scoop, Vector3(0.0, 1.01, -0.05), trim_mat)
		var wing := BoxMesh.new()
		wing.size = Vector3(1.24, 0.10, 0.28)
		_add_part(model_root, wing, Vector3(0.0, 0.82, -1.06), dark_mat)
		wheel_fl = _make_wheel(model_root, Vector3(0.68, 0.34, 0.76), 0.34, 0.24, tire_mat, trim_mat)
		wheel_fr = _make_wheel(model_root, Vector3(-0.68, 0.34, 0.76), 0.34, 0.24, tire_mat, trim_mat)
		wheel_bl = _make_wheel(model_root, Vector3(0.68, 0.34, -0.76), 0.34, 0.24, tire_mat, trim_mat)
		wheel_br = _make_wheel(model_root, Vector3(-0.68, 0.34, -0.76), 0.34, 0.24, tire_mat, trim_mat)
	elif mode == "badlands":
		# Combat Buggy: exposed cage, sloped hood, twin roof guns, big rear tires
		var hull := BoxMesh.new()
		hull.size = Vector3(1.18, 0.36, 2.20)
		_add_part(model_root, hull, Vector3(0.0, 0.44, -0.05), body_mat)
		var cage := BoxMesh.new()
		cage.size = Vector3(0.92, 0.36, 1.05)
		_add_part(model_root, cage, Vector3(0.0, 0.78, -0.15), dark_mat)
		var bumper := BoxMesh.new()
		bumper.size = Vector3(1.28, 0.16, 0.24)
		_add_part(model_root, bumper, Vector3(0.0, 0.36, 1.12), dark_mat)
		var gun_cyl := CylinderMesh.new()
		gun_cyl.top_radius = 0.05
		gun_cyl.bottom_radius = 0.06
		gun_cyl.height = 0.75
		_add_part(model_root, gun_cyl, Vector3(0.18, 1.02, 0.12), trim_mat, Vector3(PI * 0.5, 0.0, 0.0))
		_add_part(model_root, gun_cyl, Vector3(-0.18, 1.02, 0.12), trim_mat, Vector3(PI * 0.5, 0.0, 0.0))
		wheel_fl = _make_wheel(model_root, Vector3(0.72, 0.35, 0.80), 0.35, 0.26, tire_mat, dark_mat)
		wheel_fr = _make_wheel(model_root, Vector3(-0.72, 0.35, 0.80), 0.35, 0.26, tire_mat, dark_mat)
		wheel_bl = _make_wheel(model_root, Vector3(0.78, 0.44, -0.76), 0.44, 0.34, tire_mat, dark_mat)
		wheel_br = _make_wheel(model_root, Vector3(-0.78, 0.44, -0.76), 0.44, 0.34, tire_mat, dark_mat)
	else:
		# Stadium Offroad Trophy Truck: tall suspension, cab + bed, roll bar
		var body_box := BoxMesh.new()
		body_box.size = Vector3(1.30, 0.46, 2.36)
		_add_part(model_root, body_box, Vector3(0.0, 0.56, 0.0), body_mat)
		var cab := BoxMesh.new()
		cab.size = Vector3(1.16, 0.42, 0.92)
		_add_part(model_root, cab, Vector3(0.0, 0.96, 0.16), glass_mat)
		var roof := BoxMesh.new()
		roof.size = Vector3(1.14, 0.10, 0.86)
		_add_part(model_root, roof, Vector3(0.0, 1.18, 0.16), body_mat)
		var rollbar := BoxMesh.new()
		rollbar.size = Vector3(1.10, 0.36, 0.16)
		_add_part(model_root, rollbar, Vector3(0.0, 0.94, -0.56), trim_mat)
		wheel_fl = _make_wheel(model_root, Vector3(0.76, 0.42, 0.80), 0.42, 0.30, tire_mat, trim_mat)
		wheel_fr = _make_wheel(model_root, Vector3(-0.76, 0.42, 0.80), 0.42, 0.30, tire_mat, trim_mat)
		wheel_bl = _make_wheel(model_root, Vector3(0.76, 0.42, -0.78), 0.42, 0.30, tire_mat, trim_mat)
		wheel_br = _make_wheel(model_root, Vector3(-0.76, 0.42, -0.78), 0.42, 0.30, tire_mat, trim_mat)

func launch_ramp() -> void:
	if z_height <= 0.1 and z_velocity <= 0.0:
		var speed_ratio := clampf(absf(current_speed) / OffroadConfig.BASE_MAX_SPEED, 0.35, 1.4)
		z_velocity = OffroadConfig.RAMP_LAUNCH_VEL_Z * speed_ratio

func collect_pickup(type: int) -> void:
	if type == OffroadPickup.PickupType.CASH:
		cash += 2500
	elif type == OffroadPickup.PickupType.NITRO:
		if weapons_enabled:
			ammo_remaining += 2
		else:
			nitros_remaining += 1
	pickup_collected_sfx.emit(type)

func trigger_checkpoint(cp_index: int) -> void:
	if has_finished:
		return
	if cp_index == next_checkpoint:
		next_checkpoint += 1
		checkpoint_passed.emit(self, cp_index)
		if next_checkpoint >= 4:
			next_checkpoint = 0
			if current_lap >= OffroadConfig.DEFAULT_TOTAL_LAPS:
				has_finished = true
				race_finished.emit(self, 0)
			else:
				current_lap += 1
				lap_completed.emit(self, current_lap)
	elif cp_index != (next_checkpoint + 3) % 4:
		checkpoint_missed.emit(self, cp_index)

func buy_upgrade(key: String) -> bool:
	var cur = upgrades.get(key, 1)
	if cur >= OffroadConfig.MAX_UPGRADE_LEVEL:
		return false
	if cash < OffroadConfig.UPGRADE_PRICE:
		return false
	cash -= OffroadConfig.UPGRADE_PRICE
	upgrades[key] = cur + 1
	return true

func buy_nitro() -> bool:
	if cash < OffroadConfig.NITRO_PRICE:
		return false
	cash -= OffroadConfig.NITRO_PRICE
	nitros_remaining += 1
	return true

func auto_buy_ai_upgrades() -> void:
	var keys := ["top_speed", "accel", "tires", "shocks"]
	var safety := 8
	while cash >= OffroadConfig.NITRO_PRICE and safety > 0:
		safety -= 1
		if nitros_remaining < 3 and buy_nitro():
			continue
		var k: String = keys[randi() % keys.size()]
		if not buy_upgrade(k):
			break

func _update_visuals(delta: float) -> void:
	rotation.y = heading_angle
	if visual_pivot:
		var gh := 0.0
		var slope_pitch := 0.0
		if track_ref and is_instance_valid(track_ref) and track_ref.has_method("get_ground_height"):
			var p3 := global_position if is_inside_tree() else position
			gh = track_ref.get_ground_height(p3)
			if z_height <= 0.05:
				slope_pitch = clampf(-atan(track_ref.get_ground_slope(p3, heading_angle)), -0.35, 0.35)
		visual_pivot.position.y = gh + z_height
		var pitch := clampf(-z_velocity * 0.035, -0.35, 0.35) if z_height > 0.05 else slope_pitch
		visual_pivot.rotation.x = pitch

	var wheel_spin := current_speed * delta * 1.4
	for w in [wheel_fl, wheel_fr, wheel_bl, wheel_br]:
		if w:
			w.rotate_x(wheel_spin)
	if wheel_fl:
		wheel_fl.rotation.y = -steer_input_visual * 0.45
	if wheel_fr:
		wheel_fr.rotation.y = -steer_input_visual * 0.45

	if shadow_mesh:
		var s_scale := clampf(1.0 - z_height * 0.12, 0.45, 1.0)
		shadow_mesh.scale = Vector3(s_scale, 1.0, s_scale)

	if smoke_particles:
		smoke_particles.emitting = (not is_race_frozen and z_height <= 0.05 and drift_velocity.length() > 8.0)
	if nitro_particles:
		nitro_particles.emitting = nitro_active
	if splash_particles:
		splash_particles.emitting = (not is_race_frozen and _in_water and absf(current_speed) > 1.5)
