extends Node
## The Phase 2b checks. Started by tests/phase2b_test.gd (see there for how to run).
## Part 1: the changes made before 2b (noticed errors return to normal, the
## Drowsiness floor, no harm while movement is locked, 1-3's puzzle dialogue).
## Part 2: the Lamplighter fight, the closing cutscene, Anchor 1 and Dawnbreak.

var _failures := 0


func _ready() -> void:
	GameState.debug_skip_cutscenes = true
	await _test_errors_return_to_normal()
	await _test_drowsiness_floor()
	await _test_locked_means_safe()
	await _test_1_3_puzzle_dialogue()
	await _test_arena_anomalies()
	await _test_boss_intro_and_phase_1()
	await _test_boss_phase_2()
	await _test_boss_phase_3()
	await _test_anchor_and_fall()
	await _test_debug_starts_and_cutscenes()
	await _test_pulse_reaches_every_target()
	await _test_dawnbreak()
	print("\nphase2b_test: %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Helpers (same as phase2a_checks.gd) -------------------------------------------

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok    ", description)
	else:
		_failures += 1
		printerr("  FAIL  ", description)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _load_area(area_id: String) -> Node:
	GameState.go_to_area(area_id)
	await _frames(3)
	# Bigger areas take more than a few frames to load: wait for the scene (up to ~10 s).
	for i in 600:
		if not LoadingScreen.is_busy() and get_tree().current_scene != null:
			break
		await _frames(1)
	return get_tree().current_scene


func _pump_dialogue(max_frames: int, done: Callable) -> void:
	for i in max_frames:
		if done.call():
			return
		if DialogueManager.is_active():
			DialogueManager.advance()
		await get_tree().physics_frame


func _release_all() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "jump", "interact", "lens"]:
		Input.action_release(action)


func _place(player: Node3D, position: Vector3, yaw_degrees: float) -> void:
	await _pump_dialogue(600, func(): return not DialogueManager.is_active() or not DialogueManager._blocking)
	while player._asleep:
		await get_tree().physics_frame
	await _frames(20)
	OS.delay_msec(300)
	player.global_position = position
	player._fall_start_y = position.y
	player.rotation.y = deg_to_rad(yaw_degrees)
	player.head.rotation.x = 0.0
	player.velocity = Vector3.ZERO


## A REAL Pulse: Ren turns to `point` and Left Click goes through the normal input
## path (player -> Pulse.try_pulse, with its range, cone and line-of-sight checks).
## Only the cooldown is skipped, so tests can fire several in a row.
func _real_pulse(player: Node3D, point: Vector3) -> void:
	await Cutscene.look_at(player, point, 0.02)
	player.pulse._cooldown_left = 0.0
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = "pulse"
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
	await _frames(2)


## Stand 3 m from the Lamplighter (on whichever side stays inside the arena and
## clear of the Dusk Lantern) and hit him with a real Pulse.
func _pulse_lamplighter(player: Node3D, lamplighter: Node3D) -> void:
	lamplighter.stop_moving()
	var flat := Vector3(lamplighter.global_position.x, 0, lamplighter.global_position.z)
	var out := flat.normalized() if flat.length() > 0.1 else Vector3.BACK
	var spot := flat + out * 3.0
	if spot.length() > 12.0:
		spot = flat - out * 3.0
	player.global_position = spot
	player.velocity = Vector3.ZERO
	await _real_pulse(player, lamplighter.global_position + Vector3.UP * 1.8)


## Stand right next to the Dusk Lantern's base (east side by default, so the
## Lamplighter at his tending spot is outside the cone) and hit it with a real Pulse.
func _pulse_base(player: Node3D, dusk_lantern: Node3D, side: Vector3 = Vector3.RIGHT) -> void:
	player.global_position = dusk_lantern.global_position + side * 2.1
	player.velocity = Vector3.ZERO
	await _real_pulse(player, dusk_lantern.get_pulse_point())


## Wait (up to max_frames) until `done` is true.
func _wait_for(max_frames: int, done: Callable) -> void:
	for i in max_frames:
		if done.call():
			return
		await get_tree().physics_frame


# --- Part 1: before 2b ------------------------------------------------------------

