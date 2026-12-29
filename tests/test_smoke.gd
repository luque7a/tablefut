extends "res://tests/base_test.gd"

const BaseTest: GDScript = preload("res://tests/base_test.gd")


func test_assert_true_passes() -> void:
	assert_true(true, "literal true should pass")
	assert_true(2 + 2 == 4, "arithmetic equality should pass")


func test_assert_eq_passes() -> void:
	assert_eq(42, 42, "int equality")
	assert_eq("tabletop", "tabletop", "String equality")
	assert_eq(Vector2(11.0, 6.0), Vector2(11.0, 6.0), "Vector2 equality")
	var actual_arr: Array[int] = [1, 2, 3]
	var expected_arr: Array[int] = [1, 2, 3]
	assert_eq(actual_arr, expected_arr, "Array equality")


func test_assert_approx_uses_epsilon() -> void:
	assert_eq(EPSILON, 1e-4, "EPSILON constant must be 1e-4")
	assert_approx(0.1 + 0.2, 0.3, "floating point addition within EPSILON")
	assert_approx(1.0 + 0.5e-4, 1.0, "positive deviation within EPSILON")
	assert_approx(1.0 - 0.5e-4, 1.0, "negative deviation within EPSILON")


func test_assertions_detect_failures() -> void:
	var probe: BaseTest = BaseTest.new()
	probe.begin_test("probe")

	var res_true: bool = probe.assert_true(false, "expected false failure")
	var res_eq_val: bool = probe.assert_eq(1, 2, "expected value mismatch")
	var res_eq_type: bool = probe.assert_eq(1, 1.0, "expected type mismatch")
	var res_approx_out: bool = probe.assert_approx(1.0, 1.0 + 2.0e-4, "expected approx out of epsilon")
	var res_approx_nan: bool = probe.assert_approx(NAN, 1.0, "expected NaN failure")

	assert_true(not res_true, "assert_true(false) must return false")
	assert_true(not res_eq_val, "assert_eq value mismatch must return false")
	assert_true(not res_eq_type, "assert_eq type mismatch must return false")
	assert_true(not res_approx_out, "assert_approx outside epsilon must return false")
	assert_true(not res_approx_nan, "assert_approx with NaN must return false")
	assert_eq(probe.get_failure_count(), 5, "probe must record exactly 5 failures")
	assert_true(probe.has_failures(), "probe must report failures")


func test_project_config_gl_compatibility() -> void:
	var app_name: String = str(ProjectSettings.get_setting("application/config/name", ""))
	var renderer: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	var renderer_mobile: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""))

	assert_eq(app_name, "Projeto Tabletop Soccer", "application/config/name")
	assert_eq(renderer, "gl_compatibility", "rendering_method must be gl_compatibility")
	assert_eq(renderer_mobile, "gl_compatibility", "rendering_method.mobile must be gl_compatibility")
