class_name HandoffDevice
extends CharacterBody3D
## A device receives intentions only from its reserved driver; it never reads physical input.

@export var mobile := true
@export var speed := 8.0
var driver: int = -1
var wish := Vector2.ZERO
var boost := 0.0
var shots: int = 0
var hits: int = 0
var beam_length := 30.0
var flash := 0.0
var _home := Transform3D.IDENTITY
var _previous := Transform3D.IDENTITY
var _current := Transform3D.IDENTITY
@onready var visual: Node3D = $Visual
@onready var seat: Marker3D = $Seat


func _ready() -> void:
	process_physics_priority = -5
	process_priority = -15
	visual.top_level = true
	_home = global_transform
	reset()


func _physics_process(delta: float) -> void:
	_previous = _current
	boost = maxf(0, boost - delta)
	flash = maxf(0, flash - delta)
	var input: Vector2 = wish if driver >= 0 else Vector2.ZERO
	rotation.y -= input.x * delta * (1.6 if mobile else 1.1)
	if mobile:
		var forward: Vector3 = -global_basis.z
		var target: Vector3 = forward * -input.y * (14.0 if boost > 0 else speed)
		velocity.x = move_toward(velocity.x, target.x, 25.0 * delta)
		velocity.z = move_toward(velocity.z, target.z, 25.0 * delta)
		velocity.y -= 24.0 * delta
		move_and_slide()
	_current = global_transform


func _process(_delta: float) -> void:
	visual.global_transform = _previous.interpolate_with(
			_current, Engine.get_physics_interpolation_fraction())
	$Visual/Label.text = ("РОВЕР" if mobile else "ПУШКА") + (
			" · P%d" % (driver + 1) if driver >= 0 else " · свободно")
	$Visual/Beam.visible = flash > 0
	$Visual/Beam.scale.z = beam_length
	$Visual/Beam.position = Vector3(0, 0.8, -1.8 - beam_length * 0.5)


func use_ability() -> void:
	if driver < 0:
		return
	if mobile:
		boost = 0.4
	else:
		shots += 1
		flash = 0.12
		var start: Vector3 = global_position + Vector3.UP * 0.8 - global_basis.z * 1.8
		var query := PhysicsRayQueryParameters3D.create(start, start - global_basis.z * 30, 9)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		beam_length = start.distance_to(hit.position) if not hit.is_empty() else 30.0
		if not hit.is_empty() and hit.collider.is_in_group(&"handoff_target"):
			hits += 1


func release() -> void:
	driver = -1
	wish = Vector2.ZERO
	velocity = Vector3.ZERO
	boost = 0.0
	flash = 0.0


func reset() -> void:
	release()
	global_transform = _home
	_previous = _home
	_current = _home
	visual.global_transform = _home
