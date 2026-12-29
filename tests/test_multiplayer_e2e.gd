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
const LocalHostManagerScript: GDScript = preload("res://client/local_host_manager.gd")
const CloudflaredTunnelScript: GDScript = preload("res://client/cloudflared_tunnel.gd")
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

	# Verify unified Multiplayer branching hub and doubled clock presets
	var hub: Control = match_node.multiplayer_lobby.find_child("MultiplayerModeHub", true, false) as Control
	var b_1v1: Button = match_node.multiplayer_lobby.find_child("Branch1v1Button", true, false) as Button
	var b_coop: Button = match_node.multiplayer_lobby.find_child("BranchTeamCoopButton", true, false) as Button
	var entry_box: Control = match_node.multiplayer_lobby.find_child("LobbyEntryBox", true, false) as Control
	assert_true(hub != null and hub.visible, "MultiplayerLobby opens on branching mode hub")
	assert_true(entry_box != null and not entry_box.visible, "1v1 entry hidden until branch chosen")
	var coop_emitted: Array[int] = [0]
	match_node.multiplayer_lobby.team_coop_mode_requested.connect(func() -> void: coop_emitted[0] += 1)
	assert_true(b_coop != null, "BranchTeamCoopButton exists")
	b_coop.pressed.emit()
	assert_eq(coop_emitted[0], 1, "BranchTeamCoopButton emits team_coop_mode_requested")
	assert_true(b_1v1 != null, "Branch1v1Button exists")
	b_1v1.pressed.emit()
	assert_true(entry_box.visible and not hub.visible, "Branch1v1Button reveals 1v1 entry box")

	var clk_opt: OptionButton = match_node.multiplayer_lobby.find_child("ClockPresetOption", true, false) as OptionButton
	assert_true(clk_opt != null, "ClockPresetOption exists")
	clk_opt.select(1)
	var r1: Dictionary = match_node.multiplayer_lobby.get_selected_rules()
	assert_approx(float(r1["turn_time_seconds"]), 50.0, "Ranked turn time doubled to 50s")
	assert_approx(float(r1["bank_time_seconds"]), 120.0, "Ranked bank time doubled to 120s")
	clk_opt.select(2)
	var r2: Dictionary = match_node.multiplayer_lobby.get_selected_rules()
	assert_approx(float(r2["turn_time_seconds"]), 90.0, "Relaxed turn time doubled to 90s")
	assert_approx(float(r2["bank_time_seconds"]), 120.0, "Relaxed bank time doubled to 120s")
	clk_opt.select(3)
	var r3: Dictionary = match_node.multiplayer_lobby.get_selected_rules()
	assert_approx(float(r3["turn_time_seconds"]), 30.0, "Fast turn time doubled to 30s")
	assert_approx(float(r3["bank_time_seconds"]), 60.0, "Fast bank time doubled to 60s")
	match_node.team_lobby_ui.visible = false
	match_node.multiplayer_lobby.visible = true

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


