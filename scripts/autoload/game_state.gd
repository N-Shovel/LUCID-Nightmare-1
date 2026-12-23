extends Node
## GameState: the single source of truth for "where is the player in the story".
##
## This is an autoload (singleton), so any script can reach it as `GameState`.
## Scenes should talk to each other through GameState and its signals instead of
## holding direct references to one another.

signal area_changed(area_id: String)
signal ability_changed(ability: String, enabled: bool)
signal fragment_collected(fragment_id: int)
signal checkpoint_set(area_id: String, position: Vector3)
## Short on-screen notices ("Checkpoint", "Not enough Lucidity"). The HUD shows them.
signal message(text: String)
## The current goal shown in the top-left of the HUD ("" hides it).
signal objective_changed(text: String)
## A side quest was added, changed or removed (see set_side_quest()).
signal side_quests_changed
## The lowest Drowsiness can drain to changed (the HUD moves its marker line).
signal drowsiness_floor_changed(value: float)
## A chapter's Anchor was picked up (the HUD shows the big Anchor banner).
signal anchor_collected(chapter: int)

const AREAS_PATH := "res://data/areas.json"
const FRAGMENTS_PATH := "res://data/fragments.json"
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

## Every ability in the game. Pulse, Bend and the Dream Lens are available from
## the start (Mote hands over the lens in the 1-1 opening, which takes it away
## first); the others are granted by the Anchor at the end of a chapter.
const ABILITIES := ["pulse", "bend", "lens", "dawnbreak", "echo_call", "unlock"]
## Which ability each chapter's Anchor unlocks (chapter number -> ability).
const ANCHOR_ABILITY := {1: "dawnbreak", 2: "echo_call", 3: "unlock"}
## What the Anchor banner says for each chapter (text from the Story Bible).
const ANCHORS := {
	1: {"name": "THE ALARM CLOCK", "ability": "DAWNBREAK",
		"text": "Press Q to release a burst of light that clears darkness and stuns shadow enemies."},
	2: {"name": "THE PHONE", "ability": "ECHO CALL",
		"text": "Press F to call out and hear distant echoes, which reveal hidden paths and invisible platforms."},
	3: {"name": "THE FRONT DOOR KEY", "ability": "UNLOCK",
		"text": "Open \"sealed\" dream doors and shortcuts."},
	4: {"name": "THE HEARTBEAT", "ability": "WAKE UP",
		"text": "A sound filling the whole universe: Ren's own heartbeat."},
}

## Falling asleep deeper raises the lowest Drowsiness can drain to by this much,
## up to the cap. Collecting an Anchor resets it to 0. (Approved adaptation.)
const DROWSINESS_FLOOR_STEP := 10.0
const DROWSINESS_FLOOR_MAX := 50.0

## ability name -> enabled?
var abilities: Dictionary = {}
var current_chapter: int = 0
var current_area: String = ""
var fragments_collected: Array[int] = []
## Chapters whose Anchor has been collected.
var anchors_collected: Array[int] = []
## Drowsiness can't drain below this (see DROWSINESS_FLOOR_STEP).
var drowsiness_floor := 0.0
## Hall of Masks (Ch. 4). All masks broken unlocks the "Hold it" ending choice.
var masks_broken: Array[String] = []
## How the game ended (set by 4-boss, read by the ending scene): "normal" or "true".
var ending := ""
## Where the player respawns after "falling asleep deeper".
var checkpoint_area: String = ""
var checkpoint_position: Vector3 = Vector3.ZERO
## Which way the player faces after respawning (rotation around the Y axis, radians).
var checkpoint_yaw: float = 0.0
## This area was entered with Continue: Ren starts at the checkpoint, not the entrance.
var resuming := false
## The game was left while Ren was in danger: they fall asleep deeper on Continue
## (see SaveManager.leave_game).
var sleep_deeper := false

## How visible Mote's HUD help is (hint arrow, enemy warnings). 1 = normal.
## Lowered in Ch. 3 after Mote's confession.
var mote_hud_strength: float = 1.0

# Settings (the settings screen, scenes/ui/settings_menu.tscn, edits these).
# They are kept in their own file, so they survive a new game.
const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_MOUSE_SENSITIVITY := 0.0025
## Tests point this at a scratch file so they never touch the player's settings.
var settings_path := SETTINGS_PATH
var mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
## Dream Lens: false = hold Right Click (default), true = click to raise/lower.
var lens_toggle: bool = false
## Volume of each audio bus, linear (0 = silent, 1 = full). The Master volume
## starts low on purpose (20%) so the game never opens loud.
var volumes := {"Master": 0.2, "Music": 1.0, "SFX": 1.0, "Voice": 1.0}

## Story progress: anything that should only happen once. Name flags after the
## area they belong to, "<area id>:<beat>", e.g. "1-1:opening".
var flags: Dictionary = {}
var objective: String = ""
## Extra side goals shown under the main quest: id -> {"text": String, "done": bool}.
## (Dream anomalies and memory fragments in the area are counted by the HUD itself.)
var side_quests: Dictionary = {}
## Lucidity carries over between areas (the player node is rebuilt in each area).
var player_lucidity: float = 0.0

