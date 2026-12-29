extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const TiebreakersScript: GDScript = preload("res://core_sim/tiebreakers.gd")


func _make_match() -> MatchStateScript:
	var left: TeamPresetScript = TeamPresetScript.new()
	left.team_side = SimConstantsScript.TeamSide.LEFT
	left.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT
	var right: TeamPresetScript = TeamPresetScript.new()
	right.team_side = SimConstantsScript.TeamSide.RIGHT
	right.corner_defense_corner = SimConstantsScript.CORNER_TOP_RIGHT

	var l_ko: Array[Vector2i] = [
		Vector2i(0, 6), Vector2i(3, 3), Vector2i(3, 9), Vector2i(6, 6), Vector2i(9, 4), Vector2i(9, 8)
	]
	var r_ko: Array[Vector2i] = [
		Vector2i(22, 6), Vector2i(19, 3), Vector2i(19, 9), Vector2i(16, 6), Vector2i(13, 4), Vector2i(13, 8)
	]
	var l_ca: Array[Vector2i] = [
		Vector2i(2, 6), Vector2i(22, 0), Vector2i(20, 4), Vector2i(20, 6), Vector2i(20, 8), Vector2i(18, 6)
	]
	var r_ca: Array[Vector2i] = [
		Vector2i(20, 6), Vector2i(0, 0), Vector2i(2, 4), Vector2i(2, 6), Vector2i(2, 8), Vector2i(4, 6)
	]
	var l_cd: Array[Vector2i] = [
		Vector2i(0, 6), Vector2i(2, 2), Vector2i(3, 0), Vector2i(3, 5), Vector2i(4, 7), Vector2i(6, 6)
	]
	var r_cd: Array[Vector2i] = [
		Vector2i(22, 6), Vector2i(20, 2), Vector2i(19, 0), Vector2i(19, 5), Vector2i(18, 7), Vector2i(16, 6)
	]

	for i: int in range(6):
		var lp: PlayerPresetScript = PlayerPresetScript.new()
		lp.player_name = "L%d" % i
		lp.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		lp.mov = 10
		lp.pas = 10
		lp.pot = 10
		lp.kickoff_position = l_ko[i]
		lp.corner_attack_position = l_ca[i]
		lp.corner_defense_position = l_cd[i]
		left.players.append(lp)

		var rp: PlayerPresetScript = PlayerPresetScript.new()
		rp.player_name = "R%d" % i
		rp.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		rp.mov = 10
		rp.pas = 10
		rp.pot = 10
		rp.kickoff_position = r_ko[i]
		rp.corner_attack_position = r_ca[i]
		rp.corner_defense_position = r_cd[i]
		right.players.append(rp)

	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	return state


func _set_ball_owner(state: MatchStateScript, owner_id: int) -> void:
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	var o: PlayerStateScript = state.get_player(owner_id)
	o.has_ball = true
	state.ball.set_owned_by(o.player_id, o.team_id, o.position)


func _make_order(wps: Array[Vector2], action: int = SimConstantsScript.ActionType.NONE, target: Vector2 = Vector2.ZERO, target_id: int = -1) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign(wps)
	po.action_type = action
	po.action_target = target
	po.target_player_id = target_id
	return po


func test_pass_comfortable_range_and_seeded_dispersion() -> void:
	# 1. Ground pass comfortable range: min(10, 4 + 0.3 * PAS)
	var rng1: RandomNumberGenerator = MatchRulesScript.make_rng(777)
	var g0: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(0, Vector2(5, 6), Vector2(9, 6), false, rng1)
	assert_true(not g0.deviated and g0.dispersion_radius == 0, "PAS 0 ground d=4.0 is 100% accurate")
	var g20: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(20, Vector2(5, 6), Vector2(15, 6), false, rng1)
	assert_true(not g20.deviated and g20.dispersion_radius == 0, "PAS 20 ground d=10.0 is 100% accurate")

	# 2. Seeded determinism & Ring 1 / Ring 2 distributions (65% / 35% for d > 10)
	var r_a: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(0, Vector2(2, 6), Vector2(16, 6), true, MatchRulesScript.make_rng(999))
	var r_b: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(0, Vector2(2, 6), Vector2(16, 6), true, MatchRulesScript.make_rng(999))
	assert_eq(r_a.target_pos, r_b.target_pos, "Same seed produces identical dispersion target")

	var ring1_count: int = 0
	var ring2_count: int = 0
	for i: int in range(600):
		var roll_rng: RandomNumberGenerator = MatchRulesScript.make_rng(10000 + i)
		var res_ext: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(0, Vector2(2, 6), Vector2(16, 6), true, roll_rng)
		if res_ext.deviated:
			var cheb: int = maxi(abs(int(res_ext.target_pos.x) - 16), abs(int(res_ext.target_pos.y) - 6))
			assert_true(cheb == 1 or cheb == 2, "Extreme dispersion stays in Ring 1 or Ring 2")
			if res_ext.ring_hit == 1:
				ring1_count += 1
			elif res_ext.ring_hit == 2:
				ring2_count += 1
	var total_dev: int = ring1_count + ring2_count
	assert_true(total_dev > 450, "PAS 0 extreme pass deviates ~90% of the time")
	var ring1_ratio: float = float(ring1_count) / float(total_dev)
	assert_true(ring1_ratio > 0.55 and ring1_ratio < 0.75, "Ring 1 vs Ring 2 ratio ~65/35 percent (got %.3f)" % ring1_ratio)

	# 3. Corner cell clamping: (0,0) dispersion never chooses negative cells
	for i: int in range(50):
		var c_res: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(0, Vector2(0, 8), Vector2(0, 0), true, MatchRulesScript.make_rng(500 + i))
		assert_true(SimConstantsScript.is_valid_grid_cell(Vector2i(c_res.target_pos)), "Dispersion at corner stays inside grid")

	# 4. Deviated pass lands stopped and cancels Phase 2 first-touch pass in CoreSim
	var chosen_seed: int = 1
	for s_try: int in range(1, 100):
		var probe: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(0, Vector2(5, 6), Vector2(12, 6), false, MatchRulesScript.make_rng(s_try))
		if probe.deviated and probe.target_pos == Vector2(12, 7):
			chosen_seed = s_try
			break

	var state_land: MatchStateScript = _make_match()
	state_land.turn_seed = chosen_seed
	state_land.get_player(1).position = Vector2(5, 6)
	state_land.get_player(1).pas = 0
	state_land.get_player(1).pot = 20
	state_land.get_player(2).position = Vector2(12, 6) # at intended target, not (12,7)
	_set_ball_owner(state_land, 1)
	var l_land: TurnOrdersScript = TurnOrdersScript.new()
	l_land.team_id = SimConstantsScript.TeamSide.LEFT
	l_land.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(12, 6), 2))
	var res_land: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_land, l_land, TurnOrdersScript.new(), false)
	assert_true(res_land.has_event("pass_deviated"), "Deviated pass event emitted")
	assert_true(res_land.has_event("ball_landed"), "Deviated pass lands stopped at dispersion cell")
	assert_true(not state_land.ball.is_owned() and state_land.ball.position.distance_to(Vector2(12, 7)) <= 0.01, "Ball stops at (12,7)")

	var state: MatchStateScript = _make_match()
	state.turn_seed = chosen_seed
	state.get_player(1).position = Vector2(5, 6)
	state.get_player(1).pas = 0
	state.get_player(1).pot = 20
	state.get_player(2).position = Vector2(12, 7) # stands on dispersion cell -> Phase 2 first-touch pass must cancel
	_set_ball_owner(state, 1)
	var l_ord: TurnOrdersScript = TurnOrdersScript.new()
	l_ord.team_id = SimConstantsScript.TeamSide.LEFT
	l_ord.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(12, 6), 2))
	l_ord.set_phase2(2, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(15, 7), 3))

	var sim_res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, TurnOrdersScript.new(), false)
	assert_true(sim_res.has_event("phase2_action_cancelled"), "Deviated pass cancels Phase 2 first-touch pass cleanly")


