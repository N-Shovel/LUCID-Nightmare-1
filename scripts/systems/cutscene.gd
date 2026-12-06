class_name Cutscene
extends RefCounted
## Helpers for story cutscenes. The camera stays in Ren's eyes and is turned by
## scripted moves, with dialogue in between (see "Approved adaptations" in CLAUDE.md).
##
## Every helper is a coroutine, so a cutscene reads top to bottom with `await`:
##
##   Cutscene.begin(player)
##   await Cutscene.look_at(player, clock.global_position, 1.5)
##   await Cutscene.say("ch1_opening_clock")
##   Cutscene.end(player)
##
## Area scripts check GameState.debug_skip_cutscenes themselves and jump straight
## to the cutscene's end result when it's on.
##
## SAFETY RULE: blocking dialogue and cutscenes lock the player's movement, so
## they may only START while the player is on safe, stable ground and out of
## danger. `await Cutscene.wait_until_safe(player)` before Cutscene.begin() or a
## story Cutscene.say() that isn't already inside a cutscene. In platforming or
## combat areas, use ambient lines instead: DialogueManager.start(id, false).


## Wait until the player is standing still-safe (see player.is_on_safe_ground())
## for a moment, so a cutscene never freezes them on a moving gear or mid-jump.
static func wait_until_safe(player: Node, danger_radius: float = 10.0) -> void:
	var safe_frames := 0
	# About 0.2 s of continuous safety, so a single-frame touch-down doesn't count.
	while safe_frames < 12:
		await player.get_tree().physics_frame
		if not is_instance_valid(player):
			return
		safe_frames = safe_frames + 1 if player.is_on_safe_ground(danger_radius) else 0


## Take control away from the player (letterbox bars slide in).
static func begin(player: Node) -> void:
	player.set_cutscene_mode(true)


## Give control back.
static func end(player: Node) -> void:
	player.set_cutscene_mode(false)


## Turn Ren's view to look at a world position over `seconds`.
## The body turns left/right (yaw) and the head tilts up/down (pitch), exactly
## like mouse look does, so control continues smoothly afterwards.
static func look_at(player: Node, point: Vector3, seconds: float) -> void:
	var to_point: Vector3 = point - player.camera.global_position
	# The player faces -Z, so "rotation.y = atan2(-x, -z)" faces the point.
	var yaw := atan2(-to_point.x, -to_point.z)
	var pitch := atan2(to_point.y, Vector2(to_point.x, to_point.z).length())
	# Take the short way around (never spin 350 degrees to turn 10).
	var current_yaw: float = player.rotation.y
	yaw = current_yaw + wrapf(yaw - current_yaw, -PI, PI)
	var tween: Tween = player.create_tween().set_parallel()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player, "rotation:y", yaw, seconds)
	tween.tween_property(player.head, "rotation:x", pitch, seconds)
	await tween.finished


## Tilt the head back to level (pitch 0) without turning.
static func look_level(player: Node, seconds: float) -> void:
	var tween: Tween = player.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player.head, "rotation:x", 0.0, seconds)
	await tween.finished


## Move the eyes up or down (sit = about -0.6, kneel = about -0.8, stand = 0).
static func set_eye_height(player: Node, offset: float, seconds: float) -> void:
	var tween: Tween = player.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player, "eye_offset", offset, seconds)
	await tween.finished


## Play a blocking conversation and wait until the player has read every line.
static func say(conversation_id: String) -> void:
	DialogueManager.start(conversation_id)
	while DialogueManager.is_active():
		await DialogueManager.dialogue_finished


## Wait a number of seconds.
static func wait(node: Node, seconds: float) -> void:
	await node.get_tree().create_timer(seconds).timeout
