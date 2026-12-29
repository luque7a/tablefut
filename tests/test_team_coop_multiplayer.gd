extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const WsServerScript: GDScript = preload("res://server/ws_server.gd")
const TeamRosterAllocatorScript: GDScript = preload("res://server/team_roster_allocator.gd")
const TeamRoomSessionScript: GDScript = preload("res://server/team_room_session.gd")
const NetClientScript: GDScript = preload("res://client/net_client.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const TacticalOverlaysScript: GDScript = preload("res://client/tactical_overlays.gd")
const GhostPreviewScript: GDScript = preload("res://client/ghost_preview.gd")
const AthleteMiniatureScript: GDScript = preload("res://client/athlete_miniature.gd")
const TeamLobbyUIScript: GDScript = preload("res://client/team_lobby_ui.gd")
const WebPlatformBridgeScript: GDScript = preload("res://client/web_platform_bridge.gd")


func _make_valid_team(club_name: String, team_side: int = SimConstantsScript.TeamSide.LEFT) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Preset " + club_name
	team.club_name = club_name
	team.team_side = team_side
	var is_left: bool = (team_side == SimConstantsScript.TeamSide.LEFT)
	team.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT if is_left else SimConstantsScript.CORNER_TOP_RIGHT
	var ko: Array[Vector2i] = []
	var ca: Array[Vector2i] = []
	var cd: Array[Vector2i] = []
	if is_left:
		ko = [Vector2i(0, 6), Vector2i(3, 3), Vector2i(3, 9), Vector2i(6, 6), Vector2i(9, 4), Vector2i(9, 8)]
		ca = [Vector2i(1, 6), Vector2i(22, 0), Vector2i(20, 4), Vector2i(20, 6), Vector2i(20, 8), Vector2i(18, 6)]
		cd = [Vector2i(0, 6), Vector2i(2, 2), Vector2i(3, 0), Vector2i(3, 4), Vector2i(4, 6), Vector2i(6, 5)]
	else:
		ko = [Vector2i(22, 6), Vector2i(19, 3), Vector2i(19, 9), Vector2i(16, 6), Vector2i(13, 4), Vector2i(13, 8)]
		ca = [Vector2i(21, 6), Vector2i(0, 0), Vector2i(2, 4), Vector2i(2, 6), Vector2i(2, 8), Vector2i(4, 6)]
		cd = [Vector2i(22, 6), Vector2i(20, 2), Vector2i(19, 0), Vector2i(19, 4), Vector2i(18, 6), Vector2i(16, 5)]
	for i: int in range(6):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = "%s_%d" % [club_name.substr(0, 3), i]
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		if i == 0:
			p.mov = 8; p.alc = 10; p.fir = 10; p.pas = 8; p.pot = 6; p.fis = 4
		else:
			p.mov = 10; p.pas = 12; p.pot = 8; p.fis = 6; p.fin = 4; p.dri = 3; p.def = 3
		p.kickoff_position = ko[i]
		p.corner_attack_position = ca[i]
		p.corner_defense_position = cd[i]
		team.players.append(p)
	return team


func _count_per_peer(ownership: Dictionary, peers: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for pid: int in peers:
		var c: int = 0
		for k_var: Variant in ownership.keys():
			if int(ownership[k_var]) == pid:
				c += 1
		out.append(c)
	return out


func _pump(server: WsServerScript, clients: Array[NetClientScript], steps: int = 50, dt: float = 0.01) -> void:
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


func test_allocator_all_player_counts_1_to_6_and_shared_gk() -> void:
	# N=1 -> [6]
	var p1: Array[int] = [101]
	var o1: Dictionary = TeamRosterAllocatorScript.allocate(p1)
	assert_eq(_count_per_peer(o1, p1), [6] as Array[int], "N=1 gets all 6 athletes")
	assert_eq(int(o1[5]), 101, "N=1 owns GK")

	# N=2 -> [3 linha, 2 linha + GK]
	var p2: Array[int] = [101, 102]
	var o2: Dictionary = TeamRosterAllocatorScript.allocate(p2)
	assert_eq(_count_per_peer(o2, p2), [3, 3] as Array[int], "N=2 balanced 3/3")
	assert_eq(int(o2[5]), 102, "N=2 GK goes to peer 2 (fewest before GK)")

	# N=3 -> [2 linha, 2 linha, 1 linha + GK]
	var p3: Array[int] = [101, 102, 103]
	var o3: Dictionary = TeamRosterAllocatorScript.allocate(p3)
	assert_eq(_count_per_peer(o3, p3), [2, 2, 2] as Array[int], "N=3 balanced 2/2/2")
	assert_eq(int(o3[5]), 103, "N=3 GK goes to peer 3 (1 before GK)")

	# N=4 -> [2 linha, 1 linha, 1 linha, 1 linha + GK]
	var p4: Array[int] = [101, 102, 103, 104]
	var o4: Dictionary = TeamRosterAllocatorScript.allocate(p4)
	assert_eq(_count_per_peer(o4, p4), [2, 1, 1, 2] as Array[int], "N=4 tie broken to LAST peer")
	assert_eq(int(o4[5]), 104, "N=4 GK goes to LAST peer (104)")

	# N=5 -> [1, 1, 1, 1, 1 + GK]
	var p5: Array[int] = [101, 102, 103, 104, 105]
	var o5: Dictionary = TeamRosterAllocatorScript.allocate(p5)
	assert_eq(_count_per_peer(o5, p5), [1, 1, 1, 1, 2] as Array[int], "N=5 tie broken to LAST peer")
	assert_eq(int(o5[5]), 105, "N=5 GK goes to LAST peer (105)")

	# N=6 -> [1, 1, 1, 1, 1, GK]
	var p6: Array[int] = [101, 102, 103, 104, 105, 106]
	var o6: Dictionary = TeamRosterAllocatorScript.allocate(p6)
	assert_eq(_count_per_peer(o6, p6), [1, 1, 1, 1, 1, 1] as Array[int], "N=6 1 athlete each")
	assert_eq(int(o6[5]), 106, "N=6 GK goes to peer 6 (106)")

	# shared_gk_on_five flag check
	var alloc: TeamRosterAllocatorScript = TeamRosterAllocatorScript.new()
	alloc.set_team_peers(SimConstantsScript.TeamSide.LEFT, p5, true)
	assert_true(alloc.is_shared_gk_active(SimConstantsScript.TeamSide.LEFT), "shared_gk active on N=5")
	assert_true(alloc.can_peer_control(SimConstantsScript.TeamSide.LEFT, 101, 5), "Any ally can control GK when shared_gk_on_five is enabled")
	assert_true(not alloc.can_peer_control(SimConstantsScript.TeamSide.LEFT, 101, 1), "Ally still cannot control another ally's outfield athlete")

	alloc.set_shared_gk_on_five(SimConstantsScript.TeamSide.LEFT, false)
	assert_true(not alloc.can_peer_control(SimConstantsScript.TeamSide.LEFT, 101, 5), "Only GK owner can control GK when shared_gk_on_five is false")
	assert_true(alloc.can_peer_control(SimConstantsScript.TeamSide.LEFT, 105, 5), "GK owner controls GK")


func test_allocator_swap_and_disconnect_reconnect_60s() -> void:
	var alloc: TeamRosterAllocatorScript = TeamRosterAllocatorScript.new()
	alloc.set_team_peers(SimConstantsScript.TeamSide.LEFT, [10, 20, 30], false)

	# Manual swap
	var before_0: int = int(alloc.get_team_ownership(SimConstantsScript.TeamSide.LEFT)[0])
	var before_5: int = int(alloc.get_team_ownership(SimConstantsScript.TeamSide.LEFT)[5])
	var sw: Dictionary = alloc.swap_athlete_owner(SimConstantsScript.TeamSide.LEFT, 0, 5)
	assert_true(bool(sw.get("ok", false)), "Swap succeeded")
	assert_eq(int(alloc.get_team_ownership(SimConstantsScript.TeamSide.LEFT)[0]), before_5, "Athlete 0 owner swapped")
	assert_eq(int(alloc.get_team_ownership(SimConstantsScript.TeamSide.LEFT)[5]), before_0, "Athlete 5 owner swapped")

	# Disconnect peer 20 at t=1000 -> redistributed immediately to 10 & 30
	var red: Dictionary = alloc.redistribute_on_disconnect(20, 1000.0)
	assert_true(bool(red.get("ok", false)), "Redistribute ok")
	assert_true(not bool(red.get("all_team_offline", true)), "Team still has online peers")
	var ow_after_drop: Dictionary = alloc.get_team_ownership(SimConstantsScript.TeamSide.LEFT)
	for i: int in range(6):
		assert_true(int(ow_after_drop[i]) != 20, "No athlete left frozen on disconnected peer 20")

	# Reconnect within 60s (t=1045) -> restored exact original athletes
	var rest_ok: Dictionary = alloc.restore_on_reconnect(20, 1045.0)
	assert_true(bool(rest_ok.get("restored", false)), "Peer 20 athletes restored within 60s")
	assert_true(alloc.can_peer_control(SimConstantsScript.TeamSide.LEFT, 20, 1), "Restored peer controls athlete 1 again")

	# Disconnect again & reconnect AFTER 60s (t=2000 -> t=2065) -> expired
	alloc.redistribute_on_disconnect(20, 2000.0)
	var rest_exp: Dictionary = alloc.restore_on_reconnect(20, 2065.0)
	assert_true(bool(rest_exp.get("expired", false)), "Restore expired after 60s")
	assert_true(not bool(rest_exp.get("restored", true)), "Not restored from stale backup")


func test_team_room_session_e2e_asymmetric_2v3_real_websocket() -> void:
	var server: WsServerScript = WsServerScript.new()
	var port: int = 18888
	assert_eq(server.start(port, "127.0.0.1", null), OK, "WsServer listens for TEAM_COOP")
	var ws_url: String = "ws://127.0.0.1:%d" % port

	var clients: Array[NetClientScript] = []
	var inboxes: Array[Array] = []
	for _i: int in range(5):
		var c: NetClientScript = NetClientScript.new()
		var ib: Array[Dictionary] = []
		c.message_received.connect(func(m: Dictionary) -> void: ib.append(m))
		c.connect_to_server(ws_url)
		clients.append(c)
		inboxes.append(ib)
	_pump(server, clients, 70, 0.01)

	# Create TEAM_COOP room (client 0 is LEFT captain)
	clients[0].send_message(ServerProtocolScript.MSG_CREATE_TEAM_ROOM, {
		"player_uid": "u0",
		"display_name": "L_Cap",
		"rules": {"turns_per_half": 5, "clocks_enabled": true, "turn_time_seconds": 25.0},
	})
	_pump(server, clients, 30, 0.01)
	var created: Dictionary = _find_msg(inboxes[0], ServerProtocolScript.MSG_TEAM_ROOM_CREATED)
	assert_true(not created.is_empty(), "TEAM_ROOM_CREATED received")
	var room_code: String = str((created["payload"] as Dictionary).get("code", ""))
	var room_id: String = str((created["payload"] as Dictionary).get("room_id", ""))
	var p0_id: int = int((created["payload"] as Dictionary).get("peer_id", -1))

	# Join asymmetric 2v3: clients [0, 1] on LEFT, [2, 3, 4] on RIGHT
	var team_targets: Array[int] = [0, 0, 1, 1, 1]
	var peer_tokens: Array[String] = [str((created["payload"] as Dictionary).get("session_token", ""))]
	var peer_ids: Array[int] = [p0_id]
	for idx: int in range(1, 5):
		clients[idx].send_message(ServerProtocolScript.MSG_JOIN_TEAM_ROOM, {
			"code": room_code,
			"player_uid": "u%d" % idx,
			"display_name": "P%d" % idx,
			"team_id": team_targets[idx],
		})
		_pump(server, clients, 30, 0.01)
		var jm: Dictionary = _find_msg(inboxes[idx], ServerProtocolScript.MSG_TEAM_ROOM_JOINED)
		assert_true(not jm.is_empty(), "Client %d joined TEAM_COOP" % idx)
		peer_tokens.append(str((jm["payload"] as Dictionary).get("session_token", "")))
		peer_ids.append(int((jm["payload"] as Dictionary).get("peer_id", -1)))

	# Non-captain cannot lock team preset
	for ib: Array in inboxes: ib.clear()
	var left_preset: TeamPresetScript = _make_valid_team("AzulCoop", SimConstantsScript.TeamSide.LEFT)
	var right_preset: TeamPresetScript = _make_valid_team("RubroCoop", SimConstantsScript.TeamSide.RIGHT)
	clients[1].send_message(ServerProtocolScript.MSG_TEAM_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(left_preset)}, room_id)
	_pump(server, clients, 25, 0.01)
	var err_cap: Dictionary = _find_msg(inboxes[1], ServerProtocolScript.MSG_ERROR)
	assert_eq(str((err_cap.get("payload", {}) as Dictionary).get("error_code", "")), ServerProtocolScript.ERR_NOT_TEAM_CAPTAIN, "Non-captain blocked from locking preset")

	# Captains lock presets -> kickoff!
	for ib: Array in inboxes: ib.clear()
	clients[0].send_message(ServerProtocolScript.MSG_TEAM_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(left_preset)}, room_id)
	clients[2].send_message(ServerProtocolScript.MSG_TEAM_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(right_preset)}, room_id)
	_pump(server, clients, 40, 0.01)
	for idx: int in range(5):
		assert_true(_has_msg(inboxes[idx], ServerProtocolScript.MSG_MATCH_STARTED), "Client %d received MATCH_STARTED" % idx)

	# Verify ownership enforcement + allies-only TEAM_DRAFT_UPDATE
	var t_sess: TeamRoomSessionScript = server.get_team_session(room_id)
	var p0_athletes: Array[int] = t_sess.allocator.get_peer_athletes(SimConstantsScript.TeamSide.LEFT, peer_ids[0])
	var p1_athletes: Array[int] = t_sess.allocator.get_peer_athletes(SimConstantsScript.TeamSide.LEFT, peer_ids[1])
	assert_eq(p0_athletes.size(), 3, "LEFT peer 0 has 3 athletes")
	assert_eq(p1_athletes.size(), 3, "LEFT peer 1 has 3 athletes (incl GK)")

	for ib: Array in inboxes: ib.clear()
	# Peer 0 tries to edit Peer 1's athlete -> rejected
	clients[0].send_message(ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE, {
		"athlete_idx": p1_athletes[0],
		"phase1": {"phase_index": 1, "waypoints": [{"x": 5.0, "y": 5.0}], "action_type": 0},
	}, room_id)
	_pump(server, clients, 25, 0.01)
	var err_own: Dictionary = _find_msg(inboxes[0], ServerProtocolScript.MSG_ERROR)
	assert_eq(str((err_own.get("payload", {}) as Dictionary).get("error_code", "")), ServerProtocolScript.ERR_NOT_ATHLETE_OWNER, "Unauthorized draft rejected")

	# Peer 0 edits OWN athlete -> ONLY teammate (client 1) receives it, NEVER opponents (2, 3, 4)!
	for ib: Array in inboxes: ib.clear()
	clients[0].send_message(ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE, {
		"athlete_idx": p0_athletes[0],
		"phase1": {"phase_index": 1, "waypoints": [], "action_type": 0},
	}, room_id)
	_pump(server, clients, 30, 0.01)
	assert_true(_has_msg(inboxes[1], ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE), "Teammate received TEAM_DRAFT_UPDATE")
	assert_true(not _has_msg(inboxes[2], ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE), "Opponent 2 did NOT receive draft")
	assert_true(not _has_msg(inboxes[3], ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE), "Opponent 3 did NOT receive draft")
	assert_true(not _has_msg(inboxes[4], ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE), "Opponent 4 did NOT receive draft")

	# Individual ready: client 0 ready does NOT lock LEFT until client 1 is also ready
	for ib: Array in inboxes: ib.clear()
	clients[0].send_message(ServerProtocolScript.MSG_TEAM_TOGGLE_READY, {"ready": true}, room_id)
	_pump(server, clients, 25, 0.01)
	assert_true(not t_sess.core_room.get_slot(SimConstantsScript.TeamSide.LEFT).confirmed, "LEFT not locked with 1/2 ready")
	assert_true(_has_msg(inboxes[1], ServerProtocolScript.MSG_TEAM_READY_STATE), "Teammate notified of ready state")

	clients[1].send_message(ServerProtocolScript.MSG_TEAM_TOGGLE_READY, {"ready": true}, room_id)
	_pump(server, clients, 25, 0.01)
	assert_true(t_sess.core_room.get_slot(SimConstantsScript.TeamSide.LEFT).confirmed, "LEFT locked once 2/2 ready")

	# Client 4 disconnects on RIGHT -> redistributed to clients 2 & 3, OWNERSHIP_UPDATED emitted
	for ib: Array in inboxes: ib.clear()
	clients[4].disconnect_from_server(true)
	_pump(server, [clients[0], clients[1], clients[2], clients[3]], 30, 0.01)
	assert_true(_has_msg(inboxes[2], ServerProtocolScript.MSG_OWNERSHIP_UPDATED), "RIGHT ally received OWNERSHIP_UPDATED on disconnect")
	assert_true(_has_msg(inboxes[3], ServerProtocolScript.MSG_OWNERSHIP_UPDATED), "RIGHT ally received OWNERSHIP_UPDATED on disconnect")

	# Remaining RIGHT allies ready -> turn resolves!
	clients[2].send_message(ServerProtocolScript.MSG_TEAM_TOGGLE_READY, {"ready": true}, room_id)
	clients[3].send_message(ServerProtocolScript.MSG_TEAM_TOGGLE_READY, {"ready": true}, room_id)
	_pump(server, [clients[0], clients[1], clients[2], clients[3]], 40, 0.01)
	assert_true(_has_msg(inboxes[0], ServerProtocolScript.MSG_TURN_RESOLVED), "Turn resolved with 2v2 after disconnect redistribution")

	for c: NetClientScript in clients:
		c.disconnect_from_server(true)
	server.stop()


