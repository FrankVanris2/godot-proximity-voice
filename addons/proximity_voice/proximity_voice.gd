extends Node
## Proximity voice (autoload). Captures the mic, relays frames through the host, plays remote speakers.
## Mute and volume are local to this peer and never sent over the network.
## Host projects adapt it through config and the hook vars below; nothing here knows about any particular game.

signal peer_voice_state_changed(peer_id: int)
signal roster_changed

const MIC_BUS_NAME := "ProximityVoiceMic"
const HOST_PEER_ID := 1
const RATE_WINDOW_MSEC := 1000
const LEVEL_DECAY_PER_SEC := 2.0

## Runtime settings; the host project writes its saved values in. Replace before the deferred start to swap the object.
var config: ProximityVoiceConfig = ProximityVoiceConfig.new()

## Callable(peer_id: int) -> Node3D or null. Invalid: nodes in group ProximityVoiceAvatars.GROUP named after the peer id.
var avatar_resolver := Callable()
## Callable(sender_id: int, listener_id: int) -> bool. Host only; an extra veto after the distance check.
var can_hear := Callable()
## Callable() -> Array of peer ids shown in the panel. Invalid: multiplayer.get_peers() (clients only see the host).
var roster_provider := Callable()
## Callable(peer_id: int) -> String shown in the panel. Invalid: "Player <id>" plus " (Host)" for peer 1.
var name_resolver := Callable()
## Set to false before the deferred start to run without a microphone (tests, dedicated servers).
var capture_enabled := true

var _capture: AudioEffectCapture
var _mic_player: AudioStreamPlayer
var _resample_phase := 0
var _resample_sum := 0.0
var _resample_count := 0
var _pending := PackedFloat32Array()
var _hangover := 0.0
var _send_seq := 0
var _input_level := 0.0
var _device_controller: Node

var _peer_muted: Dictionary = {}
var _peer_volume: Dictionary = {}
var _last_seq_received: Dictionary = {}
var _playbacks: Dictionary = {}
var _received_counts: Dictionary = {}

var _last_seq_routed: Dictionary = {}
var _rate_window_start: Dictionary = {}
var _rate_count: Dictionary = {}
var _warned_no_avatar := false


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_reset_session_state)
	multiplayer.server_disconnected.connect(_reset_session_state)
	_device_controller = ProximityVoiceDeviceController.new()
	_device_controller.name = "ProximityVoiceDeviceController"
	add_child(_device_controller)
	# Deferred so the host project's autoloads can set the hooks and config first.
	_start_capture.call_deferred()


func get_config() -> ProximityVoiceConfig:
	return config


func get_roster() -> Array:
	if roster_provider.is_valid():
		return roster_provider.call()
	return Array(multiplayer.get_peers())


func get_peer_name(peer_id: int) -> String:
	if name_resolver.is_valid():
		return name_resolver.call(peer_id)
	return "Player %d%s" % [peer_id, " (Host)" if peer_id == HOST_PEER_ID else ""]


func notify_roster_changed() -> void:
	roster_changed.emit()


## Smoothed 0..1 microphone level for the device meter; 0 while voice is disabled or there is no mic.
func get_input_level() -> float:
	return _input_level


func get_input_devices() -> PackedStringArray:
	return _device_controller.get_input_devices()


func get_output_devices() -> PackedStringArray:
	return _device_controller.get_output_devices()


func get_active_input_device() -> String:
	return _device_controller.get_active_input_device()


func get_active_output_device() -> String:
	return _device_controller.get_active_output_device()


func refresh_devices() -> void:
	_device_controller.refresh_devices()


func watch_devices(watching: bool) -> void:
	_device_controller.watch_devices(watching)


func get_device_controller() -> Node:
	return _device_controller


func is_peer_muted(peer_id: int) -> bool:
	return _peer_muted.get(peer_id, false)


func get_peer_volume(peer_id: int) -> float:
	return _peer_volume.get(peer_id, 1.0)


func set_peer_muted(peer_id: int, muted: bool) -> void:
	_peer_muted[peer_id] = muted
	peer_voice_state_changed.emit(peer_id)


func set_peer_volume(peer_id: int, volume: float) -> void:
	_peer_volume[peer_id] = clampf(volume, 0.0, 1.0)
	peer_voice_state_changed.emit(peer_id)


