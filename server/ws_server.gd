class_name WsServer
extends RefCounted

## Headless multi-room authoritative WebSocket server prepared for WSS/TLS
## (strictly WebSocketPeer + TCPServer + StreamPeerTLS, NEVER ENet)
## for Projeto Tabletop Soccer (GDD v1.7 Sections 1, 7, 8.2).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const PresetPersistenceScript: GDScript = preload("res://server/preset_persistence.gd")
const PreMatchQueueScript: GDScript = preload("res://server/pre_match_queue.gd")
const TeamRoomSessionScript: GDScript = preload("res://server/team_room_session.gd")

const WS_BUFFER_SIZE_BYTES: int = 4 * 1024 * 1024
const PRIVATE_CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PRIVATE_CODE_LEN: int = 6
const IDLE_ROOM_TIMEOUT_SEC: float = 120.0


class PeerSession:
	extends RefCounted

	var peer_id: int = -1
	var is_virtual: bool = false
	var ws: WebSocketPeer = null
	var room_id: String = ""
	var team_id: int = -1
	var virtual_outbox: Array[Dictionary] = []


var _tcp_server: TCPServer = TCPServer.new()
var _tls_options: TLSOptions = null
var _listening: bool = false
var _listen_port: int = 0

var _rooms: Dictionary = {} # room_id (String) -> MatchRoom
var _private_rooms: Dictionary = {} # code (String) -> Dictionary
var _room_id_to_code: Dictionary = {} # room_id (String) -> code (String)
var _team_sessions: Dictionary = {} # room_id (String) -> TeamRoomSession
var _team_code_to_room_id: Dictionary = {} # code (String) -> room_id (String)
var _peers: Dictionary = {} # peer_id (int) -> PeerSession
var _pending_tcp: Array[StreamPeerTCP] = []
var _pending_tls: Array[Dictionary] = [] # {"tls": StreamPeerTLS, "tcp": StreamPeerTCP}
var _next_peer_id: int = 1
var _next_room_seq: int = 1
var _code_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var preset_persistence: PresetPersistenceScript = PresetPersistenceScript.new()
var pre_match_queue: PreMatchQueueScript = PreMatchQueueScript.new()


func _init() -> void:
	_code_rng.randomize()


func configure_data_dir(dir_path: String) -> void:
	var clean: String = dir_path.strip_edges()
	if clean.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(clean)
	var presets_path: String = clean.path_join("server_presets.json")
	preset_persistence.backing_file_path = presets_path
	if FileAccess.file_exists(presets_path):
		preset_persistence.load_from_file(presets_path)


static func create_tls_options(cert_path: String, key_path: String) -> TLSOptions:
	var cert: X509Certificate = ResourceLoader.load(cert_path) as X509Certificate
	var key: CryptoKey = ResourceLoader.load(key_path) as CryptoKey
	if cert == null or key == null:
		return null
	return TLSOptions.server(key, cert)


func start(
	port: int,
	bind_address: String = "127.0.0.1",
	tls_options: TLSOptions = null
) -> Error:
	stop()
	_tls_options = tls_options
	var err: Error = _tcp_server.listen(port, bind_address)
	if err == OK:
		_listening = true
		_listen_port = port
	else:
		_listening = false
		_listen_port = 0
	return err


func stop() -> void:
	for pid_var: Variant in _peers.keys():
		var sess: PeerSession = _peers[pid_var] as PeerSession
		if sess != null and sess.ws != null:
			sess.ws.close()
	_peers.clear()
	_pending_tcp.clear()
	_pending_tls.clear()
	if _tcp_server.is_listening():
		_tcp_server.stop()
	_listening = false
	_listen_port = 0


func is_listening() -> bool:
	return _listening and _tcp_server.is_listening()


func is_wss_enabled() -> bool:
	return _tls_options != null


func get_listen_port() -> int:
	return _listen_port


# ------------------------------------------------------------------------------
# Multi-Room Management
# ------------------------------------------------------------------------------
func create_room(
	p_room_id: String = "",
	p_config: MatchRoomScript.RoomConfig = null
) -> MatchRoomScript:
	var rid: String = p_room_id
	if rid.is_empty():
		rid = "room_%d" % _next_room_seq
		_next_room_seq += 1
	var room: MatchRoomScript = MatchRoomScript.new(rid, p_config)
	_rooms[rid] = room
	return room


func create_room_with_locked_presets(
	p_room_id: String,
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript,
	p_config: MatchRoomScript.RoomConfig = null
) -> Dictionary:
	var room: MatchRoomScript = MatchRoomScript.new(p_room_id, p_config)
	var l_res: Dictionary = room.lock_preset_pre_matchmaking(SimConstantsScript.TeamSide.LEFT, left_preset)
	if not bool(l_res.get("ok", false)):
		return {
			"ok": false,
			"team_id": SimConstantsScript.TeamSide.LEFT,
			"error_code": l_res.get("error_code", ""),
			"errors": l_res.get("errors", []),
		}
	var r_res: Dictionary = room.lock_preset_pre_matchmaking(SimConstantsScript.TeamSide.RIGHT, right_preset)
	if not bool(r_res.get("ok", false)):
		return {
			"ok": false,
			"team_id": SimConstantsScript.TeamSide.RIGHT,
			"error_code": r_res.get("error_code", ""),
			"errors": r_res.get("errors", []),
		}
	_rooms[p_room_id] = room
	return {"ok": true, "room": room}


func get_room(p_room_id: String) -> MatchRoomScript:
	return _rooms.get(p_room_id, null) as MatchRoomScript


func get_team_session(p_room_id: String) -> TeamRoomSessionScript:
	return _team_sessions.get(p_room_id, null) as TeamRoomSessionScript


