extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const WsServerScript: GDScript = preload("res://server/ws_server.gd")
const LocalMatchHostScript: GDScript = preload("res://server/local_match_host.gd")


func _make_valid_team(team_side: int) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Server Team %d" % team_side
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


func _make_order(
	wps: Array[Vector2],
	action: int = SimConstantsScript.ActionType.NONE,
	target: Vector2 = Vector2.ZERO,
	target_id: int = -1,
	skill_id: String = ""
) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign(wps)
	po.action_type = action
	po.action_target = target
	po.target_player_id = target_id
	po.skill_id = skill_id
	return po


func _find_msg(msgs: Array[Dictionary], msg_type: String) -> Dictionary:
	for m: Dictionary in msgs:
		if str(m.get("type", "")) == msg_type:
			return m
	return {}


func _has_msg(msgs: Array[Dictionary], msg_type: String) -> bool:
	return not _find_msg(msgs, msg_type).is_empty()


func _setup_started_ws_match() -> Dictionary:
	var server: WsServerScript = WsServerScript.new()
	var room: MatchRoomScript = server.create_room("room_main")
	var peer_l: int = server.register_virtual_peer()
	var peer_r: int = server.register_virtual_peer()

	var left_team: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right_team: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)

	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_JOIN_ROOM,
		{
			"team_id": SimConstantsScript.TeamSide.LEFT,
			"player_uid": "user_l",
			"preset": ServerProtocolScript.team_preset_to_dict(left_team),
		},
		"room_main"
	))
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_JOIN_ROOM,
		{
			"team_id": SimConstantsScript.TeamSide.RIGHT,
			"player_uid": "user_r",
			"preset": ServerProtocolScript.team_preset_to_dict(right_team),
		},
		"room_main"
	))

	var l_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l)
	var r_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_r)
	var l_join: Dictionary = _find_msg(l_msgs, ServerProtocolScript.MSG_JOINED_ROOM)
	var r_join: Dictionary = _find_msg(r_msgs, ServerProtocolScript.MSG_JOINED_ROOM)

	return {
		"server": server,
		"room": room,
		"peer_l": peer_l,
		"peer_r": peer_r,
		"token_l": str((l_join["payload"] as Dictionary)["session_token"]),
		"token_r": str((r_join["payload"] as Dictionary)["session_token"]),
		"l_msgs": l_msgs,
		"r_msgs": r_msgs,
	}


# ------------------------------------------------------------------------------
# 1. Preset Locking, Salary Cap 310 pts & Pre-Kickoff Secrecy
# ------------------------------------------------------------------------------
func test_preset_lock_salary_cap_310_and_pre_kickoff_secrecy() -> void:
	var server: WsServerScript = WsServerScript.new()
	var room: MatchRoomScript = server.create_room("room_sec")
	var peer_l: int = server.register_virtual_peer()
	var peer_r: int = server.register_virtual_peer()

	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_JOIN_ROOM,
		{"team_id": SimConstantsScript.TeamSide.LEFT, "player_uid": "uid_l"},
		"room_sec"
	))
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_JOIN_ROOM,
		{"team_id": SimConstantsScript.TeamSide.RIGHT, "player_uid": "uid_r"},
		"room_sec"
	))
	server.pop_virtual_messages(peer_l)
	server.pop_virtual_messages(peer_r)

	# Exploit A: 311 pts Salary Cap cheat rejected
	var cheat_311: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	# Increase attributes across outfielders to exceed 310 pts while keeping each <= 95
	for i: int in range(1, 6):
		cheat_311.players[i].mov = 13
		cheat_311.players[i].pas = 13
		cheat_311.players[i].pot = 10
		cheat_311.players[i].fin = 8
	assert_true(
		PresetValidatorScript.validate_preset(cheat_311).has_error_code(PresetValidatorScript.ERR_SALARY_CAP_EXCEEDED),
		"Fixture exceeds 310 pts"
	)

	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOCK_PRESET,
		{"preset": ServerProtocolScript.team_preset_to_dict(cheat_311)},
		"room_sec"
	))
	var rej_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l)
	var rej: Dictionary = _find_msg(rej_msgs, ServerProtocolScript.MSG_PRESET_REJECTED)
	assert_true(not rej.is_empty(), "311 pts preset rejected by server")
	assert_true(((rej["payload"] as Dictionary)["error_codes"] as Array).has(PresetValidatorScript.ERR_SALARY_CAP_EXCEEDED), "ERR_SALARY_CAP_EXCEEDED returned")
	assert_true(server.pop_virtual_messages(peer_r).is_empty(), "Rejected preset not leaked to opponent")

	# Exploit B: Initial formation in opponent half rejected
	var cheat_half: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	cheat_half.players[5].kickoff_position = Vector2i(14, 6)
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOCK_PRESET,
		{"preset": ServerProtocolScript.team_preset_to_dict(cheat_half)},
		"room_sec"
	))
	var rej_half: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_PRESET_REJECTED)
	assert_true(((rej_half["payload"] as Dictionary)["error_codes"] as Array).has(PresetValidatorScript.ERR_FORMATION_NOT_IN_OWN_HALF), "Own-half formation cheat rejected")

	# Exploit C: Defensive corner inside <= 2.5 exclusion zone rejected
	var cheat_corner: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	cheat_corner.players[1].corner_defense_position = Vector2i(2, 0) # dist 2.0 <= 2.5 from (0,0)
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOCK_PRESET,
		{"preset": ServerProtocolScript.team_preset_to_dict(cheat_corner)},
		"room_sec"
	))
	var rej_corner: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_PRESET_REJECTED)
	assert_true(((rej_corner["payload"] as Dictionary)["error_codes"] as Array).has(PresetValidatorScript.ERR_CORNER_DEFENSE_EXCLUSION_ZONE), "Corner exclusion <= 2.5 cheat rejected")

	# Valid LEFT preset lock -> RIGHT only sees readiness, zero roster/attributes leak
	var valid_l: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOCK_PRESET,
		{"preset": ServerProtocolScript.team_preset_to_dict(valid_l)},
		"room_sec"
	))
	var l_lock_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l)
	var r_ready_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_r)
	assert_true(_has_msg(l_lock_msgs, ServerProtocolScript.MSG_PRESET_LOCKED), "LEFT preset locked")
	var r_opp_ready: Dictionary = _find_msg(r_ready_msgs, ServerProtocolScript.MSG_OPPONENT_READY)
	assert_true(not r_opp_ready.is_empty(), "RIGHT receives opponent_ready in lobby")
	assert_true(not (r_opp_ready["payload"] as Dictionary).has("players"), "No roster/attributes leaked before kickoff")

	# Re-locking after lock is rejected
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOCK_PRESET,
		{"preset": ServerProtocolScript.team_preset_to_dict(valid_l)},
		"room_sec"
	))
	var relock_rej: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_PRESET_REJECTED)
	assert_true(((relock_rej["payload"] as Dictionary)["error_codes"] as Array).has(ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED), "Preset cannot be changed once locked")

	# Valid RIGHT preset lock -> Kickoff starts & reveals full rosters
	var valid_r: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOCK_PRESET,
		{"preset": ServerProtocolScript.team_preset_to_dict(valid_r)},
		"room_sec"
	))
	var l_start: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_MATCH_STARTED)
	var r_start: Dictionary = _find_msg(server.pop_virtual_messages(peer_r), ServerProtocolScript.MSG_MATCH_STARTED)
	assert_true(not l_start.is_empty() and not r_start.is_empty(), "Both clients receive match_started")
	var presets_revealed: Dictionary = (l_start["payload"] as Dictionary)["presets"] as Dictionary
	assert_true(presets_revealed.has("left") and presets_revealed.has("right"), "Both presets revealed at kickoff")
	assert_eq(room.room_state, MatchRoomScript.RoomState.PLANNING, "Room enters PLANNING")


