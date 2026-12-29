extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")

const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const TacticalOverlaysScript: GDScript = preload("res://client/tactical_overlays.gd")


func _make_match() -> MatchStateScript:
	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("W1_L", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("W1_R", SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	state.turn_seed = 424242
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	# Park idle players out of the way along sidelines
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
# 1. Voleio / Chute de Primeira (14 pts, cd = 4)
# ------------------------------------------------------------------------------
func test_wave1_voleio_direct_pass_dribble_deviated_and_cooldown() -> void:
	# A. Direct pass -> Phase 2 shot WITHOUT Voleio is cancelled
	var state_no: MatchStateScript = _make_match()
	state_no.get_player(1).position = Vector2(15.0, 6.0)
	state_no.get_player(1).pas = 20
	state_no.get_player(1).has_ball = true
	state_no.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(15.0, 6.0))
	state_no.get_player(2).position = Vector2(19.0, 6.0)
	state_no.get_player(2).fin = 20
	state_no.get_player(6).position = Vector2(21.5, 10.0) # GK away from goal center

	var ord_no: TurnOrdersScript = TurnOrdersScript.new()
	ord_no.team_id = SimConstantsScript.TeamSide.LEFT
	ord_no.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(19.0, 6.0), 2))
	ord_no.set_phase2(2, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var res_no: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_no, ord_no, TurnOrdersScript.new())
	assert_true(res_no.valid, "Orders valid")
	assert_true(res_no.has_event("phase2_action_cancelled"), "Phase 2 shot without Voleio cancelled")
	assert_eq(state_no.score_left, 0, "No goal without Voleio")

	# B. Direct pass -> Phase 2 dribble + shot WITH Voleio succeeds & consumes N+4 cooldown
	var state_yes: MatchStateScript = _make_match()
	state_yes.get_player(1).position = Vector2(15.0, 6.0)
	state_yes.get_player(1).pas = 20
	state_yes.get_player(1).has_ball = true
	state_yes.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(15.0, 6.0))
	var striker: PlayerStateScript = state_yes.get_player(2)
	striker.position = Vector2(17.0, 6.0)
	striker.mov = 10
	striker.fin = 20
	striker.pot = 15
	striker.equipped_skills.append("voleio")
	striker.skill_available_turn["voleio"] = 0
	state_yes.get_player(6).position = Vector2(21.5, 10.0)

	var ord_yes: TurnOrdersScript = TurnOrdersScript.new()
	ord_yes.team_id = SimConstantsScript.TeamSide.LEFT
	ord_yes.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(18.0, 6.0), 2))
	ord_yes.set_phase1(2, _make_order([Vector2(18.0, 6.0)]))
	ord_yes.set_phase2(2, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "voleio"))
	var res_yes: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_yes, ord_yes, TurnOrdersScript.new())
	assert_true(res_yes.valid, "Voleio with Phase 1 run + Phase 2 stationary volley valid")
	assert_true(not res_yes.has_event("control_pause_started"), "First-time Voleio skips control pause when stationary in Phase 2")
	assert_true(res_yes.has_event("skill_triggered"), "Voleio triggered")
	assert_eq(state_yes.score_left, 1, "Goal scored with Voleio")
	assert_eq(striker.skill_available_turn["voleio"], 5, "Used on turn 1 -> available turn 5 (N + 4)")

	# C. Intercepted pass cancels Phase 2 Voleio WITHOUT spending cooldown
	var state_int: MatchStateScript = _make_match()
	state_int.turn_number = 3
	state_int.get_player(1).position = Vector2(14.0, 6.0)
	state_int.get_player(1).pas = 20
	state_int.get_player(1).has_ball = true
	state_int.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(14.0, 6.0))
	state_int.get_player(2).position = Vector2(19.0, 6.0)
	state_int.get_player(2).fin = 20
	state_int.get_player(2).equipped_skills.append("voleio")
	state_int.get_player(2).skill_available_turn["voleio"] = 0
	state_int.get_player(7).position = Vector2(16.5, 6.0) # intercepts pass

	var ord_int: TurnOrdersScript = TurnOrdersScript.new()
	ord_int.team_id = SimConstantsScript.TeamSide.LEFT
	ord_int.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(19.0, 6.0), 2))
	ord_int.set_phase2(2, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "voleio"))
	var res_int: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_int, ord_int, TurnOrdersScript.new())
	assert_true(res_int.has_event("pass_intercepted"), "Pass intercepted")
	assert_true(res_int.has_event("phase2_action_cancelled"), "Phase 2 Voleio cancelled")
	assert_eq(state_int.get_player(2).skill_available_turn["voleio"], 0, "Voleio cooldown NOT spent when pass intercepted")


