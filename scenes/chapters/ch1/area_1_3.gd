extends Node3D
## Area 1-3: The Clock Tower Climb. The first platforming challenge.
##
## Route (bottom to top, see the layout comment in area_1_3.tscn):
##   Entry floor -> Gear A (turns forward: just ride it) -> balcony and west
##   walkway past two pendulums -> Gear B (turns BACKWARD: Bend it) -> north
##   walkway -> floating clock-face stepping stones (one pendulum) -> east ledge
##   -> Gear C (backward again) -> the landing with the time puzzle.
## Time puzzle: set the three big clocks to 6:00 (hold E on each). Solving it
## raises floating planks up to the door at the top (-> the boss, Phase 2b).
## Only sinking below the shaft fog = falling asleep (back to the last checkpoint).
## Long drops onto a floor are safe.
## This is a platforming area, so every Mote line here is ambient (never blocks
## movement): see the safety rule in cutscene.gd.

## Bottom of the ShaftMist layer (area_1_3.tscn): below this you fall asleep.
const FOG_FLOOR := -6.5
const CLOCKS_SOLVED := "1-3:clocks_solved"
## Middle of the ShaftMist layer: the stair planks start hidden here.
const PLANK_FOG_Y := -4.0
## Solve cutscene: a camera high over the south end of the plank line, looking along
## it to the exit door, drifting forward a little while the planks rise.
const SOLVE_CAM_FROM := Vector3(-3, 19.5, 10)
const SOLVE_CAM_TO := Vector3(-3, 19, 8)
const SOLVE_CAM_LOOK := Vector3(-3, 13, -4)
## Seconds the shot holds before the planks start, and after the last one lands.
const SOLVE_LEAD_IN := 1.0
const SOLVE_HOLD := 1.2
const PLANK_NOTES := [0, 2, 5, 7, 9, 12, 17]
const PLANK_SETTLE := preload("res://assets/audio/sfx/plank_settle.wav")
const STAIRS_RISE := preload("res://assets/audio/sfx/stairs_rise.wav")

@onready var player: CharacterBody3D = $Player
@onready var gear_b: Node3D = $Gears/GearB
@onready var gear_c: Node3D = $Gears/GearC
@onready var clocks: Array[Node] = $TimePuzzle/Clocks.get_children()
@onready var planks: Array[Node] = $TimePuzzle/Planks.get_children()
@onready var exit_hint: HintMarker = $Hints/Exit
@onready var gear_hint: HintMarker = $Hints/Gear

## Where each plank ends up once the puzzle is solved.
var _plank_targets: Array[Vector3] = []


func _ready() -> void:
	player.fall_limit = FOG_FLOOR
	GameState.set_objective("Climb the clock tower")
	for gear in [gear_b, gear_c]:
		gear.reversed.connect(_on_gear_reversed)
	for clock in clocks:
		clock.settled.connect(_on_clock_settled)
	$Triggers/GearB.triggered.connect(_on_backward_gear_reached.bind(gear_b))
	$Triggers/GearC.triggered.connect(_on_backward_gear_reached.bind(gear_c))
	$Triggers/Puzzle.triggered.connect(_on_puzzle_reached)
	if GameState.has_flag(CLOCKS_SOLVED):
		# A freshly loaded scene already has its planks at their final positions.
		_lock_clocks_and_show_exit()
		return
	_hide_planks()
	if GameState.resuming:
		return
	await Cutscene.wait(self, 1.0)
	DialogueManager.start("ch1_tower_enter", false)


# --- Gears ------------------------------------------------------------------

func _on_backward_gear_reached(_player: Node3D, gear: Node3D) -> void:
	if not gear.is_backward():
		return
	gear_hint.global_position = gear.global_position
	gear_hint.active = true
	GameState.set_objective("Reverse the gear (hold E on it)")
	DialogueManager.start("ch1_gear_backward", false)


func _on_gear_reversed() -> void:
	gear_hint.active = false
	GameState.set_objective("Climb to the top of the tower" if GameState.has_flag(CLOCKS_SOLVED) else "Climb the clock tower")
	DialogueManager.start("ch1_gear_fixed", false)