# ------------------------------------------------------------------------------
# 2. Turn Secrecy, Crypto turn_seed Post-Lock & 20 Hz + Events Packet
# ------------------------------------------------------------------------------
func test_turn_secrecy_lock_crypto_seed_and_20hz_broadcast() -> void:
	var ctx: Dictionary = _setup_started_ws_match()
	var server: WsServerScript = ctx["server"] as WsServerScript
	var room: MatchRoomScript = ctx["room"] as MatchRoomScript
	var peer_l: int = int(ctx["peer_l"])
	var peer_r: int = int(ctx["peer_r"])

	# Verify turn 1 orders from LEFT are kept secret from RIGHT
	var p1_pos: Vector2 = room.match_state.get_player(1).position
	var l_ord: TurnOrdersScript = TurnOrdersScript.new()
	l_ord.team_id = SimConstantsScript.TeamSide.LEFT
	l_ord.turn_number = 1
	l_ord.set_phase1(1, _make_order([p1_pos + Vector2(1.0, 0.0)]))

	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(l_ord)},
		"room_main"
	))

	var l_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l)
	var r_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_r)
	assert_true(_has_msg(l_msgs, ServerProtocolScript.MSG_ORDERS_ACCEPTED), "LEFT orders accepted")
	assert_true(not _has_msg(l_msgs, ServerProtocolScript.MSG_TURN_RESOLVED), "Turn does not resolve before RIGHT confirms")

	var opp_ready: Dictionary = _find_msg(r_msgs, ServerProtocolScript.MSG_OPPONENT_READY)
	assert_true(not opp_ready.is_empty(), "RIGHT notified of opponent confirmation")
	var opp_payload: Dictionary = opp_ready["payload"] as Dictionary
	assert_true(not opp_payload.has("phase1_orders") and not opp_payload.has("orders"), "LEFT orders remain strictly secret")

	# Even requesting snapshot while RIGHT hasn't confirmed must not leak LEFT's pending orders
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_REQUEST_SNAPSHOT,
		{},
		"room_main"
	))
	var r_snap: Dictionary = _find_msg(server.pop_virtual_messages(peer_r), ServerProtocolScript.MSG_RECONNECT_SNAPSHOT)
	var snap_payload: Dictionary = r_snap["payload"] as Dictionary
	assert_true(bool(snap_payload["opponent_confirmed"]), "Snapshot exposes only boolean opponent_confirmed")
	assert_true(not snap_payload.has("opponent_orders"), "Snapshot never leaks opponent orders")

	# Now RIGHT confirms -> crypto turn_seed drawn post-lock & 20 Hz packet broadcast
	var p7_pos: Vector2 = room.match_state.get_player(7).position
	var r_ord: TurnOrdersScript = TurnOrdersScript.new()
	r_ord.team_id = SimConstantsScript.TeamSide.RIGHT
	r_ord.turn_number = 1
	r_ord.set_phase1(7, _make_order([p7_pos + Vector2(-1.0, 0.0)]))

	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(r_ord)},
		"room_main"
	))

	var l_res_msg: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_TURN_RESOLVED)
	var r_res_msg: Dictionary = _find_msg(server.pop_virtual_messages(peer_r), ServerProtocolScript.MSG_TURN_RESOLVED)
	assert_true(not l_res_msg.is_empty() and not r_res_msg.is_empty(), "Both clients receive turn_resolved")

	var res_payload: Dictionary = l_res_msg["payload"] as Dictionary
	var turn_seed: int = int(res_payload["turn_seed"])
	assert_true(turn_seed > 0, "Crypto turn_seed generated post-lock")
	assert_eq(int(res_payload["turn_number"]), 1, "Turn 1 resolved")

	var raw_bytes: PackedByteArray = Marshalls.base64_to_raw(str(res_payload["packet_b64"]))
	var decoded: TurnRecorderScript = PacketCodecScript.decode_turn_packet(raw_bytes)
	assert_true(decoded != null and decoded.samples.size() >= 2, "20 Hz binary packet decodes cleanly")
	assert_eq(decoded.turn_seed, turn_seed, "Packet turn_seed matches server post-lock seed")
	assert_eq(room.match_state.turn_number, 2, "Match advanced to turn 2")


