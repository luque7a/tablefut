class_name MainMenuScene
extends Node3D

## Dedicated Main Menu scene (run/main_scene).
## Renders the 3D diorama stadium purely as a decorative background (no match simulation,
## no CoreSim, no pieces) and routes to greybox_match.tscn when starting a match or lobby.

const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const PresetStoreScript: GDScript = preload("res://client/preset_store.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const MainMenuScript: GDScript = preload("res://client/main_menu.gd")

const MATCH_SCENE_PATH: String = "res://client/greybox_match.tscn"
const STADIUM_CENTER: Vector3 = Vector3(11.0, 0.25, 6.0)
const BASE_ORBIT_RADIUS: float = 19.5
const BASE_ORBIT_HEIGHT: float = 12.2
const ORBIT_SPEED_RAD: float = 0.14

var game_settings: GameSettingsScript = null
var player_profile: PlayerProfileLocalScript = null
var tactical_audio: TacticalAudioScript = null
var backdrop_pitch: PitchViewScript = null
var backdrop_camera: Camera3D = null
var menu_layer: CanvasLayer = null
var main_menu: MainMenuScript = null

var _built: bool = false
var _orbit_angle: float = 0.45


func _ready() -> void:
	build_scene()
	var web_invite: String = PlayerProfileLocalScript.get_web_url_invite()
	if not web_invite.is_empty():
		_transition_to_match({"mode": "multiplayer_lobby", "invite": web_invite})


func build_scene() -> void:
	if _built:
		return
	_built = true

	game_settings = GameSettingsScript.shared()
	player_profile = PlayerProfileLocalScript.new()
	player_profile.load_profile()

	if is_inside_tree():
		game_settings.apply_to_engine(get_viewport())

	# Decorative 3D diorama stadium background (no match simulation / no pieces)
	backdrop_pitch = PitchViewScript.new()
	backdrop_pitch.name = "BackdropPitchView"
	add_child(backdrop_pitch)
	backdrop_pitch.build_pitch()
	backdrop_pitch.apply_graphics_settings(game_settings)
	backdrop_pitch.visible = game_settings.menu_bg_3d_enabled

	backdrop_camera = Camera3D.new()
	backdrop_camera.name = "MenuBackdropCamera"
	backdrop_camera.fov = 36.0
	backdrop_camera.near = 0.2
	backdrop_camera.far = 140.0
	backdrop_camera.current = true
	add_child(backdrop_camera)
	_update_backdrop_camera()

	# Audio bank for settings preview & menu cues
	tactical_audio = TacticalAudioScript.new()
	tactical_audio.name = "TacticalAudio"
	add_child(tactical_audio)
	tactical_audio.build_audio_bank()
	tactical_audio.load_settings()

	# Main Menu UI Layer
	menu_layer = CanvasLayer.new()
	menu_layer.name = "MainMenuLayer"
	menu_layer.layer = 10
	add_child(menu_layer)

	main_menu = MainMenuScript.new()
	main_menu.name = "MainMenu"
	main_menu.set_use_embedded_customizer(true)
	main_menu.build_ui()
	main_menu.bind_audio(tactical_audio)
	main_menu.bind_settings(game_settings, player_profile, true)

	var cust := main_menu.get_customization_menu()
	if cust != null:
		cust.set_storage_path(PresetStoreScript.DEFAULT_STORAGE_PATH, true)
		cust.auto_save_to_disk = true
		_apply_preset_colors_to_backdrop(cust.get_active_preset())

	main_menu.play_bot_requested.connect(_on_play_bot_requested)
	main_menu.tutorial_requested.connect(_on_tutorial_requested)
	main_menu.sandbox_requested.connect(_on_sandbox_requested)
	main_menu.multiplayer_requested.connect(_on_multiplayer_requested)
	main_menu.team_coop_requested.connect(_on_team_coop_requested)
	main_menu.reconnect_session_requested.connect(_on_reconnect_requested)
	main_menu.launch_bot_with_preset_requested.connect(_on_launch_bot_with_preset)
	main_menu.launch_sandbox_with_preset_requested.connect(_on_launch_sandbox_with_preset)
	main_menu.preset_changed.connect(_apply_preset_colors_to_backdrop)
	main_menu.quit_requested.connect(_on_quit_requested)

	menu_layer.add_child(main_menu)
	main_menu.open_menu()
	_refresh_reconnect_banner()

	if not game_settings.video_changed.is_connected(_on_video_settings_changed):
		game_settings.video_changed.connect(_on_video_settings_changed)
	if not game_settings.controls_changed.is_connected(_on_controls_settings_changed):
		game_settings.controls_changed.connect(_on_controls_settings_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k_ev: InputEventKey = event as InputEventKey
		if k_ev.pressed and not k_ev.echo:
			var is_toggle_fs: bool = (
				k_ev.keycode == KEY_F11
				or ((k_ev.keycode == KEY_ENTER or k_ev.keycode == KEY_KP_ENTER) and k_ev.alt_pressed)
			)
			if is_toggle_fs and game_settings != null:
				game_settings.toggle_fullscreen(get_viewport(), true)
				var vp: Viewport = get_viewport()
				if vp != null:
					vp.set_input_as_handled()


func _process(delta: float) -> void:
	if not _built or backdrop_camera == null or game_settings == null:
		return
	if game_settings.menu_bg_3d_enabled and game_settings.menu_bg_orbit_enabled:
		step_orbit(delta)


func step_orbit(delta: float) -> void:
	_orbit_angle += delta * ORBIT_SPEED_RAD
	_update_backdrop_camera()


func get_orbit_angle() -> float:
	return _orbit_angle


func _update_backdrop_camera() -> void:
	if backdrop_camera == null:
		return
	var offset_x: float = sin(_orbit_angle) * 6.5
	var offset_z: float = cos(_orbit_angle * 0.65) * 2.2 + BASE_ORBIT_RADIUS
	var cam_pos: Vector3 = Vector3(
		STADIUM_CENTER.x + offset_x,
		BASE_ORBIT_HEIGHT,
		STADIUM_CENTER.z + offset_z
	)
	backdrop_camera.position = cam_pos
	var forward: Vector3 = (STADIUM_CENTER - cam_pos).normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var up: Vector3 = right.cross(forward).normalized()
	backdrop_camera.basis = Basis(right, up, -forward).orthonormalized()


func _apply_preset_colors_to_backdrop(preset: TeamPresetScript) -> void:
	if backdrop_pitch == null or preset == null:
		return
	var right_p: TeamPresetScript = preset.duplicate_preset() as TeamPresetScript
	right_p.primary_color = Color(0.88, 0.24, 0.22, 1.0)
	right_p.secondary_color = Color(0.96, 0.80, 0.20, 1.0)
	backdrop_pitch.apply_team_presets(preset, right_p)


func _refresh_reconnect_banner() -> void:
	if main_menu == null or player_profile == null:
		return
	var active_sess: Dictionary = player_profile.load_active_session()
	if not active_sess.is_empty():
		var secs_rem: int = int(ceil(float(active_sess.get("seconds_remaining", 0.0))))
		main_menu.set_reconnect_banner_visible(true, "↻ Reconectar à Partida em Andamento (%ds)" % secs_rem)
	else:
		main_menu.set_reconnect_banner_visible(false)


func _on_video_settings_changed() -> void:
	if game_settings == null:
		return
	if is_inside_tree():
		game_settings.apply_to_engine(get_viewport())
	if backdrop_pitch != null:
		backdrop_pitch.visible = game_settings.menu_bg_3d_enabled
		backdrop_pitch.apply_graphics_settings(game_settings)


func _on_controls_settings_changed() -> void:
	if game_settings == null or backdrop_pitch == null:
		return
	backdrop_pitch.set_grid_visible(game_settings.grid_visible)
	backdrop_pitch.set_grid_opacity(game_settings.grid_opacity)


func _transition_to_match(payload: Dictionary) -> void:
	GameSettingsScript.set_pending_launch(payload)
	if is_inside_tree() and get_tree() != null:
		get_tree().change_scene_to_file(MATCH_SCENE_PATH)


func _on_play_bot_requested(bot_profile_id: String) -> void:
	_transition_to_match({"mode": "bot", "bot_profile_id": bot_profile_id})


func _on_launch_bot_with_preset(preset: TeamPresetScript) -> void:
	var bot_id: String = main_menu.get_selected_bot_profile() if main_menu != null else ""
	_transition_to_match({
		"mode": "bot",
		"bot_profile_id": bot_id,
		"custom_preset": preset,
	})


func _on_tutorial_requested(lesson_number: int) -> void:
	_transition_to_match({"mode": "tutorial", "lesson_number": lesson_number})


func _on_sandbox_requested() -> void:
	_transition_to_match({"mode": "sandbox"})


func _on_launch_sandbox_with_preset(preset: TeamPresetScript) -> void:
	_transition_to_match({
		"mode": "sandbox",
		"custom_preset": preset,
	})


func _on_multiplayer_requested() -> void:
	_transition_to_match({"mode": "multiplayer_lobby"})


func _on_team_coop_requested() -> void:
	_transition_to_match({"mode": "team_coop_lobby"})


func _on_reconnect_requested() -> void:
	_transition_to_match({"mode": "reconnect"})


func _on_quit_requested() -> void:
	if is_inside_tree() and get_tree() != null:
		get_tree().quit()
