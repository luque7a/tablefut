extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const SimGeometryScript: GDScript = preload("res://core_sim/sim_geometry.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")

const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const TacticalOverlaysScript: GDScript = preload("res://client/tactical_overlays.gd")


func _make_match() -> MatchStateScript:
	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("W2_L", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("W2_R", SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	state.turn_seed = 777111
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	for i: int in range(1, 6):
		state.get_player(i).position = Vector2(2.0 + float(i), 0.0)
		state.get_player(6 + i).position = Vector2(20.0 - float(i), 12.0)
	state.get_player(0).position = Vector2(0.0, 6.0)
	state.get_player(6).position = Vector2(22.0, 6.0)
	return state


func _make_order(
	wps: Array[Vector2],
	action: int = SimConstantsScript.ActionType.NONE,
	target: Vector2 = Vector2.ZERO,
	target_id: int = -1,
	skill_id: String = "",
	skill_params: Dictionary = {}
) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign(wps)
	po.action_type = action
	po.action_target = target
	po.target_player_id = target_id
	po.skill_id = skill_id
	po.skill_params = skill_params.duplicate(true)
	return po


# ------------------------------------------------------------------------------
# 1. Arrancada (12 pts, cd = 3, +2 MOV, does NOT stack with Slide Tackle)
# ------------------------------------------------------------------------------
func test_wave2_arrancada_plus_2_mov_no_slide_stack_and_cooldown_n_plus_3() -> void:
	var state: MatchStateScript = _make_match()
	state.turn_number = 2
	var runner: PlayerStateScript = state.get_player(1)
	runner.position = Vector2(5.0, 6.0)
	runner.mov = 10 # base MOV = 4.0, slide max = 3.0; with Arrancada -> MOV = 6.0
	runner.equipped_skills.append("arrancada")
	runner.skill_available_turn["arrancada"] = 0

	# A. +2 MOV allows 6.0 total distance across Phase 1 + Phase 2
	var ord_ok: TurnOrdersScript = TurnOrdersScript.new()
	ord_ok.team_id = SimConstantsScript.TeamSide.LEFT
	ord_ok.set_phase1(1, _make_order([Vector2(9.0, 6.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "arrancada"))
	ord_ok.set_phase2(1, _make_order([Vector2(11.0, 6.0)]))
	var res_ok: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, ord_ok, TurnOrdersScript.new())
	assert_true(res_ok.valid, "Arrancada +2 MOV allows 6.0 total distance")
	assert_true(res_ok.has_event("skill_activated"), "Arrancada activated event emitted")
	assert_approx(runner.position.x, 11.0, "Runner moved 6.0 cells total")
	assert_eq(runner.skill_available_turn["arrancada"], 5, "Used turn 2 -> available turn 5 (N + 3)")

	# B. 6.5 total distance (> 4.0 + 2.0) rejected
	var state_over: MatchStateScript = _make_match()
	var r2: PlayerStateScript = state_over.get_player(1)
	r2.position = Vector2(5.0, 6.0)
	r2.mov = 10
	r2.equipped_skills.append("arrancada")
	var ord_over: TurnOrdersScript = TurnOrdersScript.new()
	ord_over.team_id = SimConstantsScript.TeamSide.LEFT
	ord_over.set_phase1(1, _make_order([Vector2(11.5, 6.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "arrancada"))
	var val_over: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state_over, ord_over)
	assert_true(not val_over.is_valid, "Exceeding MOV + 2 rejected")
	assert_true(val_over.has_error_code(CoreSimScript.ERR_MOV_BUDGET_EXCEEDED), "Returns ERR_MOV_BUDGET_EXCEEDED")

	# C. Slide tackle distance does NOT stack with Arrancada (MOV 10 slide max remains 3.0)
	var ord_slide: TurnOrdersScript = TurnOrdersScript.new()
	ord_slide.team_id = SimConstantsScript.TeamSide.LEFT
	ord_slide.set_phase1(1, _make_order([Vector2(8.5, 6.0)], SimConstantsScript.ActionType.SLIDE_TACKLE, Vector2.ZERO, -1, "arrancada"))
	var val_slide: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state_over, ord_slide)
	assert_true(not val_slide.is_valid, "Slide tackle cannot exceed base MOV - 1 even with Arrancada")
	assert_true(val_slide.has_error_code(CoreSimScript.ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED), "Returns ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED")


# ------------------------------------------------------------------------------
# 2. Lancamento Cirurgico (15 pts, cd = 4, +15% capped at 50% > 10c, radius 2 -> 1)
# ------------------------------------------------------------------------------
func test_wave2_lancamento_cirurgico_plus_15_cap_50_over_10_and_radius_2_to_1() -> void:
	# A. Verify exact 50% rigid cap above 10 cells even with PAS 20 (35% + 15% = 50%),
	#    radius reduced from 2 to 1, and ground comfortable ceiling stays 10 cells
	var rng: RandomNumberGenerator = MatchRulesScript.make_rng(12345)
	var res_extreme: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(
		20, Vector2(4.0, 6.0), Vector2(18.0, 6.0), true, rng, 0.15, 0.50, -1
	)
	assert_approx(res_extreme.exact_accuracy, 0.50, "PAS 20 at d=14: 35% + 15% = 50% rigid cap")
	assert_eq(res_extreme.dispersion_radius, 1, "Dispersion circle reduced from 2 to 1 cell above 10 cells")

	# Test hypothetical higher bonus to prove rigid 50% cap > 10 cells
	var res_capped: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(
		20, Vector2(4.0, 6.0), Vector2(18.0, 6.0), true, rng, 0.45, 0.50, -1
	)
	assert_approx(res_capped.exact_accuracy, 0.50, "Rigid cap strictly holds at 50% above 10 cells")

	# Medium distance (d=8 <= 10) gets +15% without 50% cap (PAS 20: 80% + 15% = 95%)
	var res_med: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(
		20, Vector2(4.0, 6.0), Vector2(12.0, 6.0), true, rng, 0.15, 0.50, -1
	)
	assert_approx(res_med.exact_accuracy, 0.95, "d=8 gets full +15% (80% -> 95%)")
	assert_eq(res_med.dispersion_radius, 1, "d=8 radius stays 1 (not reduced to 0)")

	# Ground pass > 10 cells (d=12) still deviates and is capped at 50% (ground ceiling 10 not expanded)
	var res_ground_long: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(
		20, Vector2(4.0, 6.0), Vector2(16.0, 6.0), false, rng, 0.15, 0.50, -1
	)
	assert_approx(res_ground_long.exact_accuracy, 0.50, "Ground pass > 10 cells capped at 50% (ceiling 10 not expanded)")
	assert_eq(res_ground_long.dispersion_radius, 1, "Ground pass > 10 cells radius reduced 2 -> 1")

	# B. Full simulation across seeds: every deviation with Lancamento Cirurgico lands in ring 1 (Chebyshev dist == 1)
	var saw_deviation: bool = false
	for s: int in range(1, 30):
		var st: MatchStateScript = _make_match()
		st.turn_number = 1
		st.turn_seed = 5000 + s
		var passer: PlayerStateScript = st.get_player(1)
		passer.position = Vector2(3.0, 6.0)
		passer.pas = 10
		passer.pot = 20
		passer.has_ball = true
		passer.equipped_skills.append("lancamento_cirurgico")
		st.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, passer.position)
		st.get_player(2).position = Vector2(17.0, 6.0) # d = 14 > 10

		var ord: TurnOrdersScript = TurnOrdersScript.new()
		ord.team_id = SimConstantsScript.TeamSide.LEFT
		ord.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_HIGH, Vector2(17.0, 6.0), 2, "lancamento_cirurgico"))
		var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(st, ord, TurnOrdersScript.new(), false)
		assert_true(res.valid, "Lancamento Cirurgico turn valid")
		assert_eq(passer.skill_available_turn["lancamento_cirurgico"], 5, "Cooldown N + 4")
		var dev_ev: CoreSimScript.SimEvent = res.get_first_event("pass_deviated")
		if dev_ev != null:
			saw_deviation = true
			assert_eq(int(dev_ev.meta["ring"]), 1, "Deviated extreme pass lands strictly in ring 1 (never ring 2)")
			var dx: int = abs(int(round(dev_ev.position.x)) - 17)
			var dy: int = abs(int(round(dev_ev.position.y)) - 6)
			assert_eq(maxi(dx, dy), 1, "Chebyshev deviation distance is 1")
	assert_true(saw_deviation, "At least one extreme pass deviated across 29 seeds to verify ring 1")


