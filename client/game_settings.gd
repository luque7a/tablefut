class_name GameSettings
extends RefCounted

## Centralized persistent settings store for Video/Graphics, Controls/Interface,
## and Gameplay/Rules defaults, plus scene-transition launch routing between
## MainMenuScene and GreyboxMatch (Compatibility / Desktop / Web safe).

signal settings_changed(category: String)
signal video_changed()
signal controls_changed()
signal gameplay_changed()

const DEFAULT_SETTINGS_PATH: String = "user://game_settings.cfg"

const VALID_WINDOW_MODES: Array[int] = [0, 1, 2] # 0=Windowed, 1=Fullscreen, 2=Borderless
const VALID_RESOLUTIONS: Array[String] = [
	"1280x720",
	"1600x900",
	"1920x1080",
	"2560x1440",
]
const VALID_FPS_LIMITS: Array[int] = [0, 60, 120, 144]
const VALID_MSAA_MODES: Array[int] = [0, 1, 2] # 0=Off, 1=2x, 2=4x
const VALID_RENDER_SCALES: Array[float] = [0.75, 0.85, 1.0]
const VALID_CAMERA_MODES: Array[int] = [0, 1] # 0=Tactical 3D, 1=Top-Down
const VALID_TURNS_PER_HALF: Array[int] = [5, 10, 12, 15, 20]
const VALID_TIEBREAKER_MODES: Array[String] = [
	"ranked",
	"draw",
	"golden_goal",
	"tactical_penalties",
	"auto_penalties",
]

static var _shared_instance: RefCounted = null
static var _pending_launch: Dictionary = {}

var settings_path: String = DEFAULT_SETTINGS_PATH

# Video & Graphics
var window_mode: int = 1
var resolution: String = "1280x720"
var vsync: bool = true
var fps_limit: int = 60
var shadows_enabled: bool = true
var msaa_3d: int = 1
var render_scale: float = 1.0
var stadium_details_enabled: bool = true
var menu_bg_3d_enabled: bool = true
var menu_bg_orbit_enabled: bool = true

# Controls & Interface
var default_camera_mode: int = 0
var camera_sensitivity: float = 1.0
var grid_visible: bool = true
var grid_opacity: float = 0.18

# Gameplay & Rules defaults
var bot_turns_per_half: int = 15
var bot_tiebreaker_mode: String = "ranked"
var bot_clocks_enabled: bool = false
var ghost_preview_default: bool = false
var auto_replay_goals: bool = true
var slow_motion_default: bool = false
var show_hud_tips: bool = true


func _init(p_path: String = DEFAULT_SETTINGS_PATH) -> void:
	settings_path = p_path if not p_path.is_empty() else DEFAULT_SETTINGS_PATH


static func shared():
	if _shared_instance == null:
		var gs = (load("res://client/game_settings.gd") as GDScript).new()
		gs.load_settings()
		_shared_instance = gs
	return _shared_instance


static func set_pending_launch(payload: Dictionary) -> void:
	_pending_launch = payload.duplicate(true)


static func peek_pending_launch() -> Dictionary:
	return _pending_launch.duplicate(true)


static func consume_pending_launch() -> Dictionary:
	var copy: Dictionary = _pending_launch.duplicate(true)
	_pending_launch.clear()
	return copy


func get_video_dict() -> Dictionary:
	return {
		"window_mode": window_mode,
		"resolution": resolution,
		"vsync": vsync,
		"fps_limit": fps_limit,
		"shadows_enabled": shadows_enabled,
		"msaa_3d": msaa_3d,
		"render_scale": render_scale,
		"stadium_details_enabled": stadium_details_enabled,
		"menu_bg_3d_enabled": menu_bg_3d_enabled,
		"menu_bg_orbit_enabled": menu_bg_orbit_enabled,
	}


func get_controls_dict() -> Dictionary:
	return {
		"default_camera_mode": default_camera_mode,
		"camera_sensitivity": camera_sensitivity,
		"grid_visible": grid_visible,
		"grid_opacity": grid_opacity,
	}