func test_finishing_accuracy_block_shadow_and_gk_outcomes() -> void:
	# 1. FIN% miss follows deviated trajectory outside [3.5, 8.5] -> Goal Kick
	var miss_seed: int = 1
	for s_try: int in range(1, 200):
		var sr: MatchRulesScript.ShotResolution = MatchRulesScript.resolve_shot_aim(0, Vector2(10, 6), Vector2(22.5, 6.0), MatchRulesScript.make_rng(s_try))
		if not sr.on_target:
			miss_seed = s_try
			break
	var s_miss: MatchStateScript = _make_match()
	s_miss.turn_seed = miss_seed
	s_miss.get_player(6).position = Vector2(22, 6) # GK out of the way of wide miss
	s_miss.get_player(1).position = Vector2(10, 6)
	s_miss.get_player(1).fin = 0
	s_miss.get_player(1).pot = 20
	_set_ball_owner(s_miss, 1)
	var l_miss: TurnOrdersScript = TurnOrdersScript.new()
	l_miss.team_id = SimConstantsScript.TeamSide.LEFT
	l_miss.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var r_miss: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_miss, l_miss, TurnOrdersScript.new(), false)
	assert_true(r_miss.has_event("shot_off_target"), "Missed shot emits shot_off_target")
	assert_true(r_miss.ended_by_stoppage and r_miss.stoppage_reason == "goal_kick", "Unobstructed miss -> Goal Kick")

	# 2. Block Shadow (2.5 casas, 50% speed) + Allies ignored + GK precedence in Goal Area
	var hit_seed: int = 1
	for s_try: int in range(1, 100):
		var sr: MatchRulesScript.ShotResolution = MatchRulesScript.resolve_shot_aim(20, Vector2(19, 6), Vector2(22.5, 6.0), MatchRulesScript.make_rng(s_try))
		if sr.on_target:
			hit_seed = s_try
			break

	var s_blk: MatchStateScript = _make_match()
	s_blk.turn_seed = hit_seed
	s_blk.get_player(1).position = Vector2(18, 6)
	s_blk.get_player(1).fin = 20
	s_blk.get_player(2).position = Vector2(19, 6) # Ally in shadow -> MUST NOT block
	s_blk.get_player(7).position = Vector2(20, 6) # Opponent at d=2.0 inside 2.5 shadow -> BLOCKS!
	_set_ball_owner(s_blk, 1)
	var l_blk: TurnOrdersScript = TurnOrdersScript.new()
	l_blk.team_id = SimConstantsScript.TeamSide.LEFT
	l_blk.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var res_blk: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_blk, l_blk, TurnOrdersScript.new(), false)
	assert_true(res_blk.has_event("shot_blocked"), "Defender at 2.0 in shadow blocks shot (ally at 1.0 ignored)")
	var blk_ev: CoreSimScript.SimEvent = res_blk.get_first_event("shot_blocked")
	assert_eq(blk_ev.actor_id, 7, "Blocker is opponent 7")

	# GK precedence inside Goal Area (shooter at (19,6), defender at (21,6) inside GA, GK at (21.5, 6))
	var s_ga: MatchStateScript = _make_match()
	s_ga.turn_seed = hit_seed
	s_ga.get_player(1).position = Vector2(19, 6)
	s_ga.get_player(1).fin = 20
	s_ga.get_player(7).position = Vector2(21, 6) # Inside Goal Area [20.5, 22.5] x [3.5, 8.5]
	s_ga.get_player(6).position = Vector2(21.5, 6)
	s_ga.get_player(6).alc = 15
	s_ga.get_player(6).fir = 20 # Clean catch
	_set_ball_owner(s_ga, 1)
	var res_ga: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_ga, l_blk, TurnOrdersScript.new(), false)
	assert_true(res_ga.has_event("gk_clean_catch"), "GK Zone prevails over defender Block Shadow inside Goal Area")
	assert_true(not res_ga.has_event("shot_blocked"), "Defender Block Shadow does not override GK inside Goal Area")

	# 3. GK outcomes: CLEAN_CATCH, REBOUND (2.0-4.0 casas), PIERCE_GOAL (FIN_ef >= FIR + 10)
	# Rebound: FIN 15 at d=3.5 -> FIN_ef = 15. GK FIR = 8 -> 8+2 < 15 < 8+10 -> REBOUND (2.0 + 0.25*7 = 3.75)
	var s_reb: MatchStateScript = _make_match()
	s_reb.turn_seed = hit_seed
	s_reb.get_player(1).position = Vector2(19, 6)
	s_reb.get_player(1).fin = 15
	s_reb.get_player(6).position = Vector2(21.5, 6)
	s_reb.get_player(6).alc = 15
	s_reb.get_player(6).fir = 8
	_set_ball_owner(s_reb, 1)
	var res_reb: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_reb, l_blk, TurnOrdersScript.new(), false)
	assert_true(res_reb.has_event("gk_rebound"), "FIN_ef=15 vs FIR=8 triggers deterministic rebound")
	assert_approx(float(res_reb.get_first_event("gk_rebound").meta["distance"]), 3.75, "Rebound distance 3.75")

	# Fura-Luva (PIERCE_GOAL): FIN 20 at d=3.5 -> FIN_ef=20 vs FIR=10 -> 20 >= 10+10 -> PIERCE GOAL!
	var s_pierce: MatchStateScript = _make_match()
	s_pierce.turn_seed = hit_seed
	s_pierce.get_player(1).position = Vector2(19, 6)
	s_pierce.get_player(1).fin = 20
	s_pierce.get_player(6).position = Vector2(21.5, 6)
	s_pierce.get_player(6).alc = 15
	s_pierce.get_player(6).fir = 10
	_set_ball_owner(s_pierce, 1)
	var res_pierce: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_pierce, l_blk, TurnOrdersScript.new(), false)
	assert_true(res_pierce.has_event("gk_pierced"), "FIN_ef >= FIR + 10 pierces GK zone")
	assert_eq(s_pierce.score_left, 1, "Pierced shot scores a goal")

	# 4. GK Slide Tackle disables ALC during slide and re-enables immediately before Phase 2
	var s_gk_slide: MatchStateScript = _make_match()
	s_gk_slide.turn_seed = hit_seed
	s_gk_slide.get_player(1).position = Vector2(18, 6)
	s_gk_slide.get_player(1).fin = 20
	s_gk_slide.get_player(6).position = Vector2(21.0, 5.0)
	s_gk_slide.get_player(6).mov = 10
	s_gk_slide.get_player(6).alc = 20
	s_gk_slide.get_player(6).fir = 20
	_set_ball_owner(s_gk_slide, 1)
	# Player 1 passes to 2 in Phase 1 (trigger ~0.50s), then in Phase 2 shoots? No, simpler:
	# Player 1 shoots in Phase 1 (0.35s) while GK slides across (21,5)->(21,7) at 4.0 casas/s (0.50s):
	# At 0.35s GK is STILL sliding (at y=6.4, right in path of y=6.0 shot!), so ALC is disabled -> GOAL!
	var r_gk_slide: TurnOrdersScript = TurnOrdersScript.new()
	r_gk_slide.team_id = SimConstantsScript.TeamSide.RIGHT
	var po_gk_slide: PhaseOrderScript = _make_order([Vector2(21, 7)], SimConstantsScript.ActionType.SLIDE_TACKLE)
	r_gk_slide.set_phase1(6, po_gk_slide)
	var res_gk_slide: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_gk_slide, l_blk, r_gk_slide, false)
	assert_eq(s_gk_slide.score_left, 1, "GK ALC zone disabled during slide tackle allows goal")
	assert_true(s_gk_slide.get_player(6).is_gk_zone_active, "GK ALC zone re-enabled immediately after slide finishes inside PA")

	# 5. Sweeper-keeper outside PA loses ALC zone; GK intercepts high pass within 1.5 inside PA
	var s_hp: MatchStateScript = _make_match()
	s_hp.get_player(1).position = Vector2(16, 6)
	s_hp.get_player(1).pas = 20
	s_hp.get_player(2).position = Vector2(20, 6)
	s_hp.get_player(6).position = Vector2(21, 6) # 1.0 away from target inside PA (< 1.5)
	_set_ball_owner(s_hp, 1)
	var l_hp: TurnOrdersScript = TurnOrdersScript.new()
	l_hp.team_id = SimConstantsScript.TeamSide.LEFT
	l_hp.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_HIGH, Vector2(20, 6), 2))
	var res_hp: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_hp, l_hp, TurnOrdersScript.new(), false)
	assert_true(res_hp.has_event("gk_high_pass_intercept"), "GK intercepts high pass within 1.5 radius inside PA")


