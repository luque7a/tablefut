extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const MainMenuScript: GDScript = preload("res://client/main_menu.gd")
const MainMenuSceneScript: GDScript = preload("res://client/main_menu_scene.gd")
const GreyboxMatchScript: GDScript = preload("res://client/greybox_match.gd")
const BotBaseScript: GDScript = preload("res://bots/bot_base.gd")


func test_game_settings_defaults_persistence_and_section_resets() -> void:
	var tmp_path: String = "user://test_game_settings_tmp.cfg"
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)

	var gs: GameSettingsScript = GameSettingsScript.new(tmp_path)
	gs.set_video_setting("window_mode", 2, false)
	gs.set_video_setting("resolution", "1920x1080", false)
	gs.set_video_setting("vsync", false, false)
	gs.set_video_setting("fps_limit", 144, false)
	gs.set_video_setting("shadows_enabled", false, false)
	gs.set_video_setting("msaa_3d", 2, false)
	gs.set_video_setting("render_scale", 0.85, false)
	gs.set_video_setting("stadium_details_enabled", false, false)
	gs.set_video_setting("menu_bg_3d_enabled", false, false)
	gs.set_video_setting("menu_bg_orbit_enabled", false, false)

	gs.set_controls_setting("default_camera_mode", 1, false)
	gs.set_controls_setting("camera_sensitivity", 9.0, false) # clamped to 2.0
	gs.set_controls_setting("grid_visible", false, false)
	gs.set_controls_setting("grid_opacity", 0.01, false) # clamped to 0.05

	gs.set_gameplay_setting("bot_turns_per_half", 10, false)
	gs.set_gameplay_setting("bot_tiebreaker_mode", "golden_goal", false)
	gs.set_gameplay_setting("bot_clocks_enabled", true, false)
	gs.set_gameplay_setting("ghost_preview_default", true, false)
	gs.set_gameplay_setting("auto_replay_goals", false, false)
	gs.set_gameplay_setting("slow_motion_default", true, false)
	gs.set_gameplay_setting("show_hud_tips", false, false)

	assert_approx(gs.camera_sensitivity, 2.0, "camera_sensitivity clamped to 2.0")
	assert_approx(gs.grid_opacity, 0.05, "grid_opacity clamped to 0.05")
	assert_true(gs.save_settings(tmp_path), "GameSettings saves to temporary ConfigFile")

	var reloaded: GameSettingsScript = GameSettingsScript.new(tmp_path)
	assert_true(reloaded.load_settings(tmp_path), "GameSettings loads from temporary ConfigFile")
	assert_eq(reloaded.window_mode, 2, "window_mode persisted")
	assert_eq(reloaded.resolution, "1920x1080", "resolution persisted")
	assert_true(not reloaded.vsync, "vsync persisted")
	assert_eq(reloaded.fps_limit, 144, "fps_limit persisted")
	assert_true(not reloaded.shadows_enabled, "shadows_enabled persisted")
	assert_eq(reloaded.msaa_3d, 2, "msaa_3d persisted")
	assert_approx(reloaded.render_scale, 0.85, "render_scale persisted")
	assert_true(not reloaded.stadium_details_enabled, "stadium_details_enabled persisted")
	assert_true(not reloaded.menu_bg_3d_enabled, "menu_bg_3d_enabled persisted")
	assert_true(not reloaded.menu_bg_orbit_enabled, "menu_bg_orbit_enabled persisted")

	assert_eq(reloaded.default_camera_mode, 1, "default_camera_mode persisted")
	assert_approx(reloaded.camera_sensitivity, 2.0, "camera_sensitivity persisted")
	assert_true(not reloaded.grid_visible, "grid_visible persisted")
	assert_approx(reloaded.grid_opacity, 0.05, "grid_opacity persisted")

	assert_eq(reloaded.bot_turns_per_half, 10, "bot_turns_per_half persisted")
	assert_eq(reloaded.bot_tiebreaker_mode, "golden_goal", "bot_tiebreaker_mode persisted")
	assert_true(reloaded.bot_clocks_enabled, "bot_clocks_enabled persisted")
	assert_true(reloaded.ghost_preview_default, "ghost_preview_default persisted")
	assert_true(not reloaded.auto_replay_goals, "auto_replay_goals persisted")
	assert_true(reloaded.slow_motion_default, "slow_motion_default persisted")
	assert_true(not reloaded.show_hud_tips, "show_hud_tips persisted")

	# Independent section resets
	reloaded.reset_video_defaults(false)
	assert_true(reloaded.shadows_enabled and reloaded.fps_limit == 60, "Video reset restored video defaults")
	assert_eq(reloaded.default_camera_mode, 1, "Video reset did not overwrite controls")
	assert_eq(reloaded.bot_turns_per_half, 10, "Video reset did not overwrite gameplay")

	reloaded.reset_controls_defaults(false)
	assert_eq(reloaded.default_camera_mode, 0, "Controls reset restored camera default")
	assert_eq(reloaded.bot_turns_per_half, 10, "Controls reset did not overwrite gameplay")

	reloaded.reset_gameplay_defaults(false)
	assert_eq(reloaded.bot_turns_per_half, 15, "Gameplay reset restored bot_turns_per_half")
	assert_eq(reloaded.bot_tiebreaker_mode, "ranked", "Gameplay reset restored bot_tiebreaker_mode")
	assert_true(reloaded.auto_replay_goals and reloaded.show_hud_tips, "Gameplay reset restored tactical flags")

	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)


