extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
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
	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("W3_L", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("W3_R", SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 10, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	state.turn_seed = 903133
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


func test_dominio_orientado_skips_control_pause() -> void:
	# 1. Baseline: without Domínio Orientado, receiver pauses 0.20s before Phase 2 dribble
	var s_base: MatchStateScript = _make_match()
	var passer_b: PlayerStateScript = s_base.get_player(1)
	var rx_b: PlayerStateScript = s_base.get_player(2)
	passer_b.position = Vector2(5.0, 6.0)
	passer_b.pas = 20
	passer_b.pot = 10
	passer_b.has_ball = true
	rx_b.position = Vector2(9.0, 6.0)
	rx_b.mov = 10
	rx_b.equipped_skills = ["dominio_orientado"]
	s_base.ball.set_owned_by(passer_b.player_id, passer_b.team_id, passer_b.position)

	var l_base: TurnOrdersScript = TurnOrdersScript.new()
	l_base.team_id = SimConstantsScript.TeamSide.LEFT
	l_base.turn_number = s_base.turn_number
	l_base.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx_b.position, rx_b.player_id))
	l_base.set_phase2(2, _make_order([Vector2(9.0, 4.0)]))
	var r_empty: TurnOrdersScript = TurnOrdersScript.new()
	r_empty.team_id = SimConstantsScript.TeamSide.RIGHT
	r_empty.turn_number = s_base.turn_number

	var res_base: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_base, l_base, r_empty, false)
	assert_true(res_base.valid, "Baseline pass+dribble turn is valid")
	assert_true(_find_event(res_base, "control_pause_started", 2) != null, "Baseline receiver triggers 0.20s control pause")

	# 2. With Domínio Orientado armed on Phase 2 exit dribble -> zero control pause, faster turn & cd=3
	var s_sk: MatchStateScript = _make_match()
	var passer_s: PlayerStateScript = s_sk.get_player(1)
	var rx_s: PlayerStateScript = s_sk.get_player(2)
	passer_s.position = Vector2(5.0, 6.0)
	passer_s.pas = 20
	passer_s.pot = 10
	passer_s.has_ball = true
	rx_s.position = Vector2(9.0, 6.0)
	rx_s.mov = 10
	rx_s.equipped_skills = ["dominio_orientado"]
	s_sk.ball.set_owned_by(passer_s.player_id, passer_s.team_id, passer_s.position)

	var l_sk: TurnOrdersScript = TurnOrdersScript.new()
	l_sk.team_id = SimConstantsScript.TeamSide.LEFT
	l_sk.turn_number = s_sk.turn_number
	l_sk.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx_s.position, rx_s.player_id))
	l_sk.set_phase2(2, _make_order([Vector2(9.0, 4.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "dominio_orientado"))
	r_empty.turn_number = s_sk.turn_number

	var turn_start: int = s_sk.turn_number
	var res_sk: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_sk, l_sk, r_empty, false)
	assert_true(res_sk.valid, "Domínio Orientado turn is valid")
	assert_true(_find_event(res_sk, "control_pause_started", 2) == null, "Domínio Orientado eliminates 0.20s control pause")
	assert_true(_find_event(res_sk, "skill_triggered", 2) != null, "Domínio Orientado emits skill_triggered")
	assert_approx(rx_s.position.y, 4.0, "Receiver completed angled Phase 2 dribble exit")
	assert_true(
		res_sk.duration <= res_base.duration - 0.15,
		"Domínio Orientado finishes ~0.20s earlier (base=%.3f, skill=%.3f)" % [res_base.duration, res_sk.duration]
	)
	assert_eq(int(rx_s.skill_available_turn.get("dominio_orientado", -1)), turn_start + 3, "Domínio Orientado uses cd=3")

	# 3. If armed without receiving a direct pass, Domínio Orientado is NOT consumed
	var s_no_rx: MatchStateScript = _make_match()
	var rx_n: PlayerStateScript = s_no_rx.get_player(2)
	rx_n.position = Vector2(9.0, 6.0)
	rx_n.equipped_skills = ["dominio_orientado"]
	var l_no: TurnOrdersScript = TurnOrdersScript.new()
	l_no.team_id = SimConstantsScript.TeamSide.LEFT
	l_no.turn_number = s_no_rx.turn_number
	l_no.set_phase2(2, _make_order([Vector2(9.0, 4.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "dominio_orientado"))
	r_empty.turn_number = s_no_rx.turn_number
	CoreSimScript.simulate_turn(s_no_rx, l_no, r_empty, false)
	assert_true(rx_n.is_skill_available("dominio_orientado", s_no_rx.turn_number), "Unused Domínio Orientado stays available")


func test_parede_pivo_protection_and_fis_bonus() -> void:
	# 1. Wind-up lateral/rear protection (against both normal run and slide tackle)
	var s_wu: MatchStateScript = _make_match()
	var carrier: PlayerStateScript = s_wu.get_player(1)
	var ally_rx: PlayerStateScript = s_wu.get_player(2)
	var def_rear_slide: PlayerStateScript = s_wu.get_player(7)
	carrier.position = Vector2(10.0, 6.0)
	carrier.facing = Vector2.RIGHT
	carrier.pas = 20
	carrier.pot = 10
	carrier.has_ball = true
	carrier.equipped_skills = ["parede_pivo"]
	ally_rx.position = Vector2(16.0, 6.0)
	def_rear_slide.position = Vector2(9.0, 6.0) # Directly behind carrier!
	s_wu.ball.set_owned_by(carrier.player_id, carrier.team_id, carrier.position)

	var l_wu: TurnOrdersScript = TurnOrdersScript.new()
	l_wu.team_id = SimConstantsScript.TeamSide.LEFT
	l_wu.turn_number = s_wu.turn_number
	l_wu.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_HIGH, ally_rx.position, ally_rx.player_id, "parede_pivo"))
	var r_wu: TurnOrdersScript = TurnOrdersScript.new()
	r_wu.team_id = SimConstantsScript.TeamSide.RIGHT
	r_wu.turn_number = s_wu.turn_number
	# Slide stops at (9.85, 6.0) -> within 0.20 wind-up steal radius from the rear without crossing into the frontal 90-degree cone
	r_wu.set_phase1(7, _make_order([Vector2(9.85, 6.0)], SimConstantsScript.ActionType.SLIDE_TACKLE, Vector2(9.85, 6.0)))

	var t_wu: int = s_wu.turn_number
	var res_wu: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_wu, l_wu, r_wu, false)
	assert_true(res_wu.valid, "Parede / Pivô wind-up protection turn is valid")
	assert_true(_find_event(res_wu, "windup_protected_pivo", 1) != null, "Rear slide tackle during wind-up blocked by Parede / Pivô")
	assert_true(_find_event(res_wu, "windup_stolen_slide") == null, "Carrier not robbed from rear during wind-up")
	assert_true(ally_rx.has_ball, "High pass released and received despite rear tackle during wind-up")
	assert_eq(int(carrier.skill_available_turn.get("parede_pivo", -1)), t_wu + 3, "Parede / Pivô goes on cd=3")

	# 2. Vulnerable inside frontal 90-degree cone (+-45 deg) during wind-up
	var s_front: MatchStateScript = _make_match()
	var c_f: PlayerStateScript = s_front.get_player(1)
	var a_f: PlayerStateScript = s_front.get_player(2)
	var def_front: PlayerStateScript = s_front.get_player(7)
	c_f.position = Vector2(10.0, 6.0)
	c_f.facing = Vector2.RIGHT
	c_f.has_ball = true
	c_f.equipped_skills = ["parede_pivo"]
	a_f.position = Vector2(16.0, 6.0)
	def_front.position = Vector2(10.6, 6.1) # Inside frontal 90-degree cone (+9 deg)
	s_front.ball.set_owned_by(c_f.player_id, c_f.team_id, c_f.position)

	var l_f: TurnOrdersScript = TurnOrdersScript.new()
	l_f.team_id = SimConstantsScript.TeamSide.LEFT
	l_f.turn_number = s_front.turn_number
	l_f.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_HIGH, a_f.position, a_f.player_id, "parede_pivo"))
	var r_f: TurnOrdersScript = TurnOrdersScript.new()
	r_f.team_id = SimConstantsScript.TeamSide.RIGHT
	r_f.turn_number = s_front.turn_number
	r_f.set_phase1(7, _make_order([Vector2(10.0, 6.0)]))

	var res_f: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_front, l_f, r_f, false)
	assert_true(_find_event(res_f, "windup_stolen_run", 7) != null, "Frontal 90-degree defender still steals during Parede / Pivô wind-up")
	assert_true(def_front.has_ball, "Frontal defender gained possession")

	# 3. Flank protection during dribble + +6 FIS wins loose-ball 50-50 contest
	var s_fis: MatchStateScript = _make_match()
	var att: PlayerStateScript = s_fis.get_player(1)
	var def_fis: PlayerStateScript = s_fis.get_player(7)
	att.position = Vector2(9.0, 6.0)
	att.fis = 6 # 6 + 6 = 12 effective with Parede / Pivô
	att.equipped_skills = ["parede_pivo"]
	def_fis.position = Vector2(11.0, 6.0)
	def_fis.fis = 10 # Beats base 6, loses to 12!
	s_fis.ball.set_loose_at(Vector2(10.0, 6.0))

	var l_fis: TurnOrdersScript = TurnOrdersScript.new()
	l_fis.team_id = SimConstantsScript.TeamSide.LEFT
	l_fis.turn_number = s_fis.turn_number
	l_fis.set_phase1(1, _make_order([Vector2(10.0, 6.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "parede_pivo"))
	var r_fis: TurnOrdersScript = TurnOrdersScript.new()
	r_fis.team_id = SimConstantsScript.TeamSide.RIGHT
	r_fis.turn_number = s_fis.turn_number
	r_fis.set_phase1(7, _make_order([Vector2(10.0, 6.0)]))

	var res_fis: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_fis, l_fis, r_fis, false)
	var win_ev: CoreSimScript.SimEvent = _find_event(res_fis, "loose_contest_won", 1)
	assert_true(win_ev != null, "Parede / Pivô +6 FIS wins 50-50 contest against higher base FIS defender")
	if win_ev != null:
		assert_eq(int(win_ev.meta.get("winner_fis", 0)), 12, "Contest records boosted FIS=12")


func test_antecipacao_trigger_unreachable_and_reduced_cd() -> void:
	# 1. Reachable Phase 1 ground pass -> sprints standing at 4.0 casas/s, intercepts cleanly, cd = N+4
	var s1: MatchStateScript = _make_match()
	var passer: PlayerStateScript = s1.get_player(1)
	var rx: PlayerStateScript = s1.get_player(2)
	var def_ant: PlayerStateScript = s1.get_player(7)
	passer.position = Vector2(4.0, 6.0)
	passer.pas = 20
	passer.pot = 14
	passer.has_ball = true
	rx.position = Vector2(14.0, 6.0)
	def_ant.position = Vector2(11.0, 8.0) # 2.0 cells from intercept (11,6) -> 0.50s <= ball ~0.91s
	def_ant.mov = 10
	def_ant.equipped_skills = ["antecipacao"]
	s1.ball.set_owned_by(passer.player_id, passer.team_id, passer.position)

	var l1: TurnOrdersScript = TurnOrdersScript.new()
	l1.team_id = SimConstantsScript.TeamSide.LEFT
	l1.turn_number = s1.turn_number
	l1.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx.position, rx.player_id))
	var r1: TurnOrdersScript = TurnOrdersScript.new()
	r1.team_id = SimConstantsScript.TeamSide.RIGHT
	r1.turn_number = s1.turn_number
	r1.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "antecipacao", {
		"seg_start": Vector2(10.0, 6.0),
		"seg_end": Vector2(12.0, 6.0),
	}))

	var t1: int = s1.turn_number
	var res1: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s1, l1, r1, false)
	assert_true(res1.valid, "Antecipação Phase 1 turn valid")
	assert_true(_find_event(res1, "skill_triggered", 7) != null, "Antecipação triggered on crossing pass")
	assert_true(_find_event(res1, "pass_intercepted", 7) != null, "Standing sprint cleanly intercepted pass")
	assert_true(def_ant.has_ball, "Defender kept clean possession")
	assert_eq(int(def_ant.skill_available_turn.get("antecipacao", -1)), t1 + 4, "Triggered Antecipação gets cd=4")

	# 2. Armed in Phase 2 (after opposing Phase 1 dribble) -> triggers on Phase 2 ground pass
	var s2: MatchStateScript = _make_match()
	var p_drib: PlayerStateScript = s2.get_player(1)
	var rx2: PlayerStateScript = s2.get_player(2)
	var def2: PlayerStateScript = s2.get_player(7)
	p_drib.position = Vector2(3.0, 6.0)
	p_drib.mov = 10
	p_drib.pas = 20
	p_drib.pot = 14
	p_drib.has_ball = true
	rx2.position = Vector2(14.0, 6.0)
	def2.position = Vector2(11.0, 8.0)
	def2.mov = 10
	def2.equipped_skills = ["antecipacao"]
	s2.ball.set_owned_by(p_drib.player_id, p_drib.team_id, p_drib.position)

	var l2: TurnOrdersScript = TurnOrdersScript.new()
	l2.team_id = SimConstantsScript.TeamSide.LEFT
	l2.turn_number = s2.turn_number
	l2.set_phase1(1, _make_order([Vector2(4.0, 6.0)]))
	l2.set_phase2(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx2.position, rx2.player_id))
	var r2: TurnOrdersScript = TurnOrdersScript.new()
	r2.team_id = SimConstantsScript.TeamSide.RIGHT
	r2.turn_number = s2.turn_number
	r2.set_phase2(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "antecipacao", {
		"seg_start": Vector2(10.0, 6.0),
		"seg_end": Vector2(12.0, 6.0),
	}))

	var res2: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s2, l2, r2, false)
	assert_true(res2.valid, "Antecipação Phase 2 turn valid")
	assert_true(_find_event(res2, "skill_triggered", 7) != null, "Phase 2 armed Antecipação triggered on Phase 2 pass")
	assert_true(def2.has_ball, "Phase 2 Antecipação intercepted cleanly")

	# 3. Unreachable pass -> does NOT sprint, releases RMB fallback move, and goes on N + 3 cooldown
	var s3: MatchStateScript = _make_match()
	var passer3: PlayerStateScript = s3.get_player(1)
	var rx3: PlayerStateScript = s3.get_player(2)
	var def3: PlayerStateScript = s3.get_player(7)
	passer3.position = Vector2(9.0, 6.0)
	passer3.pas = 20
	passer3.pot = 20 # Fast ~11.7 cells/s -> reaches x=11 in ~0.17s
	passer3.has_ball = true
	rx3.position = Vector2(15.0, 6.0)
	def3.position = Vector2(11.0, 8.5) # 2.5 cells / 4.0 = 0.625s > 0.17s (unreachable!)
	def3.mov = 10
	def3.equipped_skills = ["antecipacao"]
	s3.ball.set_owned_by(passer3.player_id, passer3.team_id, passer3.position)

	var l3: TurnOrdersScript = TurnOrdersScript.new()
	l3.team_id = SimConstantsScript.TeamSide.LEFT
	l3.turn_number = s3.turn_number
	l3.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx3.position, rx3.player_id))
	var r3: TurnOrdersScript = TurnOrdersScript.new()
	r3.team_id = SimConstantsScript.TeamSide.RIGHT
	r3.turn_number = s3.turn_number
	r3.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "antecipacao", {
		"seg_start": Vector2(10.0, 6.0),
		"seg_end": Vector2(12.0, 6.0),
	}))
	r3.set_phase2(7, _make_order([Vector2(13.0, 8.5)]))

	var t3: int = s3.turn_number
	var res3: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s3, l3, r3, false)
	assert_true(_find_event(res3, "antecipacao_unreachable", 7) != null, "Unreachable Antecipação emits unreachable diagnostic")
	assert_true(_find_event(res3, "skill_no_trigger", 7) != null, "Unreachable Antecipação emits skill_no_trigger")
	assert_true(rx3.has_ball, "Pass completed to intended receiver when Antecipação unreachable")
	assert_approx(def3.position.x, 13.0, "Non-triggering Antecipação released planned RMB fallback movement")
	assert_eq(int(def3.skill_available_turn.get("antecipacao", -1)), t3 + 3, "Non-triggering Antecipação gets reduced N+3 cooldown")


