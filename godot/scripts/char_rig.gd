class_name CharRig
extends SkeletonModifier3D
## Runs the character's head, eye and arm adjustments after the animation has posed the skeleton.

var ch: Character

func _process_modification_with_delta(delta: float) -> void:
	if ch:
		var t0 := Time.get_ticks_usec()
		ch._modify(delta)
		var g = ch.get_parent()
		if g and "prof" in g: g.prof.mod += Time.get_ticks_usec() - t0
