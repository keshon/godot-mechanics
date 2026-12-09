class_name ReadabilityPresentation
extends Node3D
## Authored geometry and pooled effects respond to combat events, on the render clock.
var rig: Node3D
var clock := 0.0
var impact := 0.0
var shot := 0.0
var shot_slot := 0
var shot_hit := false
var shot_clear := true
var last_hits := 0


func configure(owner_rig: Node3D) -> void:
	$Beam.material_override = $Beam.material_override.duplicate()
	$Shock.material_override = $Shock.material_override.duplicate()
	rig = owner_rig
	rig.enemy.struck.connect(_strike)
	rig.enemy.damaged.connect(_damage)


func _process(delta: float) -> void:
	if not is_instance_valid(rig):
		return
	if not rig.frozen:
		clock += delta
		impact = maxf(0, impact - delta)
		shot = maxf(0, shot - delta)
	var count: int = rig.players[0].hits + rig.players[1].hits
	if count > last_hits:
		$Overlay/Flash.color = Color(1, 0.12, 0.04, 0.2)
	last_hits = count
	$Overlay/Flash.color.a = move_toward($Overlay/Flash.color.a, 0, delta * 0.8)
	$Shield.visible = rig.enemy.phase in ["idle", "windup", "strike"]
	$Shield.rotation.y = clock * 0.2
	$Motes.speed_scale = 0.0 if rig.frozen else 1.0
	var charging: bool = rig.enemy.phase == "windup"
	$Charge.visible = charging
	$Charge.position = rig.enemy.position + Vector3.UP * 1.3
	var charge: float = clampf(1.0 - rig.enemy.remaining / rig.enemy.windup, 0, 1)
	$Charge.scale = Vector3.ONE * (0.4 + charge * 1.2)
	$Charge.rotation = Vector3(clock * 2, clock * 3, clock)
	$Sparks.speed_scale = 0.0 if rig.frozen else 1.0
	$Shock.visible = impact > 0
	$Sparks.emitting = impact > 0.35
	$Shock.scale = Vector3.ONE * (0.1 + (1.0 - impact / 0.6) * 4)
	$Sparks.position = $Shock.position + Vector3.UP
	$Beam.visible = shot > 0
	if shot > 0:
		var start: Vector3 = rig.players[shot_slot].visual.global_position + Vector3.UP
		var end: Vector3 = rig.enemy.position + Vector3.UP
		if not shot_clear:
			end = start + (end - start).normalized() * 0.7
		$Beam.position = (start + end) * 0.5
		$Beam.look_at(end)
		$Beam.scale = Vector3(shot * 1.5, shot * 1.5, start.distance_to(end))
		$Beam.material_override.albedo_color = rig.players[shot_slot].tint if shot_hit else Color(0.5, 0.7, 1)
	$Exit.visible = rig.enemy.health == 0
	$Exit/Portal.rotation.y = clock
	$Exit/Portal.scale = Vector3.ONE * (1 + sin(clock * 3) * 0.08)
	$CoreLight.light_energy = 1.5 + charge * 5 if charging else 0.5
	$CoreLight.position = rig.enemy.position + Vector3.UP * 2
	$EnemyBeam.visible = rig.enemy.phase == "strike" and not rig.enemy.blast
	$EnemyBeam.position = rig.enemy.position + rig.enemy.direction * rig.enemy.reach * 0.5 + Vector3.UP
	$EnemyBeam.rotation.y = atan2(-rig.enemy.direction.x, -rig.enemy.direction.z)
	$EnemyBeam.scale = Vector3(rig.enemy.width, 1.5, rig.enemy.reach)
	for slot in range(2):
		var trail: CPUParticles3D = get_node("Trail%d" % slot)
		trail.position = rig.players[slot].visual.global_position + Vector3.UP * 0.6
		trail.emitting = rig.players[slot].invulnerable > 0 and not rig.frozen
		trail.speed_scale = 0.0 if rig.frozen else 1.0


func cast(slot: int, hit: bool, clear_path: bool = true) -> void:
	rig.players[slot].attack_at(rig.enemy.position)
	shot = 0.3
	shot_slot = slot
	shot_hit = hit
	shot_clear = clear_path
	if hit:
		_damage()


func reset() -> void:
	impact = 0
	shot = 0
	clock = 0
	last_hits = 0
	$Overlay/Flash.color.a = 0
	$Sparks.emitting = false


func _strike() -> void:
	impact = 0.6
	$Shock.position = rig.enemy.aim + Vector3.UP * 0.12 if rig.enemy.blast else rig.enemy.position + rig.enemy.direction * 3 + Vector3.UP * 0.12
	$Shock.material_override.albedo_color = Color(1, 0.18, 0.03)
	$Sparks.restart()


func _damage() -> void:
	impact = 0.6
	$Shock.position = rig.enemy.position + Vector3.UP * 0.12
	$Shock.material_override.albedo_color = Color(0.15, 1, 0.8)
	$Sparks.restart()
