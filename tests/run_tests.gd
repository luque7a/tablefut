extends SceneTree

const BaseTest: GDScript = preload("res://tests/base_test.gd")

const TESTS_DIR: String = "res://tests"
const TEST_FILE_PREFIX: String = "test_"
const TEST_FILE_SUFFIX: String = ".gd"
const TEST_METHOD_PREFIX: String = "test_"


func _initialize() -> void:
	var exit_code: int = _run_all_tests()
	quit(exit_code)


func _run_all_tests() -> int:
	var test_files: Array[String] = _discover_test_files()
	var total_suites: int = 0
	var total_tests: int = 0
	var passed_tests: int = 0
	var failed_tests: int = 0
	var total_assertions: int = 0
	var load_errors: int = 0

	print("=== Projeto Tabletop Soccer — Headless Test Runner ===")

	for file_name: String in test_files:
		var file_path: String = "%s/%s" % [TESTS_DIR, file_name]
		var loaded: Resource = ResourceLoader.load(file_path)
		if not (loaded is GDScript):
			printerr("[ERROR] Failed to load GDScript: %s" % file_path)
			load_errors += 1
			continue

		var script: GDScript = loaded as GDScript
		var instance: Variant = script.new()
		if not is_instance_of(instance, BaseTest):
			printerr("[ERROR] Test script does not extend BaseTest: %s" % file_path)
			load_errors += 1
			continue

		var suite: BaseTest = instance as BaseTest
		var methods: Array[String] = _collect_test_methods(suite)
		if methods.is_empty():
			continue

		total_suites += 1
		for method_name: String in methods:
			total_tests += 1
			var failures_before: int = suite.get_failure_count()
			suite.begin_test(method_name)
			suite.before_each()
			suite.call(method_name)
			suite.after_each()

			var all_failures: Array[String] = suite.get_failures()
			var failures_after: int = all_failures.size()
			if failures_after == failures_before:
				passed_tests += 1
				print("[PASS] %s::%s" % [file_name, method_name])
			else:
				failed_tests += 1
				printerr("[FAIL] %s::%s" % [file_name, method_name])
				for idx: int in range(failures_before, failures_after):
					printerr("       -> %s" % all_failures[idx])

		total_assertions += suite.get_assertions_passed()

	print("--------------------------------------------------------")
	print(
		"Suites: %d | Tests: %d | Passed: %d | Failed: %d | Assertions: %d | LoadErrors: %d" % [
			total_suites,
			total_tests,
			passed_tests,
			failed_tests,
			total_assertions,
			load_errors,
		]
	)

	if total_tests == 0 or failed_tests > 0 or load_errors > 0:
		print("RESULT: FAILED")
		return 1

	print("RESULT: PASSED")
	return 0


func _discover_test_files() -> Array[String]:
	var files: Array[String] = []
	var dir: DirAccess = DirAccess.open(TESTS_DIR)
	if dir == null:
		printerr("[ERROR] Could not open tests directory: %s" % TESTS_DIR)
		return files

	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir():
			if entry.begins_with(TEST_FILE_PREFIX) and entry.ends_with(TEST_FILE_SUFFIX):
				files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()

	files.sort()
	return files


func _collect_test_methods(suite: BaseTest) -> Array[String]:
	var methods: Array[String] = []
	var seen: Dictionary = {}
	var raw_methods: Array[Dictionary] = suite.get_method_list()
	for method_info: Dictionary in raw_methods:
		var method_name: String = str(method_info.get("name", ""))
		if not method_name.begins_with(TEST_METHOD_PREFIX):
			continue
		var args: Array = method_info.get("args", []) as Array
		if not args.is_empty():
			continue
		if not seen.has(method_name):
			seen[method_name] = true
			methods.append(method_name)

	methods.sort()
	return methods
