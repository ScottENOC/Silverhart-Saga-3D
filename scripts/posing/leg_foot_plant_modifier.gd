extends SkeletonModifier3D
## Applies planted-foot constraints after animation and the other posing layers.

var layer: Node

func _process_modification_with_delta(delta: float) -> void:
	if is_instance_valid(layer):
		layer._solve_and_apply(delta)
