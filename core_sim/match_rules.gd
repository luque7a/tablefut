class_name MatchRules
extends RefCounted

## Match rules for passes, finishing accuracy, offside, set pieces, and half clock
## (GDD v1.7 Sections 4, 5.2, 5.3, 5.5, 5.6 — without skills).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const SimGeometryScript: GDScript = preload("res://core_sim/sim_geometry.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")


class PassResolution:
	extends RefCounted

	var target_pos: Vector2 = Vector2.ZERO
	var deviated: bool = false
	var dispersion_radius: int = 0
	var exact_accuracy: float = 1.0
	var ring_hit: int = 0


class ShotResolution:
	extends RefCounted

	var on_target: bool = true
	var accuracy: float = 1.0
	var distance: float = 0.0
	var effective_fin: int = 0
	var actual_target: Vector2 = Vector2.ZERO


static func make_rng(seed_val: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val if seed_val != 0 else 133742
	return rng


# ------------------------------------------------------------------------------
# 1. Passes: Comfortable Range & Deterministic Dispersion
# ------------------------------------------------------------------------------
static func get_ring_cells(center: Vector2i, ring: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if ring <= 0:
		return cells
	for dx: int in range(-ring, ring + 1):
		for dy: int in range(-ring, ring + 1):
			if maxi(abs(dx), abs(dy)) != ring:
				continue
			var cand: Vector2i = Vector2i(center.x + dx, center.y + dy)
			if SimConstantsScript.is_valid_grid_cell(cand):
				cells.append(cand)
	return cells


static func resolve_pass_target(
	pas: int,
	origin: Vector2,
	intended_target: Vector2,
	is_high_pass: bool,
	rng: RandomNumberGenerator,
	accuracy_bonus: float = 0.0,
	extreme_accuracy_cap: float = 1.0,
	dispersion_radius_delta: int = 0,
	under_tight_marking: bool = false
) -> PassResolution:
	var res: PassResolution = PassResolution.new()
	var d: float = origin.distance_to(intended_target)
	var base_acc: float = AttributeFormulasScript.pass_exact_accuracy(pas, d, is_high_pass)
	var base_rad: int = AttributeFormulasScript.pass_dispersion_radius(pas, d, is_high_pass)

	if base_rad == 0 and not under_tight_marking:
		res.exact_accuracy = 1.0
		res.dispersion_radius = 0
		res.target_pos = intended_target
		res.deviated = false
		res.ring_hit = 0
		return res

	var eff_acc: float = clampf(base_acc + accuracy_bonus, 0.0, 1.0)
	if base_rad == 0 and under_tight_marking:
		eff_acc = 0.75 if not is_high_pass else eff_acc
	if d > 10.0 + SimConstantsScript.EPSILON:
		eff_acc = minf(extreme_accuracy_cap, eff_acc)
	res.exact_accuracy = eff_acc

	if base_rad == 0 and under_tight_marking:
		res.dispersion_radius = 1
	elif dispersion_radius_delta < 0 and base_rad >= 2:
		res.dispersion_radius = maxi(1, base_rad + dispersion_radius_delta)
	elif dispersion_radius_delta > 0:
		res.dispersion_radius = base_rad + dispersion_radius_delta
	else:
		res.dispersion_radius = base_rad
	if under_tight_marking and base_rad > 0:
		res.dispersion_radius += 1

	var roll: float = rng.randf()
	if roll < res.exact_accuracy:
		res.target_pos = intended_target
		res.deviated = false
		res.ring_hit = 0
		return res

	var center_cell: Vector2i = Vector2i(
		clampi(int(round(intended_target.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X),
		clampi(int(round(intended_target.y)), SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
	)
	var chosen_ring: int = 1
	if res.dispersion_radius >= 3:
		var ring_roll: float = rng.randf()
		if ring_roll < 0.45:
			chosen_ring = 1
		elif ring_roll < 0.80:
			chosen_ring = 2
		else:
			chosen_ring = 3
	elif res.dispersion_radius >= 2:
		chosen_ring = 1 if rng.randf() < 0.65 else 2

	var candidates: Array[Vector2i] = get_ring_cells(center_cell, chosen_ring)
	if candidates.is_empty():
		candidates = get_ring_cells(center_cell, 1)
		chosen_ring = 1
	if candidates.is_empty():
		res.target_pos = Vector2(center_cell)
		res.deviated = true
		res.ring_hit = chosen_ring
		return res

	var pick_idx: int = rng.randi_range(0, candidates.size() - 1)
	res.target_pos = Vector2(candidates[pick_idx])
	res.deviated = true
	res.ring_hit = chosen_ring
	return res


# ------------------------------------------------------------------------------
# 2. Finishing Accuracy (FIN%) & Miss Trajectory
# ------------------------------------------------------------------------------
static func resolve_shot_aim(
	fin: int,
	origin: Vector2,
	aim_point: Vector2,
	rng: RandomNumberGenerator,
	fin_bonus: int = 0,
	fin_cap: int = 20
) -> ShotResolution:
	var res: ShotResolution = ShotResolution.new()
	res.distance = origin.distance_to(aim_point)
	var boosted_fin: int = mini(fin_cap, fin + fin_bonus)
	res.accuracy = AttributeFormulasScript.shot_accuracy(mini(SimConstantsScript.ATTR_MAX, boosted_fin), res.distance)
	res.effective_fin = AttributeFormulasScript.effective_fin(boosted_fin, res.distance)

	if rng.randf() < res.accuracy:
		res.on_target = true
		res.actual_target = aim_point
		return res

	res.on_target = false
	var go_top: bool = false
	if absf(aim_point.y - SimConstantsScript.CENTER_Y) <= SimConstantsScript.EPSILON:
		go_top = rng.randf() < 0.5
	else:
		go_top = aim_point.y < SimConstantsScript.CENTER_Y

	var offset: float = rng.randf_range(0.45, 1.45)
	var miss_y: float = (
		SimConstantsScript.GOAL_MIN_Y - offset
		if go_top
		else SimConstantsScript.GOAL_MAX_Y + offset
	)
	res.actual_target = Vector2(aim_point.x, miss_y)
	return res


# ------------------------------------------------------------------------------
# 3. Offside Rules (Start-of-Turn, Forward Pass, Rebound & Reset)
# ------------------------------------------------------------------------------
static func compute_offside_line(state: MatchStateScript, attacking_team: int) -> float:
	var defending_team: int = 1 - attacking_team
	var def_xs: Array[float] = []
	for p: PlayerStateScript in state.players:
		if p != null and p.team_id == defending_team:
			def_xs.append(p.position.x)

	if attacking_team == SimConstantsScript.TeamSide.LEFT:
		def_xs.sort()
		def_xs.reverse() # descending from right goal 22.5
		var pen_x: float = SimConstantsScript.MIDFIELD_X
		if def_xs.size() >= 2:
			pen_x = def_xs[1]
		elif def_xs.size() == 1:
			pen_x = def_xs[0]
		return maxf(SimConstantsScript.MIDFIELD_X, maxf(state.ball.position.x, pen_x))

	def_xs.sort() # ascending from left goal -0.5
	var pen_left_x: float = SimConstantsScript.MIDFIELD_X
	if def_xs.size() >= 2:
		pen_left_x = def_xs[1]
	elif def_xs.size() == 1:
		pen_left_x = def_xs[0]
	return minf(SimConstantsScript.MIDFIELD_X, minf(state.ball.position.x, pen_left_x))


static func evaluate_turn_start_offside(state: MatchStateScript) -> void:
	var eps: float = SimConstantsScript.EPSILON
	state.offside_line_left_x = compute_offside_line(state, SimConstantsScript.TeamSide.LEFT)
	state.offside_line_right_x = compute_offside_line(state, SimConstantsScript.TeamSide.RIGHT)

	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		if p.team_id == SimConstantsScript.TeamSide.LEFT:
			p.is_offside_flagged = (not p.has_ball) and (p.position.x > state.offside_line_left_x + eps)
		else:
			p.is_offside_flagged = (not p.has_ball) and (p.position.x < state.offside_line_right_x - eps)


static func is_forward_pass(attacking_team: int, origin: Vector2, target: Vector2) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	if attacking_team == SimConstantsScript.TeamSide.LEFT:
		return target.x > origin.x + eps
	return target.x < origin.x - eps


static func reset_offside(state: MatchStateScript) -> void:
	for p: PlayerStateScript in state.players:
		if p != null:
			p.is_offside_flagged = false


static func reset_offside_for_team(state: MatchStateScript, team_id: int) -> void:
	for p: PlayerStateScript in state.players:
		if p != null and p.team_id == team_id:
			p.is_offside_flagged = false


# ------------------------------------------------------------------------------
# 4. Set Pieces: Kickoff, Throw-in, Goal Kick, Corner, Timeout AFK & Clock
# ------------------------------------------------------------------------------
static func setup_kickoff(state: MatchStateScript, kickoff_team: int) -> void:
	state.current_set_piece = SimConstantsScript.SetPieceType.KICKOFF
	state.set_piece_team = kickoff_team
	state.set_piece_spot = SimConstantsScript.KICKOFF_POS

	var taker: PlayerStateScript = null
	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		p.has_ball = false
		p.is_offside_flagged = false
		p.velocity = Vector2.ZERO

		var preset: TeamPresetScript = state.preset_left if p.team_id == SimConstantsScript.TeamSide.LEFT else state.preset_right
		if preset != null and p.slot_index >= 0 and p.slot_index < preset.players.size():
			var pp: PlayerPresetScript = preset.players[p.slot_index]
			if pp != null:
				p.position = Vector2(pp.kickoff_position)
		else:
			if p.team_id == SimConstantsScript.TeamSide.LEFT:
				p.position.x = minf(p.position.x, float(SimConstantsScript.TEAM_LEFT_OWN_HALF_MAX_X))
			else:
				p.position.x = maxf(p.position.x, float(SimConstantsScript.TEAM_RIGHT_OWN_HALF_MIN_X))

		# Enforce opponent exclusion >= 2.0 from kickoff spot (11, 6)
		if p.team_id != kickoff_team and p.position.distance_to(SimConstantsScript.KICKOFF_POS) < SimConstantsScript.KICKOFF_OPPONENT_EXCLUSION_RADIUS - SimConstantsScript.EPSILON:
			if p.team_id == SimConstantsScript.TeamSide.LEFT:
				p.position.x = 9.0
			else:
				p.position.x = 13.0

		p.prev_position = p.position
		p.facing = Vector2.RIGHT if p.team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT
		p.is_gk_zone_active = p.is_goalkeeper()

		if p.team_id == kickoff_team and not p.is_goalkeeper():
			if p.position.distance_to(SimConstantsScript.KICKOFF_POS) <= SimConstantsScript.EPSILON:
				taker = p
			elif taker == null:
				taker = p

	if taker != null:
		taker.position = SimConstantsScript.KICKOFF_POS
		taker.prev_position = SimConstantsScript.KICKOFF_POS
		taker.has_ball = true
		state.ball.set_owned_by(taker.player_id, taker.team_id, taker.position)
	else:
		state.ball.set_loose_at(SimConstantsScript.KICKOFF_POS)


static func setup_throw_in(state: MatchStateScript, team_id: int, exit_point: Vector2) -> void:
	var throw_y: int = SimConstantsScript.GRID_MIN_Y if exit_point.y <= SimConstantsScript.CENTER_Y else SimConstantsScript.GRID_MAX_Y
	var throw_x: int = clampi(int(round(exit_point.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X)
	var throw_cell: Vector2i = Vector2i(throw_x, throw_y)
	var throw_pos: Vector2 = Vector2(throw_cell)

	state.current_set_piece = SimConstantsScript.SetPieceType.THROW_IN
	state.set_piece_team = team_id
	state.set_piece_spot = throw_pos

	var closest_ally: PlayerStateScript = null
	var best_dist: float = 1e9
	var occupied: Dictionary = {}

	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		p.has_ball = false
		p.is_offside_flagged = false
		p.velocity = Vector2.ZERO
		var c: Vector2i = Vector2i(
			clampi(int(round(p.position.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X),
			clampi(int(round(p.position.y)), SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
		)
		p.position = Vector2(c)
		p.prev_position = p.position
		occupied[c] = true
		if p.team_id == team_id and not p.is_goalkeeper():
			var d: float = p.position.distance_to(throw_pos)
			if d < best_dist:
				best_dist = d
				closest_ally = p

	if closest_ally != null:
		occupied.erase(Vector2i(closest_ally.position))
		closest_ally.position = throw_pos
		closest_ally.prev_position = throw_pos
		closest_ally.has_ball = true
		occupied[throw_cell] = true
		state.ball.set_owned_by(closest_ally.player_id, closest_ally.team_id, throw_pos)
	else:
		state.ball.set_loose_at(throw_pos)

	# Push any opponent inside <= 2.5 exclusion zone outside > 2.5
	for p: PlayerStateScript in state.players:
		if p == null or p.team_id == team_id:
			continue
		if p.position.distance_to(throw_pos) <= SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS + SimConstantsScript.EPSILON:
			var old_c: Vector2i = Vector2i(p.position)
			occupied.erase(old_c)
			var safe_c: Vector2i = _find_nearest_free_cell_outside_radius(throw_pos, old_c, SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS, occupied)
			p.position = Vector2(safe_c)
			p.prev_position = p.position
			occupied[safe_c] = true


static func setup_goal_kick(state: MatchStateScript, defending_team: int) -> void:
	var kick_cell: Vector2i = Vector2i(1, 6) if defending_team == SimConstantsScript.TeamSide.LEFT else Vector2i(21, 6)
	var kick_pos: Vector2 = Vector2(kick_cell)
	var def_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if defending_team == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT

	state.current_set_piece = SimConstantsScript.SetPieceType.GOAL_KICK
	state.set_piece_team = defending_team
	state.set_piece_spot = kick_pos

	var taker: PlayerStateScript = state.get_goalkeeper(defending_team)
	var occupied: Dictionary = {}
	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		p.has_ball = false
		p.is_offside_flagged = false
		p.velocity = Vector2.ZERO
		var c: Vector2i = Vector2i(
			clampi(int(round(p.position.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X),
			clampi(int(round(p.position.y)), SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
		)
		p.position = Vector2(c)
		p.prev_position = p.position
		occupied[c] = true
		if taker == null and p.team_id == defending_team:
			taker = p

	if taker != null:
		occupied.erase(Vector2i(taker.position))
		if occupied.has(kick_cell):
			# Move whoever is blocking kick_cell to a nearby free cell
			for p2: PlayerStateScript in state.players:
				if p2 != null and p2 != taker and Vector2i(p2.position) == kick_cell:
					var alt: Vector2i = _find_nearest_free_cell_outside_rect(kick_cell, Rect2(), occupied)
					p2.position = Vector2(alt)
					p2.prev_position = p2.position
					occupied[alt] = true
					break
		taker.position = kick_pos
		taker.prev_position = kick_pos
		taker.has_ball = true
		taker.is_gk_zone_active = taker.is_goalkeeper()
		occupied[kick_cell] = true
		state.ball.set_owned_by(taker.player_id, taker.team_id, kick_pos)
	else:
		state.ball.set_loose_at(kick_pos)

	# Automatically remove all opposing invaders inside the defending Penalty Area
	for opp: PlayerStateScript in state.players:
		if opp == null or opp.team_id == defending_team:
			continue
		if _is_point_in_rect(opp.position, def_pa):
			var old_c: Vector2i = Vector2i(opp.position)
			occupied.erase(old_c)
			var safe_c: Vector2i = _find_nearest_free_cell_outside_rect(old_c, def_pa, occupied)
			opp.position = Vector2(safe_c)
			opp.prev_position = opp.position
			occupied[safe_c] = true


static func setup_corner(state: MatchStateScript, attacking_team: int, corner_cell: Vector2i) -> void:
	var corner_pos: Vector2 = Vector2(corner_cell)
	var defending_team: int = 1 - attacking_team

	state.current_set_piece = SimConstantsScript.SetPieceType.CORNER
	state.set_piece_team = attacking_team
	state.set_piece_spot = corner_pos

	var atk_preset: TeamPresetScript = state.preset_left if attacking_team == SimConstantsScript.TeamSide.LEFT else state.preset_right
	var def_preset: TeamPresetScript = state.preset_left if defending_team == SimConstantsScript.TeamSide.LEFT else state.preset_right

	var occupied: Dictionary = {}
	var taker: PlayerStateScript = null

	# Position defending team first (respecting <= 2.5 exclusion zone)
	for p: PlayerStateScript in state.players:
		if p == null or p.team_id != defending_team:
			continue
		p.has_ball = false
		p.is_offside_flagged = false
		p.velocity = Vector2.ZERO
		var target_cell: Vector2i = Vector2i(p.position)
		if def_preset != null and p.slot_index >= 0 and p.slot_index < def_preset.players.size():
			var pp: PlayerPresetScript = def_preset.players[p.slot_index]
			if pp != null:
				target_cell = pp.corner_defense_position
				var canonical_corner: Vector2i = def_preset.get_effective_defensive_corner()
				if canonical_corner.y != corner_cell.y:
					target_cell = Vector2i(target_cell.x, SimConstantsScript.GRID_MAX_Y - target_cell.y)
		if Vector2(target_cell).distance_to(corner_pos) <= SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS + SimConstantsScript.EPSILON or occupied.has(target_cell):
			target_cell = _find_nearest_free_cell_outside_radius(corner_pos, target_cell, SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS, occupied)
		p.position = Vector2(target_cell)
		p.prev_position = p.position
		p.is_gk_zone_active = p.is_goalkeeper()
		occupied[target_cell] = true

	# Position attacking team
	for p: PlayerStateScript in state.players:
		if p == null or p.team_id != attacking_team:
			continue
		p.has_ball = false
		p.is_offside_flagged = false
		p.velocity = Vector2.ZERO
		var target_cell: Vector2i = Vector2i(p.position)
		if atk_preset != null and p.slot_index >= 0 and p.slot_index < atk_preset.players.size():
			var pp: PlayerPresetScript = atk_preset.players[p.slot_index]
			if pp != null:
				target_cell = pp.corner_attack_position
				if corner_cell.y == SimConstantsScript.GRID_MAX_Y:
					target_cell = Vector2i(target_cell.x, SimConstantsScript.GRID_MAX_Y - target_cell.y)
		if target_cell == corner_cell and not p.is_goalkeeper():
			taker = p
		elif occupied.has(target_cell):
			target_cell = _find_nearest_free_cell_outside_rect(target_cell, Rect2(), occupied)
		p.position = Vector2(target_cell)
		p.prev_position = p.position
		occupied[target_cell] = true
		if taker == null and not p.is_goalkeeper():
			taker = p

	if taker != null:
		occupied.erase(Vector2i(taker.position))
		taker.position = corner_pos
		taker.prev_position = corner_pos
		taker.has_ball = true
		occupied[corner_cell] = true
		state.ball.set_owned_by(taker.player_id, taker.team_id, corner_pos)
	else:
		state.ball.set_loose_at(corner_pos)


static func generate_timeout_set_piece_order(state: MatchStateScript, team_id: int) -> TurnOrdersScript:
	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = team_id
	orders.turn_number = state.turn_number

	if not state.ball.is_owned():
		return orders

	var taker: PlayerStateScript = state.get_player(state.ball.owner_id)
	if taker == null or taker.team_id != team_id:
		return orders

	var best_mate: PlayerStateScript = null
	var best_dist: float = 1e9
	for p: PlayerStateScript in state.players:
		if p == null or p.team_id != team_id or p.player_id == taker.player_id:
			continue
		var d: float = taker.position.distance_to(p.position)
		if d < best_dist:
			best_dist = d
			best_mate = p

	if best_mate != null:
		var po: PhaseOrderScript = PhaseOrderScript.new()
		po.action_type = SimConstantsScript.ActionType.PASS_LOW
		po.action_target = best_mate.position
		po.target_player_id = best_mate.player_id
		orders.set_phase1(taker.player_id, po)

	return orders


static func advance_half_or_match(state: MatchStateScript, turn_result: RefCounted) -> Dictionary:
	state.half_turn_count += 1
	var ended_in_corner: bool = false
	if turn_result != null:
		ended_in_corner = (int(turn_result.get("next_set_piece")) == SimConstantsScript.SetPieceType.CORNER)

	# In normal regulation halves, check half boundary
	if state.phase == SimConstantsScript.MatchPhase.FIRST_HALF or state.phase == SimConstantsScript.MatchPhase.SECOND_HALF:
		if state.half_turn_count >= state.turns_per_half:
			# Max 1 extra turn if last turn ends in a Corner
			if ended_in_corner and not state.extra_corner_turn_granted:
				state.extra_corner_turn_granted = true
				return {"half_ended": false, "match_ended": false, "extra_corner_granted": true}

			state.extra_corner_turn_granted = false
			if state.phase == SimConstantsScript.MatchPhase.FIRST_HALF:
				state.half = 2
				state.half_turn_count = 0
				state.phase = SimConstantsScript.MatchPhase.SECOND_HALF
				state.reset_all_cooldowns()
				setup_kickoff(state, 1 - state.kickoff_team_first_half)
				return {"half_ended": true, "match_ended": false, "extra_corner_granted": false}

			# End of Second Half
			if state.score_left != state.score_right:
				state.phase = SimConstantsScript.MatchPhase.FINISHED
				state.winner_team = (
					SimConstantsScript.TeamSide.LEFT
					if state.score_left > state.score_right
					else SimConstantsScript.TeamSide.RIGHT
				)
				return {"half_ended": true, "match_ended": true, "extra_corner_granted": false}

			return {"half_ended": true, "match_ended": false, "tied": true, "extra_corner_granted": false}

	return {"half_ended": false, "match_ended": false, "extra_corner_granted": false}


# ------------------------------------------------------------------------------
# Private Helpers
# ------------------------------------------------------------------------------
static func _is_point_in_rect(pos: Vector2, rect: Rect2) -> bool:
	if rect.size == Vector2.ZERO:
		return false
	var eps: float = SimConstantsScript.EPSILON
	return (
		pos.x >= rect.position.x - eps
		and pos.x <= rect.end.x + eps
		and pos.y >= rect.position.y - eps
		and pos.y <= rect.end.y + eps
	)


static func _find_nearest_free_cell_outside_radius(
	origin: Vector2,
	from_cell: Vector2i,
	min_radius: float,
	occupied: Dictionary
) -> Vector2i:
	var best_cell: Vector2i = from_cell
	var best_dist_sq: int = 1000000
	var eps: float = SimConstantsScript.EPSILON

	for x: int in range(SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X + 1):
		for y: int in range(SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y + 1):
			var c: Vector2i = Vector2i(x, y)
			if occupied.has(c):
				continue
			if Vector2(c).distance_to(origin) <= min_radius + eps:
				continue
			var dx: int = x - from_cell.x
			var dy: int = y - from_cell.y
			var d_sq: int = dx * dx + dy * dy
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_cell = c
	return best_cell


static func _find_nearest_free_cell_outside_rect(
	from_cell: Vector2i,
	excluded_rect: Rect2,
	occupied: Dictionary
) -> Vector2i:
	var best_cell: Vector2i = from_cell
	var best_dist_sq: int = 1000000

	for x: int in range(SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X + 1):
		for y: int in range(SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y + 1):
			var c: Vector2i = Vector2i(x, y)
			if occupied.has(c):
				continue
			if _is_point_in_rect(Vector2(c), excluded_rect):
				continue
			var dx: int = x - from_cell.x
			var dy: int = y - from_cell.y
			var d_sq: int = dx * dx + dy * dy
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_cell = c
	return best_cell
