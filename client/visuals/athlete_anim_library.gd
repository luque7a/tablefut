class_name AthleteAnimLibrary
extends RefCounted

## Statically cached AnimationLibrary synchronized to CoreSim exact timings:
##  - Run (2.0 casas/s cycle) & Dribble (1.7 casas/s cycle)
##  - Receive control pause (0.20s)
##  - Wind-ups: pass_low (0.28s), shoot (0.35s), pass_high (0.50s)
##  - Slide tackle (4.0 casas/s) & GK lateral bridge dive (left/right)
##  - Goal celebration
## Driven deterministically via AnimationPlayer.seek() by AthleteMiniature.

const BASE_BODY_Y: float = 0.20

const P_BODY_POS: String = "BodyPivot:position"
const P_BODY_ROT: String = "BodyPivot:rotation"
const P_BODY_SCALE: String = "BodyPivot:scale"
const P_TORSO_ROT: String = "BodyPivot/TorsoPivot:rotation"
const P_HEAD_ROT: String = "BodyPivot/TorsoPivot/HeadPivot:rotation"
const P_LARM_ROT: String = "BodyPivot/TorsoPivot/LeftArmPivot:rotation"
const P_RARM_ROT: String = "BodyPivot/TorsoPivot/RightArmPivot:rotation"
const P_LLEG_ROT: String = "BodyPivot/LeftLegPivot:rotation"
const P_RLEG_ROT: String = "BodyPivot/RightLegPivot:rotation"

static var _cached_lib: AnimationLibrary = null


static func get_library() -> AnimationLibrary:
	if _cached_lib != null:
		return _cached_lib

	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation("idle", _build_idle())
	lib.add_animation("run", _build_run())
	lib.add_animation("dribble", _build_dribble())
	lib.add_animation("receive_pause_020s", _build_receive_pause())
	lib.add_animation("windup_pass_low", _build_windup(0.28, 0.85))
	lib.add_animation("windup_shoot", _build_windup(0.35, 1.05))
	lib.add_animation("windup_pass_high", _build_windup(0.50, 0.96))
	lib.add_animation("pass", _build_kick(0.32, 0.92, 0.28, false))
	lib.add_animation("shoot", _build_kick(0.42, 1.32, 0.48, true))
	lib.add_animation("slide_tackle", _build_slide_tackle())
	lib.add_animation("gk_dive_right", _build_gk_dive(1.0))
	lib.add_animation("gk_dive_left", _build_gk_dive(-1.0))
	lib.add_animation("goal_celebrate", _build_goal_celebrate())

	_cached_lib = lib
	return _cached_lib


static func _new_anim(length: float, loop_linear: bool = false) -> Animation:
	var anim: Animation = Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop_linear else Animation.LOOP_NONE
	return anim


static func _add_vec3_track(anim: Animation, path: String, keys: Array[Array]) -> void:
	var t_idx: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t_idx, NodePath(path))
	anim.value_track_set_update_mode(t_idx, Animation.UPDATE_CONTINUOUS)
	anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)
	for pair: Array in keys:
		anim.track_insert_key(t_idx, float(pair[0]), pair[1] as Vector3)


