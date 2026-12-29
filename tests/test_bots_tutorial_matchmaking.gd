extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const LocalMatchHostScript: GDScript = preload("res://server/local_match_host.gd")
const PlayerProfileStoreScript: GDScript = preload("res://server/player_profile_store.gd")
const MatchmakingServiceScript: GDScript = preload("res://server/matchmaking.gd")
const BotBaseScript: GDScript = preload("res://bots/bot_base.gd")
const BotFactoryScript: GDScript = preload("res://bots/bot_factory.gd")
const TutorialManagerScript: GDScript = preload("res://tutorial/tutorial_manager.gd")


func _make_valid_team(team_side: int, label_prefix: String = "T") -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "%s_%d" % [label_prefix, team_side]
	team.club_name = "Club %s" % label_prefix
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
		p.player_name = "%s_%d" % [label_prefix, i]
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


func test_three_scripted_bots_100pct_legal_orders_server_validated() -> void:
	var profiles: Array[String] = BotFactoryScript.list_profiles()
	assert_eq(profiles.size(), 3, "BotFactory must expose 3 scripted bot profiles")
	assert_true(profiles.has(BotBaseScript.PROFILE_DEFENSIVE_COUNTER), "Must include defensive_counter")
	assert_true(profiles.has(BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA), "Must include possession_tiki_taka")
	assert_true(profiles.has(BotBaseScript.PROFILE_PRESS_SWEEPER_GK), "Must include press_sweeper_gk")

	# 1. All 3 bot presets must pass strict <= 310 pt validation
	for pid: String in profiles:
		var bot: BotBaseScript = BotFactoryScript.create_bot(pid)
		assert_true(bot != null, "Factory must instantiate bot for %s" % pid)
		var l_pre: TeamPresetScript = bot.build_default_preset(SimConstantsScript.TeamSide.LEFT)
		var r_pre: TeamPresetScript = bot.build_default_preset(SimConstantsScript.TeamSide.RIGHT)
		var l_val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(l_pre, false)
		var r_val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(r_pre, false)
		assert_true(l_val.is_valid, "Left preset for bot %s invalid: %s" % [pid, str(l_val.errors)])
		assert_true(r_val.is_valid, "Right preset for bot %s invalid: %s" % [pid, str(r_val.errors)])
		assert_true(l_val.total_cost <= 310, "Left preset for %s exceeded 310 pts: %d" % [pid, l_val.total_cost])

	# 2. MatchRoom server-side validation of bot orders across 12 turns for each profile pair
	var hook: SkillEngineScript = SkillEngineScript.new()
	var total_bot_orders_checked: int = 0
	for idx: int in range(profiles.size()):
		var left_id: String = profiles[idx]
		var right_id: String = profiles[(idx + 1) % profiles.size()]
		var bot_left: BotBaseScript = BotFactoryScript.create_bot(left_id)
		var bot_right: BotBaseScript = BotFactoryScript.create_bot(right_id)

		var cfg: MatchRoomScript.RoomConfig = MatchRoomScript.RoomConfig.new()
		cfg.turns_per_half = 8
		cfg.clocks_enabled = false
		cfg.afk_enabled = false
		var room: MatchRoomScript = MatchRoomScript.new("bot_val_%d" % idx, cfg)
		room.join_player(SimConstantsScript.TeamSide.LEFT, "bot_l", bot_left.build_default_preset(SimConstantsScript.TeamSide.LEFT))
		room.join_player(SimConstantsScript.TeamSide.RIGHT, "bot_r", bot_right.build_default_preset(SimConstantsScript.TeamSide.RIGHT))
		assert_true(room.is_match_started(), "Bot validation room must start immediately")

		for _turn: int in range(12):
			if room.room_state == MatchRoomScript.RoomState.FINISHED:
				break
			if room.room_state == MatchRoomScript.RoomState.PENALTY_PLANNING:
				break
			var st: MatchStateScript = room.match_state
			var o_left: TurnOrdersScript = bot_left.generate_orders(st, SimConstantsScript.TeamSide.LEFT)
			var o_right: TurnOrdersScript = bot_right.generate_orders(st, SimConstantsScript.TeamSide.RIGHT)

			var core_l: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(st, o_left, hook)
			var core_r: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(st, o_right, hook)
			assert_true(core_l.is_valid, "Bot %s generated CoreSim-invalid order turn %d: %s" % [left_id, st.turn_number, str(core_l.errors)])
			assert_true(core_r.is_valid, "Bot %s generated CoreSim-invalid order turn %d: %s" % [right_id, st.turn_number, str(core_r.errors)])

			var raw_l: Dictionary = ServerProtocolScript.turn_orders_to_dict(o_left)
			var raw_r: Dictionary = ServerProtocolScript.turn_orders_to_dict(o_right)
			var srv_l: Dictionary = room.validate_server_orders(SimConstantsScript.TeamSide.LEFT, raw_l)
			var srv_r: Dictionary = room.validate_server_orders(SimConstantsScript.TeamSide.RIGHT, raw_r)
			assert_true(bool(srv_l.get("valid", false)), "Server rejected bot %s orders: %s" % [left_id, str(srv_l.get("errors", []))])
			assert_true(bool(srv_r.get("valid", false)), "Server rejected bot %s orders: %s" % [right_id, str(srv_r.get("errors", []))])

			var sub_l: Dictionary = room.submit_turn_orders_dict(SimConstantsScript.TeamSide.LEFT, raw_l)
			var sub_r: Dictionary = room.submit_turn_orders_dict(SimConstantsScript.TeamSide.RIGHT, raw_r)
			assert_true(bool(sub_l.get("ok", false)), "submit_turn_orders_dict rejected left bot %s: %s" % [left_id, str(sub_l.get("errors", []))])
			assert_true(bool(sub_r.get("ok", false)), "submit_turn_orders_dict rejected right bot %s: %s" % [right_id, str(sub_r.get("errors", []))])
			total_bot_orders_checked += 2
		assert_true(room.match_state.turn_number > 1 or room.room_state == MatchRoomScript.RoomState.FINISHED, "Match must advance past turn 1 during bot loop")

		# Penalty aim sanity
		var gk_y: float = bot_left.choose_penalty_y(room.match_state, SimConstantsScript.TeamSide.LEFT, false)
		var kick_y: float = bot_right.choose_penalty_y(room.match_state, SimConstantsScript.TeamSide.RIGHT, true)
		assert_true(gk_y >= SimConstantsScript.GOAL_MIN_Y and gk_y <= SimConstantsScript.GOAL_MAX_Y, "Bot GK penalty aim within goal")
		assert_true(kick_y >= SimConstantsScript.GOAL_MIN_Y and kick_y <= SimConstantsScript.GOAL_MAX_Y, "Bot kicker penalty aim within goal")

	assert_true(total_bot_orders_checked >= 40, "Must validate at least 40 bot TurnOrders across profiles")

	# 3. LocalMatchHost offline Bot Match integration with bot_profile_id
	for pid_host: String in profiles:
		var host: LocalMatchHostScript = LocalMatchHostScript.new()
		var user_pre: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT, "Player")
		var host_cfg: MatchRoomScript.RoomConfig = MatchRoomScript.RoomConfig.new()
		host_cfg.turns_per_half = 4
		var ok_setup: Dictionary = host.setup_bot_match(user_pre, null, host_cfg, pid_host)
		assert_true(bool(ok_setup.get("ok", false)), "LocalMatchHost.setup_bot_match failed for profile %s" % pid_host)
		assert_eq(host.bot_profile_id, pid_host, "LocalMatchHost should store active bot profile id")
		host.pop_messages(SimConstantsScript.TeamSide.LEFT)

		var idle_orders: TurnOrdersScript = TurnOrdersScript.new()
		idle_orders.team_id = SimConstantsScript.TeamSide.LEFT
		idle_orders.turn_number = host.get_match_state().turn_number
		host.send_client_message(
			SimConstantsScript.TeamSide.LEFT,
			ServerProtocolScript.make_message(
				ServerProtocolScript.MSG_SUBMIT_ORDERS,
				ServerProtocolScript.turn_orders_to_dict(idle_orders)
			)
		)
		var msgs: Array[Dictionary] = host.pop_messages(SimConstantsScript.TeamSide.LEFT)
		var saw_resolved: bool = false
		for m: Dictionary in msgs:
			if str(m.get("type", "")) == ServerProtocolScript.MSG_TURN_RESOLVED:
				saw_resolved = true
		assert_true(saw_resolved, "Bot profile %s should auto-submit valid orders and resolve turn in LocalMatchHost" % pid_host)


