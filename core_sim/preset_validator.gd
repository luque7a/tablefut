class_name PresetValidator
extends RefCounted

## Server-authoritative & builder validator for TeamPreset (GDD v1.7 Sections 3, 6.1-6.4).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")

const ERR_NULL_PRESET: String = "ERR_NULL_PRESET"
const ERR_INVALID_TEAM_SIDE: String = "ERR_INVALID_TEAM_SIDE"
const ERR_INVALID_TEAM_SIZE: String = "ERR_INVALID_TEAM_SIZE"
const ERR_NULL_PLAYER: String = "ERR_NULL_PLAYER"
const ERR_INVALID_GK_COUNT: String = "ERR_INVALID_GK_COUNT"
const ERR_INVALID_OUTFIELD_COUNT: String = "ERR_INVALID_OUTFIELD_COUNT"
const ERR_ATTR_OUT_OF_RANGE: String = "ERR_ATTR_OUT_OF_RANGE"
const ERR_WRONG_ROLE_ATTRIBUTE: String = "ERR_WRONG_ROLE_ATTRIBUTE"
const ERR_TOO_MANY_LEGENDARY_ATTRS: String = "ERR_TOO_MANY_LEGENDARY_ATTRS"
const ERR_TOO_MANY_SKILLS_PER_PLAYER: String = "ERR_TOO_MANY_SKILLS_PER_PLAYER"
const ERR_UNKNOWN_SKILL: String = "ERR_UNKNOWN_SKILL"
const ERR_DUPLICATE_SKILL_ON_PLAYER: String = "ERR_DUPLICATE_SKILL_ON_PLAYER"
const ERR_WRONG_SKILL_SLOT: String = "ERR_WRONG_SKILL_SLOT"
const ERR_SKILL_TEAM_LIMIT_EXCEEDED: String = "ERR_SKILL_TEAM_LIMIT_EXCEEDED"
const ERR_PLAYER_COST_EXCEEDED: String = "ERR_PLAYER_COST_EXCEEDED"
const ERR_SALARY_CAP_EXCEEDED: String = "ERR_SALARY_CAP_EXCEEDED"
const ERR_POSITION_OUT_OF_BOUNDS: String = "ERR_POSITION_OUT_OF_BOUNDS"
const ERR_DUPLICATE_FORMATION_CELL: String = "ERR_DUPLICATE_FORMATION_CELL"
const ERR_FORMATION_NOT_IN_OWN_HALF: String = "ERR_FORMATION_NOT_IN_OWN_HALF"
const ERR_GK_AT_KICKOFF_SPOT: String = "ERR_GK_AT_KICKOFF_SPOT"
const ERR_MULTIPLE_KICKOFF_TAKERS: String = "ERR_MULTIPLE_KICKOFF_TAKERS"
const ERR_KICKOFF_ATTACK_MISSING_TAKER: String = "ERR_KICKOFF_ATTACK_MISSING_TAKER"
const ERR_DUPLICATE_KICKOFF_ATTACK_CELL: String = "ERR_DUPLICATE_KICKOFF_ATTACK_CELL"
const ERR_DUPLICATE_KICKOFF_DEFENSE_CELL: String = "ERR_DUPLICATE_KICKOFF_DEFENSE_CELL"
const ERR_KICKOFF_DEFENSE_EXCLUSION_ZONE: String = "ERR_KICKOFF_DEFENSE_EXCLUSION_ZONE"
const ERR_INVALID_DEFENSIVE_CORNER: String = "ERR_INVALID_DEFENSIVE_CORNER"
const ERR_CORNER_DEFENSE_OUT_OF_BOUNDS: String = "ERR_CORNER_DEFENSE_OUT_OF_BOUNDS"
const ERR_DUPLICATE_CORNER_DEFENSE_CELL: String = "ERR_DUPLICATE_CORNER_DEFENSE_CELL"
const ERR_CORNER_DEFENSE_EXCLUSION_ZONE: String = "ERR_CORNER_DEFENSE_EXCLUSION_ZONE"
const ERR_CORNER_ATTACK_OUT_OF_BOUNDS: String = "ERR_CORNER_ATTACK_OUT_OF_BOUNDS"
const ERR_DUPLICATE_CORNER_ATTACK_CELL: String = "ERR_DUPLICATE_CORNER_ATTACK_CELL"


