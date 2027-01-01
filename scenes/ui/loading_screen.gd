extends CanvasLayer
## Doors queue scenes ahead of time. On the single-threaded Web build, spread
## dependency loads over several frames. Warm up the next area's materials in a
## small private viewport, then render runtime geometry under the loading screen.

signal transition_finished

const BACKGROUND_COLOR := Color(0.106, 0.063, 0.165, 1)  # same as the main menu
const TITLE_COLOR := Color(0.949, 0.651, 0.353, 1)
const TEXT_COLOR := Color(0.82, 0.76, 0.9, 1)
const FADE_IN_SECONDS := 0.2
const FADE_OUT_SECONDS := 0.3
## Frames to keep the screen up after the scene changes, after the warm-up.
const SETTLE_FRAMES := 2
## Shortest time the screen stays up, so it never just flickers.
const MIN_SECONDS := 0.4

## Background preloading starts this long after an area appears, so it never
## competes with the area's own first seconds.
const PRELOAD_DELAY_SECONDS := 2.0
## Frames between two background loading steps (spreads the hitches out).
const PRELOAD_FRAME_GAP := 2
## Within one background step, keep loading small files until this much time
## (in milliseconds) has gone by. One big file is always allowed.
const PRELOAD_STEP_BUDGET_MS := 6
## Behind the loading screen nobody is playing, so each frame can do more.
const LOADING_STEP_BUDGET_MS := 50
## The warm-up copies are this big (meters) and this far in front of the camera.
## (Small and close, so a big grid of them still fits inside the view: only
## things inside the view get drawn, and only drawn things compile.)
const WARM_UP_DISTANCE := 0.5
## At most this many warm-up copies (each one is a draw call for a frame).
const WARM_UP_MAX := 600

## Print timings to the console (the browser's dev tools on the web).
var log_timings := false

var _root: Control
var _chapter_label: Label
var _area_label: Label
var _bar: ProgressBar
var _busy := false
var _threads := OS.has_feature("threads")

## Scene path -> PackedScene, for scenes that finished preloading.
var _ready_scenes := {}
## Scene paths waiting to be preloaded, in order.
var _wanted: Array[String] = []
## The scene being preloaded right now ("" if none).
var _current := ""
## Files of _current still to load (no-threads mode), dependencies first.
var _steps: Array[String] = []
var _steps_total := 0
## Resources loaded so far for the scenes being preloaded. Holding them keeps
## them in Godot's resource cache until the scene itself is loaded.
var _held: Array[Resource] = []
var _paused_until := 0
var _frame_gap := 0
## Threaded requests for alternate exits still need collecting once they finish.
var _retired_loads: Array[String] = []

## Draw each mesh/material combination once per preload batch.
var _background_warmed := {}
var _warm_queue: Array = []
var _warm_viewport: SubViewport
var _warm_camera: Camera3D
var _warm_copy: MeshInstance3D
var _warm_gap := 0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	log_timings = "--portal-timings" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		set_process(false)
		set_process_input(false)
		return
	if OS.has_feature("web"):
		get_tree().node_added.connect(_skip_turbulence)
	_build_ui()
	_warm_viewport = SubViewport.new()
	_warm_viewport.size = Vector2i(16, 16)
	_warm_viewport.own_world_3d = true
	_warm_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_warm_viewport)
	_warm_camera = Camera3D.new()
	_warm_camera.current = true
	_warm_viewport.add_child(_warm_camera)
	_delay_preloading()


## Turbulent particle shaders take seconds each to compile in browsers on
## Windows, freezing the page, so on the web particles drift without the swirl.
func _skip_turbulence(node: Node) -> void:
	if node is GPUParticles3D and node.process_material is ParticleProcessMaterial:
		node.process_material.turbulence_enabled = false


func is_busy() -> bool:
	return _busy


func _input(_event: InputEvent) -> void:
	if _busy:
		get_viewport().set_input_as_handled()