func test_client_coop_input_lock_overlays_joint_ghost_and_lobby_ui() -> void:
	var lp: TeamPresetScript = _make_valid_team("AzulC", SimConstantsScript.TeamSide.LEFT)
	var rp: TeamPresetScript = _make_valid_team("RubroC", SimConstantsScript.TeamSide.RIGHT)
	var st: MatchStateScript = MatchStateScript.create_from_presets(lp, rp, 15, SimConstantsScript.TeamSide.LEFT)

	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_match_state(st, SimConstantsScript.TeamSide.LEFT)
	ic.set_coop_ownership(true, [1]) # local player owns ONLY player_id 1
	var rejected_codes: Array[String] = []
	ic.input_rejected.connect(func(code: String, _m: String) -> void: rejected_codes.append(code))

	ic.select_player(2) # teammate athlete
	assert_eq(ic.selected_player_id, -1, "Blocked selecting teammate athlete")
	assert_true(rejected_codes.has("ERR_NOT_ATHLETE_OWNER"), "Rejection code ERR_NOT_ATHLETE_OWNER emitted")

	ic.select_player(1) # owned athlete
	assert_eq(ic.selected_player_id, 1, "Allowed selecting owned athlete")

	# Teammate drafts Phase 1 pass from player 5 (at kickoff 9,8) to player 1 (3,3)
	var mate_p1: PhaseOrderScript = PhaseOrderScript.new()
	mate_p1.phase_index = 1
	mate_p1.action_type = SimConstantsScript.ActionType.PASS_LOW
	mate_p1.action_target = st.get_player(1).position
	mate_p1.target_player_id = 1
	ic.set_teammate_draft(5, mate_p1, null, true, false)

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	var ov_data: Dictionary = ov.rebuild(st, ic.current_orders, 1, SimConstantsScript.TeamSide.LEFT, false, ic.teammate_orders)
	var mate_ops: Dictionary = (ov_data["arrows"] as Dictionary).get("teammate_opacities", {}) as Dictionary
	assert_approx(float(mate_ops.get(5, 0.0)), 0.50, "Teammate draft arrow drawn at 50% opacity")

	var gp: GhostPreviewScript = GhostPreviewScript.new()
	gp.set_enabled(true)
	var gp_res: Dictionary = gp.compute_preview(st, ic.current_orders, SimConstantsScript.TeamSide.LEFT, ic.teammate_orders)
	assert_true(bool(gp_res.get("enabled", false)), "Joint GhostPreview ran with teammate_orders")
	assert_true(gp_res.has("phase2_trigger_time"), "Joint GhostPreview computed phase2_trigger_time")

	# Miniature ownership visuals
	var mini: AthleteMiniatureScript = AthleteMiniatureScript.new()
	mini.setup(1, SimConstantsScript.TeamSide.LEFT, false, 1)
	mini.set_coop_ownership_visual("local_owner")
	assert_eq(mini.get_coop_ownership_mode(), "local_owner", "Local owner ring mode applied")
	mini.set_coop_ownership_visual("teammate", "[ANA]", Color.CYAN)
	assert_eq(mini.get_coop_ownership_mode(), "teammate", "Teammate badge mode applied")

	# TeamLobbyUI instantiates & builds cleanly
	var lobby: TeamLobbyUIScript = TeamLobbyUIScript.new()
	lobby.open_lobby("Capitao", [lp])
	assert_true(lobby.visible, "TeamLobbyUI opens cleanly")

	# Zero forbidden transport references
	var val_cfg: Dictionary = WebPlatformBridgeScript.validate_export_presets()
	assert_true(bool(val_cfg.get("zero_enet_references", false)), "Zero forbidden transport references")

	# Verify MainMenuScene routes TeamCoopButton -> pending launch "team_coop_lobby" -> GreyboxMatch opens TeamLobbyUI
	var MainMenuSceneScript: GDScript = load("res://client/main_menu_scene.gd") as GDScript
	var GameSettingsScript: GDScript = load("res://client/game_settings.gd") as GDScript
	var GreyboxMatchScript: GDScript = load("res://client/greybox_match.gd") as GDScript
	var menu_scene: Node3D = MainMenuSceneScript.new()
	menu_scene.build_scene()
	menu_scene.main_menu.team_coop_requested.emit()
	var pending: Dictionary = GameSettingsScript.consume_pending_launch()
	assert_eq(str(pending.get("mode", "")), "team_coop_lobby", "MainMenuScene routes TeamCoopButton to team_coop_lobby")

	var gm: Node3D = GreyboxMatchScript.new()
	gm._build_nodes()
	gm.open_team_coop_lobby()
	assert_true(gm.team_lobby_ui != null and gm.team_lobby_ui.visible, "GreyboxMatch opens TeamLobbyUI")
	gm.free()
	menu_scene.free()

	ic.free()
	ov.free()
	gp.free()
	mini.free()
	lobby.free()
