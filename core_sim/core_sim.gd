class_name CoreSim
extends RefCounted

## Fixed-step 1/60s authoritative simulation core (without skills yet)
## for Projeto Tabletop Soccer (GDD v1.7 Sections 4, 5.1, 5.3, 5.4).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const SimGeometryScript: GDScript = preload("res://core_sim/sim_geometry.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const BallStateScript: GDScript = preload("res://core_sim/ball_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const SkillHooksScript: GDScript = preload("res://core_sim/skill_hooks.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")

const MAX_TURN_TICKS: int = 1800 # 30.0s safety cap

const ERR_NULL_STATE: String = "ERR_NULL_STATE"
const ERR_NULL_ORDERS: String = "ERR_NULL_ORDERS"
const ERR_INVALID_PLAYER: String = "ERR_INVALID_PLAYER"
const ERR_WRONG_TEAM: String = "ERR_WRONG_TEAM"
const ERR_TOO_MANY_PHASE1_SEGMENTS: String = "ERR_TOO_MANY_PHASE1_SEGMENTS"
const ERR_TOO_MANY_PHASE2_SEGMENTS: String = "ERR_TOO_MANY_PHASE2_SEGMENTS"
const ERR_TOO_MANY_SLIDE_TACKLE_SEGMENTS: String = "ERR_TOO_MANY_SLIDE_TACKLE_SEGMENTS"
const ERR_WAYPOINT_OUT_OF_BOUNDS: String = "ERR_WAYPOINT_OUT_OF_BOUNDS"
const ERR_MOV_BUDGET_EXCEEDED: String = "ERR_MOV_BUDGET_EXCEEDED"
const ERR_MOV_EXCEEDED_AFTER_SLIDE_TACKLE: String = "ERR_MOV_EXCEEDED_AFTER_SLIDE_TACKLE"
const ERR_SLIDE_TACKLE_COOLDOWN: String = "ERR_SLIDE_TACKLE_COOLDOWN"
const ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED: String = "ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED"
const ERR_VOLEIO_REQUIRED: String = "ERR_VOLEIO_REQUIRED"
const ERR_THROW_IN_NO_PHASE1_MOVE: String = "ERR_THROW_IN_NO_PHASE1_MOVE"
const ERR_EXCLUSION_ZONE_VIOLATION: String = "ERR_EXCLUSION_ZONE_VIOLATION"
const ERR_GOAL_KICK_AREA_INVASION: String = "ERR_GOAL_KICK_AREA_INVASION"
const ERR_SHOT_AIM_OUT_OF_GOAL: String = "ERR_SHOT_AIM_OUT_OF_GOAL"
const ERR_MAX_TWO_ACTIONS_PER_TURN: String = "ERR_MAX_TWO_ACTIONS_PER_TURN"
const ERR_PASS_RANGE_EXCEEDED: String = "ERR_PASS_RANGE_EXCEEDED"

enum _RunnerState {
	PHASE1_MOVE = 0,
	PHASE1_WINDUP = 1,
	PHASE1_DONE = 2,
	CONTROL_PAUSE = 3,
	PHASE2_MOVE = 4,
	PHASE2_WINDUP = 5,
	FINISHED = 6,
}


class OrderValidationResult:
	extends RefCounted

	var is_valid: bool = true
	var errors: Array[String] = []
	var error_codes: Array[String] = []

	func add_error(code: String, message: String) -> void:
		is_valid = false
		error_codes.append(code)
		errors.append("[%s] %s" % [code, message])

	func has_error_code(code: String) -> bool:
		return error_codes.has(code)


class SimEvent:
	extends RefCounted

	var tick: int = 0
	var time: float = 0.0
	var event_type: String = ""
	var actor_id: int = -1
	var target_id: int = -1
	var position: Vector2 = Vector2.ZERO
	var meta: Dictionary = {}


class TurnResult:
	extends RefCounted

	var valid: bool = true
	var validation_errors: Array[String] = []
	var validation_error_codes: Array[String] = []
	var ticks_simulated: int = 0
	var duration: float = 0.0
	var phase2_trigger_time: float = -1.0
	var ended_by_stoppage: bool = false
	var stoppage_event: int = SimGeometryScript.BorderEvent.NONE
	var stoppage_reason: String = ""
	var stoppage_point: Vector2 = Vector2.ZERO
	var next_set_piece: int = SimConstantsScript.SetPieceType.NONE
	var next_set_piece_team: int = -1
	var next_set_piece_spot: Vector2 = Vector2.ZERO
	var events: Array[SimEvent] = []

	func has_event(p_event_type: String) -> bool:
		for ev: SimEvent in events:
			if ev.event_type == p_event_type:
				return true
		return false

	func get_events_of_type(p_event_type: String) -> Array[SimEvent]:
		var list: Array[SimEvent] = []
		for ev: SimEvent in events:
			if ev.event_type == p_event_type:
				list.append(ev)
		return list

	func get_first_event(p_event_type: String) -> SimEvent:
		for ev: SimEvent in events:
			if ev.event_type == p_event_type:
				return ev
		return null


class _AthleteRuntime:
	extends RefCounted

	var player: PlayerStateScript = null
	var p1_order: PhaseOrderScript = null
	var p2_order: PhaseOrderScript = null
	var state: int = _RunnerState.PHASE1_MOVE
	var active_waypoints: Array[Vector2] = []
	var waypoint_index: int = 0
	var is_sliding: bool = false
	var slide_dir: Vector2 = Vector2.RIGHT
	var moved_this_tick: bool = false
	var sliding_this_tick: bool = false
	var windup_elapsed: float = 0.0
	var windup_duration: float = 0.0
	var pending_action_order: PhaseOrderScript = null
	var received_direct_pass: bool = false
	var received_deviated_pass: bool = false
	var control_pause_remaining: float = 0.0
	var arrival_time: float = 0.0
	var started_with_ball: bool = false
	var cannot_pickup_deflection: bool = false
	var beaten_defenders: Dictionary = {} # defender_id (int) -> bool
	var phase1_ball_action_pending: bool = false
	var phase2_start_time: float = -1.0
	var modifiers: SkillHooksScript.TurnStatModifiers = null
	var pending_action_mods: SkillHooksScript.TurnStatModifiers = null
	var active_dri_bonus: int = 0
	var active_dodge_slide: bool = false
	var dodged_sliders: Dictionary = {}
	var immediate_rmb_released: bool = false
	var active_shot_ignore_block: bool = false
	var active_fis_bonus: int = 0
	var active_protect_flanks_and_rear: bool = false
	var pivo_protected_ids: Dictionary = {}
	var dominio_armed: bool = false
	var dominio_triggered: bool = false
	var antecipacao_armed: bool = false
	var antecipacao_window_open: bool = false
	var antecipacao_phase: int = 0
	var antecipacao_seg_start: Vector2 = Vector2.ZERO
	var antecipacao_seg_end: Vector2 = Vector2.ZERO
	var antecipacao_triggered: bool = false
	var antecipacao_sprinting: bool = false
	var marcacao_armed: bool = false
	var marcacao_window_open: bool = false
	var marcacao_phase: int = 0
	var marcacao_target_id: int = -1
	var marcacao_triggered: bool = false
	var active_def_bonus: int = 0
	var active_interception_radius_bonus: float = 0.0
	var active_jogo_de_corpo: bool = false
	var jogo_de_corpo_resolved_ids: Dictionary = {}
	var espelhamento_active: bool = false
	var espelhamento_phase: int = 0
	var espelhamento_target_id: int = -1
	var espelhamento_dist_remaining: float = 0.0
	var espelhamento_target_had_ball: bool = false
	var espelhamento_stopping_at_pass_point: bool = false
	var espelhamento_stop_point: Vector2 = Vector2.ZERO
	var active_ponte: bool = false
	var active_saida_de_libero: bool = false
	var gk_received_clean_catch_or_backpass: bool = false
	var gk_diving: bool = false
	var gk_dive_delay_remaining: float = 0.0
	var gk_dive_dir: Vector2 = Vector2.ZERO
	var gk_dive_speed: float = 0.0
	var gk_dive_dist_remaining: float = 0.0
	var gk_dive_moved: float = 0.0
	var gk_dive_target: Vector2 = Vector2.ZERO
	var gk_dive_start_pos: Vector2 = Vector2.ZERO
	var gk_dive_started_in_ga: bool = false


static func _is_gk_outside_own_pa(p: PlayerStateScript) -> bool:
	if p == null or not p.is_goalkeeper():
		return false
	return not SkillEngineScript.is_point_in_own_penalty_area(p.team_id, p.position)


static func _get_effective_interception_radius(rt: _AthleteRuntime) -> float:
	if rt == null or rt.player == null:
		return SimConstantsScript.RECEPTION_RADIUS
	if rt.active_saida_de_libero and _is_gk_outside_own_pa(rt.player):
		return AttributeFormulasScript.interception_radius(_get_effective_def(rt)) + rt.active_interception_radius_bonus
	return rt.player.get_interception_radius() + rt.active_interception_radius_bonus


static func _get_effective_def(rt: _AthleteRuntime) -> int:
	if rt == null or rt.player == null:
		return 0
	var base_def: int = rt.player.get_effective_def() + rt.active_def_bonus
	if rt.active_saida_de_libero and _is_gk_outside_own_pa(rt.player):
		base_def += SkillEngineScript.SAIDA_LIBERO_DEF_GK_BONUS
	return base_def


class _LooseContest:
	extends RefCounted

	var active: bool = false
	var start_time: float = 0.0
	var position: Vector2 = Vector2.ZERO
	var from_phase1_ball_move: bool = false
	var is_rebound_or_block: bool = false
	var is_forward_pass_landing: bool = false
	var origin_team_id: int = -1
	var contenders: Array[Dictionary] = []


static func get_windup_duration(action_type: int) -> float:
	if action_type == SimConstantsScript.ActionType.PASS_LOW:
		return SimConstantsScript.WINDUP_SHORT_PASS
	if action_type == SimConstantsScript.ActionType.SHOOT:
		return SimConstantsScript.WINDUP_SHOT
	if action_type == SimConstantsScript.ActionType.PASS_HIGH:
		return SimConstantsScript.WINDUP_HIGH_PASS
	return 0.0


static func validate_turn_orders(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	hooks: SkillHooksScript = null
) -> OrderValidationResult:
	var result: OrderValidationResult = OrderValidationResult.new()
	if state == null:
		result.add_error(ERR_NULL_STATE, "MatchState cannot be null.")
		return result
	if orders == null:
		result.add_error(ERR_NULL_ORDERS, "TurnOrders cannot be null.")
		return result

	var eps: float = SimConstantsScript.EPSILON
	var active_hooks: SkillHooksScript = hooks if hooks != null else SkillEngineScript.new()
	var ordered_ids: Array[int] = orders.get_ordered_player_ids()

	for pid: int in ordered_ids:
		var p: PlayerStateScript = state.get_player(pid)
		if p == null:
			result.add_error(ERR_INVALID_PLAYER, "Unknown player_id %d in TurnOrders." % pid)
			continue
		if p.team_id != orders.team_id:
			result.add_error(ERR_WRONG_TEAM, "Player %d does not belong to team %d." % [pid, orders.team_id])
			continue

		var p1: PhaseOrderScript = orders.get_phase1(pid)
		var p2: PhaseOrderScript = orders.get_phase2(pid)
		var dist_1: float = 0.0
		var end_1: Vector2 = p.position

		if p1 != null:
			if p1.is_slide_tackle():
				if p1.waypoints.size() > 1:
					result.add_error(
						ERR_TOO_MANY_SLIDE_TACKLE_SEGMENTS,
						"Player %d Phase 1 slide tackle supports at most 1 waypoint." % pid
					)
				if not p.is_slide_tackle_available(state.turn_number):
					result.add_error(
						ERR_SLIDE_TACKLE_COOLDOWN,
						"Player %d slide tackle is on cooldown until turn %d." % [pid, p.slide_tackle_available_turn]
					)
			elif p1.waypoints.size() > 2:
				result.add_error(
					ERR_TOO_MANY_PHASE1_SEGMENTS,
					"Player %d Phase 1 (LMB) allows at most 2 segments, got %d." % [pid, p1.waypoints.size()]
				)

			for wp1: Vector2 in p1.waypoints:
				if not _is_waypoint_inside_grid(wp1):
					result.add_error(
						ERR_WAYPOINT_OUT_OF_BOUNDS,
						"Player %d Phase 1 waypoint %s is out of grid bounds." % [pid, str(wp1)]
					)

			dist_1 = p1.compute_movement_distance(p.position)
			end_1 = p1.get_end_position(p.position)

			if p1.is_slide_tackle() and dist_1 > p.get_slide_tackle_distance() + eps:
				result.add_error(
					ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED,
					"Player %d Phase 1 slide distance %.3f exceeds max %.3f." % [pid, dist_1, p.get_slide_tackle_distance()]
				)

		var dist_2: float = 0.0
		if p2 != null:
			if p2.waypoints.size() > 1:
				result.add_error(
					ERR_TOO_MANY_PHASE2_SEGMENTS,
					"Player %d Phase 2 (RMB) allows at most 1 segment, got %d." % [pid, p2.waypoints.size()]
				)

			for wp2: Vector2 in p2.waypoints:
				if not _is_waypoint_inside_grid(wp2):
					result.add_error(
						ERR_WAYPOINT_OUT_OF_BOUNDS,
						"Player %d Phase 2 waypoint %s is out of grid bounds." % [pid, str(wp2)]
					)

			dist_2 = p2.compute_movement_distance(end_1)

			if p1 != null and p1.is_slide_tackle() and (p2.has_movement() or p2.is_slide_tackle()):
				result.add_error(
					ERR_MOV_EXCEEDED_AFTER_SLIDE_TACKLE,
					"Player %d cannot move or slide in Phase 2 after a Phase 1 slide tackle." % pid
				)

			if p2.is_slide_tackle():
				if not p.is_slide_tackle_available(state.turn_number) or (p1 != null and p1.is_slide_tackle()):
					result.add_error(
						ERR_SLIDE_TACKLE_COOLDOWN,
						"Player %d Phase 2 slide tackle is unavailable/on cooldown." % pid
					)
				var remaining_mov: float = maxf(0.0, p.get_mov_budget() - dist_1)
				var max_p2_slide: float = minf(remaining_mov, p.get_slide_tackle_distance())
				if dist_2 > max_p2_slide + eps:
					result.add_error(
						ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED,
						"Player %d Phase 2 slide distance %.3f exceeds %.3f." % [pid, dist_2, max_p2_slide]
					)

		var total_mov: float = dist_1 + dist_2
		var mov_bonus: float = 0.0
		if active_hooks != null:
			var mods: SkillHooksScript.TurnStatModifiers = active_hooks.get_turn_modifiers(state, p, p1, p2)
			if mods != null:
				mov_bonus = mods.mov_bonus
		if total_mov > p.get_mov_budget() + mov_bonus + eps:
			result.add_error(
				ERR_MOV_BUDGET_EXCEEDED,
				"Player %d total MOV %.3f exceeds budget %.3f." % [pid, total_mov, p.get_mov_budget() + mov_bonus]
			)

		# Skill order constraints via SkillHooks / SkillEngine
		for phase_idx_val: int in [1, 2]:
			var po_sk: PhaseOrderScript = p1 if phase_idx_val == 1 else p2
			if po_sk == null or po_sk.skill_id.is_empty():
				continue
			var sk_val: Dictionary = active_hooks.validate_skill_order(state, p, phase_idx_val, po_sk)
			if not bool(sk_val.get("ok", true)):
				result.add_error(
					str(sk_val.get("error_code", "ERR_INVALID_SKILL_ORDER")),
					str(sk_val.get("error", "Invalid skill order."))
				)

		# 1 action per phase (max 2 per turn): Move OR Pass/Shoot in each phase, never Move + Pass/Shoot together
		if p1 != null and p1.has_movement() and p1.has_ball_action():
			result.add_error(
				ERR_MAX_TWO_ACTIONS_PER_TURN,
				"Player %d cannot move and pass/shoot in Phase 1 (1 action per phase, max 2 per turn)." % pid
			)
		if p2 != null and p2.has_movement() and p2.has_ball_action():
			result.add_error(
				ERR_MAX_TWO_ACTIONS_PER_TURN,
				"Player %d cannot move and pass/shoot in Phase 2 (1 action per phase, max 2 per turn)." % pid
			)

		# Pass distance limit (scaled by POT) and Shot aim validation (y in [3.5, 8.5] on opposing goal line)
		for po_idx: int in [1, 2]:
			var po: PhaseOrderScript = p1 if po_idx == 1 else p2
			if po == null:
				continue
			if po.action_type == SimConstantsScript.ActionType.PASS_LOW or po.action_type == SimConstantsScript.ActionType.PASS_HIGH:
				var pass_origin: Vector2 = end_1 if po_idx == 1 else po.get_end_position(end_1)
				var is_high_pass: bool = (po.action_type == SimConstantsScript.ActionType.PASS_HIGH)
				var max_pass_dist: float = AttributeFormulasScript.max_pass_distance(p.pot, is_high_pass)
				var pass_dist: float = pass_origin.distance_to(po.action_target)
				if pass_dist > max_pass_dist + eps:
					result.add_error(
						ERR_PASS_RANGE_EXCEEDED,
						"Player %d %s pass distance %.3f exceeds max %.3f (POT=%d)." % [
							pid,
							"high" if is_high_pass else "ground",
							pass_dist,
							max_pass_dist,
							p.pot,
						]
					)
			elif po.action_type == SimConstantsScript.ActionType.SHOOT:
				var exp_goal_x: float = SimConstantsScript.GOAL_RIGHT_X if p.team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_LEFT_X
				if (
					absf(po.action_target.x - exp_goal_x) > eps
					or po.action_target.y < SimConstantsScript.GOAL_MIN_Y - eps
					or po.action_target.y > SimConstantsScript.GOAL_MAX_Y + eps
				):
					result.add_error(
						ERR_SHOT_AIM_OUT_OF_GOAL,
						"Player %d shot aim %s is outside opposing goal [3.5, 8.5] at x=%.1f." % [pid, str(po.action_target), exp_goal_x]
					)

		# Set-piece constraints
		if state.current_set_piece == SimConstantsScript.SetPieceType.THROW_IN:
			if p.has_ball and p.team_id == state.set_piece_team and p1 != null and p1.has_movement():
				result.add_error(
					ERR_THROW_IN_NO_PHASE1_MOVE,
					"Throw-in taker %d cannot move/dribble in Phase 1." % pid
				)
			if p.team_id != state.set_piece_team and p1 != null:
				var cursor_ti: Vector2 = p.position
				for wp_ti: Vector2 in p1.waypoints:
					var ex_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
						cursor_ti, wp_ti, state.set_piece_spot, SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS
					)
					if ex_hit.hit:
						result.add_error(
							ERR_EXCLUSION_ZONE_VIOLATION,
							"Opponent %d enters <= 2.5 exclusion zone during Throw-in." % pid
						)
						break
					cursor_ti = wp_ti
		elif state.current_set_piece == SimConstantsScript.SetPieceType.CORNER:
			if p.team_id != state.set_piece_team and p1 != null:
				var cursor_c: Vector2 = p.position
				for wp_c: Vector2 in p1.waypoints:
					var ex_hit_c: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
						cursor_c, wp_c, state.set_piece_spot, SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS
					)
					if ex_hit_c.hit:
						result.add_error(
							ERR_EXCLUSION_ZONE_VIOLATION,
							"Opponent %d enters <= 2.5 exclusion zone during Corner." % pid
						)
						break
					cursor_c = wp_c
		elif state.current_set_piece == SimConstantsScript.SetPieceType.GOAL_KICK:
			if p.team_id != state.set_piece_team and p1 != null:
				var def_pa: Rect2 = (
					SimConstantsScript.PENALTY_AREA_LEFT
					if state.set_piece_team == SimConstantsScript.TeamSide.LEFT
					else SimConstantsScript.PENALTY_AREA_RIGHT
				)
				for wp_gk: Vector2 in p1.waypoints:
					if _is_point_in_rect(wp_gk, def_pa):
						result.add_error(
							ERR_GOAL_KICK_AREA_INVASION,
							"Opponent %d cannot enter Penalty Area during Goal Kick Phase 1." % pid
						)
						break

	return result


