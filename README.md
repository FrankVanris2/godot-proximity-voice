# Proximity Voice

Proximity voice chat for Godot 4.6 multiplayer games. Each player's microphone is captured, sent to the host, relayed to the players who are close enough to hear it, and played back as 3D positional audio on the speaker's avatar.

Features:

- Push-to-talk or voice activity detection
- Host-relayed audio (works with any `MultiplayerPeer`, including ENet)
- Distance culling on the host plus 3D attenuation on the listener
- Per-player mute and volume (local only)
- Microphone and speaker device picker with a live input level meter
- Ready-made voice panel and device rows scenes
- Hooks to adapt avatar lookup, hearing rules, roster and naming to your game
- A small two-instance demo scene

Requires Godot 4.6 or newer.

## Quick start

1. Copy `addons/proximity_voice/` into your project and enable it in Project Settings > Plugins. This registers the `ProximityVoice` autoload, adds a `voice_ptt` input action (V) if you have none, and turns on `audio/driver/enable_input`.
2. Restart the editor if the microphone stays silent: `enable_input` is read at startup. On Windows, microphone access must be allowed for desktop apps.
3. Give every player avatar a `Node3D` named after its peer id (`"1"`, `"1428636173"`, ...) and add it to the group `proximity_voice_avatar`. Or set `ProximityVoice.avatar_resolver` (see below).
4. Use Godot's high-level multiplayer as usual (`multiplayer.multiplayer_peer = ...`). Voice starts working once peers are connected and avatars exist.
5. Optionally instance `ui/proximity_voice_panel.tscn` (call `open()`) or `ui/proximity_voice_device_rows.tscn` in your menus.

## Hooks

Set these on the `ProximityVoice` autoload, normally from your own autoload that runs right after it. Capture and device setup are deferred one frame so the hooks and `config` are in place first.

| Hook | Signature | Default |
| --- | --- | --- |
| `avatar_resolver` | `Callable(peer_id: int) -> Node3D` | nodes in group `proximity_voice_avatar` named `str(peer_id)` |
| `can_hear` | `Callable(sender_id: int, listener_id: int) -> bool` (host only) | none: distance decides |
| `roster_provider` | `Callable() -> Array` of peer ids | `multiplayer.get_peers()` |
| `name_resolver` | `Callable(peer_id: int) -> String` | `"Player 12"`, `"Player 1 (Host)"` |
| `capture_enabled` | `bool` | `true` (always off on the headless display server) |

`can_hear` runs on the host after the distance check and may only veto. Example: a team rule where spectators are heard only by other spectators.

```gdscript
func _ready() -> void:
	ProximityVoice.can_hear = func(sender_id: int, listener_id: int) -> bool:
		var sender_out: bool = players[sender_id].is_out
		var listener_out: bool = players[listener_id].is_out
		return not sender_out or listener_out
```

Call `ProximityVoice.notify_roster_changed()` when your own roster changes; the panel refreshes on the `roster_changed` signal. With the default roster, a client only sees the host in the panel because Godot only exposes the host to clients; supply `roster_provider` to list everyone.

## Settings

`ProximityVoice.config` is a `ProximityVoiceConfig` resource: `enabled`, `activation` (`"ptt"` or `"vad"`), `vad_threshold`, `output_volume`, `input_device`, `output_device`, `hearing_radius` (10 m), `ptt_action` (`voice_ptt`). It emits `value_changed(key)` only when a value really changes. The addon never saves anything: load your saved values into `config` at startup and listen to `value_changed` to persist them. Per-player mute and volume are local to each peer and are never sent over the network or saved.

## Notes and limitations

- Audio is uncompressed 16 kHz mono 16-bit PCM, about 256 kbps per active speaker. All encoding goes through `ProximityVoiceCodec` and the packet checks in `ProximityVoicePacket` assume PCM16; swapping in a codec such as Opus would start there. It is not implemented in 1.0.
- Voices are heard from the current `Camera3D` unless an `AudioListener3D` is current. With a third-person or top-down camera that sits more than `hearing_radius` (10 m) from the player, add an `AudioListener3D` to the local avatar and call `make_current()`, or nothing will be heard. The demo does this.
- All voice goes through the host: the host needs enough upload bandwidth for every listener.
- No echo cancellation or noise suppression. Use headphones.
- Voice uses its own RPC channel (1) with `unreliable_ordered`. Keep it free of other traffic.
- The device picker is built for Windows (WASAPI). Device switching is verified by reading the active device back, and the microphone player restarts once if the driver is slow to follow.
- Mute, volume and device choices are per player and local only.
- Both the host and every client need the addon with the same version; the wire format is not versioned.

## Demo

Open `demo/demo.tscn` and run it twice (Debug > Customize Run Instances > Enable Multiple Instances, or export). Press Host in one window and Join in the other (ENet, 127.0.0.1). Walk with WASD: voice fades with distance and is cut off beyond 10 m, and the two boxes are far enough apart to leave hearing range. Hold V to talk, or the demo falls back to voice activation when no `voice_ptt` action exists. Use the Voice panel button to mute or change volume. Use headphones when both windows are on one machine.

<img width="1142" height="677" alt="image" src="https://github.com/user-attachments/assets/3371f7cf-7453-496b-8c80-0d47923614a1" />


## License

MIT, see `LICENSE`. Copyright (c) 2026 Frank Vanris.

## Changelog

- 1.0.0: first release.
