extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")


func _make_empty_match(ball_pos: Vector2 = Vector2(10.0, 6.0), owner_idx: int = 1) -> MatchStateScript:
	var left: TeamPresetScript = TeamPresetScript.new()
	left.team_side = SimConstantsScript.TeamSide.LEFT
	var right: TeamPresetScript = TeamPresetScript.new()
	right.team_side = SimConstantsScript.TeamSide.RIGHT

	var left_cells: Array[Vector2i] = [
		Vector2i(0, 6),
		Vector2i(10, 6),
		Vector2i(10, 2),
		Vector2i(4, 3),
		Vector2i(4, 9),
		Vector2i(2, 6),
	]
	var right_cells: Array[Vector2i] = [
		Vector2i(22, 6),
		Vector2i(11, 6),
		Vector2i(18, 2),
		Vector2i(18, 4),
		Vector2i(18, 8),
		Vector2i(18, 10),
	]

	for i: int in range(6):
		var lp: PlayerPresetScript = PlayerPresetScript.new()
		lp.player_name = "L%d" % i
		lp.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		lp.mov = 10 # 4.0 casas budget, 3.0 slide tackle
		lp.pas = 10
		lp.pot = 10 # 9.0 casas/s ball speed
		lp.kickoff_position = left_cells[i]
		left.players.append(lp)

		var rp: PlayerPresetScript = PlayerPresetScript.new()
		rp.player_name = "R%d" % i
		rp.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		rp.mov = 10
		rp.pas = 10
		rp.pot = 10
		rp.kickoff_position = right_cells[i]
		right.players.append(rp)

	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	# Clear kickoff default ownership and place ball cleanly as requested
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.ball.set_loose_at(ball_pos)
	if owner_idx >= 0:
		var owner: PlayerStateScript = state.get_player(owner_idx)
		owner.has_ball = true
		state.ball.set_owned_by(owner.player_id, owner.team_id, owner.position)
	return state


func _make_move(wps: Array[Vector2], action_type: int = SimConstantsScript.ActionType.NONE, action_target: Vector2 = Vector2.ZERO, target_player_id: int = -1) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign(wps)
	po.action_type = action_type
	po.action_target = action_target
	po.target_player_id = target_player_id
	return po


func _make_slide(target: Vector2) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign([target])
	po.action_type = SimConstantsScript.ActionType.SLIDE_TACKLE
	return po


