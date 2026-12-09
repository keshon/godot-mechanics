class_name ReadabilityEnemy
extends Node3D
## The locked telegraph and damage share one geometry predicate; each attack resolves once.

@export var windup := 1.1
@export var reach := 8.0
@export var width := 1.6
@export var radius := 2.3
var strong_cues := true
var players: Array[ReadabilityPlayer] = []
var phase := "idle"
var remaining := 0.8
var target: int = 0
var alternate := true
var blast := false
var health: int = 3
var attacks: int = 0
var direction := Vector3.FORWARD
var aim := Vector3.ZERO
var result := "ожидание"
var _next: int = 0
var _resolved := false
signal struck
signal damaged


func _ready() -> void:
	process_physics_priority = 10
	$Warning.top_level = true
	reset()


func _physics_process(delta: float) -> void:
	remaining = maxf(0, remaining - delta)
	if remaining > 0 or players.is_empty():
		return
	match phase:
		"idle":
			begin_attack()
		"windup":
			phase = "strike"
			remaining = 0.18
			resolve_strike()
		"strike":
			phase = "recover"
			remaining = 2.4
		"recover":
			phase = "idle"
			remaining = 0.6
		"stagger":
			phase = "recover"
			remaining = 2.4
		"down":
			pass


func _process(_delta: float) -> void:
	$Warning.visible = phase in ["windup", "strike"]
	$Warning/Line.visible = not blast
	$Warning/Ring.visible = blast
	$Warning.position = aim + Vector3.UP * 0.04 if blast else position + direction * reach * 0.5
	# Warning is a top-level sibling in world coordinates despite belonging to the enemy scene.
	$Warning.position.y = 0.04
	$Warning.rotation.y = atan2(-direction.x, -direction.z)
	$Warning/Line.scale = Vector3(width, 1, reach)
	$Warning/Ring.scale = Vector3(radius, 1, radius)
	var warning := Color(1, 0.65, 0.1, 0.55) if phase == "windup" else Color(1, 0.1, 0.05, 0.8)
	warning.a = 0.85 if strong_cues else 0.3
	$Label.visible = not strong_cues
	$Warning/Line.material_override.albedo_color = warning
	$Warning/Ring.material_override.albedo_color = warning
	$Body/Mesh.material_override.albedo_color = Color(0.3, 0.85, 0.4) if phase == "recover" else (
			Color(0.8, 0.25, 0.2))
	$Body.get_node("Arm-1").rotation.x = -0.8 if phase == "windup" else 0.0
	$Body.get_node("Arm1").rotation.x = -0.8 if phase == "windup" else 0.0
	$Body.rotation.y = atan2(direction.x, direction.z)
	$Body.scale.y = 0.85 if phase == "windup" else (0.45 if phase == "down" else 1.0)
	$Label.text = "P%d · %s · %.1f с" % [target + 1,
			{"idle": "выбор", "windup": "КРУГ" if blast else "ЛИНИЯ", "strike": "УДАР",
			"recover": "КОНТРАТАКА", "stagger": "ПОПАЛ", "down": "ПОВЕРЖЕН"}[phase], remaining]


func begin_attack() -> void:
	target = _next if alternate else (0 if position.distance_to(players[0].position)
			<= position.distance_to(players[1].position) else 1)
	_next = 1 - target
	blast = attacks % 2 == 1
	aim = players[target].position
	aim.y = 0
	direction = (aim - position).normalized()
	direction.y = 0
	direction = direction.normalized()
	if direction.length_squared() < 0.01:
		direction = Vector3.FORWARD
	phase = "windup"
	_resolved = false
	remaining = windup
	result = "цель P%d; зона уже зафиксирована" % (target + 1)


func threatens(point: Vector3) -> bool:
	if point.y > 2.0 or point.y < -0.5:
		return false
	if blast:
		return Vector2(point.x - aim.x, point.z - aim.z).length() <= radius
	var offset: Vector3 = point - position
	var along: float = offset.dot(direction)
	return (along >= 0 and along <= reach
			and absf(offset.dot(direction.cross(Vector3.UP))) <= width * 0.5)


func resolve_strike() -> void:
	if phase != "strike" or _resolved:
		return
	_resolved = true
	attacks += 1
	struck.emit()
	var outcomes: Array[String] = []
	for slot in range(2):
		var player: ReadabilityPlayer = players[slot]
		if not threatens(player.position):
			outcomes.append("P%d вне зоны" % (slot + 1))
			continue
		var query := PhysicsRayQueryParameters3D.create(position + Vector3.UP,
				player.position + Vector3.UP, 1)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			outcomes.append("P%d в укрытии" % (slot + 1))
			continue
		var struck: bool = player.take_hit((player.position - position).normalized())
		outcomes.append("P%d: %s" % [slot + 1, "попадание" if struck else "уклонение"])
	result = " / ".join(outcomes)


func counter(slot: int) -> bool:
	if phase != "recover" or players[slot].position.distance_to(position) > 2.8:
		result = "Удар доступен рядом с врагом после его атаки."
		return false
	var query := PhysicsRayQueryParameters3D.create(players[slot].position + Vector3.UP,
			position + Vector3.UP, 1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		result = "Между игроком и врагом укрытие."
		return false
	health -= 1
	damaged.emit()
	phase = "down" if health == 0 else "stagger"
	remaining = 2.0 if health == 0 else 0.3
	result = "P%d попал в окно восстановления." % (slot + 1)
	return true


func reset() -> void:
	phase = "idle"
	remaining = 0.8
	health = 3
	attacks = 0
	_next = 0
	target = 0
	blast = false
	direction = Vector3.BACK
	aim = Vector3.ZERO
	_resolved = false
	result = "ожидание"
