class_name ProximityVoiceCodec
extends RefCounted

const SAMPLE_RATE := 16000
const FRAME_SAMPLES := 320
const FRAME_BYTES := FRAME_SAMPLES * 2


static func encode(samples: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, roundi(clampf(samples[i], -1.0, 1.0) * 32767.0))
	return bytes


static func decode(bytes: PackedByteArray) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(bytes.size() / 2)
	for i in samples.size():
		samples[i] = bytes.decode_s16(i * 2) / 32767.0
	return samples


static func mono_from_stereo(frames: PackedVector2Array) -> PackedFloat32Array:
	var mono := PackedFloat32Array()
	mono.resize(frames.size())
	for i in frames.size():
		mono[i] = (frames[i].x + frames[i].y) * 0.5
	return mono