# ------------------------------------------------------------------------------
# 3. Server-Side Cheat Rejection (MOV, Cooldowns N+cd, Voleio, Aim, Exclusion)
# ------------------------------------------------------------------------------
func test_server_side_cheat_rejection_mov_cooldowns_voleio_aim_and_exclusion() -> void:
	var ctx: Dictionary = _setup_started_ws_match()
	var server: WsServerScript = ctx["server"] as WsServerScript
	var room: MatchRoomScript = ctx["room"] as MatchRoomScript
	var peer_l: int = int(ctx["peer_l"])
	var peer_r: int = int(ctx["peer_r"])

	# Equip Voleio + Arrancada on player 2 (LEFT) and test cooldown/Voleio rules
	room.match_state.get_player(2).equipped_skills.append("voleio")
	room.match_state.get_player(2).skill_available_turn["voleio"] = 0
	room.match_state.get_player(2).equipped_skills.append("arrancada")
	room.match_state.get_player(2).skill_available_turn["arrancada"] = 4 # on cooldown until turn 4
	# Place ball at player 1 (LEFT) -> player 2 and 3 nearby
	for p in room.match_state.players:
		p.has_ball = false
	room.match_state.get_player(1).position = Vector2(16.0, 6.0)
	room.match_state.get_player(1).has_ball = true
	room.match_state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(16.0, 6.0))
	room.match_state.get_player(2).position = Vector2(18.0, 6.0) # has Voleio
	room.match_state.get_player(3).position = Vector2(18.0, 8.0) # NO Voleio

	# A. MOV Euclidean Cheat (budget = 4.0 for mov=10; try 7.0 total across P1+P2)
	var cheat_mov: TurnOrdersScript = TurnOrdersScript.new()
	cheat_mov.team_id = SimConstantsScript.TeamSide.LEFT
	cheat_mov.turn_number = 1
	cheat_mov.set_phase1(4, _make_order([Vector2(9.0, 0.0)])) # dist 4.0
	cheat_mov.set_phase2(4, _make_order([Vector2(12.0, 0.0)])) # +3.0 = 7.0 > 4.0
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(cheat_mov)},
		"room_main"
	))
	var rej_mov: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_REJECTED)
	assert_true(((rej_mov["payload"] as Dictionary)["error_codes"] as Array).has(CoreSimScript.ERR_MOV_BUDGET_EXCEEDED), "Euclidean MOV cheat rejected")

	# B. Skill on cooldown (N + cd) & unequipped skill rejected
	var cheat_cd: TurnOrdersScript = TurnOrdersScript.new()
	cheat_cd.team_id = SimConstantsScript.TeamSide.LEFT
	cheat_cd.turn_number = 1
	cheat_cd.set_phase1(2, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "arrancada"))
	cheat_cd.set_phase1(3, _make_order([], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "bombeta"))
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(cheat_cd)},
		"room_main"
	))
	var rej_cd: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_REJECTED)
	var cd_codes: Array = (rej_cd["payload"] as Dictionary)["error_codes"] as Array
	assert_true(cd_codes.has(ServerProtocolScript.ERR_SKILL_ON_COOLDOWN), "Skill on cooldown rejected")
	assert_true(cd_codes.has(ServerProtocolScript.ERR_SKILL_NOT_EQUIPPED), "Unequipped skill rejected")

	# C. Slide tackle cooldown (N + 2) rejected
	room.match_state.get_player(4).slide_tackle_available_turn = 3
	var cheat_slide_cd: TurnOrdersScript = TurnOrdersScript.new()
	cheat_slide_cd.team_id = SimConstantsScript.TeamSide.LEFT
	cheat_slide_cd.turn_number = 1
	cheat_slide_cd.set_phase1(4, _make_order([Vector2(10.0, 4.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(cheat_slide_cd)},
		"room_main"
	))
	var rej_slide: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_REJECTED)
	assert_true(((rej_slide["payload"] as Dictionary)["error_codes"] as Array).has(CoreSimScript.ERR_SLIDE_TACKLE_COOLDOWN), "Slide tackle N+2 cooldown rejected")

	# D. Voleio filter: player 3 (without Voleio) tries Phase 2 shot after Phase 1 pass -> rejected
	var cheat_voleio: TurnOrdersScript = TurnOrdersScript.new()
	cheat_voleio.team_id = SimConstantsScript.TeamSide.LEFT
	cheat_voleio.turn_number = 1
	cheat_voleio.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(18.0, 8.0), 3))
	cheat_voleio.set_phase2(3, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(cheat_voleio)},
		"room_main"
	))
	var rej_voleio: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_REJECTED)
	assert_true(((rej_voleio["payload"] as Dictionary)["error_codes"] as Array).has(CoreSimScript.ERR_VOLEIO_REQUIRED), "Phase 2 shot after direct pass without Voleio rejected")

	# E. Shot aim outside y in [3.5, 8.5] rejected
	var cheat_aim: TurnOrdersScript = TurnOrdersScript.new()
	cheat_aim.team_id = SimConstantsScript.TeamSide.LEFT
	cheat_aim.turn_number = 1
	cheat_aim.set_phase1(1, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 9.2)))
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(cheat_aim)},
		"room_main"
	))
	var rej_aim: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_REJECTED)
	assert_true(((rej_aim["payload"] as Dictionary)["error_codes"] as Array).has(CoreSimScript.ERR_SHOT_AIM_OUT_OF_GOAL), "Shot aim outside [3.5, 8.5] rejected")

	# F. Malformed NaN waypoint rejected
	var bad_dict: Dictionary = ServerProtocolScript.turn_orders_to_dict(cheat_aim)
	(((bad_dict["phase1_orders"] as Dictionary)["1"] as Dictionary)["action_target"] as Dictionary)["y"] = NAN
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": bad_dict},
		"room_main"
	))
	var rej_nan: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_REJECTED)
	assert_true(((rej_nan["payload"] as Dictionary)["error_codes"] as Array).has(ServerProtocolScript.ERR_MALFORMED_ORDERS), "NaN coordinate rejected")

	# G. Wrong team player_id rejected
	var cheat_wrong_team: TurnOrdersScript = TurnOrdersScript.new()
	cheat_wrong_team.team_id = SimConstantsScript.TeamSide.LEFT
	cheat_wrong_team.turn_number = 1
	cheat_wrong_team.set_phase1(7, _make_order([Vector2(18.0, 3.0)]))
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(cheat_wrong_team)},
		"room_main"
	))
	var rej_team: Dictionary = _find_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_REJECTED)
	assert_true(((rej_team["payload"] as Dictionary)["error_codes"] as Array).has(CoreSimScript.ERR_WRONG_TEAM), "Controlling opponent player rejected")

	# H. Set-piece <= 2.5 exclusion zone violation rejected (Throw-in for LEFT at (11, 0))
	MatchRulesScript.setup_throw_in(room.match_state, SimConstantsScript.TeamSide.LEFT, Vector2(11.0, 0.0))
	room.match_state.get_player(7).position = Vector2(14.0, 0.0) # dist 3.0 -> tries moving to (12, 0) dist 1.0 <= 2.5
	var cheat_excl: TurnOrdersScript = TurnOrdersScript.new()
	cheat_excl.team_id = SimConstantsScript.TeamSide.RIGHT
	cheat_excl.turn_number = 1
	cheat_excl.set_phase1(7, _make_order([Vector2(12.0, 0.0)]))
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(cheat_excl)},
		"room_main"
	))
	var rej_excl: Dictionary = _find_msg(server.pop_virtual_messages(peer_r), ServerProtocolScript.MSG_ORDERS_REJECTED)
	assert_true(((rej_excl["payload"] as Dictionary)["error_codes"] as Array).has(CoreSimScript.ERR_EXCLUSION_ZONE_VIOLATION), "Set-piece <= 2.5 exclusion violation rejected")

	# I. Valid Voleio pass + shot in Phase 2 succeeds when player 2 has ready Voleio
	room.match_state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p in room.match_state.players:
		p.has_ball = false
	room.match_state.get_player(1).position = Vector2(16.0, 6.0)
	room.match_state.get_player(1).has_ball = true
	room.match_state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(16.0, 6.0))
	room.match_state.get_player(2).position = Vector2(18.0, 6.0)

	var valid_voleio: TurnOrdersScript = TurnOrdersScript.new()
	valid_voleio.team_id = SimConstantsScript.TeamSide.LEFT
	valid_voleio.turn_number = 1
	valid_voleio.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(18.0, 6.0), 2))
	valid_voleio.set_phase2(2, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0), -1, "voleio"))
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(valid_voleio)},
		"room_main"
	))
	assert_true(_has_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_ORDERS_ACCEPTED), "Valid Phase 2 Voleio shot accepted")


