class_name ProximityVoiceGateMath
extends RefCounted

const HANGOVER_SECONDS := 0.4
const MODE_PTT := "ptt"
const MODE_VAD := "vad"


static func rms(samples: PackedFloat32Array) -> float:
	if samples.is_empty():
		return 0.0
	var sum := 0.0
	for s in samples:
		sum += s * s
	return sqrt(sum / samples.size())


static func vad_next_hangover(level: float, threshold: float, hangover_left: float, delta: float) -> float:
	if level >= threshold:
		return HANGOVER_SECONDS
	return maxf(hangover_left - delta, 0.0)


static func should_transmit(enabled: bool, mode: String, ptt_held: bool, hangover_left: float) -> bool:
	if not enabled:
		return false
	match mode:
		MODE_PTT:
			return ptt_held
		MODE_VAD:
			return hangover_left > 0.0
	return false
