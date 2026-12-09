class_name ReadabilityPlayer
extends CharacterBody3D
## Dodge motion and invulnerability use the physics clock; imported clips only present the state.

@export var caption := "P1"
@export var tint := Color(1, 0.5, 0.15)
@export var speed := 5.5
var wish := Vector3.ZERO
var dodge_pressed := false
var cooldown := 0.0
var invulnerable := 0.0
var hits: int = 0
var avoided: int = 0
var feedback := "готов"
var _dodge := 0.0
var _attack := 0.0
var _reaction := 0.0
var _direction := Vector3.FORWARD
var _facing := 0.0
var _previous := Transform3D.IDENTITY
var _current := Transform3D.IDENTITY
@onready var visual: Node3D = $Visual
@onready var animation: AnimationPlayer = $Visual/Model/Character/AnimationPlayer


func _ready() -> void:
	process_priority = -10
	visual.top_level = true
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	$Visual/Model/Character/Rig/Skeleton3D/Mannequin.material_override = material
	$Visual/Label.text = caption
	$Visual/Badge/Triangle.visible = caption == "P1"
	$Visual/Badge/Square.visible = caption == "P2"
	reset_at(position)


func _physics_process(delta: float) -> void:
	_previous = _current
	cooldown = maxf(0, cooldown - delta)
	invulnerable = maxf(0, invulnerable - delta)
	_reaction = maxf(0, _reaction - delta)
	_dodge = maxf(0, _dodge - delta)
	_attack = maxf(0, _attack - delta)
	if dodge_pressed and cooldown == 0:
		_direction = wish.normalized() if wish.length_squared() > 0.01 else (
				Basis(Vector3.UP, _facing) * Vector3.FORWARD)
		_dodge = 0.24
		invulnerable = 0.24
		cooldown = 0.8
		feedback = "уклонение"
	var planar: Vector3 = _direction * 12.0 if _dodge > 0 else wish.limit_length() * speed
	if _reaction > 0:
		planar = Vector3(velocity.x, 0, velocity.z).move_toward(Vector3.ZERO, delta * 20)
	velocity.x = planar.x
	velocity.z = planar.z
	velocity.y -= 24 * delta
	move_and_slide()
	if planar.length_squared() > 0.1:
		_facing = lerp_angle(_facing, atan2(-planar.x, -planar.z), 1 - exp(-16 * delta))
	_current = Transform3D(Basis(Vector3.UP, _facing), global_position)
	dodge_pressed = false


func _process(_delta: float) -> void:
	visual.global_transform = _previous.interpolate_with(
			_current, Engine.get_physics_interpolation_fraction())
	var clip: StringName = &"Hit_Chest" if _reaction > 0 else (&"Roll" if _dodge > 0 else (
			&"Sprint" if Vector2(velocity.x, velocity.z).length() > 0.5 else &"Idle"))
	if _attack > 0 and _reaction == 0 and _dodge == 0:
		clip = &"Spell_Simple_Shoot"
	if animation.current_animation != clip:
		animation.play(clip, 0.08)
	animation.speed_scale = animation.get_animation(clip).length / 0.24 if (
			clip in [&"Hit_Chest", &"Roll"]) else 1.0
	visual.scale = Vector3.ONE * (0.92 if _reaction > 0 else 1.0)


func take_hit(direction: Vector3) -> bool:
	if invulnerable > 0:
		avoided += 1
		feedback = "проскочил в окно уклонения"
		return false
	hits += 1
	_reaction = 0.24
	velocity = direction * 4.0
	feedback = "попадание: остался в отмеченной зоне"
	return true


func reset_at(point: Vector3) -> void:
	global_position = point
	velocity = Vector3.ZERO
	wish = Vector3.ZERO
	_dodge = 0
	_attack = 0
	_reaction = 0
	cooldown = 0
	invulnerable = 0
	dodge_pressed = false
	_facing = 0
	_previous = Transform3D(Basis.IDENTITY, point)
	_current = _previous
	visual.global_transform = _current
	feedback = "готов"


func settle_visual() -> void:
	_previous = _current
	visual.global_transform = _current


func attack_at(point: Vector3) -> void:
	var direction: Vector3 = point - position
	_facing = atan2(-direction.x, -direction.z)
	_current.basis = Basis(Vector3.UP, _facing)
	_attack = 0.35