class ValidationResult:
	extends RefCounted

	var is_valid: bool = true
	var errors: Array[String] = []
	var error_codes: Array[String] = []
	var total_cost: int = 0
	var player_costs: Array[int] = []

	func add_error(code: String, message: String) -> void:
		is_valid = false
		error_codes.append(code)
		errors.append("[%s] %s" % [code, message])

	func has_error_code(code: String) -> bool:
		return error_codes.has(code)


static func attribute_cost(level: int) -> int:
	if level <= 0:
		return 0
	var cost: int = 0
	var tier1: int = mini(level, 8)
	cost += tier1 * 1
	if level > 8:
		var tier2: int = mini(level, 13) - 8
		cost += tier2 * 2
	if level > 13:
		var tier3: int = mini(level, 17) - 13
		cost += tier3 * 3
	if level > 17:
		var tier4: int = mini(level, 20) - 17
		cost += tier4 * 5
	return cost


static func attribute_step_cost(current_level: int) -> int:
	if current_level < 0 or current_level >= SimConstantsScript.ATTR_MAX:
		return 0
	if current_level < 8:
		return 1
	if current_level < 13:
		return 2
	if current_level < 17:
		return 3
	return 5


static func attribute_tier_label(level: int) -> String:
	if level <= 0:
		return "Piso"
	if level <= 8:
		return "Básico"
	if level <= 13:
		return "Especialista"
	if level <= 17:
		return "Elite"
	return "Lendário"


static func count_legendary_attributes(player: PlayerPresetScript) -> int:
	if player == null:
		return 0
	var count: int = 0
	var attrs: Dictionary = player.get_active_attributes()
	for attr_val: Variant in attrs.values():
		if int(attr_val) >= SimConstantsScript.LEGENDARY_ATTR_MIN:
			count += 1
	return count


static func get_team_skill_counts(preset: TeamPresetScript) -> Dictionary:
	var counts: Dictionary = {}
	if preset == null:
		return counts
	for p: PlayerPresetScript in preset.players:
		if p == null:
			continue
		for skill_id: String in p.skills:
			counts[skill_id] = int(counts.get(skill_id, 0)) + 1
	return counts


