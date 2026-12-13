class_name ProximityVoiceDeviceController
extends Node
## The only script that touches AudioServer devices. Applies the configured input/output device, verifies the switch by
## reading it back, and falls back to Default while a saved device is missing. The configured preference is never rewritten.

signal devices_changed
signal device_applied(kind: String)
signal device_apply_failed(kind: String, requested: String, actual: String)
## Emitted after the microphone was restarted so the owner can drop stale capture and resampler state.
signal input_restarted

const KIND_INPUT := "input"
const KIND_OUTPUT := "output"
const POLL_SECONDS := 1.0
const APPLY_TIMEOUT_MSEC := 3000
const LATE_WINDOW_MSEC := 5000
const RESTART_AFTER_MSEC := 1500

var _mic_player: AudioStreamPlayer
var _config: ProximityVoiceConfig
var _enabled := false
var _watching := false
var _poll_left := 0.0
var _switching := false
var _pending_input := false
var _pending_output := false
var _applied_input := ""
var _applied_output := ""
var _serials := {KIND_INPUT: 0, KIND_OUTPUT: 0}
var _input_list := PackedStringArray([ProximityVoiceDeviceMath.DEFAULT_DEVICE])
var _output_list := PackedStringArray([ProximityVoiceDeviceMath.DEFAULT_DEVICE])


func setup(mic_player: AudioStreamPlayer, config: ProximityVoiceConfig) -> void:
	_mic_player = mic_player
	_config = config
	_enabled = true
	_config.value_changed.connect(_on_config_changed)
	_read_lists()
	_apply_saved_devices()


func get_input_devices() -> PackedStringArray:
	return _input_list


func get_output_devices() -> PackedStringArray:
	return _output_list


func get_active_input_device() -> String:
	return AudioServer.input_device if _enabled else ProximityVoiceDeviceMath.DEFAULT_DEVICE


func get_active_output_device() -> String:
	return AudioServer.output_device if _enabled else ProximityVoiceDeviceMath.DEFAULT_DEVICE


func watch_devices(watching: bool) -> void:
	_watching = watching and _enabled
	_poll_left = 0.0
	set_process(_watching)


func refresh_devices() -> void:
	if not _enabled:
		return
	_read_lists()
	devices_changed.emit()
	_apply_saved_devices()


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_poll_left -= delta
	if _poll_left > 0.0:
		return
	_poll_left = POLL_SECONDS
	var old_input := _input_list
	var old_output := _output_list
	_read_lists()
	if ProximityVoiceDeviceMath.list_changed(old_input, _input_list) or ProximityVoiceDeviceMath.list_changed(old_output, _output_list):
		devices_changed.emit()
		_apply_saved_devices()


func _read_lists() -> void:
	_input_list = ProximityVoiceDeviceMath.normalize_list(AudioServer.get_input_device_list())
	_output_list = ProximityVoiceDeviceMath.normalize_list(AudioServer.get_output_device_list())


func _apply_saved_devices(do_input := true, do_output := true) -> void:
	if _switching:
		_pending_input = _pending_input or do_input
		_pending_output = _pending_output or do_output
		return
	_switching = true
	if do_output:
		var output_target := ProximityVoiceDeviceMath.resolve(_config.output_device, _output_list)
		if ProximityVoiceDeviceMath.needs_apply(output_target, _applied_output, AudioServer.output_device):
			await _apply_output(output_target)
	if do_input:
		var input_target := ProximityVoiceDeviceMath.resolve(_config.input_device, _input_list)
		if ProximityVoiceDeviceMath.needs_apply(input_target, _applied_input, AudioServer.input_device):
			await _apply_input(input_target)
	_switching = false
	var again_input := _pending_input
	var again_output := _pending_output
	_pending_input = false
	_pending_output = false
	if again_input or again_output:
		_apply_saved_devices(again_input, again_output)


func _apply_output(target: String) -> void:
	var serial := _next_serial(KIND_OUTPUT)
	AudioServer.output_device = target
	var result := await _wait_until_applied(target, KIND_OUTPUT, APPLY_TIMEOUT_MSEC)
	await _settle_attempt(KIND_OUTPUT, target, result, serial)


# Capture is owned by the mic player alone. The WASAPI audio thread switches to the new input_device by itself while
# capture runs; calling set_input_device_active as well starts the driver twice (AUDCLNT_E_ALREADY_INITIALIZED).
func _apply_input(target: String) -> void:
	var serial := _next_serial(KIND_INPUT)
	AudioServer.input_device = target
	var result := await _wait_until_applied(target, KIND_INPUT, RESTART_AFTER_MSEC)
	if not result.ok:
		await _restart_mic_player()
		var rest := await _wait_until_applied(target, KIND_INPUT, APPLY_TIMEOUT_MSEC - RESTART_AFTER_MSEC)
		result = {"ok": rest.ok, "actual": rest.actual, "frames": result.frames + rest.frames}
	await _settle_attempt(KIND_INPUT, target, result, serial)


func _restart_mic_player() -> void:
	_mic_player.stop()
	await get_tree().process_frame
	_mic_player.play()
	input_restarted.emit()


# The driver may switch on another thread (Godot issue #75603), so poll the read-back instead of trusting a fixed delay.
func _wait_until_applied(target: String, kind: String, timeout_msec: int, serial := -1) -> Dictionary:
	var start := Time.get_ticks_msec()
	var frames := 0
	while true:
		var actual := _read_back(kind)
		if ProximityVoiceDeviceMath.is_applied(target, actual):
			return {"ok": true, "actual": actual, "frames": frames}
		if Time.get_ticks_msec() - start >= timeout_msec or (serial >= 0 and serial != _serials[kind]):
			return {"ok": false, "actual": actual, "frames": frames}
		await get_tree().process_frame
		frames += 1
	return {}


# On a timeout keep watching the read-back for a while: the switch may still land late. Only if it never does is
# the failure reported, and then as "could not confirm", since the audio may have moved anyway.
func _settle_attempt(kind: String, target: String, result: Dictionary, serial: int) -> void:
	if not result.ok:
		var late := await _wait_until_applied(target, kind, LATE_WINDOW_MSEC, serial)
		if serial != _serials[kind]:
			return
		result = {"ok": late.ok, "actual": late.actual, "frames": result.frames + late.frames}
	if result.ok:
		if kind == KIND_INPUT:
			_applied_input = target
		else:
			_applied_output = target
		device_applied.emit(kind)
	else:
		device_apply_failed.emit(kind, target, result.actual)


func _next_serial(kind: String) -> int:
	_serials[kind] += 1
	return _serials[kind]


func _read_back(kind: String) -> String:
	return AudioServer.input_device if kind == KIND_INPUT else AudioServer.output_device


func _on_config_changed(key: String) -> void:
	if key == ProximityVoiceConfig.KEY_INPUT_DEVICE:
		_apply_saved_devices(true, false)
	elif key == ProximityVoiceConfig.KEY_OUTPUT_DEVICE:
		_apply_saved_devices(false, true)
