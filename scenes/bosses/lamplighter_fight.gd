class_name LamplighterFight
extends Node
## The Lamplighter boss fight: the GAMEPLAY of its three phases. The area script
## (area_1_boss.gd) owns the story around it: it calls start_phase(n), waits for
## `phase_won`, plays the cutscene between phases, and so on.
##
## PHASE 1 - The Lanterns Burn. He's shielded while any of the four arena lanterns
##   burns. He drifts around throwing ember wisps and summoning Drowsers. Bend each
##   lantern out (a few seconds of holding E). With all four out his head flickers
##   and the shield drops: Pulse him 5 times.
## PHASE 2 - Total Darkness. He teleports next to Ren, and before each swing a
##   whoosh plays and a glowing arc shows on the floor (1 s warning), so you can
##   step out of it. After a swing he's out of breath for a few seconds: that's
##   the window to Pulse him. 5 hits. Drowsiness creeps up the whole time.
## PHASE 3 - Last Light. He tends the huge Dusk Lantern in the middle; the HUD bar
##   shows how lit it is. It only lights while he's tending it. Pulse knocks him
##   away; Bend freezes him. While he isn't guarding it, Pulse the lantern's base:
##   5 cracks and it shatters. If it lights fully, Ren falls asleep deeper.
##
## Falling asleep keeps your progress (lanterns stay out, hits and cracks stay),
## except the Dusk Lantern's light, which starts over.

signal phase_won(phase: int)

const WISP_SCENE := preload("res://scenes/bosses/ember_wisp.tscn")
const DROWSER_SCENE := preload("res://scenes/enemies/drowser.tscn")

## He stays within this distance of the arena's middle.
const ARENA_RADIUS := 11.0
## Pulse hits needed in phase 1 and again in phase 2 (the health bar counts both).
const HITS_PER_PHASE := 5

# Phase 1
const WISP_INTERVAL := 3.5
const MAX_WISPS := 4
const SUMMON_INTERVAL := 11.0
const MAX_DROWSERS := 2
## The throw and summon animations start this many seconds before the wisp or
## Drowser appears, so the release / slam lines up with it.
const THROW_LEAD := 0.4
const SUMMON_LEAD := 0.45
const DRIFT_INTERVAL := 4.0
## With his lanterns out he keeps fighting, but weaker: a wisp this often (s).
const VULNERABLE_WISP_INTERVAL := 6.0

# Phase 2
const TELEPORT_DISTANCE := 3.5
const SWING_RADIUS := 4.5
const SWING_HALF_ANGLE := 70.0
const WINDUP_SECONDS := 1.0
const SWING_SECONDS := 0.5
const PANT_SECONDS := 1.4
const SWING_DROWSINESS := 22.0
## Drowsiness per second while the sky is dark.
const DARK_DROWSINESS := 1.0

# Phase 3
## Seconds of uninterrupted tending for the Dusk Lantern to light fully.
const LIGHT_SECONDS := 30.0
const BASE_HITS_NEEDED := 5
## Where he stands to tend the lantern (relative to it), and how close he has to
## be to guard it.
const TEND_OFFSET := Vector3(0, 0, 2.3)
const GUARD_DISTANCE := 3.0
const RETURN_SPEED := 2.2
const KNOCKBACK_DISTANCE := 5.0
const PHASE3_WISP_INTERVAL := 5.0

@export var player: CharacterBody3D
@export var lamplighter: Node3D
@export var dusk_lantern: Node3D
## Parent of the four arena lanterns (boss_lantern.tscn).
@export var lanterns_root: Node3D
## Where wisps and summoned Drowsers are added. Keep it at the world origin.
@export var summons_root: Node3D

## 0 = not fighting, 1..3 = the current phase.
var phase := 0
## Pulse hits landed in phases 1 and 2 (0..10).
var hits := 0
var dusk_progress := 0.0
var base_cracks := 0

