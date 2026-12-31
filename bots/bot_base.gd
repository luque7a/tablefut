class_name BotBase
extends RefCounted

## Base class for scripted offline Training Mode bots (GDD v1.7 Sections 1, 8.3).
## Guarantees 100% legal TurnOrders validated against CoreSim and MatchRoom server rules.

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")

## Minimum desired distance (in cells) between teammates when choosing
## off-ball movement targets, to avoid clumping.
const MIN_TEAMMATE_SPACING: float = 2.0

const PROFILE_DEFENSIVE_COUNTER: String = "defensive_counter"
const PROFILE_POSSESSION_TIKI_TAKA: String = "possession_tiki_taka"
const PROFILE_PRESS_SWEEPER_GK: String = "press_sweeper_gk"

var profile_id: String = ""
var display_name: String = "Bot"


func generate_orders(state: MatchStateScript, team_id: int) -> TurnOrdersScript:
	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = team_id
	orders.turn_number = state.turn_number if state != null else 1
	return orders


func build_default_preset(team_side: int) -> TeamPresetScript:
	return _build_base_team_preset(
		team_side,
		"Bot Base",
		{"mov": 6, "alc": 8, "fir": 8, "pas": 6, "pot": 4, "fis": 4},
		{"mov": 8, "pas": 7, "pot": 6, "fin": 5, "dri": 4, "def": 4, "fis": 4},
		[[], [], [], [], [], []]
	)


func choose_penalty_y(state: MatchStateScript, team_id: int, _is_kicker: bool) -> float:
	var turn_salt: int = state.turn_number if state != null else 1
	var slot_pick: int = (turn_salt + team_id * 3) % 3
	match slot_pick:
		0:
			return 4.3
		1:
			return 7.7
		_:
			return 6.0


func _build_base_team_preset(
	team_side: int,
	p_name: String,
	gk_attrs: Dictionary,
	outfield_attrs: Dictionary,
	skills_by_slot: Array
) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = p_name
	team.club_name = "%s Club" % p_name
	team.team_side = team_side

	var is_left: bool = (team_side == SimConstantsScript.TeamSide.LEFT)
	if is_left:
		team.primary_color = Color(0.14, 0.44, 0.92, 1.0)
		team.secondary_color = Color(0.95, 0.96, 0.98, 1.0)
		team.uniform_pattern = "vertical_stripes"
		team.badge_id = "shield_classic"
	else:
		team.primary_color = Color(0.86, 0.18, 0.22, 1.0)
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
		p.player_name = "%s_%d" % [p_name, i]
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		var src: Dictionary = gk_attrs if i == 0 else outfield_attrs
		p.mov = int(src.get("mov", 6))
		p.pas = int(src.get("pas", 6))
		p.pot = int(src.get("pot", 4))
		p.fis = int(src.get("fis", 2))
		if i == 0:
			p.fin = 0
			p.dri = 0
			p.def = 0
			p.alc = int(src.get("alc", 6))
			p.fir = int(src.get("fir", 6))
		else:
			p.fin = int(src.get("fin", 4))
			p.dri = int(src.get("dri", 2))
			p.def = int(src.get("def", 2))
			p.alc = 0
			p.fir = 0
		if i < skills_by_slot.size() and skills_by_slot[i] is Array:
			var sk_arr: Array[String] = []
			for sk_item: Variant in skills_by_slot[i] as Array:
				sk_arr.append(str(sk_item))
			p.skills = sk_arr
		p.kickoff_position = ko[i]
		p.corner_attack_position = ca[i]
		p.corner_defense_position = cd[i]
		team.players.append(p)

	return team


func _step_cell_toward(from_pos: Vector2, target_pos: Vector2, budget: float) -> Vector2:
	var diff: Vector2 = target_pos - from_pos
	var d: float = diff.length()
	if d <= 0.35 or budget <= 0.5:
		return from_pos
	var dir: Vector2 = diff / d
	for frac: float in [1.0, 0.85, 0.70, 0.50, 0.35]:
		var step_len: float = minf(d, budget * frac)
		var raw: Vector2 = from_pos + dir * step_len
		var snapped: Vector2 = Vector2(
			clampf(round(raw.x), float(SimConstantsScript.GRID_MIN_X), float(SimConstantsScript.GRID_MAX_X)),
			clampf(round(raw.y), float(SimConstantsScript.GRID_MIN_Y), float(SimConstantsScript.GRID_MAX_Y))
		)
		if snapped != from_pos and from_pos.distance_to(snapped) <= budget + SimConstantsScript.EPSILON:
			return snapped
	return from_pos


