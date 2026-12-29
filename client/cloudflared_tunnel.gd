class_name CloudflaredTunnel
extends Node

## Desktop-only cloudflared Quick Tunnel manager exposing a local WsServer over TLS (wss://)
## without port forwarding, VPNs, or accounts. Uses --logfile for reliable cross-platform parsing
## and kills the child PID cleanly on stop / exit / window close.

signal tunnel_ready(wss_url: String)
signal tunnel_failed(reason: String)
signal download_progress(received_bytes: int, total_bytes: int)
signal download_finished(ok: bool, message: String)

const TOOLS_DIR: String = "user://tools"
const LOG_PATH: String = "user://tools/cloudflared.log"
const TUNNEL_TIMEOUT_SEC: float = 20.0
const LOG_POLL_INTERVAL_SEC: float = 0.25

const URL_WINDOWS_AMD64: String = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe"
const URL_LINUX_AMD64: String = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"

var _pid: int = -1
var _starting: bool = false
var _start_elapsed: float = 0.0
var _poll_accum: float = 0.0
var _public_wss_url: String = ""
var _http_req: HTTPRequest = null
var _downloading: bool = false
var _url_regex: RegEx = RegEx.new()


func _ready() -> void:
	_url_regex.compile("https://[a-zA-Z0-9-]+\\.trycloudflare\\.com")


func _process(delta: float) -> void:
	if _downloading and _http_req != null:
		download_progress.emit(_http_req.get_downloaded_bytes(), _http_req.get_body_size())

	if _starting:
		_start_elapsed += maxf(0.0, delta)
		_poll_accum += maxf(0.0, delta)
		if _poll_accum >= LOG_POLL_INTERVAL_SEC:
			_poll_accum = 0.0
			_check_log_for_url()
		if _starting and _start_elapsed >= TUNNEL_TIMEOUT_SEC:
			var timeout_msg: String = "Tempo esgotado aguardando túnel cloudflared (20s). Tente modo LAN ou verifique sua internet."
			stop_tunnel()
			tunnel_failed.emit(timeout_msg)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop_tunnel()


func _exit_tree() -> void:
	stop_tunnel()


static func is_supported_platform() -> bool:
	return not OS.has_feature("web") and (OS.get_name() == "Windows" or OS.get_name() == "Linux" or OS.get_name() == "macOS")


static func get_binary_filename() -> String:
	return "cloudflared.exe" if OS.get_name() == "Windows" else "cloudflared"


func is_running() -> bool:
	return _pid > 0


func is_downloading() -> bool:
	return _downloading


func get_public_wss_url() -> String:
	return _public_wss_url


func detect_binary() -> Dictionary:
	if not is_supported_platform():
		return {"found": false, "path": "", "source": "unsupported"}

	var bin_name: String = get_binary_filename()

	# 1. Next to game executable
	var exe_dir: String = OS.get_executable_path().get_base_dir()
	var local_path: String = exe_dir.path_join(bin_name)
	if FileAccess.file_exists(local_path):
		return {"found": true, "path": local_path, "source": "game_dir"}

	# 2. user://tools/
	var user_tool_abs: String = ProjectSettings.globalize_path(TOOLS_DIR.path_join(bin_name))
	if FileAccess.file_exists(user_tool_abs):
		return {"found": true, "path": user_tool_abs, "source": "user_tools"}

	# 3. System PATH
	var out: Array = []
	var cmd: String = "where.exe" if OS.get_name() == "Windows" else "which"
	var exit_code: int = OS.execute(cmd, ["cloudflared"], out, true)
	if exit_code == 0 and not out.is_empty():
		var first_line: String = str(out[0]).split("\n", false)[0].strip_edges()
		if not first_line.is_empty() and FileAccess.file_exists(first_line):
			return {"found": true, "path": first_line, "source": "path"}

	return {"found": false, "path": "", "source": "missing"}


