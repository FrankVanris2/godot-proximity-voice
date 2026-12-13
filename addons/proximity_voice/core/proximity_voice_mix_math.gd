class_name ProximityVoiceMixMath
extends RefCounted

const SILENT_DB := -80.0


static func gain(enabled: bool, master: float, peer_volume: float, muted: bool) -> float:
	if not enabled or muted:
		return 0.0
	return clampf(master, 0.0, 1.0) * clampf(peer_volume, 0.0, 1.0)


static func to_db(linear: float) -> float:
	if linear <= 0.0:
		return SILENT_DB
	return maxf(linear_to_db(linear), SILENT_DB)