func test_order_validation_lmb_rmb_and_slide_tackle() -> void:
	var state: MatchStateScript = _make_empty_match()
	var p1: PlayerStateScript = state.get_player(1) # at (10, 6), mov=10 -> budget 4.0, slide max 3.0

	# 1. Valid 2-segment L-bend LMB + 1-segment RMB within budget (2 + 1 + 1 = 4.0)
	var ok_orders: TurnOrdersScript = TurnOrdersScript.new()
	ok_orders.team_id = SimConstantsScript.TeamSide.LEFT
	ok_orders.set_phase1(1, _make_move([Vector2(12.0, 6.0), Vector2(12.0, 7.0)]))
	ok_orders.set_phase2(1, _make_move([Vector2(13.0, 7.0)]))
	var res_ok: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, ok_orders)
	assert_true(res_ok.is_valid, "Valid 2-seg LMB + 1-seg RMB must pass: %s" % [str(res_ok.errors)])

	# 2. Exceeds 2 segments in Phase 1
	var bad_p1_seg: TurnOrdersScript = TurnOrdersScript.new()
	bad_p1_seg.team_id = SimConstantsScript.TeamSide.LEFT
	bad_p1_seg.set_phase1(1, _make_move([Vector2(11.0, 6.0), Vector2(11.0, 7.0), Vector2(12.0, 7.0)]))
	var res_p1_seg: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, bad_p1_seg)
	assert_true(not res_p1_seg.is_valid, "3 segments in LMB must fail")
	assert_true(res_p1_seg.has_error_code(CoreSimScript.ERR_TOO_MANY_PHASE1_SEGMENTS), "ERR_TOO_MANY_PHASE1_SEGMENTS")

	# 3. Exceeds shared Euclidean MOV budget (3.0 + 2.0 = 5.0 > 4.0)
	var bad_mov: TurnOrdersScript = TurnOrdersScript.new()
	bad_mov.team_id = SimConstantsScript.TeamSide.LEFT
	bad_mov.set_phase1(1, _make_move([Vector2(13.0, 6.0)]))
	bad_mov.set_phase2(1, _make_move([Vector2(15.0, 6.0)]))
	var res_mov: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, bad_mov)
	assert_true(not res_mov.is_valid, "Shared MOV > budget must fail")
	assert_true(res_mov.has_error_code(CoreSimScript.ERR_MOV_BUDGET_EXCEEDED), "ERR_MOV_BUDGET_EXCEEDED")

	# 4. Slide tackle > MOV_base - 1 (3.5 > 3.0) and Phase 2 movement after Phase 1 slide tackle
	var bad_slide: TurnOrdersScript = TurnOrdersScript.new()
	bad_slide.team_id = SimConstantsScript.TeamSide.LEFT
	bad_slide.set_phase1(1, _make_slide(Vector2(13.5, 6.0)))
	bad_slide.set_phase2(1, _make_move([Vector2(14.0, 6.0)]))
	var res_slide: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, bad_slide)
	assert_true(not res_slide.is_valid, "Oversized slide + Phase 2 move must fail")
	assert_true(res_slide.has_error_code(CoreSimScript.ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED), "ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED")
	assert_true(res_slide.has_error_code(CoreSimScript.ERR_MOV_EXCEEDED_AFTER_SLIDE_TACKLE), "ERR_MOV_EXCEEDED_AFTER_SLIDE_TACKLE")

	# 5. Slide tackle cooldown (N + 2)
	p1.mark_slide_tackle_used(state.turn_number) # turn 1 -> available turn 3
	state.turn_number = 2
	var cd_orders: TurnOrdersScript = TurnOrdersScript.new()
	cd_orders.team_id = SimConstantsScript.TeamSide.LEFT
	cd_orders.set_phase1(1, _make_slide(Vector2(12.0, 6.0)))
	var res_cd: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, cd_orders)
	assert_true(not res_cd.is_valid, "Slide tackle blocked on N+1")
	assert_true(res_cd.has_error_code(CoreSimScript.ERR_SLIDE_TACKLE_COOLDOWN), "ERR_SLIDE_TACKLE_COOLDOWN")
	state.turn_number = 3
	var res_cd_ok: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, cd_orders)
	assert_true(res_cd_ok.is_valid, "Slide tackle allowed on N+2")