func _is_point_in_rect(pos: Vector2, rect: Rect2) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	return (
		pos.x >= rect.position.x - eps
		and pos.x <= rect.end.x + eps
		and pos.y >= rect.position.y - eps
		and pos.y <= rect.end.y + eps
	)


func _is_waypoint_forbidden_by_set_piece(state: MatchStateScript, team_id: int, wp: Vector2) -> bool:
	if state == null:
		return false
	var eps: float = SimConstantsScript.EPSILON
	if state.current_set_piece == SimConstantsScript.SetPieceType.KICKOFF:
		if state.set_piece_team != team_id and wp.distance_to(SimConstantsScript.KICKOFF_POS) <= SimConstantsScript.KICKOFF_OPPONENT_EXCLUSION_RADIUS + eps:
			return true
	elif state.current_set_piece == SimConstantsScript.SetPieceType.THROW_IN or state.current_set_piece == SimConstantsScript.SetPieceType.CORNER:
		if state.set_piece_team != team_id and wp.distance_to(state.set_piece_spot) <= SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS + eps:
			return true
	elif state.current_set_piece == SimConstantsScript.SetPieceType.GOAL_KICK:
		var kicker_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if state.set_piece_team == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
		if state.set_piece_team != team_id and _is_point_in_rect(wp, kicker_pa):
			return true
	return false


func _find_safe_step(state: MatchStateScript, team_id: int, from_pos: Vector2, target_pos: Vector2, budget: float) -> Vector2:
	var candidate: Vector2 = _step_cell_toward(from_pos, target_pos, budget)
	if candidate != from_pos and not _is_waypoint_forbidden_by_set_piece(state, team_id, candidate):
		return candidate
	return from_pos


func _find_nearest_opponent(pos: Vector2, opps: Array[PlayerStateScript]) -> PlayerStateScript:
	var best: PlayerStateScript = null
	var best_d: float = 1e9
	for o: PlayerStateScript in opps:
		if o == null or o.is_goalkeeper():
			continue
		var d: float = pos.distance_to(o.position)
		if d < best_d:
			best_d = d
			best = o
	return best


func _team_occupied_cells(mates: Array[PlayerStateScript], self_id: int) -> Array[Vector2i]:
	## Current grid cells occupied by teammates (excluding self).
	var cells: Array[Vector2i] = []
	for m: PlayerStateScript in mates:
		if m == null or m.player_id == self_id:
			continue
		cells.append(Vector2i(round(m.position.x), round(m.position.y)))
	return cells


func _cell_is_free(cell: Vector2i, occupied: Array[Vector2i], min_spacing: float) -> bool:
	var c: Vector2 = Vector2(float(cell.x), float(cell.y))
	for o: Vector2i in occupied:
		if c.distance_to(Vector2(float(o.x), float(o.y))) < min_spacing:
			return false
	return true


func _ring_offsets(radius: int) -> Array[Vector2i]:
	## Deterministic list of cells on the square ring of the given radius.
	var offs: Array[Vector2i] = []
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			if absi(dx) != radius and absi(dy) != radius:
				continue
			offs.append(Vector2i(dx, dy))
	return offs


