class_name Campaign2WorldEntityChunkPresenter
extends RefCounted
## Reconciles persistent CharacterState entities with disposable chunk visuals.
## The simulation owns identity and state; this service owns only presentation.

const HEX_RADIUS := HexGrid.DEFAULT_RADIUS_M
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CREATURE_ACTOR_SCRIPT = preload("res://scripts/presentation/creature_actor.gd")
const CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const WORLD_CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_world_character_registry.gd")

const CREATURE_MODEL_PATHS := {
	"sheep": "res://art/creatures/generated/Sheep.tscn",
	"cow": "res://art/creatures/quaternius/Cow.gltf",
	"bull": "res://art/creatures/quaternius/Bull.gltf",
	"horse": "res://art/creatures/quaternius/Horse.gltf",
	"donkey": "res://art/creatures/quaternius/Donkey.gltf",
	"alpaca": "res://art/creatures/quaternius/Alpaca.gltf",
	"wolf": "res://art/creatures/quaternius/Wolf.gltf",
	"fox": "res://art/creatures/quaternius/Fox.gltf",
	"deer": "res://art/creatures/quaternius/Deer.gltf",
	"stag": "res://art/creatures/quaternius/Stag.gltf",
	"husky": "res://art/creatures/quaternius/Husky.gltf",
	"shiba_inu": "res://art/creatures/quaternius/ShibaInu.gltf",
	"unicorn": "res://art/creatures/quaternius/Horse_White.gltf"
}

var character_registry: Campaign2CharacterDefinitionRegistry
var world_character_registry: Campaign2WorldCharacterRegistry
var _indexed_terrain_data: Campaign2WorldTerrainData


func _init() -> void:
	character_registry = CHARACTER_REGISTRY_SCRIPT.new()
	world_character_registry = WORLD_CHARACTER_REGISTRY_SCRIPT.new()


## Presents only entities whose anchor belongs to this chunk. The simulation's
## spatial index supplies candidates, so this never scans the world population.
func present_chunk(
	parent: Node3D,
	simulation: WorldSimulation,
	chunk: Vector2i,
	chunk_size: int = 24,
	actor_registry: Dictionary = {}
) -> Dictionary:
	if parent == null or simulation == null or chunk_size <= 0:
		return {"ok": false, "reason": "invalid_presentation_context"}

	_ensure_world_placement_index(simulation)
	var scene_tree := parent.get_tree()
	var existing_npcs: Dictionary = {}
	var existing_creatures: Dictionary = {}
	if scene_tree != null:
		for actor in scene_tree.get_nodes_in_group("campaign2_npc"):
			var character_id := str(actor.get_meta("campaign2_npc_id", ""))
			if not character_id.is_empty():
				existing_npcs[character_id] = actor
		for actor in scene_tree.get_nodes_in_group("creature_actors"):
			var actor_state: Variant = actor.get("simulation_state")
			if actor_state is CharacterState:
				existing_creatures[(actor_state as CharacterState).id] = actor

	var created_characters := 0
	var created_creatures := 0
	var rebound_presentations := 0
	for character_id in simulation.get_character_ids_in_spatial_chunk(chunk):
		var state := simulation.get_character(character_id)
		if state == null or _chunk_for_hex(state.axial, chunk_size) != chunk:
			continue
		if state.id == simulation.player_character_id:
			continue
		# Location-owned presentations are already authoritative in the shared
		# actor map. Do not create a second streamed visual for the same stable ID
		# (notably the Farmstead dire wolf, which is intentionally not a streamed
		# CreatureActor). Streamed actors are still reconciled by the group scans.
		var registered_actor: Variant = actor_registry.get(state.id)
		if (
			registered_actor is Node3D
			and is_instance_valid(registered_actor)
			and registered_actor.is_inside_tree()
			and not bool(registered_actor.get_meta("campaign2_streamed_entity", false))
		):
			continue
		var world_position := HexGrid.axial_to_world(state.axial, HEX_RADIUS)
		if state.race == "animal":
			if existing_creatures.has(state.id):
				var existing_creature: Node3D = existing_creatures[state.id]
				if _rebind_streamed_actor(existing_creature, parent, world_position, state):
					_register_actor_presentation(actor_registry, state.id, existing_creature)
					rebound_presentations += 1
				continue
			var creature_actor := _create_creature_actor(parent, state, world_position)
			if creature_actor != null:
				_register_actor_presentation(actor_registry, state.id, creature_actor)
				created_creatures += 1
			continue

		if not _is_overworld_npc(state):
			continue
		if existing_npcs.has(state.id):
			var existing_npc: Node3D = existing_npcs[state.id]
			if _rebind_streamed_actor(existing_npc, parent, world_position, state):
				_register_actor_presentation(actor_registry, state.id, existing_npc)
				rebound_presentations += 1
			continue
		var npc_definition := character_registry.get_npc_definition(state.id)
		if npc_definition.is_empty():
			# Dynamic quest actors have no authored placement/definition entry.
			# Their registered CharacterState is still enough to rebuild a generic
			# human presentation; the quest system remains the owner of their state.
			if not state.tags.has("quest_actor") and not state.tags.has("persistent_world_actor"):
				continue
			npc_definition = {
				"id": state.id,
				"name": state.display_name,
				"appearance": {
					"gender_presentation": state.gender_presentation
				}
			}
		npc_definition["id"] = state.id
		var actor := CHARACTER_ACTOR_FACTORY.create_settlement_actor(npc_definition, world_position, state)
		if actor == null:
			continue
		_apply_npc_metadata(actor, npc_definition, state.id)
		parent.add_child(actor)
		_register_actor_presentation(actor_registry, state.id, actor)
		created_characters += 1

	return {
		"ok": true,
		"created_characters": created_characters,
		"created_creatures": created_creatures,
		"rebound_presentations": rebound_presentations
	}


