extends VBoxContainer
## UI only: pick the microphone and output device (written to the voice config) and show the live input level.
## Device switching itself lives in ProximityVoiceDeviceController.

@onready var _input_option: OptionButton = $InputRow/InputOption
@onready var _output_option: OptionButton = $OutputRow/OutputOption
@onready var _level_bar: ProgressBar = $LevelRow/LevelBar
@onready var _refresh_button: Button = $LevelRow/RefreshButton
@onready var _status_label: Label = $StatusLabel

var _config: ProximityVoiceConfig
var _controller: Node
var _unavailable: Dictionary = {}
var _input_status := ""
var _output_status := ""


func _ready() -> void:
	_input_option.item_selected.connect(_on_input_selected)
	_output_option.item_selected.connect(_on_output_selected)
	_refresh_button.pressed.connect(ProximityVoiceAccess.refresh_devices)
	_config = ProximityVoiceAccess.get_config()
	if _config != null:
		_config.value_changed.connect(_on_config_changed)
	_controller = ProximityVoiceAccess.get_device_controller()
	if _controller != null:
		_controller.devices_changed.connect(_populate)
		_controller.device_apply_failed.connect(_on_apply_failed)
		_controller.device_applied.connect(_on_device_applied)
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


func _exit_tree() -> void:
	ProximityVoiceAccess.watch_devices(false)
	if _config != null and _config.value_changed.is_connected(_on_config_changed):
		_config.value_changed.disconnect(_on_config_changed)


func _process(_delta: float) -> void:
	_level_bar.value = ProximityVoiceAccess.get_input_level()


func _on_visibility_changed() -> void:
	var showing := is_visible_in_tree()
	set_process(showing)
	ProximityVoiceAccess.watch_devices(showing)
	if showing:
		_populate()
	else:
		_level_bar.value = 0.0


func _populate() -> void:
	if _config == null:
		return
	_fill(_input_option, ProximityVoiceAccess.get_input_devices(), _config.input_device, "Input")
	_fill(_output_option, ProximityVoiceAccess.get_output_devices(), _config.output_device, "Output")
	_update_status()


func _fill(option: OptionButton, devices: PackedStringArray, saved: String, label: String) -> void:
	option.clear()
	for device in devices:
		option.add_item(device)
	var index := devices.find(saved)
	_unavailable[label] = index < 0
	option.select(maxi(index, 0))


func _update_status() -> void:
	var lines: Array[String] = []
	var missing: Array[String] = []
	for label in _unavailable:
		if _unavailable[label]:
			missing.append(label.to_lower())
	if not missing.is_empty():
		lines.append("Saved %s device not found, using Default." % " and ".join(missing))
	for status in [_input_status, _output_status]:
		if not status.is_empty():
			lines.append(status)
	_status_label.text = "\n".join(lines)


func _on_apply_failed(kind: String, requested: String, actual: String) -> void:
	var message := "Couldn't confirm the %s switch to %s (still reports %s). It may still have worked; if not, restart the game." % [kind, requested, actual]
	if kind == "input":
		_input_status = message
	else:
		_output_status = message
	_update_status()


func _on_device_applied(kind: String) -> void:
	_clear_status(kind)


func _clear_status(kind: String) -> void:
	if kind == "input":
		_input_status = ""
	else:
		_output_status = ""
	_update_status()


func _on_input_selected(index: int) -> void:
	_input_status = ""
	if _config != null:
		_config.input_device = _input_option.get_item_text(index)


func _on_output_selected(index: int) -> void:
	_output_status = ""
	if _config != null:
		_config.output_device = _output_option.get_item_text(index)


func _on_config_changed(key: String) -> void:
	if key == ProximityVoiceConfig.KEY_INPUT_DEVICE or key == ProximityVoiceConfig.KEY_OUTPUT_DEVICE:
		_populate()