static func _build_idle() -> Animation:
	var a: Animation = _new_anim(1.6, true)
	_add_vec3_track(a, P_BODY_POS, [
		[0.0, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[0.8, Vector3(0.0, BASE_BODY_Y + 0.016, 0.0)],
		[1.6, Vector3(0.0, BASE_BODY_Y, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.0, Vector3.ONE],
		[0.8, Vector3(0.985, 1.02, 0.985)],
		[1.6, Vector3.ONE],
	])
	_add_vec3_track(a, P_BODY_ROT, [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_vec3_track(a, P_TORSO_ROT, [
		[0.0, Vector3.ZERO],
		[0.8, Vector3(0.0, 0.0, 0.025)],
		[1.6, Vector3.ZERO],
	])
	_add_vec3_track(a, P_HEAD_ROT, [
		[0.0, Vector3.ZERO],
		[0.8, Vector3(0.0, 0.0, -0.02)],
		[1.6, Vector3.ZERO],
	])
	_add_vec3_track(a, P_LARM_ROT, [[0.0, Vector3(0.10, 0.0, 0.14)], [1.6, Vector3(0.10, 0.0, 0.14)]])
	_add_vec3_track(a, P_RARM_ROT, [[0.0, Vector3(-0.10, 0.0, -0.14)], [1.6, Vector3(-0.10, 0.0, -0.14)]])
	_add_vec3_track(a, P_LLEG_ROT, [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_vec3_track(a, P_RLEG_ROT, [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	return a


static func _build_run() -> Animation:
	# 0.50s crisp stride cycle matching 2.0 casas/s off-ball sprint
	var a: Animation = _new_anim(0.50, true)
	_add_vec3_track(a, P_BODY_POS, [
		[0.00, Vector3(0.0, BASE_BODY_Y + 0.050, 0.0)],
		[0.125, Vector3(0.0, BASE_BODY_Y + 0.005, 0.0)],
		[0.25, Vector3(0.0, BASE_BODY_Y + 0.050, 0.0)],
		[0.375, Vector3(0.0, BASE_BODY_Y + 0.005, 0.0)],
		[0.50, Vector3(0.0, BASE_BODY_Y + 0.050, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.00, Vector3(0.96, 1.05, 0.96)],
		[0.125, Vector3(1.04, 0.95, 1.04)],
		[0.25, Vector3(0.96, 1.05, 0.96)],
		[0.375, Vector3(1.04, 0.95, 1.04)],
		[0.50, Vector3(0.96, 1.05, 0.96)],
	])
	_add_vec3_track(a, P_BODY_ROT, [[0.0, Vector3.ZERO], [0.50, Vector3.ZERO]])
	_add_vec3_track(a, P_TORSO_ROT, [[0.0, Vector3(0.0, 0.0, -0.18)], [0.50, Vector3(0.0, 0.0, -0.18)]])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3(0.0, 0.0, 0.10)], [0.25, Vector3(0.0, 0.0, 0.06)], [0.50, Vector3(0.0, 0.0, 0.10)]])
	_add_vec3_track(a, P_LLEG_ROT, [
		[0.00, Vector3(0.0, 0.0, 0.78)],
		[0.25, Vector3(0.0, 0.0, -0.78)],
		[0.50, Vector3(0.0, 0.0, 0.78)],
	])
	_add_vec3_track(a, P_RLEG_ROT, [
		[0.00, Vector3(0.0, 0.0, -0.78)],
		[0.25, Vector3(0.0, 0.0, 0.78)],
		[0.50, Vector3(0.0, 0.0, -0.78)],
	])
	_add_vec3_track(a, P_LARM_ROT, [
		[0.00, Vector3(0.18, 0.0, -0.68)],
		[0.25, Vector3(0.18, 0.0, 0.68)],
		[0.50, Vector3(0.18, 0.0, -0.68)],
	])
	_add_vec3_track(a, P_RARM_ROT, [
		[0.00, Vector3(-0.18, 0.0, 0.68)],
		[0.25, Vector3(-0.18, 0.0, -0.68)],
		[0.50, Vector3(-0.18, 0.0, 0.68)],
	])
	return a


static func _build_dribble() -> Animation:
	# 0.42s compact cadence matching 1.7 casas/s dribble with low center of gravity
	var a: Animation = _new_anim(0.42, true)
	_add_vec3_track(a, P_BODY_POS, [
		[0.00, Vector3(0.0, BASE_BODY_Y - 0.025, 0.0)],
		[0.105, Vector3(0.0, BASE_BODY_Y - 0.048, 0.0)],
		[0.21, Vector3(0.0, BASE_BODY_Y - 0.025, 0.0)],
		[0.315, Vector3(0.0, BASE_BODY_Y - 0.048, 0.0)],
		[0.42, Vector3(0.0, BASE_BODY_Y - 0.025, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.00, Vector3(1.02, 0.97, 1.02)],
		[0.105, Vector3(1.05, 0.94, 1.05)],
		[0.21, Vector3(1.02, 0.97, 1.02)],
		[0.315, Vector3(1.05, 0.94, 1.05)],
		[0.42, Vector3(1.02, 0.97, 1.02)],
	])
	_add_vec3_track(a, P_BODY_ROT, [[0.0, Vector3.ZERO], [0.42, Vector3.ZERO]])
	_add_vec3_track(a, P_TORSO_ROT, [
		[0.00, Vector3(0.0, 0.12, -0.26)],
		[0.21, Vector3(0.0, -0.12, -0.26)],
		[0.42, Vector3(0.0, 0.12, -0.26)],
	])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3(0.0, 0.0, 0.16)], [0.42, Vector3(0.0, 0.0, 0.16)]])
	_add_vec3_track(a, P_LLEG_ROT, [
		[0.00, Vector3(0.0, 0.0, 0.56)],
		[0.21, Vector3(0.0, 0.0, -0.56)],
		[0.42, Vector3(0.0, 0.0, 0.56)],
	])
	_add_vec3_track(a, P_RLEG_ROT, [
		[0.00, Vector3(0.0, 0.0, -0.56)],
		[0.21, Vector3(0.0, 0.0, 0.56)],
		[0.42, Vector3(0.0, 0.0, -0.56)],
	])
	_add_vec3_track(a, P_LARM_ROT, [
		[0.00, Vector3(0.36, 0.0, -0.40)],
		[0.21, Vector3(0.36, 0.0, 0.40)],
		[0.42, Vector3(0.36, 0.0, -0.40)],
	])
	_add_vec3_track(a, P_RARM_ROT, [
		[0.00, Vector3(-0.36, 0.0, 0.40)],
		[0.21, Vector3(-0.36, 0.0, -0.40)],
		[0.42, Vector3(-0.36, 0.0, 0.40)],
	])
	return a


static func _build_receive_pause() -> Animation:
	# Exact 0.20s control trap pause with crisp cushion squash
	var a: Animation = _new_anim(0.20, false)
	_add_vec3_track(a, P_BODY_POS, [
		[0.00, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[0.08, Vector3(0.0, BASE_BODY_Y - 0.068, 0.0)],
		[0.20, Vector3(0.0, BASE_BODY_Y, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.00, Vector3.ONE],
		[0.08, Vector3(1.10, 0.88, 1.10)],
		[0.20, Vector3.ONE],
	])
	_add_vec3_track(a, P_BODY_ROT, [[0.0, Vector3.ZERO], [0.20, Vector3.ZERO]])
	_add_vec3_track(a, P_TORSO_ROT, [[0.0, Vector3.ZERO], [0.09, Vector3(0.0, 0.0, -0.20)], [0.20, Vector3.ZERO]])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3.ZERO], [0.09, Vector3(0.0, 0.0, 0.22)], [0.20, Vector3.ZERO]])
	_add_vec3_track(a, P_RLEG_ROT, [[0.0, Vector3.ZERO], [0.09, Vector3(0.0, 0.0, 0.58)], [0.20, Vector3.ZERO]])
	_add_vec3_track(a, P_LLEG_ROT, [[0.0, Vector3.ZERO], [0.09, Vector3(0.0, 0.0, -0.18)], [0.20, Vector3.ZERO]])
	_add_vec3_track(a, P_LARM_ROT, [[0.0, Vector3(0.10, 0.0, 0.14)], [0.09, Vector3(0.58, 0.0, 0.18)], [0.20, Vector3(0.10, 0.0, 0.14)]])
	_add_vec3_track(a, P_RARM_ROT, [[0.0, Vector3(-0.10, 0.0, -0.14)], [0.09, Vector3(-0.58, 0.0, -0.18)], [0.20, Vector3(-0.10, 0.0, -0.14)]])
	return a


static func _build_windup(duration: float, coil_scale: float) -> Animation:
	var a: Animation = _new_anim(duration, false)
	_add_vec3_track(a, P_BODY_POS, [
		[0.0, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[duration, Vector3(0.0, BASE_BODY_Y - 0.055 * coil_scale, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.0, Vector3.ONE],
		[duration, Vector3(1.06, 0.92, 1.06)],
	])
	_add_vec3_track(a, P_BODY_ROT, [[0.0, Vector3.ZERO], [duration, Vector3.ZERO]])
	_add_vec3_track(a, P_TORSO_ROT, [[0.0, Vector3.ZERO], [duration, Vector3(0.0, -0.34 * coil_scale, 0.22 * coil_scale)]])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3.ZERO], [duration, Vector3(0.0, 0.20 * coil_scale, -0.10)]])
	_add_vec3_track(a, P_RLEG_ROT, [[0.0, Vector3.ZERO], [duration, Vector3(0.0, 0.0, -0.96 * coil_scale)]])
	_add_vec3_track(a, P_LLEG_ROT, [[0.0, Vector3.ZERO], [duration, Vector3(0.0, 0.0, 0.26 * coil_scale)]])
	_add_vec3_track(a, P_LARM_ROT, [[0.0, Vector3.ZERO], [duration, Vector3(0.45 * coil_scale, 0.0, 0.36 * coil_scale)]])
	_add_vec3_track(a, P_RARM_ROT, [[0.0, Vector3.ZERO], [duration, Vector3(-0.36 * coil_scale, 0.0, -0.45 * coil_scale)]])
	return a


static func _build_kick(duration: float, leg_swing: float, twist: float, is_shot: bool) -> Animation:
	var a: Animation = _new_anim(duration, false)
	var mid_t: float = duration * 0.34
	var jump_h: float = 0.095 if is_shot else 0.032
	_add_vec3_track(a, P_BODY_POS, [
		[0.0, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[mid_t, Vector3(0.0, BASE_BODY_Y + jump_h, 0.0)],
		[duration, Vector3(0.0, BASE_BODY_Y, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.0, Vector3.ONE],
		[mid_t, Vector3(0.94, 1.09, 0.94) if is_shot else Vector3(0.97, 1.04, 0.97)],
		[duration, Vector3.ONE],
	])
	_add_vec3_track(a, P_BODY_ROT, [[0.0, Vector3.ZERO], [duration, Vector3.ZERO]])
	_add_vec3_track(a, P_TORSO_ROT, [
		[0.0, Vector3.ZERO],
		[mid_t, Vector3(0.0, twist, 0.24 if is_shot else -0.14)],
		[duration, Vector3.ZERO],
	])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3.ZERO], [mid_t, Vector3(0.0, -twist * 0.35, 0.0)], [duration, Vector3.ZERO]])
	_add_vec3_track(a, P_RLEG_ROT, [
		[0.0, Vector3(0.0, 0.0, -0.55)],
		[mid_t, Vector3(0.0, 0.0, leg_swing)],
		[duration, Vector3.ZERO],
	])
	_add_vec3_track(a, P_LLEG_ROT, [
		[0.0, Vector3.ZERO],
		[mid_t, Vector3(0.0, 0.0, -0.36 if is_shot else -0.22)],
		[duration, Vector3.ZERO],
	])
	_add_vec3_track(a, P_LARM_ROT, [[0.0, Vector3.ZERO], [mid_t, Vector3(0.62 if is_shot else 0.28, 0.0, 0.45 if is_shot else -0.30)], [duration, Vector3.ZERO]])
	_add_vec3_track(a, P_RARM_ROT, [[0.0, Vector3.ZERO], [mid_t, Vector3(-0.52 if is_shot else -0.22, 0.0, -0.58 if is_shot else 0.26)], [duration, Vector3.ZERO]])
	return a


static func _build_slide_tackle() -> Animation:
	# 0.60s dynamic low slide (4.0 casas/s)
	var a: Animation = _new_anim(0.60, false)
	_add_vec3_track(a, P_BODY_POS, [
		[0.00, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[0.18, Vector3(0.0, BASE_BODY_Y - 0.34, 0.0)],
		[0.45, Vector3(0.0, BASE_BODY_Y - 0.32, 0.0)],
		[0.60, Vector3(0.0, BASE_BODY_Y - 0.14, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.00, Vector3.ONE],
		[0.18, Vector3(1.06, 0.94, 1.06)],
		[0.60, Vector3.ONE],
	])
	_add_vec3_track(a, P_BODY_ROT, [
		[0.00, Vector3.ZERO],
		[0.20, Vector3(0.0, 0.0, 1.08)],
		[0.46, Vector3(0.0, 0.0, 1.02)],
		[0.60, Vector3(0.0, 0.0, 0.45)],
	])
	_add_vec3_track(a, P_TORSO_ROT, [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, -0.18)], [0.60, Vector3.ZERO]])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, -0.25)], [0.60, Vector3.ZERO]])
	_add_vec3_track(a, P_RLEG_ROT, [[0.0, Vector3.ZERO], [0.20, Vector3(0.0, 0.0, 0.42)], [0.60, Vector3(0.0, 0.0, 0.16)]])
	_add_vec3_track(a, P_LLEG_ROT, [[0.0, Vector3.ZERO], [0.20, Vector3(0.0, 0.0, -0.72)], [0.60, Vector3(0.0, 0.0, -0.25)]])
	_add_vec3_track(a, P_LARM_ROT, [[0.0, Vector3.ZERO], [0.20, Vector3(0.45, 0.0, -0.55)], [0.60, Vector3.ZERO]])
	_add_vec3_track(a, P_RARM_ROT, [[0.0, Vector3.ZERO], [0.20, Vector3(-0.45, 0.0, -0.45)], [0.60, Vector3.ZERO]])
	return a


