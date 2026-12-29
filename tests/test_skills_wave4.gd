extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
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
	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("W4_L", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("W4_R", SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 10, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	state.turn_seed = 844221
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


func test_espelhamento_homing_direction_change_and_pass_stop() -> void:
	# 1. Dynamic homing when target changes direction (2-segment L-path)
	var s1: MatchStateScript = _make_match()
	var runner: PlayerStateScript = s1.get_player(1)
	var def_esp: PlayerStateScript = s1.get_player(7)
	runner.position = Vector2(8.0, 6.0)
	runner.mov = 14 # 6.0 cells
	def_esp.position = Vector2(6.0, 6.0) # 2.0 <= 4.0
	def_esp.mov = 14 # 6.0 cells
	def_esp.equipped_skills = ["espelhamento"]
	s1.ball.set_loose_at(Vector2(10.0, 9.0)) # Ball on the +Y side for lateral offset bias

	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.turn_number = s1.turn_number
	l1.set_phase1(1, _make_order([Vector2(10.0, 6.0), Vector2(10.0, 8.0)]))
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.turn_number = s1.turn_number
	r1.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "espelhamento", {"target_player_id": 1}))

	var t1: int = s1.turn_number
	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.valid, "Espelhamento homing L-path turn is valid")
	assert_true(_find_event(res1, "skill_activated", 7) != null, "Espelhamento activated")
	assert_true(def_esp.position.y > 6.5, "Pursuer followed target direction turn toward y=8 (got y=%.3f)" % def_esp.position.y)
	assert_true(def_esp.position.distance_to(runner.position) <= 1.2, "Pursuer closed near turning target (dist=%.3f)" % def_esp.position.distance_to(runner.position))
	assert_eq(int(def_esp.skill_available_turn.get("espelhamento", -1)), t1 + 4, "Espelhamento uses cd=4")

	# 2. Straight-away fuga ignores rear blind cone at <= 0.50 cell (vs baseline blocked by blind cone)
	var s_base: MatchStateScript = _make_match()
	var c_base: PlayerStateScript = s_base.get_player(1)
	var d_base: PlayerStateScript = s_base.get_player(7)
	c_base.position = Vector2(5.0, 6.0)
	c_base.facing = Vector2.RIGHT
	c_base.mov = 12
	c_base.dri = 6
	c_base.has_ball = true
	d_base.position = Vector2(4.0, 6.0) # Directly behind carrier in rear blind cone!
	d_base.mov = 14
	d_base.def = 14
	s_base.ball.set_owned_by(c_base.player_id, c_base.team_id, c_base.position)

	var lb: TurnOrdersScript = TurnOrdersScript.new()
	lb.team_id = SimConstantsScript.TeamSide.LEFT
	lb.turn_number = s_base.turn_number
	lb.set_phase1(1, _make_order([Vector2(9.0, 6.0)]))
	var rb: TurnOrdersScript = TurnOrdersScript.new()
	rb.team_id = SimConstantsScript.TeamSide.RIGHT
	rb.turn_number = s_base.turn_number
	rb.set_phase1(7, _make_order([Vector2(9.0, 6.0)]))
	var res_base: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_base, lb, rb, false)
	assert_true(c_base.has_ball, "Baseline straight chase is blocked by rear blind cone")

	var s_bypass: MatchStateScript = _make_match()
	var c_bp: PlayerStateScript = s_bypass.get_player(1)
	var d_bp: PlayerStateScript = s_bypass.get_player(7)
	c_bp.position = Vector2(5.0, 6.0)
	c_bp.facing = Vector2.RIGHT
	c_bp.mov = 12
	c_bp.dri = 6
	c_bp.has_ball = true
	d_bp.position = Vector2(4.0, 6.0)
	d_bp.mov = 14
	d_bp.def = 14
	d_bp.equipped_skills = ["espelhamento"]
	s_bypass.ball.set_owned_by(c_bp.player_id, c_bp.team_id, c_bp.position)

	var lbp: TurnOrdersScript = TurnOrdersScript.new()
	lbp.team_id = SimConstantsScript.TeamSide.LEFT
	lbp.turn_number = s_bypass.turn_number
	lbp.set_phase1(1, _make_order([Vector2(9.0, 6.0)]))
	var rbp: TurnOrdersScript = TurnOrdersScript.new()
	rbp.team_id = SimConstantsScript.TeamSide.RIGHT
	rbp.turn_number = s_bypass.turn_number
	rbp.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "espelhamento", {"target_player_id": 1}))
	var res_bp: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_bypass, lbp, rbp, false)
	assert_true(_find_event(res_bp, "duel_won_defender", 7) != null, "Espelhamento ignores blind cone <=0.50 cell in straight fuga")
	assert_true(d_bp.has_ball, "Defender steals ball on straight chase via Espelhamento")

	# 3. Target releases ball (pass + Toca e Passa run in P2) -> pursuer stops at pass release point
	var s_pass: MatchStateScript = _make_match()
	var c_p: PlayerStateScript = s_pass.get_player(1)
	var rx_p: PlayerStateScript = s_pass.get_player(2)
	var d_p: PlayerStateScript = s_pass.get_player(7)
	c_p.position = Vector2(9.5, 6.0)
	c_p.mov = 14
	c_p.pas = 20
	c_p.pot = 10
	c_p.has_ball = true
	c_p.equipped_skills = ["toca_e_passa"]
	rx_p.position = Vector2(15.0, 6.0)
	d_p.position = Vector2(7.5, 6.0)
	d_p.mov = 14
	d_p.equipped_skills = ["espelhamento"]
	s_pass.ball.set_owned_by(c_p.player_id, c_p.team_id, c_p.position)

	var lp: TurnOrdersScript = TurnOrdersScript.new()
	lp.team_id = SimConstantsScript.TeamSide.LEFT
	lp.turn_number = s_pass.turn_number
	lp.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx_p.position, rx_p.player_id, "toca_e_passa"))
	lp.set_phase2(1, _make_order([Vector2(11.5, 8.0)]))
	var rp: TurnOrdersScript = TurnOrdersScript.new()
	rp.team_id = SimConstantsScript.TeamSide.RIGHT
	rp.turn_number = s_pass.turn_number
	rp.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "espelhamento", {"target_player_id": 1}))

	var res_p: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_pass, lp, rp, false)
	assert_true(_find_event(res_p, "espelhamento_target_passed", 7) != null, "Espelhamento detects target pass release")
	assert_true(d_p.position.distance_to(Vector2(9.5, 6.0)) <= 0.15, "Pursuer stopped at pass release point (9.5, 6.0), got %s" % str(d_p.position))
	assert_true(c_p.position.distance_to(Vector2(11.5, 8.0)) <= 0.15, "Target ran away in Phase 2")

	# 4. Target > 4.0 cells rejected
	var s_far: MatchStateScript = _make_match()
	s_far.get_player(1).position = Vector2(12.0, 6.0)
	s_far.get_player(7).position = Vector2(7.0, 6.0) # 5.0 > 4.0
	s_far.get_player(7).equipped_skills = ["espelhamento"]
	var r_far: TurnOrdersScript = TurnOrdersScript.new()
	r_far.team_id = SimConstantsScript.TeamSide.RIGHT
	r_far.turn_number = s_far.turn_number
	r_far.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "espelhamento", {"target_player_id": 1}))
	var val_far: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(s_far, r_far)
	assert_true(not val_far.is_valid, "Espelhamento rejects target > 4.0 cells")
	assert_true(val_far.has_error_code(SkillEngineScript.ERR_ESPELHAMENTO_TARGET_OUT_OF_RANGE), "Returns ERR_ESPELHAMENTO_TARGET_OUT_OF_RANGE")


