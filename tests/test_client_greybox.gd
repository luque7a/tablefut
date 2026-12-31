extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")

const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const PlaybackControllerScript: GDScript = preload("res://client/playback_controller.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const GreyboxMatchScript: GDScript = preload("res://client/greybox_match.gd")


func _make_valid_team(team_side: int) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Greybox Test %d" % team_side
	team.club_name = "Club %d" % team_side
	team.team_side = team_side

	var is_left: bool = (team_side == SimConstantsScript.TeamSide.LEFT)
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


func test_pitch_view_dimensions_pieces_and_compatibility_lighting() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.sync_from_match_state(state)

	var check: Dictionary = pv.validate_compatibility_lighting()
	assert_true(bool(check["renderer_is_compatibility"]), "Renderer configured as gl_compatibility")
	assert_true(bool(check["has_directional_light"]), "DirectionalLight3D created")
	assert_true(bool(check["shadow_enabled"]), "Shadows enabled on DirectionalLight3D")
	assert_true(bool(check["shadow_mode_orthogonal"]), "Orthogonal shadow mode calibrated for Compatibility/WebGL")
	assert_true(bool(check["has_world_environment"]), "WorldEnvironment created")
	assert_eq(int(check["piece_count"]), 12, "12 athlete pieces created")
	assert_true(bool(check["ball_present"]), "Ball node created")
	assert_true(bool(check["goal_width_left_5"]), "Left goal spans exact 5.0 casas")
	assert_true(bool(check["goal_width_right_5"]), "Right goal spans exact 5.0 casas")

	# Verify exact 2D <-> 3D coordinate mapping & snap
	var ball_node: Node3D = pv.get_ball_node()
	assert_approx(ball_node.position.x, SimConstantsScript.KICKOFF_POS.x, "Ball at x=11")
	assert_approx(ball_node.position.z, SimConstantsScript.KICKOFF_POS.y, "Ball at z=6")

	var p0_node: Node3D = pv.get_piece_node(0)
	assert_true(p0_node != null, "Piece 0 exists")
	assert_approx(p0_node.position.x, 0.0, "Left GK at x=0")
	assert_approx(p0_node.position.z, 6.0, "Left GK at z=6")

	assert_eq(PitchViewScript.snap_sim_to_cell(Vector2(10.6, 5.4)), Vector2i(11, 5), "Snap rounds to integer grid cell")
	assert_true(PitchViewScript.is_inside_pitch(Vector2(-0.5, 12.5)), "Border point inside pitch")
	assert_true(not PitchViewScript.is_inside_pitch(Vector2(-0.6, 6.0)), "Outside x=-0.5 detected")

	pv.set_selected_player(2)
	assert_eq(pv.get_selected_player_id(), 2, "Selection ring tracks selected player")
	pv.free()


func test_camera_rig_tactical_3d_and_instant_top_down_toggle() -> void:
	var rig: CameraRigScript = CameraRigScript.new()
	var cam: Camera3D = rig.ensure_camera()
	assert_eq(rig.get_mode(), CameraRigScript.CameraMode.TACTICAL_3D, "Starts in TACTICAL_3D mode")
	assert_eq(cam.projection, Camera3D.PROJECTION_PERSPECTIVE, "Tactical 3D uses perspective projection")
	assert_true(cam.position.z > 12.5, "Tactical 3D camera inclined from sideline")

	rig.adjust_zoom(-0.20)
	assert_approx(rig.get_zoom_level(), 0.80, "adjust_zoom zooms in smoothly")
	rig.adjust_zoom(-2.0)
	assert_approx(rig.get_zoom_level(), CameraRigScript.ZOOM_MIN, "adjust_zoom clamps at ZOOM_MIN")
	rig.set_pan_offset(Vector2(25.0, -25.0))
	assert_approx(rig.get_pan_offset().x, CameraRigScript.PAN_LIMIT_X, "Pan X clamped to PAN_LIMIT_X")
	assert_approx(rig.get_pan_offset().y, -CameraRigScript.PAN_LIMIT_Y, "Pan Y clamped to -PAN_LIMIT_Y")

	var key_v: InputEventKey = InputEventKey.new()
	key_v.keycode = KEY_V
	key_v.pressed = true
	key_v.echo = false

	var handled: bool = rig.handle_key_event(key_v)
	assert_true(handled, "Key V handled by CameraRig")
	assert_eq(rig.get_mode(), CameraRigScript.CameraMode.TOP_DOWN, "Toggles instantly to TOP_DOWN")
	assert_eq(cam.projection, Camera3D.PROJECTION_ORTHOGONAL, "Top-Down uses orthogonal projection")
	assert_eq(rig.get_pan_offset(), Vector2.ZERO, "Toggling view resets pan offset")
	assert_approx(rig.get_zoom_level(), 1.0, "Toggling view resets zoom level")
	assert_approx(cam.position.x, 11.0, "Top-Down centered on midfield x=11")
	assert_approx(cam.position.z, 6.0, "Top-Down centered on pitch z=6")

	rig.handle_key_event(key_v)
	assert_eq(rig.get_mode(), CameraRigScript.CameraMode.TACTICAL_3D, "Second V returns to TACTICAL_3D")
	rig.free()


func test_playback_controller_20hz_catmull_rom_subtick_and_slow_motion() -> void:
	# Verify Catmull-Rom & Hermite pure endpoints
	var cr_start: Vector2 = PlaybackControllerScript.catmull_rom(Vector2(0, 0), Vector2(2, 4), Vector2(6, 4), Vector2(8, 0), 0.0)
	var cr_end: Vector2 = PlaybackControllerScript.catmull_rom(Vector2(0, 0), Vector2(2, 4), Vector2(6, 4), Vector2(8, 0), 1.0)
	assert_true(cr_start.distance_to(Vector2(2, 4)) <= EPSILON, "Catmull-Rom t=0 hits p1")
	assert_true(cr_end.distance_to(Vector2(6, 4)) <= EPSILON, "Catmull-Rom t=1 hits p2")

	var hm_mid: Vector2 = PlaybackControllerScript.hermite(Vector2(0, 0), Vector2(4, 0), Vector2(4, 0), Vector2(4, 0), 0.5)
	assert_approx(hm_mid.x, 2.0, "Hermite linear midpoint x=2")

	# Simulate real CoreSim turn with pass + dribble to produce 20 Hz binary packet + sub-tick events
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).position = Vector2(6.0, 6.0)
	state.get_player(1).has_ball = true
	state.get_player(2).position = Vector2(10.0, 6.0)
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(6.0, 6.0))

	var l_ord: TurnOrdersScript = TurnOrdersScript.new()
	l_ord.team_id = SimConstantsScript.TeamSide.LEFT
	var p1_pass: PhaseOrderScript = PhaseOrderScript.new()
	p1_pass.action_type = SimConstantsScript.ActionType.PASS_LOW
	p1_pass.action_target = Vector2(10.0, 6.0)
	p1_pass.target_player_id = 2
	l_ord.set_phase1(1, p1_pass)
	var p2_run: PhaseOrderScript = PhaseOrderScript.new()
	p2_run.waypoints.append(Vector2(12.0, 6.0))
	l_ord.set_phase2(2, p2_run)

	var rec: TurnRecorderScript = TurnRecorderScript.new()
	var turn_res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, TurnOrdersScript.new(), true, rec)
	assert_true(turn_res.valid, "Simulated turn valid")

	var pkt_bytes: PackedByteArray = PacketCodecScript.encode_turn_packet(rec)

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.sync_from_match_state(state)

	var pb: PlaybackControllerScript = PlaybackControllerScript.new()
	pb.bind_pitch_view(pv)
	assert_true(pb.load_packet_bytes(pkt_bytes), "PlaybackController loaded 20 Hz binary packet")
	assert_true(pb.get_sample_count() >= 3, "Multiple 20 Hz frames loaded")
	assert_true(pb.get_event_count() >= 3, "Sub-tick events loaded")

	var fired_events: Array[String] = []
	pb.subtick_event_triggered.connect(func(ev: Dictionary) -> void:
		fired_events.append(str(ev["type"]))
	)
	var finished_turns: Array[int] = []
	pb.playback_finished.connect(func(t_num: int) -> void:
		finished_turns.append(t_num)
	)

	# Slow-motion mode (0.25x): stepping 0.40s advances 0.10s of playback time
	pb.set_slow_motion(true, 0.25)
	assert_true(pb.is_slow_motion(), "Slow-motion active")
	pb.play()
	pb.step(0.40)
	assert_approx(pb.get_current_time(), 0.10, "Slow-motion advances time at 0.25x")

	# Normal speed completion
	pb.set_slow_motion(false)
	assert_true(not pb.is_slow_motion(), "Normal 1.0x speed restored")
	while pb.is_playing():
		pb.step(0.05)

	assert_true(finished_turns.size() == 1, "playback_finished emitted once")
	assert_true(fired_events.has("windup_started"), "windup_started triggered during playback")
	assert_true(fired_events.has("pass_received"), "pass_received triggered during playback")
	assert_approx(pv.get_piece_node(2).position.x, 12.0, "PitchView synced player 2 to final x=12", 0.05)

	pb.free()
	pv.free()


