extends Node
## SaveManager: writes the save file and loads it again (Continue in the main menu).
##
## The game saves by itself: on arriving in an area, at every checkpoint, when a
## memory fragment is picked up, and after story beats that shouldn't have to be
## replayed (the area scripts call save_game() for those). Continue puts Ren back at
## the last checkpoint with everything from that save.

## "user://" is a per-user folder Godot manages. On Windows it's
## %APPDATA%\Godot\app_userdata\LUCID- Nightmare 1\
## Headless runs (the tests) use their own file, so they never touch the player's save.
var save_path := "user://save_headless.json" if DisplayServer.get_name() == "headless" else "user://save.json"


func _ready() -> void:
	GameState.checkpoint_set.connect(func(_area: String, _position: Vector3): save_game())
	GameState.fragment_collected.connect(func(_id: int): save_game())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave_game()


## Call before quitting or going back to the main menu. Leaving is no way out of
## trouble: Ren falls asleep deeper on Continue.
func leave_game() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player and player.is_in_danger():
		GameState.sleep_deeper = true
		save_game()


func has_save() -> bool:
	return not read_save().is_empty()


## What's in the save file, or {} if there is none or it can't be used.
func read_save() -> Dictionary:
	var json := JSON.new()
	if not FileAccess.file_exists(save_path) or json.parse(FileAccess.get_file_as_string(save_path)) != OK \
			or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	var position = data.get("position")
	if GameState.get_area(str(data.get("area"))).is_empty() or not position is Array or position.size() != 3:
		return {}
	return data


func save_game() -> void:
	# No area: a scene run on its own from the editor (F6).
	if GameState.checkpoint_area.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player")
	var at := GameState.checkpoint_position
	var text := JSON.stringify({
		"area": GameState.checkpoint_area,
		"position": [at.x, at.y, at.z],
		"yaw": GameState.checkpoint_yaw,
		"lucidity": player.lucidity.value if player else GameState.player_lucidity,
		"drowsiness_floor": GameState.drowsiness_floor,
		"abilities": GameState.abilities,
		"fragments": GameState.fragments_collected,
		"anchors": GameState.anchors_collected,
		"flags": GameState.flags,
		"sleep_deeper": GameState.sleep_deeper,
	})
	# Write a copy first, so a crash halfway can't ruin the last good save.
	var copy := save_path + ".tmp"
	var file := FileAccess.open(copy, FileAccess.WRITE)
	var written := file != null and file.store_string(text)
	if file:
		file.close()
	if not written or DirAccess.rename_absolute(copy, save_path) != OK:
		push_warning("SaveManager: couldn't write the save file.")


## Back to the last checkpoint. False if there's nothing to load.
func load_game() -> bool:
	var data := read_save()
	if data.is_empty() or LoadingScreen.is_busy():
		return false
	GameState.reset()
	DialogueManager.clear_history()
	for ability in GameState.ABILITIES:
		GameState.set_ability(ability, data.get("abilities", {}).get(ability, GameState.has_ability(ability)))
	GameState.fragments_collected.assign(data.get("fragments", []))
	GameState.anchors_collected.assign(data.get("anchors", []))
	GameState.set_drowsiness_floor(data.get("drowsiness_floor", 0.0))
	GameState.player_lucidity = data.get("lucidity", 0.0)
	GameState.flags = data.get("flags", {})
	GameState.sleep_deeper = data.get("sleep_deeper", false)
	GameState.checkpoint_position = Vector3(data["position"][0], data["position"][1], data["position"][2])
	GameState.checkpoint_yaw = data.get("yaw", 0.0)
	GameState.go_to_area(data["area"], true)
	return true
