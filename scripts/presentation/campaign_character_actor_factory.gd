class_name CampaignCharacterActorFactory
extends RefCounted
## Builds every human character through one Ara presentation path.
## Simulation state and world placement remain owned by the caller.

const ARA_CHARACTER_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const MONSTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_monster_actor_factory.gd")
const PLAYER_FEMALE_ASSET := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const PLAYER_MALE_ASSET := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const HOLLOWMERE_PROFILE_PATH := "res://art/characters/hollowmere/profiles.json"
const WREN_PIERCING_CONFIG_PATH := "res://art/characters/companions/wren_runtime_piercing.json"
const COMPANION_ASSETS := {
	"wren_talbot": {"path": "res://art/characters/companions/wren.glb", "body_variant": "female"},
	"wren": {"path": "res://art/characters/companions/wren.glb", "body_variant": "female"},
	"companion_wren_talbot": {"path": "res://art/characters/companions/wren.glb", "body_variant": "female"},
	"ser_aldric_thorne": {"path": "res://art/characters/companions/aldric.glb", "body_variant": "male"},
	"ser_aldric_thorne_human_male": {"path": "res://art/characters/companions/aldric.glb", "body_variant": "male"},
	"companion_ser_aldric_thorne": {"path": "res://art/characters/companions/aldric.glb", "body_variant": "male"},
	"aldric_thorne": {"path": "res://art/characters/companions/aldric.glb", "body_variant": "male"},
	"dagna_stoneward": {"path": "res://art/characters/companions/dagna.glb", "body_variant": "female"},
	"dagna": {"path": "res://art/characters/companions/dagna.glb", "body_variant": "female"},
	"companion_dagna": {"path": "res://art/characters/companions/dagna.glb", "body_variant": "female"},
	"companion_dagna_stoneward": {"path": "res://art/characters/companions/dagna.glb", "body_variant": "female"},
	"reyna_fletcher": {"path": "res://art/characters/companions/reyna.glb", "body_variant": "female"},
	"companion_reyna_fletcher": {"path": "res://art/characters/companions/reyna.glb", "body_variant": "female"},
	"mirabel_quill": {"path": "res://art/characters/companions/mirabel.glb", "body_variant": "female"},
	"companion_mirabel_quill": {"path": "res://art/characters/companions/mirabel.glb", "body_variant": "female"}
}
static var _hollowmere_model_index: Dictionary = {}
static var _hollowmere_body_variant_index: Dictionary = {}
static var _hollowmere_garment_identity_index: Dictionary = {}
static var _hollowmere_model_index_loaded := false
static var _wren_piercing_config: Dictionary = {}
static var _wren_piercing_config_loaded := false


const CREATURE_ACTOR_SCRIPT = preload("res://scripts/presentation/creature_actor.gd")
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


## Builds an animal presentation from already-registered authoritative state.
## The caller owns attachment, placement lifecycle and simulation registration.
static func create_creature_actor(state: CharacterState, placement: Dictionary = {}) -> CreatureActor:
	if state == null or state.id.is_empty():
		push_error("Cannot create creature presentation without a registered character ID.")
		return null
	var creature_kind := state.creature_kind.to_lower()
	if not CREATURE_MODEL_PATHS.has(creature_kind):
		push_warning("No supported presentation asset for creature '%s' (%s)." % [state.id, creature_kind])
		return null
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
	actor.rotation.y = deg_to_rad(float(2 - state.facing_direction) * 60.0)
	actor.set_meta("character_id", state.id)
	actor.set_meta("campaign2_npc_id", state.id)
	actor.set_meta("campaign2_entity_id", state.id)
	return actor


