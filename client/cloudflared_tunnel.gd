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
const PROVIDER_TIMEOUT_SEC: float = 14.0
const DNS_VERIFY_TIMEOUT_SEC: float = 8.0
const DNS_CHECK_INTERVAL_SEC: float = 0.5
const LOG_POLL_INTERVAL_SEC: float = 0.25

const PROVIDER_OPENSSH_SERVEO: String = "openssh_serveo"
const PROVIDER_OPENSSH_LHR: String = "openssh_localhost_run"
const PROVIDER_CLOUDFLARED: String = "cloudflared"

const URL_WINDOWS_AMD64: String = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe"
const URL_LINUX_AMD64: String = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"

var _pid: int = -1
var _starting: bool = false
var _start_elapsed: float = 0.0
var _poll_accum: float = 0.0
var _public_wss_url: String = ""
var _pending_wss_url: String = ""
var _dns_resolve_id: int = IP.RESOLVER_INVALID_ID
var _dns_verify_elapsed: float = 0.0
var _dns_check_accum: float = 0.0
var _cached_ssh_det: Dictionary = {}
var _cached_cf_det: Dictionary = {}
var _active_provider: String = ""
var _local_port: int = 0
var _tried_providers: Array[String] = []
var _active_log_path: String = ""
var _http_req: HTTPRequest = null
var _downloading: bool = false
var _url_regex: RegEx = RegEx.new()
var _lhr_regex: RegEx = RegEx.new()


func _ready() -> void:
	_url_regex.compile("https://[a-zA-Z0-9-]+\\.trycloudflare\\.com")
	_lhr_regex.compile("https://[a-zA-Z0-9.-]+\\.lhr\\.life")


func _process(delta: float) -> void:
	if _downloading and _http_req != null:
		download_progress.emit(_http_req.get_downloaded_bytes(), _http_req.get_body_size())

	if _starting:
		var dt: float = maxf(0.0, delta)
		if _pending_wss_url.is_empty():
			_start_elapsed += dt
			_poll_accum += dt
			if _poll_accum >= LOG_POLL_INTERVAL_SEC:
				_poll_accum = 0.0
				_check_log_for_url()
			if _starting and _pending_wss_url.is_empty() and _start_elapsed >= PROVIDER_TIMEOUT_SEC:
				_try_next_provider_or_fail(
					"Tempo esgotado aguardando túnel WSS (%s). Tente modo LAN." % _active_provider
				)
		else:
			_dns_verify_elapsed += dt
			if _dns_resolve_id != IP.RESOLVER_INVALID_ID:
				var r_status: IP.ResolverStatus = IP.get_resolve_item_status(_dns_resolve_id)
				if r_status == IP.RESOLVER_STATUS_DONE:
					var resolved_addr: String = IP.get_resolve_item_address(_dns_resolve_id)
					_clear_dns_resolve()
					if not resolved_addr.is_empty():
						_public_wss_url = _pending_wss_url
						_pending_wss_url = ""
						_starting = false
						tunnel_ready.emit(_public_wss_url)
						return
					_dns_check_accum = 0.0
				elif r_status == IP.RESOLVER_STATUS_ERROR:
					_clear_dns_resolve()
					_dns_check_accum = 0.0
			else:
				_dns_check_accum += dt
				if _dns_check_accum >= DNS_CHECK_INTERVAL_SEC:
					_dns_check_accum = 0.0
					var host: String = _pending_wss_url.substr(6)
					if not host.is_empty():
						_dns_resolve_id = IP.resolve_hostname_queue_item(host, IP.TYPE_ANY)
			if _starting and _dns_verify_elapsed >= DNS_VERIFY_TIMEOUT_SEC:
				_try_next_provider_or_fail(
					"O provedor de túnel (%s) retornou um domínio sem DNS ativo (NXDOMAIN). Tente novamente ou use modo LAN/Radmin." % _active_provider
				)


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


func get_active_provider() -> String:
	return _active_provider