func change_scene(path: String, chapter: String = "", area: String = "") -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file(path)
		return
	if _busy:
		return
	_busy = true
	var started := Time.get_ticks_msec()
	_chapter_label.text = chapter
	_chapter_label.visible = not chapter.is_empty()
	_area_label.text = area
	_area_label.visible = not area.is_empty()
	_bar.value = 0.0
	await _fade(true)
	# Nobody can see the old area now: stop drawing it.
	get_tree().root.disable_3d = true
	await get_tree().process_frame

	var t := Time.get_ticks_msec()
	if _current != path:
		_retire_current_load()
	var packed := await _load_now(path)
	_log("load %s: %d ms (%s)" % [path.get_file(), Time.get_ticks_msec() - t,
		"preloaded" if _was_ready else "loaded now"])
	# Anything else that was preloaded is for an area we didn't go to.
	_forget_preloads()

	t = Time.get_ticks_msec()
	get_tree().root.disable_3d = false
	var result: Error
	if packed:
		result = get_tree().change_scene_to_packed(packed)
	else:
		result = get_tree().change_scene_to_file(path)
	if result == OK:
		await get_tree().scene_changed
		_log("instantiate + ready %s: %d ms" % [path.get_file(), Time.get_ticks_msec() - t])
		_bar.value = 92.0
		t = Time.get_ticks_msec()
		await RenderingServer.frame_post_draw
		_log("first draw %s: %d ms" % [path.get_file(), Time.get_ticks_msec() - t])
		t = Time.get_ticks_msec()
		await warm_up_shaders(get_tree().current_scene)
		_log("remaining shader warm-up %s: %d ms" % [path.get_file(), Time.get_ticks_msec() - t])
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
			_bar.value = 96.0 + 4.0 * (i + 1) / SETTLE_FRAMES
	else:
		push_error("LoadingScreen: could not open %s (error %d)" % [path, result])
	var shown := (Time.get_ticks_msec() - started) / 1000.0
	if shown < MIN_SECONDS:
		await get_tree().create_timer(MIN_SECONDS - shown, true, false, true).timeout
	_log("loading screen up for %d ms" % (Time.get_ticks_msec() - started))
	await _fade(false)
	_busy = false
	_delay_preloading()
	transition_finished.emit()


# --- Background preloading ----------------------------------------------

## Start loading `path` in the background so a later change_scene() to it is
## quick. Safe to call more than once; does nothing in headless runs.
func preload_scene(path: String) -> void:
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	if _ready_scenes.has(path) or path == _current or _wanted.has(path):
		return
	if path == _scene_path_of(get_tree().current_scene):
		return
	_wanted.append(path)


func _process(_delta: float) -> void:
	for path in _retired_loads.duplicate():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(path)
			_retired_loads.erase(path)
		elif status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_retired_loads.erase(path)
	if _busy or Time.get_ticks_msec() < _paused_until:
		return
	_background_warm_up()
	if _current.is_empty():
		if _wanted.is_empty():
			return
		_start(_wanted.pop_front())
		return
	if _threads:
		_poll_threaded()
		return
	_frame_gap -= 1
	if _frame_gap > 0:
		return
	_frame_gap = PRELOAD_FRAME_GAP
	_step(PRELOAD_STEP_BUDGET_MS)


func _start(path: String) -> void:
	_current = path
	if _threads:
		if not _request_threaded(path):
			_current = ""
		return
	_steps = _dependency_order(path)
	_steps_total = _steps.size()
	_frame_gap = PRELOAD_FRAME_GAP


## Loads files of the current preload until `budget_ms` has passed (at least
## one). When the last file is loaded, the scene itself is loaded and stored.
func _step(budget_ms: int) -> void:
	var t := Time.get_ticks_msec()
	while not _steps.is_empty():
		var file: String = _steps.pop_front()
		if not ResourceLoader.has_cached(file):
			var res := ResourceLoader.load(file)
			if res:
				_held.append(res)
		if Time.get_ticks_msec() - t >= budget_ms:
			return
	_finish(ResourceLoader.load(_current) as PackedScene)