## Debug menu cheat: Drowsiness and Air never go against you.
var debug_invincible := false
## Debug menu option: skip story cutscenes (their end result still happens).
var debug_skip_cutscenes := false
## Debug menu: start the next boss area at this point instead of the beginning
## (1..3 = that fight phase, 4 = straight to the closing cutscene). The boss area
## reads it once and sets it back to 0.
var debug_boss_start := 0
## Placeholder name labels on props ("Clock (13 hours)"...) are in the
## "debug_label" group. Hidden by default because they give dream errors away;
## the debug menu can show them.
var show_debug_labels := false

## Loaded from areas.json: an Array of chapter Dictionaries.
var chapters: Array = []
## Loaded from fragments.json: fragment id -> fragment Dictionary.
var fragments: Dictionary = {}


func _ready() -> void:
	_load_areas()
	_load_fragments()
	load_settings()
	reset()
	# Hide (or show) each placeholder label as soon as its scene loads.
	get_tree().node_added.connect(func(node: Node):
		if node.is_in_group("debug_label"):
			node.visible = show_debug_labels)


## Put everything back to a fresh game.
func reset() -> void:
	for ability in ABILITIES:
		abilities[ability] = false
	grant_abilities_for_chapter(1)
	current_chapter = 0
	current_area = ""
	fragments_collected.clear()
	anchors_collected.clear()
	set_drowsiness_floor(0.0)
	masks_broken.clear()
	ending = ""
	checkpoint_area = ""
	checkpoint_position = Vector3.ZERO
	checkpoint_yaw = 0.0
	sleep_deeper = false
	mote_hud_strength = 1.0
	flags.clear()
	player_lucidity = 0.0
	set_objective("")
	side_quests.clear()
	side_quests_changed.emit()


func new_game() -> void:
	if LoadingScreen.is_busy():
		return
	reset()
	DialogueManager.clear_history()
	go_to_area("1-1")


# --- Areas ---------------------------------------------------------------

func _load_areas() -> void:
	var file := FileAccess.open(AREAS_PATH, FileAccess.READ)
	if file == null:
		push_error("GameState: could not open %s" % AREAS_PATH)
		return
	var data = JSON.parse_string(file.get_as_text())
	if data == null or not data.has("chapters"):
		push_error("GameState: %s is not valid JSON" % AREAS_PATH)
		return
	chapters = data["chapters"]


func _load_fragments() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(FRAGMENTS_PATH))
	if data == null or not data.has("fragments"):
		push_error("GameState: %s is not valid JSON" % FRAGMENTS_PATH)
		return
	for fragment in data["fragments"]:
		fragments[int(fragment["id"])] = fragment


## Returns the area Dictionary for an id like "1-2" (plus its chapter number),
## or an empty Dictionary if the id doesn't exist.
func get_area(area_id: String) -> Dictionary:
	for chapter in chapters:
		for area in chapter["areas"]:
			if area["id"] == area_id:
				var result: Dictionary = area.duplicate()
				result["chapter"] = int(chapter["number"])
				result["chapter_title"] = chapter["title"]
				return result
	return {}


## Load an area's scene. Unbuilt areas load the placeholder scene instead.
## `resume` = start at the saved checkpoint (see SaveManager.load_game).
func go_to_area(area_id: String, resume: bool = false) -> void:
	if LoadingScreen.is_busy():
		return
	var area := get_area(area_id)
	if area.is_empty():
		push_error("GameState: unknown area '%s'" % area_id)
		return
	# The browser only grants pointer lock from a user action, so request it
	# from the menu button before the asynchronous loading screen starts.
	if OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	resuming = resume
	current_area = area_id
	current_chapter = area["chapter"]
	# Mote's hints only fade in Chapter 3 (the confession); earlier areas always
	# have them (e.g. jumping back with the F1 menu after the confession).
	if current_chapter < 3:
		mote_hud_strength = 1.0
	set_objective("")
	# A Mote comment from the last area shouldn't carry on into this one.
	DialogueManager.stop()
	var scene_path: String = area["scene"]
	var chapter_line: String = area["chapter_title"] if current_chapter > 0 else ""
	if DisplayServer.get_name() != "headless":
		get_tree().scene_changed.connect(_preload_following.bind(area_id), CONNECT_ONE_SHOT)
	LoadingScreen.change_scene(scene_path, chapter_line, area["name"])
	area_changed.emit(area_id)


## Boss endings advance to the next listed area. Doors and exits also queue
## their own destinations when the new scene enters the tree.
func _preload_following(area_id: String) -> void:
	var found := false
	for chapter in chapters:
		for area in chapter["areas"]:
			if found:
				preload_area(area["id"])
				return
			found = area["id"] == area_id


