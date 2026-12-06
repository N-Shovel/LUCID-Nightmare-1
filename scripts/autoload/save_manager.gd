extends Node
## SaveManager: writes and reads the save file.
##
## Phase 0: only has_save() works, so the main menu knows whether "Continue"
## should be clickable. Saving and loading are built in Phase 6.

## "user://" is a per-user folder Godot manages. On Windows it's
## %APPDATA%\Godot\app_userdata\LUCID_ The Four Doors of Waking\
const SAVE_PATH := "user://save.json"


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	push_warning("SaveManager: saving arrives in Phase 6.")


func load_game() -> bool:
	push_warning("SaveManager: loading arrives in Phase 6.")
	return false
