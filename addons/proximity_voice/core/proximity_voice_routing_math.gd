class_name ProximityVoiceRoutingMath
extends RefCounted

const DEFAULT_HEARING_RADIUS := 10.0


# allowed is the host project's extra veto (the can_hear hook); distance alone decides otherwise.
static func hears(sender_id: int, listener_id: int, sender_pos: Vector3, listener_pos: Vector3,
		allowed: bool, radius: float = DEFAULT_HEARING_RADIUS) -> bool:
	if sender_id == listener_id or not allowed:
		return false
	return sender_pos.distance_to(listener_pos) <= radius
