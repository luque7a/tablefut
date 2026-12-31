extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")

const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const PlaybackControllerScript: GDScript = preload("res://client/playback_controller.gd")
const CinematicReplayControllerScript: GDScript = preload("res://client/cinematic_replay.gd")
const AthleteAnimMachineScript: GDScript = preload("res://client/athlete_anim_machine.gd")
const AthleteMiniatureScript: GDScript = preload("res://client/athlete_miniature.gd")
const GreyboxMatchScript: GDScript = preload("res://client/greybox_match.gd")


func _make_team(
	team_side: int,
	p_color: Color = Color(0.15, 0.45, 0.90, 1.0),
	s_color: Color = Color(0.95, 0.95, 0.95, 1.0),
	pattern: String = "solid"
) -> TeamPresetScript:
	var team: TeamPresetScript = PresetSerializerScript.create_default_preset("Diorama_%d" % team_side, team_side)
	team.primary_color = p_color
	team.secondary_color = s_color
	team.uniform_pattern = pattern
	return team


func _make_order(
	wps: Array[Vector2],
	action: int = SimConstantsScript.ActionType.NONE,
	target: Vector2 = Vector2.ZERO,
	target_id: int = -1,
	skill_id: String = ""
) -> PhaseOrderScript:
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.waypoints.assign(wps)
	po.action_type = action
	po.action_target = target
	po.target_player_id = target_id
	po.skill_id = skill_id
	return po


func _clear_ball_owners(state: MatchStateScript) -> void:
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		if p != null:
			p.has_ball = false


# ------------------------------------------------------------------------------
# 1. Diorama Stadium, Turf Shader & Compatibility WebGL Budget
# ------------------------------------------------------------------------------
func test_diorama_stadium_turf_shader_and_compatibility_budget() -> void:
	var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT, Color(0.12, 0.40, 0.92), Color(0.98, 0.98, 0.98), "vertical_stripes")
	var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT, Color(0.86, 0.18, 0.22), Color(0.96, 0.82, 0.20), "diagonal_sash")
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.apply_team_presets(left, right)
	pv.sync_from_match_state(state)

	var compat: Dictionary = pv.validate_compatibility_lighting()
	assert_true(bool(compat["renderer_is_compatibility"]), "Project uses gl_compatibility")
	assert_true(bool(compat["has_directional_light"]), "Sun directional light created")
	assert_true(bool(compat["shadow_enabled"]), "Sun shadow enabled")
	assert_true(bool(compat["shadow_mode_orthogonal"]), "Single orthogonal shadow mode for WebGL")
	assert_true(bool(compat["has_world_environment"]), "WorldEnvironment created")
	assert_true(bool(compat["goal_width_left_5"]), "Left goal preserves exact 5.0 width")
	assert_true(bool(compat["goal_width_right_5"]), "Right goal preserves exact 5.0 width")

	var perf: Dictionary = pv.get_diorama_performance_report()
	assert_true(bool(perf["turf_uses_shader"]), "Turf pitch uses procedural Compatibility ShaderMaterial")
	assert_true(bool(perf["stadium_built"]), "DioramaStadium built")
	assert_eq(int(perf["bleacher_stand_count"]), 3, "3 lightweight stepped bleacher stands (open camera side)")
	assert_true(int(perf["seat_multimesh_instances"]) >= 100, "MultiMesh crowd instanced in 1 draw call (>=100 seats)")
	assert_eq(int(perf["floodlight_count"]), 4, "4 corner miniature floodlight towers")
	assert_eq(int(perf["corner_flag_count"]), 4, "4 corner flags")
	assert_true(bool(perf["single_pass_orthogonal_shadow"]), "Exactly 1 shadow-casting light (orthogonal)")
	assert_true(bool(perf["forbidden_forward_features_disabled"]), "SDFGI/SSAO/SSIL/SSR/VolumetricFog all disabled")
	assert_true(not bool(perf["has_physics_3d_nodes"]), "Zero PhysicsBody3D/Area3D nodes in diorama")
	assert_true(int(perf["shadow_casting_meshes"]) <= 40, "Bounded shadow-casting mesh count (%d)" % int(perf["shadow_casting_meshes"]))

	# Verify stacked stadium deck surfaces have strict vertical clearance (no coplanar Z-fighting)
	var stadium: Node3D = pv.get_diorama_stadium()
	var table_base: MeshInstance3D = stadium.find_child("TableBase", true, false) as MeshInstance3D
	var slate_deck: MeshInstance3D = stadium.find_child("SlateDeck", true, false) as MeshInstance3D
	var turf_apron: MeshInstance3D = stadium.find_child("TurfApron", true, false) as MeshInstance3D
	var turf_pitch: MeshInstance3D = pv.find_child("TurfPitch", true, false) as MeshInstance3D
	assert_true(table_base != null and slate_deck != null and turf_apron != null and turf_pitch != null, "All stacked deck meshes present")
	var base_top: float = table_base.position.y + (table_base.mesh as BoxMesh).size.y * 0.5
	var slate_top: float = slate_deck.position.y + (slate_deck.mesh as BoxMesh).size.y * 0.5
	var apron_top: float = turf_apron.position.y + (turf_apron.mesh as BoxMesh).size.y * 0.5
	var pitch_top: float = turf_pitch.position.y
	assert_true(slate_top - base_top >= 0.015, "SlateDeck top (%.3f) clears TableBase top (%.3f)" % [slate_top, base_top])
	assert_true(apron_top - slate_top >= 0.015, "TurfApron top (%.3f) clears SlateDeck top (%.3f)" % [apron_top, slate_top])
	assert_true(pitch_top - apron_top >= 0.015, "TurfPitch top (%.3f) clears TurfApron top (%.3f)" % [pitch_top, apron_top])

	pv.free()