func _test_errors_return_to_normal() -> void:
	print("\n[Pre-2b] Noticed dream errors return to normal")
	GameState.clear_flags_with_prefix("1-1:")
	var area := await _load_area("1-1")
	var clock: Node = area.clock
	var clock_error: DreamError = clock.get_node("DreamError")
	_check(clock.hours == 13, "the clock starts with 13 hours")
	clock_error.notice()
	await _frames(12)
	var face: MeshInstance3D = clock.get_node("Face")
	_check(face.material_overlay != null and face.material_overlay.albedo_color.g > 0.9, "noticing it flashes the clock light green")
	await _frames(90)
	_check(clock.hours == 12 and clock.numbers.get_child_count() == 12, "the clock now has 12 hours")
	_check(face.material_overlay == null, "the flash fades after about a second")

	var fountain: Node = area.get_node("UpwardFountain")
	fountain.get_node("DreamError").notice()
	await _frames(30)
	_check(fountain.droplets.process_material.gravity.y < 0.0, "the fountain's water falls down again")

	var sign: Node = area.get_node("ScrambleSign")
	var first_reading: String = sign.label.text
	_check(first_reading != sign.text, "the Town Square sign starts scrambled on first sight")
	sign.notifier.screen_exited.emit()
	_check(sign.label.text != first_reading and sign.label.text != sign.text, "looking away reshuffles the unsolved sign")
	await _place(area.player, sign.global_position + Vector3.BACK * 4.0, 0)
	await Cutscene.look_at(area.player, sign.label.global_position, 0.02)
	Input.action_press("lens")
	await _frames(75)
	Input.action_release("lens")
	_check(sign.get_node("DreamError").is_noticed, "holding the Dream Lens on the sign notices it")
	_check(sign.label.text == sign.text and not sign.notifier.screen_exited.is_connected(sign._scramble), "the signpost reads '%s' and stops scrambling" % sign.text)
	await _frames(60)

	var area_1_3 := await _load_area("1-3")
	var backward_clock: Node = area_1_3.get_node("BackwardClock")
	backward_clock.get_node("DreamError").notice()
	await _frames(30)
	_check(backward_clock.tick_speed > 0.0, "the tower's backward clock runs forward")
	var area_1_2 := await _load_area("1-2")
	var stairs: Node = area_1_2.get_node("UpsideDownStairs")
	stairs.get_node("DreamError").notice()
	await _frames(90)
	_check(not stairs.visible, "the stairs to nowhere fold away")


func _test_drowsiness_floor() -> void:
	print("\n[Pre-2b] Falling asleep raises the Drowsiness floor")
	GameState.set_drowsiness_floor(0.0)
	var area := await _load_area("1-2")
	var player: CharacterBody3D = area.player
	await _place(player, Vector3(0, 0, -4), 0)
	player.drowsiness.value = player.drowsiness.max_value - 0.0001
	_check(not player._asleep, "Drowsiness just below full leaves Ren awake")
	player.drowsiness.add(1.0)
	_check(player._asleep, "a yawn that tops off a nearly full Drowsiness bar puts Ren to sleep")
	_check(is_equal_approx(GameState.drowsiness_floor, 10.0), "falling asleep once: floor 10")
	await _wait_for(200, func(): return not player._asleep)
	_check(is_equal_approx(player.drowsiness.value, 10.0), "wake up at the floor (Drowsiness %.0f)" % player.drowsiness.value)
	player.drowsiness.add(30.0)
	await _frames(420)
	_check(is_equal_approx(player.drowsiness.value, 10.0), "it drains back down, but not below the floor (%.1f)" % player.drowsiness.value)
	player.drowsiness.value = 0.0
	await _frames(2)
	_check(player.drowsiness.value >= 10.0, "even setting it to 0 lifts back to the floor")
	var marker: ColorRect = player.hud.drowsiness_floor_marker
	_check(marker.visible and is_equal_approx(marker.anchor_left, 0.1), "the HUD marks the floor on the bar (at %.2f)" % marker.anchor_left)
	for i in 6:
		player.fall_asleep()
		await _wait_for(200, func(): return not player._asleep)
	_check(is_equal_approx(GameState.drowsiness_floor, 50.0), "the floor is capped at 50 (got %.0f)" % GameState.drowsiness_floor)
	GameState.set_drowsiness_floor(0.0)
	await _frames(2)
	_check(not marker.visible, "no marker when the floor is 0")


