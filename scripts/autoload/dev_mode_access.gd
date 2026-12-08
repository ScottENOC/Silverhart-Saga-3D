extends RefCounted
## Runtime-safe access to the optional DevModeSettings autoload.
## SceneTree --script test runners do not always expose autoloads as parser globals.

const SETTINGS_SCRIPT = preload("res://scripts/autoload/dev_mode_settings.gd")

static func settings_node() -> Node:
	var loop := Engine.get_main_loop()
	if not loop is SceneTree:
		return null
	var root := (loop as SceneTree).root
	var settings := root.get_node_or_null("DevModeSettings")
	if settings == null:
		# Some headless --script runners omit project autoload instantiation.
		# Provide the same settings node for tests without requiring parser globals.
		settings = SETTINGS_SCRIPT.new()
		settings.name = "DevModeSettings"
		root.add_child(settings)
	return settings


static func is_enabled() -> bool:
	var settings := settings_node()
	return OS.is_debug_build() and settings != null and bool(settings.call("is_enabled"))


static func set_enabled(value: bool) -> void:
	var settings := settings_node()
	if settings != null and settings.has_method("set_enabled"):
		settings.call("set_enabled", value)


static func npc_garment_visibility() -> Dictionary:
	var settings := settings_node()
	if settings == null or not settings.has_method("get_npc_garment_visibility"):
		return {"outerwear_hidden": false, "underwear_hidden": false}
	if not is_enabled():
		return {"outerwear_hidden": false, "underwear_hidden": false}
	var result: Variant = settings.call("get_npc_garment_visibility")
	return result if result is Dictionary else {"outerwear_hidden": false, "underwear_hidden": false}


static func set_npc_garment_visibility(outerwear_hidden: bool, underwear_hidden: bool) -> void:
	var settings := settings_node()
	if settings != null and settings.has_method("set_npc_garment_visibility"):
		settings.call("set_npc_garment_visibility", outerwear_hidden, underwear_hidden)