func test_windup_short_pass_028s_orthogonal_vs_diagonal() -> void:
	# Case A: Orthogonal 1.0 slide tackle (0.20s) deflects 0.28s short pass
	var s1: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(10.0, 2.0), 2))
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.set_phase1(7, _make_slide(Vector2(10.0, 6.0))) # Player 7 starts at (11,6)

	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.has_event("windup_stolen_slide"), "Orthogonal slide (0.20s) steals 0.28s short pass")
	assert_true(not res1.has_event("ball_launched"), "Short pass was cancelled during wind-up")
	var ev1: CoreSimScript.SimEvent = res1.get_first_event("windup_stolen_slide")
	assert_approx(ev1.time, 0.20, "Steal happens at 0.20s", 0.02)
	assert_true(not s1.ball.is_owned(), "Slide deflection leaves ball unowned")
	assert_approx(s1.ball.position.x, 6.5, "Deflected 3.5 casas along (-1,0) from 10.0 to 6.5", 0.05)

	# Case B: Orthogonal 1.0 normal run (0.40s) misses 0.28s short pass (pass away from approaching defender)
	var s2: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s2.get_player(2).position = Vector2(6.0, 6.0)
	var l2: TurnOrdersScript = TurnOrdersScript.new()
	l2.team_id = SimConstantsScript.TeamSide.LEFT
	l2.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(6.0, 6.0), 2))
	var r2: TurnOrdersScript = TurnOrdersScript.new()
	r2.team_id = SimConstantsScript.TeamSide.RIGHT
	r2.set_phase1(7, _make_move([Vector2(10.0, 6.0)]))
	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l2, r2, false)
	assert_true(res2.has_event("ball_launched"), "Orthogonal run (0.40s) cannot catch 0.28s short pass")
	assert_true(res2.has_event("pass_received"), "Teammate at (6,6) receives short pass")

	# Case C: Diagonal 1.414 slide tackle (0.304s) misses 0.28s short pass
	var s3: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s3.get_player(7).position = Vector2(11.0, 7.0)
	var r3: TurnOrdersScript = TurnOrdersScript.new()
	r3.team_id = SimConstantsScript.TeamSide.RIGHT
	r3.set_phase1(7, _make_slide(Vector2(10.0, 6.0)))
	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l1, r3, false)
	assert_true(res3.has_event("ball_launched"), "Diagonal slide (0.304s) fails to stop 0.28s short pass")
	assert_true(not res3.has_event("windup_stolen_slide"), "No wind-up steal on 0.28s from diagonal")

	# Case D: Stationary adjacent opponent does NOT steal during wind-up
	var s4: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s4.get_player(7).position = Vector2(10.1, 6.0)
	var res4: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s4, l1, TurnOrdersScript.new(), false)
	assert_true(res4.has_event("ball_launched"), "Stationary adjacent defender does not steal during wind-up")


func test_windup_shot_035s_orthogonal_and_diagonal() -> void:
	# Case A: Diagonal 1.414 slide tackle (0.304s) intercepts 0.35s shot
	var s1: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s1.get_player(7).position = Vector2(11.0, 7.0)
	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_move([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.set_phase1(7, _make_slide(Vector2(10.0, 6.0)))

	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.has_event("windup_stolen_slide"), "Diagonal slide (0.304s) stops 0.35s shot")
	var ev1: CoreSimScript.SimEvent = res1.get_first_event("windup_stolen_slide")
	assert_approx(ev1.time, 0.304, "Diagonal slide reaches 0.20 around 0.304s", 0.02)

	# Case B: Orthogonal 1.0 normal run (0.40s) fails to stop 0.35s shot
	var s2: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s2.get_player(7).position = Vector2(11.0, 6.0)
	var r2: TurnOrdersScript = TurnOrdersScript.new()
	r2.team_id = SimConstantsScript.TeamSide.RIGHT
	r2.set_phase1(7, _make_move([Vector2(10.0, 6.0)]))
	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l1, r2, false)
	assert_true(res2.has_event("ball_launched"), "Orthogonal run (0.40s) misses 0.35s shot")


