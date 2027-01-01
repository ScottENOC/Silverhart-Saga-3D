extends SceneTree

const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")


func _initialize() -> void:
	assert(ACTOR.is_unsupported_procedural_garment("combat_boots"), "Combat boots must be explicitly unsupported until procedural footwear exists.")
	assert(ACTOR.is_unsupported_procedural_garment("sandals"), "Sandals must be explicitly unsupported until procedural footwear exists.")
	assert(not ACTOR.is_unsupported_procedural_garment("trousers"), "Supported procedural clothing must not be classified as unsupported footwear.")
	assert(not ACTOR.is_unsupported_procedural_garment("leather_armor"), "Procedural leather armour must remain supported.")
	print("ARA_LEGACY_FOOTWEAR_BOUNDARY_OK")
	quit(0)
