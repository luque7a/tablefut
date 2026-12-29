extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const BallStateScript: GDScript = preload("res://core_sim/ball_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")


func _make_valid_team(team_side: int = SimConstantsScript.TeamSide.LEFT) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "Test Preset"
	team.club_name = "Tabletop FC"
	team.team_side = team_side

	var is_left: bool = (team_side == SimConstantsScript.TeamSide.LEFT)
	var kickoff_cells: Array[Vector2i] = []
	var corner_attack_cells: Array[Vector2i] = []
	var corner_defense_cells: Array[Vector2i] = []

	if is_left:
		team.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT
		kickoff_cells = [
			Vector2i(0, 6),
			Vector2i(3, 3),
			Vector2i(3, 9),
			Vector2i(6, 6),
			Vector2i(9, 4),
			Vector2i(9, 8),
		]
		corner_attack_cells = [
			Vector2i(22, 0),
			Vector2i(20, 4),
			Vector2i(20, 6),
			Vector2i(20, 8),
			Vector2i(17, 6),
			Vector2i(4, 6),
		]
		corner_defense_cells = [
			Vector2i(0, 6),
			Vector2i(2, 2),
			Vector2i(3, 0),
			Vector2i(3, 4),
			Vector2i(4, 6),
			Vector2i(6, 5),
		]
	else:
		team.corner_defense_corner = SimConstantsScript.CORNER_TOP_RIGHT
		kickoff_cells = [
			Vector2i(22, 6),
			Vector2i(19, 3),
			Vector2i(19, 9),
			Vector2i(16, 6),
			Vector2i(13, 4),
			Vector2i(13, 8),
		]
		corner_attack_cells = [
			Vector2i(0, 0),
			Vector2i(2, 4),
			Vector2i(2, 6),
			Vector2i(2, 8),
			Vector2i(5, 6),
			Vector2i(18, 6),
		]
		corner_defense_cells = [
			Vector2i(22, 6),
			Vector2i(20, 2),
			Vector2i(19, 0),
			Vector2i(19, 4),
			Vector2i(18, 6),
			Vector2i(16, 5),
		]

	for i: int in range(SimConstantsScript.TEAM_SIZE):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = "Player_%d" % i
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		p.kickoff_position = kickoff_cells[i]
		p.corner_attack_position = corner_attack_cells[i]
		p.corner_defense_position = corner_defense_cells[i]
		team.players.append(p)

	return team


