class_name PlayerProfileLocal
extends RefCounted

## Local player identity (UUID + editable nickname), 60s reconnect session storage
## (user:// on Desktop + sessionStorage on Web), and unified invite codec ("TTS1:...").

const DEFAULT_PROFILE_PATH: String = "user://player_profile.json"
const DEFAULT_SESSION_PATH: String = "user://active_match_session.json"
const SESSION_TTL_SEC: float = 60.0
const INVITE_PREFIX: String = "TTS1:"
const WEB_SESSION_STORAGE_KEY: String = "tts_active_session"

var profile_path: String = DEFAULT_PROFILE_PATH
var session_path: String = DEFAULT_SESSION_PATH

var player_uid: String = ""
var nickname: String = "Técnico"
var last_server_url: String = ""
var last_invite_code: String = ""


func _init(
	p_profile_path: String = DEFAULT_PROFILE_PATH,
	p_session_path: String = DEFAULT_SESSION_PATH
) -> void:
	profile_path = p_profile_path
	session_path = p_session_path
	_ensure_uid()


func _ensure_uid() -> void:
	if player_uid.is_empty():
		player_uid = _generate_uuid_v4()


static func _generate_uuid_v4() -> String:
	var crypto: Crypto = Crypto.new()
	var bytes: PackedByteArray = crypto.generate_random_bytes(16)
	if bytes.size() < 16:
		return "uid_%d" % Time.get_ticks_usec()
	bytes[6] = (bytes[6] & 0x0F) | 0x40
	bytes[8] = (bytes[8] & 0x3F) | 0x80
	var hex: String = bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [
		hex.substr(0, 8),
		hex.substr(8, 4),
		hex.substr(12, 4),
		hex.substr(16, 4),
		hex.substr(20, 12),
	]


func load_profile() -> Dictionary:
	if profile_path.is_empty() or not FileAccess.file_exists(profile_path):
		_ensure_uid()
		save_profile()
		return {"ok": true, "created": true}
	var file: FileAccess = FileAccess.open(profile_path, FileAccess.READ)
	if file == null:
		_ensure_uid()
		return {"ok": false, "error": "Falha ao abrir perfil local."}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_ensure_uid()
		return {"ok": false, "error": "Perfil local corrompido."}
	var d: Dictionary = parsed as Dictionary
	player_uid = str(d.get("player_uid", "")).strip_edges()
	_ensure_uid()
	var loaded_nick: String = str(d.get("nickname", "Técnico")).strip_edges()
	nickname = loaded_nick if not loaded_nick.is_empty() else "Técnico"
	last_server_url = str(d.get("last_server_url", "")).strip_edges()
	last_invite_code = str(d.get("last_invite_code", "")).strip_edges().to_upper()
	return {"ok": true, "created": false}