func _test_locked_means_safe() -> void:
	print("\n[Pre-2b] No harm while movement is locked")
	var area := get_tree().current_scene
	var player: CharacterBody3D = area.player
	await _place(player, Vector3(0, 0, -4), 0)
	player.drowsiness.value = 0.0
	DialogueManager.start("ch1_lamplighter_sighting")
	_check(player.is_movement_locked(), "blocking dialogue locks movement")
	player.drowsiness.add(25.0)
	_check(is_zero_approx(player.drowsiness.value), "no Drowsiness while locked")
	player.apply_knockback(Vector3(10, 3, 0))
	_check(player.velocity.length() < 1.0, "no knockback while locked")
	player.fall_asleep()
	_check(not player._asleep, "hazards can't put you to sleep while locked")
	await _pump_dialogue(200, func(): return not DialogueManager.is_active())
	OS.delay_msec(300)
	await _frames(2)
	player.drowsiness.add(25.0)
	_check(player.drowsiness.value > 20.0, "Drowsiness works again once unlocked")
	player.drowsiness.value = 0.0
	_check(player.is_on_safe_ground(), "standing on the street counts as safe ground")


func _test_1_3_puzzle_dialogue() -> void:
	print("\n[Pre-2b] 1-3: riding a gear into the puzzle landing doesn't freeze you")
	GameState.clear_flags_with_prefix("1-3:")
	var area := await _load_area("1-3")
	var player: CharacterBody3D = area.player
	await _pump_dialogue(200, func(): return not DialogueManager.is_active())
	# Ride a Gear C platform up through the landing's trigger.
	var gear_c: Node3D = area.gear_c
	if gear_c.is_backward():
		var restored_height: float = gear_c.position.y + gear_c.rise_on_reverse
		var maximum_jump: float = player.jump_velocity ** 2 / (2.0 * player._gravity * player.gravity_scale)
		_check(gear_c.position.y + gear_c.radius + gear_c.platform_size.y / 2 + maximum_jump < 11.7, "neither rim of unrepaired Gear C reaches the upper landing")
		gear_c.get_node("Bend").bend()
		await _wait_for(180, func(): return is_equal_approx(gear_c.position.y, restored_height))
	# Board a platform on the RISING side, level with the L3 ledge, like a player
	# would.
	var platform: Node3D = null
	for attempt in 600:
		var heights := {}
		for p in gear_c.get_node("Platforms").get_children():
			heights[p] = p.global_position.y
		await get_tree().physics_frame
		for p in heights:
			if p.global_position.y > heights[p] and absf(p.global_position.y - 8.4) < 0.3:
				platform = p
		if platform:
			break
	OS.delay_msec(300)
	player.global_position = platform.global_position + Vector3(0, 0.2, 0)
	player._fall_start_y = player.global_position.y
	player.velocity = Vector3.ZERO
	await _frames(20)
	_check(not player.is_on_safe_ground(), "a moving gear platform is not safe ground")
	var saw_puzzle_line := false
	var ever_locked := false
	var max_y := 0.0
	for i in 900:
		await get_tree().physics_frame
		max_y = maxf(max_y, player.global_position.y)
		if DialogueManager.is_active() and DialogueManager._active_id == "ch1_time_puzzle":
			saw_puzzle_line = true
		ever_locked = ever_locked or player.is_movement_locked()
		if saw_puzzle_line and i > 60:
			break
	_check(saw_puzzle_line, "the time-puzzle lines play when the gear reaches the landing (rode up to y %.1f)" % max_y)
	_check(not ever_locked, "and they never lock movement (ambient)")
	_release_all()


# --- Part 2: the Lamplighter ---------------------------------------------------

