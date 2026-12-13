class_name ProximityVoiceAccess
extends RefCounted
## Headless-safe lookup of the ProximityVoice autoload. UI uses this instead of the bare identifier, which does not
## resolve when scripts load without autoloads (unit runner).


static func get_service() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("ProximityVoice")


static func is_peer_muted(peer_id: int) -> bool:
	var service := get_service()
	return service != null and service.is_peer_muted(peer_id)


static func get_peer_volume(peer_id: int) -> float:
	var service := get_service()
	if service == null:
		return 1.0
	return service.get_peer_volume(peer_id)


static func set_peer_muted(peer_id: int, muted: bool) -> void:
	var service := get_service()
	if service != null:
		service.set_peer_muted(peer_id, muted)


static func set_peer_volume(peer_id: int, volume: float) -> void:
	var service := get_service()
	if service != null:
		service.set_peer_volume(peer_id, volume)


static func get_input_level() -> float:
	var service := get_service()
	return service.get_input_level() if service != null else 0.0


static func get_input_devices() -> PackedStringArray:
	var service := get_service()
	return service.get_input_devices() if service != null else ProximityVoiceDeviceMath.normalize_list(PackedStringArray())


static func get_output_devices() -> PackedStringArray:
	var service := get_service()
	return service.get_output_devices() if service != null else ProximityVoiceDeviceMath.normalize_list(PackedStringArray())


static func get_active_input_device() -> String:
	var service := get_service()
	return service.get_active_input_device() if service != null else ProximityVoiceDeviceMath.DEFAULT_DEVICE


static func get_active_output_device() -> String:
	var service := get_service()
	return service.get_active_output_device() if service != null else ProximityVoiceDeviceMath.DEFAULT_DEVICE


static func refresh_devices() -> void:
	var service := get_service()
	if service != null:
		service.refresh_devices()


static func watch_devices(watching: bool) -> void:
	var service := get_service()
	if service != null:
		service.watch_devices(watching)


static func get_device_controller() -> Node:
	var service := get_service()
	return service.get_device_controller() if service != null else null


static func get_config() -> ProximityVoiceConfig:
	var service := get_service()
	return service.config if service != null else null


static func get_roster() -> Array:
	var service := get_service()
	return service.get_roster() if service != null else []


static func get_peer_name(peer_id: int) -> String:
	var service := get_service()
	return service.get_peer_name(peer_id) if service != null else "Player %d" % peer_id


static func notify_roster_changed() -> void:
	var service := get_service()
	if service != null:
		service.notify_roster_changed()