func remove_room(p_room_id: String) -> void:
	if _room_id_to_code.has(p_room_id):
		var code: String = str(_room_id_to_code[p_room_id])
		_room_id_to_code.erase(p_room_id)
		_private_rooms.erase(code)
	if _team_sessions.has(p_room_id):
		var t_sess: TeamRoomSessionScript = _team_sessions[p_room_id] as TeamRoomSessionScript
		if t_sess != null:
			_team_code_to_room_id.erase(t_sess.room_code)
		_team_sessions.erase(p_room_id)
	_rooms.erase(p_room_id)


func get_room_count() -> int:
	return _rooms.size()


func get_room_ids() -> Array[String]:
	var ids: Array[String] = []
	for k: Variant in _rooms.keys():
		ids.append(str(k))
	ids.sort()
	return ids


# ------------------------------------------------------------------------------
# Virtual Peers (Headless Deterministic Protocol Testing)
# ------------------------------------------------------------------------------
func register_virtual_peer() -> int:
	var pid: int = _next_peer_id
	_next_peer_id += 1
	var sess: PeerSession = PeerSession.new()
	sess.peer_id = pid
	sess.is_virtual = true
	_peers[pid] = sess
	return pid


func send_virtual_message(peer_id: int, msg: Dictionary) -> void:
	if not _peers.has(peer_id):
		return
	_route_peer_message(peer_id, msg)
	_flush_all_rooms()


func disconnect_virtual_peer(peer_id: int) -> void:
	if not _peers.has(peer_id):
		return
	pre_match_queue.dequeue(peer_id)
	var sess: PeerSession = _peers[peer_id] as PeerSession
	if sess != null and not sess.room_id.is_empty():
		var t_sess: TeamRoomSessionScript = get_team_session(sess.room_id)
		if t_sess != null:
			t_sess.handle_peer_disconnect(peer_id)
		elif sess.team_id >= 0:
			var room: MatchRoomScript = get_room(sess.room_id)
			if room != null:
				room.handle_disconnect(sess.team_id)
	_peers.erase(peer_id)
	_flush_all_rooms()


func pop_virtual_messages(peer_id: int) -> Array[Dictionary]:
	if not _peers.has(peer_id):
		return []
	var sess: PeerSession = _peers[peer_id] as PeerSession
	var out: Array[Dictionary] = []
	out.assign(sess.virtual_outbox)
	sess.virtual_outbox.clear()
	return out


# ------------------------------------------------------------------------------
# Network & Room Tick Poll
# ------------------------------------------------------------------------------
func poll(delta: float) -> void:
	if is_listening():
		_accept_incoming_tcp_connections()
		_poll_pending_tcp_connections()
		_poll_pending_tls_handshakes()
		_poll_websocket_peers()

	for room_key: Variant in _rooms.keys():
		var room: MatchRoomScript = _rooms[room_key] as MatchRoomScript
		if room != null:
			room.poll(delta)

	for ts_key: Variant in _team_sessions.keys():
		var t_sess: TeamRoomSessionScript = _team_sessions[ts_key] as TeamRoomSessionScript
		if t_sess != null:
			t_sess.poll(delta)

	_cleanup_idle_private_rooms(delta)
	_flush_all_rooms()


func _accept_incoming_tcp_connections() -> void:
	while _tcp_server.is_connection_available():
		var tcp: StreamPeerTCP = _tcp_server.take_connection()
		if tcp == null:
			continue
		tcp.set_no_delay(true)
		tcp.poll()
		var st: StreamPeerTCP.Status = tcp.get_status()
		if st == StreamPeerTCP.STATUS_CONNECTING:
			_pending_tcp.append(tcp)
			continue
		if st != StreamPeerTCP.STATUS_CONNECTED:
			continue
		if _tls_options != null:
			var tls: StreamPeerTLS = StreamPeerTLS.new()
			var err: Error = tls.accept_stream(tcp, _tls_options)
			if err == OK:
				_pending_tls.append({"tls": tls, "tcp": tcp})
		else:
			_promote_stream_to_websocket(tcp)


func _poll_pending_tcp_connections() -> void:
	for idx: int in range(_pending_tcp.size() - 1, -1, -1):
		var tcp: StreamPeerTCP = _pending_tcp[idx]
		tcp.poll()
		var st: StreamPeerTCP.Status = tcp.get_status()
		if st == StreamPeerTCP.STATUS_CONNECTED:
			_pending_tcp.remove_at(idx)
			if _tls_options != null:
				var tls: StreamPeerTLS = StreamPeerTLS.new()
				var err: Error = tls.accept_stream(tcp, _tls_options)
				if err == OK:
					_pending_tls.append({"tls": tls, "tcp": tcp})
			else:
				_promote_stream_to_websocket(tcp)
		elif st != StreamPeerTCP.STATUS_CONNECTING:
			_pending_tcp.remove_at(idx)


func _poll_pending_tls_handshakes() -> void:
	for idx: int in range(_pending_tls.size() - 1, -1, -1):
		var entry: Dictionary = _pending_tls[idx]
		var tls: StreamPeerTLS = entry["tls"] as StreamPeerTLS
		tls.poll()
		var st: StreamPeerTLS.Status = tls.get_status()
		if st == StreamPeerTLS.STATUS_CONNECTED:
			_pending_tls.remove_at(idx)
			_promote_stream_to_websocket(tls)
		elif st != StreamPeerTLS.STATUS_HANDSHAKING:
			_pending_tls.remove_at(idx)