func test_offside_rules_and_resets() -> void:
	# Penultimate RIGHT defender at x=16, RIGHT GK at x=22 -> LEFT offside line is x=16
	# 1. Forward pass to flagged attacker at x=18 -> OFFSIDE!
	var s1: MatchStateScript = _make_match()
	s1.get_player(1).position = Vector2(13, 6) # carrier
	s1.get_player(1).pas = 20
	s1.get_player(2).position = Vector2(18, 6) # ahead of x=16 -> offside flagged!
	s1.get_player(7).position = Vector2(16, 2) # penultimate defender
	s1.get_player(8).position = Vector2(14, 2) # push other defenders back or forward
	s1.get_player(9).position = Vector2(14, 4)
	s1.get_player(10).position = Vector2(14, 8)
	s1.get_player(11).position = Vector2(14, 10)
	_set_ball_owner(s1, 1)

	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(18, 6), 2))
	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, TurnOrdersScript.new(), false)
	assert_true(res1.has_event("offside_called"), "Forward pass to flagged attacker triggers offside")
	assert_eq(res1.stoppage_reason, "offside", "Stoppage reason is offside")

	# 2. Backward pass to flagged attacker (ball at x=19 -> line=19; wait: test ball at 17, pen=16 -> line=17, attacker at 18 -> backward?
	# Actually if attacker is at 18 and ball is at 19? No, if ball is at 19 then line=19 so 18 is behind line!
	# How can a flagged attacker receive a BACKWARD pass? When carrier starts at x=19? No, ball is at 19 so line >= 19!
	# What if carrier DRIBBLES from x=15 to x=19 in Phase 1 (past attacker at x=18) and then passes BACKWARD to x=18 in Phase 1/2!
	var s2: MatchStateScript = _make_match()
	s2.get_player(1).position = Vector2(15, 6) # ball at 15, pen def at 16 -> offside line = 16
	s2.get_player(1).mov = 20
	s2.get_player(1).pas = 20
	s2.get_player(2).position = Vector2(18, 8) # flagged at turn start (18 > 16)
	s2.get_player(7).position = Vector2(16, 2)
	s2.get_player(8).position = Vector2(12, 2)
	s2.get_player(9).position = Vector2(12, 4)
	s2.get_player(10).position = Vector2(12, 8)
	s2.get_player(11).position = Vector2(12, 10)
	_set_ball_owner(s2, 1)

	var l2: TurnOrdersScript = TurnOrdersScript.new()
	l2.team_id = SimConstantsScript.TeamSide.LEFT
	l2.set_phase1(1, _make_order([Vector2(19, 6)]))
	l2.set_phase2(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(18, 8), 2)) # 19 -> 18 is BACKWARD!
	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l2, TurnOrdersScript.new(), false)
	assert_true(not res2.has_event("offside_called"), "Backward pass to flagged attacker is legal")
	assert_true(res2.has_event("pass_received"), "Flagged attacker legally receives backward pass")

	# 3. GK rebound preserves offside (flagged attacker collecting ally shot rebound -> OFFSIDE!)
	var hit_seed: int = 1
	for s_try: int in range(1, 100):
		var sr: MatchRulesScript.ShotResolution = MatchRulesScript.resolve_shot_aim(15, Vector2(18, 6), Vector2(22.5, 6.0), MatchRulesScript.make_rng(s_try))
		if sr.on_target:
			hit_seed = s_try
			break
	var s3: MatchStateScript = _make_match()
	s3.turn_seed = hit_seed
	s3.get_player(1).position = Vector2(18, 6) # ball at 18 -> line=18
	s3.get_player(1).fin = 15
	s3.get_player(2).position = Vector2(19, 6) # flagged at turn start (19 > 18)!
	s3.get_player(6).position = Vector2(21.5, 6)
	s3.get_player(6).alc = 15
	s3.get_player(6).fir = 8 # Rebounds ~3.75 -> reaches (17.75..19) passing right through player 2 at (19, 6)!
	s3.get_player(7).position = Vector2(16, 2)
	s3.get_player(8).position = Vector2(12, 2)
	s3.get_player(9).position = Vector2(12, 4)
	s3.get_player(10).position = Vector2(12, 8)
	s3.get_player(11).position = Vector2(12, 10)
	_set_ball_owner(s3, 1)
	# Move player 2 slightly off shot line during windup or put at (18.5, 6)
	var l3: TurnOrdersScript = TurnOrdersScript.new()
	l3.team_id = SimConstantsScript.TeamSide.LEFT
	l3.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l3, TurnOrdersScript.new(), false)
	assert_true(res3.has_event("gk_rebound"), "Shot rebounds off GK")
	assert_true(res3.has_event("offside_called"), "Flagged attacker collecting GK rebound triggers offside")

	# 4. Defender clean interception RESETS offside
	var s4: MatchStateScript = _make_match()
	s4.get_player(2).position = Vector2(20, 6) # Strictly ahead of penultimate defender at x=19
	MatchRulesScript.evaluate_turn_start_offside(s4)
	assert_true(s4.get_player(2).is_offside_flagged, "Player 2 flagged before reset")
	MatchRulesScript.reset_offside_for_team(s4, SimConstantsScript.TeamSide.LEFT)
	assert_true(not s4.get_player(2).is_offside_flagged, "Defender touch resets LEFT offside flags")

	# 5. Offside restart separates taker and offside attacker (no overlap, exclusion >= 2.5)
	var s5: MatchStateScript = _make_match()
	var offender: PlayerStateScript = s5.get_player(2)
	var def_closest: PlayerStateScript = s5.get_player(7)
	offender.position = Vector2(18, 6)
	def_closest.position = Vector2(16, 6)
	MatchRulesScript.setup_offside_restart(s5, SimConstantsScript.TeamSide.RIGHT, offender.position)
	assert_eq(def_closest.position, Vector2(18, 6), "Closest defender takes ball at offside restart spot")
	assert_true(def_closest.has_ball, "Defending taker owns the ball after offside restart")
	assert_true(offender.position.distance_to(def_closest.position) > SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS, "Offside attacker pushed outside 2.5 exclusion radius from taker")
	var used_cells: Dictionary = {}
	for p_chk: PlayerStateScript in s5.players:
		if p_chk == null:
			continue
		var cell_k: Vector2i = Vector2i(int(round(p_chk.position.x)), int(round(p_chk.position.y)))
		assert_true(not used_cells.has(cell_k), "No two players share cell %s after offside restart" % str(cell_k))
		used_cells[cell_k] = true


