extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const WsServerScript: GDScript = preload("res://server/ws_server.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const NetClientScript: GDScript = preload("res://client/net_client.gd")
const WebPlatformBridgeScript: GDScript = preload("res://client/web_platform_bridge.gd")
const GreyboxMatchScript: GDScript = preload("res://client/greybox_match.gd")


func _make_valid_left_preset(club_name: String) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Preset " + club_name
	team.club_name = club_name
	team.team_side = SimConstantsScript.TeamSide.LEFT
	team.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT
	var ko: Array[Vector2i] = [Vector2i(0, 6), Vector2i(3, 3), Vector2i(3, 9), Vector2i(6, 6), Vector2i(9, 4), Vector2i(9, 8)]
	var ca: Array[Vector2i] = [Vector2i(1, 6), Vector2i(22, 0), Vector2i(20, 4), Vector2i(20, 6), Vector2i(20, 8), Vector2i(18, 6)]
	var cd: Array[Vector2i] = [Vector2i(0, 6), Vector2i(2, 2), Vector2i(3, 0), Vector2i(3, 4), Vector2i(4, 6), Vector2i(6, 5)]
	for i: int in range(6):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = "%s_%d" % [club_name.substr(0, 3), i]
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


func _pump(server: WsServerScript, clients: Array[NetClientScript], steps: int = 80, dt: float = 0.01) -> void:
	for _i: int in range(steps):
		server.poll(dt)
		for c: NetClientScript in clients:
			if c != null:
				c.poll(dt)
		OS.delay_msec(2)


func _find_msg(inbox: Array[Dictionary], msg_type: String) -> Dictionary:
	for m: Dictionary in inbox:
		if str(m.get("type", "")) == msg_type:
			return m
	return {}


func _has_msg(inbox: Array[Dictionary], msg_type: String) -> bool:
	return not _find_msg(inbox, msg_type).is_empty()


func _clear_inbox(inbox: Array[Dictionary]) -> void:
	inbox.clear()


func test_match_state_dict_roundtrip() -> void:
	var lp: TeamPresetScript = _make_valid_left_preset("Azul")
	var rp: TeamPresetScript = _make_valid_left_preset("Rubro")
	var state: MatchStateScript = MatchStateScript.create_from_presets(lp, rp, 12, SimConstantsScript.TeamSide.RIGHT)
	state.turn_number = 4
	state.half = 2
	state.score_left = 2
	state.score_right = 1
	state.current_set_piece = SimConstantsScript.SetPieceType.CORNER
	state.set_piece_team = SimConstantsScript.TeamSide.LEFT
	state.set_piece_spot = Vector2(22.0, 0.0)
	state.offside_line_left_x = 18.0
	state.offside_line_right_x = 5.0
	state.ball.position = Vector2(14.5, 7.25)
	state.ball.owner_id = 3
	state.ball.is_loose = false
	state.players[3].has_ball = true
	state.players[3].equipped_skills = ["voleio"]
	state.players[3].skill_available_turn["voleio"] = 7
	state.players[3].slide_tackle_available_turn = 6
	state.players[4].is_offside_flagged = true

	var raw_dict: Dictionary = ServerProtocolScript.match_state_to_dict(state)
	var rebuilt: MatchStateScript = ServerProtocolScript.match_state_from_dict(raw_dict, lp, rp)
	assert_true(rebuilt != null, "match_state_from_dict returns valid MatchState")
	assert_eq(rebuilt.turn_number, 4, "turn_number preserved")
	assert_eq(rebuilt.half, 2, "half preserved")
	assert_eq(rebuilt.turns_per_half, 12, "turns_per_half preserved")
	assert_eq(rebuilt.score_left, 2, "score_left preserved")
	assert_eq(rebuilt.score_right, 1, "score_right preserved")
	assert_eq(rebuilt.current_set_piece, SimConstantsScript.SetPieceType.CORNER, "set piece preserved")
	assert_approx(rebuilt.set_piece_spot.x, 22.0, "set_piece_spot.x preserved")
	assert_approx(rebuilt.offside_line_left_x, 18.0, "offside_line_left_x preserved")
	assert_approx(rebuilt.ball.position.x, 14.5, "ball x preserved")
	assert_approx(rebuilt.ball.position.y, 7.25, "ball y preserved")
	assert_eq(rebuilt.ball.owner_id, 3, "ball owner preserved")
	assert_eq(rebuilt.players.size(), 12, "12 players reconstructed")
	assert_true(rebuilt.players[3].has_ball, "player has_ball preserved")
	assert_eq(int(rebuilt.players[3].skill_available_turn.get("voleio", 0)), 7, "skill cooldown preserved")
	assert_eq(rebuilt.players[3].slide_tackle_available_turn, 6, "slide tackle cooldown preserved")
	assert_true(rebuilt.players[4].is_offside_flagged, "offside flag preserved")
	assert_true(rebuilt.preset_left == lp and rebuilt.preset_right == rp, "presets attached")


func test_player_profile_invite_codec_and_reconnect_session() -> void:
	var prof_path: String = "user://test_tts_profile.json"
	var sess_path: String = "user://test_tts_session.json"
	var prof: PlayerProfileLocalScript = PlayerProfileLocalScript.new(prof_path, sess_path)
	prof.set_nickname("TáticoPro", true)
	var saved_uid: String = prof.player_uid
	assert_true(not saved_uid.is_empty(), "UUID generated")

	var prof2: PlayerProfileLocalScript = PlayerProfileLocalScript.new(prof_path, sess_path)
	prof2.load_profile()
	assert_eq(prof2.player_uid, saved_uid, "UUID persisted")
	assert_eq(prof2.nickname, "TáticoPro", "Nickname persisted")

	# Unified invite TTS1:... roundtrip
	var inv: String = PlayerProfileLocalScript.encode_invite("wss://demo-abc.trycloudflare.com", "ab3k9x")
	assert_true(inv.begins_with("TTS1:"), "Unified invite prefix")
	var dec: Dictionary = PlayerProfileLocalScript.decode_invite(inv)
	assert_true(bool(dec.get("ok", false)), "TTS1 invite decodes ok")
	assert_eq(str(dec.get("ws_url", "")), "wss://demo-abc.trycloudflare.com", "Decoded wss url")
	assert_eq(str(dec.get("room_code", "")), "AB3K9X", "Decoded uppercase code")

	# URL#CODE format
	var dec2: Dictionary = PlayerProfileLocalScript.decode_invite("ws://192.168.0.10:7777#qwer23")
	assert_true(bool(dec2.get("ok", false)), "URL#CODE decodes ok")
	assert_eq(str(dec2.get("ws_url", "")), "ws://192.168.0.10:7777", "URL#CODE url")
	assert_eq(str(dec2.get("room_code", "")), "QWER23", "URL#CODE code")

	# Active reconnect session TTL (valid vs expired)
	prof2.save_active_session("wss://demo.trycloudflare.com", "priv_1", "AB3K9X", 1, "tok_xyz", 1000.0)
	var loaded_ok: Dictionary = prof2.load_active_session(1030.0)
	assert_true(not loaded_ok.is_empty(), "Session valid within 60s")
	assert_eq(str(loaded_ok.get("session_token", "")), "tok_xyz", "Token intact")
	assert_approx(float(loaded_ok.get("seconds_remaining", 0.0)), 30.0, "30s remaining")

	var loaded_exp: Dictionary = prof2.load_active_session(1065.0)
	assert_true(loaded_exp.is_empty(), "Session expired after 60s")

	# Cleanup temp files
	if FileAccess.file_exists(prof_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(prof_path))
	if FileAccess.file_exists(sess_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(sess_path))


func test_ws_private_room_e2e_real_loopback_websocket() -> void:
	var server: WsServerScript = WsServerScript.new()
	var port: int = 18777
	var listen_err: Error = server.start(port, "127.0.0.1", null)
	assert_eq(listen_err, OK, "WsServer listens on loopback 127.0.0.1:%d" % port)
	var ws_url: String = "ws://127.0.0.1:%d" % port

	var host_client: NetClientScript = NetClientScript.new()
	var guest_client: NetClientScript = NetClientScript.new()
	var host_inbox: Array[Dictionary] = []
	var guest_inbox: Array[Dictionary] = []
	host_client.message_received.connect(func(m: Dictionary) -> void: host_inbox.append(m))
	guest_client.message_received.connect(func(m: Dictionary) -> void: guest_inbox.append(m))

	assert_true(bool(host_client.connect_to_server(ws_url).get("ok", false)), "Host WebSocket connect started")
	assert_true(bool(guest_client.connect_to_server(ws_url).get("ok", false)), "Guest WebSocket connect started")
	_pump(server, [host_client, guest_client], 60, 0.01)
	assert_true(host_client.is_socket_open(), "Host WebSocket connected")
	assert_true(guest_client.is_socket_open(), "Guest WebSocket connected")

	# 1. Host creates private room (Sem Relógio, 5 turns/half)
	host_client.send_message(ServerProtocolScript.MSG_CREATE_PRIVATE_ROOM, {
		"player_uid": "uid_host",
		"display_name": "HostPlayer",
		"rules": {"turns_per_half": 5, "clocks_enabled": false, "tiebreaker_mode": "ranked"},
	})
	_pump(server, [host_client, guest_client], 40, 0.01)
	var created_msg: Dictionary = _find_msg(host_inbox, ServerProtocolScript.MSG_PRIVATE_ROOM_CREATED)
	assert_true(not created_msg.is_empty(), "Host received PRIVATE_ROOM_CREATED")
	var created_p: Dictionary = created_msg["payload"] as Dictionary
	var room_code: String = str(created_p.get("code", ""))
	var room_id: String = str(created_p.get("room_id", ""))
	assert_eq(room_code.length(), 6, "Private room code is 6 chars")

	# 2. Guest joins by room code
	_clear_inbox(host_inbox)
	_clear_inbox(guest_inbox)
	guest_client.send_message(ServerProtocolScript.MSG_JOIN_PRIVATE_ROOM, {
		"code": room_code.to_lower(),
		"player_uid": "uid_guest",
		"display_name": "GuestPlayer",
	})
	_pump(server, [host_client, guest_client], 40, 0.01)
	var joined_msg: Dictionary = _find_msg(guest_inbox, ServerProtocolScript.MSG_PRIVATE_ROOM_JOINED)
	assert_true(not joined_msg.is_empty(), "Guest received PRIVATE_ROOM_JOINED")
	var guest_token: String = str((joined_msg["payload"] as Dictionary).get("session_token", ""))
	assert_true(not guest_token.is_empty(), "Guest received session_token")
	guest_client.set_reconnect_session(room_id, SimConstantsScript.TeamSide.RIGHT, guest_token)

	# 3. Guest cannot update rules (ERR_NOT_HOST), Host CAN update rules
	_clear_inbox(guest_inbox)
	guest_client.send_message(ServerProtocolScript.MSG_UPDATE_PRIVATE_RULES, {"rules": {"turns_per_half": 20}}, room_id)
	_pump(server, [host_client, guest_client], 25, 0.01)
	var err_not_host: Dictionary = _find_msg(guest_inbox, ServerProtocolScript.MSG_ERROR)
	assert_eq(str((err_not_host.get("payload", {}) as Dictionary).get("error_code", "")), ServerProtocolScript.ERR_NOT_HOST, "Guest blocked from updating rules")

	_clear_inbox(host_inbox)
	_clear_inbox(guest_inbox)
	host_client.send_message(ServerProtocolScript.MSG_UPDATE_PRIVATE_RULES, {"rules": {"turns_per_half": 6, "clocks_enabled": true, "turn_time_seconds": 25.0}}, room_id)
	_pump(server, [host_client, guest_client], 25, 0.01)
	var st_upd: Dictionary = _find_msg(guest_inbox, ServerProtocolScript.MSG_PRIVATE_ROOM_STATE)
	assert_eq(int(((st_upd.get("payload", {}) as Dictionary).get("config", {}) as Dictionary).get("turns_per_half", 0)), 6, "Host updated rules to 6 turns/half")

	# 4. Blind preset lock (both submit LEFT-authored presets; server auto-mirrors guest to RIGHT)
	var p_host: TeamPresetScript = _make_valid_left_preset("AzulFC")
	var p_guest: TeamPresetScript = _make_valid_left_preset("RubroFC")
	_clear_inbox(host_inbox)
	_clear_inbox(guest_inbox)
	host_client.send_message(ServerProtocolScript.MSG_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(p_host)}, room_id)
	_pump(server, [host_client, guest_client], 30, 0.01)
	var g_state_pre: Dictionary = _find_msg(guest_inbox, ServerProtocolScript.MSG_PRIVATE_ROOM_STATE)
	assert_true(bool((g_state_pre.get("payload", {}) as Dictionary).get("host_locked", false)), "Guest sees host locked")
	assert_true(not (g_state_pre.get("payload", {}) as Dictionary).has("presets"), "Guest does NOT see host preset before kickoff")

	guest_client.send_message(ServerProtocolScript.MSG_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(p_guest)}, room_id)
	_pump(server, [host_client, guest_client], 40, 0.01)
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_MATCH_STARTED), "Host received MATCH_STARTED")
	assert_true(_has_msg(guest_inbox, ServerProtocolScript.MSG_MATCH_STARTED), "Guest received MATCH_STARTED")
	var room: MatchRoomScript = server.get_room(room_id)
	assert_true(room != null and room.is_match_started(), "Server room started")
	assert_eq(room.room_state, MatchRoomScript.RoomState.PLANNING, "Room in PLANNING")

	# 5. Server rejects illegal MOV order, accepts valid turn, enters RESOLVING window (clock paused!)
	var bad_orders: TurnOrdersScript = TurnOrdersScript.new()
	bad_orders.team_id = SimConstantsScript.TeamSide.LEFT
	bad_orders.turn_number = 1
	var bad_p1: PhaseOrderScript = PhaseOrderScript.new()
	bad_p1.waypoints.assign([Vector2(20.0, 6.0)])
	bad_orders.set_phase1(1, bad_p1)
	_clear_inbox(host_inbox)
	host_client.send_message(ServerProtocolScript.MSG_SUBMIT_ORDERS, {"orders": ServerProtocolScript.turn_orders_to_dict(bad_orders)}, room_id)
	_pump(server, [host_client, guest_client], 25, 0.01)
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_ORDERS_REJECTED), "Illegal MOV order rejected")

	var ok_l: TurnOrdersScript = TurnOrdersScript.new()
	ok_l.team_id = SimConstantsScript.TeamSide.LEFT
	ok_l.turn_number = 1
	var ok_r: TurnOrdersScript = TurnOrdersScript.new()
	ok_r.team_id = SimConstantsScript.TeamSide.RIGHT
	ok_r.turn_number = 1
	_clear_inbox(host_inbox)
	_clear_inbox(guest_inbox)
	host_client.send_message(ServerProtocolScript.MSG_SUBMIT_ORDERS, {"orders": ServerProtocolScript.turn_orders_to_dict(ok_l)}, room_id)
	guest_client.send_message(ServerProtocolScript.MSG_SUBMIT_ORDERS, {"orders": ServerProtocolScript.turn_orders_to_dict(ok_r)}, room_id)
	_pump(server, [host_client, guest_client], 40, 0.01)
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_TURN_RESOLVED), "Host received TURN_RESOLVED")
	assert_eq(room.room_state, MatchRoomScript.RoomState.RESOLVING, "Room entered RESOLVING window")

	var l_clock_before: float = room.get_slot(SimConstantsScript.TeamSide.LEFT).turn_remaining
	server.poll(0.4)
	assert_approx(room.get_slot(SimConstantsScript.TeamSide.LEFT).turn_remaining, l_clock_before, "Clock paused during RESOLVING")

	# Both send playback_ack -> immediate transition to PLANNING
	_clear_inbox(host_inbox)
	host_client.send_message(ServerProtocolScript.MSG_PLAYBACK_ACK, {"turn_number": 1}, room_id)
	guest_client.send_message(ServerProtocolScript.MSG_PLAYBACK_ACK, {"turn_number": 1}, room_id)
	_pump(server, [host_client, guest_client], 30, 0.01)
	assert_eq(room.room_state, MatchRoomScript.RoomState.PLANNING, "Room transitioned to PLANNING after acks")
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_PLANNING_STARTED), "Host received PLANNING_STARTED")

	# 6. Turn 2 tests RESOLVING auto-timeout when no client sends ack
	var ok_l2: TurnOrdersScript = TurnOrdersScript.new()
	ok_l2.team_id = SimConstantsScript.TeamSide.LEFT
	ok_l2.turn_number = 2
	var ok_r2: TurnOrdersScript = TurnOrdersScript.new()
	ok_r2.team_id = SimConstantsScript.TeamSide.RIGHT
	ok_r2.turn_number = 2
	host_client.send_message(ServerProtocolScript.MSG_SUBMIT_ORDERS, {"orders": ServerProtocolScript.turn_orders_to_dict(ok_l2)}, room_id)
	guest_client.send_message(ServerProtocolScript.MSG_SUBMIT_ORDERS, {"orders": ServerProtocolScript.turn_orders_to_dict(ok_r2)}, room_id)
	_pump(server, [host_client, guest_client], 35, 0.01)
	assert_eq(room.room_state, MatchRoomScript.RoomState.RESOLVING, "Turn 2 entered RESOLVING")
	server.poll(16.0)
	assert_eq(room.room_state, MatchRoomScript.RoomState.PLANNING, "RESOLVING auto-exits after safety timeout")

	# 7. Real socket disconnect on guest -> 45s tech pause -> reconnect with session_token -> snapshot
	_clear_inbox(host_inbox)
	guest_client.disconnect_from_server(false)
	_pump(server, [host_client], 35, 0.01)
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_TECH_PAUSE_STARTED), "Host received TECH_PAUSE_STARTED on guest drop")
	assert_eq(room.room_state, MatchRoomScript.RoomState.PAUSED_TECH, "Room paused for tech pause")

	var guest_client2: NetClientScript = NetClientScript.new()
	var guest_inbox2: Array[Dictionary] = []
	guest_client2.message_received.connect(func(m: Dictionary) -> void: guest_inbox2.append(m))
	guest_client2.set_reconnect_session(room_id, SimConstantsScript.TeamSide.RIGHT, guest_token)
	_clear_inbox(host_inbox)
	guest_client2.connect_to_server(ws_url, true)
	_pump(server, [host_client, guest_client2], 50, 0.01)
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_TECH_PAUSE_ENDED), "Tech pause ended on reconnect")
	var snap: Dictionary = _find_msg(guest_inbox2, ServerProtocolScript.MSG_RECONNECT_SNAPSHOT)
	assert_true(not snap.is_empty(), "Reconnected guest received snapshot")
	assert_eq(((snap["payload"] as Dictionary).get("turn_history", []) as Array).size(), 2, "Snapshot carries 2-turn replay history")

	# 8. Forfeit -> Rematch in SAME room -> 2nd match starts!
	_clear_inbox(host_inbox)
	_clear_inbox(guest_inbox2)
	guest_client2.send_message(ServerProtocolScript.MSG_FORFEIT_MATCH, {}, room_id)
	_pump(server, [host_client, guest_client2], 30, 0.01)
	var fin_msg: Dictionary = _find_msg(host_inbox, ServerProtocolScript.MSG_MATCH_FINISHED)
	assert_true(not fin_msg.is_empty(), "Host received MATCH_FINISHED on forfeit")
	assert_eq(str((fin_msg["payload"] as Dictionary).get("reason", "")), "forfeit", "Finish reason is forfeit")
	assert_eq(int((fin_msg["payload"] as Dictionary).get("winner_team", -1)), SimConstantsScript.TeamSide.LEFT, "Host wins on guest forfeit")

	_clear_inbox(host_inbox)
	_clear_inbox(guest_inbox2)
	host_client.send_message(ServerProtocolScript.MSG_REQUEST_REMATCH, {}, room_id)
	guest_client2.send_message(ServerProtocolScript.MSG_REQUEST_REMATCH, {}, room_id)
	_pump(server, [host_client, guest_client2], 35, 0.01)
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_REMATCH_STARTED), "REMATCH_STARTED sent to host")
	assert_true(_has_msg(guest_inbox2, ServerProtocolScript.MSG_REMATCH_STARTED), "REMATCH_STARTED sent to guest")
	assert_eq(room.room_state, MatchRoomScript.RoomState.LOBBY, "Room returned to LOBBY for rematch")

	_clear_inbox(host_inbox)
	host_client.send_message(ServerProtocolScript.MSG_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(p_host)}, room_id)
	guest_client2.send_message(ServerProtocolScript.MSG_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(p_guest)}, room_id)
	_pump(server, [host_client, guest_client2], 40, 0.01)
	assert_true(_has_msg(host_inbox, ServerProtocolScript.MSG_MATCH_STARTED), "2nd match started on same room after rematch")

	host_client.disconnect_from_server(true)
	guest_client2.disconnect_from_server(true)
	server.stop()