func _test_arena_anomalies() -> void:
	print("\n[1-boss] Dream errors are visible before using the lens")
	GameState.grant_abilities_for_chapter(1)
	var area := await _load_area("1-boss")
	var player: CharacterBody3D = area.player
	area.fight.stop()
	var candle: Node3D = area.get_node("DownwardFlame")
	var cat: Node3D = area.get_node("WatchingStatue")
	var sun: Node3D = area.sun_prop
	var rope: MeshInstance3D = sun.get_node("Rope")
	var head: Node3D = cat.get_node("Head")
	var floating_wax: Node3D = candle.get_node("FloatingWax")
	var eye_angle := head.rotation.y
	await _place(player, Vector3(-4, 0, -10), 0)
	await _frames(40)
	_check(absf(angle_difference(eye_angle, head.rotation.y)) > 0.1,
		"the cat watches Ren move with the lens down")
	_check(rope.visible, "the sun hangs on a visible rope with the lens down")
	_check(not candle.has_node("FlameUp") and not candle.has_node("FlameDown")
		and not candle.has_node("Light") and candle.has_node("DreamLook"),
		"the unlit candle has its model and no flame or light")
	# The entire holder should sit on the parapet, including its outer edge.
	for offset in [Vector3.ZERO, Vector3(0.25, 0, 0.05), Vector3(-0.25, 0, -0.05)]:
		var foot: Vector3 = candle.global_position + offset
		var ray := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.1, foot - Vector3.UP * 0.1, 1)
		var hit := candle.get_world_3d().direct_space_state.intersect_ray(ray)
		_check(not hit.is_empty(), "the parapet supports the candle holder at %s" % offset)
	_check(floating_wax.visible, "the candle's floating wax is visible with the lens down")
	for setup in [
		[candle, Vector3(10, 0, 3), Vector3.UP * 0.6],
		[cat, Vector3(-4, 0, -10), Vector3.UP * 1.0],
		[sun, Vector3(-8, 0, 5), Vector3.ZERO],
	]:
		var prop: Node3D = setup[0]
		var error: DreamError = prop.get_node("DreamError")
		await _place(player, setup[1], 0)
		await Cutscene.look_at(player, prop.global_position + setup[2], 0.02)
		await _frames(45)
		_check(not error.is_noticed, "%s cannot be noticed without the lens" % prop.name)
		Input.action_press("lens")
		await _wait_for(90, func(): return error.is_noticed)
		await _frames(15)
		_check(error.is_noticed, "%s is noticed through the raised lens" % prop.name)
		Input.action_release("lens")
		await _frames(15)
	_check(not rope.visible and not sun.get_node("SuspensionEye").visible,
		"the restored sun has no rope or eyelet")
	_check(cat.get_node("Head/Lids").visible and is_zero_approx(head.rotation.y),
		"the restored cat closes its eyes and stops tracking")
	_check(not floating_wax.visible, "the candle's floating wax is gone after noticing")


func _test_boss_intro_and_phase_1() -> void:
	print("\n[1-boss] Intro and phase 1: the lanterns burn")
	GameState.debug_skip_cutscenes = false
	GameState.debug_invincible = false
	GameState.clear_flags_with_prefix("1-boss:")
	GameState.grant_abilities_for_chapter(1)
	var area := await _load_area("1-boss")
	var player: CharacterBody3D = area.player
	var fight: LamplighterFight = area.fight
	_check(area.navigation.navigation_mesh.get_polygon_count() > 0, "arena navigation mesh baked (%d polygons)" % area.navigation.navigation_mesh.get_polygon_count())
	await _wait_for(60, func(): return player.is_in_cutscene())
	_check(player.is_in_cutscene(), "the intro cutscene starts on arrival")
	await _pump_dialogue(1200, func(): return fight.is_active())
	# The player stays locked for 250 ms of REAL time after blocking dialogue.
	OS.delay_msec(300)
	GameState.set_drowsiness_floor(0.0)
	_check(GameState.has_flag("1-boss:intro") and fight.phase == 1, "after the intro, phase 1 starts")
	_check(GameState.objective.begins_with("Put out his lanterns (0/4)"), "objective: put out the lanterns (got '%s')" % GameState.objective)
	_check(area.lamplighter.shield.visible, "he's shielded")
	_check(player.hud.boss_bar.visible and player.hud.boss_name.text == "The Lamplighter", "boss bar shows 'The Lamplighter'")
	GameState.debug_skip_cutscenes = true

	OS.delay_msec(300)
	await _pulse_lamplighter(player, area.lamplighter)
	_check(fight.hits == 0, "a real Pulse does nothing while he's shielded")
	_check(fight._tips_given.has("ch1_boss_shielded"), "(it did reach him: Mote says it bounced off)")

	# Wisps and Drowsers arrive.
	await _frames(400)
	var wisps := area.get_node("Summons").get_children().filter(func(n): return n.has_method("burn_out"))
	var drowsers := area.get_node("Summons").get_children().filter(func(n): return n.is_in_group("enemy"))
	_check(wisps.size() > 0, "he throws ember wisps (%d)" % wisps.size())
	_check(drowsers.size() > 0, "he summons Drowsers (%d)" % drowsers.size())
	player.drowsiness.value = 0.0
	var wisp: Node3D = load("res://scenes/bosses/ember_wisp.tscn").instantiate()
	wisp.position = player.global_position + Vector3(0, 1.1, -1.5)
	area.get_node("Summons").add_child(wisp)
	await _frames(40)
	_check(player.drowsiness.value > 10.0, "a wisp hit adds Drowsiness (%.0f)" % player.drowsiness.value)
	player.drowsiness.value = 0.0

	# Bend a lantern with real input and an EMPTY Lucidity bar (required Bend).
	var lantern: Node3D = area.get_node("Lanterns/SouthEast")
	GameState.debug_invincible = true
	await _place(player, lantern.global_position + Vector3(-1.5, 0, 1.5), 0)
	await Cutscene.look_at(player, lantern.global_position + Vector3.UP * 3.0, 0.02)
	player.lucidity.value = 0.0
	await _frames(3)
	_check(player.aim.target.get("bendable") == lantern.get_node("Bend"), "aim ray finds the lantern's Bend")
	_check("(0)" in player.hud.prompt_label.text, "the prompt says it costs 0 with an empty bar ('%s')" % player.hud.prompt_label.text)
	Input.action_press("interact")
	await _frames(170)
	Input.action_release("interact")
	await _frames(5)
	_check(not lantern.is_lit(), "holding E for 2.5 s puts it out, even with no Lucidity")
	_check(lantern.get_node("Cage").is_visible_in_tree(), "snuffing the flame leaves its glass housing in place")
	_check(GameState.objective.begins_with("Put out his lanterns (1/4)"), "objective counts it (got '%s')" % GameState.objective)
	player.lucidity.value = 50.0
	await Cutscene.look_at(player, area.get_node("Lanterns/SouthWest").global_position, 0.02)
	await _frames(2)
	for other in fight.lanterns():
		if other.is_lit():
			other.bend.bend()
	await _frames(30)
	_check(not area.lamplighter.shield.visible, "all four out: the shield drops")
	await _frames(30)
	_check(area.get_node("Summons").get_children().filter(func(n): return n.is_in_group("enemy")).is_empty(), "his Drowsers are dismissed")
	_check(GameState.objective.ends_with("(0/%d)" % LamplighterFight.HITS_PER_PHASE),"the objective says to Pulse him and counts the hits (got '%s')" % GameState.objective)
	_check(fight._wisp_timer > 0.0 and fight._wisp_timer <= LamplighterFight.VULNERABLE_WISP_INTERVAL, "he keeps throwing wisps, slower")

	# Real Pulses from 3 m away.
	var lamplighter: Node3D = area.lamplighter
	await _pulse_lamplighter(player, lamplighter)
	_check(fight.hits == 1, "a real Pulse hits him while his light is failing")
	_check(player.hud.boss_progress.value < 1.0, "the boss bar goes down")
	for i in LamplighterFight.HITS_PER_PHASE - 1:
		await _frames(40)
		await _pulse_lamplighter(player, lamplighter)
	await _wait_for(240, func(): return fight.phase == 2)
	_check(fight.phase == 2, "enough hits end phase 1")