func _dispersed_target(
	mates: Array[PlayerStateScript],
	p: PlayerStateScript,
	base_target: Vector2,
	max_ring: int = 4
) -> Vector2:
	## Snaps a desired target to a grid cell and, when teammates already
	## occupy (or are about to occupy) nearby cells, searches outward in a
	## deterministic ring (rotated per player) for a free cell that keeps
	## MIN_TEAMMATE_SPACING away from teammates. Prevents off-ball clumping.
	var occupied: Array[Vector2i] = _team_occupied_cells(mates, p.player_id)
	var anchor: Vector2 = Vector2(
		clampf(round(base_target.x), float(SimConstantsScript.GRID_MIN_X), float(SimConstantsScript.GRID_MAX_X)),
		clampf(round(base_target.y), float(SimConstantsScript.GRID_MIN_Y), float(SimConstantsScript.GRID_MAX_Y))
	)
	var anchor_cell: Vector2i = Vector2i(round(anchor.x), round(anchor.y))
	if _cell_is_free(anchor_cell, occupied, MIN_TEAMMATE_SPACING):
		return anchor
	for spacing: float in [MIN_TEAMMATE_SPACING, 1.0]:
		for ring: int in range(1, max_ring + 1):
			var offs: Array[Vector2i] = _ring_offsets(ring)
			var rot: int = p.player_id % offs.size() if offs.size() > 0 else 0
			for i: int in range(offs.size()):
				var off: Vector2i = offs[(i + rot) % offs.size()]
				var cell: Vector2i = anchor_cell + off
				if cell.x < SimConstantsScript.GRID_MIN_X or cell.x > SimConstantsScript.GRID_MAX_X:
					continue
				if cell.y < SimConstantsScript.GRID_MIN_Y or cell.y > SimConstantsScript.GRID_MAX_Y:
					continue
				if _cell_is_free(cell, occupied, spacing):
					return Vector2(float(cell.x), float(cell.y))
	return anchor


func _sanitize_orders(state: MatchStateScript, orders: TurnOrdersScript) -> TurnOrdersScript:
	if state == null or orders == null:
		return orders
	var engine: SkillEngineScript = SkillEngineScript.new()
	var val: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, orders, engine)
	if val.is_valid and _all_skills_valid_and_ready(state, orders):
		return orders

	# Fallback repair per player: first strip skills/actions failing validation, then clear P2, then clear P1
	for pid: int in orders.get_ordered_player_ids():
		var p1: PhaseOrderScript = orders.get_phase1(pid)
		if p1 != null and not p1.skill_id.is_empty():
			var p: PlayerStateScript = state.get_player(pid)
			if p == null or not p.is_skill_available(p1.skill_id, state.turn_number):
				p1.skill_id = ""
				p1.skill_params = {}
		var p2: PhaseOrderScript = orders.get_phase2(pid)
		if p2 != null and not p2.skill_id.is_empty():
			var p_2: PlayerStateScript = state.get_player(pid)
			if p_2 == null or not p_2.is_skill_available(p2.skill_id, state.turn_number):
				p2.skill_id = ""
				p2.skill_params = {}

	val = CoreSimScript.validate_turn_orders(state, orders, engine)
	if val.is_valid:
		return orders

	for pid: int in orders.get_ordered_player_ids():
		var p2_fix: PhaseOrderScript = orders.get_phase2(pid)
		if p2_fix != null:
			orders.phase2_orders.erase(pid)
			val = CoreSimScript.validate_turn_orders(state, orders, engine)
			if val.is_valid:
				return orders
		var p1_fix: PhaseOrderScript = orders.get_phase1(pid)
		if p1_fix != null and not p1_fix.skill_id.is_empty():
			p1_fix.skill_id = ""
			p1_fix.skill_params = {}
			val = CoreSimScript.validate_turn_orders(state, orders, engine)
			if val.is_valid:
				return orders
		orders.clear_player(pid)
		val = CoreSimScript.validate_turn_orders(state, orders, engine)
		if val.is_valid:
			return orders

	return orders


func _all_skills_valid_and_ready(state: MatchStateScript, orders: TurnOrdersScript) -> bool:
	for pid: int in orders.get_ordered_player_ids():
		var p: PlayerStateScript = state.get_player(pid)
		if p == null:
			return false
		for po: PhaseOrderScript in [orders.get_phase1(pid), orders.get_phase2(pid)]:
			if po == null or po.skill_id.is_empty():
				continue
			if not p.is_skill_available(po.skill_id, state.turn_number):
				return false
			if po.skill_id == "marcacao_cerrada" and state.current_set_piece != SimConstantsScript.SetPieceType.NONE:
				return false
	return true