static func simulate_turn(
	state: MatchStateScript,
	left_orders: TurnOrdersScript,
	right_orders: TurnOrdersScript,
	apply_snap: bool = true,
	recorder: TurnRecorderScript = null,
	hooks: SkillHooksScript = null
) -> TurnResult:
	var result: TurnResult = TurnResult.new()
	if state == null:
		result.valid = false
		result.validation_error_codes.append(ERR_NULL_STATE)
		result.validation_errors.append("[%s] MatchState cannot be null." % ERR_NULL_STATE)
		return result

	var l_orders: TurnOrdersScript = left_orders
	if l_orders == null:
		l_orders = TurnOrdersScript.new()
		l_orders.team_id = SimConstantsScript.TeamSide.LEFT
		l_orders.turn_number = state.turn_number
	var r_orders: TurnOrdersScript = right_orders
	if r_orders == null:
		r_orders = TurnOrdersScript.new()
		r_orders.team_id = SimConstantsScript.TeamSide.RIGHT
		r_orders.turn_number = state.turn_number

	var val_left: OrderValidationResult = validate_turn_orders(state, l_orders, hooks)
	var val_right: OrderValidationResult = validate_turn_orders(state, r_orders, hooks)
	if not val_left.is_valid or not val_right.is_valid:
		result.valid = false
		result.validation_errors.append_array(val_left.errors)
		result.validation_errors.append_array(val_right.errors)
		result.validation_error_codes.append_array(val_left.error_codes)
		result.validation_error_codes.append_array(val_right.error_codes)
		return result

	var dt: float = SimConstantsScript.FIXED_DT
	var eps: float = SimConstantsScript.EPSILON
	MatchRulesScript.evaluate_turn_start_offside(state)
	var turn_rng: RandomNumberGenerator = MatchRulesScript.make_rng(state.turn_seed)
	var started_from_set_piece: bool = (state.current_set_piece != SimConstantsScript.SetPieceType.NONE)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	var active_hooks: SkillHooksScript = hooks if hooks != null else SkillEngineScript.new()

	if recorder != null:
		recorder.begin_turn(state)

	var runtimes: Array[_AthleteRuntime] = []
	var rt_by_id: Dictionary = {}
	var phase1_has_ball_action: bool = false

	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		p.prev_position = p.position
		p.velocity = Vector2.ZERO
		p.duels_won_this_turn = 0
		p.control_pause_remaining = 0.0

		var rt: _AthleteRuntime = _AthleteRuntime.new()
		rt.player = p
		rt.started_with_ball = p.has_ball
		var team_orders: TurnOrdersScript = l_orders if p.team_id == SimConstantsScript.TeamSide.LEFT else r_orders
		rt.p1_order = team_orders.get_phase1(p.player_id)
		rt.p2_order = team_orders.get_phase2(p.player_id)
		rt.modifiers = active_hooks.get_turn_modifiers(state, p, rt.p1_order, rt.p2_order)
		if rt.modifiers == null:
			rt.modifiers = SkillHooksScript.TurnStatModifiers.new()

		if rt.p1_order != null:
			rt.active_waypoints.assign(rt.p1_order.waypoints)
			if rt.p1_order.skill_id == "corte_seco" and p.is_skill_available("corte_seco", state.turn_number):
				rt.active_dri_bonus += 8
				rt.active_dodge_slide = true
				p.mark_skill_used("corte_seco", state.turn_number)
				_emit_event(result, 0, 0.0, "skill_activated", p.player_id, -1, p.position, {"skill_id": "corte_seco", "phase": 1})
			elif rt.p1_order.skill_id == "arrancada" and p.is_skill_available("arrancada", state.turn_number):
				p.mark_skill_used("arrancada", state.turn_number)
				_emit_event(result, 0, 0.0, "skill_activated", p.player_id, -1, p.position, {"skill_id": "arrancada", "phase": 1})
			elif rt.p1_order.skill_id == "parede_pivo" and p.is_skill_available("parede_pivo", state.turn_number):
				rt.active_fis_bonus += 6
				rt.active_protect_flanks_and_rear = true
				p.mark_skill_used("parede_pivo", state.turn_number)
				_emit_event(result, 0, 0.0, "skill_activated", p.player_id, -1, p.position, {"skill_id": "parede_pivo", "phase": 1})
			elif rt.p1_order.skill_id == "dominio_orientado" and p.is_skill_available("dominio_orientado", state.turn_number):
				rt.dominio_armed = true
			elif rt.p1_order.skill_id == "antecipacao" and p.is_skill_available("antecipacao", state.turn_number):
				var seg1: Dictionary = SkillEngineScript.get_antecipacao_segment(p, rt.p1_order)
				if bool(seg1["ok"]):
					rt.antecipacao_armed = true
					rt.antecipacao_window_open = true
					rt.antecipacao_phase = 1
					rt.antecipacao_seg_start = seg1["start"]
					rt.antecipacao_seg_end = seg1["end"]
			elif rt.p1_order.skill_id == "marcacao_cerrada" and not started_from_set_piece and p.is_skill_available("marcacao_cerrada", state.turn_number):
				var mark_tid1: int = rt.p1_order.target_player_id if rt.p1_order.target_player_id >= 0 else int(rt.p1_order.skill_params.get("target_player_id", -1))
				if mark_tid1 >= 0:
					rt.marcacao_armed = true
					rt.marcacao_window_open = true
					rt.marcacao_phase = 1
					rt.marcacao_target_id = mark_tid1
			elif rt.p1_order.skill_id == "bote_limpo" and p.is_skill_available("bote_limpo", state.turn_number):
				rt.active_def_bonus += SkillEngineScript.BOTE_LIMPO_DEF_BONUS
				rt.active_interception_radius_bonus += SkillEngineScript.BOTE_LIMPO_RADIUS_BONUS
				p.mark_skill_used("bote_limpo", state.turn_number)
				_emit_event(result, 0, 0.0, "skill_activated", p.player_id, -1, p.position, {"skill_id": "bote_limpo", "phase": 1})
			elif rt.p1_order.skill_id == "jogo_de_corpo" and p.is_skill_available("jogo_de_corpo", state.turn_number):
				rt.active_jogo_de_corpo = true
				p.mark_skill_used("jogo_de_corpo", state.turn_number)
				_emit_event(result, 0, 0.0, "skill_activated", p.player_id, -1, p.position, {"skill_id": "jogo_de_corpo", "phase": 1})
			elif rt.p1_order.skill_id == "espelhamento" and p.is_skill_available("espelhamento", state.turn_number):
				var esp_tid1: int = rt.p1_order.target_player_id if rt.p1_order.target_player_id >= 0 else int(rt.p1_order.skill_params.get("target_player_id", -1))
				var esp_tgt1: PlayerStateScript = state.get_player(esp_tid1)
				if esp_tgt1 != null and esp_tgt1.team_id != p.team_id and p.position.distance_to(esp_tgt1.position) <= SkillEngineScript.ESPELHAMENTO_MAX_INIT_DIST + eps:
					rt.espelhamento_active = true
					rt.espelhamento_phase = 1
					rt.espelhamento_target_id = esp_tid1
					rt.espelhamento_dist_remaining = float(p.get_mov_budget()) + rt.modifiers.mov_bonus
					rt.espelhamento_target_had_ball = esp_tgt1.has_ball
					p.mark_skill_used("espelhamento", state.turn_number)
					_emit_event(result, 0, 0.0, "skill_activated", p.player_id, esp_tid1, p.position, {"skill_id": "espelhamento", "phase": 1})
			elif rt.p1_order.skill_id == "ponte" and p.is_goalkeeper() and p.is_skill_available("ponte", state.turn_number):
				rt.active_ponte = true
				p.mark_skill_used("ponte", state.turn_number)
				_emit_event(result, 0, 0.0, "skill_activated", p.player_id, -1, p.position, {"skill_id": "ponte", "phase": 1})
			elif rt.p1_order.skill_id == "saida_de_libero" and p.is_goalkeeper() and p.is_skill_available("saida_de_libero", state.turn_number):
				rt.active_saida_de_libero = true
				p.mark_skill_used("saida_de_libero", state.turn_number)
				_emit_event(result, 0, 0.0, "skill_activated", p.player_id, -1, p.position, {"skill_id": "saida_de_libero", "phase": 1})
			if rt.p1_order.has_ball_action() and (p.has_ball or not state.ball.is_owned()):
				rt.phase1_ball_action_pending = true
				phase1_has_ball_action = true
			if rt.p1_order.is_slide_tackle() and rt.p1_order.has_movement():
				rt.is_sliding = true
				var slide_vec: Vector2 = rt.p1_order.waypoints[0] - p.position
				rt.slide_dir = slide_vec.normalized() if slide_vec.length_squared() > 1e-12 else p.facing
				p.mark_slide_tackle_used(state.turn_number)

		if rt.p2_order != null and rt.p2_order.skill_id == "dominio_orientado" and p.is_skill_available("dominio_orientado", state.turn_number):
			rt.dominio_armed = true

		if rt.espelhamento_active:
			rt.state = _RunnerState.PHASE1_MOVE
		elif rt.active_waypoints.is_empty():
			if rt.p1_order != null and rt.p1_order.has_ball_action() and p.has_ball:
				_start_windup_for_order(state, rt, rt.p1_order, true, 0, 0.0, 0.0, result, active_hooks)
			else:
				rt.state = _RunnerState.PHASE1_DONE
		else:
			rt.state = _RunnerState.PHASE1_MOVE

		runtimes.append(rt)
		rt_by_id[p.player_id] = rt

	var phase2_trigger_released: bool = not phase1_has_ball_action
	if phase2_trigger_released:
		result.phase2_trigger_time = 0.0

	var contest: _LooseContest = _LooseContest.new()

	for tick: int in range(MAX_TURN_TICKS):
		var tick_start: float = float(tick) * dt
		var tick_end: float = float(tick + 1) * dt

		# Save previous positions & update dynamic GK zone active flag + pursuit hooks
		state.ball.prev_position = state.ball.position
		for rt: _AthleteRuntime in runtimes:
			rt.player.prev_position = rt.player.position
			rt.moved_this_tick = false
			rt.sliding_this_tick = false
			if rt.player.is_goalkeeper():
				var own_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if rt.player.team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
				rt.player.is_gk_zone_active = (not rt.is_sliding) and _is_point_in_rect(rt.player.position, own_pa)
			active_hooks.on_tick_pursuit_update(state, rt.player, dt, tick, tick_start)

		# 1. Advance athlete movement & control pause
		for rt: _AthleteRuntime in runtimes:
			if rt.gk_diving:
				_advance_gk_dive(state, rt, dt)
				continue
			if rt.state == _RunnerState.CONTROL_PAUSE:
				rt.control_pause_remaining -= dt
				if rt.control_pause_remaining <= eps:
					rt.player.control_pause_remaining = 0.0
					_begin_phase2_after_pause(state, rt, started_from_set_piece, result, tick, tick_end, state.turn_number, active_hooks)
				else:
					rt.player.control_pause_remaining = rt.control_pause_remaining
				continue

			if rt.state == _RunnerState.PHASE1_MOVE or rt.state == _RunnerState.PHASE2_MOVE:
				if rt.espelhamento_active:
					continue
				var started_sliding: bool = rt.is_sliding
				rt.moved_this_tick = true
				rt.sliding_this_tick = started_sliding
				var move_res: Dictionary = _advance_athlete_movement(rt, dt, tick_start)
				var finished_move: bool = bool(move_res.get("finished", false))
				var time_used: float = float(move_res.get("time_used", dt))

				# Loose stationary ball pickup check during movement
				if not state.ball.is_owned() and not state.ball.in_flight and not rt.cannot_pickup_deflection:
					var pickup_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
						rt.player.prev_position,
						rt.player.position,
						state.ball.position,
						SimConstantsScript.RECEPTION_RADIUS
					)
					if pickup_hit.hit:
						var hit_t: float = tick_start + pickup_hit.t * dt
						_register_contest_arrival(contest, rt, hit_t, state.ball.position, false, result, tick)

				if finished_move:
					var was_sliding: bool = rt.is_sliding
					rt.is_sliding = false
					if rt.player.is_goalkeeper():
						var own_pa_done: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if rt.player.team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
						rt.player.is_gk_zone_active = _is_point_in_rect(rt.player.position, own_pa_done)
					rt.arrival_time = tick_start + time_used
					var rem_dt: float = maxf(0.0, dt - time_used)
					var was_p1_move: bool = (rt.state == _RunnerState.PHASE1_MOVE)
					var cur_order: PhaseOrderScript = rt.p1_order if was_p1_move else rt.p2_order
					if not was_sliding and cur_order != null and cur_order.has_ball_action() and rt.player.has_ball:
						_start_windup_for_order(state, rt, cur_order, was_p1_move, tick, tick_start + time_used, rem_dt, result, active_hooks)
					else:
						rt.state = _RunnerState.PHASE1_DONE if was_p1_move else _RunnerState.FINISHED

		# 1b. Advance dynamic Espelhamento pursuers after targets update velocity/position
		for rt: _AthleteRuntime in runtimes:
			if not rt.espelhamento_active:
				continue
			if rt.state != _RunnerState.PHASE1_MOVE and rt.state != _RunnerState.PHASE2_MOVE:
				continue
			var esp_res: Dictionary = _advance_espelhamento_pursuit(state, rt, rt_by_id, dt, phase2_trigger_released)
			rt.moved_this_tick = true
			var esp_finished: bool = bool(esp_res.get("finished", false))
			var esp_time_used: float = float(esp_res.get("time_used", dt))

			if not state.ball.is_owned() and not state.ball.in_flight and not rt.cannot_pickup_deflection:
				var esp_pickup: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
					rt.player.prev_position,
					rt.player.position,
					state.ball.position,
					SimConstantsScript.RECEPTION_RADIUS
				)
				if esp_pickup.hit:
					var esp_hit_t: float = tick_start + esp_pickup.t * dt
					_register_contest_arrival(contest, rt, esp_hit_t, state.ball.position, false, result, tick)

			if esp_finished:
				rt.espelhamento_active = false
				rt.arrival_time = tick_start + esp_time_used
				var esp_was_p1: bool = (rt.state == _RunnerState.PHASE1_MOVE)
				rt.state = _RunnerState.PHASE1_DONE if esp_was_p1 else _RunnerState.FINISHED

		# 1c. Resolve off-ball physical contacts (Jogo de Corpo)
		_resolve_jogo_de_corpo_contacts(state, runtimes, result, tick, tick_start, dt)

		# Keep owned ball synced to carrier before wind-up / duel checks
		if state.ball.is_owned():
			var owner_p: PlayerStateScript = state.get_player(state.ball.owner_id)
			if owner_p != null:
				state.ball.position = owner_p.position

		# 2. Wind-up progression & wind-up steals
		for rt: _AthleteRuntime in runtimes:
			if rt.state != _RunnerState.PHASE1_WINDUP and rt.state != _RunnerState.PHASE2_WINDUP:
				continue
			if not rt.player.has_ball:
				rt.state = _RunnerState.PHASE1_DONE if rt.state == _RunnerState.PHASE1_WINDUP else _RunnerState.FINISHED
				rt.phase1_ball_action_pending = false
				continue

			var wu_remaining: float = rt.windup_duration - rt.windup_elapsed
			var t_release_local: float = minf(dt, maxf(0.0, wu_remaining))
			var steal_check_frac: float = t_release_local / dt

			var best_stealer: _AthleteRuntime = null
			var best_steal_t_norm: float = 2.0
			var best_steal_point: Vector2 = Vector2.ZERO

			for opp: _AthleteRuntime in runtimes:
				if opp.player.team_id == rt.player.team_id:
					continue
				if not opp.moved_this_tick:
					continue
				if opp.player.prev_position.distance_squared_to(opp.player.position) <= 1e-12:
					continue
				var opp_end_at_rel: Vector2 = opp.player.prev_position.lerp(opp.player.position, steal_check_frac)
				var ball_end_at_rel: Vector2 = rt.player.prev_position.lerp(rt.player.position, steal_check_frac)
				var hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
					opp.player.prev_position,
					opp_end_at_rel,
					rt.player.prev_position,
					ball_end_at_rel,
					SimConstantsScript.WINDUP_STEAL_RADIUS
				)
				if hit.hit:
					if opp.sliding_this_tick and (rt.active_dodge_slide or (rt.modifiers != null and rt.modifiers.dodge_slide_tackle)):
						if not rt.dodged_sliders.has(opp.player.player_id):
							rt.dodged_sliders[opp.player.player_id] = true
							_emit_event(result, tick, tick_start + hit.t * steal_check_frac * dt, "slide_tackle_dodged", rt.player.player_id, opp.player.player_id, rt.player.position, {"during_windup": true})
						continue
					if rt.active_protect_flanks_and_rear:
						var ball_at_wu: Vector2 = rt.player.prev_position.lerp(rt.player.position, hit.t * steal_check_frac)
						var opp_at_wu: Vector2 = opp.player.prev_position.lerp(opp.player.position, hit.t * steal_check_frac)
						if not SimGeometryScript.is_in_front_cone(ball_at_wu, rt.player.facing, opp_at_wu, rt.player.team_id):
							if not rt.pivo_protected_ids.has(opp.player.player_id):
								rt.pivo_protected_ids[opp.player.player_id] = true
								_emit_event(result, tick, tick_start + hit.t * steal_check_frac * dt, "windup_protected_pivo", rt.player.player_id, opp.player.player_id, rt.player.position)
							continue
					var hit_norm: float = hit.t * steal_check_frac
					var better: bool = false
					if best_stealer == null:
						better = true
					elif hit_norm < best_steal_t_norm - eps:
						better = true
					elif absf(hit_norm - best_steal_t_norm) <= eps:
						if opp.player.fis > best_stealer.player.fis:
							better = true
						elif opp.player.fis == best_stealer.player.fis and opp.player.player_id < best_stealer.player.player_id:
							better = true
					if better:
						best_stealer = opp
						best_steal_t_norm = hit_norm
						best_steal_point = hit.point

			if best_stealer != null:
				var t_roubo: float = tick_start + best_steal_t_norm * dt
				rt.player.has_ball = false
				rt.phase1_ball_action_pending = false
				var was_p1_wu: bool = (rt.state == _RunnerState.PHASE1_WINDUP)
				rt.state = _RunnerState.PHASE1_DONE if was_p1_wu else _RunnerState.FINISHED

				if best_stealer.sliding_this_tick:
					best_stealer.cannot_pickup_deflection = true
					rt.cannot_pickup_deflection = true
					MatchRulesScript.reset_offside_for_team(state, rt.player.team_id)
					_launch_deflection(state, rt.player.position, best_stealer.slide_dir, best_stealer.player.player_id, best_stealer.player.team_id)
					_emit_event(result, tick, t_roubo, "windup_stolen_slide", best_stealer.player.player_id, rt.player.player_id, rt.player.position)
				else:
					best_stealer.beaten_defenders[rt.player.player_id] = true
					MatchRulesScript.reset_offside_for_team(state, rt.player.team_id)
					_transfer_possession(state, rt_by_id, best_stealer.player, rt.player)
					_emit_event(result, tick, t_roubo, "windup_stolen_run", best_stealer.player.player_id, rt.player.player_id, best_stealer.player.position)

				if was_p1_wu and phase1_has_ball_action and not phase2_trigger_released:
					phase2_trigger_released = true
					result.phase2_trigger_time = t_roubo
					_emit_event(result, tick, t_roubo, "phase2_trigger", best_stealer.player.player_id, -1, state.ball.position)
				continue

			# No steal: advance wind-up
			if wu_remaining <= dt + eps:
				var release_time: float = tick_start + wu_remaining
				var post_release_dt: float = maxf(0.0, dt - wu_remaining)
				var order: PhaseOrderScript = rt.pending_action_order
				var was_p1: bool = (rt.state == _RunnerState.PHASE1_WINDUP)
				rt.phase1_ball_action_pending = false
				rt.state = _RunnerState.PHASE1_DONE if was_p1 else _RunnerState.FINISHED
				_launch_ball_from_order(state, rt, order, runtimes, started_from_set_piece, result, tick, release_time, turn_rng, active_hooks)
				if was_p1 and active_hooks.should_release_rmb_immediately_on_ball_launch(rt.player, order):
					rt.immediate_rmb_released = true
					_emit_event(result, tick, release_time, "toca_e_passa_released", rt.player.player_id, -1, rt.player.position, {"skill_id": order.skill_id})
				if post_release_dt > 1e-6 and state.ball.in_flight:
					_step_ball_flight(state, runtimes, rt_by_id, contest, post_release_dt, release_time, tick_end, tick, result, phase1_has_ball_action)
					if result.ended_by_stoppage:
						_finalize_untriggered_reactive_skills(state, runtimes, result, tick, tick_end)
						result.ticks_simulated = tick + 1
						result.duration = tick_end
						if recorder != null:
							recorder.finish_turn(state, result)
						state.turn_number += 1
						return result
			else:
				rt.windup_elapsed += dt

		# 3. Advance ball in flight (for full tick if not already sub-tick stepped on launch)
		if state.ball.in_flight and state.ball.prev_position.distance_squared_to(state.ball.position) <= 1e-12:
			_step_ball_flight(state, runtimes, rt_by_id, contest, dt, tick_start, tick_end, tick, result, phase1_has_ball_action)
			if result.ended_by_stoppage:
				_finalize_untriggered_reactive_skills(state, runtimes, result, tick, tick_end)
				result.ticks_simulated = tick + 1
				result.duration = tick_end
				if recorder != null:
					recorder.finish_turn(state, result)
				state.turn_number += 1
				return result

		# 4. Carrier vs Defenders (Slide Tackles & 1v1 / Double-Team Duels)
		if state.ball.is_owned():
			var carrier_rt: _AthleteRuntime = rt_by_id.get(state.ball.owner_id, null) as _AthleteRuntime
			if carrier_rt != null and carrier_rt.state != _RunnerState.PHASE1_WINDUP and carrier_rt.state != _RunnerState.PHASE2_WINDUP:
				_resolve_carrier_interactions(state, carrier_rt, runtimes, rt_by_id, result, tick, tick_start, dt, phase1_has_ball_action)

		# 5. Resolve 0.20s FIS loose-ball contest window
		if contest.active:
			_try_resolve_loose_contest(state, contest, runtimes, rt_by_id, result, tick, tick_end, phase1_has_ball_action, active_hooks)
			if result.ended_by_stoppage:
				_finalize_untriggered_reactive_skills(state, runtimes, result, tick, tick_end)
				result.ticks_simulated = tick + 1
				result.duration = tick_end
				if recorder != null:
					recorder.finish_turn(state, result)
				state.turn_number += 1
				return result

		# 6. Check Pure RMB Trigger & Phase 1 -> Phase 2 transitions
		if phase1_has_ball_action and not phase2_trigger_released:
			if _should_release_phase2_trigger(runtimes, state, contest):
				phase2_trigger_released = true
				result.phase2_trigger_time = tick_end
				_emit_event(result, tick, tick_end, "phase2_trigger", -1, -1, state.ball.position)

		for rt: _AthleteRuntime in runtimes:
			if rt.state == _RunnerState.PHASE1_DONE and (phase2_trigger_released or rt.immediate_rmb_released):
				_transition_to_phase2(state, rt, started_from_set_piece, result, tick, tick_end, state.turn_number, active_hooks)

		if recorder != null:
			recorder.record_tick_if_due(tick + 1, state)

		# 7. Check if turn simulation is complete
		if _is_turn_complete(runtimes, state, contest):
			result.ticks_simulated = tick + 1
			result.duration = tick_end
			break

		result.ticks_simulated = tick + 1
		result.duration = tick_end

	_finalize_untriggered_reactive_skills(state, runtimes, result, maxi(0, result.ticks_simulated - 1), result.duration)

	if not result.ended_by_stoppage and apply_snap:
		_apply_end_of_turn_snap(state, runtimes, result)

	if recorder != null:
		recorder.finish_turn(state, result)

	state.turn_number += 1
	return result


