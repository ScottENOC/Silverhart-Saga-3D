extends SceneTree
## Extracts Ara's own fist from the sword clip as rig-agnostic data.
##
## For every finger bone that the clip poses, writes delta = rest_rotation^-1 * posed_rotation (a rotation in the
## bone's own local frame). Applying a delta on another rig is rest * delta, so it works wherever the finger bones
## have the same names, whatever their rest orientation. Run after the carrier is imported:
##   godot --headless --path . --script res://tools/review/extract_ara_grip_pose.gd
## and keep the output as data/posing/ara_grip_pose.json.

const CARRIER := "res://art/characters/ara_runtime/ara_person_benchmark.glb"
const CLIP := "Sword idle (guard)"
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const OUTPUT := "res://data/posing/ara_grip_pose.json"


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


func _run() -> void:
	await process_frame
	var root: Node = (load(CARRIER) as PackedScene).instantiate()
	get_root().add_child(root)
	var player := _find(root, "AnimationPlayer") as AnimationPlayer
	var skeleton := _find(root, "Skeleton3D") as Skeleton3D
	player.play(CLIP)
	player.pause()
	player.seek(0.0, true)
	player.advance(0.0)
	var result := {"_note": "Rotation deltas (x, y, z, w) in each finger bone's local frame: rest^-1 * posed. Posed = Ara's '%s' at t=0, where both hands are closed in a fist. Applied on another rig as rest * delta. Bone names are without the side prefix, e.g. 'HandIndex2'. The 4th bone of each finger is an end bone and is not posed." % CLIP, "source_clip": CLIP, "right": {}, "left": {}}
	var worst_side_difference := 0.0
	for side in ["Right", "Left"]:
		for finger in FINGERS:
			for joint in range(1, 4):
				var bone_name := "%sHand%s%d" % [side, finger, joint]
				var index := skeleton.find_bone(bone_name)
				var rest := skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
				var posed := skeleton.get_bone_pose_rotation(index)
				var delta := rest.inverse() * posed
				result[side.to_lower()]["Hand%s%d" % [finger, joint]] = [snappedf(delta.x, 0.000001), snappedf(delta.y, 0.000001), snappedf(delta.z, 0.000001), snappedf(delta.w, 0.000001)]
	for key in result["right"]:
		var a: Array = result["right"][key]
		var b: Array = result["left"][key]
		worst_side_difference = maxf(worst_side_difference, rad_to_deg(Quaternion(a[0], a[1], a[2], a[3]).angle_to(Quaternion(b[0], b[1], b[2], b[3]))))
	print("extracted %d finger joints per hand; largest left/right difference %.2f deg" % [result["right"].size(), worst_side_difference])
	var file := FileAccess.open("res://grip_out.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "  "))
	file.close()
	quit()
