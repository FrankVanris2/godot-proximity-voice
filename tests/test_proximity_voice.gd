extends "res://tests/test_harness.gd"
## Proximity Voice addon: pure helpers and config. References addon classes only (copyable into the addon repo).


## One assertion for a generated-sample check: the message lists up to 20 mismatches.
func _assert_none(violations: Array, rule: String) -> void:
	assert_true(violations.is_empty(), "%s: %d mismatch(es): %s" % [rule, violations.size(), "; ".join(PackedStringArray(violations.slice(0, 20)))])


func test_codec_constants() -> void:
	assert_eq(ProximityVoiceCodec.SAMPLE_RATE, 16000, "sample rate")
	assert_eq(ProximityVoiceCodec.FRAME_SAMPLES, 320, "20 ms at 16 kHz")
	assert_eq(ProximityVoiceCodec.FRAME_BYTES, 640, "16-bit mono frame")


func test_codec_encode_values() -> void:
	# [input floats, expected little-endian int16 values, label]
	for c in [[[0.0], [0], "zero"], [[1.0], [32767], "full scale"], [[-1.0], [-32767], "negative full scale"],
			[[2.5], [32767], "clamp high"], [[-9.0], [-32767], "clamp low"], [[0.5], [16384], "half rounds"],
			[[0.0, 1.0, -1.0], [0, 32767, -32767], "multiple"]]:
		var bytes := ProximityVoiceCodec.encode(PackedFloat32Array(c[0]))
		assert_eq(bytes.size(), c[1].size() * 2, "byte count " + c[2])
		var bad: Array = []
		for i in c[1].size():
			if bytes.decode_s16(i * 2) != c[1][i]:
				bad.append("sample %d: got %d, want %d" % [i, bytes.decode_s16(i * 2), c[1][i]])
		_assert_none(bad, "encode values " + c[2])
	assert_eq(ProximityVoiceCodec.encode(PackedFloat32Array()).size(), 0, "empty encodes to empty")


func test_codec_decode_and_round_trip() -> void:
	assert_eq(ProximityVoiceCodec.decode(PackedByteArray()).size(), 0, "empty decodes to empty")
	var odd := PackedByteArray([0, 0, 5])
	assert_eq(ProximityVoiceCodec.decode(odd).size(), 1, "trailing odd byte ignored")
	var one := PackedByteArray()
	one.resize(2)
	one.encode_s16(0, 16384)
	assert_near(ProximityVoiceCodec.decode(one)[0], 0.5, 0.001, "decode 16384 is about 0.5")
	for c in [[[0.0, 0.25, -0.25, 0.9, -0.9, 1.0, -1.0], "mixed"], [[0.001, -0.001], "tiny"]]:
		var back := ProximityVoiceCodec.decode(ProximityVoiceCodec.encode(PackedFloat32Array(c[0])))
		assert_eq(back.size(), c[0].size(), "round trip size " + c[1])
		var bad: Array = []
		for i in mini(back.size(), c[0].size()):
			if absf(back[i] - c[0][i]) > 0.0001:
				bad.append("sample %d: got %s, want %s" % [i, back[i], c[0][i]])
		_assert_none(bad, "round trip " + c[1])
	var clipped := ProximityVoiceCodec.decode(ProximityVoiceCodec.encode(PackedFloat32Array([3.0, -3.0])))
	assert_near(clipped[0], 1.0, 0.0001, "clipped high")
	assert_near(clipped[1], -1.0, 0.0001, "clipped low")


func test_codec_mono_from_stereo() -> void:
	var m := ProximityVoiceCodec.mono_from_stereo(PackedVector2Array([Vector2(1, 1), Vector2(1, -1), Vector2(0.5, 0.0), Vector2.ZERO]))
	assert_eq(m.size(), 4, "one mono sample per stereo frame")
	var bad: Array = []
	for c in [[0, 1.0], [1, 0.0], [2, 0.25], [3, 0.0]]:
		if m.size() <= c[0] or absf(m[c[0]] - c[1]) > 0.0001:
			bad.append("frame %d: want %s" % [c[0], c[1]])
	_assert_none(bad, "mono average of stereo frames")
	assert_eq(ProximityVoiceCodec.mono_from_stereo(PackedVector2Array()).size(), 0, "empty")


