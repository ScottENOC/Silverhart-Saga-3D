extends SkeletonModifier3D
## Executes leg stepping after the Ara animation and before the final pose-anchor recorder.
var layer: Node

func _process_modification_with_delta(delta: float) -> void:
	if is_instance_valid(layer):
		layer._solve_and_apply(delta)
