class_name ProximityVoicePlayback
extends AudioStreamPlayer3D
## One per remote speaker, attached to that speaker's avatar so Godot's 3D attenuation does the distance falloff.

const PREBUFFER_SAMPLES := ProximityVoiceCodec.FRAME_SAMPLES * 2
const GENERATOR_BUFFER_SECONDS := 0.4
const UNIT_SIZE := 4.0

var _generator_playback: AudioStreamGeneratorPlayback
var _queue := PackedFloat32Array()
var _primed := false


func _init(radius := ProximityVoiceRoutingMath.DEFAULT_HEARING_RADIUS) -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = ProximityVoiceCodec.SAMPLE_RATE
	generator.buffer_length = GENERATOR_BUFFER_SECONDS
	stream = generator
	unit_size = UNIT_SIZE
	max_distance = radius


func _ready() -> void:
	play()
	_generator_playback = get_stream_playback() as AudioStreamGeneratorPlayback


func set_gain(linear: float) -> void:
	volume_db = ProximityVoiceMixMath.to_db(linear)


func push_pcm(pcm: PackedByteArray) -> void:
	_queue.append_array(ProximityVoiceCodec.decode(pcm))


func _process(_delta: float) -> void:
	if _generator_playback == null:
		return
	if not _primed:
		if _queue.size() < PREBUFFER_SAMPLES:
			return
		_primed = true
	var count := mini(_queue.size(), _generator_playback.get_frames_available())
	if count > 0:
		var frames := PackedVector2Array()
		frames.resize(count)
		for i in count:
			frames[i] = Vector2(_queue[i], _queue[i])
		_generator_playback.push_buffer(frames)
		_queue = _queue.slice(count)
	elif _queue.is_empty():
		_primed = false
