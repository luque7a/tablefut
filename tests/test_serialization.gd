extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const TiebreakersScript: GDScript = preload("res://core_sim/tiebreakers.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const SkillHooksScript: GDScript = preload("res://core_sim/skill_hooks.gd")


class _MockHookProbe:
	extends "res://core_sim/skill_hooks.gd"

	var launch_hook_called: bool = false
	var pursuit_ticks: int = 0

	func get_turn_modifiers(
		_state: MatchStateScript,
		player: PlayerStateScript,
		_p1_order: PhaseOrderScript,
		_p2_order: PhaseOrderScript
	) -> TurnStatModifiers:
		var m: TurnStatModifiers = TurnStatModifiers.new()
		if player != null and player.player_id == 2:
			m.skip_control_pause = true
		return m

	func on_pass_launched_reactive(
		_state: MatchStateScript,
		_passer: PlayerStateScript,
		_origin: Vector2,
		_target: Vector2,
		_is_high_pass: bool,
		_tick: int,
		_time: float
	) -> Array[ReactiveTriggerResult]:
		launch_hook_called = true
		return []

	func on_tick_pursuit_update(
		_state: MatchStateScript,
		_player: PlayerStateScript,
		_dt: float,
		_tick: int,
		_time: float
	) -> void:
		pursuit_ticks += 1

	func should_release_rmb_immediately_on_ball_launch(
		player: PlayerStateScript,
		_p1_order: PhaseOrderScript
	) -> bool:
		return player != null and player.player_id == 1


func _make_valid_team(team_side: int) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Match Team %d" % team_side
	team.club_name = "Club %d" % team_side
	team.team_side = team_side

	var is_left: bool = (team_side == SimConstantsScript.TeamSide.LEFT)
	var ko: Array[Vector2i] = []
	var ca: Array[Vector2i] = []
	var cd: Array[Vector2i] = []
	if is_left:
		team.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT
		ko = [Vector2i(0, 6), Vector2i(3, 3), Vector2i(3, 9), Vector2i(6, 6), Vector2i(9, 4), Vector2i(9, 8)]
		ca = [Vector2i(1, 6), Vector2i(22, 0), Vector2i(20, 4), Vector2i(20, 6), Vector2i(20, 8), Vector2i(18, 6)]
		cd = [Vector2i(0, 6), Vector2i(2, 2), Vector2i(3, 0), Vector2i(3, 4), Vector2i(4, 6), Vector2i(6, 5)]
	else:
		team.corner_defense_corner = SimConstantsScript.CORNER_TOP_RIGHT
		ko = [Vector2i(22, 6), Vector2i(19, 3), Vector2i(19, 9), Vector2i(16, 6), Vector2i(13, 4), Vector2i(13, 8)]
		ca = [Vector2i(21, 6), Vector2i(0, 0), Vector2i(2, 4), Vector2i(2, 6), Vector2i(2, 8), Vector2i(4, 6)]
		cd = [Vector2i(22, 6), Vector2i(20, 2), Vector2i(19, 0), Vector2i(19, 4), Vector2i(18, 6), Vector2i(16, 5)]

	for i: int in range(6):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = "%s_%d" % ["L" if is_left else "R", i]
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		if i == 0:
			p.mov = 8
			p.alc = 10
			p.fir = 10
			p.pas = 8
			p.pot = 6
			p.fis = 4
		else:
			p.mov = 10
			p.pas = 12
			p.pot = 8
			p.fis = 6
			p.fin = 4
			p.dri = 3
			p.def = 3
		p.kickoff_position = ko[i]
		p.corner_attack_position = ca[i]
		p.corner_defense_position = cd[i]
		team.players.append(p)

	return team


func _make_move(wps: Array[Vector2], action: int = SimConstantsScript.ActionType.NONE, target: Vector2 = Vector2.ZERO, target_id: int = -1) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign(wps)
	po.action_type = action
	po.action_target = target
	po.target_player_id = target_id
	return po


func test_int16_quantization_roundtrip_precision() -> void:
	var values: Array[float] = [
		-0.5, -0.001, 0.0, 0.28, 0.35, 3.5, 6.0, 8.5, 11.1234, 17.9876, 22.5,
	]
	for v: float in values:
		var q: int = PacketCodecScript.quantize_coord(v)
		assert_true(q >= -32768 and q <= 32767, "Quantized value fits in signed int16")
		var back: float = PacketCodecScript.dequantize_coord(q)
		assert_approx(back, v, "Roundtrip x1000 within 0.001 casa for %.4f" % v, 0.001)

	# Clamping extreme out-of-range floats
	assert_eq(PacketCodecScript.quantize_coord(-40.0), -32768, "Negative int16 clamp")
	assert_eq(PacketCodecScript.quantize_coord(40.0), 32767, "Positive int16 clamp")

	var v_vec: Vector2 = Vector2(-0.5, 12.3456)
	var q_vec: Vector2i = PacketCodecScript.quantize_vec2(v_vec)
	var b_vec: Vector2 = PacketCodecScript.dequantize_vec2(q_vec)
	assert_true(b_vec.distance_to(v_vec) <= 0.001, "Vector2 roundtrip <= 0.001")


func test_turn_recorder_20hz_and_binary_packet_roundtrip() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	state.turn_seed = 987654321

	# Place player 1 with ball at (8,6) passing to player 2 at (12,6), then player 2 dribbles to (14,6)
	state.get_player(1).position = Vector2(8, 6)
	state.get_player(2).position = Vector2(12, 6)
	state.get_player(3).position = Vector2(5, 3)
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).has_ball = true
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(8, 6))

	var l_ord: TurnOrdersScript = TurnOrdersScript.new()
	l_ord.team_id = SimConstantsScript.TeamSide.LEFT
	l_ord.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(12, 6), 2))
	l_ord.set_phase2(2, _make_move([Vector2(14, 6)]))
	l_ord.set_phase2(3, _make_move([Vector2(7, 3)]))

	var recorder: TurnRecorderScript = TurnRecorderScript.new()
	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, TurnOrdersScript.new(), true, recorder)
	assert_true(res.valid, "Turn must be valid")
	assert_true(recorder.samples.size() >= 10, "Turn produced 20 Hz samples")

	# Verify 20 Hz cadence (every 3 ticks except possibly the final frame)
	for i: int in range(recorder.samples.size() - 1):
		assert_eq(recorder.samples[i].tick % 3, 0, "Intermediate 20 Hz samples occur every 3 ticks")
		assert_eq(recorder.samples[i].players.size(), 12, "Each sample tracks all 12 players")

	# Binary encode + decode
	var bytes: PackedByteArray = PacketCodecScript.encode_turn_packet(recorder)
	assert_true(bytes.size() > 64, "Binary packet non-empty")

	var decoded: TurnRecorderScript = PacketCodecScript.decode_turn_packet(bytes)
	assert_true(decoded != null, "Binary decode succeeded")
	assert_eq(decoded.turn_number, recorder.turn_number, "turn_number roundtrip")
	assert_eq(decoded.half, recorder.half, "half roundtrip")
	assert_eq(decoded.turn_seed, recorder.turn_seed, "turn_seed roundtrip")
	assert_eq(decoded.ticks_simulated, recorder.ticks_simulated, "ticks_simulated roundtrip")
	assert_approx(decoded.duration, recorder.duration, "duration roundtrip", 1e-5)
	assert_eq(decoded.samples.size(), recorder.samples.size(), "sample frame count roundtrip")
	assert_eq(decoded.events.size(), recorder.events.size(), "event count roundtrip")

	for i: int in range(recorder.samples.size()):
		var orig_f: TurnRecorderScript.SampleFrame = recorder.samples[i]
		var dec_f: TurnRecorderScript.SampleFrame = decoded.samples[i]
		assert_eq(dec_f.tick, orig_f.tick, "Frame tick matches")
		assert_eq(dec_f.ball_x_q, orig_f.ball_x_q, "Ball x_q matches")
		assert_eq(dec_f.ball_y_q, orig_f.ball_y_q, "Ball y_q matches")
		assert_eq(dec_f.ball_owner_id, orig_f.ball_owner_id, "Ball owner matches")
		for j: int in range(orig_f.players.size()):
			assert_eq(dec_f.players[j].x_q, orig_f.players[j].x_q, "Player x_q matches")
			assert_eq(dec_f.players[j].y_q, orig_f.players[j].y_q, "Player y_q matches")

	# Dictionary roundtrip & invalid packet rejection
	var dict_data: Dictionary = PacketCodecScript.to_dict(recorder)
	var from_d: TurnRecorderScript = PacketCodecScript.from_dict(dict_data)
	assert_eq(from_d.samples.size(), recorder.samples.size(), "Dictionary roundtrip preserves samples")
	assert_eq(from_d.events.size(), recorder.events.size(), "Dictionary roundtrip preserves events")
	assert_true(PacketCodecScript.decode_turn_packet(PackedByteArray([1, 2, 3, 4])) == null, "Rejects invalid binary packet")


