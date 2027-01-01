extends SceneTree

const CAMP_WORLD_PRESENTATION := preload("res://scripts/presentation/camp_world_presentation.gd")

const CAMP_ASSETS := [
	"res://art/environment/camp/canvas_backpack_bedroll.glb",
	"res://art/environment/camp/canvas_ridge_tent.glb",
	"res://art/environment/camp/cookware/cast-iron-skillet.glb",
]

var _failures := 0


func _initialize() -> void:
	# SceneTree._initialize runs before the root Window enters the tree.
	# Defer so imported Node3D global transforms are valid during inspection.
	call_deferred("_run_tests")


func _run_tests() -> void:
	for asset_path in CAMP_ASSETS:
		_test_imported_asset(asset_path)
	await _test_deferred_tent_deployment()
	if _failures > 0:
		push_error("%d camp prop asset assertion(s) failed." % _failures)
		quit(1)
		return
	print("Camp prop asset import tests passed.")
	quit(0)


func _test_imported_asset(asset_path: String) -> void:
	_check(ResourceLoader.exists(asset_path), "%s should be imported by Godot." % asset_path)
	var packed_scene := load(asset_path) as PackedScene
	_check(packed_scene != null, "%s should load as a PackedScene." % asset_path)
	if packed_scene == null:
		return
	var instance := packed_scene.instantiate()
	root.add_child(instance)
	var pending: Array[Node] = [instance]
	var mesh_count := 0
	var largest_extent := 0.0
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is MeshInstance3D and current.mesh != null:
			mesh_count += 1
			# Mesh AABBs are in mesh-local coordinates. Include imported node
			# transforms before checking real-world scale.
			var world_bounds: AABB = current.global_transform * current.get_aabb()
			var extent: Vector3 = world_bounds.size
			largest_extent = maxf(largest_extent, maxf(extent.x, maxf(extent.y, extent.z)))
		for child in current.get_children():
			pending.append(child)
	_check(mesh_count > 0, "%s should contain at least one imported mesh." % asset_path)
	var min_extent := 0.15
	var max_extent := 0.65
	if asset_path.contains("backpack"):
		min_extent = 0.30
		max_extent = 0.90
	elif asset_path.contains("canvas_ridge_tent"):
		min_extent = 3.0
		max_extent = 6.0
	_check(largest_extent >= min_extent and largest_extent <= max_extent, "%s should have plausible asset-specific metre-scale dimensions (largest extent: %.3f m; expected %.2f–%.2f m)." % [asset_path, largest_extent, min_extent, max_extent])
	print("Camp prop dimensions: %s = %.3f m max extent (%d meshes)." % [asset_path, largest_extent, mesh_count])
	instance.free()


func _test_deferred_tent_deployment() -> void:
	var presenter := CAMP_WORLD_PRESENTATION.new() as CampWorldPresentation
	root.add_child(presenter)
	presenter.present_camp(
		{"hex": Vector2i.ZERO, "position": Vector3.ZERO, "tent_offsets": [{"position": Vector3.ZERO}]},
		[{"tent_index": 0, "character_ids": ["player", "wren"]}],
		{"defer_camp_gear_setup": true}
	)
	var tent := presenter.get_node_or_null("InWorldCampsite/Tent_00") as Node3D
	_check(tent != null and not tent.visible, "A tent assigned to a companion setup chore must remain hidden until the chore completes.")
	await presenter.complete_gear_setup(0.0)
	_check(tent != null and tent.visible, "Completing the setup action must reveal the tent before sleep is selected.")
	presenter.free()


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
