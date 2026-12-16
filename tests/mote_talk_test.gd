extends SceneTree
## Headless check for Mote's word-timed hops. Run from the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -s res://tests/mote_talk_test.gd


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var dialogue: Node = root.get_node("DialogueManager")
	var panel: Control = dialogue.find_child("Panel", true, false)
	var box: Node = panel.get_parent()
	root.size = Vector2i(1280, 720)
	var player: Node = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	var camera: Camera3D = player.camera
	var mote: Node3D = player.mote
	for i in 5:
		await process_frame
	var home: Vector3 = mote._base_position
	var anim: AnimationPlayer = mote.find_children("*", "AnimationPlayer", false, false)[0]
	var screen := camera.get_viewport().get_visible_rect().size
	var checks := {}
	checks["idle (64 keys) plays at rest"] = anim.current_animation == "idle" \
		and anim.get_animation("idle").track_get_key_count(0) == 64

	# Run the actual typewriter, including punctuation pauses and the capitalized AWAKE.
	var words: Array[String] = []
	dialogue.word_spoken.connect(func(speaker, word):
		if speaker == "MOTE":
			words.append(word)
	)
	dialogue.start("ch1_opening_mote")
	var hops := 0
	var in_sync := true
	var stayed_put := true
	var rested := false
	var accent := 0.0
	var normal := 0.0
	for i in 210:
		var count := words.size()
		var previous: float = mote._hop_time
		await process_frame
		if mote._hop_time > previous:
			hops += 1
			in_sync = in_sync and words.size() > count
		if i >= 20:
			var point := camera.unproject_position(mote.global_position) / screen
			var rect := panel.get_global_rect()
			var canvas := panel.get_viewport_rect().size
			stayed_put = stayed_put and absf(point.x - (rect.end.x / canvas.x - 0.045)) < 0.01 \
				and point.y <= rect.position.y / canvas.y - 0.075
		if box._pause_left > 0.0 and mote._hop_height == 0.0:
			rested = true
		if not words.is_empty() and words.back() == "AWAKE":
			accent = maxf(accent, mote._hop_height)
		elif not words.is_empty() and words.back() == "you're":
			normal = maxf(normal, mote._hop_height)
	checks["one voice cue per word, including contractions"] = " ".join(words) == dialogue.history.back()["text"]
	checks["hops launch with typed words"] = hops >= 5 and in_sync
	checks["AWAKE gets a bigger hop"] = accent > normal and normal > 0.01
	checks["stays perched above the paper"] = stayed_put
	checks["rests during punctuation pauses"] = rested
	checks["settles when typing finishes"] = not box._typing and mote._hop_height == 0.0
	checks["no flight trail"] = not camera.has_node("MoteTrail")

	dialogue.advance()
	var quiet := true
	for i in 45:
		await process_frame
		quiet = quiet and mote._hop_height == 0.0
	checks["doesn't hop for Ren"] = quiet and mote.position.distance_to(home) < 0.007
	dialogue.advance()
	for i in 6:
		await process_frame
	checks["hops again on the next Mote line"] = mote._hop_height > 0.0
	box._finish_typing()
	var spoken := words.size()
	for i in 45:
		await process_frame
	checks["skipping leaves no queued hops"] = words.size() == spoken and mote._hop_height == 0.0
	dialogue.stop()
	for i in 20:
		await process_frame
	checks["returns home after dialogue"] = mote.position.distance_to(home) < 0.007
	dialogue.start("ch1_noticed_clock", false)
	for i in 6:
		await process_frame
	checks["ambient speech also hops"] = mote._hop_height > 0.0
	dialogue.stop()

	var failures := 0
	for k in checks:
		print("  ", "ok   " if checks[k] else "FAIL ", k)
		failures += 0 if checks[k] else 1
	print("Opening hops: ", hops, "  regular height: ", normal, "  emphasized: ", accent)
	quit(1 if failures else 0)