func test_marcacao_cerrada_dispersion_non_stacking_and_set_piece() -> void:
	# 1. Exact formula: PAS=20 at 8 cells ground pass -> normally 100% (r=0); under tight marking -> 75% & r=1
	var dev_count: int = 0
	var max_ring: int = 0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 424242
	for _i: int in range(200):
		var pr: MatchRulesScript.PassResolution = MatchRulesScript.resolve_pass_target(
			20, Vector2(4.0, 6.0), Vector2(12.0, 6.0), false, rng, 0.0, 1.0, 0, true
		)
		assert_approx(pr.exact_accuracy, 0.75, "Tight marking reduces 100% accurate pass to 75%")
		assert_eq(pr.dispersion_radius, 1, "Tight marking adds +1 dispersion radius (0 -> 1)")
		if pr.deviated:
			dev_count += 1
			max_ring = maxi(max_ring, pr.ring_hit)
	assert_true(dev_count >= 25 and dev_count <= 80, "Deviation rate approximates 25%% (got %d/200)" % dev_count)
	assert_eq(max_ring, 1, "Deviations stay on ring 1")

	# 2. Full CoreSim with TWO defenders marking the same passer <= 2.0 cells -> DOES NOT STACK!
	var saw_deviation: bool = false
	var triggered_turn_checked: bool = false
	for seed_off: int in range(25):
		var s: MatchStateScript = _make_match()
		s.turn_seed = 1000 + seed_off
		var passer: PlayerStateScript = s.get_player(1)
		var rx: PlayerStateScript = s.get_player(2)
		var m1: PlayerStateScript = s.get_player(7)
		var m2: PlayerStateScript = s.get_player(8)
		passer.position = Vector2(6.0, 6.0)
		passer.pas = 20
		passer.pot = 10
		passer.has_ball = true
		rx.position = Vector2(13.0, 6.0) # 7 cells -> normally 100% exact
		m1.position = Vector2(6.0, 7.5) # 1.5 <= 2.0
		m2.position = Vector2(6.0, 4.5) # 1.5 <= 2.0
		m1.equipped_skills = ["marcacao_cerrada"]
		m2.equipped_skills = ["marcacao_cerrada"]
		s.ball.set_owned_by(passer.player_id, passer.team_id, passer.position)

		var l: TurnOrdersScript = TurnOrdersScript.new()
		l.team_id = SimConstantsScript.TeamSide.LEFT
		l.turn_number = s.turn_number
		l.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, rx.position, rx.player_id))
		var r: TurnOrdersScript = TurnOrdersScript.new()
		r.team_id = SimConstantsScript.TeamSide.RIGHT
		r.turn_number = s.turn_number
		r.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "marcacao_cerrada", {"target_player_id": 1}))
		r.set_phase1(8, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "marcacao_cerrada", {"target_player_id": 1}))

		var t0: int = s.turn_number
		var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s, l, r, false)
		assert_true(res.valid, "Double tight marking orders valid")
		if not triggered_turn_checked:
			assert_true(_find_event(res, "skill_triggered", 7) != null, "Marker 1 triggered at <=2.0 distance")
			assert_eq(int(m1.skill_available_turn.get("marcacao_cerrada", -1)), t0 + 4, "Triggered Marcação Cerrada uses cd=4")
			triggered_turn_checked = true
		var dev_ev: CoreSimScript.SimEvent = _find_event(res, "pass_deviated", 1)
		if dev_ev != null:
			saw_deviation = true
			assert_eq(int(dev_ev.meta.get("ring", 0)), 1, "Non-stacking keeps dispersion at ring 1 even with 2 markers")
			break
	assert_true(saw_deviation, "At least one turn deviated under 75% tight-marked ground pass")

	# 3. Target does NOT pass -> N + 3 reduced cooldown
	var s_np: MatchStateScript = _make_match()
	var passer_np: PlayerStateScript = s_np.get_player(1)
	var m_np: PlayerStateScript = s_np.get_player(7)
	passer_np.position = Vector2(6.0, 6.0)
	passer_np.has_ball = true
	m_np.position = Vector2(6.0, 7.5)
	m_np.equipped_skills = ["marcacao_cerrada"]
	s_np.ball.set_owned_by(passer_np.player_id, passer_np.team_id, passer_np.position)

	var l_np: TurnOrdersScript = TurnOrdersScript.new()
	l_np.team_id = SimConstantsScript.TeamSide.LEFT
	l_np.turn_number = s_np.turn_number
	l_np.set_phase1(1, _make_order([Vector2(7.0, 6.0)])) # Dribble, no pass!
	var r_np: TurnOrdersScript = TurnOrdersScript.new()
	r_np.team_id = SimConstantsScript.TeamSide.RIGHT
	r_np.turn_number = s_np.turn_number
	r_np.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "marcacao_cerrada", {"target_player_id": 1}))

	var t_np: int = s_np.turn_number
	var res_np: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_np, l_np, r_np, false)
	assert_true(_find_event(res_np, "skill_no_trigger", 7) != null, "Non-passing target puts Marcação Cerrada into no-trigger flow")
	assert_eq(int(m_np.skill_available_turn.get("marcacao_cerrada", -1)), t_np + 3, "Non-triggering Marcação Cerrada uses N+3 cooldown")

	# 4. Forbidden on set pieces (all set pieces)
	for sp: int in [
		SimConstantsScript.SetPieceType.KICKOFF,
		SimConstantsScript.SetPieceType.THROW_IN,
		SimConstantsScript.SetPieceType.GOAL_KICK,
		SimConstantsScript.SetPieceType.CORNER,
		SimConstantsScript.SetPieceType.PENALTY,
	]:
		var s_sp: MatchStateScript = _make_match()
		s_sp.current_set_piece = sp
		s_sp.get_player(1).position = Vector2(10.0, 6.0)
		s_sp.get_player(7).position = Vector2(13.0, 6.0)
		s_sp.get_player(7).equipped_skills = ["marcacao_cerrada"]
		var r_sp: TurnOrdersScript = TurnOrdersScript.new()
		r_sp.team_id = SimConstantsScript.TeamSide.RIGHT
		r_sp.turn_number = s_sp.turn_number
		r_sp.set_phase1(7, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, 1, "marcacao_cerrada", {"target_player_id": 1}))
		var val_sp: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(s_sp, r_sp)
		assert_true(not val_sp.is_valid, "Marcação Cerrada rejected on set piece %d" % sp)


