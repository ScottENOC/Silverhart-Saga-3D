extends SceneTree

const LOCATION_DEFINITION = preload("res://data/world/locations/hollowmere.gd")
const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	# Keep the parent outside the active SceneTree: this verifies composition
	# and dependency injection without starting the full campaign presentation.
	var parent := Node.new()
	var simulation := WorldSimulation.new()
	var hud := CampaignHUD.new()
	var definition_instance: RefCounted = LOCATION_DEFINITION.new()
	var definition: Dictionary = definition_instance.get_script().get_script_constant_map().get("DEFINITION", {})
	var result: Dictionary = LOCATION_LOADER.load_location(
		parent,
		definition,
		simulation,
		{},
		{},
		hud
	)
	assert(bool(result.get("ok", false)), "The authored Hollowmere components should compose successfully.")

	var components: Dictionary = result.get("components", {})
	var tavern: Node = components.get("interior_controller")
	var stream := components.get("regional_terrain_stream") as Campaign2CampaignTerrainStream
	assert(tavern != null, "HollowTankard should be present in the location composition.")
	assert(stream != null, "The campaign terrain stream should be present in the location composition.")
	assert(tavern.has_method("get_actor_presentation_registry"), "The location actor owner should publish its registry through the generic protocol.")

	var actor_registry: Dictionary = tavern.call("get_actor_presentation_registry")
	actor_registry["composition_probe"] = "shared"
	assert(stream.actor_presentation_registry.get("composition_probe") == "shared", "The actual campaign stream must receive the exact live actor registry owned by the location.")

	parent.free()
	hud.free()
	simulation.free()
	print("Campaign location actor registry composition test passed.")
	quit(0)
