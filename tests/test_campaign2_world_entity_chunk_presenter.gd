extends SceneTree

const ENTITY_PRESENTER = preload("res://scripts/presentation/campaign2_world_entity_chunk_presenter.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")


class FakeCreatureActor:
	extends Node3D
	var simulation_state: CharacterState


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
	simulation.register_character(player)
	simulation.register_character(npc)
	var animal_result: Dictionary = simulation.register_animal(animal)
	assert(bool(animal_result.get("ok", false)), "Persistent creature should register through the shared simulation registry.")

	var old_chunk := Node3D.new()
	root.add_child(old_chunk)
	var new_chunk := Node3D.new()
	root.add_child(new_chunk)

	var npc_actor := Node3D.new()
	npc_actor.set_meta("campaign2_npc_id", npc.id)
	npc_actor.set_meta("campaign2_streamed_entity", true)
	npc_actor.add_to_group("campaign2_npc")
	old_chunk.add_child(npc_actor)

	var creature_actor := FakeCreatureActor.new()
	creature_actor.simulation_state = animal
	creature_actor.set_meta("campaign2_streamed_entity", true)
	creature_actor.add_to_group("creature_actors")
	old_chunk.add_child(creature_actor)

	var presenter := ENTITY_PRESENTER.new()
	var result: Dictionary = presenter.present_chunk(new_chunk, simulation, Vector2i(1, 0), 24)
	assert(bool(result.get("ok", false)), "Shared chunk presentation should accept the authoritative simulation.")
	assert(int(result.get("rebound_presentations", 0)) == 2, "NPC and creature visuals should both be rebound from the old chunk.")
	assert(npc_actor.get_parent() == new_chunk, "Persistent NPC visual should transfer to its current owning chunk.")
	assert(creature_actor.get_parent() == new_chunk, "Persistent creature visual should transfer to its current owning chunk.")
	assert(npc_actor.position == HexGrid.axial_to_world(npc.axial, HexGrid.DEFAULT_RADIUS_M), "NPC visual should use its persistent logical position.")
	assert(creature_actor.position == HexGrid.axial_to_world(animal.axial, HexGrid.DEFAULT_RADIUS_M), "Creature visual should use its persistent logical position.")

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

	restored.free()
	simulation.free()
	print("Campaign 2 world entity chunk presenter tests passed.")
	quit(0)
