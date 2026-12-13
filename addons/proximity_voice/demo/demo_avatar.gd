extends Node3D
## One demo player: a capsule named after its peer id, in the default avatar group so Proximity Voice finds it.
## The local avatar reads WASD and reports its position; remote avatars are moved by the demo's position RPC.

signal moved(position: Vector3)

const SPEED := 5.0
const SEND_INTERVAL := 0.05
const CAMERA_OFFSET := Vector3(0.0, 9.0, 11.0)

var is_local := false
var _since_sent := 0.0


func _ready() -> void:
	add_to_group(ProximityVoiceAvatars.GROUP)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = CapsuleMesh.new()
	mesh_instance.position.y = 1.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.from_hsv(fmod(name.to_int() * 0.37, 1.0), 0.7, 0.9)
	mesh_instance.material_override = material
	add_child(mesh_instance)
	var label := Label3D.new()
	label.text = "Peer " + str(name)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.6
	add_child(label)
	if is_local:
		var camera := Camera3D.new()
		add_child(camera)
		camera.position = CAMERA_OFFSET
		camera.look_at_from_position(CAMERA_OFFSET, Vector3.ZERO)
		camera.make_current()
		# The camera sits about 14 m away, beyond the 10 m hearing radius. Without a listener on the avatar,
		# Godot would hear from the camera and every voice would be cut off. Hear from the avatar's head instead.
		var listener := AudioListener3D.new()
		listener.position.y = 1.6
		add_child(listener)
		listener.make_current()


func _process(delta: float) -> void:
	if not is_local:
		return
	var direction := Vector3(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), 0.0,
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if direction != Vector3.ZERO:
		position += direction.normalized() * SPEED * delta
	_since_sent += delta
	if _since_sent >= SEND_INTERVAL:
		_since_sent = 0.0
		moved.emit(position)