# ------------------------------------------------------------------------------
# 2. Chute Colocado (Curva) (18 pts, cd = 4)
# ------------------------------------------------------------------------------
func test_wave1_chute_colocado_bezier_sagitta_block_bypass_and_gk_chord() -> void:
	# Verify exact sagitta formula min(1.6, 0.20 * d)
	var t_short: SkillEngineScript.TrajectorySpec = SkillEngineScript.build_chute_colocado_trajectory(Vector2(17.5, 6.0), Vector2(22.5, 6.0), 1)
	assert_approx(t_short.sagitta, 1.0, "d=5 -> sagitta=1.0")
	assert_approx(t_short.evaluate_bezier(0.5).y, 7.0, "Midpoint displaced laterally by +1.0")

	var t_long: SkillEngineScript.TrajectorySpec = SkillEngineScript.build_chute_colocado_trajectory(Vector2(12.5, 6.0), Vector2(22.5, 6.0), -1)
	assert_approx(t_long.sagitta, 1.6, "d=10 -> sagitta capped at 1.6")
	assert_approx(t_long.evaluate_bezier(0.5).y, 4.4, "Negative curve_side displaces by -1.6")

	# A. Bypasses straight-line Block Shadow defender AND curves around normal GK zone border (1.4)
	var state: MatchStateScript = _make_match()
	var shooter: PlayerStateScript = state.get_player(1)
	shooter.position = Vector2(14.0, 6.0)
	shooter.fin = 20
	shooter.pot = 15
	shooter.has_ball = true
	shooter.equipped_skills.append("chute_colocado")
	shooter.skill_available_turn["chute_colocado"] = 0
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, shooter.position)

	# Defender on straight chord inside 2.5 casas (would block a straight shot!)
	state.get_player(7).position = Vector2(15.5, 6.08)
	# GK positioned at (20.5, 6.0) with ALC=20 -> base width=2.60, at d=8.52 -> scale=1.065 -> width=2.769 (half=1.384 < 1.4)
	var gk: PlayerStateScript = state.get_player(6)
	gk.position = Vector2(20.5, 6.0)
	gk.alc = 20
	gk.fir = 20

	var ord: TurnOrdersScript = TurnOrdersScript.new()
	ord.team_id = SimConstantsScript.TeamSide.LEFT
	ord.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.5), -1, "chute_colocado", {"curve_side": 1}))
	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, ord, TurnOrdersScript.new())
	assert_true(res.valid, "Chute Colocado order valid")
	assert_true(not res.has_event("shot_blocked"), "Curved trajectory bypasses straight-line Block Shadow defender")
	assert_true(not res.has_event("gk_clean_catch"), "Curves past normal GK zone edge oriented by origin->aim chord")
	assert_eq(state.score_left, 1, "Chute Colocado scores goal")
	assert_eq(shooter.skill_available_turn["chute_colocado"], 5, "Cooldown N + 4 applied")

	# B. Defender positioned ON the physical curve (<= 0.30 width within 2.5 casas) still blocks
	var state_blk: MatchStateScript = _make_match()
	var sh2: PlayerStateScript = state_blk.get_player(1)
	sh2.position = Vector2(12.5, 6.0)
	sh2.fin = 20
	sh2.pot = 12
	sh2.has_ball = true
	sh2.equipped_skills.append("chute_colocado")
	state_blk.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh2.position)

	var traj_blk: SkillEngineScript.TrajectorySpec = SkillEngineScript.build_chute_colocado_trajectory(Vector2(12.5, 6.0), Vector2(22.5, 6.0), 1)
	state_blk.get_player(7).position = traj_blk.evaluate_bezier(0.20) # ~2.1 casas from shooter right on curve

	var ord_blk: TurnOrdersScript = TurnOrdersScript.new()
	ord_blk.team_id = SimConstantsScript.TeamSide.LEFT
	ord_blk.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "chute_colocado", {"curve_side": 1}))
	var res_blk: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_blk, ord_blk, TurnOrdersScript.new())
	assert_true(res_blk.has_event("shot_blocked"), "Defender standing physically on Bezier curve blocks Chute Colocado")
	assert_eq(state_blk.score_left, 0, "Blocked shot does not score")