var _active := false
## Phase 1: all lanterns are out and he can be hit.
var _vulnerable := false
## Phase 2 and 3: what he's doing right now ("teleport", "windup", "swing",
## "pant", "hit", "tending", "stagger", "returning", "frozen").
var _state := ""
var _wisp_timer := 0.0
var _summon_timer := 0.0
## The throw / summon animation for the next wisp / Drowser has started.
var _throw_wound := false
var _summon_wound := false
var _drift_timer := 0.0
var _frozen_left := 0.0
## Changing this cancels any running phase-2 loop or return glide (they check it
## after every await).
var _run_id := 0
## One-time Mote tips already given.
var _tips_given: Dictionary = {}


func _ready() -> void:
	EffekseerFx.preload_all()
	lamplighter.pulsed.connect(_on_lamplighter_pulsed)
	lamplighter.frozen.connect(_on_lamplighter_frozen)
	dusk_lantern.pulsed.connect(_on_dusk_lantern_pulsed)
	for lantern in lanterns():
		lantern.snuffed.connect(_on_lantern_snuffed)
	player.fell_asleep.connect(_on_player_fell_asleep)
	player.respawned.connect(_on_player_respawned)


func lanterns() -> Array[Node]:
	return lanterns_root.get_children()


func lit_lantern_count() -> int:
	return lanterns().filter(func(l): return l.is_lit()).size()


func is_active() -> bool:
	return _active


# --- Starting and stopping phases ------------------------------------------------

func start_phase(new_phase: int) -> void:
	phase = new_phase
	_active = true
	_run_id += 1
	_state = ""
	_throw_wound = false
	_summon_wound = false
	lamplighter.visible = true
	lamplighter.scale = Vector3.ONE
	lamplighter.threatening = true
	lamplighter.set_head_brightness(1.0, 0.0)
	lamplighter.set_aura(phase == 2)
	match phase:
		1:
			_wisp_timer = 2.0
			_summon_timer = 5.0
			_drift_timer = 0.0
			_set_vulnerable(lit_lantern_count() == 0)
			_update_phase1_objective()
		2:
			lamplighter.set_shielded(false)
			lamplighter.set_glass_cracked(true)
			GameState.set_objective("Dodge his swings. Pulse him while he catches his breath")
			_phase2_loop(_run_id)
		3:
			lamplighter.set_shielded(false)
			lamplighter.set_cracked(true)
			lamplighter.freeze_bend.enabled = true
			dusk_progress = 0.0
			dusk_lantern.set_fracture(float(base_cracks) / BASE_HITS_NEEDED)
			_wisp_timer = PHASE3_WISP_INTERVAL
			GameState.set_objective("Stop him lighting the Dusk Lantern: knock him away, hit its base")
			_return_to_lantern(_run_id)
	_update_bar()


## End the fight (a phase was won, or a cutscene is about to play). Clears every
## wisp and Drowser and puts him at rest.
func stop() -> void:
	_active = false
	_run_id += 1
	_state = ""
	_frozen_left = 0.0
	clear_summons()
	lamplighter.stop_moving()
	lamplighter.threatening = false
	lamplighter.set_panting(false)
	lamplighter.set_frozen_look(false)
	lamplighter.swing_arc.visible = false
	lamplighter.freeze_bend.enabled = false
	lamplighter.set_shielded(false)
	lamplighter.set_aura(false)


## Wisps burn out; Drowsers shrink away.
func clear_summons() -> void:
	for node in summons_root.get_children():
		if node.has_method("burn_out"):
			node.burn_out()
		else:
			node.remove_from_group("enemy")
			node.set_physics_process(false)
			var tween := node.create_tween()
			tween.tween_property(node, "scale", Vector3.ONE * 0.05, 0.4)
			tween.tween_callback(node.queue_free)


func _win(won_phase: int) -> void:
	stop()
	phase_won.emit(won_phase)


