extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")

const TacticalOverlaysScript: GDScript = preload("res://client/tactical_overlays.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")
const GhostPreviewScript: GDScript = preload("res://client/ghost_preview.gd")
const SandboxModeScript: GDScript = preload("res://client/sandbox_mode.gd")
const GreyboxMatchScript: GDScript = preload("res://client/greybox_match.gd")


func _make_valid_team(team_side: int) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Overlay Team %d" % team_side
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


# ------------------------------------------------------------------------------
# 1. TacticalOverlays Z-Order, 2-Phase Arrow Opacities & Zones
# ------------------------------------------------------------------------------
func test_tactical_overlays_z_order_arrows_and_zone_opacities() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	MatchRulesScript.setup_throw_in(state, SimConstantsScript.TeamSide.LEFT, Vector2(11.0, 0.0))

	# Place player 1 with ball at (11, 0), target teammate 2 at (15, 3), inactive ally 3 at (4, 8),
	# and opponent 8 at (13, 1.5) right in the pass path
	state.get_player(1).position = Vector2(11.0, 0.0)
	state.get_player(1).has_ball = true
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(11.0, 0.0))
	state.get_player(2).position = Vector2(15.0, 3.0)
	state.get_player(3).position = Vector2(4.0, 8.0)
	state.get_player(8).position = Vector2(13.0, 1.5)
	state.get_player(9).position = Vector2(19.0, 10.0)

	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = SimConstantsScript.TeamSide.LEFT
	orders.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(15.0, 3.0), 2))
	orders.set_phase2(2, _make_order([Vector2(17.0, 3.0)]))
	orders.set_phase1(3, _make_order([Vector2(6.0, 8.0)]))

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	var data: Dictionary = ov.rebuild(state, orders, 1, SimConstantsScript.TeamSide.LEFT)

	# Verify Z-Order strictly ascending (Layer 1 < 2 < 3 < 4)
	var zo: Dictionary = data["z_order"] as Dictionary
	assert_true(float(zo["layer_1_y"]) < float(zo["layer_2_y"]), "Z-Order Y1 < Y2")
	assert_true(float(zo["layer_2_y"]) < float(zo["layer_3_y"]), "Z-Order Y2 < Y3")
	assert_true(float(zo["layer_3_y"]) < float(zo["layer_4_y"]), "Z-Order Y3 < Y4")
	assert_true(int(zo["layer_1_priority"]) < int(zo["layer_4_priority"]), "Render priority ascends Layer 1 -> Layer 4")

	# Layer 1: Opposing GK zone visible
	var gk_z: Dictionary = data["gk_zone"] as Dictionary
	assert_true(bool(gk_z["visible"]) and float(gk_z["width"]) > 0.5, "GK zone rendered in Layer 1")

	# Layer 2: Set-piece <= 2.5 exclusion zone visible on Throw-in
	var excl: Dictionary = data["exclusion_zone"] as Dictionary
	assert_true(bool(excl["visible"]), "Exclusion zone visible during Throw-in")
	assert_approx(float(excl["radius"]), 2.5, "Exclusion zone radius is 2.5 casas")

	# Layer 3: Subtle ~15% default vs highlighted when selected or crossed by pass
	var zones: Dictionary = data["zones"] as Dictionary
	assert_approx(float(zones["subtle_alpha"]), 0.15, "Default zone opacity is ~15%")
	assert_true((zones["highlighted_ids"] as Array).has(1), "Selected athlete zone highlighted")
	assert_true((zones["highlighted_ids"] as Array).has(8), "Defender crossed by planned pass highlighted")
	assert_true((zones["subtle_ids"] as Array).has(9), "Uninvolved defender stays subtle ~15%")

	# Layer 4: 2-phase arrow opacities (100% for selected + pass target, 35% for inactive)
	var opacities: Dictionary = (data["arrows"] as Dictionary)["opacities"] as Dictionary
	assert_approx(float(opacities[1]), 1.0, "Selected athlete arrow at 100% opacity")
	assert_approx(float(opacities[2]), 1.0, "Pass target athlete arrow at 100% opacity")
	assert_approx(float(opacities[3]), 0.35, "Inactive athlete arrow dimmed to 35% opacity")

	# Clear set piece -> Layer 2 exclusion zone hides
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	var data2: Dictionary = ov.rebuild(state, orders, 1, SimConstantsScript.TeamSide.LEFT)
	assert_true(not bool((data2["exclusion_zone"] as Dictionary)["visible"]), "Exclusion zone hidden in open play")

	ov.free()


