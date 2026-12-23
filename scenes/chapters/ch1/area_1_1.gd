extends Node3D
## Area 1-1: Town Square. Teaches looking around, noticing dream errors
## (Lucidity), and the first Bend.
##
## Story flow:
##   1. Opening cutscene: black screen and a slowing clock, Ren wakes on a bench,
##      meets Mote, looks up at the 13-hour clock. Mote folds Ren the Dream Lens.
##   2. Find the three dream errors through the lens (clock, upward fountain,
##      scrambling sign).
##   3. Mote teaches Bend: the crates become stairs up to the shed roof.
##   4. Over the low wall behind the shed to the exit (-> 1-2).
## Optional: Memory Fragment #1 on a lamppost.

## Sitting on the bench: the eyes are this much lower than standing.
const SIT_EYE_OFFSET := -0.65
const ERRORS_NEEDED := 3
## If nothing has been noticed after this many seconds, Mote explains the lens again.
const LENS_REMINDER_SECONDS := 25.0

var _errors_found := 0
var _ticking := false

@onready var player: CharacterBody3D = $Player
@onready var clock: Node3D = $ClockTower/Clock13
@onready var dream_errors: Array[DreamError] = [
	$ClockTower/Clock13/DreamError, $UpwardFountain/DreamError, $ScrambleSign/DreamError]
@onready var crates_bend: Bendable = $CrateStairs/Bend
@onready var crates_hint: HintMarker = $Hints/Crates
@onready var roof_hint: HintMarker = $Hints/Roof
@onready var exit_hint: HintMarker = $Hints/Exit
@onready var sign_fireflies: Node3D = $SignFireflies


func _ready() -> void:
	for dream_error in dream_errors:
		dream_error.noticed.connect(_on_dream_error_noticed)
	crates_bend.bent.connect(_on_crates_bent)
	$ScrambleSign/DreamError.noticed.connect(_release_sign_fireflies)
	$Triggers/Rooftop.triggered.connect(_on_rooftop_reached)
	if GameState.checkpoint_position.is_equal_approx($CheckpointAlley.global_position):
		# Continued from past the roof: the tutorial is over.
		exit_hint.active = true
		GameState.set_objective("Head for the clock tower")
	elif GameState.has_flag("1-1:opening") or GameState.debug_skip_cutscenes:
		_start_tutorial()
	else:
		_play_opening()


# --- Opening cutscene --------------------------------------------------------

func _play_opening() -> void:
	var hud = player.hud
	hud.fade_to(1.0, 0.0)
	player.mote.hide_instantly()
	# Ren doesn't have the lens yet: Mote folds it later in this cutscene.
	GameState.set_ability("lens", false)
	player.eye_offset = SIT_EYE_OFFSET
	Cutscene.begin(player)

	# Black screen. A ticking clock, slowing down.
	_tick_slowly()
	await Cutscene.wait(self, 1.5)
	await Cutscene.say("ch1_opening_vo")
	_ticking = false
	# The pulse and breath follow the pause, first blink and second opening.
	AudioManager.play_sound("wake_blink")
	await Cutscene.wait(self, 1.2)

	# The ticking stops. Ren opens their eyes (a slow, heavy blink).
	await hud.fade_to(0.3, 1.4).finished
	await hud.fade_to(0.85, 0.35).finished
	await hud.fade_to(0.0, 1.6).finished
	await Cutscene.wait(self, 0.8)

	await Cutscene.look_at(player, player.global_position + Vector3(4, 1.2, 0), 1.4)

	# Something rustles in Ren's pocket: the paper unfolds into a fox.
	await player.mote.appear()
	await Cutscene.say("ch1_opening_mote")

	# The camera pans up to the clock tower.
	await Cutscene.look_at(player, clock.global_position, 2.5)
	AudioManager.play_sound("tower_bell")
	await Cutscene.wait(self, 1.0)
	await Cutscene.say("ch1_opening_clock")

	# Mote folds a Dream Lens and hands it over.
	await Cutscene.look_level(player, 1.0)
	await _give_lens()

	# Stand up and hand over control.
	AudioManager.play_sound("bench_rise")
	await Cutscene.set_eye_height(player, 0.0, 0.8)
	Cutscene.end(player)
	GameState.show_message("Dream Lens: hold Right Click to look through it")
	_start_tutorial()


