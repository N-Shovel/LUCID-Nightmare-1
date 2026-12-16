extends Node3D
## Mote, the paper fox, floating in the lower-right of the view.
## The origami fox model is assets/characters/mote_fox.glb.
## - Bobs gently.
## - Fades out while you're aiming at something bendable or noticeable, and
##   hides completely while the Dream Lens is up.
## - Perches on the dialogue box and hops in time with its words.
##   The idle loop is built from the bones of mote_fox.glb.
## - Can be hidden, then appear() unfolds it (the Ch. 1 opening, where Ren meets Mote).
## - Goes soft in the water of Ch. 3 (set_soggy): the paper greys and sags, and
##   it bobs less, as if it's too heavy to float.
##
## Mote sits only 0.3 m in front of the camera (scaled down to look the same size).
## That's inside the player's collision capsule, so it can't poke into walls.

@export var aim: RayCast3D
## Mote hides while the Dream Lens is up.
@export var lens: DreamLens
## How see-through Mote gets while you aim at something (0 = invisible).
@export var faded_alpha := 0.15

## The grey-blue of wet paper (set_soggy blends toward it).
const SOGGY_COLOR := Color(0.55, 0.6, 0.66)

var _alpha := 1.0
var _target_alpha := 1.0
var _materials: Array[StandardMaterial3D] = []
## Each material's own color, so set_soggy() can blend away from it and back.
var _base_colors: Array[Color] = []
## 0 = crisp paper, 1 = soaked through (see set_soggy).
var soggy := 0.0
var _soggy_tween: Tween

var _dialogue_panel: Control
var _speaking := false
var _perch_blend := 0.0
var _hop_time := 0.0
var _hop_height := 0.0
var _hop_start := 0.0
var _hop_peak := 0.0

const HOP_SECONDS := 0.18
const IDLE_FRAMES := 64
const IDLE_FPS := 16.0
@onready var _base_position := position
@onready var _base_scale := scale
@onready var _base_yaw := rotation.y


func _ready() -> void:
	for child in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := mesh_instance.get_active_material(0)
		# The model's imported material is opaque: make it fade-able (its own
		# texture colors stay as they are).
		if material is StandardMaterial3D and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		# Each material plus its next_pass (the outline), so both fade together.
		while material is StandardMaterial3D:
			if not material in _materials:
				_materials.append(material)
				# The materials are shared by every copy of mote.tscn (and stay
				# loaded between areas), so remember the TRUE base color once.
				if not material.has_meta("base_color"):
					material.set_meta("base_color", material.albedo_color)
				_base_colors.append(material.get_meta("base_color"))
			material = material.next_pass
	if aim:
		aim.target_changed.connect(_on_aim_target_changed)
	DialogueManager.line_shown.connect(_on_line_shown)
	DialogueManager.word_spoken.connect(_on_word_spoken)
	DialogueManager.dialogue_finished.connect(func(_id): _speaking = false)
	_dialogue_panel = DialogueManager.find_child("Panel", true, false) as Control
	_setup_idle_animation()


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# A word launches one short arc. With no new clicks Mote lands and rests.
	_hop_time = move_toward(_hop_time, 0.0, delta)
	var remaining := _hop_time / HOP_SECONDS
	_hop_height = _hop_start * remaining + _hop_peak * 4.0 * remaining * (1.0 - remaining)
	var bob := sin(t * 2.0) * 0.006 * (1.0 - 0.7 * soggy)
	var home := _base_position + Vector3.UP * (bob - 0.02 * soggy)
	_perch_blend = move_toward(_perch_blend, 1.0 if _speaking else 0.0, delta / 0.24)
	var blend := smoothstep(0.0, 1.0, _perch_blend)
	position = home
	if blend > 0.0:
		var perch := _perch_position()
		# Lift the paws before moving over the edge of the paper.
		position.x = lerpf(home.x, perch.x, smoothstep(0.35, 1.0, _perch_blend))
		position.y = lerpf(home.y, perch.y, smoothstep(0.0, 0.7, _perch_blend))
	position.y += _hop_height
	rotation.x = _hop_height * 6.0
	rotation.z = sin(t * 1.3) * 0.06 * (1.0 - blend) * (1.0 - 0.5 * soggy) - 0.35 * soggy

	_alpha = move_toward(_alpha, _target_alpha, delta * 4.0)
	var shown := _alpha * (1.0 - lens.amount if lens else 1.0)
	for i in _materials.size():
		var color := _base_colors[i].lerp(SOGGY_COLOR, soggy * 0.65)
		color.a = shown
		_materials[i].albedo_color = color


## Hide Mote instantly (before the Ch. 1 opening introduces it).
func hide_instantly() -> void:
	visible = false


## Soak Mote's paper: 0 = crisp, 1 = soaked through. Ch. 3 raises it as Ren
## goes deeper (Mote is dissolving). `seconds` 0 = at once.
func set_soggy(amount: float, seconds: float = 0.0) -> void:
	if _soggy_tween:
		_soggy_tween.kill()
	amount = clampf(amount, 0.0, 1.0)
	if seconds <= 0.0:
		soggy = amount
		return
	_soggy_tween = create_tween()
	_soggy_tween.tween_property(self, "soggy", amount, seconds)