func test_greybox_match_online_pvp_ui_and_zero_enet() -> void:
	var val_cfg: Dictionary = WebPlatformBridgeScript.validate_export_presets()
	assert_true(bool(val_cfg.get("zero_enet_references", false)), "Zero forbidden transport references in client/ and server/")

	var match_node: GreyboxMatchScript = GreyboxMatchScript.new()
	match_node._build_nodes()
	match_node.player_profile = PlayerProfileLocalScript.new()
	match_node.open_multiplayer_lobby()
	assert_true(match_node.multiplayer_lobby.visible, "MultiplayerLobby opens")

	var lp: TeamPresetScript = _make_valid_left_preset("AzulUI")
	var rp: TeamPresetScript = _make_valid_left_preset("RubroUI")
	var st: MatchStateScript = MatchStateScript.create_from_presets(lp, rp, 15, SimConstantsScript.TeamSide.RIGHT)

	# Simulate joining as RIGHT guest and starting online match
	match_node.handle_online_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_PRIVATE_ROOM_JOINED,
		{"room_id": "r_ui", "code": "UI1234", "team_id": SimConstantsScript.TeamSide.RIGHT, "session_token": "tok_ui"}
	))
	match_node.handle_online_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_MATCH_STARTED,
		{
			"presets": {
				"left": ServerProtocolScript.team_preset_to_dict(lp),
				"right": ServerProtocolScript.team_preset_to_dict(rp),
			},
			"state": ServerProtocolScript.match_state_to_dict(st),
			"clocks": {"right": {"turn_remaining": 25.0, "bank_remaining": 60.0}},
		}
	))
	assert_eq(match_node.match_mode, GreyboxMatchScript.MatchMode.ONLINE_PVP, "GreyboxMatch entered ONLINE_PVP")
	assert_true(not match_node.multiplayer_lobby.visible, "Lobby hidden after match start")
	assert_eq(match_node.input_controller.controlled_team_id, SimConstantsScript.TeamSide.RIGHT, "Client controls RIGHT team")

	match_node.handle_online_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_PENALTY_STARTED,
		{"kicking_team": SimConstantsScript.TeamSide.RIGHT, "score_left": 0, "score_right": 0}
	))
	assert_true(match_node._penalty_panel.visible, "Penalty panel shown on PENALTY_STARTED")

	match_node.handle_online_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_MATCH_FINISHED,
		{"winner_team": SimConstantsScript.TeamSide.RIGHT, "score_left": 1, "score_right": 2, "reason": "forfeit"}
	))
	assert_true(match_node.match_hud.is_end_screen_visible(), "End screen shown on forfeit")

	match_node.handle_online_message(ServerProtocolScript.make_message(ServerProtocolScript.MSG_REMATCH_STARTED, {}))
	assert_true(match_node.multiplayer_lobby.visible, "Rematch reopens lobby in same room")

	match_node.free()
