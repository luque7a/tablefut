class_name GreyboxMatch
extends Node3D

## Vertical Slice 3D Diorama match harness wiring MainMenu, PitchView, CameraRig,
## PlaybackController, CinematicReplayController, InputController, TacticalOverlays,
## GhostPreview, SandboxMode, Bot Matches, and Interactive Tutorial over LocalMatchHost
## (GDD v1.7 Sections 1, 2, 3, 8.2, 8.3, 8.4).

enum MatchMode {
	SANDBOX = 0,
	BOT_MATCH = 1,
	TUTORIAL = 2,
	ONLINE_PVP = 3,
	ONLINE_TEAM_COOP = 4,
}

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const LocalMatchHostScript: GDScript = preload("res://server/local_match_host.gd")
const BotBaseScript: GDScript = preload("res://bots/bot_base.gd")
const TutorialManagerScript: GDScript = preload("res://tutorial/tutorial_manager.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const PlaybackControllerScript: GDScript = preload("res://client/playback_controller.gd")
const CinematicReplayControllerScript: GDScript = preload("res://client/cinematic_replay.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const TacticalOverlaysScript: GDScript = preload("res://client/tactical_overlays.gd")
const GhostPreviewScript: GDScript = preload("res://client/ghost_preview.gd")
const SandboxModeScript: GDScript = preload("res://client/sandbox_mode.gd")
const CustomizationMenuScript: GDScript = preload("res://client/customization_menu.gd")
const PresetStoreScript: GDScript = preload("res://client/preset_store.gd")
const MainMenuScript: GDScript = preload("res://client/main_menu.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const AudioSettingsPanelScript: GDScript = preload("res://client/audio_settings_panel.gd")
const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")
const PauseMenuScript: GDScript = preload("res://client/pause_menu.gd")
const MatchHUDScript: GDScript = preload("res://client/match_hud.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const NetClientScript: GDScript = preload("res://client/net_client.gd")
const LocalHostManagerScript: GDScript = preload("res://client/local_host_manager.gd")
const MultiplayerLobbyScript: GDScript = preload("res://client/multiplayer_lobby.gd")
const TeamLobbyUIScript: GDScript = preload("res://client/team_lobby_ui.gd")
const TeamRosterAllocatorScript: GDScript = preload("res://server/team_roster_allocator.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const FUTIC_END_TURN_ICON_PATH: String = "res://client/assets/brand/icon_end_turn.svg"

var pitch_view: PitchViewScript = null
var camera_rig: CameraRigScript = null
var playback_controller: PlaybackControllerScript = null
var cinematic_replay: CinematicReplayControllerScript = null
var input_controller: InputControllerScript = null
var tactical_overlays: TacticalOverlaysScript = null
var ghost_preview: GhostPreviewScript = null
var sandbox_mode: SandboxModeScript = null
var local_host: LocalMatchHostScript = null
var tutorial_manager: TutorialManagerScript = null
var tactical_audio: TacticalAudioScript = null
var match_hud: MatchHUDScript = null
var player_profile: PlayerProfileLocalScript = null
var game_settings: GameSettingsScript = null
var net_client: NetClientScript = null
var local_host_manager: LocalHostManagerScript = null
var multiplayer_lobby: MultiplayerLobbyScript = null
var team_lobby_ui: TeamLobbyUIScript = null

var match_mode: int = MatchMode.SANDBOX
var active_bot_profile_id: String = BotBaseScript.PROFILE_DEFENSIVE_COUNTER

var status_label: Label = null
var overlay_label: Label = null
var ghost_label: Label = null
var cooldowns_label: Label = null
var skills_label: Label = null
var replay_banner_label: Label = null
var customization_menu: CustomizationMenuScript = null
var main_menu: MainMenuScript = null
var pause_menu: PauseMenuScript = null

var _hud_layer: CanvasLayer = null
var _menu_layer: CanvasLayer = null
var _lobby_layer: CanvasLayer = null
var _pause_layer: CanvasLayer = null
var _settings_layer: CanvasLayer = null
var _customizer_layer: CanvasLayer = null
var _controls_tip_label: Label = null
var _btn_menu: Button = null
var _btn_audio_settings: Button = null
var _btn_forfeit: Button = null
var _online_side_label: Label = null
var _btn_open_customizer: Button = null
var _btn_replay: Button = null
var _audio_settings_modal: PanelContainer = null
var _audio_settings_panel: AudioSettingsPanelScript = null
var _pass_config_panel: PanelContainer = null
var _pass_config_label: Label = null
var _btn_pass_cfg_low: Button = null
var _btn_pass_cfg_high: Button = null
var _btn_pass_cfg_p1: Button = null
var _btn_pass_cfg_p2: Button = null
var _btn_pass_cfg_cancel: Button = null
var _action_bar_panel: PanelContainer = null
var _skill_action_buttons: Array[Button] = []
var _btn_confirm_turn: Button = null
var _btn_undo: Button = null
var _btn_clear_player: Button = null
var _btn_pass_height: Button = null
var _btn_slide_tackle: Button = null
var _btn_camera_toggle: Button = null
var _btn_ghost_toggle: Button = null
var _skills_hud_panel: PanelContainer = null
var _cooldowns_peek_panel: PanelContainer = null
var _cooldowns_peek_content: HBoxContainer = null

var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _pass_mode_toast_active: bool = false

var _tutorial_panel: PanelContainer = null
var _tutorial_title_label: Label = null
var _tutorial_instruction_label: Label = null
var _tutorial_feedback_label: Label = null
var _btn_tutorial_reset: Button = null
var _btn_tutorial_next: Button = null

var _penalty_panel: PanelContainer = null
var _penalty_prompt_label: Label = null
var _penalty_slider: HSlider = null
var _penalty_confirm_btn: Button = null

var _pending_auto_replay_index: int = -1
var _pending_finish_msg: Dictionary = {}
var _pending_penalty_active: bool = false
var _opened_customizer_from_menu: bool = false
var _opened_customizer_from_lobby: bool = false
var _opened_customizer_from_team_lobby: bool = false
var _last_tutorial_feedback: String = ""
var _last_tutorial_completed: bool = false

# Online PvP runtime state
var _online_state: MatchStateScript = null
var _online_team_id: int = SimConstantsScript.TeamSide.LEFT
var _online_room_id: String = ""
var _online_room_code: String = ""
var _online_session_token: String = ""
var _online_public_ws_url: String = ""
var _online_is_host: bool = false
var _online_clocks_enabled: bool = true
var _online_turn_max_sec: float = 50.0
var _online_bank_max_sec: float = 120.0
var _online_turn_submitted: bool = false
var _online_opponent_ready: bool = false
var _online_self_preset_locked: bool = false
var _online_in_tech_pause: bool = false
var _online_waiting_planning_ack: bool = false
var _online_last_resolved_turn: int = 0
var _online_penalty_kicking_team: int = SimConstantsScript.TeamSide.LEFT
var _online_penalty_submitted: bool = false
var _online_penalty_score_left: int = 0
var _online_penalty_score_right: int = 0
var _online_pending_create_rules: Dictionary = {}
var _online_pending_join_code: String = ""
var _online_pending_reconnect: Dictionary = {}
var _coop_active: bool = false
var _coop_self_peer_id: int = -1
var _coop_shared_gk_on_five: bool = false
var _coop_shared_gk_active: bool = false
var _coop_pid_to_owner: Dictionary = {}
var _coop_peer_meta: Dictionary = {}
var _coop_ready_count: int = 0
var _coop_online_count: int = 0
var _coop_pending_create_opts: Dictionary = {}
var _coop_pending_join_code: String = ""
var _coop_dirty_drafts: Dictionary = {} # player_id -> {"p1": PhaseOrder, "p2": PhaseOrder}
var _coop_draft_throttle_accum: float = 0.0
var _forfeit_confirm_timer: float = 0.0
var _online_club_left: String = "Azul"
var _online_club_right: String = "Vermelho"


func _ready() -> void:
	player_profile = PlayerProfileLocalScript.new()
	player_profile.load_profile()
	_build_nodes()
	if customization_menu != null:
		customization_menu.set_storage_path(PresetStoreScript.DEFAULT_STORAGE_PATH, true)
	var launch: Dictionary = GameSettingsScript.consume_pending_launch()
	if not launch.is_empty():
		var l_mode: String = str(launch.get("mode", ""))
		var custom_p: TeamPresetScript = launch.get("custom_preset", null) as TeamPresetScript
		match l_mode:
			"bot":
				start_bot_match(str(launch.get("bot_profile_id", BotBaseScript.PROFILE_DEFENSIVE_COUNTER)), custom_p)
			"tutorial":
				start_tutorial_lesson(int(launch.get("lesson_number", 1)))
			"sandbox":
				start_sandbox_mode(custom_p)
			"multiplayer_lobby":
				open_multiplayer_lobby()
				var inv: String = str(launch.get("invite", ""))
				if not inv.is_empty() and multiplayer_lobby != null:
					multiplayer_lobby.prefill_invite(inv)
			"team_coop_lobby":
				open_team_coop_lobby()
			"reconnect":
				_start_local_sandbox_match()
				_on_menu_reconnect_requested()
			_:
				_start_local_sandbox_match()
				show_main_menu()
		return
	_start_local_sandbox_match()
	var web_invite: String = PlayerProfileLocalScript.get_web_url_invite()
	if not web_invite.is_empty():
		open_multiplayer_lobby()
		if multiplayer_lobby != null:
			multiplayer_lobby.prefill_invite(web_invite)
	else:
		show_main_menu()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false
	if _forfeit_confirm_timer > 0.0:
		_forfeit_confirm_timer = maxf(0.0, _forfeit_confirm_timer - delta)
		if _forfeit_confirm_timer <= 0.0 and _btn_forfeit != null:
			_btn_forfeit.text = "Desistir"
	if _coop_active and not _coop_dirty_drafts.is_empty():
		_coop_draft_throttle_accum += delta
		if _coop_draft_throttle_accum >= 0.10:
			_coop_draft_throttle_accum = 0.0
			_flush_coop_draft_updates()
	_poll_bot_match_clocks(delta)


func _poll_bot_match_clocks(delta: float) -> void:
	if match_mode != MatchMode.BOT_MATCH or local_host == null:
		return
	var room: MatchRoomScript = local_host.get_room()
	if room == null or not room.config.clocks_enabled:
		return
	if room.room_state != MatchRoomScript.RoomState.PLANNING:
		return
	var modal_open: bool = (
		(main_menu != null and main_menu.visible)
		or (pause_menu != null and pause_menu.visible)
		or (customization_menu != null and customization_menu.visible)
		or (multiplayer_lobby != null and multiplayer_lobby.visible)
		or (team_lobby_ui != null and team_lobby_ui.visible)
	)
	if modal_open:
		return
	if playback_controller != null and playback_controller.is_playing():
		return
	if cinematic_replay != null and cinematic_replay.is_replaying():
		return

	local_host.poll(delta)
	var msgs: Array[Dictionary] = local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)

	var resolved_b64: String = ""
	var resolved_turn: int = 0
	var direct_finish: Dictionary = {}
	for m: Dictionary in msgs:
		var m_type: String = str(m.get("type", ""))
		var payload: Dictionary = m.get("payload", {}) as Dictionary
		if m_type == ServerProtocolScript.MSG_TURN_RESOLVED:
			resolved_b64 = str(payload.get("packet_b64", ""))
			resolved_turn = int(payload.get("turn_number", 0))
		elif m_type == ServerProtocolScript.MSG_MATCH_FINISHED:
			if not resolved_b64.is_empty():
				_pending_finish_msg = m
			else:
				direct_finish = m
		elif m_type == ServerProtocolScript.MSG_PENALTY_STARTED:
			_pending_penalty_active = true

	if not resolved_b64.is_empty():
		_on_sandbox_turn_packet_ready(resolved_b64, resolved_turn)
		return
	if not direct_finish.is_empty():
		if input_controller != null:
			input_controller.input_enabled = false
		if match_hud != null:
			match_hud.handle_server_message(direct_finish)
		return

	var left_slot: MatchRoomScript.PlayerSlot = room.get_slot(SimConstantsScript.TeamSide.LEFT)
	if match_hud != null and left_slot != null:
		match_hud.update_clocks(
			left_slot.turn_remaining,
			left_slot.bank_remaining,
			true,
			room.config.turn_time_seconds,
			room.config.bank_time_seconds
		)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k_fs: InputEventKey = event as InputEventKey
		if k_fs.pressed and not k_fs.echo:
			var is_toggle_fs: bool = (
				k_fs.keycode == KEY_F11
				or ((k_fs.keycode == KEY_ENTER or k_fs.keycode == KEY_KP_ENTER) and k_fs.alt_pressed)
			)
			if is_toggle_fs and game_settings != null:
				game_settings.toggle_fullscreen(get_viewport(), true)
				var vp_fs: Viewport = get_viewport()
				if vp_fs != null:
					vp_fs.set_input_as_handled()
				return
	if pause_menu != null and pause_menu.visible:
		if event is InputEventKey:
			var k_pause: InputEventKey = event as InputEventKey
			if k_pause.pressed and not k_pause.echo and k_pause.keycode == KEY_ESCAPE:
				close_pause_menu()
				var vp_p: Viewport = get_viewport()
				if vp_p != null:
					vp_p.set_input_as_handled()
		return
	if _audio_settings_modal != null and _audio_settings_modal.visible:
		if event is InputEventKey:
			var k_aud: InputEventKey = event as InputEventKey
			if k_aud.pressed and not k_aud.echo and k_aud.keycode == KEY_ESCAPE:
				close_audio_settings_modal()
				var vp_a: Viewport = get_viewport()
				if vp_a != null:
					vp_a.set_input_as_handled()
		return
	if (main_menu != null and main_menu.visible) or (customization_menu != null and customization_menu.visible) or (multiplayer_lobby != null and multiplayer_lobby.visible) or (team_lobby_ui != null and team_lobby_ui.visible):
		return

	if cinematic_replay != null and cinematic_replay.is_replaying():
		if event is InputEventKey:
			var r_key: InputEventKey = event as InputEventKey
			if r_key.pressed and not r_key.echo and (
				r_key.keycode == KEY_ESCAPE
				or r_key.keycode == KEY_X
				or r_key.keycode == KEY_SPACE
			):
				cinematic_replay.skip_replay()
				var vp_r: Viewport = get_viewport()
				if vp_r != null:
					vp_r.set_input_as_handled()
				return

	if match_mode == MatchMode.SANDBOX and sandbox_mode != null and sandbox_mode.placement_mode and camera_rig != null:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				var hit: Dictionary = camera_rig.screen_point_to_pitch(mb.position)
				if bool(hit.get("hit", false)):
					var sim_pos: Vector2 = hit["sim_pos"] as Vector2
					if mb.pressed:
						sandbox_mode.begin_drag(sim_pos)
					else:
						sandbox_mode.end_drag(sim_pos)
				var vp_mb: Viewport = get_viewport()
				if vp_mb != null:
					vp_mb.set_input_as_handled()
				return
		elif event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var hit_m: Dictionary = camera_rig.screen_point_to_pitch(mm.position)
			if bool(hit_m.get("hit", false)):
				if sandbox_mode.update_drag(hit_m["sim_pos"] as Vector2):
					var vp_mm: Viewport = get_viewport()
					if vp_mm != null:
						vp_mm.set_input_as_handled()
			return

	if event is InputEventMouseMotion and camera_rig != null and tactical_overlays != null:
		if input_controller != null and input_controller.input_enabled and not input_controller.is_dragging() and not input_controller.pass_aim_armed:
			var mm_hover: InputEventMouseMotion = event as InputEventMouseMotion
			var hit_hover: Dictionary = camera_rig.screen_point_to_pitch(mm_hover.position)
			if bool(hit_hover.get("hit", false)):
				var hover_pos: Vector2 = hit_hover["sim_pos"] as Vector2
				if PitchViewScript.is_inside_pitch(hover_pos):
					tactical_overlays.set_hover_cell(hover_pos)
				else:
					tactical_overlays.set_hover_cell(null)
			else:
				tactical_overlays.set_hover_cell(null)

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_TAB:
			if playback_controller != null:
				playback_controller.set_slow_motion(not playback_controller.is_slow_motion())
				_refresh_status_label()
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
		elif key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_C:
			if cinematic_replay != null and not cinematic_replay.is_replaying():
				if cinematic_replay.play_latest_highlight_or_turn() and input_controller != null:
					input_controller.input_enabled = false
				var vp_c: Viewport = get_viewport()
				if vp_c != null:
					vp_c.set_input_as_handled()
		elif key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_M:
			if tactical_audio != null:
				tactical_audio.toggle_mute()
				if match_hud != null:
					match_hud.bind_audio(tactical_audio)
			var vp_m: Viewport = get_viewport()
			if vp_m != null:
				vp_m.set_input_as_handled()
		elif key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			if input_controller == null or not input_controller.pass_aim_armed:
				open_pause_menu("pause")
				var vp_esc: Viewport = get_viewport()
				if vp_esc != null:
					vp_esc.set_input_as_handled()


func _build_nodes() -> void:
	game_settings = GameSettingsScript.shared()
	if not game_settings.video_changed.is_connected(_on_live_video_settings_changed):
		game_settings.video_changed.connect(_on_live_video_settings_changed)
	if not game_settings.controls_changed.is_connected(_on_live_controls_settings_changed):
		game_settings.controls_changed.connect(_on_live_controls_settings_changed)
	if not game_settings.gameplay_changed.is_connected(_on_live_gameplay_settings_changed):
		game_settings.gameplay_changed.connect(_on_live_gameplay_settings_changed)

	pitch_view = PitchViewScript.new()
	pitch_view.name = "PitchView"
	add_child(pitch_view)

	camera_rig = CameraRigScript.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	playback_controller = PlaybackControllerScript.new()
	playback_controller.name = "PlaybackController"
	playback_controller.bind_pitch_view(pitch_view)
	add_child(playback_controller)

	tactical_audio = TacticalAudioScript.new()
	tactical_audio.name = "TacticalAudio"
	add_child(tactical_audio)
	tactical_audio.build_audio_bank()
	tactical_audio.bind_playback_controller(playback_controller)

	cinematic_replay = CinematicReplayControllerScript.new()
	cinematic_replay.name = "CinematicReplayController"
	cinematic_replay.bind_controllers(playback_controller, camera_rig, pitch_view)
	add_child(cinematic_replay)

	input_controller = InputControllerScript.new()
	input_controller.name = "InputController"
	input_controller.bind_scene(pitch_view, camera_rig)
	add_child(input_controller)

	tactical_overlays = TacticalOverlaysScript.new()
	tactical_overlays.name = "TacticalOverlays"
	add_child(tactical_overlays)

	ghost_preview = GhostPreviewScript.new()
	ghost_preview.name = "GhostPreview"
	add_child(ghost_preview)

	sandbox_mode = SandboxModeScript.new()
	sandbox_mode.name = "SandboxMode"
	add_child(sandbox_mode)
	local_host = sandbox_mode.get_host()

	local_host_manager = LocalHostManagerScript.new()
	local_host_manager.name = "LocalHostManager"
	add_child(local_host_manager)
	local_host_manager.host_ready.connect(_on_local_host_ready)
	local_host_manager.host_failed.connect(_on_local_host_failed)
	var tun: Node = local_host_manager.ensure_tunnel()
	tun.download_progress.connect(func(rec: int, tot: int) -> void:
		if multiplayer_lobby != null:
			multiplayer_lobby.set_cloudflared_download_progress(rec, tot, true)
	)
	tun.download_finished.connect(_on_cloudflared_download_finished)

	net_client = NetClientScript.new()
	net_client.name = "NetClient"
	add_child(net_client)
	net_client.connected.connect(_on_net_connected)
	net_client.disconnected.connect(_on_net_disconnected)
	net_client.message_received.connect(_on_net_message_received)
	net_client.connection_error.connect(_on_net_connection_error)
	net_client.latency_updated.connect(func(_ms: int) -> void: _refresh_online_side_label())
	net_client.reconnecting.connect(func(attempt: int, secs: float) -> void:
		show_toast("Reconectando (tentativa %d) — %ds restantes..." % [attempt, int(ceil(secs))], true)
	)

	var hud: CanvasLayer = CanvasLayer.new()
	hud.name = "GreyboxHUD"
	_hud_layer = hud
	add_child(hud)

	_btn_menu = Button.new()
	_btn_menu.name = "MenuButton"
	_btn_menu.text = "☰ Menu"
	_btn_menu.position = Vector2(14.0, 10.0)
	_btn_menu.custom_minimum_size = Vector2(78.0, 26.0)
	_btn_menu.focus_mode = Control.FOCUS_NONE
	_btn_menu.theme = FuticBrandScript.get_theme()
	FuticBrandScript.apply_secondary_button(_btn_menu, 8, 2)
	_btn_menu.pressed.connect(func() -> void: open_pause_menu("pause"))
	hud.add_child(_btn_menu)

	_btn_audio_settings = Button.new()
	_btn_audio_settings.name = "AudioSettingsButton"
	_btn_audio_settings.text = "⚙ Config"
	_btn_audio_settings.position = Vector2(98.0, 10.0)
	_btn_audio_settings.custom_minimum_size = Vector2(82.0, 26.0)
	_btn_audio_settings.focus_mode = Control.FOCUS_NONE
	_btn_audio_settings.theme = FuticBrandScript.get_theme()
	FuticBrandScript.apply_secondary_button(_btn_audio_settings, 8, 2)
	_btn_audio_settings.pressed.connect(func() -> void: open_pause_menu("settings"))
	hud.add_child(_btn_audio_settings)

	_btn_forfeit = Button.new()
	_btn_forfeit.name = "ForfeitButton"
	_btn_forfeit.text = "Desistir"
	_btn_forfeit.position = Vector2(186.0, 10.0)
	_btn_forfeit.custom_minimum_size = Vector2(80.0, 26.0)
	_btn_forfeit.focus_mode = Control.FOCUS_NONE
	_btn_forfeit.theme = FuticBrandScript.get_theme()
	FuticBrandScript.apply_alert_button(_btn_forfeit, 8, 2)
	_btn_forfeit.visible = false
	_btn_forfeit.pressed.connect(_on_forfeit_button_pressed)
	hud.add_child(_btn_forfeit)

	_online_side_label = Label.new()
	_online_side_label.name = "OnlineSideLabel"
	_online_side_label.position = Vector2(14.0, 44.0)
	_online_side_label.size = Vector2(680.0, 24.0)
	_online_side_label.add_theme_font_size_override("font_size", 13)
	_online_side_label.modulate = FuticBrandScript.GOLD
	_online_side_label.visible = false
	hud.add_child(_online_side_label)

	status_label = Label.new()
	status_label.name = "StatusLabel"
	status_label.position = Vector2(188.0, 12.0)
	status_label.size = Vector2(616.0, 24.0)
	status_label.custom_minimum_size = Vector2(0.0, 24.0)
	status_label.clip_text = true
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.add_theme_font_size_override("font_size", 13)
	hud.add_child(status_label)

	sandbox_mode.build_toolbar(hud)

	overlay_label = Label.new()
	overlay_label.name = "OverlayMetricsLabel"
	overlay_label.position = Vector2(14.0, 82.0)
	hud.add_child(overlay_label)

	ghost_label = Label.new()
	ghost_label.name = "GhostPreviewLabel"
	ghost_label.position = Vector2(14.0, 108.0)
	ghost_label.visible = false
	hud.add_child(ghost_label)

	cooldowns_label = Label.new()
	cooldowns_label.name = "CooldownsPeekLabel"
	cooldowns_label.position = Vector2(14.0, 134.0)
	cooldowns_label.visible = false
	hud.add_child(cooldowns_label)

	_cooldowns_peek_panel = PanelContainer.new()
	_cooldowns_peek_panel.name = "CooldownsPeekPanel"
	_cooldowns_peek_panel.position = Vector2(14.0, 128.0)
	_cooldowns_peek_panel.custom_minimum_size = Vector2(740.0, 0.0)
	_cooldowns_peek_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldowns_peek_panel.visible = false
	_cooldowns_peek_panel.add_theme_stylebox_override(
		"panel",
		_make_hud_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.96), FuticBrandScript.GOLD, 3)
	)
	_cooldowns_peek_panel.theme = FuticBrandScript.get_theme()
	hud.add_child(_cooldowns_peek_panel)

	var cd_vbox: VBoxContainer = VBoxContainer.new()
	cd_vbox.add_theme_constant_override("separation", 6)
	_cooldowns_peek_panel.add_child(cd_vbox)

	var cd_title: Label = Label.new()
	cd_title.text = "COOLDOWNS DOS 12 ATLETAS (Espaço)"
	cd_title.add_theme_font_size_override("font_size", 13)
	cd_title.modulate = FuticBrandScript.GOLD
	cd_vbox.add_child(cd_title)

	_cooldowns_peek_content = HBoxContainer.new()
	_cooldowns_peek_content.name = "CooldownsPeekColumns"
	_cooldowns_peek_content.add_theme_constant_override("separation", 10)
	cd_vbox.add_child(_cooldowns_peek_content)

	_skills_hud_panel = PanelContainer.new()
	_skills_hud_panel.name = "SkillsHudPanel"
	_skills_hud_panel.position = Vector2(14.0, 198.0)
	_skills_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_hud_panel.theme = FuticBrandScript.get_theme()
	_skills_hud_panel.add_theme_stylebox_override(
		"panel",
		_make_hud_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.92), FuticBrandScript.BRONZE, 3)
	)
	hud.add_child(_skills_hud_panel)

	skills_label = Label.new()
	skills_label.name = "SkillsHudLabel"
	skills_label.add_theme_font_size_override("font_size", 12)
	skills_label.modulate = FuticBrandScript.CHALK
	_skills_hud_panel.add_child(skills_label)

	_btn_open_customizer = Button.new()
	_btn_open_customizer.name = "OpenCustomizerButton"
	_btn_open_customizer.text = "Customizar (310 pts)"
	_btn_open_customizer.position = Vector2(14.0, 164.0)
	_btn_open_customizer.visible = false
	_btn_open_customizer.focus_mode = Control.FOCUS_NONE
	_btn_open_customizer.pressed.connect(func() -> void:
		_opened_customizer_from_menu = false
		toggle_customization_menu()
	)
	hud.add_child(_btn_open_customizer)

	_btn_replay = Button.new()
	_btn_replay.name = "ReplayButton"
	_btn_replay.text = "Replay (C)"
	_btn_replay.position = Vector2(14.0, 164.0)
	_btn_replay.focus_mode = Control.FOCUS_NONE
	_btn_replay.pressed.connect(_on_replay_button_pressed)
	hud.add_child(_btn_replay)

	replay_banner_label = Label.new()
	replay_banner_label.name = "ReplayBannerLabel"
	replay_banner_label.position = Vector2(14.0, 226.0)
	replay_banner_label.visible = false
	hud.add_child(replay_banner_label)

	_build_tactical_action_bar(hud)
	_build_pass_config_panel(hud)
	_build_toast_banner(hud)
	_build_tutorial_panel(hud)
	_build_penalty_panel(hud)

	match_hud = MatchHUDScript.new()
	match_hud.name = "MatchHUD"
	add_child(match_hud)
	match_hud.build_hud()
	match_hud.bind_audio(tactical_audio)
	match_hud.rematch_requested.connect(_on_match_hud_rematch)
	match_hud.close_end_screen_requested.connect(_on_match_hud_closed)
	match_hud.watch_highlight_requested.connect(func() -> void:
		if match_hud != null:
			match_hud.hide_match_finished()
		_on_replay_button_pressed()
	)

	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MainMenuLayer"
	_menu_layer.layer = 10
	add_child(_menu_layer)

	main_menu = MainMenuScript.new()
	main_menu.name = "MainMenu"
	main_menu.visible = false
	main_menu.set_use_embedded_customizer(false)
	main_menu.build_ui()
	main_menu.bind_audio(tactical_audio)
	main_menu.bind_settings(game_settings, player_profile, true)
	main_menu.play_bot_requested.connect(_on_menu_play_bot_requested)
	main_menu.tutorial_requested.connect(_on_menu_tutorial_requested)
	main_menu.sandbox_requested.connect(_on_menu_sandbox_requested)
	main_menu.customize_requested.connect(_on_menu_customize_requested)
	main_menu.multiplayer_requested.connect(open_multiplayer_lobby)
	main_menu.team_coop_requested.connect(open_team_coop_lobby)
	main_menu.reconnect_session_requested.connect(_on_menu_reconnect_requested)
	main_menu.quit_requested.connect(_on_menu_quit_requested)
	_menu_layer.add_child(main_menu)

	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseMenuLayer"
	_pause_layer.layer = 11
	add_child(_pause_layer)

	pause_menu = PauseMenuScript.new()
	pause_menu.name = "PauseMenu"
	pause_menu.visible = false
	pause_menu.build_ui()
	pause_menu.bind(game_settings, tactical_audio, player_profile, true)
	pause_menu.resume_requested.connect(close_pause_menu)
	pause_menu.restart_requested.connect(_on_pause_restart_requested)
	pause_menu.return_to_menu_requested.connect(return_to_main_menu_scene)
	_pause_layer.add_child(pause_menu)

	_lobby_layer = CanvasLayer.new()
	_lobby_layer.name = "MultiplayerLobbyLayer"
	_lobby_layer.layer = 11
	add_child(_lobby_layer)

	multiplayer_lobby = MultiplayerLobbyScript.new()
	multiplayer_lobby.name = "MultiplayerLobby"
	multiplayer_lobby.visible = false
	multiplayer_lobby.build_ui()
	multiplayer_lobby.close_requested.connect(_on_lobby_close_requested)
	multiplayer_lobby.open_customizer_requested.connect(_on_lobby_open_customizer_requested)
	multiplayer_lobby.team_coop_mode_requested.connect(open_team_coop_lobby)
	multiplayer_lobby.host_room_requested.connect(_on_lobby_host_room_requested)
	multiplayer_lobby.join_room_requested.connect(_on_lobby_join_room_requested)
	multiplayer_lobby.lock_preset_requested.connect(_on_lobby_lock_preset_requested)
	multiplayer_lobby.leave_room_requested.connect(_on_lobby_leave_room_requested)
	multiplayer_lobby.download_cloudflared_requested.connect(_on_lobby_download_cloudflared_requested)
	multiplayer_lobby.nickname_changed.connect(func(new_nick: String) -> void:
		if player_profile != null:
			player_profile.set_nickname(new_nick, true)
	)
	_lobby_layer.add_child(multiplayer_lobby)

	team_lobby_ui = TeamLobbyUIScript.new()
	team_lobby_ui.name = "TeamLobbyUI"
	team_lobby_ui.visible = false
	team_lobby_ui.build_ui()
	team_lobby_ui.close_requested.connect(func() -> void:
		if not _online_room_id.is_empty():
			_leave_online_room_and_cleanup(true)
		team_lobby_ui.visible = false
		open_multiplayer_lobby()
	)
	team_lobby_ui.open_customizer_requested.connect(func() -> void:
		_opened_customizer_from_team_lobby = true
		team_lobby_ui.visible = false
		if customization_menu != null:
			customization_menu.visible = true
		_sync_overlay_visibility()
	)
	team_lobby_ui.create_team_room_requested.connect(_on_team_lobby_create_requested)
	team_lobby_ui.join_team_room_requested.connect(_on_team_lobby_join_requested)
	team_lobby_ui.switch_side_requested.connect(func(tid: int) -> void:
		if net_client != null:
			net_client.send_message(ServerProtocolScript.MSG_TEAM_SWITCH_SIDE, {"team_id": tid}, _online_room_id)
	)
	team_lobby_ui.swap_athletes_requested.connect(func(a: int, b: int) -> void:
		if net_client != null:
			net_client.send_message(ServerProtocolScript.MSG_TEAM_SWAP_ATHLETES, {"athlete_a": a, "athlete_b": b}, _online_room_id)
	)
	team_lobby_ui.toggle_shared_gk_requested.connect(func(en: bool) -> void:
		if net_client != null:
			net_client.send_message(ServerProtocolScript.MSG_TEAM_TOGGLE_SHARED_GK, {"enabled": en}, _online_room_id)
	)
	team_lobby_ui.lock_team_preset_requested.connect(func(p: TeamPresetScript) -> void:
		if net_client != null:
			net_client.send_message(ServerProtocolScript.MSG_TEAM_LOCK_PRESET, {"preset": ServerProtocolScript.team_preset_to_dict(p)}, _online_room_id)
	)
	team_lobby_ui.leave_room_requested.connect(_on_lobby_leave_room_requested)
	team_lobby_ui.download_cloudflared_requested.connect(_on_lobby_download_cloudflared_requested)
	team_lobby_ui.nickname_changed.connect(func(new_nick: String) -> void:
		if player_profile != null:
			player_profile.set_nickname(new_nick, true)
	)
	_lobby_layer.add_child(team_lobby_ui)

	_build_audio_settings_modal()

	_customizer_layer = CanvasLayer.new()
	_customizer_layer.name = "CustomizationMenuLayer"
	_customizer_layer.layer = 12
	add_child(_customizer_layer)

	customization_menu = CustomizationMenuScript.new()
	customization_menu.name = "CustomizationMenu"
	customization_menu.visible = false
	customization_menu.build_ui()
	customization_menu.refresh_all()
	customization_menu.launch_sandbox_requested.connect(_on_customizer_launch_sandbox)
	customization_menu.launch_bot_match_requested.connect(_on_customizer_launch_bot_match)
	customization_menu.close_requested.connect(_on_customizer_closed)
	_customizer_layer.add_child(customization_menu)

	camera_rig.mode_changed.connect(func(_m: int) -> void: _refresh_status_label())
	input_controller.player_selected.connect(func(_pid: int) -> void: _refresh_views_and_labels())
	input_controller.orders_changed.connect(func(_o: RefCounted) -> void: _refresh_views_and_labels())
	input_controller.pass_height_toggled.connect(func(_h: bool) -> void:
		_refresh_status_label()
		_refresh_pass_config_panel()
	)
	input_controller.slide_tackle_armed_changed.connect(func(_a: bool) -> void: _refresh_views_and_labels())
	input_controller.skill_armed_changed.connect(func(_s: String, _c: int) -> void: _refresh_status_label())
	input_controller.turn_confirmed.connect(_on_turn_confirmed)
	input_controller.input_rejected.connect(_on_input_rejected)
	input_controller.drag_preview_changed.connect(_on_drag_preview_changed)
	input_controller.pass_aim_armed_changed.connect(_on_pass_aim_armed_changed)
	input_controller.local_draft_changed.connect(_on_local_coop_draft_changed)

	tactical_overlays.space_peek_changed.connect(func(_a: bool) -> void: _refresh_views_and_labels())
	ghost_preview.toggled.connect(func(_e: bool) -> void: _refresh_views_and_labels())
	sandbox_mode.ghost_toggle_requested.connect(func() -> void: ghost_preview.toggle())
	sandbox_mode.placement_mode_changed.connect(_on_placement_mode_changed)
	sandbox_mode.control_mode_changed.connect(_on_control_mode_changed)
	sandbox_mode.state_changed.connect(_on_sandbox_state_changed)
	sandbox_mode.turn_packet_ready.connect(_on_sandbox_turn_packet_ready)

	playback_controller.frame_updated.connect(_on_playback_frame_updated)
	playback_controller.playback_finished.connect(_on_playback_finished)
	cinematic_replay.replay_started.connect(_on_cinematic_replay_started)
	cinematic_replay.replay_finished.connect(_on_cinematic_replay_finished)

	_apply_live_game_settings(true)