func test_sim_constants_match_gdd() -> void:
	assert_approx(SimConstantsScript.EPSILON, 1e-4, "EPSILON must be 1e-4")
	assert_approx(SimConstantsScript.FIXED_DT, 1.0 / 60.0, "FIXED_DT must be 1/60")
	assert_eq(SimConstantsScript.FIXED_FPS, 60, "FIXED_FPS")
	assert_eq(SimConstantsScript.SAMPLE_HZ, 20, "SAMPLE_HZ")
	assert_eq(SimConstantsScript.TICKS_PER_SAMPLE, 3, "TICKS_PER_SAMPLE")
	assert_approx(SimConstantsScript.POSITION_QUANT_SCALE, 1000.0, "POSITION_QUANT_SCALE")

	assert_eq(SimConstantsScript.GRID_COLS, 23, "23 columns")
	assert_eq(SimConstantsScript.GRID_ROWS, 13, "13 rows")
	assert_approx(SimConstantsScript.FIELD_MIN_X, -0.5, "FIELD_MIN_X")
	assert_approx(SimConstantsScript.FIELD_MAX_X, 22.5, "FIELD_MAX_X")
	assert_approx(SimConstantsScript.FIELD_MIN_Y, -0.5, "FIELD_MIN_Y")
	assert_approx(SimConstantsScript.FIELD_MAX_Y, 12.5, "FIELD_MAX_Y")
	assert_approx(SimConstantsScript.GOAL_MIN_Y, 3.5, "GOAL_MIN_Y")
	assert_approx(SimConstantsScript.GOAL_MAX_Y, 8.5, "GOAL_MAX_Y")
	assert_approx(SimConstantsScript.GOAL_WIDTH, 5.0, "GOAL_WIDTH")

	assert_eq(SimConstantsScript.PENALTY_AREA_LEFT, Rect2(-0.5, 1.5, 4.0, 9.0), "PENALTY_AREA_LEFT")
	assert_eq(SimConstantsScript.PENALTY_AREA_RIGHT, Rect2(18.5, 1.5, 4.0, 9.0), "PENALTY_AREA_RIGHT")
	assert_eq(SimConstantsScript.GOAL_AREA_LEFT, Rect2(-0.5, 3.5, 2.0, 5.0), "GOAL_AREA_LEFT")
	assert_eq(SimConstantsScript.GOAL_AREA_RIGHT, Rect2(20.5, 3.5, 2.0, 5.0), "GOAL_AREA_RIGHT")
	assert_eq(SimConstantsScript.PENALTY_SPOT_LEFT, Vector2(3.0, 6.0), "PENALTY_SPOT_LEFT")
	assert_eq(SimConstantsScript.PENALTY_SPOT_RIGHT, Vector2(19.0, 6.0), "PENALTY_SPOT_RIGHT")
	assert_eq(SimConstantsScript.KICKOFF_POS, Vector2(11.0, 6.0), "KICKOFF_POS")
	assert_eq(SimConstantsScript.KICKOFF_CELL, Vector2i(11, 6), "KICKOFF_CELL")

	assert_approx(SimConstantsScript.SPEED_RUN, 2.0, "SPEED_RUN")
	assert_approx(SimConstantsScript.SPEED_DRIBBLE, 1.7, "SPEED_DRIBBLE")
	assert_approx(SimConstantsScript.SPEED_SLIDE_TACKLE, 4.0, "SPEED_SLIDE_TACKLE")
	assert_approx(SimConstantsScript.SPEED_BALL_DEFLECTION, 6.0, "SPEED_BALL_DEFLECTION")

	assert_approx(SimConstantsScript.WINDUP_SHORT_PASS, 0.28, "WINDUP_SHORT_PASS")
	assert_approx(SimConstantsScript.WINDUP_SHOT, 0.35, "WINDUP_SHOT")
	assert_approx(SimConstantsScript.WINDUP_HIGH_PASS, 0.50, "WINDUP_HIGH_PASS")
	assert_approx(SimConstantsScript.RECEPTION_CONTROL_PAUSE, 0.20, "RECEPTION_CONTROL_PAUSE")
	assert_approx(SimConstantsScript.FIS_CONTEST_WINDOW, 0.20, "FIS_CONTEST_WINDOW")

	assert_eq(SimConstantsScript.SKILL_CATALOG.size(), 21, "Catalog must have all 21 skills")


