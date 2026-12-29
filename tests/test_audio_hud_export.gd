extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")

const PlaybackControllerScript: GDScript = preload("res://client/playback_controller.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const MatchHUDScript: GDScript = preload("res://client/match_hud.gd")
const WebPlatformBridgeScript: GDScript = preload("res://client/web_platform_bridge.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const TacticalOverlaysScript: GDScript = preload("res://client/tactical_overlays.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const GreyboxMatchScript: GDScript = preload("res://client/greybox_match.gd")


func _make_team(team_side: int) -> TeamPresetScript:
	var team: TeamPresetScript = PresetSerializerScript.create_default_preset("Polished_%d" % team_side, team_side)
	team.club_name = "Atlético Azul" if team_side == SimConstantsScript.TeamSide.LEFT else "Rubro F.C."
	return team


func _make_order(
	wps: Array[Vector2],
	action: int = SimConstantsScript.ActionType.NONE,
	target: Vector2 = Vector2.ZERO,
	target_id: int = -1
) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign(wps)
	po.action_type = action
	po.action_target = target
	po.target_player_id = target_id
	return po


func _clear_ball_owners(state: MatchStateScript) -> void:
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		if p != null:
			p.has_ball = false


# ------------------------------------------------------------------------------
# 1. TacticalAudio: All 9 Cues, Sub-Tick Playback Sync, 25s Clock & 45s Tech Pause
# ------------------------------------------------------------------------------
func test_tactical_audio_all_nine_cues_and_subtick_playback_sync() -> void:
	var audio: TacticalAudioScript = TacticalAudioScript.new()
	audio.build_audio_bank()

	var cues: Array[String] = audio.get_cue_names()
	assert_eq(cues.size(), 9, "All 9 tactical SFX cues registered")
	for c: String in cues:
		var wav: AudioStreamWAV = audio.get_stream(c)
		assert_true(wav != null, "Stream synthesized for %s" % c)
		assert_eq(wav.format, AudioStreamWAV.FORMAT_16_BITS, "%s uses 16-bit PCM WAV" % c)
		assert_true(wav.data.size() > 200, "%s has non-empty PCM data" % c)

	# Bind PlaybackController and step through real CoreSim packets
	var pb: PlaybackControllerScript = PlaybackControllerScript.new()
	audio.bind_playback_controller(pb)

	var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT)

	# Turn 1: Pass + Shot + GK Save/Rebound + Slide Tackle
	var s1: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s1)
	s1.turn_seed = 515
	s1.get_player(1).position = Vector2(14.0, 6.0)
	s1.get_player(1).pas = 20
	s1.get_player(1).has_ball = true
	s1.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(14.0, 6.0))
	s1.get_player(5).position = Vector2(18.0, 6.0)
	s1.get_player(5).fin = 16
	s1.get_player(5).pot = 12
	s1.get_player(6).position = Vector2(22.0, 6.0)
	s1.get_player(6).alc = 20
	s1.get_player(6).fir = 10
	s1.get_player(7).position = Vector2(17.0, 6.0)
	s1.get_player(7).mov = 10

	var o1_l: TurnOrdersScript = TurnOrdersScript.new()
	o1_l.team_id = SimConstantsScript.TeamSide.LEFT
	o1_l.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	# Replace player 5 ball owner cleanly
	s1.get_player(1).has_ball = false
	s1.get_player(5).has_ball = true
	s1.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	var o1_r: TurnOrdersScript = TurnOrdersScript.new()
	o1_r.team_id = SimConstantsScript.TeamSide.RIGHT
	o1_r.set_phase1(7, _make_order([Vector2(18.0, 6.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))

	var rec1: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(s1, o1_l, o1_r, true, rec1)
	pb.load_packet_bytes(PacketCodecScript.encode_turn_packet(rec1))
	pb.play()
	while pb.is_playing():
		pb.step(0.05)

	# Turn 2: Goal -> Goal cheer
	var s2: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s2)
	s2.get_player(5).position = Vector2(19.0, 6.0)
	s2.get_player(5).fin = 20
	s2.get_player(5).pot = 16
	s2.get_player(5).has_ball = true
	s2.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(19.0, 6.0))
	s2.get_player(6).position = Vector2(22.0, 2.0)
	var o2_l: TurnOrdersScript = TurnOrdersScript.new()
	o2_l.team_id = SimConstantsScript.TeamSide.LEFT
	o2_l.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rec2: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(s2, o2_l, TurnOrdersScript.new(), true, rec2)
	pb.load_packet_bytes(PacketCodecScript.encode_turn_packet(rec2))
	pb.play()
	while pb.is_playing():
		pb.step(0.05)

	# Direct subtick edge checks: post hit, gk_rebound, offside whistle
	audio.handle_subtick_event({"type": "shot_off_target", "pos": Vector2(22.5, 3.45), "tick": 10, "time": 0.2})
	audio.handle_subtick_event({"type": "gk_rebound", "pos": Vector2(22.0, 6.0), "tick": 12, "time": 0.25})
	audio.handle_subtick_event({"type": "offside_called", "pos": Vector2(19.0, 5.0), "tick": 15, "time": 0.3})

	# Final 5s clock ticks + 45s tech pause alert
	assert_eq(audio.update_turn_clock(12.0, 60.0, true), "", "No tick at 12s")
	assert_eq(audio.update_turn_clock(4.8, 60.0, true), TacticalAudioScript.CUE_CLOCK_TICK, "Tick at <=5s (sec 5)")
	assert_eq(audio.update_turn_clock(4.4, 60.0, true), "", "No duplicate tick in same second")
	assert_eq(audio.update_turn_clock(3.9, 60.0, true), TacticalAudioScript.CUE_CLOCK_TICK, "Tick at sec 4")
	audio.on_tech_pause_started(SimConstantsScript.TeamSide.RIGHT, 45.0)
	audio.on_match_whistle("kickoff")

	var fired_cues: Array[String] = []
	for entry: Dictionary in audio.get_triggered_log():
		fired_cues.append(str(entry["cue"]))

	for expected_cue: String in cues:
		assert_true(fired_cues.has(expected_cue), "Cue '%s' triggered during verification" % expected_cue)

	# Mute toggle suppresses AudioStreamPlayer output cleanly
	assert_true(not audio.is_muted(), "Starts unmuted")
	assert_true(audio.toggle_mute(), "Muted after toggle")
	assert_true(not audio.play_cue(TacticalAudioScript.CUE_WHISTLE), "play_cue returns false when muted")

	pb.free()
	audio.free()


