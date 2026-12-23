extends Node3D
## Area 1-boss: the top of the clock tower. The Lamplighter fight, the closing
## cutscene, Anchor 1 (the Alarm Clock, which grants Dawnbreak) and the fall that
## ends Nightmare 1. The fight's GAMEPLAY is in scenes/bosses/lamplighter_fight.gd; this
## script owns the story around it.
##
## Story flow:
##   1. Intro: the Lamplighter's lines (blocking dialogue, on arrival, before
##      anything attacks).
##   2. Phases 1-3. Between phases, a short camera move: he blows out the sky
##      (-> phase 2), his head-lantern cracks (-> phase 3). During the fight Mote
##      only speaks in ambient lines (the safety rule in cutscene.gd).
##   3. Defeat: the Dusk Lantern and his head-lantern shatter, he kneels.
##   4. Closing: the sun moves again, gold light floods in, the townsfolk far below
##      stop and look up, and the alarm clock appears in the middle of the clock face.
##   5. Tap E on the clock: ANCHOR 1 + Dawnbreak (the Drowsiness floor resets).
##   6. The tower cracks, Mote's line, Ren falls, the Somnarch speaks.
##   7. The "End of Nightmare 1" card, then back to the main menu.
## Debug: GameState.debug_boss_start (set by tests) starts at a phase (1-3) or
## at the closing cutscene (4).

## The trapdoor: where every phase's checkpoint is.
const ENTRY := Vector3(0, 0, 10.5)
## Dropping farther than this counts as falling asleep (there's nowhere to fall to
## on the platform, but just in case).
const MAX_FALL := 6.0
## Pause before the alarm clock's collapse cutscene, so the Anchor banner can be read.
const ANCHOR_PAUSE := 4.0

@onready var player: CharacterBody3D = $Player
@onready var fight: LamplighterFight = $Fight
@onready var lamplighter: Node3D = $Lamplighter
@onready var dusk_lantern: Node3D = $DuskLantern
@onready var alarm_clock: Node3D = $AlarmClock
@onready var sun_prop: Node3D = $SunOnString
@onready var sun: DirectionalLight3D = $Sun
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var navigation: NavigationRegion3D = $NavigationRegion3D
@onready var level: CSGCombiner3D = $NavigationRegion3D/Level
@onready var clock_hint: HintMarker = $Hints/AlarmClock
@onready var townsfolk: Array[Node] = [$TownBelow/Baker, $TownBelow/OldWoman, $TownBelow/Child]


func _ready() -> void:
	# The sky changes during the fight; work on a private copy of the shared file.
	world_environment.environment = world_environment.environment.duplicate(true)
	NavBaker.bake(navigation)
	player.max_fall_height = MAX_FALL
	player.lens.raised_changed.connect(dusk_lantern.set_lens_raised)
	alarm_clock.taken.connect(_on_alarm_clock_taken)
	GameState.set_objective("")
	var start := GameState.debug_boss_start
	GameState.debug_boss_start = 0
	if GameState.resuming:
		start = _saved_start()
	# Let the player finish setting up (its checkpoint) before the story starts.
	await get_tree().physics_frame
	match start:
		1, 2, 3:
			GameState.set_flag("1-boss:intro")
			_setup_for_phase(start)
			_run_fight(start)
		4:
			_setup_defeated()
			_closing()
		_:
			_intro()


## Where Continue picks the story up: the fight phase that was reached, 4 once he is
## beaten, or 0 for the beginning.
func _saved_start() -> int:
	if GameState.has_flag("1-boss:defeated"):
		return 4
	for phase in [3, 2]:
		if GameState.has_flag("1-boss:phase%d" % phase):
			return phase
	return 0


# --- Intro and the fight --------------------------------------------------------

func _intro() -> void:
	if GameState.has_flag("1-boss:intro") or GameState.debug_skip_cutscenes:
		GameState.set_flag("1-boss:intro")
		_run_fight(1)
		return
	await Cutscene.wait_until_safe(player)
	Cutscene.begin(player)
	await Cutscene.look_at(player, lamplighter.head.global_position, 1.6)
	await Cutscene.wait(self, 0.5)
	await Cutscene.say("ch1_boss_intro")
	await Cutscene.look_level(player, 0.6)
	Cutscene.end(player)
	GameState.set_flag("1-boss:intro")
	_run_fight(1)


