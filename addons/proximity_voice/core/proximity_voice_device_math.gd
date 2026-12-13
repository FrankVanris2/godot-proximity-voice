class_name ProximityVoiceDeviceMath
extends RefCounted

const DEFAULT_DEVICE := "Default"
const METER_FLOOR_DB := -60.0


static func normalize_list(names: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray([DEFAULT_DEVICE])
	for device in names:
		if not device.is_empty() and not result.has(device):
			result.append(device)
	return result


static func resolve(saved: String, available: PackedStringArray) -> String:
	if available.has(saved):
		return saved
	return DEFAULT_DEVICE


static func is_alias(requested: String) -> bool:
	return requested.is_empty() or requested == DEFAULT_DEVICE


# "Default" is an alias: the driver reads it back as the resolved real device, so only a non-empty read-back counts.
static func is_applied(requested: String, actual: String) -> bool:
	if actual.is_empty():
		return false
	if is_alias(requested):
		return true
	return requested == actual


static func needs_apply(target: String, last_applied: String, actual: String) -> bool:
	if last_applied.is_empty() or target != last_applied:
		return true
	return not is_applied(target, actual)


static func list_changed(old_list: PackedStringArray, new_list: PackedStringArray) -> bool:
	return old_list != new_list


static func level_from_rms(rms: float) -> float:
	if rms <= 0.0:
		return 0.0
	return clampf((linear_to_db(rms) - METER_FLOOR_DB) / -METER_FLOOR_DB, 0.0, 1.0)
