extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const SkillHooksScript: GDScript = preload("res://core_sim/skill_hooks.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")

const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const TacticalOverlaysScript: GDScript = preload("res://client/tactical_overlays.gd")


func _make_match() -> MatchStateScript:
	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("W5_L", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("W5_R", SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 10, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	state.turn_seed = 555999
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
	po.waypoints = wps
	po.action_type = action
	po.action_target = target
	po.target_player_id = target_id
	po.skill_id = skill_id
	po.skill_params = skill_params
	return po


func _find_event(res: CoreSimScript.TurnResult, event_type: String, actor_id: int = -1) -> CoreSimScript.SimEvent:
	for ev: CoreSimScript.SimEvent in res.events:
		if ev.event_type == event_type and (actor_id < 0 or ev.actor_id == actor_id):
			return ev
	return null


func test_ponte_zone_width_cap_34_and_vs_chute_colocado_16_vs_17() -> void:
	# 1. Formula check: base cap 2.8 (half = 1.4), Ponte +30% capped at 3.4 (half = 1.7)
	var base_w: float = AttributeFormulasScript.gk_effective_zone_width(20, 10.0, false)
	var ponte_w: float = AttributeFormulasScript.gk_effective_zone_width(20, 10.0, true)
	assert_approx(base_w, 2.8, "Baseline max GK zone width capped at 2.8")
	assert_approx(ponte_w, 3.4, "Ponte +30% GK zone width capped at 3.4")

	# 2. Chute Colocado (sagitta = 1.6 at midpoint x=18.5) vs GK (ALC=20) at (18.5, 6.0):
	#    Without Ponte (half_w = 1.4 < 1.6) -> shot curves around GK and scores!
	var s_base: MatchStateScript = _make_match()
	var shooter_b: PlayerStateScript = s_base.get_player(1)
	var gk_b: PlayerStateScript = s_base.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)
	shooter_b.position = Vector2(14.5, 6.0)
	shooter_b.fin = 20
	shooter_b.pot = 10
	shooter_b.has_ball = true
	shooter_b.equipped_skills = ["chute_colocado"]
	gk_b.position = Vector2(18.5, 6.0) # Peak sagitta point (d=8.0 -> midpoint x=18.5, y=6.0+1.6=7.6)
	gk_b.alc = 20
	gk_b.fir = 18
	s_base.ball.set_owned_by(shooter_b.player_id, shooter_b.team_id, shooter_b.position)

	var lb: TurnOrdersScript = TurnOrdersScript.new()
	lb.team_id = SimConstantsScript.TeamSide.LEFT
	lb.turn_number = s_base.turn_number
	lb.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "chute_colocado", {"curve_side": 1}))
	var rb: TurnOrdersScript = TurnOrdersScript.new()
	rb.team_id = SimConstantsScript.TeamSide.RIGHT
	rb.turn_number = s_base.turn_number
	var res_b: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_base, lb, rb, false)
	assert_true(res_b.valid, "Chute Colocado vs base GK turn valid")
	assert_eq(res_b.stoppage_reason, "goal", "Chute Colocado sagitta 1.6 bypasses base GK half-width 1.4 and scores")

	# 3. Same shot with Ponte active (half_w = 1.7 > 1.6) -> GK catches cleanly!
	var s_p: MatchStateScript = _make_match()
	var shooter_p: PlayerStateScript = s_p.get_player(1)
	var gk_p: PlayerStateScript = s_p.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)
	shooter_p.position = Vector2(14.5, 6.0)
	shooter_p.fin = 20
	shooter_p.pot = 10
	shooter_p.has_ball = true
	shooter_p.equipped_skills = ["chute_colocado"]
	gk_p.position = Vector2(18.5, 6.0)
	gk_p.alc = 20
	gk_p.fir = 18
	gk_p.equipped_skills = ["ponte"]
	s_p.ball.set_owned_by(shooter_p.player_id, shooter_p.team_id, shooter_p.position)

	var lp: TurnOrdersScript = TurnOrdersScript.new()
	lp.team_id = SimConstantsScript.TeamSide.LEFT
	lp.turn_number = s_p.turn_number
	lp.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "chute_colocado", {"curve_side": 1}))
	var rp: TurnOrdersScript = TurnOrdersScript.new()
	rp.team_id = SimConstantsScript.TeamSide.RIGHT
	rp.turn_number = s_p.turn_number
	rp.set_phase1(gk_p.player_id, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "ponte"))

	var t_p: int = s_p.turn_number
	var res_p: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_p, lp, rp, false)
	assert_true(res_p.valid, "Chute Colocado vs Ponte GK turn valid")
	assert_true(res_p.stoppage_reason != "goal", "Ponte half-width 1.7 stops Chute Colocado sagitta 1.6")
	assert_true(_find_event(res_p, "gk_clean_catch", gk_p.player_id) != null, "Ponte GK made clean catch")
	assert_true(gk_p.has_ball, "GK holds possession after Ponte save")
	assert_eq(int(gk_p.skill_available_turn.get("ponte", -1)), t_p + 4, "Ponte uses cd=4")