func test_main_menu_scene_loads_standalone_and_routes_launches() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load("res://project.godot"), OK, "project.godot loaded")
	assert_eq(
		str(cfg.get_value("application", "run/main_scene", "")),
		"res://client/main_menu.tscn",
		"run/main_scene points to dedicated main_menu.tscn"
	)

	var packed: PackedScene = ResourceLoader.load("res://client/main_menu.tscn") as PackedScene
	assert_true(packed != null, "main_menu.tscn loaded")
	var menu_scene: MainMenuSceneScript = packed.instantiate() as MainMenuSceneScript
	menu_scene.build_scene()

	assert_true(menu_scene.backdrop_pitch != null, "Decorative BackdropPitchView created")
	assert_eq(menu_scene.backdrop_pitch.get_piece_count(), 0, "No match pieces spawned in MainMenuScene")
	assert_true(menu_scene.backdrop_camera != null and menu_scene.backdrop_camera.current, "MenuBackdropCamera created and current")
	assert_true(menu_scene.main_menu != null and menu_scene.main_menu.visible, "MainMenu UI mounted and visible")
	assert_true(menu_scene.main_menu.get_customization_menu().is_embedded_mode(), "Embedded customizer enabled in MainMenuScene")

	# Verify orbit & 3D background toggles
	var prev_angle: float = menu_scene.get_orbit_angle()
	menu_scene.step_orbit(0.5)
	assert_true(menu_scene.get_orbit_angle() > prev_angle, "Backdrop camera orbits gently")

	menu_scene.game_settings.set_video_setting("menu_bg_3d_enabled", false, false)
	assert_true(not menu_scene.backdrop_pitch.visible, "Toggling menu_bg_3d_enabled hides decorative stadium")
	menu_scene.game_settings.reset_video_defaults(false)
	assert_true(menu_scene.backdrop_pitch.visible, "Reset restores decorative stadium visibility")

	# Verify launch routing stores pending launch payload
	GameSettingsScript.consume_pending_launch()
	menu_scene.main_menu.set_selected_bot_profile(BotBaseScript.PROFILE_PRESS_SWEEPER_GK)
	menu_scene.main_menu.play_bot_requested.emit(BotBaseScript.PROFILE_PRESS_SWEEPER_GK)
	var launch_bot: Dictionary = GameSettingsScript.consume_pending_launch()
	assert_eq(str(launch_bot.get("mode", "")), "bot", "Bot launch mode queued")
	assert_eq(str(launch_bot.get("bot_profile_id", "")), BotBaseScript.PROFILE_PRESS_SWEEPER_GK, "Bot profile queued")

	menu_scene.main_menu.tutorial_requested.emit(2)
	var launch_tut: Dictionary = GameSettingsScript.consume_pending_launch()
	assert_eq(str(launch_tut.get("mode", "")), "tutorial", "Tutorial launch mode queued")
	assert_eq(int(launch_tut.get("lesson_number", 0)), 2, "Tutorial lesson queued")

	menu_scene.main_menu.multiplayer_requested.emit()
	var launch_mp: Dictionary = GameSettingsScript.consume_pending_launch()
	assert_eq(str(launch_mp.get("mode", "")), "multiplayer_lobby", "Multiplayer lobby mode queued")

	menu_scene.main_menu.sandbox_requested.emit()
	var launch_sb: Dictionary = GameSettingsScript.consume_pending_launch()
	assert_eq(str(launch_sb.get("mode", "")), "sandbox", "Sandbox launch mode queued")

	menu_scene.free()