# ------------------------------------------------------------------------------
# Private Simulation Helpers
# ------------------------------------------------------------------------------
static func _is_waypoint_inside_grid(wp: Vector2) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	return (
		wp.x >= float(SimConstantsScript.GRID_MIN_X) - eps
		and wp.x <= float(SimConstantsScript.GRID_MAX_X) + eps
		and wp.y >= float(SimConstantsScript.GRID_MIN_Y) - eps
		and wp.y <= float(SimConstantsScript.GRID_MAX_Y) + eps
	)


static func _emit_event(
	result: TurnResult,
	p_tick: int,
	p_time: float,
	p_type: String,
	p_actor_id: int = -1,
	p_target_id: int = -1,
	p_pos: Vector2 = Vector2.ZERO,
	p_meta: Dictionary = {}
) -> void:
	var ev: SimEvent = SimEvent.new()
	ev.tick = p_tick
	ev.time = p_time
	ev.event_type = p_type
	ev.actor_id = p_actor_id
	ev.target_id = p_target_id
	ev.position = p_pos
	ev.meta = p_meta
	result.events.append(ev)


static func _advance_athlete_movement(
	rt: _AthleteRuntime,
	dt: float,
	_tick_start: float
) -> Dictionary:
	var p: PlayerStateScript = rt.player
	var speed: float = SimConstantsScript.SPEED_RUN
	if rt.antecipacao_sprinting:
		speed = SkillEngineScript.ANTECIPACAO_SPEED
	elif rt.is_sliding:
		speed = SimConstantsScript.SPEED_SLIDE_TACKLE
	elif p.has_ball:
		speed = SimConstantsScript.SPEED_DRIBBLE

	var dist_budget: float = speed * dt
	var time_used: float = 0.0
	var eps: float = SimConstantsScript.EPSILON

	while rt.waypoint_index < rt.active_waypoints.size() and dist_budget > 1e-9:
		var target: Vector2 = rt.active_waypoints[rt.waypoint_index]
		var to_target: Vector2 = target - p.position
		var seg_len: float = to_target.length()
		if seg_len <= eps:
			p.position = target
			rt.waypoint_index += 1
			continue

		var dir: Vector2 = to_target / seg_len
		p.facing = dir
		if seg_len <= dist_budget + 1e-9:
			p.position = target
			var step_t: float = seg_len / speed
			time_used += step_t
			dist_budget -= seg_len
			rt.waypoint_index += 1
		else:
			p.position = p.position + dir * dist_budget
			p.velocity = dir * speed
			time_used += dt - time_used
			dist_budget = 0.0

	var finished: bool = (rt.waypoint_index >= rt.active_waypoints.size())
	if finished:
		p.velocity = Vector2.ZERO
	return {"finished": finished, "time_used": time_used}


static func _transfer_possession(
	state: MatchStateScript,
	_rt_by_id: Dictionary,
	new_owner: PlayerStateScript,
	old_owner: PlayerStateScript = null
) -> void:
	if old_owner != null:
		old_owner.has_ball = false
	for p: PlayerStateScript in state.players:
		if p != null and p.player_id != new_owner.player_id:
			p.has_ball = false
	new_owner.has_ball = true
	state.ball.set_owned_by(new_owner.player_id, new_owner.team_id, new_owner.position)


static func _launch_deflection(
	state: MatchStateScript,
	origin: Vector2,
	dir: Vector2,
	actor_id: int,
	team_id: int
) -> void:
	var n_dir: Vector2 = dir.normalized() if dir.length_squared() > 1e-12 else Vector2.RIGHT
	var dist: float = SimConstantsScript.SLIDE_TACKLE_DEFLECTION_DIST
	state.ball.owner_id = -1
	state.ball.last_touch_player_id = actor_id
	state.ball.last_touch_team_id = team_id
	state.ball.position = origin
	state.ball.prev_position = origin
	state.ball.origin_position = origin
	state.ball.target_position = origin + n_dir * dist
	state.ball.velocity = n_dir * SimConstantsScript.SPEED_BALL_DEFLECTION
	state.ball.is_airborne = false
	state.ball.is_loose = true
	state.ball.in_flight = true
	state.ball.intended_receiver_id = -1
	state.ball.flight_distance_remaining = dist
	state.ball.is_shot = false
	state.ball.is_deflection = true
	state.ball.is_curved = false
	state.ball.is_cavadinha = false
	state.ball.ignore_block_shadow = false
	state.ball.shot_chord_dir = Vector2.ZERO