# --- Every frame ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _active or player.is_movement_locked():
		return
	match phase:
		1:
			_phase1_tick(delta)
		2:
			player.drowsiness.add(DARK_DROWSINESS * delta)
		3:
			_phase3_tick(delta)


# --- Phase 1: The Lanterns Burn ------------------------------------------------

func _phase1_tick(delta: float) -> void:
	_face_player(delta)
	_drift_timer -= delta
	if _drift_timer <= 0.0:
		_drift_timer = DRIFT_INTERVAL * (1.5 if _vulnerable else 1.0)
		var spot := _random_spot(5.0, 8.5, 4.0)
		lamplighter.glide_to(spot, 2.2 if not _vulnerable else 3.5, false)
	_tick_wisps(delta, VULNERABLE_WISP_INTERVAL if _vulnerable else WISP_INTERVAL)
	if _vulnerable:
		return  # no more Drowsers once his lanterns are out
	_summon_timer -= delta
	# The summon animation starts early so his hands hit the ground as the
	# Drowser appears (the Drowser still comes at the same moment as before).
	if not _summon_wound and _summon_timer <= SUMMON_LEAD and _drowser_count() < MAX_DROWSERS:
		_summon_wound = true
		lamplighter.summon_gesture(maxf(_summon_timer, 0.05))
	if _summon_timer <= 0.0:
		_summon_timer = SUMMON_INTERVAL
		_summon_wound = false
		_summon_drowser()


## Count down to the next ember wisp. The throw animation starts THROW_LEAD
## seconds early, so the wisp leaves his hand as he flings it (the wisp still
## comes at the same moment as before).
func _tick_wisps(delta: float, interval: float) -> void:
	_wisp_timer -= delta
	if not _throw_wound and _wisp_timer <= THROW_LEAD and _wisp_count() < MAX_WISPS:
		_throw_wound = true
		lamplighter.throw_ember(maxf(_wisp_timer, 0.05))
	if _wisp_timer <= 0.0:
		_wisp_timer = interval
		_throw_wound = false
		_throw_wisp()


func _wisp_count() -> int:
	return summons_root.get_children().filter(func(n): return n.has_method("burn_out")).size()


func _drowser_count() -> int:
	return summons_root.get_children().filter(func(n): return n.is_in_group("enemy")).size()


func _on_lantern_snuffed() -> void:
	if phase != 1 or not _active:
		return
	_update_phase1_objective()
	if lit_lantern_count() == 0:
		lamplighter.break_shield()
		_set_vulnerable(true)
		clear_summons()
		DialogueManager.start("ch1_boss_vulnerable", false)


func _set_vulnerable(on: bool) -> void:
	_vulnerable = on
	lamplighter.set_shielded(not on)
	lamplighter.set_flicker(on)
	if on:
		_update_phase1_objective()
		_wisp_timer = VULNERABLE_WISP_INTERVAL
		_throw_wound = false
		# The cue: he reels back clutching his flickering head, then fights on.
		_reel(_run_id)


func _reel(id: int) -> void:
	await lamplighter.reel_back(0.8)
	if id == _run_id:
		lamplighter.rest_pose(0.5)


func _update_phase1_objective() -> void:
	lamplighter.set_shield_cracks(4 - lit_lantern_count())
	if not _vulnerable:
		GameState.set_objective("Put out his lanterns (%d/4): hold E on each" % (4 - lit_lantern_count()))
	else:
		GameState.set_objective("His light is failing: Pulse him! (%d/%d)" % [hits, HITS_PER_PHASE])


func _throw_wisp() -> void:
	if _wisp_count() >= MAX_WISPS:
		return
	AudioManager.play_sound_at("ember_throw", lamplighter.head.global_position, 2.0)
	var wisp := WISP_SCENE.instantiate()
	# summons_root sits at the origin, so its local position is the world position.
	wisp.position = lamplighter.head.global_position - lamplighter.global_basis.z * 0.8
	summons_root.add_child(wisp)