func test_reposicao_relampago_backpass_clean_catch_rebound_and_phase1_block() -> void:
	# 1. Clean catch -> Phase 2 pass: compare baseline vs Reposição Relâmpago
	var s_base: MatchStateScript = _make_match()
	var sh_b: PlayerStateScript = s_base.get_player(1)
	var gk_b: PlayerStateScript = s_base.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)
	var mate_b: PlayerStateScript = s_base.get_player(7)
	sh_b.position = Vector2(18.0, 6.0)
	sh_b.fin = 10
	sh_b.pot = 10
	sh_b.has_ball = true
	gk_b.position = Vector2(21.5, 6.0)
	gk_b.alc = 16
	gk_b.fir = 14 # FIN <= FIR + 2 -> CLEAN_CATCH
	gk_b.pas = 20
	gk_b.pot = 10
	mate_b.position = Vector2(14.5, 2.0)
	s_base.ball.set_owned_by(sh_b.player_id, sh_b.team_id, sh_b.position)

	var lb: TurnOrdersScript = TurnOrdersScript.new()
	lb.team_id = SimConstantsScript.TeamSide.LEFT
	lb.turn_number = s_base.turn_number
	lb.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rb: TurnOrdersScript = TurnOrdersScript.new()
	rb.team_id = SimConstantsScript.TeamSide.RIGHT
	rb.turn_number = s_base.turn_number
	rb.set_phase2(gk_b.player_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, mate_b.position, mate_b.player_id))
	var res_b: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_base, lb, rb, false)
	assert_true(_find_event(res_b, "control_pause_started", gk_b.player_id) != null, "Baseline GK pauses 0.20s after clean catch before Phase 2 pass")

	var s_rep: MatchStateScript = _make_match()
	var sh_r: PlayerStateScript = s_rep.get_player(1)
	var gk_r: PlayerStateScript = s_rep.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)
	var mate_r: PlayerStateScript = s_rep.get_player(7)
	sh_r.position = Vector2(18.0, 6.0)
	sh_r.fin = 10
	sh_r.pot = 10
	sh_r.has_ball = true
	gk_r.position = Vector2(21.5, 6.0)
	gk_r.alc = 16
	gk_r.fir = 14
	gk_r.pas = 20
	gk_r.pot = 10
	gk_r.equipped_skills = ["reposicao_relampago"]
	mate_r.position = Vector2(14.5, 2.0)
	s_rep.ball.set_owned_by(sh_r.player_id, sh_r.team_id, sh_r.position)

	var lr: TurnOrdersScript = TurnOrdersScript.new()
	lr.team_id = SimConstantsScript.TeamSide.LEFT
	lr.turn_number = s_rep.turn_number
	lr.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rr: TurnOrdersScript = TurnOrdersScript.new()
	rr.team_id = SimConstantsScript.TeamSide.RIGHT
	rr.turn_number = s_rep.turn_number
	rr.set_phase2(gk_r.player_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, mate_r.position, mate_r.player_id, "reposicao_relampago"))

	var t_r: int = s_rep.turn_number
	var res_r: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_rep, lr, rr, false)
	assert_true(res_r.valid, "Reposição Relâmpago clean catch -> Phase 2 pass valid")
	assert_true(_find_event(res_r, "control_pause_started", gk_r.player_id) == null, "Reposição Relâmpago eliminates 0.20s control pause")
	var launch_ev: CoreSimScript.SimEvent = _find_event(res_r, "ball_launched", gk_r.player_id)
	assert_true(launch_ev != null, "GK launched Phase 2 distribution")
	if launch_ev != null:
		assert_approx(float(launch_ev.meta["speed"]), 9.0 * 1.25, "Reposição Relâmpago adds +25% ball speed (9.0 -> 11.25)")
	assert_true(res_r.duration <= res_b.duration - 0.35, "Reposição saves 0.20s pause + 0.14s windup + faster flight (base=%.3f, rep=%.3f)" % [res_b.duration, res_r.duration])
	assert_true(mate_r.has_ball, "Teammate received fast distribution")
	assert_eq(int(gk_r.skill_available_turn.get("reposicao_relampago", -1)), t_r + 3, "Reposição Relâmpago uses cd=3")

	# 2. Teammate back-pass -> Phase 2 pass with Reposição Relâmpago
	var s_bp: MatchStateScript = _make_match()
	var gk_bp: PlayerStateScript = s_bp.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
	var def_bp: PlayerStateScript = s_bp.get_player(1)
	var fwd_bp: PlayerStateScript = s_bp.get_player(2)
	gk_bp.position = Vector2(1.0, 6.0)
	gk_bp.pas = 20
	gk_bp.pot = 10
	gk_bp.equipped_skills = ["reposicao_relampago"]
	def_bp.position = Vector2(5.0, 6.0)
	def_bp.pas = 20
	def_bp.pot = 10
	def_bp.has_ball = true
	fwd_bp.position = Vector2(8.0, 3.0)
	s_bp.ball.set_owned_by(def_bp.player_id, def_bp.team_id, def_bp.position)

	var l_bp: TurnOrdersScript = TurnOrdersScript.new()
	l_bp.team_id = SimConstantsScript.TeamSide.LEFT
	l_bp.turn_number = s_bp.turn_number
	l_bp.set_phase1(def_bp.player_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, gk_bp.position, gk_bp.player_id))
	l_bp.set_phase2(gk_bp.player_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, fwd_bp.position, fwd_bp.player_id, "reposicao_relampago"))
	var res_bp: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_bp, l_bp, TurnOrdersScript.new(), false)
	assert_true(_find_event(res_bp, "control_pause_started", gk_bp.player_id) == null, "Back-pass Reposição skips 0.20s control pause")
	assert_true(_find_event(res_bp, "skill_triggered", gk_bp.player_id) != null, "Back-pass triggers Reposição Relâmpago")
	assert_true(fwd_bp.has_ball, "Forward received quick distribution from GK back-pass")

	# 3. Rebound is NOT suppressed (FIN_eff=20 > FIR+2=12 -> gk_rebound still fires and skill not consumed)
	var s_reb: MatchStateScript = _make_match()
	var sh_reb: PlayerStateScript = s_reb.get_player(1)
	var gk_reb: PlayerStateScript = s_reb.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)
	var mate_reb: PlayerStateScript = s_reb.get_player(7)
	sh_reb.position = Vector2(18.0, 6.0)
	sh_reb.fin = 20
	sh_reb.pot = 10
	sh_reb.has_ball = true
	gk_reb.position = Vector2(21.5, 6.0)
	gk_reb.alc = 16
	gk_reb.fir = 14 # 14+2=16 < FIN_eff=20 < 14+10=24 -> REBOUND!
	gk_reb.pot = 10
	gk_reb.equipped_skills = ["reposicao_relampago"]
	mate_reb.position = Vector2(14.5, 2.0)
	s_reb.ball.set_owned_by(sh_reb.player_id, sh_reb.team_id, sh_reb.position)

	var l_reb: TurnOrdersScript = TurnOrdersScript.new()
	l_reb.team_id = SimConstantsScript.TeamSide.LEFT
	l_reb.turn_number = s_reb.turn_number
	l_reb.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var r_reb: TurnOrdersScript = TurnOrdersScript.new()
	r_reb.team_id = SimConstantsScript.TeamSide.RIGHT
	r_reb.turn_number = s_reb.turn_number
	r_reb.set_phase2(gk_reb.player_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, mate_reb.position, mate_reb.player_id, "reposicao_relampago"))

	var res_reb: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_reb, l_reb, r_reb, false)
	assert_true(_find_event(res_reb, "gk_rebound", gk_reb.player_id) != null, "Reposição Relâmpago does NOT suppress rebound")
	assert_true(gk_reb.is_skill_available("reposicao_relampago", s_reb.turn_number), "Cooldown not consumed when shot results in rebound")

	# 4. Forbidden in Phase 1
	var s_p1: MatchStateScript = _make_match()
	var gk_p1: PlayerStateScript = s_p1.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
	gk_p1.equipped_skills = ["reposicao_relampago"]
	gk_p1.has_ball = true
	s_p1.ball.set_owned_by(gk_p1.player_id, gk_p1.team_id, gk_p1.position)
	var l_p1: TurnOrdersScript = TurnOrdersScript.new()
	l_p1.team_id = SimConstantsScript.TeamSide.LEFT
	l_p1.turn_number = s_p1.turn_number
	l_p1.set_phase1(gk_p1.player_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(5.0, 6.0), -1, "reposicao_relampago"))
	var val_p1: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(s_p1, l_p1)
	assert_true(not val_p1.is_valid, "Reposição Relâmpago rejected in Phase 1")
	assert_true(val_p1.has_error_code(SkillEngineScript.ERR_REPOSICAO_REQUIRES_PHASE2_PASS), "Returns ERR_REPOSICAO_REQUIRES_PHASE2_PASS")