static func _start_windup_for_order(
	state: MatchStateScript,
	rt: _AthleteRuntime,
	order: PhaseOrderScript,
	is_phase1: bool,
	tick: int,
	start_time: float,
	rem_dt: float,
	result: TurnResult,
	active_hooks: SkillHooksScript
) -> void:
	rt.state = _RunnerState.PHASE1_WINDUP if is_phase1 else _RunnerState.PHASE2_WINDUP
	rt.pending_action_order = order
	rt.windup_elapsed = rem_dt
	var act_mods: SkillHooksScript.TurnStatModifiers = (
		active_hooks.get_action_modifiers(state, rt.player, order)
		if active_hooks != null
		else SkillHooksScript.TurnStatModifiers.new()
	)
	if act_mods == null:
		act_mods = SkillHooksScript.TurnStatModifiers.new()
	if order.skill_id == "reposicao_relampago" and (not rt.player.is_goalkeeper() or not rt.gk_received_clean_catch_or_backpass):
		act_mods.windup_mult = 1.0
		act_mods.ball_speed_mult = 1.0
		act_mods.skip_control_pause = false
		_emit_event(result, tick, start_time, "reposicao_relampago_not_eligible", rt.player.player_id, -1, rt.player.position)
	elif order.skill_id == "lancamento_teleguiado" and (not rt.player.is_goalkeeper() or not SkillEngineScript.is_point_in_own_penalty_area(rt.player.team_id, rt.player.position)):
		act_mods.pass_accuracy_bonus = 0.0
		act_mods.pass_extreme_accuracy_cap = 1.0
		act_mods.dispersion_radius_delta = 0
		_emit_event(result, tick, start_time, "lancamento_teleguiado_outside_pa", rt.player.player_id, -1, rt.player.position)
	rt.pending_action_mods = act_mods

	if act_mods.windup_override >= 0.0:
		rt.windup_duration = act_mods.windup_override
	else:
		var base_w_mult: float = rt.modifiers.windup_mult if rt.modifiers != null else 1.0
		rt.windup_duration = get_windup_duration(order.action_type) * base_w_mult * act_mods.windup_mult

	var eligible_for_skill_cd: bool = true
	if order.skill_id == "reposicao_relampago" and (not rt.player.is_goalkeeper() or not rt.gk_received_clean_catch_or_backpass):
		eligible_for_skill_cd = false
	elif order.skill_id == "lancamento_teleguiado" and (not rt.player.is_goalkeeper() or not SkillEngineScript.is_point_in_own_penalty_area(rt.player.team_id, rt.player.position)):
		eligible_for_skill_cd = false

	if eligible_for_skill_cd and not order.skill_id.is_empty() and not SkillEngineScript.IMMEDIATE_SKILLS.has(order.skill_id):
		if rt.player.is_skill_available(order.skill_id, state.turn_number):
			rt.player.mark_skill_used(order.skill_id, state.turn_number)
			_emit_event(result, tick, start_time, "skill_triggered", rt.player.player_id, -1, rt.player.position, {"skill_id": order.skill_id, "phase": 1 if is_phase1 else 2})
	elif (
		not is_phase1
		and order.action_type == SimConstantsScript.ActionType.SHOOT
		and rt.received_direct_pass
		and not rt.received_deviated_pass
		and rt.player.is_skill_available("voleio", state.turn_number)
	):
		rt.player.mark_skill_used("voleio", state.turn_number)
		_emit_event(result, tick, start_time, "skill_triggered", rt.player.player_id, -1, rt.player.position, {"skill_id": "voleio", "phase": 2})

	if not is_phase1:
		rt.phase2_start_time = start_time
	_emit_event(result, tick, start_time, "windup_started", rt.player.player_id, -1, rt.player.position, {"action": order.action_type, "skill_id": order.skill_id})


static func _launch_ball_from_order(
	state: MatchStateScript,
	rt: _AthleteRuntime,
	order: PhaseOrderScript,
	runtimes: Array[_AthleteRuntime],
	started_from_set_piece: bool,
	result: TurnResult,
	tick: int,
	release_time: float,
	rng: RandomNumberGenerator,
	hooks: SkillHooksScript = null
) -> void:
	var p: PlayerStateScript = rt.player
	var intended_target: Vector2 = order.action_target
	if intended_target == Vector2.ZERO and order.target_player_id >= 0:
		var tp: PlayerStateScript = state.get_player(order.target_player_id)
		if tp != null:
			intended_target = tp.position

	var is_high: bool = (order.action_type == SimConstantsScript.ActionType.PASS_HIGH)
	var is_shot: bool = (order.action_type == SimConstantsScript.ActionType.SHOOT)
	var actual_target: Vector2 = intended_target
	var intended_rx_id: int = order.target_player_id

	state.ball.is_deviated_pass = false
	state.ball.is_forward_pass = false
	state.ball.is_gk_rebound = false
	state.ball.is_block_deflection = false
	state.ball.gk_already_tested = false
	state.ball.is_on_target_shot = true
	state.ball.original_shot_team_id = p.team_id if is_shot else -1
	state.ball.shot_fin_effective = 0
	state.ball.is_curved = false
	state.ball.is_cavadinha = false
	state.ball.ignore_block_shadow = false
	state.ball.shot_chord_dir = Vector2.ZERO

	var act_mods: SkillHooksScript.TurnStatModifiers = rt.pending_action_mods
	if act_mods == null:
		act_mods = hooks.get_action_modifiers(state, p, order) if hooks != null else SkillHooksScript.TurnStatModifiers.new()
	if act_mods == null:
		act_mods = SkillHooksScript.TurnStatModifiers.new()
	rt.pending_action_mods = null

	if is_shot:
		var shot_res: MatchRulesScript.ShotResolution = MatchRulesScript.resolve_shot_aim(
			p.fin, p.position, intended_target, rng, act_mods.fin_bonus, act_mods.fin_cap
		)
		actual_target = shot_res.actual_target
		state.ball.shot_fin_effective = shot_res.effective_fin
		state.ball.is_on_target_shot = shot_res.on_target
		if not shot_res.on_target:
			_emit_event(
				result,
				tick,
				release_time,
				"shot_off_target",
				p.player_id,
				-1,
				actual_target,
				{"accuracy": shot_res.accuracy, "intended": intended_target}
			)
	else:
		var under_tight_marking: bool = false
		if not started_from_set_piece:
			for opp_rt: _AthleteRuntime in runtimes:
				if not opp_rt.marcacao_armed or not opp_rt.marcacao_window_open:
					continue
				if opp_rt.player.team_id == p.team_id or opp_rt.marcacao_target_id != p.player_id:
					continue
				var mark_dist: float = opp_rt.player.position.distance_to(p.position)
				if mark_dist <= SkillEngineScript.MARCACAO_CERRADA_MAX_DISTANCE + SimConstantsScript.EPSILON:
					under_tight_marking = true
					if not opp_rt.marcacao_triggered:
						opp_rt.marcacao_triggered = true
						opp_rt.marcacao_window_open = false
						opp_rt.player.mark_skill_used("marcacao_cerrada", state.turn_number)
						_emit_event(
							result,
							tick,
							release_time,
							"skill_triggered",
							opp_rt.player.player_id,
							p.player_id,
							opp_rt.player.position,
							{"skill_id": "marcacao_cerrada", "distance": mark_dist}
						)
		var pass_res: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(
			p.pas,
			p.position,
			intended_target,
			is_high,
			rng,
			act_mods.pass_accuracy_bonus,
			act_mods.pass_extreme_accuracy_cap,
			act_mods.dispersion_radius_delta,
			under_tight_marking
		)
		actual_target = pass_res.target_pos
		state.ball.is_deviated_pass = pass_res.deviated
		state.ball.is_forward_pass = MatchRulesScript.is_forward_pass(p.team_id, p.position, actual_target)
		MatchRulesScript.reset_offside_for_team(state, 1 - p.team_id)
		if pass_res.deviated:
			intended_rx_id = -1
			_emit_event(
				result,
				tick,
				release_time,
				"pass_deviated",
				p.player_id,
				order.target_player_id,
				actual_target,
				{"ring": pass_res.ring_hit, "intended": intended_target}
			)

	var to_target: Vector2 = actual_target - p.position
	var dist: float = to_target.length()
	var dir: Vector2 = to_target / dist if dist > 1e-9 else p.facing
	p.facing = dir
	p.has_ball = false

	var speed: float = AttributeFormulasScript.ball_speed(p.pot)
	if is_high:
		speed = AttributeFormulasScript.high_pass_ball_speed(p.pot)
	if rt.modifiers != null:
		speed *= rt.modifiers.ball_speed_mult
	speed *= act_mods.ball_speed_mult

	var traj: SkillHooksScript.TrajectorySpec = null
	if hooks != null:
		traj = hooks.modify_ball_trajectory(state, p, order, p.position, actual_target)
		if not is_shot:
			var _reactives: Array[SkillHooksScript.ReactiveTriggerResult] = hooks.on_pass_launched_reactive(
				state, p, p.position, actual_target, is_high, tick, release_time
			)

	state.ball.owner_id = -1
	state.ball.last_touch_player_id = p.player_id
	state.ball.last_touch_team_id = p.team_id
	state.ball.position = p.position
	state.ball.prev_position = p.position
	state.ball.origin_position = p.position
	state.ball.target_position = actual_target
	state.ball.velocity = dir * speed
	state.ball.is_airborne = is_high
	state.ball.is_loose = false
	state.ball.in_flight = true
	state.ball.intended_receiver_id = intended_rx_id
	state.ball.flight_distance_remaining = dist + (2.0 if is_shot else 0.0)
	state.ball.is_shot = is_shot
	state.ball.is_deflection = false
	state.ball.shot_chord_dir = dir
	state.ball.is_cavadinha = is_shot and act_mods.is_cavadinha
	state.ball.ignore_block_shadow = is_shot and ((rt.modifiers != null and rt.modifiers.ignore_block_shadow) or act_mods.ignore_block_shadow)

	if traj != null and traj.is_curved:
		var arc_len: float = maxf(dist, traj.estimate_arc_length(16))
		state.ball.is_curved = true
		state.ball.bezier_p0 = traj.p0
		state.ball.bezier_p1 = traj.control_point
		state.ball.bezier_p2 = traj.p2
		state.ball.bezier_t = 0.0
		state.ball.bezier_arc_length = arc_len
		state.ball.bezier_speed = speed
		var start_tan: Vector2 = traj.evaluate_tangent(0.0)
		if start_tan.length_squared() > 1e-12:
			state.ball.velocity = start_tan * speed
		state.ball.flight_distance_remaining = arc_len + (2.0 if is_shot else 0.0)

	if not is_shot and not is_high:
		_evaluate_antecipacao_triggers(state, runtimes, p, speed, traj, result, tick, release_time)

	for opp_rt: _AthleteRuntime in runtimes:
		if opp_rt.espelhamento_active and opp_rt.espelhamento_target_id == p.player_id and not opp_rt.espelhamento_stopping_at_pass_point:
			opp_rt.espelhamento_stopping_at_pass_point = true
			opp_rt.espelhamento_stop_point = p.position
			_emit_event(
				result,
				tick,
				release_time,
				"espelhamento_target_passed",
				opp_rt.player.player_id,
				p.player_id,
				p.position,
				{"stop_point": p.position}
			)

	_emit_event(
		result,
		tick,
		release_time,
		"ball_launched",
		p.player_id,
		intended_rx_id,
		p.position,
		{"action": order.action_type, "speed": speed}
	)

	if is_shot:
		_trigger_gk_reactive_dive(state, rt, runtimes, intended_target, actual_target, result, tick, release_time)


static func _trigger_gk_reactive_dive(
	state: MatchStateScript,
	shooter_rt: _AthleteRuntime,
	runtimes: Array[_AthleteRuntime],
	intended_target: Vector2,
	actual_target: Vector2,
	result: TurnResult,
	tick: int,
	release_time: float
) -> void:
	var shooter: PlayerStateScript = shooter_rt.player
	var def_team: int = 1 - shooter.team_id
	var def_pa: Rect2 = SimConstantsScript.PENALTY_AREA_RIGHT if def_team == SimConstantsScript.TeamSide.RIGHT else SimConstantsScript.PENALTY_AREA_LEFT
	var def_ga: Rect2 = SimConstantsScript.GOAL_AREA_RIGHT if def_team == SimConstantsScript.TeamSide.RIGHT else SimConstantsScript.GOAL_AREA_LEFT

	var gk_rt: _AthleteRuntime = null
	for rt: _AthleteRuntime in runtimes:
		if rt.player != null and rt.player.team_id == def_team and rt.player.is_goalkeeper():
			gk_rt = rt
			break
	if gk_rt == null:
		return

	var gk: PlayerStateScript = gk_rt.player
	if not _is_point_in_rect(gk.position, def_pa):
		return
	if gk_rt.is_sliding:
		return

	var dive_aim: Vector2 = intended_target if state.ball.is_curved else actual_target
	var dive_target: Vector2 = AttributeFormulasScript.compute_gk_dive_target(
		gk.position,
		shooter.position,
		dive_aim,
		def_pa
	)
	var has_ponte: bool = gk_rt.active_ponte
	var max_dive_dist: float = AttributeFormulasScript.gk_dive_max_distance(gk.alc, has_ponte)
	var dive_speed: float = AttributeFormulasScript.gk_dive_speed(gk.alc, gk.mov, has_ponte)
	var react_t: float = AttributeFormulasScript.gk_dive_reaction_time(gk.alc)

	var to_target: Vector2 = dive_target - gk.position
	var raw_dist: float = to_target.length()
	var dive_dir: Vector2 = to_target / raw_dist if raw_dist > SimConstantsScript.EPSILON else Vector2.ZERO
	var clamped_dist: float = minf(raw_dist, max_dive_dist)

	gk_rt.gk_diving = true
	gk_rt.gk_dive_delay_remaining = react_t
	gk_rt.gk_dive_dir = dive_dir
	gk_rt.gk_dive_speed = dive_speed
	gk_rt.gk_dive_dist_remaining = clamped_dist
	gk_rt.gk_dive_moved = 0.0
	gk_rt.gk_dive_target = dive_target
	gk_rt.gk_dive_start_pos = gk.position
	gk_rt.gk_dive_started_in_ga = _is_point_in_rect(gk.position, def_ga)

	if gk_rt.state == _RunnerState.PHASE1_MOVE:
		gk_rt.active_waypoints.clear()
		gk_rt.waypoint_index = 0
		gk_rt.state = _RunnerState.PHASE1_DONE
	elif gk_rt.state == _RunnerState.PHASE2_MOVE:
		gk_rt.active_waypoints.clear()
		gk_rt.waypoint_index = 0
		gk_rt.state = _RunnerState.FINISHED

	_emit_event(
		result,
		tick,
		release_time,
		"gk_dive",
		gk.player_id,
		shooter.player_id,
		dive_target,
		{
			"origin": gk.position,
			"target": dive_target,
			"max_dist": max_dive_dist,
			"speed": dive_speed,
			"react_time": react_t,
		}
	)


static func _advance_gk_dive(
	state: MatchStateScript,
	rt: _AthleteRuntime,
	dt: float
) -> void:
	var gk: PlayerStateScript = rt.player
	var eps: float = SimConstantsScript.EPSILON
	if not state.ball.in_flight or not state.ball.is_shot:
		rt.gk_diving = false
		gk.velocity = Vector2.ZERO
		return

	var move_dt: float = dt
	if rt.gk_dive_delay_remaining > eps:
		if rt.gk_dive_delay_remaining >= dt - eps:
			rt.gk_dive_delay_remaining = maxf(0.0, rt.gk_dive_delay_remaining - dt)
			gk.velocity = Vector2.ZERO
			return
		move_dt = dt - rt.gk_dive_delay_remaining
		rt.gk_dive_delay_remaining = 0.0

	if rt.gk_dive_dist_remaining <= eps or rt.gk_dive_dir.length_squared() <= 1e-12:
		rt.gk_diving = false
		gk.velocity = Vector2.ZERO
		return

	var step: float = minf(rt.gk_dive_speed * move_dt, rt.gk_dive_dist_remaining)
	var def_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if gk.team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
	var next_pos: Vector2 = gk.position + rt.gk_dive_dir * step
	next_pos.x = clampf(next_pos.x, def_pa.position.x, def_pa.end.x)
	next_pos.y = clampf(next_pos.y, def_pa.position.y, def_pa.end.y)
	var actual_step: float = gk.position.distance_to(next_pos)
	if actual_step > eps:
		gk.facing = rt.gk_dive_dir
		gk.position = next_pos
		gk.velocity = rt.gk_dive_dir * rt.gk_dive_speed
		rt.gk_dive_moved += actual_step
		rt.gk_dive_dist_remaining = maxf(0.0, rt.gk_dive_dist_remaining - actual_step)
		rt.moved_this_tick = true
	else:
		gk.velocity = Vector2.ZERO
		rt.gk_dive_dist_remaining = 0.0

	if rt.gk_dive_dist_remaining <= eps:
		rt.gk_diving = false
		gk.velocity = Vector2.ZERO