func test_input_controller_web_safe_controls() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).position = Vector2(3.0, 3.0) # mov=10 -> budget 4.0
	state.get_player(2).position = Vector2(3.0, 9.0)
	state.get_player(5).position = Vector2(18.0, 6.0)
	state.get_player(5).has_ball = true
	state.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.sync_from_match_state(state)

	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, null)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	var rejected_codes: Array[String] = []
	ic.input_rejected.connect(func(code: String, _msg: String) -> void:
		rejected_codes.append(code)
	)
	var confirmed_turns: Array[TurnOrdersScript] = []
	ic.turn_confirmed.connect(func(o: TurnOrdersScript) -> void:
		confirmed_turns.append(o)
	)

	# 1. LMB select player 1 at (3, 3), then simplified 1-segment Phase 1 (replaces previous waypoint)
	ic.handle_primary_click(Vector2(3.1, 2.9))
	assert_eq(ic.selected_player_id, 1, "LMB selected player 1")
	ic.handle_primary_click(Vector2(5.1, 3.0))
	var p1_first: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_true(p1_first != null and p1_first.waypoints.size() == 1, "Phase 1 accepts 1 straight segment")
	assert_eq(p1_first.waypoints[0], Vector2(5.0, 3.0), "First segment snapped to (5, 3)")
	ic.handle_primary_click(Vector2(4.9, 4.1))
	var p1_ord: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_true(p1_ord != null and p1_ord.waypoints.size() == 1, "Simplified Phase 1 keeps 1 segment")
	assert_eq(p1_ord.waypoints[0], Vector2(5.0, 4.0), "Updated segment snapped to (5, 4)")

	# 2. RMB / Shift+LMB Phase 2 movement within remaining MOV (5,4)->(6,4) total = 4.0 <= 4.0
	ic.handle_secondary_click(Vector2(6.0, 4.0))
	var p2_ord: PhaseOrderScript = ic.current_orders.get_phase2(1)
	assert_true(p2_ord != null and p2_ord.waypoints.size() == 1, "Phase 2 movement set via secondary click")

	# Exceeding shared MOV budget via Phase 2 -> rejected cleanly (empty cell (10,4) dist 5 > 1 remaining)
	ic.handle_secondary_click(Vector2(10.0, 4.0))
	assert_true(rejected_codes.has(CoreSimScript.ERR_MOV_BUDGET_EXCEEDED), "Over-budget Phase 2 rejected")

	# 3. Ctrl+Z / Backspace undoes Phase 2 BEFORE Phase 1
	var key_back: InputEventKey = InputEventKey.new()
	key_back.keycode = KEY_BACKSPACE
	key_back.pressed = true
	ic.handle_key_event(key_back)
	assert_true(ic.current_orders.get_phase2(1) == null, "Backspace removed Phase 2 first")
	assert_true(ic.current_orders.get_phase1(1) != null, "Phase 1 preserved after undoing Phase 2")

	var key_ctrl_z: InputEventKey = InputEventKey.new()
	key_ctrl_z.keycode = KEY_Z
	key_ctrl_z.ctrl_pressed = true
	key_ctrl_z.pressed = true
	ic.handle_key_event(key_ctrl_z)
	assert_true(ic.current_orders.get_phase1(1) == null, "Ctrl+Z cleared remaining Phase 1 segment")

	# 4. Single X clears selection; double X clears player 1 orders
	ic.handle_primary_click(Vector2(5.0, 4.0))
	assert_true(ic.current_orders.get_phase1(1) != null, "Phase 1 restored before X test")
	var key_x: InputEventKey = InputEventKey.new()
	key_x.keycode = KEY_X
	key_x.pressed = true
	ic.handle_key_event(key_x, 10.0)
	assert_eq(ic.selected_player_id, -1, "Single X cleared selection")
	assert_true(ic.current_orders.get_phase1(1) != null, "Single X preserves orders")
	ic.handle_key_event(key_x, 10.2)
	assert_true(ic.current_orders.get_phase1(1) == null, "Double X cleared all orders for athlete")

	# 5. Click outside pitch clears selection
	ic.handle_primary_click(Vector2(3.0, 9.0))
	assert_eq(ic.selected_player_id, 2, "Selected player 2")
	ic.handle_primary_click(Vector2(-3.0, 6.0))
	assert_eq(ic.selected_player_id, -1, "Click outside pitch cleared selection")

	# 6. F toggles High Pass, R arms Slide Tackle (and rejects if on cooldown)
	var key_f: InputEventKey = InputEventKey.new()
	key_f.keycode = KEY_F
	key_f.pressed = true
	ic.handle_key_event(key_f)
	assert_true(ic.high_pass_mode, "F toggled High Pass mode ON")

	ic.handle_primary_click(Vector2(3.0, 9.0)) # select player 2
	var key_r: InputEventKey = InputEventKey.new()
	key_r.keycode = KEY_R
	key_r.pressed = true
	ic.handle_key_event(key_r)
	assert_true(ic.slide_tackle_armed, "R armed Slide Tackle")
	ic.handle_primary_click(Vector2(5.0, 9.0))
	assert_true(not ic.slide_tackle_armed, "Executing slide tackle disarms R")
	assert_eq(ic.current_orders.get_phase1(2).action_type, SimConstantsScript.ActionType.SLIDE_TACKLE, "Slide tackle order created")

	# 7. Select ball carrier player 5 at (18, 6) and aim shot into goal y in [3.5, 8.5]
	ic.handle_primary_click(Vector2(18.0, 6.0))
	ic.handle_primary_click(Vector2(22.5, 4.2))
	var shot_po: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(shot_po != null and shot_po.action_type == SimConstantsScript.ActionType.SHOOT, "Clicking goal mouth sets SHOOT")
	assert_approx(shot_po.action_target.x, 22.5, "Shot aims at right goal x=22.5")
	assert_approx(shot_po.action_target.y, 4.2, "Shot preserves continuous y=4.2")

	# 8. Enter confirms valid turn
	var key_enter: InputEventKey = InputEventKey.new()
	key_enter.keycode = KEY_ENTER
	key_enter.pressed = true
	ic.handle_key_event(key_enter)
	assert_eq(confirmed_turns.size(), 1, "Enter confirmed valid turn")

	ic.free()
	pv.free()