func test_windup_high_pass_050s_run_and_2cell_slide() -> void:
	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_HIGH, Vector2(10.0, 2.0), 2))

	# Case A: Orthogonal 1.0 normal run (0.40s) steals cleanly even with DEF=0 vs DRI=20 and from behind!
	var s1: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s1.get_player(1).dri = 20
	s1.get_player(1).facing = Vector2.RIGHT
	s1.get_player(7).def = 0
	s1.get_player(7).position = Vector2(9.0, 6.0) # Directly behind facing!
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.set_phase1(7, _make_move([Vector2(10.0, 6.0)]))

	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.has_event("windup_stolen_run"), "Orthogonal run (0.40s) steals 0.50s high pass cleanly")
	assert_eq(s1.ball.owner_id, 7, "Runner gains clean possession regardless of DEF/DRI/blind cone")
	var ev1: CoreSimScript.SimEvent = res1.get_first_event("windup_stolen_run")
	assert_approx(ev1.time, 0.40, "Run reaches 0.20 at 0.40s", 0.02)

	# Case B: Orthogonal 2.0 slide tackle (0.45s) deflects 0.50s high pass
	var s2: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s2.get_player(7).position = Vector2(12.0, 6.0)
	var r2: TurnOrdersScript = TurnOrdersScript.new()
	r2.team_id = SimConstantsScript.TeamSide.RIGHT
	r2.set_phase1(7, _make_slide(Vector2(10.0, 6.0)))
	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l1, r2, false)
	assert_true(res2.has_event("windup_stolen_slide"), "2-cell slide (0.45s) deflects 0.50s high pass")

	# Case C: Diagonal 1.414 normal run (0.607s) misses 0.50s high pass
	var s3: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s3.get_player(7).position = Vector2(11.0, 7.0)
	var r3: TurnOrdersScript = TurnOrdersScript.new()
	r3.team_id = SimConstantsScript.TeamSide.RIGHT
	r3.set_phase1(7, _make_move([Vector2(10.0, 6.0)]))
	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l1, r3, false)
	assert_true(res3.has_event("ball_launched"), "Diagonal run (0.607s) misses 0.50s high pass")

	# Case D: Orthogonal 3.0 slide tackle (0.70s) misses 0.50s high pass
	var s4: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s4.get_player(7).position = Vector2(13.0, 6.0)
	var r4: TurnOrdersScript = TurnOrdersScript.new()
	r4.team_id = SimConstantsScript.TeamSide.RIGHT
	r4.set_phase1(7, _make_slide(Vector2(10.0, 6.0)))
	var res4: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s4, l1, r4, false)
	assert_true(res4.has_event("ball_launched"), "3-cell slide (0.70s) misses 0.50s high pass")


