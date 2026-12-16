extends StaticBody3D
## The huge Dusk Lantern in the middle of the Lamplighter's arena (phase 3).
## The Lamplighter tries to light it; if it lights fully, the evening becomes
## permanent. The fight script sets its progress (0..1) and cracks its base.
## Pulse hits on the base are passed on through `pulsed`, so the fight decides
## whether they count (they don't while he's standing guard at it).
## The iron cage holds an ember heart that pulses as the lantern charges.

signal pulsed

const GLOW_COLOR := Color(0.85, 0.4, 0.7)

@export var base_fracture: ShaderMaterial
@export var heart_fracture: ShaderMaterial

@onready var globe: Node3D = $Globe
@onready var light: OmniLight3D = $Light
@onready var _base_mesh: MeshInstance3D = $Base.find_children("*", "MeshInstance3D", true, false)[0]
@onready var _heart_mesh: MeshInstance3D = $Globe.find_children("*", "MeshInstance3D", true, false)[0]

var shattered := false
## Pink motes always drifting off the heart until it shatters.
var _heart_motes: CPUParticles3D
var _shatter_tweens: Array[Tween] = []

var _globe_material := StandardMaterial3D.new()
var _charge := 0.0
var _beat := 0.0


func _ready() -> void:
	add_to_group("pulse_target")
	_globe_material.emission_enabled = true
	_globe_material.emission = GLOW_COLOR
	_globe_material.metallic = 0.33
	_globe_material.roughness = 0.29
	# Keep the heart model's own colours under the glow.
	var original := _heart_mesh.get_active_material(0) as BaseMaterial3D
	if original:
		_globe_material.albedo_texture = original.albedo_texture
	_heart_mesh.material_override = _globe_material
	_base_mesh.material_overlay = base_fracture
	_heart_mesh.material_overlay = heart_fracture
	_heart_motes = _make_heart_motes()
	set_progress(0.0)
	set_fracture(0.0)


func _process(delta: float) -> void:
	if shattered:
		return
	_beat += delta * lerpf(2.2, 6.0, _charge)
	globe.rotate_y(delta * 0.42)
	globe.scale = Vector3.ONE * (1.0 + (0.018 + _charge * 0.07) * pow(maxf(0.0, sin(_beat)), 4.0))


## Called by Pulse.
func apply_pulse(_impulse: Vector3) -> void:
	pulsed.emit()


## Aim Pulse at the base.
func get_pulse_point() -> Vector3:
	return global_position + Vector3.UP * 0.8


## 0 = dark, 1 = fully lit (evening forever).
func set_progress(ratio: float) -> void:
	_charge = clampf(ratio, 0.0, 1.0)
	# The heart always glows brightly; charging makes it blaze.
	_globe_material.emission_energy_multiplier = 3.0 + 5.0 * ratio
	_globe_material.albedo_color = Color(0.6, 0.3, 0.5).lerp(GLOW_COLOR, ratio)
	light.light_energy = 0.0 if shattered else 2.0 + 5.0 * ratio
	light.omni_range = 6.0 + 14.0 * ratio


## Each successful Pulse widens the fractures and extends their branches.
func set_fracture(amount: float) -> void:
	_base_mesh.set_instance_shader_parameter("fracture", amount)
	_heart_mesh.set_instance_shader_parameter("fracture", amount)


func set_lens_raised(raised: bool) -> void:
	_base_mesh.set_instance_shader_parameter("lens_raised", raised)
	_heart_mesh.set_instance_shader_parameter("lens_raised", raised)