static func create_actor(
	state: CharacterState,
	world_position: Vector3,
	is_player: bool,
	player_profile: Dictionary,
	npc_profile: Dictionary,
	ara_model_id: String,
	ambient_role: String
) -> Node3D:
	if state == null:
		push_error("Cannot create character presentation without simulation state.")
		return null
	# Garment allocation belongs to CharacterState registration/fresh-state creation.
	# Presentation rebuilds (including chunk reload and save restoration) must be read-only.

	var default_gender := 1 if state.gender_presentation.to_lower() in ["male", "masculine", "man", "he/him"] else 0
	var body_variant := String(player_profile.get("body_variant", "female")) if is_player else ("male" if int(npc_profile.get("params", {}).get("gender", default_gender)) == 1 else "female")
	var model_path := PLAYER_MALE_ASSET if body_variant == "male" else PLAYER_FEMALE_ASSET
	if not is_player:
		var companion_asset := _companion_asset_definition(state.id)
		if not companion_asset.is_empty():
			body_variant = String(companion_asset.get("body_variant", body_variant))
		else:
			body_variant = _hollowmere_body_variant_for(state.id, body_variant)
		model_path = _resolve_character_model_path(state.id, npc_profile, body_variant)

	var hair_id := String(player_profile.get("hair_style_id", "short02")) if is_player else String(npc_profile.get("params", {}).get("hair", "short02"))
	var appearance := player_profile if is_player else npc_profile
	var actor := _create_actor_presentation(
		state.id,
		state.display_name,
		world_position,
		model_path,
		body_variant,
		appearance,
		state.equipped_item_data,
		is_player,
		ambient_role,
		hair_id,
		HexGrid.yaw_for_direction(state.facing_direction)
	)
	var ara_model := _get_ara_actor(actor) if actor != null else null
	if ara_model != null:
		state.portrait_texture = ara_model.get_portrait_texture()
	_connect_equipment_refresh(actor, state)
	return actor


## Settlement NPCs use the same Ara renderer, equipment mapping, hair
## attachment and nameplate as campaign characters. This builder supplies only
## settlement-specific appearance data and world placement.
static func create_settlement_actor(npc: Dictionary, world_position: Vector3, state: CharacterState = null) -> Node3D:
	var character_id := String(npc.get("id", "campaign2_npc"))
	var display_name := String(npc.get("name", character_id))
	if state == null:
		push_error("Settlement character '%s' requires authoritative CharacterState inventory/equipment." % character_id)
		return null
	if String(npc.get("profile_kind", "")) == "monster_npc":
		return _create_monster_settlement_actor(npc, world_position, state)
	var appearance: Dictionary = npc.get("appearance", {})
	var body_variant := String(npc.get("body_base", npc.get("body_variant", appearance.get("body_variant", ""))))
	if body_variant.is_empty():
		var presentation := String(appearance.get("gender_presentation", "")).to_lower()
		body_variant = "male" if presentation in ["male", "masculine", "man"] else "female"
	# CharacterState owns identity and presentation preferences; the NPC definition
	# selects the model mesh without rewriting persisted simulation state.
	# The registered CharacterState already owns its saved/authored clothing loadout.
	# Never allocate or mutate equipment while rebuilding a streamed actor.
	var height_scale := float(appearance.get("height_scale", 1.0))
	var build_scale := float(appearance.get("build_scale", 1.0))
	var profile := {
		"skin_colour": String(appearance.get("skin_colour", "#b9825f")),
		"eye_colour": String(appearance.get("eye_colour", "Brown")),
		"hair_colour": String(appearance.get("hair_colour", "Dark brown")),
		"height": float(appearance.get("height", clampf((height_scale - 0.8) / 0.4, 0.0, 1.0))),
		"muscle": float(appearance.get("muscle", clampf((build_scale - 0.8) / 0.4, 0.0, 1.0))),
		"weight": float(appearance.get("weight", 0.5)),
		"proportions": float(appearance.get("proportions", 0.5)),
		"breasts": float(appearance.get("breasts", 0.5)),
		"legs": float(appearance.get("legs", 0.5)),
		"body_variant": body_variant,
		"gender_presentation": String(appearance.get("gender_presentation", "Androgynous")),
		"pronouns": String(appearance.get("pronouns", "they/them"))
	}
	var companion_asset := _companion_asset_definition(character_id)
	if not companion_asset.is_empty():
		body_variant = String(companion_asset.get("body_variant", body_variant))
	else:
		body_variant = _hollowmere_body_variant_for(character_id, body_variant)
	var model_path := _resolve_character_model_path(character_id, npc, body_variant)
	var equipment: Dictionary = state.equipped_item_data
	var actor := _create_actor_presentation(
		character_id,
		display_name,
		world_position,
		model_path,
		body_variant,
		profile,
		equipment,
		false,
		"",
		String(appearance.get("hair_style", "")),
		HexGrid.yaw_for_direction(state.facing_direction)
	)
	if actor != null:
		actor.name = "NPC_" + character_id
		actor.set_meta("campaign2_npc_id", character_id)
		actor.set_meta("dialogue_id", _safe_metadata_string(npc.get("dialogue_id", "")))
		actor.set_meta("faction_id", _safe_metadata_string(npc.get("faction_id", "")))
		actor.set_meta("side", _safe_metadata_string(npc.get("side", "neutral"), "neutral"))
		actor.set_meta("class_levels", npc.get("class_levels", []))
		actor.set_meta("skill_picks", npc.get("skill_picks", []))
		actor.set_meta("quest_hooks", npc.get("quest_hooks", []))
		actor.set_meta("source_tags", npc.get("source_tags", []))
		actor.set_meta("runtime_tags", npc.get("runtime_tags", []))
		actor.set_meta("experience_value", int(npc.get("exp_value", 0)))
		actor.set_meta("gold_value", int(npc.get("gold", 0)))
		actor.set_meta("ambient_enabled", false)
		actor.add_to_group("campaign2_npc")
	_connect_equipment_refresh(actor, state)
	return actor


