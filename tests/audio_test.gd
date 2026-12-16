extends SceneTree
## Run with --headless --fixed-fps 60 --path . -s res://tests/audio_test.gd

var _failures := 0
var _cues: Array[String] = []
var _pitches: Array[float] = []


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _check(ok: bool, description: String) -> void:
	print("  ok    " if ok else "  FAIL  ", description)
	if not ok:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _record(node: Node) -> void:
	if (node is AudioStreamPlayer or node is AudioStreamPlayer3D) and node.stream:
		var clip: String = node.stream.resource_path.get_file()
		_cues.append(clip)
		if clip == "plank_settle.wav":
			_pitches.append(node.pitch_scale)


func _check_loop(path: String) -> void:
	var source: AudioStreamPlayer3D = current_scene.get_node(path)
	var wav := source.stream as AudioStreamWAV
	_check(source.playing and source.bus == &"SFX" and source.max_distance > 0.0
			and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > 0, path)


func _run() -> void:
	var state := root.get_node("GameState")
	var dialogue := root.get_node("DialogueManager")
	var audio := root.get_node("AudioManager")
	audio.child_entered_tree.connect(_record)
	state.go_to_area("1-1")
	await _frames(5)
	_check_loop("UpwardFountain/Splash")
	_check_loop("MemoryFragment1/Shimmer")
	_check_loop("AreaExit/Veil/Hum")
	for i in 1800:
		if state.has_flag("1-1:opening"):
			break
		if dialogue.is_active():
			dialogue.advance()
		await physics_frame
	for clip in ["wake_tick", "wake_tock", "wake_blink", "tower_bell", "bench_rise"]:
		_check(_cues.has(clip + ".wav"), clip)
	_check(_cues.count("unfold.wav") == 2, "Mote and the lens both unfold")
	var player: CharacterBody3D = current_scene.player
	var steps: AudioStreamPlayer = player.get_node("Footsteps")
	_check(steps.stream == null, "no footsteps during opening")
	var bus := AudioServer.get_bus_index("Footsteps")
	_check(bus != -1 and steps.bus == &"Footsteps" and player.get_node("Jump").bus == &"Footsteps"
			and AudioServer.get_bus_send(bus) == &"SFX" and AudioServer.get_bus_volume_db(bus) == -6.0
			and AudioServer.get_bus_effect(bus, 0) is AudioEffectLowPassFilter, "steps and jump are softened")
	OS.delay_msec(300)
	Input.action_press("move_forward")
	await _frames(20)
	_check(steps.stream != null and "step_pavement" in steps.stream.resource_path, "square pavement")
	Input.action_press("jump")
	await _frames(5)
	Input.action_release("jump")
	_check(player.get_node("Jump").playing and not player.is_on_floor(), "jump takeoff")
	var last_step := steps.stream
	await _frames(20)
	_check(steps.stream == last_step, "no footsteps in midair")
	Input.action_release("move_forward")
	await _frames(20)
	_check(steps.stream != last_step and steps.pitch_scale < 0.9, "heavier landing")
	current_scene.get_node("MemoryFragment1")._on_interacted(player)
	await _frames(2)
	_check(_cues.has("memory_pickup.wav") and not current_scene.has_node("MemoryFragment1"), "memory pickup")
	current_scene.get_node("AreaExit")._on_body_entered(player)
	_check(_cues.has("portal_enter.wav"), "portal entry")
	await _frames(45)
	state.go_to_area("1-3")
	await _frames(8)
	_check_loop("Lights/Torch1/Crackle")
	_check(current_scene.get_node("Lights/Torch1/Crackle").max_distance == 2.5, "torch range")
	_check_loop("Gears/GearB/Turning")
	player = current_scene.player
	steps = player.get_node("Footsteps")
	Input.action_press("move_forward")
	await _frames(18)
	Input.action_release("move_forward")
	_check(steps.stream != null and "step_wood" in steps.stream.resource_path, "tower wood")
	current_scene.gear_b.reverse()
	await _frames(37)
	var turn: AudioStreamPlayer3D = current_scene.gear_b.get_node("Turning")
	_check(turn.volume_db < -25.0, "gear quiets at direction change")
	await _frames(42)
	_check(turn.volume_db > -12.0, "gear returns to full speed")
	var platform := current_scene.get_node("Gears/GearA/Platforms/Platform1") as Node3D
	player.global_position = platform.global_position + Vector3.UP * 0.18
	player.velocity = Vector3.ZERO
	await _frames(8)
	last_step = steps.stream
	await _frames(45)
	_check(player.is_on_floor() and steps.stream == last_step, "riding alone makes no steps")
	Input.action_press("move_forward")
	await _frames(12)
	Input.action_release("move_forward")
	_check(steps.stream != null and "step_solid" in steps.stream.resource_path, "solid gear platform")
	player.global_position = Vector3(0, 0, 10)
	player.velocity = Vector3.ZERO
	await _frames(5)
	current_scene._solve_puzzle()
	await _frames(420)
	var sorted := _pitches.duplicate()
	sorted.sort()
	_check(_cues.has("stairs_rise.wav") and _pitches.size() == 7 and sorted == _pitches, "seven rising plank notes")
	await _check_lanterns()
	await _check_ember()
	await _check_dusk_lantern()
	await _check_sighting()
	await preload("res://tests/audio_cleanup.gd").drain(self)
	print("audio_test: %d failures" % _failures)
	quit(1 if _failures else 0)


