class_name ReadabilityStyle
extends Node
## Style preserves hit geometry and action timing. Measurements use rendered pixels.

var shrink: int = 1
var levels: int = 256
var dither := false
var effects := true
var strong_cues := true
var rig: ReadabilityRig
var _clock := 0.0
var _containers: Array[SubViewportContainer] = []
var _post: Array[ShaderMaterial] = []
var _marks: Array[Control] = []


func configure(owner_rig: ReadabilityRig) -> void:
	rig = owner_rig
	process_priority = 20
	for side in ["Left", "Right"]:
		_containers.append(rig.get_node("Ui/" + side))
		_post.append(rig.get_node("Ui/" + side + "/View/Post/Screen").material)
		_marks.append(rig.get_node("Ui/Native" + side))
	apply_style()


func _process(delta: float) -> void:
	if not is_instance_valid(rig):
		return
	if not rig.frozen:
		_clock += delta
	rig.get_node("Effects").visible = false
	for slot in range(2):
		for index in range(2):
			var label: Label = _marks[slot].get_node("Player%d" % (index + 1))
			label.text = ("△ P1" if index == 0 else "□ P2") + (
					" ! ЦЕЛЬ" if rig.enemy.phase == "windup" and rig.enemy.target == index else "")
			place_label(label, slot, rig.players[index].visual.global_position + Vector3.UP * 2.2)
		var threat: Label = _marks[slot].get_node("Threat")
		var phase_name: String = {"idle": "ожидание", "windup": (
				"КРУГ" if rig.enemy.blast else "ЛИНИЯ"), "strike": "УДАР",
				"recover": "КОНТРАТАКА", "stagger": "ПОПАДАНИЕ", "down": "ПОВЕРЖЕН"}[rig.enemy.phase]
		threat.text = "P%d · %s · %.1f с" % [rig.enemy.target + 1,
				phase_name, rig.enemy.remaining]
		place_label(threat, slot, rig.enemy.position + Vector3.UP * 2.8)
		var item: Label = _marks[slot].get_node("Item")
		place_label(item, slot, rig.get_node("Beacon").position + Vector3.UP * 1.8)
		item.text = "КРИСТАЛЛ · E" if rig.enemy.health == 0 else "КРИСТАЛЛ ПОД ЩИТОМ"
		item.visible = item.visible and rig.get_node("Beacon").visible


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if not rig.diagnostics:
		return
	match event.keycode:
		KEY_1:
			shrink = 1 if shrink == 4 else shrink * 2
		KEY_2:
			levels = 32 if levels == 256 else (8 if levels == 32 else 256)
		KEY_3:
			dither = not dither
		KEY_4:
			effects = not effects
		KEY_5:
			strong_cues = not strong_cues
		KEY_6:
			rig.camera_distance = 12.0 if rig.camera_distance < 10 else 8.0
		_:
			return
	apply_style()


func apply_style() -> void:
	for container in _containers:
		container.stretch_shrink = shrink
		container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for material in _post:
		material.set_shader_parameter("levels", levels)
		material.set_shader_parameter("dither", dither)
	rig.enemy.strong_cues = strong_cues
	rig.get_node("Effects").visible = false
	rig.get_node("Presentation").visible = effects
	rig.get_node("Beacon/Label").visible = not strong_cues
	for marks in _marks:
		marks.visible = strong_cues
	for player in rig.players:
		player.get_node("Visual/Label").visible = not strong_cues
		player.get_node("Visual/Badge").visible = strong_cues


func pixel_height(slot: int) -> float:
	var camera: Camera3D = rig.cameras[slot]
	var feet: Vector3 = rig.players[slot].visual.global_position
	return camera.unproject_position(feet).distance_to(
			camera.unproject_position(feet + Vector3.UP * 1.8))


func reset_phase() -> void:
	_clock = 0


func place_label(label: Label, slot: int, point: Vector3) -> void:
	var camera: Camera3D = rig.cameras[slot]
	label.visible = camera.is_position_in_frustum(point)
	var pixels: Vector2 = camera.unproject_position(point)
	var size: Vector2 = _containers[slot].get_node("View").size
	label.position = pixels / size * _containers[slot].size - label.size * 0.5


func readout() -> String:
	var size: Vector2i = _containers[0].get_node("View").size
	return ("Вид %d×%d · персонаж %.0f / %.0f px · палитра %d · дизеринг %s\n"
			+ "Эффекты %s · подсказки %s · дистанция %.0f м") % [size.x, size.y,
			pixel_height(0), pixel_height(1), levels, "да" if dither else "нет",
			"да" if effects else "нет", "да" if strong_cues else "нет", rig.camera_distance]