static func _create_monster_settlement_actor(npc: Dictionary, world_position: Vector3, state: CharacterState) -> Node3D:
	var character_id := String(npc.get("id", state.id))
	var monster_type := String(npc.get("monster_type", ""))
	var actor := MONSTER_ACTOR_FACTORY.create_actor(state, monster_type)
	if actor == null:
		return null
	actor.name = "NPC_" + character_id
	actor.position = world_position
	actor.set_meta("campaign2_npc_id", character_id)
	actor.set_meta("dialogue_id", _safe_metadata_string(npc.get("dialogue_id", "")))
	actor.set_meta("faction_id", _safe_metadata_string(npc.get("faction_id", "")))
	actor.set_meta("side", _safe_metadata_string(npc.get("side", "neutral"), "neutral"))
	actor.set_meta("title", _safe_metadata_string(npc.get("title", "")))
	actor.set_meta("monster_type", monster_type)
	actor.set_meta("runtime_tags", npc.get("runtime_tags", []))
	actor.set_meta("experience_value", int(npc.get("exp_value", npc.get("monster_template", {}).get("exp_value", 0))))
	actor.set_meta("ambient_enabled", false)
	actor.add_to_group("campaign2_npc")
	return actor


## Equipment refreshes are routed through the presentation factory so callers
## never need to know where the AraCharacterActor sits in the scene tree.
static func _connect_equipment_refresh(actor: Node3D, state: CharacterState) -> void:
	if actor == null or state == null or not is_instance_valid(actor):
		return
	# Actor-owned lifecycle callbacks must not keep RefCounted simulation state
	# alive while a streamed actor is detached. Every closure captures WeakRefs.
	var actor_ref: WeakRef = weakref(actor)
	var state_ref: WeakRef = weakref(state)
	var callback := func() -> void:
		var live_actor := actor_ref.get_ref() as Node3D
		var live_state := state_ref.get_ref() as CharacterState
		if live_actor != null and live_state != null:
			apply_equipment_visuals(live_actor, live_state)
	var has_entered_tree := actor.is_inside_tree()
	var connect_callback := func() -> void:
		var live_actor := actor_ref.get_ref() as Node3D
		var live_state := state_ref.get_ref() as CharacterState
		if live_actor == null or live_state == null:
			return
		if not live_state.equipment_changed.is_connected(callback):
			live_state.equipment_changed.connect(callback)
		# The initial actor build already schedules its first equipment render.
		# If a streamed actor re-enters the tree, refresh after its child Ara model.
		if has_entered_tree:
			callback.call_deferred()
		has_entered_tree = true
	var disconnect_callback := func() -> void:
		var live_state := state_ref.get_ref() as CharacterState
		if live_state != null and live_state.equipment_changed.is_connected(callback):
			live_state.equipment_changed.disconnect(callback)
	actor.tree_entered.connect(connect_callback)
	actor.tree_exiting.connect(disconnect_callback)
	if actor.is_inside_tree():
		connect_callback.call()


