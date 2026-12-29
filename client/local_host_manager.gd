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
	preferred_port: int = DEFAULT_PORT,
	prefer_vpn: bool = false
) -> Dictionary:
	stop_host()
	ensure_tunnel()

	if OS.has_feature("web"):
		return {"ok": false, "error": "Hospedagem local disponível apenas na versão Desktop."}

	_using_tunnel = use_tunnel
	var bind_addr: String = "0.0.0.0" if ((bind_lan or prefer_vpn) and not use_tunnel) else "127.0.0.1"
	ws_server = WsServerScript.new()

	var bound_port: int = 0
	var last_err: Error = FAILED
	for offset: int in range(PORT_SCAN_COUNT):
		var candidate: int = preferred_port + offset
		if not _is_port_truly_free(candidate):
			last_err = ERR_ALREADY_IN_USE
			continue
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

	if prefer_vpn:
		var vpn_url: String = detect_vpn_ws_url(active_port)
		if vpn_url.is_empty():
			var vpn_err: String = "Nenhuma VPN ativa detectada (Radmin VPN / Tailscale / Hamachi). Conecte-se à VPN ou use Túnel WSS / LAN."
			stop_host()
			host_failed.emit(vpn_err)
			return {"ok": false, "error": vpn_err}
		public_ws_url = vpn_url
		host_ready.emit(local_ws_url, public_ws_url)
		return {"ok": true, "local_ws_url": local_ws_url, "public_ws_url": public_ws_url, "waiting_tunnel": false, "port": active_port}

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


static func _is_port_truly_free(port: int) -> bool:
	var p_lo: TCPServer = TCPServer.new()
	if p_lo.listen(port, "127.0.0.1") != OK:
		return false
	p_lo.stop()
	var p_any: TCPServer = TCPServer.new()
	if p_any.listen(port, "0.0.0.0") != OK:
		return false
	p_any.stop()
	return true


static func is_private_or_vpn_ipv4(ip: String) -> bool:
	var parts: PackedStringArray = ip.split(".")
	if parts.size() != 4:
		return false
	for part: String in parts:
		if not part.is_valid_int():
			return false
	var a: int = int(parts[0])
	var b: int = int(parts[1])
	var c: int = int(parts[2])
	var d: int = int(parts[3])
	if a < 0 or a > 255 or b < 0 or b > 255 or c < 0 or c > 255 or d < 0 or d > 255:
		return false
	if a == 192 and b == 168:
		return true
	if a == 10:
		return true
	if a == 172 and b >= 16 and b <= 31:
		return true
	if a == 26: # Radmin VPN
		return true
	if a == 25: # Hamachi
		return true
	if a == 100 and b >= 64 and b <= 127: # Tailscale / CGNAT
		return true
	return false


static func detect_vpn_ws_url(port: int) -> String:
	var addrs: PackedStringArray = IP.get_local_addresses()
	for ip: String in addrs:
		if not is_private_or_vpn_ipv4(ip):
			continue
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			continue
		return "ws://%s:%d" % [ip, port]
	return ""


static func detect_all_lan_ws_urls(port: int) -> Array[String]:
	var lan_urls: Array[String] = []
	var vpn_urls: Array[String] = []
	var addrs: PackedStringArray = IP.get_local_addresses()
	for ip: String in addrs:
		if not is_private_or_vpn_ipv4(ip):
			continue
		var url: String = "ws://%s:%d" % [ip, port]
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			if not lan_urls.has(url):
				lan_urls.append(url)
		else:
			if not vpn_urls.has(url):
				vpn_urls.append(url)
	var out: Array[String] = []
	out.append_array(lan_urls)
	out.append_array(vpn_urls)
	return out


static func _detect_lan_ws_url(port: int) -> String:
	var all_urls: Array[String] = detect_all_lan_ws_urls(port)
	if not all_urls.is_empty():
		return all_urls[0]
	return "ws://127.0.0.1:%d" % port