static func _find_in_system_path(bin_name: String) -> String:
	var path_env: String = OS.get_environment("PATH")
	if path_env.is_empty():
		return ""
	var sep: String = ";" if OS.get_name() == "Windows" else ":"
	var entries: PackedStringArray = path_env.split(sep, false)
	for raw_dir: String in entries:
		var d: String = raw_dir.strip_edges()
		if d.is_empty():
			continue
		var candidate: String = d.path_join(bin_name)
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


func detect_ssh_binary() -> Dictionary:
	if not _cached_ssh_det.is_empty():
		return _cached_ssh_det
	if not is_supported_platform():
		_cached_ssh_det = {"found": false, "path": "", "source": "unsupported"}
		return _cached_ssh_det
	if OS.get_name() == "Windows":
		var default_ssh: String = "C:/Windows/System32/OpenSSH/ssh.exe"
		if FileAccess.file_exists(default_ssh):
			_cached_ssh_det = {"found": true, "path": default_ssh, "source": "OpenSSH (serveo.net / localhost.run)"}
			return _cached_ssh_det
	var ssh_bin: String = "ssh.exe" if OS.get_name() == "Windows" else "ssh"
	var found_ssh: String = _find_in_system_path(ssh_bin)
	if not found_ssh.is_empty():
		_cached_ssh_det = {"found": true, "path": found_ssh, "source": "OpenSSH (serveo.net / localhost.run)"}
		return _cached_ssh_det
	_cached_ssh_det = {"found": false, "path": "", "source": "missing"}
	return _cached_ssh_det


func detect_cloudflared_binary() -> Dictionary:
	if not _cached_cf_det.is_empty():
		return _cached_cf_det
	if not is_supported_platform():
		_cached_cf_det = {"found": false, "path": "", "source": "unsupported"}
		return _cached_cf_det

	var bin_name: String = get_binary_filename()

	# 1. Next to game executable
	var exe_dir: String = OS.get_executable_path().get_base_dir()
	var local_path: String = exe_dir.path_join(bin_name)
	if FileAccess.file_exists(local_path):
		_cached_cf_det = {"found": true, "path": local_path, "source": "game_dir"}
		return _cached_cf_det

	# 2. user://tools/
	var user_tool_abs: String = ProjectSettings.globalize_path(TOOLS_DIR.path_join(bin_name))
	if FileAccess.file_exists(user_tool_abs):
		_cached_cf_det = {"found": true, "path": user_tool_abs, "source": "user_tools"}
		return _cached_cf_det

	# 3. System PATH (non-blocking pure-GDScript lookup)
	var found_cf: String = _find_in_system_path(bin_name)
	if not found_cf.is_empty():
		_cached_cf_det = {"found": true, "path": found_cf, "source": "path"}
		return _cached_cf_det

	_cached_cf_det = {"found": false, "path": "", "source": "missing"}
	return _cached_cf_det


func detect_binary() -> Dictionary:
	var ssh_det: Dictionary = detect_ssh_binary()
	if bool(ssh_det.get("found", false)):
		return ssh_det
	return detect_cloudflared_binary()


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

	_cached_cf_det.clear()
	download_finished.emit(true, "cloudflared instalado com sucesso!")


static func extract_wss_url_from_log(text: String, provider: String) -> String:
	var re: RegEx = RegEx.new()
	if provider == PROVIDER_OPENSSH_SERVEO:
		re.compile("https://[a-zA-Z0-9.-]+\\.(serveousercontent\\.com|serveo\\.net)")
		var m_srv: RegExMatch = re.search(text)
		if m_srv != null:
			return "wss://" + m_srv.get_string().substr(8)
		return ""
	if provider == PROVIDER_OPENSSH_LHR:
		re.compile("https://[a-zA-Z0-9.-]+\\.lhr\\.life")
		var m_lhr: RegExMatch = re.search(text)
		if m_lhr != null:
			return "wss://" + m_lhr.get_string().substr(8)
		return ""
	if text.find("Registered tunnel connection") == -1:
		return ""
	re.compile("https://[a-zA-Z0-9-]+\\.trycloudflare\\.com")
	var m_cf: RegExMatch = re.search(text)
	if m_cf != null:
		return "wss://" + m_cf.get_string().substr(8)
	return ""