## The end of Ch. 3: Mote comes apart into paper scraps that drift down out of
## view (into Ren's pocket). Hidden afterwards; appear() brings it back.
func dissolve(seconds: float = 2.5) -> void:
	var home := _base_position
	set_soggy(1.0, seconds * 0.4)
	AudioManager.play_sound("paper")
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "_base_position", _base_position + Vector3(0.0, -0.25, 0.0), seconds)
	tween.tween_property(self, "scale", _base_scale * 0.1, seconds)
	tween.tween_property(self, "_target_alpha", 0.0, seconds)
	await tween.finished
	visible = false
	_target_alpha = 1.0
	_base_position = home


## Unfold from a crumpled speck into the fox: grows and spins into place.
func appear() -> void:
	visible = true
	scale = _base_scale * 0.05
	rotation.y = _base_yaw - PI
	AudioManager.play_sound("unfold")
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", _base_scale, 0.9)
	tween.tween_property(self, "rotation:y", _base_yaw, 0.9)
	await tween.finished


func _on_aim_target_changed(target: Dictionary) -> void:
	var aiming_at_something := target.has("bendable") or target.has("dream_error")
	_target_alpha = faded_alpha if aiming_at_something else 1.0


func _on_line_shown(line: Dictionary) -> void:
	_speaking = line.get("speaker", "") == "MOTE" and visible


func _on_word_spoken(speaker: String, word: String) -> void:
	if speaker != "MOTE" or not _speaking or not visible:
		return
	var stressed := word.ends_with("!") or (word.length() > 1 and word == word.to_upper())
	# Quick words share a hop. An accent can lift Mote again mid-jump.
	if _hop_time > 0.0 and not stressed:
		return
	_hop_start = _hop_height
	_hop_peak = (0.025 if stressed else 0.012 + 0.0008 * mini(word.length(), 7)) * (1.0 - 0.5 * soggy)
	_hop_time = HOP_SECONDS


## Fix Mote's paws to the top right of the paper, even under viewport stretch.
func _perch_position() -> Vector3:
	var camera := get_parent() as Camera3D
	if not camera or not _dialogue_panel:
		return _base_position
	var box := _dialogue_panel.get_global_rect()
	var corner := Vector2(box.end.x, box.position.y) / _dialogue_panel.get_viewport_rect().size
	var screen := camera.get_viewport().get_visible_rect().size
	var edge := camera.to_local(camera.project_position(corner * screen, -_base_position.z))
	return edge + Vector3(-0.04, 0.041, 0.0)


## Bake the fox's idle poses relative to each bone's rest rotation.
func _setup_idle_animation() -> void:
	var skeletons := find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	var animation := Animation.new()
	animation.length = IDLE_FRAMES / IDLE_FPS
	animation.loop_mode = Animation.LOOP_LINEAR
	var skeleton_path := String(get_path_to(skeleton))
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone)
		var rest_rotation := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var track := animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, NodePath(skeleton_path + ":" + bone_name))
		for frame in IDLE_FRAMES:
			var angles := _idle_pose(bone_name, TAU * frame / IDLE_FRAMES)
			animation.rotation_track_insert_key(track, frame / IDLE_FPS, rest_rotation * Quaternion.from_euler(angles))
	var library := AnimationLibrary.new()
	library.add_animation("idle", animation)
	var anim := AnimationPlayer.new()
	add_child(anim)
	anim.add_animation_library("", library)
	anim.play("idle")


## Idle: slow breathing, a lazy tail sway, legs dangling as it floats, a glance
## left and right, and one quick ear flick per loop.
func _idle_pose(bone_name: String, p: float) -> Vector3:
	var side := -1.0 if bone_name.ends_with(".R") else 1.0
	var breath := sin(2.0 * p)
	match bone_name.trim_suffix(".L").trim_suffix(".R"):
		"FrontUpper": return Vector3(0.08 * sin(p + side), 0.0, 0.0)
		"FrontLower": return Vector3(0.1 + 0.06 * sin(p + side + 0.6), 0.0, 0.0)
		"RearUpper": return Vector3(-0.06 * sin(p - side), 0.0, 0.0)
		"RearLower": return Vector3(-0.08 - 0.05 * sin(p - side + 0.6), 0.0, 0.0)
		"Spine": return Vector3(0.03 * breath, 0.0, 0.0)
		"Chest": return Vector3(0.04 * breath, 0.0, 0.0)
		"Neck": return Vector3(-0.03 * breath, 0.0, 0.0)
		"Head": return Vector3(0.04 * sin(p + 0.5), 0.25 * sin(p) * absf(sin(p)), 0.06 * sin(p))
		"Ear":
			# A sharp flick near the end of the loop (left ear first).
			var flick := exp(-pow((p - 5.0 - side * 0.1) * 6.0, 2.0))
			return Vector3(0.05 * breath + 0.4 * flick, 0.0, 0.0)
		"Tail.01", "Tail.02", "Tail.03", "Tail.04":
			var link := float(bone_name.right(1).to_int())
			return Vector3(0.05 * sin(p - link * 0.5), 0.0, 0.18 * sin(p - link * 0.6))
	return Vector3.ZERO
