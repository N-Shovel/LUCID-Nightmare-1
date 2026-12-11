extends SceneTree
## Headless checks for the babble voices (scripts/systems/babble_voice.gd) and the
## dialogue box that plays them.
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/voices_test.gd

var _failures := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	# Every speaker in the dialogue files has a voice of their own.
	var speakers := {}
	for file_name in DirAccess.get_files_at("res://data/dialogue/"):
		if not file_name.ends_with(".json"):
			continue
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogue/" + file_name))
		for id in data["conversations"]:
			for line in data["conversations"][id]:
				speakers[line.get("speaker", "")] = true
	for speaker in speakers:
		_expect(BabbleVoice.VOICES.has(speaker), "speaker '%s' has a voice" % speaker)

	# No two voices sound alike (pitch, tone and pace together).
	var seen := {}
	for speaker in BabbleVoice.VOICES:
		var v := BabbleVoice.voice_for(speaker)
		var key := str([v["pitch"], v["harmonics"], v["seconds"], v["every"], v["noise"], v["echo"]])
		_expect(not seen.has(key), "%s sounds different from %s" % [speaker, seen.get(key, "everyone")])
		seen[key] = speaker

	# The same line always babbles the same way; another speaker says it differently.
	var line := "Ren, wake up... the lanterns are going out!"
	_expect(BabbleVoice.plan("MOTE", line) == BabbleVoice.plan("MOTE", line), "a line sounds the same every time")
	var mote_plan := BabbleVoice.plan("MOTE", line)
	var letters := 0
	for c in line:
		letters += 1 if BabbleVoice._is_letter(c) else 0
	_expect(mote_plan.size() == letters, "every letter clicks (%d of %d)" % [mote_plan.size(), letters])
	_expect(mote_plan[0]["at"] == 0, "the first letter speaks")
	for s in mote_plan:
		_expect(BabbleVoice._is_letter(line[s["at"]]), "syllable %d is on a letter, not '%s'" % [s["at"], line[s["at"]]])

	# Sentence endings: questions rise, statements fall, "!" is louder, "..." quieter.
	var question := BabbleVoice.plan("REN", "Are you there?")
	_expect(question[-1]["rise"] == BabbleVoice.QUESTION_RISE, "a question's last syllable rises")
	var statement := BabbleVoice.plan("REN", "I am here.")
	_expect(statement[-1]["rise"] == BabbleVoice.STATEMENT_FALL, "a statement's last syllable falls")
	var shout := BabbleVoice.plan("REN", "Stop!")
	_expect(shout[-1]["volume_db"] > shout[0]["volume_db"] or shout.size() == 1 and shout[0]["volume_db"] > 0.0,
			"an exclamation ends louder")
	var trail := BabbleVoice.plan("REN", "Wait...")
	_expect(trail[-1]["volume_db"] < 0.0, "a trailing-off line ends quieter")
	_expect(BabbleVoice.plan("REN", "... ?!").is_empty(), "punctuation alone makes no sound")

	# Syllable sounds: the right length, not silent, built once.
	for speaker in ["MOTE", "LAMPLIGHTER", "ECHO", "SOMNARCH"]:
		var v := BabbleVoice.voice_for(speaker)
		var wav := BabbleVoice.syllable(speaker, 2, 1)
		var seconds := wav.data.size() / 2.0 / wav.mix_rate
		var expected: float = BabbleVoice.CLICK_SECONDS + (BabbleVoice.ECHO_DELAY * 3 if v["echo"] else 0.0)
		_expect(absf(seconds - expected) < 0.01, "%s syllable lasts %.2f s (got %.2f)" % [speaker, expected, seconds])
		var loudest := 0
		for i in range(0, wav.data.size(), 2):
			loudest = maxi(loudest, absi(wav.data.decode_s16(i)))
		_expect(loudest > 3000 and loudest < 32767, "%s syllable is audible and not clipped (peak %d)" % [speaker, loudest])
		_expect(BabbleVoice.syllable(speaker, 2, 1) == wav, "%s syllable is cached" % speaker)

	# The dialogue box babbles while it types, and stops when the typing is skipped.
	# (Autoloads are looked up by path: a -s script compiles before they exist.)
	var dialogue: Node = root.get_node("/root/DialogueManager")
	var box: Node = null
	for child in dialogue.get_children():
		if child.has_method("_speak_at"):
			box = child
	_expect(box != null, "DialogueManager has the dialogue box")
	var conversation := ""
	for id in dialogue._conversations:
		if dialogue._conversations[id][0].get("speaker", "") == "MOTE" \
				and dialogue._conversations[id][0]["text"].length() > 30:
			conversation = id
			break
	dialogue.start(conversation)
	for i in 20:
		await process_frame
	_expect(box._next_syllable > 0 and box._next_syllable < box._syllables.size(),
			"syllables play as the text types (%d of %d so far)" % [box._next_syllable, box._syllables.size()])
	_expect(box._voice_players.any(func(p): return p.stream != null), "a voice player got a syllable")
	_expect(box._voice_players.all(func(p): return p.bus == "Voice"), "voices play on the Voice bus")
	box._finish_typing()
	_expect(box._next_syllable == box._syllables.size(), "skipping the typing skips the rest of the babble")
	dialogue.stop()

	# Punctuation pauses the typing.
	box._on_line_shown({"speaker": "REN", "text": "Hi, you."})
	box._typing = true
	for i in 30:
		box._type(1.0 / 60.0)
		if box._pause_left > 0.0:
			break
	_expect(box.text_label.visible_characters == 3 and is_equal_approx(box._pause_left, box.COMMA_PAUSE),
			"typing waits after the comma (shown %d)" % box.text_label.visible_characters)

	print("voices_test: %s" % ("PASS" if _failures == 0 else "%d FAILED" % _failures))
	quit(_failures)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)