func test_main_menu_separated_tabs_settings_and_customizer_1280x720() -> void:
	var gs: GameSettingsScript = GameSettingsScript.new("user://test_menu_ui_gs.cfg")
	var audio: TacticalAudioScript = TacticalAudioScript.new()
	audio.build_audio_bank()
	var prof: PlayerProfileLocalScript = PlayerProfileLocalScript.new("user://test_menu_ui_prof.json", "user://test_menu_ui_sess.json")
	var menu: MainMenuScript = MainMenuScript.new()
	menu.build_ui()
	menu.bind_audio(audio)
	menu.bind_settings(gs, prof, false)

	assert_eq(menu.get_active_tab(), "play", "Starts on play tab")
	var play_card: PanelContainer = menu.find_child("MenuCard", true, false) as PanelContainer
	assert_true(play_card != null, "Play MenuCard exists")
	assert_true(play_card.get_combined_minimum_size().x <= 640.0 and play_card.get_combined_minimum_size().y <= 690.0, "Play MenuCard fits 1280x720")

	# Customize tab & sub-tabs
	menu.select_tab("customize")
	assert_eq(menu.get_active_tab(), "customize", "Switches to customize tab")
	assert_eq(menu.get_active_customize_subtab(), "club", "Customize defaults to club sub-tab")
	var embedded_cust := menu.get_customization_menu()
	assert_true(embedded_cust != null and embedded_cust.is_embedded_mode(), "Embedded CustomizationMenu present")
	var close_btn: Button = embedded_cust.find_child("CloseCustomizerButton", true, false) as Button
	assert_true(close_btn != null and not close_btn.visible, "Embedded customizer hides standalone Close button")

	menu.select_customize_subtab("gameplay")
	assert_eq(menu.get_active_customize_subtab(), "gameplay", "Switches to gameplay sub-tab")
	var gp_card: PanelContainer = menu.find_child("GameplaySettingsCard", true, false) as PanelContainer
	assert_true(gp_card != null and gp_card.get_combined_minimum_size().x <= 1260.0 and gp_card.get_combined_minimum_size().y <= 650.0, "Gameplay card fits 1280x720")

	var gp_panel := menu.get_gameplay_settings_panel()
	var nick_edit: LineEdit = gp_panel.find_child("GameplayNicknameEdit", true, false) as LineEdit
	var turns_opt: OptionButton = gp_panel.find_child("BotTurnsOption", true, false) as OptionButton
	nick_edit.text = "CoachAce"
	nick_edit.text_changed.emit("CoachAce")
	assert_eq(prof.nickname, "CoachAce", "Nickname edit updates PlayerProfileLocal")
	turns_opt.select(0)
	turns_opt.item_selected.emit(0) # 5 turns
	assert_eq(gs.bot_turns_per_half, 5, "BotTurnsOption updates GameSettings")
	var summary_lbl: Label = menu.find_child("BotRulesSummaryLabel", true, false) as Label
	assert_true(summary_lbl.text.find("2x5") != -1, "Play tab Bot rules summary updates live")

	# Settings tab & 3 sub-tabs
	menu.select_tab("settings")
	assert_eq(menu.get_active_tab(), "settings", "Switches to settings tab")
	assert_eq(menu.get_active_settings_subtab(), "video", "Settings defaults to video sub-tab")
	var s_card: PanelContainer = menu.find_child("SettingsCard", true, false) as PanelContainer
	assert_true(s_card != null and s_card.get_combined_minimum_size().x <= 1260.0 and s_card.get_combined_minimum_size().y <= 650.0, "Settings card fits 1280x720")

	var sys_panel := menu.get_system_settings_panel()
	var shadows_cb: CheckBox = sys_panel.find_child("ShadowsCheckBox", true, false) as CheckBox
	shadows_cb.button_pressed = false
	assert_true(not gs.shadows_enabled, "ShadowsCheckBox updates GameSettings")

	menu.select_settings_subtab("audio")
	assert_eq(menu.get_active_settings_subtab(), "audio", "Switches to audio sub-tab")
	assert_true(menu.get_audio_settings_panel() != null, "Embedded AudioSettingsPanel exposed")

	menu.select_settings_subtab("controls")
	assert_eq(menu.get_active_settings_subtab(), "controls", "Switches to controls sub-tab")
	var grid_cb: CheckBox = sys_panel.find_child("GridVisibleCheckBox", true, false) as CheckBox
	grid_cb.button_pressed = false
	assert_true(not gs.grid_visible, "GridVisibleCheckBox updates GameSettings")

	# How to Play tab
	menu.select_tab("how_to_play")
	assert_eq(menu.get_active_tab(), "how_to_play", "Switches to how_to_play tab")
	var h_card: PanelContainer = menu.find_child("HowToPlayCard", true, false) as PanelContainer
	assert_true(h_card != null and h_card.get_combined_minimum_size().x <= 1260.0 and h_card.get_combined_minimum_size().y <= 650.0, "HowToPlay card fits 1280x720")

	menu.free()
	audio.free()