func test_jogo_de_corpo_push_border_clamp_resume_and_double_tie() -> void:
	# 1. Lateral off-ball contact with FIS >= rival -> pushes 1.0 perpendicular & resumes remaining path (cd = 3)
	var s1: MatchStateScript = _make_match()
	var pusher: PlayerStateScript = s1.get_player(1)
	var victim: PlayerStateScript = s1.get_player(7)
	pusher.position = Vector2(6.0, 6.0)
	pusher.fis = 12
	pusher.mov = 12
	pusher.equipped_skills = ["jogo_de_corpo"]
	victim.position = Vector2(8.0, 4.3)
	victim.fis = 12 # Equal FIS -> pusher still wins (FIS >= rival)
	victim.mov = 14
	s1.ball.set_loose_at(Vector2(18.0, 6.0))

	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.turn_number = s1.turn_number
	l1.set_phase1(1, _make_order([Vector2(10.0, 6.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "jogo_de_corpo"))
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.turn_number = s1.turn_number
	r1.set_phase1(7, _make_order([Vector2(8.0, 9.0)]))

	var t1: int = s1.turn_number
	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.valid, "Jogo de Corpo turn valid")
	var push_ev: CoreSimScript.SimEvent = _find_event(res1, "jogo_de_corpo_push", 1)
	assert_true(push_ev != null, "Jogo de Corpo push emitted when FIS >= rival")
	if push_ev != null:
		var pushed_from: Vector2 = push_ev.meta["from"]
		var pushed_to: Vector2 = push_ev.meta["to"]
		assert_approx(pushed_from.distance_to(pushed_to), 1.0, "Victim pushed 1.0 cell perpendicularly")
		assert_true(not bool(push_ev.meta["clamped"]), "Midfield push was not border-clamped")
	assert_approx(victim.position.x, 8.0, "Victim resumed path to x=8")
	assert_approx(victim.position.y, 9.0, "Victim resumed remaining trajectory to y=9")
	assert_eq(int(pusher.skill_available_turn.get("jogo_de_corpo", -1)), t1 + 3, "Jogo de Corpo uses cd=3")

	# 2. Push near pitch border clamps to [-0.5; 22.5] x [-0.5; 12.5] and resumes path
	var s2: MatchStateScript = _make_match()
	var p_edge: PlayerStateScript = s2.get_player(1)
	var v_edge: PlayerStateScript = s2.get_player(7)
	p_edge.position = Vector2(6.0, 0.3)
	p_edge.fis = 14
	p_edge.mov = 12
	p_edge.equipped_skills = ["jogo_de_corpo"]
	v_edge.position = Vector2(10.0, 0.0) # Meets pusher at x=8.0, pushes in -Y (-1.0) -> raw y=-1.0 -> clamped y=-0.5!
	v_edge.fis = 8
	v_edge.mov = 12
	s2.ball.set_loose_at(Vector2(18.0, 6.0))

	var l2: TurnOrdersScript = TurnOrdersScript.new()
	l2.team_id = SimConstantsScript.TeamSide.LEFT
	l2.turn_number = s2.turn_number
	l2.set_phase1(1, _make_order([Vector2(10.0, 0.3)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "jogo_de_corpo"))
	var r2: TurnOrdersScript = TurnOrdersScript.new()
	r2.team_id = SimConstantsScript.TeamSide.RIGHT
	r2.turn_number = s2.turn_number
	r2.set_phase1(7, _make_order([Vector2(6.0, 0.0)]))

	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l2, r2, false)
	var clamp_ev: CoreSimScript.SimEvent = _find_event(res2, "jogo_de_corpo_push", 1)
	assert_true(clamp_ev != null, "Edge push triggered")
	if clamp_ev != null:
		assert_true(bool(clamp_ev.meta["clamped"]), "Edge push detected border clamping")
		assert_approx((clamp_ev.meta["to"] as Vector2).y, SimConstantsScript.FIELD_MIN_Y, "Pushed Y clamped strictly to -0.5")
	assert_approx(v_edge.position.x, 6.0, "Border-clamped victim resumed trajectory to x=6")

	# 3. Double Jogo de Corpo clash with equal FIS cancels!
	var s3: MatchStateScript = _make_match()
	var a3: PlayerStateScript = s3.get_player(1)
	var b3: PlayerStateScript = s3.get_player(7)
	a3.position = Vector2(6.0, 6.0)
	a3.fis = 10
	a3.mov = 12
	a3.equipped_skills = ["jogo_de_corpo"]
	b3.position = Vector2(10.0, 6.3)
	b3.fis = 10
	b3.mov = 12
	b3.equipped_skills = ["jogo_de_corpo"]
	s3.ball.set_loose_at(Vector2(18.0, 6.0))

	var l3: TurnOrdersScript = TurnOrdersScript.new()
	l3.team_id = SimConstantsScript.TeamSide.LEFT
	l3.turn_number = s3.turn_number
	l3.set_phase1(1, _make_order([Vector2(10.0, 6.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "jogo_de_corpo"))
	var r3: TurnOrdersScript = TurnOrdersScript.new()
	r3.team_id = SimConstantsScript.TeamSide.RIGHT
	r3.turn_number = s3.turn_number
	r3.set_phase1(7, _make_order([Vector2(6.0, 6.3)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "jogo_de_corpo"))

	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l3, r3, false)
	assert_true(_find_event(res3, "jogo_de_corpo_tie") != null, "Equal FIS double Jogo de Corpo clash emits tie")
	assert_true(_find_event(res3, "jogo_de_corpo_push") == null, "Equal FIS double clash cancels push")


func test_bote_limpo_def_plus_4_and_radius_plus_035() -> void:
	# 1. +0.35 interception radius intercepts ground pass passing 0.95 cells away (DEF=0 -> base 0.80 -> 1.15)
	var s_base: MatchStateScript = _make_match()
	var p_b: PlayerStateScript = s_base.get_player(1)
	var rx_b: PlayerStateScript = s_base.get_player(2)
	var def_b: PlayerStateScript = s_base.get_player(7)
	p_b.position = Vector2(4.0, 6.0)
	p_b.pas = 20
	p_b.pot = 14
	p_b.has_ball = true
	rx_b.position = Vector2(14.0, 6.0)
	def_b.position = Vector2(9.0, 6.95)
	def_b.def = 0 # base radius = 0.80 < 0.95
	s_base.ball.set_owned_by(p_b.player_id, p_b.team_id, p_b.position)

	var lb: TurnOrdersScript = TurnOrdersScript.new()
	lb.team_id = SimConstantsScript.TeamSide.LEFT
	lb.turn_number = s_base.turn_number
	lb.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx_b.position, rx_b.player_id))
	var rb: TurnOrdersScript = TurnOrdersScript.new()
	rb.team_id = SimConstantsScript.TeamSide.RIGHT
	rb.turn_number = s_base.turn_number
	CoreSimScript.simulate_turn(s_base, lb, rb, false)
	assert_true(rx_b.has_ball, "Baseline 0.80 radius does not intercept pass at 0.95 distance")

	var s_bl: MatchStateScript = _make_match()
	var p_s: PlayerStateScript = s_bl.get_player(1)
	var rx_s: PlayerStateScript = s_bl.get_player(2)
	var def_s: PlayerStateScript = s_bl.get_player(7)
	p_s.position = Vector2(4.0, 6.0)
	p_s.pas = 20
	p_s.pot = 14
	p_s.has_ball = true
	rx_s.position = Vector2(14.0, 6.0)
	def_s.position = Vector2(9.0, 6.95)
	def_s.def = 0 # 0.80 + 0.35 = 1.15 > 0.95!
	def_s.equipped_skills = ["bote_limpo"]
	s_bl.ball.set_owned_by(p_s.player_id, p_s.team_id, p_s.position)

	var ls: TurnOrdersScript = TurnOrdersScript.new()
	ls.team_id = SimConstantsScript.TeamSide.LEFT
	ls.turn_number = s_bl.turn_number
	ls.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx_s.position, rx_s.player_id))
	var rs: TurnOrdersScript = TurnOrdersScript.new()
	rs.team_id = SimConstantsScript.TeamSide.RIGHT
	rs.turn_number = s_bl.turn_number
	rs.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "bote_limpo"))

	var t_bl: int = s_bl.turn_number
	var res_bl: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_bl, ls, rs, false)
	assert_true(_find_event(res_bl, "pass_intercepted", 7) != null, "Bote Limpo +0.35 radius intercepts pass at 0.95 distance")
	assert_true(def_s.has_ball, "Defender gained clean possession")
	assert_eq(int(def_s.skill_available_turn.get("bote_limpo", -1)), t_bl + 4, "Bote Limpo uses cd=4")

	# 2. +4 DEF turns losing 1v1 duel (DEF 10 vs DRI 12) into steal (14 vs 12) without mutating base DEF
	var s_duel: MatchStateScript = _make_match()
	var c_d: PlayerStateScript = s_duel.get_player(1)
	var d_d: PlayerStateScript = s_duel.get_player(7)
	c_d.position = Vector2(7.0, 6.0)
	c_d.dri = 12
	c_d.def = 0
	c_d.mov = 12
	c_d.has_ball = true
	d_d.position = Vector2(9.0, 6.0)
	d_d.def = 10 # 10 < 12 normally; +4 => 14 > 12!
	d_d.dri = 6
	d_d.equipped_skills = ["bote_limpo"]
	s_duel.ball.set_owned_by(c_d.player_id, c_d.team_id, c_d.position)

	var ld: TurnOrdersScript = TurnOrdersScript.new()
	ld.team_id = SimConstantsScript.TeamSide.LEFT
	ld.turn_number = s_duel.turn_number
	ld.set_phase1(1, _make_order([Vector2(11.0, 6.0)]))
	var rd: TurnOrdersScript = TurnOrdersScript.new()
	rd.team_id = SimConstantsScript.TeamSide.RIGHT
	rd.turn_number = s_duel.turn_number
	rd.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "bote_limpo"))
	var res_duel: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_duel, ld, rd, false)
	var duel_ev: CoreSimScript.SimEvent = _find_event(res_duel, "duel_won_defender", 7)
	assert_true(duel_ev != null, "Bote Limpo +4 DEF wins 1v1 duel against higher DRI")
	if duel_ev != null:
		assert_eq(int(duel_ev.meta["def"]), 14, "Duel records boosted DEF=14")
	assert_true(d_d.has_ball, "Defender stole ball in duel")
	assert_eq(d_d.def, 10, "Base DEF remains 10 after turn")


