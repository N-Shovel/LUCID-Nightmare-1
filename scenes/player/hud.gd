extends CanvasLayer
## The in-game HUD: Lucidity / Drowsiness / Air / Dawnbreak / Echo Call bars, crosshair, action
## prompt, objective, messages, fragment pickups, the boss bar, the Anchor banner,
## screen effects, the fade for falling asleep, and letterbox bars during cutscenes.
## Lives inside the player scene and reads the player's meters directly.

## Drowsiness below this ratio has no visual effect yet.
const DROWSY_EFFECT_START := 0.3
const MESSAGE_SECONDS := 2.5
const FRAGMENT_SECONDS := 6.0
const ANCHOR_SECONDS := 7.0
## Height of each black cutscene bar (the HUD is laid out for 1920x1080).
const LETTERBOX_HEIGHT := 110.0

@export var player: CharacterBody3D

@onready var drowsy_effect: ColorRect = %DrowsyEffect
@onready var underwater_tint: ColorRect = %UnderwaterTint
@onready var ripple: ColorRect = %Ripple
@onready var crosshair: Control = %Crosshair
@onready var prompt_label: Label = %PromptLabel
@onready var lucidity_bar: ProgressBar = %LucidityBar
@onready var drowsiness_bar: ProgressBar = %DrowsinessBar
@onready var air_row: Control = %AirRow
@onready var air_bar: ProgressBar = %AirBar
@onready var message_label: Label = %MessageLabel
@onready var fragment_panel: Control = %FragmentPanel
@onready var fragment_title: Label = %FragmentTitle
@onready var fragment_text: Label = %FragmentText
@onready var fade: ColorRect = %Fade
@onready var fade_label: Label = %FadeLabel
@onready var objective_label: Label = %ObjectiveLabel
@onready var lens_frame: ColorRect = %LensFrame
@onready var letterbox_top: ColorRect = %LetterboxTop
@onready var letterbox_bottom: ColorRect = %LetterboxBottom
@onready var dawnbreak_row: Control = %DawnbreakRow
@onready var dawnbreak_bar: ProgressBar = %DawnbreakBar
@onready var dawn_flash: ColorRect = %DawnFlash
@onready var echo_call_row: Control = %EchoCallRow
@onready var echo_call_bar: ProgressBar = %EchoCallBar
@onready var boss_bar: Control = %BossBar
@onready var boss_name: Label = %BossName
@onready var boss_progress: ProgressBar = %BossProgress
@onready var anchor_banner: Control = %AnchorBanner
## Everything that's hidden while a cutscene plays.
@onready var _gameplay_nodes: Array[CanvasItem] = [%Bars, %Crosshair, %PromptLabel, %ObjectiveLabel, %HintArrow, %EnemyWarnings, %BossBar]

## The line on the Drowsiness bar showing how low it can drain (the penalty for
## falling asleep deeper; see GameState.drowsiness_floor). Built in _ready().
var drowsiness_floor_marker: ColorRect

var _target: Dictionary = {}
var _message_tween: Tween
var _fragment_tween: Tween
var _cutscene_tween: Tween
var _fade_tween: Tween

## Quest tracker (top left): the main quest (objective_label, moved in here) and the
## side goals of this area. Built in _build_tracker().
var _tracker: PanelContainer
var _side_header: Label
var _side_box: VBoxContainer
var _side_shown := []


