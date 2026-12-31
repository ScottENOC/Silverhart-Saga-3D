extends SceneTree
## Canonical Wren runtime-generation benchmark, copied into both PR and base-dev.
## Uses the production NPC profile and bypasses prebake attachment so runtime work
## is measured explicitly rather than timing an unrelated random NPC outfit.
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const CAMPAIGN_CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const BODY_SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")
const GARMENT_GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const BODY_PATH := "res://art/characters/companions/wren.glb"
const PROFILE_PATH := "res://data/characters/hollowmere_npcs.json"
const EXPECTED_GARMENTS := ["bra", "briefs", "fatigue_shirt", "trousers", "leather_armor"]
const SUPPORTED_GARMENTS := ["corset", "bra", "bikini_top", "briefs", "lace_briefs", "fishnet_briefs", "skirt", "pants", "trousers", "shorts", "shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress", "leather_armor", "leather_cap"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var profile_file := FileAccess.open(PROFILE_PATH, FileAccess.READ)
	if profile_file == null:
		_fail("Could not read canonical NPC profile catalogue.")
		return
	var parsed: Variant = JSON.parse_string(profile_file.get_as_text())
	profile_file.close()
	if not parsed is Dictionary:
		_fail("Canonical NPC profile catalogue is invalid.")
		return
	var wren_profile: Dictionary = {}
	for candidate in parsed.get("characters", []):
		if candidate is Dictionary and String(candidate.get("game_id", "")) == "companion_wren_talbot":
			wren_profile = candidate
			break
	if wren_profile.is_empty():
		_fail("Canonical Wren NPC profile is missing.")
		return
	var allocation_started := Time.get_ticks_usec()
	var state: CharacterState = CAMPAIGN_CHARACTER_FACTORY.create_npc_state(
		"companion_wren_talbot", "Wren Talbot", Vector2i.ZERO, wren_profile, {}
	)
	state.tags.append("garment_fitting_supported")
	var allocation_ms := _elapsed_ms(allocation_started)
	var appearances: Dictionary = {}
	for slot_value in state.equipped_item_data:
		var item: Dictionary = state.equipped_item_data[slot_value]
		var visual := String(item.get("garment_visual", item.get("id", "")))
		var appearance: Dictionary = item.get("garment_appearance", {})
		# Equipped item data also contains weapons and other non-garment visuals.
		# Pass only canonical garment visuals to this garment-generation benchmark.
		if visual in SUPPORTED_GARMENTS:
			appearances[visual] = appearance
	var required_ids: Array[String] = []
	for visual in EXPECTED_GARMENTS:
		if not appearances.has(visual):
			_fail("Canonical Wren outfit is missing runtime appearance: " + visual)
			return
		required_ids.append(visual)

	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "WrenRuntimeBenchmark"
	actor.character_id = "companion_wren_talbot"
	actor.body_variant = "female"
	root.add_child(actor)
	var configure_started := Time.get_ticks_usec()
	if not actor.configure(BODY_PATH):
		_fail("Wren actor configure failed.")
		return
	await process_frame
	var configure_ms := _elapsed_ms(configure_started)
	actor.body_shape_signature = BODY_SHAPING.refresh_model(actor.model_root, "female", appearances)
	var generation_started := Time.get_ticks_usec()
	var result: Dictionary = GARMENT_GENERATOR.attach_equipped_garments(
		actor.model_root, "female", appearances
	)
	await process_frame
	var generation_ms := _elapsed_ms(generation_started)
	if not result.get("ok", false):
		_fail("Canonical Wren runtime garment generation failed: " + str(result.get("errors", result.get("error", "unknown"))))
		return
	var attachments: Dictionary = result.get("attachments", {})
	var missing: Array[String] = []
	for garment_id in required_ids:
		if not attachments.has(garment_id):
			missing.append(garment_id)
	if not missing.is_empty():
		_fail("Canonical Wren runtime generation omitted: " + ", ".join(missing))
		return
	print("WREN_STARTUP_COMPARISON " + JSON.stringify({
		"outfit_source": "canonical_hollowmere_npc_profile",
		"runtime_generation_only": true,
		"allocator_ms": allocation_ms,
		"configure_ms": configure_ms,
		"equipment_visuals_ms": generation_ms,
		"total_ms": allocation_ms + configure_ms + generation_ms,
		"equipped_garments": required_ids,
		"garment_mesh_counts": _mesh_counts(attachments),
		"generator_timings_ms": result.get("diagnostics", {}).get("timings_ms", {}),
		"interaction_diagnostics": result.get("diagnostics", {}).get("fabric_interaction", []),
		"geometry_diagnostics": result.get("diagnostics", {}).get("geometry", {})
	}))
	quit(0)

func _mesh_counts(attachments: Dictionary) -> Dictionary:
	var counts := {}
	for garment_variant in attachments:
		counts[String(garment_variant)] = attachments[garment_variant].size()
	return counts

func _elapsed_ms(started_usec: int) -> float:
	return float(Time.get_ticks_usec() - started_usec) / 1000.0

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
