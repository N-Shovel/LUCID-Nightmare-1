extends StaticBody3D
## One of the four big lanterns at the edge of the Lamplighter's arena. While any
## of them burns, the Lamplighter is protected (phase 1). Hold E on one to Bend
## it out: it takes a few seconds of standing still (bend_time on its BendSnuff),
## usually while he throws wisps at you.
## Its light is also a LightZone, so Drowsers can't follow you in while it burns.
## A brass-framed lantern sits on a stone pedestal.

signal snuffed

@onready var glow: LanternGlow = $LanternGlow
@onready var bend: BendSnuff = $Bend


func is_lit() -> bool:
	return glow.lit


## Called by BendSnuff.
func snuff() -> void:
	glow.set_lit(false, 0.6)
	AudioManager.play_sound_at("lantern_out", global_position + Vector3.UP * 3.0, -2.0, 20.0)
	snuffed.emit()


## Light it (or put it out) without any fuss: used when a debug jump or a respawn
## sets up the arena. `bendable` = whether it can be Bent out again.
func set_state(lit: bool) -> void:
	glow.set_lit(lit, 0.0)
	bend.used = not lit