static func _build_gk_dive(side_sign: float) -> Animation:
	# 0.55s full lateral bridge dive with outstretched mitten gloves
	var a: Animation = _new_anim(0.55, false)
	_add_vec3_track(a, P_BODY_POS, [
		[0.00, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[0.24, Vector3(0.0, BASE_BODY_Y + 0.19, 0.0)],
		[0.55, Vector3(0.0, BASE_BODY_Y, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.00, Vector3.ONE],
		[0.24, Vector3(0.95, 1.10, 0.95)],
		[0.55, Vector3.ONE],
	])
	_add_vec3_track(a, P_BODY_ROT, [
		[0.00, Vector3.ZERO],
		[0.24, Vector3(1.32 * side_sign, 0.0, 0.0)],
		[0.55, Vector3.ZERO],
	])
	_add_vec3_track(a, P_TORSO_ROT, [[0.0, Vector3.ZERO], [0.55, Vector3.ZERO]])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3.ZERO], [0.24, Vector3(-0.18 * side_sign, 0.0, 0.0)], [0.55, Vector3.ZERO]])
	_add_vec3_track(a, P_LARM_ROT, [[0.0, Vector3.ZERO], [0.24, Vector3(0.25, 0.0, 1.48)], [0.55, Vector3.ZERO]])
	_add_vec3_track(a, P_RARM_ROT, [[0.0, Vector3.ZERO], [0.24, Vector3(-0.25, 0.0, 1.48)], [0.55, Vector3.ZERO]])
	_add_vec3_track(a, P_LLEG_ROT, [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, 0.0, -0.35)], [0.55, Vector3.ZERO]])
	_add_vec3_track(a, P_RLEG_ROT, [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, 0.0, -0.25)], [0.55, Vector3.ZERO]])
	return a