func _summon_drowser() -> void:
	if _drowser_count() >= MAX_DROWSERS:
		return
	var spot := _random_spot(7.0, 10.0, 6.0)
	# Not inside a lantern's light (they couldn't move out of it).
	for attempt in 8:
		if not LightZone.is_lit(get_tree(), spot):
			break
		spot = _random_spot(7.0, 10.0, 6.0)
	var drowser := DROWSER_SCENE.instantiate()
	drowser.position = spot
	# Summoned Drowsers come straight for Ren, anywhere in the arena.
	drowser.notice_range = 30.0
	drowser.leash_range = 40.0
	summons_root.add_child(drowser)
	AudioManager.play_sound_at("yawn", spot + Vector3.UP)


# --- Phase 2: Total Darkness ----------------------------------------------------

func _phase2_loop(id: int) -> void:
	while _active and phase == 2 and id == _run_id:
		# Vanish, and reappear a few steps from Ren, facing them.
		_state = "teleport"
		await lamplighter.vanish(0.35)
		if id != _run_id:
			return
		lamplighter.global_position = _spot_near_player(TELEPORT_DISTANCE)
		lamplighter.rotation.y = _yaw_toward(player.global_position)
		await lamplighter.appear(0.35)
		if id != _run_id:
			return

		# Wind-up: 1 s whoosh from where he stands + a glowing arc on the floor.
		_state = "windup"
		lamplighter.threatening = true
		AudioManager.play_sound_at("swing", lamplighter.global_position + Vector3.UP * 2.0, 4.0)
		await lamplighter.show_swing_arc(SWING_RADIUS, SWING_HALF_ANGLE, WINDUP_SECONDS)
		if id != _run_id:
			return

		# The swing. Whoever is still inside the arc halfway through gets hit.
		_state = "swing"
		var facing: Vector3 = -lamplighter.global_basis.z
		lamplighter.swing(SWING_HALF_ANGLE, SWING_SECONDS)
		await Cutscene.wait(self, SWING_SECONDS * 0.4)
		if id != _run_id:
			return
		if _in_swing_arc(facing):
			player.drowsiness.add(SWING_DROWSINESS)
			var away: Vector3 = player.global_position - lamplighter.global_position
			away.y = 0.0
			player.apply_knockback(away.normalized() * 7.0 + Vector3.UP * 3.0)
			AudioManager.play_sound("hurt")
		await Cutscene.wait(self, SWING_SECONDS * 0.6)
		if id != _run_id:
			return

		# Out of breath: the window to hit him.
		_state = "pant"
		lamplighter.threatening = false
		lamplighter.set_panting(true)
		_tip_once("ch1_boss_phase2_tip")
		var waited := 0.0
		while waited < PANT_SECONDS and _state == "pant":
			await get_tree().physics_frame
			if id != _run_id:
				lamplighter.set_panting(false)
				return
			if not player.is_movement_locked():
				waited += get_physics_process_delta_time()
		lamplighter.set_panting(false)
		if _state == "hit":
			if hits >= HITS_PER_PHASE * 2:
				_win(2)
				return
			await Cutscene.wait(self, 0.9)


func _in_swing_arc(facing: Vector3) -> bool:
	var to_player: Vector3 = player.global_position - lamplighter.global_position
	to_player.y = 0.0
	facing.y = 0.0
	if to_player.length() > SWING_RADIUS + 0.3:
		return false
	if to_player.length() < 0.8:
		return true
	return rad_to_deg(facing.angle_to(to_player)) <= SWING_HALF_ANGLE


# --- Phase 3: Last Light ------------------------------------------------------

