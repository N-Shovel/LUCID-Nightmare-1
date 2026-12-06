extends Control
## Mote's hint arrow (part of the "Mote-controlled HUD").
## Points to the nearest node in the "mote_hint" group. Such nodes provide
## get_hint_position() (DreamError does, when its show_mote_hint is on).
## - Target on screen: a small diamond floats over it.
## - Target off screen or behind you: an arrow at the screen edge points the way.
## Its brightness follows GameState.mote_hud_strength, so it dims after Mote's
## confession in Ch. 3.

const COLOR := Color(0.98, 0.93, 0.78)
const EDGE_MARGIN := 60.0

var _screen_point := Vector2.ZERO
var _on_screen := false
var _has_target := false


func _process(_delta: float) -> void:
	_has_target = false
	var camera := get_viewport().get_camera_3d()
	if camera == null or GameState.mote_hud_strength <= 0.0:
		queue_redraw()
		return
	var best: Vector3
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("mote_hint"):
		var point: Vector3 = node.get_hint_position()
		var d := camera.global_position.distance_to(point)
		if d < best_distance:
			best_distance = d
			best = point
	if best_distance == INF:
		queue_redraw()
		return
	_has_target = true

	# A point exactly level with the camera's lens plane (e.g. straight overhead
	# while looking ahead) can't be projected: nudge it a little to the front.
	var local := camera.global_transform.affine_inverse() * best
	if absf(local.z) < 0.01:
		local.z = -0.01
		best = camera.global_transform * local
	var behind := camera.is_position_behind(best)
	var point_2d := camera.unproject_position(best)
	var rect := Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN)
	_on_screen = not behind and rect.has_point(point_2d)
	if _on_screen:
		_screen_point = point_2d
	else:
		# Behind the camera, the projected point is mirrored; flip it back.
		var center := size / 2.0
		var direction := (point_2d - center)
		if behind:
			direction = -direction
		if direction.length() < 0.001:
			direction = Vector2.DOWN
		_screen_point = _clamp_to_rect(center, direction.normalized(), rect)
	queue_redraw()


## Walk from the center along `direction` until hitting the edge of `rect`.
func _clamp_to_rect(center: Vector2, direction: Vector2, rect: Rect2) -> Vector2:
	var half := rect.size / 2.0
	var scale_x := INF if is_zero_approx(direction.x) else half.x / absf(direction.x)
	var scale_y := INF if is_zero_approx(direction.y) else half.y / absf(direction.y)
	return center + direction * minf(scale_x, scale_y)


func _draw() -> void:
	if not _has_target:
		return
	var color := COLOR
	color.a = 0.85 * GameState.mote_hud_strength
	if _on_screen:
		var bob := sin(Time.get_ticks_msec() / 250.0) * 4.0
		var p := _screen_point + Vector2(0, -40 + bob)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -10), p + Vector2(8, 0), p + Vector2(0, 10), p + Vector2(-8, 0)]), color)
	else:
		var direction := (_screen_point - size / 2.0).normalized()
		var side := Vector2(-direction.y, direction.x)
		var tip := _screen_point + direction * 14.0
		draw_colored_polygon(PackedVector2Array([tip, _screen_point - direction * 8.0 + side * 12.0, _screen_point - direction * 8.0 - side * 12.0]), color)