# ------------------------------------------------------------------------------
# 2. FIN% + GK Outcomes, Dispersion, 1v1 Duel, Slide Vector & Space Peek
# ------------------------------------------------------------------------------
func test_tactical_overlays_fin_outcomes_dispersion_duel_slide_and_space_peek() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()

	# A. FIN% + GK outcomes: Encaixe / Rebote / Fura-Luva
	var shooter: PlayerStateScript = state.get_player(5)
	var opp_gk: PlayerStateScript = state.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)
	shooter.position = Vector2(18.0, 6.0) # d = 4.5 to (22.5, 6.0) -> no distance decay
	shooter.has_ball = true
	opp_gk.position = Vector2(22.0, 6.0)

	var ord_shot: TurnOrdersScript = TurnOrdersScript.new()
	ord_shot.team_id = SimConstantsScript.TeamSide.LEFT
	ord_shot.set_phase1(5, _make_order([], SimConstantsScript.ActionType.SHOOT, Vector2(22.5, 6.0)))

	# Encaixe: FIN 10 vs FIR 10 (FIR >= FIN_eff - 2)
	shooter.fin = 10
	opp_gk.fir = 10
	var d_catch: Dictionary = ov.rebuild(state, ord_shot, 5, SimConstantsScript.TeamSide.LEFT)
	var sp_catch: Dictionary = d_catch["shot_projection"] as Dictionary
	assert_true(bool(sp_catch["active"]), "Shot projection active")
	assert_eq(str(sp_catch["gk_outcome_label"]), "Encaixe", "FIN 10 vs FIR 10 -> Encaixe")
	assert_true(sp_catch.has("goal_chance") and sp_catch.has("goal_chance_pct"), "Shot projection exposes goal_chance and goal_chance_pct")
	var goal_badge: Label3D = ov.find_child("ShotGoalChanceLabel", true, false) as Label3D
	assert_true(goal_badge != null, "Shot projection creates ShotGoalChanceLabel Label3D")
	assert_true(goal_badge != null and goal_badge.text.find("GOL") != -1 and goal_badge.text.find("%") != -1, "ShotGoalChanceLabel displays GOL and %")
	assert_true(ov.get_hud_summary_text().find("GOL:") != -1, "HUD summary includes GOL:")
	assert_true(ov.get_hud_summary_text().find("Encaixe") != -1, "HUD summary includes Encaixe")

	# InputController drag & pass-aim shoot previews expose goal_chance_pct and GOL
	var ic: InputControllerScript = InputControllerScript.new()
	ic.match_state = state
	ic.controlled_team_id = SimConstantsScript.TeamSide.LEFT
	ic.selected_player_id = 5
	ic._drag_player_id = 5
	ic._drag_mode = InputControllerScript.DragMode.DRAG_BALL_P1
	ic._drag_origin_sim = shooter.position
	var shoot_drag_prev: Dictionary = ic._compute_drag_preview(Vector2(22.5, 8.2), null)
	assert_eq(str(shoot_drag_prev.get("kind", "")), "shoot", "Drag preview detects shot at opposing goal")
	assert_true(shoot_drag_prev.has("goal_chance_pct"), "Drag shoot preview exposes goal_chance_pct")
	assert_true(str(shoot_drag_prev.get("label", "")).find("GOL") != -1, "Drag shoot preview label includes GOL")
	ic.set_pass_aim_armed(true, 1)
	ic._drag_mode = InputControllerScript.DragMode.NONE
	ic._emit_pass_aim_preview(shooter, Vector2(22.5, 8.2), null)
	assert_eq(str(ic._drag_last_preview.get("kind", "")), "shoot", "Pass-aim preview detects shot at opposing goal")
	assert_true(ic._drag_last_preview.has("goal_chance_pct"), "Pass-aim shoot preview exposes goal_chance_pct")
	assert_true(str(ic._drag_last_preview.get("label", "")).find("GOL") != -1, "Pass-aim shoot preview label includes GOL")
	ic.free()

	# Rebote: FIN 15 vs FIR 10 (FIR + 2 < FIN_eff < FIR + 10)
	shooter.fin = 15
	opp_gk.fir = 10
	var d_reb: Dictionary = ov.rebuild(state, ord_shot, 5, SimConstantsScript.TeamSide.LEFT)
	assert_eq(str((d_reb["shot_projection"] as Dictionary)["gk_outcome_label"]), "Rebote", "FIN 15 vs FIR 10 -> Rebote")

	# Fura-Luva: FIN 20 vs FIR 10 (FIN_eff >= FIR + 10) + defender in Block Shadow (within 2.5 casas)
	shooter.fin = 20
	opp_gk.fir = 10
	state.get_player(7).position = Vector2(20.0, 6.0) # 2.0 casas in front of shooter at (18,6)
	var d_pierce: Dictionary = ov.rebuild(state, ord_shot, 5, SimConstantsScript.TeamSide.LEFT)
	assert_eq(str((d_pierce["shot_projection"] as Dictionary)["gk_outcome_label"]), "Fura-Luva", "FIN 20 vs FIR 10 -> Fura-Luva")
	assert_true(((d_pierce["zones"] as Dictionary)["block_shadow_ids"] as Array).has(7), "Block Shadow defender within 2.5 casas highlighted")

	# B. Dispersion Circle + % + 1v1 DEF vs DRI + Slide Deflection Vector (3.5 casas)
	shooter.position = Vector2(6.0, 6.0)
	shooter.pas = 10 # comfortable ground range = 7.0; high pass always has dispersion
	shooter.dri = 12
	state.get_player(8).position = Vector2(8.0, 6.0)
	state.get_player(8).def = 10 # DRI 12 > DEF 10 -> dribbler wins

	var ord_mix: TurnOrdersScript = TurnOrdersScript.new()
	ord_mix.team_id = SimConstantsScript.TeamSide.LEFT
	ord_mix.set_phase1(5, _make_order([Vector2(9.0, 6.0)], SimConstantsScript.ActionType.PASS_HIGH, Vector2(18.0, 6.0), 4))
	var d_mix: Dictionary = ov.rebuild(state, ord_mix, 5, SimConstantsScript.TeamSide.LEFT)
	assert_true(bool((d_mix["dispersion"] as Dictionary)["active"]), "High pass displays dispersion circle")
	assert_eq(int((d_mix["dispersion"] as Dictionary)["dispersion_radius"]), 1, "9-cell high pass -> dispersion radius 1")
	assert_true(bool((d_mix["duel_indicator"] as Dictionary)["active"]), "1v1 DEF vs DRI indicator active")
	assert_true(bool((d_mix["duel_indicator"] as Dictionary)["dribbler_wins"]), "DRI 12 beats DEF 10")

	var ord_slide: TurnOrdersScript = TurnOrdersScript.new()
	ord_slide.team_id = SimConstantsScript.TeamSide.LEFT
	ord_slide.set_phase1(5, _make_order([Vector2(8.0, 6.0)], SimConstantsScript.ActionType.SLIDE_TACKLE))
	var d_slide: Dictionary = ov.rebuild(state, ord_slide, 5, SimConstantsScript.TeamSide.LEFT)
	var sd: Dictionary = d_slide["slide_deflection"] as Dictionary
	assert_true(bool(sd["active"]), "Slide tackle deflection vector active")
	assert_approx(float(sd["length"]), 3.5, "Slide deflection vector is 3.5 casas")

	# Slide tackle live aim preview must render selectable-distance tile grid (matching move/pass)
	ov.set_drag_preview({
		"active": true,
		"kind": "slide",
		"phase": 1,
		"from_pos": Vector2(10.0, 6.0),
		"to_pos": Vector2(12.0, 7.0),
		"max_dist": 3.0,
		"in_range": true,
		"deflection_end": Vector2(14.0, 8.0),
	})
	var slide_tiles_node: Node = ov.find_child("DragSlideTiles_Fill", true, false)
	assert_true(slide_tiles_node != null, "Slide drag preview renders DragSlideTiles_Fill")
	assert_true(ov.get_last_drag_preview_tiles_count() > 0, "Slide drag preview tile count > 0")
	ov.set_drag_preview({"active": false})

	# C. Offside local flag + Space Peek (line + 12 cooldowns)
	# Put LEFT player 4 ahead of all RIGHT defenders (except GK at 22, so penultimate is at 16)
	for rp: PlayerStateScript in state.get_team_players(SimConstantsScript.TeamSide.RIGHT):
		if not rp.is_goalkeeper():
			rp.position = Vector2(15.0, 2.0)
	state.get_player(4).position = Vector2(19.0, 4.0)
	state.get_player(4).has_ball = false

	# Selected player 5 -> player 4 offside flag is hidden until player 4 or Space is active
	var d_off_hidden: Dictionary = ov.rebuild(state, ord_slide, 5, SimConstantsScript.TeamSide.LEFT)
	assert_true(not bool((d_off_hidden["offside"] as Dictionary)["line_drawn"]), "Offside line hidden without Space")
	assert_true(not ((d_off_hidden["offside"] as Dictionary)["flagged_visible_ids"] as Array).has(4), "Unselected offside flag hidden")

	# Selecting player 4 shows local offside flag
	var d_off_sel: Dictionary = ov.rebuild(state, ord_slide, 4, SimConstantsScript.TeamSide.LEFT)
	assert_true(((d_off_sel["offside"] as Dictionary)["flagged_visible_ids"] as Array).has(4), "Selecting offside attacker reveals local flag")

	# Holding Space reveals full offside line and expands cooldown details for all 12 athletes
	var sp_down: InputEventKey = InputEventKey.new()
	sp_down.keycode = KEY_SPACE
	sp_down.pressed = true
	ov.handle_key_event(sp_down)
	assert_true(ov.is_space_peek_active(), "Space hold activates peek")
	var d_space: Dictionary = ov.rebuild(state, ord_slide, 5, SimConstantsScript.TeamSide.LEFT)
	assert_true(bool((d_space["offside"] as Dictionary)["line_drawn"]), "Space reveals offside line")
	assert_eq((d_space["cooldown_details"] as Array).size(), 12, "Space provides cooldown details for all 12 athletes")

	var sp_up: InputEventKey = InputEventKey.new()
	sp_up.keycode = KEY_SPACE
	sp_up.pressed = false
	ov.handle_key_event(sp_up)
	assert_true(not ov.is_space_peek_active(), "Releasing Space closes peek")

	ov.free()


