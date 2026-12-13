extends Control
## UI only: master voice toggle (the voice config) and per-player mute/volume (local ProximityVoice state).

signal closed

@onready var _voice_enabled_check: CheckBox = $Center/VBox/VoiceEnabledCheck
@onready var _peer_list: VBoxContainer = $Center/VBox/PeerScroll/PeerList
@onready var _empty_label: Label = $Center/VBox/EmptyLabel
@onready var _back_button: Button = $Center/VBox/BackButton

var _config: ProximityVoiceConfig


func _ready() -> void:
	_voice_enabled_check.toggled.connect(_on_voice_enabled_toggled)
	_back_button.pressed.connect(close)
	_config = ProximityVoiceAccess.get_config()
	if _config != null:
		_config.value_changed.connect(_on_config_changed)
	var service := ProximityVoiceAccess.get_service()
	if service != null:
		service.roster_changed.connect(_on_roster_changed)
	_refresh()


func _exit_tree() -> void:
	if _config != null and _config.value_changed.is_connected(_on_config_changed):
		_config.value_changed.disconnect(_on_config_changed)


func open() -> void:
	_refresh()
	show()
	_voice_enabled_check.grab_focus()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func is_open() -> bool:
	return visible


func _refresh() -> void:
	_voice_enabled_check.set_pressed_no_signal(_config != null and _config.enabled)
	for row in _peer_list.get_children():
		_peer_list.remove_child(row)
		row.queue_free()
	var local_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
	for peer_id in ProximityVoiceAccess.get_roster():
		if peer_id != local_id:
			_peer_list.add_child(_build_row(peer_id))
	_empty_label.visible = _peer_list.get_child_count() == 0


func _build_row(peer_id: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var name_label := Label.new()
	var row_name := ProximityVoiceAccess.get_peer_name(peer_id)
	name_label.text = row_name
	name_label.custom_minimum_size = Vector2(160, 0)
	name_label.add_theme_font_size_override("font_size", 20)
	row.add_child(name_label)
	var mute_check := CheckBox.new()
	mute_check.text = "Mute"
	mute_check.accessibility_name = "Mute %s" % row_name
	mute_check.add_theme_font_size_override("font_size", 20)
	mute_check.button_pressed = ProximityVoiceAccess.is_peer_muted(peer_id)
	mute_check.toggled.connect(func(muted: bool) -> void: ProximityVoiceAccess.set_peer_muted(peer_id, muted))
	row.add_child(mute_check)
	var volume_slider := HSlider.new()
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05
	volume_slider.accessibility_name = "Volume for %s" % row_name
	volume_slider.value = ProximityVoiceAccess.get_peer_volume(peer_id)
	volume_slider.custom_minimum_size = Vector2(180, 0)
	volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_slider.value_changed.connect(func(value: float) -> void: ProximityVoiceAccess.set_peer_volume(peer_id, value))
	row.add_child(volume_slider)
	return row


func _on_roster_changed() -> void:
	if visible:
		_refresh.call_deferred()


func _on_config_changed(_key: String) -> void:
	_voice_enabled_check.set_pressed_no_signal(_config.enabled)


func _on_voice_enabled_toggled(pressed: bool) -> void:
	if _config != null:
		_config.enabled = pressed