func _build_tactical_action_bar(hud: CanvasLayer) -> void:
	_action_bar_panel = PanelContainer.new()
	_action_bar_panel.name = "ActionBarPanel"
	_action_bar_panel.anchor_left = 0.0
	_action_bar_panel.anchor_right = 1.0
	_action_bar_panel.anchor_top = 1.0
	_action_bar_panel.anchor_bottom = 1.0
	_action_bar_panel.offset_left = 14.0
	_action_bar_panel.offset_right = -14.0
	_action_bar_panel.offset_top = -88.0
	_action_bar_panel.offset_bottom = -8.0
	var bar_style: StyleBoxFlat = _make_hud_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.94), FuticBrandScript.BRONZE, 3)
	_action_bar_panel.theme = FuticBrandScript.get_theme()
	_action_bar_panel.add_theme_stylebox_override("panel", bar_style)
	hud.add_child(_action_bar_panel)

	var bar_vbox: VBoxContainer = VBoxContainer.new()
	bar_vbox.add_theme_constant_override("separation", 4)
	_action_bar_panel.add_child(bar_vbox)

	var skill_row: HBoxContainer = HBoxContainer.new()
	skill_row.name = "SkillButtonsRow"
	skill_row.add_theme_constant_override("separation", 6)
	bar_vbox.add_child(skill_row)

	_skill_action_buttons.clear()
	var key_names: Array[String] = ["Q", "W", "E"]
	for i: int in range(3):
		var slot_idx: int = i
		var sb: Button = Button.new()
		sb.name = "SkillActionButton%d" % i
		sb.text = "[%s] —" % key_names[i]
		sb.custom_minimum_size = Vector2(148.0, 26.0)
		sb.clip_text = true
		sb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sb.add_theme_font_size_override("font_size", 12)
		sb.focus_mode = Control.FOCUS_NONE
		sb.disabled = true
		sb.pressed.connect(func() -> void:
			if input_controller != null and input_controller.input_enabled:
				input_controller.trigger_skill_slot(slot_idx)
		)
		skill_row.add_child(sb)
		_skill_action_buttons.append(sb)

	var tip_lbl: Label = Label.new()
	tip_lbl.name = "ControlsTipLabel"
	tip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tip_lbl.clip_text = true
	tip_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tip_lbl.add_theme_font_size_override("font_size", 12)
	tip_lbl.modulate = FuticBrandScript.PARCHMENT
	tip_lbl.text = "Arraste atleta: Etapa 1 | RMB (ou Shift+Esq) no atleta: Etapa 2 | 2x Esq/RMB: Passe/Chute | RMB vazio/Scroll: Câmera"
	_controls_tip_label = tip_lbl
	skill_row.add_child(tip_lbl)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.name = "ActionButtonsRow"
	btn_row.add_theme_constant_override("separation", 5)
	bar_vbox.add_child(btn_row)

	_btn_confirm_turn = Button.new()
	_btn_confirm_turn.name = "ConfirmTurnButton"
	_btn_confirm_turn.text = "CONFIRMAR TURNO (Enter)"
	_btn_confirm_turn.icon = FuticBrandScript.load_brand_icon(FUTIC_END_TURN_ICON_PATH, 20)
	_btn_confirm_turn.expand_icon = true
	_btn_confirm_turn.custom_minimum_size = Vector2(204.0, 32.0)
	_btn_confirm_turn.add_theme_font_size_override("font_size", 13)
	_btn_confirm_turn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_btn_confirm_turn, 10, 5)
	_btn_confirm_turn.pressed.connect(func() -> void:
		if input_controller != null and input_controller.input_enabled:
			input_controller.confirm_turn()
	)
	btn_row.add_child(_btn_confirm_turn)

	_btn_undo = Button.new()
	_btn_undo.name = "UndoButton"
	_btn_undo.text = "Desfazer (Ctrl+Z)"
	_btn_undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_undo.add_theme_font_size_override("font_size", 13)
	_btn_undo.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_secondary_button(_btn_undo, 8, 5)
	_btn_undo.pressed.connect(func() -> void:
		if input_controller != null and input_controller.input_enabled:
			input_controller.undo_last_order()
	)
	btn_row.add_child(_btn_undo)

	_btn_clear_player = Button.new()
	_btn_clear_player.name = "ClearPlayerButton"
	_btn_clear_player.text = "Limpar"
	_btn_clear_player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_clear_player.add_theme_font_size_override("font_size", 13)
	_btn_clear_player.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_alert_button(_btn_clear_player, 8, 5)
	_btn_clear_player.pressed.connect(func() -> void:
		if input_controller != null and input_controller.input_enabled:
			input_controller.clear_selected_player_orders()
	)
	btn_row.add_child(_btn_clear_player)

	_btn_pass_height = Button.new()
	_btn_pass_height.name = "PassHeightButton"
	_btn_pass_height.text = "Passe: Rasteiro (F)"
	_btn_pass_height.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_pass_height.add_theme_font_size_override("font_size", 13)
	_btn_pass_height.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_secondary_button(_btn_pass_height, 8, 5)
	_btn_pass_height.pressed.connect(func() -> void:
		if input_controller != null and input_controller.input_enabled:
			input_controller.toggle_pass_height()
	)
	btn_row.add_child(_btn_pass_height)

	_btn_slide_tackle = Button.new()
	_btn_slide_tackle.name = "SlideTackleButton"
	_btn_slide_tackle.text = "Carrinho (R)"
	_btn_slide_tackle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_slide_tackle.add_theme_font_size_override("font_size", 13)
	_btn_slide_tackle.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_secondary_button(_btn_slide_tackle, 8, 5)
	_btn_slide_tackle.pressed.connect(func() -> void:
		if input_controller != null and input_controller.input_enabled:
			input_controller.toggle_slide_tackle_mode()
	)
	btn_row.add_child(_btn_slide_tackle)

	_btn_camera_toggle = Button.new()
	_btn_camera_toggle.name = "CameraToggleButton"
	_btn_camera_toggle.text = "Câmera: 3D (V)"
	_btn_camera_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_camera_toggle.add_theme_font_size_override("font_size", 13)
	_btn_camera_toggle.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_secondary_button(_btn_camera_toggle, 8, 5)
	_btn_camera_toggle.pressed.connect(func() -> void:
		if camera_rig != null:
			camera_rig.toggle_mode()
	)
	btn_row.add_child(_btn_camera_toggle)

	_btn_ghost_toggle = Button.new()
	_btn_ghost_toggle.name = "GhostToggleButton"
	_btn_ghost_toggle.text = "Ghost (G)"
	_btn_ghost_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_ghost_toggle.add_theme_font_size_override("font_size", 13)
	_btn_ghost_toggle.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_secondary_button(_btn_ghost_toggle, 8, 5)
	_btn_ghost_toggle.pressed.connect(func() -> void:
		if ghost_preview != null:
			ghost_preview.toggle()
	)
	btn_row.add_child(_btn_ghost_toggle)


