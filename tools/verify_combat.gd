extends SceneTree
## Telegraph geometry, dodge timing and presentation-only comparisons; readability needs players.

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
	await _combat()
	await _readability()
	print("RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _combat() -> void:
	var rig: CombatRig = load("res://probes/62_combat/combat.tscn").instantiate()
	root.add_child(rig)
	rig.read_input = false
	var enemy: CombatEnemy = rig.enemy
	enemy.set_physics_process(false)
	await _ticks(10)
	var player: CombatPlayer = rig.players[0]
	var skeleton: Skeleton3D = player.get_node("Visual/Model/Character/Rig/Skeleton3D")
	var mesh: MeshInstance3D = skeleton.get_node("Mannequin")
	_check(skeleton.get_bone_count() == 53 and mesh.skin != null, "combat uses imported skinned actor")
	enemy.begin_attack()
	_check(enemy.target == 0 and enemy.phase == "windup" and not enemy.blast, "first attack clearly targets P1")
	var locked: Vector3 = enemy.aim
	var side: Vector3 = enemy.direction.cross(Vector3.UP)
	_check(enemy.threatens(enemy.position + enemy.direction * 3 + side * enemy.width * 0.49),
			"line interior is dangerous")
	_check(not enemy.threatens(enemy.position + enemy.direction * 3 + side * enemy.width * 0.51),
			"line exterior is safe")
	player.reset_at(Vector3(7, 0.05, 3))
	await _ticks(3)
	_check(enemy.aim == locked, "telegraph does not secretly track escaping target")
	enemy._physics_process(enemy.windup + 0.01)
	_check(player.hits == 0 and enemy.result.contains("вне зоны"), "leaving marked area avoids strike")
	rig.reset()
	enemy.set_physics_process(false)
	enemy.begin_attack()
	enemy._physics_process(enemy.windup + 0.01)
	_check(player.hits == 1 and rig.players[1].hits == 0, "line hits threatened player only")
	enemy.resolve_strike()
	_check(player.hits == 1 and enemy.attacks == 1, "one strike cannot damage twice")
	await _ticks(3)
	_check(player.animation.current_animation == &"Hit_Chest", "damage presents imported hit reaction")
	_check(not enemy.counter(0), "strike phase cannot be countered")
	enemy._physics_process(0.2)
	_check(not enemy.counter(0), "distant counter cannot damage enemy")
	player.reset_at(enemy.position + Vector3(0, 0.05, 2))
	_check(enemy.counter(0) and enemy.health == 2, "nearby counter works in recovery window")
	_check(not enemy.counter(0) and enemy.health == 2, "repeated counter cannot skip stagger")
	for repeat in range(2):
		enemy._physics_process(0.4)
		enemy.counter(0)
	_check(enemy.phase == "down" and enemy.health == 0, "three recovery counters defeat enemy")
	enemy._physics_process(2.1)
	_check(enemy.phase == "down" and enemy.health == 0, "defeated guardian stays down until restart")
	rig.reset()
	enemy.set_physics_process(false)
	enemy.begin_attack()
	player.dodge_pressed = true
	await _ticks(3)
	_check(player.invulnerable > 0 and player.animation.current_animation == &"Roll",
			"dodge activates timed immunity and imported roll")
	var immunity: float = player.invulnerable
	player.dodge_pressed = true
	await _ticks(2)
	_check(player.invulnerable < immunity, "cooldown rejects repeated dodge")
	enemy._physics_process(enemy.windup + 0.01)
	_check(player.hits == 0 and player.avoided == 1, "strike during dodge immunity is avoided")
	rig.reset()
	enemy.set_physics_process(false)
	enemy.begin_attack()
	player.dodge_pressed = true
	await _ticks(22)
	player.position = enemy.aim + Vector3.UP * 0.05
	enemy._physics_process(enemy.windup + 0.01)
	_check(player.invulnerable == 0 and player.hits == 1, "early dodge immunity ends before late strike")
	rig.reset()
	enemy.set_physics_process(false)
	enemy.attacks = 1
	enemy.begin_attack()
	var center: Vector3 = enemy.aim
	_check(enemy.blast and enemy.threatens(center + Vector3.RIGHT * (enemy.radius - 0.01)),
			"blast interior matches marked radius")
	_check(not enemy.threatens(center + Vector3.RIGHT * (enemy.radius + 0.01)),
			"outside blast radius is safe")
	rig.players[1].reset_at(center + Vector3(0.5, 0.05, 0))
	enemy._physics_process(enemy.windup + 0.01)
	_check(player.hits == 1 and rig.players[1].hits == 1, "blast can hit both players inside its area")
	rig.reset()
	enemy.set_physics_process(false)
	player.reset_at(Vector3(-6, 0.05, 0))
	enemy.begin_attack()
	enemy._physics_process(enemy.windup + 0.01)
	_check(player.hits == 0 and enemy.result.contains("укрытии"), "cover blocks marked strike")
	enemy.alternate = false
	rig.players[1].reset_at(Vector3(1, 0.05, -1))
	enemy.begin_attack()
	_check(enemy.target == 1, "nearest-target comparison selects closer player")
	enemy.alternate = true
	enemy.reset()
	enemy.begin_attack()
	enemy.begin_attack()
	_check(enemy.target == 1, "alternating policy changes threatened player")
	rig.set_frozen(true)
	var pose: Transform3D = player.visual.global_transform
	var timer: float = enemy.remaining
	await _ticks(30)
	_check(player.visual.global_transform.is_equal_approx(pose) and enemy.remaining == timer,
			"pause holds visual pose and attack clock without interpolation oscillation")
	rig.reset()
	_check(player.hits == 0 and enemy.attacks == 0 and not rig.frozen, "reset restores deterministic practice")
	_check(rig.get_node("Ui/Info").get_content_height() <= rig.get_node("Ui/Info").size.y,
			"combat readout fits")
	rig.players[0].hits = 6
	rig._physics_process(0.016)
	_check(rig.finished and rig.frozen, "team damage budget ends encounter")
	rig.reset()
	rig.enemy.health = 0
	rig.enemy.phase = "down"
	player.reset_at(Vector3(0, 0, -9))
	rig._physics_process(0.016)
	_check(rig.finished and rig.outcome.contains("ПОБЕДА"), "guardian defeat and exit complete encounter")
	rig.reset()
	_check(not rig.finished and player.hits == 0, "retry clears encounter outcome")
	rig.queue_free()
	await _ticks(3)


func _readability() -> void:
	var rig: ReadabilityRig = load("res://probes/68_readability/readability.tscn").instantiate()
	root.add_child(rig)
	rig.read_input = false
	await _ticks(15)
	rig.enemy.begin_attack()
	rig.set_frozen(true)
	var style: ReadabilityStyle = rig.get_node("Style")
	var viewport: SubViewport = rig.get_node("Ui/Left/View")
	var original_size: Vector2i = viewport.size
	var original_height: float = style.pixel_height(0)
	var pose: Transform3D = rig.players[0].visual.global_transform
	var aim: Vector3 = rig.enemy.aim
	var timer: float = rig.enemy.remaining
	style.shrink = 4
	style.levels = 8
	style.dither = true
	style.effects = false
	style.strong_cues = false
	style.apply_style()
	await _ticks(5)
	_check(viewport.size == original_size / 4, "pixelation reduces actual per-player render size")
	_check(absf(style.pixel_height(0) * 4 - original_height) < 1.0,
			"reported character height measures rendered pixels")
	var material: ShaderMaterial = rig.get_node("Ui/Left/View/Post/Screen").material
	_check(material.get_shader_parameter("levels") == 8 and material.get_shader_parameter("dither"),
			"palette and dither parameters reach post shader")
	_check(not rig.get_node("Effects").visible and not rig.players[0].get_node("Visual/Badge").visible,
			"effects and redundant cues can be compared independently")
	_check(not rig.get_node("Ui/NativeLeft").visible,
			"native cues can be disabled for a world-text comparison")
	_check(rig.enemy.aim == aim and rig.enemy.remaining == timer
			and rig.players[0].visual.global_transform.is_equal_approx(pose),
			"style switches preserve frozen encounter state")
	_check(rig.enemy.threatens(aim), "visual contrast cannot change hazard geometry")
	var near_height: float = style.pixel_height(0)
	rig.camera_distance = 12
	await _ticks(3)
	_check(style.pixel_height(0) < near_height, "farther camera reduces character pixel budget")
	style.shrink = 1
	style.levels = 256
	style.strong_cues = true
	style.apply_style()
	await _ticks(3)
	_check(viewport.size == original_size and rig.players[0].get_node("Visual/Badge").visible,
			"native resolution and cues restore")
	_check(rig.get_node("Ui/NativeLeft").visible
			and rig.get_node("Ui/NativeLeft/Player1").get_viewport() != viewport,
			"strong labels render outside the pixelated viewport")
	_check(rig.players[0].get_node("Visual/Badge/Triangle").visible
			and not rig.players[0].get_node("Visual/Badge/Square").visible
			and rig.players[1].get_node("Visual/Badge/Square").visible,
			"players have distinct shape cues as well as colour")
	rig.set_frozen(false)
	rig.enemy.set_physics_process(false)
	rig.players[0].reset_at(rig.get_node("Beacon").position)
	rig.act(0)
	_check(rig.collected == 0, "shield prevents premature crystal collection")
	rig.reset()
	rig.enemy.set_physics_process(false)
	rig.enemy.phase = "recover"
	rig.act(0)
	_check(rig.enemy.health == 2, "energy beam damages exposed core at range")
	rig.act(0)
	_check(rig.enemy.health == 2, "ability cooldown prevents repeated damage")
	rig.ability_cooldowns[0] = 0
	rig.enemy.phase = "windup"
	rig.act(0)
	_check(rig.enemy.health == 2, "closed shield rejects energy attack")
	rig.ability_cooldowns[0] = 0
	rig.enemy.phase = "recover"
	rig.players[0].reset_at(Vector3(0, 0.05, 9))
	rig.act(0)
	_check(rig.enemy.health == 2, "out of range beam cannot damage core")
	rig.ability_cooldowns[0] = 0
	rig.players[0].reset_at(Vector3(-6, 0.05, 0))
	rig.act(0)
	_check(rig.enemy.health == 2, "cover blocks player energy beam")
	rig.enemy.health = 0
	rig.enemy.phase = "down"
	rig.players[0].reset_at(rig.get_node("Beacon").position)
	rig.act(0)
	_check(rig.collected == 1 and not rig.get_node("Beacon").visible, "visible prop is actually interactive")
	rig.act(0)
	_check(rig.collected == 1, "collected prop cannot be counted twice")
	_check(rig.finished and rig.frozen, "crystal collection completes encounter")
	rig.set_frozen(false)
	_check(rig.frozen, "pause toggle cannot resume completed encounter")
	rig.reset()
	_check(rig.collected == 0 and rig.get_node("Beacon").visible, "replay restores interaction and combat")
	_check(style.levels == 256 and rig.camera_distance == 12, "replay preserves selected presentation")
	await _ticks(3)
	_check(rig.get_node("Ui/Info").get_content_height() <= rig.get_node("Ui/Info").size.y,
			"readability readout fits")
	rig.queue_free()
	await _ticks(3)