## Voice packets that passed this peer's local filters (mute, ordering, avatar present) for the speaker.
func get_received_count(peer_id: int) -> int:
	return _received_counts.get(peer_id, 0)


## Sends one synthetic frame through the same path as captured audio (integration scenario; headless has no mic).
func inject_frame(pcm: PackedByteArray) -> void:
	_send_frame(pcm)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func submit_voice(seq: int, pcm: PackedByteArray) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server():
		return
	_route_from(sender, seq, pcm)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func receive_voice(speaker_id: int, seq: int, pcm: PackedByteArray) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_play_from(speaker_id, seq, pcm)


func _process(delta: float) -> void:
	if _capture == null:
		return
	var frames := _capture.get_buffer(_capture.get_frames_available())
	if not config.enabled:
		_pending.clear()
		_input_level = 0.0
		return
	var mono := ProximityVoiceCodec.mono_from_stereo(frames)
	_input_level = maxf(ProximityVoiceDeviceMath.level_from_rms(ProximityVoiceGateMath.rms(mono)), _input_level - LEVEL_DECAY_PER_SEC * delta)
	_pending.append_array(_downsample(mono))
	while _pending.size() >= ProximityVoiceCodec.FRAME_SAMPLES:
		var frame := _pending.slice(0, ProximityVoiceCodec.FRAME_SAMPLES)
		_pending = _pending.slice(ProximityVoiceCodec.FRAME_SAMPLES)
		_process_frame(frame)


func _start_capture() -> void:
	if not capture_enabled or DisplayServer.get_name() == "headless":
		return
	_setup_capture()
	_device_controller.input_restarted.connect(_reset_capture_state)
	_device_controller.setup(_mic_player, config)


func _setup_capture() -> void:
	var bus_index := AudioServer.bus_count
	AudioServer.add_bus(bus_index)
	AudioServer.set_bus_name(bus_index, MIC_BUS_NAME)
	# Muted so the speaker never hears their own mic; the capture effect still receives the signal.
	AudioServer.set_bus_mute(bus_index, true)
	_capture = AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus_index, _capture)
	_mic_player = AudioStreamPlayer.new()
	_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.bus = MIC_BUS_NAME
	add_child(_mic_player)
	_mic_player.play()


func _reset_capture_state() -> void:
	_capture.clear_buffer()
	_pending.clear()
	_resample_phase = 0
	_resample_sum = 0.0
	_resample_count = 0
	_hangover = 0.0
	_input_level = 0.0


# Box-filter decimation from the mixer rate to the voice rate, stateful across calls.
# Capture frames are at the bus (output) mix rate: AudioStreamMicrophone resamples the mic into the mixer.
func _downsample(mono: PackedFloat32Array) -> PackedFloat32Array:
	var mix_rate := int(AudioServer.get_mix_rate())
	var out := PackedFloat32Array()
	for sample in mono:
		_resample_sum += sample
		_resample_count += 1
		_resample_phase += ProximityVoiceCodec.SAMPLE_RATE
		if _resample_phase >= mix_rate:
			_resample_phase -= mix_rate
			out.append(_resample_sum / _resample_count)
			_resample_sum = 0.0
			_resample_count = 0
	return out


func _process_frame(frame: PackedFloat32Array) -> void:
	_hangover = ProximityVoiceGateMath.vad_next_hangover(ProximityVoiceGateMath.rms(frame), config.vad_threshold, _hangover,
			float(ProximityVoiceCodec.FRAME_SAMPLES) / ProximityVoiceCodec.SAMPLE_RATE)
	var ptt_held := InputMap.has_action(config.ptt_action) and Input.is_action_pressed(config.ptt_action)
	if ProximityVoiceGateMath.should_transmit(config.enabled, config.activation, ptt_held, _hangover):
		_send_frame(ProximityVoiceCodec.encode(frame))


func _send_frame(pcm: PackedByteArray) -> void:
	if not multiplayer.has_multiplayer_peer():
		return
	var seq := _send_seq
	_send_seq = ProximityVoicePacket.next_seq(_send_seq)
	if multiplayer.is_server():
		_route_from(HOST_PEER_ID, seq, pcm)
	else:
		submit_voice.rpc_id(HOST_PEER_ID, seq, pcm)