func test_outfield_attribute_formulas() -> void:
	# MOV
	assert_approx(AttributeFormulasScript.mov_budget(0), 2.0, "MOV 0")
	assert_approx(AttributeFormulasScript.mov_budget(10), 4.0, "MOV 10")
	assert_approx(AttributeFormulasScript.mov_budget(20), 6.0, "MOV 20")
	assert_approx(AttributeFormulasScript.slide_tackle_distance(0), 1.0, "Slide tackle MOV 0")
	assert_approx(AttributeFormulasScript.slide_tackle_distance(20), 5.0, "Slide tackle MOV 20")

	# PAS
	assert_approx(AttributeFormulasScript.ground_pass_comfortable_range(0), 4.0, "PAS 0 comfortable")
	assert_approx(AttributeFormulasScript.ground_pass_comfortable_range(10), 7.0, "PAS 10 comfortable")
	assert_approx(AttributeFormulasScript.ground_pass_comfortable_range(20), 10.0, "PAS 20 comfortable capped")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(0, 4.0, false), 1.0, "PAS 0 ground at 4.0 is 100%")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(0, 6.0, false), 0.45, "PAS 0 ground at 6.0 uses medium")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(20, 10.0, false), 1.0, "PAS 20 ground at 10.0 is 100%")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(20, 12.0, false), 0.35, "PAS 20 ground at 12.0 uses extreme")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(0, 3.0, true), 0.75, "PAS 0 high short")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(20, 3.0, true), 0.95, "PAS 20 high short")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(20, 8.0, true), 0.80, "PAS 20 high medium")
	assert_approx(AttributeFormulasScript.pass_exact_accuracy(0, 12.0, true), 0.10, "PAS 0 high extreme")
	assert_eq(AttributeFormulasScript.pass_dispersion_radius(10, 7.0, false), 0, "Ground within range radius 0")
	assert_eq(AttributeFormulasScript.pass_dispersion_radius(10, 8.0, false), 1, "Ground medium radius 1")
	assert_eq(AttributeFormulasScript.pass_dispersion_radius(10, 11.0, true), 2, "High extreme radius 2")

	# POT
	assert_approx(AttributeFormulasScript.ball_speed(0), 6.0, "POT 0")
	assert_approx(AttributeFormulasScript.ball_speed(10), 9.0, "POT 10")
	assert_approx(AttributeFormulasScript.ball_speed(20), 12.0, "POT 20")
	assert_approx(AttributeFormulasScript.high_pass_ball_speed(20), 8.4, "High pass POT 20 = 70%")

	# FIN
	assert_approx(AttributeFormulasScript.shot_accuracy(0, 5.0), 0.85, "FIN 0 short")
	assert_approx(AttributeFormulasScript.shot_accuracy(20, 5.0), 1.00, "FIN 20 short")
	assert_approx(AttributeFormulasScript.shot_accuracy(0, 8.0), 0.60, "FIN 0 medium")
	assert_approx(AttributeFormulasScript.shot_accuracy(20, 10.0), 0.95, "FIN 20 medium")
	assert_approx(AttributeFormulasScript.shot_accuracy(0, 12.0), 0.25, "FIN 0 long")
	assert_approx(AttributeFormulasScript.shot_accuracy(20, 12.0), 0.65, "FIN 20 long")
	assert_eq(AttributeFormulasScript.effective_fin(15, 6.0), 15, "FIN_ef at 6.0")
	assert_eq(AttributeFormulasScript.effective_fin(15, 8.0), 14, "FIN_ef at 8.0")
	assert_eq(AttributeFormulasScript.effective_fin(15, 10.0), 13, "FIN_ef at 10.0")
	assert_eq(AttributeFormulasScript.effective_fin(1, 20.0), 0, "FIN_ef clamps at 0")

	# DRI, DEF, FIS
	assert_true(AttributeFormulasScript.dribbler_wins_duel(11, 10), "DRI > DEF wins")
	assert_true(not AttributeFormulasScript.dribbler_wins_duel(10, 10), "DEF >= DRI steals")
	assert_eq(AttributeFormulasScript.double_team_def(12, 9), 16, "Double team floor(0.5*9)=4 -> 16")
	assert_eq(AttributeFormulasScript.interception_radius(0), 0.8, "DEF 0")
	assert_eq(AttributeFormulasScript.interception_radius(4), 0.8, "DEF 4")
	assert_eq(AttributeFormulasScript.interception_radius(5), 1.0, "DEF 5")
	assert_eq(AttributeFormulasScript.interception_radius(10), 1.25, "DEF 10")
	assert_eq(AttributeFormulasScript.interception_radius(16), 1.4, "DEF 16")
	assert_eq(AttributeFormulasScript.interception_radius(19), 1.5, "DEF 19")
	assert_eq(AttributeFormulasScript.dribble_fatigue_per_duel(9), 3, "FIS < 10 -> -3")
	assert_eq(AttributeFormulasScript.dribble_fatigue_per_duel(10), 2, "FIS 10..19 -> -2")
	assert_eq(AttributeFormulasScript.dribble_fatigue_per_duel(20), 1, "FIS 20 -> -1")
	assert_eq(AttributeFormulasScript.effective_dri_after_duels(14, 12, 2), 10, "14 - 2*2 = 10")


