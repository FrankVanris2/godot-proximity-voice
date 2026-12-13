## Minimal, dependency-free GDScript test harness.
## No external addon (GUT/GdUnit4) is installed in this project, so this
## fills that gap: extend TestCase per test file, name methods test_*(),
## and test_runner.gd will discover and run them headlessly.
## Prefer table-driven tests: loop over an array of cases inside one test_*()
## and put a case label in each assert message.
class_name TestCase
extends RefCounted

var _pass_count := 0
var _fail_count := 0
var _test_count := 0
var _current_test := ""
var _failures: Array[String] = []

func _record_failure(text: String) -> void:
	_fail_count += 1
	_failures.append(("[%s] " % _current_test if _current_test != "" else "") + text)

func assert_true(condition: bool, message: String = "") -> void:
	if condition:
		_pass_count += 1
	else:
		_record_failure("assert_true failed: " + message)

func assert_false(condition: bool, message: String = "") -> void:
	assert_true(not condition, message)

func assert_eq(actual, expected, message: String = "") -> void:
	if actual == expected:
		_pass_count += 1
	else:
		_record_failure("assert_eq failed: expected [%s], got [%s]. %s" % [expected, actual, message])

func assert_ne(actual, expected, message: String = "") -> void:
	if actual != expected:
		_pass_count += 1
	else:
		_record_failure("assert_ne failed: did not expect [%s]. %s" % [expected, message])

## Float comparison within eps. A null actual always fails.
func assert_near(actual, expected, eps: float = 0.0001, message: String = "") -> void:
	if actual != null and absf(float(actual) - float(expected)) <= eps:
		_pass_count += 1
	else:
		_record_failure("assert_near failed: expected [%s], got [%s] (eps %s). %s" % [expected, actual, eps, message])

## Records one unconditional failure.
func fail(message: String = "") -> void:
	_record_failure("fail: " + message)

## Runs every test_*() method declared on the subclass (sorted by name) and returns a summary.
func run() -> Dictionary:
	var names: Array[String] = []
	for method in get_method_list():
		var method_name: String = method["name"]
		if method_name.begins_with("test_") and not names.has(method_name):
			names.append(method_name)
	names.sort()
	for method_name in names:
		_current_test = method_name
		_test_count += 1
		call(method_name)
	_current_test = ""
	return {
		"pass_count": _pass_count,
		"fail_count": _fail_count,
		"failures": _failures,
		"test_count": _test_count,
	}