# ------------------------------------------------------------------------------
# 2. Stylized Athlete Miniatures, Club Uniform Patterns & GK Visuals
# ------------------------------------------------------------------------------
func test_athlete_miniatures_club_uniforms_and_patterns() -> void:
	var patterns: Array[String] = ["solid", "vertical_stripes", "horizontal_hoops", "diagonal_sash"]
	for idx: int in range(patterns.size()):
		var pat: String = patterns[idx]
		var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT, Color(0.10, 0.50, 0.85), Color(0.96, 0.90, 0.25), pat)
		var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT, Color(0.75, 0.14, 0.30), Color(0.95, 0.95, 0.95), "solid")
		var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)

		var pv: PitchViewScript = PitchViewScript.new()
		pv.build_pitch()
		pv.apply_team_presets(left, right)
		pv.sync_from_match_state(state)

		assert_eq(pv.get_piece_count(), 12, "12 stylized miniatures spawned")
		var outfield: AthleteMiniatureScript = pv.get_miniature(1)
		var gk: AthleteMiniatureScript = pv.get_miniature(0)
		assert_true(outfield != null and gk != null, "Miniatures are AthleteMiniature instances")
		assert_true(outfield.get_node_or_null("BodyPivot/TorsoPivot/JerseyTorso") != null, "Articulated jersey torso present")
		assert_true(outfield.get_node_or_null("BodyPivot/LeftLegPivot") != null, "Articulated left leg pivot present")
		assert_true(outfield.get_node_or_null("BodyPivot/TorsoPivot/RightArmPivot") != null, "Articulated right arm pivot present")

		var style_out: Dictionary = outfield.get_club_style()
		assert_eq(str(style_out["uniform_pattern"]), pat, "Applied uniform pattern %s" % pat)
		assert_eq(int(style_out["pattern_mode"]), idx, "Shader pattern_mode matches %d" % idx)
		assert_true((style_out["primary_color"] as Color).is_equal_approx(left.primary_color), "Club primary color applied")
		assert_true((style_out["secondary_color"] as Color).is_equal_approx(left.secondary_color), "Club secondary color applied")
		assert_true(not bool(style_out["is_goalkeeper"]), "Outfield player flagged non-GK")
		assert_true(bool(gk.get_club_style()["is_goalkeeper"]), "GK miniature flagged as goalkeeper")

		pv.free()