func _build_pass_config_panel(hud: CanvasLayer) -> void:
	_pass_config_panel = PanelContainer.new()
	_pass_config_panel.name = "PassConfigPanel"
	_pass_config_panel.anchor_left = 0.5
	_pass_config_panel.anchor_right = 0.5
	_pass_config_panel.anchor_top = 1.0
	_pass_config_panel.anchor_bottom = 1.0
	_pass_config_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pass_config_panel.offset_left = -330.0
	_pass_config_panel.offset_right = 330.0
	_pass_config_panel.offset_top = -132.0
	_pass_config_panel.offset_bottom = -94.0
	_pass_config_panel.visible = false
	var pass_style: StyleBoxFlat = _make_hud_panel_style(Color(FuticBrandScript.FIELD, 0.96), FuticBrandScript.GOLD, 3)
	_pass_config_panel.theme = FuticBrandScript.get_theme()
	_pass_config_panel.add_theme_stylebox_override("panel", pass_style)
	hud.add_child(_pass_config_panel)

	var p_row: HBoxContainer = HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	_pass_config_panel.add_child(p_row)

	_pass_config_label = Label.new()
	_pass_config_label.name = "PassConfigLabel"
	_pass_config_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pass_config_label.clip_text = true
	_pass_config_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_pass_config_label.add_theme_font_size_override("font_size", 12)
	_pass_config_label.text = "PASSE • Fase 1"
	p_row.add_child(_pass_config_label)

	_btn_pass_cfg_low = Button.new()
	_btn_pass_cfg_low.name = "PassConfigLowButton"
	_btn_pass_cfg_low.text = "Rasteiro"
	_btn_pass_cfg_low.add_theme_font_size_override("font_size", 12)
	_btn_pass_cfg_low.focus_mode = Control.FOCUS_NONE
	_btn_pass_cfg_low.pressed.connect(func() -> void:
		if input_controller != null:
			input_controller.set_pass_height(false)
	)
	p_row.add_child(_btn_pass_cfg_low)

	_btn_pass_cfg_high = Button.new()
	_btn_pass_cfg_high.name = "PassConfigHighButton"
	_btn_pass_cfg_high.text = "Alto"
	_btn_pass_cfg_high.add_theme_font_size_override("font_size", 12)
	_btn_pass_cfg_high.focus_mode = Control.FOCUS_NONE
	_btn_pass_cfg_high.pressed.connect(func() -> void:
		if input_controller != null:
			input_controller.set_pass_height(true)
	)
	p_row.add_child(_btn_pass_cfg_high)

	_btn_pass_cfg_p1 = Button.new()
	_btn_pass_cfg_p1.name = "PassConfigPhase1Button"
	_btn_pass_cfg_p1.text = "Fase 1"
	_btn_pass_cfg_p1.add_theme_font_size_override("font_size", 12)
	_btn_pass_cfg_p1.focus_mode = Control.FOCUS_NONE
	_btn_pass_cfg_p1.pressed.connect(func() -> void:
		if input_controller != null:
			input_controller.set_pass_aim_armed(true, 1)
	)
	p_row.add_child(_btn_pass_cfg_p1)

	_btn_pass_cfg_p2 = Button.new()
	_btn_pass_cfg_p2.name = "PassConfigPhase2Button"
	_btn_pass_cfg_p2.text = "Fase 2"
	_btn_pass_cfg_p2.add_theme_font_size_override("font_size", 12)
	_btn_pass_cfg_p2.focus_mode = Control.FOCUS_NONE
	_btn_pass_cfg_p2.pressed.connect(func() -> void:
		if input_controller != null:
			input_controller.set_pass_aim_armed(true, 2)
	)
	p_row.add_child(_btn_pass_cfg_p2)

	_btn_pass_cfg_cancel = Button.new()
	_btn_pass_cfg_cancel.name = "PassConfigCancelButton"
	_btn_pass_cfg_cancel.text = "Cancelar (Esc)"
	_btn_pass_cfg_cancel.add_theme_font_size_override("font_size", 12)
	_btn_pass_cfg_cancel.focus_mode = Control.FOCUS_NONE
	_btn_pass_cfg_cancel.pressed.connect(func() -> void:
		if input_controller != null:
			input_controller.set_pass_aim_armed(false)
	)
	p_row.add_child(_btn_pass_cfg_cancel)


func _build_audio_settings_modal() -> void:
	_settings_layer = CanvasLayer.new()
	_settings_layer.name = "AudioSettingsLayer"
	_settings_layer.layer = 11
	add_child(_settings_layer)

	_audio_settings_modal = PanelContainer.new()
	_audio_settings_modal.name = "AudioSettingsModal"
	_audio_settings_modal.visible = false
	_audio_settings_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_audio_settings_modal.offset_left = 0.0
	_audio_settings_modal.offset_top = 0.0
	_audio_settings_modal.offset_right = 0.0
	_audio_settings_modal.offset_bottom = 0.0
	var bg_style: StyleBoxFlat = StyleBoxFlat.new()
	bg_style.bg_color = Color(FuticBrandScript.NIGHT_TURF, 0.76)
	_audio_settings_modal.add_theme_stylebox_override("panel", bg_style)
	_audio_settings_modal.theme = FuticBrandScript.get_theme()
	_settings_layer.add_child(_audio_settings_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_audio_settings_modal.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.name = "AudioSettingsModalCard"
	card.custom_minimum_size = Vector2(520.0, 0.0)
	var card_style: StyleBoxFlat = _make_hud_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.98), FuticBrandScript.BRONZE, 3)
	card_style.content_margin_left = 20
	card_style.content_margin_right = 20
	card_style.content_margin_top = 16
	card_style.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	_audio_settings_panel = AudioSettingsPanelScript.new()
	_audio_settings_panel.name = "ModalAudioSettingsPanel"
	_audio_settings_panel.build_ui()
	_audio_settings_panel.set_close_button_visible(true)
	_audio_settings_panel.bind_audio(tactical_audio, true)
	_audio_settings_panel.close_requested.connect(close_audio_settings_modal)
	card.add_child(_audio_settings_panel)


func toggle_audio_settings_modal() -> void:
	if _audio_settings_modal == null:
		return
	if _audio_settings_modal.visible:
		close_audio_settings_modal()
	else:
		if _audio_settings_panel != null:
			_audio_settings_panel.sync_from_audio()
		_audio_settings_modal.visible = true
		_sync_overlay_visibility()


func close_audio_settings_modal() -> void:
	if _audio_settings_modal == null or not _audio_settings_modal.visible:
		return
	_audio_settings_modal.visible = false
	_sync_overlay_visibility()
	if (main_menu == null or not main_menu.visible) and (customization_menu == null or not customization_menu.visible) and input_controller != null:
		if match_mode == MatchMode.SANDBOX and sandbox_mode != null:
			input_controller.input_enabled = not sandbox_mode.placement_mode
		elif match_mode == MatchMode.TUTORIAL:
			input_controller.input_enabled = not _last_tutorial_completed
		else:
			input_controller.input_enabled = true


func _build_toast_banner(hud: CanvasLayer) -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -280.0
	_toast_panel.offset_right = 280.0
	_toast_panel.offset_top = -176.0
	_toast_panel.offset_bottom = -138.0
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	var toast_style: StyleBoxFlat = _make_hud_panel_style(Color(FuticBrandScript.ALERT, 0.95), FuticBrandScript.GOLD, 3)
	_toast_panel.theme = FuticBrandScript.get_theme()
	_toast_panel.add_theme_stylebox_override("panel", toast_style)
	hud.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_child(_toast_label)


func _build_tutorial_panel(hud: CanvasLayer) -> void:
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.name = "TutorialPanel"
	_tutorial_panel.anchor_left = 0.5
	_tutorial_panel.anchor_right = 0.5
	_tutorial_panel.offset_left = -260.0
	_tutorial_panel.offset_right = 260.0
	_tutorial_panel.offset_top = 12.0
	_tutorial_panel.offset_bottom = 152.0
	_tutorial_panel.visible = false
	var tut_style: StyleBoxFlat = _make_hud_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.95), FuticBrandScript.GOLD, 3)
	_tutorial_panel.theme = FuticBrandScript.get_theme()
	_tutorial_panel.add_theme_stylebox_override("panel", tut_style)
	hud.add_child(_tutorial_panel)

	var t_vbox: VBoxContainer = VBoxContainer.new()
	t_vbox.add_theme_constant_override("separation", 4)
	_tutorial_panel.add_child(t_vbox)

	_tutorial_title_label = Label.new()
	_tutorial_title_label.name = "TutorialTitleLabel"
	_tutorial_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_title_label.modulate = FuticBrandScript.GOLD
	t_vbox.add_child(_tutorial_title_label)

	_tutorial_instruction_label = Label.new()
	_tutorial_instruction_label.name = "TutorialInstructionLabel"
	_tutorial_instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_instruction_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_vbox.add_child(_tutorial_instruction_label)

	_tutorial_feedback_label = Label.new()
	_tutorial_feedback_label.name = "TutorialFeedbackLabel"
	_tutorial_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_feedback_label.visible = false
	t_vbox.add_child(_tutorial_feedback_label)

	var t_btn_row: HBoxContainer = HBoxContainer.new()
	t_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	t_btn_row.add_theme_constant_override("separation", 8)
	t_vbox.add_child(t_btn_row)

	_btn_tutorial_reset = Button.new()
	_btn_tutorial_reset.name = "TutorialResetButton"
	_btn_tutorial_reset.text = "Resetar Passo"
	_btn_tutorial_reset.focus_mode = Control.FOCUS_NONE
	_btn_tutorial_reset.pressed.connect(_on_tutorial_reset_pressed)
	t_btn_row.add_child(_btn_tutorial_reset)

	_btn_tutorial_next = Button.new()
	_btn_tutorial_next.name = "TutorialNextButton"
	_btn_tutorial_next.text = "Próxima Lição"
	_btn_tutorial_next.focus_mode = Control.FOCUS_NONE
	_btn_tutorial_next.visible = false
	_btn_tutorial_next.pressed.connect(_on_tutorial_next_pressed)
	t_btn_row.add_child(_btn_tutorial_next)


func _build_penalty_panel(hud: CanvasLayer) -> void:
	_penalty_panel = PanelContainer.new()
	_penalty_panel.name = "PenaltyPanel"
	_penalty_panel.anchor_left = 0.5
	_penalty_panel.anchor_right = 0.5
	_penalty_panel.anchor_top = 0.5
	_penalty_panel.anchor_bottom = 0.5
	_penalty_panel.offset_left = -240.0
	_penalty_panel.offset_right = 240.0
	_penalty_panel.offset_top = -90.0
	_penalty_panel.offset_bottom = 90.0
	_penalty_panel.visible = false
	var pen_style: StyleBoxFlat = _make_hud_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.GOLD, 3)
	_penalty_panel.theme = FuticBrandScript.get_theme()
	_penalty_panel.add_theme_stylebox_override("panel", pen_style)
	hud.add_child(_penalty_panel)

	var p_vbox: VBoxContainer = VBoxContainer.new()
	p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	p_vbox.add_theme_constant_override("separation", 8)
	_penalty_panel.add_child(p_vbox)

	_penalty_prompt_label = Label.new()
	_penalty_prompt_label.name = "PenaltyPromptLabel"
	_penalty_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_penalty_prompt_label.text = "Pênalti! Escolha o canto (Chute/Defesa):"
	p_vbox.add_child(_penalty_prompt_label)

	var p_row: HBoxContainer = HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p_row.add_theme_constant_override("separation", 8)
	p_vbox.add_child(p_row)

	var choices: Array[Dictionary] = [
		{"label": "Esquerda (y=4.3)", "y": 4.3},
		{"label": "Centro (y=6.0)", "y": 6.0},
		{"label": "Direita (y=7.7)", "y": 7.7},
	]
	for item: Dictionary in choices:
		var y_val: float = float(item["y"])
		var pb: Button = Button.new()
		pb.text = str(item["label"])
		pb.focus_mode = Control.FOCUS_NONE
		pb.pressed.connect(func() -> void: _submit_penalty_choice(y_val))
		p_row.add_child(pb)

	var slider_row: HBoxContainer = HBoxContainer.new()
	slider_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slider_row.add_theme_constant_override("separation", 8)
	p_vbox.add_child(slider_row)

	_penalty_slider = HSlider.new()
	_penalty_slider.name = "PenaltyAimSlider"
	_penalty_slider.min_value = 3.5
	_penalty_slider.max_value = 8.5
	_penalty_slider.step = 0.1
	_penalty_slider.value = 6.0
	_penalty_slider.custom_minimum_size = Vector2(240.0, 20.0)
	_penalty_slider.value_changed.connect(func(v: float) -> void:
		if _penalty_confirm_btn != null:
			_penalty_confirm_btn.text = "Confirmar (y=%.1f)" % v
	)
	slider_row.add_child(_penalty_slider)

	_penalty_confirm_btn = Button.new()
	_penalty_confirm_btn.name = "PenaltyConfirmSliderButton"
	_penalty_confirm_btn.text = "Confirmar (y=6.0)"
	_penalty_confirm_btn.focus_mode = Control.FOCUS_NONE
	_penalty_confirm_btn.pressed.connect(func() -> void:
		var chosen_y: float = _penalty_slider.value if _penalty_slider != null else 6.0
		_submit_penalty_choice(chosen_y)
	)
	slider_row.add_child(_penalty_confirm_btn)


func _make_hud_panel_style(bg_col: Color, border_col: Color, radius: int) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.set_border_width_all(2)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	return st


func _make_hud_btn_style(bg_col: Color, border_col: Color, radius: int = 8, pad_x: int = 8, pad_y: int = 4, border_w: int = 1) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(radius)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


func _apply_hud_btn_state_style(
	btn: Button,
	bg: Color,
	border: Color,
	hover_bg: Color,
	radius: int = 8,
	pad_x: int = 8,
	pad_y: int = 4,
	border_w: int = 1
) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", _make_hud_btn_style(bg, border, radius, pad_x, pad_y, border_w))
	btn.add_theme_stylebox_override("hover", _make_hud_btn_style(hover_bg, border.lightened(0.18), radius, pad_x, pad_y, border_w))
	btn.add_theme_stylebox_override("pressed", _make_hud_btn_style(bg.darkened(0.12), border.lightened(0.25), radius, pad_x, pad_y, border_w))
	btn.add_theme_stylebox_override("disabled", _make_hud_btn_style(bg, border, radius, pad_x, pad_y, border_w))


# ------------------------------------------------------------------------------
# Mode Lifecycle & Menu Flow
# ------------------------------------------------------------------------------
func get_active_match_state() -> MatchStateScript:
	if match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP:
		return _online_state
	if match_mode == MatchMode.TUTORIAL:
		return tutorial_manager.host.get_match_state() if tutorial_manager != null and tutorial_manager.host != null else null
	if match_mode == MatchMode.BOT_MATCH:
		return local_host.get_match_state() if local_host != null else null
	return sandbox_mode.get_match_state() if sandbox_mode != null else null


func _sync_overlay_visibility() -> void:
	var menu_open: bool = (main_menu != null and main_menu.visible)
	var lobby_open: bool = (multiplayer_lobby != null and multiplayer_lobby.visible) or (team_lobby_ui != null and team_lobby_ui.visible)
	var cust_open: bool = (customization_menu != null and customization_menu.visible)
	var modal_open: bool = (_audio_settings_modal != null and _audio_settings_modal.visible)
	var pause_open: bool = (pause_menu != null and pause_menu.visible)
	var match_ui_visible: bool = (not menu_open and not lobby_open and not cust_open and not modal_open and not pause_open)
	if _hud_layer != null:
		_hud_layer.visible = match_ui_visible
	if match_hud != null:
		match_hud.visible = match_ui_visible
	if _btn_forfeit != null:
		_btn_forfeit.visible = (match_ui_visible and (match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP))
	if _online_side_label != null:
		_online_side_label.visible = (match_ui_visible and (match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP))
	if not match_ui_visible:
		if _cooldowns_peek_panel != null:
			_cooldowns_peek_panel.visible = false
		if _skills_hud_panel != null:
			_skills_hud_panel.visible = false
		if input_controller != null:
			input_controller.cancel_drag()
			input_controller.input_enabled = false
		if tactical_overlays != null:
			tactical_overlays.set_hover_cell(null)


func open_pause_menu(initial_tab: String = "pause") -> void:
	if pause_menu == null:
		return
	var mode_txt: String = "MODO TREINO (SANDBOX)"
	match match_mode:
		MatchMode.BOT_MATCH:
			mode_txt = "PARTIDA VS BOT"
		MatchMode.TUTORIAL:
			mode_txt = "TUTORIAL INTERATIVO"
		MatchMode.ONLINE_PVP:
			mode_txt = "MULTIPLAYER ONLINE (SALA %s)" % _online_room_code if not _online_room_code.is_empty() else "MULTIPLAYER ONLINE"
	pause_menu.open_pause(mode_txt, match_mode == MatchMode.ONLINE_PVP, initial_tab)
	_sync_overlay_visibility()


func close_pause_menu() -> void:
	if pause_menu == null or not pause_menu.visible:
		return
	pause_menu.close_pause()
	_sync_overlay_visibility()
	if input_controller != null and (main_menu == null or not main_menu.visible) and (customization_menu == null or not customization_menu.visible) and (multiplayer_lobby == null or not multiplayer_lobby.visible):
		if match_mode == MatchMode.SANDBOX and sandbox_mode != null:
			input_controller.input_enabled = not sandbox_mode.placement_mode
		elif match_mode == MatchMode.TUTORIAL:
			input_controller.input_enabled = not _last_tutorial_completed
		elif match_mode == MatchMode.ONLINE_PVP:
			input_controller.input_enabled = (not _online_turn_submitted and not _online_in_tech_pause and not _online_waiting_planning_ack)
		else:
			input_controller.input_enabled = true


func _on_pause_restart_requested() -> void:
	if pause_menu != null:
		pause_menu.close_pause()
	match match_mode:
		MatchMode.BOT_MATCH:
			start_bot_match(active_bot_profile_id)
		MatchMode.TUTORIAL:
			var l_num: int = 1
			if tutorial_manager != null and tutorial_manager.get_active_lesson() != null:
				l_num = tutorial_manager.get_active_lesson().lesson_number
			start_tutorial_lesson(l_num)
		MatchMode.SANDBOX:
			start_sandbox_mode()


func return_to_main_menu_scene() -> void:
	if pause_menu != null:
		pause_menu.close_pause()
	if match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP or not _online_room_id.is_empty():
		_leave_online_room_and_cleanup(true)
	if is_inside_tree() and get_tree() != null and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://client/main_menu.tscn")
		return
	show_main_menu()


func _apply_live_game_settings(apply_match_defaults: bool = false) -> void:
	if game_settings == null:
		return
	if is_inside_tree():
		game_settings.apply_to_engine(get_viewport())
	if pitch_view != null:
		pitch_view.apply_graphics_settings(game_settings)
	if camera_rig != null:
		camera_rig.apply_control_settings(game_settings, apply_match_defaults)
	if cinematic_replay != null:
		cinematic_replay.auto_replay_enabled = game_settings.auto_replay_goals
	if _controls_tip_label != null:
		_controls_tip_label.visible = game_settings.show_hud_tips
	if apply_match_defaults:
		if ghost_preview != null:
			ghost_preview.set_enabled(game_settings.ghost_preview_default)
		if playback_controller != null:
			playback_controller.set_slow_motion(game_settings.slow_motion_default)


func _on_live_video_settings_changed() -> void:
	if game_settings == null:
		return
	if is_inside_tree():
		game_settings.apply_to_engine(get_viewport())
	if pitch_view != null:
		pitch_view.apply_graphics_settings(game_settings)


func _on_live_controls_settings_changed() -> void:
	if game_settings == null:
		return
	if pitch_view != null:
		pitch_view.set_grid_visible(game_settings.grid_visible)
		pitch_view.set_grid_opacity(game_settings.grid_opacity)
	if camera_rig != null:
		camera_rig.apply_control_settings(game_settings, false)


func _on_live_gameplay_settings_changed() -> void:
	if game_settings == null:
		return
	if cinematic_replay != null:
		cinematic_replay.auto_replay_enabled = game_settings.auto_replay_goals
	if _controls_tip_label != null:
		_controls_tip_label.visible = game_settings.show_hud_tips


func show_main_menu() -> void:
	if pause_menu != null:
		pause_menu.close_pause()
	if _audio_settings_modal != null:
		_audio_settings_modal.visible = false
	if customization_menu != null:
		customization_menu.visible = false
	if multiplayer_lobby != null:
		multiplayer_lobby.visible = false
	if team_lobby_ui != null:
		team_lobby_ui.visible = false
	if _tutorial_panel != null:
		_tutorial_panel.visible = false
	if _penalty_panel != null:
		_penalty_panel.visible = false
	if _action_bar_panel != null:
		_action_bar_panel.visible = false
	if main_menu != null:
		main_menu.open_menu()
		if player_profile != null:
			var active_sess: Dictionary = player_profile.load_active_session()
			if not active_sess.is_empty():
				var secs_rem: int = int(ceil(float(active_sess.get("seconds_remaining", 0.0))))
				main_menu.set_reconnect_banner_visible(true, "↻ Reconectar à Partida em Andamento (%ds)" % secs_rem)
			else:
				main_menu.set_reconnect_banner_visible(false)
	_sync_overlay_visibility()