static func validate_formation_cell(
	preset: TeamPresetScript,
	player_idx: int,
	mode: String,
	cell: Vector2i
) -> Dictionary:
	if preset == null:
		return {"ok": false, "error_code": ERR_NULL_PRESET, "error": "Preset nulo."}
	if player_idx < 0 or player_idx >= preset.players.size():
		return {"ok": false, "error_code": ERR_NULL_PLAYER, "error": "Índice de atleta inválido."}

	if not SimConstantsScript.is_valid_grid_cell(cell):
		var oob_code: String = ERR_POSITION_OUT_OF_BOUNDS
		if mode == "corner_attack":
			oob_code = ERR_CORNER_ATTACK_OUT_OF_BOUNDS
		elif mode == "corner_defense":
			oob_code = ERR_CORNER_DEFENSE_OUT_OF_BOUNDS
		return {
			"ok": false,
			"error_code": oob_code,
			"error": "Célula %s fora dos limites do grid (23x13)." % [str(cell)],
		}

	if mode == "kickoff":
		if not is_in_own_half(cell, preset.team_side):
			return {
				"ok": false,
				"error_code": ERR_FORMATION_NOT_IN_OWN_HALF,
				"error": "Posição inicial %s deve estar na própria metade." % [str(cell)],
			}
	elif mode == "kickoff_attack":
		var actor: PlayerPresetScript = preset.players[player_idx]
		if cell == SimConstantsScript.KICKOFF_CELL:
			if actor != null and actor.is_goalkeeper():
				return {
					"ok": false,
					"error_code": ERR_GK_AT_KICKOFF_SPOT,
					"error": "Goleiro não pode ocupar a marca central (11,6) no Kickoff.",
				}
		elif not is_in_own_half(cell, preset.team_side):
			return {
				"ok": false,
				"error_code": ERR_FORMATION_NOT_IN_OWN_HALF,
				"error": "No Kickoff Com Bola, use sua metade ou a marca central (11,6).",
			}
	elif mode == "kickoff_defense":
		if not is_in_own_half(cell, preset.team_side):
			return {
				"ok": false,
				"error_code": ERR_FORMATION_NOT_IN_OWN_HALF,
				"error": "Posição %s deve estar na própria metade." % [str(cell)],
			}
		if is_in_kickoff_exclusion_zone(Vector2(cell)):
			return {
				"ok": false,
				"error_code": ERR_KICKOFF_DEFENSE_EXCLUSION_ZONE,
				"error": "Bloqueado: %s está dentro do círculo central (< 2,0 casas de (11,6))." % [str(cell)],
			}
	elif mode == "corner_defense":
		var def_corner: Vector2i = preset.get_effective_defensive_corner()
		if is_in_exclusion_zone(Vector2(cell), Vector2(def_corner)):
			return {
				"ok": false,
				"error_code": ERR_CORNER_DEFENSE_EXCLUSION_ZONE,
				"error": "Bloqueado: %s está dentro da zona de exclusão <= 2,5 casas de %s." % [
					str(cell),
					str(def_corner),
				],
			}

	for i: int in range(preset.players.size()):
		if i == player_idx:
			continue
		var other: PlayerPresetScript = preset.players[i]
		if other == null:
			continue
		var other_cell: Vector2i = other.kickoff_position
		if mode == "corner_attack":
			other_cell = other.corner_attack_position
		elif mode == "corner_defense":
			other_cell = other.corner_defense_position
		elif mode == "kickoff_attack":
			other_cell = other.kickoff_attack_position
		elif mode == "kickoff_defense":
			other_cell = other.kickoff_defense_position
		if other_cell == cell:
			var dup_code: String = ERR_DUPLICATE_FORMATION_CELL
			if mode == "corner_attack":
				dup_code = ERR_DUPLICATE_CORNER_ATTACK_CELL
			elif mode == "corner_defense":
				dup_code = ERR_DUPLICATE_CORNER_DEFENSE_CELL
			elif mode == "kickoff_attack":
				dup_code = ERR_DUPLICATE_KICKOFF_ATTACK_CELL
			elif mode == "kickoff_defense":
				dup_code = ERR_DUPLICATE_KICKOFF_DEFENSE_CELL
			return {
				"ok": false,
				"error_code": dup_code,
				"error": "Célula %s já ocupada pelo atleta %d (%s)." % [str(cell), i, other.player_name],
			}

	return {"ok": true, "error_code": "", "error": ""}


static func calculate_player_cost(player: PlayerPresetScript) -> int:
	if player == null:
		return 0
	var total: int = 0
	var attrs: Dictionary = player.get_active_attributes()
	for attr_val: Variant in attrs.values():
		total += attribute_cost(int(attr_val))
	for skill_id: String in player.skills:
		var skill_cost: int = SimConstantsScript.get_skill_cost(skill_id)
		if skill_cost > 0:
			total += skill_cost
	return total


static func is_in_exclusion_zone(pos: Vector2, origin: Vector2) -> bool:
	return pos.distance_to(origin) <= SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS + SimConstantsScript.EPSILON


static func is_in_kickoff_exclusion_zone(pos: Vector2) -> bool:
	return pos.distance_to(SimConstantsScript.KICKOFF_POS) < SimConstantsScript.KICKOFF_OPPONENT_EXCLUSION_RADIUS - SimConstantsScript.EPSILON


static func is_in_own_half(cell: Vector2i, team_side: int) -> bool:
	if not SimConstantsScript.is_valid_grid_cell(cell):
		return false
	if team_side == SimConstantsScript.TeamSide.LEFT:
		return (
			cell.x >= SimConstantsScript.TEAM_LEFT_OWN_HALF_MIN_X
			and cell.x <= SimConstantsScript.TEAM_LEFT_OWN_HALF_MAX_X
		)
	if team_side == SimConstantsScript.TeamSide.RIGHT:
		return (
			cell.x >= SimConstantsScript.TEAM_RIGHT_OWN_HALF_MIN_X
			and cell.x <= SimConstantsScript.TEAM_RIGHT_OWN_HALF_MAX_X
		)
	return false