func test_subtick_event_ordering_and_exact_positions() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE

	state.get_player(1).position = Vector2(10.0, 6.0)
	state.get_player(7).position = Vector2(11.0, 6.0)
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).has_ball = true
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(10.0, 6.0))

	var l_ord: TurnOrdersScript = TurnOrdersScript.new()
	l_ord.team_id = SimConstantsScript.TeamSide.LEFT
	l_ord.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(10.0, 2.0), 2))
	var r_ord: TurnOrdersScript = TurnOrdersScript.new()
	r_ord.team_id = SimConstantsScript.TeamSide.RIGHT
	r_ord.set_phase1(7, _make_move([Vector2(10.0, 6.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))

	var recorder: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(state, l_ord, r_ord, false, recorder)

	var decoded: TurnRecorderScript = PacketCodecScript.decode_turn_packet(PacketCodecScript.encode_turn_packet(recorder))
	assert_true(decoded != null and decoded.events.size() >= 3, "Sub-tick events recorded and decoded")

	# Verify monotonic ordering by (time, tick)
	for i: int in range(1, decoded.events.size()):
		var prev_ev: TurnRecorderScript.RecordedEvent = decoded.events[i - 1]
		var cur_ev: TurnRecorderScript.RecordedEvent = decoded.events[i]
		assert_true(cur_ev.time >= prev_ev.time - 1e-6, "Events ordered monotonically by sub-tick time")

	var steal_ev: TurnRecorderScript.RecordedEvent = null
	for ev: TurnRecorderScript.RecordedEvent in decoded.events:
		if ev.event_type == "windup_stolen_slide":
			steal_ev = ev
			break
	assert_true(steal_ev != null, "windup_stolen_slide recorded")
	assert_approx(steal_ev.time, 0.20, "Sub-tick timestamp exact at 0.20s", 0.02)
	assert_approx(PacketCodecScript.dequantize_coord(steal_ev.x_q), 10.0, "Sub-tick position x accurate", 0.001)
	assert_approx(PacketCodecScript.dequantize_coord(steal_ev.y_q), 6.0, "Sub-tick position y accurate", 0.001)


func test_skill_hooks_noop_and_extension_points() -> void:
	# 1. TrajectorySpec quadratic Bezier math
	var traj: SkillHooksScript.TrajectorySpec = SkillHooksScript.TrajectorySpec.new()
	traj.is_curved = true
	traj.p0 = Vector2(0.0, 0.0)
	traj.control_point = Vector2(5.0, 2.0)
	traj.p2 = Vector2(10.0, 0.0)
	assert_eq(traj.evaluate_bezier(0.0), Vector2(0.0, 0.0), "Bezier t=0")
	assert_eq(traj.evaluate_bezier(1.0), Vector2(10.0, 0.0), "Bezier t=1")
	assert_eq(traj.evaluate_bezier(0.5), Vector2(5.0, 1.0), "Bezier t=0.5 midpoint")
	assert_approx(traj.evaluate_tangent(0.5).x, 1.0, "Bezier midpoint tangent horizontal")

	# 2. Mock hook subclass triggers skip_control_pause & immediate RMB release
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	state.get_player(1).position = Vector2(6.0, 6.0)
	state.get_player(2).position = Vector2(10.0, 6.0)
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).has_ball = true
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(6.0, 6.0))

	var l_ord: TurnOrdersScript = TurnOrdersScript.new()
	l_ord.team_id = SimConstantsScript.TeamSide.LEFT
	l_ord.set_phase1(1, _make_move([], SimConstantsScript.ActionType.PASS_LOW, Vector2(10.0, 6.0), 2))
	l_ord.set_phase2(1, _make_move([Vector2(8.0, 6.0)])) # immediate RMB release on player 1!
	l_ord.set_phase2(2, _make_move([Vector2(12.0, 6.0)])) # skip_control_pause on player 2!

	var hook_probe: _MockHookProbe = _MockHookProbe.new()
	var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, TurnOrdersScript.new(), false, null, hook_probe)
	assert_true(res.valid, "Simulated turn with hooks valid")
	assert_true(hook_probe.launch_hook_called, "on_pass_launched_reactive called")
	assert_true(hook_probe.pursuit_ticks > 0, "on_tick_pursuit_update called each tick")
	assert_true(not res.has_event("control_pause_started"), "skip_control_pause hook bypassed 0.20s pause on player 2")
	assert_approx(state.get_player(1).position.x, 8.0, "Player 1 completed immediate Phase 2 run")
	assert_approx(state.get_player(2).position.x, 12.0, "Player 2 completed Phase 2 dribble")