func _ready() -> void:
	# Children are ready before their parent, so wait for the player to finish
	# setting up (its @onready meter variables) before reading them.
	if not player.is_node_ready():
		await player.ready
	_connect_meter(player.lucidity, lucidity_bar)
	_connect_meter(player.drowsiness, drowsiness_bar)
	_connect_meter(player.air, air_bar)
	player.lucidity.changed.connect(func(_v, _m): _refresh_prompt())

	player.aim.target_changed.connect(_on_target_changed)
	player.aim.notice_progress.connect(func(r): crosshair.notice_ratio = r)
	player.aim.bend_progress.connect(func(r): crosshair.bend_ratio = r)
	player.aim.noticed.connect(func(_e): _play_ripple())
	player.pulse.pulsed.connect(crosshair.flash_pulse)
	player.fell_asleep.connect(_on_fell_asleep)
	player.respawned.connect(_on_respawned)
	GameState.message.connect(show_message)
	GameState.fragment_collected.connect(_on_fragment_collected)
	GameState.objective_changed.connect(_on_objective_changed)
	player.cutscene_changed.connect(_on_cutscene_changed)
	_build_floor_marker()
	GameState.drowsiness_floor_changed.connect(_on_drowsiness_floor_changed)
	_on_drowsiness_floor_changed(GameState.drowsiness_floor)
	player.dawnbreak.used.connect(_on_dawnbreak_used)
	# Echo Call: the same screen ripple as noticing a dream error (sound made visible).
	player.echo_call.used.connect(_play_ripple)
	GameState.anchor_collected.connect(_on_anchor_collected)
	anchor_banner.modulate.a = 0.0

	ripple.visible = false
	message_label.modulate.a = 0.0
	fragment_panel.modulate.a = 0.0
	fade.color.a = 0.0
	fade_label.modulate.a = 0.0
	letterbox_top.offset_bottom = 0.0
	letterbox_bottom.offset_top = 0.0
	_build_tracker()
	_on_objective_changed(GameState.objective)
	_refresh_prompt()


func _connect_meter(meter: Meter, bar: ProgressBar) -> void:
	bar.max_value = meter.max_value
	bar.value = meter.value
	meter.changed.connect(func(value, max_value):
		bar.max_value = max_value
		bar.value = value)


func _process(_delta: float) -> void:
	# Drowsiness: no effect until 30%, then blur/vignette ramp up to full.
	var drowsy := inverse_lerp(DROWSY_EFFECT_START, 1.0, player.drowsiness.ratio())
	drowsy = clampf(drowsy, 0.0, 1.0)
	drowsy_effect.visible = drowsy > 0.0
	drowsy_effect.material.set_shader_parameter("strength", drowsy)

	# Dream Lens frame fades in with the lens.
	lens_frame.visible = player.lens.amount > 0.0
	lens_frame.material.set_shader_parameter("amount", player.lens.amount)

	underwater_tint.visible = player.head_underwater
	air_row.visible = player.head_underwater or not player.air.is_full()
	dawnbreak_row.visible = GameState.has_ability("dawnbreak")
	dawnbreak_bar.value = player.dawnbreak.readiness()
	echo_call_row.visible = GameState.has_ability("echo_call")
	echo_call_bar.value = player.echo_call.readiness()


# --- Drowsiness floor marker ---------------------------------------------------

func _build_floor_marker() -> void:
	drowsiness_floor_marker = ColorRect.new()
	drowsiness_floor_marker.name = "FloorMarker"
	drowsiness_floor_marker.color = Color(1.0, 0.92, 0.8, 0.95)
	drowsiness_floor_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Anchored to the bar: left/right anchors are set to the floor ratio below, and
	# the offsets make it a 3-pixel line a little taller than the bar.
	drowsiness_floor_marker.anchor_top = 0.0
	drowsiness_floor_marker.anchor_bottom = 1.0
	drowsiness_floor_marker.offset_left = -1.5
	drowsiness_floor_marker.offset_right = 1.5
	drowsiness_floor_marker.offset_top = -4.0
	drowsiness_floor_marker.offset_bottom = 4.0
	drowsiness_bar.add_child(drowsiness_floor_marker)


func _on_drowsiness_floor_changed(value: float) -> void:
	var ratio: float = value / player.drowsiness.max_value
	drowsiness_floor_marker.anchor_left = ratio
	drowsiness_floor_marker.anchor_right = ratio
	drowsiness_floor_marker.visible = value > 0.0


# --- Prompt -----------------------------------------------------------------

func _on_target_changed(target: Dictionary) -> void:
	_target = target
	crosshair.active = not target.is_empty()
	_refresh_prompt()


func _refresh_prompt() -> void:
	var parts: PackedStringArray = []
	var interactable: Interactable = _target.get("interactable")
	var bendable: Bendable = _target.get("bendable")
	if interactable:
		parts.append("[E] " + interactable.prompt)
	if bendable:
		var cost := bendable.cost_for(player.lucidity.value)
		var text := "[Hold E] %s (%d)" % [bendable.prompt, int(cost)]
		if player.lucidity.value < cost:
			text += " - not enough Lucidity"
		parts.append(text)
	prompt_label.text = "     ".join(parts)


# --- Effects ----------------------------------------------------------------