func test_gate_rms() -> void:
	for c in [[[], 0.0, "empty"], [[0.0, 0.0], 0.0, "silence"], [[0.5, 0.5, 0.5], 0.5, "constant"],
			[[0.5, -0.5], 0.5, "sign ignored"], [[1.0, 0.0], 0.70710678, "half energy"]]:
		assert_near(ProximityVoiceGateMath.rms(PackedFloat32Array(c[0])), c[1], 0.0001, "rms " + c[2])


func test_gate_vad_hangover() -> void:
	assert_true(ProximityVoiceGateMath.HANGOVER_SECONDS > 0.0, "hangover is positive")
	var dt := 0.02
	# [rms, threshold, hangover_left, expected hangover_left, label]
	for c in [[0.5, 0.1, 0.0, ProximityVoiceGateMath.HANGOVER_SECONDS, "loud opens and fills hangover"],
			[0.1, 0.1, 0.0, ProximityVoiceGateMath.HANGOVER_SECONDS, "equal to threshold counts as loud"],
			[0.05, 0.1, 0.0, 0.0, "quiet stays closed"],
			[0.05, 0.1, 0.1, 0.1 - dt, "quiet decays hangover"],
			[0.05, 0.1, 0.01, 0.0, "decay never negative"],
			[0.5, 0.1, 0.05, ProximityVoiceGateMath.HANGOVER_SECONDS, "loud refills"]]:
		assert_near(ProximityVoiceGateMath.vad_next_hangover(c[0], c[1], c[2], dt), c[3], 0.0001, c[4])


func test_gate_should_transmit() -> void:
	# [enabled, mode, ptt_held, hangover_left, expected, label]
	for c in [[true, "ptt", true, 0.0, true, "ptt held"], [true, "ptt", false, 0.0, false, "ptt not held"],
			[true, "ptt", false, 0.5, false, "ptt ignores hangover"],
			[true, "vad", false, 0.2, true, "vad open"], [true, "vad", true, 0.0, false, "vad ignores ptt key"],
			[true, "vad", false, 0.0, false, "vad closed"],
			[false, "ptt", true, 0.0, false, "disabled beats ptt"], [false, "vad", false, 1.0, false, "disabled beats vad"],
			[true, "bogus", true, 1.0, false, "unknown mode"]]:
		assert_eq(ProximityVoiceGateMath.should_transmit(c[0], c[1], c[2], c[3]), c[4], c[5])


func test_routing_hears() -> void:
	var r := ProximityVoiceRoutingMath.DEFAULT_HEARING_RADIUS
	assert_near(r, 10.0, 0.0001, "DEFAULT_HEARING_RADIUS equals the old VoiceRoutingMath.HEARING_RADIUS")
	var o := Vector3.ZERO
	# [sender_id, listener_id, sender_pos, listener_pos, allowed, radius, expected, label]
	for c in [[2, 3, o, Vector3(1, 0, 0), true, r, true, "near"],
			[2, 3, o, Vector3(r, 0, 0), true, r, true, "exactly at radius"],
			[2, 3, o, Vector3(r + 0.01, 0, 0), true, r, false, "just over radius"],
			[2, 3, o, Vector3(r * 0.8, 0, r * 0.8), true, r, false, "diagonal beyond radius"],
			[2, 3, o, Vector3(0, 100, 0), true, r, false, "vertical distance counts (3D)"],
			[2, 3, o, Vector3(1, 0, 0), false, r, false, "allowed=false vetoes"],
			[2, 3, o, Vector3(r + 1, 0, 0), false, r, false, "not allowed and far"],
			[2, 2, o, o, true, r, false, "same peer never hears itself"],
			[2, 2, o, Vector3(1, 0, 0), true, r, false, "same peer with distance"],
			[2, 3, o, Vector3(30, 0, 0), true, 50.0, true, "custom larger radius"],
			[2, 3, o, Vector3(30, 0, 0), true, 10.0, false, "custom smaller radius"],
			[2, 3, o, Vector3(5, 0, 0), true, 5.0, true, "custom radius boundary"],
			[1, 2, o, Vector3(2, 0, 0), true, r, true, "host sender"]]:
		assert_eq(ProximityVoiceRoutingMath.hears(c[0], c[1], c[2], c[3], c[4], c[5]), c[6], c[7])
	assert_eq(ProximityVoiceRoutingMath.hears(2, 3, o, Vector3(5, 0, 0), true), true, "radius defaults to DEFAULT_HEARING_RADIUS (near)")
	assert_eq(ProximityVoiceRoutingMath.hears(2, 3, o, Vector3(r + 1.0, 0, 0), true), false, "radius defaults to DEFAULT_HEARING_RADIUS (far)")


