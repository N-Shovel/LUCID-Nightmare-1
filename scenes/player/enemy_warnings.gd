extends Control
## Mote's enemy warnings (part of the "Mote-controlled HUD").
## When an enemy that's coming for you is off-screen or behind you, a red
## chevron at the screen edge points toward it. Closer enemies = brighter chevron.
## Enemies opt in by being in the "enemy" group with an is_threatening() method.
## Dims with GameState.mote_hud_strength (after Mote's confession in Ch. 3).

const COLOR := Color(1.0, 0.35, 0.45)
const WARN_DISTANCE := 12.0
const EDGE_MARGIN := 40.0

## Screen positions + strengths to draw this frame.
var _warnings: Array = []


func _process(_delta: float) -> void:
	_warnings.clear()
	var camera := get_viewport().get_camera_3d()
	if camera == null or GameState.mote_hud_strength <= 0.0:
		queue_redraw()
		return
	var center := size / 2.0
	var rect := Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy.has_method("is_threatening") or not enemy.is_threatening():
			continue
		var point: Vector3 = enemy.global_position + Vector3.UP
		var distance := camera.global_position.distance_to(point)
		# (A point exactly level with the camera has no place on screen.)
		if distance > WARN_DISTANCE or is_zero_approx(camera.to_local(point).z):
			continue
		var behind := camera.is_position_behind(point)
		var projected := camera.unproject_position(point)
		if not behind and rect.has_point(projected):
			continue  # On screen: you can already see it.
		var direction := projected - center
		if behind:
			direction = -direction
		if direction.length() < 0.001:
			direction = Vector2.DOWN
		direction = direction.normalized()
		_warnings.append([_clamp_to_rect(center, direction, rect), direction, 1.0 - distance / WARN_DISTANCE])
	queue_redraw()


func _clamp_to_rect(center: Vector2, direction: Vector2, rect: Rect2) -> Vector2:
	var half := rect.size / 2.0
	var scale_x := INF if is_zero_approx(direction.x) else half.x / absf(direction.x)
	var scale_y := INF if is_zero_approx(direction.y) else half.y / absf(direction.y)
	return center + direction * minf(scale_x, scale_y)


func _draw() -> void:
	for warning in _warnings:
		var point: Vector2 = warning[0]
		var direction: Vector2 = warning[1]
		var strength: float = warning[2]
		var color := COLOR
		color.a = (0.35 + 0.65 * strength) * GameState.mote_hud_strength
		var side := Vector2(-direction.y, direction.x)
		# A chevron: two strokes meeting at the tip.
		var tip := point + direction * 12.0
		draw_polyline(PackedVector2Array([tip - direction * 16.0 + side * 16.0, tip, tip - direction * 16.0 - side * 16.0]), color, 5.0, true)