func test_slide_tackle_button_routing() -> void:
	# LMB e RMB diferenciam a etapa do carrinho: LMB -> Etapa 1, RMB -> Etapa 2.
	# O preview de hover NÃO infere a etapa a partir de ordens existentes.
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		p.has_ball = false

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.sync_from_match_state(state)

	var ic: InputControllerScript = InputControllerScript.new()
	ic.bind_scene(pv, null)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	var previews: Array[Dictionary] = []
	ic.drag_preview_changed.connect(func(d: Dictionary) -> void:
		previews.append(d)
	)

	# --- RMB com carrinho armado roteia para a Etapa 2 (após movimento na Etapa 1) ---
	ic.handle_primary_click(Vector2(3.0, 9.0)) # seleciona jogador 2 em (3, 9)
	assert_eq(ic.selected_player_id, 2, "Selected player 2 for RMB slide test")
	ic.handle_primary_click(Vector2(4.0, 9.0)) # movimento Etapa 1: (3, 9) -> (4, 9)
	var p1_mv: PhaseOrderScript = ic.current_orders.get_phase1(2)
	assert_true(p1_mv != null and p1_mv.has_movement(), "Phase 1 movement drafted for player 2")

	var key_r: InputEventKey = InputEventKey.new()
	key_r.keycode = KEY_R
	key_r.pressed = true
	ic.handle_key_event(key_r)
	assert_true(ic.slide_tackle_armed, "R armed slide mode")
	ic.handle_secondary_click(Vector2(5.0, 9.0)) # RMB -> carrinho na Etapa 2
	var p2_st: PhaseOrderScript = ic.current_orders.get_phase2(2)
	assert_true(p2_st != null and p2_st.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE, "RMB slide routes to Etapa 2")
	assert_true(not ic.slide_tackle_armed, "RMB slide commit disarms slide mode")

	# --- LMB com carrinho armado roteia para a Etapa 1 ---
	ic.clear_selection() # limpa a seleção anterior para poder trocar de jogador
	ic.handle_primary_click(Vector2(3.0, 3.0)) # seleciona jogador 1 em (3, 3)
	assert_eq(ic.selected_player_id, 1, "Selected player 1 for LMB slide test")
	ic.handle_primary_click(Vector2(4.0, 3.0)) # movimento Etapa 1: (3, 3) -> (4, 3)
	ic.handle_key_event(key_r) # rearma o carrinho
	assert_true(ic.slide_tackle_armed, "R re-armed for LMB slide test")
	ic.handle_primary_click(Vector2(6.0, 3.0)) # LMB -> carrinho na Etapa 1 (substitui o movimento)
	var p1_st: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_true(p1_st != null and p1_st.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE, "LMB slide routes to Etapa 1")
	assert_true(ic.current_orders.get_phase2(1) == null, "LMB slide clears Etapa 2")
	assert_true(not ic.slide_tackle_armed, "LMB slide commit disarms slide mode")

	# --- Preview de hover: a etapa NÃO é mais inferida do movimento da Etapa 1 ---
	ic.handle_primary_click(Vector2(3.0, 3.0)) # re-seleciona jogador 1
	ic.handle_primary_click(Vector2(4.0, 3.0)) # novo movimento Etapa 1 (substitui o carrinho anterior)
	ic.handle_key_event(key_r) # arma o carrinho novamente
	previews.clear()
	var sel_p1: PlayerStateScript = state.get_player(1)
	ic._emit_slide_aim_preview(sel_p1, Vector2(6.0, 3.0), null)
	assert_eq(previews.size(), 1, "Hover preview emitted")
	var prev: Dictionary = previews[0]
	assert_eq(prev["kind"], "slide", "Preview kind is slide")
	assert_eq(int(prev["phase"]), 1, "Preview stays on Etapa 1 even with Etapa 1 movement drafted")
	assert_approx(prev["from_pos"].x, 3.0, "Preview starts from the player's real position, not the draft endpoint")
	assert_approx(prev["from_pos"].y, 3.0, "Preview from_pos y preserved")

	ic.free()
	pv.free()


func test_greybox_main_scene_loads_headless_without_errors() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	assert_true(packed != null, "greybox_match.tscn loaded")
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	assert_true(inst != null, "GreyboxMatch instantiated")
	inst._build_nodes()
	inst._start_local_sandbox_match()
	assert_true(inst.pitch_view != null, "PitchView present")
	assert_true(inst.camera_rig != null, "CameraRig present")
	assert_true(inst.playback_controller != null, "PlaybackController present")
	assert_true(inst.input_controller != null, "InputController present")
	assert_eq(inst.pitch_view.get_piece_count(), 12, "Greybox scene spawns 12 pieces")
	inst.free()