static func apply_equipment_visuals(actor: Node3D, state: CharacterState) -> void:
	if actor == null or state == null or not is_instance_valid(actor):
		return
	var ara := _get_ara_actor(actor)
	if ara != null:
		ara.apply_equipment_visuals(state.equipped_item_data)


static func apply_player_profile(actor: Node3D, profile: Dictionary) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	actor.set_meta("player_profile", profile.duplicate(true))
	actor.set_meta("appearance_profile", profile.duplicate(true))
	actor.set_meta("body_variant", String(profile.get("body_variant", "female")))
	actor.set_meta("gender_presentation", String(profile.get("gender_presentation", "Androgynous")))
	actor.set_meta("pronouns", String(profile.get("pronouns", "they/them")))
	var name_label := actor.get_node_or_null("PlayerNameLabel") as Label3D
	if name_label != null:
		name_label.text = String(profile.get("name", "Adventurer"))
	var ara := _get_ara_actor(actor)
	if ara != null:
		ara.apply_player_profile(profile)


static func apply_npc_parameters(actor: Node3D, params: Dictionary) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	actor.set_meta("appearance_profile", params.duplicate(true))
	var ara := _get_ara_actor(actor)
	if ara != null:
		var has_baked_appearance := ara.loaded_asset_path.contains("/companions/") or ara.loaded_asset_path.contains("/hollowmere/")
		if not has_baked_appearance:
			ara.apply_npc_parameters(params)
		else:
			# Companion bodies keep their authored morphs, but piercings are runtime
			# accessories so Wren and the player share the exact same fit code.
			ara.apply_character_details({"piercings": params.get("piercings", [])})



static func _companion_asset_definition(character_id: String) -> Dictionary:
	return (COMPANION_ASSETS.get(character_id.to_lower(), {}) as Dictionary).duplicate(true)


static func _garment_asset_identity(character_id: String) -> String:
	match character_id.to_lower():
		"player", "player_avatar", "player_character", "main_character":
			return "player"
		"wren", "wren_talbot", "wren_talbot_companion", "companion_wren_talbot":
			return "companion_wren_talbot"
		"dagna", "dagna_stoneward", "companion_dagna", "companion_dagna_stoneward":
			return "companion_dagna"
		"reyna_fletcher", "companion_reyna_fletcher":
			return "companion_reyna_fletcher"
		"mirabel_quill", "companion_mirabel_quill":
			return "companion_mirabel_quill"
	_ensure_hollowmere_model_index()
	var indexed_identity := String(_hollowmere_garment_identity_index.get(character_id.to_lower(), ""))
	if not indexed_identity.is_empty():
		return indexed_identity
	return character_id.to_lower().replace("-", "_")


static func _resolve_character_model_path(character_id: String, profile: Dictionary, body_variant: String) -> String:
	var companion_asset := _companion_asset_definition(character_id)
	if not companion_asset.is_empty():
		var companion_path := String(companion_asset.get("path", ""))
		if ResourceLoader.exists(companion_path):
			return companion_path
		push_warning("Approved companion model is not installed for '%s': %s" % [character_id, companion_path])

	var explicit_path := String(profile.get("model_path", profile.get("model", ""))).strip_edges()
	if not explicit_path.is_empty():
		var candidate := explicit_path if explicit_path.begins_with("res://") else "res://art/characters/hollowmere/" + explicit_path
		if ResourceLoader.exists(candidate):
			return candidate

	_ensure_hollowmere_model_index()
	var indexed_path := String(_hollowmere_model_index.get(character_id.to_lower(), ""))
	if not indexed_path.is_empty() and ResourceLoader.exists(indexed_path):
		return indexed_path

	return PLAYER_MALE_ASSET if body_variant == "male" else PLAYER_FEMALE_ASSET