static func _step_ball_flight(
	state: MatchStateScript,
	runtimes: Array[_AthleteRuntime],
	rt_by_id: Dictionary,
	contest: _LooseContest,
	step_dt: float,
	step_start_time: float,
	_tick_end_time: float,
	tick: int,
	result: TurnResult,
	phase1_has_ball_action: bool
) -> void:
	var ball: BallStateScript = state.ball
	if not ball.in_flight:
		return

	var eps: float = SimConstantsScript.EPSILON
	var speed: float = ball.bezier_speed if ball.is_curved else ball.velocity.length()
	if speed <= 1e-9 or ball.flight_distance_remaining <= eps:
		ball.set_loose_at(ball.position)
		_emit_event(result, tick, step_start_time, "ball_landed", -1, -1, ball.position)
		return

	var move_dist: float = minf(speed * step_dt, ball.flight_distance_remaining)
	var p0: Vector2 = ball.position
	var p1: Vector2 = p0
	var dir: Vector2 = ball.velocity / speed

	if ball.is_curved:
		var spec: SkillHooksScript.TrajectorySpec = SkillHooksScript.TrajectorySpec.new()
		spec.is_curved = true
		spec.p0 = ball.bezier_p0
		spec.control_point = ball.bezier_p1
		spec.p2 = ball.bezier_p2
		var arc_len: float = maxf(ball.bezier_arc_length, eps)
		var dt_param: float = move_dist / arc_len
		var next_t: float = ball.bezier_t + dt_param
		if next_t <= 1.0:
			p1 = spec.evaluate_bezier(next_t)
			ball.bezier_t = next_t
		elif ball.is_shot:
			var overshoot: float = (next_t - 1.0) * arc_len
			var end_tan: Vector2 = spec.evaluate_tangent(1.0)
			if end_tan.length_squared() <= 1e-12:
				end_tan = ball.shot_chord_dir
			p1 = spec.p2 + end_tan * overshoot
			ball.bezier_t = next_t
		else:
			p1 = spec.p2
			ball.bezier_t = 1.0
			ball.flight_distance_remaining = move_dist
		var seg_vec: Vector2 = p1 - p0
		if seg_vec.length_squared() > 1e-12:
			dir = seg_vec.normalized()
			ball.velocity = dir * speed
	else:
		p1 = p0 + dir * move_dist

	ball.prev_position = p0
	ball.position = p1
	ball.flight_distance_remaining -= move_dist

	# 1. Pitch border check
	var border_hit: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(p0, p1)
	if border_hit.hit:
		ball.position = border_hit.point
		ball.in_flight = false
		result.ended_by_stoppage = true
		result.stoppage_event = border_hit.event
		result.stoppage_point = border_hit.point
		_populate_border_stoppage(state, ball, border_hit, result)
		_emit_event(
			result,
			tick,
			step_start_time + border_hit.t * (move_dist / speed),
			"border_hit",
			ball.last_touch_player_id,
			-1,
			border_hit.point,
			{
				"border_event": border_hit.event,
				"reason": result.stoppage_reason,
				"next_set_piece": result.next_set_piece,
				"next_team": result.next_set_piece_team,
			}
		)
		return

	# 2. Check swept ball interactions along [p0 -> p1] (earliest t wins)
	var best_t: float = 2.0
	var best_kind: String = ""
	var best_rt: _AthleteRuntime = null
	var best_point: Vector2 = p1
	var best_normal: Vector2 = Vector2.ZERO
	var is_loose_moving: bool = (ball.is_deflection or ball.is_gk_rebound or ball.is_block_deflection)

	# 2a. GK Defense Zone (shots + involuntary deflections/back-passes toward own goal)
	#     and Defender Block Shadow (0.6 x 2.5 on shots, GK wins inside Goal Area)
	var gk_hit_t: float = 2.0
	var gk_hit_rt: _AthleteRuntime = null
	var gk_hit_pt: Vector2 = p1
	var gk_hit_norm: Vector2 = Vector2.ZERO
	var blk_hit_t: float = 2.0
	var blk_hit_rt: _AthleteRuntime = null
	var blk_hit_pt: Vector2 = p1

	if ball.is_shot or is_loose_moving or (not ball.is_airborne and ball.last_touch_team_id >= 0):
		var target_goal_side: int = SimConstantsScript.TeamSide.RIGHT if dir.x > eps else (SimConstantsScript.TeamSide.LEFT if dir.x < -eps else -1)
		if target_goal_side >= 0:
			var def_pa: Rect2 = SimConstantsScript.PENALTY_AREA_RIGHT if target_goal_side == SimConstantsScript.TeamSide.RIGHT else SimConstantsScript.PENALTY_AREA_LEFT
			var def_ga: Rect2 = SimConstantsScript.GOAL_AREA_RIGHT if target_goal_side == SimConstantsScript.TeamSide.RIGHT else SimConstantsScript.GOAL_AREA_LEFT
			var gk_player: PlayerStateScript = state.get_goalkeeper(target_goal_side)
			if gk_player != null and gk_player.is_gk_zone_active and not ball.gk_already_tested and ball.last_touch_player_id != gk_player.player_id:
				var should_gk_test: bool = false
				if ball.is_shot and ball.original_shot_team_id != target_goal_side:
					should_gk_test = true
				elif is_loose_moving:
					should_gk_test = true
				elif not ball.is_airborne and ball.last_touch_team_id == target_goal_side:
					# Dangerous back-pass heading into own goal opening [3.5, 8.5]
					var own_goal_x: float = SimConstantsScript.GOAL_RIGHT_X if target_goal_side == SimConstantsScript.TeamSide.RIGHT else SimConstantsScript.GOAL_LEFT_X
					var t_goal_ray: float = (own_goal_x - p0.x) / dir.x
					if t_goal_ray > 0.0:
						var y_proj: float = p0.y + dir.y * t_goal_ray
						if y_proj >= SimConstantsScript.GOAL_MIN_Y - eps and y_proj <= SimConstantsScript.GOAL_MAX_Y + eps:
							should_gk_test = true

				if should_gk_test:
					var gk_zone_rt: _AthleteRuntime = rt_by_id.get(gk_player.player_id, null) as _AthleteRuntime
					var gk_allowed: bool = true
					var gk_clip_rect: Rect2 = def_pa
					if ball.is_cavadinha:
						gk_allowed = _is_point_in_rect(gk_player.position, def_ga) and (gk_zone_rt == null or not gk_zone_rt.gk_diving or gk_zone_rt.gk_dive_started_in_ga)
						gk_clip_rect = def_ga
					if gk_allowed:
						var shot_d: float = ball.origin_position.distance_to(ball.target_position)
						var has_ponte: bool = (gk_zone_rt != null and gk_zone_rt.active_ponte)
						var dive_moved: float = gk_zone_rt.gk_dive_moved if gk_zone_rt != null else 0.0
						var zone_w: float = (
							AttributeFormulasScript.gk_diving_zone_width(gk_player.alc, shot_d, has_ponte, dive_moved)
							if ball.is_shot
							else AttributeFormulasScript.gk_effective_zone_width(gk_player.alc, shot_d, has_ponte)
						)
						var gk_orient_dir: Vector2 = ball.shot_chord_dir if (ball.is_curved and ball.shot_chord_dir.length_squared() > 1e-12) else dir
						var gk_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_gk_zone_intersect(
							p0, p1, gk_player.position, gk_orient_dir, zone_w, gk_clip_rect
						)
						if gk_hit.hit:
							gk_hit_t = gk_hit.t
							gk_hit_rt = gk_zone_rt
							gk_hit_pt = gk_hit.point
							gk_hit_norm = gk_hit.normal

			if ball.is_shot and not ball.ignore_block_shadow:
				for rt_blk: _AthleteRuntime in runtimes:
					var dp: PlayerStateScript = rt_blk.player
					if dp.team_id == ball.original_shot_team_id or dp.is_goalkeeper():
						continue
					var blk_hit: SimGeometryScript.HitResult = null
					if ball.is_curved:
						if dp.position.distance_to(ball.origin_position) <= SimConstantsScript.BLOCK_SHADOW_MAX_DIST + eps:
							blk_hit = SimGeometryScript.segment_circle_intersect(
								p0, p1, dp.position, 0.5 * SimConstantsScript.BLOCK_SHADOW_WIDTH
							)
						else:
							blk_hit = SimGeometryScript.HitResult.new()
					else:
						blk_hit = SimGeometryScript.ball_segment_vs_defender_block_shadow(
							p0, p1, dp.position, ball.origin_position, dir
						)
					if blk_hit.hit and blk_hit.t < blk_hit_t - eps:
						blk_hit_t = blk_hit.t
						blk_hit_rt = rt_blk
						blk_hit_pt = blk_hit.point

			# Resolve precedence: GK Zone prevails inside Goal Area if both block shadow and GK zone cover the shot
			if blk_hit_rt != null and _is_point_in_rect(blk_hit_pt, def_ga) and gk_player != null and gk_player.is_gk_zone_active and not ball.gk_already_tested:
				var full_shot_d: float = ball.origin_position.distance_to(ball.target_position)
				var full_gk_rt: _AthleteRuntime = rt_by_id.get(gk_player.player_id, null) as _AthleteRuntime
				var full_has_ponte: bool = (full_gk_rt != null and full_gk_rt.active_ponte)
				var full_dive_moved: float = full_gk_rt.gk_dive_moved if full_gk_rt != null else 0.0
				var full_zone_w: float = (
					AttributeFormulasScript.gk_diving_zone_width(gk_player.alc, full_shot_d, full_has_ponte, full_dive_moved)
					if ball.is_shot
					else AttributeFormulasScript.gk_effective_zone_width(gk_player.alc, full_shot_d, full_has_ponte)
				)
				var full_orient: Vector2 = ball.shot_chord_dir if (ball.is_curved and ball.shot_chord_dir.length_squared() > 1e-12) else dir
				var future_gk_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_gk_zone_intersect(
					p0, ball.target_position, gk_player.position, full_orient, full_zone_w, def_pa
				)
				if future_gk_hit.hit:
					blk_hit_rt = null

			if gk_hit_rt != null and blk_hit_rt != null:
				if _is_point_in_rect(blk_hit_pt, def_ga) or gk_hit_t <= blk_hit_t + eps:
					blk_hit_rt = null
				else:
					gk_hit_rt = null

			if gk_hit_rt != null and gk_hit_t < best_t - eps:
				best_t = gk_hit_t
				best_kind = "gk_save"
				best_rt = gk_hit_rt
				best_point = gk_hit_pt
				best_normal = gk_hit_norm
			elif blk_hit_rt != null and blk_hit_t < best_t - eps:
				best_t = blk_hit_t
				best_kind = "block_shadow"
				best_rt = blk_hit_rt
				best_point = blk_hit_pt

	for rt: _AthleteRuntime in runtimes:
		var p: PlayerStateScript = rt.player
		if rt.cannot_pickup_deflection and is_loose_moving:
			continue

		# GK intercepts opposing high passes within 1.5 radius inside Penalty Area
		if ball.is_airborne and p.is_goalkeeper() and p.team_id != ball.last_touch_team_id:
			var gk_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if p.team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
			if _is_point_in_rect(p.position, gk_pa):
				var hp_hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
					p0, p1, p.prev_position, p.position, SimConstantsScript.GK_HIGH_PASS_INTERCEPT_RADIUS
				)
				if hp_hit.hit and hp_hit.t < best_t - eps:
					best_t = hp_hit.t
					best_kind = "gk_high_pass"
					best_rt = rt
					best_point = hp_hit.point
				continue

		# Sliding opponent intercepts ground ball/pass
		if rt.sliding_this_tick and not ball.is_airborne and not ball.is_shot and p.team_id != ball.last_touch_team_id:
			var slide_hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
				p0, p1, p.prev_position, p.position, SimConstantsScript.SLIDE_TACKLE_CONTACT_RADIUS
			)
			if slide_hit.hit and slide_hit.t < best_t - eps:
				best_t = slide_hit.t
				best_kind = "slide"
				best_rt = rt
				best_point = slide_hit.point
			continue

		# Intended teammate receiver (reception <= 0.35); deviated passes fly to dispersion landing cell
		var is_ally: bool = (p.team_id == ball.last_touch_team_id)
		if is_ally and not is_loose_moving and not ball.is_shot and p.player_id != ball.last_touch_player_id:
			if not ball.is_deviated_pass and (p.player_id == ball.intended_receiver_id or ball.intended_receiver_id < 0):
				if not ball.is_airborne or ball.flight_distance_remaining <= SimConstantsScript.RECEPTION_RADIUS + eps:
					var rec_hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
						p0, p1, p.prev_position, p.position, SimConstantsScript.RECEPTION_RADIUS
					)
					if rec_hit.hit and rec_hit.t < best_t - eps:
						best_t = rec_hit.t
						best_kind = "receive"
						best_rt = rt
						best_point = rec_hit.point
			continue # Ally interception zones ALWAYS ignore friendly passes/shots!

		# Opposing interception zone (ground passes)
		if not is_ally and not ball.is_airborne and not is_loose_moving and not ball.is_shot:
			if p0.distance_to(p.position) > SimConstantsScript.RECEPTION_RADIUS and (p1 - p0).dot(p.position - p0) <= 0.0:
				continue
			var int_hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
				p0, p1, p.prev_position, p.position, _get_effective_interception_radius(rt)
			)
			if int_hit.hit and int_hit.t < best_t - eps:
				best_t = int_hit.t
				best_kind = "intercept"
				best_rt = rt
				best_point = int_hit.point

		# Cavadinha: outfield defenders positioned inside defending Goal Area intercept using their Interception Zone
		if ball.is_shot and ball.is_cavadinha and not p.is_goalkeeper() and p.team_id != ball.original_shot_team_id:
			var cav_def_ga: Rect2 = SimConstantsScript.GOAL_AREA_RIGHT if ball.original_shot_team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_AREA_LEFT
			if _is_point_in_rect(p.position, cav_def_ga):
				var cav_hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
					p0, p1, p.prev_position, p.position, _get_effective_interception_radius(rt)
				)
				if cav_hit.hit and cav_hit.t < best_t - eps:
					best_t = cav_hit.t
					best_kind = "cavadinha_intercept"
					best_rt = rt
					best_point = cav_hit.point

		# Moving loose ball (rebound / block deflection / slide deflection)
		if is_loose_moving and not ball.is_airborne and p.player_id != ball.last_touch_player_id:
			var loose_radius: float = _get_effective_interception_radius(rt) if p.team_id != ball.last_touch_team_id else SimConstantsScript.RECEPTION_RADIUS
			if p0.distance_to(p.position) > SimConstantsScript.RECEPTION_RADIUS and (p1 - p0).dot(p.position - p0) <= 0.0:
				continue
			var defl_hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
				p0, p1, p.prev_position, p.position, loose_radius
			)
			if defl_hit.hit and defl_hit.t < best_t - eps:
				best_t = defl_hit.t
				best_kind = "deflection_pickup"
				best_rt = rt
				best_point = defl_hit.point

	if best_rt != null:
		var event_time: float = step_start_time + best_t * (move_dist / speed)
		if best_kind == "gk_save":
			var gk_p: PlayerStateScript = best_rt.player
			best_rt.gk_diving = false
			if not ball.is_shot:
				best_rt.gk_received_clean_catch_or_backpass = true
				MatchRulesScript.reset_offside_for_team(state, 1 - gk_p.team_id)
				_transfer_possession(state, rt_by_id, gk_p)
				_emit_event(result, tick, event_time, "gk_clean_catch", gk_p.player_id, ball.last_touch_player_id, best_point)
				return
			var outcome: int = AttributeFormulasScript.resolve_gk_vs_fin(ball.shot_fin_effective, gk_p.fir)
			if outcome == SimConstantsScript.GkSaveOutcome.PIERCE_GOAL:
				ball.gk_already_tested = true
				_emit_event(result, tick, event_time, "gk_pierced", gk_p.player_id, ball.last_touch_player_id, best_point, {"fin_eff": ball.shot_fin_effective, "fir": gk_p.fir})
				return
			elif outcome == SimConstantsScript.GkSaveOutcome.CLEAN_CATCH:
				best_rt.gk_received_clean_catch_or_backpass = true
				MatchRulesScript.reset_offside_for_team(state, 1 - gk_p.team_id)
				_transfer_possession(state, rt_by_id, gk_p)
				_emit_event(result, tick, event_time, "gk_clean_catch", gk_p.player_id, ball.last_touch_player_id, best_point)
				return
			else:
				var reb_dist: float = AttributeFormulasScript.gk_rebound_distance(ball.shot_fin_effective, gk_p.fir)
				var reb_dir: Vector2 = SimGeometryScript.compute_gk_rebound_direction(dir, best_normal, gk_p.velocity)
				best_rt.cannot_pickup_deflection = true
				_launch_rebound_or_block(state, best_point, reb_dir, reb_dist, SimConstantsScript.SPEED_BALL_DEFLECTION, gk_p.player_id, gk_p.team_id, true)
				_emit_event(result, tick, event_time, "gk_rebound", gk_p.player_id, ball.last_touch_player_id, best_point, {"distance": reb_dist})
				return
		elif best_kind == "block_shadow":
			var blk_p: PlayerStateScript = best_rt.player
			var blk_dir: Vector2 = SimGeometryScript.compute_block_deflection_direction(dir, best_point, blk_p.position)
			best_rt.cannot_pickup_deflection = true
			_launch_rebound_or_block(state, best_point, blk_dir, SimConstantsScript.BLOCK_SHADOW_DEFLECTION_DIST, 0.5 * speed, blk_p.player_id, blk_p.team_id, false)
			_emit_event(result, tick, event_time, "shot_blocked", blk_p.player_id, ball.last_touch_player_id, best_point)
			return
		elif best_kind == "gk_high_pass":
			MatchRulesScript.reset_offside_for_team(state, 1 - best_rt.player.team_id)
			_transfer_possession(state, rt_by_id, best_rt.player)
			_emit_event(result, tick, event_time, "gk_high_pass_intercept", best_rt.player.player_id, ball.last_touch_player_id, best_point)
			return
		elif best_kind == "slide":
			best_rt.cannot_pickup_deflection = true
			MatchRulesScript.reset_offside_for_team(state, 1 - best_rt.player.team_id)
			_launch_deflection(state, best_point, best_rt.slide_dir, best_rt.player.player_id, best_rt.player.team_id)
			_emit_event(result, tick, event_time, "slide_tackle_deflection", best_rt.player.player_id, -1, best_point)
			return
		elif best_kind == "receive":
			if best_rt.player.is_offside_flagged and ball.is_forward_pass:
				_trigger_offside_stoppage(state, best_rt.player, best_point, result, tick, event_time)
				return
			best_rt.received_direct_pass = true
			best_rt.received_deviated_pass = ball.is_deviated_pass
			if best_rt.player.is_goalkeeper() and not ball.is_deviated_pass:
				best_rt.gk_received_clean_catch_or_backpass = true
			_transfer_possession(state, rt_by_id, best_rt.player)
			_emit_event(result, tick, event_time, "pass_received", best_rt.player.player_id, ball.last_touch_player_id, best_point)
			return
		elif best_kind == "intercept":
			if best_rt.antecipacao_sprinting:
				best_rt.antecipacao_sprinting = false
				best_rt.active_waypoints.clear()
				best_rt.waypoint_index = 0
				best_rt.player.velocity = Vector2.ZERO
				best_rt.state = _RunnerState.FINISHED
			MatchRulesScript.reset_offside_for_team(state, 1 - best_rt.player.team_id)
			_transfer_possession(state, rt_by_id, best_rt.player)
			_emit_event(result, tick, event_time, "pass_intercepted", best_rt.player.player_id, ball.last_touch_player_id, best_point)
			return
		elif best_kind == "cavadinha_intercept":
			MatchRulesScript.reset_offside_for_team(state, 1 - best_rt.player.team_id)
			_transfer_possession(state, rt_by_id, best_rt.player)
			_emit_event(result, tick, event_time, "cavadinha_intercepted", best_rt.player.player_id, ball.last_touch_player_id, best_point)
			return
		elif best_kind == "deflection_pickup":
			var is_reb_or_blk: bool = (ball.is_gk_rebound or ball.is_block_deflection)
			var orig_team: int = ball.original_shot_team_id
			if best_rt.player.is_offside_flagged and is_reb_or_blk and orig_team == best_rt.player.team_id:
				_trigger_offside_stoppage(state, best_rt.player, best_point, result, tick, event_time)
				return
			if is_reb_or_blk:
				if best_rt.player.team_id != orig_team:
					MatchRulesScript.reset_offside_for_team(state, orig_team)
				_transfer_possession(state, rt_by_id, best_rt.player)
				_emit_event(result, tick, event_time, "rebound_collected", best_rt.player.player_id, -1, best_point)
				return
			ball.set_loose_at(best_point)
			_register_contest_arrival(contest, best_rt, event_time, best_point, phase1_has_ball_action, result, tick, is_reb_or_blk, false, orig_team)
			return

	# 3. Check if flight reached destination cleanly
	if ball.flight_distance_remaining <= eps:
		var land_time: float = step_start_time + (move_dist / speed)
		var was_deviated: bool = ball.is_deviated_pass
		var was_forward: bool = ball.is_forward_pass
		var was_reb_or_blk: bool = (ball.is_gk_rebound or ball.is_block_deflection)
		var pass_team: int = ball.last_touch_team_id
		var shot_team: int = ball.original_shot_team_id
		ball.set_loose_at(ball.position)
		_emit_event(result, tick, land_time, "ball_landed", -1, -1, ball.position, {"deviated": was_deviated})
		# Check if intended receiver or any player is right at landing spot
		for rt: _AthleteRuntime in runtimes:
			if rt.cannot_pickup_deflection:
				continue
			if rt.player.position.distance_to(ball.position) <= SimConstantsScript.RECEPTION_RADIUS + eps:
				if not is_loose_moving and not ball.is_shot and rt.player.team_id == pass_team and rt.player.player_id != ball.last_touch_player_id and (rt.player.player_id == ball.intended_receiver_id or ball.intended_receiver_id < 0):
					if rt.player.is_offside_flagged and was_forward:
						_trigger_offside_stoppage(state, rt.player, ball.position, result, tick, land_time)
						return
					rt.received_direct_pass = true
					rt.received_deviated_pass = was_deviated
					_transfer_possession(state, rt_by_id, rt.player)
					_emit_event(result, tick, land_time, "pass_received", rt.player.player_id, ball.last_touch_player_id, ball.position)
					return
				_register_contest_arrival(
					contest,
					rt,
					land_time,
					ball.position,
					phase1_has_ball_action,
					result,
					tick,
					was_reb_or_blk,
					was_forward,
					shot_team if was_reb_or_blk else pass_team
				)