# ------------------------------------------------------------------------------
# 3. GhostPreview ('G' Toggle, Explicit Label, 100% Nominal, Diagonal Alerts)
# ------------------------------------------------------------------------------
func test_ghost_preview_toggle_g_nominal_100pct_and_diagonal_alerts() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE

	# Worst attributes PAS=0, FIN=0: real game has high dispersion > 10 cells,
	# but Ghost Preview MUST project 100% nominal on-target without mutating live_state!
	var passer: PlayerStateScript = state.get_player(1)
	var rx: PlayerStateScript = state.get_player(2)
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	passer.position = Vector2(4.0, 6.0)
	passer.pas = 0
	passer.pot = 16
	passer.has_ball = true
	state.ball.set_owned_by(1, SimConstantsScript.TeamSide.LEFT, Vector2(4.0, 6.0))
	rx.position = Vector2(18.0, 6.0) # 14 cells away!
	rx.fin = 0

	# Place opponent 7 diagonally adjacent to passer at (5, 7) -> dist sqrt(2) = 1.414
	# Slide reach to <=0.20 takes 0.304s: threatens SHOT (0.35s) and HIGH PASS (0.50s), NOT SHORT PASS (0.28s)
	state.get_player(7).position = Vector2(5.0, 7.0)
	state.get_player(7).mov = 10 # slide distance 3.0 >= 1.214

	var gp: GhostPreviewScript = GhostPreviewScript.new()
	assert_true(not gp.is_enabled(), "Ghost Preview starts disabled")
	var key_g: InputEventKey = InputEventKey.new()
	key_g.keycode = KEY_G
	key_g.pressed = true
	gp.handle_key_event(key_g)
	assert_true(gp.is_enabled(), "Key G toggles Ghost Preview ON")
	assert_eq(gp.get_label_text(), "Ghost Preview (sem adversário)", "Explicit label matches GDD")

	# Case 1: High Pass (wind-up 0.50s) -> 100% nominal to (18,6) + Phase 2 run to (20,6) + diagonal alert!
	var orders_hp: TurnOrdersScript = TurnOrdersScript.new()
	orders_hp.team_id = SimConstantsScript.TeamSide.LEFT
	orders_hp.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_HIGH, Vector2(18.0, 6.0), 2))
	orders_hp.set_phase2(2, _make_order([Vector2(20.0, 6.0)]))

	var res_hp: Dictionary = gp.compute_preview(state, orders_hp, SimConstantsScript.TeamSide.LEFT)
	assert_true(bool(res_hp["valid"]), "Ghost simulation valid")
	assert_true(not bool(res_hp["nominal_deviated"]), "Ghost pass uses 100% nominal trajectory (no dispersion)")
	assert_true(float(res_hp["phase2_trigger_time"]) > 0.0, "Ghost computes Phase 2 trigger time")
	var final_pos: Dictionary = res_hp["final_positions"] as Dictionary
	assert_approx((final_pos[2] as Vector2).x, 20.0, "Ghost receiver reached Phase 2 destination x=20")

	# Live state must remain completely untouched
	assert_approx(passer.position.x, 4.0, "Live passer untouched")
	assert_approx(rx.position.x, 18.0, "Live receiver untouched")
	assert_true(passer.has_ball, "Live ball possession untouched")

	var alerts_hp: Array = res_hp["diagonal_alerts"] as Array
	assert_eq(alerts_hp.size(), 1, "Detected diagonal opponent adjacent to passer")
	assert_true(bool((alerts_hp[0] as Dictionary)["slide_threatens_windup"]), "Diagonal slide (0.304s) threatens 0.50s high pass wind-up")

	# Case 2: Low Pass (wind-up 0.28s) -> diagonal slide (0.304s) does NOT threaten 0.28s wind-up
	var orders_lp: TurnOrdersScript = TurnOrdersScript.new()
	orders_lp.team_id = SimConstantsScript.TeamSide.LEFT
	orders_lp.set_phase1(1, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(18.0, 6.0), 2))
	var res_lp: Dictionary = gp.compute_preview(state, orders_lp, SimConstantsScript.TeamSide.LEFT)
	var alerts_lp: Array = res_lp["diagonal_alerts"] as Array
	assert_eq(alerts_lp.size(), 1, "Diagonal opponent detected on low pass")
	assert_true(not bool((alerts_lp[0] as Dictionary)["slide_threatens_windup"]), "Diagonal slide (0.304s) does NOT threaten 0.28s short pass wind-up")

	gp.free()