## Defeat: the heart flares and the cage shudders, then both burst apart in a
## pink flash: crystal shards from the heart, dark iron bits from the cage, a
## shockwave ring and glittering dust. The light goes out and the base crumbles.
func shatter() -> void:
	if shattered:
		return
	shattered = true
	var center := globe.global_position
	_heart_motes.emitting = false
	set_progress(0.0)
	# Wind-up (0.25 s): the heart swells and blazes, the cage rattles.
	# (The last Pulse already cracked the base out loud.)
	_globe_material.emission_energy_multiplier = 10.0
	_globe_material.albedo_color = GLOW_COLOR
	light.light_energy = 9.0
	var windup := _track(create_tween().set_parallel())
	windup.tween_property(globe, "scale", Vector3.ONE * 1.35, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in 6:
		var jolt := Vector3(randf_range(-4, 4), randf_range(-8, 8), randf_range(-4, 4))
		windup.tween_property($Cage, "rotation_degrees", jolt, 0.04).set_delay(i * 0.04)
	windup.chain().tween_callback(_burst.bind(center))
	# The base is rubble now: low and dark, and no longer blocks the middle.
	var base_tween := _track(create_tween())
	base_tween.tween_interval(0.25)
	base_tween.tween_property($Base, "scale:y", 0.3, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	$CollisionShape3D.set_deferred("disabled", true)


func _burst(center: Vector3) -> void:
	AudioManager.play_sound_at("dusk_shatter", center, 8.0, 60.0)
	# The heart pops; the cage is flung up, tumbling, and crumples away.
	var parts := _track(create_tween().set_parallel())
	parts.tween_property(globe, "scale", Vector3.ONE * 0.01, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	parts.tween_property($Cage, "position:y", $Cage.position.y + 1.2, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	parts.tween_property($Cage, "rotation_degrees", Vector3(35, 220, -25), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	parts.tween_property($Cage, "scale", Vector3.ONE * 0.01, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	parts.chain().tween_callback(func():
		$Cage.hide()
		globe.hide())

	var fx := Node3D.new()
	get_parent().add_child(fx)
	fx.global_position = center
	# Pink crystal shards from the heart.
	fx.add_child(_shards(70, 0.5, Vector3(0.14, 0.26, 0.03),
			_gradient([Color(1, 0.85, 0.95), Color(0.95, 0.4, 0.8), Color(0.5, 0.1, 0.4)]), 12.0))
	# Dark iron bits from the cage bars (a tall cylinder of them).
	var iron := _shards(45, 1.1, Vector3(0.08, 0.4, 0.05),
			_gradient([Color(0.45, 0.35, 0.2), Color(0.25, 0.18, 0.12), Color(0.15, 0.1, 0.08)]), 9.0)
	iron.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	iron.emission_ring_axis = Vector3.UP
	iron.emission_ring_height = 2.6
	iron.emission_ring_radius = 1.1
	iron.emission_ring_inner_radius = 0.9
	(iron.mesh.material as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	fx.add_child(iron)
	# Glittering pink dust hanging in the air.
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.explosiveness = 0.8
	dust.amount = 80
	dust.lifetime = 2.2
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.6
	dust.spread = 180.0
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 3.5
	dust.damping_min = 2.5
	dust.damping_max = 4.0
	dust.gravity = Vector3(0, -0.3, 0)
	dust.scale_amount_curve = _size_curve()
	dust.color_ramp = _gradient([Color(1, 0.9, 1), Color(1, 0.45, 0.85), Color(0.6, 0.15, 0.5, 0)])
	dust.mesh = _glow_quad(0.12)
	fx.add_child(dust)
	# A flat shockwave ring and a flash of pink light.
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.85
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 48
	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_material.albedo_color = Color(1, 0.5, 0.85, 1)
	ring_mesh.material = ring_material
	ring.mesh = ring_mesh
	ring.scale = Vector3(1, 0.15, 1)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(ring)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1, 0.45, 0.8)
	flash.light_energy = 14.0
	flash.omni_range = 18.0
	fx.add_child(flash)
	for child in fx.get_children():
		if child is CPUParticles3D:
			child.emitting = true
	light.light_energy = 0.0
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(7, 0.15, 7), 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring_material, "albedo_color:a", 0.0, 0.6)
	tween.tween_property(flash, "light_energy", 0.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(1.6)
	tween.chain().tween_callback(fx.queue_free)


## A one-shot burst of spinning shards thrown out from the centre and falling.
func _shards(count: int, radius: float, size: Vector3, ramp: Gradient, push: float) -> CPUParticles3D:
	var shards := CPUParticles3D.new()
	shards.one_shot = true
	shards.explosiveness = 1.0
	shards.amount = count
	shards.lifetime = 1.8
	shards.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	shards.emission_sphere_radius = radius
	shards.spread = 180.0
	shards.initial_velocity_min = 1.0
	shards.initial_velocity_max = 3.0
	shards.radial_accel_min = push * 0.6
	shards.radial_accel_max = push
	shards.damping_min = 2.0
	shards.damping_max = 3.5
	shards.gravity = Vector3(0, -9.0, 0)
	shards.particle_flag_rotate_y = true
	shards.angle_min = -180.0
	shards.angle_max = 180.0
	shards.angular_velocity_min = -600.0
	shards.angular_velocity_max = 600.0
	shards.scale_amount_min = 0.5
	shards.scale_amount_max = 1.4
	shards.scale_amount_curve = _size_curve()
	shards.color_ramp = ramp
	var mesh := PrismMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = material
	shards.mesh = mesh
	shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shards


## Soft pink sparks drifting up and around the heart (until it shatters).
func _make_heart_motes() -> CPUParticles3D:
	var motes := CPUParticles3D.new()
	motes.amount = 80
	motes.lifetime = 3.0
	motes.local_coords = false
	motes.position = globe.position
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	# Wider than the cage, so most drift outside the bars where they show.
	motes.emission_sphere_radius = 1.5
	motes.direction = Vector3.UP
	motes.spread = 90.0
	motes.initial_velocity_min = 0.3
	motes.initial_velocity_max = 0.8
	motes.gravity = Vector3(0, 0.35, 0)
	motes.tangential_accel_min = 0.3
	motes.tangential_accel_max = 0.8
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.3
	motes.scale_amount_curve = _size_curve()
	motes.color_ramp = _gradient([Color(1, 0.3, 0.8, 0), Color(1, 0.3, 0.78, 1), Color(0.7, 0.12, 0.55, 0)])
	motes.mesh = _glow_quad(0.4)
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
	return motes


## An additive, round, glowing billboard (a soft white disc tinted by the particle colour).
func _glow_quad(size: float) -> QuadMesh:
	var disc := GradientTexture2D.new()
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.gradient = _gradient([Color.WHITE, Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = disc
	quad.material = material
	return quad


## Grow in fast, then shrink away (particle size over its life).
func _size_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.2))
	curve.add_point(Vector2(0.15, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	return curve


## Colours spread evenly over a particle's life.
func _gradient(colors: Array) -> Gradient:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(colors)
	var offsets := PackedFloat32Array()
	for i in colors.size():
		offsets.append(float(i) / (colors.size() - 1))
	gradient.offsets = offsets
	return gradient


func _track(tween: Tween) -> Tween:
	_shatter_tweens.append(tween)
	return tween


## Put it back as it was (debug jumps and respawns).
func reset() -> void:
	shattered = false
	for tween in _shatter_tweens:
		tween.kill()
	_shatter_tweens.clear()
	for part in [$Cage, globe]:
		part.scale = Vector3.ONE
		part.show()
	$Cage.position = Vector3(0, 3.2, 0)
	$Cage.rotation = Vector3.ZERO
	_heart_motes.emitting = true
	$Base.scale = Vector3.ONE
	$CollisionShape3D.disabled = false
	set_progress(0.0)
	set_fracture(0.0)