func test_local_host_port_conflict_and_netclient_fallback_and_ping() -> void:
	# 1. Occupy 127.0.0.1:19850 and 0.0.0.0:19851; LocalHostManager must skip BOTH and bind 19852.
	var blocker_lo: TCPServer = TCPServer.new()
	var blocker_any: TCPServer = TCPServer.new()
	assert_eq(blocker_lo.listen(19850, "127.0.0.1"), OK, "Blocker 1 listening on 127.0.0.1:19850")
	assert_eq(blocker_any.listen(19851, "0.0.0.0"), OK, "Blocker 2 listening on 0.0.0.0:19851")

	var lhm: LocalHostManagerScript = LocalHostManagerScript.new()
	var start_res: Dictionary = lhm.start_host(false, true, 19850)
	assert_true(bool(start_res.get("ok", false)), "LocalHostManager starts despite conflicting ports")
	assert_eq(lhm.active_port, 19852, "LocalHostManager skipped both 19850 (127.0.0.1) and 19851 (0.0.0.0)")

	var client: NetClientScript = NetClientScript.new()
	var inbox: Array[Dictionary] = []
	client.message_received.connect(func(m: Dictionary) -> void: inbox.append(m))
	assert_true(bool(client.connect_to_server(lhm.local_ws_url).get("ok", false)), "Client connects to 19852")
	_pump(lhm.ws_server, [client], 60, 0.01)
	assert_true(client.is_socket_open(), "Client WebSocket open on port 19852")

	# 2. Pre-room MSG_PING returns MSG_PONG without ERR_ROOM_NOT_FOUND
	_clear_inbox(inbox)
	client.send_message(ServerProtocolScript.MSG_PING, {"client_time": Time.get_ticks_msec()})
	_pump(lhm.ws_server, [client], 30, 0.01)
	assert_true(_has_msg(inbox, ServerProtocolScript.MSG_PONG), "WsServer replies MSG_PONG before joining a room")
	assert_true(not _has_msg(inbox, ServerProtocolScript.MSG_ERROR), "Pre-room MSG_PING emits zero MSG_ERROR")

	# Verify private room creation succeeds on the clean port
	_clear_inbox(inbox)
	client.send_message(ServerProtocolScript.MSG_CREATE_PRIVATE_ROOM, {
		"player_uid": "uid_port_test",
		"display_name": "HostPort",
		"rules": {"turns_per_half": 5, "clocks_enabled": false},
	})
	_pump(lhm.ws_server, [client], 40, 0.01)
	assert_true(_has_msg(inbox, ServerProtocolScript.MSG_PRIVATE_ROOM_CREATED), "Room created cleanly on non-conflicting port")

	client.disconnect_from_server(true)
	blocker_lo.stop()
	blocker_any.stop()

	# 3. Immediate TCP disconnect before WS handshake reports URL and close code (not bare 'Conexão encerrada.')
	var drop_srv: TCPServer = TCPServer.new()
	assert_eq(drop_srv.listen(19858, "127.0.0.1"), OK, "Drop server listening on 127.0.0.1:19858")
	var fail_client: NetClientScript = NetClientScript.new()
	var fail_reasons: Array[String] = []
	fail_client.disconnected.connect(func(reason: String, _wr: bool) -> void: fail_reasons.append(reason))
	fail_client.connect_to_server("ws://127.0.0.1:19858")
	for _i: int in range(60):
		while drop_srv.is_connection_available():
			var tcp: StreamPeerTCP = drop_srv.take_connection()
			if tcp != null:
				tcp.disconnect_from_host()
		fail_client.poll(0.05)
		if not fail_reasons.is_empty():
			break
		OS.delay_msec(5)
	drop_srv.stop()
	assert_true(not fail_reasons.is_empty(), "Dropped handshake emits disconnected signal")
	if not fail_reasons.is_empty():
		assert_true(fail_reasons[0].find("19858") != -1, "Diagnostic reason includes target URL/port")
		assert_true(
			fail_reasons[0].find("código") != -1 or fail_reasons[0].find("Tempo esgotado") != -1,
			"Diagnostic reason includes close code or timeout"
		)
	fail_client.disconnect_from_server(true)

	# 4. Stalled STATE_CONNECTING timeout against unreachable loopback port recovers via local WsServer fallback
	var fb_client: NetClientScript = NetClientScript.new()
	var fb_inbox: Array[Dictionary] = []
	var fb_connected: Array[bool] = [false]
	fb_client.connected.connect(func() -> void: fb_connected[0] = true)
	fb_client.message_received.connect(func(m: Dictionary) -> void: fb_inbox.append(m))
	fb_client.connect_to_server("ws://127.0.0.1:19859", false, lhm.ws_server)
	for _i: int in range(15):
		lhm.ws_server.poll(0.25)
		fb_client.poll(0.25)
		if fb_connected[0]:
			break
	assert_true(fb_connected[0], "NetClient recovered via local WsServer fallback")
	assert_true(fb_client.is_socket_open(), "Fallback bridge reports socket open")

	fb_client.send_message(ServerProtocolScript.MSG_CREATE_TEAM_ROOM, {
		"player_uid": "uid_fb_test",
		"display_name": "HostFB",
		"rules": {"turns_per_half": 5, "clocks_enabled": false},
	})
	_pump(lhm.ws_server, [fb_client], 20, 0.01)
	assert_true(_has_msg(fb_inbox, ServerProtocolScript.MSG_TEAM_ROOM_CREATED), "TEAM_COOP room created over fallback bridge")

	fb_client.disconnect_from_server(true)
	client.free()
	fail_client.free()
	fb_client.free()
	lhm.stop_host()
	lhm.free()


func test_greybox_match_recreate_room_no_spurious_disconnect() -> void:
	var match_node: GreyboxMatchScript = GreyboxMatchScript.new()
	match_node._build_nodes()
	match_node.player_profile = PlayerProfileLocalScript.new()
	match_node.open_multiplayer_lobby()

	var disc_reasons: Array[String] = []
	match_node.net_client.disconnected.connect(func(r: String, _wr: bool) -> void: disc_reasons.append(r))

	# Create first 1v1 LAN room
	match_node._on_lobby_host_room_requested({"mode": 1, "rules": {"turns_per_half": 5, "clocks_enabled": false}})
	_pump(match_node.local_host_manager.ws_server, [match_node.net_client], 60, 0.01)
	var first_code: String = match_node._online_room_code
	assert_eq(first_code.length(), 6, "First 1v1 LAN room created")

	# Immediately create a second room without leaving first
	match_node._on_lobby_host_room_requested({"mode": 1, "rules": {"turns_per_half": 10, "clocks_enabled": true}})
	_pump(match_node.local_host_manager.ws_server, [match_node.net_client], 60, 0.01)
	assert_eq(match_node._online_room_code.length(), 6, "Second 1v1 LAN room created cleanly")
	assert_true(disc_reasons.is_empty(), "No spurious disconnected signal emitted on recreate")
	assert_true(match_node.multiplayer_lobby._status_label.text.find("Desconectado") == -1, "Lobby status does not show Desconectado")

	match_node._leave_online_room_and_cleanup(true)
	match_node.free()