# ------------------------------------------------------------------------------
# 2. MatchHUD: Phase Transitions, 45s Tech Pause / Reconnect, Stats & End Screen
# ------------------------------------------------------------------------------
func test_match_hud_phase_transitions_reconnect_pause_stats_and_end_screen() -> void:
	var audio: TacticalAudioScript = TacticalAudioScript.new()
	audio.build_audio_bank()
	var hud: MatchHUDScript = MatchHUDScript.new()
	hud.build_hud()
	hud.bind_audio(audio)

	var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT)
	hud.set_club_info(left, right)

	# Smooth phase transition fade-in -> hold -> fade-out
	hud.show_phase_transition("PLANEJAMENTO", "Turno 1", Color(0.24, 0.62, 1.0), 1.0)
	var p_start: Dictionary = hud.get_phase_banner_state()
	assert_true(bool(p_start["visible"]), "Phase banner visible")
	assert_true(float(p_start["alpha"]) < 0.2, "Starts at low alpha for smooth fade-in")
	hud.step_animations(0.25)
	assert_approx(float(hud.get_phase_banner_state()["alpha"]), 1.0, "Reaches full alpha after fade-in")
	hud.step_animations(1.40)
	assert_true(not bool(hud.get_phase_banner_state()["visible"]), "Hides smoothly after hold + fade-out")

	# Tech Pause (45s) -> Reconnect Snapshot -> AFK Warning
	hud.handle_server_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_TECH_PAUSE_STARTED,
		{"team_id": SimConstantsScript.TeamSide.RIGHT, "tech_pause_remaining": 45.0}
	))
	var conn1: Dictionary = hud.get_connection_status()
	assert_true(bool(conn1["panel_visible"]) and bool(conn1["pause_active"]), "45s tech pause panel shown")
	assert_approx(float(conn1["pause_remaining"]), 45.0, "45s countdown initialized")
	assert_true(
		audio.get_triggered_log().any(func(e: Dictionary) -> bool: return str(e["cue"]) == TacticalAudioScript.CUE_TECH_PAUSE_ALERT),
		"45s tech pause fires audio alert"
	)
	hud.step_animations(2.0)
	assert_approx(float(hud.get_connection_status()["pause_remaining"]), 43.0, "Pause countdown ticks smoothly")

	hud.handle_server_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_RECONNECT_SNAPSHOT,
		{"turn_history": []}
	))
	var conn2: Dictionary = hud.get_connection_status()
	assert_true(not bool(conn2["pause_active"]), "Reconnect snapshot clears pause state")
	assert_true(str(conn2["title_text"]).find("RESTAURADA") != -1, "Shows reconnect confirmation toast")

	hud.handle_server_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_AFK_WARNING,
		{"consecutive_timeouts": 2, "max_before_wo": 3}
	))
	assert_eq(int(hud.get_connection_status()["afk_warning_count"]), 2, "AFK warning count tracked")

	# Clock urgency + audio ticks
	hud.update_clocks(4.0, 60.0, true, 25.0)
	assert_true(
		audio.get_triggered_log().any(func(e: Dictionary) -> bool: return str(e["cue"]) == TacticalAudioScript.CUE_CLOCK_TICK),
		"HUD clock update triggers final seconds tick"
	)

	# Accumulate real packet stats: Turn 1 (pass completion) + Turn 2 (goal)
	var st_pass: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(st_pass)
	st_pass.get_player(1).position = Vector2(6.0, 6.0)
	st_pass.get_player(1).pas = 20
	st_pass.get_player(1).has_ball = true
	st_pass.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(6.0, 6.0))
	st_pass.get_player(2).position = Vector2(10.0, 6.0)
	var o_p: TurnOrdersScript = TurnOrdersScript.new()
	o_p.team_id = SimConstantsScript.TeamSide.LEFT
	o_p.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(10.0, 6.0), 2))
	var rec_p: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(st_pass, o_p, TurnOrdersScript.new(), true, rec_p)
	var b64_p: String = Marshalls.raw_to_base64(PacketCodecScript.encode_turn_packet(rec_p))
	hud.record_turn_packet_b64(b64_p)

	var st_goal: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(st_goal)
	st_goal.get_player(5).position = Vector2(19.0, 6.0)
	st_goal.get_player(5).fin = 20
	st_goal.get_player(5).pot = 16
	st_goal.get_player(5).has_ball = true
	st_goal.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(19.0, 6.0))
	st_goal.get_player(6).position = Vector2(22.0, 2.0)
	var o_g: TurnOrdersScript = TurnOrdersScript.new()
	o_g.team_id = SimConstantsScript.TeamSide.LEFT
	o_g.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rec_g: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(st_goal, o_g, TurnOrdersScript.new(), true, rec_g)
	var b64_g: String = Marshalls.raw_to_base64(PacketCodecScript.encode_turn_packet(rec_g))
	hud.record_turn_packet_b64(b64_g)

	var stats: Dictionary = hud.get_match_stats()
	var l_stats: Dictionary = stats["left"] as Dictionary
	assert_eq(int(stats["turns_recorded"]), 2, "2 turns recorded in match stats")
	assert_eq(int(l_stats["passes_attempted"]), 1, "Left attempted 1 pass")
	assert_eq(int(l_stats["passes_completed"]), 1, "Left completed 1 pass")
	assert_eq(int(l_stats["pass_accuracy_pct"]), 100, "Left pass accuracy 100%")
	assert_eq(int(l_stats["shots"]), 1, "Left took 1 shot")
	assert_eq(int(l_stats["shots_on_target"]), 1, "Left put 1 shot on target")
	assert_eq(int(l_stats["goals"]), 1, "Left scored 1 goal")

	# End-of-match overlay
	hud.handle_server_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_MATCH_FINISHED,
		{"winner_team": SimConstantsScript.TeamSide.LEFT, "score_left": 1, "score_right": 0, "reason": "regular_time"}
	))
	assert_true(hud.is_end_screen_visible(), "End-of-match overlay displayed")
	assert_eq(int(hud.get_end_screen_summary()["winner_team"]), SimConstantsScript.TeamSide.LEFT, "Winner captured")

	hud.free()
	audio.free()


