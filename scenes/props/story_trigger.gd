extends Area3D
## An invisible box that fires `triggered` when the player walks into it.
## Level scripts connect to it to start cutscenes, Mote comments, objectives...
## Set `size` in the Inspector. The origin is the center of the BOTTOM of the box.

signal triggered(player: Node3D)

@export var size := Vector3(4, 3, 4)
## Fire only the first time.
@export var one_shot := true
## Optional: an ambient Mote comment to play when triggered (no code needed).
@export var ambient_conversation := ""

var _fired := false


func _ready() -> void:
	var box := BoxShape3D.new()
	box.size = size
	$CollisionShape3D.shape = box
	$CollisionShape3D.position.y = size.y / 2.0
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player") or (one_shot and _fired):
		return
	_fired = true
	if not ambient_conversation.is_empty():
		DialogueManager.start(ambient_conversation, false)
	triggered.emit(body)
