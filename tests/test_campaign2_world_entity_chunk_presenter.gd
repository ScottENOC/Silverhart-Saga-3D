extends SceneTree

const ENTITY_PRESENTER = preload("res://scripts/presentation/campaign2_world_entity_chunk_presenter.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const CREATURE_ACTOR_SCRIPT = preload("res://scripts/presentation/creature_actor.gd")
const NPC_INTERACTION_SERVICE = preload("res://scripts/world/campaign_npc_interaction_service.gd")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var simulation := WorldSimulation.new()
	simulation.world_cell_loader.terrain_data = TERRAIN_DATA.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var npc := CharacterState.new("test_quest_actor", "Quest Actor", Vector2i(24, 0))
	npc.tags.append("quest_actor")
	var animal := AnimalCatalog.create_state("wolf", "animal_test_wolf", "Wolf", Vector2i(25, 0), 77)
	var location_animal := AnimalCatalog.create_state("wolf", "location_owned_wolf", "Location Wolf", Vector2i(26, 3), 78)
	simulation.register_character(player)
	simulation.register_character(npc)
	var animal_result: Dictionary = simulation.register_animal(animal)
	assert(bool(animal_result.get("ok", false)), "Persistent creature should register through the shared simulation registry.")
	var location_animal_result: Dictionary = simulation.register_animal(location_animal)
	assert(bool(location_animal_result.get("ok", false)), "Location-owned creature state should register through the shared simulation registry.")
	var actor_registry: Dictionary = {}
	var location_owned_actor := Node3D.new()
	location_owned_actor.name = "LocationOwnedWolf"
	root.add_child(location_owned_actor)
	actor_registry[location_animal.id] = location_owned_actor

	var old_chunk := Node3D.new()
	root.add_child(old_chunk)
	var new_chunk := Node3D.new()
	root.add_child(new_chunk)

	var npc_actor := Node3D.new()
	npc_actor.set_meta("campaign2_npc_id", npc.id)
	npc_actor.set_meta("campaign2_streamed_entity", true)
	npc_actor.add_to_group("campaign2_npc")
	old_chunk.add_child(npc_actor)

	# Move the authoritative animal state before presenting its destination chunk.
	# The existing visual must rebind all simulation-derived presentation fields.
	simulation.occupied_hexes.erase(animal.axial)
	animal.axial = Vector2i(27, 2)
	simulation.occupied_hexes[animal.axial] = animal.id
	animal.facing_direction = 4
	simulation._refresh_character_spatial_membership(animal)
	var creature_actor := CREATURE_ACTOR_SCRIPT.new() as CreatureActor
	creature_actor.simulation_state = animal
	creature_actor.model_path = "res://art/creatures/quaternius/Wolf.gltf"
	creature_actor.axial_hex = Vector2i(25, 0)
	creature_actor.rotation.y = 0.0
	creature_actor.set_meta("campaign2_streamed_entity", true)
	creature_actor.add_to_group("creature_actors")
	old_chunk.add_child(creature_actor)

	var presenter := ENTITY_PRESENTER.new()
	var result: Dictionary = presenter.present_chunk(new_chunk, simulation, Vector2i(1, 0), 24, actor_registry)
	assert(bool(result.get("ok", false)), "Shared chunk presentation should accept the authoritative simulation.")
	assert(actor_registry.get(location_animal.id) == location_owned_actor, "A location-owned actor must remain authoritative in the shared actor map.")
	assert(not location_owned_actor.is_queued_for_deletion(), "Chunk presentation must not retire a location-owned actor.")
	assert(int(result.get("created_creatures", 0)) == 0, "The presenter must not create a duplicate visual for a location-owned creature.")
	assert(int(result.get("rebound_presentations", 0)) == 2, "NPC and creature visuals should both be rebound from the old chunk.")
	assert(npc_actor.get_parent() == new_chunk, "Persistent NPC visual should transfer to its current owning chunk.")
	assert(creature_actor.get_parent() == new_chunk, "Persistent creature visual should transfer to its current owning chunk.")
	assert(String(creature_actor.get_meta("campaign2_entity_id", "")) == animal.id, "Streamed creature visuals must publish their stable entity ID.")
	assert(NPC_INTERACTION_SERVICE.actor_for(root.get_tree(), {}, animal.id) == creature_actor, "The shared actor lookup must resolve the actual chunk-presented creature visual by stable ID.")
	assert(NPC_INTERACTION_SERVICE.actor_for(root.get_tree(), {}, npc.id) == npc_actor, "The shared actor lookup must resolve the actual chunk-presented NPC visual by stable ID.")
	assert(npc_actor.position == HexGrid.axial_to_world(npc.axial, HexGrid.DEFAULT_RADIUS_M), "NPC visual should use its persistent logical position.")
	assert(creature_actor.position == HexGrid.axial_to_world(animal.axial, HexGrid.DEFAULT_RADIUS_M), "Creature visual should use its persistent logical position.")
	assert(creature_actor.axial_hex == animal.axial, "Rebound CreatureActor.axial_hex must match authoritative CharacterState.axial.")
	assert(is_equal_approx(creature_actor.rotation.y, deg_to_rad(float(2 - animal.facing_direction) * 60.0)), "Rebound CreatureActor facing must match authoritative CharacterState.facing_direction.")

	# Retire the entire chunk presentation, then rebuild from the same logical
	# states. Dynamic quest actors must not depend on a prior visual or authored
	# placement node to become visible again.
	new_chunk.queue_free()
	await process_frame
	var reloaded_chunk := Node3D.new()
	root.add_child(reloaded_chunk)
	var reload_result: Dictionary = presenter.present_chunk(reloaded_chunk, simulation, Vector2i(1, 0), 24, actor_registry)
	assert(bool(reload_result.get("ok", false)), "A reloaded chunk should reconcile persistent entities.")
	assert(int(reload_result.get("created_characters", 0)) == 1, "A dynamic quest actor should receive a fresh presentation after chunk reload.")
	assert(int(reload_result.get("created_creatures", 0)) == 1, "A streamed persistent creature should receive a fresh presentation after chunk reload.")
	assert(actor_registry.get(location_animal.id) == location_owned_actor, "Chunk reload must preserve the location-owned actor registration.")
	var reloaded_npc_found := false
	for actor in get_nodes_in_group("campaign2_npc"):
		if String(actor.get_meta("campaign2_npc_id", "")) == npc.id:
			reloaded_npc_found = true
	assert(reloaded_npc_found, "The reloaded dynamic quest actor visual should retain its stable logical ID.")

	# Presentation is disposable: a simulation round-trip must retain the same
	# logical NPC and creature IDs, positions, and chunk-index membership.
	var saved_state: Dictionary = simulation.to_dict()
	var restored := WorldSimulation.new()
	restored.world_cell_loader.terrain_data = TERRAIN_DATA.new()
	restored.load_dict(saved_state)
	var restored_npc := restored.get_character(npc.id)
	var restored_animal := restored.get_character(animal.id)
	assert(restored_npc != null, "Quest actor logical state must survive simulation save/load.")
	assert(restored_animal != null, "Creature logical state must survive simulation save/load.")
	assert(restored_npc.axial == npc.axial, "Quest actor position must survive simulation save/load.")
	assert(restored_animal.axial == animal.axial, "Creature position must survive simulation save/load.")
	var restored_chunk_ids := restored.get_character_ids_in_spatial_chunk(Vector2i(1, 0))
	assert(restored_chunk_ids.has(npc.id), "Restored spatial index must include the quest actor.")
	assert(restored_chunk_ids.has(animal.id), "Restored spatial index must include the creature.")

	reloaded_chunk.queue_free()
	old_chunk.queue_free()
	location_owned_actor.queue_free()
	await process_frame
	restored.free()
	simulation.free()
	print("Campaign 2 world entity chunk presenter tests passed.")
	quit(0)