func _promote_stream_to_websocket(stream: StreamPeer) -> void:
	var ws: WebSocketPeer = WebSocketPeer.new()
	ws.inbound_buffer_size = WS_BUFFER_SIZE_BYTES
	ws.outbound_buffer_size = WS_BUFFER_SIZE_BYTES
	var err: Error = ws.accept_stream(stream)
	if err != OK:
		push_warning("WsServer: ws.accept_stream failed (err=%d)" % int(err))
		return
	var pid: int = _next_peer_id
	_next_peer_id += 1
	var sess: PeerSession = PeerSession.new()
	sess.peer_id = pid
	sess.is_virtual = false
	sess.ws = ws
	_peers[pid] = sess


func _poll_websocket_peers() -> void:
	var closed_peers: Array[int] = []
	for pid_var: Variant in _peers.keys():
		var pid: int = int(pid_var)
		var sess: PeerSession = _peers[pid] as PeerSession
		if sess == null or sess.is_virtual or sess.ws == null:
			continue

		sess.ws.poll()
		var st: WebSocketPeer.State = sess.ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while sess.ws.get_available_packet_count() > 0:
				var raw_bytes: PackedByteArray = sess.ws.get_packet()
				var text: String = raw_bytes.get_string_from_utf8()
				var parsed: Variant = JSON.parse_string(text)
				if parsed is Dictionary:
					_route_peer_message(pid, parsed as Dictionary)
				else:
					_send_direct_error(pid, ServerProtocolScript.ERR_INVALID_MESSAGE, "Expected JSON object message.")
		elif st == WebSocketPeer.STATE_CLOSED:
			closed_peers.append(pid)

	for pid_closed: int in closed_peers:
		pre_match_queue.dequeue(pid_closed)
		var closed_sess: PeerSession = _peers.get(pid_closed, null) as PeerSession
		if closed_sess != null and not closed_sess.room_id.is_empty():
			var t_closed: TeamRoomSessionScript = get_team_session(closed_sess.room_id)
			if t_closed != null:
				t_closed.handle_peer_disconnect(pid_closed)
			elif closed_sess.team_id >= 0:
				var room: MatchRoomScript = get_room(closed_sess.room_id)
				if room != null:
					room.handle_disconnect(closed_sess.team_id)
		_peers.erase(pid_closed)


