extends Node
## Persistent developer-tool preference. The setting is deliberately ignored
## in release builds so developer actions cannot be exposed to players.

signal enabled_changed(enabled: bool)

const CONFIG_PATH := "user://silverhart_user_settings.cfg"
const SECTION := "developer"
const KEY_ENABLED := "dev_mode_enabled"

var enabled: bool = false


func _ready() -> void:
	if not OS.is_debug_build():
		enabled = false
		return
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		enabled = bool(config.get_value(SECTION, KEY_ENABLED, false))


func is_enabled() -> bool:
	return OS.is_debug_build() and enabled


func set_enabled(value: bool) -> void:
	var next_value := OS.is_debug_build() and value
	if enabled == next_value:
		return
	enabled = next_value
	if OS.is_debug_build():
		var config := ConfigFile.new()
		config.load(CONFIG_PATH)
		config.set_value(SECTION, KEY_ENABLED, enabled)
		var error := config.save(CONFIG_PATH)
		if error != OK:
			push_warning("Could not persist Dev Mode setting: %s" % error)
	enabled_changed.emit(enabled)
