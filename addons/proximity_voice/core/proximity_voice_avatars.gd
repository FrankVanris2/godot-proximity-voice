class_name ProximityVoiceAvatars
extends RefCounted
## Default avatar lookup: a Node3D in group GROUP whose name is the peer id.

const GROUP := "proximity_voice_avatar"


static func find_in_group(tree_nodes: Array, peer_id: int) -> Node3D:
	var wanted := str(peer_id)
	for node in tree_nodes:
		if node is Node3D and node.name == wanted:
			return node
	return null
