extends Node3D

const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")
const CAMPAIGN_SAVE_SCHEMA = preload("res://scripts/save/campaign_save_schema.gd")
const STARTING_LOCATION = preload("res://data/world/locations/hollowmere.gd")
const CHARACTER_CREATOR_SCRIPT = preload("res://scripts/ui/player_character_creator.gd")
const CAMPAIGN_HUD_SCRIPT = preload("res://scripts/ui/campaign_hud.gd")
const CAMPAIGN_COORDINATOR_SCRIPT = preload("res://scripts/campaign/campaign_coordinator.gd")
const MULTISTORY_RUNTIME_HOST_SCRIPT = preload("res://scripts/world/campaign2_multistory_runtime_host.gd")
const WORLD_INTERACTION_CONTROLLER_SCRIPT = preload("res://scripts/world/campaign2_world_interaction_controller.gd")
const DEV_MODE_ACCESS = preload("res://scripts/autoload/dev_mode_access.gd")
const DEV_COMPANION_TELEPORT = preload("res://scripts/world/dev_companion_teleport_service.gd")
const WORLD_CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_world_character_registry.gd")
const HOLLOWMERE_PLACEMENTS = preload("res://data/settlements/hollowmere/placements.gd")
const SKILL_PROGRESSION_SCRIPT = preload("res://scripts/simulation/skill_progression.gd")
const WREN_ROMANCE_CUTSCENES = preload("res://scripts/simulation/wren_romance_cutscene_service.gd")
const CONTEXTUAL_BANTER = preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const COMBAT_ANIMATION_WORLD_SERVICE_SCRIPT = preload("res://scripts/presentation/combat_animation_world_service.gd")
const INTERACTION_PLAYER_SCRIPT = preload("res://scripts/interaction_anim/interaction_player.gd")
const COMBAT_ENCOUNTER_CONTROLLER_SCRIPT = preload("res://scripts/presentation/combat_encounter_controller.gd")

var simulation: WorldSimulation
var campaign_hud: CampaignHUD
var campaign_coordinator: CampaignCoordinator
var multistory_runtime_host: Campaign2MultiStoryRuntimeHost
var world_character_registry: Campaign2WorldCharacterRegistry
var world_interaction_controller: Campaign2WorldInteractionController
var settlement_presentation: Node3D
var tavern: Node3D
var combat_animation_world_service: Node
var combat_encounter_controller: CombatEncounterController
var loading_layer: CanvasLayer
var loading_label: Label
var loading_bar: ProgressBar
var loading_detail: Label
var pending_save_data: Dictionary = {}
var pending_narrative_cutscene: Dictionary = {}
var _dev_level_grant_sequence: int = 0
var _startup_profile_started_usec: int = 0
var _startup_profile_stage_started_usec: int = 0
var _startup_profile_stage_name: String = ""

func _ready() -> void:
	_profile_startup_stage("world_root_ready")
	_create_loading_overlay()
	if SaveManager.has_pending_load():
		pending_save_data = SaveManager.consume_pending_load()
		var schema_result: Dictionary = CAMPAIGN_SAVE_SCHEMA.validate_snapshot(pending_save_data)
		if not bool(schema_result.get("ok", false)):
			var invalid_save_notice := AcceptDialog.new()
			invalid_save_notice.title = "Save could not be loaded"
			invalid_save_notice.dialog_text = "This save does not satisfy the current campaign save contract.\n\nReason: %s" % schema_result
			add_child(invalid_save_notice)
			invalid_save_notice.confirmed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
			invalid_save_notice.canceled.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
			invalid_save_notice.popup_centered()
			return
		loading_layer.visible = true
		_set_loading_stage("Restoring campaign…", "Rebuilding the base world before applying your saved changes.", 5.0)
		await get_tree().process_frame
		_profile_startup_stage("save_restore_campaign_construction")
		_on_character_created(pending_save_data.get("player_profile", {}).duplicate(true))
		return
	loading_layer.visible = true
	_set_loading_stage(
		"Preparing the campaign…",
		"Loading the character creator and its Ara model preview. This can take a little while on first launch.",
		5.0
	)
	# Give Godot a frame to actually draw the loading screen before the
	# character creator performs synchronous model/resource setup.
	await get_tree().process_frame

	_set_loading_stage(
		"Loading character creation…",
		"Preparing the character preview and appearance options.",
		15.0
	)
	await get_tree().process_frame

	_profile_startup_stage("character_creator_setup")
	var creator := CHARACTER_CREATOR_SCRIPT.new()
	creator.name = "PlayerCharacterCreator"
	creator.completed.connect(_on_character_created)
	add_child(creator)

	# The creator is now ready and visible on its own CanvasLayer.
	loading_layer.visible = false

