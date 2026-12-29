class_name SkillHooks
extends RefCounted

## Clean extension hooks for Phase 3 skills inside CoreSim (GDD v1.7 Section 8.1).
## This base implementation provides neutral no-op behavior; none of the 21 skills
## are implemented in Phase 1.

const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")


class TurnStatModifiers:
	extends RefCounted

	var mov_bonus: float = 0.0
	var dri_bonus: int = 0
	var def_bonus: int = 0
	var fis_bonus: int = 0
	var fin_bonus: int = 0
	var fin_cap: int = 20
	var interception_radius_bonus: float = 0.0
	var gk_zone_width_mult: float = 1.0
	var gk_zone_width_cap: float = 2.8
	var ball_speed_mult: float = 1.0
	var windup_mult: float = 1.0
	var skip_control_pause: bool = false
	var dodge_slide_tackle: bool = false
	var protect_flanks_and_rear: bool = false
	var ignore_block_shadow: bool = false
	var allow_phase2_volley: bool = false
	var windup_override: float = -1.0
	var is_cavadinha: bool = false
	var pass_accuracy_bonus: float = 0.0
	var pass_extreme_accuracy_cap: float = 1.0
	var dispersion_radius_delta: int = 0


class TrajectorySpec:
	extends RefCounted

	var is_curved: bool = false
	var p0: Vector2 = Vector2.ZERO
	var control_point: Vector2 = Vector2.ZERO
	var p2: Vector2 = Vector2.ZERO
	var sagitta: float = 0.0

	func evaluate_bezier(t: float) -> Vector2:
		var u: float = clampf(t, 0.0, 1.0)
		var one_minus_u: float = 1.0 - u
		return (
			one_minus_u * one_minus_u * p0
			+ 2.0 * one_minus_u * u * control_point
			+ u * u * p2
		)

	func evaluate_tangent(t: float) -> Vector2:
		var u: float = clampf(t, 0.0, 1.0)
		var deriv: Vector2 = 2.0 * (1.0 - u) * (control_point - p0) + 2.0 * u * (p2 - control_point)
		if deriv.length_squared() <= 1e-12:
			return Vector2.ZERO
		return deriv.normalized()

	func estimate_arc_length(steps: int = 16) -> float:
		var n: int = maxi(1, steps)
		var total: float = 0.0
		var prev: Vector2 = p0
		for i: int in range(1, n + 1):
			var cur: Vector2 = evaluate_bezier(float(i) / float(n))
			total += prev.distance_to(cur)
			prev = cur
		return total


class ReactiveTriggerResult:
	extends RefCounted

	var player_id: int = -1
	var trigger_type: String = ""
	var target_point: Vector2 = Vector2.ZERO
	var speed_override: float = 0.0
	var meta: Dictionary = {}


func get_turn_modifiers(
	_state: MatchStateScript,
	_player: PlayerStateScript,
	_p1_order: PhaseOrderScript,
	_p2_order: PhaseOrderScript
) -> TurnStatModifiers:
	return TurnStatModifiers.new()


func get_action_modifiers(
	_state: MatchStateScript,
	_player: PlayerStateScript,
	_order: PhaseOrderScript
) -> TurnStatModifiers:
	return TurnStatModifiers.new()


func validate_skill_order(
	_state: MatchStateScript,
	_player: PlayerStateScript,
	_phase_idx: int,
	_order: PhaseOrderScript
) -> Dictionary:
	return {"ok": true, "error_code": "", "error": ""}


func modify_ball_trajectory(
	_state: MatchStateScript,
	_passer: PlayerStateScript,
	_order: PhaseOrderScript,
	origin: Vector2,
	target: Vector2
) -> TrajectorySpec:
	var spec: TrajectorySpec = TrajectorySpec.new()
	spec.is_curved = false
	spec.p0 = origin
	spec.control_point = origin.lerp(target, 0.5)
	spec.p2 = target
	spec.sagitta = 0.0
	return spec


func on_pass_launched_reactive(
	_state: MatchStateScript,
	_passer: PlayerStateScript,
	_origin: Vector2,
	_target: Vector2,
	_is_high_pass: bool,
	_tick: int,
	_time: float
) -> Array[ReactiveTriggerResult]:
	return []


func on_tick_pursuit_update(
	_state: MatchStateScript,
	_player: PlayerStateScript,
	_dt: float,
	_tick: int,
	_time: float
) -> void:
	pass


func should_release_rmb_immediately_on_ball_launch(
	_player: PlayerStateScript,
	_p1_order: PhaseOrderScript
) -> bool:
	return false