static func validate_corner_defense_positions(
	positions: Array[Vector2i],
	corner_cell: Vector2i
) -> ValidationResult:
	var result: ValidationResult = ValidationResult.new()
	var valid_corners: Array[Vector2i] = [
		SimConstantsScript.CORNER_TOP_LEFT,
		SimConstantsScript.CORNER_BOTTOM_LEFT,
		SimConstantsScript.CORNER_TOP_RIGHT,
		SimConstantsScript.CORNER_BOTTOM_RIGHT,
	]
	if not valid_corners.has(corner_cell):
		result.add_error(
			ERR_INVALID_DEFENSIVE_CORNER,
			"Invalid corner cell %s for defensive corner validation." % [str(corner_cell)]
		)
		return result

	var seen_cells: Dictionary = {}
	var corner_pos: Vector2 = Vector2(corner_cell)
	for i: int in range(positions.size()):
		var cell: Vector2i = positions[i]
		if not SimConstantsScript.is_valid_grid_cell(cell):
			result.add_error(
				ERR_CORNER_DEFENSE_OUT_OF_BOUNDS,
				"Defender %d corner defense cell %s is outside grid." % [i, str(cell)]
			)
		elif seen_cells.has(cell):
			result.add_error(
				ERR_DUPLICATE_CORNER_DEFENSE_CELL,
				"Defender %d duplicates corner defense cell %s." % [i, str(cell)]
			)
		else:
			seen_cells[cell] = true

		if is_in_exclusion_zone(Vector2(cell), corner_pos):
			result.add_error(
				ERR_CORNER_DEFENSE_EXCLUSION_ZONE,
				"Defender %d at %s violates <= 2.5 exclusion zone around corner %s." % [i, str(cell), str(corner_cell)]
			)

	return result