func _initialize_campaign_simulation(profile: Dictionary) -> void:
	campaign_coordinator = CAMPAIGN_COORDINATOR_SCRIPT.new()
	campaign_coordinator.name = "CampaignCoordinator"
	add_child(campaign_coordinator)
	var result: Dictionary = campaign_coordinator.initialize(simulation, profile)
	if not bool(result.get("ok", false)):
		push_error("Campaign initialisation failed: %s" % result)

func _create_loading_overlay() -> void:
	loading_layer = CanvasLayer.new()
	loading_layer.name = "WorldLoadingOverlay"
	loading_layer.layer = 200
	loading_layer.visible = false
	add_child(loading_layer)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.035, 0.045, 0.06, 0.96)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(backdrop)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(centre)

	var stack := VBoxContainer.new()
	stack.custom_minimum_size = Vector2(420.0, 0.0)
	stack.add_theme_constant_override("separation", 14)
	centre.add_child(stack)

	var heading := Label.new()
	heading.text = "SILVERHART SAGA — MAIN CAMPAIGN"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 22)
	stack.add_child(heading)

	loading_label = Label.new()
	loading_label.text = "Preparing your character…"
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(loading_label)

	loading_bar = ProgressBar.new()
	loading_bar.min_value = 0.0
	loading_bar.max_value = 100.0
	loading_bar.value = 0.0
	loading_bar.show_percentage = false
	loading_bar.custom_minimum_size = Vector2(420.0, 16.0)
	stack.add_child(loading_bar)

	loading_detail = Label.new()
	loading_detail.text = "Please wait…"
	loading_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loading_detail.add_theme_font_size_override("font_size", 13)
	loading_detail.add_theme_color_override("font_color", Color(0.72, 0.76, 0.79))
	stack.add_child(loading_detail)

func _set_loading_stage(message: String, detail: String, progress: float) -> void:
	loading_label.text = message
	loading_detail.text = detail
	loading_bar.value = progress

func _profile_startup_stage(stage_name: String) -> void:
	var now := Time.get_ticks_usec()
	if _startup_profile_started_usec == 0:
		_startup_profile_started_usec = now
	if not _startup_profile_stage_name.is_empty():
		var stage_ms := float(now - _startup_profile_stage_started_usec) / 1000.0
		var total_ms := float(now - _startup_profile_started_usec) / 1000.0
		print("[StartupProfile] %s: %.1f ms (total %.1f ms)" % [_startup_profile_stage_name, stage_ms, total_ms])
	_startup_profile_stage_name = stage_name
	_startup_profile_stage_started_usec = now

func _profile_startup_finish() -> void:
	_profile_startup_stage("complete")
	var total_ms := float(Time.get_ticks_usec() - _startup_profile_started_usec) / 1000.0
	print("[StartupProfile] campaign ready: %.1f ms" % total_ms)



func _on_campaign_tailor_open_requested() -> void:
	if simulation == null or campaign_hud == null:
		return
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return
	var collected := CampaignClothingService.collect_ready(simulation, player)
	if not collected.is_empty():
		campaign_hud.show_social_notification("Collected %d completed tailor order(s)." % collected.size())
	campaign_hud.present_tailor(simulation.clothing_orders, simulation.clock.world_seconds)


