extends CanvasLayer
## The dialogue box at the bottom of the screen. Created by DialogueManager.
## Text types out letter by letter. In blocking dialogue, E / Click / Space
## first finishes the typing, then goes to the next line.
## Ambient lines (Mote's comments) advance on their own.

const CHARACTERS_PER_SECOND := 45.0
## Ambient lines stay up this long, plus a little per character.
const AMBIENT_BASE_SECONDS := 1.6
const AMBIENT_SECONDS_PER_CHARACTER := 0.045
## Ignore advance presses this soon after a line appears (stops the key that
## started the conversation from skipping the first line).
const INPUT_GRACE_SECONDS := 0.15
## Typing waits this long after a comma-like mark, and after a sentence ends.
const COMMA_PAUSE := 0.12
const SENTENCE_PAUSE := 0.25
## Ambient lines (Mote's comments, whispers) babble quieter than blocking dialogue.
const AMBIENT_VOICE_DB := -6.0

@onready var panel: PanelContainer = %Panel
@onready var speaker_label: Label = %SpeakerLabel
@onready var text_label: Label = %TextLabel
@onready var continue_hint: Label = %ContinueHint

var _blocking := false
var _typing := false
var _time_on_line := 0.0
var _ambient_duration := 0.0
## Typing progress in letters (a float, so slow frames still type smoothly).
var _typed := 0.0
var _pause_left := 0.0
## The babble voice: this line's syllables (BabbleVoice.plan) and the next one to play.
var _speaker := ""
var _syllables: Array[Dictionary] = []
var _next_syllable := 0
var _word_end := 0
## Syllables take turns on these players, so one can ring (or echo) into the next.
## (Giving a playing player a new stream would cut it off.)
var _voice_players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _hint_tween: Tween


func _ready() -> void:
	panel.visible = false
	# Wrap the whole line before revealing it, keeping the top edge steady.
	text_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	for i in 6:  # one click per letter, and echoes ring on
		var player := AudioStreamPlayer.new()
		player.bus = "Voice"
		add_child(player)
		_voice_players.append(player)
	DialogueManager.dialogue_started.connect(_on_dialogue_started)
	DialogueManager.line_shown.connect(_on_line_shown)
	DialogueManager.dialogue_finished.connect(_on_dialogue_finished)


func _on_dialogue_started(_id: String, blocking: bool) -> void:
	_blocking = blocking
	panel.visible = true
	# Fade in instead of popping up.
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.2)


func _on_line_shown(line: Dictionary) -> void:
	var speaker: String = line.get("speaker", "")
	speaker_label.text = speaker
	# Speaker colours are made for dark backgrounds; on the paper they become deep inks.
	var ink: Color = DialogueManager.SPEAKER_COLORS.get(speaker, Color.WHITE)
	speaker_label.add_theme_color_override("font_color", ink.darkened(0.62))
	text_label.text = line.get("text", "")
	text_label.visible_characters = 0
	_typing = true
	_time_on_line = 0.0
	_typed = 0.0
	_pause_left = 0.0
	_speaker = speaker
	_syllables = BabbleVoice.plan(speaker, text_label.text)
	_next_syllable = 0
	_word_end = 0
	_ambient_duration = AMBIENT_BASE_SECONDS + text_label.text.length() * AMBIENT_SECONDS_PER_CHARACTER
	# Reserve the hint's space so the paper and Mote don't move at the last word.
	continue_hint.visible = _blocking
	continue_hint.self_modulate.a = 0.0


func _on_dialogue_finished(_id: String) -> void:
	panel.visible = false


func _process(delta: float) -> void:
	if not panel.visible:
		return
	_time_on_line += delta
	if _typing:
		_type(delta)
	elif not _blocking and _time_on_line >= _ambient_duration:
		DialogueManager.advance()


func _unhandled_input(event: InputEvent) -> void:
	if not panel.visible or not _blocking or _time_on_line < INPUT_GRACE_SECONDS:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("pulse") or event.is_action_pressed("jump"):
		get_viewport().set_input_as_handled()
		if _typing:
			_finish_typing()
		else:
			DialogueManager.advance()


## Show more letters, one at a time, so each one can speak or pause.
func _type(delta: float) -> void:
	var text := text_label.text
	if _pause_left > 0.0:
		_pause_left -= delta
		return
	_typed += delta * CHARACTERS_PER_SECOND
	while text_label.visible_characters < mini(int(_typed), text.length()):
		var index := text_label.visible_characters
		text_label.visible_characters += 1
		_speak_at(index)
		# Pause after punctuation that ends a word (not inside "3.5" or the middle of "...").
		var next := text[index + 1] if index + 1 < text.length() else " "
		if next == " " or next == "\n":
			if text[index] in ".!?":
				_pause_left = SENTENCE_PAUSE
			elif text[index] in ",;:":
				_pause_left = COMMA_PAUSE
			if _pause_left > 0.0:
				_typed = text_label.visible_characters  # resume from here after the pause
				return
	if text_label.visible_characters >= text.length():
		_finish_typing()


## Play the syllable planned for this letter, if there is one.
func _speak_at(index: int) -> void:
	while _next_syllable < _syllables.size() and _syllables[_next_syllable]["at"] <= index:
		var s: Dictionary = _syllables[_next_syllable]
		_next_syllable += 1
		var player := _voice_players[_next_player]
		_next_player = (_next_player + 1) % _voice_players.size()
		player.stream = BabbleVoice.syllable(_speaker, s["semitone"], s["vowel"])
		player.volume_db = s["volume_db"] + (0.0 if _blocking else AMBIENT_VOICE_DB)
		player.play()
		if index >= _word_end:
			var text := text_label.text
			_word_end = index + 1
			while _word_end < text.length() and text[_word_end] not in " \t\n":
				_word_end += 1
			DialogueManager.word_spoken.emit(_speaker, text.substr(index, _word_end - index))


func _finish_typing() -> void:
	# Skipping the typing skips the rest of the babble too.
	_next_syllable = _syllables.size()
	_typing = false
	text_label.visible_characters = -1  # -1 = show everything
	continue_hint.self_modulate.a = 1.0
	# The continue hint breathes so it reads as "waiting for you".
	if _blocking and (_hint_tween == null or not _hint_tween.is_valid()):
		_hint_tween = create_tween().set_loops()
		_hint_tween.tween_property(continue_hint, "modulate:a", 0.35, 0.6).set_trans(Tween.TRANS_SINE)
		_hint_tween.tween_property(continue_hint, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
