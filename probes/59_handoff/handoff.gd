class_name HandoffRig
extends Node3D
## Reserve on entry, commit after a delay; exit is committed only after finding clear ground.

@export var transition_time := 0.35
var modes: Array[String] = ["walk", "walk"]
var devices: Array[int] = [-1, -1]
var connected: Array[bool] = [true, true]
var timers: Array[float] = [0.0, 0.0]
var controlled: Array[HandoffDevice] = [null, null]
var messages: Array[String] = ["подойди к устройству", "подойди к устройству"]
var read_input := true
var moves: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
@onready var players: Array[HandoffPlayer] = [$Player1, $Player2]
@onready var machines: Array[HandoffDevice] = [$Rover, $Cannon]
@onready var cameras: Array[Camera3D] = [$Ui/Left/View/Camera, $Ui/Right/View/Camera]
@onready var _hud: RichTextLabel = $Ui/Info


func _ready() -> void:
	$Ui/Left/View.world_3d = get_viewport().world_3d
	$Ui/Right/View.world_3d = get_viewport().world_3d
	Input.joy_connection_changed.connect(_on_connection_changed)
	assign_devices()


func _physics_process(delta: float) -> void:
	for machine in machines:
		machine.wish = Vector2.ZERO
		if machine.position.y < -4:
			if machine.driver >= 0:
				abort(machine.driver)
			machine.reset()
	for slot in range(2):
		if players[slot].position.y < -4:
			abort(slot)
		timers[slot] = maxf(0, timers[slot] - delta)
		if modes[slot] == "enter" and timers[slot] == 0:
			modes[slot] = "ride"
			players[slot].seat = controlled[slot].seat
		elif modes[slot] == "exit" and timers[slot] == 0:
			var point: Vector3 = exit_point(slot)
			if point.is_finite():
				_release(slot, point)
			else:
				modes[slot] = "ride"
				messages[slot] = "Выход закрыт: отъедь и повтори."
		players[slot].wish = Vector3.ZERO
		if read_input:
			moves[slot] = read_move(slot)
		route_move(slot, moves[slot])


func _process(delta: float) -> void:
	for slot in range(2):
		var focus: Vector3 = players[slot].visual.global_position + Vector3.UP
		var yaw := 0.0
		if controlled[slot] != null:
			focus = controlled[slot].visual.global_position + Vector3.UP * 1.5
			yaw = controlled[slot].visual.rotation.y
		var desired: Vector3 = focus + Basis(Vector3.UP, yaw) * Vector3(0, 4, 7)
		cameras[slot].position = cameras[slot].position.lerp(desired, 1 - exp(-12 * delta))
		cameras[slot].look_at(focus)
	_hud.text = "\n".join(PackedStringArray([
		"[b]59 · ПЕШКОМ → УСТРОЙСТВО → ПЕШКОМ[/b]",
		"P1: %s · %s" % [caption(modes[0]), messages[0]],
		"P2: %s · %s" % [caption(modes[1]), messages[1]],
		"Ровер %.1f м/с · разгон %.1f с · пушка: %d / %d" % [machines[0].velocity.length(),
			machines[0].boost, machines[1].hits, machines[1].shots],
		"P1 WASD · E вход/выход · ПРОБЕЛ способность · Q отмена · F сбой",
		"P2 стрелки · ENTER вход/выход · CTRL способность · BACKSPACE отмена · DELETE сбой",
		"Пульт: стик · X вход/выход · A способность · B отмена · Y сбой",
		"Ровер: W/S газ, A/D поворот, способность — разгон; пушка: A/D прицел, способность — огонь",
		"1 / 2 отключение: %s / %s · 0 назначить пульты · R сброс" % [
			"нет" if connected[0] else "да", "нет" if connected[1] else "да"],
		"3 переход: %.2f с · проверь сбой во время входа и выхода" % transition_time,
		"[color=#66ccff]гипотеза: ввод и камера меняют хозяина без потери управления[/color]",
	]))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		var slot: int = devices.find(event.device)
		if slot >= 0:
			match event.button_index:
				JOY_BUTTON_X:
					interact(slot)
				JOY_BUTTON_A:
					ability(slot)
				JOY_BUTTON_B:
					cancel(slot)
				JOY_BUTTON_Y:
					abort(slot)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if devices[0] >= 0 and event.keycode in [KEY_E, KEY_SPACE, KEY_Q]:
		return
	if devices[1] >= 0 and event.keycode in [KEY_ENTER, KEY_CTRL, KEY_BACKSPACE]:
		return
	match event.keycode:
		KEY_E:
			interact(0)
		KEY_ENTER:
			interact(1)
		KEY_SPACE:
			ability(0)
		KEY_CTRL:
			ability(1)
		KEY_Q:
			cancel(0)
		KEY_BACKSPACE:
			cancel(1)
		KEY_F:
			abort(0)
		KEY_DELETE:
			abort(1)
		KEY_1, KEY_2:
			var slot: int = event.keycode - KEY_1
			set_connected(slot, not connected[slot])
		KEY_0:
			assign_devices()
		KEY_R:
			for slot in range(2):
				abort(slot)
			for machine in machines:
				machine.reset()
		KEY_3:
			transition_time = 1.0 if transition_time < 0.5 else 0.35


