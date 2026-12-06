extends StaticBody3D
## Anchor 1: Ren's own alarm clock, glowing and ringing in the middle of the clock
## face after the Lamplighter falls. Tap E to take it (the area script listens to
## `taken` and hands out the Anchor through GameState.collect_anchor).
## PLACEHOLDER look: a twin-bell alarm clock, floating and glowing gold.

signal taken

@onready var interactable: Interactable = $Interactable
@onready var model: Node3D = $Model

var _ringing := false
var _ring_timer := 0.0


func _ready() -> void:
	interactable.interacted.connect(_on_interacted)
	interactable.enabled = false
	visible = false


## Float up out of the clock face and start ringing.
func appear() -> void:
	visible = true
	scale = Vector3.ONE * 0.05
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector3.ONE, 1.0)
	await tween.finished
	_ringing = true
	interactable.enabled = true


func _process(delta: float) -> void:
	# Floating, turning slowly, and rattling while it rings.
	var t := Time.get_ticks_msec() / 1000.0
	model.position.y = 1.2 + sin(t * 1.5) * 0.08
	model.rotation.y += delta * 0.6
	if not _ringing:
		return
	model.rotation.z = sin(t * 60.0) * 0.06
	_ring_timer -= delta
	if _ring_timer <= 0.0:
		_ring_timer = 0.7
		AudioManager.play_sound_at("alarm", global_position + Vector3.UP * 1.2, 2.0)


func _on_interacted(_player: Node) -> void:
	_ringing = false
	interactable.enabled = false
	AudioManager.play_sound("pickup")
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.05, 0.4)
	tween.tween_callback(hide)
	taken.emit()
