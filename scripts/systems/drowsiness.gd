class_name Drowsiness
extends Meter
## Rises from yawns, whispers, comfort zones and running out of Air.
## When it fills up, the player "falls asleep deeper" (the game's version of death).
## It slowly drains again once nothing has added to it for a moment.
##
## It can never drain below GameState.drowsiness_floor: each time you fall asleep
## that floor rises by 10 (up to 50), and collecting an Anchor resets it.
##
## Nothing adds Drowsiness while the player's movement is locked (dialogue,
## cutscenes): a player who can't move can't be hurt.

## Seconds after the last increase before it starts draining.
@export var recovery_delay := 2.0
## How much it drains per second while recovering.
@export var recovery_rate := 8.0

var _time_since_increase := INF


func add(amount: float) -> void:
	if amount > 0.0:
		if GameState.debug_invincible or _owner_locked():
			return
		_time_since_increase = 0.0
	value = maxf(value + amount, minimum())


## The lowest the bar can go right now.
func minimum() -> float:
	return GameState.drowsiness_floor


func _process(delta: float) -> void:
	_time_since_increase += delta
	if value < minimum():
		# The floor rose (or something set the bar lower): lift it back up.
		value = minimum()
	elif _time_since_increase >= recovery_delay and value > minimum():
		value = maxf(value - recovery_rate * delta, minimum())


## Movement locked or debug free-fly (see player.is_protected()).
func _owner_locked() -> bool:
	var player := get_parent()
	return player != null and player.has_method("is_protected") and player.is_protected()