func test_wave4_hud_aiming_and_overlays() -> void:
	var state: MatchStateScript = _make_match()
	var p1: PlayerStateScript = state.get_player(1)
	var opp_near: PlayerStateScript = state.get_player(7)
	var opp_far: PlayerStateScript = state.get_player(8)
	p1.position = Vector2(8.0, 6.0)
	p1.def = 4 # base interception radius = 0.55
	p1.equipped_skills = ["jogo_de_corpo", "bote_limpo", "espelhamento"]
	opp_near.position = Vector2(10.5, 6.0) # 2.5 <= 4.0
	opp_far.position = Vector2(14.0, 6.0) # 6.0 > 4.0

	var pv: PitchViewScript = PitchViewScript.new()
	var rig: CameraRigScript = CameraRigScript.new()
	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, rig)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	var last_rej_code: Array[String] = [""]
	ic.input_rejected.connect(func(code: String, _msg: String) -> void: last_rej_code[0] = code)

	# 1. Q attaches immediate Jogo de Corpo -> overlay marks jdc ring
	ic.select_player(1)
	var key_q: InputEventKey = InputEventKey.new()
	key_q.keycode = KEY_Q
	key_q.pressed = true
	ic.handle_key_event(key_q)
	assert_eq(ic.current_orders.get_phase1(1).skill_id, "jogo_de_corpo", "Q attached immediate Jogo de Corpo")

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	var ov_jdc: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var w4_jdc: Dictionary = ov_jdc["wave4_defense"] as Dictionary
	assert_eq((w4_jdc["jogo_de_corpo_ids"] as Array).size(), 1, "Overlay draws Jogo de Corpo ring")

	# 2. W attaches immediate Bote Limpo -> overlay shows +0.35 radius (0.90) & +4 DEF
	ic.current_orders.clear_player(1)
	var key_w: InputEventKey = InputEventKey.new()
	key_w.keycode = KEY_W
	key_w.pressed = true
	ic.handle_key_event(key_w)
	assert_eq(ic.current_orders.get_phase1(1).skill_id, "bote_limpo", "W attached immediate Bote Limpo")

	var ov_bl: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var w4_bl: Dictionary = ov_bl["wave4_defense"] as Dictionary
	var bl_zones: Array = w4_bl["bote_limpo_zones"] as Array
	assert_eq(bl_zones.size(), 1, "Overlay draws Bote Limpo zone")
	if bl_zones.size() == 1:
		var zinfo: Dictionary = bl_zones[0] as Dictionary
		assert_approx(float(zinfo["radius"]), 1.15, "Bote Limpo overlay projects +0.35 radius (0.80 -> 1.15)")
		assert_eq(int(zinfo["def_effective"]), 8, "Bote Limpo overlay projects +4 DEF (4 -> 8)")

	# 3. E arms Espelhamento -> out-of-range opponent rejected, <=4.0 opponent commits & draws homing link
	ic.current_orders.clear_player(1)
	var key_e: InputEventKey = InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	ic.handle_key_event(key_e)
	assert_eq(ic.armed_skill_id, "espelhamento", "E armed Espelhamento")

	ic.handle_primary_click(opp_far.position)
	assert_eq(last_rej_code[0], SkillEngineScript.ERR_ESPELHAMENTO_TARGET_OUT_OF_RANGE, "Clicking opponent >4 cells rejected")
	assert_eq(ic.armed_skill_id, "espelhamento", "Espelhamento remains armed after rejected click")

	ic.handle_primary_click(opp_near.position)
	var esp_po: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_true(esp_po != null and esp_po.skill_id == "espelhamento", "Clicking opponent <=4 cells committed Espelhamento")
	assert_eq(esp_po.target_player_id, opp_near.player_id, "Espelhamento target_player_id saved")

	var ov_esp: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var w4_esp: Dictionary = ov_esp["wave4_defense"] as Dictionary
	assert_eq((w4_esp["espelhamento_links"] as Array).size(), 1, "Overlay draws Espelhamento link")

	ov.free()
	ic.free()
	rig.free()
	pv.free()