static func _build_goal_celebrate() -> Animation:
	var a: Animation = _new_anim(0.90, true)
	_add_vec3_track(a, P_BODY_POS, [
		[0.00, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[0.22, Vector3(0.0, BASE_BODY_Y + 0.19, 0.0)],
		[0.45, Vector3(0.0, BASE_BODY_Y, 0.0)],
		[0.67, Vector3(0.0, BASE_BODY_Y + 0.14, 0.0)],
		[0.90, Vector3(0.0, BASE_BODY_Y, 0.0)],
	])
	_add_vec3_track(a, P_BODY_SCALE, [
		[0.00, Vector3(1.06, 0.92, 1.06)],
		[0.22, Vector3(0.94, 1.08, 0.94)],
		[0.45, Vector3(1.06, 0.92, 1.06)],
		[0.67, Vector3(0.95, 1.06, 0.95)],
		[0.90, Vector3(1.06, 0.92, 1.06)],
	])
	_add_vec3_track(a, P_BODY_ROT, [[0.0, Vector3.ZERO], [0.90, Vector3.ZERO]])
	_add_vec3_track(a, P_TORSO_ROT, [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, 0.08)], [0.67, Vector3(0.0, 0.0, -0.06)], [0.90, Vector3.ZERO]])
	_add_vec3_track(a, P_HEAD_ROT, [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, 0.12)], [0.90, Vector3.ZERO]])
	_add_vec3_track(a, P_LARM_ROT, [[0.0, Vector3(-2.35, 0.0, 0.35)], [0.45, Vector3(-2.65, 0.0, 0.25)], [0.90, Vector3(-2.35, 0.0, 0.35)]])
	_add_vec3_track(a, P_RARM_ROT, [[0.0, Vector3(2.35, 0.0, 0.35)], [0.45, Vector3(2.65, 0.0, 0.25)], [0.90, Vector3(2.35, 0.0, 0.35)]])
	_add_vec3_track(a, P_LLEG_ROT, [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, -0.25)], [0.90, Vector3.ZERO]])
	_add_vec3_track(a, P_RLEG_ROT, [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, 0.25)], [0.90, Vector3.ZERO]])
	return a