func _play_ripple() -> void:
	ripple.visible = true
	var tween := create_tween()
	tween.tween_method(func(p): ripple.material.set_shader_parameter("progress", p), 0.0, 1.0, 0.9)
	tween.tween_callback(func(): ripple.visible = false)


func show_message(text: String) -> void:
	message_label.text = text
	if _message_tween:
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_property(message_label, "modulate:a", 1.0, 0.15)
	_message_tween.tween_interval(MESSAGE_SECONDS)
	_message_tween.tween_property(message_label, "modulate:a", 0.0, 0.5)


func _on_fragment_collected(fragment_id: int) -> void:
	var fragment := GameState.get_fragment(fragment_id)
	fragment_title.text = "Memory Fragment #%d: %s" % [fragment_id, fragment.get("title", "?")]
	fragment_text.text = "\"%s\"" % fragment.get("text", "")
	if _fragment_tween:
		_fragment_tween.kill()
	_fragment_tween = create_tween()
	_fragment_tween.tween_property(fragment_panel, "modulate:a", 1.0, 0.4)
	_fragment_tween.tween_interval(FRAGMENT_SECONDS)
	_fragment_tween.tween_property(fragment_panel, "modulate:a", 0.0, 0.8)


func _on_objective_changed(text: String) -> void:
	objective_label.text = text
	objective_label.visible = not text.is_empty()
	_refresh_tracker()


# --- Quest tracker ------------------------------------------------------------

## Ink colours on the tracker's paper note (see lucid_theme.tres).
const INK := Color(0.18, 0.11, 0.07)
const INK_RED := Color(0.55, 0.16, 0.1)
const INK_GREEN := Color(0.2, 0.42, 0.16)


func _build_tracker() -> void:
	_tracker = PanelContainer.new()
	_tracker.position = Vector2(28, 24)
	_tracker.custom_minimum_size = Vector2(470, 0)
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker.theme_type_variation = &"NotePanel"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_tracker.add_child(column)
	column.add_child(_tracker_header("MAIN QUEST"))
	# The old objective label becomes the main quest line.
	objective_label.reparent(column, false)
	objective_label.custom_minimum_size = Vector2(440, 0)
	objective_label.add_theme_font_size_override("font_size", 26)
	objective_label.theme_type_variation = &"InkLabel"
	# Its LabelSettings (light text, dark outline) suit the open world, not paper.
	objective_label.label_settings = null
	objective_label.remove_theme_color_override("font_color")
	_side_header = _tracker_header("SIDE QUESTS")
	column.add_child(_side_header)
	_side_box = VBoxContainer.new()
	_side_box.add_theme_constant_override("separation", 4)
	column.add_child(_side_box)
	add_child(_tracker)
	_gameplay_nodes.erase(objective_label)
	_gameplay_nodes.append(_tracker)
	GameState.side_quests_changed.connect(_refresh_tracker)
	GameState.fragment_collected.connect(func(_id): _refresh_tracker())
	# shortcut: polls anomalies twice a second instead of wiring every DreamError; fine for a few dozen.
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.autostart = true
	timer.timeout.connect(_refresh_tracker)
	add_child(timer)