func test_wave3_hud_aiming_and_overlays() -> void:
	var state: MatchStateScript = _make_match()
	var p1: PlayerStateScript = state.get_player(1)
	var p2: PlayerStateScript = state.get_player(2)
	var opp: PlayerStateScript = state.get_player(7)
	p1.position = Vector2(8.0, 6.0)
	p1.mov = 10
	p1.equipped_skills = ["parede_pivo", "antecipacao", "marcacao_cerrada"]
	p2.position = Vector2(4.0, 6.0)
	p2.equipped_skills = ["dominio_orientado"]
	opp.position = Vector2(9.5, 6.0)

	var pv: PitchViewScript = PitchViewScript.new()
	var rig: CameraRigScript = CameraRigScript.new()
	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, rig)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	# 1. Q toggles immediate Parede / Pivô on p1
	ic.select_player(1)
	var key_q: InputEventKey = InputEventKey.new()
	key_q.keycode = KEY_Q
	key_q.pressed = true
	ic.handle_key_event(key_q)
	assert_eq(ic.current_orders.get_phase1(1).skill_id, "parede_pivo", "Q attached immediate Parede / Pivô")

	# 2. W arms Antecipação -> 2-click segment -> commits order & draws overlay strip
	ic.current_orders.clear_player(1)
	var key_w: InputEventKey = InputEventKey.new()
	key_w.keycode = KEY_W
	key_w.pressed = true
	ic.handle_key_event(key_w)
	assert_eq(ic.armed_skill_id, "antecipacao", "W armed Antecipação")
	ic.handle_primary_click(Vector2(7.0, 5.0))
	assert_true(ic.has_antecipacao_start_point(), "First click stored Antecipação start")
	ic.handle_primary_click(Vector2(9.0, 5.0))
	var ant_po: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_true(ant_po != null, "Second click committed Antecipação order")
	assert_eq(ant_po.skill_id, "antecipacao", "Antecipação skill_id saved")

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	var ov_ant: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var w3_ant: Dictionary = ov_ant["wave3_reactive"] as Dictionary
	assert_eq((w3_ant["antecipacao_strips"] as Array).size(), 1, "Overlay draws Antecipação strip")

	# 3. E arms Marcação Cerrada -> click opponent -> draws link & distance
	ic.current_orders.clear_player(1)
	var key_e: InputEventKey = InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	ic.handle_key_event(key_e)
	assert_eq(ic.armed_skill_id, "marcacao_cerrada", "E armed Marcação Cerrada")
	ic.handle_primary_click(opp.position)
	var mark_po: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_true(mark_po != null, "Clicking opponent committed Marcação Cerrada")
	assert_eq(mark_po.skill_id, "marcacao_cerrada", "Marcação Cerrada skill_id saved")
	assert_eq(mark_po.target_player_id, opp.player_id, "Target opponent ID saved")

	var ov_mark: Dictionary = ov.rebuild(state, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT)
	var w3_mark: Dictionary = ov_mark["wave3_reactive"] as Dictionary
	assert_eq((w3_mark["marcacao_links"] as Array).size(), 1, "Overlay draws Marcação Cerrada link")

	# 4. Domínio Orientado on p2 via Q toggles P2 order
	ic.select_player(2)
	ic.handle_key_event(key_q)
	assert_eq(ic.current_orders.get_phase2(2).skill_id, "dominio_orientado", "Q attached Domínio Orientado on Phase 2")

	ov.free()
	ic.free()
	rig.free()
	pv.free()
