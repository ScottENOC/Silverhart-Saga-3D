extends SceneTree

const SPAWNER = preload("res://scripts/world/campaign_character_spawner.gd")
const PROFILE_FACTORY = preload("res://scripts/simulation/procedural_npc_profile_factory.gd")


func _initialize() -> void:
	var generated := PROFILE_FACTORY.create_profile("elder_nessa_wren", "Elder Nessa Wren", "villager")
	var generated_params: Dictionary = generated.get("params", {})
	if int(generated_params.get("gender", -1)) != 0:
		_fail("Supplemental named NPC identity must preserve its authored female gender.")
		return

	var simulation := WorldSimulation.new()
	var parent := Node3D.new()
	root.add_child(parent)
	var actor_by_id: Dictionary = {}
	var partial_profile := {
		"id": "mira_ashbrook_human_female",
		"name": "Mira Ashbrook",
		"race": "human",
		"gender": "female",
		"appearance": {"gender_presentation": "Feminine", "pronouns": "she/her"}
	}
	var actor := SPAWNER.spawn_character(
		simulation,
		parent,
		actor_by_id,
		{},
		{},
		"mira_ashbrook_human_female",
		"Mira Ashbrook",
		Vector2i.ZERO,
		Vector3.ZERO,
		false,
		"",
		partial_profile,
		"villager"
	)
	if actor == null:
		_fail("A partial authored NPC identity should still spawn through the shared character pipeline.")
		return
	var appearance_profile: Dictionary = actor.get_meta("appearance_profile", {})
	var appearance: Dictionary = appearance_profile.get("params", {})
	if int(appearance.get("gender", -1)) != 0:
		_fail("The generated Ara parameters must preserve the authored female identity.")
		return
	if String(appearance.get("hair", "")) != "bob01" or String(appearance.get("eyes", "")) != "brown":
		_fail("A partial identity profile must receive the deterministic authored appearance from the legacy identity index.")
		return
	if not actor_by_id.has("mira_ashbrook_human_female"):
		_fail("The shared spawner must register the actor under its stable character ID.")
		return

	print("CAMPAIGN_CHARACTER_SPAWNER_PROFILE_FALLBACK_TEST: PASS")
	parent.queue_free()
	simulation.free()
	quit(0)


func _fail(message: String) -> void:
	push_error("CAMPAIGN_CHARACTER_SPAWNER_PROFILE_FALLBACK_TEST: " + message)
	quit(1)