# ------------------------------------------------------------------------------
# 3. Cavadinha (15 pts, cd = 4)
# ------------------------------------------------------------------------------
func test_wave1_cavadinha_speed_block_ignore_and_goal_area_interception() -> void:
	# A. 65% speed, ignores Block Shadow, chips over GK standing outside Goal Area (x=19.0)
	var state: MatchStateScript = _make_match()
	var sh: PlayerStateScript = state.get_player(1)
	sh.position = Vector2(16.0, 6.0)
	sh.fin = 20
	sh.pot = 10 # base ball speed 9.0 -> 65% = 5.85
	sh.has_ball = true
	sh.equipped_skills.append("cavadinha")
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh.position)
	state.get_player(7).position = Vector2(17.5, 6.0) # directly in front (Block Shadow ignored)
	state.get_player(6).position = Vector2(19.0, 6.0) # GK outside Goal Area [20.5, 22.5] -> chipped!
	state.get_player(6).alc = 20
	state.get_player(6).fir = 20

	var ord: TurnOrdersScript = TurnOrdersScript.new()
	ord.team_id = SimConstantsScript.TeamSide.LEFT
	ord.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "cavadinha"))
	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, ord, TurnOrdersScript.new())
	assert_true(res.valid, "Cavadinha valid")
	var launch_ev: CoreSimScript.SimEvent = res.get_first_event("ball_launched")
	assert_approx(float(launch_ev.meta["speed"]), 9.0 * 0.65, "Cavadinha travels at 65% ball speed")
	assert_true(not res.has_event("shot_blocked"), "Cavadinha ignores Block Shadow")
	assert_true(not res.has_event("gk_clean_catch"), "Cavadinha chips GK outside Goal Area")
	assert_eq(state.score_left, 1, "Cavadinha scores over advancing GK")
	assert_eq(sh.skill_available_turn["cavadinha"], 5, "Cooldown N + 4")

	# B. Intercepted by GK inside Goal Area respecting FIN_ef vs FIR
	var state_gk: MatchStateScript = _make_match()
	var sh_gk: PlayerStateScript = state_gk.get_player(1)
	sh_gk.position = Vector2(18.0, 6.0)
	sh_gk.fin = 10
	sh_gk.pot = 10
	sh_gk.has_ball = true
	sh_gk.equipped_skills.append("cavadinha")
	state_gk.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh_gk.position)
	state_gk.get_player(6).position = Vector2(21.5, 6.0) # inside Goal Area
	state_gk.get_player(6).alc = 15
	state_gk.get_player(6).fir = 12 # >= 10 - 2 -> clean catch!

	var ord_gk: TurnOrdersScript = TurnOrdersScript.new()
	ord_gk.team_id = SimConstantsScript.TeamSide.LEFT
	ord_gk.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "cavadinha"))
	var res_gk: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_gk, ord_gk, TurnOrdersScript.new())
	assert_true(res_gk.has_event("gk_clean_catch"), "GK inside Goal Area catches Cavadinha when FIR >= FIN_ef - 2")
	assert_eq(state_gk.score_left, 0, "Caught Cavadinha does not score")

	# C. Intercepted by outfield defender positioned inside Goal Area
	var state_def: MatchStateScript = _make_match()
	var sh_def: PlayerStateScript = state_def.get_player(1)
	sh_def.position = Vector2(18.0, 6.0)
	sh_def.fin = 20
	sh_def.has_ball = true
	sh_def.equipped_skills.append("cavadinha")
	state_def.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh_def.position)
	state_def.get_player(6).position = Vector2(21.5, 10.0) # GK away
	state_def.get_player(7).position = Vector2(21.0, 6.0) # Outfield defender inside Goal Area!
	state_def.get_player(7).def = 15

	var ord_def: TurnOrdersScript = TurnOrdersScript.new()
	ord_def.team_id = SimConstantsScript.TeamSide.LEFT
	ord_def.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "cavadinha"))
	var res_def: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_def, ord_def, TurnOrdersScript.new())
	assert_true(res_def.has_event("cavadinha_intercepted"), "Defender inside Goal Area intercepts Cavadinha")
	assert_eq(state_def.score_left, 0, "Intercepted Cavadinha does not score")


