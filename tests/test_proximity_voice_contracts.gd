extends "res://tests/test_harness.gd"
## Text-parse contracts for the Proximity Voice addon: RPC shape, isolation, device rules, packaging.
## Only references res://addons/proximity_voice/ and res://tests/support so it can be copied into the addon repo.

const Src := preload("res://tests/support/source_text.gd")
const ADDON := "res://addons/proximity_voice/"
const MAIN := ADDON + "proximity_voice.gd"
const CONTROLLER := ADDON + "core/proximity_voice_device_controller.gd"
const ROWS := ADDON + "ui/proximity_voice_device_rows.gd"
const REQUIRED_FILES := ["plugin.cfg", "plugin.gd", "proximity_voice.gd", "LICENSE", "README.md", "icon.svg", "icon.png",
		"ui/proximity_voice_panel.tscn", "ui/proximity_voice_device_rows.tscn", "demo/demo.tscn"]
const FORBIDDEN_WORDS := ["Global", "Settings", "SettingsAccess", "NetworkAccess", "NetworkConfig", "SessionNetwork", "Steam",
		"Enemy", "is_eliminated", "AccessibilityText"]
const FORBIDDEN_PATHS := ["res://Core", "res://Entities", "res://scenes", "res://UI", "res://tests"]


## One assertion per rule: the message lists up to 20 violations ("path:line: reason").
func _assert_none(violations: Array, rule: String) -> void:
	assert_true(violations.is_empty(), "%s: %d violation(s): %s" % [rule, violations.size(), "; ".join(PackedStringArray(violations.slice(0, 20)))])


## Every .gd and .tscn under dir, recursively (dot-prefixed entries skipped).
func _addon_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for f in d.get_files():
		if (f.ends_with(".gd") or f.ends_with(".tscn")) and not f.begins_with("."):
			out.append(dir_path.path_join(f))
	for sub in d.get_directories():
		if not sub.begins_with("."):
			out.append_array(_addon_files(dir_path.path_join(sub)))
	return out


func test_voice_rpcs() -> void:
	var text := Src.code_only(Src.read(MAIN))
	assert_false(text.is_empty(), "proximity_voice.gd missing or empty")
	for fn in ["submit_voice", "receive_voice"]:
		var decl := Src.line_before_func(text, fn)
		assert_true(decl.begins_with("@rpc"), fn + " must be an @rpc")
		assert_true(decl.contains("unreliable_ordered"), fn + " must be unreliable_ordered")
		assert_true(Src.func_body(text, fn).contains("get_remote_sender_id"), fn + " must check the sender id")
	assert_true(Src.line_before_func(text, "submit_voice").contains("any_peer"), "submit_voice is any_peer (client to host)")
	var recv := Src.func_body(text, "receive_voice")
	assert_true(recv.contains("!= 1") or recv.contains("== 1"), "receive_voice accepts the host (peer 1) only")


func test_autoload_script_hooks() -> void:
	var code := Src.code_only(Src.read(MAIN))
	assert_false(code.is_empty(), "proximity_voice.gd missing or empty")
	assert_true(RegEx.create_from_string("(?m)^class_name\\b").search(code) == null, "the autoload script has no class_name")
	for hook in ["avatar_resolver", "can_hear", "roster_provider", "name_resolver", "capture_enabled"]:
		assert_true(RegEx.create_from_string("(?m)^var\\s+" + hook + "\\b").search(code) != null, "hook var " + hook)
	assert_true(RegEx.create_from_string("(?m)^signal\\s+roster_changed\\b").search(code) != null, "signal roster_changed")
	assert_true(code.contains("func notify_roster_changed("), "func notify_roster_changed")
	assert_true(code.contains("ProximityVoiceAvatars"), "falls back to ProximityVoiceAvatars when avatar_resolver is invalid")
	assert_true(code.contains("avatar_resolver.is_valid()") or code.contains("avatar_resolver.is_null()"), "checks avatar_resolver validity")
	assert_true(code.contains("_start_capture.call_deferred("), "capture setup is deferred")
	assert_true(code.contains('"headless"'), "capture is skipped on the headless display server")
	assert_false(code.contains("--itest"), "no game test flags inside the addon")