func _test_boss_phase_2() -> void:
	print("\n[1-boss] Phase 2: total darkness")
	var area := get_tree().current_scene
	var player: CharacterBody3D = area.player
	var fight: LamplighterFight = area.fight
	var lamplighter: Node3D = area.lamplighter
	_check(area.world_environment.environment.ambient_light_energy < 0.1, "the sky is blown out")
	_check(not area.sun_prop.visible, "even the sun is gone")
	GameState.debug_invincible = false
	player.drowsiness.value = 0.0
	await _frames(120)
	_check(player.drowsiness.value > 0.5, "Drowsiness creeps up in the dark (%.1f)" % player.drowsiness.value)

	# The warning: a glowing arc on the floor for a second before the swing.
	await _wait_for(400, func(): return fight._state == "windup")
	_check(lamplighter.swing_arc.visible, "a glowing arc shows where he'll swing")
	# Stand right in front of him: the swing should connect.
	var front: Vector3 = lamplighter.global_position - lamplighter.global_basis.z * 2.0
	player.global_position = Vector3(front.x, 0, front.z)
	player.velocity = Vector3.ZERO
	player.drowsiness.value = 0.0
	await _wait_for(200, func(): return fight._state == "pant")
	_check(player.drowsiness.value >= 20.0, "staying in the arc gets you hit (%.0f)" % player.drowsiness.value)
	await _frames(25)
	await _pulse_lamplighter(player, lamplighter)
	var phase_1_hits := LamplighterFight.HITS_PER_PHASE
	_check(fight.hits == phase_1_hits + 1, "a real Pulse lands while he catches his breath")

	# Next swing: step out of the arc during the warning and take no hit.
	await _wait_for(400, func(): return fight._state == "windup")
	var behind: Vector3 = lamplighter.global_position + lamplighter.global_basis.z * 6.0
	player.global_position = Vector3(clampf(behind.x, -11, 11), 0, clampf(behind.z, -11, 11))
	player.drowsiness.value = 0.0
	await _wait_for(200, func(): return fight._state == "pant")
	_check(player.drowsiness.value < 5.0, "stepping out of the arc dodges the swing (%.1f)" % player.drowsiness.value)
	_check(lamplighter.global_position.length() < 11.5, "he stays inside the arena")
	await _pulse_lamplighter(player, lamplighter)
	_check(fight.hits == phase_1_hits + 2, "second hit")
	# Pulses outside the breather do nothing.
	await _wait_for(400, func(): return fight._state == "windup")
	await _pulse_lamplighter(player, lamplighter)
	_check(fight.hits == phase_1_hits + 2, "a real Pulse during the wind-up does nothing")
	for i in LamplighterFight.HITS_PER_PHASE - 2:
		# His swings would put Ren to sleep before the last hits land.
		player.drowsiness.value = 0.0
		await _wait_for(400, func(): return fight._state == "pant")
		await _pulse_lamplighter(player, lamplighter)
	await _wait_for(300, func(): return fight.phase == 3)
	_check(fight.phase == 3, "enough hits end phase 2")


