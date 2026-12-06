class_name Air
extends Meter
## Breath. Drains while the player's head is underwater and refills at the surface.
## Warm Memory bubbles refill it too. When it runs out, Drowsiness rises fast,
## so drowning ends the same way as everything else: falling asleep deeper.

## Per second while underwater. 100 / 6 = about 16 seconds of breath.
@export var drain_rate := 6.0
## Per second with the head above water.
@export var refill_rate := 40.0
## Drowsiness added per second while Air is empty.
@export var drowsiness_when_empty := 20.0
@export var drowsiness: Drowsiness

## Set every frame by the player.
var underwater := false


func _process(delta: float) -> void:
	if not underwater:
		value += refill_rate * delta
	elif _owner_locked():
		# Breath is held while dialogue or a cutscene has control (or in debug free-fly).
		return
	elif value > 0.0:
		if not GameState.debug_invincible:
			value -= drain_rate * delta
	elif drowsiness:
		drowsiness.add(drowsiness_when_empty * delta)


## Movement locked or debug free-fly (see player.is_protected()).
func _owner_locked() -> bool:
	var player := get_parent()
	return player != null and player.has_method("is_protected") and player.is_protected()