func _run_fight(from_phase: int) -> void:
	for phase in range(from_phase, 4):
		GameState.set_flag("1-boss:phase%d" % phase)
		GameState.set_checkpoint(ENTRY, 0.0)
		fight.start_phase(phase)
		if phase == 1:
			DialogueManager.start("ch1_boss_phase1", false)
			_lens_hint_later()
		await fight.phase_won
		if phase < 3:
			await _transition_to(phase + 1)
	await _defeat()
	await _closing()


## Not much Lucidity a little while into phase 1? Point out the dream errors.
func _lens_hint_later() -> void:
	await Cutscene.wait(self, 10.0)
	if fight.phase == 1 and fight.is_active() and player.lucidity.value < 30.0:
		DialogueManager.start("ch1_boss_lens_hint", false)


func _transition_to(phase: int) -> void:
	var skip := GameState.debug_skip_cutscenes
	if not skip:
		# The fight has cleared every wisp and Drowser, so this is safe ground.
		await Cutscene.wait_until_safe(player)
		Cutscene.begin(player)
		await Cutscene.look_at(player, lamplighter.head.global_position, 1.0)
	if phase == 2:
		# He blows out the whole sky.
		if not skip:
			await lamplighter.reach(1.2)
			AudioManager.play_sound("blow_out")
		await _go_dark(0.0 if skip else 2.0)
		# In the dark, his lantern-head glass cracks.
		if not skip:
			AudioManager.play_sound_at("crack", lamplighter.head.global_position, 6.0, 60.0)
		lamplighter.set_glass_cracked(true)
	else:
		# His head-lantern cracks; the Dusk Lantern stirs.
		if not skip:
			AudioManager.play_sound_at("crack", lamplighter.head.global_position, 6.0, 60.0)
		lamplighter.set_cracked(true)
		await _last_light(0.0 if skip else 1.5)
	if not skip:
		await Cutscene.wait(self, 0.6)
		Cutscene.end(player)
	DialogueManager.start("ch1_boss_phase%d" % phase, false)


func _defeat() -> void:
	player.hud.hide_boss_bar()
	GameState.set_objective("")
	# The final hit broke the Dusk Lantern. Its heart's motes fly to him.
	dusk_lantern.shatter()
	lamplighter.gather_motes(dusk_lantern.globe.global_position)
	if GameState.debug_skip_cutscenes:
		_setup_defeated()
		return
	await Cutscene.wait_until_safe(player)
	Cutscene.begin(player)
	await Cutscene.look_at(player, lamplighter.head.global_position, 1.0)
	await Cutscene.wait(self, 0.5)
	# He reels back clutching his head; the head-lantern shatters. He kneels.
	await lamplighter.reel_back(0.8)
	AudioManager.play_sound_at("shatter", lamplighter.head.global_position, 6.0, 60.0)
	lamplighter.shatter_head()
	await lamplighter.kneel(1.8)
	await Cutscene.look_at(player, lamplighter.head.global_position, 0.6)
	await Cutscene.say("ch1_boss_defeat")
	# Then he slumps forward and burns away into embers.
	await lamplighter.die(3.0)
	await Cutscene.look_level(player, 0.6)
	Cutscene.end(player)


# --- Closing cutscene and Anchor 1 --------------------------------------------

func _closing() -> void:
	GameState.set_flag("1-boss:defeated")
	SaveManager.save_game()
	if GameState.debug_skip_cutscenes:
		_apply_morning(0.0)
		_townsfolk_look_up()
		_set_clock_to_six(0.0)
		await alarm_clock.appear()
		_after_closing()
		return
	await Cutscene.wait_until_safe(player)
	Cutscene.begin(player)
	# The frozen sun starts moving again. Golden light floods the town.
	await Cutscene.look_at(player, sun_prop.global_position, 1.5)
	_apply_morning(7.0)
	await Cutscene.wait(self, 3.5)
	# Ren walks to the lookout: far below, the townsfolk stop looping and look up.
	var walk := create_tween().set_trans(Tween.TRANS_SINE)
	walk.tween_property(player, "global_position", $Markers/Lookout.global_position, 1.8)
	await Cutscene.look_at(player, townsfolk[0].global_position, 1.8)
	_townsfolk_look_up()
	await Cutscene.wait(self, 3.0)
	# In the middle of the clock face, a glowing object appears: the alarm clock.
	await Cutscene.look_at(player, alarm_clock.global_position + Vector3.UP * 1.2, 1.6)
	_set_clock_to_six(1.5)
	await alarm_clock.appear()
	await Cutscene.wait(self, 1.2)
	await Cutscene.look_level(player, 0.6)
	Cutscene.end(player)
	_after_closing()


