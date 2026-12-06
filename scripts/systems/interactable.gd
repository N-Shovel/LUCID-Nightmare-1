class_name Interactable
extends Node
## Component: lets the player TAP E on its parent prop (talk, pick up, open...).
##
## How to use: add as a direct child of a prop that has a collider (see DreamError).
## Either connect to `interacted` in the prop's own script, or fill in
## `conversations` to play dialogue with no code at all.

signal interacted(player: Node)

## Shown on screen as "[E] <prompt>".
@export var prompt := "Interact"
@export var enabled := true
## Conversation ids from data/dialogue/*.json. Each interaction plays the next one;
## the last one repeats forever. (The Baker uses this to break her loop on talk #3.)
@export var conversations: PackedStringArray = []
## How close you must be (meters). Kept short so you walk up to things.
@export var max_range := 3.0

var times_used := 0


func _ready() -> void:
	add_to_group("interactable")


func interact(player: Node) -> void:
	if not enabled:
		return
	if not conversations.is_empty():
		var index := mini(times_used, conversations.size() - 1)
		DialogueManager.start(conversations[index])
	times_used += 1
	interacted.emit(player)