func start_sandbox_mode(custom_left: TeamPresetScript = null) -> bool:
	if main_menu != null:
		main_menu.close_menu()
	if customization_menu != null:
		customization_menu.visible = false
	if _tutorial_panel != null:
		_tutorial_panel.visible = false
	if _penalty_panel != null:
		_penalty_panel.visible = false
	if _action_bar_panel != null:
		_action_bar_panel.visible = true
	match_mode = MatchMode.SANDBOX
	_pending_finish_msg.clear()
	_pending_penalty_active = false
	if sandbox_mode != null:
		sandbox_mode.set_toolbar_visible(true)
	if camera_rig != null:
		camera_rig.reset_view()
	_apply_live_game_settings(true)
	_sync_overlay_visibility()
	if custom_left != null:
		return start_sandbox_with_preset(custom_left)
	_start_local_sandbox_match()
	if input_controller != null:
		input_controller.input_enabled = not sandbox_mode.placement_mode
	return true


func start_bot_match(
	bot_profile_id: String = BotBaseScript.PROFILE_DEFENSIVE_COUNTER,
	custom_left: TeamPresetScript = null
) -> bool:
	if main_menu != null:
		main_menu.close_menu()
	if customization_menu != null:
		customization_menu.visible = false
	if _tutorial_panel != null:
		_tutorial_panel.visible = false
	if _penalty_panel != null:
		_penalty_panel.visible = false
	if _action_bar_panel != null:
		_action_bar_panel.visible = true
	if sandbox_mode != null:
		sandbox_mode.set_placement_mode(false)
		sandbox_mode.set_toolbar_visible(false)
	if camera_rig != null:
		camera_rig.reset_view()
	_sync_overlay_visibility()

	match_mode = MatchMode.BOT_MATCH
	active_bot_profile_id = bot_profile_id if not bot_profile_id.is_empty() else BotBaseScript.PROFILE_DEFENSIVE_COUNTER
	_pending_auto_replay_index = -1
	_pending_finish_msg.clear()
	_pending_penalty_active = false

	var left_preset: TeamPresetScript = _resolve_left_preset(custom_left)
	var cfg: MatchRoomScript.RoomConfig = MatchRoomScript.RoomConfig.new()
	cfg.turns_per_half = game_settings.bot_turns_per_half if game_settings != null else 15
	cfg.clocks_enabled = game_settings.bot_clocks_enabled if game_settings != null else false
	cfg.afk_enabled = false
	cfg.ranked_mode = (game_settings.bot_tiebreaker_mode == "ranked") if game_settings != null else false
	cfg.tiebreaker_mode = game_settings.bot_tiebreaker_mode if game_settings != null else "ranked"

	local_host = LocalMatchHostScript.new()
	var setup_res: Dictionary = local_host.setup_bot_match(left_preset, null, cfg, active_bot_profile_id)
	if not bool(setup_res.get("ok", false)):
		show_toast("Falha ao iniciar partida contra o Bot.", true)
		return false

	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)

	if cinematic_replay != null:
		cinematic_replay.clear_history()

	var st: MatchStateScript = local_host.get_match_state()
	if st == null:
		return false

	_apply_distinct_presets_to_views(st.preset_left, st.preset_right)
	pitch_view.sync_from_match_state(st)
	input_controller.bind_match_state(st, SimConstantsScript.TeamSide.LEFT)
	input_controller.input_enabled = true
	_auto_select_left_ball_carrier(st)

	if match_hud != null:
		match_hud.reset_stats()
		match_hud.hide_match_finished()
		match_hud.sync_match_state(st)
		if cfg.clocks_enabled:
			match_hud.update_clocks(cfg.turn_time_seconds, cfg.bank_time_seconds, true, cfg.turn_time_seconds, cfg.bank_time_seconds)
		else:
			match_hud.set_clocks_disabled_display()
		match_hud.show_phase_transition("PARTIDA VS BOT", "Seu time vs Bot — Turno 1", Color(0.24, 0.78, 0.42), 1.8)
	if tactical_audio != null:
		tactical_audio.on_match_whistle("kickoff")

	_apply_live_game_settings(true)
	_refresh_views_and_labels()
	return true


func start_tutorial_lesson(lesson_number: int) -> bool:
	if main_menu != null:
		main_menu.close_menu()
	if customization_menu != null:
		customization_menu.visible = false
	if _penalty_panel != null:
		_penalty_panel.visible = false
	if _action_bar_panel != null:
		_action_bar_panel.visible = true
	if sandbox_mode != null:
		sandbox_mode.set_placement_mode(false)
		sandbox_mode.set_toolbar_visible(false)
	if camera_rig != null:
		camera_rig.reset_view()
	_sync_overlay_visibility()

	match_mode = MatchMode.TUTORIAL
	_pending_auto_replay_index = -1
	_pending_finish_msg.clear()
	_pending_penalty_active = false
	_last_tutorial_feedback = ""
	_last_tutorial_completed = false

	if tutorial_manager == null:
		tutorial_manager = TutorialManagerScript.new()

	var start_res: Dictionary = tutorial_manager.start_lesson(lesson_number)
	if not bool(start_res.get("ok", false)):
		show_toast("Falha ao iniciar Lição %d." % lesson_number, true)
		return false

	local_host = tutorial_manager.host
	if cinematic_replay != null:
		cinematic_replay.clear_history()

	var st: MatchStateScript = local_host.get_match_state()
	if st == null:
		return false

	_apply_distinct_presets_to_views(st.preset_left, st.preset_right)
	pitch_view.sync_from_match_state(st)
	input_controller.bind_match_state(st, SimConstantsScript.TeamSide.LEFT)
	input_controller.input_enabled = true
	_auto_select_left_ball_carrier(st)

	if match_hud != null:
		match_hud.reset_stats()
		match_hud.hide_match_finished()
		match_hud.sync_match_state(st)
		match_hud.show_phase_transition("TUTORIAL", "Lição %d iniciada" % lesson_number, Color(0.98, 0.78, 0.24), 1.5)
	if tactical_audio != null:
		tactical_audio.on_match_whistle("kickoff")

	_apply_live_game_settings(true)
	_refresh_tutorial_panel()
	_refresh_views_and_labels()
	return true


func _resolve_left_preset(custom_left: TeamPresetScript) -> TeamPresetScript:
	var candidate: TeamPresetScript = custom_left
	if candidate == null and customization_menu != null:
		candidate = customization_menu.get_active_preset()
	if candidate != null:
		var mirrored: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(
			candidate,
			SimConstantsScript.TeamSide.LEFT
		)
		var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(mirrored, false)
		if val.is_valid:
			return mirrored
	return _build_default_team(SimConstantsScript.TeamSide.LEFT)


func _auto_select_left_ball_carrier(state: MatchStateScript) -> void:
	_auto_select_controlled_ball_carrier(state, SimConstantsScript.TeamSide.LEFT)


func _auto_select_controlled_ball_carrier(state: MatchStateScript, team_id: int) -> void:
	if state == null or input_controller == null:
		return
	for p: PlayerStateScript in state.get_team_players(team_id):
		if p != null and p.has_ball:
			input_controller.select_player(p.player_id)
			return
	var team_players: Array[PlayerStateScript] = state.get_team_players(team_id)
	if team_players.size() > 1 and team_players[1] != null:
		input_controller.select_player(team_players[1].player_id)


func _apply_distinct_presets_to_views(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript
) -> void:
	if pitch_view != null:
		pitch_view.apply_team_presets(left_preset, right_preset)
	if match_hud != null:
		var right_display: TeamPresetScript = right_preset.duplicate_preset() as TeamPresetScript if right_preset != null else null
		if right_display != null and pitch_view != null:
			var cols: Dictionary = pitch_view.get_team_colors()
			right_display.primary_color = cols["right_primary"] as Color
			right_display.secondary_color = cols["right_secondary"] as Color
			right_display.uniform_pattern = str(cols["right_pattern"])
		match_hud.set_club_info(left_preset, right_display)


func _start_local_sandbox_match() -> void:
	match_mode = MatchMode.SANDBOX
	_pending_finish_msg.clear()
	_pending_penalty_active = false
	if _tutorial_panel != null:
		_tutorial_panel.visible = false
	if _penalty_panel != null:
		_penalty_panel.visible = false
	if sandbox_mode != null:
		sandbox_mode.set_toolbar_visible(true)
	if camera_rig != null:
		camera_rig.reset_view()

	var left: TeamPresetScript = _build_default_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _build_default_team(SimConstantsScript.TeamSide.RIGHT)
	sandbox_mode.start_sandbox(left, right, false)
	local_host = sandbox_mode.get_host()
	_pending_auto_replay_index = -1
	if cinematic_replay != null:
		cinematic_replay.clear_history()

	_apply_distinct_presets_to_views(left, right)
	pitch_view.sync_from_match_state(sandbox_mode.get_match_state())
	input_controller.bind_match_state(sandbox_mode.get_match_state(), sandbox_mode.active_team_id)
	_auto_select_left_ball_carrier(sandbox_mode.get_match_state())
	if match_hud != null:
		match_hud.reset_stats()
		match_hud.hide_match_finished()
		match_hud.sync_match_state(sandbox_mode.get_match_state())
		match_hud.show_phase_transition("PLANEJAMENTO", "Arraste atletas (Etapa 1), Botão Direito (Etapa 2) e 2x clique para passar/chutar")
	if tactical_audio != null:
		tactical_audio.on_match_whistle("kickoff")
	_refresh_views_and_labels()


func toggle_customization_menu() -> void:
	if customization_menu == null:
		return
	if not customization_menu.visible and (main_menu == null or not main_menu.visible):
		show_toast("Customização disponível apenas no Menu Principal.", true)
		return
	customization_menu.visible = not customization_menu.visible
	_sync_overlay_visibility()
	if not customization_menu.visible and (main_menu == null or not main_menu.visible) and input_controller != null:
		if match_mode == MatchMode.SANDBOX and sandbox_mode != null:
			input_controller.input_enabled = not sandbox_mode.placement_mode
		elif match_mode == MatchMode.TUTORIAL:
			input_controller.input_enabled = not _last_tutorial_completed
		else:
			input_controller.input_enabled = true


func start_sandbox_with_preset(left_preset: TeamPresetScript) -> bool:
	if left_preset == null:
		return false
	var normalized_left: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(
		left_preset,
		SimConstantsScript.TeamSide.LEFT
	)
	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(normalized_left, false)
	if not val.is_valid:
		return false
	match_mode = MatchMode.SANDBOX
	_pending_finish_msg.clear()
	_pending_penalty_active = false
	if _tutorial_panel != null:
		_tutorial_panel.visible = false
	if _penalty_panel != null:
		_penalty_panel.visible = false
	if sandbox_mode != null:
		sandbox_mode.set_toolbar_visible(true)

	var right: TeamPresetScript = _build_default_team(SimConstantsScript.TeamSide.RIGHT)
	sandbox_mode.start_sandbox(normalized_left, right, sandbox_mode.control_both_teams)
	local_host = sandbox_mode.get_host()
	_pending_auto_replay_index = -1
	if cinematic_replay != null:
		cinematic_replay.clear_history()
	_apply_distinct_presets_to_views(normalized_left, right)
	pitch_view.sync_from_match_state(sandbox_mode.get_match_state())
	input_controller.bind_match_state(sandbox_mode.get_match_state(), sandbox_mode.active_team_id)
	input_controller.input_enabled = not sandbox_mode.placement_mode
	_auto_select_left_ball_carrier(sandbox_mode.get_match_state())
	if match_hud != null:
		match_hud.reset_stats()
		match_hud.hide_match_finished()
		match_hud.sync_match_state(sandbox_mode.get_match_state())
		match_hud.show_phase_transition("PLANEJAMENTO", "Preset carregado — Turno 1")
	if tactical_audio != null:
		tactical_audio.on_match_whistle("kickoff")
	_refresh_views_and_labels()
	return true


func _on_customizer_launch_sandbox(preset: TeamPresetScript) -> void:
	if main_menu != null:
		main_menu.close_menu()
	if _action_bar_panel != null:
		_action_bar_panel.visible = true
	if start_sandbox_with_preset(preset) and customization_menu != null:
		customization_menu.visible = false
	_sync_overlay_visibility()


func _on_customizer_launch_bot_match(preset: TeamPresetScript) -> void:
	if start_bot_match(active_bot_profile_id, preset) and customization_menu != null:
		customization_menu.visible = false
	_sync_overlay_visibility()


func _on_customizer_closed() -> void:
	if customization_menu != null:
		customization_menu.visible = false
	if _opened_customizer_from_team_lobby:
		_opened_customizer_from_team_lobby = false
		if team_lobby_ui != null:
			team_lobby_ui.set_available_presets(_collect_saved_presets())
			team_lobby_ui.visible = true
		_sync_overlay_visibility()
		return
	if _opened_customizer_from_lobby:
		_opened_customizer_from_lobby = false
		if multiplayer_lobby != null:
			multiplayer_lobby.set_available_presets(_collect_saved_presets())
			multiplayer_lobby.visible = true
		_sync_overlay_visibility()
		return
	if _opened_customizer_from_menu:
		_opened_customizer_from_menu = false
		show_main_menu()
		return
	_sync_overlay_visibility()
	if input_controller != null:
		if match_mode == MatchMode.SANDBOX and sandbox_mode != null:
			input_controller.input_enabled = not sandbox_mode.placement_mode
		elif match_mode == MatchMode.TUTORIAL:
			input_controller.input_enabled = not _last_tutorial_completed
		elif match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP:
			input_controller.input_enabled = (not _online_turn_submitted and not _online_in_tech_pause and not _online_waiting_planning_ack)
		else:
			input_controller.input_enabled = true


func _on_menu_play_bot_requested(bot_profile_id: String) -> void:
	start_bot_match(bot_profile_id)


func _on_menu_tutorial_requested(lesson_number: int) -> void:
	start_tutorial_lesson(lesson_number)


func _on_menu_sandbox_requested() -> void:
	start_sandbox_mode()


func _on_menu_customize_requested() -> void:
	_opened_customizer_from_menu = true
	if main_menu != null:
		main_menu.close_menu()
	if customization_menu != null:
		customization_menu.visible = true
	_sync_overlay_visibility()


func _on_menu_quit_requested() -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.quit()


func _on_match_hud_rematch() -> void:
	if match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP:
		if net_client != null:
			net_client.send_message(ServerProtocolScript.MSG_REQUEST_REMATCH, {}, _online_room_id)
		if match_hud != null:
			match_hud.set_rematch_status("Aguardando adversário...", true)
		return
	if match_mode == MatchMode.BOT_MATCH:
		start_bot_match(active_bot_profile_id)
	elif match_mode == MatchMode.TUTORIAL and tutorial_manager != null and tutorial_manager.get_active_lesson() != null:
		start_tutorial_lesson(tutorial_manager.get_active_lesson().lesson_number)
	else:
		_start_local_sandbox_match()


func _on_match_hud_closed() -> void:
	if match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP:
		_leave_online_room_and_cleanup(true)
		return_to_main_menu_scene()
		return
	if match_mode == MatchMode.BOT_MATCH:
		return_to_main_menu_scene()


# ------------------------------------------------------------------------------
# Online PvP Multiplayer Lobby, Host/Tunnel & Protocol Handlers
# ------------------------------------------------------------------------------
func _collect_saved_presets() -> Array[TeamPresetScript]:
	var out: Array[TeamPresetScript] = []
	if customization_menu != null and customization_menu.store != null:
		for p: TeamPresetScript in customization_menu.store.presets:
			if p != null:
				out.append(p)
	if out.is_empty():
		out.append(_build_default_team(SimConstantsScript.TeamSide.LEFT))
	return out


func open_team_coop_lobby() -> void:
	if main_menu != null:
		main_menu.close_menu()
	if multiplayer_lobby != null:
		multiplayer_lobby.visible = false
	if customization_menu != null:
		customization_menu.visible = false
	if team_lobby_ui != null:
		var nick: String = player_profile.nickname if player_profile != null else "Técnico"
		team_lobby_ui.open_lobby(nick, _collect_saved_presets())
		var det: Dictionary = local_host_manager.ensure_tunnel().detect_binary() if local_host_manager != null else {"found": false}
		team_lobby_ui.set_cloudflared_status(bool(det.get("found", false)), str(det.get("source", "")))
	_sync_overlay_visibility()


func _on_team_lobby_create_requested(options: Dictionary) -> void:
	_coop_pending_create_opts = options.duplicate(true)
	_online_pending_create_rules.clear()
	_online_pending_join_code = ""
	_coop_pending_join_code = ""
	_online_pending_reconnect.clear()
	if net_client != null:
		net_client.disconnect_from_server(true)
	var mode_id: int = int(options.get("mode", 0))
	if team_lobby_ui != null:
		team_lobby_ui.set_busy(true)
	if mode_id == 2:
		var ext_url: String = str(options.get("external_url", "")).strip_edges()
		if ext_url.is_empty():
			if team_lobby_ui != null:
				team_lobby_ui.set_busy(false)
				team_lobby_ui.set_status("Informe a URL do servidor dedicado.", true)
			return
		_online_public_ws_url = ext_url
		if team_lobby_ui != null:
			team_lobby_ui.set_status("Conectando ao servidor dedicado...", false)
		net_client.connect_to_server(ext_url)
		return
	var use_tunnel: bool = (mode_id == 0)
	var prefer_vpn: bool = (mode_id == 3)
	var bind_lan: bool = (mode_id == 1 or prefer_vpn)
	if team_lobby_ui != null:
		var t_status: String = "Iniciando servidor local LAN..."
		if use_tunnel:
			t_status = "Iniciando servidor local e túnel WSS..."
		elif prefer_vpn:
			t_status = "Iniciando servidor local via VPN (Radmin/Tailscale)..."
		team_lobby_ui.set_status(t_status, false)
	if is_inside_tree():
		call_deferred("_start_local_host_deferred", use_tunnel, bind_lan, prefer_vpn, true)
	else:
		_start_local_host_deferred(use_tunnel, bind_lan, prefer_vpn, true)


func _start_local_host_deferred(use_tunnel: bool, bind_lan: bool, prefer_vpn: bool, is_coop: bool) -> void:
	if local_host_manager == null:
		return
	var res: Dictionary = local_host_manager.start_host(use_tunnel, bind_lan, LocalHostManagerScript.DEFAULT_PORT, prefer_vpn)
	if not bool(res.get("ok", false)):
		var err_txt: String = str(res.get("error", "Falha ao iniciar servidor."))
		if is_coop and team_lobby_ui != null:
			team_lobby_ui.set_busy(false)
			team_lobby_ui.set_status(err_txt, true)
		elif not is_coop and multiplayer_lobby != null:
			multiplayer_lobby.set_busy(false)
			multiplayer_lobby.set_status(err_txt, true)


func _on_team_lobby_join_requested(ws_url: String, room_code: String) -> void:
	_coop_pending_join_code = room_code.strip_edges().to_upper()
	_coop_pending_create_opts.clear()
	_online_pending_create_rules.clear()
	_online_pending_join_code = ""
	_online_public_ws_url = ws_url.strip_edges()
	team_lobby_ui.set_busy(true)
	net_client.connect_to_server(ws_url)


func _apply_coop_metadata_from_payload(payload: Dictionary) -> void:
	if payload.has("self_peer_id"):
		_coop_self_peer_id = int(payload["self_peer_id"])
	if payload.has("shared_gk_on_five"):
		_coop_shared_gk_on_five = bool(payload["shared_gk_on_five"])
	if payload.has("shared_gk_active"):
		_coop_shared_gk_active = bool(payload["shared_gk_active"])
	if payload.has("pid_to_owner"):
		_coop_pid_to_owner = (payload["pid_to_owner"] as Dictionary).duplicate(true)
	if payload.has("peer_meta"):
		_coop_peer_meta = (payload["peer_meta"] as Dictionary).duplicate(true)

	var owned_pids: Array[int] = []
	var shared_gk_pid: int = -1
	if _online_state != null:
		var gk_p: PlayerStateScript = _online_state.get_goalkeeper(_online_team_id)
		if _coop_shared_gk_active and gk_p != null:
			shared_gk_pid = gk_p.player_id
			owned_pids.append(shared_gk_pid)
		for k_var: Variant in _coop_pid_to_owner.keys():
			var pid: int = int(k_var)
			var ow_pid: int = int(_coop_pid_to_owner[k_var])
			if ow_pid == _coop_self_peer_id and not owned_pids.has(pid):
				owned_pids.append(pid)

	if input_controller != null:
		input_controller.set_coop_ownership(true, owned_pids)
		if not owned_pids.is_empty() and not owned_pids.has(input_controller.selected_player_id):
			input_controller.select_player(owned_pids[0])
	if pitch_view != null and _online_state != null:
		pitch_view.apply_coop_ownership_visuals(_online_state, _online_team_id, _coop_self_peer_id, _coop_pid_to_owner, _coop_peer_meta, shared_gk_pid)