func test_graphics_and_controls_apply_to_pitch_view_stadium_and_camera() -> void:
	var gs: GameSettingsScript = GameSettingsScript.new("user://test_apply_gs.cfg")
	gs.set_video_setting("shadows_enabled", false, false)
	gs.set_video_setting("stadium_details_enabled", false, false)
	gs.set_controls_setting("grid_visible", false, false)
	gs.set_controls_setting("grid_opacity", 0.35, false)
	gs.set_controls_setting("default_camera_mode", CameraRigScript.CameraMode.TOP_DOWN, false)
	gs.set_controls_setting("camera_sensitivity", 1.5, false)

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.apply_graphics_settings(gs)
	assert_true(not pv.are_shadows_enabled(), "PitchView disables directional shadows")
	assert_true(not pv.is_grid_visible(), "PitchView hides tactical grid")
	assert_approx(pv.get_grid_opacity(), 0.35, "PitchView applies grid opacity")
	assert_true(not pv.are_stadium_details_enabled(), "DioramaStadium hides crowd & details")

	var rig: CameraRigScript = CameraRigScript.new()
	rig.apply_control_settings(gs, true)
	assert_eq(rig.get_mode(), CameraRigScript.CameraMode.TOP_DOWN, "CameraRig applies default camera mode")
	assert_approx(rig.pan_sensitivity, 1.5, "CameraRig applies pan sensitivity")
	assert_approx(rig.zoom_sensitivity, 1.5, "CameraRig applies zoom sensitivity")

	pv.free()
	rig.free()