static func _resolve_carrier_interactions(
	state: MatchStateScript,
	carrier_rt: _AthleteRuntime,
	runtimes: Array[_AthleteRuntime],
	rt_by_id: Dictionary,
	result: TurnResult,
	tick: int,
	tick_start: float,
	dt: float,
	_phase1_has_ball_action: bool
) -> void:
	var carrier: PlayerStateScript = carrier_rt.player
	var eps: float = SimConstantsScript.EPSILON

	# 1. Check active opposing slide tackles first (unless carrier dodges via Corte Seco)
	var carrier_dodges_slide: bool = carrier_rt.active_dodge_slide or (carrier_rt.modifiers != null and carrier_rt.modifiers.dodge_slide_tackle)
	var best_slide: _AthleteRuntime = null
	var best_slide_t: float = 2.0
	var best_slide_pt: Vector2 = carrier.position
	for opp: _AthleteRuntime in runtimes:
		if opp.player.team_id == carrier.team_id or not opp.sliding_this_tick:
			continue
		var hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
			opp.player.prev_position,
			opp.player.position,
			carrier.prev_position,
			carrier.position,
			SimConstantsScript.SLIDE_TACKLE_CONTACT_RADIUS
		)
		if hit.hit:
			if carrier_dodges_slide:
				if not carrier_rt.dodged_sliders.has(opp.player.player_id):
					carrier_rt.dodged_sliders[opp.player.player_id] = true
					_emit_event(result, tick, tick_start + hit.t * dt, "slide_tackle_dodged", carrier.player_id, opp.player.player_id, carrier.position, {"during_windup": false})
				continue
			if carrier_rt.active_protect_flanks_and_rear:
				var cs_at: Vector2 = carrier.prev_position.lerp(carrier.position, hit.t)
				var ds_at: Vector2 = opp.player.prev_position.lerp(opp.player.position, hit.t)
				if not SimGeometryScript.is_in_front_cone(cs_at, carrier.facing, ds_at, carrier.team_id):
					if not carrier_rt.pivo_protected_ids.has(opp.player.player_id):
						carrier_rt.pivo_protected_ids[opp.player.player_id] = true
						_emit_event(result, tick, tick_start + hit.t * dt, "pivo_protected", carrier.player_id, opp.player.player_id, carrier.position, {"vs_slide": true})
					continue
			if hit.t < best_slide_t - eps:
				best_slide_t = hit.t
				best_slide = opp
				best_slide_pt = hit.point

	if best_slide != null:
		var t_hit: float = tick_start + best_slide_t * dt
		carrier.has_ball = false
		carrier_rt.phase1_ball_action_pending = false
		best_slide.cannot_pickup_deflection = true
		carrier_rt.cannot_pickup_deflection = true
		MatchRulesScript.reset_offside_for_team(state, carrier.team_id)
		_launch_deflection(state, carrier.position, best_slide.slide_dir, best_slide.player.player_id, best_slide.player.team_id)
		_emit_event(result, tick, t_hit, "slide_tackle_deflection", best_slide.player.player_id, carrier.player_id, carrier.position)
		return

	# 2. Check non-sliding defenders for 1v1 / Double-Team Duels
	var overlapping_eligible: Array[Dictionary] = []
	for opp: _AthleteRuntime in runtimes:
		if opp.player.team_id == carrier.team_id or opp.sliding_this_tick:
			continue
		var radius: float = _get_effective_interception_radius(opp)
		var hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
			carrier.prev_position,
			carrier.position,
			opp.player.prev_position,
			opp.player.position,
			radius
		)
		if not hit.hit:
			carrier_rt.beaten_defenders.erase(opp.player.player_id)
			continue

		if carrier_rt.beaten_defenders.has(opp.player.player_id):
			continue
		if carrier_rt.active_protect_flanks_and_rear:
			var c_at: Vector2 = carrier.prev_position.lerp(carrier.position, hit.t)
			var d_at: Vector2 = opp.player.prev_position.lerp(opp.player.position, hit.t)
			if not SimGeometryScript.is_in_front_cone(c_at, carrier.facing, d_at, carrier.team_id):
				if not carrier_rt.pivo_protected_ids.has(opp.player.player_id):
					carrier_rt.pivo_protected_ids[opp.player.player_id] = true
					_emit_event(result, tick, tick_start + hit.t * dt, "pivo_protected", carrier.player_id, opp.player.player_id, carrier.position, {"vs_slide": false})
				continue

		var c_at: Vector2 = carrier.prev_position.lerp(carrier.position, hit.t)
		var d_at: Vector2 = opp.player.prev_position.lerp(opp.player.position, hit.t)
		var esp_ignore_blind: bool = (
			opp.espelhamento_target_id == carrier.player_id
			and c_at.distance_to(d_at) <= SkillEngineScript.ESPELHAMENTO_BLIND_CONE_IGNORE_DIST + eps
		)
		if not esp_ignore_blind and SimGeometryScript.is_in_rear_blind_cone(c_at, carrier.facing, d_at, carrier.team_id):
			continue

		overlapping_eligible.append({
			"rt": opp,
			"def": _get_effective_def(opp),
			"t": hit.t,
			"id": opp.player.player_id,
		})

	if overlapping_eligible.is_empty():
		return

	# Sort by highest DEF, then earliest contact t, then lowest player_id
	overlapping_eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var def_a: int = int(a["def"])
		var def_b: int = int(b["def"])
		if def_a != def_b:
			return def_a > def_b
		var ta: float = float(a["t"])
		var tb: float = float(b["t"])
		if absf(ta - tb) > eps:
			return ta < tb
		return int(a["id"]) < int(b["id"])
	)

	var primary_rt: _AthleteRuntime = overlapping_eligible[0]["rt"] as _AthleteRuntime
	var primary_def: int = int(overlapping_eligible[0]["def"])
	var combined_def: int = primary_def
	var is_double_team: bool = overlapping_eligible.size() >= 2
	var secondary_rt: _AthleteRuntime = null

	if is_double_team:
		secondary_rt = overlapping_eligible[1]["rt"] as _AthleteRuntime
		var secondary_def: int = int(overlapping_eligible[1]["def"])
		combined_def = AttributeFormulasScript.double_team_def(primary_def, secondary_def)

	var carrier_dri: int = carrier.get_effective_dri() + carrier_rt.active_dri_bonus
	var t_duel: float = tick_start + float(overlapping_eligible[0]["t"]) * dt

	if AttributeFormulasScript.dribbler_wins_duel(carrier_dri, combined_def):
		carrier.duels_won_this_turn += 1
		carrier_rt.beaten_defenders[primary_rt.player.player_id] = true
		if secondary_rt != null:
			carrier_rt.beaten_defenders[secondary_rt.player.player_id] = true
		_emit_event(
			result,
			tick,
			t_duel,
			"duel_won_dribbler",
			carrier.player_id,
			primary_rt.player.player_id,
			carrier.position,
			{"dri": carrier_dri, "def": combined_def, "double_team": is_double_team}
		)
	else:
		carrier_rt.phase1_ball_action_pending = false
		primary_rt.beaten_defenders[carrier.player_id] = true
		MatchRulesScript.reset_offside_for_team(state, carrier.team_id)
		_transfer_possession(state, rt_by_id, primary_rt.player, carrier)
		_emit_event(
			result,
			tick,
			t_duel,
			"duel_won_defender",
			primary_rt.player.player_id,
			carrier.player_id,
			carrier.position,
			{"dri": carrier_dri, "def": combined_def, "double_team": is_double_team}
		)


static func _register_contest_arrival(
	contest: _LooseContest,
	rt: _AthleteRuntime,
	arrival_t: float,
	ball_pos: Vector2,
	from_p1_ball: bool,
	result: TurnResult,
	tick: int,
	p_is_rebound_or_block: bool = false,
	p_is_forward_pass: bool = false,
	p_origin_team_id: int = -1
) -> void:
	for entry: Dictionary in contest.contenders:
		if int(entry["player_id"]) == rt.player.player_id:
			return

	if not contest.active:
		contest.active = true
		contest.start_time = arrival_t
		contest.position = ball_pos
		contest.from_phase1_ball_move = from_p1_ball
		contest.is_rebound_or_block = p_is_rebound_or_block
		contest.is_forward_pass_landing = p_is_forward_pass
		contest.origin_team_id = p_origin_team_id
		contest.contenders.clear()
		_emit_event(result, tick, arrival_t, "loose_contest_opened", rt.player.player_id, -1, ball_pos)

	if arrival_t <= contest.start_time + SimConstantsScript.FIS_CONTEST_WINDOW + SimConstantsScript.EPSILON:
		contest.contenders.append({
			"player_id": rt.player.player_id,
			"team_id": rt.player.team_id,
			"arrival_time": arrival_t,
			"fis": rt.player.fis + rt.active_fis_bonus,
		})


static func _try_resolve_loose_contest(
	state: MatchStateScript,
	contest: _LooseContest,
	runtimes: Array[_AthleteRuntime],
	rt_by_id: Dictionary,
	result: TurnResult,
	tick: int,
	tick_end: float,
	_phase1_has_ball_action: bool,
	active_hooks: SkillHooksScript = null
) -> void:
	if not contest.active or contest.contenders.is_empty():
		return

	var eps: float = SimConstantsScript.EPSILON
	var window_end: float = contest.start_time + SimConstantsScript.FIS_CONTEST_WINDOW
	var window_expired: bool = (tick_end >= window_end - eps)

	if not window_expired:
		var rem_window: float = maxf(0.0, window_end - tick_end)
		var first_team: int = int(contest.contenders[0]["team_id"])
		var opponent_can_reach: bool = false
		for opp: _AthleteRuntime in runtimes:
			if opp.player.team_id == first_team:
				continue
			if opp.state != _RunnerState.PHASE1_MOVE and opp.state != _RunnerState.PHASE2_MOVE:
				continue
			var opp_speed: float = SimConstantsScript.SPEED_SLIDE_TACKLE if opp.is_sliding else SimConstantsScript.SPEED_RUN
			var dist_left: float = opp.player.position.distance_to(contest.position) - SimConstantsScript.RECEPTION_RADIUS
			if dist_left <= opp_speed * rem_window + eps:
				opponent_can_reach = true
				break
		if opponent_can_reach:
			return

	contest.contenders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fis_a: int = int(a["fis"])
		var fis_b: int = int(b["fis"])
		if fis_a != fis_b:
			return fis_a > fis_b
		var ta: float = float(a["arrival_time"])
		var tb: float = float(b["arrival_time"])
		if absf(ta - tb) > eps:
			return ta < tb
		return int(a["player_id"]) < int(b["player_id"])
	)

	var winner_id: int = int(contest.contenders[0]["player_id"])
	var winner_rt: _AthleteRuntime = rt_by_id.get(winner_id, null) as _AthleteRuntime
	contest.active = false

	if winner_rt != null:
		var resolve_time: float = maxf(float(contest.contenders[0]["arrival_time"]), minf(tick_end, window_end))
		if winner_rt.player.is_offside_flagged and contest.origin_team_id == winner_rt.player.team_id and (contest.is_rebound_or_block or contest.is_forward_pass_landing):
			_trigger_offside_stoppage(state, winner_rt.player, contest.position, result, tick, resolve_time)
			return
		_transfer_possession(state, rt_by_id, winner_rt.player)
		_emit_event(
			result,
			tick,
			resolve_time,
			"loose_contest_won",
			winner_id,
			-1,
			contest.position,
			{"contender_count": contest.contenders.size(), "winner_fis": int(contest.contenders[0]["fis"])}
		)

		# Conditional Phase 1 ball action if winner scheduled one
		if winner_rt.p1_order != null and winner_rt.p1_order.has_ball_action() and winner_rt.state == _RunnerState.PHASE1_DONE:
			winner_rt.phase1_ball_action_pending = true
			_start_windup_for_order(state, winner_rt, winner_rt.p1_order, true, tick, resolve_time, 0.0, result, active_hooks)

		# Cancel conditional Phase 1 actions on losers and prevent instant zero-tick counter-duel
		for entry: Dictionary in contest.contenders:
			var cid: int = int(entry["player_id"])
			if cid == winner_id:
				continue
			winner_rt.beaten_defenders[cid] = true
			var loser_rt: _AthleteRuntime = rt_by_id.get(cid, null) as _AthleteRuntime
			if loser_rt != null and loser_rt.phase1_ball_action_pending:
				loser_rt.phase1_ball_action_pending = false
				_emit_event(result, tick, resolve_time, "conditional_action_cancelled", cid, -1, loser_rt.player.position)