# ------------------------------------------------------------------------------
# 3. Export Presets (Windows/Linux/Web), Web RMB/F/X/Space/V & WSS Enforcement
# ------------------------------------------------------------------------------
func test_web_safe_shortcuts_rmb_suppression_wss_and_export_presets() -> void:
	var val: Dictionary = WebPlatformBridgeScript.validate_export_presets("res://export_presets.cfg")
	assert_true(bool(val.get("ok", false)), "Export presets validation passes: %s" % str(val))
	assert_true(bool(val["has_windows_preset"]), "Windows Desktop export preset present")
	assert_true(bool(val["has_linux_preset"]), "Linux export preset present")
	assert_true(bool(val["has_web_preset"]), "Web (WASM) export preset present")
	assert_true(bool(val["web_focus_canvas_on_start"]), "Web focuses canvas on start")
	assert_true(bool(val["web_suppresses_rmb_context_menu"]), "Web suppresses RMB context menu")
	assert_true(bool(val["web_suppresses_space_scroll"]), "Web suppresses Space scroll")
	assert_true(bool(val["web_wss_configured"]), "Web configures WSS transport")
	assert_true(bool(val["web_excludes_tests"]), "Web export excludes tests/*")
	assert_true(bool(val["renderer_is_compatibility"]), "Desktop renderer is gl_compatibility")
	assert_true(bool(val["mobile_renderer_is_compatibility"]), "Mobile/Web renderer is gl_compatibility")
	assert_true(bool(val["zero_enet_references"]), "Zero ENet references in client/ and server/")

	var js_boot: String = WebPlatformBridgeScript.get_web_bootstrap_js()
	assert_true(js_boot.find("contextmenu") != -1 and js_boot.find("Space") != -1, "Runtime JS guards cover contextmenu & Space")

	# WSS transport normalization
	var wss_ok: Dictionary = WebPlatformBridgeScript.normalize_websocket_url("wss://play.tabletopsoccer.gg/ws", true)
	assert_true(bool(wss_ok["ok"]) and bool(wss_ok["is_tls"]), "wss:// accepted")
	var ws_upg: Dictionary = WebPlatformBridgeScript.normalize_websocket_url("ws://play.tabletopsoccer.gg/ws", true)
	assert_true(bool(ws_upg["ok"]) and bool(ws_upg["upgraded_to_wss"]), "Remote ws:// upgraded to wss:// when require_wss=true")
	assert_eq(str(ws_upg["url"]), "wss://play.tabletopsoccer.gg/ws", "Upgraded URL uses wss://")
	var enet_bad: Dictionary = WebPlatformBridgeScript.normalize_websocket_url("enet://127.0.0.1:7777", true)
	assert_true(not bool(enet_bad["ok"]), "enet:// explicitly rejected")

	# Verify browser-safe shortcuts F, X, Space, V, RMB/Shift+LMB
	var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	var rig: CameraRigScript = CameraRigScript.new()
	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, rig)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()

	var key_f: InputEventKey = InputEventKey.new()
	key_f.keycode = KEY_F
	key_f.pressed = true
	assert_true(ic.handle_key_event(key_f) and ic.high_pass_mode, "F toggles pass height")

	var key_v: InputEventKey = InputEventKey.new()
	key_v.keycode = KEY_V
	key_v.pressed = true
	assert_true(rig.handle_key_event(key_v) and rig.get_mode() == CameraRigScript.CameraMode.TOP_DOWN, "V toggles Top-Down")

	var key_sp: InputEventKey = InputEventKey.new()
	key_sp.keycode = KEY_SPACE
	key_sp.pressed = true
	assert_true(ov.handle_key_event(key_sp) and ov.is_space_peek_active(), "Space activates offside/cooldown peek")

	ic.select_player(1)
	var key_x: InputEventKey = InputEventKey.new()
	key_x.keycode = KEY_X
	key_x.pressed = true
	assert_true(ic.handle_key_event(key_x, 1.0) and ic.selected_player_id == -1, "X clears selection cleanly")

	ov.free()
	ic.free()
	rig.free()
	pv.free()