# ------------------------------------------------------------------------------
# 3. Sub-Tick Animation State Machine (All 9 States + Scrubbing + Skip Pause)
# ------------------------------------------------------------------------------
func test_animation_machine_all_nine_states_synced_with_subtick_events() -> void:
	# Part A: Pass + Receive Pause 0.20s + Dribble + Run + Idle
	var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT)
	var s_pass: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_pass)
	s_pass.turn_seed = 4201
	s_pass.get_player(1).position = Vector2(5.0, 6.0)
	s_pass.get_player(1).pas = 20
	s_pass.get_player(1).pot = 10
	s_pass.get_player(1).has_ball = true
	s_pass.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(5.0, 6.0))
	s_pass.get_player(2).position = Vector2(9.0, 6.0)
	s_pass.get_player(2).mov = 10
	s_pass.get_player(3).position = Vector2(4.0, 2.0)

	var o_pass_l: TurnOrdersScript = TurnOrdersScript.new()
	o_pass_l.team_id = SimConstantsScript.TeamSide.LEFT
	o_pass_l.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(9.0, 6.0), 2))
	o_pass_l.set_phase2(2, _make_order([Vector2(9.0, 4.0)])) # Triggers 0.20s receive pause then dribble!
	o_pass_l.set_phase1(3, _make_order([Vector2(7.0, 2.0)])) # Uninvolved runner -> RUN

	var rec_pass: TurnRecorderScript = TurnRecorderScript.new()
	var res_pass: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_pass, o_pass_l, TurnOrdersScript.new(), true, rec_pass)
	assert_true(res_pass.valid, "Pass/receive/dribble turn valid")

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.sync_from_match_state(s_pass)
	var pb: PlaybackControllerScript = PlaybackControllerScript.new()
	pb.bind_pitch_view(pv)
	assert_true(pb.load_packet_bytes(PacketCodecScript.encode_turn_packet(rec_pass)), "Loaded pass packet")

	# Sample key moments along timeline & verify deterministic states on miniatures
	var m1: AthleteMiniatureScript = pv.get_miniature(1)
	var m2: AthleteMiniatureScript = pv.get_miniature(2)
	var m3: AthleteMiniatureScript = pv.get_miniature(3)
	var m4: AthleteMiniatureScript = pv.get_miniature(4) # Stationary -> IDLE

	pv.apply_interpolated_frame(pb.sample_at_time(0.10))
	assert_eq(m1.get_anim_state_name(), "windup", "Passer enters windup before 0.28s")
	assert_eq(m3.get_anim_state_name(), "run", "Off-ball mover enters run")
	assert_eq(m4.get_anim_state_name(), "idle", "Stationary player stays idle")

	pv.apply_interpolated_frame(pb.sample_at_time(0.32))
	assert_eq(m1.get_anim_state_name(), "pass", "Passer enters pass on ball launch")

	# Find exact control_pause_started timestamp for receiver 2
	var pause_t: float = -1.0
	for ev: Dictionary in pb.get_events():
		if str(ev["type"]) == "control_pause_started" and int(ev["actor_id"]) == 2:
			pause_t = float(ev["time"])
			break
	assert_true(pause_t > 0.0, "control_pause_started event recorded")
	pv.apply_interpolated_frame(pb.sample_at_time(pause_t + 0.08))
	assert_eq(m2.get_anim_state_name(), "receive_pause_020s", "Receiver enters receive_pause_020s during 0.20s window")

	pv.apply_interpolated_frame(pb.sample_at_time(pause_t + 0.32))
	assert_eq(m2.get_anim_state_name(), "dribble", "Receiver transitions to dribble after 0.20s pause")

	# Scrubbing backward must deterministically restore windup
	pv.apply_interpolated_frame(pb.sample_at_time(0.10))
	assert_eq(m1.get_anim_state_name(), "windup", "Seek/scrub backward deterministically restores windup")

	# Part B: Domínio Orientado skips receive_pause_020s
	var s_dom: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_dom)
	s_dom.get_player(1).position = Vector2(5.0, 6.0)
	s_dom.get_player(1).pas = 20
	s_dom.get_player(1).pot = 10
	s_dom.get_player(1).has_ball = true
	s_dom.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(5.0, 6.0))
	s_dom.get_player(2).position = Vector2(9.0, 6.0)
	s_dom.get_player(2).mov = 10
	s_dom.get_player(2).equipped_skills = ["dominio_orientado"]

	var o_dom_l: TurnOrdersScript = TurnOrdersScript.new()
	o_dom_l.team_id = SimConstantsScript.TeamSide.LEFT
	o_dom_l.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(9.0, 6.0), 2))
	o_dom_l.set_phase2(2, _make_order([Vector2(9.0, 4.0)], SimConstantsScript.ActionType.NONE, Vector2.ZERO, -1, "dominio_orientado"))
	var rec_dom: TurnRecorderScript = TurnRecorderScript.new()
	var res_dom: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_dom, o_dom_l, TurnOrdersScript.new(), true, rec_dom)
	assert_true(res_dom.valid, "Dominio Orientado turn valid")
	pb.load_packet_bytes(PacketCodecScript.encode_turn_packet(rec_dom))
	assert_true(
		not m2.get_anim_machine().has_interval_for_state(AthleteAnimMachineScript.AnimState.RECEIVE_PAUSE_020S),
		"Domínio Orientado skips receive_pause_020s interval"
	)

	# Part C: Shot + GK Dive + Slide Tackle
	var s_shot: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_shot)
	s_shot.turn_seed = 777
	s_shot.get_player(5).position = Vector2(18.0, 6.0)
	s_shot.get_player(5).fin = 16
	s_shot.get_player(5).pot = 12
	s_shot.get_player(5).has_ball = true
	s_shot.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	s_shot.get_player(6).position = Vector2(22.0, 6.0) # Right GK
	s_shot.get_player(6).alc = 18
	s_shot.get_player(6).fir = 8
	s_shot.get_player(7).position = Vector2(14.0, 4.0) # Defender doing slide tackle
	s_shot.get_player(7).mov = 10

	var o_shot_l: TurnOrdersScript = TurnOrdersScript.new()
	o_shot_l.team_id = SimConstantsScript.TeamSide.LEFT
	o_shot_l.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var o_shot_r: TurnOrdersScript = TurnOrdersScript.new()
	o_shot_r.team_id = SimConstantsScript.TeamSide.RIGHT
	o_shot_r.set_phase1(7, _make_order([Vector2(17.0, 4.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))

	var rec_shot: TurnRecorderScript = TurnRecorderScript.new()
	var res_shot: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_shot, o_shot_l, o_shot_r, true, rec_shot)
	assert_true(res_shot.valid, "Shot + GK + Slide turn valid")
	pb.load_packet_bytes(PacketCodecScript.encode_turn_packet(rec_shot))

	var m5: AthleteMiniatureScript = pv.get_miniature(5)
	var m6: AthleteMiniatureScript = pv.get_miniature(6)
	var m7: AthleteMiniatureScript = pv.get_miniature(7)

	pv.apply_interpolated_frame(pb.sample_at_time(0.40))
	assert_eq(m5.get_anim_state_name(), "shoot", "Shooter enters shoot state")
	assert_eq(m7.get_anim_state_name(), "slide_tackle", "Sliding defender enters slide_tackle state")

	var gk_ev_t: float = -1.0
	for ev: Dictionary in pb.get_events():
		var et: String = str(ev["type"])
		if et == "gk_rebound" or et == "gk_clean_catch" or et == "gk_pierced":
			gk_ev_t = float(ev["time"])
			break
	assert_true(gk_ev_t > 0.0, "GK save/rebound event triggered")
	pv.apply_interpolated_frame(pb.sample_at_time(gk_ev_t))
	assert_eq(m6.get_anim_state_name(), "gk_dive", "Goalkeeper enters gk_dive state")

	# Verify distinct procedural poses for all 9 states directly
	var am: AthleteAnimMachineScript = AthleteAnimMachineScript.new()
	am.player_id = 99
	am.is_goalkeeper = true
	var p_idle: AthleteAnimMachineScript.PoseResult = am.compute_pose(0.0, 0.0, false)
	var p_slide: AthleteAnimMachineScript.PoseResult = AthleteAnimMachineScript.PoseResult.new()
	am.on_subtick_event({"type": "slide_tackle_deflection", "time": 0.5, "actor_id": 99, "target_id": -1, "pos": Vector2(10, 6)})
	p_slide = am.compute_pose(0.50, 4.0, false)
	assert_true(p_slide.body_offset.y < -0.20, "Slide tackle drops miniature close to turf")
	assert_true(absf(p_slide.body_rot.z) > 0.5, "Slide tackle reclines torso backward")
	am.reset()
	am.on_subtick_event({"type": "gk_rebound", "time": 0.5, "actor_id": 99, "target_id": -1, "pos": Vector2(22, 8)}, false, Vector2(22, 6), Vector2.LEFT)
	var p_dive: AthleteAnimMachineScript.PoseResult = am.compute_pose(0.67, 0.0, false)
	assert_true(absf(p_dive.body_rot.x) > 0.8, "GK dive tilts horizontally toward ball")
	assert_true(p_dive.body_offset.y > p_idle.body_offset.y, "GK dive lifts off turf")

	# Reactive gk_dive event (even when shot beats GK and scores without gk_rebound/clean_catch)
	am.reset()
	am.on_subtick_event({"type": "gk_dive", "time": 0.35, "actor_id": 99, "target_id": 5, "pos": Vector2(22.0, 8.3)}, false, Vector2(21.5, 6.0), Vector2.LEFT)
	var p_reactive_dive: AthleteAnimMachineScript.PoseResult = am.compute_pose(0.55, 0.0, false)
	assert_eq(p_reactive_dive.state_name, "gk_dive", "Reactive gk_dive event triggers GK_DIVE animation state")

	pb.free()
	pv.free()


# ------------------------------------------------------------------------------
# 4. Cinematic Replays (Goal, Hard Save, Saving Slide, Slow-Mo, Skip & Reconnect)
# ------------------------------------------------------------------------------
func test_cinematic_replays_goal_hard_save_saving_slide_and_reconnect_history() -> void:
	var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT)

	# Packet 1: Goal
	var s_goal: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_goal)
	s_goal.turn_seed = 101
	s_goal.get_player(5).position = Vector2(19.0, 6.0)
	s_goal.get_player(5).fin = 20
	s_goal.get_player(5).pot = 16
	s_goal.get_player(5).has_ball = true
	s_goal.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(19.0, 6.0))
	s_goal.get_player(6).position = Vector2(22.0, 2.0) # GK away from goalmouth
	var o_goal: TurnOrdersScript = TurnOrdersScript.new()
	o_goal.team_id = SimConstantsScript.TeamSide.LEFT
	o_goal.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rec_goal: TurnRecorderScript = TurnRecorderScript.new()
	var res_goal: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(s_goal, o_goal, TurnOrdersScript.new(), true, rec_goal)
	assert_eq(res_goal.stoppage_reason, "goal", "Goal turn scored")
	var pkt_goal: PackedByteArray = PacketCodecScript.encode_turn_packet(rec_goal)

	# Packet 2: Hard Save (GK Rebound)
	var s_save: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_save)
	s_save.turn_seed = 202
	s_save.get_player(5).position = Vector2(18.0, 6.0)
	s_save.get_player(5).fin = 16
	s_save.get_player(5).pot = 12
	s_save.get_player(5).has_ball = true
	s_save.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	s_save.get_player(6).position = Vector2(22.0, 6.0)
	s_save.get_player(6).alc = 20
	s_save.get_player(6).fir = 10 # FIN 16 vs FIR 10 -> gk_rebound
	var o_save: TurnOrdersScript = TurnOrdersScript.new()
	o_save.team_id = SimConstantsScript.TeamSide.LEFT
	o_save.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rec_save: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(s_save, o_save, TurnOrdersScript.new(), true, rec_save)
	assert_true(rec_save.events.any(func(e: TurnRecorderScript.RecordedEvent) -> bool: return e.event_type == "gk_rebound"), "Hard save gk_rebound recorded")
	var pkt_save: PackedByteArray = PacketCodecScript.encode_turn_packet(rec_save)

	# Packet 3: Saving Slide Tackle (steal during windup or deflection)
	var s_slide: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_slide)
	s_slide.turn_seed = 303
	s_slide.get_player(5).position = Vector2(18.0, 6.0)
	s_slide.get_player(5).fin = 16
	s_slide.get_player(5).has_ball = true
	s_slide.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	s_slide.get_player(7).position = Vector2(17.0, 6.0) # 1 cell orthogonal -> steals 0.35s shot windup!
	s_slide.get_player(7).mov = 10
	var o_sl_l: TurnOrdersScript = TurnOrdersScript.new()
	o_sl_l.team_id = SimConstantsScript.TeamSide.LEFT
	o_sl_l.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var o_sl_r: TurnOrdersScript = TurnOrdersScript.new()
	o_sl_r.team_id = SimConstantsScript.TeamSide.RIGHT
	o_sl_r.set_phase1(7, _make_order([Vector2(18.0, 6.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))
	var rec_slide: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(s_slide, o_sl_l, o_sl_r, true, rec_slide)
	assert_true(rec_slide.events.any(func(e: TurnRecorderScript.RecordedEvent) -> bool: return e.event_type == "windup_stolen_slide"), "Saving slide windup steal recorded")
	var pkt_slide: PackedByteArray = PacketCodecScript.encode_turn_packet(rec_slide)

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.sync_from_match_state(s_goal)
	var rig: CameraRigScript = CameraRigScript.new()
	rig.set_mode(CameraRigScript.CameraMode.TOP_DOWN)
	var pb: PlaybackControllerScript = PlaybackControllerScript.new()
	pb.bind_pitch_view(pv)

	var cr: CinematicReplayControllerScript = CinematicReplayControllerScript.new()
	cr.bind_controllers(pb, rig, pv)

	cr.record_turn_packet_bytes(pkt_goal)
	cr.record_turn_packet_bytes(pkt_save)
	cr.record_turn_packet_bytes(pkt_slide)
	assert_eq(cr.get_history_count(), 3, "3 turn packets stored")

	var all_h: Array[Dictionary] = cr.get_highlight_history()
	assert_true(all_h.any(func(h: Dictionary) -> bool: return str(h["kind"]) == CinematicReplayControllerScript.HIGHLIGHT_GOAL), "Detected GOAL highlight")
	assert_true(all_h.any(func(h: Dictionary) -> bool: return str(h["kind"]) == CinematicReplayControllerScript.HIGHLIGHT_HARD_SAVE), "Detected HARD_SAVE highlight")
	assert_true(all_h.any(func(h: Dictionary) -> bool: return str(h["kind"]) == CinematicReplayControllerScript.HIGHLIGHT_SAVING_SLIDE), "Detected SAVING_SLIDE highlight")

	# Play GOAL highlight and verify slow-motion, dynamic camera movement, and clean restore
	var started_count: Array[int] = [0]
	var finished_count: Array[int] = [0]
	cr.replay_started.connect(func(_h: Dictionary) -> void: started_count[0] += 1)
	cr.replay_finished.connect(func(_h: Dictionary) -> void: finished_count[0] += 1)

	assert_true(cr.start_highlight_replay(0, 0), "Started Goal highlight replay")
	assert_true(cr.is_replaying(), "Replay active")
	assert_true(rig.is_cinematic_mode(), "CameraRig switched to CINEMATIC_REPLAY")
	assert_true(pb.get_speed() < 0.65, "Playback speed enters slow-motion (%.2f)" % pb.get_speed())

	# V key must NOT exit cinematic replay prematurely
	var key_v: InputEventKey = InputEventKey.new()
	key_v.keycode = KEY_V
	key_v.pressed = true
	assert_true(not rig.handle_key_event(key_v), "V key ignored during cinematic replay")

	var cam_start: Vector3 = rig.get_camera().position
	var min_speed_seen: float = pb.get_speed()
	var steps_guard: int = 0
	while cr.is_replaying() and steps_guard < 300:
		cr.step_replay(0.05)
		min_speed_seen = minf(min_speed_seen, pb.get_speed())
		steps_guard += 1

	var cam_end: Vector3 = (cr.get_last_camera_pose()["cam_pos"] as Vector3)
	assert_true(cam_start.distance_to(cam_end) > 0.25, "Dynamic camera swept smoothly during replay")
	assert_true(min_speed_seen <= 0.26, "Reached deep slow-motion around goal impact (%.2f)" % min_speed_seen)
	assert_true(not cr.is_replaying(), "Replay completed within clip window")
	assert_eq(started_count[0], 1, "replay_started emitted")
	assert_eq(finished_count[0], 1, "replay_finished emitted")
	assert_eq(rig.get_mode(), CameraRigScript.CameraMode.TOP_DOWN, "Restored pre-cinematic camera mode (TOP_DOWN)")
	assert_approx(pb.get_speed(), 1.0, "Restored normal 1.0x speed")

	# Play HARD_SAVE and verify skip_replay() aborts cleanly
	assert_true(cr.start_highlight_replay(1, 0), "Started Hard Save highlight replay")
	assert_true(cr.is_replaying(), "Hard Save replay active")
	cr.skip_replay()
	assert_true(not cr.is_replaying(), "skip_replay terminated replay")
	assert_eq(rig.get_mode(), CameraRigScript.CameraMode.TOP_DOWN, "skip_replay restored camera mode")
	assert_approx(pb.get_speed(), 1.0, "skip_replay restored 1.0x speed")

	# Direct ingestion of MatchRoom turn_history reconnect snapshot
	var room: MatchRoomScript = MatchRoomScript.new("replay_reconnect_room")
	room.join_player(SimConstantsScript.TeamSide.LEFT, "p_l", left)
	room.join_player(SimConstantsScript.TeamSide.RIGHT, "p_r", right)
	room.submit_turn_orders(SimConstantsScript.TeamSide.LEFT, TurnOrdersScript.new())
	room.submit_turn_orders(SimConstantsScript.TeamSide.RIGHT, TurnOrdersScript.new())
	room.pop_messages(SimConstantsScript.TeamSide.LEFT)
	room.send_snapshot_to_team(SimConstantsScript.TeamSide.LEFT)
	var snap_msgs: Array[Dictionary] = room.pop_messages(SimConstantsScript.TeamSide.LEFT)
	var snap: Dictionary = {}
	for m: Dictionary in snap_msgs:
		if str(m.get("type", "")) == ServerProtocolScript.MSG_RECONNECT_SNAPSHOT:
			snap = m.get("payload", {}) as Dictionary
			break
	var snap_history: Array = snap.get("turn_history", []) as Array
	assert_eq(snap_history.size(), 1, "MatchRoom snapshot contains 1 turn history entry")

	var loaded_n: int = cr.load_turn_history(snap_history)
	assert_eq(loaded_n, 1, "CinematicReplayController loaded turn_history directly from MatchRoom snapshot")
	assert_true(cr.start_turn_replay(0), "Manual replay works on reconnect turn_history")
	cr.skip_replay()

	cr.free()
	pb.free()
	rig.free()
	pv.free()


func test_saving_slide_tackle_does_not_auto_trigger_cinematic_replay() -> void:
	var left: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_team(SimConstantsScript.TeamSide.RIGHT)

	# Packet 1: Goal (auto-replay eligible)
	var s_goal: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_goal)
	s_goal.turn_seed = 101
	s_goal.get_player(5).position = Vector2(19.0, 6.0)
	s_goal.get_player(5).fin = 20
	s_goal.get_player(5).pot = 16
	s_goal.get_player(5).has_ball = true
	s_goal.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(19.0, 6.0))
	s_goal.get_player(6).position = Vector2(22.0, 2.0) # GK away from goalmouth
	var o_goal: TurnOrdersScript = TurnOrdersScript.new()
	o_goal.team_id = SimConstantsScript.TeamSide.LEFT
	o_goal.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rec_goal: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(s_goal, o_goal, TurnOrdersScript.new(), true, rec_goal)
	assert_eq(rec_goal.stoppage_reason, "goal", "Goal turn scored for auto-replay test")
	var pkt_goal: PackedByteArray = PacketCodecScript.encode_turn_packet(rec_goal)

	# Packet 2: Hard Save (GK Rebound) - also auto-replay eligible
	var s_save: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_save)
	s_save.turn_seed = 202
	s_save.get_player(5).position = Vector2(18.0, 6.0)
	s_save.get_player(5).fin = 16
	s_save.get_player(5).pot = 12
	s_save.get_player(5).has_ball = true
	s_save.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	s_save.get_player(6).position = Vector2(22.0, 6.0)
	s_save.get_player(6).alc = 20
	s_save.get_player(6).fir = 10 # FIN 16 vs FIR 10 -> gk_rebound
	var o_save: TurnOrdersScript = TurnOrdersScript.new()
	o_save.team_id = SimConstantsScript.TeamSide.LEFT
	o_save.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var rec_save: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(s_save, o_save, TurnOrdersScript.new(), true, rec_save)
	assert_true(rec_save.events.any(func(e: TurnRecorderScript.RecordedEvent) -> bool: return e.event_type == "gk_rebound"), "Hard save gk_rebound recorded for auto-replay test")
	var pkt_save: PackedByteArray = PacketCodecScript.encode_turn_packet(rec_save)

	# Packet 3: Saving slide tackle only (steal during windup) - manual replay only
	var s_slide: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	_clear_ball_owners(s_slide)
	s_slide.turn_seed = 303
	s_slide.get_player(5).position = Vector2(18.0, 6.0)
	s_slide.get_player(5).fin = 16
	s_slide.get_player(5).has_ball = true
	s_slide.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	s_slide.get_player(7).position = Vector2(17.0, 6.0) # 1 cell orthogonal -> steals 0.35s shot windup!
	s_slide.get_player(7).mov = 10
	var o_sl_l: TurnOrdersScript = TurnOrdersScript.new()
	o_sl_l.team_id = SimConstantsScript.TeamSide.LEFT
	o_sl_l.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))
	var o_sl_r: TurnOrdersScript = TurnOrdersScript.new()
	o_sl_r.team_id = SimConstantsScript.TeamSide.RIGHT
	o_sl_r.set_phase1(7, _make_order([Vector2(18.0, 6.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))
	var rec_slide: TurnRecorderScript = TurnRecorderScript.new()
	CoreSimScript.simulate_turn(s_slide, o_sl_l, o_sl_r, true, rec_slide)
	assert_true(rec_slide.events.any(func(e: TurnRecorderScript.RecordedEvent) -> bool: return e.event_type == "windup_stolen_slide"), "Saving slide windup steal recorded")
	var pkt_slide: PackedByteArray = PacketCodecScript.encode_turn_packet(rec_slide)

	# --- Unit level: auto-replay filter helper ---
	var cr: CinematicReplayControllerScript = CinematicReplayControllerScript.new()
	var e_goal: Dictionary = cr.record_turn_packet_bytes(pkt_goal)
	var e_save: Dictionary = cr.record_turn_packet_bytes(pkt_save)
	var e_slide: Dictionary = cr.record_turn_packet_bytes(pkt_slide)
	assert_eq(cr.get_history_count(), 3, "3 turn packets stored")

	var hl_slide: Array = e_slide.get("highlights", []) as Array
	assert_true(not hl_slide.is_empty(), "Saving slide highlight still detected (detection unchanged)")
	assert_true(hl_slide.any(func(h: Variant) -> bool: return (h as Dictionary).get("kind", "") == CinematicReplayControllerScript.HIGHLIGHT_SAVING_SLIDE), "Detected SAVING_SLIDE highlight kind")

	assert_true(CinematicReplayControllerScript.highlights_include_auto_replay(e_goal.get("highlights", []) as Array), "Goal highlight auto-triggers replay")
	assert_true(CinematicReplayControllerScript.highlights_include_auto_replay(e_save.get("highlights", []) as Array), "Hard save highlight auto-triggers replay")
	assert_true(not CinematicReplayControllerScript.highlights_include_auto_replay(hl_slide), "Saving slide alone does NOT auto-trigger replay")
	assert_true(not CinematicReplayControllerScript.highlights_include_auto_replay([]), "Plain turn (no highlights) does not auto-trigger replay")
	var mixed: Array = []
	mixed.append_array(e_goal.get("highlights", []) as Array)
	mixed.append_array(hl_slide)
	assert_true(CinematicReplayControllerScript.highlights_include_auto_replay(mixed), "Goal + slide combo still auto-triggers (goal wins)")
	cr.free()

	# --- Scene level: sandbox packet ingestion queues auto replay only for goal/hard save ---
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	assert_true(packed != null, "greybox_match.tscn loaded")
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()
	inst.cinematic_replay.auto_replay_enabled = true

	inst._on_sandbox_turn_packet_ready(Marshalls.raw_to_base64(pkt_slide), 1)
	assert_eq(inst._pending_auto_replay_index, -1, "Saving slide turn does NOT queue automatic replay")

	inst._on_sandbox_turn_packet_ready(Marshalls.raw_to_base64(pkt_goal), 2)
	assert_true(inst._pending_auto_replay_index >= 0, "Goal turn queues automatic replay")

	# Manual replay path stays intact for saving slide highlights (KEY_C / HUD button)
	inst._pending_auto_replay_index = -1
	assert_true(inst.cinematic_replay.start_highlight_replay(0, 0), "Manual highlight replay still works for saving slide turn")
	inst.cinematic_replay.skip_replay()
	assert_true(not inst.cinematic_replay.is_replaying(), "Manual slide replay terminated cleanly")

	inst.free()


# ------------------------------------------------------------------------------
# 5. Compatibility Scene Integration & Headless Frame Performance Budget
# ------------------------------------------------------------------------------
func test_compatibility_headless_frame_performance_and_scene_integration() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	assert_true(packed != null, "greybox_match.tscn loaded")
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	assert_true(inst.cinematic_replay != null, "CinematicReplayController wired into main scene")
	assert_true(inst.pitch_view.get_diorama_stadium() != null, "DioramaStadium wired into PitchView")

	# Produce a real turn packet via SandboxMode & time 180 frames of animated playback + camera tracking
	inst.sandbox_mode.setup_set_piece(SimConstantsScript.SetPieceType.KICKOFF, SimConstantsScript.TeamSide.LEFT)
	var st_live: MatchStateScript = inst.sandbox_mode.get_match_state()
	var kicker_id: int = st_live.ball.owner_id
	var pass_rx_id: int = 4 if kicker_id != 4 else 5
	var pass_rx_pos: Vector2 = st_live.get_player(pass_rx_id).position
	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = SimConstantsScript.TeamSide.LEFT
	orders.turn_number = st_live.turn_number
	if kicker_id >= 0:
		orders.set_phase1(kicker_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, pass_rx_pos, pass_rx_id))
	if kicker_id != 1:
		orders.set_phase1(1, _make_order([Vector2(5.0, 3.0)]))
	if kicker_id != 2:
		orders.set_phase1(2, _make_order([Vector2(5.0, 9.0)]))
	var sub_res: Dictionary = inst.sandbox_mode.submit_active_team_orders(orders)
	assert_true(bool(sub_res.get("resolved", false)), "Sandbox turn resolved: %s" % str(sub_res))
	assert_eq(inst.cinematic_replay.get_history_count(), 1, "Turn packet recorded into cinematic_replay history")

	assert_true(inst.cinematic_replay.start_turn_replay(0, 0.25), "Started replay on live scene")
	var t_start_us: int = Time.get_ticks_usec()
	for _i: int in range(180):
		if not inst.cinematic_replay.is_replaying():
			inst.cinematic_replay.start_turn_replay(0, 0.25)
		inst.cinematic_replay.step_replay(1.0 / 60.0)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t_start_us) / 1000.0
	var avg_frame_ms: float = elapsed_ms / 180.0
	assert_true(avg_frame_ms < 8.0, "Average 12-athlete diorama + replay frame time well within budget (%.3f ms/frame)" % avg_frame_ms)

	inst.cinematic_replay.skip_replay()
	inst.free()