func test_set_pieces_exclusions_timeout_and_extra_corner() -> void:
	# 1. Goal Kick removes Penalty Area invaders + blocks PA entry during Phase 1
	var s_gk: MatchStateScript = _make_match()
	s_gk.get_player(1).position = Vector2(2, 5) # LEFT team attacker inside RIGHT PA? No, put RIGHT attacker inside LEFT PA (2, 5)
	s_gk.get_player(7).position = Vector2(2, 5) # inside LEFT PA [-0.5, 3.5] x [1.5, 10.5]
	MatchRulesScript.setup_goal_kick(s_gk, SimConstantsScript.TeamSide.LEFT)
	assert_eq(s_gk.current_set_piece, SimConstantsScript.SetPieceType.GOAL_KICK, "Set piece is GOAL_KICK")
	assert_true(s_gk.get_player(7).position.x > 3.5 or s_gk.get_player(7).position.y < 1.5, "Invader 7 removed outside LEFT PA")

	var bad_gk_ord: TurnOrdersScript = TurnOrdersScript.new()
	bad_gk_ord.team_id = SimConstantsScript.TeamSide.RIGHT
	bad_gk_ord.set_phase1(7, _make_order([Vector2(2, 5)]))
	var val_gk: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(s_gk, bad_gk_ord)
	assert_true(val_gk.has_error_code(CoreSimScript.ERR_GOAL_KICK_AREA_INVASION), "Cannot enter PA in Goal Kick Phase 1")

	# 2. Throw-in: taker at y=0 or y=12, no Phase 1 move, <= 2.5 exclusion zone
	var s_ti: MatchStateScript = _make_match()
	s_ti.get_player(1).position = Vector2(10, 1)
	s_ti.get_player(7).position = Vector2(10, 3) # 3.0 away from (10, 0)
	MatchRulesScript.setup_throw_in(s_ti, SimConstantsScript.TeamSide.LEFT, Vector2(10.2, -0.6))
	assert_eq(s_ti.get_player(1).position, Vector2(10, 0), "Throw-in taker placed at y=0")
	assert_true(s_ti.get_player(1).has_ball, "Throw-in taker owns ball")

	var bad_ti_l: TurnOrdersScript = TurnOrdersScript.new()
	bad_ti_l.team_id = SimConstantsScript.TeamSide.LEFT
	bad_ti_l.set_phase1(1, _make_order([Vector2(10, 1)], SimConstantsScript.ActionType.PASS_LOW, Vector2(10, 3), 2))
	assert_true(CoreSimScript.validate_turn_orders(s_ti, bad_ti_l).has_error_code(CoreSimScript.ERR_THROW_IN_NO_PHASE1_MOVE), "Throw-in taker cannot move in Phase 1")

	var bad_ti_r: TurnOrdersScript = TurnOrdersScript.new()
	bad_ti_r.team_id = SimConstantsScript.TeamSide.RIGHT
	bad_ti_r.set_phase1(7, _make_order([Vector2(10, 2)])) # 2.0 <= 2.5
	assert_true(CoreSimScript.validate_turn_orders(s_ti, bad_ti_r).has_error_code(CoreSimScript.ERR_EXCLUSION_ZONE_VIOLATION), "Opponent blocked from <= 2.5 exclusion zone")

	# 3. Timeout AFK minimum pass generation
	var auto_ti: TurnOrdersScript = MatchRulesScript.generate_timeout_set_piece_order(s_ti, SimConstantsScript.TeamSide.LEFT)
	assert_true(auto_ti.has_orders_for(1), "Timeout auto generates minimum pass order")
	assert_true(CoreSimScript.validate_turn_orders(s_ti, auto_ti).is_valid, "Timeout auto pass order is valid")

	# 4. Corner setup & End-of-half extra corner turn (max 1)
	var s_half: MatchStateScript = _make_match()
	s_half.turns_per_half = 10
	s_half.half_turn_count = 9
	s_half.get_player(1).mark_skill_used("arrancada", 8)
	var corner_tr: CoreSimScript.TurnResult = CoreSimScript.TurnResult.new()
	corner_tr.next_set_piece = SimConstantsScript.SetPieceType.CORNER
	var adv1: Dictionary = MatchRulesScript.advance_half_or_match(s_half, corner_tr)
	assert_true(not bool(adv1["half_ended"]) and bool(adv1["extra_corner_granted"]), "Corner on last turn grants 1 extra turn")
	var adv2: Dictionary = MatchRulesScript.advance_half_or_match(s_half, corner_tr)
	assert_true(bool(adv2["half_ended"]), "Second corner in extra turn ends half immediately")
	assert_eq(s_half.half, 2, "Advanced to 2nd half")
	assert_eq(s_half.set_piece_team, SimConstantsScript.TeamSide.RIGHT, "2nd half kickoff flips to other team")