func _on_campaign_tailor_commission_requested(garment_id: String, appearance: Dictionary) -> void:
	if simulation == null or campaign_hud == null:
		return
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return
	var result := CampaignClothingService.commission(simulation, player, garment_id, appearance, false)
	if not bool(result.get("ok", false)):
		campaign_hud.show_social_notification("The tailor cannot accept that order: %s." % String(result.get("reason", "unknown")))
		return
	campaign_hud.show_social_notification("The tailor has accepted your order for %d gold. It will be ready after %.1f in-game hours." % [
		int(result.get("price", 0)),
		(float(result.get("completed_at", simulation.clock.world_seconds)) - simulation.clock.world_seconds) / WorldClock.SECONDS_PER_HOUR
	])


func _on_dev_armour_requested(appearance: Dictionary) -> void:
	if not DEV_MODE_ACCESS.is_enabled() or simulation == null:
		return
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return
	var instance_id := "dev_armour:%s:%d" % [player.id, Time.get_ticks_usec()]
	var item := ItemCatalog.create_instance("reinforced_leather_armor", instance_id)
	if item.is_empty():
		push_warning("Developer armour maker could not create the leather armour item.")
		return
	item["garment_visual"] = "leather_armor"
	item["garment_appearance"] = appearance.duplicate(true)
	if not player.add_inventory_item(item) or not player.equip_inventory_item(instance_id):
		player.remove_inventory_item(instance_id)
		push_warning("Developer armour maker could not equip the custom leather armour.")
		return
	if campaign_hud != null:
		campaign_hud.show_social_notification("Developer armour maker created and equipped custom leather armour.")

func _on_dev_tailor_requested(garment_id: String, appearance: Dictionary) -> void:
	if not DEV_MODE_ACCESS.is_enabled() or simulation == null:
		return
	var player := simulation.get_character("player")
	if player == null:
		return
	var result := CampaignClothingService.commission(simulation, player, garment_id, appearance, true)
	if not bool(result.get("ok", false)):
		push_warning("Developer tailor could not create garment: %s" % String(result.get("reason", "unknown")))
		return
	var collected := CampaignClothingService.collect_ready(simulation, player)
	if collected.is_empty():
		push_warning("Developer tailor order was accepted but its garment could not be added to inventory.")
		return
	if campaign_hud != null:
		campaign_hud.show_social_notification("Developer tailor created %s." % String(collected[0].get("item", {}).get("name", garment_id)))