func _on_local_coop_draft_changed(player_id: int, p1: RefCounted, p2: RefCounted) -> void:
	if not _coop_active or match_mode != MatchMode.ONLINE_TEAM_COOP:
		return
	_coop_dirty_drafts[player_id] = {"p1": p1, "p2": p2}


func _flush_coop_draft_updates() -> void:
	if net_client == null or not _coop_active:
		_coop_dirty_drafts.clear()
		return
	for pid_var: Variant in _coop_dirty_drafts.keys():
		var pid: int = int(pid_var)
		var entry: Dictionary = _coop_dirty_drafts[pid_var] as Dictionary
		var po1: PhaseOrderScript = entry.get("p1", null) as PhaseOrderScript
		var po2: PhaseOrderScript = entry.get("p2", null) as PhaseOrderScript
		net_client.send_message(ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE, {
			"player_id": pid,
			"phase1": ServerProtocolScript.phase_order_to_dict(po1) if po1 != null else {},
			"phase2": ServerProtocolScript.phase_order_to_dict(po2) if po2 != null else {},
		}, _online_room_id)
	_coop_dirty_drafts.clear()


func open_multiplayer_lobby() -> void:
	if main_menu != null:
		main_menu.close_menu()
	if customization_menu != null:
		customization_menu.visible = false
	if _audio_settings_modal != null:
		_audio_settings_modal.visible = false
	if multiplayer_lobby != null:
		var nick: String = player_profile.nickname if player_profile != null else "Técnico"
		multiplayer_lobby.open_lobby(nick, _collect_saved_presets())
		if not _online_room_id.is_empty():
			multiplayer_lobby.show_waiting_room(_online_is_host, _online_room_code, _current_invite_string())
		else:
			multiplayer_lobby.show_mode_hub()
		_refresh_cloudflared_lobby_status()
	_sync_overlay_visibility()


func _refresh_cloudflared_lobby_status() -> void:
	if multiplayer_lobby == null or local_host_manager == null:
		return
	var det: Dictionary = local_host_manager.ensure_tunnel().detect_binary()
	multiplayer_lobby.set_cloudflared_status(bool(det.get("found", false)), str(det.get("source", "")))


func _current_invite_string() -> String:
	if _online_public_ws_url.is_empty() or _online_room_code.is_empty():
		return _online_room_code
	return PlayerProfileLocalScript.encode_invite(_online_public_ws_url, _online_room_code)


func _format_alt_lan_vpn_hint() -> String:
	if _online_public_ws_url.to_lower().begins_with("wss://"):
		return ""
	if local_host_manager == null or local_host_manager.active_port <= 0:
		return ""
	var all_urls: Array[String] = LocalHostManagerScript.detect_all_lan_ws_urls(local_host_manager.active_port)
	var alts: Array[String] = []
	for u: String in all_urls:
		if u != _online_public_ws_url:
			alts.append(u)
	if alts.is_empty():
		return ""
	return "(VPN/Alt: %s#%s)" % [alts[0], _online_room_code]


func _on_lobby_close_requested() -> void:
	if not _online_room_id.is_empty():
		_leave_online_room_and_cleanup(true)
	if multiplayer_lobby != null:
		multiplayer_lobby.visible = false
	return_to_main_menu_scene()


func _on_lobby_open_customizer_requested() -> void:
	_opened_customizer_from_lobby = true
	if multiplayer_lobby != null:
		multiplayer_lobby.visible = false
	if customization_menu != null:
		customization_menu.visible = true
	_sync_overlay_visibility()


func _on_lobby_download_cloudflared_requested() -> void:
	if local_host_manager == null:
		return
	if multiplayer_lobby != null and multiplayer_lobby.visible:
		multiplayer_lobby.set_status("Baixando cloudflared oficial da Cloudflare...", false)
	if team_lobby_ui != null and team_lobby_ui.visible:
		team_lobby_ui.set_status("Baixando cloudflared oficial da Cloudflare...", false)
	local_host_manager.ensure_tunnel().download_binary()


func _on_cloudflared_download_finished(ok: bool, message: String) -> void:
	if multiplayer_lobby != null:
		multiplayer_lobby.set_cloudflared_download_progress(0, 100, false)
		multiplayer_lobby.set_status(message, not ok)
	if team_lobby_ui != null:
		team_lobby_ui.set_status(message, not ok)
		if local_host_manager != null:
			var det: Dictionary = local_host_manager.ensure_tunnel().detect_binary()
			team_lobby_ui.set_cloudflared_status(bool(det.get("found", false)), str(det.get("source", "")))
	_refresh_cloudflared_lobby_status()


func _on_lobby_host_room_requested(options: Dictionary) -> void:
	var mode_id: int = int(options.get("mode", 0))
	var rules: Dictionary = options.get("rules", {}) as Dictionary
	_online_pending_create_rules = rules.duplicate(true)
	_online_pending_join_code = ""
	_online_pending_reconnect.clear()
	_coop_pending_create_opts.clear()
	_coop_pending_join_code = ""
	_online_is_host = true
	_online_self_preset_locked = false
	if net_client != null:
		net_client.disconnect_from_server(true)

	if multiplayer_lobby != null:
		multiplayer_lobby.set_busy(true)

	if mode_id == 2:
		var ext_url: String = str(options.get("external_url", "")).strip_edges()
		if ext_url.is_empty():
			if multiplayer_lobby != null:
				multiplayer_lobby.set_busy(false)
				multiplayer_lobby.set_status("Informe a URL ws:// ou wss:// do servidor dedicado.", true)
			return
		_online_public_ws_url = ext_url
		if multiplayer_lobby != null:
			multiplayer_lobby.set_status("Conectando ao servidor dedicado...", false)
		net_client.connect_to_server(ext_url)
		return

	var use_tunnel: bool = (mode_id == 0)
	var prefer_vpn: bool = (mode_id == 3)
	var bind_lan: bool = (mode_id == 1 or prefer_vpn)
	if multiplayer_lobby != null:
		var m_status: String = "Iniciando servidor local LAN..."
		if use_tunnel:
			m_status = "Iniciando servidor local e túnel WSS..."
		elif prefer_vpn:
			m_status = "Iniciando servidor local via VPN (Radmin/Tailscale)..."
		multiplayer_lobby.set_status(m_status, false)
	if is_inside_tree():
		call_deferred("_start_local_host_deferred", use_tunnel, bind_lan, prefer_vpn, false)
	else:
		_start_local_host_deferred(use_tunnel, bind_lan, prefer_vpn, false)


func _on_local_host_ready(local_url: String, pub_url: String) -> void:
	_online_public_ws_url = pub_url
	if multiplayer_lobby != null and multiplayer_lobby.visible:
		multiplayer_lobby.set_status("Servidor pronto! Criando sala privada...", false)
	if team_lobby_ui != null and team_lobby_ui.visible:
		team_lobby_ui.set_status("Servidor pronto! Criando sala de equipes...", false)
	var conn_res: Dictionary = net_client.connect_to_server(local_url, false, local_host_manager.ws_server)
	if not bool(conn_res.get("ok", false)):
		if multiplayer_lobby != null and multiplayer_lobby.visible:
			multiplayer_lobby.set_busy(false)
			multiplayer_lobby.set_status("Falha ao conectar ao servidor local.", true)
		if team_lobby_ui != null and team_lobby_ui.visible:
			team_lobby_ui.set_busy(false)
			team_lobby_ui.set_status("Falha ao conectar ao servidor local.", true)


func _on_local_host_failed(reason: String) -> void:
	if multiplayer_lobby != null and multiplayer_lobby.visible:
		multiplayer_lobby.set_busy(false)
		multiplayer_lobby.set_status(reason, true)
	if team_lobby_ui != null and team_lobby_ui.visible:
		team_lobby_ui.set_busy(false)
		team_lobby_ui.set_status(reason, true)
	show_toast(reason, true)


func _on_lobby_join_room_requested(ws_url: String, room_code: String) -> void:
	_online_pending_create_rules.clear()
	_online_pending_reconnect.clear()
	_online_pending_join_code = room_code.strip_edges().to_upper()
	_online_public_ws_url = ws_url.strip_edges()
	_online_is_host = false
	_online_self_preset_locked = false
	if multiplayer_lobby != null:
		multiplayer_lobby.set_busy(true)
		multiplayer_lobby.set_status("Conectando à sala %s..." % _online_pending_join_code, false)
	var res: Dictionary = net_client.connect_to_server(ws_url)
	if not bool(res.get("ok", false)) and multiplayer_lobby != null:
		multiplayer_lobby.set_busy(false)


func _on_lobby_lock_preset_requested(preset: TeamPresetScript) -> void:
	if net_client == null or preset == null:
		return
	var mirrored: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(preset, _online_team_id)
	net_client.send_message(
		ServerProtocolScript.MSG_LOCK_PRESET,
		{"preset": ServerProtocolScript.team_preset_to_dict(mirrored)},
		_online_room_id
	)


func _on_lobby_leave_room_requested() -> void:
	var was_coop: bool = _coop_active or (team_lobby_ui != null and team_lobby_ui.visible)
	_leave_online_room_and_cleanup(true)
	if was_coop and team_lobby_ui != null:
		team_lobby_ui.show_entry_view()
		team_lobby_ui.set_status("Você saiu da sala de equipes.", false)
	elif multiplayer_lobby != null:
		multiplayer_lobby.show_entry_view()
		multiplayer_lobby.set_status("Você saiu da sala.", false)


func _on_menu_reconnect_requested() -> void:
	if player_profile == null:
		return
	var sess: Dictionary = player_profile.load_active_session()
	if sess.is_empty():
		show_toast("Sessão de reconexão expirada.", true)
		if main_menu != null:
			main_menu.set_reconnect_banner_visible(false)
		return
	_online_pending_reconnect = sess.duplicate(true)
	_online_public_ws_url = str(sess.get("ws_url", ""))
	_online_room_id = str(sess.get("room_id", ""))
	_online_room_code = str(sess.get("room_code", ""))
	_online_team_id = int(sess.get("team_id", 0))
	_online_session_token = str(sess.get("session_token", ""))
	net_client.set_reconnect_session(_online_room_id, _online_team_id, _online_session_token)
	net_client.connect_to_server(_online_public_ws_url, true)
	show_toast("Reconectando à partida...", false)


func _on_net_connected() -> void:
	if not _online_pending_reconnect.is_empty():
		_online_pending_reconnect.clear()
		return
	var uid: String = player_profile.player_uid if player_profile != null else "player_local"
	var nick: String = player_profile.nickname if player_profile != null else "Técnico"
	if not _online_pending_create_rules.is_empty():
		var rules: Dictionary = _online_pending_create_rules.duplicate(true)
		_online_pending_create_rules.clear()
		net_client.send_message(ServerProtocolScript.MSG_CREATE_PRIVATE_ROOM, {
			"player_uid": uid,
			"display_name": nick,
			"rules": rules,
		})
	elif not _online_pending_join_code.is_empty():
		var code: String = _online_pending_join_code
		_online_pending_join_code = ""
		net_client.send_message(ServerProtocolScript.MSG_JOIN_PRIVATE_ROOM, {
			"code": code,
			"player_uid": uid,
			"display_name": nick,
		})
	elif not _coop_pending_create_opts.is_empty():
		var co: Dictionary = _coop_pending_create_opts.duplicate(true)
		_coop_pending_create_opts.clear()
		net_client.send_message(ServerProtocolScript.MSG_CREATE_TEAM_ROOM, {
			"player_uid": uid,
			"display_name": nick,
			"rules": co.get("rules", {}),
			"shared_gk_on_five": bool(co.get("shared_gk_on_five", false)),
		})
	elif not _coop_pending_join_code.is_empty():
		var j_code: String = _coop_pending_join_code
		_coop_pending_join_code = ""
		net_client.send_message(ServerProtocolScript.MSG_JOIN_TEAM_ROOM, {
			"code": j_code,
			"player_uid": uid,
			"display_name": nick,
		})


func _on_net_disconnected(reason: String, will_retry: bool) -> void:
	if will_retry:
		show_toast("Conexão perdida (%s). Reconectando automaticamente..." % reason, true)
		if input_controller != null:
			input_controller.input_enabled = false
	else:
		if multiplayer_lobby != null and multiplayer_lobby.visible:
			multiplayer_lobby.set_busy(false)
			multiplayer_lobby.set_status("Desconectado: %s" % reason, true)
		if team_lobby_ui != null and team_lobby_ui.visible:
			team_lobby_ui.set_busy(false)
			team_lobby_ui.set_status("Desconectado: %s" % reason, true)


func _on_net_connection_error(message: String) -> void:
	if multiplayer_lobby != null and multiplayer_lobby.visible:
		multiplayer_lobby.set_busy(false)
		multiplayer_lobby.set_status(message, true)
	if team_lobby_ui != null and team_lobby_ui.visible:
		team_lobby_ui.set_busy(false)
		team_lobby_ui.set_status(message, true)
	show_toast(message, true)


func _on_net_message_received(msg: Dictionary) -> void:
	handle_online_message(msg)


func handle_online_message(msg: Dictionary) -> void:
	var msg_type: String = str(msg.get("type", ""))
	var payload: Dictionary = msg.get("payload", {}) as Dictionary

	match msg_type:
		ServerProtocolScript.MSG_PRIVATE_ROOM_CREATED:
			_online_is_host = true
			_online_room_id = str(payload.get("room_id", ""))
			_online_room_code = str(payload.get("code", ""))
			_online_team_id = int(payload.get("team_id", SimConstantsScript.TeamSide.LEFT))
			_online_session_token = str(payload.get("session_token", ""))
			_online_self_preset_locked = false
			if net_client != null:
				net_client.set_reconnect_session(_online_room_id, _online_team_id, _online_session_token)
			if multiplayer_lobby != null:
				multiplayer_lobby.set_busy(false)
				multiplayer_lobby.show_waiting_room(true, _online_room_code, _current_invite_string())
				var created_status_1v1: String = "Sala criada! Copie o convite e envie para o seu amigo."
				var alt_hint_1v1: String = _format_alt_lan_vpn_hint()
				if not alt_hint_1v1.is_empty():
					created_status_1v1 += " " + alt_hint_1v1
				multiplayer_lobby.set_status(created_status_1v1, false)

		ServerProtocolScript.MSG_PRIVATE_ROOM_JOINED:
			_online_is_host = false
			_online_room_id = str(payload.get("room_id", ""))
			_online_room_code = str(payload.get("code", ""))
			_online_team_id = int(payload.get("team_id", SimConstantsScript.TeamSide.RIGHT))
			_online_session_token = str(payload.get("session_token", ""))
			_online_self_preset_locked = false
			if net_client != null:
				net_client.set_reconnect_session(_online_room_id, _online_team_id, _online_session_token)
			if multiplayer_lobby != null:
				multiplayer_lobby.set_busy(false)
				multiplayer_lobby.show_waiting_room(false, _online_room_code, _current_invite_string())
				multiplayer_lobby.set_status("Entrou na sala! Escolha e trave seu time.", false)

		ServerProtocolScript.MSG_PRIVATE_ROOM_STATE:
			var cfg: Dictionary = payload.get("config", {}) as Dictionary
			_online_clocks_enabled = bool(cfg.get("clocks_enabled", true))
			_online_turn_max_sec = float(cfg.get("turn_time_seconds", 50.0))
			_online_bank_max_sec = float(cfg.get("bank_time_seconds", 120.0))
			if multiplayer_lobby != null:
				multiplayer_lobby.update_waiting_room_state(payload, _online_self_preset_locked)

		ServerProtocolScript.MSG_PRESET_LOCKED:
			_online_self_preset_locked = true
			if multiplayer_lobby != null:
				multiplayer_lobby.set_status("Time travado! Aguardando adversário...", false)

		ServerProtocolScript.MSG_PRESET_REJECTED:
			_online_self_preset_locked = false
			var p_errs: Array = payload.get("errors", []) as Array
			var p_msg: String = str(p_errs[0]) if not p_errs.is_empty() else "Preset rejeitado pelo servidor."
			if multiplayer_lobby != null:
				multiplayer_lobby.set_status(p_msg, true)
			show_toast(p_msg, true)

		ServerProtocolScript.MSG_MATCH_STARTED:
			_enter_online_match_from_payload(payload)

		ServerProtocolScript.MSG_ORDERS_ACCEPTED:
			_online_turn_submitted = true
			if input_controller != null:
				input_controller.input_enabled = false
			_refresh_online_side_label()

		ServerProtocolScript.MSG_ORDERS_REJECTED:
			_online_turn_submitted = false
			var o_codes: Array = payload.get("error_codes", []) as Array
			var o_errs: Array = payload.get("errors", []) as Array
			var o_code: String = str(o_codes[0]) if not o_codes.is_empty() else "ERR_INVALID_ORDERS"
			var o_msg: String = str(o_errs[0]) if not o_errs.is_empty() else "Ordens rejeitadas pelo servidor."
			show_toast(_translate_rejection_message(o_code, o_msg), true)
			if input_controller != null:
				input_controller.input_enabled = true
			_refresh_online_side_label()

		ServerProtocolScript.MSG_OPPONENT_READY:
			if str(payload.get("phase", "")) == "planning":
				_online_opponent_ready = true
				_refresh_online_side_label()
			elif str(payload.get("phase", "")) == "lobby":
				if multiplayer_lobby != null and multiplayer_lobby.visible:
					multiplayer_lobby.set_status("Adversário pronto! Trave seu time para começar.", false)

		ServerProtocolScript.MSG_TURN_RESOLVED:
			_online_turn_submitted = false
			_online_opponent_ready = false
			_online_waiting_planning_ack = true
			_online_last_resolved_turn = int(payload.get("turn_number", 0))
			var st_dict: Dictionary = payload.get("state", {}) as Dictionary
			var lp: TeamPresetScript = _online_state.preset_left if _online_state != null else null
			var rp: TeamPresetScript = _online_state.preset_right if _online_state != null else null
			if not st_dict.is_empty():
				_online_state = ServerProtocolScript.match_state_from_dict(st_dict, lp, rp)
			var b64: String = str(payload.get("packet_b64", ""))
			if not b64.is_empty():
				_on_sandbox_turn_packet_ready(b64, _online_last_resolved_turn)
			else:
				_on_playback_finished(_online_last_resolved_turn)
			_apply_online_clocks(payload.get("clocks", {}) as Dictionary, false)
			_refresh_online_side_label()

		ServerProtocolScript.MSG_PLANNING_STARTED:
			_online_waiting_planning_ack = false
			_online_turn_submitted = false
			_online_opponent_ready = false
			_online_in_tech_pause = false
			_online_clocks_enabled = bool(payload.get("clocks_enabled", _online_clocks_enabled))
			_apply_online_clocks(payload.get("clocks", {}) as Dictionary, true)
			if _online_state != null and pitch_view != null:
				pitch_view.sync_from_match_state(_online_state)
			if input_controller != null:
				input_controller.bind_match_state(_online_state, _online_team_id)
				_auto_select_controlled_ball_carrier(_online_state, _online_team_id)
				input_controller.input_enabled = true
			if match_hud != null and _online_state != null:
				match_hud.sync_match_state(_online_state)
				match_hud.show_phase_transition("PLANEJAMENTO", "Turno %d" % _online_state.turn_number, Color(0.24, 0.78, 0.42), 1.0)
			_refresh_online_side_label()
			_refresh_views_and_labels()

		ServerProtocolScript.MSG_CLOCK_SYNC:
			_online_clocks_enabled = bool(payload.get("clocks_enabled", _online_clocks_enabled))
			var rm_st: int = int(payload.get("room_state", MatchRoomScript.RoomState.PLANNING))
			_apply_online_clocks(payload.get("clocks", {}) as Dictionary, rm_st == MatchRoomScript.RoomState.PLANNING)

		ServerProtocolScript.MSG_TECH_PAUSE_STARTED:
			_online_in_tech_pause = true
			if input_controller != null:
				input_controller.input_enabled = false
			if match_hud != null:
				match_hud.handle_server_message(msg)
			_refresh_online_side_label()

		ServerProtocolScript.MSG_TECH_PAUSE_ENDED:
			_online_in_tech_pause = false
			if match_hud != null:
				match_hud.handle_server_message(msg)
			if input_controller != null and match_mode == MatchMode.ONLINE_PVP and not _online_turn_submitted and not _online_waiting_planning_ack:
				input_controller.input_enabled = true
			_refresh_online_side_label()

		ServerProtocolScript.MSG_PLAYER_DISCONNECTED, ServerProtocolScript.MSG_PLAYER_RECONNECTED, ServerProtocolScript.MSG_AFK_WARNING:
			if match_hud != null:
				match_hud.handle_server_message(msg)

		ServerProtocolScript.MSG_RECONNECT_SNAPSHOT:
			_restore_online_from_snapshot(payload)

		ServerProtocolScript.MSG_PENALTY_STARTED:
			_online_penalty_kicking_team = int(payload.get("kicking_team", SimConstantsScript.TeamSide.LEFT))
			_online_penalty_score_left = int(payload.get("score_left", 0))
			_online_penalty_score_right = int(payload.get("score_right", 0))
			_online_penalty_submitted = false
			if input_controller != null:
				input_controller.input_enabled = false
			if match_hud != null:
				match_hud.handle_server_message(msg)
			_refresh_penalty_panel()

		ServerProtocolScript.MSG_PENALTY_RESOLVED:
			var scored: bool = bool(payload.get("scored", false))
			_online_penalty_score_left = int(payload.get("score_left", _online_penalty_score_left))
			_online_penalty_score_right = int(payload.get("score_right", _online_penalty_score_right))
			show_toast(
				"Pênalti %s! Placar pênaltis: %d x %d" % ["CONVERTIDO" if scored else "DEFENDIDO/FORA", _online_penalty_score_left, _online_penalty_score_right],
				not scored
			)

		ServerProtocolScript.MSG_MATCH_FINISHED:
			_online_in_tech_pause = false
			_online_waiting_planning_ack = false
			if _penalty_panel != null:
				_penalty_panel.visible = false
			if input_controller != null:
				input_controller.input_enabled = false
			if player_profile != null:
				player_profile.clear_active_session()
			if match_hud != null:
				match_hud.handle_server_message(msg)

		ServerProtocolScript.MSG_REMATCH_STATUS:
			var l_req: bool = bool(payload.get("left_requested", false))
			var r_req: bool = bool(payload.get("right_requested", false))
			var self_req: bool = l_req if _online_team_id == SimConstantsScript.TeamSide.LEFT else r_req
			var opp_req: bool = r_req if _online_team_id == SimConstantsScript.TeamSide.LEFT else l_req
			if match_hud != null:
				if self_req:
					match_hud.set_rematch_status("Aguardando adversário...", true)
				elif opp_req:
					match_hud.set_rematch_status("Aceitar Revanche!", false)

		ServerProtocolScript.MSG_REMATCH_STARTED:
			_online_self_preset_locked = false
			_online_turn_submitted = false
			_online_opponent_ready = false
			_online_waiting_planning_ack = false
			_online_in_tech_pause = false
			if match_hud != null:
				match_hud.hide_match_finished()
			if _coop_active and team_lobby_ui != null:
				team_lobby_ui.open_lobby(player_profile.nickname if player_profile != null else "Técnico", _collect_saved_presets())
				team_lobby_ui.show_waiting_room(_coop_self_peer_id, _online_room_code, _current_invite_string())
				team_lobby_ui.set_status("Revanche iniciada! Capitães escolhem os times novamente.", false)
			elif multiplayer_lobby != null:
				multiplayer_lobby.open_lobby(player_profile.nickname if player_profile != null else "Técnico", _collect_saved_presets())
				multiplayer_lobby.show_waiting_room(_online_is_host, _online_room_code, _current_invite_string())
				multiplayer_lobby.set_status("Revanche iniciada! Escolha seu time novamente.", false)
			_sync_overlay_visibility()

		ServerProtocolScript.MSG_ERROR:
			var err_txt: String = str(payload.get("error", "Erro do servidor."))
			if multiplayer_lobby != null and multiplayer_lobby.visible:
				multiplayer_lobby.set_busy(false)
				multiplayer_lobby.set_status(err_txt, true)
			if team_lobby_ui != null and team_lobby_ui.visible:
				team_lobby_ui.set_busy(false)
				team_lobby_ui.set_status(err_txt, true)
			show_toast(err_txt, true)

		ServerProtocolScript.MSG_TEAM_ROOM_CREATED:
			_coop_active = true
			_online_is_host = true
			_online_room_id = str(payload.get("room_id", ""))
			_online_room_code = str(payload.get("code", ""))
			_online_team_id = int(payload.get("team_id", SimConstantsScript.TeamSide.LEFT))
			_coop_self_peer_id = int(payload.get("peer_id", -1))
			_online_session_token = str(payload.get("session_token", ""))
			var tc_cfg: Dictionary = payload.get("config", {}) as Dictionary
			if not tc_cfg.is_empty():
				_online_clocks_enabled = bool(tc_cfg.get("clocks_enabled", _online_clocks_enabled))
				_online_turn_max_sec = float(tc_cfg.get("turn_time_seconds", _online_turn_max_sec))
				_online_bank_max_sec = float(tc_cfg.get("bank_time_seconds", _online_bank_max_sec))
			if team_lobby_ui != null:
				team_lobby_ui.set_busy(false)
				team_lobby_ui.show_waiting_room(_coop_self_peer_id, _online_room_code, _current_invite_string())
				var created_status_coop: String = "Sala de equipes criada! Copie o convite e envie para os jogadores."
				var alt_hint_coop: String = _format_alt_lan_vpn_hint()
				if not alt_hint_coop.is_empty():
					created_status_coop += " " + alt_hint_coop
				team_lobby_ui.set_status(created_status_coop, false)

		ServerProtocolScript.MSG_TEAM_ROOM_JOINED:
			_coop_active = true
			_online_is_host = false
			_online_room_id = str(payload.get("room_id", ""))
			_online_room_code = str(payload.get("code", ""))
			_online_team_id = int(payload.get("team_id", SimConstantsScript.TeamSide.RIGHT))
			_coop_self_peer_id = int(payload.get("peer_id", -1))
			_online_session_token = str(payload.get("session_token", ""))
			var tj_cfg: Dictionary = payload.get("config", {}) as Dictionary
			if not tj_cfg.is_empty():
				_online_clocks_enabled = bool(tj_cfg.get("clocks_enabled", _online_clocks_enabled))
				_online_turn_max_sec = float(tj_cfg.get("turn_time_seconds", _online_turn_max_sec))
				_online_bank_max_sec = float(tj_cfg.get("bank_time_seconds", _online_bank_max_sec))
			if team_lobby_ui != null:
				team_lobby_ui.set_busy(false)
				team_lobby_ui.show_waiting_room(_coop_self_peer_id, _online_room_code, _current_invite_string())
				team_lobby_ui.set_status("Entrou na sala de equipes! Aguarde o capitão confirmar o time.", false)

		ServerProtocolScript.MSG_TEAM_LOBBY_STATE:
			var tl_cfg: Dictionary = payload.get("config", {}) as Dictionary
			if not tl_cfg.is_empty():
				_online_clocks_enabled = bool(tl_cfg.get("clocks_enabled", _online_clocks_enabled))
				_online_turn_max_sec = float(tl_cfg.get("turn_time_seconds", _online_turn_max_sec))
				_online_bank_max_sec = float(tl_cfg.get("bank_time_seconds", _online_bank_max_sec))
			if team_lobby_ui != null:
				team_lobby_ui.update_lobby_state(payload, _coop_self_peer_id)

		ServerProtocolScript.MSG_OWNERSHIP_UPDATED:
			_apply_coop_metadata_from_payload(payload)
			show_toast("Posse dos atletas atualizada!", false)
			_refresh_online_side_label()

		ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE:
			if input_controller != null and _coop_active:
				var d_pid: int = int(payload.get("player_id", -1))
				if d_pid >= 0:
					var has_p1: bool = payload.has("phase1")
					var has_p2: bool = payload.has("phase2")
					var po1: PhaseOrderScript = ServerProtocolScript.phase_order_from_dict(payload["phase1"] as Dictionary) if (has_p1 and payload["phase1"] is Dictionary) else null
					var po2: PhaseOrderScript = ServerProtocolScript.phase_order_from_dict(payload["phase2"] as Dictionary) if (has_p2 and payload["phase2"] is Dictionary) else null
					input_controller.set_teammate_draft(d_pid, po1, po2, has_p1, has_p2)
					_refresh_views_and_labels()

		ServerProtocolScript.MSG_TEAM_READY_STATE:
			_coop_ready_count = int(payload.get("ready_count", 0))
			_coop_online_count = int(payload.get("online_count", 1))
			_coop_peer_meta = (payload.get("peer_meta", {}) as Dictionary).duplicate(true)
			_refresh_online_side_label()


