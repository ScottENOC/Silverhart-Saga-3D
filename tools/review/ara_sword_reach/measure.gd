extends SceneTree
## Review measurement (not a test): can the LEFT arm hold a point on a sword hilt that the RIGHT hand carries
## through Ara's one-handed sword clips? Run after the carrier is imported:
##   godot --headless --path . --script res://tools/review/ara_sword_reach/measure.gd
##
## Crude by design: the repo has no sword model, so the hilt axis is taken as the right forearm's direction (the
## blade roughly in line with the forearm), the grip point is a given distance below the right wrist along it, and
## "comfortable reach" is 97% of the left arm's length so the elbow is never locked straight. It measures only the
## distance from the left shoulder, not elbow limits or collisions, so it is an upper bound on feasibility.

const CARRIER := "res://art/characters/ara_runtime/ara_person_benchmark.glb"
const CLIPS := ["Sword idle (guard)", "Sword slash", "Sword block"]
const GRIP_OFFSETS := [0.0, 0.05, 0.10, 0.15]
const SAMPLES := 40


func _find(node: Node, class_name_value: String) -> Node:
	if node.get_class() == class_name_value:
		return node
	for child in node.get_children():
		var found := _find(child, class_name_value)
		if found != null:
			return found
	return null


func _initialize() -> void:
	call_deferred("_run")


func _pose(skeleton: Skeleton3D, bone: String) -> Transform3D:
	return skeleton.get_bone_global_pose(skeleton.find_bone(bone))


func _run() -> void:
	await process_frame
	var root: Node = (load(CARRIER) as PackedScene).instantiate()
	get_root().add_child(root)
	var player := _find(root, "AnimationPlayer") as AnimationPlayer
	var skeleton := _find(root, "Skeleton3D") as Skeleton3D
	var reach := _pose(skeleton, "LeftArm").origin.distance_to(_pose(skeleton, "LeftForeArm").origin) + _pose(skeleton, "LeftForeArm").origin.distance_to(_pose(skeleton, "LeftHand").origin)
	print("left arm reach on the carrier: %.3f m" % reach)
	for clip in CLIPS:
		var animation := player.get_animation(clip)
		player.play(clip)
		player.pause()
		print("%s (%.1fs):" % [clip, animation.length])
		for offset in GRIP_OFFSETS:
			var worst := 0.0
			var out_of_reach := 0
			var nearest := INF
			var farthest := 0.0
			for k in range(SAMPLES + 1):
				player.seek(animation.length * float(k) / float(SAMPLES), true)
				player.advance(0.0)
				var wrist := _pose(skeleton, "RightHand").origin
				var axis := (wrist - _pose(skeleton, "RightForeArm").origin).normalized()
				var grip: Vector3 = wrist - axis * float(offset)
				var distance := _pose(skeleton, "LeftArm").origin.distance_to(grip)
				nearest = minf(nearest, distance)
				farthest = maxf(farthest, distance)
				var over := distance - reach * 0.97
				if over > 0.0:
					out_of_reach += 1
					worst = maxf(worst, over)
			print("   grip %.2f m below the right wrist: shoulder-to-grip %.2f..%.2f m, %d%% of frames out of comfortable reach (worst %.0f cm over)" % [offset, nearest, farthest, int(100.0 * float(out_of_reach) / float(SAMPLES + 1)), worst * 100.0])
	quit()