func _on_character_created(profile: Dictionary) -> void:
	_profile_startup_stage("campaign_world_construction")
	var requested_ironman := bool(profile.get("ironman_mode", false))
	SaveManager.configure_run(requested_ironman, false)
	if requested_ironman and pending_save_data.is_empty():
		var begin_result: Dictionary = SaveManager.begin_ironman_run()
		if not bool(begin_result.get("ok", false)):
			loading_layer.visible = false
			var notice := AcceptDialog.new()
			notice.dialog_text = "An unfinished Ironman run already exists. Load it from the main menu before starting another Ironman campaign."
			add_child(notice)
			notice.confirmed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
			notice.canceled.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
			notice.popup_centered()
			return
	loading_layer.visible = true
	if pending_save_data.is_empty():
		CampaignClothingService.restore_sold_stock({})
	# Resolve constants dynamically from the preloaded location Script. This
	# avoids GDScript's external-member resolution failure for the nested
	# data-only location definition during the real save/restore scene load.
	var starting_location_instance: RefCounted = STARTING_LOCATION.new()
	var starting_location_script: Script = starting_location_instance.get_script()
	var starting_location_constants: Dictionary = starting_location_script.get_script_constant_map()
	var starting_location_id := String(starting_location_constants.get("LOCATION_ID", ""))
	var starting_location_display_name := String(starting_location_constants.get("DISPLAY_NAME", ""))
	var starting_location_definition: Dictionary = starting_location_constants.get("DEFINITION", {})
	if starting_location_id.is_empty() or starting_location_display_name.is_empty() or starting_location_definition.is_empty():
		push_error("Hollowmere starting-location script is missing its required constants.")
		return

	# Construct each large procedural scene only when needed. These are
	# synchronous stages, so the displayed message identifies the operation
	# currently occupying the main thread; the bar advances at stage boundaries.
	_set_loading_stage(
		"Loading %s…" % starting_location_display_name,
		"Resolving the continuous world region and its authored location components.",
		25.0
	)
	await get_tree().process_frame

	# A pending save is restored only after constructing a fresh campaign
	# simulation. Snapshot restoration overlays saved changes on this campaign's
	# authored baseline; it is not a cross-session reset operation.
	# The campaign composition root owns the shared simulation. Location
	# components are instantiated by the generic data-driven location loader.
	simulation = WorldSimulation.new()
	simulation.name = "WorldSimulation"
	simulation.add_to_group("world_simulations")
	add_child(simulation)
	_initialize_campaign_simulation(profile)
	campaign_hud = CAMPAIGN_HUD_SCRIPT.new() as CampaignHUD
	campaign_hud.name = "CampaignHUD"
	add_child(campaign_hud)
	campaign_coordinator.narrative_cutscene_requested.connect(_on_narrative_cutscene_requested)
	campaign_coordinator.contextual_banter_requested.connect(_on_contextual_banter_requested)
	campaign_coordinator.triad_conversation_available.connect(campaign_hud.show_social_notification)
	campaign_hud.narrative_cutscene_choice_selected.connect(_on_narrative_cutscene_choice_selected)
	campaign_hud.dev_teleport_companion_requested.connect(_on_dev_teleport_to_companion)
	campaign_hud.dev_level_up_requested.connect(_on_dev_level_up_requested)
	campaign_hud.dev_tailor_requested.connect(_on_dev_tailor_requested)
	campaign_hud.dev_armour_requested.connect(_on_dev_armour_requested)
	campaign_hud.tailor_commission_requested.connect(_on_campaign_tailor_commission_requested)
	campaign_hud.tailor_open_requested.connect(_on_campaign_tailor_open_requested)

	# The campaign root owns multi-story site runtimes. Individual settlement
	# components receive this host as a service; they do not own its lifecycle.
	multistory_runtime_host = MULTISTORY_RUNTIME_HOST_SCRIPT.new() as Campaign2MultiStoryRuntimeHost
	multistory_runtime_host.name = "Campaign2MultiStoryRuntimeHost"
	multistory_runtime_host.configure(simulation)
	add_child(multistory_runtime_host)

	# The player is a logical world character, not an actor created by the
	# starting tavern. Register the profile-derived baseline before any chunk or
	# location presentation; save diffs are applied later by the snapshot restorer.
	var starting_player_state: CharacterState = simulation.get_character(simulation.player_character_id)
	if starting_player_state == null:
		starting_player_state = CampaignCharacterFactory.create_player_state(
			profile,
			simulation.player_character_id,
			HOLLOWMERE_PLACEMENTS.PLAYER_START_HEX
		)
		if starting_player_state == null:
			push_error("Campaign player factory could not create the initial world CharacterState.")
			return
		simulation.register_character(starting_player_state)
	if simulation.get_character(simulation.player_character_id) == null:
		push_error("Campaign player could not be registered before world population.")
		return

	_profile_startup_stage("world_character_population")
	world_character_registry = WORLD_CHARACTER_REGISTRY_SCRIPT.new() as Campaign2WorldCharacterRegistry
	var population_result: Dictionary = world_character_registry.populate_simulation(simulation)
	if not bool(population_result.get("ok", false)):
		for population_error in population_result.get("errors", []):
			push_error("World character population failed: %s" % String(population_error))
		_set_loading_stage("World population error", "The authored world character registry could not be loaded. Check the game log for details.", 100.0)
		return
	var preserved_saved_positions := (population_result.get("position_mismatches", []) as Array).size()
	if preserved_saved_positions > 0:
		print("World character population preserved %d existing saved character positions." % preserved_saved_positions)
	print(
		"World population: %d named characters registered, %d animals registered, %d named characters already present, %d animals already present, %d named placements, %d animal placements, %d source conflicts resolved, %d legacy positions migrated." %
		[
			int(population_result.get("registered_count", 0)),
			int(population_result.get("registered_animal_count", 0)),
			(population_result.get("already_present_ids", []) as Array).size(),
			(population_result.get("already_present_animal_ids", []) as Array).size(),
			int(population_result.get("placement_count", 0)),
			int(population_result.get("animal_placement_count", 0)),
			(population_result.get("resolved_conflicts", []) as Array).size(),
			(population_result.get("legacy_migrations", []) as Array).size()
		]
	)

	# Materialise only the player's nearby logical cells before location-owned
	# interiors register their authored floors and doors. This uses the one
	# WorldSimulation-owned loader; the later renderer reuses these same cells.
	var starting_player: CharacterState = simulation.get_character(simulation.player_character_id)
	if starting_player == null:
		push_error("Campaign world has no registered player before location presentation.")
		return
	simulation.world_cell_loader.load_around(
		simulation.map_data,
		starting_player.axial,
		Campaign2WorldCellLoader.DEFAULT_LOAD_RADIUS
	)

	_profile_startup_stage("location_and_settlement_load")
	var location_result: Dictionary = LOCATION_LOADER.load_location(
		self,
		starting_location_definition,
		simulation,
		profile,
		pending_save_data,
		campaign_hud,
		multistory_runtime_host
	)
	if not bool(location_result.get("ok", false)):
		push_error("Could not load Campaign 2 location %s: %s" % [starting_location_id, location_result])
		return
	_profile_startup_stage("npc_and_world_actor_setup")
	var location_components: Dictionary = location_result.get("components", {})
	settlement_presentation = location_components.get("settlement") as Node3D
	tavern = location_components.get("interior_controller") as Node3D
	if settlement_presentation == null or tavern == null:
		push_error("Campaign 2 location %s did not provide its settlement and interior controller." % starting_location_id)
		return

	# WorldRoot owns the shared combat loop and its visual presentation. The
	# location receives the controller as a dependency; it does not construct it.
	var shared_combat_hud := tavern.get("combat_hud") as CampaignCombatHud
	if shared_combat_hud == null or not tavern.has_method("configure_combat_controller"):
		push_error("Campaign location did not expose the combat HUD/controller injection contract.")
		return
	combat_encounter_controller = COMBAT_ENCOUNTER_CONTROLLER_SCRIPT.new() as CombatEncounterController
	combat_encounter_controller.configure(simulation, shared_combat_hud)
	combat_encounter_controller.resolution_check_requested.connect(Callable(tavern, "_check_encounter_resolution"))
	combat_encounter_controller.weapon_presentation_changed.connect(_set_weapon_presentation_ready)
	tavern.call("configure_combat_controller", combat_encounter_controller)

	# Paired interpersonal animations are world-owned presentation services.
	var interaction_player := INTERACTION_PLAYER_SCRIPT.new()
	interaction_player.name = "InteractionPlayer"
	add_child(interaction_player)
	if tavern.has_method("configure_interaction_player"):
		tavern.call("configure_interaction_player", interaction_player)

	# Combat animation is a world-level presentation service. The location
	# publishes resolved simulation events; it does not own the animation player.
	var actor_provider := Callable(tavern, "get_combat_animation_actor_registry")
	var pause_handler := Callable(combat_encounter_controller, "extend_action_pause")
	if actor_provider.is_valid() and pause_handler.is_valid():
		combat_animation_world_service = COMBAT_ANIMATION_WORLD_SERVICE_SCRIPT.new()
		combat_animation_world_service.name = "CombatAnimationWorldService"
		add_child(combat_animation_world_service)
		combat_animation_world_service.configure(simulation, actor_provider, pause_handler)
		simulation.combat_action_resolved.connect(combat_animation_world_service.present_resolved_action)
	else:
		push_warning("Combat animation service could not bind the location actor registry and action-pause adapter.")

	# Location-owned animal visuals bind to states already created by the
	# world population bootstrap. Presentation never creates logical animals.
	if settlement_presentation.has_method("bind_animals_to_simulation"):
		var animal_binding: Dictionary = settlement_presentation.call("bind_animals_to_simulation", simulation)
		if not bool(animal_binding.get("ok", false)):
			push_warning("Some location animal presentations could not bind to authoritative world state: %s" % animal_binding.get("skipped", []))

	_set_loading_stage(
		"Loading villagers and character models…",
		"Setting up NPCs, equipment, the player appearance and the opening scene.",
		85.0
	)
	await get_tree().process_frame
	_profile_startup_stage("opening_scene_setup")
	if tavern.has_method("apply_player_profile"):
		tavern.apply_player_profile(profile)

	var conversation_controller := tavern.get("conversation_controller") as CampaignConversationController
	if campaign_hud != null and campaign_hud.campaign_log != null:
		var event_callback := Callable(campaign_hud.campaign_log, "record_event").bind(simulation)
		if not simulation.action_committed.is_connected(event_callback):
			simulation.action_committed.connect(event_callback)
		var dialogue_panel := campaign_hud.dialogue_panel as CampaignDialoguePanel
		if dialogue_panel != null:
			var dialogue_callback := Callable(campaign_hud.campaign_log, "record_dialogue")
			if not dialogue_panel.dialogue_presented.is_connected(dialogue_callback):
				dialogue_panel.dialogue_presented.connect(dialogue_callback)
	if conversation_controller == null:
		push_warning("Campaign location has no shared conversation controller; physical world-object clicks are disabled.")
	else:
		world_interaction_controller = WORLD_INTERACTION_CONTROLLER_SCRIPT.new() as Campaign2WorldInteractionController
		world_interaction_controller.name = "Campaign2WorldInteractionController"
		add_child(world_interaction_controller)
		var interaction_configuration := world_interaction_controller.configure(
			simulation,
			multistory_runtime_host,
			conversation_controller
		)
		if not bool(interaction_configuration.get("ok", false)):
			push_warning("Campaign world-object interaction controller could not configure: %s" % interaction_configuration)
			world_interaction_controller.queue_free()
			world_interaction_controller = null
		elif tavern.has_method("configure_world_interaction_controller"):
			tavern.call("configure_world_interaction_controller", world_interaction_controller)
		else:
			push_warning("Campaign interior controller has no shared world-interaction input hook.")
			world_interaction_controller.queue_free()
			world_interaction_controller = null

	_set_loading_stage(
		"Hollowmere is ready",
		"Entering the Main Campaign…",
		100.0
	)
	await get_tree().process_frame
	loading_layer.visible = false
	_profile_startup_finish()


