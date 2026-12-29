class_name WebPlatformBridge
extends RefCounted

## Desktop & Web (WebAssembly + Compatibility + WSS) platform guards, WebSocket/WSS
## transport normalization, and Godot 4 export preset verification
## (GDD v1.7 Sections 2, 7.3, 8.4 — never ENet).


static func get_web_bootstrap_js() -> String:
	return (
		"if (!window.__ttsWebGuardsInstalled) {"
		+ " window.__ttsWebGuardsInstalled = true;"
		+ " window.__ttsCtxSuppressed = true;"
		+ " window.addEventListener('contextmenu', function(e) { e.preventDefault(); }, false);"
		+ " window.addEventListener('keydown', function(e) {"
		+ "   var tag = (e.target && e.target.tagName) ? e.target.tagName.toUpperCase() : '';"
		+ "   if (tag === 'INPUT' || tag === 'TEXTAREA') return;"
		+ "   if (e.code === 'Space' || e.key === ' ') { e.preventDefault(); }"
		+ " }, false);"
		+ "}"
	)


static func install_web_guards() -> bool:
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js: Object = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			js.call("eval", get_web_bootstrap_js())
			return true
	return false


static func normalize_websocket_url(
	raw_url: String,
	require_wss: bool = false
) -> Dictionary:
	var trimmed: String = raw_url.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "error_code": "ERR_EMPTY_WS_URL", "url": ""}

	var lower: String = trimmed.to_lower()
	if lower.begins_with("enet://") or lower.begins_with("udp://"):
		return {
			"ok": false,
			"error_code": "ERR_FORBIDDEN_TRANSPORT_ENET",
			"url": "",
		}
	if not lower.begins_with("wss://") and not lower.begins_with("ws://"):
		return {
			"ok": false,
			"error_code": "ERR_INVALID_WS_SCHEME",
			"url": "",
		}

	var is_wss: bool = lower.begins_with("wss://")
	var host_part: String = trimmed.substr(6 if is_wss else 5)
	var is_local: bool = (
		host_part.to_lower().begins_with("localhost")
		or host_part.begins_with("127.0.0.1")
	)

	var upgraded: bool = false
	var final_url: String = trimmed
	if not is_wss and require_wss and not is_local:
		final_url = "wss://" + host_part
		is_wss = true
		upgraded = true

	return {
		"ok": true,
		"url": final_url,
		"is_tls": is_wss,
		"upgraded_to_wss": upgraded,
		"is_localhost": is_local,
	}


static func validate_export_presets(cfg_path: String = "res://export_presets.cfg") -> Dictionary:
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(cfg_path)
	if err != OK:
		return {
			"ok": false,
			"error": "Failed to load %s (err=%d)" % [cfg_path, int(err)],
		}

	var has_windows: bool = false
	var has_linux: bool = false
	var has_web: bool = false
	var web_focus_canvas: bool = false
	var web_suppress_rmb: bool = false
	var web_suppress_space: bool = false
	var web_wss_flag: bool = false
	var web_excludes_tests: bool = false

	for sec: String in cfg.get_sections():
		if not sec.begins_with("preset.") or sec.ends_with(".options"):
			continue
		var pname: String = str(cfg.get_value(sec, "name", ""))
		var platform: String = str(cfg.get_value(sec, "platform", ""))
		var runnable: bool = bool(cfg.get_value(sec, "runnable", false))
		var excl: String = str(cfg.get_value(sec, "exclude_filter", ""))
		var opt_sec: String = "%s.options" % sec

		if (pname.findn("Windows") != -1 or platform.findn("Windows") != -1) and runnable:
			has_windows = true
		elif (pname.findn("Linux") != -1 or platform.findn("Linux") != -1) and runnable:
			has_linux = true
		elif (pname.findn("Web") != -1 or platform.findn("Web") != -1) and runnable:
			has_web = true
			web_excludes_tests = (excl.find("tests/*") != -1)
			if cfg.has_section(opt_sec):
				web_focus_canvas = bool(cfg.get_value(opt_sec, "html/focus_canvas_on_start", false))
				var head_inc: String = str(cfg.get_value(opt_sec, "html/head_include", ""))
				web_suppress_rmb = (head_inc.find("contextmenu") != -1 and head_inc.find("preventDefault") != -1)
				web_suppress_space = (head_inc.find("Space") != -1 and head_inc.find("preventDefault") != -1)
				web_wss_flag = (head_inc.find("wss") != -1)

	var renderer_desktop: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	var renderer_mobile: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""))
	var zero_enet: bool = _scan_folders_for_enet(["res://client", "res://server"])

	return {
		"ok": (
			has_windows
			and has_linux
			and has_web
			and web_focus_canvas
			and web_suppress_rmb
			and web_suppress_space
			and web_wss_flag
			and web_excludes_tests
			and renderer_desktop == "gl_compatibility"
			and renderer_mobile == "gl_compatibility"
			and zero_enet
		),
		"has_windows_preset": has_windows,
		"has_linux_preset": has_linux,
		"has_web_preset": has_web,
		"web_focus_canvas_on_start": web_focus_canvas,
		"web_suppresses_rmb_context_menu": web_suppress_rmb,
		"web_suppresses_space_scroll": web_suppress_space,
		"web_wss_configured": web_wss_flag,
		"web_excludes_tests": web_excludes_tests,
		"renderer_is_compatibility": renderer_desktop == "gl_compatibility",
		"mobile_renderer_is_compatibility": renderer_mobile == "gl_compatibility",
		"zero_enet_references": zero_enet,
	}


static func _scan_folders_for_enet(folder_paths: Array[String]) -> bool:
	var tok_peer: String = "ENet" + "MultiplayerPeer"
	var tok_conn: String = "ENet" + "Connection"
	var tok_pkt: String = "ENet" + "PacketPeer"
	for dir_path: String in folder_paths:
		var dir: DirAccess = DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and fname.ends_with(".gd"):
				var src: String = FileAccess.get_file_as_string("%s/%s" % [dir_path, fname])
				if (
					src.findn(tok_peer) != -1
					or src.findn(tok_conn) != -1
					or src.findn(tok_pkt) != -1
				):
					dir.list_dir_end()
					return false
			fname = dir.get_next()
		dir.list_dir_end()
	return true
