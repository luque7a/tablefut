extends SceneTree

## Headless dedicated authoritative WebSocket/WSS server entrypoint
## for Projeto Tabletop Soccer.
## Usage:
##   godot --headless --path . -s res://server/dedicated_server.gd -- \
##     --port=7777 --bind=0.0.0.0 [--tls-cert=...] [--tls-key=...] [--data-dir=...] [--smoke-seconds=0.5]

const WsServerScript: GDScript = preload("res://server/ws_server.gd")

var _server: WsServerScript = null
var _smoke_seconds: float = 0.0
var _elapsed: float = 0.0
var _should_quit: bool = false


func _initialize() -> void:
	var opts: Dictionary = _parse_args(OS.get_cmdline_user_args())
	var port: int = int(opts.get("port", 7777))
	var bind_addr: String = str(opts.get("bind", "0.0.0.0"))
	var cert_path: String = str(opts.get("tls-cert", ""))
	var key_path: String = str(opts.get("tls-key", ""))
	var data_dir: String = str(opts.get("data-dir", ""))
	_smoke_seconds = float(opts.get("smoke-seconds", 0.0))

	_server = WsServerScript.new()
	if not data_dir.is_empty():
		_server.configure_data_dir(data_dir)

	var tls_opts: TLSOptions = null
	if not cert_path.is_empty() and not key_path.is_empty():
		tls_opts = WsServerScript.create_tls_options(cert_path, key_path)
		if tls_opts == null:
			printerr("[DedicatedServer] Failed to load TLS cert/key: %s | %s" % [cert_path, key_path])
			quit(1)
			_should_quit = true
			return

	var err: Error = _server.start(port, bind_addr, tls_opts)
	if err != OK:
		printerr("[DedicatedServer] Failed to listen on %s:%d (err=%d)" % [bind_addr, port, int(err)])
		quit(1)
		_should_quit = true
		return

	var scheme: String = "wss" if _server.is_wss_enabled() else "ws"
	print("[DedicatedServer] Listening on %s://%s:%d" % [scheme, bind_addr, port])


func _process(delta: float) -> bool:
	if _should_quit:
		return true
	if _server != null:
		_server.poll(delta)
	if _smoke_seconds > 0.0:
		_elapsed += delta
		if _elapsed >= _smoke_seconds:
			print("[DedicatedServer] Smoke test completed cleanly (%.2fs)." % _elapsed)
			if _server != null:
				_server.stop()
			quit(0)
			return true
	return false


func _finalize() -> void:
	if _server != null:
		_server.stop()


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for raw: String in args:
		if not raw.begins_with("--"):
			continue
		var body: String = raw.substr(2)
		var eq_idx: int = body.find("=")
		if eq_idx == -1:
			out[body] = "true"
		else:
			out[body.substr(0, eq_idx)] = body.substr(eq_idx + 1)
	return out
