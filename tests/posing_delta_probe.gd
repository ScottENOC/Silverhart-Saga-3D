extends Node
## Test helper: remembers the engine's frame time so a test can check it is running at a fixed frame rate.

var delta_seen := 0.0


func _process(delta: float) -> void:
	delta_seen = delta