func test_tunnel_url_parser_and_dns_host_and_vpn_ip_helpers() -> void:
	# 0. serveo.net log extraction
	var serveo_log: String = "Forwarding HTTP traffic from https://abc123-189-29-145-246.serveousercontent.com\n"
	assert_eq(
		CloudflaredTunnelScript.extract_wss_url_from_log(serveo_log, CloudflaredTunnelScript.PROVIDER_OPENSSH_SERVEO),
		"wss://abc123-189-29-145-246.serveousercontent.com",
		"Extracts wss://*.serveousercontent.com from serveo.net log"
	)

	# 1. localhost.run JSON log extraction
	var lhr_log: String = '{"type":"run.localhost.tunnel.registered","data":{"address":"abc123.app.lhr.life","message":"tunneled https://abc123.app.lhr.life"}}'
	assert_eq(
		CloudflaredTunnelScript.extract_wss_url_from_log(lhr_log, CloudflaredTunnelScript.PROVIDER_OPENSSH_LHR),
		"wss://abc123.app.lhr.life",
		"Extracts wss://*.app.lhr.life from localhost.run JSON log"
	)

	# 2. cloudflared log BEFORE Registered tunnel connection must return empty
	var cf_pre: String = '{"message":"| https://demo-words.trycloudflare.com |"}'
	assert_eq(
		CloudflaredTunnelScript.extract_wss_url_from_log(cf_pre, CloudflaredTunnelScript.PROVIDER_CLOUDFLARED),
		"",
		"Does not return cloudflared URL before Registered tunnel connection"
	)

	# 3. cloudflared log AFTER Registered tunnel connection returns wss://
	var cf_post: String = cf_pre + '\n{"message":"Registered tunnel connection"}'
	assert_eq(
		CloudflaredTunnelScript.extract_wss_url_from_log(cf_post, CloudflaredTunnelScript.PROVIDER_CLOUDFLARED),
		"wss://demo-words.trycloudflare.com",
		"Returns cloudflared wss:// URL once registered"
	)

	# 4. NetClient._extract_host_from_ws_url
	assert_eq(NetClientScript._extract_host_from_ws_url("wss://foo.app.lhr.life"), "foo.app.lhr.life", "Extracts host from bare wss:// URL")
	assert_eq(NetClientScript._extract_host_from_ws_url("wss://host.example.com:8443/path"), "host.example.com", "Extracts host stripping port and path")
	assert_eq(NetClientScript._extract_host_from_ws_url("ws://26.78.71.43:7777"), "26.78.71.43", "Extracts IPv4 host from ws:// URL")

	# 5. LocalHostManager.is_private_or_vpn_ipv4
	assert_true(LocalHostManagerScript.is_private_or_vpn_ipv4("192.168.0.143"), "192.168.x.x accepted")
	assert_true(LocalHostManagerScript.is_private_or_vpn_ipv4("26.78.71.43"), "26.x.x.x Radmin VPN accepted")
	assert_true(LocalHostManagerScript.is_private_or_vpn_ipv4("100.80.1.2"), "100.64-127.x.x Tailscale accepted")
	assert_true(LocalHostManagerScript.is_private_or_vpn_ipv4("10.0.0.5"), "10.x.x.x accepted")
	assert_true(LocalHostManagerScript.is_private_or_vpn_ipv4("172.20.0.1"), "172.16-31.x.x accepted")
	assert_true(not LocalHostManagerScript.is_private_or_vpn_ipv4("127.0.0.1"), "127.0.0.1 rejected")
	assert_true(not LocalHostManagerScript.is_private_or_vpn_ipv4("169.254.1.1"), "169.254.x.x rejected")
	assert_true(not LocalHostManagerScript.is_private_or_vpn_ipv4("8.8.8.8"), "8.8.8.8 rejected")
	assert_true(not LocalHostManagerScript.is_private_or_vpn_ipv4("172.32.0.1"), "172.32.x.x rejected")
	assert_true(not LocalHostManagerScript.is_private_or_vpn_ipv4("100.128.0.1"), "100.128.x.x rejected")