func test_tiebreakers_golden_goal_tactical_and_auto_penalties() -> void:
	# 1. Golden Goal (3 turns, reset cooldowns, immediate end on goal or Penalties after 3 turns)
	var s_gg: MatchStateScript = _make_match()
	s_gg.score_left = 1
	s_gg.score_right = 1
	s_gg.get_player(1).mark_slide_tackle_used(10)
	TiebreakersScript.start_golden_goal(s_gg, 42, 3)
	assert_eq(s_gg.phase, SimConstantsScript.MatchPhase.GOLDEN_GOAL, "Entered Golden Goal")
	assert_true(s_gg.get_player(1).is_slide_tackle_available(1), "Cooldowns reset on Golden Goal")

	var gg1: Dictionary = TiebreakersScript.evaluate_golden_goal_turn(s_gg)
	assert_true(not bool(gg1["ended"]) and not bool(gg1["go_to_penalties"]), "Still 2 GG turns left")
	var gg2: Dictionary = TiebreakersScript.evaluate_golden_goal_turn(s_gg)
	assert_true(not bool(gg2["ended"]), "Still 1 GG turn left")
	var gg3: Dictionary = TiebreakersScript.evaluate_golden_goal_turn(s_gg)
	assert_true(bool(gg3["go_to_penalties"]), "After 3 tied GG turns -> Penalties")

	# Immediate end on Golden Goal scored
	var s_gg_win: MatchStateScript = _make_match()
	s_gg_win.score_left = 1
	s_gg_win.score_right = 1
	TiebreakersScript.start_golden_goal(s_gg_win, 42, 3)
	s_gg_win.score_right = 2
	var gg_win: Dictionary = TiebreakersScript.evaluate_golden_goal_turn(s_gg_win)
	assert_true(bool(gg_win["ended"]) and int(gg_win["winner"]) == SimConstantsScript.TeamSide.RIGHT, "First goal wins Golden Goal immediately")

	# 2. Geometric Tactical Penalties (3.5 casas, FIN%, continuous ALC width, Fura-Luva, timeout y=6.0, 5 outfield -> GK 6th)
	var s_pen: MatchStateScript = _make_match()
	var kicker: PlayerStateScript = s_pen.get_player(1)
	var gk: PlayerStateScript = s_pen.get_player(6)
	kicker.fin = 20 # 100% accuracy at d=3.5!
	gk.alc = 16 # width = 0.85 * (1 + 1.28) = 1.938 casas -> half = 0.969
	gk.fir = 12 # Fura-Luva requires FIN_ef >= 22 (so FIN 20 catches or rebounds? 20 > 12+2 -> REBOUND!)
	assert_approx(AttributeFormulasScript.gk_penalty_zone_width(16), 1.938, "Continuous penalty GK width at ALC 16")
	assert_approx(AttributeFormulasScript.gk_penalty_zone_width(15), 1.870, "No step jump between ALC 15 and 16")

	# Aim outside GK zone -> goal_open
	var pk_open: TiebreakersScript.PenaltyKickResult = TiebreakersScript.resolve_tactical_penalty_kick(kicker, gk, 8.0, 6.0, 123)
	assert_true(pk_open.scored and pk_open.reason == "goal_open", "Aim outside GK zone scores")

	# Aim inside GK zone with FIN 20 vs FIR 12 -> saved_rebound (20 < 12+10)
	var pk_reb: TiebreakersScript.PenaltyKickResult = TiebreakersScript.resolve_tactical_penalty_kick(kicker, gk, 6.2, 6.0, 123)
	assert_true(not pk_reb.scored and pk_reb.reason == "saved_rebound", "Saved as rebound when FIN_ef < FIR + 10")

	# Fura-Luva: FIN 20 vs FIR 10 (20 >= 10 + 10) -> goal_pierce!
	gk.fir = 10
	var pk_pierce: TiebreakersScript.PenaltyKickResult = TiebreakersScript.resolve_tactical_penalty_kick(kicker, gk, 6.0, 6.0, 123)
	assert_true(pk_pierce.scored and pk_pierce.reason == "goal_pierce", "Fura-Luva pierces GK in penalty")

	# Timeout forces y = 6.0 for both -> in GK zone
	var pk_to: TiebreakersScript.PenaltyKickResult = TiebreakersScript.resolve_tactical_penalty_kick(kicker, gk, 8.2, 3.8, 123, true, true)
	assert_approx(pk_to.aim_y, 6.0, "Timeout aim defaults to 6.0")
	assert_approx(pk_to.gk_center_y, 6.0, "Timeout GK defaults to 6.0")

	# Shootout kicker order: 5 outfielders first, GK 6th!
	for p_all: PlayerStateScript in s_pen.players:
		p_all.fin = 20 # 100% accuracy so all 5 rounds tie and reach round 6 (GK)
	var shootout: TiebreakersScript.TacticalPenaltyShootout = TiebreakersScript.create_tactical_shootout(s_pen, SimConstantsScript.TeamSide.LEFT)
	for round_idx: int in range(6):
		var next_k: PlayerStateScript = shootout.get_next_kicker()
		if round_idx < 5:
			assert_true(not next_k.is_goalkeeper(), "First 5 kickers are outfielders")
		else:
			assert_true(next_k.is_goalkeeper(), "6th kicker is goalkeeper")
		shootout.execute_next_kick(8.0, 4.0, 100 + round_idx * 2) # LEFT scores
		shootout.execute_next_kick(8.0, 4.0, 101 + round_idx * 2) # RIGHT scores (unless early clinch, wait: all tie -> reaches round 6!)

	# 3. Automatic Penalties (custom rooms)
	assert_approx(TiebreakersScript.auto_penalty_goal_chance(20, 0), 0.92, "Auto penalty capped at 92%")
	assert_approx(TiebreakersScript.auto_penalty_goal_chance(0, 20), 0.50, "Auto penalty floored at 50%")
	var auto_a: TiebreakersScript.AutoShootoutResult = TiebreakersScript.resolve_auto_penalty_shootout(s_pen, 5555)
	var auto_b: TiebreakersScript.AutoShootoutResult = TiebreakersScript.resolve_auto_penalty_shootout(s_pen, 5555)
	assert_eq(auto_a.winner_team, auto_b.winner_team, "Auto penalties deterministic by seed")
	assert_true(auto_a.winner_team == 0 or auto_a.winner_team == 1, "Auto penalties produce a winner")