func test_goalkeeper_attribute_formulas() -> void:
	# MOV & PAS & POT shared
	assert_approx(AttributeFormulasScript.mov_budget(0), 2.0, "GK MOV 0 covers 2.0")
	assert_approx(AttributeFormulasScript.ground_pass_comfortable_range(10), 7.0, "GK PAS 10")
	assert_approx(AttributeFormulasScript.ball_speed(10), 9.0, "GK POT 10")

	# ALC -> Zone width & penalty width
	assert_approx(AttributeFormulasScript.gk_base_zone_width(0), 1.0, "ALC 0 base")
	assert_approx(AttributeFormulasScript.gk_base_zone_width(20), 2.6, "ALC 20 base")
	assert_approx(AttributeFormulasScript.gk_effective_zone_width(20, 8.0, false), 2.6, "ALC 20 at d=8")
	assert_approx(AttributeFormulasScript.gk_effective_zone_width(20, 12.0, false), 2.8, "ALC 20 at d=12 capped 2.8")
	assert_approx(AttributeFormulasScript.gk_effective_zone_width(20, 12.0, true), 3.4, "ALC 20 + Ponte capped 3.4")
	assert_approx(AttributeFormulasScript.gk_effective_zone_width(0, 2.0, false), 0.45, "ALC 0 clamped 0.45x")
	assert_approx(AttributeFormulasScript.gk_penalty_zone_width(0), 0.85, "Penalty GK ALC 0")
	assert_approx(AttributeFormulasScript.gk_penalty_zone_width(20), 2.21, "Penalty GK ALC 20")

	# FIR vs FIN_ef
	assert_eq(AttributeFormulasScript.resolve_gk_vs_fin(10, 8), SimConstantsScript.GkSaveOutcome.CLEAN_CATCH, "FIR >= FIN_ef - 2")
	assert_eq(AttributeFormulasScript.resolve_gk_vs_fin(11, 8), SimConstantsScript.GkSaveOutcome.REBOUND, "FIR+2 < FIN_ef < FIR+10")
	assert_eq(AttributeFormulasScript.resolve_gk_vs_fin(17, 8), SimConstantsScript.GkSaveOutcome.REBOUND, "FIN_ef = FIR+9 still rebound")
	assert_eq(AttributeFormulasScript.resolve_gk_vs_fin(18, 8), SimConstantsScript.GkSaveOutcome.PIERCE_GOAL, "FIN_ef >= FIR+10 pierces")
	assert_approx(AttributeFormulasScript.gk_rebound_distance(12, 8), 3.0, "Rebound distance diff=4 -> 3.0")
	assert_approx(AttributeFormulasScript.gk_rebound_distance(17, 8), 4.0, "Rebound distance capped at 4.0")

	# Derived GK outfield attributes: DEF_GK and DRI_GK
	assert_eq(AttributeFormulasScript.gk_derived_def(15, 10), 12, "DEF_GK = floor(0.5 * 25) = 12")
	assert_eq(AttributeFormulasScript.gk_derived_dri(11, 8), 9, "DRI_GK = floor(0.5 * 19) = 9")


func test_data_models_and_cooldown_semantics() -> void:
	var left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	left.players[3].kickoff_position = SimConstantsScript.KICKOFF_CELL
	left.players[3].mov = 15 # budget = 5.0
	left.players[3].skills.append("arrancada") # cd = 3

	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	assert_eq(state.players.size(), 12, "MatchState initializes 12 players")
	assert_true(state.ball.is_owned(), "Kickoff ball owned by kickoff taker")
	assert_eq(state.ball.owner_id, 3, "Player 3 at (11,6) owns kickoff ball")

	var p3: PlayerStateScript = state.get_player(3)
	assert_true(p3 != null, "get_player returns player 3")
	assert_approx(p3.get_mov_budget(), 5.0, "Player 3 MOV budget")
	assert_true(p3.is_skill_available("arrancada", 1), "Skill available on turn 1")
	p3.mark_skill_used("arrancada", 1) # N + 3 = 4
	assert_true(not p3.is_skill_available("arrancada", 2), "Blocked at N+1")
	assert_true(not p3.is_skill_available("arrancada", 3), "Blocked at N+2")
	assert_true(p3.is_skill_available("arrancada", 4), "Available at N+3")

	assert_true(p3.is_slide_tackle_available(5), "Slide tackle ready on turn 5")
	p3.mark_slide_tackle_used(5) # N + 2 = 7
	assert_true(not p3.is_slide_tackle_available(6), "Slide tackle blocked on N+1")
	assert_true(p3.is_slide_tackle_available(7), "Slide tackle available on N+2")

	var orders: TurnOrdersScript = TurnOrdersScript.new()
	var p1: PhaseOrderScript = PhaseOrderScript.new()
	p1.waypoints = [Vector2(14.0, 6.0), Vector2(14.0, 8.0)]
	var p2: PhaseOrderScript = PhaseOrderScript.new()
	p2.waypoints = [Vector2(15.0, 8.0)]
	orders.set_phase1(3, p1)
	orders.set_phase2(3, p2)
	assert_approx(orders.get_total_planned_mov(3, Vector2(11.0, 6.0)), 6.0, "3 + 2 + 1 = 6.0 MOV")