func test_voice_isolation_rules() -> void:
	var re_auto := RegEx.create_from_string("(?<![A-Za-z0-9_])(Settings|Global|ProximityVoice|SessionNetwork)\\.")
	var steam := RegEx.create_from_string("(?<![A-Za-z0-9_\"'])Steam\\.[A-Za-z_]")
	var empty_bad: Array = []
	var auto_bad: Array = []
	var steam_bad: Array = []
	var peer_bad: Array = []
	var ui_bad: Array = []
	var re_pv := RegEx.create_from_string("(?<![A-Za-z0-9_])ProximityVoice\\.")
	for path in Src.gd_files(ADDON + "core"):
		var t := Src.code_only(Src.read(path))
		if t.is_empty():
			empty_bad.append(path + ": empty")
		if re_auto.search(t) != null:
			auto_bad.append(path + ": references an autoload")
	for path in Src.gd_files(ADDON):
		var t := Src.code_only(Src.read(path))
		if steam.search(t) != null:
			steam_bad.append(path + ": uses the Steam singleton")
		if t.contains("Steam" + "MultiplayerPeer"):
			peer_bad.append(path + ": names the Steam peer class")
	for path in Src.gd_files(ADDON + "ui"):
		var t := Src.code_only(Src.read(path))
		if re_pv.search(t) != null:
			ui_bad.append(path + ": uses the bare ProximityVoice identifier, go through ProximityVoiceAccess")
	_assert_none(empty_bad, "addon core scripts are readable and non-empty")
	_assert_none(auto_bad, "addon core scripts do not reference autoloads")
	_assert_none(steam_bad, "no addon script uses the Steam singleton")
	_assert_none(peer_bad, "no addon script names the Steam peer class")
	_assert_none(ui_bad, "addon ui scripts never use the bare ProximityVoice identifier")


func test_addon_is_game_clean() -> void:
	var files := _addon_files(ADDON)
	assert_true(files.size() >= 10, "addon files found: %d" % files.size())
	var word_bad: Array = []
	var path_bad: Array = []
	for path in files:
		var raw := Src.read(path)
		var t := Src.code_only(raw) if path.ends_with(".gd") else raw
		for w in FORBIDDEN_WORDS:
			var re := RegEx.create_from_string("(?<![A-Za-z0-9_])" + w + "(?![A-Za-z0-9_])")
			if re.search(t) != null:
				word_bad.append("%s: mentions %s" % [path, w])
		for p in FORBIDDEN_PATHS:
			if t.contains(p):
				path_bad.append("%s: references %s" % [path, p])
	_assert_none(word_bad, "addon files mention no game words")
	_assert_none(path_bad, "addon files reference no game paths")


func test_required_files_and_plugin() -> void:
	var missing: Array = []
	for f in REQUIRED_FILES:
		if not FileAccess.file_exists(ADDON + f):
			missing.append(ADDON + f + ": required addon file missing")
	_assert_none(missing, "all required addon files exist")
	assert_true(Src.read(ADDON + "LICENSE").contains("MIT License"), "LICENSE is MIT")
	var cfg := Src.read(ADDON + "plugin.cfg")
	assert_true(cfg.contains("[plugin]") and cfg.contains("plugin.gd"), "plugin.cfg declares the plugin script")
	var plugin := Src.code_only(Src.read(ADDON + "plugin.gd"))
	assert_true(plugin.contains("add_autoload_singleton("), "plugin adds the autoload")
	assert_true(plugin.contains("remove_autoload_singleton("), "plugin removes the autoload")
	var marker := "proximity_voice/internal/added_ptt_action"
	assert_true(plugin.contains(marker), "plugin records a marker when it adds voice_ptt")
	var disable := Src.func_body(plugin, "_disable_plugin")
	assert_true(disable.contains(marker), "removal of voice_ptt is guarded by the marker (never delete the user's own action)")
	assert_true(disable.contains("remove_autoload_singleton("), "_disable_plugin removes the autoload")
	assert_true(Src.func_body(plugin, "_enable_plugin").contains("add_autoload_singleton("), "_enable_plugin adds the autoload")


func test_audio_device_calls_only_in_controller() -> void:
	assert_false(Src.read(CONTROLLER).is_empty(), "device controller missing or empty")
	var re := RegEx.create_from_string("(?<![A-Za-z0-9_])(input_device|output_device|get_input_device_list|get_output_device_list)(?![A-Za-z0-9_])")
	var bad: Array = []
	for path in Src.gd_files(ADDON):
		if path == CONTROLLER:
			continue
		var lines := Src.code_only(Src.read(path)).split("\n")
		for i in lines.size():
			if lines[i].contains("AudioServer") and re.search(lines[i]) != null:
				bad.append("%s:%d: touches AudioServer device properties: %s" % [path, i + 1, lines[i].strip_edges()])
	_assert_none(bad, "only the device controller touches AudioServer device properties")