func _test_boss_phase_3() -> void:
	print("\n[1-boss] Phase 3: last light")
	var area := get_tree().current_scene
	var player: CharacterBody3D = area.player
	var fight: LamplighterFight = area.fight
	var lamplighter: Node3D = area.lamplighter
	var cracks: Node3D = lamplighter.get_node("Head/Cracks")
	var heart: MeshInstance3D = area.dusk_lantern.get_node("Globe").find_children("*", "MeshInstance3D", true, false)[0]
	GameState.debug_invincible = true
	_check(lamplighter.freeze_bend.enabled, "he can be frozen now")
	_check(cracks.visible, "the head's glass is cracked when phase 3 starts")
	_check(player.hud.boss_name.text.begins_with("The Dusk Lantern"), "the bar tracks the Dusk Lantern")
	await _wait_for(400, func(): return fight._state == "tending")
	_check(fight._state == "tending", "he goes to tend the Dusk Lantern")
	var before := fight.dusk_progress
	await _frames(120)
	_check(fight.dusk_progress > before, "it lights while he tends it (%.2f)" % fight.dusk_progress)

	await _pulse_base(player, area.dusk_lantern)
	_check(fight.base_cracks == 0, "hitting the base while he guards it does nothing")
	_check(fight._tips_given.has("ch1_boss_phase3_tip"), "(the Pulse did reach the base: Mote says he's guarding it)")
	# Freeze him with a real Bend.
	await _place(player, lamplighter.global_position + Vector3(0, 0, 5), 0)
	await Cutscene.look_at(player, lamplighter.global_position + Vector3.UP * 1.7, 0.02)
	player.lucidity.value = 50.0
	await _frames(3)
	_check(player.aim.target.get("bendable") == lamplighter.freeze_bend, "aim ray finds the Freeze Bend on him")
	Input.action_press("interact")
	await _frames(45)
	Input.action_release("interact")
	await _frames(3)
	_check(fight._state == "frozen", "holding E freezes him")
	var frozen_at := fight.dusk_progress
	await _frames(60)
	_check(is_equal_approx(fight.dusk_progress, frozen_at), "no lighting while he's frozen")
	await _pulse_base(player, area.dusk_lantern)
	_check(fight.base_cracks == 1, "a real Pulse from beside the base cracks it while he's frozen")
	_check(is_equal_approx(heart.get_instance_shader_parameter("fracture"), 0.2), "the heart's fracture reflects that Pulse")
	Input.action_press("lens")
	await _wait_for(30, func(): return player.lens.is_raised())
	_check(heart.get_instance_shader_parameter("lens_raised"),
		"the raised Dream Lens highlights fractures on the heart")
	Input.action_release("lens")
	await _frames(15)
	_check(not heart.get_instance_shader_parameter("lens_raised"),
		"lowering the Dream Lens removes the fracture highlights")

	# Letting it light fully puts you to sleep, and the lighting starts over.
	await _wait_for(400, func(): return fight._state == "tending")
	var floor_before := GameState.drowsiness_floor
	GameState.debug_invincible = false
	fight.dusk_progress = 0.99
	await _wait_for(60, func(): return player._asleep)
	_check(player._asleep, "a fully lit Dusk Lantern puts Ren to sleep")
	await _wait_for(300, func(): return not player._asleep)
	await _frames(5)
	_check(fight.phase == 3 and fight.dusk_progress < 0.1, "back at the checkpoint, the lighting starts over")
	_check(GameState.drowsiness_floor > floor_before, "and the Drowsiness floor went up")
	_check(fight.base_cracks == 1, "cracks already made are kept")
	_check(is_equal_approx(heart.get_instance_shader_parameter("fracture"), 0.2), "the heart keeps its fracture after respawning")
	GameState.set_drowsiness_floor(0.0)
	GameState.debug_invincible = true

	# Knock him away with Pulse, then hit the base.
	await _wait_for(400, func(): return fight._state == "tending")
	await _pulse_lamplighter(player, lamplighter)
	_check(fight._state == "stagger", "a real Pulse knocks him away from the lantern")
	await _frames(40)
	for i in 4:
		await _pulse_base(player, area.dusk_lantern)
	await _wait_for(120, func(): return GameState.has_flag("1-boss:defeated"))
	_check(area.dusk_lantern.shattered, "five cracks shatter the Dusk Lantern")
	_check(GameState.has_flag("1-boss:defeated"), "the Lamplighter is defeated")
	_check(not cracks.is_visible_in_tree(), "the glass cracks are gone once the head shatters")
	_check(not player.hud.boss_bar.visible, "the boss bar goes away")