func test_progressive_cost_curve() -> void:
	assert_eq(PresetValidatorScript.attribute_cost(0), 0, "Level 0 = 0")
	assert_eq(PresetValidatorScript.attribute_cost(1), 1, "Level 1 = 1")
	assert_eq(PresetValidatorScript.attribute_cost(8), 8, "Level 8 = 8")
	assert_eq(PresetValidatorScript.attribute_cost(9), 10, "Level 9 = 10")
	assert_eq(PresetValidatorScript.attribute_cost(13), 18, "Level 13 = 18")
	assert_eq(PresetValidatorScript.attribute_cost(14), 21, "Level 14 = 21")
	assert_eq(PresetValidatorScript.attribute_cost(17), 30, "Level 17 = 30")
	assert_eq(PresetValidatorScript.attribute_cost(18), 35, "Level 18 = 35")
	assert_eq(PresetValidatorScript.attribute_cost(19), 40, "Level 19 = 40")
	assert_eq(PresetValidatorScript.attribute_cost(20), 45, "Level 20 = 45")


func test_valid_presets_pass() -> void:
	# 1. Minimal 0-point team (left and right)
	var min_left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	var res_min_left: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(min_left)
	assert_true(res_min_left.is_valid, "Minimal LEFT team must be valid: %s" % [str(res_min_left.errors)])
	assert_eq(res_min_left.total_cost, 0, "Minimal team costs 0")

	var min_right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	var res_min_right: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(min_right)
	assert_true(res_min_right.is_valid, "Minimal RIGHT team must be valid: %s" % [str(res_min_right.errors)])

	# 2. Exact 310 pts global, exact 95 pts player, max 2 legendary attrs (18, 20), max 2 skill copies
	var capped: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	# GK: 14 alc (21) + 12 fir (16) + 8 pas (8) + 8 pot (8) + ponte (18) = 71 pts
	capped.players[0].alc = 14
	capped.players[0].fir = 12
	capped.players[0].pas = 8
	capped.players[0].pot = 8
	capped.players[0].skills = ["ponte"]
	# Star outfielder: 20 fin (45) + 18 dri (35) + 12 pas (15? wait: 12 pas is 16) -> 45+35+15? Use 45 + 35 + 15 (arrancada=12 + 3 mov=3) = 95 pts!
	capped.players[1].fin = 20
	capped.players[1].dri = 18
	capped.players[1].mov = 3
	capped.players[1].skills = ["arrancada"] # 45 + 35 + 3 + 12 = 95
	# Player 2: 17 mov (30) + 13 pas (18) + arrancada (12) = 60 pts (2nd copy of arrancada)
	capped.players[2].mov = 17
	capped.players[2].pas = 13
	capped.players[2].skills = ["arrancada"]
	# Player 3: 15 def (24) + 12 fis (16) + 4 mov (4) = 44 pts
	capped.players[3].def = 15
	capped.players[3].fis = 12
	capped.players[3].mov = 4
	# Player 4: 13 pot (18) + 10 pas (12) + 10 fin (10? 8+4=12) -> 18+12+10? Wait: 10 is 8+4=12 -> 18+12+10? 9 is 10! So 18+12+10 = 40 pts
	capped.players[4].pot = 13
	capped.players[4].pas = 10
	capped.players[4].fin = 9
	# Total so far: 71 + 95 + 60 + 44 + 40 = 310 pts! Player 5 stays at 0.
	var res_capped: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(capped)
	assert_true(res_capped.is_valid, "Exact 310 pt / 95 pt / 2 legendary / 2 skill copies must pass: %s" % [str(res_capped.errors)])
	assert_eq(res_capped.total_cost, 310, "Total cost must be exactly 310")

	# 3. Kickoff spot (11, 6) allowed for 1 outfield player when allow_kickoff_center_spot = true
	capped.players[5].kickoff_position = SimConstantsScript.KICKOFF_CELL
	var res_kickoff: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(capped, true)
	assert_true(res_kickoff.is_valid, "Kickoff taker at (11,6) should pass when allowed: %s" % [str(res_kickoff.errors)])