func test_tutorial_all_three_lessons_playable_over_sandbox() -> void:
	var mgr: TutorialManagerScript = TutorialManagerScript.new()
	var initial_summary: Dictionary = mgr.get_progress_summary()
	assert_eq(int(initial_summary.get("total_lessons", 0)), 3, "TutorialManager must expose 3 lessons")

	# --- Lesson 1: LMB Move in Phase 1 + RMB Pass in Phase 2 ---
	var s1: Dictionary = mgr.start_lesson(1)
	assert_true(bool(s1.get("ok", false)), "Lesson 1 must initialize over Sandbox")
	var o1: TurnOrdersScript = TurnOrdersScript.new()
	o1.team_id = SimConstantsScript.TeamSide.LEFT
	o1.turn_number = mgr.host.get_match_state().turn_number
	var p1_l1: PhaseOrderScript = PhaseOrderScript.new()
	p1_l1.waypoints = [Vector2(7.0, 4.0), Vector2(8.0, 5.0)]
	o1.set_phase1(1, p1_l1)
	var p2_pass: PhaseOrderScript = PhaseOrderScript.new()
	p2_pass.action_type = SimConstantsScript.ActionType.PASS_LOW
	p2_pass.target_player_id = 2
	p2_pass.action_target = Vector2(10.0, 6.0)
	o1.set_phase2(1, p2_pass)

	var r1: Dictionary = mgr.submit_player_orders(o1)
	assert_true(bool(r1.get("passed", false)), "Lesson 1 must pass on valid 2-segment LMB + RMB: %s" % str(r1.get("feedback", "")))
	assert_true(bool(r1.get("lesson_completed", false)), "Lesson 1 must finish after Step 0")

	# --- Lesson 2: Duel DEF vs DRI + Slide Tackle during Wind-up ---
	var s2: Dictionary = mgr.start_lesson(2)
	assert_true(bool(s2.get("ok", false)), "Lesson 2 must initialize")
	# Step 0: Duel
	var o2_0: TurnOrdersScript = TurnOrdersScript.new()
	o2_0.team_id = SimConstantsScript.TeamSide.LEFT
	o2_0.turn_number = mgr.host.get_match_state().turn_number
	var p1_l2_0: PhaseOrderScript = PhaseOrderScript.new()
	p1_l2_0.waypoints = [Vector2(10.0, 6.0)]
	o2_0.set_phase1(1, p1_l2_0)
	var r2_0: Dictionary = mgr.submit_player_orders(o2_0)
	assert_true(bool(r2_0.get("passed", false)), "Lesson 2 Step 0 duel must pass: %s" % str(r2_0.get("feedback", "")))
	assert_true(not bool(r2_0.get("lesson_completed", false)), "Lesson 2 has 2 steps")

	# Step 1: Slide Tackle into wind-up
	var o2_1: TurnOrdersScript = TurnOrdersScript.new()
	o2_1.team_id = SimConstantsScript.TeamSide.LEFT
	o2_1.turn_number = mgr.host.get_match_state().turn_number
	var p1_l2_1: PhaseOrderScript = PhaseOrderScript.new()
	p1_l2_1.waypoints = [Vector2(10.0, 6.0)]
	p1_l2_1.action_type = SimConstantsScript.ActionType.SLIDE_TACKLE
	o2_1.set_phase1(1, p1_l2_1)
	var r2_1: Dictionary = mgr.submit_player_orders(o2_1)
	assert_true(bool(r2_1.get("passed", false)), "Lesson 2 Step 1 wind-up slide steal must pass: %s" % str(r2_1.get("feedback", "")))
	assert_true(bool(r2_1.get("lesson_completed", false)), "Lesson 2 must complete after Step 1")

	# --- Lesson 3: Offside + Dispersion + FIN% vs FIR ---
	var s3: Dictionary = mgr.start_lesson(3)
	assert_true(bool(s3.get("ok", false)), "Lesson 3 must initialize")

	# Step 0 (negative case first: intentional offside pass to P2 + Sandbox reset)
	var o3_bad: TurnOrdersScript = TurnOrdersScript.new()
	o3_bad.team_id = SimConstantsScript.TeamSide.LEFT
	o3_bad.turn_number = mgr.host.get_match_state().turn_number
	var p1_bad: PhaseOrderScript = PhaseOrderScript.new()
	p1_bad.action_type = SimConstantsScript.ActionType.PASS_LOW
	p1_bad.target_player_id = 2
	p1_bad.action_target = Vector2(16.0, 4.0)
	o3_bad.set_phase1(1, p1_bad)
	var r3_bad: Dictionary = mgr.submit_player_orders(o3_bad)
	assert_true(not bool(r3_bad.get("passed", false)), "Passing to offside P2 must fail Step 0")

	mgr.reset_current_step()
	var o3_0: TurnOrdersScript = TurnOrdersScript.new()
	o3_0.team_id = SimConstantsScript.TeamSide.LEFT
	o3_0.turn_number = mgr.host.get_match_state().turn_number
	var p1_l3_0: PhaseOrderScript = PhaseOrderScript.new()
	p1_l3_0.action_type = SimConstantsScript.ActionType.PASS_LOW
	p1_l3_0.target_player_id = 3
	p1_l3_0.action_target = Vector2(11.0, 8.0)
	o3_0.set_phase1(1, p1_l3_0)
	var r3_0: Dictionary = mgr.submit_player_orders(o3_0)
	assert_true(bool(r3_0.get("passed", false)), "Lesson 3 Step 0 onside pass to P3 must pass: %s" % str(r3_0.get("feedback", "")))

	# Step 1: Pass within PAS=10 comfortable range (<= 7.0 cells -> 0 dispersion)
	var o3_1: TurnOrdersScript = TurnOrdersScript.new()
	o3_1.team_id = SimConstantsScript.TeamSide.LEFT
	o3_1.turn_number = mgr.host.get_match_state().turn_number
	var p1_l3_1: PhaseOrderScript = PhaseOrderScript.new()
	p1_l3_1.action_type = SimConstantsScript.ActionType.PASS_LOW
	p1_l3_1.target_player_id = 2
	p1_l3_1.action_target = Vector2(12.0, 6.0)
	o3_1.set_phase1(1, p1_l3_1)
	var r3_1: Dictionary = mgr.submit_player_orders(o3_1)
	assert_true(bool(r3_1.get("passed", false)), "Lesson 3 Step 1 zero-dispersion pass must pass: %s" % str(r3_1.get("feedback", "")))

	# Step 2: Move close in Phase 1 & finish in Phase 2 with FIN 18 vs FIR 8
	var o3_2: TurnOrdersScript = TurnOrdersScript.new()
	o3_2.team_id = SimConstantsScript.TeamSide.LEFT
	o3_2.turn_number = mgr.host.get_match_state().turn_number
	var p1_l3_2: PhaseOrderScript = PhaseOrderScript.new()
	p1_l3_2.waypoints = [Vector2(17.0, 6.0)]
	o3_2.set_phase1(1, p1_l3_2)
	var p2_l3_2: PhaseOrderScript = PhaseOrderScript.new()
	p2_l3_2.action_type = SimConstantsScript.ActionType.SHOOT
	p2_l3_2.action_target = Vector2(22.5, 6.0)
	o3_2.set_phase2(1, p2_l3_2)
	var r3_2: Dictionary = mgr.submit_player_orders(o3_2)
	assert_true(bool(r3_2.get("passed", false)), "Lesson 3 Step 2 FIN vs FIR goal must pass: %s" % str(r3_2.get("feedback", "")))
	assert_true(bool(r3_2.get("lesson_completed", false)), "Lesson 3 must complete after Step 2")

	var summary: Dictionary = mgr.get_progress_summary()
	assert_eq(int(summary.get("completed_count", 0)), 3, "All 3 tutorial lessons should be marked completed")
	assert_true(bool(summary.get("all_completed", false)), "Tutorial summary should report all_completed=true")