# --- Time puzzle -------------------------------------------------------------

## The trigger covers the whole landing, including the top of Gear C's ride, so
## the player may still be on a moving platform here. (This used to be blocking
## dialogue, which froze the player on the gear.)
func _on_puzzle_reached(_player: Node3D) -> void:
	if GameState.has_flag(CLOCKS_SOLVED):
		return
	GameState.set_objective("Set all three clocks to six (hold E on a clock)")
	DialogueManager.start("ch1_time_puzzle", false)


func _on_clock_settled(_hour: int) -> void:
	for clock in clocks:
		if not clock.is_at_target():
			return
	_solve_puzzle()


func _solve_puzzle() -> void:
	if GameState.has_flag(CLOCKS_SOLVED):
		return
	GameState.set_flag(CLOCKS_SOLVED)
	SaveManager.save_game()
	_lock_clocks_and_show_exit()
	AudioManager.play_sound("clock_unlock")
	DialogueManager.start("ch1_time_puzzle_solved", false)
	if GameState.debug_skip_cutscenes:
		_raise_planks()
		return
	# Cut to a wide shot of the shaft, then the stairs climb out of the fog.
	await Cutscene.wait_until_safe(player)
	Cutscene.begin(player)
	var shot := _start_solve_shot()
	# Ren turns to the door off-screen, so control resumes facing the way to go.
	Cutscene.look_at(player, exit_hint.global_position, 1.2)
	await Cutscene.wait(self, SOLVE_LEAD_IN)
	await _raise_planks()
	await Cutscene.wait(self, SOLVE_HOLD)
	player.camera.make_current()
	shot.queue_free()
	Cutscene.end(player)


## A temporary camera for the solve cutscene; it slowly drifts toward the planks.
## The caller frees it (which also stops its tween).
func _start_solve_shot() -> Camera3D:
	var shot := Camera3D.new()
	shot.fov = player.camera.fov
	add_child(shot)
	shot.global_position = SOLVE_CAM_FROM
	shot.look_at(SOLVE_CAM_LOOK)
	shot.make_current()
	var duration := SOLVE_LEAD_IN + (planks.size() - 1) * 0.3 + 2.0 + SOLVE_HOLD
	var drift := shot.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	drift.tween_method(func(at: Vector3):
		shot.global_position = at
		shot.look_at(SOLVE_CAM_LOOK), SOLVE_CAM_FROM, SOLVE_CAM_TO, duration)
	return shot


func _lock_clocks_and_show_exit() -> void:
	# Keep the Bend nodes so the aim ray can clear their prompt and highlight.
	for clock in clocks:
		clock.shown_time = clock.target_hour
		var spin: Bendable = clock.get_node("Spin")
		spin.enabled = false
	GameState.set_objective("Climb to the top of the tower")
	exit_hint.active = true


## The planks wait inside the shaft fog, below their final spots, until the
## puzzle is solved.
func _hide_planks() -> void:
	for plank in planks:
		_plank_targets.append(plank.position)
		plank.position.y = PLANK_FOG_Y
		plank.visible = false
		plank.collision_layer = 0


## Rise one after another out of the fog, bottom step first. Resolves when the
## last plank has arrived.
func _raise_planks() -> void:
	# The shot is high above the shaft. Keep these cues audible across the cut.
	AudioManager.play_sfx(STAIRS_RISE)
	var last: Tween
	for i in planks.size():
		var plank: StaticBody3D = planks[i]
		plank.visible = true
		var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(i * 0.3)
		tween.tween_property(plank, "position", _plank_targets[i], 2.0)
		# Solid only once it has arrived, so it can't shove the player on the way up.
		tween.tween_callback(_settle_plank.bind(plank, i))
		last = tween
	if last:
		await last.finished


func _settle_plank(plank: StaticBody3D, index: int) -> void:
	plank.collision_layer = 1
	var semitones: int = PLANK_NOTES[index % PLANK_NOTES.size()]
	AudioManager.play_sfx(PLANK_SETTLE, "SFX", pow(2.0, semitones / 12.0))
