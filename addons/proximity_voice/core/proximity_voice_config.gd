class_name ProximityVoiceConfig
extends Resource
## Runtime voice settings. Nothing is persisted here: the host project loads and saves its own values and writes
## them in. value_changed carries the property name and fires only when the stored value actually changes.

signal value_changed(key: String)

const KEY_ENABLED := "enabled"
const KEY_ACTIVATION := "activation"
const KEY_VAD_THRESHOLD := "vad_threshold"
const KEY_OUTPUT_VOLUME := "output_volume"
const KEY_INPUT_DEVICE := "input_device"
const KEY_OUTPUT_DEVICE := "output_device"

const ACTIVATION_PTT := "ptt"
const ACTIVATION_VAD := "vad"

var enabled := true:
	set(value):
		if enabled != value:
			enabled = value
			value_changed.emit(KEY_ENABLED)

var activation := ACTIVATION_PTT:
	set(value):
		if (value == ACTIVATION_PTT or value == ACTIVATION_VAD) and activation != value:
			activation = value
			value_changed.emit(KEY_ACTIVATION)

var vad_threshold := 0.02:
	set(value):
		value = clampf(value, 0.0, 1.0)
		if not is_equal_approx(vad_threshold, value):
			vad_threshold = value
			value_changed.emit(KEY_VAD_THRESHOLD)

var output_volume := 1.0:
	set(value):
		value = clampf(value, 0.0, 1.0)
		if not is_equal_approx(output_volume, value):
			output_volume = value
			value_changed.emit(KEY_OUTPUT_VOLUME)

var input_device := "Default":
	set(value):
		if input_device != value:
			input_device = value
			value_changed.emit(KEY_INPUT_DEVICE)

var output_device := "Default":
	set(value):
		if output_device != value:
			output_device = value
			value_changed.emit(KEY_OUTPUT_DEVICE)

var hearing_radius := ProximityVoiceRoutingMath.DEFAULT_HEARING_RADIUS
var ptt_action: StringName = &"voice_ptt"