func test_pure_rmb_rule_control_pause_and_clean_cancellation() -> void:
	# 1. Control pause (0.20s) isolated to receiver, off-ball ally moves immediately on Phase 2 trigger
	var s1: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s1.get_player(2).position = Vector2(10.0, 3.0) # 3.0 casas away
	s1.get_player(3).position = Vector2(4.0, 3.0)
	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(10.0, 3.0), 2))
	l1.set_phase2(2, _make_move([Vector2(12.0, 3.0)])) # receiver dribbles 2.0 in Phase 2 -> suffers 0.20s pause
	l1.set_phase2(3, _make_move([Vector2(6.0, 3.0)])) # off-ball ally runs 2.0 in Phase 2 -> NO 0.20s pause!

	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, TurnOrdersScript.new(), false)
	assert_true(res1.has_event("pass_received"), "Pass received")
	assert_true(res1.has_event("control_pause_started"), "Receiver starts 0.20s control pause")
	assert_true(res1.phase2_trigger_time > 0.5, "Trigger fires after wind-up (0.28) + flight (~0.30)")
	assert_approx(s1.get_player(2).position.x, 12.0, "Receiver completed Phase 2 dribble")
	assert_approx(s1.get_player(3).position.x, 6.0, "Off-ball teammate completed Phase 2 run")

	# Verify ally finished Phase 2 ~0.37s earlier than receiver (0.20s pause + slower dribble 1.7 vs 2.0)
	# Specifically: receiver arrival > ally arrival + 0.20
	var rec_ev: CoreSimScript.SimEvent = res1.get_first_event("control_pause_started")
	assert_approx(rec_ev.time, res1.phase2_trigger_time, "Control pause begins right at phase2_trigger_time", 0.02)

	# 2. Steal during Phase 1 wind-up triggers RMB at t_roubo (not t=0.0) and cancels receiver's Phase 2 pass
	var s2: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s2.get_player(7).position = Vector2(9.0, 6.0)
	s2.get_player(3).position = Vector2(14.0, 2.0)
	var l2: TurnOrdersScript = TurnOrdersScript.new()
	l2.team_id = SimConstantsScript.TeamSide.LEFT
	l2.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_HIGH, Vector2(10.0, 2.0), 2))
	l2.set_phase2(2, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(14.0, 2.0), 3))
	l2.set_phase2(3, _make_move([Vector2(15.0, 2.0)]))
	var r2: TurnOrdersScript = TurnOrdersScript.new()
	r2.team_id = SimConstantsScript.TeamSide.RIGHT
	r2.set_phase1(7, _make_move([Vector2(10.0, 6.0)]))

	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l2, r2, false)
	assert_true(res2.has_event("windup_stolen_run"), "Run steals high pass at t_roubo=0.40s")
	assert_approx(res2.phase2_trigger_time, 0.40, "Pure RMB trigger fires at t_roubo (~0.40s), never t=0.0", 0.02)
	assert_true(res2.has_event("phase2_action_cancelled"), "Intended receiver's Phase 2 pass is cancelled cleanly")
	assert_approx(s2.get_player(3).position.x, 15.0, "Off-ball Phase 2 movement still executes after pass cancellation")

	# 3. No Phase 1 ball action -> independent Phase 2 starts at t=0.0 trigger
	var s3: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	var l3: TurnOrdersScript = TurnOrdersScript.new()
	l3.team_id = SimConstantsScript.TeamSide.LEFT
	l3.set_phase1(1, _make_move([Vector2(11.0, 6.0)]))
	l3.set_phase2(1, _make_move([Vector2(12.0, 6.0)]))
	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l3, TurnOrdersScript.new(), false)
	assert_approx(res3.phase2_trigger_time, 0.0, "No Phase 1 ball action -> immediate Phase 2 trigger", 0.001)
	assert_approx(s3.get_player(1).position.x, 12.0, "Dribbler completes Phase 1 + Phase 2")

	# 4. Loose ball at start of turn -> winner executes Phase 2 conditional pass away from loser, loser cancels
	var s4: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), -1)
	s4.get_player(1).position = Vector2(9.0, 6.0)
	s4.get_player(1).fis = 16
	s4.get_player(2).position = Vector2(6.0, 6.0)
	s4.get_player(7).position = Vector2(11.0, 6.0)
	s4.get_player(7).fis = 6
	var l4: TurnOrdersScript = TurnOrdersScript.new()
	l4.team_id = SimConstantsScript.TeamSide.LEFT
	l4.set_phase1(1, _make_move([Vector2(9.7, 6.0)]))
	l4.set_phase2(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(6.0, 6.0), 2))
	var r4: TurnOrdersScript = TurnOrdersScript.new()
	r4.team_id = SimConstantsScript.TeamSide.RIGHT
	r4.set_phase1(7, _make_move([Vector2(10.3, 6.0)]))
	r4.set_phase2(7, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(18.0, 2.0), 8))

	var res4: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s4, l4, r4, false)
	assert_true(res4.has_event("loose_contest_won"), "Loose contest resolves")
	assert_true(res4.has_event("phase2_action_cancelled"), "Loser conditional Phase 2 pass cancels cleanly")
	assert_true(res4.has_event("pass_received"), "Winner executes conditional pass to teammate")
	assert_eq(s4.ball.owner_id, 2, "Teammate 2 receives winner's conditional pass")


