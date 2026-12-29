class_name Tiebreakers
extends RefCounted

## Tiebreaker rules: Golden Goal (3-turn blocks), Geometric Tactical Penalties,
## and Automatic Penalties for custom rooms (GDD v1.7 Section 4).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")


class PenaltyKickResult:
	extends RefCounted

	var kicker_id: int = -1
	var gk_id: int = -1
	var aim_y: float = SimConstantsScript.CENTER_Y
	var gk_center_y: float = SimConstantsScript.CENTER_Y
	var gk_zone_width: float = 0.85
	var shot_accuracy: float = 1.0
	var on_target: bool = true
	var in_gk_zone: bool = false
	var gk_outcome: int = SimConstantsScript.GkSaveOutcome.CLEAN_CATCH
	var scored: bool = false
	var reason: String = ""


class TacticalPenaltyShootout:
	extends RefCounted

	var score_left: int = 0
	var score_right: int = 0
	var kicks_taken_left: int = 0
	var kicks_taken_right: int = 0
	var next_kicking_team: int = SimConstantsScript.TeamSide.LEFT
	var finished: bool = false
	var winner_team: int = -1
	var history: Array[PenaltyKickResult] = []

	var _left_order: Array[PlayerStateScript] = []
	var _right_order: Array[PlayerStateScript] = []
	var _left_gk: PlayerStateScript = null
	var _right_gk: PlayerStateScript = null

	func setup_from_match(state: MatchStateScript, first_kicking_team: int = SimConstantsScript.TeamSide.LEFT) -> void:
		score_left = 0
		score_right = 0
		kicks_taken_left = 0
		kicks_taken_right = 0
		next_kicking_team = first_kicking_team
		finished = false
		winner_team = -1
		history.clear()

		var left_players: Array[PlayerStateScript] = state.get_team_players(SimConstantsScript.TeamSide.LEFT)
		var right_players: Array[PlayerStateScript] = state.get_team_players(SimConstantsScript.TeamSide.RIGHT)
		_left_order = _build_kicker_order(left_players)
		_right_order = _build_kicker_order(right_players)
		_left_gk = state.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
		_right_gk = state.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)

	func get_next_kicker() -> PlayerStateScript:
		if next_kicking_team == SimConstantsScript.TeamSide.LEFT and not _left_order.is_empty():
			return _left_order[kicks_taken_left % _left_order.size()]
		if next_kicking_team == SimConstantsScript.TeamSide.RIGHT and not _right_order.is_empty():
			return _right_order[kicks_taken_right % _right_order.size()]
		return null

	func get_next_defending_gk() -> PlayerStateScript:
		return _right_gk if next_kicking_team == SimConstantsScript.TeamSide.LEFT else _left_gk

	func execute_next_kick(
		aim_y: float,
		gk_center_y: float,
		seed_val: int,
		aim_timeout: bool = false,
		gk_timeout: bool = false
	) -> PenaltyKickResult:
		if finished:
			return null

		var kicker: PlayerStateScript = get_next_kicker()
		var gk: PlayerStateScript = get_next_defending_gk()
		var res: PenaltyKickResult = _resolve_kick(kicker, gk, aim_y, gk_center_y, seed_val, aim_timeout, gk_timeout)
		history.append(res)

		if next_kicking_team == SimConstantsScript.TeamSide.LEFT:
			kicks_taken_left += 1
			if res.scored:
				score_left += 1
		else:
			kicks_taken_right += 1
			if res.scored:
				score_right += 1

		next_kicking_team = 1 - next_kicking_team
		_evaluate_shootout_completion()
		return res

	func _evaluate_shootout_completion() -> void:
		if kicks_taken_left <= 5 and kicks_taken_right <= 5:
			var rem_left: int = 5 - kicks_taken_left
			var rem_right: int = 5 - kicks_taken_right
			if score_left > score_right + rem_right:
				finished = true
				winner_team = SimConstantsScript.TeamSide.LEFT
				return
			if score_right > score_left + rem_left:
				finished = true
				winner_team = SimConstantsScript.TeamSide.RIGHT
				return
			if kicks_taken_left == 5 and kicks_taken_right == 5 and score_left != score_right:
				finished = true
				winner_team = SimConstantsScript.TeamSide.LEFT if score_left > score_right else SimConstantsScript.TeamSide.RIGHT
				return
			return

		# Sudden death (>= 6 kicks each, checked whenever both teams took equal kicks)
		if kicks_taken_left == kicks_taken_right and score_left != score_right:
			finished = true
			winner_team = SimConstantsScript.TeamSide.LEFT if score_left > score_right else SimConstantsScript.TeamSide.RIGHT

	static func _build_kicker_order(team_players: Array[PlayerStateScript]) -> Array[PlayerStateScript]:
		var order: Array[PlayerStateScript] = []
		var gks: Array[PlayerStateScript] = []
		for p: PlayerStateScript in team_players:
			if p == null:
				continue
			if p.is_goalkeeper():
				gks.append(p)
			else:
				order.append(p)
		for g: PlayerStateScript in gks:
			order.append(g)
		return order

	static func _resolve_kick(
		kicker: PlayerStateScript,
		gk: PlayerStateScript,
		aim_y: float,
		gk_center_y: float,
		seed_val: int,
		aim_timeout: bool,
		gk_timeout: bool
	) -> PenaltyKickResult:
		var res: PenaltyKickResult = PenaltyKickResult.new()
		var eff_aim_y: float = SimConstantsScript.CENTER_Y if aim_timeout else clampf(aim_y, SimConstantsScript.GOAL_MIN_Y, SimConstantsScript.GOAL_MAX_Y)
		var eff_gk_y: float = SimConstantsScript.CENTER_Y if gk_timeout else clampf(gk_center_y, SimConstantsScript.GOAL_MIN_Y, SimConstantsScript.GOAL_MAX_Y)

		res.kicker_id = kicker.player_id if kicker != null else -1
		res.gk_id = gk.player_id if gk != null else -1
		res.aim_y = eff_aim_y
		res.gk_center_y = eff_gk_y

		var fin_val: int = kicker.fin if kicker != null else 0
		var alc_val: int = gk.alc if gk != null else 0
		var fir_val: int = gk.fir if gk != null else 0

		var dist: float = SimConstantsScript.PENALTY_SPOT_LEFT.distance_to(Vector2(SimConstantsScript.GOAL_LEFT_X, eff_aim_y))
		res.shot_accuracy = AttributeFormulasScript.shot_accuracy(fin_val, dist)
		res.gk_zone_width = AttributeFormulasScript.gk_penalty_zone_width(alc_val)

		var rng: RandomNumberGenerator = MatchRulesScript.make_rng(seed_val)
		if rng.randf() >= res.shot_accuracy:
			res.on_target = false
			res.scored = false
			res.reason = "missed_wide"
			return res

		res.on_target = true
		var half_w: float = 0.5 * res.gk_zone_width
		res.in_gk_zone = absf(eff_aim_y - eff_gk_y) <= half_w + SimConstantsScript.EPSILON

		if not res.in_gk_zone:
			res.scored = true
			res.reason = "goal_open"
			return res

		var fin_eff: int = AttributeFormulasScript.effective_fin(fin_val, dist)
		var outcome: int = AttributeFormulasScript.resolve_gk_vs_fin(fin_eff, fir_val)
		res.gk_outcome = outcome
		if outcome == SimConstantsScript.GkSaveOutcome.PIERCE_GOAL:
			res.scored = true
			res.reason = "goal_pierce"
		elif outcome == SimConstantsScript.GkSaveOutcome.REBOUND:
			res.scored = false
			res.reason = "saved_rebound"
		else:
			res.scored = false
			res.reason = "saved_catch"
		return res