func _enter_online_match_from_payload(payload: Dictionary) -> void:
	if payload.has("clocks_enabled"):
		_online_clocks_enabled = bool(payload["clocks_enabled"])
	if payload.has("turn_time_seconds"):
		_online_turn_max_sec = float(payload["turn_time_seconds"])
	if payload.has("bank_time_seconds"):
		_online_bank_max_sec = float(payload["bank_time_seconds"])
	var presets_d: Dictionary = payload.get("presets", {}) as Dictionary
	var l_preset: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(presets_d.get("left", {}) as Dictionary)
	var r_preset: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(presets_d.get("right", {}) as Dictionary)
	var st_d: Dictionary = payload.get("state", {}) as Dictionary
	_online_state = ServerProtocolScript.match_state_from_dict(st_d, l_preset, r_preset)
	if _online_state == null:
		show_toast("Erro ao reconstruir estado inicial da partida online.", true)
		return

	_online_club_left = l_preset.club_name if l_preset != null and not l_preset.club_name.is_empty() else "Time Esq."
	_online_club_right = r_preset.club_name if r_preset != null and not r_preset.club_name.is_empty() else "Time Dir."
	_online_turn_submitted = false
	_online_opponent_ready = false
	_online_in_tech_pause = false
	_online_waiting_planning_ack = false
	_forfeit_confirm_timer = 0.0
	if _btn_forfeit != null:
		_btn_forfeit.text = "Desistir"

	var is_coop_match: bool = (str(payload.get("mode", "")) == "TEAM_COOP")
	_coop_active = is_coop_match
	match_mode = MatchMode.ONLINE_TEAM_COOP if is_coop_match else MatchMode.ONLINE_PVP
	if main_menu != null:
		main_menu.close_menu()
	if multiplayer_lobby != null:
		multiplayer_lobby.visible = false
	if team_lobby_ui != null:
		team_lobby_ui.visible = false
	if customization_menu != null:
		customization_menu.visible = false
	if _tutorial_panel != null:
		_tutorial_panel.visible = false
	if _penalty_panel != null:
		_penalty_panel.visible = false
	if _action_bar_panel != null:
		_action_bar_panel.visible = true
	if sandbox_mode != null:
		sandbox_mode.set_placement_mode(false)
		sandbox_mode.set_toolbar_visible(false)
	if camera_rig != null:
		camera_rig.reset_view()
	_apply_live_game_settings(true)
	if cinematic_replay != null:
		cinematic_replay.clear_history()

	_apply_distinct_presets_to_views(l_preset, r_preset)
	if pitch_view != null:
		pitch_view.sync_from_match_state(_online_state)
	if input_controller != null:
		input_controller.bind_match_state(_online_state, _online_team_id)
		if _coop_active:
			_apply_coop_metadata_from_payload(payload)
		else:
			input_controller.set_coop_ownership(false, [])
			if pitch_view != null:
				pitch_view.clear_coop_ownership_visuals()
			_auto_select_controlled_ball_carrier(_online_state, _online_team_id)
		input_controller.input_enabled = true
	if match_hud != null:
		match_hud.reset_stats()
		match_hud.hide_match_finished()
		match_hud.sync_match_state(_online_state)
		_apply_online_clocks(payload.get("clocks", {}) as Dictionary, true)
		var side_txt: String = "ESQUERDA (→)" if _online_team_id == SimConstantsScript.TeamSide.LEFT else "DIREITA (←)"
		match_hud.show_phase_transition("PARTIDA ONLINE", "Você controla: %s" % side_txt, Color(0.24, 0.78, 0.42), 2.0)
	if tactical_audio != null:
		tactical_audio.on_match_whistle("kickoff")

	if player_profile != null and not _online_session_token.is_empty():
		player_profile.save_active_session(_online_public_ws_url, _online_room_id, _online_room_code, _online_team_id, _online_session_token)

	_sync_overlay_visibility()
	_refresh_online_side_label()
	_refresh_views_and_labels()


func _restore_online_from_snapshot(payload: Dictionary) -> void:
	_online_team_id = int(payload.get("team_id", _online_team_id))
	_online_clocks_enabled = bool(payload.get("clocks_enabled", _online_clocks_enabled))
	if not bool(payload.get("match_started", false)):
		return

	var presets_d: Dictionary = payload.get("presets", {}) as Dictionary
	var l_preset: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(presets_d.get("left", {}) as Dictionary)
	var r_preset: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(presets_d.get("right", {}) as Dictionary)
	var st_d: Dictionary = payload.get("state", {}) as Dictionary
	_online_state = ServerProtocolScript.match_state_from_dict(st_d, l_preset, r_preset)
	if _online_state == null:
		return

	_online_club_left = l_preset.club_name if l_preset != null and not l_preset.club_name.is_empty() else "Time Esq."
	_online_club_right = r_preset.club_name if r_preset != null and not r_preset.club_name.is_empty() else "Time Dir."
	_online_turn_submitted = bool(payload.get("self_confirmed", false))
	_online_opponent_ready = bool(payload.get("opponent_confirmed", false))
	var rm_state: int = int(payload.get("room_state", MatchRoomScript.RoomState.PLANNING))
	_online_in_tech_pause = (rm_state == MatchRoomScript.RoomState.PAUSED_TECH)
	_online_waiting_planning_ack = (rm_state == MatchRoomScript.RoomState.RESOLVING)

	var is_coop_match: bool = (str(payload.get("mode", "")) == "TEAM_COOP")
	_coop_active = is_coop_match
	match_mode = MatchMode.ONLINE_TEAM_COOP if is_coop_match else MatchMode.ONLINE_PVP
	if main_menu != null:
		main_menu.close_menu()
	if multiplayer_lobby != null:
		multiplayer_lobby.visible = false
	if team_lobby_ui != null:
		team_lobby_ui.visible = false
	if _action_bar_panel != null:
		_action_bar_panel.visible = true
	if sandbox_mode != null:
		sandbox_mode.set_toolbar_visible(false)

	_apply_distinct_presets_to_views(l_preset, r_preset)
	if pitch_view != null:
		pitch_view.sync_from_match_state(_online_state)
	if cinematic_replay != null:
		cinematic_replay.load_turn_history(payload.get("turn_history", []) as Array)
	if match_hud != null:
		match_hud.handle_server_message(ServerProtocolScript.make_message(ServerProtocolScript.MSG_RECONNECT_SNAPSHOT, payload))
		match_hud.sync_match_state(_online_state)
		_apply_online_clocks(payload.get("clocks", {}) as Dictionary, rm_state == MatchRoomScript.RoomState.PLANNING)
	if input_controller != null:
		input_controller.bind_match_state(_online_state, _online_team_id)
		_auto_select_controlled_ball_carrier(_online_state, _online_team_id)
		input_controller.input_enabled = (rm_state == MatchRoomScript.RoomState.PLANNING and not _online_turn_submitted)

	if rm_state == MatchRoomScript.RoomState.PENALTY_PLANNING:
		var pen: Dictionary = payload.get("penalty_state", {}) as Dictionary
		_online_penalty_kicking_team = int(pen.get("next_kicking_team", SimConstantsScript.TeamSide.LEFT))
		_online_penalty_score_left = int(pen.get("score_left", 0))
		_online_penalty_score_right = int(pen.get("score_right", 0))
		_refresh_penalty_panel()

	_sync_overlay_visibility()
	_refresh_online_side_label()
	_refresh_views_and_labels()


func _apply_online_clocks(clocks: Dictionary, is_planning: bool) -> void:
	if match_hud == null:
		return
	if not _online_clocks_enabled:
		match_hud.set_clocks_disabled_display()
		return
	var side_key: String = "left" if _online_team_id == SimConstantsScript.TeamSide.LEFT else "right"
	var my_clk: Dictionary = clocks.get(side_key, {}) as Dictionary
	if my_clk.is_empty():
		return
	match_hud.update_clocks(
		float(my_clk.get("turn_remaining", _online_turn_max_sec)),
		float(my_clk.get("bank_remaining", _online_bank_max_sec)),
		is_planning,
		_online_turn_max_sec,
		_online_bank_max_sec
	)


func _refresh_online_side_label() -> void:
	if _online_side_label == null:
		return
	if match_mode != MatchMode.ONLINE_PVP and match_mode != MatchMode.ONLINE_TEAM_COOP:
		_online_side_label.visible = false
		return
	var my_club: String = _online_club_left if _online_team_id == SimConstantsScript.TeamSide.LEFT else _online_club_right
	var dir_txt: String = "ESQUERDA → ataca p/ direita" if _online_team_id == SimConstantsScript.TeamSide.LEFT else "DIREITA ← ataca p/ esquerda"
	var state_txt: String = ""
	if _online_in_tech_pause:
		state_txt = " | PAUSA TÉCNICA"
	elif match_mode == MatchMode.ONLINE_TEAM_COOP:
		state_txt = " | CO-OP Prontos: %d/%d (Enter alterna Ready)" % [_coop_ready_count, maxi(1, _coop_online_count)]
	elif _online_turn_submitted:
		state_txt = " | Aguardando adversário..."
	elif _online_opponent_ready:
		state_txt = " | Adversário PRONTO ✓"
	var ping_ms: int = net_client.get_latency_ms() if net_client != null else 0
	var ping_txt: String = " | %dms" % ping_ms if ping_ms > 0 else ""
	_online_side_label.text = "VOCÊ: %s (%s)%s%s" % [my_club, dir_txt, state_txt, ping_txt]


func _on_forfeit_button_pressed() -> void:
	if (match_mode != MatchMode.ONLINE_PVP and match_mode != MatchMode.ONLINE_TEAM_COOP) or net_client == null:
		return
	if _forfeit_confirm_timer <= 0.0:
		_forfeit_confirm_timer = 4.0
		if _btn_forfeit != null:
			_btn_forfeit.text = "Confirmar Desistir?"
		show_toast("Clique novamente em 'Desistir' para confirmar.", true)
		return
	_forfeit_confirm_timer = 0.0
	if _btn_forfeit != null:
		_btn_forfeit.text = "Desistir"
	net_client.send_message(ServerProtocolScript.MSG_FORFEIT_MATCH, {}, _online_room_id)


func _leave_online_room_and_cleanup(clear_saved_session: bool) -> void:
	if net_client != null:
		if not _online_room_id.is_empty() and net_client.is_socket_open():
			net_client.send_message(ServerProtocolScript.MSG_LEAVE_PRIVATE_ROOM, {}, _online_room_id)
		net_client.disconnect_from_server(true)
	if local_host_manager != null:
		local_host_manager.stop_host()
	if clear_saved_session and player_profile != null:
		player_profile.clear_active_session()
	_online_room_id = ""
	_online_room_code = ""
	_online_session_token = ""
	_online_public_ws_url = ""
	_online_self_preset_locked = false
	_online_turn_submitted = false
	_online_opponent_ready = false
	_online_in_tech_pause = false
	_online_waiting_planning_ack = false
	_coop_active = false
	_coop_self_peer_id = -1
	_coop_dirty_drafts.clear()
	_coop_pid_to_owner.clear()
	_coop_peer_meta.clear()
	_coop_ready_count = 0
	_coop_online_count = 0
	if input_controller != null:
		input_controller.set_coop_ownership(false, [])
	if pitch_view != null:
		pitch_view.clear_coop_ownership_visuals()
	_online_state = null


# ------------------------------------------------------------------------------
# Turn Submission & Playback
# ------------------------------------------------------------------------------
func _on_turn_confirmed(orders: TurnOrdersScript) -> void:
	if match_mode == MatchMode.ONLINE_TEAM_COOP:
		if net_client != null and _online_state != null:
			_flush_coop_draft_updates()
			net_client.send_message(
				ServerProtocolScript.MSG_TEAM_TOGGLE_READY,
				{"orders": ServerProtocolScript.turn_orders_to_dict(orders)},
				_online_room_id
			)
		return
	if match_mode == MatchMode.ONLINE_PVP:
		_submit_online_turn(orders)
		return
	if match_mode == MatchMode.BOT_MATCH:
		_submit_bot_match_turn(orders)
		return
	if match_mode == MatchMode.TUTORIAL:
		_submit_tutorial_turn(orders)
		return

	if sandbox_mode == null:
		return
	input_controller.input_enabled = false
	var submit_res: Dictionary = sandbox_mode.submit_active_team_orders(orders)
	if not bool(submit_res.get("resolved", false)):
		input_controller.bind_match_state(sandbox_mode.get_match_state(), sandbox_mode.active_team_id)
		input_controller.input_enabled = not sandbox_mode.placement_mode
		_refresh_views_and_labels()


func _submit_online_turn(orders: TurnOrdersScript) -> void:
	if net_client == null or _online_state == null:
		return
	if _online_turn_submitted or _online_in_tech_pause or _online_waiting_planning_ack:
		return
	orders.team_id = _online_team_id
	orders.turn_number = _online_state.turn_number
	_online_turn_submitted = true
	if input_controller != null:
		input_controller.input_enabled = false
	net_client.send_message(
		ServerProtocolScript.MSG_SUBMIT_ORDERS,
		{"orders": ServerProtocolScript.turn_orders_to_dict(orders)},
		_online_room_id
	)
	show_toast("Turno confirmado — aguardando adversário...", false)
	_refresh_online_side_label()