# ------------------------------------------------------------------------------
# 4. Clocks (25s + 60s Bank), Set-Piece Timeout Auto-Kick & AFK (2 warn / 3 W.O.)
# ------------------------------------------------------------------------------
func test_clocks_25s_plus_60s_bank_set_piece_timeout_and_afk_wo() -> void:
	var ctx: Dictionary = _setup_started_ws_match()
	var server: WsServerScript = ctx["server"] as WsServerScript
	var room: MatchRoomScript = ctx["room"] as MatchRoomScript
	var peer_l: int = int(ctx["peer_l"])
	var peer_r: int = int(ctx["peer_r"])

	# Turn 1: LEFT waits 60s (uses all 50s turn + 10s from 120s bank -> 110s bank remaining)
	# RIGHT confirms after 10s (keeps full 120s bank)
	server.poll(10.0)
	var r_ord1: TurnOrdersScript = TurnOrdersScript.new()
	r_ord1.team_id = SimConstantsScript.TeamSide.RIGHT
	r_ord1.turn_number = 1
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(r_ord1)},
		"room_main"
	))
	assert_approx(room.get_slot(SimConstantsScript.TeamSide.RIGHT).bank_remaining, 120.0, "RIGHT bank untouched at 10s")

	server.poll(50.0) # total 60s elapsed for LEFT
	assert_approx(room.get_slot(SimConstantsScript.TeamSide.LEFT).turn_remaining, 0.0, "LEFT 50s turn clock exhausted")
	assert_approx(room.get_slot(SimConstantsScript.TeamSide.LEFT).bank_remaining, 110.0, "LEFT 120s bank reduced to 110s")

	var l_ord1: TurnOrdersScript = TurnOrdersScript.new()
	l_ord1.team_id = SimConstantsScript.TeamSide.LEFT
	l_ord1.turn_number = 1
	server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(l_ord1)},
		"room_main"
	))
	assert_true(_has_msg(server.pop_virtual_messages(peer_l), ServerProtocolScript.MSG_TURN_RESOLVED), "Turn 1 resolved")
	server.pop_virtual_messages(peer_r)

	# Turn 2: Set up a Throw-in for LEFT and let LEFT time out completely (50s + 110s = 160s) -> minimal auto-kick!
	MatchRulesScript.setup_throw_in(room.match_state, SimConstantsScript.TeamSide.LEFT, Vector2(11.0, 0.0))
	var throw_taker_id: int = room.match_state.ball.owner_id
	assert_true(throw_taker_id >= 0, "Throw-in taker owns ball")

	var r_ord2: TurnOrdersScript = TurnOrdersScript.new()
	r_ord2.team_id = SimConstantsScript.TeamSide.RIGHT
	r_ord2.turn_number = 2
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(r_ord2)},
		"room_main"
	))
	server.pop_virtual_messages(peer_l)
	server.pop_virtual_messages(peer_r)

	server.poll(160.5) # LEFT times out (timeout #1)
	var l_t2_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l)
	var t2_res: Dictionary = _find_msg(l_t2_msgs, ServerProtocolScript.MSG_TURN_RESOLVED)
	assert_true(not t2_res.is_empty(), "Turn 2 auto-resolved on set-piece timeout")
	var pkt2: TurnRecorderScript = PacketCodecScript.decode_turn_packet(
		Marshalls.base64_to_raw(str((t2_res["payload"] as Dictionary)["packet_b64"]))
	)
	var saw_pass_launch: bool = false
	for ev: TurnRecorderScript.RecordedEvent in pkt2.events:
		if ev.event_type == "ball_launched":
			saw_pass_launch = true
			break
	assert_true(saw_pass_launch, "Set-piece timeout executed minimal automatic pass")
	assert_eq(room.get_slot(SimConstantsScript.TeamSide.LEFT).consecutive_timeouts, 1, "Timeout count = 1")
	assert_true(not _has_msg(l_t2_msgs, ServerProtocolScript.MSG_AFK_WARNING), "No AFK warning yet on 1st timeout")
	server.pop_virtual_messages(peer_r)

	# Turn 3: Timeout #2 -> AFK Warning emitted
	var r_ord3: TurnOrdersScript = TurnOrdersScript.new()
	r_ord3.team_id = SimConstantsScript.TeamSide.RIGHT
	r_ord3.turn_number = 3
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(r_ord3)},
		"room_main"
	))
	server.poll(50.5) # LEFT bank is 0 -> 50s expires immediately
	var l_t3_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l)
	var r_t3_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_r)
	var afk_warn: Dictionary = _find_msg(l_t3_msgs, ServerProtocolScript.MSG_AFK_WARNING)
	assert_true(not afk_warn.is_empty(), "2nd consecutive timeout triggers AFK warning")
	assert_eq(int((afk_warn["payload"] as Dictionary)["consecutive_timeouts"]), 2, "AFK warning reports 2 timeouts")
	assert_true(_has_msg(r_t3_msgs, ServerProtocolScript.MSG_AFK_WARNING), "Opponent notified of AFK warning")

	# Turn 4: Timeout #3 -> W.O. declared!
	var r_ord4: TurnOrdersScript = TurnOrdersScript.new()
	r_ord4.team_id = SimConstantsScript.TeamSide.RIGHT
	r_ord4.turn_number = 4
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(r_ord4)},
		"room_main"
	))
	server.poll(50.5)
	var l_t4_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l)
	var wo_msg: Dictionary = _find_msg(l_t4_msgs, ServerProtocolScript.MSG_MATCH_FINISHED)
	assert_true(not wo_msg.is_empty(), "3rd consecutive timeout declares W.O.")
	assert_eq(int((wo_msg["payload"] as Dictionary)["winner_team"]), SimConstantsScript.TeamSide.RIGHT, "RIGHT wins by W.O.")
	assert_eq(str((wo_msg["payload"] as Dictionary)["reason"]), "afk_wo", "Reason is afk_wo")
	assert_eq(room.room_state, MatchRoomScript.RoomState.FINISHED, "Room marked FINISHED after W.O.")


