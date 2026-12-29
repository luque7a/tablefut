class_name LocalHostManager
extends Node

## Coordinates an in-process WsServer on Desktop plus optional CloudflaredTunnel
## so a player can host online private rooms straight from their PC with zero port forwarding.

signal host_ready(local_ws_url: String, public_ws_url: String)
signal host_failed(reason: String)

const WsServerScript: GDScript = preload("res://server/ws_server.gd")
const CloudflaredTunnelScript: GDScript = preload("res://client/cloudflared_tunnel.gd")

const DEFAULT_PORT: int = 7777
const PORT_SCAN_COUNT: int = 16

var ws_server: WsServerScript = null
var tunnel: CloudflaredTunnelScript = null
var active_port: int = 0
var local_ws_url: String = ""
var public_ws_url: String = ""
var _using_tunnel: bool = false


func _ready() -> void:
	tunnel = CloudflaredTunnelScript.new()
	tunnel.name = "CloudflaredTunnel"
	add_child(tunnel)
	tunnel.tunnel_ready.connect(_on_tunnel_ready)
	tunnel.tunnel_failed.connect(_on_tunnel_failed)


func _process(delta: float) -> void:
	if ws_server != null and ws_server.is_listening():
		ws_server.poll(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop_host()


func _exit_tree() -> void:
	stop_host()


func ensure_tunnel() -> CloudflaredTunnelScript:
	if tunnel == null:
		tunnel = CloudflaredTunnelScript.new()
		tunnel.name = "CloudflaredTunnel"
		add_child(tunnel)
		tunnel.tunnel_ready.connect(_on_tunnel_ready)
		tunnel.tunnel_failed.connect(_on_tunnel_failed)
	return tunnel


func is_hosting() -> bool:
	return ws_server != null and ws_server.is_listening()


func start_host(
	use_tunnel: bool = true,
	bind_lan: bool = false,
	preferred_port: int = DEFAULT_PORT
) -> Dictionary:
	stop_host()
	ensure_tunnel()

	if OS.has_feature("web"):
		return {"ok": false, "error": "Hospedagem local disponível apenas na versão Desktop."}

	_using_tunnel = use_tunnel
	var bind_addr: String = "0.0.0.0" if (bind_lan and not use_tunnel) else "127.0.0.1"
	ws_server = WsServerScript.new()

	var bound_port: int = 0
	var last_err: Error = FAILED
	for offset: int in range(PORT_SCAN_COUNT):
		var candidate: int = preferred_port + offset
		var err: Error = ws_server.start(candidate, bind_addr, null)
		if err == OK:
			bound_port = candidate
			break
		last_err = err

	if bound_port <= 0:
		ws_server = null
		var msg: String = "Nenhuma porta livre encontrada (%d–%d, err=%d)." % [preferred_port, preferred_port + PORT_SCAN_COUNT - 1, int(last_err)]
		host_failed.emit(msg)
		return {"ok": false, "error": msg}

	active_port = bound_port
	local_ws_url = "ws://127.0.0.1:%d" % active_port

	if use_tunnel:
		var t_res: Dictionary = tunnel.start_tunnel(active_port)
		if not bool(t_res.get("ok", false)):
			var err_msg: String = str(t_res.get("error", "Falha ao iniciar túnel cloudflared."))
			stop_host()
			host_failed.emit(err_msg)
			return {"ok": false, "error": err_msg}
		return {"ok": true, "local_ws_url": local_ws_url, "waiting_tunnel": true, "port": active_port}

	public_ws_url = _detect_lan_ws_url(active_port) if bind_lan else local_ws_url
	host_ready.emit(local_ws_url, public_ws_url)
	return {"ok": true, "local_ws_url": local_ws_url, "public_ws_url": public_ws_url, "waiting_tunnel": false, "port": active_port}


func stop_host() -> void:
	if tunnel != null:
		tunnel.stop_tunnel()
	if ws_server != null:
		ws_server.stop()
		ws_server = null
	active_port = 0
	local_ws_url = ""
	public_ws_url = ""
	_using_tunnel = false


func _on_tunnel_ready(wss_url: String) -> void:
	public_ws_url = wss_url
	host_ready.emit(local_ws_url, public_ws_url)


func _on_tunnel_failed(reason: String) -> void:
	if _using_tunnel:
		stop_host()
	host_failed.emit(reason)


static func _detect_lan_ws_url(port: int) -> String:
	var addrs: PackedStringArray = IP.get_local_addresses()
	for ip: String in addrs:
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			return "ws://%s:%d" % [ip, port]
	return "ws://127.0.0.1:%d" % port