static func validate_preset(
	preset: TeamPresetScript,
	allow_kickoff_center_spot: bool = false
) -> ValidationResult:
	var result: ValidationResult = ValidationResult.new()
	if preset == null:
		result.add_error(ERR_NULL_PRESET, "TeamPreset cannot be null.")
		return result

	if (
		preset.team_side != SimConstantsScript.TeamSide.LEFT
		and preset.team_side != SimConstantsScript.TeamSide.RIGHT
	):
		result.add_error(ERR_INVALID_TEAM_SIDE, "Invalid team_side: %d." % preset.team_side)

	if preset.players.size() != SimConstantsScript.TEAM_SIZE:
		result.add_error(
			ERR_INVALID_TEAM_SIZE,
			"Team must contain exactly %d players, got %d." % [SimConstantsScript.TEAM_SIZE, preset.players.size()]
		)

	var gk_count: int = 0
	var outfield_count: int = 0
	var team_skill_counts: Dictionary = {}
	var formation_cells: Dictionary = {}
	var corner_attack_cells: Dictionary = {}
	var corner_defense_cells: Dictionary = {}
	var kickoff_spot_count: int = 0

	var defensive_corner: Vector2i = preset.get_effective_defensive_corner()
	var valid_defensive_corners: Array[Vector2i] = SimConstantsScript.get_defensive_corners(preset.team_side)
	var has_valid_def_corner: bool = valid_defensive_corners.has(defensive_corner)
	if not has_valid_def_corner:
		result.add_error(
			ERR_INVALID_DEFENSIVE_CORNER,
			"Defensive corner %s is not valid for team_side %d." % [str(defensive_corner), preset.team_side]
		)

	for idx: int in range(preset.players.size()):
		var p: PlayerPresetScript = preset.players[idx]
		if p == null:
			result.add_error(ERR_NULL_PLAYER, "Player slot %d is null." % idx)
			result.player_costs.append(0)
			continue

		if p.role == SimConstantsScript.PlayerRole.GOALKEEPER:
			gk_count += 1
		elif p.role == SimConstantsScript.PlayerRole.OUTFIELD:
			outfield_count += 1
		else:
			result.add_error(ERR_WRONG_ROLE_ATTRIBUTE, "Player %d has invalid role %d." % [idx, p.role])

		_validate_player_attributes(p, idx, result)
		_validate_player_skills(p, idx, team_skill_counts, result)

		var p_cost: int = calculate_player_cost(p)
		result.player_costs.append(p_cost)
		result.total_cost += p_cost
		if p_cost > SimConstantsScript.MAX_POINTS_PER_PLAYER:
			result.add_error(
				ERR_PLAYER_COST_EXCEEDED,
				"Player %d (%s) costs %d pts (max %d)." % [
					idx,
					p.player_name,
					p_cost,
					SimConstantsScript.MAX_POINTS_PER_PLAYER,
				]
			)

		# Initial Kickoff Formation Validation
		var k_pos: Vector2i = p.kickoff_position
		if not SimConstantsScript.is_valid_grid_cell(k_pos):
			result.add_error(
				ERR_POSITION_OUT_OF_BOUNDS,
				"Player %d kickoff position %s is out of grid bounds." % [idx, str(k_pos)]
			)
		else:
			if formation_cells.has(k_pos):
				result.add_error(
					ERR_DUPLICATE_FORMATION_CELL,
					"Player %d duplicates kickoff cell %s." % [idx, str(k_pos)]
				)
			else:
				formation_cells[k_pos] = true

			if k_pos == SimConstantsScript.KICKOFF_CELL and allow_kickoff_center_spot:
				kickoff_spot_count += 1
				if p.is_goalkeeper():
					result.add_error(
						ERR_GK_AT_KICKOFF_SPOT,
						"Goalkeeper cannot occupy kickoff spot %s." % [str(k_pos)]
					)
				if kickoff_spot_count > 1:
					result.add_error(
						ERR_MULTIPLE_KICKOFF_TAKERS,
						"Multiple players occupy kickoff spot %s." % [str(k_pos)]
					)
			elif not is_in_own_half(k_pos, preset.team_side):
				result.add_error(
					ERR_FORMATION_NOT_IN_OWN_HALF,
					"Player %d kickoff position %s is outside own half." % [idx, str(k_pos)]
				)

		# Corner Attack Preset Validation
		var ca_pos: Vector2i = p.corner_attack_position
		if not SimConstantsScript.is_valid_grid_cell(ca_pos):
			result.add_error(
				ERR_CORNER_ATTACK_OUT_OF_BOUNDS,
				"Player %d corner attack position %s is out of bounds." % [idx, str(ca_pos)]
			)
		elif corner_attack_cells.has(ca_pos):
			result.add_error(
				ERR_DUPLICATE_CORNER_ATTACK_CELL,
				"Player %d duplicates corner attack cell %s." % [idx, str(ca_pos)]
			)
		else:
			corner_attack_cells[ca_pos] = true

		# Corner Defense Preset Validation + <= 2.5 Exclusion Zone
		var cd_pos: Vector2i = p.corner_defense_position
		if not SimConstantsScript.is_valid_grid_cell(cd_pos):
			result.add_error(
				ERR_CORNER_DEFENSE_OUT_OF_BOUNDS,
				"Player %d corner defense position %s is out of bounds." % [idx, str(cd_pos)]
			)
		elif corner_defense_cells.has(cd_pos):
			result.add_error(
				ERR_DUPLICATE_CORNER_DEFENSE_CELL,
				"Player %d duplicates corner defense cell %s." % [idx, str(cd_pos)]
			)
		else:
			corner_defense_cells[cd_pos] = true

		if has_valid_def_corner and is_in_exclusion_zone(Vector2(cd_pos), Vector2(defensive_corner)):
			result.add_error(
				ERR_CORNER_DEFENSE_EXCLUSION_ZONE,
				"Player %d corner defense position %s is inside <= 2.5 exclusion zone of %s." % [
					idx,
					str(cd_pos),
					str(defensive_corner),
				]
			)

	if gk_count != SimConstantsScript.GK_COUNT:
		result.add_error(
			ERR_INVALID_GK_COUNT,
			"Team must have exactly %d goalkeeper, got %d." % [SimConstantsScript.GK_COUNT, gk_count]
		)
	if outfield_count != SimConstantsScript.OUTFIELD_COUNT:
		result.add_error(
			ERR_INVALID_OUTFIELD_COUNT,
			"Team must have exactly %d outfield players, got %d." % [SimConstantsScript.OUTFIELD_COUNT, outfield_count]
		)

	if result.total_cost > SimConstantsScript.SALARY_CAP_TOTAL:
		result.add_error(
			ERR_SALARY_CAP_EXCEEDED,
			"Team total cost %d exceeds Salary Cap %d." % [result.total_cost, SimConstantsScript.SALARY_CAP_TOTAL]
		)

	# Dual Kickoff Validation (only when populated on preset)
	var has_ko_atk: bool = false
	var has_ko_def: bool = false
	for p_chk: PlayerPresetScript in preset.players:
		if p_chk != null:
			if p_chk.kickoff_attack_position != Vector2i(-1, -1):
				has_ko_atk = true
			if p_chk.kickoff_defense_position != Vector2i(-1, -1):
				has_ko_def = true

	if has_ko_atk:
		var atk_cells: Dictionary = {}
		var atk_takers: int = 0
		for i: int in range(preset.players.size()):
			var pa: PlayerPresetScript = preset.players[i]
			if pa == null:
				continue
			var ac: Vector2i = pa.kickoff_attack_position
			if not SimConstantsScript.is_valid_grid_cell(ac):
				result.add_error(ERR_POSITION_OUT_OF_BOUNDS, "Player %d kickoff_attack cell %s out of bounds." % [i, str(ac)])
			else:
				if atk_cells.has(ac):
					result.add_error(ERR_DUPLICATE_KICKOFF_ATTACK_CELL, "Player %d duplicates kickoff_attack cell %s." % [i, str(ac)])
				else:
					atk_cells[ac] = true
				if ac == SimConstantsScript.KICKOFF_CELL:
					atk_takers += 1
					if pa.is_goalkeeper():
						result.add_error(ERR_GK_AT_KICKOFF_SPOT, "Goalkeeper cannot occupy kickoff_attack center spot (11,6).")
					if atk_takers > 1:
						result.add_error(ERR_MULTIPLE_KICKOFF_TAKERS, "Multiple players occupy kickoff_attack center spot (11,6).")
				elif not is_in_own_half(ac, preset.team_side):
					result.add_error(ERR_FORMATION_NOT_IN_OWN_HALF, "Player %d kickoff_attack cell %s outside own half." % [i, str(ac)])
		if atk_takers == 0:
			result.add_error(ERR_KICKOFF_ATTACK_MISSING_TAKER, "Kickoff (Com Bola) requires 1 outfield player at (11,6).")

	if has_ko_def:
		var def_cells: Dictionary = {}
		for i: int in range(preset.players.size()):
			var pd: PlayerPresetScript = preset.players[i]
			if pd == null:
				continue
			var dc: Vector2i = pd.kickoff_defense_position
			if not SimConstantsScript.is_valid_grid_cell(dc):
				result.add_error(ERR_POSITION_OUT_OF_BOUNDS, "Player %d kickoff_defense cell %s out of bounds." % [i, str(dc)])
			else:
				if def_cells.has(dc):
					result.add_error(ERR_DUPLICATE_KICKOFF_DEFENSE_CELL, "Player %d duplicates kickoff_defense cell %s." % [i, str(dc)])
				else:
					def_cells[dc] = true
				if not is_in_own_half(dc, preset.team_side):
					result.add_error(ERR_FORMATION_NOT_IN_OWN_HALF, "Player %d kickoff_defense cell %s outside own half." % [i, str(dc)])
				if is_in_kickoff_exclusion_zone(Vector2(dc)):
					result.add_error(ERR_KICKOFF_DEFENSE_EXCLUSION_ZONE, "Player %d kickoff_defense cell %s inside central circle (<2.0)." % [i, str(dc)])

	return result


