## Headless test entrypoint. Run from the project root with:
##   godot --headless --path . --script res://tests/test_runner.gd
## Discovers every res://tests/test_*.gd file (sorted), runs it as a TestCase,
## prints a per-file and total summary, and exits 0 (all green) or 1 (failures).
## A file that cannot load (parse error) or has no test_*() functions counts as a failure.
extends SceneTree

const TEST_DIR = "res://tests/"

func _init() -> void:
	var total_pass := 0
	var total_fail := 0
	var total_tests := 0
	var total_files := 0
	var all_failures: Array[String] = []

	var dir = DirAccess.open(TEST_DIR)
	if dir == null:
		push_error("TestRunner: Could not open " + TEST_DIR)
		quit(1)
		return

	# Exclude ourselves (re-loading test_runner.gd re-enters _init() recursively)
	# and the harness base class (not a real test file).
	var file_names: Array[String] = []
	for file_name in dir.get_files():
		if file_name.begins_with("test_") and file_name.ends_with(".gd") \
				and file_name != "test_runner.gd" and file_name != "test_harness.gd":
			file_names.append(file_name)
	file_names.sort()

	for file_name in file_names:
		total_files += 1
		var script = load(TEST_DIR + file_name)
		var instance = null
		if script != null and script.can_instantiate():
			instance = script.new()
		if instance == null or not instance.has_method("run"):
			total_fail += 1
			all_failures.append(file_name + ": could not load/instantiate (parse error?)")
			print("[%s] LOAD FAILED" % file_name)
			continue
		var result: Dictionary = instance.run()
		var test_count: int = result.get("test_count", 0)
		total_tests += test_count
		total_pass += result["pass_count"]
		total_fail += result["fail_count"]
		for failure in result["failures"]:
			all_failures.append(file_name + ": " + failure)
		if test_count == 0:
			total_fail += 1
			all_failures.append(file_name + ": no test_ functions found")
		print("[%s] %d tests, %d passed, %d failed" % [file_name, test_count, result["pass_count"], result["fail_count"]])

	print("\n=== TEST SUMMARY: %d passed, %d failed (%d tests in %d files) ===" % [total_pass, total_fail, total_tests, total_files])
	for failure in all_failures:
		print("FAIL -> " + failure)

	quit(1 if total_fail > 0 else 0)