func test_in_match_pause_menu_live_settings_and_online_leave_confirmation() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst.start_bot_match(BotBaseScript.PROFILE_DEFENSIVE_COUNTER)

	# Pause menu opens via Menu button / method, hides HUD & disables input
	inst.open_pause_menu("pause")
	assert_true(inst.pause_menu != null and inst.pause_menu.visible, "PauseMenu opens")
	assert_true(not inst.match_hud.visible, "MatchHUD hidden while PauseMenu open")
	assert_true(not inst.input_controller.input_enabled, "Input disabled while PauseMenu open")

	inst.pause_menu.select_tab("settings")
	assert_eq(inst.pause_menu.get_active_tab(), "settings", "PauseMenu switches to settings tab")
	inst.game_settings.set_video_setting("shadows_enabled", false, false)
	assert_true(not inst.pitch_view.are_shadows_enabled(), "Live shadow toggle applies mid-match")
	inst.game_settings.set_controls_setting("grid_visible", false, false)
	assert_true(not inst.pitch_view.is_grid_visible(), "Live grid toggle applies mid-match")

	inst.pause_menu.select_tab("gameplay")
	assert_eq(inst.pause_menu.get_active_tab(), "gameplay", "PauseMenu switches to gameplay tab")
	assert_true(inst.pause_menu.get_gameplay_settings_panel().is_in_match_mode(), "Gameplay panel locked in-match")
	inst.game_settings.set_gameplay_setting("auto_replay_goals", false, false)
	assert_true(not inst.cinematic_replay.auto_replay_enabled, "Live auto_replay_goals applies mid-match")
	inst.game_settings.set_gameplay_setting("show_hud_tips", false, false)
	var tip_lbl: Label = inst.find_child("ControlsTipLabel", true, false) as Label
	assert_true(tip_lbl != null and not tip_lbl.visible, "Live show_hud_tips hides tip label")

	inst.close_pause_menu()
	assert_true(not inst.pause_menu.visible, "PauseMenu closes")
	assert_true(inst.match_hud.visible, "MatchHUD restored after resume")
	assert_true(inst.input_controller.input_enabled, "Input restored after resume")

	# Online PvP hides Restart and requires 2 clicks to leave
	inst.match_mode = GreyboxMatchScript.MatchMode.ONLINE_PVP
	inst.open_pause_menu("pause")
	var restart_btn: Button = inst.pause_menu.find_child("RestartMatchButton", true, false) as Button
	var return_btn: Button = inst.pause_menu.find_child("ReturnMainMenuButton", true, false) as Button
	assert_true(restart_btn != null and not restart_btn.visible, "Restart hidden in Online PvP")
	var leave_emitted: Array[int] = [0]
	inst.pause_menu.return_to_menu_requested.connect(func() -> void: leave_emitted[0] += 1)
	return_btn.pressed.emit()
	assert_eq(leave_emitted[0], 0, "First click on Leave in Online PvP asks confirmation")
	assert_true(inst.pause_menu.is_confirming_online_leave(), "Confirmation state active")
	return_btn.pressed.emit()
	assert_eq(leave_emitted[0], 1, "Second click confirms leaving Online PvP")

	# Reset shared settings cleanly
	inst.game_settings.reset_video_defaults(false)
	inst.game_settings.reset_controls_defaults(false)
	inst.game_settings.reset_gameplay_defaults(false)
	inst.free()


func test_bot_match_uses_gameplay_settings_rules() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()

	inst.game_settings.set_gameplay_setting("bot_turns_per_half", 10, false)
	inst.game_settings.set_gameplay_setting("bot_tiebreaker_mode", "golden_goal", false)
	inst.game_settings.set_gameplay_setting("bot_clocks_enabled", true, false)
	inst.game_settings.set_gameplay_setting("ghost_preview_default", true, false)
	inst.game_settings.set_gameplay_setting("slow_motion_default", true, false)

	assert_true(inst.start_bot_match(BotBaseScript.PROFILE_DEFENSIVE_COUNTER), "Bot match starts with custom rules")
	var room := inst.local_host.get_room()
	assert_true(room != null and room.config != null, "Bot match RoomConfig exists")
	assert_eq(room.config.turns_per_half, 10, "Bot match uses configured turns_per_half")
	assert_eq(room.config.tiebreaker_mode, "golden_goal", "Bot match uses configured tiebreaker_mode")
	assert_true(room.config.clocks_enabled, "Bot match uses configured clocks_enabled")
	assert_true(inst.ghost_preview.is_enabled(), "Bot match applies ghost_preview_default")
	assert_true(inst.playback_controller.is_slow_motion(), "Bot match applies slow_motion_default")

	inst.game_settings.reset_video_defaults(false)
	inst.game_settings.reset_controls_defaults(false)
	inst.game_settings.reset_gameplay_defaults(false)
	inst.free()


