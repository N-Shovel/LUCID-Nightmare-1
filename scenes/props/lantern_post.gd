extends StaticBody3D
## A lantern on a pole. TAP E to look at it (plays `look_conversation`);
## HOLD E to Bend it and slide it by `bend_offset` (and back again).
## In Ch. 1, Drowsers can't enter lantern light (its LightZone), so moving these
## makes safe paths.
## The settings below are passed on to the Interactable and BendMove components,
## so each copy can be set up from the Inspector without editing its children.

@export var look_conversation := ""
@export var bend_offset := Vector3(0, 0, 4)
@export var lit := true

@onready var interactable: Interactable = $Interactable
@onready var bend: BendMove = $Bend
@onready var glow: LanternGlow = $LanternGlow


func _ready() -> void:
	if not look_conversation.is_empty():
		interactable.conversations = PackedStringArray([look_conversation])
	bend.offset = bend_offset
	glow.set_lit(lit, 0.0)


func set_lit(on: bool, seconds: float = 0.4) -> void:
	lit = on
	glow.set_lit(on, seconds)