static func _ensure_hollowmere_model_index() -> void:
	if _hollowmere_model_index_loaded:
		return
	_hollowmere_model_index_loaded = true
	if not FileAccess.file_exists(HOLLOWMERE_PROFILE_PATH):
		return
	var file := FileAccess.open(HOLLOWMERE_PROFILE_PATH, FileAccess.READ)
	if file == null:
		push_warning("Could not open Hollowmere character model index.")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not parsed.get("characters", []) is Array:
		push_warning("Hollowmere character model index is invalid.")
		return
	for value in parsed.get("characters", []):
		if not value is Dictionary:
			continue
		var character: Dictionary = value
		var model_name := String(character.get("model", "")).strip_edges()
		if model_name.is_empty():
			continue
		var model_path := model_name if model_name.begins_with("res://") else "res://art/characters/hollowmere/" + model_name
		var params: Dictionary = character.get("params", {})
		var character_body_variant := "male" if int(params.get("gender", 0)) == 1 else "female"
		var garment_identity := String(character.get("game_id", character.get("id", ""))).strip_edges().to_lower().replace("-", "_")
		for key in ["id", "game_id"]:
			var identity := String(character.get(key, "")).strip_edges().to_lower()
			if not identity.is_empty():
				_hollowmere_model_index[identity] = model_path
				_hollowmere_body_variant_index[identity] = character_body_variant
				_hollowmere_garment_identity_index[identity] = garment_identity


static func _hollowmere_body_variant_for(character_id: String, fallback: String) -> String:
	_ensure_hollowmere_model_index()
	return String(_hollowmere_body_variant_index.get(character_id.to_lower(), fallback))