# ------------------------------------------------------------------------------
# 5. 45s Tech Pause, 60s Reconnect Token & Replay History Snapshot
# ------------------------------------------------------------------------------
func test_tech_pause_45s_session_token_reconnect_and_replay_history_snapshot() -> void:
	var ctx: Dictionary = _setup_started_ws_match()
	var server: WsServerScript = ctx["server"] as WsServerScript
	var room: MatchRoomScript = ctx["room"] as MatchRoomScript
	var peer_l: int = int(ctx["peer_l"])
	var peer_r: int = int(ctx["peer_r"])
	var token_l: String = str(ctx["token_l"])

	# Play 2 turns so turn_history has 2 full 20 Hz + event replay packets
	for t: int in range(1, 3):
		var p1_cur: Vector2 = room.match_state.get_player(1).position
		var p7_cur: Vector2 = room.match_state.get_player(7).position
		var lo: TurnOrdersScript = TurnOrdersScript.new()
		lo.team_id = SimConstantsScript.TeamSide.LEFT
		lo.turn_number = t
		lo.set_phase1(1, _make_order([Vector2(clampf(p1_cur.x + 1.0, 0.0, 22.0), p1_cur.y)]))
		var ro: TurnOrdersScript = TurnOrdersScript.new()
		ro.team_id = SimConstantsScript.TeamSide.RIGHT
		ro.turn_number = t
		ro.set_phase1(7, _make_order([Vector2(clampf(p7_cur.x - 1.0, 0.0, 22.0), p7_cur.y)]))
		server.send_virtual_message(peer_l, ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SUBMIT_ORDERS,
			{"orders": ServerProtocolScript.turn_orders_to_dict(lo)},
			"room_main"
		))
		server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SUBMIT_ORDERS,
			{"orders": ServerProtocolScript.turn_orders_to_dict(ro)},
			"room_main"
		))
		server.pop_virtual_messages(peer_l)
		server.pop_virtual_messages(peer_r)

	assert_eq(room.turn_history.size(), 2, "2 turns stored in replay history")

	# Turn 3: RIGHT submits secret orders, then LEFT disconnects
	var p7_t3: Vector2 = room.match_state.get_player(7).position
	var ro3: TurnOrdersScript = TurnOrdersScript.new()
	ro3.team_id = SimConstantsScript.TeamSide.RIGHT
	ro3.turn_number = 3
	ro3.set_phase1(7, _make_order([Vector2(clampf(p7_t3.x - 1.0, 0.0, 22.0), p7_t3.y)]))
	server.send_virtual_message(peer_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(ro3)},
		"room_main"
	))
	server.pop_virtual_messages(peer_r)

	server.disconnect_virtual_peer(peer_l)
	var r_disc_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_r)
	var pause_started: Dictionary = _find_msg(r_disc_msgs, ServerProtocolScript.MSG_TECH_PAUSE_STARTED)
	assert_true(not pause_started.is_empty(), "Disconnect triggers automatic 45s tech pause")
	assert_approx(float((pause_started["payload"] as Dictionary)["duration_seconds"]), 45.0, "Tech pause is 45s")
	assert_eq(room.room_state, MatchRoomScript.RoomState.PAUSED_TECH, "Room enters PAUSED_TECH")

	# Poll 30s -> turn clocks MUST remain frozen at 50s during tech pause!
	server.poll(30.0)
	assert_approx(room.get_slot(SimConstantsScript.TeamSide.LEFT).turn_remaining, 50.0, "Turn clock frozen during 45s tech pause")
	assert_approx(room.get_tech_pause_remaining(), 15.0, "Tech pause remaining = 15s after 30s")

	# Attempt hijack reconnect with wrong token -> rejected!
	var hijack_peer: int = server.register_virtual_peer()
	server.send_virtual_message(hijack_peer, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_RECONNECT,
		{"team_id": SimConstantsScript.TeamSide.LEFT, "session_token": "bad_token_hijack"},
		"room_main"
	))
	var hijack_err: Dictionary = _find_msg(server.pop_virtual_messages(hijack_peer), ServerProtocolScript.MSG_ERROR)
	assert_eq(str((hijack_err["payload"] as Dictionary)["error_code"]), ServerProtocolScript.ERR_INVALID_SESSION_TOKEN, "Hijack attempt rejected with ERR_INVALID_SESSION_TOKEN")

	# Reconnect with valid session token -> pause ends, snapshot with 20 Hz history delivered
	var peer_l2: int = server.register_virtual_peer()
	server.send_virtual_message(peer_l2, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_RECONNECT,
		{"team_id": SimConstantsScript.TeamSide.LEFT, "session_token": token_l},
		"room_main"
	))
	var l2_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_l2)
	var r_rec_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_r)

	assert_true(_has_msg(l2_msgs, ServerProtocolScript.MSG_TECH_PAUSE_ENDED), "Tech pause ends upon reconnect")
	assert_true(_has_msg(r_rec_msgs, ServerProtocolScript.MSG_PLAYER_RECONNECTED), "Opponent notified of reconnection")
	assert_eq(room.room_state, MatchRoomScript.RoomState.PLANNING, "Room returns to PLANNING")

	var snap_msg: Dictionary = _find_msg(l2_msgs, ServerProtocolScript.MSG_RECONNECT_SNAPSHOT)
	assert_true(not snap_msg.is_empty(), "Reconnect snapshot delivered")
	var snap_p: Dictionary = snap_msg["payload"] as Dictionary
	var hist: Array = snap_p["turn_history"] as Array
	assert_eq(hist.size(), 2, "Snapshot contains full 2-turn 20 Hz + event history for replays")
	var decoded_hist_1: TurnRecorderScript = PacketCodecScript.decode_turn_packet(
		Marshalls.base64_to_raw(str((hist[0] as Dictionary)["packet_b64"]))
	)
	assert_true(decoded_hist_1 != null and decoded_hist_1.turn_number == 1, "Historical replay packet 1 intact")
	assert_true(bool(snap_p["opponent_confirmed"]), "Snapshot reflects RIGHT ready status")
	assert_true(not snap_p.has("opponent_orders"), "Snapshot does NOT leak RIGHT pending orders")

	# Second disconnect by LEFT in the same match -> NO second tech pause (only 1 per player per match)
	server.disconnect_virtual_peer(peer_l2)
	var r_disc2_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_r)
	var disc2: Dictionary = _find_msg(r_disc2_msgs, ServerProtocolScript.MSG_PLAYER_DISCONNECTED)
	assert_true(not bool((disc2["payload"] as Dictionary)["tech_pause_triggered"]), "Only 1 tech pause per player per match")
	assert_eq(room.room_state, MatchRoomScript.RoomState.PLANNING, "Room stays in PLANNING on 2nd disconnect")

	# Exceed 60s reconnect window -> token reconnect expired
	server.poll(61.0)
	var peer_l3: int = server.register_virtual_peer()
	server.send_virtual_message(peer_l3, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_RECONNECT,
		{"team_id": SimConstantsScript.TeamSide.LEFT, "session_token": token_l},
		"room_main"
	))
	var exp_err: Dictionary = _find_msg(server.pop_virtual_messages(peer_l3), ServerProtocolScript.MSG_ERROR)
	assert_eq(str((exp_err["payload"] as Dictionary)["error_code"]), ServerProtocolScript.ERR_RECONNECT_WINDOW_EXPIRED, "Reconnect rejected after 60s window expires")


