class_name ChainsRig
extends Node3D
## One shared room, two independent intentions; swapping roles cancels the in-flight attempt.

var devices: Array[int] = [-1, -1]
var read_input := true
@onready var players: Array[ChainPlayer] = [$Player1, $Player2]
@onready var station: ChainStation = $Station
@onready var _hud: RichTextLabel = $Ui/Info


func _ready() -> void:
	station.players = players
	Input.joy_connection_changed.connect(_on_connection_changed)
	assign_devices()


func _physics_process(_delta: float) -> void:
	if read_input:
		for slot in range(2):
			var move: Vector2 = read_move(slot)
			players[slot].wish = Vector3(move.x, 0, move.y)
	if players.any(func(player: ChainPlayer) -> bool: return player.position.y < -4):
		interrupt("Падение: попытка сброшена.")


func _process(_delta: float) -> void:
	_hud.text = "\n".join(PackedStringArray([
		"[b]60 · ЦЕПОЧКА ДВУХ ДЕЙСТВИЙ[/b] · " + (
			"запуск / захват" if station.mode == 0 else "раскрыть / ударить"),
		"Этап: %s · осталось %.2f с · окно захвата %.2f с" % [
			{"idle": "готовы", "flight": "полёт", "exposed": "уязвимость",
			"recover": "повтор"}[station.phase],
			station.remaining, station.catch_remaining],
		"Цепочек %d · промахов %d · действий P1/P2: %d / %d" % [station.rounds,
			station.misses, station.contributions[0], station.contributions[1]],
		station.message,
		"P1 WASD / E · P2 стрелки / ENTER · пульт: стик / X",
		"TAB другая цепочка · R заново · F / DELETE сбой · 0 назначить пульты",
		"1 уязвимость %.1f с · 2 сменить роли: начинает P%d" % [
			station.exposure_time, station.leader + 1],
		"3 полёт %.1f с · 4 захват %.1f с" % [station.flight_time, station.catch_duration],
		"5 / 6 подключение P1/P2: %s / %s" % [
			"да" if players[0].available else "нет", "да" if players[1].available else "нет"],
		"Начинающий выбирает ближнюю площадку; партнёр занимает дальнюю и отвечает.",
		"[color=#66ccff]гипотеза: оба выбирают позицию и момент, роли можно поменять[/color]",
	]))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		var slot: int = devices.find(event.device)
		if slot >= 0 and event.button_index == JOY_BUTTON_X:
			station.action(slot)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_E:
			if devices[0] < 0:
				station.action(0)
		KEY_ENTER:
			if devices[1] < 0:
				station.action(1)
		KEY_F, KEY_DELETE:
			interrupt("Сбой: попытка сброшена, роли сохранены.")
		KEY_R:
			station.rounds = 0
			station.misses = 0
			station.contributions.assign([0, 0])
			interrupt("Новая серия.")
		KEY_TAB:
			station.mode = 1 - station.mode
			interrupt("Другая цепочка.")
		KEY_1:
			station.exposure_time = 2.0 if station.exposure_time < 1.0 else 0.6
			interrupt("Изменено окно уязвимости.")
		KEY_2:
			swap_roles()
		KEY_3:
			station.flight_time = 2.0 if station.flight_time < 1.9 else 1.2
			interrupt("Изменено время полёта.")
		KEY_4:
			station.catch_duration = 0.4 if station.catch_duration < 0.35 else 0.2
			interrupt("Изменено окно захвата.")
		KEY_5, KEY_6:
			var slot: int = event.keycode - KEY_5
			set_connected(slot, not players[slot].available)
		KEY_0:
			assign_devices()


func swap_roles() -> void:
	station.leader = 1 - station.leader
	interrupt("Роли поменялись; выберите новую полосу.")


func interrupt(reason: String) -> void:
	station.reset_attempt()
	for slot in range(2):
		players[slot].reset_at(Vector3(-4, 0.05, 3 if slot == station.leader else -3))
	station.message = reason


func set_connected(slot: int, present: bool) -> void:
	players[slot].available = present
	interrupt("Подключение изменилось; попытка отменена.")


func assign_devices() -> void:
	var pads: Array[int] = Input.get_connected_joypads()
	devices[1] = pads[0] if pads.size() > 0 else -1
	devices[0] = pads[1] if pads.size() > 1 else -1
	for player in players:
		player.available = true
	interrupt("Выберите полосу и согласуйте момент ответа.")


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


func _on_connection_changed(device: int, present: bool) -> void:
	if not present and devices.has(device):
		set_connected(devices.find(device), false)