func test_config_defaults() -> void:
	var cfg := ProximityVoiceConfig.new()
	# [property, expected default]; the game's SettingsSchema parity is checked in test_voice_game_integration.gd
	for c in [["enabled", true], ["activation", "ptt"], ["vad_threshold", 0.02], ["output_volume", 1.0],
			["input_device", "Default"], ["output_device", "Default"]]:
		assert_eq(cfg.get(c[0]), c[1], "default " + c[0])
	assert_near(cfg.hearing_radius, 10.0, 0.0001, "default hearing_radius")
	assert_eq(cfg.hearing_radius, ProximityVoiceRoutingMath.DEFAULT_HEARING_RADIUS, "hearing_radius matches routing default")
	assert_eq(cfg.ptt_action, &"voice_ptt", "default ptt_action")
	assert_eq(ProximityVoiceConfig.KEY_ENABLED, "enabled", "KEY_ENABLED")
	assert_eq(ProximityVoiceConfig.KEY_ACTIVATION, "activation", "KEY_ACTIVATION")
	assert_eq(ProximityVoiceConfig.KEY_VAD_THRESHOLD, "vad_threshold", "KEY_VAD_THRESHOLD")
	assert_eq(ProximityVoiceConfig.KEY_OUTPUT_VOLUME, "output_volume", "KEY_OUTPUT_VOLUME")
	assert_eq(ProximityVoiceConfig.KEY_INPUT_DEVICE, "input_device", "KEY_INPUT_DEVICE")
	assert_eq(ProximityVoiceConfig.KEY_OUTPUT_DEVICE, "output_device", "KEY_OUTPUT_DEVICE")


func test_config_clamps_and_validation() -> void:
	# [property, assigned, expected, label]; float clamps are 0..1 (same as SettingsSchema.sanitize_value)
	for c in [["vad_threshold", -1.0, 0.0, "vad below 0"], ["vad_threshold", 0.5, 0.5, "vad in range"], ["vad_threshold", 2.0, 1.0, "vad above 1"],
			["vad_threshold", 0.0, 0.0, "vad zero"], ["vad_threshold", 1.0, 1.0, "vad one"],
			["output_volume", -0.5, 0.0, "volume below 0"], ["output_volume", 0.25, 0.25, "volume in range"], ["output_volume", 9.0, 1.0, "volume above 1"],
			["output_volume", 0.0, 0.0, "volume zero"]]:
		var cfg := ProximityVoiceConfig.new()
		cfg.set(c[0], c[1])
		assert_near(cfg.get(c[0]), c[2], 0.0001, "clamp " + c[3])
	# [assigned activation, expected, label]
	for c in [["vad", "vad", "vad accepted"], ["ptt", "ptt", "ptt accepted"], ["bogus", "ptt", "unknown rejected"],
			["", "ptt", "empty rejected"], ["VAD", "ptt", "case sensitive"]]:
		var cfg := ProximityVoiceConfig.new()
		cfg.activation = c[0]
		assert_eq(cfg.activation, c[1], "activation " + c[2])
	var kept := ProximityVoiceConfig.new()
	kept.activation = "vad"
	kept.activation = "bogus"
	assert_eq(kept.activation, "vad", "invalid activation leaves the previous value")


