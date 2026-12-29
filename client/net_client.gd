class_name NetClient
extends Node

## Authoritative WebSocket/WSS client wrapper (strictly WebSocketPeer)
## featuring outgoing handshake queue, ping/pong latency tracking, and automatic
## 60-second session-token reconnection with exponential backoff.

signal connected()
signal disconnected(reason: String, will_retry: bool)
signal message_received(msg: Dictionary)
signal connection_error(message: String)
signal latency_updated(ms: int)
signal reconnecting(attempt: int, seconds_remaining: float)

const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const WebPlatformBridgeScript: GDScript = preload("res://client/web_platform_bridge.gd")

const WS_BUFFER_SIZE_BYTES: int = 4 * 1024 * 1024
const HEARTBEAT_INTERVAL_SEC: float = 5.0
const RECONNECT_WINDOW_SEC: float = 60.0
const CONNECT_TIMEOUT_LOCAL_SEC: float = 2.0
const CONNECT_TIMEOUT_REMOTE_SEC: float = 8.0

var _ws: WebSocketPeer = null
var _target_url: String = ""
var _was_open: bool = false
var _manual_close: bool = false
var _out_queue: Array[Dictionary] = []

var _heartbeat_accum: float = 0.0
var _latency_ms: int = 0

var _reconnect_room_id: String = ""
var _reconnect_team_id: int = -1
var _reconnect_token: String = ""
var _reconnect_pending: bool = false
var _reconnect_attempt: int = 0
var _reconnect_wait_timer: float = 0.0
var _disconnected_elapsed: float = 0.0
var _connect_elapsed: float = 0.0
var _is_reconnecting_socket: bool = false
var _local_fallback_server: RefCounted = null
var _local_server: RefCounted = null
var _local_peer_id: int = -1


func _process(delta: float) -> void:
	poll(delta)


func _exit_tree() -> void:
	disconnect_from_server(false)


func get_target_url() -> String:
	return _target_url


func get_latency_ms() -> int:
	return _latency_ms


func is_socket_open() -> bool:
	if _local_server != null and _local_peer_id > 0:
		return bool(_local_server.call("is_listening"))
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_connecting_or_open() -> bool:
	if _local_server != null and _local_peer_id > 0:
		return bool(_local_server.call("is_listening"))
	if _ws == null:
		return false
	var st: WebSocketPeer.State = _ws.get_ready_state()
	return st == WebSocketPeer.STATE_CONNECTING or st == WebSocketPeer.STATE_OPEN


func is_auto_reconnecting() -> bool:
	return _reconnect_pending


func set_reconnect_session(p_room_id: String, p_team_id: int, p_session_token: String) -> void:
	_reconnect_room_id = p_room_id
	_reconnect_team_id = p_team_id
	_reconnect_token = p_session_token


func clear_reconnect_session() -> void:
	_reconnect_room_id = ""
	_reconnect_team_id = -1
	_reconnect_token = ""
	_reconnect_pending = false
	_reconnect_attempt = 0
	_reconnect_wait_timer = 0.0
	_disconnected_elapsed = 0.0
	_is_reconnecting_socket = false


func connect_to_server(
	raw_url: String,
	is_reconnect_attempt: bool = false,
	local_fallback_server: RefCounted = null
) -> Dictionary:
	var norm: Dictionary = WebPlatformBridgeScript.normalize_websocket_url(
		raw_url,
		OS.has_feature("web")
	)
	if not bool(norm.get("ok", false)):
		var err_code: String = str(norm.get("error_code", "ERR_INVALID_WS_URL"))
		connection_error.emit("URL WebSocket inválida (%s)." % err_code)
		return norm

	var url: String = str(norm["url"])
	_disconnect_local_peer()
	_target_url = url
	_manual_close = false
	_was_open = false
	_heartbeat_accum = 0.0
	_connect_elapsed = 0.0
	_is_reconnecting_socket = is_reconnect_attempt
	_local_fallback_server = local_fallback_server

	if _ws != null:
		_ws.close()
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = WS_BUFFER_SIZE_BYTES
	_ws.outbound_buffer_size = WS_BUFFER_SIZE_BYTES
	var tls_opts: TLSOptions = TLSOptions.client() if (url.to_lower().begins_with("wss://") and not OS.has_feature("web")) else null
	var err: Error = _ws.connect_to_url(url, tls_opts)
	if err != OK:
		_ws = null
		if _local_fallback_server != null and bool(_local_fallback_server.call("is_listening")):
			_attach_to_local_fallback_server()
			return {"ok": true, "url": url, "transport": "local_host_bridge"}
		connection_error.emit("Não foi possível iniciar conexão WebSocket (erro %d)." % int(err))
		return {"ok": false, "error_code": "ERR_CONNECT_FAILED", "error": err}

	return {"ok": true, "url": url}