func test_exploit_salary_cap_311_blocked() -> void:
	var team: TeamPresetScript = _make_valid_team()
	team.players[0].alc = 14 # 21
	team.players[0].fir = 12 # 16
	team.players[0].pas = 8 # 8
	team.players[0].pot = 8 # 8
	team.players[0].skills = ["ponte"] # 18 -> 71
	team.players[1].fin = 20 # 45
	team.players[1].dri = 18 # 35
	team.players[1].mov = 3 # 3
	team.players[1].skills = ["arrancada"] # 12 -> 95
	team.players[2].mov = 17 # 30
	team.players[2].pas = 13 # 18
	team.players[2].skills = ["arrancada"] # 12 -> 60
	team.players[3].def = 15 # 24
	team.players[3].fis = 12 # 16
	team.players[3].mov = 4 # 4 -> 44
	team.players[4].pot = 13 # 18
	team.players[4].pas = 10 # 12
	team.players[4].fin = 9 # 10 -> 40
	team.players[5].mov = 1 # +1 => 311!

	var res: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team)
	assert_true(not res.is_valid, "311 pts must be rejected")
	assert_eq(res.total_cost, 311, "Total cost should report 311")
	assert_true(res.has_error_code(PresetValidatorScript.ERR_SALARY_CAP_EXCEEDED), "Must report ERR_SALARY_CAP_EXCEEDED")


func test_exploit_player_cap_96_blocked() -> void:
	var team: TeamPresetScript = _make_valid_team()
	team.players[1].fin = 20 # 45
	team.players[1].dri = 18 # 35
	team.players[1].mov = 4 # 4
	team.players[1].skills = ["arrancada"] # 12 -> 96 (team total = 96 <= 310)

	var res: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team)
	assert_true(not res.is_valid, "96 pts on single player must be rejected even under 310 team cap")
	assert_true(res.has_error_code(PresetValidatorScript.ERR_PLAYER_COST_EXCEEDED), "Must report ERR_PLAYER_COST_EXCEEDED")


func test_exploit_three_legendary_attrs_blocked() -> void:
	var team: TeamPresetScript = _make_valid_team()
	# Three level-18 attributes would cost 105, so test even before cost cap or check both codes
	team.players[1].mov = 18
	team.players[1].pas = 18
	team.players[1].fin = 18

	var res: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team)
	assert_true(not res.is_valid, "3 legendary attributes on one player must be rejected")
	assert_true(res.has_error_code(PresetValidatorScript.ERR_TOO_MANY_LEGENDARY_ATTRS), "Must report ERR_TOO_MANY_LEGENDARY_ATTRS")


func test_exploit_skill_limits_and_slots_blocked() -> void:
	# 1. 3 copies of same skill across team
	var team_copies: TeamPresetScript = _make_valid_team()
	team_copies.players[1].skills = ["parede_pivo"]
	team_copies.players[2].skills = ["parede_pivo"]
	team_copies.players[3].skills = ["parede_pivo"]
	var res_copies: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_copies)
	assert_true(not res_copies.is_valid, "3 copies of same skill must be rejected")
	assert_true(res_copies.has_error_code(PresetValidatorScript.ERR_SKILL_TEAM_LIMIT_EXCEEDED), "ERR_SKILL_TEAM_LIMIT_EXCEEDED")

	# 2. GK equipping outfield skill
	var team_gk_slot: TeamPresetScript = _make_valid_team()
	team_gk_slot.players[0].skills = ["voleio"]
	var res_gk_slot: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_gk_slot)
	assert_true(not res_gk_slot.is_valid, "GK with outfield skill must be rejected")
	assert_true(res_gk_slot.has_error_code(PresetValidatorScript.ERR_WRONG_SKILL_SLOT), "GK ERR_WRONG_SKILL_SLOT")

	# 3. Outfield equipping GK skill
	var team_out_slot: TeamPresetScript = _make_valid_team()
	team_out_slot.players[1].skills = ["ponte"]
	var res_out_slot: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_out_slot)
	assert_true(not res_out_slot.is_valid, "Outfield with GK skill must be rejected")
	assert_true(res_out_slot.has_error_code(PresetValidatorScript.ERR_WRONG_SKILL_SLOT), "Outfield ERR_WRONG_SKILL_SLOT")

	# 4. >3 skills, duplicate skill on player, unknown skill
	var team_misc: TeamPresetScript = _make_valid_team()
	team_misc.players[1].skills = ["arrancada", "arrancada", "bombeta", "fake_skill"]
	var res_misc: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_misc)
	assert_true(not res_misc.is_valid, "Invalid skill list must be rejected")
	assert_true(res_misc.has_error_code(PresetValidatorScript.ERR_TOO_MANY_SKILLS_PER_PLAYER), "ERR_TOO_MANY_SKILLS_PER_PLAYER")
	assert_true(res_misc.has_error_code(PresetValidatorScript.ERR_DUPLICATE_SKILL_ON_PLAYER), "ERR_DUPLICATE_SKILL_ON_PLAYER")
	assert_true(res_misc.has_error_code(PresetValidatorScript.ERR_UNKNOWN_SKILL), "ERR_UNKNOWN_SKILL")