func test_gk_reactive_dive_and_goal_probability_algorithm() -> void:
	var hit_seed: int = 1
	for s_try: int in range(1, 200):
		var sr: MatchRulesScript.ShotResolution = MatchRulesScript.resolve_shot_aim(20, Vector2(15.0, 6.0), Vector2(22.5, 8.3), MatchRulesScript.make_rng(s_try))
		if sr.on_target:
			hit_seed = s_try
			break

	var clear_defenders: Callable = func(st: MatchStateScript) -> void:
		for i: int in range(7, 12):
			st.get_player(i).position = Vector2(20.0 - float(i - 6), 12.0)

	# 1. Corner shot triggers gk_dive and physically moves GK toward the ball even if it scores
	var s_corner: MatchStateScript = _make_match()
	clear_defenders.call(s_corner)
	s_corner.turn_seed = hit_seed
	var sh: PlayerStateScript = s_corner.get_player(1)
	var gk: PlayerStateScript = s_corner.get_player(6)
	sh.position = Vector2(15.0, 6.0)
	sh.fin = 20
	sh.pot = 20
	gk.position = Vector2(21.5, 6.0)
	gk.alc = 0
	gk.mov = 0
	gk.fir = 20
	_set_ball_owner(s_corner, 1)
	var ord_corner: TurnOrdersScript = TurnOrdersScript.new()
	ord_corner.team_id = SimConstantsScript.TeamSide.LEFT
	ord_corner.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 8.3)))
	var gk_start_y: float = gk.position.y
	var res_corner: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_corner, ord_corner, TurnOrdersScript.new(), false)
	assert_true(res_corner.has_event("gk_dive"), "Corner shot emits gk_dive sub-tick event")
	assert_true(gk.position.y > gk_start_y + 0.10, "GK physically dives toward the corner ball")

	# 2. High ALC / Ponte dives farther & faster and saves a shot that a low-ALC GK misses
	var s_low_alc: MatchStateScript = _make_match()
	clear_defenders.call(s_low_alc)
	s_low_alc.turn_seed = hit_seed
	s_low_alc.get_player(1).position = Vector2(14.5, 6.0)
	s_low_alc.get_player(1).fin = 20
	s_low_alc.get_player(1).pot = 6
	s_low_alc.get_player(6).position = Vector2(21.5, 6.0)
	s_low_alc.get_player(6).alc = 0
	s_low_alc.get_player(6).mov = 0
	s_low_alc.get_player(6).fir = 20
	_set_ball_owner(s_low_alc, 1)
	var ord_ponte_test: TurnOrdersScript = TurnOrdersScript.new()
	ord_ponte_test.team_id = SimConstantsScript.TeamSide.LEFT
	ord_ponte_test.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 8.0)))
	var res_low_alc: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_low_alc, ord_ponte_test, TurnOrdersScript.new(), false)

	var s_high_alc: MatchStateScript = _make_match()
	clear_defenders.call(s_high_alc)
	s_high_alc.turn_seed = hit_seed
	s_high_alc.get_player(1).position = Vector2(14.5, 6.0)
	s_high_alc.get_player(1).fin = 20
	s_high_alc.get_player(1).pot = 6
	s_high_alc.get_player(6).position = Vector2(21.5, 6.0)
	s_high_alc.get_player(6).alc = 20
	s_high_alc.get_player(6).mov = 20
	s_high_alc.get_player(6).fir = 20
	s_high_alc.get_player(6).equipped_skills = ["ponte"]
	_set_ball_owner(s_high_alc, 1)
	var r_ponte: TurnOrdersScript = TurnOrdersScript.new()
	r_ponte.team_id = SimConstantsScript.TeamSide.RIGHT
	var po_ponte: PhaseOrderScript = _make_order([])
	po_ponte.skill_id = "ponte"
	r_ponte.set_phase1(6, po_ponte)
	var res_high_alc: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_high_alc, ord_ponte_test, r_ponte, false)
	assert_true(res_low_alc.has_event("gk_dive"), "Low-ALC GK still dives")
	assert_true(res_high_alc.has_event("gk_dive"), "High-ALC + Ponte GK dives")
	assert_true(res_high_alc.has_event("gk_clean_catch"), "High-ALC + Ponte GK dives far enough to save corner shot")
	var low_dist: float = float(res_low_alc.get_first_event("gk_dive").meta.get("max_dist", 0.0))
	var high_dist: float = float(res_high_alc.get_first_event("gk_dive").meta.get("max_dist", 0.0))
	assert_true(high_dist > low_dist + 0.5, "High-ALC + Ponte yields greater dive max distance")
	assert_true(s_low_alc.score_left == 1 or s_low_alc.get_player(6).position.y < s_high_alc.get_player(6).position.y or not res_low_alc.has_event("gk_clean_catch"), "Low-ALC GK cannot match high-ALC + Ponte reach")

	# 3. Higher POT gives shot less dive reaction time and beats mid-ALC GK
	var s_slow_pot: MatchStateScript = _make_match()
	clear_defenders.call(s_slow_pot)
	s_slow_pot.turn_seed = hit_seed
	s_slow_pot.get_player(1).position = Vector2(15.5, 6.0)
	s_slow_pot.get_player(1).fin = 20
	s_slow_pot.get_player(1).pot = 0
	s_slow_pot.get_player(6).position = Vector2(21.5, 6.0)
	s_slow_pot.get_player(6).alc = 12
	s_slow_pot.get_player(6).mov = 12
	s_slow_pot.get_player(6).fir = 20
	_set_ball_owner(s_slow_pot, 1)
	var s_fast_pot: MatchStateScript = _make_match()
	clear_defenders.call(s_fast_pot)
	s_fast_pot.turn_seed = hit_seed
	s_fast_pot.get_player(1).position = Vector2(15.5, 6.0)
	s_fast_pot.get_player(1).fin = 20
	s_fast_pot.get_player(1).pot = 20
	s_fast_pot.get_player(6).position = Vector2(21.5, 6.0)
	s_fast_pot.get_player(6).alc = 12
	s_fast_pot.get_player(6).mov = 12
	s_fast_pot.get_player(6).fir = 20
	_set_ball_owner(s_fast_pot, 1)
	var ord_pot: TurnOrdersScript = TurnOrdersScript.new()
	ord_pot.team_id = SimConstantsScript.TeamSide.LEFT
	ord_pot.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 7.6)))
	var r_slow_p: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_slow_pot, ord_pot, TurnOrdersScript.new(), false)
	var r_fast_p: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_fast_pot, ord_pot, TurnOrdersScript.new(), false)
	assert_true(r_slow_p.has_event("gk_dive") and r_fast_p.has_event("gk_dive"), "Both slow and fast shots trigger gk_dive")
	assert_true(s_fast_pot.get_player(6).position.y <= s_slow_pot.get_player(6).position.y + SimConstantsScript.EPSILON, "Faster POT shot leaves GK less travel before ball arrives")

	# 4. Sliding GK does NOT launch a reactive dive
	var s_gk_sl: MatchStateScript = _make_match()
	clear_defenders.call(s_gk_sl)
	s_gk_sl.turn_seed = hit_seed
	s_gk_sl.get_player(1).position = Vector2(18.0, 6.0)
	s_gk_sl.get_player(1).fin = 20
	s_gk_sl.get_player(6).position = Vector2(21.0, 5.0)
	s_gk_sl.get_player(6).mov = 10
	s_gk_sl.get_player(6).alc = 20
	s_gk_sl.get_player(6).fir = 20
	_set_ball_owner(s_gk_sl, 1)
	var ord_sl_l: TurnOrdersScript = TurnOrdersScript.new()
	ord_sl_l.team_id = SimConstantsScript.TeamSide.LEFT
	ord_sl_l.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var ord_sl_r: TurnOrdersScript = TurnOrdersScript.new()
	ord_sl_r.team_id = SimConstantsScript.TeamSide.RIGHT
	ord_sl_r.set_phase1(6, _make_order([Vector2(21.0, 7.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))
	var res_gk_sl: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_gk_sl, ord_sl_l, ord_sl_r, false)
	assert_true(not res_gk_sl.has_event("gk_dive"), "Sliding GK does not launch a reactive dive")

	# 5. Goal probability algorithm ordering invariants
	var s_prob: MatchStateScript = _make_match()
	clear_defenders.call(s_prob)
	var att: PlayerStateScript = s_prob.get_player(1)
	var def_gk: PlayerStateScript = s_prob.get_player(6)
	att.position = Vector2(16.0, 6.0)
	att.fin = 14
	att.pot = 10
	def_gk.position = Vector2(21.5, 6.0)
	def_gk.alc = 12
	def_gk.mov = 8
	def_gk.fir = 12

	var p_corner: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, att.position, Vector2(22.5, 8.3))
	var p_center: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, att.position, Vector2(22.5, 6.0))
	assert_true(float(p_corner["goal_chance"]) > float(p_center["goal_chance"]), "Corner shot has higher goal chance than center at GK")

	var p_close: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(19.0, 6.0), Vector2(22.5, 8.3))
	var p_long: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(10.0, 6.0), Vector2(22.5, 8.3))
	assert_true(float(p_close["goal_chance"]) > float(p_long["goal_chance"]), "Close shot has higher goal chance than long shot")

	att.fin = 18
	att.pot = 18
	var p_high_stats: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(16.0, 6.0), Vector2(22.5, 8.3))
	att.fin = 4
	att.pot = 4
	var p_low_stats: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(16.0, 6.0), Vector2(22.5, 8.3))
	assert_true(float(p_high_stats["goal_chance"]) > float(p_low_stats["goal_chance"]), "Higher FIN/POT yields higher goal chance")

	att.fin = 14
	att.pot = 10
	s_prob.get_player(7).position = Vector2(17.5, 6.0) # directly in Block Shadow
	var p_blocked_straight: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(16.0, 6.0), Vector2(22.5, 6.0))
	var p_blocked_cav: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(16.0, 6.0), Vector2(22.5, 6.0), "cavadinha")
	assert_true(float(p_blocked_straight["block_pass_prob"]) < 1.0, "Defender in Block Shadow reduces block_pass_prob")
	assert_approx(float(p_blocked_cav["block_pass_prob"]), 1.0, "Cavadinha ignores Block Shadow outside Goal Area")

	# Fura-Luva -> gk_beat_prob == 1.0
	att.fin = 20
	def_gk.fir = 8
	var p_pierce: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(19.0, 6.0), Vector2(22.5, 6.0))
	assert_approx(float(p_pierce["gk_beat_prob"]), 1.0, "Fura-Luva yields gk_beat_prob == 1.0")

	# GK outside Penalty Area -> gk_beat_prob == 1.0
	att.fin = 10
	def_gk.fir = 20
	def_gk.position = Vector2(14.0, 6.0)
	var p_open_goal: Dictionary = MatchRulesScript.estimate_shot_goal_probability(s_prob, att, Vector2(18.0, 6.0), Vector2(22.5, 6.0))
	assert_approx(float(p_open_goal["gk_beat_prob"]), 1.0, "GK outside Penalty Area yields gk_beat_prob == 1.0")