func start_tunnel(local_port: int) -> Dictionary:
	stop_tunnel()
	if not is_supported_platform():
		return {"ok": false, "error": "Túnel WSS disponível apenas no Desktop."}

	_local_port = local_port
	_tried_providers.clear()

	var queue: Array[String] = []
	if bool(detect_ssh_binary().get("found", false)):
		queue.append(PROVIDER_OPENSSH_SERVEO)
		queue.append(PROVIDER_OPENSSH_LHR)
	if bool(detect_cloudflared_binary().get("found", false)):
		queue.append(PROVIDER_CLOUDFLARED)

	if queue.is_empty():
		return {"ok": false, "error": "Nenhum túnel disponível (OpenSSH/cloudflared). Clique em 'Baixar cloudflared' ou use modo LAN."}

	var last_res: Dictionary = {}
	for prov: String in queue:
		last_res = _start_provider(prov)
		if bool(last_res.get("ok", false)):
			return last_res
	return last_res


func _start_provider(provider: String) -> Dictionary:
	_kill_process_and_cleanup_log()
	_pending_wss_url = ""
	_public_wss_url = ""
	_dns_verify_elapsed = 0.0
	_dns_check_accum = 0.0
	_start_elapsed = 0.0
	_poll_accum = 0.0
	_active_provider = provider
	if not _tried_providers.has(provider):
		_tried_providers.append(provider)

	var tools_abs: String = ProjectSettings.globalize_path(TOOLS_DIR)
	DirAccess.make_dir_recursive_absolute(tools_abs)
	_active_log_path = TOOLS_DIR.path_join("tunnel_%s_%d.log" % [provider, Time.get_ticks_msec()])
	var log_abs: String = ProjectSettings.globalize_path(_active_log_path)
	if FileAccess.file_exists(log_abs):
		DirAccess.remove_absolute(log_abs)

	if provider == PROVIDER_OPENSSH_SERVEO:
		var ssh_det_s: Dictionary = detect_ssh_binary()
		if not bool(ssh_det_s.get("found", false)):
			return {"ok": false, "error": "OpenSSH não encontrado."}
		var ssh_path_s: String = str(ssh_det_s["path"])
		if OS.get_name() == "Windows":
			var cmd_str_s: String = "\"%s\" -T -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o ServerAliveInterval=30 -R 80:127.0.0.1:%d serveo.net < NUL > \"%s\" 2>&1" % [
				ssh_path_s,
				_local_port,
				log_abs,
			]
			_pid = OS.create_process("cmd.exe", PackedStringArray(["/c", cmd_str_s]), false)
		else:
			var sh_str_s: String = "'%s' -T -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ServerAliveInterval=30 -R 80:127.0.0.1:%d serveo.net < /dev/null > '%s' 2>&1" % [
				ssh_path_s,
				_local_port,
				log_abs,
			]
			_pid = OS.create_process("/bin/sh", PackedStringArray(["-c", sh_str_s]), false)
		if _pid <= 0:
			return {"ok": false, "error": "Falha ao iniciar processo OpenSSH (serveo.net)."}
	elif provider == PROVIDER_OPENSSH_LHR:
		var ssh_det: Dictionary = detect_ssh_binary()
		if not bool(ssh_det.get("found", false)):
			return {"ok": false, "error": "OpenSSH não encontrado."}
		var ssh_path: String = str(ssh_det["path"])
		if OS.get_name() == "Windows":
			var cmd_str: String = "\"%s\" -T -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o ServerAliveInterval=30 -R 80:127.0.0.1:%d nokey@localhost.run -- --output json < NUL > \"%s\" 2>&1" % [
				ssh_path,
				_local_port,
				log_abs,
			]
			_pid = OS.create_process("cmd.exe", PackedStringArray(["/c", cmd_str]), false)
		else:
			var sh_str: String = "'%s' -T -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ServerAliveInterval=30 -R 80:127.0.0.1:%d nokey@localhost.run -- --output json < /dev/null > '%s' 2>&1" % [
				ssh_path,
				_local_port,
				log_abs,
			]
			_pid = OS.create_process("/bin/sh", PackedStringArray(["-c", sh_str]), false)
		if _pid <= 0:
			return {"ok": false, "error": "Falha ao iniciar processo OpenSSH (localhost.run)."}
	else:
		var det: Dictionary = detect_cloudflared_binary()
		if not bool(det.get("found", false)):
			return {"ok": false, "error": "cloudflared não encontrado. Clique em 'Baixar cloudflared'."}
		var bin_path: String = str(det["path"])
		var args: PackedStringArray = [
			"tunnel",
			"--url",
			"http://127.0.0.1:%d" % _local_port,
			"--no-autoupdate",
			"--logfile",
			log_abs,
		]
		_pid = OS.create_process(bin_path, args, false)
		if _pid <= 0:
			return {"ok": false, "error": "Falha ao iniciar processo cloudflared."}

	_starting = true
	return {"ok": true, "pid": _pid, "provider": provider}