# ------------------------------------------------------------------------------
# 3. Passe de Trivela (15 pts, cd = 4, Bezier min(1.5, 0.25*d), sideline throw-in)
# ------------------------------------------------------------------------------
func test_wave2_passe_de_trivela_bezier_sagitta_interception_and_sideline_throw_in() -> void:
	# Verify sagitta formula min(1.5, 0.25 * d)
	var t_short: SkillEngineScript.TrajectorySpec = SkillEngineScript.build_passe_de_trivela_trajectory(Vector2(6.0, 6.0), Vector2(10.0, 6.0), 1)
	assert_approx(t_short.sagitta, 1.0, "d=4 -> sagitta=1.0")
	assert_approx(t_short.evaluate_bezier(0.5).y, 7.0, "Midpoint displaced +1.0")

	var t_long: SkillEngineScript.TrajectorySpec = SkillEngineScript.build_passe_de_trivela_trajectory(Vector2(4.0, 6.0), Vector2(12.0, 6.0), -1)
	assert_approx(t_long.sagitta, 1.5, "d=8 -> sagitta capped at 1.5")
	assert_approx(t_long.evaluate_bezier(0.5).y, 4.5, "Negative curve_side displaced -1.5")

	# A. Curves around opposing defender standing directly on the straight chord
	var state: MatchStateScript = _make_match()
	var passer: PlayerStateScript = state.get_player(1)
	passer.position = Vector2(6.0, 6.0)
	passer.pas = 20 # comfortable ground range = 10.0 >= d=8.0
	passer.pot = 15
	passer.has_ball = true
	passer.equipped_skills.append("passe_de_trivela")
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, passer.position)
	state.get_player(2).position = Vector2(14.0, 6.0) # d = 8.0, sagitta = 1.5
	state.get_player(7).position = Vector2(10.0, 6.0) # directly on straight line (radius <= 1.0 < 1.5)
	state.get_player(7).def = 5

	var ord: TurnOrdersScript = TurnOrdersScript.new()
	ord.team_id = SimConstantsScript.TeamSide.LEFT
	ord.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(14.0, 6.0), 2, "passe_de_trivela", {"curve_side": 1}))
	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, ord, TurnOrdersScript.new(), false)
	assert_true(res.valid, "Passe de Trivela valid")
	assert_true(not res.has_event("pass_intercepted"), "Curved Trivela bypasses straight-line defender")
	assert_true(res.has_event("pass_received"), "Teammate receives Trivela pass")
	assert_true(state.get_player(2).has_ball, "Receiver controls ball")
	assert_eq(passer.skill_available_turn["passe_de_trivela"], 5, "Cooldown N + 4")

	# B. Trivela arc crossing sideline y < -0.5 or y > 12.5 triggers throw-in!
	var state_out: MatchStateScript = _make_match()
	var p_out: PlayerStateScript = state_out.get_player(1)
	p_out.position = Vector2(6.0, 0.0) # along top sideline y=0
	p_out.pas = 10
	p_out.pot = 15
	p_out.has_ball = true
	p_out.equipped_skills.append("passe_de_trivela")
	state_out.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, p_out.position)
	state_out.get_player(2).position = Vector2(14.0, 0.0)

	var ord_out: TurnOrdersScript = TurnOrdersScript.new()
	ord_out.team_id = SimConstantsScript.TeamSide.LEFT
	# curve_side = -1 bends y toward -1.5 (< -0.5)
	ord_out.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(14.0, 0.0), 2, "passe_de_trivela", {"curve_side": -1}))
	var res_out: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_out, ord_out, TurnOrdersScript.new(), false)
	assert_true(res_out.ended_by_stoppage, "Trivela crossing y < -0.5 stops turn")
	assert_eq(res_out.stoppage_event, SimGeometryScript.BorderEvent.SIDELINE_TOP, "Top sideline border event")
	assert_eq(res_out.next_set_piece, SimConstantsScript.SetPieceType.THROW_IN, "Results in THROW_IN")
	assert_eq(res_out.next_set_piece_team, SimConstantsScript.TeamSide.RIGHT, "Throw-in awarded to opponent")