## Regression: the Dusk Lantern's base is solid world geometry, and Pulse's
## "is a wall in the way?" ray used to hit the base itself, so the base could
## never be hit in play. Fire real Pulses from every side, standing right next to it.
func _test_pulse_reaches_every_target() -> void:
	print("\n[Pulse] Real Pulses reach every Pulse target")
	GameState.debug_boss_start = 3
	var area := await _load_area("1-boss")
	var player: CharacterBody3D = area.player
	var fight: LamplighterFight = area.fight
	await _frames(10)
	OS.delay_msec(300)
	var reached := [0]
	area.dusk_lantern.pulsed.connect(func(): reached[0] += 1)
	for side in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		await _pulse_base(player, area.dusk_lantern, side)
	_check(reached[0] == 4, "the base is hit from all 4 sides, standing right next to it (%d/4)" % reached[0])
	# Frozen, then five real Pulses from beside it: it shatters.
	area.lamplighter.freeze(30.0)
	await _frames(2)
	for i in LamplighterFight.BASE_HITS_NEEDED:
		await _pulse_base(player, area.dusk_lantern)
	_check(area.dusk_lantern.shattered, "five real Pulses at the base shatter it (%d cracks)" % fight.base_cracks)
	# A wisp 3 m in front of Ren is blown out by a real Pulse.
	GameState.debug_boss_start = 1
	area = await _load_area("1-boss")
	player = area.player
	await _frames(10)
	OS.delay_msec(300)
	player.global_position = Vector3(0, 0, 9)
	player.velocity = Vector3.ZERO
	var wisp: Node3D = load("res://scenes/bosses/ember_wisp.tscn").instantiate()
	wisp.position = Vector3(0, 1.6, 6)
	wisp.speed = 0.0
	area.get_node("Summons").add_child(wisp)
	await _real_pulse(player, wisp.global_position)
	_check(wisp._dying, "a real Pulse blows out an ember wisp")
	await _frames(5)


func _test_anchor_and_fall() -> void:
	print("\n[1-boss] Closing, Anchor 1 and the fall")
	var area := get_tree().current_scene
	var player: CharacterBody3D = area.player
	await _wait_for(120, func(): return GameState.objective == "Take the alarm clock")
	_check(area.alarm_clock.visible and area.alarm_clock.interactable.enabled, "the alarm clock appears in the middle of the clock face")
	_check(area.world_environment.environment.ambient_light_energy > 0.9, "morning light")
	_check(not area.sun_prop.get_node("Rope").visible, "the sun rises without its rope")
	_check(area.townsfolk[0].walk_radius == 0.0, "the townsfolk below stop walking in circles")
	_check(area.townsfolk[0].anim.current_animation == "idle", "and switch to their idle animation")
	GameState.set_drowsiness_floor(20.0)
	_check(not GameState.has_ability("dawnbreak"), "no Dawnbreak yet")
	await _place(player, Vector3(0, 0, 2), 0)
	await Cutscene.look_at(player, area.alarm_clock.global_position + Vector3.UP * 1.2, 0.02)
	await _frames(10)
	_check(player.aim.target.get("interactable") == area.alarm_clock.interactable, "aim at the clock: [E] Take the alarm clock")
	# Missed aim = one failed check above, not a script error that wrecks the rest.
	if player.aim.target.has("interactable"):
		player.aim.target["interactable"].interact(player)
	await _frames(25)
	_check(GameState.has_ability("dawnbreak") and 1 in GameState.anchors_collected, "ANCHOR 1 acquired: Dawnbreak unlocked")
	_check(is_zero_approx(GameState.drowsiness_floor), "the Anchor resets the Drowsiness floor")
	_check(player.hud.anchor_banner.modulate.a > 0.5 and "ALARM CLOCK" in player.hud.get_node("%AnchorTitle").text, "the Anchor banner shows")
	var on_menu := func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path == GameState.MAIN_MENU_SCENE
	await _wait_for(300, on_menu)
	_check(on_menu.call(), "the tower crumbles: end of Nightmare 1, back to the main menu")
	await _frames(5)