func get_gameplay_dict() -> Dictionary:
	return {
		"bot_turns_per_half": bot_turns_per_half,
		"bot_tiebreaker_mode": bot_tiebreaker_mode,
		"bot_clocks_enabled": bot_clocks_enabled,
		"ghost_preview_default": ghost_preview_default,
		"auto_replay_goals": auto_replay_goals,
		"slow_motion_default": slow_motion_default,
		"show_hud_tips": show_hud_tips,
	}


func to_dict() -> Dictionary:
	return {
		"video": get_video_dict(),
		"controls": get_controls_dict(),
		"gameplay": get_gameplay_dict(),
	}


func set_video_setting(key: String, value: Variant, auto_save: bool = true) -> void:
	match key:
		"window_mode":
			window_mode = int(value) if VALID_WINDOW_MODES.has(int(value)) else 1
		"resolution":
			var res_str: String = str(value)
			resolution = res_str if VALID_RESOLUTIONS.has(res_str) else "1280x720"
		"vsync":
			vsync = bool(value)
		"fps_limit":
			var fps_val: int = int(value)
			fps_limit = fps_val if VALID_FPS_LIMITS.has(fps_val) else 60
		"shadows_enabled":
			shadows_enabled = bool(value)
		"msaa_3d":
			var m_val: int = int(value)
			msaa_3d = m_val if VALID_MSAA_MODES.has(m_val) else 1
		"render_scale":
			render_scale = _snap_render_scale(float(value))
		"stadium_details_enabled":
			stadium_details_enabled = bool(value)
		"menu_bg_3d_enabled":
			menu_bg_3d_enabled = bool(value)
		"menu_bg_orbit_enabled":
			menu_bg_orbit_enabled = bool(value)
		_:
			return
	if auto_save:
		save_settings()
	video_changed.emit()
	settings_changed.emit("video")


func set_controls_setting(key: String, value: Variant, auto_save: bool = true) -> void:
	match key:
		"default_camera_mode":
			var c_val: int = int(value)
			default_camera_mode = c_val if VALID_CAMERA_MODES.has(c_val) else 0
		"camera_sensitivity":
			camera_sensitivity = clampf(float(value), 0.5, 2.0)
		"grid_visible":
			grid_visible = bool(value)
		"grid_opacity":
			grid_opacity = clampf(float(value), 0.05, 0.50)
		_:
			return
	if auto_save:
		save_settings()
	controls_changed.emit()
	settings_changed.emit("controls")


func set_gameplay_setting(key: String, value: Variant, auto_save: bool = true) -> void:
	match key:
		"bot_turns_per_half":
			var t_val: int = int(value)
			bot_turns_per_half = t_val if VALID_TURNS_PER_HALF.has(t_val) else 15
		"bot_tiebreaker_mode":
			var tb_str: String = str(value)
			bot_tiebreaker_mode = tb_str if VALID_TIEBREAKER_MODES.has(tb_str) else "ranked"
		"bot_clocks_enabled":
			bot_clocks_enabled = bool(value)
		"ghost_preview_default":
			ghost_preview_default = bool(value)
		"auto_replay_goals":
			auto_replay_goals = bool(value)
		"slow_motion_default":
			slow_motion_default = bool(value)
		"show_hud_tips":
			show_hud_tips = bool(value)
		_:
			return
	if auto_save:
		save_settings()
	gameplay_changed.emit()
	settings_changed.emit("gameplay")


func reset_video_defaults(auto_save: bool = true) -> void:
	window_mode = 1
	resolution = "1280x720"
	vsync = true
	fps_limit = 60
	shadows_enabled = true
	msaa_3d = 1
	render_scale = 1.0
	stadium_details_enabled = true
	menu_bg_3d_enabled = true
	menu_bg_orbit_enabled = true
	if auto_save:
		save_settings()
	video_changed.emit()
	settings_changed.emit("video")


func reset_controls_defaults(auto_save: bool = true) -> void:
	default_camera_mode = 0
	camera_sensitivity = 1.0
	grid_visible = true
	grid_opacity = 0.18
	if auto_save:
		save_settings()
	controls_changed.emit()
	settings_changed.emit("controls")