# ------------------------------------------------------------------------------
# 6. Multi-Room Isolation in WsServer & Strictly No ENet
# ------------------------------------------------------------------------------
func test_ws_server_multi_room_isolation_and_no_enet() -> void:
	var server: WsServerScript = WsServerScript.new()
	var left_a: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right_a: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var left_b: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right_b: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)

	var res_a: Dictionary = server.create_room_with_locked_presets("room_a", left_a, right_a)
	var res_b: Dictionary = server.create_room_with_locked_presets("room_b", left_b, right_b)
	assert_true(bool(res_a["ok"]) and bool(res_b["ok"]), "Pre-matchmaking locked rooms created")
	assert_eq(server.get_room_count(), 2, "2 isolated rooms managed")

	var pa_l: int = server.register_virtual_peer()
	var pa_r: int = server.register_virtual_peer()
	var pb_l: int = server.register_virtual_peer()
	var pb_r: int = server.register_virtual_peer()

	for pair: Array in [
		[pa_l, "room_a", SimConstantsScript.TeamSide.LEFT, "a_l"],
		[pa_r, "room_a", SimConstantsScript.TeamSide.RIGHT, "a_r"],
		[pb_l, "room_b", SimConstantsScript.TeamSide.LEFT, "b_l"],
		[pb_r, "room_b", SimConstantsScript.TeamSide.RIGHT, "b_r"],
	]:
		server.send_virtual_message(int(pair[0]), ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_JOIN_ROOM,
			{"team_id": int(pair[2]), "player_uid": str(pair[3])},
			str(pair[1])
		))

	server.pop_virtual_messages(pa_l)
	server.pop_virtual_messages(pa_r)
	server.pop_virtual_messages(pb_l)
	server.pop_virtual_messages(pb_r)

	var room_a: MatchRoomScript = server.get_room("room_a")
	var room_b: MatchRoomScript = server.get_room("room_b")
	assert_true(room_a.is_match_started() and room_b.is_match_started(), "Both rooms started independently")

	# Advance room_a to turn 2 while room_b stays at turn 1
	var oa_l: TurnOrdersScript = TurnOrdersScript.new()
	oa_l.team_id = SimConstantsScript.TeamSide.LEFT
	oa_l.turn_number = 1
	var oa_r: TurnOrdersScript = TurnOrdersScript.new()
	oa_r.team_id = SimConstantsScript.TeamSide.RIGHT
	oa_r.turn_number = 1
	server.send_virtual_message(pa_l, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(oa_l)},
		"room_a"
	))
	server.send_virtual_message(pa_r, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(oa_r)},
		"room_a"
	))
	assert_true(_has_msg(server.pop_virtual_messages(pa_l), ServerProtocolScript.MSG_TURN_RESOLVED), "Room A resolved turn 1")
	assert_true(server.pop_virtual_messages(pb_l).is_empty(), "Room B unaffected by Room A traffic")
	assert_eq(room_a.match_state.turn_number, 2, "Room A at turn 2")
	assert_eq(room_b.match_state.turn_number, 1, "Room B still at turn 1")

	# Ensure zero ENet API references in server/ scripts
	var dir: DirAccess = DirAccess.open("res://server")
	assert_true(dir != null, "server/ directory exists")
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if fname.ends_with(".gd"):
			var src: String = FileAccess.get_file_as_string("res://server/%s" % fname)
			assert_true(
				src.findn("ENetMultiplayerPeer") == -1
				and src.findn("ENetConnection") == -1
				and src.findn("ENetPacketPeer") == -1,
				"No ENet API usage in server/%s" % fname
			)
		fname = dir.get_next()
	dir.list_dir_end()