func _check_dusk_lantern() -> void:
	var fight: Node = current_scene.fight
	var phase: int = fight.phase
	var state: String = fight._state
	fight.phase = 3
	fight._state = "frozen"  # he can't guard it
	fight._on_dusk_lantern_pulsed()
	fight.phase = phase
	fight._state = state
	_check(_cues.count("base_crack.wav") == 1, "a Pulse cracks the Dusk Lantern's base")
	current_scene.dusk_lantern.shatter()
	await _frames(20)
	_check(_cues.count("dusk_shatter.wav") == 1, "the Dusk Lantern shatters")


func _check_ember() -> void:
	var fight: Node = current_scene.fight
	fight.clear_summons()
	await _frames(30)
	var throws := _cues.count("ember_throw.wav")
	fight._throw_wisp()
	_check(_cues.count("ember_throw.wav") == throws + 1, "throwing an ember")
	var wisp: Node3D = fight.summons_root.get_children().filter(
			func(node): return node.has_method("burn_out") and not node._dying)[0]
	var burn: AudioStreamPlayer3D = wisp.get_node("Burn")
	_check(burn.playing and burn.bus == &"SFX" and burn.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD,
			"the ember burns in flight")
	var fizzles := _cues.count("ember_out.wav")
	wisp.burn_out()
	_check(_cues.count("ember_out.wav") == fizzles + 1, "the ember fizzles out")


func _check_sighting() -> void:
	var state := root.get_node("GameState")
	var dialogue := root.get_node("DialogueManager")
	state.debug_skip_cutscenes = false
	state.go_to_area("1-2")
	await _frames(10)
	var area := current_scene
	var suspense: AudioStreamPlayer = area.get_node("Suspense")
	_check(not suspense.playing, "no suspense before the sighting")
	area.player.global_position = Vector3(0, 0, -45)
	for i in 600:
		if area.player.is_in_cutscene():
			break
		if dialogue.is_active():
			dialogue.advance()
		await physics_frame
	_check(suspense.playing, "suspense starts with the sighting")
	var waited := 0
	while not _cues.has("lights_out.wav") and waited < 900:
		waited += 1
		await physics_frame
	var seconds := waited / 60.0
	_check(_cues.has("lights_out.wav") and seconds > 6.5 and seconds < suspense.stream.get_length() - 1.5,
			"suspense lasts until the lights go out (%.1f s)" % seconds)
	await _frames(45)
	_check(not suspense.playing, "suspense ends in the gust")
	await _frames(110)
	var lit: Array = area.street_lanterns + area.rooftop_lanterns
	_check(lit.all(func(lantern): return not lantern.lit), "lanterns are out when the sound drops")


func _check_lanterns() -> void:
	var state := root.get_node("GameState")
	state.grant_abilities_for_chapter(1)
	state.debug_boss_start = 1
	state.debug_invincible = true
	state.lens_toggle = false
	state.go_to_area("1-boss")
	await _frames(10)
	current_scene.child_entered_tree.connect(_record)
	var player: CharacterBody3D = current_scene.player
	var lantern := current_scene.get_node("Lanterns/SouthEast") as Node3D
	var draw: AudioStreamPlayer3D = lantern.get_node("Draw")
	var hum: AudioStreamPlayer = player.get_node("DreamLens/Resonance")
	var shield: MeshInstance3D = current_scene.lamplighter.shield
	var material := shield.get_active_material(0) as ShaderMaterial
	player.global_position = lantern.global_position + Vector3(-1.5, 0, 1.5)
	var target := lantern.global_position + Vector3.UP * 3.0
	await load("res://scripts/systems/cutscene.gd").look_at(player, target, 0.02)
	await _frames(4)
	Input.action_press("lens")
	await _frames(20)
	_check(hum.playing and hum.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and _cues.has("lens_focus.wav") and not draw.playing, "right-click plays only lens cues")
	Input.action_release("lens")
	await _frames(20)
	_check(not hum.playing and lantern.is_lit(), "lowering lens stops resonance and leaves lantern lit")
	Input.action_press("interact")
	await _frames(20)
	_check(draw.playing and lantern.is_lit(), "E builds sound before the flame goes out")
	Input.action_release("interact")
	await _frames(3)
	_check(not draw.playing and lantern.is_lit(), "releasing E cancels the draw")
	Input.action_press("interact")
	await _frames(15)
	player.rotate_y(PI)
	await _frames(3)
	_check(not draw.playing and lantern.is_lit(), "looking away cancels the draw")
	Input.action_release("interact")
	player.rotate_y(-PI)
	await _frames(4)
	Input.action_press("interact")
	await _frames(165)
	Input.action_release("interact")
	_check(not draw.playing and not lantern.is_lit(), "full hold extinguishes lantern")
	_check(shield.visible and material.get_shader_parameter("crack_level") == 1, "first fracture")
	for other in current_scene.fight.lanterns():
		if other.is_lit():
			other.bend.bend()
			await _frames(34)
			var level: int = 4 - current_scene.fight.lit_lantern_count()
			_check(shield.visible == (level < 4) and material.get_shader_parameter("crack_level") == mini(level, 3),
					"shield after %d lanterns" % level)
			_check(_cues.count("shield_fracture.wav") == mini(level, 3) and _cues.count("shield_break.wav") == int(level == 4),
					"shield crack sound after %d lanterns" % level)
