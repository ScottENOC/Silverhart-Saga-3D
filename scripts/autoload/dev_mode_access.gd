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
