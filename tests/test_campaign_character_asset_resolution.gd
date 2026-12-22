extends SceneTree

const FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")

func _initialize() -> void:
	var expected_companions := {
		"companion_wren_talbot": "res://art/characters/companions/wren.glb",
		"companion_ser_aldric_thorne": "res://art/characters/companions/aldric.glb",
		"companion_dagna_stoneward": "res://art/characters/companions/dagna.glb",
		"reyna_fletcher": "res://art/characters/companions/reyna.glb",
		"companion_reyna_fletcher": "res://art/characters/companions/reyna.glb",
		"mirabel_quill": "res://art/characters/companions/mirabel.glb",
		"companion_mirabel_quill": "res://art/characters/companions/mirabel.glb"
	}
	var reyna_underwear := NPC_GARMENT_ALLOCATOR._companion_garment_override("companion_reyna_fletcher")
	if String(reyna_underwear.get("material_id", "")) != "lace" or String(reyna_underwear.get("colour_id", "")) != "white" or String(reyna_underwear.get("colour", "")) != "#F2F0EA" or not is_equal_approx(float(reyna_underwear.get("opacity", 0.0)), 0.8):
		_fail("Reyna must retain the approved white lace underwear appearance")
		return
	var reyna_body_path := "res://art/characters/companions/reyna.glb"
	var hash_context := HashingContext.new()
	if hash_context.start(HashingContext.HASH_SHA256) != OK or hash_context.update(FileAccess.get_file_as_bytes(reyna_body_path)) != OK:
		_fail("Could not hash the authoritative Reyna companion body")
		return
	var prebake_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/characters/ara_runtime/garments/prebaked/companion_reyna_fletcher/manifest.json"))
	var fit_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/characters/ara_runtime/garments/characters/companion_reyna_fletcher/fit-manifest.json"))
	var actual_body_hash := hash_context.finish().hex_encode()
	if actual_body_hash != String(prebake_manifest.get("body_sha256", "")) or actual_body_hash != String(fit_manifest.get("garments", {}).get("briefs", {}).get("body_sha256", "")) or actual_body_hash != String(fit_manifest.get("garments", {}).get("bikini_top", {}).get("body_sha256", "")):
		_fail("Reyna's existing underwear prebakes must match the authoritative companion body hash")
		return
	var outfit_scene := FileAccess.get_file_as_string("res://art/characters/ara_runtime/garments/prebaked/companion_reyna_fletcher/starting_outfit.tscn")
	if not outfit_scene.contains("Baked_briefs_00") or not outfit_scene.contains("Baked_bikini_top_00"):
		_fail("Reyna's approved underwear prebake geometry must remain installed")
		return
	var npc_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/hollowmere_npcs.json"))
	var reyna_source: Dictionary = {}
	for profile_value in npc_manifest.get("characters", []):
		var profile: Dictionary = profile_value
		if String(profile.get("id", "")) == "companion_reyna_fletcher":
			reyna_source = profile
			break
	if String(reyna_source.get("external_model", "")) != "art/characters/companions/reyna.glb" or not ResourceLoader.exists("res://art/characters/companions/reyna.glb"):
		_fail("Canonical Reyna profile must point to the existing authoritative companion body")
		return
	var ara_profiles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/characters/hollowmere/profiles.json"))
	var canonical_reyna_record: Dictionary = {}
	for profile_value in ara_profiles.get("characters", []):
		var profile: Dictionary = profile_value
		if String(profile.get("id", "")) == "companion_reyna_fletcher":
			canonical_reyna_record = profile
			break
	if String(canonical_reyna_record.get("model", "")) != "res://art/characters/companions/reyna.glb":
		_fail("Ara roster manifest must preserve Reyna as the external companion model, not create a duplicate Hollowmere body")
		return
	for character_id in expected_companions:
		var expected_path := String(expected_companions[character_id])
		if character_id in ["reyna_fletcher", "companion_reyna_fletcher", "mirabel_quill", "companion_mirabel_quill"]:
			var definition := FACTORY._companion_asset_definition(character_id)
			if String(definition.get("path", "")) != expected_path:
				_fail("Accepted companion mapping is wrong for %s" % character_id)
				return
			if not ResourceLoader.exists(expected_path):
				continue # The install workflow adds these recovered artifacts to dev after this PR merges.
		var resolved := FACTORY._resolve_character_model_path(
			character_id,
			{},
			"male" if character_id.contains("aldric") else "female"
		)
		if resolved != expected_path or not ResourceLoader.exists(resolved):
			_fail("Approved companion asset was not selected for %s (got %s)" % [character_id, resolved])
			return
	var authored_npcs := {
		"garrick_holt": "res://art/characters/hollowmere/garrick_holt.glb",
		"mira_ashbrook": "res://art/characters/hollowmere/mira_ashbrook.glb"
	}
	if FACTORY._hollowmere_body_variant_for("garrick_holt", "female") != "male":
		_fail("Garrick's authored model was not identified as male")
		return
	if FACTORY._hollowmere_body_variant_for("mira_ashbrook", "male") != "female":
		_fail("Mira's authored model was not identified as female")
		return
	for character_id in authored_npcs:
		var expected_path := String(authored_npcs[character_id])
		var resolved := FACTORY._resolve_character_model_path(
			character_id,
			{},
			"male" if character_id == "garrick_holt" else "female"
		)
		if resolved != expected_path or not ResourceLoader.exists(resolved):
			_fail("Authored Hollowmere model was not selected for %s (got %s)" % [character_id, resolved])
			return

	var female_fallback := FACTORY._resolve_character_model_path("unknown_female", {}, "female")
	var male_fallback := FACTORY._resolve_character_model_path("unknown_male", {}, "male")
	if female_fallback != "res://art/characters/ara_runtime/ara_player_female_body.glb":
		_fail("Unknown female NPC did not use the current female runtime base")
		return
	if male_fallback != "res://art/characters/ara_runtime/ara_player_male_body.glb":
		_fail("Unknown male NPC did not use the current male runtime base")
		return

	print("CAMPAIGN_CHARACTER_ASSET_TEST: PASS (approved companions, authored NPCs and gendered fallbacks)")
	quit(0)


func _fail(message: String) -> void:
	push_error("CAMPAIGN_CHARACTER_ASSET_TEST: " + message)
	quit(1)
