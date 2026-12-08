extends SceneTree

const ASSEMBLER = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var assembled: Dictionary = ASSEMBLER.assemble({
		"skeletonBoneNames": PackedStringArray(["Spine", "LeftArm", "Head"]),
		"targetBindIndices": PackedInt32Array([0, 1, 2]),
		"jointPositions": {
			"upperleg01.L____head": [0.0, 0.0, 0.0],
			"upperleg01.R____head": [0.0, 0.0, 0.0],
			"neck01____head": [0.0, 2.0, 0.0],
			"upperarm01.L____head": [1.0, 1.0, 0.0],
			"upperarm01.R____head": [-1.0, 1.0, 0.0],
			"chest.R____tail": [-0.4, 0.6, 0.5]
		},
		"bodyVariant": "female",
		"surfaces": [
			{
				"meshName": "Body",
				"surfaceName": "Anatomy",
				"materialName": "Skin_Anatomy",
				"coords": PackedFloat32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]),
				"normals": PackedFloat32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]),
				"faceSizes": PackedByteArray([3]),
				"faceVerts": PackedInt32Array([0, 1, 2]),
				"influencesPerVertex": 4,
				"skeletonBoneIndices": PackedInt32Array([
					0, 0, 0, 0,
					1, 1, 1, 1,
					2, 2, 2, 2
				]),
				"weights": PackedFloat32Array([
					1, 0, 0, 0,
					1, 0, 0, 0,
					1, 0, 0, 0
				])
			},
			{
				"meshName": "SkinDetails",
				"surfaceName": "Details",
				"materialName": "Skin Details",
				"coords": PackedFloat32Array([0.01, 0, 0, 0.02, 0, 0, 0.03, 0, 0]),
				"normals": PackedFloat32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]),
				"faceSizes": PackedByteArray([3]),
				"faceVerts": PackedInt32Array([0, 1, 2])
			},
			{
				"meshName": "Piercing_Nipple_L_Bar",
				"surfaceName": "Piercing",
				"materialName": "ara_piercing_silver",
				"coords": PackedFloat32Array([0.4, 0.5, 0.3, 0.6, 0.5, 0.3, 0.5, 0.6, 0.3]),
				"normals": PackedFloat32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]),
				"faceSizes": PackedByteArray([3]),
				"faceVerts": PackedInt32Array([0, 1, 2])
			}
		]
	})
	assert(assembled.get("ok", false), String(assembled.get("error", "body surface assembly failed")))
	var surface: Dictionary = assembled.surface
	var regions: PackedByteArray = surface.regions
	assert(Array(regions.slice(0, 3)) == [2, 4, 0])
	assert(Array(regions.slice(3, 6)) == [2, 2, 2])
	assert(Array(regions.slice(6, 9)) == [2, 2, 2])
	var piercing_faces: PackedInt32Array = surface.piercing_face_indices
	assert(Array(piercing_faces) == [2])
	var left_chest: Array = surface.joint_positions["chest.L____tail"]
	assert(absf(left_chest[0] - 0.5) < 0.000001)
	assert(absf(left_chest[1] - 0.5333333) < 0.000001)
	assert(absf(left_chest[2] - 0.3) < 0.000001)
	assert(surface.skin_source.has("weights"))
	print("ARA_NATIVE_BODY_SURFACE_ASSEMBLY_OK")
	quit(0)