static func _should_release_phase2_trigger(
	runtimes: Array[_AthleteRuntime],
	state: MatchStateScript,
	contest: _LooseContest
) -> bool:
	if (state.ball.in_flight and not state.ball.is_deflection) or contest.active:
		return false
	for rt: _AthleteRuntime in runtimes:
		if rt.state == _RunnerState.PHASE1_WINDUP:
			return false
		if rt.phase1_ball_action_pending and rt.player.has_ball:
			return false
	return true


static func _transition_to_phase2(
	state: MatchStateScript,
	rt: _AthleteRuntime,
	started_from_set_piece: bool,
	result: TurnResult,
	tick: int,
	tick_end: float,
	turn_number: int,
	active_hooks: SkillHooksScript
) -> void:
	var p2: PhaseOrderScript = rt.p2_order
	if p2 == null:
		rt.state = _RunnerState.FINISHED
		return

	if p2.has_ball_action():
		if not rt.player.has_ball:
			_emit_event(result, tick, tick_end, "phase2_action_cancelled", rt.player.player_id, -1, rt.player.position, {"reason": "no_possession"})
			if p2.has_movement():
				rt.antecipacao_window_open = false
				_start_phase2_movement(rt, p2, tick_end, turn_number)
			else:
				rt.state = _RunnerState.FINISHED
			return
		if p2.action_type == SimConstantsScript.ActionType.SHOOT and rt.received_direct_pass:
			var allow_volley: bool = (rt.modifiers != null and rt.modifiers.allow_phase2_volley)
			if not allow_volley:
				_emit_event(result, tick, tick_end, "phase2_action_cancelled", rt.player.player_id, -1, rt.player.position, {"reason": "voleio_required"})
				if p2.has_movement():
					rt.antecipacao_window_open = false
					_start_phase2_movement(rt, p2, tick_end, turn_number)
				else:
					rt.state = _RunnerState.FINISHED
				return
		if rt.received_deviated_pass:
			_emit_event(result, tick, tick_end, "phase2_action_cancelled", rt.player.player_id, -1, rt.player.position, {"reason": "deviated_pass"})
			if p2.has_movement():
				rt.antecipacao_window_open = false
				_start_phase2_movement(rt, p2, tick_end, turn_number)
			else:
				rt.state = _RunnerState.FINISHED
			return

	# GDD 3 & 4: 0.20s control pause isolated ONLY on direct pass receiver before dribbling in Phase 2
	# + Reposição Relâmpago (Wave 5 GK): eliminates 0.20s pause on GK clean catch or back-pass before Phase 2 distribution
	var gk_pause_case: bool = (
		rt.player.is_goalkeeper()
		and rt.gk_received_clean_catch_or_backpass
		and rt.player.has_ball
		and (p2.has_movement() or p2.has_ball_action())
	)
	var reposicao_eligible: bool = (
		p2.skill_id == "reposicao_relampago"
		and gk_pause_case
		and rt.player.is_skill_available("reposicao_relampago", state.turn_number)
	)
	var skip_pause: bool = (rt.modifiers != null and rt.modifiers.skip_control_pause)
	if p2.skill_id == "reposicao_relampago":
		skip_pause = reposicao_eligible

	if not skip_pause and ((rt.received_direct_pass and rt.player.has_ball and p2.has_movement()) or gk_pause_case):
		rt.state = _RunnerState.CONTROL_PAUSE
		rt.control_pause_remaining = SimConstantsScript.RECEPTION_CONTROL_PAUSE
		rt.player.control_pause_remaining = rt.control_pause_remaining
		_emit_event(result, tick, tick_end, "control_pause_started", rt.player.player_id, -1, rt.player.position)
		return
	elif skip_pause and rt.received_direct_pass and rt.player.has_ball and p2.has_movement() and not rt.dominio_triggered and p2.skill_id != "reposicao_relampago":
		if rt.player.is_skill_available("dominio_orientado", state.turn_number):
			rt.dominio_triggered = true
			rt.player.mark_skill_used("dominio_orientado", state.turn_number)
			_emit_event(
				result,
				tick,
				tick_end,
				"skill_triggered",
				rt.player.player_id,
				-1,
				rt.player.position,
				{"skill_id": "dominio_orientado", "skipped_pause": SimConstantsScript.RECEPTION_CONTROL_PAUSE}
			)

	_begin_phase2_after_pause(state, rt, started_from_set_piece, result, tick, tick_end, turn_number, active_hooks)


static func _begin_phase2_after_pause(
	state: MatchStateScript,
	rt: _AthleteRuntime,
	started_from_set_piece: bool,
	result: TurnResult,
	tick: int,
	tick_end: float,
	turn_number: int,
	active_hooks: SkillHooksScript
) -> void:
	var p2: PhaseOrderScript = rt.p2_order
	if p2 == null:
		rt.state = _RunnerState.FINISHED
		return

	if p2.skill_id == "corte_seco" and rt.player.is_skill_available("corte_seco", state.turn_number):
		rt.active_dri_bonus += 8
		rt.active_dodge_slide = true
		rt.player.mark_skill_used("corte_seco", state.turn_number)
		_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, -1, rt.player.position, {"skill_id": "corte_seco", "phase": 2})
	elif p2.skill_id == "arrancada" and rt.player.is_skill_available("arrancada", state.turn_number):
		rt.player.mark_skill_used("arrancada", state.turn_number)
		_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, -1, rt.player.position, {"skill_id": "arrancada", "phase": 2})
	elif p2.skill_id == "parede_pivo" and not rt.active_protect_flanks_and_rear and rt.player.is_skill_available("parede_pivo", state.turn_number):
		rt.active_fis_bonus += 6
		rt.active_protect_flanks_and_rear = true
		rt.player.mark_skill_used("parede_pivo", state.turn_number)
		_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, -1, rt.player.position, {"skill_id": "parede_pivo", "phase": 2})
	elif p2.skill_id == "antecipacao" and rt.player.is_skill_available("antecipacao", state.turn_number):
		var seg2: Dictionary = SkillEngineScript.get_antecipacao_segment(rt.player, p2)
		if bool(seg2["ok"]):
			rt.antecipacao_armed = true
			rt.antecipacao_window_open = true
			rt.antecipacao_phase = 2
			rt.antecipacao_seg_start = seg2["start"]
			rt.antecipacao_seg_end = seg2["end"]
	elif p2.skill_id == "marcacao_cerrada" and not started_from_set_piece and rt.player.is_skill_available("marcacao_cerrada", state.turn_number):
		var mark_tid2: int = p2.target_player_id if p2.target_player_id >= 0 else int(p2.skill_params.get("target_player_id", -1))
		if mark_tid2 >= 0:
			rt.marcacao_armed = true
			rt.marcacao_window_open = true
			rt.marcacao_phase = 2
			rt.marcacao_target_id = mark_tid2
	elif p2.skill_id == "bote_limpo" and rt.player.is_skill_available("bote_limpo", state.turn_number):
		rt.active_def_bonus += SkillEngineScript.BOTE_LIMPO_DEF_BONUS
		rt.active_interception_radius_bonus += SkillEngineScript.BOTE_LIMPO_RADIUS_BONUS
		rt.player.mark_skill_used("bote_limpo", state.turn_number)
		_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, -1, rt.player.position, {"skill_id": "bote_limpo", "phase": 2})
	elif p2.skill_id == "jogo_de_corpo" and rt.player.is_skill_available("jogo_de_corpo", state.turn_number):
		rt.active_jogo_de_corpo = true
		rt.player.mark_skill_used("jogo_de_corpo", state.turn_number)
		_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, -1, rt.player.position, {"skill_id": "jogo_de_corpo", "phase": 2})
	elif p2.skill_id == "espelhamento" and rt.player.is_skill_available("espelhamento", state.turn_number):
		var esp_tid2: int = p2.target_player_id if p2.target_player_id >= 0 else int(p2.skill_params.get("target_player_id", -1))
		var esp_tgt2: PlayerStateScript = state.get_player(esp_tid2)
		if esp_tgt2 != null and esp_tgt2.team_id != rt.player.team_id and rt.player.position.distance_to(esp_tgt2.position) <= SkillEngineScript.ESPELHAMENTO_MAX_INIT_DIST + SimConstantsScript.EPSILON:
			rt.espelhamento_active = true
			rt.espelhamento_phase = 2
			rt.espelhamento_target_id = esp_tid2
			var used_p1_dist: float = 0.0
			if rt.p1_order != null:
				var prev_wp: Vector2 = rt.player.position
				for wp: Vector2 in rt.p1_order.waypoints:
					used_p1_dist += prev_wp.distance_to(wp)
					prev_wp = wp
			rt.espelhamento_dist_remaining = maxf(0.0, float(rt.player.get_mov_budget()) + rt.modifiers.mov_bonus - used_p1_dist)
			rt.espelhamento_target_had_ball = esp_tgt2.has_ball
			rt.player.mark_skill_used("espelhamento", state.turn_number)
			_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, esp_tid2, rt.player.position, {"skill_id": "espelhamento", "phase": 2})
			rt.state = _RunnerState.PHASE2_MOVE
			rt.phase2_start_time = tick_end
			return
	elif p2.skill_id == "ponte" and not rt.active_ponte and rt.player.is_goalkeeper() and rt.player.is_skill_available("ponte", state.turn_number):
		rt.active_ponte = true
		rt.player.mark_skill_used("ponte", state.turn_number)
		_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, -1, rt.player.position, {"skill_id": "ponte", "phase": 2})
	elif p2.skill_id == "saida_de_libero" and not rt.active_saida_de_libero and rt.player.is_goalkeeper() and rt.player.is_skill_available("saida_de_libero", state.turn_number):
		rt.active_saida_de_libero = true
		rt.player.mark_skill_used("saida_de_libero", state.turn_number)
		_emit_event(result, tick, tick_end, "skill_activated", rt.player.player_id, -1, rt.player.position, {"skill_id": "saida_de_libero", "phase": 2})

	if p2.has_movement():
		if p2.skill_id != "antecipacao":
			rt.antecipacao_window_open = false
		_start_phase2_movement(rt, p2, tick_end, turn_number)
		return

	if p2.has_ball_action() and rt.player.has_ball:
		rt.antecipacao_window_open = false
		_start_windup_for_order(state, rt, p2, false, tick, tick_end, 0.0, result, active_hooks)
		return

	rt.state = _RunnerState.FINISHED


static func _start_phase2_movement(
	rt: _AthleteRuntime,
	p2: PhaseOrderScript,
	tick_end: float,
	turn_number: int
) -> void:
	rt.state = _RunnerState.PHASE2_MOVE
	rt.active_waypoints.assign(p2.waypoints)
	rt.waypoint_index = 0
	rt.phase2_start_time = tick_end
	if p2.is_slide_tackle():
		rt.is_sliding = true
		var slide_vec: Vector2 = p2.waypoints[0] - rt.player.position
		rt.slide_dir = slide_vec.normalized() if slide_vec.length_squared() > 1e-12 else rt.player.facing
		rt.player.mark_slide_tackle_used(turn_number)


static func _is_turn_complete(
	runtimes: Array[_AthleteRuntime],
	state: MatchStateScript,
	contest: _LooseContest
) -> bool:
	if state.ball.in_flight or contest.active:
		return false
	for rt: _AthleteRuntime in runtimes:
		if rt.state != _RunnerState.FINISHED:
			return false
	return true


static func _apply_end_of_turn_snap(
	state: MatchStateScript,
	runtimes: Array[_AthleteRuntime],
	result: TurnResult
) -> void:
	var snap_athletes: Array[SimGeometryScript.SnapAthlete] = []
	for rt: _AthleteRuntime in runtimes:
		var sa: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
			rt.player.player_id,
			rt.player.team_id,
			rt.player.position,
			rt.arrival_time,
			rt.player.fis,
			rt.player.has_ball
		)
		snap_athletes.append(sa)

	var snap_res: SimGeometryScript.SnapResult = SimGeometryScript.resolve_end_of_turn_snap(
		snap_athletes,
		state.ball.position,
		state.ball.owner_id
	)

	for rt: _AthleteRuntime in runtimes:
		if snap_res.player_cells.has(rt.player.player_id):
			var snapped_cell: Vector2i = snap_res.player_cells[rt.player.player_id] as Vector2i
			rt.player.position = Vector2(snapped_cell)
			rt.player.prev_position = rt.player.position
	state.ball.position = Vector2(snap_res.ball_cell)
	state.ball.prev_position = state.ball.position
	_emit_event(result, result.ticks_simulated, result.duration, "turn_snapped", -1, -1, state.ball.position)


static func _is_point_in_rect(pos: Vector2, rect: Rect2) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	return (
		pos.x >= rect.position.x - eps
		and pos.x <= rect.end.x + eps
		and pos.y >= rect.position.y - eps
		and pos.y <= rect.end.y + eps
	)


static func _launch_rebound_or_block(
	state: MatchStateScript,
	origin: Vector2,
	dir: Vector2,
	dist: float,
	speed_val: float,
	actor_id: int,
	team_id: int,
	is_gk_reb: bool
) -> void:
	var n_dir: Vector2 = dir.normalized() if dir.length_squared() > 1e-12 else Vector2.RIGHT
	state.ball.owner_id = -1
	state.ball.last_touch_player_id = actor_id
	state.ball.last_touch_team_id = team_id
	state.ball.position = origin
	state.ball.prev_position = origin
	state.ball.origin_position = origin
	state.ball.target_position = origin + n_dir * dist
	state.ball.velocity = n_dir * speed_val
	state.ball.is_airborne = false
	state.ball.is_loose = true
	state.ball.in_flight = true
	state.ball.intended_receiver_id = -1
	state.ball.flight_distance_remaining = dist
	state.ball.is_shot = false
	state.ball.is_deflection = false
	state.ball.is_gk_rebound = is_gk_reb
	state.ball.is_block_deflection = not is_gk_reb
	state.ball.gk_already_tested = is_gk_reb
	state.ball.is_curved = false
	state.ball.is_cavadinha = false
	state.ball.ignore_block_shadow = false
	state.ball.shot_chord_dir = Vector2.ZERO


static func _trigger_offside_stoppage(
	state: MatchStateScript,
	offender: PlayerStateScript,
	pos: Vector2,
	result: TurnResult,
	tick: int,
	event_time: float
) -> void:
	state.ball.in_flight = false
	state.ball.set_loose_at(pos)
	result.ended_by_stoppage = true
	result.stoppage_reason = "offside"
	result.stoppage_point = pos
	result.next_set_piece = SimConstantsScript.SetPieceType.NONE
	result.next_set_piece_team = 1 - offender.team_id
	result.next_set_piece_spot = pos
	_emit_event(result, tick, event_time, "offside_called", offender.player_id, -1, pos)