# ------------------------------------------------------------------------------
# 4. Bombeta (12 pts, cd = 4)
# ------------------------------------------------------------------------------
func test_wave1_bombeta_stationary_windup_050_fin_cap_22_and_speed_boost() -> void:
	# A. Reject Bombeta if paired with movement in same phase
	var state_mv: MatchStateScript = _make_match()
	var sh_mv: PlayerStateScript = state_mv.get_player(1)
	sh_mv.position = Vector2(17.0, 6.0)
	sh_mv.has_ball = true
	sh_mv.equipped_skills.append("bombeta")
	state_mv.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh_mv.position)

	var ord_mv: TurnOrdersScript = TurnOrdersScript.new()
	ord_mv.team_id = SimConstantsScript.TeamSide.LEFT
	ord_mv.set_phase1(1, _make_order([Vector2(18.0, 6.0)], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "bombeta"))
	var val_mv: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state_mv, ord_mv)
	assert_true(not val_mv.is_valid, "Bombeta with movement rejected")
	assert_true(val_mv.has_error_code(SkillEngineScript.ERR_BOMBETA_REQUIRES_STATIONARY), "Returns ERR_BOMBETA_REQUIRES_STATIONARY")

	# B. Wind-up 0.50s is stealable by orthogonal run at 1 cell (0.40s < 0.50s)
	var state_wu: MatchStateScript = _make_match()
	var sh_wu: PlayerStateScript = state_wu.get_player(1)
	sh_wu.position = Vector2(18.0, 6.0)
	sh_wu.fin = 20
	sh_wu.has_ball = true
	sh_wu.equipped_skills.append("bombeta")
	state_wu.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh_wu.position)
	state_wu.get_player(7).position = Vector2(18.0, 5.0) # 1 cell orthogonal

	var l_wu: TurnOrdersScript = TurnOrdersScript.new()
	l_wu.team_id = SimConstantsScript.TeamSide.LEFT
	l_wu.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "bombeta"))
	var r_wu: TurnOrdersScript = TurnOrdersScript.new()
	r_wu.team_id = SimConstantsScript.TeamSide.RIGHT
	r_wu.set_phase1(7, _make_order([Vector2(18.0, 6.0)]))
	var res_wu: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_wu, l_wu, r_wu)
	assert_true(res_wu.has_event("windup_stolen_run"), "Orthogonal run (0.40s) steals Bombeta during 0.50s wind-up")

	# C. Stationary Bombeta: +20% ball speed, +4 FIN capped at 22 before decay (FIN 20 -> 22 pierces FIR 12 at d=4.5, does NOT pierce FIR 13)
	var state_ok: MatchStateScript = _make_match()
	var sh_ok: PlayerStateScript = state_ok.get_player(1)
	sh_ok.position = Vector2(18.0, 6.0) # d = 4.5 <= 6.0 (zero decay)
	sh_ok.fin = 20
	sh_ok.pot = 10 # base speed 9.0 -> +20% = 10.8
	sh_ok.has_ball = true
	sh_ok.equipped_skills.append("bombeta")
	state_ok.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh_ok.position)
	state_ok.get_player(6).position = Vector2(21.5, 6.0)
	state_ok.get_player(6).alc = 20
	state_ok.get_player(6).fir = 12 # 22 >= 12 + 10 -> PIERCE_GOAL!

	var ord_ok: TurnOrdersScript = TurnOrdersScript.new()
	ord_ok.team_id = SimConstantsScript.TeamSide.LEFT
	ord_ok.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "bombeta"))
	var res_ok: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_ok, ord_ok, TurnOrdersScript.new())
	var l_ev: CoreSimScript.SimEvent = res_ok.get_first_event("ball_launched")
	assert_approx(float(l_ev.meta["speed"]), 9.0 * 1.20, "Bombeta +20% ball speed applied")
	assert_true(res_ok.has_event("gk_pierced"), "FIN 20 + 4 capped at 22 pierces FIR 12")
	assert_eq(state_ok.score_left, 1, "Bombeta pierces GK and scores")
	assert_eq(sh_ok.skill_available_turn["bombeta"], 5, "Cooldown N + 4")

	# Verify cap 22 is strictly enforced (vs FIR 13 -> 22 < 13 + 10 = 23 -> rebound, not pierce)
	var state_cap: MatchStateScript = _make_match()
	var sh_cap: PlayerStateScript = state_cap.get_player(1)
	sh_cap.position = Vector2(18.0, 6.0)
	sh_cap.fin = 20
	sh_cap.pot = 10
	sh_cap.has_ball = true
	sh_cap.equipped_skills.append("bombeta")
	state_cap.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh_cap.position)
	state_cap.get_player(6).position = Vector2(21.5, 6.0)
	state_cap.get_player(6).alc = 20
	state_cap.get_player(6).fir = 13

	var ord_cap: TurnOrdersScript = TurnOrdersScript.new()
	ord_cap.team_id = SimConstantsScript.TeamSide.LEFT
	ord_cap.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "bombeta"))
	var res_cap: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_cap, ord_cap, TurnOrdersScript.new())
	assert_true(res_cap.has_event("gk_rebound"), "Cap 22 vs FIR 13 produces rebound (not pierce)")
	assert_eq(state_cap.score_left, 0, "Not pierced at FIR 13")