func test_customization_menu_spacious_layout_prominent_controls_and_no_right_overflow() -> void:
	var cust_script: GDScript = preload("res://client/customization_menu.gd")
	var menu = cust_script.new()
	menu.build_ui()
	menu.refresh_all()

	# Check all 4 workspace tabs fit comfortably inside 1280px with zero right overflow
	for tab_idx: int in [0, 1, 2, 3]:
		menu.set_center_tab(tab_idx)
		var min_sz: Vector2 = menu.get_combined_minimum_size()
		assert_true(min_sz.x <= 1240.0, "CustomizationMenu tab %d min width <= 1240px (got %.1f)" % [tab_idx, min_sz.x])

	# Verify MainMenu unifies Multiplayer into a single button
	var MainMenuScript: GDScript = preload("res://client/main_menu.gd")
	var mm: Control = MainMenuScript.new() as Control
	mm.call("build_ui")
	assert_true(mm.find_child("MultiplayerButton", true, false) != null, "MainMenu has unified MultiplayerButton")
	assert_true(mm.find_child("TeamCoopButton", true, false) == null, "MainMenu no longer duplicates TeamCoopButton")
	mm.free()

	# Verify LocalMatchHost.poll() resolves BOT_MATCH immediately on player clock expiry
	var LocalMatchHostScript: GDScript = preload("res://server/local_match_host.gd")
	var MatchRoomScript: GDScript = preload("res://server/match_room.gd")
	var ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
	var PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
	var bot_cfg: RefCounted = MatchRoomScript.RoomConfig.new() as RefCounted
	bot_cfg.set("clocks_enabled", true)
	bot_cfg.set("afk_enabled", false)
	bot_cfg.set("turn_time_seconds", 50.0)
	bot_cfg.set("bank_time_seconds", 120.0)
	var lmh: RefCounted = LocalMatchHostScript.new() as RefCounted
	var preset_src: Control = cust_script.new() as Control
	preset_src.call("build_ui")
	var raw_lp: Resource = preset_src.call("get_active_preset") as Resource
	var lp: Resource = raw_lp.call("duplicate_preset") as Resource
	preset_src.free()
	var setup_res: Dictionary = lmh.call("setup_bot_match", lp, null, bot_cfg, BotBaseScript.PROFILE_DEFENSIVE_COUNTER) as Dictionary
	assert_true(bool(setup_res.get("ok", false)), "BOT_MATCH setup succeeds")
	lmh.call("pop_messages", SimConstantsScript.TeamSide.LEFT)
	lmh.call("pop_messages", SimConstantsScript.TeamSide.RIGHT)
	lmh.call("poll", 170.5)
	var lmh_msgs: Array = lmh.call("pop_messages", SimConstantsScript.TeamSide.LEFT) as Array
	var got_resolved: bool = false
	for msg_var: Variant in lmh_msgs:
		var msg: Dictionary = msg_var as Dictionary
		if str(msg.get("type", "")) == ServerProtocolScript.MSG_TURN_RESOLVED:
			got_resolved = true
			break
	assert_true(got_resolved, "BOT_MATCH resolves turn immediately when player clock expires")

	# Verify prominent Budget Card, progress bar, remaining readout, and ResetBudgetButton
	var budget_card: Control = menu.find_child("BudgetCard", true, false) as Control
	var budget_bar: ProgressBar = menu.find_child("SalaryCapBar", true, false) as ProgressBar
	var budget_rem: Label = menu.find_child("SalaryCapRemainingLabel", true, false) as Label
	var reset_budget_btn: Button = menu.find_child("ResetBudgetButton", true, false) as Button
	assert_true(budget_card != null and budget_card.visible, "BudgetCard is visible")
	assert_true(budget_bar != null and budget_bar.max_value == 310.0, "SalaryCapBar spans 310 pts cap")
	assert_true(budget_rem != null and not budget_rem.text.is_empty(), "SalaryCapRemainingLabel shows remaining readout")
	assert_true(reset_budget_btn != null and reset_budget_btn.visible, "ResetBudgetButton is visible")

	var active_p: Resource = menu.call("get_active_preset") as Resource
	var club_before: String = str(active_p.get("club_name"))
	var players_arr: Array = active_p.get("players") as Array
	var p1_name_before: String = str((players_arr[1] as Resource).get("player_name"))
	assert_true(bool(menu.call("reset_all_budget")), "reset_all_budget() succeeds")
	var after_p: Resource = menu.call("get_active_preset") as Resource
	var val_after: RefCounted = PresetValidatorScript.call("validate_preset", after_p, false) as RefCounted
	assert_eq(int(val_after.get("total_cost")), 0, "Total budget reset to 0")
	assert_eq(str(after_p.get("club_name")), club_before, "Club name preserved on budget reset")
	assert_eq(str(((after_p.get("players") as Array)[1] as Resource).get("player_name")), p1_name_before, "Player name preserved on budget reset")

	# Verify tab 0 shows side-by-side Attributes & Skills cards with prominent buttons
	menu.set_center_tab(0)
	var attrs_box: Control = menu.find_child("AttrsTabBox", true, false) as Control
	var split: HBoxContainer = menu.find_child("AttrsSkillsSplit", true, false) as HBoxContainer
	assert_true(attrs_box != null and attrs_box.visible, "AttrsTabBox visible on tab 0")
	assert_true(split != null and split.get_child_count() == 2, "Attributes and Skills displayed side-by-side")

	for ak: String in ["mov", "pas", "pot", "fin", "dri", "def", "fis"]:
		var desc_lbl: Label = menu.find_child("AttrDesc_%s" % ak, true, false) as Label
		assert_true(desc_lbl != null and not desc_lbl.text.is_empty(), "AttrDesc_%s displays attribute explanation" % ak)

	var minus_btn: Button = menu.find_child("AttrMinus_mov", true, false) as Button
	var plus_btn: Button = menu.find_child("AttrPlus_mov", true, false) as Button
	assert_true(minus_btn != null and minus_btn.custom_minimum_size.x >= 40.0 and minus_btn.custom_minimum_size.y >= 34.0, "Attribute minus button is prominent")
	assert_true(plus_btn != null and plus_btn.custom_minimum_size.x >= 72.0 and plus_btn.custom_minimum_size.y >= 34.0, "Attribute plus button is prominent")

	var any_skill_btn: Button = menu.find_child("SkillBtn_voleio", true, false) as Button
	assert_true(any_skill_btn != null and any_skill_btn.custom_minimum_size.y >= 46.0, "Skill button is prominent")

	# Verify tab 2 shows FormationTabBox and hides AttrsTabBox
	menu.set_center_tab(2)
	var form_box: Control = menu.find_child("FormationTabBox", true, false) as Control
	assert_true(form_box != null and form_box.visible and not attrs_box.visible, "FormationTabBox visible on tab 2")

	# Verify tab 3 shows ClubTabBox
	menu.set_center_tab(3)
	var club_box: Control = menu.find_child("ClubTabBox", true, false) as Control
	assert_true(club_box != null and club_box.visible and not form_box.visible, "ClubTabBox visible on tab 3")

	menu.free()