func reset_gameplay_defaults(auto_save: bool = true) -> void:
	bot_turns_per_half = 15
	bot_tiebreaker_mode = "ranked"
	bot_clocks_enabled = false
	ghost_preview_default = false
	auto_replay_goals = true
	slow_motion_default = false
	show_hud_tips = true
	if auto_save:
		save_settings()
	gameplay_changed.emit()
	settings_changed.emit("gameplay")


func save_settings(path: String = "") -> bool:
	var target: String = path if not path.is_empty() else settings_path
	if target.is_empty():
		return false
	settings_path = target
	var cfg: ConfigFile = ConfigFile.new()

	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "shadows_enabled", shadows_enabled)
	cfg.set_value("video", "msaa_3d", msaa_3d)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "stadium_details_enabled", stadium_details_enabled)
	cfg.set_value("video", "menu_bg_3d_enabled", menu_bg_3d_enabled)
	cfg.set_value("video", "menu_bg_orbit_enabled", menu_bg_orbit_enabled)

	cfg.set_value("controls", "default_camera_mode", default_camera_mode)
	cfg.set_value("controls", "camera_sensitivity", camera_sensitivity)
	cfg.set_value("controls", "grid_visible", grid_visible)
	cfg.set_value("controls", "grid_opacity", grid_opacity)

	cfg.set_value("gameplay", "bot_turns_per_half", bot_turns_per_half)
	cfg.set_value("gameplay", "bot_tiebreaker_mode", bot_tiebreaker_mode)
	cfg.set_value("gameplay", "bot_clocks_enabled", bot_clocks_enabled)
	cfg.set_value("gameplay", "ghost_preview_default", ghost_preview_default)
	cfg.set_value("gameplay", "auto_replay_goals", auto_replay_goals)
	cfg.set_value("gameplay", "slow_motion_default", slow_motion_default)
	cfg.set_value("gameplay", "show_hud_tips", show_hud_tips)

	return cfg.save(target) == OK


func load_settings(path: String = "") -> bool:
	var target: String = path if not path.is_empty() else settings_path
	if target.is_empty():
		return false
	settings_path = target
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(target) != OK:
		return false

	var wm: int = int(cfg.get_value("video", "window_mode", window_mode))
	window_mode = wm if VALID_WINDOW_MODES.has(wm) else 1
	var res_str: String = str(cfg.get_value("video", "resolution", resolution))
	resolution = res_str if VALID_RESOLUTIONS.has(res_str) else "1280x720"
	vsync = bool(cfg.get_value("video", "vsync", vsync))
	var fps_val: int = int(cfg.get_value("video", "fps_limit", fps_limit))
	fps_limit = fps_val if VALID_FPS_LIMITS.has(fps_val) else 60
	shadows_enabled = bool(cfg.get_value("video", "shadows_enabled", shadows_enabled))
	var m_val: int = int(cfg.get_value("video", "msaa_3d", msaa_3d))
	msaa_3d = m_val if VALID_MSAA_MODES.has(m_val) else 1
	render_scale = _snap_render_scale(float(cfg.get_value("video", "render_scale", render_scale)))
	stadium_details_enabled = bool(cfg.get_value("video", "stadium_details_enabled", stadium_details_enabled))
	menu_bg_3d_enabled = bool(cfg.get_value("video", "menu_bg_3d_enabled", menu_bg_3d_enabled))
	menu_bg_orbit_enabled = bool(cfg.get_value("video", "menu_bg_orbit_enabled", menu_bg_orbit_enabled))

	var cm: int = int(cfg.get_value("controls", "default_camera_mode", default_camera_mode))
	default_camera_mode = cm if VALID_CAMERA_MODES.has(cm) else 0
	camera_sensitivity = clampf(float(cfg.get_value("controls", "camera_sensitivity", camera_sensitivity)), 0.5, 2.0)
	grid_visible = bool(cfg.get_value("controls", "grid_visible", grid_visible))
	grid_opacity = clampf(float(cfg.get_value("controls", "grid_opacity", grid_opacity)), 0.05, 0.50)

	var tph: int = int(cfg.get_value("gameplay", "bot_turns_per_half", bot_turns_per_half))
	bot_turns_per_half = tph if VALID_TURNS_PER_HALF.has(tph) else 15
	var tbm: String = str(cfg.get_value("gameplay", "bot_tiebreaker_mode", bot_tiebreaker_mode))
	bot_tiebreaker_mode = tbm if VALID_TIEBREAKER_MODES.has(tbm) else "ranked"
	bot_clocks_enabled = bool(cfg.get_value("gameplay", "bot_clocks_enabled", bot_clocks_enabled))
	ghost_preview_default = bool(cfg.get_value("gameplay", "ghost_preview_default", ghost_preview_default))
	auto_replay_goals = bool(cfg.get_value("gameplay", "auto_replay_goals", auto_replay_goals))
	slow_motion_default = bool(cfg.get_value("gameplay", "slow_motion_default", slow_motion_default))
	show_hud_tips = bool(cfg.get_value("gameplay", "show_hud_tips", show_hud_tips))

	video_changed.emit()
	controls_changed.emit()
	gameplay_changed.emit()
	settings_changed.emit("all")
	return true


