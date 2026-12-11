extends CanvasLayer
## The journal: Tab opens it on the Memory Fragments page, L opens it on the
## Dialogue Log (every line spoken so far, newest at the bottom, with the current
## objective on top). The same key again, or Esc, closes it.
## The game is paused while it's open. Part of the player scene.
## (process_mode is "Always" so it works while the game is paused.)

const FRAGMENTS_TAB := 0
const LOG_TAB := 1

@onready var root: Control = %Root
@onready var tabs: TabContainer = %Tabs
@onready var fragments_text: RichTextLabel = %FragmentsText
@onready var objective_label: Label = %ObjectiveLabel
@onready var log_text: RichTextLabel = %LogText

var _previous_mouse_mode := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	root.visible = false
	tabs.set_tab_title(FRAGMENTS_TAB, "Memory Fragments")
	tabs.set_tab_title(LOG_TAB, "Dialogue Log")


# _input (not _unhandled_input): Tab would otherwise be eaten by the UI's
# focus navigation, and Esc must close the journal before the pause menu sees it.
func _input(event: InputEvent) -> void:
	var key_tab := -1
	if event.is_action_pressed("journal"):
		key_tab = FRAGMENTS_TAB
	elif event.is_action_pressed("dialogue_log"):
		key_tab = LOG_TAB
	if root.visible:
		if event.is_action_pressed("pause") or (key_tab != -1 and key_tab == tabs.current_tab):
			close()
			get_viewport().set_input_as_handled()
		elif key_tab != -1:
			tabs.current_tab = key_tab
			get_viewport().set_input_as_handled()
	elif key_tab != -1 and not get_tree().paused:
		# (Paused already = the pause or debug menu is open; leave it alone.)
		open(key_tab)
		get_viewport().set_input_as_handled()


func open(tab: int) -> void:
	_refresh_fragments()
	_refresh_log()
	tabs.current_tab = tab
	root.visible = true
	get_tree().paused = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Jump to the newest line once the text has been laid out.
	await get_tree().process_frame
	log_text.scroll_to_line(maxi(log_text.get_line_count() - 1, 0))


func close() -> void:
	root.visible = false
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse_mode


func is_open() -> bool:
	return root.visible


func _refresh_fragments() -> void:
	var ids := GameState.fragments.keys()
	ids.sort()
	var text := "Found %d of %d\n\n" % [GameState.fragments_collected.size(), ids.size()]
	for id in ids:
		if id in GameState.fragments_collected:
			var fragment: Dictionary = GameState.get_fragment(id)
			text += "[b]#%d  %s[/b]\n[i]\"%s\"[/i]\n\n" % [id, _escape(fragment.get("title", "?")), _escape(fragment.get("text", ""))]
		else:
			text += "[b]#%d  ???[/b]\n[color=#8a7a66]Not found yet.[/color]\n\n" % id
	fragments_text.text = text


func _refresh_log() -> void:
	var objective := GameState.objective
	objective_label.text = "Current objective: " + (objective if not objective.is_empty() else "(none)")
	if DialogueManager.history.is_empty():
		log_text.text = "[color=#8a7a66]Nothing has been said yet.[/color]"
		return
	var text := ""
	for line in DialogueManager.history:
		var speaker: String = line.get("speaker", "")
		# Speaker colours are for dark backgrounds; darken them into inks for the page.
		var color: Color = DialogueManager.SPEAKER_COLORS.get(speaker, Color.WHITE).darkened(0.62)
		var who := speaker
		text += "[b][color=#%s]%s[/color][/b]\n%s\n\n" % [color.to_html(false), _escape(who), _escape(line.get("text", ""))]
	log_text.text = text.strip_edges()


## Show "[" literally instead of treating it as formatting.
func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