func test_exploit_roles_and_attributes_blocked() -> void:
	# Wrong-role attributes
	var team_attr: TeamPresetScript = _make_valid_team()
	team_attr.players[0].fin = 5 # GK investing in FIN
	team_attr.players[1].alc = 5 # Outfield investing in ALC
	team_attr.players[2].mov = 21 # Out of range > 20
	team_attr.players[3].pas = -1 # Out of range < 0
	var res_attr: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_attr)
	assert_true(not res_attr.is_valid, "Wrong-role and out-of-range attributes must be rejected")
	assert_true(res_attr.has_error_code(PresetValidatorScript.ERR_WRONG_ROLE_ATTRIBUTE), "ERR_WRONG_ROLE_ATTRIBUTE")
	assert_true(res_attr.has_error_code(PresetValidatorScript.ERR_ATTR_OUT_OF_RANGE), "ERR_ATTR_OUT_OF_RANGE")

	# 2 GKs / 4 Outfield
	var team_two_gk: TeamPresetScript = _make_valid_team()
	team_two_gk.players[1].role = SimConstantsScript.PlayerRole.GOALKEEPER
	var res_two_gk: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_two_gk)
	assert_true(not res_two_gk.is_valid, "2 GKs must be rejected")
	assert_true(res_two_gk.has_error_code(PresetValidatorScript.ERR_INVALID_GK_COUNT), "ERR_INVALID_GK_COUNT")
	assert_true(res_two_gk.has_error_code(PresetValidatorScript.ERR_INVALID_OUTFIELD_COUNT), "ERR_INVALID_OUTFIELD_COUNT")


func test_exploit_initial_formation_blocked() -> void:
	# LEFT team player on x=11 (midfield) and x=12 (opponent half)
	var team_left: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	team_left.players[5].kickoff_position = Vector2i(11, 6)
	var res_mid: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_left, false)
	assert_true(not res_mid.is_valid, "LEFT player at (11,6) rejected when kickoff center not allowed")
	assert_true(res_mid.has_error_code(PresetValidatorScript.ERR_FORMATION_NOT_IN_OWN_HALF), "ERR_FORMATION_NOT_IN_OWN_HALF")

	team_left.players[5].kickoff_position = Vector2i(12, 6)
	var res_opp: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_left, true)
	assert_true(not res_opp.is_valid, "LEFT player at x=12 always rejected")
	assert_true(res_opp.has_error_code(PresetValidatorScript.ERR_FORMATION_NOT_IN_OWN_HALF), "x=12 ERR_FORMATION_NOT_IN_OWN_HALF")

	# GK cannot take kickoff at (11,6)
	var team_gk_ko: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	team_gk_ko.players[0].kickoff_position = SimConstantsScript.KICKOFF_CELL
	var res_gk_ko: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_gk_ko, true)
	assert_true(not res_gk_ko.is_valid, "GK at (11,6) must be rejected")
	assert_true(res_gk_ko.has_error_code(PresetValidatorScript.ERR_GK_AT_KICKOFF_SPOT), "ERR_GK_AT_KICKOFF_SPOT")

	# RIGHT team player at x=10
	var team_right: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.RIGHT)
	team_right.players[5].kickoff_position = Vector2i(10, 6)
	var res_right: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_right, true)
	assert_true(not res_right.is_valid, "RIGHT player at x=10 must be rejected")
	assert_true(res_right.has_error_code(PresetValidatorScript.ERR_FORMATION_NOT_IN_OWN_HALF), "RIGHT x=10 ERR_FORMATION_NOT_IN_OWN_HALF")

	# Duplicate cell
	var team_dup: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	team_dup.players[4].kickoff_position = team_dup.players[3].kickoff_position
	var res_dup: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_dup)
	assert_true(not res_dup.is_valid, "Duplicate kickoff cell must be rejected")
	assert_true(res_dup.has_error_code(PresetValidatorScript.ERR_DUPLICATE_FORMATION_CELL), "ERR_DUPLICATE_FORMATION_CELL")


