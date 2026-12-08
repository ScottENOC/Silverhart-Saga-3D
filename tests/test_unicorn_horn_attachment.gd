extends SceneTree

const HORN = preload("res://scripts/presentation/unicorn_horn_attachment.gd")

func _initialize() -> void:
	var model_root := Node3D.new()
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("Head")
	model_root.add_child(skeleton)
	assert(HORN.attach_to_head(model_root), "The unicorn horn should attach when the horse Head bone exists")
	var attachment := skeleton.get_node_or_null("UnicornHornAttachment") as BoneAttachment3D
	assert(attachment != null, "The horn must be parented to the animated Head bone")
	assert(attachment.bone_name == &"Head", "The horn must follow the imported horse Head bone")
	var horn := attachment.get_node_or_null("SpiralIvoryHorn") as MeshInstance3D
	assert(horn != null and horn.mesh is ArrayMesh, "The unicorn horn must be a generated mesh")
	assert(horn.mesh.get_surface_count() == 1, "The spiral horn must be one coherent surface")
	assert(horn.mesh.surface_get_array_len(0) > 1000, "The horn must have enough geometry to retain its spiral shaping")
	var collar := attachment.get_node_or_null("GoldHornRoot") as MeshInstance3D
	assert(collar != null and collar.mesh is TorusMesh, "The horn should have a subtle metallic root collar")
	assert(HORN.attach_to_head(model_root), "Attaching twice must not duplicate the horn")
	assert(attachment.get_child_count() == 2, "The head attachment must contain exactly one horn and one collar")
	model_root.free()
	print("Unicorn horn attachment tests passed.")
	quit(0)