func test_config_value_changed_signal() -> void:
	# [property, new value, label]; each new value differs from the default
	for c in [["enabled", false, "enabled"], ["activation", "vad", "activation"], ["vad_threshold", 0.3, "vad_threshold"],
			["output_volume", 0.4, "output_volume"], ["input_device", "Mic A", "input_device"], ["output_device", "Speakers B", "output_device"]]:
		var cfg := ProximityVoiceConfig.new()
		var got: Array = []
		cfg.value_changed.connect(func(k: String) -> void: got.append(k))
		var default_value: Variant = cfg.get(c[0])
		cfg.set(c[0], default_value)
		assert_eq(got.size(), 0, "no emit when set to the current value: " + c[2])
		cfg.set(c[0], c[1])
		assert_eq(got, [c[0]], "emits once with the property name: " + c[2])
		cfg.set(c[0], c[1])
		assert_eq(got.size(), 1, "same value twice emits once: " + c[2])
		cfg.set(c[0], default_value)
		assert_eq(got, [c[0], c[0]], "changing back emits again: " + c[2])
	var cfg2 := ProximityVoiceConfig.new()
	var got2: Array = []
	cfg2.value_changed.connect(func(k: String) -> void: got2.append(k))
	cfg2.activation = "bogus"
	cfg2.output_volume = 5.0  # clamps to 1.0 == default: no actual change
	cfg2.vad_threshold = -3.0
	assert_eq(got2, ["vad_threshold"], "rejected or clamped-to-same assignments do not emit; a real clamped change does")
	cfg2.vad_threshold = -9.0
	assert_eq(got2.size(), 1, "clamped to the same value again does not emit")


func test_avatars_find_in_group() -> void:
	assert_eq(ProximityVoiceAvatars.GROUP, "proximity_voice_avatar", "group name")
	var a := Node3D.new()
	a.name = "2"
	var b := Node3D.new()
	b.name = "3"
	var wrong := Node3D.new()
	wrong.name = "Player2"
	var not3d := Node.new()
	not3d.name = "7"
	var dup := Node3D.new()
	dup.name = "2"
	var nodes: Array = [wrong, not3d, a, b, dup]
	# [nodes, peer id, expected node (or null), label]
	for c in [[nodes, 2, a, "first match by name"], [nodes, 3, b, "other peer"], [nodes, 7, null, "non-Node3D ignored"],
			[nodes, 99, null, "no such peer"], [[], 2, null, "empty list"], [[wrong], 2, null, "wrong name ignored"],
			[[not3d, a], 2, a, "skips non-Node3D then matches"], [[dup, a], 2, dup, "first of duplicates wins"],
			[nodes, 1, null, "host id absent"]]:
		assert_eq(ProximityVoiceAvatars.find_in_group(c[0], c[1]), c[2], "find_in_group " + c[3])
	for n in [a, b, wrong, not3d, dup]:
		n.free()


func test_mix_gain() -> void:
	# [enabled, master, peer_volume, muted, expected linear, label]
	for c in [[true, 1.0, 1.0, false, 1.0, "full"], [true, 0.5, 1.0, false, 0.5, "master only"],
			[true, 1.0, 0.5, false, 0.5, "peer only"], [true, 0.5, 0.5, false, 0.25, "master times peer"],
			[true, 1.0, 1.0, true, 0.0, "mute beats volume"], [false, 1.0, 1.0, false, 0.0, "disabled beats all"],
			[false, 1.0, 1.0, true, 0.0, "disabled and muted"], [true, 0.0, 1.0, false, 0.0, "master zero"],
			[true, 2.0, 1.0, false, 1.0, "master clamped high"], [true, -1.0, 1.0, false, 0.0, "master clamped low"],
			[true, 1.0, 5.0, false, 1.0, "peer clamped high"], [true, 1.0, -3.0, false, 0.0, "peer clamped low"]]:
		assert_near(ProximityVoiceMixMath.gain(c[0], c[1], c[2], c[3]), c[4], 0.0001, c[5])


func test_mix_to_db() -> void:
	assert_near(ProximityVoiceMixMath.SILENT_DB, -80.0, 0.0001, "silent floor")
	for c in [[1.0, 0.0, "unity"], [0.5, -6.0206, "half"], [0.1, -20.0, "tenth"], [0.0, -80.0, "zero is floor"],
			[-1.0, -80.0, "negative is floor"], [0.00001, -80.0, "tiny clamps to floor"]]:
		assert_near(ProximityVoiceMixMath.to_db(c[0]), c[1], 0.01, "to_db " + c[2])