# ------------------------------------------------------------------------------
# 4. Passe em Profundidade (12 pts, cd = 4, +30% ground pass speed)
# ------------------------------------------------------------------------------
func test_wave2_passe_em_profundidade_plus_30_speed_and_ground_only() -> void:
	# A. Reject high pass
	var state_bad: MatchStateScript = _make_match()
	var pb: PlayerStateScript = state_bad.get_player(1)
	pb.position = Vector2(6.0, 6.0)
	pb.has_ball = true
	pb.equipped_skills.append("passe_em_profundidade")
	state_bad.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, pb.position)
	var ord_bad: TurnOrdersScript = TurnOrdersScript.new()
	ord_bad.team_id = SimConstantsScript.TeamSide.LEFT
	ord_bad.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_HIGH, Vector2(13.0, 6.0), 2, "passe_em_profundidade"))
	var val_bad: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state_bad, ord_bad)
	assert_true(not val_bad.is_valid, "High pass with Passe em Profundidade rejected")
	assert_true(val_bad.has_error_code(SkillEngineScript.ERR_SKILL_REQUIRES_GROUND_PASS), "Returns ERR_SKILL_REQUIRES_GROUND_PASS")

	# B. Baseline ground pass is intercepted by moving defender, while +30% speed beats him!
	# Passer at (6,6), receiver at (14,6), d=8, POT=10 -> base speed 9.0 (windup 0.28 + 4/9.0 = 0.724s at x=10)
	# +30% speed = 11.7 (windup 0.28 + 4/11.7 = 0.622s at x=10)
	# Defender (def=5 -> radius 1.0) starts at (10, 8.4), runs to (10, 6.0) at 2.0 c/s:
	# Reaches interception edge y=7.0 at t = 1.4/2.0 = 0.70s -> intercepts normal (0.724s), misses +30% (0.622s)!
	var state_slow: MatchStateScript = _make_match()
	state_slow.get_player(1).position = Vector2(6.0, 6.0)
	state_slow.get_player(1).pas = 20
	state_slow.get_player(1).pot = 10
	state_slow.get_player(1).has_ball = true
	state_slow.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(6.0, 6.0))
	state_slow.get_player(2).position = Vector2(14.0, 6.0)
	state_slow.get_player(7).position = Vector2(10.0, 8.4)
	state_slow.get_player(7).def = 5

	var l_slow: TurnOrdersScript = TurnOrdersScript.new()
	l_slow.team_id = SimConstantsScript.TeamSide.LEFT
	l_slow.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(14.0, 6.0), 2))
	var r_slow: TurnOrdersScript = TurnOrdersScript.new()
	r_slow.team_id = SimConstantsScript.TeamSide.RIGHT
	r_slow.set_phase1(7, _make_order([Vector2(10.0, 6.0)]))
	var res_slow: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_slow, l_slow, r_slow, false)
	assert_true(res_slow.has_event("pass_intercepted"), "Normal speed ground pass intercepted by moving defender")

	var state_fast: MatchStateScript = _make_match()
	var pf: PlayerStateScript = state_fast.get_player(1)
	pf.position = Vector2(6.0, 6.0)
	pf.pas = 20
	pf.pot = 10
	pf.has_ball = true
	pf.equipped_skills.append("passe_em_profundidade")
	state_fast.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, pf.position)
	state_fast.get_player(2).position = Vector2(14.0, 6.0)
	state_fast.get_player(7).position = Vector2(10.0, 8.4)
	state_fast.get_player(7).def = 5

	var l_fast: TurnOrdersScript = TurnOrdersScript.new()
	l_fast.team_id = SimConstantsScript.TeamSide.LEFT
	l_fast.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(14.0, 6.0), 2, "passe_em_profundidade"))
	var r_fast: TurnOrdersScript = TurnOrdersScript.new()
	r_fast.team_id = SimConstantsScript.TeamSide.RIGHT
	r_fast.set_phase1(7, _make_order([Vector2(10.0, 6.0)]))
	var res_fast: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_fast, l_fast, r_fast, false)
	var launch_ev: CoreSimScript.SimEvent = res_fast.get_first_event("ball_launched")
	assert_approx(float(launch_ev.meta["speed"]), 9.0 * 1.30, "Ball speed boosted +30% (9.0 -> 11.7)")
	assert_true(not res_fast.has_event("pass_intercepted"), "+30% pass beats closing defender")
	assert_true(res_fast.has_event("pass_received"), "Receiver collects through pass")
	assert_eq(pf.skill_available_turn["passe_em_profundidade"], 5, "Cooldown N + 4")


