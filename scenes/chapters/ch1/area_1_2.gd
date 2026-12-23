extends Node3D
## Area 1-2: The Lantern Streets. Introduces Drowsers, Drowsiness, Pulse and
## Bend-freeze, and the light puzzle.
##
## Story flow:
##   1. Lantern Street: floating lanterns light the way; Drowsers lurk in the dark
##      alcoves between them. Mote explains Drowsers, Pulse and freezing. The
##      mailbox's shadow points toward the lantern until noticed.
##   2. The plaza: far off on a rooftop, the Lamplighter is lighting lanterns.
##      Walking closer triggers the cutscene where he blows them all out.
##   3. The dark alley: only the lantern posts in the side nooks still burn.
##      Bend them into the middle of the alley to make a safe path of light.
##   4. Exit at the end of the alley (-> 1-3).
## Optional: Memory Fragment #2 (guarded by a Drowser in a dark nook) and the
## graffiti "Morning comes at six, if you let it." (the hint for 1-3's puzzle).

@onready var player: CharacterBody3D = $Player
@onready var lamplighter: Node3D = $Lamplighter
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun
@onready var navigation: NavigationRegion3D = $NavigationRegion3D
@onready var street_lanterns: Array[Node] = $StreetLanterns.get_children()
@onready var rooftop_lanterns: Array[Node] = $RooftopLanterns.get_children()
@onready var alley_posts: Array[Node] = $AlleyPosts.get_children()
@onready var post_hint: HintMarker = $Hints/Post
@onready var exit_hint: HintMarker = $Hints/Exit
@onready var sign_fireflies: Node3D = $SignFireflies
@onready var suspense: AudioStreamPlayer = $Suspense

var _sighted := false


func _ready() -> void:
	# The night gets even darker after the sighting. The environment is a shared
	# file, so work on a private copy (otherwise 1-1 would go dark too).
	world_environment.environment = world_environment.environment.duplicate(true)
	_bake_navigation()
	GameState.set_objective("Follow the lanterns toward the clock tower")
	# Drowsers are right there, so Mote explains them without stopping the player.
	$Triggers/DrowserIntro.triggered.connect(func(_p): DialogueManager.start("ch1_drowser_intro", false))
	$ScrambleSign/DreamError.noticed.connect(_release_sign_fireflies)
	$Triggers/LensHint.triggered.connect(func(_p):
		if not $WrongShadow/DreamError.is_noticed:
			DialogueManager.start("ch1_lens_only_hint", false))
	for post in alley_posts:
		post.bend.bent.connect(_update_post_hint)
	if GameState.has_flag("1-2:sighting"):
		# Continued from after the sighting: the lights are already out, and the posts
		# Ren has passed still light the way (the alley checkpoint relies on it).
		for post in alley_posts:
			if post.global_position.z > GameState.checkpoint_position.z:
				post.bend.start_bent()
		_skip_sighting()
		return
	$Triggers/Sighting.triggered.connect(_on_sighting_triggered)
	await Cutscene.wait(self, 1.0)
	if not GameState.resuming:
		DialogueManager.start("ch1_streets_enter", false)
	_light_rooftops()


## Drowsers find their way with a navigation mesh built from the level's boxes
## when the area loads (see nav_baker.gd).
func _bake_navigation() -> void:
	NavBaker.bake(navigation)


# --- The Lamplighter ---------------------------------------------------------

## Before the sighting, the Lamplighter walks along the rooftops lighting
## lanterns, leaping across the street to the far roofs.
func _light_rooftops() -> void:
	for lantern in rooftop_lanterns:
		if _sighted:
			return
		var spot: Vector3 = lantern.global_position + Vector3(0, 0, 1.2)
		if lamplighter.global_position.distance_to(spot) > 6.0:
			await lamplighter.leap_to(spot, 1.4)
		else:
			await lamplighter.glide_to(spot, 2.5)
		if _sighted:
			return
		await lamplighter.reach(1.0)
		lantern.set_lit(true, 0.5)
		await Cutscene.wait(self, 0.8)


