extends SceneTree

const ACCESSORY_SCRIPT_PATH := "res://scripts/characters/accessory_attachment.gd"

func _initialize() -> void:
	var source := FileAccess.get_file_as_string(ACCESSORY_SCRIPT_PATH)
	if source.is_empty():
		push_error("Could not read " + ACCESSORY_SCRIPT_PATH)
		quit(1)
		return
	var script := GDScript.new()
	script.source_code = source
	var reload_error := script.reload()
	print("ACCESSORY_ATTACHMENT_RELOAD_ERROR=", reload_error)
	if reload_error != OK:
		push_error("AccessoryAttachment failed direct GDScript compilation")
		quit(1)
		return
	print("ACCESSORY_ATTACHMENT_COMPILE_OK")
	quit(0)