# ------------------------------------------------------------------------------
# 5. Toca e Passa (14 pts, cd = 4, Pure RMB exception during flight + 2 MOV)
# ------------------------------------------------------------------------------
func test_wave2_toca_e_passa_immediate_rmb_during_flight_and_plus_2_mov() -> void:
	# A. Reject if placed in Phase 2 instead of Phase 1
	var state_bad: MatchStateScript = _make_match()
	var p_bad: PlayerStateScript = state_bad.get_player(1)
	p_bad.position = Vector2(6.0, 6.0)
	p_bad.has_ball = true
	p_bad.equipped_skills.append("toca_e_passa")
	state_bad.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, p_bad.position)
	var ord_bad: TurnOrdersScript = TurnOrdersScript.new()
	ord_bad.team_id = SimConstantsScript.TeamSide.LEFT
	ord_bad.set_phase2(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(12.0, 6.0), 2, "toca_e_passa"))
	var val_bad: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state_bad, ord_bad)
	assert_true(not val_bad.is_valid, "Toca e Passa rejected on Phase 2")
	assert_true(val_bad.has_error_code(SkillEngineScript.ERR_SKILL_REQUIRES_PHASE1_GROUND_PASS), "Returns ERR_SKILL_REQUIRES_PHASE1_GROUND_PASS")

	# B. Passer releases RMB immediately after 0.28s wind-up while ball is still in flight (~1.33s flight for d=8, POT=0 -> 6.0 c/s),
	#    with +2 extra MOV (MOV 10: 4.0 + 2.0 = 6.0 cells!)
	var state: MatchStateScript = _make_match()
	var passer: PlayerStateScript = state.get_player(1)
	passer.position = Vector2(5.0, 6.0)
	passer.mov = 10 # base 4.0 + 2.0 = 6.0
	passer.pas = 20
	passer.pot = 7 # pass speed 8.1 c/s (max 8.1c) -> d=8 takes ~0.99s after 0.28s windup
	passer.has_ball = true
	passer.equipped_skills.append("toca_e_passa")
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, passer.position)
	state.get_player(2).position = Vector2(13.0, 6.0)

	var ord: TurnOrdersScript = TurnOrdersScript.new()
	ord.team_id = SimConstantsScript.TeamSide.LEFT
	ord.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(13.0, 6.0), 2, "toca_e_passa"))
	ord.set_phase2(1, _make_order([Vector2(11.0, 6.0)])) # 6.0 cells (> base 4.0, uses +2 from Toca e Passa)
	ord.set_phase2(2, _make_order([Vector2(15.0, 6.0)]))

	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, ord, TurnOrdersScript.new(), false)
	assert_true(res.valid, "Toca e Passa with +2 MOV valid")
	assert_true(res.has_event("toca_e_passa_released"), "Emits toca_e_passa_released at windup end")

	var rel_ev: CoreSimScript.SimEvent = res.get_first_event("toca_e_passa_released")
	assert_true(rel_ev.time < 0.35, "Passer released right after 0.28s wind-up")
	assert_true(rel_ev.time < res.phase2_trigger_time - 0.80, "Passer starts Phase 2 run long before global Phase 2 trigger (during ball flight!)")
	assert_approx(passer.position.x, 11.0, "Passer completed full +2 bonus run (6.0 cells)")
	assert_approx(state.get_player(2).position.x, 15.0, "Receiver waited for ball then completed Phase 2")
	assert_eq(passer.skill_available_turn["toca_e_passa"], 5, "Cooldown N + 4")