# ------------------------------------------------------------------------------
# 5. Corte Seco / Finta (15 pts, cd = 4)
# ------------------------------------------------------------------------------
func test_wave1_corte_seco_dri_plus_8_and_slide_dodge_during_dribble_and_windup() -> void:
	# A. +8 DRI wins 1v1 duel + dodges active slide tackle while dribbling
	var state: MatchStateScript = _make_match()
	var carrier: PlayerStateScript = state.get_player(1)
	carrier.position = Vector2(10.2, 6.0)
	carrier.mov = 10
	carrier.dri = 8 # base 8 + 8 = 16 > defender DEF 14
	carrier.has_ball = true
	carrier.equipped_skills.append("corte_seco")
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, carrier.position)

	var slider: PlayerStateScript = state.get_player(7)
	slider.position = Vector2(11.0, 4.2) # crosses (11,6) at t=1.8/4.0=0.45s, while carrier is at x=10.965 (dist=0.035 <= 0.35)
	slider.mov = 10
	var dueler: PlayerStateScript = state.get_player(8)
	dueler.position = Vector2(12.5, 6.0)
	dueler.def = 14

	var l_ord: TurnOrdersScript = TurnOrdersScript.new()
	l_ord.team_id = SimConstantsScript.TeamSide.LEFT
	l_ord.set_phase1(1, _make_order([Vector2(14.0, 6.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "corte_seco"))
	var r_ord: TurnOrdersScript = TurnOrdersScript.new()
	r_ord.team_id = SimConstantsScript.TeamSide.RIGHT
	r_ord.set_phase1(7, _make_order([Vector2(11.0, 7.2)], SimConstantsScript.ActionType.SLIDE_TACKLE))

	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, r_ord)
	assert_true(res.valid, "Corte Seco dribble + duel valid")
	assert_true(res.has_event("slide_tackle_dodged"), "Corte Seco dodges slide tackle while dribbling")
	assert_true(res.has_event("duel_won_dribbler"), "Corte Seco +8 DRI (16 > 14) wins 1v1 duel")
	assert_true(carrier.has_ball, "Carrier retains ball after slide dodge and duel")
	assert_eq(carrier.skill_available_turn["corte_seco"], 5, "Cooldown N + 4")

	# B. Dodges slide tackle EVEN DURING WIND-UP!
	var state_wu: MatchStateScript = _make_match()
	var sh_wu: PlayerStateScript = state_wu.get_player(1)
	sh_wu.position = Vector2(18.0, 6.0)
	sh_wu.fin = 20
	sh_wu.pot = 10
	sh_wu.has_ball = true
	sh_wu.equipped_skills.append("corte_seco")
	state_wu.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, sh_wu.position)
	state_wu.get_player(6).position = Vector2(21.5, 10.0) # GK away
	state_wu.get_player(7).position = Vector2(18.0, 5.0)
	state_wu.get_player(7).mov = 10

	var l_wu: TurnOrdersScript = TurnOrdersScript.new()
	l_wu.team_id = SimConstantsScript.TeamSide.LEFT
	l_wu.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "corte_seco"))
	var r_wu: TurnOrdersScript = TurnOrdersScript.new()
	r_wu.team_id = SimConstantsScript.TeamSide.RIGHT
	r_wu.set_phase1(7, _make_order([Vector2(18.0, 7.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))

	var res_wu: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state_wu, l_wu, r_wu)
	assert_true(res_wu.has_event("slide_tackle_dodged"), "Corte Seco dodges slide tackle during wind-up")
	assert_true(not res_wu.has_event("windup_stolen_slide"), "Wind-up NOT stolen by slide tackle")
	assert_eq(state_wu.score_left, 1, "Shot completes and scores after dodging slide in wind-up")


# ------------------------------------------------------------------------------
# 6. HUD Controls (Q/W/E + F curve toggle) & TacticalOverlays Wave 1 Projection
# ------------------------------------------------------------------------------
func test_wave1_hud_qwe_controls_and_overlay_projection() -> void:
	var state: MatchStateScript = _make_match()
	state.turn_number = 2
	var p1: PlayerStateScript = state.get_player(1)
	p1.position = Vector2(16.0, 6.0)
	p1.fin = 20
	p1.has_ball = true
	p1.equipped_skills.assign(["chute_colocado", "bombeta", "corte_seco"] as Array[String])
	p1.skill_available_turn["chute_colocado"] = 0
	p1.skill_available_turn["bombeta"] = 0
	p1.skill_available_turn["corte_seco"] = 5 # on cooldown!
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, p1.position)
	state.get_player(6).position = Vector2(21.5, 6.0)
	state.get_player(6).fir = 12

	var pv: PitchViewScript = PitchViewScript.new()
	var rig: CameraRigScript = CameraRigScript.new()
	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, rig)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	var rejections: Array[String] = []
	ic.input_rejected.connect(func(code: String, _m: String) -> void: rejections.append(code))

	ic.handle_primary_click(Vector2(16.0, 6.0))
	assert_eq(ic.selected_player_id, 1, "Player 1 selected")

	# Q arms chute_colocado, F toggles curve side
	var key_q: InputEventKey = InputEventKey.new()
	key_q.keycode = KEY_Q
	key_q.pressed = true
	ic.handle_key_event(key_q)
	assert_eq(ic.armed_skill_id, "chute_colocado", "Q armed slot 0 (chute_colocado)")
	assert_eq(ic.skill_curve_side, 1, "Initial curve side is +1")

	var key_f: InputEventKey = InputEventKey.new()
	key_f.keycode = KEY_F
	key_f.pressed = true
	ic.handle_key_event(key_f)
	assert_eq(ic.skill_curve_side, -1, "F toggles curve side when chute_colocado is armed")

	ic.handle_primary_click(Vector2(22.5, 6.0))
	var p1_ord: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_eq(p1_ord.skill_id, "chute_colocado", "Shot attached chute_colocado")
	assert_eq(int(p1_ord.skill_params.get("curve_side", 0)), -1, "Curve side param saved")
	assert_eq(ic.armed_skill_id, "", "Armed skill cleared after shot commit")

	# TacticalOverlays reflects curved shot
	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	var ov_curve: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var sp_curve: Dictionary = ov_curve["shot_projection"] as Dictionary
	assert_true(bool(sp_curve["is_curved"]), "Overlay detects curved chute_colocado")
	assert_approx(float(sp_curve["sagitta"]), 1.3, "d=6.5 -> sagitta=1.3")

	# W arms Bombeta -> click goal -> overlay shows FIN_ef 22 vs FIR 12 = Fura-Luva
	var key_w: InputEventKey = InputEventKey.new()
	key_w.keycode = KEY_W
	key_w.pressed = true
	ic.handle_key_event(key_w)
	assert_eq(ic.armed_skill_id, "bombeta", "W armed slot 1 (bombeta)")
	ic.handle_primary_click(Vector2(22.5, 6.0))
	var ov_bomb: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var sp_bomb: Dictionary = ov_bomb["shot_projection"] as Dictionary
	assert_eq(int(sp_bomb["fin_effective"]), 22, "Overlay projects Bombeta FIN_ef = 22")
	assert_eq(int(sp_bomb["gk_outcome"]), SimConstantsScript.GkSaveOutcome.PIERCE_GOAL, "Overlay projects Fura-Luva vs FIR 12")

	# E attempts corte_seco (on cooldown until turn 5) -> rejected
	var key_e: InputEventKey = InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	ic.handle_key_event(key_e)
	assert_true(rejections.has("ERR_SKILL_ON_COOLDOWN"), "Cooldown skill rejected via E hotkey")

	ov.free()
	ic.free()
	rig.free()
	pv.free()