func test_packet_payload_validation() -> void:
	assert_true(ProximityVoicePacket.MAX_PAYLOAD_BYTES >= ProximityVoiceCodec.FRAME_BYTES, "cap fits at least one frame")
	var cap := ProximityVoicePacket.MAX_PAYLOAD_BYTES
	for c in [[0, false, "empty"], [1, false, "odd size"], [2, true, "smallest valid"], [ProximityVoiceCodec.FRAME_BYTES, true, "one frame"],
			[cap, true, "exactly at cap"], [cap + 2, false, "over cap"], [cap + 1, false, "over cap odd"], [100000, false, "huge"]]:
		var pcm := PackedByteArray()
		pcm.resize(c[0])
		assert_eq(ProximityVoicePacket.is_valid_payload(pcm), c[1], "payload " + c[2])


func test_packet_sequence() -> void:
	# [seq, last_seq, expected, label]; last_seq -1 means nothing received yet
	for c in [[0, -1, true, "first packet"], [5, 4, true, "next"], [5, 5, false, "duplicate"], [4, 5, false, "stale"],
			[10, 5, true, "gap allowed"], [0, 65535, true, "wraps forward"], [65535, 0, false, "wrapped stale"],
			[100, 30000, false, "far behind is stale"], [3, 65530, true, "wrap with small gap"]]:
		assert_eq(ProximityVoicePacket.is_newer(c[0], c[1]), c[2], c[3])
	for c in [[0, 1], [1, 2], [65534, 65535], [65535, 0]]:
		assert_eq(ProximityVoicePacket.next_seq(c[0]), c[1], "next_seq(%d)" % c[0])


func test_packet_rate_limit() -> void:
	assert_eq(ProximityVoicePacket.MAX_PACKETS_PER_SECOND, 60, "cap from plan")
	for c in [[0, true], [1, true], [60, true], [61, false], [500, false]]:
		assert_eq(ProximityVoicePacket.within_rate_limit(c[0]), c[1], "within_rate_limit(%d)" % c[0])


func test_device_normalize_list() -> void:
	assert_eq(ProximityVoiceDeviceMath.DEFAULT_DEVICE, "Default", "default name")
	# [input, expected, label]
	for c in [[[], ["Default"], "empty gets Default"], [["Default"], ["Default"], "only Default"],
			[["Mic A", "Mic B"], ["Default", "Mic A", "Mic B"], "Default prepended"],
			[["Mic A", "Default", "Mic B"], ["Default", "Mic A", "Mic B"], "Default moved first"],
			[["", "Mic A", ""], ["Default", "Mic A"], "empties dropped"],
			[["Mic A", "Mic B", "Mic A", "Mic B"], ["Default", "Mic A", "Mic B"], "dupes keep first occurrence"],
			[["Default", "Default", "X"], ["Default", "X"], "duplicate Default"],
			[["B", "A", "B", "C", "A"], ["Default", "B", "A", "C"], "order of first occurrence"],
			[[""], ["Default"], "only empty"]]:
		var got := ProximityVoiceDeviceMath.normalize_list(PackedStringArray(c[0]))
		assert_eq(Array(got), c[1], "normalize_list " + c[2])


func test_device_resolve() -> void:
	# [saved, available, expected, label]
	for c in [["Mic A", ["Default", "Mic A"], "Mic A", "present"], ["Mic A", ["Default", "Mic B"], "Default", "missing falls back"],
			["", ["Default", "Mic A"], "Default", "empty saved"], ["Default", ["Default"], "Default", "saved Default"],
			["Mic A", [], "Default", "empty list"], ["mic a", ["Default", "Mic A"], "Default", "case sensitive"],
			["Mic A", ["Mic A"], "Mic A", "present without Default entry"]]:
		assert_eq(ProximityVoiceDeviceMath.resolve(c[0], PackedStringArray(c[1])), c[2], "resolve " + c[3])


const REALTEK := "Microphone Array (Realtek(R) Audio)"