func test_fullscreen_default_and_toggle_shortcut() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load("res://project.godot"), OK, "project.godot loaded")
	assert_eq(int(cfg.get_value("display", "window/size/mode", 0)), 3, "project.godot launches in fullscreen mode (3)")

	var gs: GameSettingsScript = GameSettingsScript.new("user://test_fs_gs.cfg")
	assert_eq(gs.window_mode, 1, "GameSettings defaults to fullscreen (window_mode=1)")

	var changed_count: Array[int] = [0]
	gs.video_changed.connect(func() -> void: changed_count[0] += 1)

	var after_first: int = gs.toggle_fullscreen(null, false)
	assert_eq(after_first, 0, "First toggle switches fullscreen -> windowed (0)")
	assert_eq(gs.window_mode, 0, "window_mode updated to 0")
	assert_eq(changed_count[0], 1, "video_changed emitted on first toggle")

	var after_second: int = gs.toggle_fullscreen(null, false)
	assert_eq(after_second, 1, "Second toggle switches windowed -> fullscreen (1)")
	assert_eq(gs.window_mode, 1, "window_mode updated to 1")
	assert_eq(changed_count[0], 2, "video_changed emitted on second toggle")

	gs.set_video_setting("window_mode", 0, false)
	gs.reset_video_defaults(false)
	assert_eq(gs.window_mode, 1, "reset_video_defaults restores fullscreen (1)")