func disconnect_from_server(clear_session: bool = true) -> void:
	_manual_close = true
	_was_open = false
	_connect_elapsed = 0.0
	_out_queue.clear()
	_reconnect_pending = false
	_reconnect_wait_timer = 0.0
	_disconnect_local_peer()
	if clear_session:
		clear_reconnect_session()
	if _ws != null:
		_ws.close()
		_ws = null


func send_message(
	msg_type: String,
	payload: Dictionary = {},
	room_id: String = ""
) -> bool:
	var msg: Dictionary = ServerProtocolScript.make_message(msg_type, payload, room_id, 0)
	if _local_server != null and _local_peer_id > 0:
		if not bool(_local_server.call("is_listening")):
			return false
		_local_server.call("send_virtual_message", _local_peer_id, msg)
		return true
	if is_socket_open():
		var err: Error = _ws.send_text(JSON.stringify(msg))
		return err == OK
	if is_connecting_or_open() or _reconnect_pending:
		_out_queue.append(msg)
		return true
	return false


func poll(delta: float) -> void:
	if _reconnect_pending:
		_disconnected_elapsed += maxf(0.0, delta)
		if _disconnected_elapsed >= RECONNECT_WINDOW_SEC:
			_reconnect_pending = false
			clear_reconnect_session()
			disconnected.emit("Janela de reconexão (60s) expirada.", false)
			return
		_reconnect_wait_timer -= maxf(0.0, delta)
		if _reconnect_wait_timer <= 0.0:
			_reconnect_pending = false
			_reconnect_attempt += 1
			reconnecting.emit(_reconnect_attempt, maxf(0.0, RECONNECT_WINDOW_SEC - _disconnected_elapsed))
			var retry_res: Dictionary = connect_to_server(_target_url, true)
			if not bool(retry_res.get("ok", false)):
				_schedule_reconnect()
		return

	if _local_server != null and _local_peer_id > 0:
		if not bool(_local_server.call("is_listening")):
			_disconnect_local_peer()
			_was_open = false
			disconnected.emit("Servidor local encerrado.", false)
			return
		var local_msgs: Array = _local_server.call("pop_virtual_messages", _local_peer_id) as Array
		for raw_msg: Variant in local_msgs:
			if raw_msg is Dictionary:
				var lm: Dictionary = raw_msg as Dictionary
				if str(lm.get("type", "")) == ServerProtocolScript.MSG_PONG:
					var lp_d: Dictionary = lm.get("payload", {}) as Dictionary
					var lsent_ms: int = int(lp_d.get("client_time", 0))
					if lsent_ms > 0:
						_latency_ms = maxi(0, Time.get_ticks_msec() - lsent_ms)
						latency_updated.emit(_latency_ms)
				message_received.emit(lm)
		return

	if _ws == null:
		return

	_ws.poll()
	var st: WebSocketPeer.State = _ws.get_ready_state()

	if st == WebSocketPeer.STATE_CONNECTING and not _was_open:
		_connect_elapsed += maxf(0.0, delta)
		var limit: float = CONNECT_TIMEOUT_LOCAL_SEC if _local_fallback_server != null else CONNECT_TIMEOUT_REMOTE_SEC
		if _connect_elapsed >= limit:
			_ws.close()
			_ws = null
			_connect_elapsed = 0.0
			if not _manual_close and _local_fallback_server != null and bool(_local_fallback_server.call("is_listening")):
				_attach_to_local_fallback_server()
				return
			_local_fallback_server = null
			var timeout_reason: String = "Tempo esgotado ao conectar em %s (%.0fs)." % [_target_url, limit]
			var can_retry_timeout: bool = (not _manual_close and not _reconnect_token.is_empty() and not _target_url.is_empty())
			_was_open = false
			if can_retry_timeout:
				_schedule_reconnect()
				disconnected.emit(timeout_reason, true)
			else:
				disconnected.emit(timeout_reason, false)
			return

	if st == WebSocketPeer.STATE_OPEN:
		_connect_elapsed = 0.0
		if not _was_open:
			_was_open = true
			_reconnect_attempt = 0
			_disconnected_elapsed = 0.0
			_heartbeat_accum = 0.0
			if _is_reconnecting_socket and not _reconnect_token.is_empty():
				_is_reconnecting_socket = false
				var rec_msg: Dictionary = ServerProtocolScript.make_message(
					ServerProtocolScript.MSG_RECONNECT,
					{
						"team_id": _reconnect_team_id,
						"session_token": _reconnect_token,
					},
					_reconnect_room_id,
					0
				)
				_ws.send_text(JSON.stringify(rec_msg))
			connected.emit()
			_flush_out_queue()

		while _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _ws.get_available_packet_count() > 0:
			var raw: PackedByteArray = _ws.get_packet()
			var text: String = raw.get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				var msg: Dictionary = parsed as Dictionary
				if str(msg.get("type", "")) == ServerProtocolScript.MSG_PONG:
					var p_d: Dictionary = msg.get("payload", {}) as Dictionary
					var sent_ms: int = int(p_d.get("client_time", 0))
					if sent_ms > 0:
						_latency_ms = maxi(0, Time.get_ticks_msec() - sent_ms)
						latency_updated.emit(_latency_ms)
				message_received.emit(msg)

		_heartbeat_accum += maxf(0.0, delta)
		if _heartbeat_accum >= HEARTBEAT_INTERVAL_SEC:
			_heartbeat_accum = 0.0
			send_message(ServerProtocolScript.MSG_PING, {"client_time": Time.get_ticks_msec()})

	elif st == WebSocketPeer.STATE_CLOSED:
		var close_code: int = _ws.get_close_code()
		var close_reason: String = _ws.get_close_reason()
		var was_open: bool = _was_open
		var target_url: String = _target_url
		_ws = null
		if not was_open and not _manual_close and _local_fallback_server != null and bool(_local_fallback_server.call("is_listening")):
			_attach_to_local_fallback_server()
			return
		_local_fallback_server = null
		var reason: String = ""
		if not was_open:
			var host: String = _extract_host_from_ws_url(target_url)
			if not host.is_empty() and not host.is_valid_ip_address() and host.to_lower() != "localhost" and not OS.has_feature("web") and IP.resolve_hostname(host).is_empty():
				reason = "Domínio %s não encontrado no DNS (túnel expirado ou fora do ar). Peça um novo convite." % host
			elif close_reason.is_empty():
				reason = "Falha ao conectar em %s (código %d)." % [target_url, close_code]
			else:
				reason = "Falha ao conectar em %s: %s (código %d)." % [target_url, close_reason, close_code]
		elif close_reason.is_empty():
			if close_code > 0 and close_code != 1000:
				reason = "Conexão encerrada (código %d)." % close_code
			else:
				reason = "Conexão encerrada."
		else:
			reason = close_reason
		var can_retry: bool = (not _manual_close and not _reconnect_token.is_empty() and not _target_url.is_empty())
		_was_open = false
		if can_retry:
			_schedule_reconnect()
			disconnected.emit(reason, true)
		else:
			disconnected.emit(reason, false)