func _tracker_header(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.theme_type_variation = &"InkHeader"
	return label


## Side goals for this area: [text, progress ("2 / 5" or ""), done].
func _side_quests() -> Array:
	var lines := []
	var errors := get_tree().get_nodes_in_group("dream_error")
	if not errors.is_empty():
		var found := errors.filter(func(e): return e.is_noticed).size()
		lines.append(["Dream anomalies", "%d / %d" % [found, errors.size()], found == errors.size()])
	var total := 0
	var got := 0
	for id in GameState.fragments:
		if GameState.fragments[id].get("area", "") == GameState.current_area:
			total += 1
			got += 1 if id in GameState.fragments_collected else 0
	if total > 0:
		lines.append(["Missing memories", "%d / %d" % [got, total], got == total])
	for id in GameState.side_quests:
		var quest: Dictionary = GameState.side_quests[id]
		lines.append([quest["text"], "", quest["done"]])
	return lines


func _refresh_tracker() -> void:
	# GameState signals can arrive while this HUD's level is being swapped out.
	if _tracker == null or not is_inside_tree():
		return
	var lines := _side_quests()
	_side_header.visible = not lines.is_empty()
	_tracker.visible = objective_label.visible or not lines.is_empty()
	if lines == _side_shown:
		return
	_side_shown = lines
	for child in _side_box.get_children():
		child.queue_free()
	for line in lines:
		var row := HBoxContainer.new()
		var mark := Label.new()
		# Browsers have no system fonts to borrow: only use symbols the shipped fonts have.
		mark.text = "●" if line[2] else "○"
		mark.theme_type_variation = &"InkLabel"
		mark.add_theme_color_override("font_color", INK_GREEN if line[2] else INK_RED)
		mark.add_theme_font_size_override("font_size", 18)
		var text := Label.new()
		text.text = line[0]
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_font_size_override("font_size", 21)
		var count := Label.new()
		count.text = "Done" if line[2] and line[1].is_empty() else line[1]
		count.add_theme_font_size_override("font_size", 21)
		for label in [text, count]:
			label.theme_type_variation = &"InkLabel"
			label.add_theme_color_override("font_color", Color(INK_GREEN, 0.8) if line[2] else INK)
		row.add_child(mark)
		row.add_child(text)
		row.add_child(count)
		_side_box.add_child(row)


# --- Boss bar and Anchor banner -------------------------------------------------

## Show the bar at the top with a title ("The Lamplighter", "Dusk Lantern").
## Area scripts call these; set_boss_bar() takes 0..1.
func show_boss_bar(title: String, ratio: float = 1.0, color: Color = Color(1, 0.55, 0.2)) -> void:
	boss_name.text = title
	# The fill is a watercolour wash on paper: a slightly deeper tint reads better.
	(boss_progress.get_theme_stylebox("fill") as StyleBoxTexture).modulate_color = color.darkened(0.2)
	boss_progress.value = ratio
	boss_bar.visible = true


func set_boss_bar(ratio: float) -> void:
	boss_progress.value = clampf(ratio, 0.0, 1.0)


func hide_boss_bar() -> void:
	boss_bar.visible = false


func _on_anchor_collected(chapter: int) -> void:
	var anchor: Dictionary = GameState.ANCHORS.get(chapter, {})
	%AnchorTitle.text = ">> ANCHOR %d ACQUIRED: %s" % [chapter, anchor.get("name", "?")]
	%AnchorAbility.text = "New ability: %s" % anchor.get("ability", "?")
	%AnchorText.text = anchor.get("text", "")
	var tween := create_tween()
	tween.tween_property(anchor_banner, "modulate:a", 1.0, 0.6)
	tween.tween_interval(ANCHOR_SECONDS)
	tween.tween_property(anchor_banner, "modulate:a", 0.0, 1.0)


func _on_dawnbreak_used(full_power: bool) -> void:
	var tween := create_tween()
	tween.tween_property(dawn_flash, "color:a", 0.85 if full_power else 0.6, 0.06)
	tween.tween_property(dawn_flash, "color:a", 0.0, 0.6)


# --- Cutscenes and fades ------------------------------------------------------

## Bars slide in and the gameplay HUD fades out while a cutscene has control.
func _on_cutscene_changed(active: bool) -> void:
	if _cutscene_tween:
		_cutscene_tween.kill()
	_cutscene_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	var bar_height := LETTERBOX_HEIGHT if active else 0.0
	_cutscene_tween.tween_property(letterbox_top, "offset_bottom", bar_height, 0.6)
	_cutscene_tween.tween_property(letterbox_bottom, "offset_top", -bar_height, 0.6)
	for node in _gameplay_nodes:
		_cutscene_tween.tween_property(node, "modulate:a", 0.0 if active else 1.0, 0.4)


## Fade the screen to black (alpha 1) or back (alpha 0). Cutscenes can
## `await hud.fade_to(...).finished`. seconds = 0 changes it instantly.
func fade_to(alpha: float, seconds: float) -> Tween:
	if _fade_tween:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(fade, "color:a", alpha, maxf(seconds, 0.001))
	return _fade_tween


func _on_fell_asleep() -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(fade, "color:a", 1.0, 1.2)
	tween.tween_property(fade_label, "modulate:a", 1.0, 1.2).set_delay(0.3)


func _on_respawned() -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(fade, "color:a", 0.0, 1.0)
	tween.tween_property(fade_label, "modulate:a", 0.0, 0.5)
