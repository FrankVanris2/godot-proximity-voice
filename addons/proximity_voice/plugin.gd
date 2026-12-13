@tool
extends EditorPlugin

const AUTOLOAD_NAME := "ProximityVoice"
const AUTOLOAD_PATH := "res://addons/proximity_voice/proximity_voice.gd"
const PTT_ACTION_SETTING := "input/voice_ptt"
const PTT_PHYSICAL_KEYCODE := KEY_V
const MIC_INPUT_SETTING := "audio/driver/enable_input"


func _enable_plugin() -> void:
	if not ProjectSettings.has_setting("autoload/" + AUTOLOAD_NAME):
		add_autoload_singleton(AUTOLOAD_NAME, AUTOLOAD_PATH)
	if not ProjectSettings.has_setting(PTT_ACTION_SETTING):
		var key := InputEventKey.new()
		key.physical_keycode = PTT_PHYSICAL_KEYCODE
		ProjectSettings.set_setting(PTT_ACTION_SETTING, {"deadzone": 0.5, "events": [key]})
		# Marks voice_ptt as ours, so disabling the plugin never deletes an action the user made themselves.
		ProjectSettings.set_setting("proximity_voice/internal/added_ptt_action", true)
	ProjectSettings.set_setting(MIC_INPUT_SETTING, true)
	ProjectSettings.save()
	print("Proximity Voice enabled. Restart the editor if the microphone stays silent (audio/driver/enable_input is read at startup).")


func _disable_plugin() -> void:
	remove_autoload_singleton(AUTOLOAD_NAME)
	if ProjectSettings.get_setting("proximity_voice/internal/added_ptt_action", false):
		ProjectSettings.set_setting(PTT_ACTION_SETTING, null)
		ProjectSettings.set_setting("proximity_voice/internal/added_ptt_action", null)
	ProjectSettings.save()