func _phase3_tick(delta: float) -> void:
	match _state:
		"tending":
			dusk_progress += delta / LIGHT_SECONDS
			dusk_lantern.set_progress(dusk_progress)
			_update_bar()
			if dusk_progress >= 1.0:
				_on_dusk_lantern_lit()
				return
		"frozen":
			_frozen_left -= delta
			if _frozen_left <= 0.0:
				lamplighter.set_frozen_look(false)
				_return_to_lantern(_run_id)
	if _state != "frozen":
		_tick_wisps(delta, PHASE3_WISP_INTERVAL)


func _tend_spot() -> Vector3:
	return dusk_lantern.global_position + TEND_OFFSET


## Glide back to the lantern, then tend it.
func _return_to_lantern(id: int) -> void:
	_state = "returning"
	lamplighter.raise_arm(false, 0.3)
	var target := _tend_spot()
	var seconds := maxf(lamplighter.global_position.distance_to(target) / RETURN_SPEED, 0.3)
	var arrived: bool = await lamplighter.glide_to(target, seconds)
	if id != _run_id or _state != "returning" or not arrived:
		return
	lamplighter.face(dusk_lantern.global_position, 0.3)
	lamplighter.raise_arm(true)
	_state = "tending"


## He guards the lantern when he's standing at it and isn't frozen.
func _is_guarding() -> bool:
	if _state == "frozen" or _state == "stagger":
		return false
	return lamplighter.global_position.distance_to(_tend_spot()) < GUARD_DISTANCE


func _on_dusk_lantern_pulsed() -> void:
	if phase != 3 or not _active:
		return
	if _is_guarding():
		AudioManager.play_sound_at("clink", dusk_lantern.global_position + Vector3.UP, 2.0)
		_tip_once("ch1_boss_phase3_tip")
		return
	base_cracks += 1
	dusk_lantern.set_fracture(float(base_cracks) / BASE_HITS_NEEDED)
	AudioManager.play_sound_at("base_crack", dusk_lantern.global_position + Vector3.UP, 6.0)
	if base_cracks >= BASE_HITS_NEEDED:
		_win(3)


func _on_dusk_lantern_lit() -> void:
	# Evening forever: Ren sinks deeper. (The respawn restarts the lighting.)
	_state = ""
	GameState.show_message("The Dusk Lantern blazes. The evening closes in...")
	player.fall_asleep()


# --- Being hit ------------------------------------------------------------------

func _on_lamplighter_pulsed(impulse: Vector3) -> void:
	if not _active:
		return
	var push := Vector3(impulse.x, 0.0, impulse.z).normalized()
	match phase:
		1:
			if not _vulnerable:
				AudioManager.play_sound_at("clink", lamplighter.global_position + Vector3.UP * 2.0, 2.0)
				_tip_once("ch1_boss_shielded")
				return
			_land_hit(push * 2.5)
			if hits >= HITS_PER_PHASE:
				_win(1)
			else:
				_update_phase1_objective()
		2:
			if _state != "pant":
				AudioManager.play_sound_at("clink", lamplighter.global_position + Vector3.UP * 2.0, 2.0)
				return
			_state = "hit"
			_land_hit(push * 2.5)
		3:
			# Knocked away from the lantern. He staggers, then walks back.
			_frozen_left = 0.0
			lamplighter.set_frozen_look(false)
			lamplighter.raise_arm(false, 0.2)
			_state = "stagger"
			AudioManager.play_sound_at("boss_hit", lamplighter.global_position + Vector3.UP * 2.0, 4.0)
			lamplighter.show_hit()
			_stagger_then_return(_clamped_offset(push * KNOCKBACK_DISTANCE), _run_id)


func _land_hit(offset: Vector3) -> void:
	hits += 1
	# A crack level per 25% of his health lost (10 hits = 100%).
	lamplighter.set_crack_level(maxi(lamplighter._crack_level, hits * 4 / (HITS_PER_PHASE * 2)))
	lamplighter.show_hit()
	lamplighter.stagger(_clamped_offset(offset), 0.5)
	AudioManager.play_sound_at("boss_hit", lamplighter.global_position + Vector3.UP * 2.0, 4.0)
	_update_bar()


