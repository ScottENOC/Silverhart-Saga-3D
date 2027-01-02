extends SceneTree

const ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var state := CharacterState.new("w2_creature_factory_test", "Factory Wolf", Vector2i(3, -2))
	state.race = "animal"
	state.creature_kind = "wolf"
	state.temperament = "predator"
	state.facing_direction = 1
	var original_axial := state.axial
	var original_name := state.display_name

	var actor := ACTOR_FACTORY.create_creature_actor(state)
	assert(actor != null, "A registered supported creature must produce a presentation actor.")
	assert(actor is CreatureActor, "The W2 factory must return the shared CreatureActor type.")
	assert(actor.get_meta("character_id") == state.id, "Presentation identity must use the canonical character ID.")
	assert(actor.get_meta("campaign2_npc_id") == state.id, "Existing interaction lookup must retain the canonical ID.")
	assert(actor.simulation_state == state, "The actor must reference the authoritative state, not a copied state.")
	assert(actor.axial_hex == state.axial, "The factory must initialise the actor from authoritative placement.")
	assert(actor.creature_kind == "wolf", "The factory must preserve the registered creature kind.")
	assert(actor.behaviour == "predator", "Default behaviour must derive from authoritative creature state.")
	assert(actor.model_path == "res://art/creatures/quaternius/Wolf.gltf", "The factory must select the canonical wolf asset.")
	assert(state.axial == original_axial and state.display_name == original_name, "Presentation construction must not mutate authoritative character state.")
	actor.free()

	var authored := ACTOR_FACTORY.create_creature_actor(state, {
		"creature_id": "farmstead_dire_wolf",
		"asset_path": "res://art/creatures/quaternius/Wolf.gltf",
		"behaviour": "predator",
		"scale": 1.4,
		"dialogue_id": "farmstead_dire_wolf"
	})
	assert(authored != null, "Authored creature placement must use the same factory.")
	assert(authored.name == "farmstead_dire_wolf", "Authored presentation name must not replace canonical character identity metadata.")
	assert(authored.model_scale == 1.4, "Authored scale must be preserved.")
	assert(authored.dialogue_id == "farmstead_dire_wolf", "Authored dialogue metadata must be preserved.")
	authored.free()

	var unsupported := CharacterState.new("w2_unsupported_creature_test", "Unsupported", Vector2i.ZERO)
	unsupported.race = "animal"
	unsupported.creature_kind = "unknown_beast"
	assert(ACTOR_FACTORY.create_creature_actor(unsupported) == null, "Unknown creature kinds must fail closed rather than invent an asset.")
	print("Campaign character actor factory creature tests passed.")
	quit(0)
