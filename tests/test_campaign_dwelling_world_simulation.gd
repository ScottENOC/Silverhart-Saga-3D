extends SceneTree

const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const DWELLING_STATE = preload("res://scripts/simulation/campaign_dwelling_state.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := SIMULATION.new() as WorldSimulation
	root.add_child(simulation)
	simulation.campaign_dwellings.field_owned = true
	var player := CharacterState.new("player", "Player", Vector2i(16, 26))
	player.inventory.append("wood")
	player.gold = 20
	simulation.register_character(player)
	var world_change_count := 0
	simulation.dwelling_world_state_changed.connect(func(_result: Dictionary) -> void:
		world_change_count += 1
	)

	var fence_result: Dictionary = simulation.place_player_field_fence(16, 25)
	_check(bool(fence_result.get("ok", false)), "WorldSimulation must expose field fence placement")
	_check(simulation.campaign_dwellings.field_fences.size() == 1, "Fence placement must persist in CampaignDwellingState")
	_check(not player.inventory.has("wood"), "Each fence segment must consume one carried wood")
	_check(world_change_count == 1, "Successful fence placement must notify the world presentation")

	player.axial = Vector2i(17, 26)
	player.inventory.append("fruit")
	var tree_result: Dictionary = simulation.plant_player_field_apple_tree(17, 26)
	_check(bool(tree_result.get("ok", false)), "WorldSimulation must expose apple-tree planting")
	_check(simulation.campaign_dwellings.field_trees.size() == 1, "Orchard tree must persist in CampaignDwellingState")
	_check(not player.inventory.has("fruit"), "Planting must consume one carried fruit")
	_check(world_change_count == 2, "Successful planting must notify the world presentation")

	for segment in simulation.campaign_dwellings.field_boundary_segments():
		simulation.campaign_dwellings.field_fences[String(segment.id)] = segment.duplicate(true)
	player.axial = Vector2i(0, 18)
	var lamb_result: Dictionary = simulation.buy_player_field_lamb()
	_check(bool(lamb_result.get("ok", false)), "WorldSimulation must expose livestock purchase at Wick Hallow")
	_check(simulation.campaign_dwellings.field_livestock.size() == 1, "Purchased lamb must persist in the owned field")
	_check(player.gold == 0, "Buying a lamb must charge the source 20-gold price")
	_check(world_change_count == 3, "Successful livestock purchase must notify the world presentation")

	simulation.free()
	if failures > 0:
		push_error("%d dwelling world-simulation test(s) failed." % failures)
		quit(1)
		return
	print("Campaign dwelling world-simulation tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