func _on_sighting_triggered(_player: Node3D) -> void:
	if not GameState.debug_skip_cutscenes:
		# Not while a Drowser is chasing or the player is mid-jump.
		await Cutscene.wait_until_safe(player)
	_sighted = true
	if GameState.debug_skip_cutscenes:
		_skip_sighting()
		return

	Cutscene.begin(player)
	# Builds until he blows, then holds in case his turn toward Ren takes longer.
	suspense.play()
	await Cutscene.look_at(player, lamplighter.head_light.global_position, 1.6)
	await Cutscene.wait(self, 0.8)
	await lamplighter.face(player.global_position, 0.8)
	await Cutscene.wait(self, 0.4)
	# He points at Ren, spreads his arms over the lit town, then lifts a hand to
	# his lantern head... and the lights go out, from his rooftop toward Ren.
	await lamplighter.point_at_player()
	await lamplighter.spread_arms()
	lamplighter.cup_to_head()
	await lamplighter.reach(1.0)
	# The gust carries one puff per lantern and drops as the last one dies (2.2 s).
	AudioManager.play_sound("lights_out")
	var fade := create_tween()
	fade.tween_property(suspense, "volume_db", -40.0, 0.6)
	fade.tween_callback(suspense.stop)
	await _go_dark(2.2)
	lamplighter.rest_pose(0.4)
	await Cutscene.wait(self, 0.4)
	await lamplighter.vanish(0.8)
	await Cutscene.wait(self, 0.8)
	await Cutscene.say("ch1_lamplighter_sighting")
	await Cutscene.look_at(player, alley_posts[0].global_position + Vector3.UP, 1.2)
	await Cutscene.say("ch1_lantern_posts")
	await Cutscene.look_level(player, 0.6)
	Cutscene.end(player)
	_after_sighting()


## Straight to how things are once the Lamplighter has gone.
func _skip_sighting() -> void:
	_go_dark(0.0)
	lamplighter.visible = false
	_after_sighting()


## Blow out every floating lantern (nearest the Lamplighter first), darken the
## houses' windows, the sky and the sun, and let the mist roll in over the plaza and alley. Awaitable; seconds = 0 does it instantly.
func _go_dark(seconds: float) -> void:
	# With the lights out, mist rolls into the plaza and the dark alley.
	$AlleyMist.roll_in()
	var lanterns := street_lanterns.duplicate()
	lanterns.append_array(rooftop_lanterns)
	var origin := lamplighter.global_position
	lanterns.sort_custom(func(a, b): return a.global_position.distance_to(origin) < b.global_position.distance_to(origin))
	var step := seconds / maxf(lanterns.size(), 1)
	for house in $NavigationRegion3D/Houses.get_children():
		house.windows_lit = false
	var environment := world_environment.environment
	var sky := environment.sky.sky_material as ProceduralSkyMaterial
	var tween := create_tween().set_parallel()
	var duration := maxf(seconds, 0.001)
	tween.tween_property(environment, "ambient_light_energy", 0.01, duration)
	tween.tween_property(environment, "fog_light_color", Color(0.005, 0.005, 0.01), duration)
	tween.tween_property(sun, "light_energy", 0.0, duration)
	tween.tween_property(sky, "sky_cover_modulate:a", 0.0, duration)
	tween.tween_property(sky, "sky_top_color", Color(0.002, 0.002, 0.006), duration)
	tween.tween_property(sky, "sky_horizon_color", Color(0.01, 0.008, 0.02), duration)
	tween.tween_property(sky, "ground_horizon_color", Color(0.006, 0.005, 0.01), duration)
	# The roof uplights go out with everything else (beam fades, lens goes dark).
	for uplight in $BossUplights.get_children():
		tween.tween_property(uplight.get_node("Light"), "light_energy", 0.0, duration)
		uplight.get_node("Head/Lens").visible = false
	for lantern in lanterns:
		lantern.set_lit(false, 0.25)
		if step > 0.0:
			await Cutscene.wait(self, step)
	if tween.is_running():
		await tween.finished


func _after_sighting() -> void:
	GameState.set_flag("1-2:sighting")
	SaveManager.save_game()
	GameState.set_objective("Cross the dark alley: move the lantern posts (hold E)")
	_update_post_hint()


## Point Mote's arrow at the first lantern post that's still in its nook.
func _update_post_hint() -> void:
	for post in alley_posts:
		if not post.bend.used:
			post_hint.global_position = post.global_position + Vector3.UP * 2.0
			post_hint.active = true
			return
	post_hint.active = false
	exit_hint.active = true
	GameState.set_objective("Head for the clock tower")


## The sign is fixed, so its fireflies drift off down Lantern Street.
func _release_sign_fireflies() -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(sign_fireflies, "extents", Vector3(6, 2.5, 14), 6.0)
	tween.tween_property(sign_fireflies, "position", Vector3(0, 3.5, -28), 6.0)
