extends Node3D
## Minimal two-instance demo. Host in one window, Join in another, then walk apart with WASD: voice fades with
## distance and cuts off beyond the hearing radius. Avatars are plain Node3Ds in the default avatar group.

const PORT := 24680
const ADDRESS := "127.0.0.1"
const SPAWN_SPREAD := 1.5

const DemoAvatar = preload("res://addons/proximity_voice/demo/demo_avatar.gd")

@onready var _avatars: Node3D = $Avatars
@onready var _host_button: Button = $Ui/Menu/HostButton
@onready var _join_button: Button = $Ui/Menu/JoinButton
@onready var _voice_button: Button = $Ui/Menu/VoiceButton
@onready var _status_label: Label = $Ui/StatusLabel
@onready var _voice_panel: Control = $Ui/ProximityVoicePanel


func _ready() -> void:
	_host_button.pressed.connect(_on_host_pressed)
	_join_button.pressed.connect(_on_join_pressed)
	_voice_button.pressed.connect(_voice_panel.open)
	multiplayer.peer_connected.connect(_spawn_avatar)
	multiplayer.peer_disconnected.connect(_remove_avatar)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _set_status("Connection failed"))
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_voice_button.disabled = true
	_set_status("Not connected")
	if not InputMap.has_action(ProximityVoiceAccess.get_config().ptt_action):
		ProximityVoiceAccess.get_config().activation = ProximityVoiceConfig.ACTIVATION_VAD


func _on_host_pressed() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT) != OK:
		_set_status("Could not host on port %d" % PORT)
		return
	multiplayer.multiplayer_peer = peer
	_enter_session("Hosting on port %d as peer 1" % PORT)


func _on_join_pressed() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ADDRESS, PORT) != OK:
		_set_status("Could not connect to %s:%d" % [ADDRESS, PORT])
		return
	multiplayer.multiplayer_peer = peer
	_set_status("Connecting to %s:%d..." % [ADDRESS, PORT])
	_host_button.disabled = true
	_join_button.disabled = true


func _on_connected() -> void:
	_enter_session("Connected as peer %d" % multiplayer.get_unique_id())


func _on_server_disconnected() -> void:
	for avatar in _avatars.get_children():
		avatar.queue_free()
	multiplayer.multiplayer_peer = null
	_host_button.disabled = false
	_join_button.disabled = false
	_voice_button.disabled = true
	_set_status("Host left")


func _enter_session(status: String) -> void:
	_host_button.disabled = true
	_join_button.disabled = true
	_voice_button.disabled = false
	_set_status(status)
	_spawn_avatar(multiplayer.get_unique_id())
	for peer_id in multiplayer.get_peers():
		_spawn_avatar(peer_id)


func _spawn_avatar(peer_id: int) -> void:
	if _avatars.has_node(str(peer_id)):
		return
	var avatar := DemoAvatar.new()
	avatar.name = str(peer_id)
	avatar.is_local = peer_id == multiplayer.get_unique_id()
	avatar.position = Vector3((peer_id % 7 - 3) * SPAWN_SPREAD, 0.0, 0.0)
	_avatars.add_child(avatar)
	if avatar.is_local:
		avatar.moved.connect(_on_local_moved)


func _remove_avatar(peer_id: int) -> void:
	var avatar := _avatars.get_node_or_null(str(peer_id))
	if avatar != null:
		avatar.queue_free()


func _on_local_moved(position: Vector3) -> void:
	sync_position.rpc(position)


# Each peer owns only its own avatar: a position is applied to the avatar named after the sender and nowhere else.
@rpc("any_peer", "call_remote", "unreliable")
func sync_position(position: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	var avatar := _avatars.get_node_or_null(str(sender))
	if avatar != null and avatar.name == str(sender) and not avatar.is_local:
		avatar.position = position


func _set_status(text: String) -> void:
	_status_label.text = text