func _submit_bot_match_turn(orders: TurnOrdersScript) -> void:
	if local_host == null or local_host.get_match_state() == null:
		return
	input_controller.input_enabled = false
	orders.team_id = SimConstantsScript.TeamSide.LEFT
	orders.turn_number = local_host.get_match_state().turn_number

	var res: Dictionary = local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SUBMIT_ORDERS,
			{"orders": ServerProtocolScript.turn_orders_to_dict(orders)}
		)
	)
	var msgs: Array[Dictionary] = local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)

	var resolved_b64: String = ""
	var resolved_turn: int = 0
	var rejected_msg: String = ""
	var rejected_code: String = ""

	for m: Dictionary in msgs:
		var m_type: String = str(m.get("type", ""))
		var payload: Dictionary = m.get("payload", {}) as Dictionary
		if m_type == ServerProtocolScript.MSG_TURN_RESOLVED:
			resolved_b64 = str(payload.get("packet_b64", ""))
			resolved_turn = int(payload.get("turn_number", 0))
		elif m_type == ServerProtocolScript.MSG_MATCH_FINISHED:
			_pending_finish_msg = m
		elif m_type == ServerProtocolScript.MSG_PENALTY_STARTED:
			_pending_penalty_active = true
		elif m_type == ServerProtocolScript.MSG_ORDERS_REJECTED:
			var codes: Array = payload.get("error_codes", []) as Array
			var errs: Array = payload.get("errors", []) as Array
			rejected_code = str(codes[0]) if not codes.is_empty() else "ERR_INVALID_ORDERS"
			rejected_msg = str(errs[0]) if not errs.is_empty() else "Ordens rejeitadas pelo servidor."

	if not resolved_b64.is_empty():
		_on_sandbox_turn_packet_ready(resolved_b64, resolved_turn)
		return

	if not bool(res.get("ok", false)) or not rejected_msg.is_empty():
		show_toast(_translate_rejection_message(rejected_code, rejected_msg), true)

	input_controller.bind_match_state(local_host.get_match_state(), SimConstantsScript.TeamSide.LEFT)
	input_controller.input_enabled = true
	_refresh_views_and_labels()


func _submit_tutorial_turn(orders: TurnOrdersScript) -> void:
	if tutorial_manager == null:
		return
	input_controller.input_enabled = false
	var res: Dictionary = tutorial_manager.submit_player_orders(orders)
	if not bool(res.get("ok", false)):
		var err_code: String = str(res.get("error_code", ""))
		var errs: Array = res.get("errors", []) as Array
		var err_msg: String = str(errs[0]) if not errs.is_empty() else "Ordens inválidas para este passo."
		show_toast(_translate_rejection_message(err_code, err_msg), true)
		input_controller.bind_match_state(get_active_match_state(), SimConstantsScript.TeamSide.LEFT)
		input_controller.input_enabled = true
		_refresh_views_and_labels()
		return

	_last_tutorial_feedback = str(res.get("feedback", ""))
	_last_tutorial_completed = bool(res.get("lesson_completed", false))
	var packet_dict: Dictionary = res.get("packet", {}) as Dictionary
	var packet_b64: String = ""
	if not packet_dict.is_empty():
		var rec: TurnRecorderScript = PacketCodecScript.from_dict(packet_dict)
		if rec != null:
			packet_b64 = Marshalls.raw_to_base64(PacketCodecScript.encode_turn_packet(rec))
	var st_t: MatchStateScript = get_active_match_state()
	var turn_num: int = st_t.turn_number if st_t != null else 1

	if not packet_b64.is_empty():
		_on_sandbox_turn_packet_ready(packet_b64, turn_num)
	else:
		_on_playback_finished(turn_num)


func _submit_penalty_choice(aim_y: float) -> void:
	if match_mode == MatchMode.ONLINE_PVP:
		if net_client == null or _online_penalty_submitted:
			return
		_online_penalty_submitted = true
		net_client.send_message(
			ServerProtocolScript.MSG_SUBMIT_PENALTY,
			{"y": clampf(aim_y, 3.5, 8.5)},
			_online_room_id
		)
		if _penalty_panel != null:
			_penalty_panel.visible = false
		show_toast("Escolha de pênalti enviada — aguardando adversário...", false)
		return
	if local_host == null:
		return
	local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(ServerProtocolScript.MSG_SUBMIT_PENALTY, {"y": aim_y})
	)
	var msgs: Array[Dictionary] = local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)

	for m: Dictionary in msgs:
		var m_type: String = str(m.get("type", ""))
		var payload: Dictionary = m.get("payload", {}) as Dictionary
		if m_type == ServerProtocolScript.MSG_PENALTY_RESOLVED:
			var scored: bool = bool(payload.get("scored", false))
			var sl: int = int(payload.get("score_left", 0))
			var sr: int = int(payload.get("score_right", 0))
			show_toast("Pênalti %s! Placar pênaltis: %d x %d" % ["CONVERTIDO" if scored else "DEFENDIDO/FORA", sl, sr], not scored)
		elif m_type == ServerProtocolScript.MSG_MATCH_FINISHED:
			if _penalty_panel != null:
				_penalty_panel.visible = false
			_pending_penalty_active = false
			if match_hud != null:
				match_hud.handle_server_message(m)
			return

	var room: MatchRoomScript = local_host.get_room()
	if room != null and room.room_state == MatchRoomScript.RoomState.PENALTY_PLANNING:
		_refresh_penalty_panel()
	elif _penalty_panel != null:
		_penalty_panel.visible = false


func _on_sandbox_turn_packet_ready(packet_b64: String, turn_num: int) -> void:
	_pending_auto_replay_index = -1
	if match_hud != null:
		match_hud.record_turn_packet_b64(packet_b64)
		match_hud.show_phase_transition("RESOLUÇÃO", "Turno %d em execução" % turn_num, Color(0.32, 0.68, 1.0), 1.2)
	if cinematic_replay != null:
		var rec_entry: Dictionary = cinematic_replay.record_turn_packet_b64(packet_b64)
		var hist_idx: int = cinematic_replay.get_history_count() - 1
		# Saving slide tackles no longer auto-trigger the cinematic replay;
		# they remain available via manual KEY_C / HUD highlight playback.
		if cinematic_replay.auto_replay_enabled and CinematicReplayControllerScript.highlights_include_auto_replay(rec_entry.get("highlights", []) as Array):
			_pending_auto_replay_index = hist_idx

	if playback_controller != null and playback_controller.load_packet_b64(packet_b64):
		if tactical_overlays != null:
			tactical_overlays.set_playback_visual_mode(true)
		playback_controller.play()
		_refresh_status_label()
		return
	_on_playback_finished(0)


func _on_playback_frame_updated(frame_data: Dictionary) -> void:
	if tactical_overlays == null:
		return
	var players_var: Variant = frame_data.get("players", null)
	if players_var is Dictionary:
		tactical_overlays.sync_live_positions(players_var as Dictionary)


func _on_playback_finished(_turn_num: int) -> void:
	if cinematic_replay != null and cinematic_replay.is_replaying():
		return
	if cinematic_replay != null and _pending_auto_replay_index >= 0:
		var target_idx: int = _pending_auto_replay_index
		_pending_auto_replay_index = -1
		if cinematic_replay.start_highlight_replay(target_idx, 0):
			_refresh_status_label()
			return

	if tactical_overlays != null:
		tactical_overlays.set_playback_visual_mode(false)

	var st_after: MatchStateScript = get_active_match_state()
	var is_online: bool = (match_mode == MatchMode.ONLINE_PVP or match_mode == MatchMode.ONLINE_TEAM_COOP)
	var active_team: int = _online_team_id if is_online else (sandbox_mode.active_team_id if (match_mode == MatchMode.SANDBOX and sandbox_mode != null) else SimConstantsScript.TeamSide.LEFT)
	if st_after != null and pitch_view != null:
		pitch_view.sync_from_match_state(st_after)
	if input_controller != null:
		input_controller.bind_match_state(st_after, active_team)
		_auto_select_controlled_ball_carrier(st_after, active_team)

	if match_hud != null and st_after != null:
		match_hud.sync_match_state(st_after)

	if is_online:
		if _online_waiting_planning_ack and net_client != null and _online_last_resolved_turn > 0:
			net_client.send_message(
				ServerProtocolScript.MSG_PLAYBACK_ACK,
				{"turn_number": _online_last_resolved_turn},
				_online_room_id
			)
		if input_controller != null:
			input_controller.input_enabled = (not _online_waiting_planning_ack and not _online_turn_submitted and not _online_in_tech_pause)
		_refresh_online_side_label()
		_refresh_views_and_labels()
		return

	if match_mode == MatchMode.BOT_MATCH:
		if not _pending_finish_msg.is_empty():
			var fin_msg: Dictionary = _pending_finish_msg.duplicate(true)
			_pending_finish_msg.clear()
			if input_controller != null:
				input_controller.input_enabled = false
			if match_hud != null:
				match_hud.handle_server_message(fin_msg)
			_refresh_views_and_labels()
			return
		var room: MatchRoomScript = local_host.get_room() if local_host != null else null
		if _pending_penalty_active or (room != null and room.room_state == MatchRoomScript.RoomState.PENALTY_PLANNING):
			_pending_penalty_active = false
			if input_controller != null:
				input_controller.input_enabled = false
			_refresh_penalty_panel()
			_refresh_views_and_labels()
			return
		if input_controller != null:
			input_controller.input_enabled = true
		if match_hud != null and st_after != null:
			match_hud.show_phase_transition("PLANEJAMENTO", "Turno %d" % st_after.turn_number, Color(0.24, 0.78, 0.42), 1.0)
	elif match_mode == MatchMode.TUTORIAL:
		_refresh_tutorial_panel()
		if input_controller != null:
			input_controller.input_enabled = not _last_tutorial_completed
		if not _last_tutorial_feedback.is_empty():
			show_toast(_last_tutorial_feedback, false)
	else:
		if input_controller != null and sandbox_mode != null:
			input_controller.input_enabled = not sandbox_mode.placement_mode
		if match_hud != null and st_after != null:
			match_hud.show_phase_transition("PLANEJAMENTO", "Turno %d" % st_after.turn_number, Color(0.24, 0.78, 0.42), 1.0)

	_refresh_views_and_labels()


func _on_cinematic_replay_started(highlight: Dictionary) -> void:
	if input_controller != null:
		input_controller.input_enabled = false
	if tactical_overlays != null:
		tactical_overlays.set_playback_visual_mode(true)
	if replay_banner_label != null:
		replay_banner_label.visible = true
		replay_banner_label.text = "REPLAY CINEMATOGRÁFICO — %s (Espaço/Esc para pular)" % str(highlight.get("label", "LANCE"))
	if match_hud != null:
		match_hud.show_phase_transition("REPLAY CINEMATOGRÁFICO", str(highlight.get("label", "LANCE")), Color(0.98, 0.78, 0.20), 1.6)
	_refresh_status_label()


func _on_cinematic_replay_finished(_highlight: Dictionary) -> void:
	if replay_banner_label != null:
		replay_banner_label.visible = false
	_on_playback_finished(0)


func handle_server_message(msg: Dictionary) -> void:
	if match_hud != null:
		match_hud.handle_server_message(msg)


func _on_replay_button_pressed() -> void:
	if cinematic_replay == null:
		return
	if cinematic_replay.is_replaying():
		cinematic_replay.skip_replay()
	elif cinematic_replay.play_latest_highlight_or_turn():
		if input_controller != null:
			input_controller.input_enabled = false


func _on_placement_mode_changed(enabled: bool) -> void:
	if input_controller != null:
		input_controller.input_enabled = not enabled
	_refresh_status_label()


func _on_control_mode_changed(_both: bool, active_team: int) -> void:
	if input_controller != null and sandbox_mode != null:
		input_controller.bind_match_state(sandbox_mode.get_match_state(), active_team)
	_refresh_views_and_labels()


func _on_sandbox_state_changed(_reason: String) -> void:
	if sandbox_mode != null and pitch_view != null:
		pitch_view.sync_from_match_state(sandbox_mode.get_match_state())
		if input_controller != null:
			input_controller.bind_match_state(sandbox_mode.get_match_state(), sandbox_mode.active_team_id)
	_refresh_views_and_labels()


func _on_tutorial_reset_pressed() -> void:
	if tutorial_manager == null:
		return
	tutorial_manager.reset_current_step()
	_last_tutorial_feedback = ""
	_last_tutorial_completed = false
	var st: MatchStateScript = get_active_match_state()
	if pitch_view != null and st != null:
		pitch_view.sync_from_match_state(st)
	if input_controller != null:
		input_controller.bind_match_state(st, SimConstantsScript.TeamSide.LEFT)
		input_controller.input_enabled = true
		_auto_select_left_ball_carrier(st)
	_refresh_tutorial_panel()
	_refresh_views_and_labels()


func _on_tutorial_next_pressed() -> void:
	if tutorial_manager == null or tutorial_manager.get_active_lesson() == null:
		show_main_menu()
		return
	var next_num: int = tutorial_manager.get_active_lesson().lesson_number + 1
	if next_num <= 3:
		start_tutorial_lesson(next_num)
	else:
		return_to_main_menu_scene()


func _on_input_rejected(code: String, message: String) -> void:
	show_toast(_translate_rejection_message(code, message), true)


func _on_drag_preview_changed(preview: Dictionary) -> void:
	if tactical_overlays != null:
		tactical_overlays.set_drag_preview(preview)
		if bool(preview.get("active", false)):
			tactical_overlays.set_hover_cell(null)
	if overlay_label != null:
		if bool(preview.get("active", false)):
			overlay_label.text = str(preview.get("label", ""))
		elif tactical_overlays != null:
			overlay_label.text = tactical_overlays.get_hud_summary_text()


func _on_pass_aim_armed_changed(armed: bool) -> void:
	if armed:
		if tactical_overlays != null:
			tactical_overlays.set_hover_cell(null)
		var p_phase: int = input_controller.pass_aim_phase if input_controller != null else 1
		var is_chained: bool = (p_phase == 2 and input_controller != null and input_controller.find_registered_pass_receiver() != null)
		if is_chained:
			show_toast("Passe/Chute Etapa 2 (Encadeado): clique com o botão DIREITO no alvo (Esq cancela)", false)
		elif p_phase == 2:
			show_toast("Modo Passe/Chute (Etapa 2): clique com o botão DIREITO no alvo (Esq ou Esc cancela)", false)
		else:
			show_toast("Modo Passe/Chute (Etapa 1): clique com o botão ESQUERDO no alvo (Dir ou Esc cancela)", false)
		_pass_mode_toast_active = true
	elif _pass_mode_toast_active:
		_pass_mode_toast_active = false
		if _toast_panel != null:
			_toast_panel.visible = false
		_toast_timer = 0.0
	_refresh_pass_config_panel()
	_refresh_status_label()


func _refresh_pass_config_panel() -> void:
	if _pass_config_panel == null:
		return
	var armed: bool = (input_controller != null and input_controller.pass_aim_armed)
	_pass_config_panel.visible = armed
	if not armed:
		return

	var phase_idx: int = input_controller.pass_aim_phase
	var is_high: bool = input_controller.high_pass_mode
	var panel_border_col: Color = Color(1.0, 0.86, 0.22, 0.96) if phase_idx == 2 else Color(0.26, 0.86, 0.48, 0.96)
	var cur_style: StyleBoxFlat = _pass_config_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if cur_style != null:
		cur_style.border_color = panel_border_col
	var st: MatchStateScript = get_active_match_state()
	var sel_name: String = ""
	if st != null and input_controller.selected_player_id >= 0:
		var sp: PlayerStateScript = st.get_player(input_controller.selected_player_id)
		if sp != null:
			sel_name = sp.player_name
	var chained_recv: PlayerStateScript = input_controller.find_registered_pass_receiver()
	var is_chained: bool = (phase_idx == 2 and chained_recv != null and sp_matches_id(input_controller.selected_player_id, chained_recv.player_id))
	var mode_tag: String = "PASSE ENCADEADO" if is_chained else "PASSE"
	if _pass_config_label != null:
		_pass_config_label.text = "%s • Fase %d • %s (clique no alvo)" % [mode_tag, phase_idx, sel_name if not sel_name.is_empty() else "Atleta"]

	var on_col: Color = Color(0.55, 1.0, 0.70, 1.0)
	var off_col: Color = Color(0.76, 0.80, 0.86, 1.0)
	if _btn_pass_cfg_low != null:
		_btn_pass_cfg_low.modulate = on_col if not is_high else off_col
	if _btn_pass_cfg_high != null:
		_btn_pass_cfg_high.modulate = on_col if is_high else off_col
	if _btn_pass_cfg_p1 != null:
		_btn_pass_cfg_p1.modulate = on_col if phase_idx == 1 else off_col
	if _btn_pass_cfg_p2 != null:
		_btn_pass_cfg_p2.modulate = on_col if phase_idx == 2 else off_col


static func sp_matches_id(a: int, b: int) -> bool:
	return a >= 0 and a == b


func show_toast(message: String, is_error: bool = true) -> void:
	if _toast_panel == null or _toast_label == null or message.is_empty():
		return
	_pass_mode_toast_active = false
	var bg: Color = Color(0.28, 0.08, 0.08, 0.94) if is_error else Color(0.08, 0.24, 0.14, 0.94)
	var bd: Color = Color(0.95, 0.35, 0.30, 1.0) if is_error else Color(0.32, 0.88, 0.50, 1.0)
	_toast_panel.add_theme_stylebox_override("panel", _make_hud_panel_style(bg, bd, 8))
	_toast_label.text = message
	_toast_panel.visible = true
	_toast_timer = 3.2


static func _translate_rejection_message(code: String, fallback: String) -> String:
	match code:
		"ERR_MOV_BUDGET_EXCEEDED":
			return "Movimento excede o limite de MOV do atleta."
		"ERR_MOV_EXCEEDED_AFTER_SLIDE_TACKLE":
			return "Não é possível mover na Fase 2 após um carrinho na Fase 1."
		"ERR_SLIDE_TACKLE_COOLDOWN":
			return "Carrinho em recarga (cooldown)."
		"ERR_SLIDE_TACKLE_DISTANCE_EXCEEDED":
			return "Distância máxima do carrinho excedida."
		"ERR_VOLEIO_REQUIRED":
			return "Chute na Fase 2 após passe direto exige a skill Voleio pronta."
		"ERR_THROW_IN_NO_PHASE1_MOVE":
			return "Cobrador de lateral não pode andar na Fase 1."
		"ERR_EXCLUSION_ZONE_VIOLATION":
			return "Respeite a zona de exclusão de 2,5 casas na bola parada."
		"ERR_GOAL_KICK_AREA_INVASION":
			return "Adversário não pode invadir a grande área no tiro de meta."
		"ERR_SKILL_ON_COOLDOWN":
			return "Skill em recarga (cooldown)."
		"ERR_TOO_MANY_PHASE1_SEGMENTS":
			return "Fase 1 permite no máximo 2 segmentos de movimento."
		"ERR_TOO_MANY_PHASE2_SEGMENTS":
			return "Fase 2 permite no máximo 1 segmento de movimento."
		"ERR_MAX_TWO_ACTIONS_PER_TURN":
			return "Cada etapa permite apenas 1 ação (andar OU passar/chutar) — máximo de 2 ações por turno."
		"ERR_PASS_RANGE_EXCEEDED":
			return "Passe excede o alcance máximo do atleta (POT)."
		_:
			return fallback if not fallback.is_empty() else "Ação inválida."


func _refresh_tutorial_panel() -> void:
	if _tutorial_panel == null:
		return
	if match_mode != MatchMode.TUTORIAL or tutorial_manager == null:
		_tutorial_panel.visible = false
		return
	var lesson: RefCounted = tutorial_manager.get_active_lesson()
	if lesson == null:
		_tutorial_panel.visible = false
		return
	var prompt: Dictionary = lesson.get_current_step_prompt()
	_tutorial_panel.visible = true
	if _tutorial_title_label != null:
		_tutorial_title_label.text = "Lição %d: %s (Passo %d/%d)" % [
			int(prompt.get("lesson_number", 1)),
			str(prompt.get("title", "")),
			int(prompt.get("step_index", 0)) + 1,
			maxi(1, int(prompt.get("step_count", 1))),
		]
	if _tutorial_instruction_label != null:
		_tutorial_instruction_label.text = str(prompt.get("instruction", ""))
	if _tutorial_feedback_label != null:
		_tutorial_feedback_label.visible = not _last_tutorial_feedback.is_empty()
		_tutorial_feedback_label.text = _last_tutorial_feedback
		_tutorial_feedback_label.modulate = Color(0.45, 0.96, 0.55, 1.0) if _last_tutorial_completed else Color(0.95, 0.85, 0.45, 1.0)
	if _btn_tutorial_next != null:
		_btn_tutorial_next.visible = _last_tutorial_completed
		_btn_tutorial_next.text = "Próxima Lição" if int(prompt.get("lesson_number", 1)) < 3 else "Voltar ao Menu"