# ------------------------------------------------------------------------------
# Message Routing & Outbox Flushing
# ------------------------------------------------------------------------------
func _route_peer_message(peer_id: int, msg: Dictionary) -> void:
	var sess: PeerSession = _peers.get(peer_id, null) as PeerSession
	if sess == null:
		return

	var msg_type: String = str(msg.get("type", ""))
	var payload_var: Variant = msg.get("payload", {})
	var payload: Dictionary = payload_var as Dictionary if payload_var is Dictionary else {}
	var target_room_id: String = str(msg.get("room_id", sess.room_id))

	if msg_type == ServerProtocolScript.MSG_PING:
		_send_direct_message(peer_id, ServerProtocolScript.MSG_PONG, {
			"client_time": payload.get("client_time", 0),
		})
		return

	if msg_type == ServerProtocolScript.MSG_SAVE_PRESETS:
		var uid_save: String = str(payload.get("player_uid", "player_%d" % peer_id))
		var raw_list: Variant = payload.get("presets", [])
		if not (raw_list is Array):
			_send_direct_message(peer_id, ServerProtocolScript.MSG_PRESET_REJECTED, {
				"error_codes": [ServerProtocolScript.ERR_INVALID_MESSAGE],
				"errors": ["Expected 'presets' array."],
			})
			return
		var save_res: Dictionary = preset_persistence.save_player_presets(uid_save, raw_list as Array)
		if bool(save_res.get("ok", false)):
			_send_direct_message(peer_id, ServerProtocolScript.MSG_PRESETS_SAVED, {
				"player_uid": uid_save,
				"count": int(save_res.get("count", 0)),
			})
		else:
			_send_direct_message(peer_id, ServerProtocolScript.MSG_PRESET_REJECTED, {
				"error_codes": save_res.get("error_codes", []),
				"errors": save_res.get("errors", []),
			})
		return

	if msg_type == ServerProtocolScript.MSG_LOAD_PRESETS:
		var uid_load: String = str(payload.get("player_uid", "player_%d" % peer_id))
		var saved_list: Array[Dictionary] = preset_persistence.load_player_presets(uid_load)
		_send_direct_message(peer_id, ServerProtocolScript.MSG_PRESETS_LOADED, {
			"player_uid": uid_load,
			"presets": saved_list,
		})
		return

	if msg_type == ServerProtocolScript.MSG_QUEUE_ENTER:
		if not sess.room_id.is_empty():
			_send_direct_message(peer_id, ServerProtocolScript.MSG_QUEUE_REJECTED, {
				"error_codes": [ServerProtocolScript.ERR_ALREADY_IN_QUEUE],
				"errors": ["Peer is already in an active room."],
			})
			return
		var q_uid: String = str(payload.get("player_uid", "player_%d" % peer_id))
		var q_preset_raw: Variant = payload.get("preset", {})
		if not (q_preset_raw is Dictionary):
			_send_direct_message(peer_id, ServerProtocolScript.MSG_QUEUE_REJECTED, {
				"error_codes": [ServerProtocolScript.ERR_INVALID_MESSAGE],
				"errors": ["Invalid preset payload for matchmaking queue."],
			})
			return
		var q_preset: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(q_preset_raw as Dictionary)
		var q_res: Dictionary = pre_match_queue.enqueue(peer_id, q_uid, q_preset)
		if not bool(q_res.get("ok", false)):
			_send_direct_message(peer_id, ServerProtocolScript.MSG_QUEUE_REJECTED, {
				"error_codes": q_res.get("error_codes", []),
				"errors": q_res.get("errors", []),
				"total_cost": int(q_res.get("total_cost", 0)),
			})
			return

		if not bool(q_res.get("matched", false)):
			_send_direct_message(peer_id, ServerProtocolScript.MSG_QUEUE_JOINED, {
				"locked": true,
				"total_cost": int(q_res.get("total_cost", 0)),
				"queue_size": int(q_res.get("queue_size", 1)),
			})
			return

		_send_direct_message(peer_id, ServerProtocolScript.MSG_QUEUE_JOINED, {
			"locked": true,
			"total_cost": int(q_res.get("total_cost", 0)),
			"queue_size": 0,
		})

		var left_entry: PreMatchQueueScript.QueueEntry = q_res["left"] as PreMatchQueueScript.QueueEntry
		var right_entry: PreMatchQueueScript.QueueEntry = q_res["right"] as PreMatchQueueScript.QueueEntry
		var match_room_id: String = "room_%d" % _next_room_seq
		_next_room_seq += 1

		var created: Dictionary = create_room_with_locked_presets(
			match_room_id,
			left_entry.preset,
			right_entry.preset
		)
		if not bool(created.get("ok", false)):
			_send_direct_error(left_entry.peer_id, str(created.get("error_code", ServerProtocolScript.ERR_INVALID_MESSAGE)), "Failed to create matched room.")
			_send_direct_error(right_entry.peer_id, str(created.get("error_code", ServerProtocolScript.ERR_INVALID_MESSAGE)), "Failed to create matched room.")
			return

		var m_room: MatchRoomScript = created["room"] as MatchRoomScript
		var sess_l: PeerSession = _peers.get(left_entry.peer_id, null) as PeerSession
		var sess_r: PeerSession = _peers.get(right_entry.peer_id, null) as PeerSession
		if sess_l != null:
			sess_l.room_id = match_room_id
			sess_l.team_id = SimConstantsScript.TeamSide.LEFT
			_send_direct_message(left_entry.peer_id, ServerProtocolScript.MSG_MATCH_FOUND, {
				"room_id": match_room_id,
				"team_id": SimConstantsScript.TeamSide.LEFT,
			}, match_room_id)
		if sess_r != null:
			sess_r.room_id = match_room_id
			sess_r.team_id = SimConstantsScript.TeamSide.RIGHT
			_send_direct_message(right_entry.peer_id, ServerProtocolScript.MSG_MATCH_FOUND, {
				"room_id": match_room_id,
				"team_id": SimConstantsScript.TeamSide.RIGHT,
			}, match_room_id)

		m_room.join_player(SimConstantsScript.TeamSide.LEFT, left_entry.player_uid, null)
		m_room.join_player(SimConstantsScript.TeamSide.RIGHT, right_entry.player_uid, null)
		return

	if msg_type == ServerProtocolScript.MSG_QUEUE_LEAVE:
		var removed: bool = pre_match_queue.dequeue(peer_id)
		if removed:
			_send_direct_message(peer_id, ServerProtocolScript.MSG_QUEUE_LEFT, {"left": true})
		else:
			_send_direct_error(peer_id, ServerProtocolScript.ERR_NOT_IN_QUEUE, "Peer is not in matchmaking queue.")
		return

	if msg_type == ServerProtocolScript.MSG_CREATE_PRIVATE_ROOM:
		_handle_create_private_room(peer_id, sess, payload)
		return

	if msg_type == ServerProtocolScript.MSG_JOIN_PRIVATE_ROOM:
		_handle_join_private_room(peer_id, sess, payload)
		return

	if msg_type == ServerProtocolScript.MSG_LEAVE_PRIVATE_ROOM:
		_handle_leave_private_room(peer_id, sess)
		return

	if msg_type == ServerProtocolScript.MSG_UPDATE_PRIVATE_RULES:
		_handle_update_private_rules(peer_id, sess, payload)
		return

	if msg_type == ServerProtocolScript.MSG_CREATE_TEAM_ROOM:
		_handle_create_team_room(peer_id, sess, payload)
		return

	if msg_type == ServerProtocolScript.MSG_JOIN_TEAM_ROOM:
		_handle_join_team_room(peer_id, sess, payload)
		return

	if msg_type == ServerProtocolScript.MSG_TEAM_RECONNECT:
		_handle_team_reconnect(peer_id, sess, target_room_id, payload)
		return

	if msg_type == ServerProtocolScript.MSG_JOIN_ROOM:
		var room: MatchRoomScript = get_room(target_room_id)
		if room == null:
			_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Room '%s' not found." % target_room_id)
			return
		var team_id: int = int(payload.get("team_id", -1))
		var player_uid: String = str(payload.get("player_uid", "player_%d" % peer_id))
		var opt_preset: TeamPresetScript = null
		if payload.has("preset") and payload["preset"] is Dictionary:
			opt_preset = ServerProtocolScript.team_preset_from_dict(payload["preset"] as Dictionary)

		var join_res: Dictionary = room.join_player(team_id, player_uid, opt_preset)
		if bool(join_res.get("ok", false)):
			sess.room_id = target_room_id
			sess.team_id = team_id
		elif join_res.has("error_code") and not room.peek_messages(team_id).is_empty():
			# Temporarily bind so the caller receives the room's rejection response if preset failed
			if not room.get_slot(team_id).connected:
				_send_direct_error(peer_id, str(join_res["error_code"]), str(join_res.get("error", "Join failed.")))
			else:
				sess.room_id = target_room_id
				sess.team_id = team_id
		else:
			_send_direct_error(peer_id, str(join_res.get("error_code", ServerProtocolScript.ERR_INVALID_MESSAGE)), str(join_res.get("error", "Join failed.")))
		return

	if msg_type == ServerProtocolScript.MSG_RECONNECT:
		var room_rec: MatchRoomScript = get_room(target_room_id)
		if room_rec == null:
			_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Room '%s' not found." % target_room_id)
			return
		var rec_team: int = int(payload.get("team_id", -1))
		var token: String = str(payload.get("session_token", ""))
		var rec_res: Dictionary = room_rec.handle_reconnect(rec_team, token)
		if bool(rec_res.get("ok", false)):
			# Detach any stale peer bound to the same (room_id, team_id)
			for other_pid_var: Variant in _peers.keys():
				var other_pid: int = int(other_pid_var)
				if other_pid == peer_id:
					continue
				var other_sess: PeerSession = _peers[other_pid] as PeerSession
				if other_sess != null and other_sess.room_id == target_room_id and other_sess.team_id == rec_team:
					other_sess.room_id = ""
					other_sess.team_id = -1
			sess.room_id = target_room_id
			sess.team_id = rec_team
		else:
			_send_direct_error(
				peer_id,
				str(rec_res.get("error_code", ServerProtocolScript.ERR_INVALID_SESSION_TOKEN)),
				"Reconnect rejected."
			)
			# Clear outbox error queued for team_id on room so unauthenticated caller doesn't hijack messages
			room_rec.pop_messages(rec_team)
		return

	if sess.room_id.is_empty() or sess.team_id < 0:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Peer has not joined a room.")
		return

	var active_team_sess: TeamRoomSessionScript = get_team_session(sess.room_id)
	if active_team_sess != null:
		if msg_type == ServerProtocolScript.MSG_LEAVE_PRIVATE_ROOM:
			active_team_sess.handle_peer_disconnect(peer_id)
			sess.room_id = ""
			sess.team_id = -1
			return
		active_team_sess.handle_peer_message(peer_id, msg)
		var peer_info: TeamRoomSessionScript.TeamPeerInfo = active_team_sess.get_peer(peer_id)
		if peer_info != null:
			sess.team_id = peer_info.team_id
		return

	var active_room: MatchRoomScript = get_room(sess.room_id)
	if active_room == null:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Room '%s' no longer exists." % sess.room_id)
		return

	if msg_type == ServerProtocolScript.MSG_LOCK_PRESET and _room_id_to_code.has(sess.room_id):
		var preset_raw: Variant = payload.get("preset", payload)
		if not (preset_raw is Dictionary):
			_send_direct_error(peer_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Invalid preset payload.")
			return
		var parsed_preset: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(preset_raw as Dictionary)
		if parsed_preset == null:
			_send_direct_error(peer_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Could not parse preset.")
			return
		var mirrored: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(parsed_preset, sess.team_id)
		active_room.lock_preset(sess.team_id, mirrored)
		if active_room.room_state == MatchRoomScript.RoomState.LOBBY:
			_broadcast_private_room_state(str(_room_id_to_code[sess.room_id]))
		return

	active_room.handle_client_message(sess.team_id, msg)


# ------------------------------------------------------------------------------
# Private Rooms by Code (Blind Preset Lock, Rules, Leave & Idle Cleanup)
# ------------------------------------------------------------------------------
func _handle_create_private_room(peer_id: int, sess: PeerSession, payload: Dictionary) -> void:
	if not sess.room_id.is_empty():
		_handle_leave_private_room(peer_id, sess)

	var host_uid: String = str(payload.get("player_uid", "player_%d" % peer_id)).strip_edges()
	if host_uid.is_empty():
		host_uid = "player_%d" % peer_id
	var host_name: String = str(payload.get("display_name", "Host")).strip_edges()
	if host_name.is_empty():
		host_name = "Host"
	var rules_var: Variant = payload.get("rules", {})
	var rules_dict: Dictionary = rules_var as Dictionary if rules_var is Dictionary else {}
	var cfg: MatchRoomScript.RoomConfig = _build_private_room_config(rules_dict)

	var code: String = _generate_private_room_code()
	var room_id: String = "priv_%s_%d" % [code, _next_room_seq]
	_next_room_seq += 1

	var room: MatchRoomScript = MatchRoomScript.new(room_id, cfg)
	_rooms[room_id] = room
	_room_id_to_code[room_id] = code
	_private_rooms[code] = {
		"code": code,
		"room_id": room_id,
		"host_uid": host_uid,
		"guest_uid": "",
		"host_name": host_name,
		"guest_name": "",
		"idle_elapsed": 0.0,
	}

	var join_res: Dictionary = room.join_player(SimConstantsScript.TeamSide.LEFT, host_uid, null)
	room.get_slot(SimConstantsScript.TeamSide.LEFT).display_name = host_name
	sess.room_id = room_id
	sess.team_id = SimConstantsScript.TeamSide.LEFT

	_send_direct_message(peer_id, ServerProtocolScript.MSG_PRIVATE_ROOM_CREATED, {
		"code": code,
		"room_id": room_id,
		"team_id": SimConstantsScript.TeamSide.LEFT,
		"session_token": str(join_res.get("session_token", "")),
		"host_name": host_name,
		"config": _room_config_to_dict(cfg),
	}, room_id)
	_broadcast_private_room_state(code)


func _handle_join_private_room(peer_id: int, sess: PeerSession, payload: Dictionary) -> void:
	var code: String = str(payload.get("code", "")).strip_edges().to_upper()
	if code.is_empty() or not _private_rooms.has(code):
		_send_direct_error(peer_id, ServerProtocolScript.ERR_PRIVATE_ROOM_NOT_FOUND, "Sala '%s' não encontrada." % code)
		return

	var rec: Dictionary = _private_rooms[code] as Dictionary
	var room_id: String = str(rec["room_id"])
	var room: MatchRoomScript = get_room(room_id)
	if room == null:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Sala '%s' não existe mais." % room_id)
		return

	var guest_slot: MatchRoomScript.PlayerSlot = room.get_slot(SimConstantsScript.TeamSide.RIGHT)
	if guest_slot.joined and guest_slot.connected:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_PRIVATE_ROOM_FULL, "Sala '%s' está cheia." % code)
		return

	if not sess.room_id.is_empty() and sess.room_id != room_id:
		_handle_leave_private_room(peer_id, sess)

	var guest_uid: String = str(payload.get("player_uid", "player_%d" % peer_id)).strip_edges()
	if guest_uid.is_empty():
		guest_uid = "player_%d" % peer_id
	var guest_name: String = str(payload.get("display_name", "Visitante")).strip_edges()
	if guest_name.is_empty():
		guest_name = "Visitante"

	rec["guest_uid"] = guest_uid
	rec["guest_name"] = guest_name
	rec["idle_elapsed"] = 0.0

	var join_res: Dictionary = room.join_player(SimConstantsScript.TeamSide.RIGHT, guest_uid, null)
	guest_slot.display_name = guest_name
	sess.room_id = room_id
	sess.team_id = SimConstantsScript.TeamSide.RIGHT

	_send_direct_message(peer_id, ServerProtocolScript.MSG_PRIVATE_ROOM_JOINED, {
		"code": code,
		"room_id": room_id,
		"team_id": SimConstantsScript.TeamSide.RIGHT,
		"session_token": str(join_res.get("session_token", "")),
		"host_name": str(rec["host_name"]),
		"guest_name": guest_name,
		"config": _room_config_to_dict(room.config),
	}, room_id)
	_broadcast_private_room_state(code)


func _handle_update_private_rules(peer_id: int, sess: PeerSession, payload: Dictionary) -> void:
	if sess.room_id.is_empty() or not _room_id_to_code.has(sess.room_id):
		_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Não está em uma sala privada.")
		return
	if sess.team_id != SimConstantsScript.TeamSide.LEFT:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_NOT_HOST, "Apenas o host pode alterar as regras.")
		return
	var room: MatchRoomScript = get_room(sess.room_id)
	if room == null or room.room_state != MatchRoomScript.RoomState.LOBBY:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_INVALID_PHASE, "Regras só podem ser alteradas no lobby.")
		return
	if (
		room.get_slot(SimConstantsScript.TeamSide.LEFT).preset_locked
		or room.get_slot(SimConstantsScript.TeamSide.RIGHT).preset_locked
	):
		_send_direct_error(peer_id, ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED, "Regras travadas após confirmação de elenco.")
		return

	var rules_var: Variant = payload.get("rules", payload)
	if not (rules_var is Dictionary):
		_send_direct_error(peer_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Invalid rules payload.")
		return
	room.config = _build_private_room_config(rules_var as Dictionary)
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var s: MatchRoomScript.PlayerSlot = room.get_slot(side)
		s.turn_remaining = room.config.turn_time_seconds
		s.bank_remaining = room.config.bank_time_seconds
		s.penalty_remaining = room.config.penalty_time_seconds
	_broadcast_private_room_state(str(_room_id_to_code[sess.room_id]))


func _handle_leave_private_room(peer_id: int, sess: PeerSession) -> void:
	if sess.room_id.is_empty():
		return
	var rid: String = sess.room_id
	var tid: int = sess.team_id
	var room: MatchRoomScript = get_room(rid)
	sess.room_id = ""
	sess.team_id = -1

	if room == null:
		return

	if not _room_id_to_code.has(rid):
		room.handle_disconnect(tid)
		return

	var code: String = str(_room_id_to_code[rid])
	var rec: Dictionary = _private_rooms.get(code, {}) as Dictionary

	if room.room_state == MatchRoomScript.RoomState.LOBBY:
		if tid == SimConstantsScript.TeamSide.LEFT:
			var guest_sess: PeerSession = _find_peer_for_room_team(rid, SimConstantsScript.TeamSide.RIGHT)
			if guest_sess != null:
				_send_direct_error(guest_sess.peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "O host encerrou a sala.")
				guest_sess.room_id = ""
				guest_sess.team_id = -1
			remove_room(rid)
		else:
			var g_slot: MatchRoomScript.PlayerSlot = room.get_slot(SimConstantsScript.TeamSide.RIGHT)
			g_slot.joined = false
			g_slot.connected = false
			g_slot.player_uid = ""
			g_slot.display_name = ""
			g_slot.session_token = ""
			g_slot.preset = null
			g_slot.preset_locked = false
			if not rec.is_empty():
				rec["guest_uid"] = ""
				rec["guest_name"] = ""
			_broadcast_private_room_state(code)
	else:
		room.handle_disconnect(tid)


func _broadcast_private_room_state(code: String) -> void:
	if not _private_rooms.has(code):
		return
	var rec: Dictionary = _private_rooms[code] as Dictionary
	var rid: String = str(rec["room_id"])
	var room: MatchRoomScript = get_room(rid)
	if room == null:
		return
	var l_slot: MatchRoomScript.PlayerSlot = room.get_slot(SimConstantsScript.TeamSide.LEFT)
	var r_slot: MatchRoomScript.PlayerSlot = room.get_slot(SimConstantsScript.TeamSide.RIGHT)
	# Strictly zero opponent preset / roster / club / skill leak prior to kickoff
	var state_payload: Dictionary = {
		"code": code,
		"room_id": rid,
		"room_state": room.room_state,
		"host_name": str(rec["host_name"]),
		"guest_name": str(rec["guest_name"]),
		"host_joined": l_slot.joined and l_slot.connected,
		"guest_joined": r_slot.joined and r_slot.connected,
		"host_locked": l_slot.preset_locked,
		"guest_locked": r_slot.preset_locked,
		"config": _room_config_to_dict(room.config),
	}
	room._broadcast(ServerProtocolScript.MSG_PRIVATE_ROOM_STATE, state_payload)


func _cleanup_idle_private_rooms(delta: float) -> void:
	var to_remove: Array[String] = []
	for code_var: Variant in _private_rooms.keys():
		var code: String = str(code_var)
		var rec: Dictionary = _private_rooms[code] as Dictionary
		var rid: String = str(rec["room_id"])
		var room: MatchRoomScript = get_room(rid)
		if room == null:
			to_remove.append(rid)
			continue
		var any_connected: bool = (
			room.get_slot(SimConstantsScript.TeamSide.LEFT).connected
			or room.get_slot(SimConstantsScript.TeamSide.RIGHT).connected
		)
		if not any_connected and (
			room.room_state == MatchRoomScript.RoomState.LOBBY
			or room.room_state == MatchRoomScript.RoomState.FINISHED
		):
			rec["idle_elapsed"] = float(rec.get("idle_elapsed", 0.0)) + delta
			if float(rec["idle_elapsed"]) >= IDLE_ROOM_TIMEOUT_SEC:
				to_remove.append(rid)
		else:
			rec["idle_elapsed"] = 0.0

	for rid_drop: String in to_remove:
		remove_room(rid_drop)


func _generate_private_room_code() -> String:
	for _attempt: int in range(64):
		var chars: PackedStringArray = []
		for _i: int in range(PRIVATE_CODE_LEN):
			var idx: int = _code_rng.randi_range(0, PRIVATE_CODE_ALPHABET.length() - 1)
			chars.append(PRIVATE_CODE_ALPHABET.substr(idx, 1))
		var code: String = "".join(chars)
		if not _private_rooms.has(code):
			return code
	return "PV%04d" % (_next_room_seq % 10000)


static func _build_private_room_config(rules: Dictionary) -> MatchRoomScript.RoomConfig:
	var cfg: MatchRoomScript.RoomConfig = MatchRoomScript.RoomConfig.new()
	cfg.ranked_mode = false
	cfg.sync_playback_window = true
	if rules.has("turns_per_half"):
		cfg.turns_per_half = clampi(int(rules["turns_per_half"]), 1, 50)
	if rules.has("turn_time_seconds"):
		cfg.turn_time_seconds = clampf(float(rules["turn_time_seconds"]), 5.0, 300.0)
	if rules.has("bank_time_seconds"):
		cfg.bank_time_seconds = clampf(float(rules["bank_time_seconds"]), 0.0, 300.0)
	if rules.has("tiebreaker_mode"):
		var tb: String = str(rules["tiebreaker_mode"])
		if tb in ["ranked", "draw", "golden_goal", "tactical_penalties", "auto_penalties"]:
			cfg.tiebreaker_mode = tb
	if rules.has("golden_goal_turns"):
		cfg.golden_goal_turns = clampi(int(rules["golden_goal_turns"]), 1, 10)
	if rules.has("clocks_enabled"):
		cfg.clocks_enabled = bool(rules["clocks_enabled"])
	if rules.has("afk_enabled"):
		cfg.afk_enabled = bool(rules["afk_enabled"])
	else:
		cfg.afk_enabled = cfg.clocks_enabled
	return cfg


static func _room_config_to_dict(cfg: MatchRoomScript.RoomConfig) -> Dictionary:
	if cfg == null:
		return {}
	return {
		"turns_per_half": cfg.turns_per_half,
		"turn_time_seconds": cfg.turn_time_seconds,
		"bank_time_seconds": cfg.bank_time_seconds,
		"tiebreaker_mode": cfg.tiebreaker_mode,
		"golden_goal_turns": cfg.golden_goal_turns,
		"ranked_mode": cfg.ranked_mode,
		"clocks_enabled": cfg.clocks_enabled,
		"afk_enabled": cfg.afk_enabled,
		"sync_playback_window": cfg.sync_playback_window,
	}


func _handle_create_team_room(peer_id: int, sess: PeerSession, payload: Dictionary) -> void:
	if not sess.room_id.is_empty():
		var old_ts: TeamRoomSessionScript = get_team_session(sess.room_id)
		if old_ts != null:
			old_ts.handle_peer_disconnect(peer_id)
		else:
			_handle_leave_private_room(peer_id, sess)

	var host_uid: String = str(payload.get("player_uid", "player_%d" % peer_id)).strip_edges()
	var host_name: String = str(payload.get("display_name", "Capitão")).strip_edges()
	var rules_var: Variant = payload.get("rules", {})
	var rules_dict: Dictionary = rules_var as Dictionary if rules_var is Dictionary else {}
	var shared_gk: bool = bool(payload.get("shared_gk_on_five", false))
	var cfg: MatchRoomScript.RoomConfig = _build_private_room_config(rules_dict)

	var code: String = _generate_private_room_code()
	var room_id: String = "coop_%s_%d" % [code, _next_room_seq]
	_next_room_seq += 1

	var t_sess: TeamRoomSessionScript = TeamRoomSessionScript.new(room_id, code, cfg)
	_team_sessions[room_id] = t_sess
	_team_code_to_room_id[code] = room_id

	var add_res: Dictionary = t_sess.add_peer(peer_id, host_uid, host_name, SimConstantsScript.TeamSide.LEFT, shared_gk)
	sess.room_id = room_id
	sess.team_id = int(add_res.get("team_id", SimConstantsScript.TeamSide.LEFT))

	_send_direct_message(peer_id, ServerProtocolScript.MSG_TEAM_ROOM_CREATED, {
		"mode": TeamRoomSessionScript.MODE_TEAM_COOP,
		"code": code,
		"room_id": room_id,
		"peer_id": peer_id,
		"team_id": sess.team_id,
		"session_token": str(add_res.get("session_token", "")),
		"config": _room_config_to_dict(cfg),
	}, room_id)


func _handle_join_team_room(peer_id: int, sess: PeerSession, payload: Dictionary) -> void:
	var code: String = str(payload.get("code", "")).strip_edges().to_upper()
	if code.is_empty() or not _team_code_to_room_id.has(code):
		_send_direct_error(peer_id, ServerProtocolScript.ERR_PRIVATE_ROOM_NOT_FOUND, "Sala de equipes '%s' não encontrada." % code)
		return
	var room_id: String = str(_team_code_to_room_id[code])
	var t_sess: TeamRoomSessionScript = get_team_session(room_id)
	if t_sess == null:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Sala '%s' não existe mais." % room_id)
		return

	var uid: String = str(payload.get("player_uid", "player_%d" % peer_id)).strip_edges()
	var dname: String = str(payload.get("display_name", "Aliado")).strip_edges()
	var pref_team: int = int(payload.get("team_id", -1))

	var add_res: Dictionary = t_sess.add_peer(peer_id, uid, dname, pref_team)
	if not bool(add_res.get("ok", false)):
		_send_direct_error(peer_id, str(add_res.get("error_code", ServerProtocolScript.ERR_TEAM_FULL)), str(add_res.get("error", "Falha ao entrar na sala.")))
		return

	sess.room_id = room_id
	sess.team_id = int(add_res.get("team_id", SimConstantsScript.TeamSide.LEFT))
	_send_direct_message(peer_id, ServerProtocolScript.MSG_TEAM_ROOM_JOINED, {
		"mode": TeamRoomSessionScript.MODE_TEAM_COOP,
		"code": code,
		"room_id": room_id,
		"peer_id": peer_id,
		"team_id": sess.team_id,
		"session_token": str(add_res.get("session_token", "")),
		"config": _room_config_to_dict(t_sess.core_room.config),
	}, room_id)


func _handle_team_reconnect(peer_id: int, sess: PeerSession, target_room_id: String, payload: Dictionary) -> void:
	var t_sess: TeamRoomSessionScript = get_team_session(target_room_id)
	if t_sess == null:
		_send_direct_error(peer_id, ServerProtocolScript.ERR_ROOM_NOT_FOUND, "Sala de equipes '%s' não encontrada." % target_room_id)
		return
	var token: String = str(payload.get("session_token", ""))
	var rec_res: Dictionary = t_sess.handle_peer_reconnect(peer_id, token)
	if not bool(rec_res.get("ok", false)):
		_send_direct_error(peer_id, str(rec_res.get("error_code", ServerProtocolScript.ERR_INVALID_SESSION_TOKEN)), "Reconexão rejeitada.")
		return
	sess.room_id = target_room_id
	sess.team_id = int(rec_res.get("team_id", SimConstantsScript.TeamSide.LEFT))


func _flush_all_rooms() -> void:
	for rid_var: Variant in _rooms.keys():
		var rid: String = str(rid_var)
		var room: MatchRoomScript = _rooms[rid] as MatchRoomScript
		if room == null:
			continue
		for team_id: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
			var msgs: Array[Dictionary] = room.pop_messages(team_id)
			if msgs.is_empty():
				continue
			var target_sess: PeerSession = _find_peer_for_room_team(rid, team_id)
			if target_sess == null:
				continue
			for m: Dictionary in msgs:
				_deliver_to_session(target_sess, m)

	for ts_rid_var: Variant in _team_sessions.keys():
		var t_sess: TeamRoomSessionScript = _team_sessions[ts_rid_var] as TeamRoomSessionScript
		if t_sess == null:
			continue
		for pid_var: Variant in _peers.keys():
			var pid: int = int(pid_var)
			var p_sess: PeerSession = _peers[pid] as PeerSession
			if p_sess == null or p_sess.room_id != t_sess.room_id:
				continue
			var t_msgs: Array[Dictionary] = t_sess.pop_peer_messages(pid)
			for tm: Dictionary in t_msgs:
				_deliver_to_session(p_sess, tm)


func _find_peer_for_room_team(p_room_id: String, p_team_id: int) -> PeerSession:
	for pid_var: Variant in _peers.keys():
		var sess: PeerSession = _peers[pid_var] as PeerSession
		if sess != null and sess.room_id == p_room_id and sess.team_id == p_team_id:
			return sess
	return null


func _deliver_to_session(sess: PeerSession, msg: Dictionary) -> void:
	if sess.is_virtual:
		sess.virtual_outbox.append(msg)
	elif sess.ws != null and sess.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		sess.ws.send_text(JSON.stringify(msg))


func _send_direct_message(
	peer_id: int,
	msg_type: String,
	payload: Dictionary,
	p_room_id: String = ""
) -> void:
	var sess: PeerSession = _peers.get(peer_id, null) as PeerSession
	if sess == null:
		return
	var rid: String = sess.room_id if p_room_id.is_empty() else p_room_id
	var msg: Dictionary = ServerProtocolScript.make_message(msg_type, payload, rid, 0)
	_deliver_to_session(sess, msg)


func _send_direct_error(peer_id: int, error_code: String, error_msg: String) -> void:
	var sess: PeerSession = _peers.get(peer_id, null) as PeerSession
	if sess == null:
		return
	var msg: Dictionary = ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_ERROR,
		{"error_code": error_code, "error": error_msg},
		sess.room_id,
		0
	)
	_deliver_to_session(sess, msg)