func preload_area(area_id: String) -> void:
	var scene_path: String = get_area(area_id).get("scene", "")
	if not scene_path.is_empty():
		LoadingScreen.preload_scene(scene_path)


func go_to_main_menu() -> void:
	LoadingScreen.change_scene(MAIN_MENU_SCENE)


# --- Settings --------------------------------------------------------------

## Read the settings file (missing file or keys = keep the defaults) and apply them.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		for bus in volumes:
			volumes[bus] = clampf(float(cfg.get_value("audio", bus, volumes[bus])), 0.0, 1.0)
		mouse_sensitivity = float(cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity))
		lens_toggle = bool(cfg.get_value("controls", "lens_toggle", lens_toggle))
	apply_volumes()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for bus in volumes:
		cfg.set_value("audio", bus, volumes[bus])
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "lens_toggle", lens_toggle)
	var err := cfg.save(settings_path)
	if err != OK:
		push_warning("GameState: couldn't save settings (error %d)." % err)


## Push `volumes` to the audio buses.
func apply_volumes() -> void:
	for bus in volumes:
		AudioManager.set_bus_volume(bus, volumes[bus])


# --- Abilities -----------------------------------------------------------

func has_ability(ability: String) -> bool:
	return abilities.get(ability, false)


func set_ability(ability: String, enabled: bool) -> void:
	if not ability in ABILITIES:
		push_error("GameState: unknown ability '%s'" % ability)
		return
	if abilities[ability] == enabled:
		return
	abilities[ability] = enabled
	ability_changed.emit(ability, enabled)


## Turn on everything the player would have when STARTING this chapter:
## the base abilities plus every Anchor ability from earlier chapters.
## Used by new games and by the debug menu's chapter jumps.
func grant_abilities_for_chapter(chapter: int) -> void:
	set_ability("pulse", true)
	set_ability("bend", true)
	set_ability("lens", true)
	for anchor_chapter in ANCHOR_ABILITY:
		set_ability(ANCHOR_ABILITY[anchor_chapter], anchor_chapter < chapter)
	# A jump back (debug menu) also forgets the Anchors from this chapter on, so a
	# replayed boss grants its ability again (collect_anchor skips known Anchors).
	for anchor_chapter in ANCHORS:
		if anchor_chapter >= chapter:
			anchors_collected.erase(anchor_chapter)


# --- Collectibles and checkpoints ---------------------------------------

func collect_fragment(fragment_id: int) -> void:
	if fragment_id in fragments_collected:
		return
	fragments_collected.append(fragment_id)
	fragment_collected.emit(fragment_id)


## The fragment's data from fragments.json (title, text, ...), or {} if unknown.
func get_fragment(fragment_id: int) -> Dictionary:
	return fragments.get(fragment_id, {})


## The end of a chapter: grant its ability, and wake up a little (the Drowsiness
## floor goes back to 0).
func collect_anchor(chapter: int) -> void:
	if chapter in anchors_collected:
		return
	anchors_collected.append(chapter)
	if ANCHOR_ABILITY.has(chapter):
		set_ability(ANCHOR_ABILITY[chapter], true)
	set_drowsiness_floor(0.0)
	anchor_collected.emit(chapter)


# --- Drowsiness floor (the falling-asleep penalty) -------------------------------

## Called each time the player falls asleep deeper.
func raise_drowsiness_floor() -> void:
	set_drowsiness_floor(minf(drowsiness_floor + DROWSINESS_FLOOR_STEP, DROWSINESS_FLOOR_MAX))


func set_drowsiness_floor(value: float) -> void:
	drowsiness_floor = clampf(value, 0.0, DROWSINESS_FLOOR_MAX)
	drowsiness_floor_changed.emit(drowsiness_floor)


func set_checkpoint(position: Vector3, yaw: float = 0.0) -> void:
	checkpoint_area = current_area
	checkpoint_position = position
	checkpoint_yaw = yaw
	checkpoint_set.emit(checkpoint_area, position)


func set_show_debug_labels(on: bool) -> void:
	show_debug_labels = on
	for label in get_tree().get_nodes_in_group("debug_label"):
		label.visible = on


func show_message(text: String) -> void:
	message.emit(text)


func set_objective(text: String) -> void:
	objective = text
	objective_changed.emit(text)


## Add or update a side goal, e.g. set_side_quest("mirror_shard", "Find the mirror shard").
func set_side_quest(id: String, text: String, done: bool = false) -> void:
	side_quests[id] = {"text": text, "done": done}
	side_quests_changed.emit()


func remove_side_quest(id: String) -> void:
	if side_quests.erase(id):
		side_quests_changed.emit()


func set_flag(flag: String, value: bool = true) -> void:
	flags[flag] = value


func has_flag(flag: String) -> bool:
	return flags.get(flag, false)


func clear_flags_with_prefix(prefix: String) -> void:
	for flag in flags.keys():
		if String(flag).begins_with(prefix):
			flags.erase(flag)
