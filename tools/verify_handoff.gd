extends SceneTree
## Input ownership across transitions and two timed co-op chains, without human-feel claims.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await _handoff()
	await _chains()
	print("RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _handoff() -> void:
	var rig: HandoffRig = load("res://probes/59_handoff/handoff.tscn").instantiate()
	root.add_child(rig)
	rig.read_input = false
	await _ticks(10)
	rig.interact(0)
	_check(rig.modes[0] == "enter" and rig.machines[0].driver == 0, "entry reserves rover")
	rig.players[1].reset_at(Vector3(-5, 0.05, 1))
	rig.interact(1)
	_check(rig.modes[1] == "walk", "second player cannot take a reserved device")
	rig.ability(0)
	_check(rig.machines[0].boost == 0, "entry cannot fire mounted ability")
	rig.cancel(0)
	_check(rig.modes[0] == "walk" and rig.machines[0].driver == -1,
			"entry cancellation releases reservation")
	rig.abort(1)
	rig.interact(0)
	await _ticks(25)
	_check(rig.modes[0] == "ride" and rig.players[0].seat == rig.machines[0].seat,
			"entry commits to mounted control")
	_check(not rig.players[0].available, "mounted character cannot walk")
	var start: Vector3 = rig.machines[0].position
	var partner: Vector3 = rig.players[1].position
	rig.moves[0] = Vector2(0, -1)
	await _ticks(30)
	_check(rig.machines[0].position.z < start.z - 1.5, "mounted movement drives rover")
	_check(rig.players[1].position.distance_to(partner) < 0.1, "driver input cannot move partner")
	_check(rig.players[0].position.distance_to(rig.machines[0].seat.global_position) < 0.01,
			"rider follows physical seat")
	rig.ability(0)
	await _ticks(10)
	_check(absf(rig.machines[0].velocity.z) > 8, "rover ability boosts speed")
	rig.moves[0] = Vector2.ZERO
	rig.interact(0)
	_check(rig.modes[0] == "exit", "exit has explicit transition")
	rig.ability(0)
	rig.cancel(0)
	_check(rig.modes[0] == "ride" and rig.machines[0].driver == 0, "cancelled exit keeps driver")
	rig.interact(0)
	await _ticks(25)
	_check(rig.modes[0] == "walk" and rig.machines[0].driver == -1, "exit releases device")
	_check(rig.players[0].seat == null and rig.players[0].available,
			"exit restores walking and clears seat")
	var left_at: Vector3 = rig.machines[0].position
	rig.moves[0] = Vector2(1, 0)
	await _ticks(20)
	_check(rig.machines[0].position.distance_to(left_at) < 0.02, "walking input cannot drive former rover")
	rig.abort(0)
	rig.machines[0].reset()
	await _ticks(10)
	rig.interact(0)
	await _ticks(25)
	var blockers: Array[StaticBody3D] = []
	for offset in [Vector3(-2, 0, 0), Vector3(2, 0, 0), Vector3(0, 0, -2), Vector3(0, 0, 2)]:
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.9, 3, 0.9)
		collider.shape = shape
		body.add_child(collider)
		body.position = rig.machines[0].position + offset + Vector3.UP
		rig.add_child(body)
		blockers.append(body)
	await _ticks(3)
	_check(not rig.exit_point(0).is_finite(), "all blocked exits are rejected")
	rig.interact(0)
	await _ticks(25)
	_check(rig.modes[0] == "ride" and rig.machines[0].driver == 0,
			"blocked exit preserves controllable device instead of losing player")
	for body in blockers:
		body.queue_free()
	await _ticks(3)
	rig.interact(0)
	await _ticks(25)
	_check(rig.modes[0] == "walk", "exit recovers when obstruction clears")
	for mode in ["enter", "ride", "exit"]:
		rig.abort(0)
		rig.machines[0].reset()
		await _ticks(8)
		rig.interact(0)
		if mode != "enter":
			await _ticks(25)
		if mode == "exit":
			rig.interact(0)
		_check(rig.modes[0] == mode, "failure setup in " + mode)
		rig.abort(0)
		await _ticks(25)
		_check(rig.modes[0] == "walk" and rig.controlled[0] == null
				and rig.machines[0].driver == -1 and rig.players[0].available,
				"failure clears handoff state in " + mode)
	rig.interact(1)
	await _ticks(25)
	_check(rig.controlled[1] == rig.machines[1], "second player independently mounts cannon")
	rig.ability(1)
	_check(rig.machines[1].shots == 1 and rig.machines[1].hits == 1,
			"mounted cannon ability ray hits target")
	rig.moves[1] = Vector2(1, 0)
	await _ticks(20)
	_check(absf(rig.machines[1].rotation.y) > 0.2, "stationary device accepts aiming input")
	rig.devices[1] = 77
	rig._on_connection_changed(77, false)
	_check(rig.modes[1] == "walk" and rig.machines[1].driver == -1
			and not rig.players[1].available, "disconnect releases cannon and reserves inactive slot")
	rig.set_connected(1, true)
	_check(rig.players[1].available and rig.players[1].seat == null, "reconnect restores walking")
	_check(rig.cameras.all(func(camera: Camera3D) -> bool: return camera.position.is_finite()),
			"both handoff cameras remain finite")
	_check(rig.get_node("Ui/Info").get_content_height() <= rig.get_node("Ui/Info").size.y,
			"handoff readout fits")
	rig.queue_free()
	await _ticks(3)


