extends Node
## Persistent developer-tool preference. The setting is deliberately ignored
## in release builds so developer actions cannot be exposed to players.

signal enabled_changed(enabled: bool)
signal npc_garment_visibility_changed(outer_hidden: bool, underwear_hidden: bool)

const CONFIG_PATH := "user://silverhart_user_settings.cfg"
const SECTION := "developer"
const KEY_ENABLED := "dev_mode_enabled"

var enabled: bool = false
var hide_npc_outer_clothing: bool = false
var hide_npc_underwear: bool = false


func _ready() -> void:
	if not OS.is_debug_build():
		enabled = false
		return
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		enabled = bool(config.get_value(SECTION, KEY_ENABLED, false))
		hide_npc_outer_clothing = bool(config.get_value(SECTION, "hide_npc_outer_clothing", false))
		hide_npc_underwear = bool(config.get_value(SECTION, "hide_npc_underwear", false))


func is_enabled() -> bool:
	return OS.is_debug_build() and enabled


func set_hide_npc_outer_clothing(value: bool) -> void:
	if hide_npc_outer_clothing == value:
		return
	hide_npc_outer_clothing = value
	_save_preferences()
	npc_garment_visibility_changed.emit(hide_npc_outer_clothing, hide_npc_underwear)


func set_hide_npc_underwear(value: bool) -> void:
	if hide_npc_underwear == value:
		return
	hide_npc_underwear = value
	_save_preferences()
	npc_garment_visibility_changed.emit(hide_npc_outer_clothing, hide_npc_underwear)


func _save_preferences() -> void:
	if not OS.is_debug_build():
		return
	var config := ConfigFile.new()
	config.load(CONFIG_PATH)
	config.set_value(SECTION, KEY_ENABLED, enabled)
	config.set_value(SECTION, "hide_npc_outer_clothing", hide_npc_outer_clothing)
	config.set_value(SECTION, "hide_npc_underwear", hide_npc_underwear)
	var error := config.save(CONFIG_PATH)
	if error != OK:
		push_warning("Could not persist Dev Mode preferences: %s" % error)


func set_enabled(value: bool) -> void:
	var next_value := OS.is_debug_build() and value
	if enabled == next_value:
		return
	enabled = next_value
	_save_preferences()
	enabled_changed.emit(enabled)
