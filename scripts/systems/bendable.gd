class_name Bendable
extends Node
## Component: lets the player HOLD E on its parent prop to Bend it, spending Lucidity.
##
## This base class handles the glow, cost and "used up" state. Each kind of Bend is
## a script that extends this one and overrides _do_bend() (see bend_rearrange.gd,
## bend_move.gd, bend_freeze.gd). Place it as a direct child of the prop.
##
## CONTINUOUS bends (continuous = true, e.g. bend_spin.gd for clock hands) work
## differently: instead of completing once after bend_time, they run for as long
## as E is held. Lucidity is spent once when the hold starts. Subclasses override
## _hold_tick(delta) and _hold_released().

signal bent

@export var lucidity_cost := 25.0
## Seconds E has to be held.
@export var bend_time := 0.8
## How close you must be (meters). Kept short so you walk up to things;
## Freeze on enemies overrides it (you can't get that close to a Drowser).
@export var max_range := 3.0
## One-shot bends (crates -> stairs) can only happen once.
@export var one_shot := true
## Disable for props that play their own sound when the Bend completes.
@export var play_bend_sound := true
## Optional sound that builds for the duration of a timed Bend.
@export var charge_sound: AudioStreamPlayer3D
## Shown on screen as "[Hold E] <prompt>".
@export var prompt := "Bend"
## Runs while E is held instead of completing once (see the top of this file).
@export var continuous := false
## Off = can't be Bent right now (e.g. the Lamplighter can only be frozen in
## his last phase).
@export var enabled := true
## A Bend the story can't continue without (the boss lanterns). Safety net so the
## player can never get stuck: if they can't afford it, it takes whatever
## Lucidity they have left, and is free when the bar is empty.
@export var required := false

var used := false

## One shared glow material (rim light that pulses; see bend_glow.gdshader).
const GLOW_MATERIAL := preload("res://scripts/systems/bend_glow_material.tres")


func _ready() -> void:
	add_to_group("bendable")


func can_bend() -> bool:
	return enabled and not (one_shot and used)


## What this Bend costs someone with `lucidity` Lucidity (see `required`).
func cost_for(lucidity: float) -> float:
	if required:
		return minf(lucidity_cost, lucidity)
	return lucidity_cost


func bend() -> void:
	used = true
	set_highlighted(false)
	if play_bend_sound:
		AudioManager.play_sound("bend")
	_do_bend()
	bent.emit()


## Override this in a subclass: what actually happens when the Bend completes.
func _do_bend() -> void:
	pass


# --- Continuous bends (called by the aim ray) ----------------------------------

func hold_started() -> void:
	used = true
	AudioManager.play_sound("bend")


func hold_tick(delta: float) -> void:
	_hold_tick(delta)


func hold_released() -> void:
	_hold_released()
	bent.emit()


## Override: called every frame while E is held.
func _hold_tick(_delta: float) -> void:
	pass


## Override: called once when E is let go (or the player looks away).
func _hold_released() -> void:
	pass


## The aim ray calls this when the player starts/stops aiming at the prop.
func set_highlighted(on: bool) -> void:
	var glowing := on and can_bend()
	for geometry in _geometry(get_parent()):
		geometry.material_overlay = GLOW_MATERIAL if glowing else null


## Every visible mesh/CSG shape under `node`.
func _geometry(node: Node) -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	for child in node.get_children():
		if child is GeometryInstance3D and not child is Label3D:
			found.append(child)
		found.append_array(_geometry(child))
	return found
