class_name ProximityVoicePacket
extends RefCounted

const MAX_PAYLOAD_BYTES := ProximityVoiceCodec.FRAME_BYTES * 4
const MAX_PACKETS_PER_SECOND := 60
const SEQ_MODULUS := 65536


static func is_valid_payload(pcm: PackedByteArray) -> bool:
	return pcm.size() >= 2 and pcm.size() <= MAX_PAYLOAD_BYTES and pcm.size() % 2 == 0


static func is_newer(seq: int, last_seq: int) -> bool:
	if last_seq < 0:
		return true
	var ahead := posmod(seq - last_seq, SEQ_MODULUS)
	return ahead != 0 and ahead < SEQ_MODULUS / 2


static func next_seq(seq: int) -> int:
	return (seq + 1) % SEQ_MODULUS


static func within_rate_limit(packets_this_second: int) -> bool:
	return packets_this_second <= MAX_PACKETS_PER_SECOND