func test_saida_de_libero_plus_2_mov_and_plus_5_def_gk_outside_pa() -> void:
	# 1. +2 MOV allows LEFT GK (mov=8 -> 3.6 -> 5.6) to sprint outside Penalty Area (x=0.5 -> x=5.5) and win 1v1 duel (+5 DEF_GK)
	var s: MatchStateScript = _make_match()
	var gk: PlayerStateScript = s.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
	var att: PlayerStateScript = s.get_player(7)
	gk.position = Vector2(1.5, 6.0)
	gk.mov = 8 # base MOV = 3.6; with Saída de Líbero = 5.6
	gk.alc = 10
	gk.fis = 8 # DEF_GK = floor(0.5 * 18) = 9; outside PA with Líbero = 9 + 5 = 14!
	gk.dri = 10
	gk.equipped_skills = ["saida_de_libero"]
	att.position = Vector2(6.5, 6.0)
	att.dri = 12 # 12 > 9 (beats base GK), 12 <= 14 (loses to Líbero GK outside PA!)
	att.def = 0
	att.mov = 10
	att.has_ball = true
	s.ball.set_owned_by(att.player_id, att.team_id, att.position)

	var l: TurnOrdersScript = TurnOrdersScript.new()
	l.team_id = SimConstantsScript.TeamSide.LEFT
	l.turn_number = s.turn_number
	l.set_phase1(gk.player_id, _make_order([Vector2(6.5, 6.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "saida_de_libero"))
	var r: TurnOrdersScript = TurnOrdersScript.new()
	r.team_id = SimConstantsScript.TeamSide.RIGHT
	r.turn_number = s.turn_number
	r.set_phase1(att.player_id, _make_order([Vector2(5.2, 6.0)]))

	var t0: int = s.turn_number
	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s, l, r, false)
	assert_true(res.valid, "Saída de Líbero +2 MOV (5.0 <= 5.6) validated and simulated")
	var duel_ev: CoreSimScript.SimEvent = _find_event(res, "duel_won_defender", gk.player_id)
	assert_true(duel_ev != null, "Líbero GK +5 DEF_GK outside PA won 1v1 duel against DRI=12")
	if duel_ev != null:
		assert_eq(int(duel_ev.meta["def"]), 14, "Duel recorded DEF_GK + 5 = 14")
	assert_true(gk.has_ball, "Líbero GK took possession outside PA")
	assert_eq(int(gk.skill_available_turn.get("saida_de_libero", -1)), t0 + 4, "Saída de Líbero uses cd=4")


func test_lancamento_teleguiado_cap_50_radius_2_to_1_and_pa_check() -> void:
	# 1. From inside own PA, >10 cells: +15% accuracy capped at 50% and dispersion radius 2 -> 1
	var s: MatchStateScript = _make_match()
	var gk: PlayerStateScript = s.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
	var target_mate: PlayerStateScript = s.get_player(2)
	gk.position = Vector2(1.5, 6.0)
	gk.pas = 20
	gk.pot = 16
	gk.has_ball = true
	gk.equipped_skills = ["lancamento_teleguiado"]
	target_mate.position = Vector2(15.5, 6.0) # 14.0 cells > 10
	s.ball.set_owned_by(gk.player_id, gk.team_id, gk.position)

	var ord_ok: PhaseOrderScript = _make_order([], SimConstantsScript.ActionType.PASS_HIGH, target_mate.position, target_mate.player_id, "lancamento_teleguiado")
	var eng: SkillEngineScript = SkillEngineScript.new()
	var mods: SkillHooksScript.TurnStatModifiers = eng.get_action_modifiers(s, gk, ord_ok)
	var pr: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(
		gk.pas, gk.position, target_mate.position, true, MatchRulesScript.make_rng(123),
		mods.pass_accuracy_bonus, mods.pass_extreme_accuracy_cap, mods.dispersion_radius_delta
	)
	assert_approx(pr.exact_accuracy, 0.50, "Lançamento Teleguiado caps >10 cell accuracy at 50%")
	assert_eq(pr.dispersion_radius, 1, "Lançamento Teleguiado shrinks radius from 2 to 1")

	var l: TurnOrdersScript = TurnOrdersScript.new()
	l.team_id = SimConstantsScript.TeamSide.LEFT
	l.turn_number = s.turn_number
	l.set_phase1(gk.player_id, ord_ok)
	var t0: int = s.turn_number
	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s, l, TurnOrdersScript.new(), false)
	assert_true(res.valid, "Lançamento Teleguiado inside PA is valid")
	assert_true(_find_event(res, "skill_triggered", gk.player_id) != null, "Lançamento Teleguiado triggered")
	assert_eq(int(gk.skill_available_turn.get("lancamento_teleguiado", -1)), t0 + 4, "Lançamento Teleguiado uses cd=4")

	# 2. Outside own PA rejected!
	var s_out: MatchStateScript = _make_match()
	var gk_out: PlayerStateScript = s_out.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
	gk_out.position = Vector2(5.5, 6.0) # Outside LEFT PA (max x = 3.5)
	gk_out.has_ball = true
	gk_out.equipped_skills = ["lancamento_teleguiado"]
	s_out.ball.set_owned_by(gk_out.player_id, gk_out.team_id, gk_out.position)
	var l_out: TurnOrdersScript = TurnOrdersScript.new()
	l_out.team_id = SimConstantsScript.TeamSide.LEFT
	l_out.turn_number = s_out.turn_number
	l_out.set_phase1(gk_out.player_id, _make_order([], SimConstantsScript.ActionType.PASS_HIGH, Vector2(15.5, 6.0), -1, "lancamento_teleguiado"))
	var val_out: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(s_out, l_out)
	assert_true(not val_out.is_valid, "Lançamento Teleguiado outside own PA rejected")
	assert_true(val_out.has_error_code(SkillEngineScript.ERR_LANCAMENTO_TELEGUIADO_REQUIRES_PA), "Returns ERR_LANCAMENTO_TELEGUIADO_REQUIRES_PA")