func _refresh_penalty_panel() -> void:
	if _penalty_panel == null:
		return
	if match_mode == MatchMode.ONLINE_PVP:
		_penalty_panel.visible = true
		var is_kicker: bool = (_online_penalty_kicking_team == _online_team_id)
		if _penalty_prompt_label != null:
			_penalty_prompt_label.text = "Disputa de Pênaltis (%d x %d) — Escolha o ponto para %s:" % [
				_online_penalty_score_left,
				_online_penalty_score_right,
				"CHUTAR" if is_kicker else "DEFENDER",
			]
		return
	if match_mode != MatchMode.BOT_MATCH or local_host == null:
		_penalty_panel.visible = false
		return
	var room: MatchRoomScript = local_host.get_room()
	if room == null or room.room_state != MatchRoomScript.RoomState.PENALTY_PLANNING or room.penalty_shootout == null:
		_penalty_panel.visible = false
		return
	_penalty_panel.visible = true
	var is_left_kicker: bool = (room.penalty_shootout.next_kicking_team == SimConstantsScript.TeamSide.LEFT)
	if _penalty_prompt_label != null:
		_penalty_prompt_label.text = "Disputa de Pênaltis (%d x %d) — Escolha o canto para %s:" % [
			room.penalty_shootout.score_left,
			room.penalty_shootout.score_right,
			"CHUTAR" if is_left_kicker else "DEFENDER",
		]


func _refresh_views_and_labels() -> void:
	var state: MatchStateScript = get_active_match_state()
	var mate_orders: TurnOrdersScript = input_controller.teammate_orders if (input_controller != null and _coop_active) else null
	if state != null and tactical_overlays != null and input_controller != null:
		tactical_overlays.rebuild(
			state,
			input_controller.current_orders,
			input_controller.selected_player_id,
			input_controller.controlled_team_id,
			input_controller.slide_tackle_armed,
			mate_orders
		)
	if state != null and ghost_preview != null and input_controller != null:
		ghost_preview.compute_preview(
			state,
			input_controller.current_orders,
			input_controller.controlled_team_id,
			mate_orders
		)
	_refresh_status_label()


func _refresh_status_label() -> void:
	if status_label == null:
		return
	var cam_str: String = "Tactical 3D (V)"
	if camera_rig != null:
		if camera_rig.get_mode() == CameraRigScript.CameraMode.TOP_DOWN:
			cam_str = "Top-Down (V)"
		elif camera_rig.get_mode() == CameraRigScript.CameraMode.CINEMATIC_REPLAY:
			cam_str = "Replay Cinematics"
	var pass_str: String = "High (F)" if input_controller != null and input_controller.high_pass_mode else "Low (F)"
	var slide_str: String = "ARMED" if input_controller != null and input_controller.slide_tackle_armed else "off"
	var speed_str: String = "0.25x (Tab)" if playback_controller != null and playback_controller.is_slow_motion() else "1.0x (Tab)"
	var sel_id: int = input_controller.selected_player_id if input_controller != null else -1
	var state: MatchStateScript = get_active_match_state()
	var turn_num: int = state.turn_number if state != null else 1
	var ball_owner_txt: String = "Livre"
	if state != null and state.ball.is_owned():
		var owner_p: PlayerStateScript = state.get_player(state.ball.owner_id)
		ball_owner_txt = owner_p.player_name if owner_p != null else "#%d" % state.ball.owner_id
	status_label.text = "Turn %d | Bola: %s | Cam: %s | Sel: %d | Pass: %s | Slide(R): %s | Speed: %s" % [
		turn_num,
		ball_owner_txt,
		cam_str,
		sel_id,
		pass_str,
		slide_str,
		speed_str,
	]

	if overlay_label != null and tactical_overlays != null:
		overlay_label.text = tactical_overlays.get_hud_summary_text()

	if ghost_label != null and ghost_preview != null:
		ghost_label.visible = ghost_preview.is_enabled()
		ghost_label.text = ghost_preview.get_label_text()

	if cooldowns_label != null and tactical_overlays != null:
		var show_cd_peek: bool = tactical_overlays.is_space_peek_active()
		cooldowns_label.visible = false
		if show_cd_peek:
			var cd_list: Array = tactical_overlays.get_last_overlay_data().get("cooldown_details", []) as Array
			var parts: Array[String] = []
			for item: Variant in cd_list:
				var d: Dictionary = item as Dictionary
				parts.append("%s(C:%d)" % [str(d.get("player_name", "")), int(d.get("slide_tackle_remaining_turns", 0))])
			cooldowns_label.text = "Cooldowns: " + ", ".join(parts)
			_rebuild_cooldowns_peek_panel(cd_list)
		if _cooldowns_peek_panel != null:
			_cooldowns_peek_panel.visible = show_cd_peek

	if skills_label != null:
		var sk_hud_txt: String = _format_selected_skills_hud()
		skills_label.text = sk_hud_txt
		if _skills_hud_panel != null:
			_skills_hud_panel.visible = (input_controller != null and input_controller.selected_player_id >= 0 and not sk_hud_txt.is_empty())

	_refresh_action_bar_buttons(state)
	_refresh_pass_config_panel()

	if _btn_replay != null and cinematic_replay != null:
		_btn_replay.text = "Pular Replay (Esc)" if cinematic_replay.is_replaying() else "Replay (C)"
		_btn_replay.disabled = (not cinematic_replay.is_replaying() and cinematic_replay.get_history_count() == 0)


func _make_cooldown_pill(text_val: String, bg: Color, border: Color, text_col: Color) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _make_hud_btn_style(bg, border, 6, 7, 2, 1))
	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = text_col
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	return pill


func _rebuild_cooldowns_peek_panel(cd_list: Array) -> void:
	if _cooldowns_peek_content == null:
		return
	for child: Node in _cooldowns_peek_content.get_children():
		_cooldowns_peek_content.remove_child(child)
		child.free()

	var left_items: Array[Dictionary] = []
	var right_items: Array[Dictionary] = []
	for item: Variant in cd_list:
		var d: Dictionary = item as Dictionary
		if int(d.get("team_id", 0)) == SimConstantsScript.TeamSide.LEFT:
			left_items.append(d)
		else:
			right_items.append(d)

	var team_defs: Array[Array] = [
		["TIME ESQUERDA", Color(0.24, 0.56, 0.98, 1.0), left_items],
		["TIME DIREITA", Color(0.94, 0.32, 0.28, 1.0), right_items],
	]

	for td: Array in team_defs:
		var col_title: String = str(td[0])
		var team_col: Color = td[1] as Color
		var items: Array[Dictionary] = td[2] as Array[Dictionary]

		var team_card: PanelContainer = PanelContainer.new()
		team_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		team_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		team_card.add_theme_stylebox_override(
			"panel",
			_make_hud_btn_style(Color(0.08, 0.12, 0.18, 0.94), Color(team_col.r, team_col.g, team_col.b, 0.65), 8, 8, 6, 1)
		)
		_cooldowns_peek_content.add_child(team_card)

		var t_vbox: VBoxContainer = VBoxContainer.new()
		t_vbox.add_theme_constant_override("separation", 4)
		team_card.add_child(t_vbox)

		var hdr_row: HBoxContainer = HBoxContainer.new()
		hdr_row.add_theme_constant_override("separation", 6)
		t_vbox.add_child(hdr_row)

		var swatch: ColorRect = ColorRect.new()
		swatch.custom_minimum_size = Vector2(8.0, 14.0)
		swatch.color = team_col
		hdr_row.add_child(swatch)

		var hdr_lbl: Label = Label.new()
		hdr_lbl.text = col_title
		hdr_lbl.add_theme_font_size_override("font_size", 11)
		hdr_lbl.modulate = team_col.lightened(0.35)
		hdr_row.add_child(hdr_lbl)

		for d: Dictionary in items:
			var row_card: PanelContainer = PanelContainer.new()
			row_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_card.add_theme_stylebox_override(
				"panel",
				_make_hud_btn_style(Color(0.09, 0.13, 0.20, 0.92), Color(0.22, 0.34, 0.48, 0.72), 6, 6, 3, 1)
			)
			t_vbox.add_child(row_card)

			var r_hbox: HBoxContainer = HBoxContainer.new()
			r_hbox.add_theme_constant_override("separation", 4)
			row_card.add_child(r_hbox)

			var p_lbl: Label = Label.new()
			p_lbl.text = str(d.get("player_name", "?"))
			p_lbl.custom_minimum_size = Vector2(68.0, 0.0)
			p_lbl.clip_text = true
			p_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			p_lbl.add_theme_font_size_override("font_size", 11)
			p_lbl.modulate = Color(0.92, 0.96, 1.0, 1.0)
			r_hbox.add_child(p_lbl)

			var slide_cd: int = int(d.get("slide_tackle_remaining_turns", 0))
			if slide_cd <= 0:
				r_hbox.add_child(_make_cooldown_pill("Carrinho ✓", Color(0.10, 0.26, 0.18, 0.96), Color(0.30, 0.80, 0.50, 0.90), Color(0.76, 1.0, 0.84, 1.0)))
			else:
				r_hbox.add_child(_make_cooldown_pill("Carrinho %dt" % slide_cd, Color(0.28, 0.12, 0.14, 0.96), Color(0.84, 0.36, 0.36, 0.92), Color(1.0, 0.76, 0.74, 1.0)))

			var sk_cds: Dictionary = d.get("skill_remaining_turns", {}) as Dictionary
			for sk_var: Variant in sk_cds.keys():
				var sk_id: String = str(sk_var)
				var rem: int = int(sk_cds[sk_var])
				var s_info: Dictionary = SimConstantsScript.get_skill_info(sk_id)
				var short_name: String = str(s_info.get("name", sk_id))
				if short_name.length() > 11:
					short_name = short_name.substr(0, 10) + "…"
				if rem <= 0:
					r_hbox.add_child(_make_cooldown_pill("%s ✓" % short_name, Color(0.10, 0.22, 0.32, 0.96), Color(0.32, 0.72, 0.94, 0.88), Color(0.82, 0.96, 1.0, 1.0)))
				else:
					r_hbox.add_child(_make_cooldown_pill("%s %dt" % [short_name, rem], Color(0.26, 0.12, 0.16, 0.96), Color(0.78, 0.34, 0.42, 0.90), Color(1.0, 0.76, 0.78, 1.0)))


func _refresh_action_bar_buttons(state: MatchStateScript) -> void:
	var sel_p: PlayerStateScript = null
	if state != null and input_controller != null and input_controller.selected_player_id >= 0:
		sel_p = state.get_player(input_controller.selected_player_id)
		if sel_p != null and sel_p.team_id != input_controller.controlled_team_id:
			sel_p = null

	if _btn_pass_height != null and input_controller != null:
		var is_high: bool = input_controller.high_pass_mode
		_btn_pass_height.text = "Passe: Alto (F)" if is_high else "Passe: Rasteiro (F)"
		if is_high:
			_apply_hud_btn_state_style(_btn_pass_height, Color(0.14, 0.32, 0.42, 0.96), Color(0.38, 0.84, 1.0, 0.95), Color(0.18, 0.40, 0.52, 1.0), 8, 8, 5, 1)
		else:
			_apply_hud_btn_state_style(_btn_pass_height, Color(0.11, 0.16, 0.24, 0.94), Color(0.28, 0.46, 0.68, 0.88), Color(0.16, 0.23, 0.34, 0.98), 8, 8, 5, 1)

	if _btn_slide_tackle != null and input_controller != null:
		var slide_cd: int = maxi(0, sel_p.slide_tackle_available_turn - state.turn_number) if (sel_p != null and state != null) else 0
		if input_controller.slide_tackle_armed:
			_btn_slide_tackle.text = "Carrinho: ARMADO (R)"
			_btn_slide_tackle.disabled = false
			_apply_hud_btn_state_style(_btn_slide_tackle, Color(0.42, 0.22, 0.08, 0.98), Color(1.0, 0.66, 0.22, 1.0), Color(0.52, 0.28, 0.10, 1.0), 8, 8, 5, 2)
			_btn_slide_tackle.modulate = Color(1.0, 0.96, 0.86, 1.0)
		elif sel_p != null and slide_cd > 0:
			_btn_slide_tackle.text = "Carrinho • CD %dt (R)" % slide_cd
			_btn_slide_tackle.disabled = true
			_apply_hud_btn_state_style(_btn_slide_tackle, Color(0.24, 0.11, 0.13, 0.90), Color(0.72, 0.32, 0.34, 0.88), Color(0.24, 0.11, 0.13, 0.90), 8, 8, 5, 1)
			_btn_slide_tackle.modulate = Color(1.0, 0.76, 0.74, 1.0)
		else:
			_btn_slide_tackle.text = "Carrinho (R)"
			_btn_slide_tackle.disabled = false
			_apply_hud_btn_state_style(_btn_slide_tackle, Color(0.11, 0.16, 0.24, 0.94), Color(0.28, 0.46, 0.68, 0.88), Color(0.16, 0.23, 0.34, 0.98), 8, 8, 5, 1)
			_btn_slide_tackle.modulate = Color(0.92, 0.96, 1.0, 1.0)

	if _btn_camera_toggle != null and camera_rig != null:
		_btn_camera_toggle.text = "Câmera: Topo (V)" if camera_rig.get_mode() == CameraRigScript.CameraMode.TOP_DOWN else "Câmera: 3D (V)"

	if _btn_ghost_toggle != null and ghost_preview != null:
		var g_on: bool = ghost_preview.is_enabled()
		_btn_ghost_toggle.text = "Ghost: ON (G)" if g_on else "Ghost (G)"
		if g_on:
			_apply_hud_btn_state_style(_btn_ghost_toggle, Color(0.12, 0.32, 0.40, 0.96), Color(0.42, 0.88, 1.0, 0.95), Color(0.16, 0.40, 0.50, 1.0), 8, 8, 5, 2)
		else:
			_apply_hud_btn_state_style(_btn_ghost_toggle, Color(0.11, 0.16, 0.24, 0.94), Color(0.28, 0.46, 0.68, 0.88), Color(0.16, 0.23, 0.34, 0.98), 8, 8, 5, 1)

	var key_names: Array[String] = ["Q", "W", "E"]
	for i: int in range(_skill_action_buttons.size()):
		var sb: Button = _skill_action_buttons[i]
		if sel_p == null or i >= sel_p.equipped_skills.size():
			sb.text = "[%s] —" % key_names[i]
			sb.tooltip_text = ""
			sb.disabled = true
			_apply_hud_btn_state_style(sb, Color(0.09, 0.12, 0.16, 0.72), Color(0.20, 0.26, 0.34, 0.65), Color(0.09, 0.12, 0.16, 0.72), 7, 8, 3, 1)
			sb.modulate = Color(0.62, 0.66, 0.72, 1.0)
			continue
		var sid: String = sel_p.equipped_skills[i]
		var info: Dictionary = SimConstantsScript.get_skill_info(sid)
		var s_name: String = str(info.get("name", sid))
		var s_desc: String = str(info.get("description", ""))
		var s_cd_total: int = int(info.get("cooldown", 0))
		sb.tooltip_text = "%s (CD %dt)\n%s" % [s_name, s_cd_total, s_desc]
		var ready: bool = sel_p.is_skill_available(sid, state.turn_number)
		var is_armed: bool = (input_controller != null and input_controller.armed_skill_id == sid)
		if is_armed:
			sb.text = "[%s] %s • ARMADA" % [key_names[i], s_name]
			sb.disabled = false
			_apply_hud_btn_state_style(sb, Color(0.28, 0.24, 0.08, 0.98), Color(1.0, 0.84, 0.30, 1.0), Color(0.36, 0.30, 0.10, 1.0), 7, 8, 3, 2)
			sb.modulate = Color(1.0, 0.96, 0.80, 1.0)
		elif ready:
			sb.text = "[%s] %s" % [key_names[i], s_name]
			sb.disabled = false
			_apply_hud_btn_state_style(sb, Color(0.10, 0.26, 0.34, 0.96), Color(0.32, 0.78, 0.96, 0.92), Color(0.14, 0.34, 0.44, 1.0), 7, 8, 3, 1)
			sb.modulate = Color(0.90, 0.98, 1.0, 1.0)
		else:
			var rem_cd: int = maxi(0, int(sel_p.skill_available_turn.get(sid, 0)) - state.turn_number)
			sb.text = "[%s] %s • CD %dt" % [key_names[i], s_name, rem_cd]
			sb.disabled = true
			_apply_hud_btn_state_style(sb, Color(0.24, 0.11, 0.14, 0.90), Color(0.76, 0.32, 0.38, 0.90), Color(0.24, 0.11, 0.14, 0.90), 7, 8, 3, 1)
			sb.modulate = Color(1.0, 0.76, 0.78, 1.0)


func _format_selected_skills_hud() -> String:
	if input_controller == null:
		return ""
	var state: MatchStateScript = get_active_match_state()
	if state == null or input_controller.selected_player_id < 0:
		return "Skills (Q/W/E): selecione um atleta"
	var p: PlayerStateScript = state.get_player(input_controller.selected_player_id)
	if p == null or p.equipped_skills.is_empty():
		return "Skills (Q/W/E): nenhuma equipada"

	var key_names: Array[String] = ["Q", "W", "E"]
	var items: Array[String] = []
	for i: int in range(mini(3, p.equipped_skills.size())):
		var sid: String = p.equipped_skills[i]
		var info: Dictionary = SimConstantsScript.get_skill_info(sid)
		var s_name: String = str(info.get("name", sid))
		var ready: bool = p.is_skill_available(sid, state.turn_number)
		var state_str: String = "PRONTO" if ready else "CD:%d" % maxi(0, int(p.skill_available_turn.get(sid, 0)) - state.turn_number)
		if input_controller.armed_skill_id == sid:
			if sid == "chute_colocado" or sid == "passe_de_trivela":
				var side_txt: String = "Dir" if input_controller.skill_curve_side >= 0 else "Esq"
				state_str = "ARMADA (Curva %s - F)" % side_txt
			elif sid == "antecipacao":
				state_str = "ARMADA (Clique ponto 2)" if input_controller.has_antecipacao_start_point() else "ARMADA (Clique ponto 1/2)"
			elif sid == "marcacao_cerrada":
				state_str = "ARMADA (Clique adversário)"
			elif sid == "espelhamento":
				state_str = "ARMADA (Clique alvo <=4c)"
			elif sid == "reposicao_relampago":
				state_str = "ARMADA (Passe RMB)"
			elif sid == "lancamento_teleguiado":
				state_str = "ARMADA (Passe da Área)"
			else:
				state_str = "ARMADA"
		items.append("[%s] %s (%s)" % [key_names[i], s_name, state_str])
	return " | ".join(items)


static func _build_default_team(team_side: int) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Diorama %d" % team_side
	team.club_name = "Atlético Azul" if team_side == SimConstantsScript.TeamSide.LEFT else "Rubro F.C."
	team.team_side = team_side

	var is_left: bool = (team_side == SimConstantsScript.TeamSide.LEFT)
	if is_left:
		team.primary_color = Color(0.14, 0.44, 0.92, 1.0)
		team.secondary_color = Color(0.95, 0.96, 0.98, 1.0)
		team.uniform_pattern = "vertical_stripes"
		team.badge_id = "shield_classic"
	else:
		team.primary_color = Color(0.86, 0.20, 0.22, 1.0)
		team.secondary_color = Color(0.96, 0.80, 0.20, 1.0)
		team.uniform_pattern = "diagonal_sash"
		team.badge_id = "crown_fc"

	var ko: Array[Vector2i] = []
	var ca: Array[Vector2i] = []
	var cd: Array[Vector2i] = []
	if is_left:
		team.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT
		ko = [Vector2i(0, 6), Vector2i(3, 3), Vector2i(3, 9), Vector2i(6, 6), Vector2i(9, 4), Vector2i(9, 8)]
		ca = [Vector2i(1, 6), Vector2i(22, 0), Vector2i(20, 4), Vector2i(20, 6), Vector2i(20, 8), Vector2i(18, 6)]
		cd = [Vector2i(0, 6), Vector2i(2, 2), Vector2i(3, 0), Vector2i(3, 4), Vector2i(4, 6), Vector2i(6, 5)]
	else:
		team.corner_defense_corner = SimConstantsScript.CORNER_TOP_RIGHT
		ko = [Vector2i(22, 6), Vector2i(19, 3), Vector2i(19, 9), Vector2i(16, 6), Vector2i(13, 4), Vector2i(13, 8)]
		ca = [Vector2i(21, 6), Vector2i(0, 0), Vector2i(2, 4), Vector2i(2, 6), Vector2i(2, 8), Vector2i(4, 6)]
		cd = [Vector2i(22, 6), Vector2i(20, 2), Vector2i(19, 0), Vector2i(19, 4), Vector2i(18, 6), Vector2i(16, 5)]

	for i: int in range(6):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = "%s_%d" % ["L" if is_left else "R", i]
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		if i == 0:
			p.mov = 8
			p.alc = 10
			p.fir = 10
			p.pas = 8
			p.pot = 6
			p.fis = 4
		else:
			p.mov = 10
			p.pas = 12
			p.pot = 8
			p.fis = 6
			p.fin = 4
			p.dri = 3
			p.def = 3
		p.kickoff_position = ko[i]
		p.corner_attack_position = ca[i]
		p.corner_defense_position = cd[i]
		team.players.append(p)

	return team
