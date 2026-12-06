class_name BendSnuff
extends Bendable
## Bend effect: puts out the parent's flame (the Lamplighter's four arena lanterns).
## The parent needs a snuff() method (boss_lantern.gd has one).


func _do_bend() -> void:
	get_parent().snuff()
