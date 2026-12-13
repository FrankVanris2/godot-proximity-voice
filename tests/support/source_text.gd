## Shared text-parsing helpers for contract tests (scene/script files read as text).
## Pure statics, no asserts: callers assert on the return values.
## Usage: const Src := preload("res://tests/support/source_text.gd")
## Read files as text instead of load()-ing them: many game scripts reference the
## Global/Settings autoloads, which do not exist under the --script test runner.
extends RefCounted


## File contents, or "" when the file is missing. Callers assert non-empty.
static func read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


## Source text with `#` comment tails removed.
static func code_only(text: String) -> String:
	var out: Array[String] = []
	for line in text.split("\n"):
		var i := line.find("#")
		out.append(line if i < 0 else line.substr(0, i))
	return "\n".join(out)


## The `[node name="<node_name>" ...]` header line of a .tscn, or "".
static func node_header(text: String, node_name: String) -> String:
	for line in text.split("\n"):
		if line.begins_with('[node name="%s"' % node_name):
			return line
	return ""


## Property lines under the `[node name="<node_name>"` section(s) of a .tscn.
static func node_body(text: String, node_name: String) -> String:
	var out: Array[String] = []
	var inside := false
	for line in text.split("\n"):
		if line.begins_with("["):
			inside = line.begins_with('[node name="%s"' % node_name)
			continue
		if inside:
			out.append(line)
	return "\n".join(out)


## The first `[node ...]` line of a .tscn (the scene root), or "".
static func first_node_line(text: String) -> String:
	for line in text.split("\n"):
		if line.begins_with("[node "):
			return line
	return ""


## Body of `func <name>(` up to (not including) the next top-level func/@rpc/static func line.
static func func_body(text: String, name: String) -> String:
	var out: Array[String] = []
	var inside := false
	for line in text.split("\n"):
		if line.begins_with("func " + name + "("):
			inside = true
			out.append(line)
			continue
		if inside:
			if line.begins_with("func ") or line.begins_with("@rpc") or line.begins_with("static func "):
				break
			out.append(line)
	return "\n".join(out)


## The nearest non-blank, non-comment line above `func <name>(`, or "".
static func line_before_func(text: String, name: String) -> String:
	var lines := text.split("\n")
	for i in lines.size():
		if lines[i].begins_with("func " + name + "("):
			var j := i - 1
			while j >= 0:
				var s := lines[j].strip_edges()
				if s != "" and not s.begins_with("#"):
					return s
				j -= 1
			return ""
	return ""


## Numeric value of `<prop> = <number>` in a node body, or -999.0 when absent.
static func anchor_value(body: String, prop: String) -> float:
	var rx := RegEx.new()
	rx.compile("(?m)^%s = (-?[0-9.]+)" % prop)
	var m := rx.search(body)
	return float(m.get_string(1)) if m else -999.0


## The id of the ext_resource whose path is res_path, or "".
static func ext_id_for(text: String, res_path: String) -> String:
	var rx := RegEx.new()
	rx.compile('\\[ext_resource[^\\]]*path="%s"[^\\]]*\\]' % res_path)
	var m := rx.search(text)
	if m == null:
		return ""
	var rid := RegEx.new()
	rid.compile('id="([^"]+)"')
	var mi := rid.search(m.get_string())
	return mi.get_string(1) if mi else ""


## collision_layer resolves to exactly 1. Godot omits properties at their default
## (layer default is 1), so an absent line also counts as 1.
static func layer_is_one(body: String) -> bool:
	var rx := RegEx.new()
	rx.compile("(?m)^collision_layer = (\\d+)")
	var m := rx.search(body)
	return m == null or int(m.get_string(1)) == 1


## collision_mask is explicitly 0 (the default is 1, so it must be present).
static func mask_is_zero(body: String) -> bool:
	var rx := RegEx.new()
	rx.compile("(?m)^collision_mask = (\\d+)")
	var m := rx.search(body)
	return m != null and int(m.get_string(1)) == 0


## Every .gd file under dir_path, recursively; skips dot-prefixed entries (.godot etc.).
static func gd_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".gd") and not f.begins_with("."):
			out.append(dir_path.path_join(f))
	for sub in d.get_directories():
		if not sub.begins_with("."):
			out.append_array(gd_files(dir_path.path_join(sub)))
	return out


## Non-empty, stripped lines of an INI-style `[section]` (project.godot), without the header.
static func ini_section_lines(text: String, section: String) -> Array:
	var out: Array = []
	var inside := false
	for raw in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with("["):
			inside = line == "[%s]" % section
			continue
		if inside and line != "":
			out.append(line)
	return out


## "key = value" lines of the first .tscn section whose header starts with header_prefix.
static func tscn_section_lines(text: String, header_prefix: String) -> PackedStringArray:
	var result := PackedStringArray()
	var inside := false
	for line in text.split("\n"):
		if line.begins_with("["):
			if inside:
				break
			inside = line.begins_with(header_prefix)
		elif inside:
			result.append(line)
	return result


## Value of `key = value` within section lines, or "".
static func section_value(lines: PackedStringArray, key: String) -> String:
	for line in lines:
		if line.begins_with(key + " = "):
			return line.substr(key.length() + 3).strip_edges()
	return ""