func test_device_is_applied() -> void:
	# [requested, actual, expected, label]; the "Default" alias (and empty, as resolve() treats it) reads back as the real device
	for c in [["Default", "Default", true, "alias reads back as itself"], ["Default", REALTEK, true, "alias resolves to real device"],
			["Mic B", "Mic B", true, "concrete exact match"], ["Mic B", REALTEK, false, "concrete resolved elsewhere"],
			["Mic B", "Default", false, "concrete fell back to Default"], ["Default", "", false, "alias with empty read-back"],
			["Mic B", "", false, "concrete with empty read-back"], ["Mic B", "mic b", false, "concrete is case sensitive"],
			["", "x", true, "empty request behaves like Default"], ["", "", false, "empty request, empty read-back"],
			[REALTEK, REALTEK, true, "real name with parentheses"]]:
		assert_eq(ProximityVoiceDeviceMath.is_applied(c[0], c[1]), c[2], "is_applied " + c[3])


func test_device_needs_apply() -> void:
	# [target, last_applied, actual, expected, label]
	for c in [["Mic B", "Mic B", "Mic B", false, "concrete already applied"],
			["Default", "Default", REALTEK, false, "alias applied, read-back is the real device"],
			["Default", "Default", "Default", false, "alias applied, read-back is Default"],
			["Mic B", "Default", "Default", true, "target changed"], ["Default", "Mic B", "Mic B", true, "changed back to Default"],
			["Mic B", "", "Default", true, "nothing applied yet"], ["Default", "", REALTEK, true, "nothing applied yet (alias)"],
			["Mic B", "Mic B", REALTEK, true, "concrete no longer reflected"],
			["Mic B", "Mic B", "", true, "concrete with empty read-back"],
			["Default", "Default", "", true, "alias with empty read-back"],
			["", "", "Mic B", true, "empty last_applied always applies"]]:
		assert_eq(ProximityVoiceDeviceMath.needs_apply(c[0], c[1], c[2]), c[3], "needs_apply " + c[4])


func test_device_list_changed() -> void:
	# [old, new, expected, label]
	for c in [[["Default", "A"], ["Default", "A"], false, "identical"], [[], [], false, "both empty"],
			[["Default", "A"], ["Default", "A", "B"], true, "added"], [["Default", "A", "B"], ["Default", "A"], true, "removed"],
			[["Default", "A", "B"], ["Default", "B", "A"], true, "reordered"], [["Default", "A"], ["Default", "B"], true, "renamed"],
			[[], ["Default"], true, "empty to one"]]:
		assert_eq(ProximityVoiceDeviceMath.list_changed(PackedStringArray(c[0]), PackedStringArray(c[1])), c[2], "list_changed " + c[3])


func test_device_level_from_rms() -> void:
	# [rms, expected, label]
	for c in [[0.0, 0.0, "silence"], [-0.5, 0.0, "negative treated as silence"], [0.0000001, 0.0, "below floor"],
			[1.0, 1.0, "at clip"], [1.5, 1.0, "above clip"], [100.0, 1.0, "huge"]]:
		assert_near(ProximityVoiceDeviceMath.level_from_rms(c[0]), c[1], 0.0001, "level " + c[2])
	var prev := -1.0
	var range_bad: Array = []
	var mono_bad: Array = []
	for r in [0.0, 0.0005, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3, 0.7, 1.0]:
		var lv := ProximityVoiceDeviceMath.level_from_rms(r)
		if lv < 0.0 or lv > 1.0:
			range_bad.append("rms %s: level %s outside 0..1" % [r, lv])
		if lv < prev:
			mono_bad.append("rms %s: level %s below previous %s" % [r, lv, prev])
		prev = lv
	_assert_none(range_bad, "level stays in 0..1")
	_assert_none(mono_bad, "level is monotonic in rms")
	var mid_bad: Array = []
	for r in [0.01, 0.03, 0.1, 0.3]:
		var lv := ProximityVoiceDeviceMath.level_from_rms(r)
		if lv <= 0.0 or lv >= 1.0:
			mid_bad.append("rms %s: level %s not strictly between 0 and 1" % [r, lv])
	_assert_none(mid_bad, "mid-range rms reads strictly between 0 and 1")
	assert_true(ProximityVoiceDeviceMath.level_from_rms(0.1) > ProximityVoiceDeviceMath.level_from_rms(0.01), "louder reads higher")