func download_binary() -> Error:
	if not is_supported_platform():
		download_finished.emit(false, "Download não suportado nesta plataforma.")
		return ERR_UNAVAILABLE
	if _downloading:
		return ERR_BUSY

	var dl_url: String = ""
	if OS.get_name() == "Windows":
		dl_url = URL_WINDOWS_AMD64
	elif OS.get_name() == "Linux":
		dl_url = URL_LINUX_AMD64
	else:
		download_finished.emit(false, "Use 'brew install cloudflared' no macOS.")
		return ERR_UNAVAILABLE

	var tools_abs: String = ProjectSettings.globalize_path(TOOLS_DIR)
	DirAccess.make_dir_recursive_absolute(tools_abs)
	var dest_abs: String = tools_abs.path_join(get_binary_filename())

	if _http_req != null:
		_http_req.queue_free()
	_http_req = HTTPRequest.new()
	_http_req.name = "CloudflaredDownloader"
	_http_req.max_redirects = 8
	_http_req.download_file = dest_abs
	add_child(_http_req)
	_http_req.request_completed.connect(_on_download_completed.bind(dest_abs))

	_downloading = true
	var err: Error = _http_req.request(dl_url)
	if err != OK:
		_downloading = false
		download_finished.emit(false, "Erro ao iniciar download do cloudflared (err=%d)." % int(err))
	return err


func _on_download_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	_body: PackedByteArray,
	dest_abs: String
) -> void:
	_downloading = false
	if _http_req != null:
		_http_req.queue_free()
		_http_req = null

	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		download_finished.emit(false, "Falha no download (HTTP %d / res=%d)." % [response_code, result])
		return

	var f: FileAccess = FileAccess.open(dest_abs, FileAccess.READ)
	var fsize: int = f.get_length() if f != null else 0
	if f != null:
		f.close()
	if fsize < 1000000:
		download_finished.emit(false, "Arquivo baixado parece incompleto (%d bytes)." % fsize)
		return

	if OS.get_name() == "Linux":
		var out: Array = []
		OS.execute("chmod", ["+x", dest_abs], out, true)

	download_finished.emit(true, "cloudflared instalado com sucesso!")


func start_tunnel(local_port: int) -> Dictionary:
	stop_tunnel()
	if not is_supported_platform():
		return {"ok": false, "error": "Túnel cloudflared disponível apenas no Desktop."}

	var det: Dictionary = detect_binary()
	if not bool(det.get("found", false)):
		return {"ok": false, "error": "cloudflared não encontrado. Clique em 'Baixar cloudflared'."}

	var bin_path: String = str(det["path"])
	var tools_abs: String = ProjectSettings.globalize_path(TOOLS_DIR)
	DirAccess.make_dir_recursive_absolute(tools_abs)
	var log_abs: String = ProjectSettings.globalize_path(LOG_PATH)
	if FileAccess.file_exists(log_abs):
		DirAccess.remove_absolute(log_abs)

	var args: PackedStringArray = [
		"tunnel",
		"--url",
		"http://127.0.0.1:%d" % local_port,
		"--no-autoupdate",
		"--logfile",
		log_abs,
	]
	_pid = OS.create_process(bin_path, args, false)
	if _pid <= 0:
		return {"ok": false, "error": "Falha ao iniciar processo cloudflared."}

	_starting = true
	_start_elapsed = 0.0
	_poll_accum = 0.0
	_public_wss_url = ""
	return {"ok": true, "pid": _pid}


func stop_tunnel() -> void:
	_starting = false
	_start_elapsed = 0.0
	_poll_accum = 0.0
	_public_wss_url = ""
	if _pid > 0:
		OS.kill(_pid)
		_pid = -1


func _check_log_for_url() -> void:
	var log_abs: String = ProjectSettings.globalize_path(LOG_PATH)
	if not FileAccess.file_exists(log_abs):
		return
	var f: FileAccess = FileAccess.open(log_abs, FileAccess.READ)
	if f == null:
		return
	var text: String = f.get_as_text()
	f.close()
	var m: RegExMatch = _url_regex.search(text)
	if m != null:
		var https_url: String = m.get_string()
		_public_wss_url = "wss://" + https_url.substr(8)
		_starting = false
		tunnel_ready.emit(_public_wss_url)