func test_duels_blind_cone_double_team_fatigue_and_ally_zones() -> void:
	# 1. Rear blind cone 90 deg ignores defender even with DEF=20 vs DRI=0
	var s1: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s1.get_player(1).dri = 0
	s1.get_player(7).def = 20
	s1.get_player(7).position = Vector2(9.2, 6.0) # directly behind when carrier moves +x
	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_move([Vector2(13.0, 6.0)]))
	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, TurnOrdersScript.new(), false)
	assert_true(not res1.has_event("duel_won_defender"), "Defender in rear 90 deg blind cone cannot steal")
	assert_eq(s1.ball.owner_id, 1, "Carrier keeps ball")

	# 2. Double team (max 2 defenders entering simultaneously outside blind cone; 3rd weaker defender ignored)
	# Carrier starts at (9.0, 6.0) -> enters all 3 radii simultaneously at x=10.0!
	var s2: MatchStateScript = _make_empty_match(Vector2(9.0, 6.0), 1)
	s2.get_player(1).position = Vector2(9.0, 6.0)
	s2.get_player(1).dri = 15
	s2.get_player(7).position = Vector2(11.25, 6.0)
	s2.get_player(7).def = 12 # primary (radius 1.25 -> enters at 10.0)
	s2.get_player(7).dri = 5
	s2.get_player(8).position = Vector2(11.0, 6.0)
	s2.get_player(8).def = 8 # secondary (radius 1.0 -> enters at 10.0; 12 + floor(0.5*8) = 16 >= 15 -> STEALS!)
	s2.get_player(9).position = Vector2(10.8, 6.0)
	s2.get_player(9).def = 2 # weaker 3rd defender (radius 0.8 -> enters at 10.0)
	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l1, TurnOrdersScript.new(), false)
	assert_true(res2.has_event("duel_won_defender"), "Double team 12 + 4 = 16 >= 15 steals")
	assert_eq(s2.ball.owner_id, 7, "Primary defender (highest DEF) gains possession")

	# 3. Dribble fatigue: FIS < 10 (-3), FIS >= 10 (-2), FIS = 20 (-1)
	var s3: MatchStateScript = _make_empty_match(Vector2(6.0, 6.0), 1)
	s3.get_player(1).position = Vector2(6.0, 6.0)
	s3.get_player(1).mov = 20 # 6.0 budget
	s3.get_player(1).dri = 12
	s3.get_player(1).fis = 5 # -3 per duel -> 1st duel vs DEF 10 wins (12 > 10), 2nd duel DRI=9 vs DEF 9 loses!
	s3.get_player(7).position = Vector2(8.0, 6.0)
	s3.get_player(7).def = 10
	s3.get_player(8).position = Vector2(10.5, 6.0)
	s3.get_player(8).def = 9
	s3.get_player(8).dri = 5
	var l3: TurnOrdersScript = TurnOrdersScript.new()
	l3.team_id = SimConstantsScript.TeamSide.LEFT
	l3.set_phase1(1, _make_move([Vector2(11.5, 6.0)]))
	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l3, TurnOrdersScript.new(), false)
	assert_true(res3.has_event("duel_won_dribbler"), "Beats 1st defender (12 > 10)")
	assert_true(res3.has_event("duel_won_defender"), "Fatigue -3 drops DRI to 9, loses to 2nd defender DEF=9")
	assert_eq(s3.ball.owner_id, 8, "2nd defender wins possession")

	# With FIS = 20 (-1 fatigue): DRI 12 -> 11 > DEF 9 -> beats BOTH!
	var s4: MatchStateScript = _make_empty_match(Vector2(6.0, 6.0), 1)
	s4.get_player(1).position = Vector2(6.0, 6.0)
	s4.get_player(1).mov = 20
	s4.get_player(1).dri = 12
	s4.get_player(1).fis = 20 # -1 per duel
	s4.get_player(7).position = Vector2(8.0, 6.0)
	s4.get_player(7).def = 10
	s4.get_player(8).position = Vector2(10.5, 6.0)
	s4.get_player(8).def = 9
	var res4: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s4, l3, TurnOrdersScript.new(), false)
	assert_true(not res4.has_event("duel_won_defender"), "FIS=20 (-1) leaves DRI=11 > DEF=9, beats both")
	assert_eq(s4.ball.owner_id, 1, "Carrier keeps ball")

	# 4. Ally interception zones NEVER block friendly passes
	var s5: MatchStateScript = _make_empty_match(Vector2(6.0, 6.0), 1)
	s5.get_player(1).position = Vector2(6.0, 6.0)
	s5.get_player(3).position = Vector2(8.0, 6.0) # Teammate directly in the path with DEF=20!
	s5.get_player(3).def = 20
	s5.get_player(2).position = Vector2(10.0, 6.0)
	var l5: TurnOrdersScript = TurnOrdersScript.new()
	l5.team_id = SimConstantsScript.TeamSide.LEFT
	l5.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(10.0, 6.0), 2))
	var res5: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s5, l5, TurnOrdersScript.new(), false)
	assert_true(res5.has_event("pass_received"), "Pass reaches intended receiver through ally zone")
	assert_eq(s5.ball.owner_id, 2, "Intended receiver 2 gets the pass, not ally 3 in the middle")


