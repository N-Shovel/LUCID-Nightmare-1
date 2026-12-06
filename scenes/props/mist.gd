extends GPUParticles3D
## Drifting mist wisps: soft, cloudy, wavy bands of mist (a wind-line shape filled with cloud)
## that float slowly inside a box and fade in and out. Put it where the mist should be; `size` is
## the box (metres) the wisps start in.
## Built only from Godot's own particles (no add-on), so it also works in the web build.
## Mist that should appear later (after a story beat): untick Emitting on the node in the level,
## then call roll_in().
## The wisps are lit like everything else (plus a faint glow), so they brighten near a lantern.

## The box the wisps fill, centred on this node.
@export var size := Vector3(14, 2.0, 46)
## Wisps per 100 square metres of ground: more = busier air.
@export var density := 16.0
## How strong each wisp is at its brightest (0 = invisible, 1 = solid).
@export_range(0.0, 1.0) var opacity := 0.38
@export var tint := Color(0.82, 0.78, 0.92)
## Metres per second the wisps drift.
@export var drift_speed := 0.35

const LIFETIME := 12.0
## The wisp texture: FRAMES_X x FRAMES_Y different wavy strands, each FRAME_W x FRAME_H pixels.
const FRAMES_X := 2
const FRAMES_Y := 2
const FRAME_W := 256
const FRAME_H := 96
## How thick the cloud band is in the middle of a wisp, in pixels (it thins towards the tips).
const THICKNESS := 16.0

## Built once and shared by every mist node (making it takes a moment).
static var _wisps: ImageTexture


func _ready() -> void:
	amount = maxi(1, roundi(size.x * size.z / 100.0 * density))
	lifetime = LIFETIME
	# Start with the wisps already spread out, not appearing all at once when the area loads.
	preprocess = LIFETIME
	visibility_aabb = AABB(-size / 2.0 - Vector3(4, 2, 4), size + Vector3(8, 4, 8))

	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = size / 2.0
	motion.gravity = Vector3.ZERO
	# Drift slowly in any direction along the ground (flatness 1 = never up or down).
	motion.direction = Vector3(1, 0, 0)
	motion.spread = 180.0
	motion.flatness = 1.0
	motion.initial_velocity_min = drift_speed * 0.5
	motion.initial_velocity_max = drift_speed
	# Strands stay roughly level, like in the drawing, with a slight tilt each.
	motion.angle_min = -8.0
	motion.angle_max = 8.0
	motion.scale_min = 0.6
	motion.scale_max = 1.4
	# Each wisp picks one of the strands in the texture.
	motion.anim_offset_max = 1.0
	# Fade in, hold, fade out: wisps never pop in or out.
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.3, Color(1, 1, 1, 1))
	fade.add_point(0.7, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	motion.color_ramp = ramp
	process_material = motion

	var strand := QuadMesh.new()
	strand.size = Vector2(3.4, 1.275)  # the same shape as one texture frame (256 x 96)
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.particles_anim_h_frames = FRAMES_X
	look.particles_anim_v_frames = FRAMES_Y
	look.vertex_color_use_as_albedo = true  # the fade above
	look.albedo_color = Color(tint, opacity)
	look.albedo_texture = wisp_texture()
	look.roughness = 1.0
	# A faint glow of its own: at dusk, lit-only wisps are as dark as the street behind them.
	look.emission_enabled = true
	look.emission = tint
	look.emission_energy_multiplier = 0.35
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Wisps right in front of the camera would be huge blurry streaks: they fade away within a
	# few metres of it, so the nearest ones are a step or two away.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 1.5
	look.distance_fade_max_distance = 5.0
	strand.material = look
	draw_pass_1 = strand
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Starts mist that was waiting (emitting off in the level) so it drifts in gradually: new
## wisps fade in over the next few seconds instead of the whole bank appearing at once.
func roll_in() -> void:
	preprocess = 0.0
	emitting = true


## The shared wisp texture (built the first time it's asked for).
static func wisp_texture() -> ImageTexture:
	if _wisps == null:
		_wisps = ImageTexture.create_from_image(make_wisps(7))
	return _wisps


## FRAMES_X x FRAMES_Y soft, cloudy wavy bands on a clear background. Each follows a different
## wave (from `random_seed`), is thickest in the middle, and fades out at both ends.
static func make_wisps(random_seed: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	# Cloudy texture inside the band, so it reads as mist and not as a smooth tube.
	var cloud := FastNoiseLite.new()
	cloud.seed = random_seed
	cloud.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cloud.frequency = 0.035
	cloud.fractal_octaves = 3
	var image := Image.create(FRAME_W * FRAMES_X, FRAME_H * FRAMES_Y, false, Image.FORMAT_RGBA8)
	for frame in FRAMES_X * FRAMES_Y:
		var left := (frame % FRAMES_X) * FRAME_W
		var top := (frame / FRAMES_X) * FRAME_H
		# Two sine waves added together: a long swell plus a shorter ripple.
		var amplitude := rng.randf_range(5.0, 10.0)
		var wavelength := rng.randf_range(110.0, 190.0)
		var ripple := rng.randf_range(2.0, 5.0)
		var phase := rng.randf() * TAU
		var heights := PackedFloat32Array()
		heights.resize(FRAME_W)
		for x in FRAME_W:
			heights[x] = FRAME_H / 2.0 + amplitude * sin(TAU * x / wavelength + phase) \
					+ ripple * sin(TAU * x / (wavelength * 0.37) + phase * 2.0)
		for x in FRAME_W:
			# Tapered ends: thin and faint at the tips, full in the middle.
			var t := float(x) / (FRAME_W - 1)
			var taper := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.8, 1.0, t))
			for y in FRAME_H:
				# Distance from this pixel to the curve (checking the curve a few pixels to each
				# side, so steep parts of the wave aren't drawn thinner).
				var nearest := INF
				for dx in range(-4, 5):
					var sx := clampi(x + dx, 0, FRAME_W - 1)
					nearest = minf(nearest, Vector2(dx, y - heights[sx]).length())
				# Soft edges: the mist thins out smoothly away from the wave's centre line.
				var width := THICKNESS * (0.35 + 0.65 * taper)
				var band := exp(-pow(nearest / width, 2.0))
				# Gentle variation only: strong contrast would draw hard-edged clumps.
				var puff := clampf(cloud.get_noise_2d(left + x, top + y) * 0.35 + 0.7, 0.0, 1.0)
				var alpha := band * puff * taper
				# The frame's top and bottom rows stay clear, so wisps show no straight edge.
				alpha *= smoothstep(0.0, 12.0, minf(y, FRAME_H - 1 - y))
				image.set_pixel(left + x, top + y, Color(1, 1, 1, alpha))
	return image