static func _validate_player_attributes(
	p: PlayerPresetScript,
	player_idx: int,
	result: ValidationResult
) -> void:
	var active_attrs: Dictionary = p.get_active_attributes()
	var legendary_count: int = 0

	for attr_name: Variant in active_attrs.keys():
		var val: int = int(active_attrs[attr_name])
		if val < SimConstantsScript.ATTR_MIN or val > SimConstantsScript.ATTR_MAX:
			result.add_error(
				ERR_ATTR_OUT_OF_RANGE,
				"Player %d attribute '%s' = %d is outside [%d, %d]." % [
					player_idx,
					str(attr_name),
					val,
					SimConstantsScript.ATTR_MIN,
					SimConstantsScript.ATTR_MAX,
				]
			)
		elif val >= SimConstantsScript.LEGENDARY_ATTR_MIN:
			legendary_count += 1

	if p.is_goalkeeper():
		if p.fin != 0 or p.dri != 0 or p.def != 0:
			result.add_error(
				ERR_WRONG_ROLE_ATTRIBUTE,
				"Goalkeeper %d cannot invest in outfield attributes (fin=%d, dri=%d, def=%d)." % [
					player_idx,
					p.fin,
					p.dri,
					p.def,
				]
			)
	else:
		if p.alc != 0 or p.fir != 0:
			result.add_error(
				ERR_WRONG_ROLE_ATTRIBUTE,
				"Outfield player %d cannot invest in GK attributes (alc=%d, fir=%d)." % [
					player_idx,
					p.alc,
					p.fir,
				]
			)

	if legendary_count > SimConstantsScript.MAX_LEGENDARY_ATTRS_PER_PLAYER:
		result.add_error(
			ERR_TOO_MANY_LEGENDARY_ATTRS,
			"Player %d has %d legendary attributes (18-20), max allowed is %d." % [
				player_idx,
				legendary_count,
				SimConstantsScript.MAX_LEGENDARY_ATTRS_PER_PLAYER,
			]
		)


