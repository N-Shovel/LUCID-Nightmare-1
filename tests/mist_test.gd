extends SceneTree
## Headless checks for the drifting mist prop (scenes/props/mist.tscn).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/mist_test.gd

var _failures := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	# The wisp texture: soft cloudy bands on a clear background, faded out at their tips.
	var script: Script = load("res://scenes/props/mist.gd")
	var consts := script.get_script_constant_map()
	var image: Image = script.make_wisps(7)
	_expect(image.get_width() == consts["FRAME_W"] * consts["FRAMES_X"] and image.get_height() == consts["FRAME_H"] * consts["FRAMES_Y"],
			"the texture holds FRAMES_X x FRAMES_Y strands")
	var drawn := 0
	var strongest := 0.0
	var tips := 0.0
	for y in image.get_height():
		for x in image.get_width():
			var a := image.get_pixel(x, y).a
			drawn += int(a > 0.05)
			strongest = maxf(strongest, a)
			if x % consts["FRAME_W"] in [0, consts["FRAME_W"] - 1]:
				tips = maxf(tips, a)
	var share := float(drawn) / (image.get_width() * image.get_height())
	_expect(strongest > 0.5 and share > 0.15 and share < 0.9, "wisps are soft cloud bands (%.1f%% of pixels drawn)" % (share * 100.0))
	_expect(tips < 0.05, "wisps fade out at their tips")
	var edge := 0.0
	for x in image.get_width():
		edge = maxf(edge, maxf(image.get_pixel(x, 0).a, image.get_pixel(x, consts["FRAME_H"] - 1).a))
	_expect(edge < 0.05, "no straight edge along the top or bottom of a wisp")

	var mist: GPUParticles3D = load("res://scenes/props/mist.tscn").instantiate()
	mist.size = Vector3(10, 1, 20)
	mist.density = 10.0
	root.add_child(mist)
	_expect(mist.amount == 20, "10 wisps per 100 m2 on 200 m2 = 20 wisps (got %d)" % mist.amount)
	_expect(mist.preprocess >= mist.lifetime, "the mist is already spread out when the area loads")
	_expect(mist.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "mist casts no shadows")
	var look := (mist.draw_pass_1 as QuadMesh).material as StandardMaterial3D
	_expect(look.billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES, "wisps face the camera")
	_expect(look.particles_anim_h_frames * look.particles_anim_v_frames == 4, "each wisp picks one of the 4 strands")
	_expect(look.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED and look.distance_fade_min_distance < look.distance_fade_max_distance,
			"wisps fade away close to the camera")

	# roll_in(): mist that waits (emitting off) starts drifting in gradually, not all at once.
	mist.emitting = false
	mist.roll_in()
	_expect(mist.emitting and mist.preprocess == 0.0, "roll_in starts the mist without filling it instantly")

	# Area 1-2: street mist from the start; alley mist waits for the Lamplighter's blackout.
	var area: Node = load("res://scenes/chapters/ch1/area_1_2.tscn").instantiate()
	_expect(area.find_child("StreetMist", true, false) is GPUParticles3D, "1-2 has StreetMist")
	var alley = area.find_child("AlleyMist", true, false)
	_expect(alley is GPUParticles3D and not alley.emitting, "1-2 has AlleyMist, off until the lights go out")
	area.free()
	mist.free()
	print("mist_test: %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	quit(1 if _failures > 0 else 0)


func _expect(condition: bool, what: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAILED: ", what)
