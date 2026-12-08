extends Node
## Persistent developer-tool preference. The setting is deliberately ignored
## in release builds so developer actions cannot be exposed to players.

signal enabled_changed(enabled: bool)
signal npc_garment_visibility_changed(outerwear_hidden: bool, underwear_hidden: bool)

const CONFIG_PATH := "user://silverhart_user_settings.cfg"
const SECTION := "developer"
const KEY_ENABLED := "dev_mode_enabled"
const KEY_HIDE_NPC_OUTERWEAR := "hide_npc_outerwear"
const KEY_HIDE_NPC_UNDERWEAR := "hide_npc_underwear"

var enabled: bool = false
var hide_npc_outerwear: bool = false
var hide_npc_underwear: bool = false


func _ready() -> void:
	if not OS.is_debug_build():
		enabled = false
		return
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		enabled = bool(config.get_value(SECTION, KEY_ENABLED, false))
		hide_npc_outerwear = bool(config.get_value(SECTION, KEY_HIDE_NPC_OUTERWEAR, false))
		hide_npc_underwear = bool(config.get_value(SECTION, KEY_HIDE_NPC_UNDERWEAR, false))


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


func get_npc_garment_visibility() -> Dictionary:
	return {
		"outerwear_hidden": hide_npc_outerwear,
		"underwear_hidden": hide_npc_underwear
	}


func set_npc_garment_visibility(outerwear_hidden: bool, underwear_hidden: bool) -> void:
	if not is_enabled():
		return
	if hide_npc_outerwear == outerwear_hidden and hide_npc_underwear == underwear_hidden:
		return
	hide_npc_outerwear = outerwear_hidden
	hide_npc_underwear = underwear_hidden
	var config := ConfigFile.new()
	config.load(CONFIG_PATH)
	config.set_value(SECTION, KEY_HIDE_NPC_OUTERWEAR, hide_npc_outerwear)
	config.set_value(SECTION, KEY_HIDE_NPC_UNDERWEAR, hide_npc_underwear)
	var error := config.save(CONFIG_PATH)
	if error != OK:
		push_warning("Could not persist NPC garment visibility settings: %s" % error)
	npc_garment_visibility_changed.emit(hide_npc_outerwear, hide_npc_underwear)