## A small paper lens unfolds in front of Ren's eyes, then drops out of view
## (into Ren's hand) once Mote has explained it.
func _give_lens() -> void:
	var lens_prop := _make_lens_prop()
	player.camera.add_child(lens_prop)
	# Keep the charm above Mote's flight path during the gift dialogue.
	lens_prop.position = Vector3(0, 0.145, -0.45)
	lens_prop.scale = Vector3.ONE * 0.05
	AudioManager.play_sound("unfold")
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(lens_prop, "scale", Vector3.ONE, 0.8)
	tween.tween_property(lens_prop, "rotation:z", TAU, 0.8).from(0.0)
	await tween.finished
	await Cutscene.say("ch1_lens_gift")
	var drop := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	drop.tween_property(lens_prop, "position", Vector3(0.12, -0.45, -0.4), 0.5)
	await drop.finished
	lens_prop.queue_free()
	GameState.set_ability("lens", true)


func _make_lens_prop() -> Node3D:
	var gift := preload("res://assets/town/dream_lens.glb").instantiate() as Node3D
	var mesh := gift.get_node("DreamLensGift") as MeshInstance3D
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The opaque surface stores the paper folds and gilding in its vertex colors.
	var paper := mesh.get_active_material(0) as StandardMaterial3D
	paper.vertex_color_use_as_albedo = true
	return gift


## Ticks that get further and further apart until _ticking goes false.
func _tick_slowly() -> void:
	_ticking = true
	var gap := 0.45
	var tick := true
	while _ticking:
		AudioManager.play_sound("tick" if tick else "tock")
		tick = not tick
		await Cutscene.wait(self, gap)
		gap = minf(gap * 1.15, 1.6)


# --- Tutorial ---------------------------------------------------------------

func _start_tutorial() -> void:
	GameState.set_flag("1-1:opening")
	GameState.set_ability("lens", true)
	SaveManager.save_game()
	player.eye_offset = 0.0
	if crates_bend.used:
		return
	_update_objective()
	await Cutscene.wait(self, 0.8)
	DialogueManager.start("ch1_find_errors", false)
	await Cutscene.wait(self, LENS_REMINDER_SECONDS)
	if _errors_found == 0:
		DialogueManager.start("ch1_lens_reminder", false)


func _update_objective() -> void:
	GameState.set_objective("Find the dream errors (%d/%d)" % [_errors_found, ERRORS_NEEDED])


func _on_dream_error_noticed() -> void:
	_errors_found += 1
	if crates_bend.used:
		return
	if _errors_found < ERRORS_NEEDED:
		_update_objective()
		return
	# All three found: let Mote's comment finish, then teach Bend.
	while DialogueManager.is_active():
		await DialogueManager.dialogue_finished
	if crates_bend.used:
		return
	GameState.set_objective("Bend the crates into stairs (hold E)")
	crates_hint.active = true
	# Blocking lines only on solid ground (not mid-jump off the fountain).
	await Cutscene.wait_until_safe(player)
	await Cutscene.say("ch1_bend_tutorial")


## The sign is fixed, so its fireflies drift off into the whole square.
func _release_sign_fireflies() -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(sign_fireflies, "extents", Vector3(12, 2.5, 12), 6.0)
	tween.tween_property(sign_fireflies, "position:y", 3.5, 6.0)


func _on_crates_bent() -> void:
	crates_hint.active = false
	roof_hint.active = true
	GameState.set_objective("Climb onto the shed roof")
	DialogueManager.start("ch1_after_bend", false)


func _on_rooftop_reached(_player: Node3D) -> void:
	roof_hint.active = false
	exit_hint.active = true
	GameState.set_objective("Head for the clock tower")
	DialogueManager.start("ch1_rooftop", false)