static func _validate_player_skills(
	p: PlayerPresetScript,
	player_idx: int,
	team_skill_counts: Dictionary,
	result: ValidationResult
) -> void:
	if p.skills.size() > SimConstantsScript.MAX_SKILLS_PER_PLAYER:
		result.add_error(
			ERR_TOO_MANY_SKILLS_PER_PLAYER,
			"Player %d has %d skills, max allowed is %d." % [
				player_idx,
				p.skills.size(),
				SimConstantsScript.MAX_SKILLS_PER_PLAYER,
			]
		)

	var player_seen_skills: Dictionary = {}
	for skill_id: String in p.skills:
		if not SimConstantsScript.is_valid_skill(skill_id):
			result.add_error(
				ERR_UNKNOWN_SKILL,
				"Player %d has unknown skill '%s'." % [player_idx, skill_id]
			)
			continue

		if player_seen_skills.has(skill_id):
			result.add_error(
				ERR_DUPLICATE_SKILL_ON_PLAYER,
				"Player %d equips duplicate skill '%s'." % [player_idx, skill_id]
			)
		else:
			player_seen_skills[skill_id] = true

		var required_role: int = SimConstantsScript.get_skill_role(skill_id)
		if required_role != p.role:
			result.add_error(
				ERR_WRONG_SKILL_SLOT,
				"Player %d (role %d) cannot equip skill '%s' (requires role %d)." % [
					player_idx,
					p.role,
					skill_id,
					required_role,
				]
			)

		var current_count: int = int(team_skill_counts.get(skill_id, 0)) + 1
		team_skill_counts[skill_id] = current_count
		if current_count > SimConstantsScript.MAX_SKILL_COPIES_PER_TEAM:
			result.add_error(
				ERR_SKILL_TEAM_LIMIT_EXCEEDED,
				"Skill '%s' equipped %d times on team (max %d)." % [
					skill_id,
					current_count,
					SimConstantsScript.MAX_SKILL_COPIES_PER_TEAM,
				]
			)