# ------------------------------------------------------------------------------
# 7. LocalMatchHost (Offline Sandbox + Bots using Same Message Interface)
# ------------------------------------------------------------------------------
func test_local_match_host_sandbox_and_bot_modes() -> void:
	var host: LocalMatchHostScript = LocalMatchHostScript.new()
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)

	var setup_res: Dictionary = host.setup_sandbox(left, right, false) # static dummy opponent
	assert_true(bool(setup_res["ok"]), "Sandbox setup succeeded")
	host.pop_messages(SimConstantsScript.TeamSide.LEFT)

	# No clock expiration in sandbox even after 120s
	host.poll(120.0)
	assert_eq(host.get_room().room_state, MatchRoomScript.RoomState.PLANNING, "Sandbox has no turn timer expiration")

	# Reposition ball & player freely, save checkpoint, run turn, then reset checkpoint
	host.send_client_message(SimConstantsScript.TeamSide.LEFT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS,
		{
			"players": [{"player_id": 1, "pos": {"x": 15.0, "y": 6.0}}],
			"ball_owner_id": 1,
		}
	))
	assert_approx(host.get_match_state().get_player(1).position.x, 15.0, "Sandbox moved player 1 to x=15")

	host.send_client_message(SimConstantsScript.TeamSide.LEFT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SANDBOX_SAVE_CHECKPOINT
	))
	host.pop_messages(SimConstantsScript.TeamSide.LEFT)

	var sb_ord: TurnOrdersScript = TurnOrdersScript.new()
	sb_ord.team_id = SimConstantsScript.TeamSide.LEFT
	sb_ord.turn_number = host.get_match_state().turn_number
	sb_ord.set_phase1(1, _make_order([Vector2(18.0, 6.0)]))
	host.send_client_message(SimConstantsScript.TeamSide.LEFT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(sb_ord)}
	))
	var sb_msgs: Array[Dictionary] = host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	assert_true(_has_msg(sb_msgs, ServerProtocolScript.MSG_TURN_RESOLVED), "Sandbox auto-resolves with static dummy opponent")
	assert_approx(host.get_match_state().get_player(1).position.x, 18.0, "Player 1 dribbled to x=18")

	# Reset checkpoint -> instant restore to x=15
	host.send_client_message(SimConstantsScript.TeamSide.LEFT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SANDBOX_RESET_CHECKPOINT
	))
	assert_approx(host.get_match_state().get_player(1).position.x, 15.0, "Sandbox reset restored player 1 to x=15")

	# Setup corner set-piece in Sandbox
	host.send_client_message(SimConstantsScript.TeamSide.LEFT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SANDBOX_SETUP_SET_PIECE,
		{"set_piece_type": SimConstantsScript.SetPieceType.CORNER, "team_id": SimConstantsScript.TeamSide.LEFT}
	))
	assert_eq(host.get_match_state().current_set_piece, SimConstantsScript.SetPieceType.CORNER, "Sandbox set up Corner")

	# Bot Match mode: uses same submit_orders interface, but blocks sandbox commands
	var bot_host: LocalMatchHostScript = LocalMatchHostScript.new()
	assert_true(bool(bot_host.setup_bot_match(left, right)["ok"]), "Bot match setup succeeded")
	bot_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	bot_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)

	var blocked_sb: Dictionary = bot_host.send_client_message(SimConstantsScript.TeamSide.LEFT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SANDBOX_RESET_CHECKPOINT
	))
	assert_eq(str(blocked_sb.get("error_code", "")), ServerProtocolScript.ERR_SANDBOX_NOT_ALLOWED, "Sandbox commands blocked in BOT_MATCH")

	var p_ord: TurnOrdersScript = TurnOrdersScript.new()
	p_ord.team_id = SimConstantsScript.TeamSide.LEFT
	p_ord.turn_number = 1
	var b_ord: TurnOrdersScript = TurnOrdersScript.new()
	b_ord.team_id = SimConstantsScript.TeamSide.RIGHT
	b_ord.turn_number = 1
	bot_host.send_client_message(SimConstantsScript.TeamSide.LEFT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(p_ord)}
	))
	bot_host.send_client_message(SimConstantsScript.TeamSide.RIGHT, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(b_ord)}
	))
	assert_true(_has_msg(bot_host.pop_messages(SimConstantsScript.TeamSide.LEFT), ServerProtocolScript.MSG_TURN_RESOLVED), "Bot match resolves via shared ServerProtocol")