func save_profile() -> Dictionary:
	_ensure_uid()
	if profile_path.is_empty():
		return {"ok": false, "error": "Caminho de perfil vazio."}
	var clean_nick: String = nickname.strip_edges()
	if clean_nick.is_empty():
		clean_nick = "Técnico"
	nickname = clean_nick.substr(0, 24)
	var data: Dictionary = {
		"schema_version": 1,
		"player_uid": player_uid,
		"nickname": nickname,
		"last_server_url": last_server_url,
		"last_invite_code": last_invite_code,
	}
	var file: FileAccess = FileAccess.open(profile_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Falha ao salvar perfil local."}
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return {"ok": true}


func set_nickname(new_nick: String, write_disk: bool = true) -> void:
	var clean: String = new_nick.strip_edges()
	nickname = clean.substr(0, 24) if not clean.is_empty() else "Técnico"
	if write_disk:
		save_profile()


func save_active_session(
	ws_url: String,
	room_id: String,
	room_code: String,
	team_id: int,
	session_token: String,
	saved_at_override: float = -1.0
) -> void:
	var now_sec: float = saved_at_override if saved_at_override >= 0.0 else Time.get_unix_time_from_system()
	var payload: Dictionary = {
		"ws_url": ws_url,
		"room_id": room_id,
		"room_code": room_code,
		"team_id": team_id,
		"session_token": session_token,
		"saved_at_unix": now_sec,
	}
	var json_str: String = JSON.stringify(payload)
	if not session_path.is_empty():
		var file: FileAccess = FileAccess.open(session_path, FileAccess.WRITE)
		if file != null:
			file.store_string(json_str)
			file.close()
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js: Object = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			var escaped: String = json_str.replace("\\", "\\\\").replace("'", "\\'")
			js.call("eval", "try{window.sessionStorage.setItem('%s','%s');}catch(e){}" % [WEB_SESSION_STORAGE_KEY, escaped])


func load_active_session(now_override: float = -1.0) -> Dictionary:
	var json_str: String = ""
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js: Object = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			var res: Variant = js.call("eval", "try{window.sessionStorage.getItem('%s')||'';}catch(e){'';}" % WEB_SESSION_STORAGE_KEY)
			json_str = str(res) if res != null else ""

	if json_str.is_empty() and not session_path.is_empty() and FileAccess.file_exists(session_path):
		var file: FileAccess = FileAccess.open(session_path, FileAccess.READ)
		if file != null:
			json_str = file.get_as_text()
			file.close()

	if json_str.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(json_str)
	if not (parsed is Dictionary):
		clear_active_session()
		return {}
	var d: Dictionary = parsed as Dictionary
	var token: String = str(d.get("session_token", "")).strip_edges()
	var ws_url: String = str(d.get("ws_url", "")).strip_edges()
	var room_id: String = str(d.get("room_id", "")).strip_edges()
	if token.is_empty() or ws_url.is_empty() or room_id.is_empty():
		clear_active_session()
		return {}
	var saved_at: float = float(d.get("saved_at_unix", 0.0))
	var now_sec: float = now_override if now_override >= 0.0 else Time.get_unix_time_from_system()
	if now_sec - saved_at > SESSION_TTL_SEC or now_sec < saved_at - 5.0:
		clear_active_session()
		return {}
	d["seconds_remaining"] = maxf(0.0, SESSION_TTL_SEC - (now_sec - saved_at))
	return d


func clear_active_session() -> void:
	if not session_path.is_empty() and FileAccess.file_exists(session_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(session_path))
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js: Object = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			js.call("eval", "try{window.sessionStorage.removeItem('%s');}catch(e){}" % WEB_SESSION_STORAGE_KEY)


# ------------------------------------------------------------------------------
# Unified Invite Codec ("TTS1:<base64url>")
# ------------------------------------------------------------------------------
static func encode_invite(ws_url: String, room_code: String) -> String:
	var obj: Dictionary = {
		"u": ws_url.strip_edges(),
		"c": room_code.strip_edges().to_upper(),
	}
	var raw_bytes: PackedByteArray = JSON.stringify(obj).to_utf8_buffer()
	var b64: String = Marshalls.raw_to_base64(raw_bytes)
	b64 = b64.replace("+", "-").replace("/", "_").rstrip("=")
	return INVITE_PREFIX + b64


static func decode_invite(raw_input: String) -> Dictionary:
	var trimmed: String = raw_input.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "error": "Convite vazio."}

	# Support full URL query string containing invite=TTS1:...
	var q_idx: int = trimmed.find("invite=")
	if q_idx >= 0 and not trimmed.begins_with(INVITE_PREFIX):
		var sub: String = trimmed.substr(q_idx + 7)
		var amp_idx: int = sub.find("&")
		if amp_idx >= 0:
			sub = sub.substr(0, amp_idx)
		trimmed = sub.uri_decode().strip_edges()

	if trimmed.begins_with(INVITE_PREFIX):
		var b64u: String = trimmed.substr(INVITE_PREFIX.length()).strip_edges()
		var b64: String = b64u.replace("-", "+").replace("_", "/")
		while (b64.length() % 4) != 0:
			b64 += "="
		var decoded_bytes: PackedByteArray = Marshalls.base64_to_raw(b64)
		if decoded_bytes.is_empty():
			return {"ok": false, "error": "Código de convite inválido."}
		var parsed: Variant = JSON.parse_string(decoded_bytes.get_string_from_utf8())
		if not (parsed is Dictionary):
			return {"ok": false, "error": "Conteúdo do convite inválido."}
		var d: Dictionary = parsed as Dictionary
		var url_val: String = str(d.get("u", "")).strip_edges()
		var code_val: String = str(d.get("c", "")).strip_edges().to_upper()
		if url_val.is_empty():
			return {"ok": false, "error": "Convite sem URL do servidor."}
		return {"ok": true, "ws_url": url_val, "room_code": code_val}

	# Accept ws(s)://host:port#CODE or plain ws(s)://host:port
	var lower: String = trimmed.to_lower()
	if lower.begins_with("ws://") or lower.begins_with("wss://"):
		var hash_idx: int = trimmed.find("#")
		if hash_idx >= 0:
			return {
				"ok": true,
				"ws_url": trimmed.substr(0, hash_idx).strip_edges(),
				"room_code": trimmed.substr(hash_idx + 1).strip_edges().to_upper(),
			}
		return {"ok": true, "ws_url": trimmed, "room_code": ""}

	# Bare 6-char room code (caller must supply server URL separately)
	if trimmed.length() == 6 and trimmed.to_upper().is_valid_identifier():
		return {"ok": true, "ws_url": "", "room_code": trimmed.to_upper()}

	return {"ok": false, "error": "Formato de convite não reconhecido (cole TTS1:... ou ws(s)://...)."}


static func get_web_url_invite() -> String:
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js: Object = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			var res: Variant = js.call("eval", "try{new URLSearchParams(window.location.search).get('invite')||'';}catch(e){'';}")
			return str(res).strip_edges() if res != null else ""
	return ""
