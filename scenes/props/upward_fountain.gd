extends StaticBody3D
## The Ch. 1 fountain whose water falls UP (a dream error). Once noticed it goes
## back to normal: the water jets up a little and falls back into the basin.

@onready var droplets: GPUParticles3D = $Droplets


## Called by DreamError when it's noticed.
func restore_normal() -> void:
	# The particle settings are shared by every fountain; change a private copy.
	var water := droplets.process_material.duplicate() as ParticleProcessMaterial
	water.gravity = Vector3(0, -9.8, 0)
	water.initial_velocity_min = 3.2
	water.initial_velocity_max = 3.8
	water.spread = 8.0
	droplets.process_material = water
	$Droplets/Glints.process_material = water
	# A drop thrown up at ~3.5 m/s is back at the pool after ~0.75 s. Ending its life
	# there (its colour ramp fades it out) keeps it from sinking through the basin.
	droplets.lifetime = 0.75
	$Droplets/Glints.lifetime = 0.75