func test_matchmaking_mmr_pairing_window_expansion_and_zero_preset_leak() -> void:
	var store: PlayerProfileStoreScript = PlayerProfileStoreScript.new()
	store.set_mmr("alice", 1000)
	store.set_mmr("bob", 1250) # 250 gap -> blocked initially (window 100), matches after 30s (window 250)
	store.set_mmr("carol", 1040) # 40 gap with alice -> immediate match if queued

	var mm: MatchmakingServiceScript = MatchmakingServiceScript.new(store, 4242)

	# 1. Invalid preset (>310 pts) must be rejected before entering queue
	var over_budget: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT, "Over")
	over_budget.players[1].mov = 20
	over_budget.players[1].pas = 20
	over_budget.players[1].fin = 20
	over_budget.players[1].dri = 20
	over_budget.players[1].pot = 20
	var bad_enq: Dictionary = mm.enqueue_ranked(1, "alice", over_budget)
	assert_true(not bool(bad_enq.get("ok", false)), "Over-budget preset must be blocked pre-queue")
	assert_eq(mm.get_ranked_queue_size(), 0, "Rejected preset must not enqueue player")

	# 2. Enqueue alice (1000) & bob (1250) -> diff 250 > initial window 100 -> no match yet
	var p_alice: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT, "AliceSecret")
	var p_bob: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT, "BobSecret")
	var res_a: Dictionary = mm.enqueue_ranked(10, "alice", p_alice)
	var res_b: Dictionary = mm.enqueue_ranked(11, "bob", p_bob)
	assert_true(bool(res_a.get("ok", false)) and not bool(res_a.get("matched", false)), "Alice waits alone")
	assert_true(bool(res_b.get("ok", false)) and not bool(res_b.get("matched", false)), "Bob outside 100 MMR window initially")
	assert_eq(mm.get_ranked_queue_size(), 2, "Both stay queued")

	# 3. Carol (1040) enters -> closest MMR pairs immediately with Alice (diff=40 <= 100), leaving Bob
	var p_carol: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT, "CarolSecret")
	var res_c: Dictionary = mm.enqueue_ranked(12, "carol", p_carol)
	assert_true(bool(res_c.get("ok", false)) and bool(res_c.get("matched", false)), "Carol (1040) matches immediately with Alice (1000)")
	assert_eq(mm.get_ranked_queue_size(), 1, "Only Bob remains queued")
	assert_true(mm.is_player_queued("bob"), "Bob should still be in queue")

	# 4. Zero preset leak in match_found notices prior to kickoff
	var m_ac: Dictionary = res_c["match"] as Dictionary
	var l_notice: Dictionary = m_ac["left_notice"] as Dictionary
	var r_notice: Dictionary = m_ac["right_notice"] as Dictionary
	assert_true(not l_notice.has("opponent_preset"), "left_notice must never leak opponent_preset")
	assert_true(not l_notice.has("players"), "left_notice must never leak roster")
	assert_true(not r_notice.has("opponent_preset"), "right_notice must never leak opponent_preset")
	assert_eq(bool(l_notice.get("presets_revealed", true)), false, "presets_revealed must be false pre-kickoff")

	# Join both players to room -> full reveal happens strictly at kickoff (MSG_MATCH_STARTED)
	var room_ac: MatchRoomScript = mm.get_room(str(m_ac["room_id"]))
	assert_true(room_ac != null, "Ranked match must allocate MatchRoom")
	assert_eq(bool(room_ac.is_match_started()), false, "Room not started until both peers join")
	assert_eq(room_ac.pop_messages(SimConstantsScript.TeamSide.LEFT).size(), 0, "Zero outbox messages before join/kickoff")

	room_ac.join_player(SimConstantsScript.TeamSide.LEFT, "alice", null)
	# Even after Left joins alone, match hasn't kicked off so Right preset must not be revealed yet
	var left_pre_ko: Array[Dictionary] = room_ac.pop_messages(SimConstantsScript.TeamSide.LEFT)
	for msg: Dictionary in left_pre_ko:
		assert_true(str(msg.get("type", "")) != ServerProtocolScript.MSG_MATCH_STARTED, "Cannot start match on single join")
		var payload_pre: Dictionary = msg.get("payload", {}) as Dictionary
		assert_true(not payload_pre.has("right_preset"), "Must not reveal right preset before both join")

	room_ac.join_player(SimConstantsScript.TeamSide.RIGHT, "carol", null)
	assert_true(room_ac.is_match_started(), "Both joined -> kickoff started")
	var ko_msgs: Array[Dictionary] = room_ac.pop_messages(SimConstantsScript.TeamSide.LEFT)
	var saw_match_started: bool = false
	for msg_ko: Dictionary in ko_msgs:
		if str(msg_ko.get("type", "")) == ServerProtocolScript.MSG_MATCH_STARTED:
			saw_match_started = true
	assert_true(saw_match_started, "Kickoff must emit MSG_MATCH_STARTED revealing rosters")

	# 5. Expanding window test: Bob (1250) + Dave (1550) diff=300; window starts 100 -> 40s wait expands to 300!
	store.set_mmr("dave", 1550)
	var res_d: Dictionary = mm.enqueue_ranked(13, "dave", _make_valid_team(SimConstantsScript.TeamSide.LEFT, "Dave"))
	assert_true(not bool(res_d.get("matched", false)), "300 MMR gap must wait initially")
	var poll_mid: Array[Dictionary] = mm.poll_ranked_queue(20.0) # window becomes 200 < 300
	assert_eq(poll_mid.size(), 0, "20s wait -> 200 window must still not match 300 diff")
	var poll_late: Array[Dictionary] = mm.poll_ranked_queue(20.0) # 40s total -> window 300
	assert_eq(poll_late.size(), 1, "40s wait -> 300 window must pair Bob and Dave")
	assert_eq(mm.get_ranked_queue_size(), 0, "Queue should now be empty")