# ------------------------------------------------------------------------------
# 4. SandboxMode (No Clock, Drag/Place, Both Teams vs Static, Instant Reset)
# ------------------------------------------------------------------------------
func test_sandbox_mode_no_clock_drag_both_teams_and_instant_reset() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)

	var sb: SandboxModeScript = SandboxModeScript.new()
	var start_res: Dictionary = sb.start_sandbox(left, right, false) # static dummy opponent
	assert_true(bool(start_res["ok"]), "SandboxMode started")

	# No clock expiration even after 180s
	sb.poll(180.0)
	assert_eq(sb.get_match_state().turn_number, 1, "No turn clock / timeout in Sandbox")

	# Free drag of athlete and loose ball
	var p1_pos: Vector2 = sb.get_match_state().get_player(1).position
	var drag_p: Dictionary = sb.begin_drag(p1_pos + Vector2(0.1, -0.1))
	assert_true(bool(drag_p["picked"]) and str(drag_p["kind"]) == "player", "Picked athlete for drag")
	sb.update_drag(Vector2(14.0, 5.0))
	sb.end_drag(Vector2(14.0, 5.0))
	assert_eq(sb.get_match_state().get_player(1).position, Vector2(14.0, 5.0), "Athlete repositioned freely to (14, 5)")

	sb.move_ball(Vector2(14.0, 5.0), 1)
	assert_true(sb.get_match_state().get_player(1).has_ball, "Ball assigned to player 1")

	# Setup corner drill + auto-saved checkpoint -> execute turn -> instant reset
	sb.setup_corner_drill(SimConstantsScript.TeamSide.LEFT, SimConstantsScript.CORNER_TOP_RIGHT, true)
	assert_eq(sb.get_match_state().current_set_piece, SimConstantsScript.SetPieceType.CORNER, "Corner drill configured")
	var corner_taker_id: int = sb.get_match_state().ball.owner_id
	assert_true(corner_taker_id >= 0, "Corner taker owns ball")

	var packets: Array[String] = []
	sb.turn_packet_ready.connect(func(b64: String, _t: int) -> void:
		packets.append(b64)
	)

	var c_ord: TurnOrdersScript = TurnOrdersScript.new()
	c_ord.team_id = SimConstantsScript.TeamSide.LEFT
	c_ord.turn_number = sb.get_match_state().turn_number
	c_ord.set_phase1(corner_taker_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(20.0, 4.0)))
	var sub_res: Dictionary = sb.submit_active_team_orders(c_ord)
	assert_true(bool(sub_res["resolved"]), "Static dummy opponent mode resolves immediately")
	assert_eq(packets.size(), 1, "20 Hz packet emitted")

	# Instant reset restores exact Corner Drill state
	sb.reset_play()
	assert_eq(sb.get_match_state().current_set_piece, SimConstantsScript.SetPieceType.CORNER, "Instant reset restored Corner set piece")
	assert_eq(sb.get_match_state().ball.owner_id, corner_taker_id, "Instant reset restored Corner taker possession")

	# Toggle to controlling BOTH teams manually
	sb.set_control_both_teams(true)
	assert_true(sb.control_both_teams, "Switched to controlling both teams")
	assert_eq(sb.active_team_id, SimConstantsScript.TeamSide.LEFT, "Starts with LEFT active")

	var left_o: TurnOrdersScript = TurnOrdersScript.new()
	left_o.team_id = SimConstantsScript.TeamSide.LEFT
	left_o.turn_number = sb.get_match_state().turn_number
	left_o.set_phase1(corner_taker_id, _make_order([], SimConstantsScript.ActionType.PASS_LOW, Vector2(20.0, 4.0)))
	var r1: Dictionary = sb.submit_active_team_orders(left_o)
	assert_true(bool(r1["ok"]) and not bool(r1["resolved"]), "Waits for RIGHT team when controlling both")
	assert_eq(sb.active_team_id, SimConstantsScript.TeamSide.RIGHT, "Automatically switches active team to RIGHT")

	var right_o: TurnOrdersScript = TurnOrdersScript.new()
	right_o.team_id = SimConstantsScript.TeamSide.RIGHT
	right_o.turn_number = sb.get_match_state().turn_number
	var r2: Dictionary = sb.submit_active_team_orders(right_o)
	assert_true(bool(r2["resolved"]), "Resolves once both teams submit")
	assert_eq(packets.size(), 2, "Second 20 Hz packet emitted")

	sb.free()