func _after_closing() -> void:
	GameState.set_objective("Take the alarm clock")
	clock_hint.active = true
	DialogueManager.start("ch1_closing_mote", false)


func _on_alarm_clock_taken() -> void:
	clock_hint.active = false
	GameState.set_objective("")
	GameState.collect_anchor(1)
	GameState.set_flag("1-boss:anchor")
	await Cutscene.wait(self, 0.5 if GameState.debug_skip_cutscenes else ANCHOR_PAUSE)
	await _fall_into_darkness()


## The ground cracks, Mote's line, the tower crumbles and Ren falls.
func _fall_into_darkness() -> void:
	if not GameState.debug_skip_cutscenes:
		await Cutscene.wait_until_safe(player)
		Cutscene.begin(player)
		AudioManager.play_sound("rumble")
		_shake_view(2.5)
		await Cutscene.wait(self, 1.0)
		await Cutscene.say("ch1_anchor_mote")
		# The floor gives way. (Only falling out of the world counts while a
		# cutscene has control, so move that limit out of the way.)
		player.fall_limit = -10000.0
		player.max_fall_height = 0.0
		AudioManager.play_sound("rumble")
		level.use_collision = false
		var crumble := create_tween()
		crumble.tween_property(level, "position:y", -40.0, 4.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		Cutscene.look_at(player, player.global_position + Vector3(0, 12, -3), 1.2)
		await Cutscene.wait(self, 0.8)
		await player.hud.fade_to(1.0, 1.6).finished
		await Cutscene.wait(self, 1.0)
		await Cutscene.say("ch1_somnarch_vo")
		await Cutscene.wait(self, 0.8)
	GameState.set_flag("1-boss:done")
	if not GameState.debug_skip_cutscenes:
		await _show_end_card("END OF NIGHTMARE 1")
	GameState.go_to_main_menu()


## A title card over the black screen: fades in, holds, fades out.
func _show_end_card(text: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100  # above the HUD's fade to black
	add_child(layer)
	var label := Label.new()
	label.text = text
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 64)
	label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	label.modulate.a = 0.0
	layer.add_child(label)
	var tween := create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 1.5)
	tween.tween_interval(3.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	await tween.finished


# --- Lighting and set-up ------------------------------------------------------

## Phase 2: pitch black except for his glowing head. Awaitable; 0 = instantly.
func _go_dark(seconds: float) -> void:
	await _light_the_sky({
		"ambient": 0.01, "fog": Color(0.005, 0.005, 0.01), "sun": 0.0,
		"top": Color(0.002, 0.002, 0.006), "horizon": Color(0.01, 0.008, 0.02), "ground": Color(0.006, 0.005, 0.01),
	}, seconds)
	_set_sun_prop_shown(false)


## Phase 3 onward: the starless night comes back (as in ch1_boss_environment.tres).
func _last_light(seconds: float) -> void:
	_set_sun_prop_shown(true)
	await _light_the_sky({
		"ambient": 0.02, "fog": Color(0.01, 0.01, 0.02), "sun": 0.15,
		"top": Color(0.004, 0.005, 0.012), "horizon": Color(0.02, 0.02, 0.04), "ground": Color(0.012, 0.01, 0.018),
	}, seconds)


## The closing: the night ends. The sun rises, and the light turns gold.
func _apply_morning(seconds: float) -> void:
	_set_sun_prop_shown(true)
	sun_prop.restore_normal()
	var duration := maxf(seconds, 0.001)
	var rise := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	rise.tween_property(sun_prop, "position", sun_prop.position + Vector3(8, 24, 0), duration)
	# orthonormalized(): slerp needs a pure rotation (no rounding errors from the file).
	var from_basis := sun.basis.orthonormalized()
	var to_basis := Basis.looking_at(Vector3(1.0, -0.6, 0.25))
	rise.tween_method(func(t: float): sun.basis = from_basis.slerp(to_basis, t), 0.0, 1.0, duration)
	rise.tween_property(sun, "light_color", Color(1, 0.88, 0.65), duration)
	var environment := world_environment.environment
	rise.tween_property(environment, "ambient_light_color", Color(0.94, 0.88, 0.78), duration)
	var sky := environment.sky.sky_material as ProceduralSkyMaterial
	rise.tween_property(sky, "sky_cover_modulate:r", 1.0, duration)
	rise.tween_property(sky, "sky_cover_modulate:g", 0.94, duration)
	rise.tween_property(sky, "sky_cover_modulate:b", 0.86, duration)
	await _light_the_sky({
		"ambient": 1.1, "fog": Color(0.95, 0.8, 0.62), "sun": 1.5,
		"top": Color(0.35, 0.55, 0.85), "horizon": Color(1.0, 0.82, 0.55), "ground": Color(0.7, 0.55, 0.42),
	}, seconds)


func _light_the_sky(look: Dictionary, seconds: float) -> void:
	var environment := world_environment.environment
	var sky := environment.sky.sky_material as ProceduralSkyMaterial
	var tween := create_tween().set_parallel()
	var duration := maxf(seconds, 0.001)
	tween.tween_property(environment, "ambient_light_energy", look["ambient"], duration)
	tween.tween_property(environment, "fog_light_color", look["fog"], duration)
	tween.tween_property(sun, "light_energy", look["sun"], duration)
	# Fade the painted cloud layer with the sky as the lamps go out.
	tween.tween_property(sky, "sky_cover_modulate:a", clampf(look["sun"], 0.0, 1.0), duration)
	tween.tween_property(sky, "sky_top_color", look["top"], duration)
	tween.tween_property(sky, "sky_horizon_color", look["horizon"], duration)
	tween.tween_property(sky, "ground_horizon_color", look["ground"], duration)
	await tween.finished


## The sun disc and its rope disappear with the sky in phase 2.
func _set_sun_prop_shown(shown: bool) -> void:
	sun_prop.visible = shown
	sun_prop.collision_layer = 128 if shown else 0


## The debug menu can start at any phase: put the arena in the state it would be in.
func _setup_for_phase(phase: int) -> void:
	if phase >= 2:
		for lantern in fight.lanterns():
			lantern.set_state(false)
		fight.hits = LamplighterFight.HITS_PER_PHASE * (phase - 1)
		_go_dark(0.0)
		lamplighter.set_glass_cracked(true)
	if phase >= 3:
		fight.hits = LamplighterFight.HITS_PER_PHASE * 2
		lamplighter.set_cracked(true)
		_last_light(0.0)


## As it is right after the defeat cutscene.
func _setup_defeated() -> void:
	for lantern in fight.lanterns():
		lantern.set_state(false)
	fight.hits = LamplighterFight.HITS_PER_PHASE * 2
	fight.stop()
	dusk_lantern.shatter()
	lamplighter.global_position = Vector3(0, 0, -4)
	lamplighter.shatter_head()
	lamplighter.visible = false
	_last_light(0.0)
	GameState.set_flag("1-boss:intro")


func _townsfolk_look_up() -> void:
	for person in townsfolk:
		person.walk_radius = 0.0
		var tower := Vector3(0.0, person.global_position.y, 0.0)
		person.look_at(tower, Vector3.UP)


## The floor's clock hands swing round to six o'clock: sunrise.
func _set_clock_to_six(seconds: float) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	var duration := maxf(seconds, 0.001)
	tween.tween_property($ClockFace/MinuteHand, "rotation:y", 0.0, duration)
	tween.tween_property($ClockFace/HourHand, "rotation:y", PI, duration)


## A quick camera shake (the tower rumbling), by jiggling the head.
func _shake_view(seconds: float) -> void:
	var head: Node3D = player.head
	var base_x := head.position.x
	var elapsed := 0.0
	while elapsed < seconds and is_instance_valid(head):
		head.position.x = base_x + randf_range(-0.04, 0.04)
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	if is_instance_valid(head):
		head.position.x = base_x