func _test_debug_starts_and_cutscenes() -> void:
	print("\n[1-boss] Debug starts, and the cutscenes played in full")
	# Phase 3 directly, cutscenes on: the fight starts right there.
	GameState.debug_skip_cutscenes = false
	GameState.debug_boss_start = 3
	var area := await _load_area("1-boss")
	await _frames(10)
	_check(area.fight.phase == 3 and area.fight.hits == LamplighterFight.HITS_PER_PHASE * 2, "'Phase 3' start: phase 3 with every hit done")
	_check(area.lamplighter.freeze_bend.enabled, "and he can be frozen")
	# Phase 2 transition cutscene (not skipped), from a phase 1 start.
	GameState.debug_boss_start = 1
	area = await _load_area("1-boss")
	await _frames(10)
	for lantern in area.fight.lanterns():
		lantern.snuff()
	OS.delay_msec(300)
	for i in LamplighterFight.HITS_PER_PHASE:
		await _pulse_lamplighter(area.player, area.lamplighter)
		await _frames(40)
	await _wait_for(120, func(): return area.player.is_in_cutscene())
	_check(area.player.is_in_cutscene(), "the phase 2 cutscene plays (sky blown out)")
	await _wait_for(600, func(): return area.fight.phase == 2 and not area.player.is_in_cutscene())
	_check(area.fight.phase == 2 and not area.player.is_in_cutscene(), "and hands control back for phase 2")
	# The closing cutscene in full.
	GameState.debug_boss_start = 4
	area = await _load_area("1-boss")
	await _pump_dialogue(3000, func(): return GameState.objective == "Take the alarm clock")
	_check(GameState.objective == "Take the alarm clock", "the full closing cutscene ends at the alarm clock")
	_check(not area.lamplighter.visible, "the Lamplighter has burned away into embers")
	# The fall, in full.
	area.alarm_clock.interactable.interact(area.player)
	await _pump_dialogue(3000, func(): return GameState.current_area == "2-1")
	_check(GameState.current_area == "2-1", "the full fall cutscene ends in 2-1")
	var logged: Array = DialogueManager.history.map(func(line): return line["text"])
	_check("Why are you running? You were sleeping so well." in logged, "the Somnarch speaks as Ren falls")
	GameState.debug_skip_cutscenes = true
	await _frames(5)


func _test_dawnbreak() -> void:
	print("\n[Dawnbreak] Q: light burst")
	var area := await _load_area("0-test")
	var player: CharacterBody3D = area.get_node("Player")
	await _frames(5)
	_check(player.hud.dawnbreak_row.visible, "the HUD shows the Dawnbreak bar")
	var dummy: Node3D = area.get_node("DrowserA")
	await _place(player, dummy.global_position + Vector3(0, 0, 4), 0)
	player.lucidity.value = 40.0
	# A real key press (through _unhandled_input, like pressing Q).
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = "dawnbreak"
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
	await _frames(2)
	_check(dummy._frozen_left > 3.0, "Dawnbreak stuns the enemy in front of Ren")
	_check(player.dawnbreak.readiness() < 0.1, "then it has to recharge")
	_check(is_equal_approx(player.lucidity.value, 40.0), "a normal Dawnbreak costs no Lucidity")
	_check(LightZone.is_lit(get_tree(), player.global_position), "it leaves a pool of dawn light (Drowsers keep out)")
	_check(not player.dawnbreak.try_use(), "can't use it again during the cooldown")
	await _frames(int(player.dawnbreak.cooldown * 60) + 5)
	player.lucidity.value = player.lucidity.max_value
	dummy._frozen_left = 0.0
	_check(player.dawnbreak.try_use(), "ready again after the cooldown")
	_check(is_zero_approx(player.lucidity.value), "full Lucidity: a full-power Dawnbreak spends the whole bar")
	_check(dummy._frozen_left > 6.0, "and stuns longer (%.1f s)" % dummy._frozen_left)
	GameState.set_ability("dawnbreak", false)
	await _frames(2)
	_check(not player.hud.dawnbreak_row.visible and not player.dawnbreak.try_use(), "without the ability: no bar, no burst")