func test_role_separation_outfield_skills_forbidden_on_gk_and_wave5_hud() -> void:
	# 1. PresetValidator + CoreSim reject outfield skills on GK & GK skills on outfielders
	var bad_preset: TeamPresetScript = PresetSerializerScript.create_default_preset("RoleBad", SimConstantsScript.TeamSide.LEFT)
	bad_preset.players[0].skills = ["bombeta"] # Outfield skill on GK!
	bad_preset.players[1].skills = ["ponte"]   # GK skill on outfielder!
	var pval: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(bad_preset, false)
	assert_true(not pval.is_valid, "PresetValidator forbids outfield skill on GK and GK skill on outfielder")

	var s: MatchStateScript = _make_match()
	var gk: PlayerStateScript = s.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
	var out_p: PlayerStateScript = s.get_player(1)
	gk.position = Vector2(1.0, 6.0)
	gk.alc = 16
	gk.mov = 8
	gk.pas = 20
	gk.equipped_skills = ["ponte", "saida_de_libero", "lancamento_teleguiado"]
	out_p.position = Vector2(15.5, 6.0)

	# Outfield skill submitted by GK rejected by CoreSim
	gk.equipped_skills.append("corte_seco")
	var l_bad_gk: TurnOrdersScript = TurnOrdersScript.new()
	l_bad_gk.team_id = SimConstantsScript.TeamSide.LEFT
	l_bad_gk.turn_number = s.turn_number
	l_bad_gk.set_phase1(gk.player_id, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "corte_seco"))
	var val_bad_gk: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(s, l_bad_gk)
	assert_true(not val_bad_gk.is_valid, "CoreSim rejects outfield skill on GK")
	assert_true(val_bad_gk.has_error_code(SkillEngineScript.ERR_SKILL_ROLE_MISMATCH), "Returns ERR_SKILL_ROLE_MISMATCH for GK")
	gk.equipped_skills.erase("corte_seco")

	# GK skill submitted by outfielder rejected by CoreSim
	var l_bad_out: TurnOrdersScript = TurnOrdersScript.new()
	l_bad_out.team_id = SimConstantsScript.TeamSide.LEFT
	l_bad_out.turn_number = s.turn_number
	l_bad_out.set_phase1(out_p.player_id, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "ponte"))
	var val_bad_out: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(s, l_bad_out)
	assert_true(not val_bad_out.is_valid, "CoreSim rejects GK skill on outfielder")
	assert_true(val_bad_out.has_error_code(SkillEngineScript.ERR_SKILL_ROLE_MISMATCH), "Returns ERR_SKILL_ROLE_MISMATCH for outfielder")

	# 2. HUD Q/W/E & Overlays for GK Wave 5 skills
	gk.has_ball = true
	s.ball.set_owned_by(gk.player_id, gk.team_id, gk.position)
	var pv: PitchViewScript = PitchViewScript.new()
	var rig: CameraRigScript = CameraRigScript.new()
	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, rig)
	ic.bind_match_state(s, SimConstantsScript.TeamSide.LEFT)
	ic.select_player(gk.player_id)

	var key_q: InputEventKey = InputEventKey.new()
	key_q.keycode = KEY_Q
	key_q.pressed = true
	ic.handle_key_event(key_q)
	assert_eq(ic.current_orders.get_phase1(gk.player_id).skill_id, "ponte", "Q toggles Ponte on GK")

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	var ov_p: Dictionary = ov.rebuild(s, ic.current_orders, gk.player_id, SimConstantsScript.TeamSide.LEFT)
	var w5_p: Dictionary = ov_p["wave5_gk"] as Dictionary
	assert_true(bool(w5_p["ponte_active"]), "Overlay tracks Ponte active")
	assert_approx(float(w5_p["ponte_zone_width"]), AttributeFormulasScript.gk_effective_zone_width(16, 8.0, true), "Overlay computes Ponte expanded zone width")

	ic.current_orders.clear_player(gk.player_id)
	var key_w: InputEventKey = InputEventKey.new()
	key_w.keycode = KEY_W
	key_w.pressed = true
	ic.handle_key_event(key_w)
	assert_eq(ic.current_orders.get_phase1(gk.player_id).skill_id, "saida_de_libero", "W toggles Saída de Líbero on GK")
	var ov_lib: Dictionary = ov.rebuild(s, ic.current_orders, gk.player_id, SimConstantsScript.TeamSide.LEFT)
	var w5_lib: Dictionary = ov_lib["wave5_gk"] as Dictionary
	assert_true(bool(w5_lib["saida_de_libero_active"]), "Overlay tracks Saída de Líbero active")
	assert_approx(float(w5_lib["mov_budget"]), gk.get_mov_budget() + 2.0, "Overlay adds +2 MOV for Saída de Líbero")

	ic.current_orders.clear_player(gk.player_id)
	var key_e: InputEventKey = InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	ic.handle_key_event(key_e)
	assert_eq(ic.armed_skill_id, "lancamento_teleguiado", "E arms Lançamento Teleguiado on GK")
	assert_true(ic.high_pass_mode, "Lançamento Teleguiado defaults to high pass mode")
	ic.handle_primary_click(out_p.position)
	var ov_lt: Dictionary = ov.rebuild(s, ic.current_orders, gk.player_id, SimConstantsScript.TeamSide.LEFT)
	var disp_lt: Dictionary = ov_lt["dispersion"] as Dictionary
	assert_eq(str(disp_lt["skill_id"]), "lancamento_teleguiado", "Overlay dispersion tracks Lançamento Teleguiado")
	assert_approx(float(disp_lt["exact_accuracy"]), 0.50, "Overlay dispersion projects 50% cap >10 cells")
	assert_eq(int(disp_lt["dispersion_radius"]), 1, "Overlay dispersion projects radius 1")

	ov.free()
	ic.free()
	rig.free()
	pv.free()