# ------------------------------------------------------------------------------
# 5. GreyboxMatch Full Integration
# ------------------------------------------------------------------------------
func test_greybox_match_integrates_overlays_ghost_and_sandbox() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	assert_true(packed != null, "greybox_match.tscn loaded")
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	assert_true(inst.tactical_overlays != null, "TacticalOverlays integrated")
	assert_true(inst.ghost_preview != null, "GhostPreview integrated")
	assert_true(inst.sandbox_mode != null, "SandboxMode integrated")
	assert_true(inst.ghost_label != null and not inst.ghost_label.visible, "Ghost label hidden while disabled")

	inst.ghost_preview.set_enabled(true)
	inst._refresh_views_and_labels()
	assert_true(inst.ghost_label.visible, "Ghost label visible when enabled")
	assert_eq(inst.ghost_label.text, "Ghost Preview (sem adversário)", "Explicit ghost label displayed")

	inst.free()


func test_zonal_circles_follow_moving_athletes_and_slide_range_tiles() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE

	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = SimConstantsScript.TeamSide.LEFT

	var ov: TacticalOverlaysScript = TacticalOverlaysScript.new()
	ov.rebuild(state, orders, 1, SimConstantsScript.TeamSide.LEFT, false)

	var z1: Node3D = ov.find_child("IntZoneRoot_1", true, false) as Node3D
	var gk_root: Node3D = ov.find_child("GKZoneRoot", true, false) as Node3D
	assert_true(z1 != null, "IntZoneRoot_1 created for athlete 1")
	assert_true(gk_root != null, "GKZoneRoot created for opposing GK")
	var opp_gk: PlayerStateScript = state.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)

	var live_map: Dictionary = {
		1: Vector2(8.5, 4.2),
		opp_gk.player_id: Vector2(21.2, 7.1),
	}
	ov.sync_live_positions(live_map)
	assert_approx(z1.position.x, 8.5, "IntZoneRoot_1 followed live X position")
	assert_approx(z1.position.z, 4.2, "IntZoneRoot_1 followed live Z position")
	assert_approx(gk_root.position.x, 21.2, "GKZoneRoot followed live GK X position")
	assert_approx(gk_root.position.z, 7.1, "GKZoneRoot followed live GK Z position")

	# Playback visual mode hides Layer 4 planning arrows while keeping Layer 3 zonal circles visible
	ov.set_playback_visual_mode(true)
	assert_true(not ov.get_layer_node(4).visible, "Layer 4 hidden during playback")
	assert_true(ov.get_layer_node(3).visible, "Layer 3 zonal circles stay visible during playback")
	ov.set_playback_visual_mode(false)
	assert_true(ov.get_layer_node(4).visible, "Layer 4 restored after playback")

	# Armed slide tackle displays orange range tiles using slide distance
	var d_slide: Dictionary = ov.rebuild(state, orders, 1, SimConstantsScript.TeamSide.LEFT, true)
	assert_true(int(d_slide["reachable_mov_tiles_count"]) > 0, "Armed slide tackle renders orange range tiles")
	var fill_mi: MeshInstance3D = ov.find_child("MovRangeTiles_Fill", true, false) as MeshInstance3D
	assert_true(fill_mi != null, "MovRangeTiles_Fill exists for armed slide tackle")
	var fill_mat: StandardMaterial3D = fill_mi.material_override as StandardMaterial3D
	assert_true(fill_mat != null and fill_mat.albedo_color.r > 0.9 and fill_mat.albedo_color.g > 0.45 and fill_mat.albedo_color.b < 0.25, "Slide tackle range tiles are orange")

	ov.free()
