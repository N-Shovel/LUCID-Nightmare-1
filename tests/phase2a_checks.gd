extends Node
## The Phase 2a checks. Started by tests/phase2a_test.gd (see there for how to run).
## A play-through of areas 1-1, 1-2 and 1-3: it drives the player with simulated
## input, or calls the same functions the game calls, and checks the results.

var _failures := 0


func _ready() -> void:
	await _test_opening_cutscene()
	GameState.debug_skip_cutscenes = true
	await _test_area_1_1()
	await _test_area_1_2()
	await _test_sighting_cutscene()
	await _test_area_1_3()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	print("\nphase2a_test: %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Helpers ------------------------------------------------------------------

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
	return get_tree().current_scene


## Skip through dialogue (like mashing E) until `done` returns true.
func _pump_dialogue(max_frames: int, done: Callable) -> void:
	for i in max_frames:
		if done.call():
			return
		if DialogueManager.is_active():
			DialogueManager.advance()
		await get_tree().physics_frame


## Send one key press + release for an action (goes through _input like a real key).
func _tap(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame


func _release_all() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "jump", "interact"]:
		Input.action_release(action)


## Finish any dialogue, wait out a pending respawn and the short input lock
## after dialogue, then move the player.
func _place(player: Node3D, position: Vector3, yaw_degrees: float) -> void:
	await _pump_dialogue(600, func(): return not DialogueManager.is_active())
	while player._asleep:
		await get_tree().physics_frame
	await _frames(20)
	# The player stays locked for a moment of REAL time after dialogue, and with
	# --fixed-fps frames run faster than real time, so wait on the clock too.
	OS.delay_msec(300)
	player.global_position = position
	player._fall_start_y = position.y
	player.rotation.y = deg_to_rad(yaw_degrees)
	player.head.rotation.x = 0.0
	player.velocity = Vector3.ZERO


# --- Area 1-1 ---------------------------------------------------------------------

func _test_opening_cutscene() -> void:
	print("\n[1-1] Opening cutscene")
	var area := await _load_area("1-1")
	var player: Node = area.player
	_check(player.is_in_cutscene(), "player starts in cutscene mode")
	_check(not player.mote.visible, "Mote is hidden before it unfolds")
	_check(not GameState.has_ability("lens"), "no Dream Lens yet at the start of the opening")
	await _pump_dialogue(3000, func(): return GameState.has_flag("1-1:opening"))
	await _frames(90)
	_check(GameState.has_flag("1-1:opening"), "opening cutscene finishes")
	_check(not player.is_in_cutscene(), "control returns to the player")
	_check(player.mote.visible, "Mote has appeared")
	_check(GameState.has_ability("lens"), "Mote handed over the Dream Lens")
	_check(is_zero_approx(player.eye_offset), "Ren stood up from the bench")
	_check(GameState.objective == "Find the dream errors (0/3)", "objective: find the dream errors (got '%s')" % GameState.objective)

	print("
[UI] Dialogue log and journal")
	var logged := DialogueManager.history.map(func(line): return line["text"])
	_check("...Did my interview notes just talk?" in logged, "every spoken line goes into the dialogue log (%d lines)" % logged.size())
	var journal: Node = player.get_node("Journal")
	await _tap("dialogue_log")
	_check(journal.is_open() and get_tree().paused, "L opens the journal and pauses the game")
	_check(journal.tabs.current_tab == journal.LOG_TAB, "L opens the Dialogue Log tab")
	_check("Did my interview notes just talk?" in journal.log_text.get_parsed_text(), "the log shows what was said")
	_check(journal.objective_label.text == "Current objective: Find the dream errors (0/3)", "the log shows the current objective")
	await _tap("journal")
	_check(journal.is_open() and journal.tabs.current_tab == journal.FRAGMENTS_TAB, "Tab switches to Memory Fragments")
	_check("Found 0 of 2" in journal.fragments_text.get_parsed_text(), "fragments page lists 0 of 2 found")
	await _tap("pause")
	_check(not journal.is_open() and not get_tree().paused, "Esc closes the journal and unpauses")
	_check(not player.get_node("PauseMenu").root.visible, "that Esc didn't also open the pause menu")
	await _tap("journal")
	await _tap("journal")
	_check(not journal.is_open(), "pressing Tab again closes it")

	print("
[UI] Placeholder labels")
	var clock_label: Label3D = area.clock.get_node("Label3D")
	_check(not clock_label.visible, "placeholder labels are hidden by default")
	GameState.set_show_debug_labels(true)
	_check(clock_label.visible, "the debug toggle shows them")
	GameState.set_show_debug_labels(false)
	_check(not clock_label.visible, "and hides them again")


func _test_area_1_1() -> void:
	print("\n[1-1] Town Square")
	GameState.clear_flags_with_prefix("1-1:")
	var area := await _load_area("1-1")
	var player: CharacterBody3D = area.player
	_check(not player.is_in_cutscene(), "skip-cutscenes starts the tutorial right away")

	print("
[Lens] Dream Lens")
	var fountain_error: DreamError = area.dream_errors[1]
	await _place(player, Vector3(0, 0, 8), 0)
	await Cutscene.look_at(player, Vector3(0, 1.0, 2), 0.02)
	await _frames(90)
	_check(not player.aim.target.has("dream_error") and not fountain_error.is_noticed, "without the lens, staring at the fountain does nothing")
	Input.action_press("lens")
	await _frames(20)
	_check(player.lens.is_raised(), "holding Right Click raises the lens")
	_check(player.camera.fov < 60.0, "the lens zooms in (FOV %.0f)" % player.camera.fov)
	_check(player.hud.lens_frame.visible, "the lens frame is on screen")
	_check(player.mote.lens.amount >= 0.99, "Mote hides while the lens is up")
	_check(player.aim.target.has("dream_error"), "through the lens, the fountain is a dream error")
	await _frames(45)
	_check(fountain_error.is_noticed, "0.6 s through the lens notices it")
	# Slower movement, no sprint, no Pulse while the lens is up.
	# (On open ground on the west side of the square, heading east.)
	player.global_position = Vector3(-9, 0, 6)
	player.rotation.y = -PI / 2.0
	player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(40)
	var lens_speed := Vector2(player.velocity.x, player.velocity.z).length()
	_check(lens_speed < player.walk_speed * 0.6, "half speed and no sprint with the lens up (%.1f m/s)" % lens_speed)
	var cooldown_before: float = player.pulse._cooldown_left
	await _tap("pulse")
	_check(is_equal_approx(player.pulse._cooldown_left, cooldown_before), "can't Pulse with the lens up")
	Input.action_release("lens")
	await _frames(40)
	var normal_speed := Vector2(player.velocity.x, player.velocity.z).length()
	_check(not player.lens.is_in_use() and absf(player.camera.fov - 75.0) < 0.5, "releasing lowers it and the zoom resets")
	_check(normal_speed > player.walk_speed, "full speed (sprinting) again with the lens down (%.1f m/s)" % normal_speed)
	_release_all()
	player.lucidity.value = 0.0

	for dream_error in area.dream_errors:
		dream_error.notice()
		player.lucidity.add(dream_error.lucidity_reward)
	await _pump_dialogue(600, func(): return GameState.objective.begins_with("Bend"))
	_check(GameState.objective == "Bend the crates into stairs (hold E)", "three errors -> Bend tutorial")
	_check(player.lucidity.is_full(), "Lucidity is full")
	await _pump_dialogue(300, func(): return not DialogueManager.is_active())

	# Interaction range: from 5 m away the crates can't be Bent...
	await _place(player, Vector3(5.5, 0, 8), -90)
	await Cutscene.look_at(player, Vector3(11, 1.0, 8), 0.02)
	await _frames(3)
	_check(not player.aim.target.has("bendable"), "crates can't be Bent from 5 m away")

	# ...so walk up, aim at the crates and HOLD E, exactly like a player would.
	await _place(player, Vector3(8, 0, 8), -90)
	await _frames(2)
	await Cutscene.look_at(player, Vector3(11, 1.0, 8), 0.02)
	await _frames(3)
	_check(player.aim.target.has("bendable"), "aim ray finds the crates' Bend")
	Input.action_press("interact")
	await _frames(70)
	Input.action_release("interact")
	await _frames(60)
	_check(area.crates_bend.used, "holding E bends the crates")
	_check(is_equal_approx(player.lucidity.value, 75.0), "Bend cost 25 Lucidity")
	_check(GameState.objective == "Climb onto the shed roof", "objective: climb onto the roof")

	# Climb the stairs, the roof and the wall with real input, then walk to the exit.
	await _place(player, Vector3(11.5, 0, 8), -90)
	player.head.rotation.x = 0.0
	await _frames(5)
	var highest_on_roof := 0.0
	Input.action_press("move_forward")
	for i in 600:
		if i % 20 == 0:
			Input.action_press("jump")
		elif i % 20 == 3:
			Input.action_release("jump")
		if player.global_position.x > 15.2 and player.global_position.x < 18.0:
			highest_on_roof = maxf(highest_on_roof, player.global_position.y)
		await get_tree().physics_frame
		if GameState.current_area != "1-1":
			break
	_release_all()
	_check(highest_on_roof > 2.5, "reached the shed roof (y %.2f)" % highest_on_roof)
	var stopped_at: String = str(player.global_position) if player.is_inside_tree() else "exit"
	_check(GameState.current_area == "1-2", "walked over the wall and out the exit to 1-2 (stopped at %s)" % stopped_at)
	await _frames(5)


# --- Area 1-2 ---------------------------------------------------------------------

func _test_area_1_2() -> void:
	print("\n[1-2] Lantern Streets")
	var area := get_tree().current_scene
	_check(area.name == "Area_1_2", "area 1-2 loaded")
	await _frames(5)
	var player: CharacterBody3D = area.player
	var nav_polygons: int = area.navigation.navigation_mesh.get_polygon_count()
	_check(nav_polygons > 0, "navigation mesh baked (%d polygons)" % nav_polygons)
	await _pump_dialogue(200, func(): return not DialogueManager.is_active())

	# The shadow starts wrong, but the lens is still needed to notice it.
	var shadow: Node = area.get_node("WrongShadow")
	var shadow_error: DreamError = shadow.get_node("DreamError")
	await _place(player, Vector3(3.8, 0, -15.5), 0)
	await Cutscene.look_at(player, shadow.to_global(Vector3(-0.8, 0.3, 0)), 0.02)
	await _frames(5)
	var lamp: Node3D = shadow.get_node("LampPole")
	var toward_lamp := lamp.position.slide(Vector3.UP).normalized()
	var wrong_direction: Vector3 = shadow.wrong_shadow.basis.x
	_check(wrong_direction.is_equal_approx(toward_lamp), "the anomaly points toward its lamp")
	_check(shadow.wrong_shadow.visible and not shadow.normal_shadow.visible, "the unsolved shadow is visible with the lens down")
	_check(not shadow_error.is_noticed and not player.aim.target.has("dream_error"), "the shadow cannot be noticed with the lens down")
	Input.action_press("lens")
	await _frames(20)
	_check(shadow.wrong_shadow.visible and not shadow.normal_shadow.visible, "raising the lens keeps the shadow pointing toward the lamp until noticed")
	await _frames(45)
	_check(shadow_error.is_noticed, "the shadow error can be noticed through the lens")
	await _frames(12)
	_check(shadow.normal_shadow.material_overlay != null and shadow.normal_shadow.material_overlay.albedo_color.g > 0.9, "noticing it flashes the mailbox light green")
	Input.action_release("lens")
	await _frames(80)
	_check(shadow.normal_shadow.visible and not shadow.wrong_shadow.visible, "once noticed it returns to normal (shadow points away from the lamp)")
	_check(shadow.wrong_shadow.material_overlay == null and shadow.normal_shadow.material_overlay == null, "the flash is gone")
	Input.action_press("lens")
	await _frames(20)
	_check(shadow.normal_shadow.visible and not shadow.wrong_shadow.visible, "and it stays normal through the lens")
	Input.action_release("lens")
	await _frames(20)
	_release_all()

	# A Drowser notices the player in the dark and drifts closer, yawning.
	var drowser: Node3D = area.get_node("Drowsers/Street1")
	GameState.debug_invincible = false
	await _place(player, Vector3(-2, 0, -9), 90)
	player.drowsiness.value = 0.0
	var start_distance := drowser.global_position.distance_to(player.global_position)
	await _frames(240)
	var end_distance := drowser.global_position.distance_to(player.global_position)
	_check(end_distance < start_distance - 1.0, "Drowser chases (%.1f m -> %.1f m)" % [start_distance, end_distance])
	_check(drowser.is_threatening(), "chasing Drowser shows up in Mote's enemy warnings")
	_check(player.drowsiness.value > 5.0, "yawns fill Drowsiness (%.0f)" % player.drowsiness.value)

	# Pulse pushes it away.
	var before := drowser.global_position.distance_to(player.global_position)
	await Cutscene.look_at(player, drowser.global_position + Vector3.UP, 0.02)
	player.pulse.try_pulse()
	await _frames(20)
	_check(drowser.global_position.distance_to(player.global_position) > before + 1.0, "Pulse knocks the Drowser back")

	# Stand in lantern light: it can't come in, and its yawns can't reach.
	await _place(player, Vector3(0, 0, -4), 0)
	await _frames(300)
	player.drowsiness.value = 0.0
	await _frames(120)
	_check(not LightZone.is_lit(get_tree(), drowser.global_position), "Drowser stays out of the light")
	_check(is_zero_approx(player.drowsiness.value), "no Drowsiness while standing in the light")

	# Walk into the plaza: the sighting (skipped) blows every lantern out.
	await _place(player, Vector3(0, 0, -45), 0)
	await _frames(20)
	var any_lit := false
	for lantern in area.street_lanterns:
		any_lit = any_lit or lantern.lit
	_check(not any_lit, "the Lamplighter blew out the street lanterns")
	_check(GameState.has_flag("1-2:sighting"), "sighting flag set")
	_check(area.post_hint.active, "Mote's arrow points at the first lantern post")

	# Bend all four posts into the alley: a continuous path of light.
	for post in area.alley_posts:
		post.bend.bend()
	await _frames(80)
	var path_lit := true
	for z in range(-70, -103, -1):
		path_lit = path_lit and LightZone.is_lit(get_tree(), Vector3(0, 0, z))
	_check(path_lit, "moved posts light the whole alley (z -70 to -102)")
	_check(area.exit_hint.active, "arrow points at the exit once all posts are moved")

	await _place(player, Vector3(0, 0, -101), 0)
	Input.action_press("move_forward")
	for i in 120:
		await get_tree().physics_frame
		if GameState.current_area != "1-2":
			break
	_release_all()
	_check(GameState.current_area == "1-3", "alley exit leads to 1-3")
	await _frames(5)


func _test_sighting_cutscene() -> void:
	print("\n[1-2] Lamplighter sighting cutscene (not skipped)")
	GameState.debug_skip_cutscenes = false
	GameState.clear_flags_with_prefix("1-2:")
	var area := await _load_area("1-2")
	var player: CharacterBody3D = area.player
	await _pump_dialogue(200, func(): return not DialogueManager.is_active())
	await _place(player, Vector3(0, 0, -45), 0)
	# It waits until the player is on safe, stable ground (a few frames).
	for i in 60:
		await get_tree().physics_frame
		if player.is_in_cutscene():
			break
	_check(player.is_in_cutscene(), "walking into the plaza starts the cutscene (once on safe ground)")
	await _pump_dialogue(3000, func(): return GameState.has_flag("1-2:sighting"))
	await _frames(30)
	_check(GameState.has_flag("1-2:sighting"), "sighting cutscene finishes")
	_check(not player.is_in_cutscene(), "control returns after the sighting")
	_check(not area.lamplighter.visible, "the Lamplighter vanished")
	GameState.debug_skip_cutscenes = true
	await _load_area("1-3")


# --- Area 1-3 ---------------------------------------------------------------------

func _test_area_1_3() -> void:
	print("\n[1-3] Clock Tower Climb")
	var area := get_tree().current_scene
	_check(area.name == "Area_1_3", "area 1-3 loaded")
	var player: CharacterBody3D = area.player
	await _frames(5)

	var board: MeshInstance3D = area.get_node("TowerSign/Board")
	var north_wall: CSGBox3D = area.get_node("Level/WallNorth")
	var board_bounds: AABB = board.global_transform * board.get_aabb()
	_check(board_bounds.position.z > north_wall.global_position.z + north_wall.size.z / 2.0, "the tower sign's whole board clears the north wall")

	# Ride a Gear A platform: the player goes up with it.
	var gear_a: Node3D = area.get_node("Gears/GearA")
	var platform: Node3D = gear_a.get_node("Platforms").get_child(3)  # starts at the bottom
	await _place(player, platform.global_position + Vector3(0, 0.2, 0), 0)
	var start_y := player.global_position.y
	await _frames(240)
	_check(player.global_position.y > start_y + 2.0, "Gear A carries the player up (%.1f -> %.1f)" % [start_y, player.global_position.y])
	_check(absf(player.global_position.y - (platform.global_position.y + 0.15)) < 0.3, "player stays on the moving platform")

	# Falling into the shaft = falling asleep, back at the checkpoint.
	GameState.set_checkpoint(Vector3(0, 0, 10), 0.0)
	await _place(player, Vector3(0, 0.5, 2), 0)
	await _frames(200)
	_check(player.global_position.distance_to(Vector3(0, 0, 10)) < 0.5, "falling into the shaft respawns at the checkpoint")
	# A long drop onto a floor (9 m, under the L4 landing, down to L0) is safe.
	await _place(player, Vector3(-3, 9, 8), 0)
	await _frames(150)
	_check(not player._asleep and player.global_position.y < 1.0, "a long drop onto the entry floor doesn't put you to sleep")

	# Gear B turns backward. Bend reverses it.
	var gear_b: Node3D = area.gear_b
	var maximum_jump: float = player.jump_velocity ** 2 / (2.0 * player._gravity * player.gravity_scale)
	_check(gear_b.position.y + gear_b.radius + gear_b.platform_size.y / 2 + maximum_jump < 7.15, "neither rim of unrepaired Gear B reaches the north walk")
	_check(gear_b.is_backward() and gear_b.get_node("Bend").can_bend(), "Gear B starts backward and can be Bent")
	_check(not gear_a.get_node("Bend").can_bend(), "Gear A (forward) can't be Bent")
	_check(not gear_b.get_node("Grinder").visible, "Gear B has no grinder teeth")
	# Within reach (3 m) from where you board it.
	for spot in [[gear_b, Vector3(-1.0, 3.65, -10.4), 180.0], [area.gear_c, Vector3(9.4, 8.7, 6.0), -90.0]]:
		await _place(player, spot[1], spot[2])
		await Cutscene.look_at(player, spot[0].global_position, 0.02)
		await _frames(3)
		_check(player.aim.target.get("bendable") == spot[0].get_node("Bend"), "%s can be Bent from its boarding ledge" % spot[0].name)
	gear_b.get_node("Bend").bend()
	await _frames(100)
	_check(not gear_b.is_backward() and gear_b._speed > 0.0, "Bend reverses Gear B")
	_check(not gear_b.get_node("Bend").can_bend(), "a fixed gear can't be Bent again")

	# Pendulum knocks the player off the west walkway.
	var pendulum: Node3D = area.get_node("Pendulums/WestWalkA")
	await _place(player, Vector3(-9, 3.7, 0), 0)
	pendulum._time = -0.2  # the bob is about to swing through the bottom
	var hit_velocity := 0.0
	for i in 30:
		await get_tree().physics_frame
		hit_velocity = maxf(hit_velocity, player.velocity.length())
	_check(hit_velocity > 5.0, "pendulum knocks the player (speed %.1f)" % hit_velocity)
	await _frames(30)

	# Time puzzle: hold E on a clock with real input, then set the rest directly.
	var clock: Node3D = area.clocks[0]
	await _place(player, Vector3(-6, 11.7, 8), 180)
	await _frames(5)
	# Arriving on the landing starts Mote's puzzle explanation; read through it.
	await _place(player, Vector3(-6, 11.7, 10.6), 180)
	player.lucidity.value = 50.0
	await _frames(2)
	await Cutscene.look_at(player, clock.global_position, 0.02)
	await _frames(3)
	_check(player.aim.target.has("bendable"), "aim ray finds the clock's Spin")
	_check(not player.hud.prompt_label.text.is_empty(), "the HUD offers the clock's Bend before the puzzle is solved")
	var start_time: float = clock.shown_time
	Input.action_press("interact")
	await _frames(100)
	Input.action_release("interact")
	await _frames(30)
	_check(clock.shown_time > start_time + 1.5, "holding E spins the hands (%.2f -> %.2f)" % [start_time, clock.shown_time])
	_check(is_equal_approx(clock.shown_time, roundf(clock.shown_time)), "hands snap to a whole hour on release")
	_check(is_equal_approx(player.lucidity.value, 45.0), "a spin costs 5 Lucidity once")
	for c in area.clocks:
		var needed := fposmod(6.0 - c.shown_time, 12.0)
		c.spin(needed)
		_check(not c.is_at_target(), "%s isn't solved until its hands snap on release" % c.name)
		c.snap()
	await _frames(40)
	_check(GameState.has_flag("1-3:clocks_solved"), "all clocks at six solves the puzzle")
	_check(area.clocks[0].is_at_target(), "a solved clock glows (is at its target hour)")
	_check(player.hud.prompt_label.text.is_empty(), "the HUD clears the clock's Bend prompt when the puzzle is solved")
	await _frames(240)
	var planks_ready := true
	for plank in area.planks:
		planks_ready = planks_ready and plank.visible and plank.collision_layer == 1
	_check(planks_ready, "planks rose and became solid")


	# Hop up the planks with real input.
	await _place(player, Vector3(-3, 11.7, 4.6), 0)
	await _frames(3)
	Input.action_press("move_forward")
	for i in 900:
		if i % 24 == 0:
			Input.action_press("jump")
		elif i % 24 == 3:
			Input.action_release("jump")
		await get_tree().physics_frame
		if GameState.current_area != "1-3":
			break
	_release_all()
	_check(GameState.current_area == "1-boss", "climbed the planks to the door (-> 1-boss)")
	area = await _load_area("1-3")
	for c in area.clocks:
		_check(c.is_at_target() and not c.get_node("Spin").can_bend(), "%s stays locked at six on re-entry" % c.name)
	planks_ready = true
	for plank in area.planks:
		planks_ready = planks_ready and plank.visible and plank.collision_layer == 1
	_check(planks_ready and area.exit_hint.active, "re-entering a solved tower restores the stairs and exit hint")
