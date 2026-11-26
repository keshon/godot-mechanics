class_name ChainStation
extends Node3D
## Launch/catch and expose/strike share roles but differ in when the second player must commit.

@export var flight_time := 1.6
@export var exposure_time := 1.2
@export var catch_duration := 0.3
var mode: int = 0
var leader: int = 0
var phase := "idle"
var remaining := 0.0
var catch_remaining := 0.0
var lane: int = 0
var rounds: int = 0
var misses: int = 0
var contributions: Array[int] = [0, 0]
var succeeded := false
var cooldown: Array[float] = [0.0, 0.0]
var players: Array[ChainPlayer] = []
var message := "Первый выбирает полосу и момент. Второй готовит ответ."
var _previous := Vector3.ZERO
var _current := Vector3.ZERO
@onready var pulse: MeshInstance3D = $Pulse
@onready var targets: Array[MeshInstance3D] = [$Target0/Mesh, $Target1/Mesh, $Target2/Mesh]


func _ready() -> void:
	process_physics_priority = 10
	for target in targets:
		target.material_override = target.material_override.duplicate()
	reset_attempt()


func _physics_process(delta: float) -> void:
	_previous = _current
	for slot in range(2):
		cooldown[slot] = maxf(0, cooldown[slot] - delta)
	catch_remaining = maxf(0, catch_remaining - delta)
	if phase == "idle":
		return
	remaining = maxf(0, remaining - delta)
	if phase == "flight":
		_current = source(lane).lerp(destination(lane), 1.0 - remaining / flight_time) + Vector3.UP
		var catcher: ChainPlayer = players[1 - leader]
		if (catch_remaining > 0 and catcher.available and catcher.position.z < -1.0
				and _current.z < -1.0
				and (catcher.position + Vector3.UP).distance_to(_current) < 1.1):
			_success()
		elif remaining == 0:
			_miss("Импульс пропущен: нужна позиция и короткое окно захвата.")
	elif remaining == 0:
		if phase == "exposed":
			_miss("Окно уязвимости закончилось.")
		else:
			phase = "idle"


func _process(_delta: float) -> void:
	pulse.visible = phase == "flight"
	pulse.position = _previous.lerp(_current, Engine.get_physics_interpolation_fraction())
	$CatchRing.visible = phase == "flight" and catch_remaining > 0
	if not players.is_empty():
		$CatchRing.global_position = players[1 - leader].visual.global_position + Vector3.UP * 0.08
	for index in range(3):
		var color := Color(0.2, 0.55, 0.65)
		if index == lane:
			if phase == "exposed":
				color = Color(1, 0.75, 0.2)
			elif phase == "recover":
				color = Color(0.3, 0.85, 0.4) if succeeded else Color(0.9, 0.3, 0.2)
		targets[index].material_override.albedo_color = color
	$RoleLabel.text = "P%d: %s   →   P%d: %s" % [leader + 1,
			"запуск" if mode == 0 else "раскрытие", 2 - leader,
			"захват" if mode == 0 else "удар"]


func action(slot: int) -> void:
	if not players.all(func(player: ChainPlayer) -> bool: return player.available):
		message = "Для цепочки нужны оба подключённых игрока."
		return
	if not players[slot].available or cooldown[slot] > 0:
		return
	if slot == leader:
		if phase != "idle":
			message = "Дождитесь результата текущей цепочки."
			return
		var chosen: int = clampi(roundi(players[slot].position.x / 4.0) + 1, 0, 2)
		if players[slot].position.distance_to(source(chosen)) > 1.7:
			message = "Начало цепочки — с одной из трёх ближних площадок."
			return
		lane = chosen
		contributions[slot] += 1
		phase = "flight" if mode == 0 else "exposed"
		remaining = flight_time if mode == 0 else exposure_time
		_current = source(lane) + Vector3.UP
		_previous = _current
		cooldown[slot] = 0.3
		message = "Полоса %d: партнёр выбирает момент ответа." % (lane + 1)
	elif phase == "flight":
		catch_remaining = catch_duration
		cooldown[slot] = 0.6
		message = "Окно захвата открыто."
	elif phase == "exposed":
		cooldown[slot] = 0.35
		if players[slot].position.distance_to(destination(lane)) < 1.7:
			_success()
		else:
			misses += 1
			message = "Удар мимо: подойди к раскрытой цели."
	else:
		message = "Партнёр ещё не создал возможность."


func reset_attempt() -> void:
	phase = "idle"
	succeeded = false
	remaining = 0
	catch_remaining = 0
	cooldown.assign([0.0, 0.0])
	pulse.visible = false


func source(index: int) -> Vector3:
	return Vector3(-4 + index * 4, 0, 3)


func destination(index: int) -> Vector3:
	return Vector3(-4 + index * 4, 0, -3)


func _success() -> void:
	succeeded = true
	rounds += 1
	contributions[1 - leader] += 1
	phase = "recover"
	remaining = 0.6
	catch_remaining = 0
	message = "Цепочка завершена обоими. Смените полосу или роли."


func _miss(reason: String) -> void:
	succeeded = false
	misses += 1
	phase = "recover"
	remaining = 0.6
	catch_remaining = 0
	message = reason