func toggle_fullscreen(viewport: Viewport = null, auto_save: bool = true) -> int:
	var next_mode: int = 0 if window_mode != 0 else 1
	set_video_setting("window_mode", next_mode, auto_save)
	apply_to_engine(viewport)
	return next_mode


func apply_to_engine(viewport: Viewport = null) -> void:
	Engine.max_fps = fps_limit

	if viewport != null:
		var msaa_enum: Viewport.MSAA = Viewport.MSAA_DISABLED
		if msaa_3d == 1:
			msaa_enum = Viewport.MSAA_2X
		elif msaa_3d == 2:
			msaa_enum = Viewport.MSAA_4X
		viewport.msaa_3d = msaa_enum
		viewport.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)

	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		var vsync_mode: DisplayServer.VSyncMode = (
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
		)
		DisplayServer.window_set_vsync_mode(vsync_mode)

		if window_mode == 1:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif window_mode == 2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			var cur_screen: int = DisplayServer.window_get_current_screen()
			var screen_size: Vector2i = DisplayServer.screen_get_size(cur_screen)
			var screen_pos: Vector2i = DisplayServer.screen_get_position(cur_screen)
			if screen_size.x > 0 and screen_size.y > 0:
				DisplayServer.window_set_size(screen_size)
				DisplayServer.window_set_position(screen_pos)
		else:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var res_vec: Vector2i = parse_resolution(resolution)
			DisplayServer.window_set_size(res_vec)
			var cur_screen_w: int = DisplayServer.window_get_current_screen()
			var scr_size: Vector2i = DisplayServer.screen_get_size(cur_screen_w)
			var scr_pos: Vector2i = DisplayServer.screen_get_position(cur_screen_w)
			if scr_size.x > res_vec.x and scr_size.y > res_vec.y:
				DisplayServer.window_set_position(scr_pos + (scr_size - res_vec) / 2)


static func parse_resolution(res_str: String) -> Vector2i:
	var parts: PackedStringArray = res_str.split("x")
	if parts.size() == 2:
		var w: int = parts[0].to_int()
		var h: int = parts[1].to_int()
		if w >= 640 and h >= 360:
			return Vector2i(w, h)
	return Vector2i(1280, 720)


static func format_tiebreaker_label(mode_id: String) -> String:
	match mode_id:
		"ranked":
			return "Ranked (Prorr. + Pênaltis)"
		"draw":
			return "Aceitar Empate"
		"golden_goal":
			return "Gol de Ouro"
		"tactical_penalties":
			return "Pênaltis Táticos"
		"auto_penalties":
			return "Pênaltis Automáticos"
		_:
			return "Ranked"


func format_bot_rules_summary() -> String:
	var clock_txt: String = "Com relógio" if bot_clocks_enabled else "Sem relógio"
	return "2x%d turnos • %s • %s" % [
		bot_turns_per_half,
		format_tiebreaker_label(bot_tiebreaker_mode),
		clock_txt,
	]


static func _snap_render_scale(val: float) -> float:
	var best: float = 1.0
	var best_diff: float = INF
	for candidate: float in VALID_RENDER_SCALES:
		var diff: float = absf(val - candidate)
		if diff < best_diff:
			best_diff = diff
			best = candidate
	return best