func _route_from(sender_id: int, seq: int, pcm: PackedByteArray) -> void:
	if not ProximityVoicePacket.is_valid_payload(pcm):
		return
	if not _accept_rate(sender_id):
		return
	if not ProximityVoicePacket.is_newer(seq, _last_seq_routed.get(sender_id, -1)):
		return
	_last_seq_routed[sender_id] = seq
	var sender_avatar := _avatar_of(sender_id)
	if sender_avatar == null:
		return
	var listener_ids: Array[int] = [HOST_PEER_ID]
	for peer_id in multiplayer.get_peers():
		listener_ids.append(peer_id)
	for listener_id in listener_ids:
		var listener_avatar := _avatar_of(listener_id)
		if listener_avatar == null:
			continue
		var allowed: bool = not can_hear.is_valid() or can_hear.call(sender_id, listener_id)
		if not ProximityVoiceRoutingMath.hears(sender_id, listener_id, sender_avatar.global_position,
				listener_avatar.global_position, allowed, config.hearing_radius):
			continue
		if listener_id == HOST_PEER_ID:
			_play_from(sender_id, seq, pcm)
		else:
			receive_voice.rpc_id(listener_id, sender_id, seq, pcm)


func _accept_rate(sender_id: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - _rate_window_start.get(sender_id, 0) >= RATE_WINDOW_MSEC:
		_rate_window_start[sender_id] = now
		_rate_count[sender_id] = 0
	_rate_count[sender_id] += 1
	return ProximityVoicePacket.within_rate_limit(_rate_count[sender_id])


func _avatar_of(peer_id: int) -> Node3D:
	if avatar_resolver.is_valid():
		return avatar_resolver.call(peer_id)
	var found := ProximityVoiceAvatars.find_in_group(get_tree().get_nodes_in_group(ProximityVoiceAvatars.GROUP), peer_id)
	if found == null and not _warned_no_avatar:
		_warned_no_avatar = true
		push_warning("Proximity Voice: no avatar for peer %d. Add avatars named after the peer id to group '%s' or set avatar_resolver." % [peer_id, ProximityVoiceAvatars.GROUP])
	return found


func _play_from(speaker_id: int, seq: int, pcm: PackedByteArray) -> void:
	if not ProximityVoicePacket.is_valid_payload(pcm):
		return
	var gain: float = ProximityVoiceMixMath.gain(config.enabled, config.output_volume,
			get_peer_volume(speaker_id), is_peer_muted(speaker_id))
	if gain <= 0.0:
		return
	if not ProximityVoicePacket.is_newer(seq, _last_seq_received.get(speaker_id, -1)):
		return
	_last_seq_received[speaker_id] = seq
	var avatar := _avatar_of(speaker_id)
	if avatar == null:
		return
	var playback: ProximityVoicePlayback = _playback_for(speaker_id, avatar)
	playback.set_gain(gain)
	playback.push_pcm(pcm)
	_received_counts[speaker_id] = get_received_count(speaker_id) + 1


func _playback_for(speaker_id: int, avatar: Node3D) -> ProximityVoicePlayback:
	# The playback lives under the avatar, so a scene change frees it while this map still holds it. Check validity on
	# the untyped value first: assigning a freed instance to a typed variable is a runtime error.
	var existing: Variant = _playbacks.get(speaker_id)
	if is_instance_valid(existing) and existing.get_parent() == avatar:
		return existing
	_playbacks.erase(speaker_id)
	var playback := ProximityVoicePlayback.new(config.hearing_radius)
	avatar.add_child(playback)
	_playbacks[speaker_id] = playback
	return playback


func _on_peer_connected(_peer_id: int) -> void:
	roster_changed.emit()


func _on_peer_disconnected(peer_id: int) -> void:
	for state in [_peer_muted, _peer_volume, _last_seq_received, _playbacks, _last_seq_routed, _rate_window_start, _rate_count]:
		state.erase(peer_id)
	roster_changed.emit()


# A new session restarts every sender's sequence numbers, so stale "last seen" values would drop fresh packets.
func _reset_session_state() -> void:
	for state in [_last_seq_received, _playbacks, _received_counts, _last_seq_routed, _rate_window_start, _rate_count]:
		state.clear()