# ------------------------------------------------------------------------------
# 4. Main Scene Full Vertical Slice Integration (Audio + HUD + Diorama + Replay)
# ------------------------------------------------------------------------------
func test_main_scene_full_vertical_slice_integration() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	assert_true(packed != null, "greybox_match.tscn loaded")
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	assert_true(inst.tactical_audio != null, "TacticalAudio integrated in main scene")
	assert_true(inst.match_hud != null, "MatchHUD integrated in main scene")
	assert_true(inst.cinematic_replay != null, "CinematicReplayController integrated in main scene")

	# Initial kickoff whistle & planning banner
	assert_true(
		inst.tactical_audio.get_triggered_log().any(func(e: Dictionary) -> bool: return str(e["cue"]) == TacticalAudioScript.CUE_WHISTLE),
		"Kickoff whistle fired on match start"
	)
	assert_true(bool(inst.match_hud.get_phase_banner_state()["visible"]), "Phase transition banner shown on match start")

	# M key toggles SFX mute
	var key_m: InputEventKey = InputEventKey.new()
	key_m.keycode = KEY_M
	key_m.pressed = true
	inst._unhandled_input(key_m)
	assert_true(inst.tactical_audio.is_muted(), "M key mutes TacticalAudio")
	inst._unhandled_input(key_m)
	assert_true(not inst.tactical_audio.is_muted(), "Second M unmutes TacticalAudio")

	# Server messages route cleanly to MatchHUD
	inst.handle_server_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_TECH_PAUSE_STARTED,
		{"team_id": SimConstantsScript.TeamSide.LEFT, "tech_pause_remaining": 45.0}
	))
	assert_true(bool(inst.match_hud.get_connection_status()["pause_active"]), "Server tech pause updates MatchHUD")

	inst.handle_server_message(ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_MATCH_FINISHED,
		{"winner_team": SimConstantsScript.TeamSide.LEFT, "score_left": 2, "score_right": 1, "reason": "regular_time"}
	))
	assert_true(inst.match_hud.is_end_screen_visible(), "Server match finished opens MatchHUD end screen")

	inst.free()