class AutoShootoutResult:
	extends RefCounted

	var score_left: int = 0
	var score_right: int = 0
	var winner_team: int = -1
	var kicks: Array[Dictionary] = []


# ------------------------------------------------------------------------------
# Golden Goal
# ------------------------------------------------------------------------------
static func start_golden_goal(
	state: MatchStateScript,
	seed_val: int,
	turns_in_block: int = 3
) -> int:
	state.phase = SimConstantsScript.MatchPhase.GOLDEN_GOAL
	state.golden_goal_turns_remaining = turns_in_block
	state.extra_corner_turn_granted = false
	state.reset_all_cooldowns()

	var rng: RandomNumberGenerator = MatchRulesScript.make_rng(seed_val)
	var kickoff_team: int = rng.randi() % 2
	MatchRulesScript.setup_kickoff(state, kickoff_team)
	return kickoff_team


static func evaluate_golden_goal_turn(state: MatchStateScript) -> Dictionary:
	if state.score_left != state.score_right:
		state.phase = SimConstantsScript.MatchPhase.FINISHED
		state.winner_team = (
			SimConstantsScript.TeamSide.LEFT
			if state.score_left > state.score_right
			else SimConstantsScript.TeamSide.RIGHT
		)
		return {
			"ended": true,
			"winner": state.winner_team,
			"go_to_penalties": false,
		}

	state.golden_goal_turns_remaining -= 1
	if state.golden_goal_turns_remaining <= 0:
		state.phase = SimConstantsScript.MatchPhase.PENALTY_SHOOTOUT
		return {
			"ended": false,
			"winner": -1,
			"go_to_penalties": true,
		}

	return {
		"ended": false,
		"winner": -1,
		"go_to_penalties": false,
	}


