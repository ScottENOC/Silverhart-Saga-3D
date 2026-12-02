extends SkeletonModifier3D
## Runs the arm reach layer's solve inside the skeleton's update pass, after the torso and head have moved the shoulders.
## Kept in its own file (not an inner class) so Godot reliably runs it.

var layer: Node


func _process_modification_with_delta(delta: float) -> void:
	if is_instance_valid(layer):
		layer._solve_and_apply(delta)
