class_name CampaignDynamicActorRestorer
extends RefCounted
## Rebuilds presentation actors for campaign-created CharacterState records.
## Authored starting actors and quest-owned special presentations remain owned by
## their existing world/quest restorers.

const CHARACTER_FACTORY := preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const MONSTER_FACTORY := preload("res://scripts/presentation/campaign_monster_actor_factory.gd")
const CREATURE_ACTOR := preload("res://scripts/presentation/creature_actor.gd")
const NPC_PROFILES := preload("res://scripts/simulation/procedural_npc_profile_factory.gd")
const CHARACTER_REGISTRY := preload("res://scripts/world/campaign2_character_definition_registry.gd")
const ANIMAL_MODEL_PATHS := {
	"alpaca": "res://art/creatures/quaternius/Alpaca.gltf",
	"bull": "res://art/creatures/quaternius/Bull.gltf",
	"cow": "res://art/creatures/quaternius/Cow.gltf",
	"deer": "res://art/creatures/quaternius/Deer.gltf",
	"donkey": "res://art/creatures/quaternius/Donkey.gltf",
	"fox": "res://art/creatures/quaternius/Fox.gltf",
	"horse": "res://art/creatures/quaternius/Horse.gltf",
	"husky": "res://art/creatures/quaternius/Husky.gltf",
	"shiba_inu": "res://art/creatures/quaternius/ShibaInu.gltf",
	"stag": "res://art/creatures/quaternius/Stag.gltf",
	"wolf": "res://art/creatures/quaternius/Wolf.gltf",
	"sheep": "res://art/creatures/generated/Sheep.tscn",
	"unicorn": "res://art/creatures/quaternius/Horse_White.gltf"
}


static func dynamic_character_ids(character_diffs: Dictionary, dynamic_records: Dictionary, baselines: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for key_variant in character_diffs.keys():
		var character_id := CHARACTER_REGISTRY.canonical_character_id(String(key_variant))
		var diff: Variant = character_diffs[key_variant]
		if not diff is Dictionary or not diff.get("__full_record", null) is Dictionary:
			continue
		if _is_streamed_runtime_owned_record(diff["__full_record"]):
			continue
		if baselines.has(character_id) or ids.has(character_id):
			continue
		ids.append(character_id)
	for key_variant in dynamic_records.keys():
		var character_id := CHARACTER_REGISTRY.canonical_character_id(String(key_variant))
		if baselines.has(character_id) or ids.has(character_id):
			continue
		if _is_streamed_runtime_owned_record(dynamic_records[key_variant]):
			continue
		ids.append(character_id)
	ids.sort()
	return ids


static func _is_streamed_runtime_owned_record(record: Variant) -> bool:
	if not record is Dictionary:
		return false
	var tags: Variant = record.get("tags", [])
	return tags is Array and tags.has("campaign2_streamed_npc")


static func restore(
	simulation: WorldSimulation,
	parent: Node3D,
	actors_by_id: Dictionary,
	character_diffs: Dictionary,
	dynamic_records: Dictionary,
	baselines: Dictionary,
	player_profile: Dictionary,
	position_for_hex: Callable
) -> Dictionary:
	if simulation == null or parent == null or position_for_hex.is_null():
		return {"ok": false, "reason": "missing_restore_dependency"}
	var registry := CHARACTER_REGISTRY.new()
	var created: Array[String] = []
	var skipped: Array[String] = []
	var errors: Array[String] = []
	var staged_actors: Dictionary = {}
	var existing_actors: Dictionary = {}
	for character_id in dynamic_character_ids(character_diffs, dynamic_records, baselines):
		var state := simulation.get_character(character_id)
		if state == null:
			errors.append("missing_character_state:%s" % character_id)
			continue
		if not state.alive:
			skipped.append(character_id)
			continue
		var existing := actors_by_id.get(character_id) as Node3D
		if is_instance_valid(existing):
			existing_actors[character_id] = existing
			continue
		var actor := _create_actor(state, registry, player_profile, position_for_hex.call(state.axial))
		if actor == null:
			errors.append("actor_creation_failed:%s" % character_id)
			continue
		actor.position = position_for_hex.call(state.axial)
		actor.rotation.y = deg_to_rad(float(state.facing_direction - 2) * 60.0)
		if not actor.has_meta("character_id"):
			actor.set_meta("character_id", character_id)
		actor.set_meta("campaign2_npc_id", character_id)
		actor.set_meta("ambient_enabled", false)
		if character_id == "missing_child_tessa":
			actor.scale = Vector3.ONE * 0.72
		staged_actors[character_id] = actor

	# Do not leave a half-restored presentation in the world. Build every required
	# actor first, then attach/update only after all creations have succeeded.
	if not errors.is_empty():
		for staged_variant in staged_actors.values():
			var staged := staged_variant as Node3D
			if is_instance_valid(staged):
				staged.free()
		return {"ok": false, "created": [], "skipped": skipped, "errors": errors}

	for character_id in existing_actors:
		var existing := existing_actors[character_id] as Node3D
		var existing_state := simulation.get_character(character_id)
		existing.position = position_for_hex.call(existing_state.axial)
		existing.rotation.y = deg_to_rad(float(existing_state.facing_direction - 2) * 60.0)
	for character_id in staged_actors:
		var actor := staged_actors[character_id] as Node3D
		parent.add_child(actor)
		actors_by_id[character_id] = actor
		created.append(character_id)
	return {"ok": true, "created": created, "skipped": skipped, "errors": []}


static func _create_actor(state: CharacterState, registry: Campaign2CharacterDefinitionRegistry, player_profile: Dictionary, world_position: Vector3) -> Node3D:
	if not state.creature_kind.is_empty():
		if not ANIMAL_MODEL_PATHS.has(state.creature_kind):
			return null
		var creature := CREATURE_ACTOR.new() as CreatureActor
		creature.name = state.id
		creature.creature_kind = state.creature_kind
		creature.behaviour = "predator" if state.temperament == "predator" else "passive_wildlife"
		creature.model_scale = 0.72 if state.creature_kind == "fox" else 0.78
		creature.model_path = String(ANIMAL_MODEL_PATHS[state.creature_kind])
		creature.unicorn_horn_enabled = state.creature_kind == "unicorn"
		creature.axial_hex = state.axial
		creature.simulation_state = state
		creature.position = world_position
		return creature

	var definition := registry.get_npc_definition(state.id)
	if not definition.is_empty():
		definition["id"] = state.id
		definition["name"] = state.display_name
		if String(definition.get("profile_kind", "")) == "monster_npc":
			return MONSTER_FACTORY.create_actor(state, String(definition.get("monster_type", state.race)))
		return CHARACTER_FACTORY.create_settlement_actor(definition, world_position, state)
	if state.race.to_lower() in ["goblin", "elite_goblin", "spider", "cave_spider", "dragon", "dragon_young", "wolf_rider_goblin", "troll", "ogre"]:
		return MONSTER_FACTORY.create_actor(state, state.race)

	var profile := NPC_PROFILES.create_profile(state.id, state.display_name, "villager")
	var params: Dictionary = profile.get("params", {})
	params["gender"] = 0 if state.gender_presentation.to_lower() in ["feminine", "female", "woman", "she/her"] else 1
	profile["params"] = params
	profile["race"] = state.race
	return CHARACTER_FACTORY.create_actor(state, world_position, false, player_profile, profile, "", "")