# ------------------------------------------------------------------------------
# 6. HUD Aiming (Q/W/E + F Trivela Curve) & Overlays (50% cap, r=1, Trivela arc)
# ------------------------------------------------------------------------------
func test_wave2_hud_qwe_controls_curve_toggle_and_overlay_projection() -> void:
	var state: MatchStateScript = _make_match()
	var p1: PlayerStateScript = state.get_player(1)
	p1.position = Vector2(4.0, 6.0)
	p1.mov = 10
	p1.pas = 20
	p1.has_ball = true
	p1.equipped_skills.assign(["arrancada", "lancamento_cirurgico", "passe_de_trivela"] as Array[String])
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, p1.position)
	state.get_player(2).position = Vector2(17.0, 6.0) # d = 13 > 10

	var pv: PitchViewScript = PitchViewScript.new()
	var rig: CameraRigScript = CameraRigScript.new()
	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, rig)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	ic.handle_primary_click(Vector2(4.0, 6.0))
	assert_eq(ic.selected_player_id, 1, "Selected player 1")

	# Q activates immediate Arrancada -> allows 6.0 cell move
	var key_q: InputEventKey = InputEventKey.new()
	key_q.keycode = KEY_Q
	key_q.pressed = true
	ic.handle_key_event(key_q)
	assert_eq(ic.current_orders.get_phase1(1).skill_id, "arrancada", "Q attached immediate Arrancada")
	ic.handle_primary_click(Vector2(10.0, 6.0)) # 6.0 cells!
	assert_eq(ic.current_orders.get_phase1(1).waypoints.size(), 1, "Arrancada allows 6.0 cell waypoint in HUD")

	# Reset orders and test W (Lancamento Cirurgico) -> click teammate at (17,6) -> overlay shows 50% cap & r=1
	ic.current_orders.clear_player(1)
	p1.position = Vector2(4.0, 6.0)
	var key_w: InputEventKey = InputEventKey.new()
	key_w.keycode = KEY_W
	key_w.pressed = true
	ic.handle_key_event(key_w)
	assert_eq(ic.armed_skill_id, "lancamento_cirurgico", "W armed Lancamento Cirurgico")
	assert_true(ic.high_pass_mode, "Lancamento Cirurgico defaults to high pass mode")
	ic.handle_primary_click(Vector2(17.0, 6.0))

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	var ov_lanc: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var disp_lanc: Dictionary = ov_lanc["dispersion"] as Dictionary
	assert_eq(str(disp_lanc["skill_id"]), "lancamento_cirurgico", "Overlay tracks lancamento_cirurgico")
	assert_approx(float(disp_lanc["exact_accuracy"]), 0.50, "Overlay projects 50% cap above 10 cells")
	assert_eq(int(disp_lanc["dispersion_radius"]), 1, "Overlay projects reduced dispersion radius 1")

	# E arms Passe de Trivela, F toggles curve side, click teammate -> overlay draws curved arc
	ic.current_orders.clear_player(1)
	var key_e: InputEventKey = InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	ic.handle_key_event(key_e)
	assert_eq(ic.armed_skill_id, "passe_de_trivela", "E armed Passe de Trivela")

	var key_f: InputEventKey = InputEventKey.new()
	key_f.keycode = KEY_F
	key_f.pressed = true
	ic.handle_key_event(key_f)
	assert_eq(ic.skill_curve_side, -1, "F toggled Trivela curve side to -1")

	ic.handle_primary_click(Vector2(17.0, 6.0))
	var triv_po: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_eq(triv_po.action_type, SimConstantsScript.ActionType.PASS_LOW, "Trivela forces PASS_LOW")
	assert_eq(triv_po.skill_id, "passe_de_trivela", "Trivela skill_id attached")
	assert_eq(int(triv_po.skill_params.get("curve_side", 0)), -1, "Trivela curve_side saved")

	var ov_triv: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var disp_triv: Dictionary = ov_triv["dispersion"] as Dictionary
	assert_true(bool(disp_triv["is_curved"]), "Overlay detects curved Trivela")
	assert_approx(float(disp_triv["sagitta"]), 1.5, "Trivela sagitta capped at 1.5")

	ov.free()
	ic.free()
	rig.free()
	pv.free()