func _ensure_world_placement_index(simulation: WorldSimulation) -> void:
	var terrain_data := simulation.world_cell_loader.terrain_data
	if terrain_data == null or terrain_data == _indexed_terrain_data:
		return
	var result: Dictionary = world_character_registry.rebuild_placement_index(terrain_data)
	if not bool(result.get("ok", false)):
		push_warning("World entity presentation placement index is incomplete: %s" % result.get("errors", []))
	_indexed_terrain_data = terrain_data


func _is_overworld_npc(state: CharacterState) -> bool:
	var placement := world_character_registry.get_placement(state.id)
	if placement.is_empty():
		return state.tags.has("quest_actor") or state.tags.has("persistent_world_actor")
	var source := str(placement.get("primary_source", ""))
	return source.begins_with("settlement:")


func _chunk_for_hex(hex: Vector2i, chunk_size: int) -> Vector2i:
	return Vector2i(
		floori(float(hex.x) / float(chunk_size)),
		floori(float(hex.y) / float(chunk_size))
	)


func _rebind_streamed_actor(
	actor: Node3D,
	parent: Node3D,
	world_position: Vector3,
	state: CharacterState = null
) -> bool:
	if not is_instance_valid(actor) or not bool(actor.get_meta("campaign2_streamed_entity", false)):
		return false
	if actor.get_parent() != parent:
		actor.reparent(parent)
	actor.position = world_position
	var creature_actor := actor as CreatureActor
	if creature_actor != null and state != null:
		creature_actor.axial_hex = state.axial
		creature_actor.rotation.y = deg_to_rad(float(2 - state.facing_direction) * 60.0)
	return true


func _create_creature_actor(parent: Node3D, state: CharacterState, world_position: Vector3) -> Node3D:
	var creature_kind := state.creature_kind.to_lower()
	if not CREATURE_MODEL_PATHS.has(creature_kind):
		return null
	var placement := world_character_registry.get_animal_placement(state.id)
	var actor := CREATURE_ACTOR_SCRIPT.new() as CreatureActor
	actor.name = str(placement.get("creature_id", state.id))
	actor.creature_kind = creature_kind
	actor.behaviour = str(placement.get("behaviour", "passive_wildlife")) if not placement.is_empty() else ("predator" if state.temperament == "predator" else ("farm" if state.temperament == "domestic" else "passive_wildlife"))
	actor.model_scale = float(placement.get("scale", 1.0))
	var authored_asset_path := str(placement.get("asset_path", "")).strip_edges()
	var authored_asset := str(placement.get("asset", "")).strip_edges()
	if not authored_asset_path.is_empty():
		actor.model_path = authored_asset_path
	elif not authored_asset.is_empty():
		actor.model_path = "res://art/creatures/quaternius/%s" % authored_asset
	elif not placement.is_empty():
		actor.model_path = "res://art/creatures/quaternius/%s.gltf" % creature_kind.capitalize()
	else:
		actor.model_path = str(CREATURE_MODEL_PATHS[creature_kind])
	actor.dialogue_id = str(placement.get("dialogue_id", ""))
	actor.unicorn_horn_enabled = creature_kind == "unicorn"
	actor.axial_hex = state.axial
	actor.simulation_state = state
	actor.position = world_position
	actor.rotation.y = deg_to_rad(float(2 - state.facing_direction) * 60.0)
	actor.set_meta("campaign2_entity_id", state.id)
	actor.set_meta("campaign2_streamed_entity", true)
	actor.add_to_group("creature_actors")
	parent.add_child(actor)
	return actor


func _register_actor_presentation(actor_registry: Dictionary, character_id: String, actor: Node3D) -> void:
	if character_id.is_empty() or not is_instance_valid(actor):
		return
	var current: Variant = actor_registry.get(character_id)
	if current == actor:
		return
	if current is Node3D and is_instance_valid(current):
		# A location-owned actor with the same stable ID is still authoritative
		# for its current presentation; never silently replace it.
		return
	actor_registry[character_id] = actor
	actor.tree_exiting.connect(func() -> void:
			if actor_registry.get(character_id) == actor:
				actor_registry.erase(character_id)
		, CONNECT_ONE_SHOT)


func _apply_npc_metadata(actor: Node3D, definition: Dictionary, character_id: String) -> void:
	actor.set_meta("campaign2_npc_id", character_id)
	actor.set_meta("campaign2_streamed_npc", true)
	actor.set_meta("campaign2_streamed_entity", true)
	actor.set_meta("dialogue_id", str(definition.get("dialogue_id", "")))
	actor.set_meta("faction_id", str(definition.get("faction_id", "")))
	actor.set_meta("side", str(definition.get("side", "neutral")))
	actor.set_meta("title", str(definition.get("title", "")))
	actor.set_meta("class_levels", definition.get("class_levels", []))
	actor.set_meta("skill_picks", definition.get("skill_picks", []))
	actor.set_meta("quest_hooks", definition.get("quest_hooks", []))
	actor.add_to_group("campaign2_npc")