func _try_next_provider_or_fail(last_reason: String) -> void:
	var candidates: Array[String] = [PROVIDER_OPENSSH_SERVEO, PROVIDER_OPENSSH_LHR, PROVIDER_CLOUDFLARED]
	for cand: String in candidates:
		if _tried_providers.has(cand):
			continue
		var available: bool = false
		if cand == PROVIDER_CLOUDFLARED:
			available = bool(detect_cloudflared_binary().get("found", false))
		else:
			available = bool(detect_ssh_binary().get("found", false))
		if available:
			var p_res: Dictionary = _start_provider(cand)
			if bool(p_res.get("ok", false)):
				return
	stop_tunnel()
	tunnel_failed.emit(last_reason)


func _clear_dns_resolve() -> void:
	if _dns_resolve_id != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_dns_resolve_id)
		_dns_resolve_id = IP.RESOLVER_INVALID_ID


func _kill_process_and_cleanup_log() -> void:
	_clear_dns_resolve()
	if _pid > 0:
		if OS.get_name() == "Windows":
			OS.create_process("taskkill", PackedStringArray(["/PID", str(_pid), "/T", "/F"]), false)
		else:
			OS.kill(_pid)
		_pid = -1
	if not _active_log_path.is_empty():
		var log_abs: String = ProjectSettings.globalize_path(_active_log_path)
		if FileAccess.file_exists(log_abs):
			DirAccess.remove_absolute(log_abs)
		_active_log_path = ""


func stop_tunnel() -> void:
	_starting = false
	_start_elapsed = 0.0
	_poll_accum = 0.0
	_dns_verify_elapsed = 0.0
	_dns_check_accum = 0.0
	_public_wss_url = ""
	_pending_wss_url = ""
	_active_provider = ""
	_kill_process_and_cleanup_log()


func _check_log_for_url() -> void:
	var target_log: String = _active_log_path if not _active_log_path.is_empty() else LOG_PATH
	var log_abs: String = ProjectSettings.globalize_path(target_log)
	if not FileAccess.file_exists(log_abs):
		return
	var f: FileAccess = FileAccess.open(log_abs, FileAccess.READ)
	if f == null:
		return
	var text: String = f.get_as_text()
	f.close()
	var wss_url: String = extract_wss_url_from_log(text, _active_provider)
	if not wss_url.is_empty():
		_pending_wss_url = wss_url
		_dns_verify_elapsed = 0.0
		_dns_check_accum = DNS_CHECK_INTERVAL_SEC