static func _populate_border_stoppage(
	state: MatchStateScript,
	ball: BallStateScript,
	border_hit: SimGeometryScript.BorderHit,
	result: TurnResult
) -> void:
	if border_hit.event == SimGeometryScript.BorderEvent.GOAL_LEFT:
		state.score_right += 1
		result.stoppage_reason = "goal"
		result.next_set_piece = SimConstantsScript.SetPieceType.KICKOFF
		result.next_set_piece_team = SimConstantsScript.TeamSide.LEFT
		result.next_set_piece_spot = SimConstantsScript.KICKOFF_POS
	elif border_hit.event == SimGeometryScript.BorderEvent.GOAL_RIGHT:
		state.score_left += 1
		result.stoppage_reason = "goal"
		result.next_set_piece = SimConstantsScript.SetPieceType.KICKOFF
		result.next_set_piece_team = SimConstantsScript.TeamSide.RIGHT
		result.next_set_piece_spot = SimConstantsScript.KICKOFF_POS
	elif border_hit.event == SimGeometryScript.BorderEvent.GOAL_LINE_LEFT:
		if ball.last_touch_team_id == SimConstantsScript.TeamSide.LEFT:
			result.stoppage_reason = "corner"
			result.next_set_piece = SimConstantsScript.SetPieceType.CORNER
			result.next_set_piece_team = SimConstantsScript.TeamSide.RIGHT
			result.next_set_piece_spot = Vector2(border_hit.get_nearest_corner())
		else:
			result.stoppage_reason = "goal_kick"
			result.next_set_piece = SimConstantsScript.SetPieceType.GOAL_KICK
			result.next_set_piece_team = SimConstantsScript.TeamSide.LEFT
			result.next_set_piece_spot = Vector2(1.0, 6.0)
	elif border_hit.event == SimGeometryScript.BorderEvent.GOAL_LINE_RIGHT:
		if ball.last_touch_team_id == SimConstantsScript.TeamSide.RIGHT:
			result.stoppage_reason = "corner"
			result.next_set_piece = SimConstantsScript.SetPieceType.CORNER
			result.next_set_piece_team = SimConstantsScript.TeamSide.LEFT
			result.next_set_piece_spot = Vector2(border_hit.get_nearest_corner())
		else:
			result.stoppage_reason = "goal_kick"
			result.next_set_piece = SimConstantsScript.SetPieceType.GOAL_KICK
			result.next_set_piece_team = SimConstantsScript.TeamSide.RIGHT
			result.next_set_piece_spot = Vector2(21.0, 6.0)
	else:
		result.stoppage_reason = "throw_in"
		result.next_set_piece = SimConstantsScript.SetPieceType.THROW_IN
		result.next_set_piece_team = 1 - ball.last_touch_team_id if ball.last_touch_team_id >= 0 else SimConstantsScript.TeamSide.LEFT
		var ty: float = float(SimConstantsScript.GRID_MIN_Y) if border_hit.event == SimGeometryScript.BorderEvent.SIDELINE_TOP else float(SimConstantsScript.GRID_MAX_Y)
		var tx: float = float(clampi(int(round(border_hit.point.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X))
		result.next_set_piece_spot = Vector2(tx, ty)


static func _evaluate_antecipacao_triggers(
	state: MatchStateScript,
	runtimes: Array[_AthleteRuntime],
	passer: PlayerStateScript,
	speed: float,
	traj: SkillHooksScript.TrajectorySpec,
	result: TurnResult,
	tick: int,
	release_time: float
) -> void:
	var eps: float = SimConstantsScript.EPSILON
	var origin: Vector2 = state.ball.origin_position
	var target: Vector2 = state.ball.target_position

	for rt: _AthleteRuntime in runtimes:
		if not rt.antecipacao_armed or not rt.antecipacao_window_open or rt.antecipacao_triggered:
			continue
		if rt.player.team_id == passer.team_id or rt.is_sliding or rt.player.has_ball:
			continue
		if rt.state != _RunnerState.PHASE1_DONE and rt.state != _RunnerState.FINISHED:
			continue

		var seg_delta: Vector2 = rt.antecipacao_seg_end - rt.antecipacao_seg_start
		var seg_len: float = seg_delta.length()
		if seg_len <= eps:
			continue
		var seg_dir: Vector2 = seg_delta / seg_len

		var hit_found: bool = false
		var intercept_pt: Vector2 = Vector2.ZERO
		var ball_dist: float = 0.0

		if traj != null and traj.is_curved:
			var steps: int = 24
			var prev_p: Vector2 = traj.p0
			var cum_len: float = 0.0
			for i: int in range(1, steps + 1):
				var t_norm: float = float(i) / float(steps)
				var next_p: Vector2 = traj.evaluate_bezier(t_norm)
				var sub_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_oriented_strip_intersect(
					prev_p,
					next_p,
					rt.antecipacao_seg_start,
					seg_dir,
					seg_len,
					SkillEngineScript.ANTECIPACAO_WIDTH
				)
				if sub_hit.hit:
					hit_found = true
					intercept_pt = sub_hit.point
					ball_dist = cum_len + prev_p.distance_to(intercept_pt)
					break
				cum_len += prev_p.distance_to(next_p)
				prev_p = next_p
		else:
			var strip_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_oriented_strip_intersect(
				origin,
				target,
				rt.antecipacao_seg_start,
				seg_dir,
				seg_len,
				SkillEngineScript.ANTECIPACAO_WIDTH
			)
			if strip_hit.hit:
				hit_found = true
				intercept_pt = strip_hit.point
				ball_dist = origin.distance_to(intercept_pt)

		if not hit_found:
			continue

		var ball_time: float = maxf(0.0, ball_dist) / maxf(speed, 1e-9)
		var def_dist: float = rt.player.position.distance_to(intercept_pt)
		var def_time: float = def_dist / SkillEngineScript.ANTECIPACAO_SPEED

		if def_time <= ball_time + eps:
			rt.antecipacao_triggered = true
			rt.antecipacao_sprinting = true
			rt.antecipacao_window_open = false
			rt.is_sliding = false
			rt.p2_order = null
			rt.active_waypoints = [intercept_pt]
			rt.waypoint_index = 0
			rt.state = _RunnerState.PHASE2_MOVE
			rt.player.mark_skill_used("antecipacao", state.turn_number)
			_emit_event(
				result,
				tick,
				release_time,
				"skill_triggered",
				rt.player.player_id,
				passer.player_id,
				intercept_pt,
				{"skill_id": "antecipacao", "def_time": def_time, "ball_time": ball_time, "reachable": true}
			)
		else:
			_emit_event(
				result,
				tick,
				release_time,
				"antecipacao_unreachable",
				rt.player.player_id,
				passer.player_id,
				intercept_pt,
				{"skill_id": "antecipacao", "def_time": def_time, "ball_time": ball_time, "reachable": false}
			)


static func _finalize_untriggered_reactive_skills(
	state: MatchStateScript,
	runtimes: Array[_AthleteRuntime],
	result: TurnResult,
	tick: int,
	event_time: float
) -> void:
	for rt: _AthleteRuntime in runtimes:
		if rt.antecipacao_armed and not rt.antecipacao_triggered:
			rt.player.mark_skill_used(
				"antecipacao",
				state.turn_number,
				SkillEngineScript.REACTIVE_COOLDOWN_NO_TRIGGER
			)
			_emit_event(
				result,
				tick,
				event_time,
				"skill_no_trigger",
				rt.player.player_id,
				-1,
				rt.player.position,
				{"skill_id": "antecipacao", "cooldown": SkillEngineScript.REACTIVE_COOLDOWN_NO_TRIGGER}
			)
		if rt.marcacao_armed and not rt.marcacao_triggered:
			rt.player.mark_skill_used(
				"marcacao_cerrada",
				state.turn_number,
				SkillEngineScript.REACTIVE_COOLDOWN_NO_TRIGGER
			)
			_emit_event(
				result,
				tick,
				event_time,
				"skill_no_trigger",
				rt.player.player_id,
				rt.marcacao_target_id,
				rt.player.position,
				{"skill_id": "marcacao_cerrada", "cooldown": SkillEngineScript.REACTIVE_COOLDOWN_NO_TRIGGER}
			)


static func _advance_espelhamento_pursuit(
	state: MatchStateScript,
	rt: _AthleteRuntime,
	rt_by_id: Dictionary,
	dt: float,
	phase2_trigger_released: bool
) -> Dictionary:
	var p: PlayerStateScript = rt.player
	var eps: float = SimConstantsScript.EPSILON
	if p.has_ball or rt.espelhamento_dist_remaining <= eps:
		p.velocity = Vector2.ZERO
		return {"finished": true, "time_used": 0.0}

	var target_rt: _AthleteRuntime = rt_by_id.get(rt.espelhamento_target_id, null) as _AthleteRuntime
	if target_rt == null or target_rt.player == null:
		p.velocity = Vector2.ZERO
		return {"finished": true, "time_used": 0.0}

	var target: PlayerStateScript = target_rt.player
	if target.has_ball:
		rt.espelhamento_target_had_ball = true
	if not rt.espelhamento_stopping_at_pass_point and rt.espelhamento_target_had_ball and not target.has_ball:
		rt.espelhamento_stopping_at_pass_point = true
		rt.espelhamento_stop_point = target.position

	var aim_point: Vector2 = rt.espelhamento_stop_point
	var pursuit_speed: float = SimConstantsScript.SPEED_RUN
	if not rt.espelhamento_stopping_at_pass_point:
		var vel_t: Vector2 = target.velocity
		var w_vec: Vector2 = p.position - target.position
		var a_q: float = vel_t.length_squared() - pursuit_speed * pursuit_speed
		var b_q: float = -2.0 * w_vec.dot(vel_t)
		var c_q: float = w_vec.length_squared()
		var t_lead: float = 0.0
		if absf(a_q) <= 1e-6:
			if absf(b_q) > 1e-6:
				t_lead = maxf(0.0, -c_q / b_q)
		else:
			var disc: float = b_q * b_q - 4.0 * a_q * c_q
			if disc >= 0.0:
				var sq: float = sqrt(disc)
				var r1: float = (-b_q - sq) / (2.0 * a_q)
				var r2: float = (-b_q + sq) / (2.0 * a_q)
				var best_r: float = INF
				if r1 >= 0.0:
					best_r = minf(best_r, r1)
				if r2 >= 0.0:
					best_r = minf(best_r, r2)
				if best_r < INF:
					t_lead = best_r
		var max_lead: float = minf(0.75, rt.espelhamento_dist_remaining / pursuit_speed)
		t_lead = clampf(t_lead, 0.0, max_lead)
		var lead_pt: Vector2 = target.position + vel_t * t_lead

		var t_fwd: Vector2 = vel_t.normalized() if vel_t.length_squared() > 1e-8 else (
			target.facing.normalized() if target.facing.length_squared() > 1e-8 else (target.position - p.position).normalized()
		)
		if t_fwd.length_squared() <= 1e-12:
			t_fwd = Vector2.RIGHT
		var perp: Vector2 = Vector2(-t_fwd.y, t_fwd.x)
		var side_dot: float = 0.0
		if not target.has_ball:
			side_dot = (state.ball.position - target.position).dot(perp)
		elif absf((p.position - target.position).dot(perp)) > eps:
			side_dot = (p.position - target.position).dot(perp)
		else:
			var goal_x: float = SimConstantsScript.GOAL_LEFT_X if p.team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_RIGHT_X
			side_dot = (Vector2(goal_x, SimConstantsScript.CENTER_Y) - target.position).dot(perp)
		var side_sign: float = 1.0 if side_dot >= 0.0 else -1.0
		aim_point = lead_pt + perp * (side_sign * SkillEngineScript.ESPELHAMENTO_LATERAL_OFFSET)
		aim_point.x = clampf(aim_point.x, SimConstantsScript.FIELD_MIN_X, SimConstantsScript.FIELD_MAX_X)
		aim_point.y = clampf(aim_point.y, SimConstantsScript.FIELD_MIN_Y, SimConstantsScript.FIELD_MAX_Y)

	var to_aim: Vector2 = aim_point - p.position
	var dist_to_aim: float = to_aim.length()
	var max_step: float = minf(pursuit_speed * dt, rt.espelhamento_dist_remaining)
	var step_dist: float = minf(max_step, dist_to_aim)
	var time_used: float = 0.0
	if step_dist > eps and dist_to_aim > 1e-9:
		var step_dir: Vector2 = to_aim / dist_to_aim
		p.facing = step_dir
		p.position = p.position + step_dir * step_dist
		p.velocity = step_dir * pursuit_speed
		rt.espelhamento_dist_remaining = maxf(0.0, rt.espelhamento_dist_remaining - step_dist)
		time_used = step_dist / pursuit_speed
	else:
		p.velocity = Vector2.ZERO

	var target_idle: bool = (
		target_rt.state == _RunnerState.FINISHED
		or (target_rt.state == _RunnerState.PHASE1_DONE and target_rt.p2_order == null and phase2_trigger_released)
	)
	var finished: bool = false
	if rt.espelhamento_dist_remaining <= eps:
		finished = true
	elif rt.espelhamento_stopping_at_pass_point and p.position.distance_to(rt.espelhamento_stop_point) <= eps:
		finished = true
	elif not rt.espelhamento_stopping_at_pass_point and target_idle and p.position.distance_to(aim_point) <= eps:
		finished = true

	if finished:
		p.velocity = Vector2.ZERO
	return {"finished": finished, "time_used": time_used}


static func _resolve_jogo_de_corpo_contacts(
	_state: MatchStateScript,
	runtimes: Array[_AthleteRuntime],
	result: TurnResult,
	tick: int,
	tick_start: float,
	dt: float
) -> void:
	var eps: float = SimConstantsScript.EPSILON
	var count: int = runtimes.size()
	for i: int in range(count):
		var rt_a: _AthleteRuntime = runtimes[i]
		var pa: PlayerStateScript = rt_a.player
		for j: int in range(i + 1, count):
			var rt_b: _AthleteRuntime = runtimes[j]
			var pb: PlayerStateScript = rt_b.player
			if pa.team_id == pb.team_id:
				continue
			if not rt_a.active_jogo_de_corpo and not rt_b.active_jogo_de_corpo:
				continue
			if rt_a.jogo_de_corpo_resolved_ids.has(pb.player_id):
				continue
			if pa.has_ball or pb.has_ball:
				continue
			if rt_a.is_sliding or rt_b.is_sliding:
				continue

			var hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
				pa.prev_position,
				pa.position,
				pb.prev_position,
				pb.position,
				SkillEngineScript.JOGO_DE_CORPO_CONTACT_RADIUS
			)
			if not hit.hit:
				continue

			rt_a.jogo_de_corpo_resolved_ids[pb.player_id] = true
			rt_b.jogo_de_corpo_resolved_ids[pa.player_id] = true
			var t_hit: float = tick_start + hit.t * dt
			var fis_a: int = pa.fis + rt_a.active_fis_bonus
			var fis_b: int = pb.fis + rt_b.active_fis_bonus

			var pusher_rt: _AthleteRuntime = null
			var victim_rt: _AthleteRuntime = null
			var pusher_fis: int = 0
			var victim_fis: int = 0

			if rt_a.active_jogo_de_corpo and rt_b.active_jogo_de_corpo:
				if fis_a == fis_b:
					_emit_event(
						result,
						tick,
						t_hit,
						"jogo_de_corpo_tie",
						pa.player_id,
						pb.player_id,
						pa.position.lerp(pb.position, 0.5),
						{"fis_a": fis_a, "fis_b": fis_b}
					)
					continue
				elif fis_a > fis_b:
					pusher_rt = rt_a
					victim_rt = rt_b
					pusher_fis = fis_a
					victim_fis = fis_b
				else:
					pusher_rt = rt_b
					victim_rt = rt_a
					pusher_fis = fis_b
					victim_fis = fis_a
			elif rt_a.active_jogo_de_corpo:
				if fis_a >= fis_b:
					pusher_rt = rt_a
					victim_rt = rt_b
					pusher_fis = fis_a
					victim_fis = fis_b
				else:
					_emit_event(result, tick, t_hit, "jogo_de_corpo_resisted", pa.player_id, pb.player_id, pb.position, {"pusher_fis": fis_a, "victim_fis": fis_b})
					continue
			else:
				if fis_b >= fis_a:
					pusher_rt = rt_b
					victim_rt = rt_a
					pusher_fis = fis_b
					victim_fis = fis_a
				else:
					_emit_event(result, tick, t_hit, "jogo_de_corpo_resisted", pb.player_id, pa.player_id, pa.position, {"pusher_fis": fis_b, "victim_fis": fis_a})
					continue

			var pusher: PlayerStateScript = pusher_rt.player
			var victim: PlayerStateScript = victim_rt.player
			var run_dir: Vector2 = Vector2.RIGHT
			if pusher.velocity.length_squared() > 1e-8:
				run_dir = pusher.velocity.normalized()
			elif victim.velocity.length_squared() > 1e-8:
				run_dir = victim.velocity.normalized()
			elif pusher.facing.length_squared() > 1e-8:
				run_dir = pusher.facing.normalized()

			var perp: Vector2 = Vector2(-run_dir.y, run_dir.x)
			var p_at: Vector2 = pusher.prev_position.lerp(pusher.position, hit.t)
			var v_at: Vector2 = victim.prev_position.lerp(victim.position, hit.t)
			var away_dot: float = (v_at - p_at).dot(perp)
			var push_dir: Vector2 = perp if away_dot >= 0.0 else -perp

			var old_pos: Vector2 = victim.position
			var raw_pos: Vector2 = old_pos + push_dir * SkillEngineScript.JOGO_DE_CORPO_PUSH_DIST
			var clamped_pos: Vector2 = Vector2(
				clampf(raw_pos.x, SimConstantsScript.FIELD_MIN_X, SimConstantsScript.FIELD_MAX_X),
				clampf(raw_pos.y, SimConstantsScript.FIELD_MIN_Y, SimConstantsScript.FIELD_MAX_Y)
			)
			victim.position = clamped_pos
			victim.prev_position = clamped_pos
			var was_clamped: bool = raw_pos.distance_to(clamped_pos) > eps
			_emit_event(
				result,
				tick,
				t_hit,
				"jogo_de_corpo_push",
				pusher.player_id,
				victim.player_id,
				clamped_pos,
				{
					"from": old_pos,
					"to": clamped_pos,
					"push_dir": push_dir,
					"clamped": was_clamped,
					"pusher_fis": pusher_fis,
					"victim_fis": victim_fis,
				}
			)