func _chains() -> void:
	var rig: ChainsRig = load("res://probes/60_chains/chains.tscn").instantiate()
	root.add_child(rig)
	rig.read_input = false
	await _ticks(10)
	var station: ChainStation = rig.station
	station.action(1)
	_check(station.phase == "idle" and station.rounds == 0, "responder cannot create own opportunity")
	station.action(0)
	_check(station.phase == "flight" and station.lane == 0, "launcher selects nearby lane")
	station.action(1)
	await _ticks(105)
	_check(station.rounds == 0 and station.misses == 1, "early catch window expires before arrival")
	await _ticks(40)
	for mode in range(2):
		station.mode = mode
		for leader in range(2):
			station.leader = leader
			for lane in range(3):
				rig.interrupt("test")
				rig.players[leader].reset_at(station.source(lane) + Vector3.UP * 0.05)
				rig.players[1 - leader].reset_at(station.destination(lane) + Vector3.UP * 0.05)
				await _ticks(3)
				var before: int = station.rounds
				station.action(leader)
				if mode == 0:
					await _ticks(80)
				station.action(1 - leader)
				await _ticks(4)
				_check(station.rounds == before + 1,
						"chain mode %d leader %d lane %d succeeds" % [mode, leader, lane])
				station.action(1 - leader)
				_check(station.rounds == before + 1, "repeated response cannot award twice")
	_check(station.contributions[0] > 0 and station.contributions[1] > 0,
			"both players contribute across role swaps")
	station.mode = 1
	station.leader = 0
	rig.interrupt("test")
	rig.players[1].reset_at(Vector3(4, 0.05, -3))
	station.action(0)
	var before: int = station.rounds
	station.action(1)
	_check(station.rounds == before and station.phase == "exposed", "wrong target cannot complete strike")
	await _ticks(80)
	_check(station.rounds == before and station.phase == "recover", "unanswered exposure times out")
	rig.interrupt("test")
	station.mode = 0
	station.action(0)
	rig.swap_roles()
	_check(station.phase == "idle" and station.catch_remaining == 0 and station.leader == 1,
			"role swap cancels in-flight attempt")
	station.action(1)
	rig.set_connected(0, false)
	_check(station.phase == "idle" and not station.pulse.visible, "disconnect removes active opportunity")
	station.action(1)
	_check(station.phase == "idle", "chain cannot start with missing partner")
	rig.set_connected(0, true)
	station.action(1)
	_check(station.phase == "flight", "reconnected pair can retry")
	rig.interrupt("test")
	station.action(1)
	rig.players[0].reset_at(station.source(0) + Vector3.UP * 0.05)
	station.action(0)
	await _ticks(10)
	_check(station.phase == "flight", "standing at launcher cannot bypass far-side catch")
	rig.interrupt("test")
	await _ticks(120)
	_check(station.phase == "idle" and station.remaining == 0,
			"interrupted attempt cannot later score or time out")
	_check(rig.get_node("Ui/Info").get_content_height() <= rig.get_node("Ui/Info").size.y,
			"chains readout fits")
	rig.queue_free()
	await _ticks(3)