func interact(slot: int) -> void:
	if not connected[slot]:
		return
	if modes[slot] == "ride":
		modes[slot] = "exit"
		timers[slot] = transition_time
		controlled[slot].wish = Vector2.ZERO
		controlled[slot].velocity = Vector3.ZERO
	elif modes[slot] == "walk":
		var machine: HandoffDevice = nearest(slot)
		if machine == null:
			messages[slot] = "Далеко, стена или устройство занято."
		else:
			machine.driver = slot
			controlled[slot] = machine
			modes[slot] = "enter"
			timers[slot] = transition_time
			players[slot].available = false
			players[slot].velocity = Vector3.ZERO
			messages[slot] = "Ровер: разгон" if machine.mobile else "Пушка: огонь"


func nearest(slot: int) -> HandoffDevice:
	var selected: HandoffDevice = null
	var distance := 3.0
	for machine in machines:
		var candidate: float = players[slot].position.distance_to(machine.position)
		var query := PhysicsRayQueryParameters3D.create(
				players[slot].position + Vector3.UP, machine.seat.global_position, 1)
		if machine.driver < 0 and candidate < distance:
			if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
				selected = machine
				distance = candidate
	return selected


func route_move(slot: int, move: Vector2) -> void:
	if not connected[slot]:
		return
	if modes[slot] == "walk":
		players[slot].wish = Vector3(move.x, 0, move.y).limit_length()
	elif modes[slot] == "ride":
		controlled[slot].wish = move.limit_length()


func ability(slot: int) -> void:
	if connected[slot] and modes[slot] == "ride":
		controlled[slot].use_ability()


func cancel(slot: int) -> void:
	if modes[slot] == "enter":
		_release(slot, players[slot].position)
	elif modes[slot] == "exit":
		modes[slot] = "ride"
		timers[slot] = 0
	elif modes[slot] == "ride":
		interact(slot)


func exit_point(slot: int) -> Vector3:
	var machine: HandoffDevice = controlled[slot]
	for offset in [Vector3(-2, 0, 0), Vector3(2, 0, 0), Vector3(0, 0, 2), Vector3(0, 0, -2)]:
		var point: Vector3 = machine.global_transform * offset
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2, point + Vector3.DOWN * 3, 1)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.8:
			continue
		point = hit.position + Vector3.UP * 0.05
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = players[slot].get_node("Collision").shape
		query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.825)
		query.collision_mask = 7
		query.exclude = [players[slot].get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(query).is_empty():
			return point
	return Vector3.INF


func abort(slot: int) -> void:
	_release(slot, Vector3(-5 + slot * 10, 0.05, 2))
	messages[slot] = "Сбой: управление возвращено персонажу."


func set_connected(slot: int, present: bool) -> void:
	abort(slot)
	connected[slot] = present
	players[slot].available = present


func assign_devices() -> void:
	for slot in range(2):
		set_connected(slot, true)
	var pads: Array[int] = Input.get_connected_joypads()
	devices[1] = pads[0] if pads.size() > 0 else -1
	devices[0] = pads[1] if pads.size() > 1 else -1


func read_move(slot: int) -> Vector2:
	if devices[slot] >= 0:
		var value := Vector2(Input.get_joy_axis(devices[slot], JOY_AXIS_LEFT_X),
				Input.get_joy_axis(devices[slot], JOY_AXIS_LEFT_Y))
		return value.limit_length() if value.length() > 0.2 else Vector2.ZERO
	var keys: Array[Key] = [KEY_A, KEY_D, KEY_W, KEY_S]
	if slot == 1:
		keys.assign([KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN])
	return Vector2(float(Input.is_physical_key_pressed(keys[1]))
			- float(Input.is_physical_key_pressed(keys[0])),
			float(Input.is_physical_key_pressed(keys[3])) - float(Input.is_physical_key_pressed(keys[2])))


func caption(mode: String) -> String:
	return {"walk": "пешком", "enter": "вход", "ride": "управление", "exit": "выход"}[mode]


func _release(slot: int, point: Vector3) -> void:
	if controlled[slot] != null:
		controlled[slot].release()
	controlled[slot] = null
	modes[slot] = "walk"
	timers[slot] = 0
	players[slot].seat = null
	moves[slot] = Vector2.ZERO
	players[slot].available = connected[slot]
	players[slot].reset_at(point)
	cameras[slot].position = point + Vector3(0, 5, 7)
	messages[slot] = "Пешком: подойди к свободному устройству."


func _on_connection_changed(device: int, present: bool) -> void:
	if not present and devices.has(device):
		set_connected(devices.find(device), false)