func test_private_rooms_by_code_configurable_rules_and_blind_preset_lock() -> void:
	var store: PlayerProfileStoreScript = PlayerProfileStoreScript.new()
	var mm: MatchmakingServiceScript = MatchmakingServiceScript.new(store, 9001)

	var custom_rules: Dictionary = {
		"turns_per_half": 10,
		"turn_time_seconds": 35.0,
		"bank_time_seconds": 45.0,
		"tiebreaker_mode": "golden_goal",
		"golden_goal_turns": 2,
		"ranked_mode": false,
		"clocks_enabled": true,
	}
	var created: Dictionary = mm.create_private_room("host_user", custom_rules)
	assert_true(bool(created.get("ok", false)), "Private room creation must succeed")
	var code: String = str(created.get("code", ""))
	assert_eq(code.length(), 6, "Private room code must be 6 characters")

	var joined: Dictionary = mm.join_private_room(code.to_lower(), "guest_user")
	assert_true(bool(joined.get("ok", false)), "Guest join by case-insensitive code must succeed")
	assert_eq(int(joined.get("team_side", -1)), SimConstantsScript.TeamSide.RIGHT, "Guest assigned RIGHT team")

	var third_join: Dictionary = mm.join_private_room(code, "intruder_user")
	assert_true(not bool(third_join.get("ok", false)), "Full private room must reject 3rd player")

	# Host locks preset blindly; Guest inspects status -> presets_revealed=false, zero opponent preset leak
	var host_pre: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT, "HostSecret")
	var sub_h: Dictionary = mm.submit_private_preset(code, "host_user", host_pre)
	assert_true(bool(sub_h.get("ok", false)), "Host blind preset lock must succeed")
	assert_true(not bool(sub_h.get("started", true)), "Match must not start until guest locks too")

	var status_mid: Dictionary = mm.get_private_room_status(code, "guest_user")
	assert_true(bool(status_mid.get("host_locked", false)), "Guest sees host locked status")
	assert_true(not bool(status_mid.get("presets_revealed", true)), "Opponent preset must stay hidden prior to kickoff")
	assert_true(not status_mid.has("host_preset"), "Status must never expose host_preset before kickoff")

	# Guest locks -> room kicks off with custom rules!
	var guest_pre: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT, "GuestSecret")
	var sub_g: Dictionary = mm.submit_private_preset(code, "guest_user", guest_pre)
	assert_true(bool(sub_g.get("ok", false)) and bool(sub_g.get("started", false)), "Match kicks off once both presets lock")

	var priv_room: MatchRoomScript = mm.get_room(str(created["room_id"]))
	assert_true(priv_room != null and priv_room.is_match_started(), "Private MatchRoom must be active")
	assert_eq(priv_room.config.turns_per_half, 10, "Custom turns_per_half applied")
	assert_approx(priv_room.config.turn_time_seconds, 35.0, "Custom turn_time_seconds applied", 0.01)
	assert_eq(priv_room.config.tiebreaker_mode, "golden_goal", "Custom tiebreaker_mode applied")
	assert_eq(priv_room.config.ranked_mode, false, "Private room ranked_mode is false")