func _stagger_then_return(offset: Vector3, id: int) -> void:
	await lamplighter.stagger(offset, 0.6)
	await Cutscene.wait(self, 1.0)
	if id != _run_id or _state != "stagger":
		return
	_return_to_lantern(id)


func _on_lamplighter_frozen(seconds: float) -> void:
	if phase != 3 or not _active:
		return
	lamplighter.stop_moving()
	lamplighter.set_frozen_look(true)
	_frozen_left = seconds
	_state = "frozen"


# --- Falling asleep during the fight -------------------------------------------

func _on_player_fell_asleep() -> void:
	if not _active:
		return
	_run_id += 1
	clear_summons()
	lamplighter.stop_moving()
	lamplighter.swing_arc.visible = false


## Back at the checkpoint: pick the phase up again.
func _on_player_respawned() -> void:
	if not _active:
		return
	lamplighter.set_frozen_look(false)
	lamplighter.set_panting(false)
	if phase == 1:
		lamplighter.global_position = Vector3(0, 0, -7)
	start_phase(phase)


# --- Helpers --------------------------------------------------------------------

func _update_bar() -> void:
	var hud = player.hud
	if phase == 3:
		hud.show_boss_bar("The Dusk Lantern is lighting", dusk_progress, Color(0.8, 0.4, 0.75))
	else:
		hud.show_boss_bar("The Lamplighter", 1.0 - float(hits) / (HITS_PER_PHASE * 2))


func _tip_once(conversation: String) -> void:
	if _tips_given.has(conversation):
		return
	_tips_given[conversation] = true
	DialogueManager.start(conversation, false)


## Phase 1 facing: while he walks to a new spot he faces where he's going;
## when he stops, or throws or summons, he turns back to Ren. Always a
## smooth turn (lamplighter.turn_toward), never a snap.
func _face_player(delta: float) -> void:
	var yaw := _yaw_toward(player.global_position)
	var heading: Vector3 = lamplighter.heading()
	if heading != Vector3.ZERO and not lamplighter.is_attacking():
		yaw = atan2(-heading.x, -heading.z)
	lamplighter.turn_toward(yaw, delta)


func _yaw_toward(point: Vector3) -> float:
	var to_point := point - lamplighter.global_position
	return atan2(-to_point.x, -to_point.z)


## A random point on the arena floor between min_radius and max_radius from the
## middle, at least `away_from_player` meters from Ren.
func _random_spot(min_radius: float, max_radius: float, away_from_player: float) -> Vector3:
	var spot := Vector3.ZERO
	for attempt in 12:
		var angle := randf() * TAU
		var radius := randf_range(min_radius, max_radius)
		spot = Vector3(sin(angle) * radius, 0.0, cos(angle) * radius)
		if spot.distance_to(Vector3(player.global_position.x, 0.0, player.global_position.z)) >= away_from_player:
			break
	return spot


## A spot `distance` meters from Ren, inside the arena and not inside the Dusk
## Lantern's base.
func _spot_near_player(distance: float) -> Vector3:
	var flat_player := Vector3(player.global_position.x, 0.0, player.global_position.z)
	var spot := flat_player
	for attempt in 12:
		var angle := randf() * TAU
		spot = flat_player + Vector3(sin(angle), 0.0, cos(angle)) * distance
		if spot.length() < ARENA_RADIUS and spot.distance_to(dusk_lantern.global_position * Vector3(1, 0, 1)) > 2.5:
			return spot
	return spot.limit_length(ARENA_RADIUS)


## Shorten a knockback so it never pushes him out of the arena.
func _clamped_offset(offset: Vector3) -> Vector3:
	var target := lamplighter.global_position + offset
	target.y = lamplighter.global_position.y
	var flat := Vector3(target.x, 0.0, target.z).limit_length(ARENA_RADIUS)
	return Vector3(flat.x, target.y, flat.z) - lamplighter.global_position
