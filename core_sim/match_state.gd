class_name MatchState
extends RefCounted

## Top-level authoritative state of a match in CoreSim.

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const BallStateScript: GDScript = preload("res://core_sim/ball_state.gd")

var turn_number: int = 1
var half: int = 1
var turns_per_half: int = 15
var half_turn_count: int = 0
var phase: int = SimConstantsScript.MatchPhase.FIRST_HALF

var score_left: int = 0
var score_right: int = 0
var winner_team: int = -1
var golden_goal_turns_remaining: int = 0
var extra_corner_turn_granted: bool = false

var kickoff_team_first_half: int = SimConstantsScript.TeamSide.LEFT
var current_set_piece: int = SimConstantsScript.SetPieceType.KICKOFF
var set_piece_team: int = SimConstantsScript.TeamSide.LEFT
var set_piece_spot: Vector2 = SimConstantsScript.KICKOFF_POS
var extra_corner_turn_active: bool = false

var turn_seed: int = 0
var offside_line_left_x: float = SimConstantsScript.MIDFIELD_X
var offside_line_right_x: float = SimConstantsScript.MIDFIELD_X

var players: Array[PlayerStateScript] = []
var ball: BallStateScript = BallStateScript.new()

var preset_left: TeamPresetScript = null
var preset_right: TeamPresetScript = null


static func create_from_presets(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript,
	p_turns_per_half: int = 15,
	kickoff_team: int = SimConstantsScript.TeamSide.LEFT
) -> RefCounted:
	var script: GDScript = load("res://core_sim/match_state.gd") as GDScript
	var state: Variant = script.new()
	state.turns_per_half = p_turns_per_half
	state.kickoff_team_first_half = kickoff_team
	state.set_piece_team = kickoff_team
	state.current_set_piece = SimConstantsScript.SetPieceType.KICKOFF
	state.set_piece_spot = SimConstantsScript.KICKOFF_POS
	state.preset_left = left_preset
	state.preset_right = right_preset

	var next_id: int = 0
	if left_preset != null:
		for slot: int in range(left_preset.players.size()):
			var p_preset: PlayerPresetScript = left_preset.players[slot]
			if p_preset == null:
				continue
			var ko_cell_l: Vector2i = p_preset.kickoff_position
			if kickoff_team == SimConstantsScript.TeamSide.LEFT:
				if p_preset.kickoff_attack_position != Vector2i(-1, -1):
					ko_cell_l = p_preset.kickoff_attack_position
			elif p_preset.kickoff_defense_position != Vector2i(-1, -1):
				ko_cell_l = p_preset.kickoff_defense_position
			var pos: Vector2 = Vector2(ko_cell_l)
			var ps: PlayerStateScript = PlayerStateScript.from_preset(
				p_preset,
				next_id,
				SimConstantsScript.TeamSide.LEFT,
				slot,
				pos
			)
			state.players.append(ps)
			next_id += 1

	if right_preset != null:
		for slot: int in range(right_preset.players.size()):
			var p_preset: PlayerPresetScript = right_preset.players[slot]
			if p_preset == null:
				continue
			var ko_cell_r: Vector2i = p_preset.kickoff_position
			if kickoff_team == SimConstantsScript.TeamSide.RIGHT:
				if p_preset.kickoff_attack_position != Vector2i(-1, -1):
					ko_cell_r = p_preset.kickoff_attack_position
			elif p_preset.kickoff_defense_position != Vector2i(-1, -1):
				ko_cell_r = p_preset.kickoff_defense_position
			var pos: Vector2 = Vector2(ko_cell_r)
			var ps: PlayerStateScript = PlayerStateScript.from_preset(
				p_preset,
				next_id,
				SimConstantsScript.TeamSide.RIGHT,
				slot,
				pos
			)
			state.players.append(ps)
			next_id += 1

	state.ball.set_loose_at(SimConstantsScript.KICKOFF_POS)
	for ps: PlayerStateScript in state.players:
		if ps.team_id == kickoff_team and ps.position.distance_to(SimConstantsScript.KICKOFF_POS) <= SimConstantsScript.EPSILON:
			ps.has_ball = true
			state.ball.set_owned_by(ps.player_id, ps.team_id, ps.position)
			break

	return state


func get_player(p_id: int) -> PlayerStateScript:
	for p: PlayerStateScript in players:
		if p != null and p.player_id == p_id:
			return p
	return null


func get_team_players(team_id: int) -> Array[PlayerStateScript]:
	var result: Array[PlayerStateScript] = []
	for p: PlayerStateScript in players:
		if p != null and p.team_id == team_id:
			result.append(p)
	return result


func get_goalkeeper(team_id: int) -> PlayerStateScript:
	for p: PlayerStateScript in players:
		if p != null and p.team_id == team_id and p.is_goalkeeper():
			return p
	return null


func reset_all_cooldowns() -> void:
	for p: PlayerStateScript in players:
		if p != null:
			p.reset_cooldowns()