func test_server_profile_mmr_json_persistence_roundtrip() -> void:
	var tmp_path: String = ProjectSettings.globalize_path("res://_tmp_test_profiles.json")
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	var store1: PlayerProfileStoreScript = PlayerProfileStoreScript.new(tmp_path)
	store1.set_mmr("winner_p", 1000)
	store1.set_mmr("loser_p", 1000)

	var mm: MatchmakingServiceScript = MatchmakingServiceScript.new(store1, 1337)
	var enq1: Dictionary = mm.enqueue_ranked(1, "winner_p", _make_valid_team(SimConstantsScript.TeamSide.LEFT, "W"))
	var enq2: Dictionary = mm.enqueue_ranked(2, "loser_p", _make_valid_team(SimConstantsScript.TeamSide.LEFT, "L"))
	assert_true(bool(enq1.get("ok", false)) and bool(enq2.get("matched", false)), "Ranked match for persistence test")
	var m: Dictionary = enq2["match"] as Dictionary
	var room_id: String = str(m["room_id"])
	var room: MatchRoomScript = mm.get_room(room_id)
	room.join_player(SimConstantsScript.TeamSide.LEFT, "winner_p", null)
	room.join_player(SimConstantsScript.TeamSide.RIGHT, "loser_p", null)
	room.match_state.winner_team = SimConstantsScript.TeamSide.LEFT
	room.room_state = MatchRoomScript.RoomState.FINISHED

	var settled: Dictionary = mm.complete_ranked_match(room_id)
	assert_true(bool(settled.get("ok", false)), "complete_ranked_match must update Elo MMR")
	assert_eq(store1.get_mmr("winner_p"), 1016, "Equal 1000 Elo K=32 win -> 1016")
	assert_eq(store1.get_mmr("loser_p"), 984, "Equal 1000 Elo K=32 loss -> 984")

	# Also persist a player preset alongside MMR and verify full JSON reload on a new store
	var saved_pre: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT, "SavedClub")
	var save_pre_res: Dictionary = store1.save_player_presets("winner_p", [PresetSerializerScript.to_dict(saved_pre)])
	assert_true(bool(save_pre_res.get("ok", false)), "Profile store should persist valid player preset")

	var store2: PlayerProfileStoreScript = PlayerProfileStoreScript.new(tmp_path)
	assert_eq(store2.get_mmr("winner_p"), 1016, "Reloaded store must preserve winner MMR 1016")
	assert_eq(store2.get_mmr("loser_p"), 984, "Reloaded store must preserve loser MMR 984")
	var w_prof: Dictionary = store2.get_or_create_profile("winner_p")
	assert_eq(int(w_prof.get("wins", 0)), 1, "Reloaded store preserves win count")
	var reloaded_presets: Array[Dictionary] = store2.load_player_presets("winner_p")
	assert_eq(reloaded_presets.size(), 1, "Reloaded store preserves saved presets")

	# Cleanup temp file so workspace stays clean
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)
