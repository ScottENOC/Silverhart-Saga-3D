extends SceneTree

const REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")

func _initialize() -> void:
	var registry = REGISTRY.new()
	if not registry.validation_errors.is_empty():
		push_error("Character definition registry failed: " + str(registry.validation_errors))
		quit(1)
		return
	var bone_trader := registry.get_character("bone_trader")
	var legacy_bone_trader := registry.get_character("the_bone_trader_human_male")
	if bone_trader.is_empty() or legacy_bone_trader.is_empty() or bone_trader != legacy_bone_trader:
		push_error("The Bone Trader legacy ID must resolve to the same canonical authored profile.")
		quit(1)
		return
	if String(bone_trader.get("id", "")) != "bone_trader" or registry.character_ids().count("the_bone_trader_human_male") != 0:
		push_error("The Bone Trader must have one canonical registry identity, not two profile entries.")
		quit(1)
		return
	var bone_appearance: Dictionary = bone_trader.get("appearance", {})
	if String(bone_appearance.get("hair_style", "")) != "long01" or String(bone_appearance.get("eye_colour", "")) != "green":
		push_error("Merging the Bone Trader alias must preserve the complete source-authored appearance.")
		quit(1)
		return
	var petra := registry.get_character("petra_hollis")
	var quartermaster := registry.get_character("border_war_quartermaster")
	var mirabel := registry.get_character("mirabel_quill")
	var reyna := registry.get_character("reyna_fletcher")
	var hendra := registry.get_character("hendra_wells")
	var tam := registry.get_character("tam_wells")
	var renn := registry.get_character("renn_ashby")
	if hendra.is_empty() or tam.is_empty() or renn.is_empty():
		push_error("Hendra and Tam must resolve from supplemental named NPC profiles without settlement placements.")
		quit(1)
		return
	if petra.is_empty() or quartermaster.is_empty() or mirabel.is_empty() or reyna.is_empty():
		push_error("Expected named NPC profiles must resolve from the character definition registry.")
		quit(1)
		return
	print("Campaign 2 character definition registry tests passed.")
	quit(0)
