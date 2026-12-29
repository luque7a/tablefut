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
var _is_reconnecting_socket: bool = false


func _process(delta: float) -> void:
	poll(delta)


func _exit_tree() -> void:
	disconnect_from_server(false)


func get_target_url() -> String:
	return _target_url


func get_latency_ms() -> int:
	return _latency_ms


func is_socket_open() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_connecting_or_open() -> bool:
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


func connect_to_server(raw_url: String, is_reconnect_attempt: bool = false) -> Dictionary:
	var norm: Dictionary = WebPlatformBridgeScript.normalize_websocket_url(
		raw_url,
		OS.has_feature("web")
	)
	if not bool(norm.get("ok", false)):
		var err_code: String = str(norm.get("error_code", "ERR_INVALID_WS_URL"))
		connection_error.emit("URL WebSocket inválida (%s)." % err_code)
		return norm

	var url: String = str(norm["url"])
	_target_url = url
	_manual_close = false
	_was_open = false
	_heartbeat_accum = 0.0
	_is_reconnecting_socket = is_reconnect_attempt

	if _ws != null:
		_ws.close()
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = WS_BUFFER_SIZE_BYTES
	_ws.outbound_buffer_size = WS_BUFFER_SIZE_BYTES
	var err: Error = _ws.connect_to_url(url)
	if err != OK:
		_ws = null
		connection_error.emit("Não foi possível iniciar conexão WebSocket (erro %d)." % int(err))
		return {"ok": false, "error_code": "ERR_CONNECT_FAILED", "error": err}

	return {"ok": true, "url": url}


func disconnect_from_server(clear_session: bool = true) -> void:
	_manual_close = true
	_was_open = false
	_out_queue.clear()
	_reconnect_pending = false
	_reconnect_wait_timer = 0.0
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

	if _ws == null:
		return

	_ws.poll()
	var st: WebSocketPeer.State = _ws.get_ready_state()

	if st == WebSocketPeer.STATE_OPEN:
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
		var reason: String = _ws.get_close_reason()
		if reason.is_empty():
			reason = "Conexão encerrada."
		_ws = null
		var can_retry: bool = (not _manual_close and not _reconnect_token.is_empty() and not _target_url.is_empty())
		_was_open = false
		if can_retry:
			_schedule_reconnect()
			disconnected.emit(reason, true)
		else:
			disconnected.emit(reason, false)


func _flush_out_queue() -> void:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var pending: Array[Dictionary] = _out_queue.duplicate()
	_out_queue.clear()
	for msg: Dictionary in pending:
		_ws.send_text(JSON.stringify(msg))


func _schedule_reconnect() -> void:
	var backoff_steps: Array[float] = [1.0, 2.0, 3.0, 5.0]
	var idx: int = clampi(_reconnect_attempt, 0, backoff_steps.size() - 1)
	_reconnect_wait_timer = backoff_steps[idx]
	_reconnect_pending = true
