extends SceneTree

const SETTLEMENT = preload("res://data/settlements/hollowmere/settlement_definition.gd")
const BUILDINGS = preload("res://data/settlements/hollowmere/buildings.gd")
const ROUTES = preload("res://data/settlements/hollowmere/routes.gd")
const BRIDGES = preload("res://data/settlements/hollowmere/bridges.gd")
const PROPS = preload("res://data/settlements/hollowmere/props.gd")
const AGRICULTURE = preload("res://data/settlements/hollowmere/agriculture.gd")
const PLACEMENTS = preload("res://data/settlements/hollowmere/placements.gd")
const ENCOUNTER = preload("res://scripts/simulation/hollowmere_encounter.gd")
const FARM_WOLVES = preload("res://scripts/simulation/farm_wolves_quest.gd")

func _initialize() -> void:
	assert(SETTLEMENT.SETTLEMENT_ID == "hollowmere")
	assert(SETTLEMENT.COORDINATE_SYSTEM == "campaign2_local_axial_qr")
	assert(SETTLEMENT.WORLD_REFERENCE_HEX == Vector2i(8, 24), "Hollowmere reference point must remain in campaign axial world coordinates")

	assert(BUILDINGS.BUILDINGS.size() == 8, "All eight authored Hollowmere buildings must remain in the building data module")
	var building_ids: Dictionary = {}
	for building in BUILDINGS.BUILDINGS:
		var id := String(building.get("id", ""))
		assert(not id.is_empty() and not building_ids.has(id), "Building IDs must be stable and unique")
		building_ids[id] = true
		assert(building.get("center") is Vector2i and building.get("door") is Vector2i, "Building footprint and entrance must use axial world coordinates")

	assert(ROUTES.PRESENTATION_ROUTES.size() == 13, "All authored presentation routes must remain present")
	assert(ROUTES.FARMYARD_CENTRELINE.front() == SETTLEMENT.FARMHOUSE_DOOR)
	assert(ROUTES.FARMYARD_CENTRELINE.back() == SETTLEMENT.FARM_BARN_DOOR)
	assert(BRIDGES.BRIDGE_PRESENTATION.parts.size() == 9)

	var plot_route: Dictionary = {}
	for route in ROUTES.PRESENTATION_ROUTES:
		if String(route.get("id", "")) == "PlayerCottagePlotAccess":
			plot_route = route
	assert(not plot_route.is_empty(), "The source player-cottage plot access route must be presented")
	assert(plot_route.get("points", []) == ROUTES.PLAYER_COTTAGE_PLOT_CENTRELINE,
		"The cottage plot route must preserve the source's eight-cell L-shaped path")
	assert(ROUTES.PLAYER_COTTAGE_PLOT_CENTRELINE.front() == Vector2i(8, 24))
	assert(ROUTES.PLAYER_COTTAGE_PLOT_CENTRELINE.back() == Vector2i(13, 27))
	var plot_marker: Dictionary = {}
	for prop in PROPS.WAYFINDING_PROPS:
		if String(prop.get("id", "")) == "PlayerCottagePlotMarker":
			plot_marker = prop
	assert(not plot_marker.is_empty(), "The source building_plot marker must have a 3D presentation")
	assert(plot_marker.get("anchor", Vector2i.ZERO) == Vector2i(13, 27),
		"The cottage plot marker must remain on the source-authored hex")

	assert(PROPS.LANDMARK_PROPS.size() == 2 and PROPS.QUEST_PROPS.size() == 2 and PROPS.WAYFINDING_PROPS.size() == 2)
	assert(AGRICULTURE.FARM_FIELDS.size() == 3 and AGRICULTURE.FARM_CROP_ROWS.size() == 17 and AGRICULTURE.FARM_FENCES.size() == 2)

	# Only characters who actually belong in the opening settlement receive
	# Hollowmere starts. Other companions wait for their recruitment regions.
	assert(PLACEMENTS.CHARACTER_STARTS.has("wren_talbot"), "Starting party member Wren must be present")
	assert(not PLACEMENTS.CHARACTER_STARTS.has("reyna_fletcher"), "Reyna belongs at Old Mac's Farmstead, not in Hollowmere's opening placements")
	assert(PLACEMENTS.CHARACTER_STARTS["wren_talbot"] == Vector2i(-2, 1))
	assert(PLACEMENTS.CHARACTER_STARTS["garrick_holt"] == Vector2i(1, -2), "Garrick starts inside the tavern at his authored opening placement")
	assert(PLACEMENTS.OLD_MAC_START_HEX == Vector2i(1, 194), "Old Mac must use his canonical Farmstead world placement")
	assert(PLACEMENTS.OLD_MAC_RESCUE_DESTINATION_HEX == Vector2i(2, 194), "The rescued child must be delivered beside Old Mac at the canonical Farmstead")
	assert(PLACEMENTS.REYNA_SHELTER_HEX == Vector2i(16, 198), "Reyna's shelter must use the Farmstead world coordinate frame")
	assert(PLACEMENTS.MISSING_CHILD_START_HEX == PLACEMENTS.REYNA_SHELTER_HEX)
	assert(PLACEMENTS.REYNA_CLUE_HEX == Vector2i(11, 197), "Reyna's clue must use the Farmstead world coordinate frame")
	assert(PLACEMENTS.FARMSTEAD_DIRE_WOLF_HEX == Vector2i(19, 194), "The farmstead dire wolf must remain at its authored offset from Old Mac")
	assert(PLACEMENTS.OLD_MAC_RESCUE_DESTINATION_HEX - PLACEMENTS.OLD_MAC_START_HEX == Vector2i(1, 0))
	assert(PLACEMENTS.REYNA_SHELTER_HEX - PLACEMENTS.OLD_MAC_START_HEX == Vector2i(15, 4))
	assert(PLACEMENTS.REYNA_CLUE_HEX - PLACEMENTS.OLD_MAC_START_HEX == Vector2i(10, 3))
	assert(PLACEMENTS.FARMSTEAD_DIRE_WOLF_HEX - PLACEMENTS.OLD_MAC_START_HEX == Vector2i(18, 0))
	assert(PLACEMENTS.FARM_WOLF_DEN_HEX == Vector2i(-59, 204), "Farm quest must use the source-authored global wolf-den coordinate")
	assert(PLACEMENTS.FARM_WOLF_SPAWN_OFFSETS.size() == 3)
	assert(PLACEMENTS.SHAKEDOWN_SOLDIER_WAIT_HEXES.size() == 3)
	assert(PLACEMENTS.SHAKEDOWN_SOLDIER_INTERIOR_PREFERRED_HEXES.size() == 3)
	assert(PLACEMENTS.SHAKEDOWN_SOLDIER_INTERIOR_FALLBACK_HEXES.size() == 5)
	assert(PLACEMENTS.SHAKEDOWN_SOLDIER_WAIT_HEXES.size() == ENCOUNTER.ENEMY_IDS.size(),
		"Every shakedown soldier needs an authored outside destination")
	assert(PLACEMENTS.SHAKEDOWN_SOLDIER_INTERIOR_PREFERRED_HEXES.size() == ENCOUNTER.ENEMY_IDS.size(),
		"Every shakedown soldier needs an authored preferred interior destination")
	assert(PLACEMENTS.FARM_WOLF_SPAWN_OFFSETS.size() == FARM_WOLVES.WOLF_IDS.size(),
		"Every farm-quest wolf needs an authored formation offset")
	var animal_ids: Dictionary = {}
	for animal_placement in PLACEMENTS.FARM_ANIMALS + PLACEMENTS.WILDERNESS_ANIMALS:
		var animal_id := String(animal_placement.get("id", ""))
		assert(not animal_id.is_empty() and not animal_ids.has(animal_id), "Authored animal IDs must be unique")
		assert(animal_placement.get("hex") is Vector2i, "Every authored animal must have an axial placement")
		animal_ids[animal_id] = true
	assert(not PLACEMENTS.CHARACTER_STARTS.has("ser_aldric_thorne"))
	assert(not PLACEMENTS.CHARACTER_STARTS.has("nix_sharpear"))
	assert(not PLACEMENTS.CHARACTER_STARTS.has("warlord_grukk_ironhide"))
	assert(not PLACEMENTS.CHARACTER_STARTS.has("mirabel_quill"))
	assert(not PLACEMENTS.CHARACTER_STARTS.has("fenn_oakheart"))
	assert(not PLACEMENTS.CHARACTER_STARTS.has("brother_alden"))
	assert(not PLACEMENTS.CHARACTER_STARTS.has("snik_fangtooth"))
	assert(PLACEMENTS.DEFERRED_COMPANIONS.size() == 8, "Non-local companions must not be assigned fabricated Hollowmere starts")
	assert(PLACEMENTS.DEFERRED_COMPANIONS.get("reyna_fletcher", "") == "placed_at_old_mac_farmstead", "Reyna is authored at Old Mac’s Farmstead, not in Hollowmere")
	# Validate Hollowmere's model-backed characters through the unified
	# character-definition registry, not by maintaining a second NPC roster.
	var character_registry := Campaign2CharacterDefinitionRegistry.new()
	assert(character_registry.validation_errors.is_empty(), "Unified character registry must validate before checking Hollowmere placements: " + str(character_registry.validation_errors))
	var hollowmere_model_count := 0
	for character_id in character_registry.character_ids():
		var profile: Dictionary = character_registry.get_character(character_id)
		if String(profile.get("model_id", "")).is_empty():
			continue
		hollowmere_model_count += 1
		assert(PLACEMENTS.CHARACTER_STARTS.has(character_id) or PLACEMENTS.DEFERRED_COMPANIONS.has(character_id),
			"Every model-backed Hollowmere character must be explicitly placed locally or deferred: " + character_id)
	assert(hollowmere_model_count > 0, "Unified character registry must expose the model-backed Hollowmere NPC population")
	for companion_id in PLACEMENTS.DEFERRED_COMPANIONS:
		assert(not PLACEMENTS.CHARACTER_STARTS.has(companion_id), "Deferred companions cannot also have local coordinates")

	print("Hollowmere modular settlement data tests passed.")
	quit(0)