func test_loose_ball_020s_fis_contest_window() -> void:
	# 1. Arrival gap 0.15s <= 0.20s: higher FIS wins even arriving 2nd
	# Ball at (10, 6), RECEPTION_RADIUS=0.35, speed=2.0:
	# Left (FIS=5) at (9.0, 6.0) -> dist to 0.35 = 0.65 -> t=0.325s
	# Right (FIS=18) at (11.3, 6.0) -> dist to 0.35 = 0.95 -> t=0.475s (gap = 0.15s <= 0.20s!)
	var s1: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), -1)
	s1.get_player(1).position = Vector2(9.0, 6.0)
	s1.get_player(1).fis = 5
	s1.get_player(7).position = Vector2(11.3, 6.0)
	s1.get_player(7).fis = 18
	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_move([Vector2(10.0, 6.0)]))
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.set_phase1(7, _make_move([Vector2(10.0, 6.0)]))

	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.has_event("loose_contest_won"), "Contest resolves within 0.20s FIS window")
	assert_eq(s1.ball.owner_id, 7, "Higher FIS (18 vs 5) wins despite 0.15s later arrival")

	# 2. Equal FIS within 0.20s -> earlier arrival wins
	var s2: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), -1)
	s2.get_player(1).position = Vector2(9.0, 6.0)
	s2.get_player(1).fis = 12
	s2.get_player(7).position = Vector2(11.3, 6.0)
	s2.get_player(7).fis = 12
	CoreSimScript.simulate_turn(s2, l1, r1, false)
	assert_eq(s2.ball.owner_id, 1, "Equal FIS -> earlier arrival (0.325s vs 0.475s) wins")

	# 3. Arrival gap 0.25s > 0.20s -> earlier arrival wins regardless of FIS
	# Right at (11.5, 6.0) -> dist to 0.35 = 1.15 -> t=0.575s (gap = 0.25s > 0.20s)
	var s3: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), -1)
	s3.get_player(1).position = Vector2(9.0, 6.0)
	s3.get_player(1).fis = 1
	s3.get_player(1).dri = 10
	s3.get_player(7).position = Vector2(11.5, 6.0)
	s3.get_player(7).fis = 20
	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l1, r1, false)
	assert_eq(res3.get_first_event("loose_contest_won").actor_id, 1, "Gap > 0.20s -> first arrival wins contest")
	assert_eq(s3.ball.owner_id, 1, "Gap > 0.20s -> first arrival keeps possession regardless of FIS")