func _on_dev_teleport_to_companion(companion_key: String) -> void:
	if not DEV_MODE_ACCESS.is_enabled() or simulation == null:
		return
	var companion: CharacterState = DEV_COMPANION_TELEPORT.find_companion(simulation, companion_key)
	var companion_name := DEV_COMPANION_TELEPORT.companion_display_name(companion_key)
	if companion == null:
		var missing_message := "Developer teleport failed: %s is not currently registered in the campaign simulation." % companion_name
		push_warning(missing_message)
		if campaign_hud != null:
			campaign_hud.show_social_notification(missing_message)
		return
	var result: Dictionary = simulation.relocate_party_to_hex(companion.axial)
	if not bool(result.get("ok", false)):
		var failure_message := "Developer teleport to %s failed: %s" % [companion_name, result]
		push_warning(failure_message)
		if campaign_hud != null:
			campaign_hud.show_social_notification(failure_message)
		return
	var success_message := "Moved the player party beside %s." % companion.display_name
	print("[Developer teleport] %s Hex: %s" % [success_message, companion.axial])
	if campaign_hud != null:
		campaign_hud.show_social_notification(success_message)



func _on_dev_level_up_requested(class_id: String) -> void:
	if not DEV_MODE_ACCESS.is_enabled() or simulation == null:
		return
	var player: CharacterState = simulation.get_character("player")
	if player == null:
		push_warning("Developer level-up failed: player character is not registered.")
		return
	_dev_level_grant_sequence += 1
	var grant_id := "developer_level_%d_%s_%06d" % [player.level + 1, class_id, _dev_level_grant_sequence]
	var result: Dictionary = SKILL_PROGRESSION_SCRIPT.grant_level(player, class_id, grant_id)
	if not bool(result.get("ok", false)):
		push_warning("Developer level-up failed: %s" % result)
		return
	if campaign_hud != null:
		campaign_hud.refresh_character_panel()
	print("[Developer progression] Granted level %d in %s. Skill pools: %s" % [
		player.level,
		class_id,
		result.get("pools", {})
	])