# ------------------------------------------------------------------------------
# Geometric Tactical Penalties (Static Convenience + Kicker Order)
# ------------------------------------------------------------------------------
static func get_penalty_kicker_order(team_players: Array[PlayerStateScript]) -> Array[PlayerStateScript]:
	return TacticalPenaltyShootout._build_kicker_order(team_players)


static func resolve_tactical_penalty_kick(
	kicker: PlayerStateScript,
	gk: PlayerStateScript,
	aim_y: float,
	gk_center_y: float,
	seed_val: int,
	aim_timeout: bool = false,
	gk_timeout: bool = false
) -> PenaltyKickResult:
	return TacticalPenaltyShootout._resolve_kick(
		kicker,
		gk,
		aim_y,
		gk_center_y,
		seed_val,
		aim_timeout,
		gk_timeout
	)


static func create_tactical_shootout(
	state: MatchStateScript,
	first_kicking_team: int = SimConstantsScript.TeamSide.LEFT
) -> TacticalPenaltyShootout:
	var shootout: TacticalPenaltyShootout = TacticalPenaltyShootout.new()
	shootout.setup_from_match(state, first_kicking_team)
	return shootout


# ------------------------------------------------------------------------------
# Automatic Penalties (Custom Rooms Only)
# ------------------------------------------------------------------------------
static func auto_penalty_goal_chance(fin: int, gk_alc: int) -> float:
	return clampf(0.75 + 0.015 * float(fin - gk_alc), 0.50, 0.92)


static func resolve_auto_penalty_shootout(
	state: MatchStateScript,
	seed_val: int,
	first_kicking_team: int = SimConstantsScript.TeamSide.LEFT
) -> AutoShootoutResult:
	var res: AutoShootoutResult = AutoShootoutResult.new()
	var rng: RandomNumberGenerator = MatchRulesScript.make_rng(seed_val)

	var left_order: Array[PlayerStateScript] = get_penalty_kicker_order(state.get_team_players(SimConstantsScript.TeamSide.LEFT))
	var right_order: Array[PlayerStateScript] = get_penalty_kicker_order(state.get_team_players(SimConstantsScript.TeamSide.RIGHT))
	var left_gk: PlayerStateScript = state.get_goalkeeper(SimConstantsScript.TeamSide.LEFT)
	var right_gk: PlayerStateScript = state.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)

	var left_taken: int = 0
	var right_taken: int = 0
	var turn_team: int = first_kicking_team

	for _kick_idx: int in range(60):
		var is_left: bool = (turn_team == SimConstantsScript.TeamSide.LEFT)
		var kicker: PlayerStateScript = (
			left_order[left_taken % left_order.size()] if is_left and not left_order.is_empty()
			else right_order[right_taken % right_order.size()] if (not is_left) and not right_order.is_empty()
			else null
		)
		var def_gk: PlayerStateScript = right_gk if is_left else left_gk
		var fin_val: int = kicker.fin if kicker != null else 0
		var alc_val: int = def_gk.alc if def_gk != null else 0
		var chance: float = auto_penalty_goal_chance(fin_val, alc_val)
		var scored: bool = rng.randf() < chance

		if is_left:
			left_taken += 1
			if scored:
				res.score_left += 1
		else:
			right_taken += 1
			if scored:
				res.score_right += 1

		res.kicks.append({
			"team": turn_team,
			"kicker_id": kicker.player_id if kicker != null else -1,
			"chance": chance,
			"scored": scored,
		})

		if left_taken <= 5 and right_taken <= 5:
			var rem_l: int = 5 - left_taken
			var rem_r: int = 5 - right_taken
			if res.score_left > res.score_right + rem_r:
				res.winner_team = SimConstantsScript.TeamSide.LEFT
				break
			if res.score_right > res.score_left + rem_l:
				res.winner_team = SimConstantsScript.TeamSide.RIGHT
				break
			if left_taken == 5 and right_taken == 5 and res.score_left != res.score_right:
				res.winner_team = SimConstantsScript.TeamSide.LEFT if res.score_left > res.score_right else SimConstantsScript.TeamSide.RIGHT
				break
		elif left_taken == right_taken and res.score_left != res.score_right:
			res.winner_team = SimConstantsScript.TeamSide.LEFT if res.score_left > res.score_right else SimConstantsScript.TeamSide.RIGHT
			break

		turn_team = 1 - turn_team

	return res