func test_skill_descriptions_slide_parallax_and_cooldowns_peek_ui() -> void:
	# 1. All 21 skills in SKILL_CATALOG have non-empty descriptions
	assert_eq(SimConstantsScript.SKILL_CATALOG.size(), 21, "SKILL_CATALOG has 21 skills")
	for sid_var: Variant in SimConstantsScript.SKILL_CATALOG.keys():
		var sid: String = str(sid_var)
		var desc: String = SimConstantsScript.get_skill_description(sid)
		assert_true(not desc.strip_edges().is_empty(), "Skill '%s' has non-empty description" % sid)

	# 2. CustomizationMenu renders SkillDesc_* cards while respecting 1280px layout bounds
	var cust_script: GDScript = preload("res://client/customization_menu.gd")
	var menu = cust_script.new()
	menu.build_ui()
	menu.refresh_all()
	menu.set_center_tab(0)
	var desc_lbl: Label = menu.find_child("SkillDesc_voleio", true, false) as Label
	assert_true(desc_lbl != null and not desc_lbl.text.is_empty(), "SkillDesc_voleio rendered inside skill card")
	assert_true(menu.get_combined_minimum_size().x <= 1240.0, "CustomizationMenu with skill descriptions fits within 1240px (got %.1f)" % menu.get_combined_minimum_size().x)
	menu.free()

	# 3. GreyboxMatch CooldownsPeekPanel + styled skill/slide cooldown buttons within 1280x720 bounds
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()
	var st = inst.get_active_match_state()
	var p1 = st.get_player(1)
	p1.equipped_skills = ["voleio", "corte_seco"]
	p1.mark_skill_used("voleio", st.turn_number)
	p1.mark_slide_tackle_used(st.turn_number)

	inst.input_controller.select_player(1)
	inst._refresh_views_and_labels()

	var slide_btn: Button = inst.find_child("SlideTackleButton", true, false) as Button
	assert_true(slide_btn != null and slide_btn.disabled and slide_btn.text.contains("CD"), "SlideTackleButton shows cooldown when on CD")
	var sk_btn0: Button = inst.find_child("SkillActionButton0", true, false) as Button
	assert_true(sk_btn0 != null and sk_btn0.disabled and sk_btn0.text.contains("CD"), "SkillActionButton0 shows cooldown when on CD")
	assert_true(not sk_btn0.tooltip_text.is_empty(), "SkillActionButton0 has skill description tooltip")

	var action_bar: PanelContainer = inst.find_child("ActionBarPanel", true, false) as PanelContainer
	assert_true(action_bar != null and action_bar.get_combined_minimum_size().x <= 1252.0, "Styled ActionBarPanel fits inside 1280px")

	# Activate Space peek and verify CooldownsPeekPanel populates cleanly
	inst.tactical_overlays.set_space_peek(true)
	var cd_panel: PanelContainer = inst.find_child("CooldownsPeekPanel", true, false) as PanelContainer
	assert_true(cd_panel != null and cd_panel.visible, "CooldownsPeekPanel visible on Space peek")
	var cols: HBoxContainer = cd_panel.find_child("CooldownsPeekColumns", true, false) as HBoxContainer
	assert_true(cols != null and cols.get_child_count() == 2, "CooldownsPeekPanel displays 2 team columns")

	# Slide tackle click prioritizes picked_opp_override position over offset ground hit
	var p2 = st.get_player(2)
	var opp7 = st.get_player(7)
	p2.position = Vector2(10.0, 6.0)
	opp7.position = Vector2(11.0, 7.0)
	inst.input_controller.select_player(2)
	inst.input_controller.set_slide_tackle_armed(true)
	# Pass a ground hit shifted by perspective parallax (11.6, 5.2), but picked_opp_override = opp7 at (11, 7)
	inst.input_controller.handle_primary_click(Vector2(11.6, 5.2), null, opp7)
	var p2_ord = inst.input_controller.current_orders.get_phase1(2)
	assert_true(p2_ord != null and p2_ord.is_slide_tackle(), "Slide tackle order committed using picked opponent")
	assert_eq(p2_ord.waypoints[0], Vector2(11.0, 7.0), "Slide tackle snapped to opp7 exact cell (11,7) instead of parallax point")

	inst.free()