func _attach_to_local_fallback_server() -> bool:
	if _local_fallback_server == null or not bool(_local_fallback_server.call("is_listening")):
		return false
	_local_peer_id = int(_local_fallback_server.call("register_virtual_peer"))
	_local_server = _local_fallback_server
	_local_fallback_server = null
	_ws = null
	_was_open = true
	_manual_close = false
	_connect_elapsed = 0.0
	_reconnect_attempt = 0
	_disconnected_elapsed = 0.0
	_heartbeat_accum = 0.0
	connected.emit()
	_flush_out_queue()
	return true


func _disconnect_local_peer() -> void:
	if _local_server != null and _local_peer_id > 0:
		_local_server.call("disconnect_virtual_peer", _local_peer_id)
	_local_server = null
	_local_fallback_server = null
	_local_peer_id = -1


func _flush_out_queue() -> void:
	if _local_server != null and _local_peer_id > 0:
		var local_pending: Array[Dictionary] = _out_queue.duplicate()
		_out_queue.clear()
		for lmsg: Dictionary in local_pending:
			_local_server.call("send_virtual_message", _local_peer_id, lmsg)
		return
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var pending: Array[Dictionary] = _out_queue.duplicate()
	_out_queue.clear()
	for msg: Dictionary in pending:
		_ws.send_text(JSON.stringify(msg))


static func _extract_host_from_ws_url(ws_url: String) -> String:
	var s: String = ws_url.strip_edges()
	var lower: String = s.to_lower()
	if lower.begins_with("wss://"):
		s = s.substr(6)
	elif lower.begins_with("ws://"):
		s = s.substr(5)
	var slash_idx: int = s.find("/")
	if slash_idx >= 0:
		s = s.substr(0, slash_idx)
	var hash_idx: int = s.find("#")
	if hash_idx >= 0:
		s = s.substr(0, hash_idx)
	if s.begins_with("["):
		var close_br: int = s.find("]")
		if close_br >= 0:
			return s.substr(1, close_br - 1)
		return s
	var colon_idx: int = s.rfind(":")
	if colon_idx >= 0:
		s = s.substr(0, colon_idx)
	return s.strip_edges()


func _schedule_reconnect() -> void:
	var backoff_steps: Array[float] = [1.0, 2.0, 3.0, 5.0]
	var idx: int = clampi(_reconnect_attempt, 0, backoff_steps.size() - 1)
	_reconnect_wait_timer = backoff_steps[idx]
	_reconnect_pending = true