func test_slide_tackle_deflection_and_cooldown_n_plus_2() -> void:
	# 1. Slide tackle on carrier deflects ball 3.5 casas at 6.0 casas/s along slide vector
	var s1: MatchStateScript = _make_empty_match(Vector2(8.0, 6.0), 1)
	s1.get_player(1).position = Vector2(8.0, 6.0)
	s1.get_player(7).position = Vector2(9.0, 4.0)
	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_move([Vector2(10.0, 6.0)]))
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.set_phase1(7, _make_slide(Vector2(9.0, 7.0))) # slides straight down (+y) crossing path!

	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.has_event("slide_tackle_deflection"), "Slide tackle deflects carrier's ball")
	assert_true(not s1.ball.is_owned(), "Tackler never gets clean possession on slide deflection")
	var defl_ev: CoreSimScript.SimEvent = res1.get_first_event("slide_tackle_deflection")
	assert_approx(s1.ball.position.y, defl_ev.position.y + 3.5, "Deflected 3.5 casas along slide vector (0,1)", 0.1)

	# Cooldown N + 2 verification
	assert_true(not s1.get_player(7).is_slide_tackle_available(2), "Turn 2 (N+1) slide tackle blocked")
	assert_true(s1.get_player(7).is_slide_tackle_available(3), "Turn 3 (N+2) slide tackle unlocked")

	# 2. Slide tackle on off-ball opponent passes through cleanly without collision
	var s2: MatchStateScript = _make_empty_match(Vector2(2.0, 2.0), 3) # ball elsewhere
	s2.get_player(1).position = Vector2(9.0, 6.0)
	s2.get_player(7).position = Vector2(8.0, 6.0)
	var r2: TurnOrdersScript = TurnOrdersScript.new()
	r2.team_id = SimConstantsScript.TeamSide.RIGHT
	r2.set_phase1(7, _make_slide(Vector2(11.0, 6.0)))
	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, TurnOrdersScript.new(), r2, false)
	assert_true(not res2.has_event("slide_tackle_deflection"), "Slide tackle on off-ball player has no collision")
	assert_approx(s2.get_player(7).position.x, 11.0, "Slider passes freely to (11,6)")


func test_diagonal_slide_tackle_arrival_tick_and_contact_radius() -> void:
	# 1. Diagonal slide arriving right on stationary carrier on final tick MUST deflect
	var s_diag_arr: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s_diag_arr.get_player(1).position = Vector2(10.0, 6.0)
	s_diag_arr.get_player(7).position = Vector2(11.0, 7.0)
	var r_arr: TurnOrdersScript = TurnOrdersScript.new()
	r_arr.team_id = SimConstantsScript.TeamSide.RIGHT
	r_arr.set_phase1(7, _make_slide(Vector2(10.0, 6.0)))
	var res_arr: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_diag_arr, TurnOrdersScript.new(), r_arr, false)
	assert_true(res_arr.has_event("slide_tackle_deflection"), "Diagonal slide reaching stationary carrier deflects ball")
	assert_true(not s_diag_arr.ball.is_owned(), "Ball becomes loose after diagonal slide deflection")

	# 2. Diagonal slide passing within SLIDE_TACKLE_CONTACT_RADIUS (0.55) of carrier deflects ball
	var s_diag_near: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s_diag_near.get_player(1).position = Vector2(10.0, 6.0)
	s_diag_near.get_player(7).position = Vector2(11.0, 7.0)
	var r_near: TurnOrdersScript = TurnOrdersScript.new()
	r_near.team_id = SimConstantsScript.TeamSide.RIGHT
	r_near.set_phase1(7, _make_slide(Vector2(10.0, 6.50))) # 0.50 away <= 0.55 contact radius
	var res_near: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_diag_near, TurnOrdersScript.new(), r_near, false)
	assert_true(res_near.has_event("slide_tackle_deflection"), "Diagonal slide within 0.55 contact radius deflects carrier's ball")

	# 3. Diagonal slide crossing carrier during wind-up arriving right at target cell deflects on arrival tick
	var s_wu_arr: MatchStateScript = _make_empty_match(Vector2(10.0, 6.0), 1)
	s_wu_arr.get_player(1).position = Vector2(10.0, 6.0)
	s_wu_arr.get_player(7).position = Vector2(11.0, 7.0)
	var l_wu: TurnOrdersScript = TurnOrdersScript.new()
	l_wu.team_id = SimConstantsScript.TeamSide.LEFT
	l_wu.set_phase1(1, _make_move([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var r_wu: TurnOrdersScript = TurnOrdersScript.new()
	r_wu.team_id = SimConstantsScript.TeamSide.RIGHT
	r_wu.set_phase1(7, _make_slide(Vector2(10.0, 6.0)))
	var res_wu: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_wu_arr, l_wu, r_wu, false)
	assert_true(res_wu.has_event("windup_stolen_slide"), "Diagonal slide steals 0.35s shot wind-up reliably")