static func _male_anatomy_scales_for_id(character_id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(character_id)
	var z_length := clampf(rng.randfn(0.0, 1.0), -2.0, 2.0)
	var z_girth := clampf(rng.randfn(0.0, 1.0), -2.0, 2.0)
	return {
		"length_scale": (13.12 + z_length * 1.66) / 13.12,
		"girth_scale": (11.66 + z_girth * 1.10) / 11.66
	}


static func _get_wren_piercing_config() -> Dictionary:
	if _wren_piercing_config_loaded:
		return _wren_piercing_config
	_wren_piercing_config_loaded = true
	if not FileAccess.file_exists(WREN_PIERCING_CONFIG_PATH):
		return _wren_piercing_config
	var piercing_file := FileAccess.open(WREN_PIERCING_CONFIG_PATH, FileAccess.READ)
	if piercing_file == null:
		return _wren_piercing_config
	var parsed: Variant = JSON.parse_string(piercing_file.get_as_text())
	if parsed is Dictionary:
		_wren_piercing_config = parsed
	return _wren_piercing_config


static func _safe_metadata_string(value: Variant, fallback: String = "") -> String:
	if value is String or value is StringName:
		return String(value)
	return fallback


static func _get_ara_actor(actor: Node3D) -> AraCharacterActor:
	var ara := actor as AraCharacterActor
	if ara == null:
		ara = actor.get_node_or_null("CharacterModel") as AraCharacterActor
	return ara


static func _create_actor_presentation(
	character_id: String,
	display_name: String,
	world_position: Vector3,
	model_path: String,
	body_variant: String,
	appearance_profile: Dictionary,
	equipped_item_data: Dictionary,
	is_player: bool,
	ambient_role: String,
	hair_id: String,
	facing_rotation: float
) -> Node3D:
	var actor := HexActorPresentation.new()
	actor.name = character_id
	actor.position = world_position
	actor.set_meta("character_id", character_id)
	actor.set_meta("ambient_enabled", not is_player)
	actor.set_meta("ambient_role", ambient_role)
	var base_appearance: Dictionary = appearance_profile.get("params", {}).duplicate(true) if appearance_profile.has("params") else appearance_profile.duplicate(true)
	actor.set_meta("base_appearance_profile", base_appearance)
	actor.set_meta("appearance_profile", appearance_profile.duplicate(true))
	actor.rotation.y = facing_rotation

	var ara_model := ARA_CHARACTER_ACTOR.new() as AraCharacterActor
	ara_model.name = "CharacterModel"
	actor.add_child(ara_model)

	if ara_model.configure(model_path):
		ara_model.character_id = _garment_asset_identity(character_id)
		var has_baked_appearance := (
		model_path.contains("/companions/")
		or model_path.contains("/hollowmere/")
		or model_path.contains("/tavern_npcs/generated/")
	)
		if has_baked_appearance:
			# Native companion and generated Hollowmere GLBs already contain
			# their approved body proportions, skin/eye/hair colours and details.
			# Reapplying procedural params here would overwrite that accepted look.
			ara_model.body_variant = body_variant
			ara_model.set_meta("body_variant", body_variant)
			ara_model.set_meta("gender_presentation", "Masculine" if body_variant == "male" else "Feminine")
		elif appearance_profile.has("params"):
			ara_model.apply_npc_parameters(appearance_profile.get("params", {}))
		else:
			ara_model.apply_player_profile(appearance_profile)

		# Apply authored runtime cosmetic details independently of body and clothing.
		var detail_profile: Dictionary = appearance_profile.get("params", appearance_profile).duplicate(true)
		if appearance_profile.has("character_details"):
			detail_profile.merge(appearance_profile.get("character_details", {}), true)
		if character_id.to_lower() in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
			var piercing_config := _get_wren_piercing_config()
			if not piercing_config.is_empty():
				var entry := String(piercing_config.get("profile_entry", "nipple_left"))
				detail_profile["shaft_embed_percent"] = float(piercing_config.get("shaft_embed_percent", 80.0))
				var piercings: Array = detail_profile.get("piercings", []).duplicate()
				if not piercings.has(entry):
					piercings.append(entry)
				detail_profile["piercings"] = piercings
		if not detail_profile.get("piercings", []).is_empty() or not detail_profile.get("tattoos", []).is_empty():
			ara_model.apply_character_details(detail_profile)

		# Individually generated Hollowmere NPCs already have their seeded size
		# baked into the GLB. Shared generic male bases need a stable runtime draw;
		# named companions may supply an authored override (e.g. Aldric).
		if body_variant == "male" and not is_player:
			var authored_size: Dictionary = appearance_profile.get("anatomy_size", {})
			if not authored_size.is_empty():
				# Named companion/Hollowmere meshes bake this override during their
				# Blender build. Keep the requested values on the actor for inspection.
				ara_model.set_meta("male_anatomy_size_requested", authored_size.duplicate(true))
				if model_path == PLAYER_MALE_ASSET:
					ara_model.apply_male_anatomy_size(
						float(authored_size.get("length_scale", 1.0)),
						float(authored_size.get("girth_scale", 1.0))
					)
			elif model_path == PLAYER_MALE_ASSET:
				var profile_params: Dictionary = appearance_profile.get("params", {})
				var variation_seed := str(profile_params.get("seed", character_id))
				var generated_size := _male_anatomy_scales_for_id(variation_seed)
				ara_model.apply_male_anatomy_size(
					float(generated_size.length_scale),
					float(generated_size.girth_scale)
				)
		if model_path.contains("/ara_runtime/"):
			_attach_ara_hair(ara_model, body_variant, hair_id)
		# Runtime garment fitting reads live global transforms from the imported body.
		# The factory returns an unattached actor, so wait until its caller adds it
		# to the scene tree before extracting the wearer surface. The focused
		# campaign-content suite opts out of this expensive presentation-only work;
		# the dedicated native garment preview exercises the complete live path.
		if OS.get_environment("SILVERHART_SKIP_RUNTIME_GARMENT_FITTING") != "1":
			ara_model.call_deferred("apply_equipment_visuals", equipped_item_data.duplicate(true))
	else:
		push_error("Character '%s' could not load Ara model '%s'. No primitive substitute will be shown." % [display_name, model_path])
		ara_model.queue_free()

	var name_label := Label3D.new()
	name_label.name = "PlayerNameLabel" if is_player else "CharacterNameLabel"
	name_label.text = "You" if is_player else display_name
	name_label.position.y = 2.08
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.font_size = 32
	name_label.outline_size = 6
	name_label.modulate = Color(1.0, 0.95, 0.82)
	actor.add_child(name_label)
	return actor


static func _attach_ara_hair(actor: AraCharacterActor, body_variant: String, hair_id: String) -> void:
	if hair_id.is_empty() or hair_id == "none":
		actor.clear_hairstyle()
		return
	var hair_path := "res://art/characters/ara_runtime/hair/%s_%s.glb" % [body_variant, hair_id]
	if not ResourceLoader.exists(hair_path):
		push_warning("Ara hairstyle '%s' is unavailable at %s; retaining base hair." % [hair_id, hair_path])
		return
	if not actor.set_hairstyle(hair_path):
		push_warning("Ara hairstyle '%s' could not be attached to the shared %s body." % [hair_id, body_variant])