func test_exploit_corner_defense_exclusion_zone() -> void:
	# Corner at (0, 0):
	# Inside <= 2.5: (0,0) d=0, (2,0) d=2.0, (2,1) d=2.236, (1,2) d=2.236
	# Outside > 2.5: (2,2) d=2.828, (3,0) d=3.0, (0,3) d=3.0
	var team_bad: TeamPresetScript = _make_valid_team(SimConstantsScript.TeamSide.LEFT)
	team_bad.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT
	team_bad.players[1].corner_defense_position = Vector2i(2, 1) # sqrt(5) = 2.236 <= 2.5
	var res_bad: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team_bad)
	assert_true(not res_bad.is_valid, "(2,1) violates <= 2.5 corner exclusion zone")
	assert_true(res_bad.has_error_code(PresetValidatorScript.ERR_CORNER_DEFENSE_EXCLUSION_ZONE), "ERR_CORNER_DEFENSE_EXCLUSION_ZONE")

	# Bottom-left corner (0, 12)
	var bl_cells: Array[Vector2i] = [Vector2i(1, 10), Vector2i(3, 12), Vector2i(2, 10), Vector2i(4, 11), Vector2i(5, 8), Vector2i(0, 6)]
	var res_bl_bad: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_corner_defense_positions(
		bl_cells,
		SimConstantsScript.CORNER_BOTTOM_LEFT
	)
	assert_true(not res_bl_bad.is_valid, "(1,10) is sqrt(5)=2.236 from (0,12)")
	assert_true(res_bl_bad.has_error_code(PresetValidatorScript.ERR_CORNER_DEFENSE_EXCLUSION_ZONE), "Bottom-left exclusion")

	# Top-right corner (22, 0) valid vs invalid
	var tr_bad_cells: Array[Vector2i] = [Vector2i(20, 1), Vector2i(19, 0), Vector2i(20, 2), Vector2i(19, 4), Vector2i(18, 6), Vector2i(22, 6)]
	var res_tr_bad: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_corner_defense_positions(
		tr_bad_cells,
		SimConstantsScript.CORNER_TOP_RIGHT
	)
	assert_true(not res_tr_bad.is_valid, "(20,1) is sqrt(5)=2.236 from (22,0)")

	var tr_ok_cells: Array[Vector2i] = [Vector2i(20, 2), Vector2i(19, 0), Vector2i(22, 3), Vector2i(19, 4), Vector2i(18, 6), Vector2i(22, 6)]
	var res_tr_ok: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_corner_defense_positions(
		tr_ok_cells,
		SimConstantsScript.CORNER_TOP_RIGHT
	)
	assert_true(res_tr_ok.is_valid, "All >= 2.828/3.0 from (22,0) must pass: %s" % [str(res_tr_ok.errors)])

	# Exact continuous EPSILON = 1e-4 threshold checks
	assert_true(PresetValidatorScript.is_in_exclusion_zone(Vector2(2.5, 0.0), Vector2(0.0, 0.0)), "Exact 2.5 is inside")
	assert_true(PresetValidatorScript.is_in_exclusion_zone(Vector2(2.5 + 0.5e-4, 0.0), Vector2(0.0, 0.0)), "2.5 + 0.5*EPSILON is inside")
	assert_true(not PresetValidatorScript.is_in_exclusion_zone(Vector2(2.5 + 2.0e-4, 0.0), Vector2(0.0, 0.0)), "2.5 + 2*EPSILON is outside")
