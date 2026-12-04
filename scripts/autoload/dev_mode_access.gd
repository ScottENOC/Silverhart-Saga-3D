extends RefCounted
## Runtime-safe access to the optional DevModeSettings autoload.
## SceneTree --script test runners do not always expose autoloads as parser globals.

static func settings_node() -> Node:
	var loop := Engine.get_main_loop()
	if not loop is SceneTree:
		return null
	return (loop as SceneTree).root.get_node_or_null("DevModeSettings")


static func is_enabled() -> bool:
	var settings := settings_node()
	return OS.is_debug_build() and settings != null and bool(settings.call("is_enabled"))


static func set_enabled(value: bool) -> void:
	var settings := settings_node()
	if settings != null and settings.has_method("set_enabled"):
		settings.call("set_enabled", value)