func _poll_threaded() -> void:
	var status := ResourceLoader.load_threaded_get_status(_current)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var packed: PackedScene = null
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		packed = ResourceLoader.load_threaded_get(_current) as PackedScene
	_finish(packed)


func _finish(packed: PackedScene) -> void:
	if packed:
		_ready_scenes[_current] = packed
		_held.clear()
		if not _threads:
			_queue_warm_up(packed, {})
		_log("preloaded %s in the background" % _current.get_file())
	_current = ""
	_steps.clear()


func _retire_current_load() -> void:
	if _threads and not _current.is_empty():
		# Let an abandoned request finish without blocking the chosen portal.
		_retired_loads.append(_current)
	_current = ""
	_steps.clear()
	_held.clear()


func _request_threaded(path: String) -> bool:
	if path in _retired_loads:
		_retired_loads.erase(path)
		return true
	# One thread for each scene. With sub-threads two of them sometimes read the same file at
	# once ("Another resource is loaded from path"), and that now and then crashed the game.
	return ResourceLoader.load_threaded_request(path) == OK


func _forget_preloads() -> void:
	_retire_current_load()
	_ready_scenes.clear()
	_wanted.clear()
	_warm_queue.clear()
	_background_warmed.clear()
	_clear_warm_copy()


var _was_ready := false

## Gets the PackedScene for `path` right now (behind the loading screen),
## using whatever the background preloader already did.
func _load_now(path: String) -> PackedScene:
	_was_ready = _ready_scenes.has(path)
	if _was_ready:
		_bar.value = 90.0
		return _ready_scenes[path]
	if _threads:
		if _current != path:
			if not _request_threaded(path):
				return null
			_current = path
		var progress := []
		while true:
			var status := ResourceLoader.load_threaded_get_status(path, progress)
			if not progress.is_empty():
				_bar.value = progress[0] * 90.0
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_current = ""
				if status == ResourceLoader.THREAD_LOAD_LOADED:
					return ResourceLoader.load_threaded_get(path) as PackedScene
				return null
			await get_tree().process_frame
	# No threads: finish (or start) the step-by-step load, a big chunk per
	# frame so the progress bar moves.
	if _current != path:
		_steps = _dependency_order(path)
		_steps_total = _steps.size()
		_current = path
	while not _steps.is_empty():
		var t := Time.get_ticks_msec()
		while not _steps.is_empty() and Time.get_ticks_msec() - t < LOADING_STEP_BUDGET_MS:
			var file: String = _steps.pop_front()
			if not ResourceLoader.has_cached(file):
				var res := ResourceLoader.load(file)
				if res:
					_held.append(res)
		_bar.value = 90.0 * (1.0 - float(_steps.size()) / max(_steps_total, 1))
		await get_tree().process_frame
	_current = ""
	_bar.value = 90.0
	return ResourceLoader.load(path) as PackedScene


## Every file `path` needs, dependencies before the things that use them.
func _dependency_order(path: String) -> Array[String]:
	var order: Array[String] = []
	var seen := {}
	_add_dependencies(path, order, seen)
	order.erase(path)  # the scene itself is loaded last, separately
	return order


func _add_dependencies(path: String, order: Array[String], seen: Dictionary) -> void:
	if seen.has(path):
		return
	seen[path] = true
	for entry in ResourceLoader.get_dependencies(path):
		# Entries look like "uid://abc::Type::res://path" (or just a path).
		var dep: String = entry.get_slice("::", 2) if entry.contains("::") else entry
		if dep.is_empty():
			dep = entry.get_slice("::", 0)
		if dep.begins_with("uid://"):
			var id := ResourceUID.text_to_id(dep)
			if not ResourceUID.has_id(id):
				continue
			dep = ResourceUID.get_id_path(id)
		if not ResourceLoader.exists(dep):
			continue
		_add_dependencies(dep, order, seen)
	order.append(path)


