class_name ReadabilityRig
extends Node3D
## Two independent players and one enemy, with an explicit record of each strike outcome.

var camera_distance := 6.5
var collected: int = 0
var devices: Array[int] = [-1, -1]
var frozen := false
var finished := false
var diagnostics := false
var outcome := ""
var ability_cooldowns: Array[float] = [0.0, 0.0]
var read_input := true
@onready var players: Array[ReadabilityPlayer] = [$Player1, $Player2]
@onready var enemy: ReadabilityEnemy = $Enemy
@onready var cameras: Array[Camera3D] = [$Ui/Left/View/Camera, $Ui/Right/View/Camera]
@onready var _hud: RichTextLabel = $Ui/Info


func _ready() -> void:
	$Ui/Left/View.world_3d = get_viewport().world_3d
	$Ui/Right/View.world_3d = get_viewport().world_3d
	enemy.players = players
	$Presentation.configure(self)
	assign_devices()
	reset()
	$Style.configure(self)


func _physics_process(delta: float) -> void:
	if frozen:
		return
	if players[0].hits + players[1].hits >= 6:
		finish("ПОРАЖЕНИЕ · R — ещё попытка")
		return
	for slot in range(2):
		ability_cooldowns[slot] = maxf(0, ability_cooldowns[slot] - delta)
		if read_input:
			var move: Vector2 = read_move(slot)
			players[slot].wish = Vector3(move.x, 0, move.y).limit_length()
		if players[slot].position.y < -4:
			players[slot].reset_at(Vector3(-2 + slot * 4, 0.05, 3))


func _process(_delta: float) -> void:
	for slot in range(2):
		var focus: Vector3 = players[slot].visual.global_position + Vector3.UP
		cameras[slot].position = focus + Vector3(0, camera_distance * 0.625, camera_distance)
		cameras[slot].look_at(focus + Vector3.FORWARD * 3)
		players[slot].get_node("Visual/Label").text = players[slot].caption + (
				" ◇ ЦЕЛЬ" if enemy.phase == "windup" and enemy.target == slot else "")
	var objective := "После залпа щит гаснет → E: луч энергии. Разбейте щит и заберите кристалл."
	if enemy.health == 0:
		objective = "Щит разбит! Заберите золотой кристалл справа: E / ENTER." 
	_hud.text = "\n".join(PackedStringArray([
		"[b]68 · СЕРДЦЕ РУИН[/b] · защита команды %d/6 · ядро %d/3" % [
			maxi(0, 6 - players[0].hits - players[1].hits), enemy.health],
		outcome if finished else objective,
		"P1 WASD / ПРОБЕЛ · P2 стрелки / CTRL — ходьба / перекат",
		"E / ENTER — луч в стража (до 10 м) · пульт: стик / A / X · R заново · P пауза · F1 сравнения",
	]))
	if diagnostics:
		_hud.text += "\n" + enemy.result
		_hud.text += "\n" + $Style.readout() + "\n1 пиксели · 2 палитра · 3 дизеринг · 4 VFX · 5 метки · 6 камера"



func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and not frozen:
		var slot: int = devices.find(event.device)
		if slot >= 0:
			if event.button_index == JOY_BUTTON_A:
				players[slot].dodge_pressed = true
			if event.button_index == JOY_BUTTON_X:
				act(slot)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F1:
			diagnostics = not diagnostics
		KEY_SPACE:
			if not frozen and devices[0] < 0:
				players[0].dodge_pressed = true
		KEY_CTRL:
			if not frozen and devices[1] < 0:
				players[1].dodge_pressed = true
		KEY_E:
			if not frozen and devices[0] < 0:
				act(0)
		KEY_ENTER:
			if not frozen and devices[1] < 0:
				act(1)
		KEY_R:
			reset()
		KEY_P:
			set_frozen(not frozen)
		KEY_0:
			assign_devices()



func act(slot: int) -> void:
	if frozen:
		return
	if enemy.health == 0 and $Beacon.visible and players[slot].position.distance_to($Beacon.position) < 1.8:
		$Beacon.visible = false
		collected += 1
		$Presentation.cast(slot, true)
		finish("КРИСТАЛЛ СПАСЁН · R — повтор")
		return
	if ability_cooldowns[slot] > 0 or enemy.health == 0:
		return
	ability_cooldowns[slot] = 0.65
	var origin: Vector3 = players[slot].position + Vector3.UP
	var query := PhysicsRayQueryParameters3D.create(origin, enemy.position + Vector3.UP, 1)
	var in_range: bool = origin.distance_to(enemy.position + Vector3.UP) <= 10.0
	var clear: bool = get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var hit: bool = in_range and clear and enemy.phase == "recover"
	$Presentation.cast(slot, hit, in_range and clear)
	if hit:
		enemy.health -= 1
		enemy.damaged.emit()
		enemy.phase = "down" if enemy.health == 0 else "stagger"
		enemy.remaining = 0.3
	else:
		enemy.result = "Щит закрыт — дождитесь зелёного ядра." if clear and in_range else "Подойдите ближе: луч блокируют стены."


func set_frozen(value: bool) -> void:
	if finished and not value:
		return
	frozen = value
	enemy.set_physics_process(not value)
	for player in players:
		if value:
			player.settle_visual()
		player.set_physics_process(not value)
		player.animation.active = not value
		player.dodge_pressed = false


func reset() -> void:
	finished = false
	outcome = ""
	ability_cooldowns = [0.0, 0.0]
	$Presentation.reset()
	set_frozen(false)
	for slot in range(2):
		players[slot].reset_at(Vector3(-2 + slot * 4, 0.05, 3))
		players[slot].hits = 0
		players[slot].avoided = 0
	enemy.reset()
	$Beacon.visible = true
	collected = 0
	$Style.reset_phase()


func assign_devices() -> void:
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
			float(Input.is_physical_key_pressed(keys[3]))
			- float(Input.is_physical_key_pressed(keys[2])))


func finish(message: String) -> void:
	outcome = message
	set_frozen(true)
	finished = true
