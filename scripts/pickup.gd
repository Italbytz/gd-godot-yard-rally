class_name OffroadPickup
extends Area3D

const OffroadConfig = preload("res://scripts/offroad_config.gd")

enum PickupType {
	CASH,
	NITRO
}

var pickup_type: PickupType = PickupType.CASH
var spin_time: float = 0.0
var _visual_node: Node3D

func _init(type: PickupType = PickupType.CASH) -> void:
	pickup_type = type

func _ready() -> void:
	collision_layer = OffroadConfig.COLLISION_LAYER_PICKUPS
	collision_mask = OffroadConfig.COLLISION_LAYER_TRUCKS

	var col = CollisionShape3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = 1.25
	col.shape = sphere
	col.position = Vector3(0.0, 0.7, 0.0)
	add_child(col)

	_setup_visuals()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _setup_visuals() -> void:
	_visual_node = Node3D.new()
	_visual_node.position = Vector3(0.0, 0.85, 0.0)
	add_child(_visual_node)

	var mi = MeshInstance3D.new()
	var mat = StandardMaterial3D.new()
	if pickup_type == PickupType.CASH:
		var cyl = CylinderMesh.new()
		cyl.top_radius = 0.65
		cyl.bottom_radius = 0.65
		cyl.height = 0.22
		mi.mesh = cyl
		mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		mat.albedo_color = Color(1.0, 0.85, 0.1)
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.75, 0.05)
		mat.emission_energy_multiplier = 0.6
	else:
		var cap = CapsuleMesh.new()
		cap.radius = 0.42
		cap.height = 1.15
		mi.mesh = cap
		mat.albedo_color = Color(0.15, 0.85, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.1, 0.75, 1.0)
		mat.emission_energy_multiplier = 0.9
	mi.material_override = mat
	_visual_node.add_child(mi)

func _process(delta: float) -> void:
	spin_time += delta
	if _visual_node:
		_visual_node.rotation.y += delta * 2.8
		_visual_node.position.y = 0.85 + sin(spin_time * 4.0) * 0.2

func _on_body_entered(body: Node3D) -> void:
	if body.has_method("collect_pickup"):
		body.collect_pickup(pickup_type)
		queue_free()