# Calling it next to the mic player restart starts WASAPI capture twice (AUDCLNT_E_ALREADY_INITIALIZED, dead capture).
func test_controller_never_toggles_input_device_active() -> void:
	var code := Src.code_only(Src.read(CONTROLLER))
	assert_false(code.is_empty(), "device controller missing or empty")
	assert_false(code.contains("set_input_device_active"), "the mic player alone owns capture; never call set_input_device_active")


# "Default" reads back as the resolved real device name, so raw equality reports every switch as failed.
func test_controller_verifies_through_is_applied() -> void:
	var code := Src.code_only(Src.read(CONTROLLER))
	assert_false(code.is_empty(), "device controller missing or empty")
	var re_server := RegEx.create_from_string("(AudioServer\\.(input_device|output_device)\\s*[!=]=)|([!=]=\\s*AudioServer\\.(input_device|output_device))")
	var re_actual := RegEx.create_from_string("(?<![A-Za-z0-9_])actual\\s*[!=]=\\s*(target|requested)|(target|requested)\\s*[!=]=\\s*actual(?![A-Za-z0-9_])")
	var server_bad: Array = []
	var actual_bad: Array = []
	var lines := code.split("\n")
	for i in lines.size():
		if re_server.search(lines[i]) != null:
			server_bad.append("%s:%d: AudioServer equality, use is_applied: %s" % [CONTROLLER, i + 1, lines[i].strip_edges()])
		if re_actual.search(lines[i]) != null:
			actual_bad.append("%s:%d: raw actual/target equality, use is_applied: %s" % [CONTROLLER, i + 1, lines[i].strip_edges()])
	_assert_none(server_bad, "controller never compares AudioServer device properties directly")
	_assert_none(actual_bad, "controller never compares raw actual/target names")
	assert_true(code.contains("ProximityVoiceDeviceMath.is_applied("), "controller verifies switches with is_applied")
	assert_true(code.contains("ProximityVoiceDeviceMath.needs_apply("), "controller decides re-applies with needs_apply")
	assert_true(RegEx.create_from_string("(?m)^signal\\s+device_applied(\\s*\\(|\\s*$)").search(code) != null, "controller declares signal device_applied")
	assert_true(code.contains("AudioServer.input_device") and code.contains("AudioServer.output_device"), "controller still owns the device properties")


func test_audio_device_rows_ui_only_and_per_kind_status() -> void:
	var code := Src.code_only(Src.read(ROWS))
	assert_false(code.is_empty(), "proximity_voice_device_rows.gd missing or empty")
	assert_false(code.contains("AudioServer"), "rows script is UI only and must not mention AudioServer")
	assert_true(code.contains("_input_status"), "rows keeps a separate input status")
	assert_true(code.contains("_output_status"), "rows keeps a separate output status")


# The capture effect sits on a bus, so frames arrive at the output mix rate; decimating by the input rate breaks the voice.
func test_downsample_uses_bus_mix_rate() -> void:
	var body := Src.func_body(Src.code_only(Src.read(MAIN)), "_downsample")
	assert_false(body.is_empty(), "_downsample missing")
	assert_true(body.contains("AudioServer.get_mix_rate()"), "_downsample must use AudioServer.get_mix_rate (the bus rate)")
	assert_false(body.contains("get_input_mix_rate"), "_downsample must not use get_input_mix_rate")


# Playbacks are children of avatars, which scene changes free; a typed read of a freed entry aborts receive_voice.
func test_playback_cache_survives_freed_avatars() -> void:
	var code := Src.code_only(Src.read(MAIN))
	var body := Src.func_body(code, "_playback_for")
	assert_false(body.is_empty(), "_playback_for missing")
	assert_true(RegEx.create_from_string("var \\w+\\s*:\\s*ProximityVoicePlayback\\s*=\\s*_playbacks").search(body) == null,
			"_playback_for must not assign a cached playback to a typed variable before is_instance_valid")
	assert_true(body.contains("is_instance_valid("), "_playback_for checks the cached playback with is_instance_valid")
	var ready_body := Src.func_body(code, "_ready")
	for sig in ["connected_to_server", "server_disconnected"]:
		assert_true(ready_body.contains(sig + ".connect(_reset_session_state)"), "autoload resets per-session state on " + sig)