func _on_narrative_cutscene_requested(cutscene: Dictionary) -> void:
	pending_narrative_cutscene = cutscene.duplicate(true)
	_try_present_pending_narrative_cutscene()


func _process(_delta: float) -> void:
	_try_present_pending_narrative_cutscene()


func _try_present_pending_narrative_cutscene() -> void:
	if pending_narrative_cutscene.is_empty() or campaign_hud == null or campaign_hud.dialogue_panel == null:
		return
	if campaign_hud.dialogue_panel.visible:
		return
	campaign_hud.present_narrative_cutscene(pending_narrative_cutscene)
	pending_narrative_cutscene.clear()


func _on_contextual_banter_requested(cutscene: Dictionary) -> void:
	if cutscene.is_empty():
		return
	pending_narrative_cutscene = cutscene.duplicate(true)
	_try_present_pending_narrative_cutscene()


func _on_narrative_cutscene_choice_selected(choice: Dictionary) -> void:
	if simulation == null:
		return
	var choice_id := String(choice.get("id", ""))
	if choice_id.begins_with("companion_context:"):
		var contextual_result := CONTEXTUAL_BANTER.resolve_choice(simulation, choice)
		if bool(contextual_result.get("ok", false)):
			var contextual_dialogue: Dictionary = contextual_result.get("dialogue", {})
			if not contextual_dialogue.is_empty() and campaign_hud != null:
				campaign_hud.present_narrative_cutscene(contextual_dialogue)
		return
	if not choice_id.begins_with("wren_cutscene:"):
		return
	var result := WREN_ROMANCE_CUTSCENES.resolve_choice(simulation, choice)
	if not bool(result.get("handled", false)) or not bool(result.get("ok", false)):
		push_warning("Wren cutscene choice was not applied: %s" % result)
		return
	var dialogue: Dictionary = result.get("dialogue", {})
	if not dialogue.is_empty() and campaign_hud != null:
		campaign_hud.present_narrative_cutscene(dialogue)
	elif bool(result.get("close", false)) and campaign_hud != null and campaign_hud.dialogue_panel != null:
		campaign_hud.dialogue_panel.dismiss()


func _set_weapon_presentation_ready(ready_for_combat: bool) -> void:
	for actor in get_tree().get_nodes_in_group("ara_equipment_actor"):
		if is_instance_valid(actor) and actor.has_method("set_weapon_combat_ready"):
			actor.call("set_weapon_combat_ready", ready_for_combat)
