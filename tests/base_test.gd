class_name TestSuite
extends RefCounted

const EPSILON: float = 1e-4

var _current_test: String = ""
var _assertions_passed: int = 0
var _failures: Array[String] = []


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func begin_test(test_name: String) -> void:
	_current_test = test_name


func reset_stats() -> void:
	_current_test = ""
	_assertions_passed = 0
	_failures.clear()


func get_assertions_passed() -> int:
	return _assertions_passed


func get_failure_count() -> int:
	return _failures.size()


func has_failures() -> bool:
	return not _failures.is_empty()


func get_failures() -> Array[String]:
	var copy: Array[String] = []
	copy.assign(_failures)
	return copy


func assert_true(condition: bool, message: String = "") -> bool:
	if condition:
		_assertions_passed += 1
		return true
	var detail: String = "Expected condition to be true, got false."
	_record_failure(detail, message)
	return false


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> bool:
	var actual_type: int = typeof(actual)
	var expected_type: int = typeof(expected)
	if actual_type == expected_type and actual == expected:
		_assertions_passed += 1
		return true
	var detail: String = "Expected %s (%s), got %s (%s)." % [
		var_to_str(expected),
		type_string(expected_type),
		var_to_str(actual),
		type_string(actual_type),
	]
	_record_failure(detail, message)
	return false


func assert_approx(actual: float, expected: float, message: String = "", eps: float = EPSILON) -> bool:
	if not is_nan(actual) and not is_nan(expected) and absf(actual - expected) <= eps:
		_assertions_passed += 1
		return true
	var diff_str: String = "NaN"
	if not is_nan(actual) and not is_nan(expected):
		diff_str = "%.6f" % absf(actual - expected)
	var detail: String = "Expected %.6f +/- %.6f, got %.6f (diff=%s)." % [
		expected,
		eps,
		actual,
		diff_str,
	]
	_record_failure(detail, message)
	return false


func _record_failure(detail: String, message: String) -> void:
	var prefix: String = ""
	if not _current_test.is_empty():
		prefix = "[%s] " % _current_test
	var suffix: String = ""
	if not message.is_empty():
		suffix = " | %s" % message
	_failures.append("%s%s%s" % [prefix, detail, suffix])