func _scene_path_of(node: Node) -> String:
	return node.scene_file_path if node else ""


func _delay_preloading() -> void:
	_paused_until = Time.get_ticks_msec() + int(PRELOAD_DELAY_SECONDS * 1000.0)


# --- Shader warm-up ---------------------------------------------------------

## Runtime objects need the live scene's lighting and camera. Briefly draw
## small, script-free copies while the opaque loading screen is still up.
func warm_up_shaders(scene: Node) -> void:
	var camera := get_viewport().get_camera_3d()
	if scene == null or camera == null:
		return

	var holder := Node3D.new()
	holder.name = "ShaderWarmUp"
	camera.add_child(holder)
	var stack: Array[Node] = [scene]
	var seen := {}
	var copies := 0
	var viewport_size := camera.get_viewport().get_visible_rect().size
	var distance := maxf(WARM_UP_DISTANCE, camera.near + 0.1)
	var top := camera.project_position(viewport_size * Vector2(0.5, 0.1), distance)
	var bottom := camera.project_position(viewport_size * Vector2(0.5, 0.9), distance)
	var copy_size := top.distance_to(bottom) / 28.0

	while not stack.is_empty() and copies < WARM_UP_MAX:
		var node: Node = stack.pop_back()
		for child in node.get_children(true):
			stack.append(child)
		var copy := _warm_up_copy(node, seen)
		if copy == null:
			continue
		holder.add_child(copy)
		var cell := Vector2(float(copies % 24) / 23.0, floorf(copies / 24.0) / 24.0)
		var pixel := viewport_size * (Vector2(0.1, 0.1) + cell * 0.8)
		var center := camera.to_local(camera.project_position(pixel, distance))
		_place(copy, center, copy_size)
		copies += 1

	_log("shader warm-up: %d copies" % copies)
	if copies > 0:
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	holder.queue_free()


func _warm_up_copy(node: Node, seen: Dictionary) -> GeometryInstance3D:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			return null
		var overrides := {}
		for i in mesh_instance.get_surface_override_material_count():
			var material := mesh_instance.get_surface_override_material(i)
			if material:
				overrides[i] = material
		var key := [mesh_instance.mesh, mesh_instance.material_override, mesh_instance.material_overlay,
			overrides, mesh_instance.cast_shadow, mesh_instance.transparency]
		if not _first_time(seen, key):
			return null
		var copy := _make_mesh(key)
		copy.cast_shadow = mesh_instance.cast_shadow
		copy.transparency = mesh_instance.transparency
		return copy
	if node is MultiMeshInstance3D:
		var instance := node as MultiMeshInstance3D
		var source := instance.multimesh
		if source == null or source.mesh == null:
			return null
		var key := [source.mesh, instance.material_override, instance.material_overlay,
			source.use_colors, source.use_custom_data]
		if not _first_time(seen, key):
			return null
		# One identity instance warms up the instanced draw without redrawing a house.
		var sample := MultiMesh.new()
		sample.transform_format = MultiMesh.TRANSFORM_3D
		sample.use_colors = source.use_colors
		sample.use_custom_data = source.use_custom_data
		sample.mesh = source.mesh
		sample.instance_count = 1
		sample.set_instance_transform(0, Transform3D.IDENTITY)
		var copy := MultiMeshInstance3D.new()
		copy.multimesh = sample
		copy.material_override = instance.material_override
		copy.material_overlay = instance.material_overlay
		copy.cast_shadow = instance.cast_shadow
		return copy
	if node is GPUParticles3D or node is CPUParticles3D or node is SpriteBase3D or node is Label3D:
		var key := [node.get_class()]
		for property in ["process_material", "draw_pass_1", "mesh", "texture", "material_override",
				"font", "modulate", "shaded", "alpha_cut", "billboard"]:
			if property in node:
				key.append(node.get(property))
		if not _first_time(seen, key):
			return null
		var copy := node.duplicate(0) as GeometryInstance3D
		for child in copy.get_children(true):
			child.free()
		copy.visible = true
		if copy is GPUParticles3D or copy is CPUParticles3D:
			copy.set("one_shot", false)
			copy.set("emitting", true)
		return copy
	return null