func test_full_30_turn_match_golden_goal_and_tactical_penalties_headless() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	assert_true(PresetValidatorScript.validate_preset(left).is_valid, "Left preset valid")
	assert_true(PresetValidatorScript.validate_preset(right).is_valid, "Right preset valid")

	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	var recorded_packets: Array[PackedByteArray] = []

	# Simulate 30 regulation turns (2 halves x 15 turns) with safe possession/passing orders
	for turn_idx: int in range(30):
		state.turn_seed = 10000 + turn_idx
		var l_ord: TurnOrdersScript = TurnOrdersScript.new()
		l_ord.team_id = SimConstantsScript.TeamSide.LEFT
		var r_ord: TurnOrdersScript = TurnOrdersScript.new()
		r_ord.team_id = SimConstantsScript.TeamSide.RIGHT

		if state.ball.is_owned():
			var owner: PlayerStateScript = state.get_player(state.ball.owner_id)
			var mate: PlayerStateScript = null
			for p: PlayerStateScript in state.get_team_players(owner.team_id):
				if p.player_id != owner.player_id and not p.is_goalkeeper():
					mate = p
					break
			if mate != null and owner.position.distance_to(mate.position) <= 6.0:
				var pass_po: PhaseOrderScript = _make_move([], SimConstantsScript.ActionType.PASS_LOW, mate.position, mate.player_id)
				if owner.team_id == SimConstantsScript.TeamSide.LEFT:
					l_ord.set_phase1(owner.player_id, pass_po)
				else:
					r_ord.set_phase1(owner.player_id, pass_po)

		var rec: TurnRecorderScript = TurnRecorderScript.new()
		var t_res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, r_ord, true, rec)
		assert_true(t_res.valid, "Turn %d valid" % (turn_idx + 1))

		var pkt: PackedByteArray = PacketCodecScript.encode_turn_packet(rec)
		var dec: TurnRecorderScript = PacketCodecScript.decode_turn_packet(pkt)
		assert_true(dec != null and dec.samples.size() >= 1, "Turn %d packet roundtrip intact" % (turn_idx + 1))
		recorded_packets.append(pkt)

		var adv: Dictionary = MatchRulesScript.advance_half_or_match(state, t_res)
		if turn_idx == 14:
			assert_true(bool(adv["half_ended"]) and state.half == 2, "Half 1 ends at turn 15 -> Half 2")
		if turn_idx == 29:
			assert_true(bool(adv["half_ended"]) and bool(adv.get("tied", false)), "Turn 30 ends tied 0-0")

	assert_eq(recorded_packets.size(), 30, "All 30 regulation turns recorded and encoded")

	# Golden Goal (3 turns)
	TiebreakersScript.start_golden_goal(state, 777, 3)
	assert_eq(state.phase, SimConstantsScript.MatchPhase.GOLDEN_GOAL, "Started Golden Goal")
	for gg_idx: int in range(3):
		state.turn_seed = 20000 + gg_idx
		var gg_rec: TurnRecorderScript = TurnRecorderScript.new()
		var gg_res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, TurnOrdersScript.new(), TurnOrdersScript.new(), true, gg_rec)
		assert_true(gg_res.valid, "Golden Goal turn %d valid" % (gg_idx + 1))
		var gg_dec: TurnRecorderScript = PacketCodecScript.decode_turn_packet(PacketCodecScript.encode_turn_packet(gg_rec))
		assert_true(gg_dec != null, "Golden Goal packet decoded")
		var gg_eval: Dictionary = TiebreakersScript.evaluate_golden_goal_turn(state)
		if gg_idx == 2:
			assert_true(bool(gg_eval["go_to_penalties"]), "After 3 tied GG turns -> Tactical Penalties")

	# Geometric Tactical Penalties
	var shootout: TiebreakersScript.TacticalPenaltyShootout = TiebreakersScript.create_tactical_shootout(state, SimConstantsScript.TeamSide.LEFT)
	var kick_seed: int = 30000
	while not shootout.finished:
		var is_left: bool = (shootout.next_kicking_team == SimConstantsScript.TeamSide.LEFT)
		var aim_y: float = 8.0 if is_left else 6.0
		var gk_y: float = 6.0
		shootout.execute_next_kick(aim_y, gk_y, kick_seed)
		kick_seed += 1

	assert_true(shootout.finished, "Tactical penalty shootout finished")
	assert_eq(shootout.winner_team, SimConstantsScript.TeamSide.LEFT, "LEFT wins shootout cleanly")