func _first_time(seen: Dictionary, key: Array) -> bool:
	if seen.has(key):
		return false
	seen[key] = true
	return true


func _make_mesh(key: Array) -> MeshInstance3D:
	var copy := MeshInstance3D.new()
	copy.mesh = key[0]
	copy.material_override = key[1]
	copy.material_overlay = key[2]
	for index in key[3]:
		copy.set_surface_override_material(index, key[3][index])
	return copy


# --- Background shader warm-up ---------------------------------------------

const WARM_FRAME_GAP := 6


## List saved mesh/material combinations without instantiating gameplay scripts.
func _queue_warm_up(packed: PackedScene, visited: Dictionary) -> void:
	if visited.has(packed):
		return
	visited[packed] = true
	var state := packed.get_state()
	var base := state.get_base_scene_state()
	if base:
		_queue_warm_up_state(base, visited)
	_queue_warm_up_state(state, visited)


func _queue_warm_up_state(state: SceneState, visited: Dictionary) -> void:
	for i in state.get_node_count():
		var sub := state.get_node_instance(i)
		if sub:
			_queue_warm_up(sub, visited)
		var mesh: Mesh = null
		var override: Material = null
		var overlay: Material = null
		var surfaces := {}
		for j in state.get_node_property_count(i):
			var property := state.get_node_property_name(i, j)
			var value: Variant = state.get_node_property_value(i, j)
			if property == "mesh" and value is Mesh:
				mesh = value
			elif property == "material_override" and value is Material:
				override = value
			elif property == "material_overlay" and value is Material:
				overlay = value
			elif property.begins_with("surface_material_override/") and value is Material:
				surfaces[int(property.get_slice("/", 1))] = value
		if mesh and _first_time(_background_warmed, [mesh, override, overlay, surfaces]):
			_warm_queue.append([mesh, override, overlay, surfaces])


func _background_warm_up() -> void:
	_clear_warm_copy()
	if _warm_queue.is_empty():
		return
	_warm_gap -= 1
	if _warm_gap > 0:
		return

	_warm_copy = _make_mesh(_warm_queue.pop_front())
	_warm_copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_warm_camera.add_child(_warm_copy)
	_place(_warm_copy, Vector3(0, 0, -WARM_UP_DISTANCE), 0.28)
	_warm_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_warm_gap = WARM_FRAME_GAP


func _clear_warm_copy() -> void:
	if is_instance_valid(_warm_copy):
		_warm_copy.free()
		_warm_copy = null


func _place(copy: GeometryInstance3D, center: Vector3, size: float) -> void:
	var bounds := copy.get_aabb()
	var extent := bounds.get_longest_axis_size()
	var factor := size / extent if extent > 0.001 else size
	copy.scale = Vector3.ONE * factor
	copy.position = center - bounds.get_center() * factor


# --- Helpers ----------------------------------------------------------------


func _log(text: String) -> void:
	if log_timings:
		print("LoadingScreen: ", text)


func _fade(show: bool) -> void:
	_root.visible = true
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 1.0 if show else 0.0,
		FADE_IN_SECONDS if show else FADE_OUT_SECONDS)
	await tween.finished
	_root.visible = show


func _build_ui() -> void:
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.hide()
	_root.modulate.a = 0.0

	var background := ColorRect.new()
	background.color = BACKGROUND_COLOR
	_root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	_chapter_label = _add_label(column, TITLE_COLOR, 28)
	_area_label = _add_label(column, TEXT_COLOR, 46)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(420.0, 34.0)
	# Pale handwriting writes itself across the line as the area loads (lucid_theme.tres).
	_bar.theme_type_variation = &"WritingBar"
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.show_percentage = false
	column.add_child(_bar)


func _add_label(parent: Control, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
