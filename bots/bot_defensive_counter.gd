class_name BotDefensiveCounter
extends "res://bots/bot_base.gd"

const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")

## Perfil 1: Bot Defensivo / Contra-ataque
## Bloco baixo compacto, reatividade defensiva (Antecipação / Marcação Cerrada / Bote Limpo / Ponte)
## e transição vertical rápida após recuperar a posse (Lançamento Teleguiado / Cirúrgico / Arrancada).


func _init() -> void:
	profile_id = PROFILE_DEFENSIVE_COUNTER
	display_name = "Defensivo / Contra-ataque"


func build_default_preset(team_side: int) -> TeamPresetScript:
	# Costs: GK 28 + 30(sk) = 58 | Outfielders 5*26=130 + 119(sk) = 249 -> Total 307 <= 310 pts!
	var skills_by_slot: Array = [
		["ponte", "lancamento_teleguiado"],        # 18 + 12 = 30
		["antecipacao", "marcacao_cerrada"],       # 15 + 12 = 27
		["bote_limpo", "parede_pivo"],             # 12 + 10 = 22
		["lancamento_cirurgico", "passe_em_profundidade"], # 15 + 12 = 27
		["arrancada", "bombeta"],                  # 12 + 12 = 24
		["cavadinha"],                             # 15
	]
	return _build_base_team_preset(
		team_side,
		"Defensivo Contra-Ataque",
		{"mov": 6, "alc": 6, "fir": 6, "pas": 4, "pot": 4, "fis": 2},
		{"mov": 6, "pas": 5, "pot": 5, "fin": 4, "dri": 2, "def": 2, "fis": 2},
		skills_by_slot
	)


func generate_orders(state: MatchStateScript, team_id: int) -> TurnOrdersScript:
	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = team_id
	orders.turn_number = state.turn_number

	var goal_x: float = SimConstantsScript.GOAL_RIGHT_X if team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_LEFT_X
	var own_goal_x: float = SimConstantsScript.GOAL_LEFT_X if team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_RIGHT_X
	var attack_dir: float = 1.0 if team_id == SimConstantsScript.TeamSide.LEFT else -1.0
	var mates: Array[PlayerStateScript] = state.get_team_players(team_id)
	var opps: Array[PlayerStateScript] = state.get_team_players(1 - team_id)
	var is_set_piece_any: bool = (state.current_set_piece != SimConstantsScript.SetPieceType.NONE)
	var carrier: PlayerStateScript = state.get_player(state.ball.owner_id) if state.ball.is_owned() else null
	var salt: int = state.turn_number + team_id * 5

	var fast_break_target: PlayerStateScript = null
	if carrier != null and carrier.team_id == team_id:
		var best_score: float = -1e9
		var ground_max: float = AttributeFormulasScript.max_ground_pass_distance(carrier.pot)
		var high_max: float = AttributeFormulasScript.max_high_pass_distance(carrier.pot)
		var has_high_skill: bool = carrier.is_skill_available("lancamento_cirurgico", state.turn_number) or carrier.is_skill_available("lancamento_teleguiado", state.turn_number)
		var limit: float = minf(14.0 if has_high_skill else 9.5, high_max)
		for m: PlayerStateScript in mates:
			if m.player_id == carrier.player_id or m.is_goalkeeper():
				continue
			var d_pass: float = carrier.position.distance_to(m.position)
			if d_pass > limit:
				continue
			var advance_score: float = (m.position.x - own_goal_x) * attack_dir + (1.0 if d_pass <= ground_max else 0.0)
			if advance_score > best_score:
				best_score = advance_score
				fast_break_target = m

	var used_antecipacao: bool = false
	var used_marcacao: bool = false

	for p: PlayerStateScript in mates:
		if p.is_goalkeeper():
			var gk_home_x: float = 1.0 if team_id == SimConstantsScript.TeamSide.LEFT else 21.0
			var gk_y: float = clampf(state.ball.position.y, 4.0, 8.0)
			var gk_p1: PhaseOrderScript = PhaseOrderScript.new()
			if p.has_ball and fast_break_target != null:
				var gk_d: float = p.position.distance_to(fast_break_target.position)
				var gk_ground_max: float = AttributeFormulasScript.max_ground_pass_distance(p.pot)
				gk_p1.action_type = SimConstantsScript.ActionType.PASS_HIGH if gk_d > gk_ground_max else SimConstantsScript.ActionType.PASS_LOW
				gk_p1.action_target = fast_break_target.position
				gk_p1.target_player_id = fast_break_target.player_id
				if p.is_skill_available("lancamento_teleguiado", state.turn_number) and SkillEngineScript.is_point_in_own_penalty_area(team_id, p.position):
					gk_p1.action_type = SimConstantsScript.ActionType.PASS_HIGH
					gk_p1.skill_id = "lancamento_teleguiado"
				orders.set_phase1(p.player_id, gk_p1)
			else:
				var gk_dest: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(gk_home_x, gk_y), p.get_mov_budget())
				if gk_dest != p.position:
					gk_p1.waypoints.append(gk_dest)
				if state.ball.position.distance_to(Vector2(own_goal_x, 6.0)) <= 13.0 and p.is_skill_available("ponte", state.turn_number):
					gk_p1.skill_id = "ponte"
				if not gk_p1.waypoints.is_empty() or not gk_p1.skill_id.is_empty():
					orders.set_phase1(p.player_id, gk_p1)
			continue

		if p.has_ball:
			var p1: PhaseOrderScript = PhaseOrderScript.new()
			var aim_pt: Vector2 = Vector2(goal_x, 4.8 + float((salt + p.player_id) % 3) * 1.2)
			if p.position.distance_to(aim_pt) <= 10.0 and not is_set_piece_any:
				if p.is_skill_available("bombeta", state.turn_number):
					p1.action_type = SimConstantsScript.ActionType.SHOOT
					p1.action_target = aim_pt
					p1.skill_id = "bombeta"
				elif p.is_skill_available("cavadinha", state.turn_number):
					var step_s: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(p.position.x + attack_dir * 1.5, 6.0), p.get_mov_budget())
					if step_s != p.position:
						p1.waypoints.append(step_s)
						var p2_sh: PhaseOrderScript = PhaseOrderScript.new()
						p2_sh.phase_index = 2
						p2_sh.action_type = SimConstantsScript.ActionType.SHOOT
						p2_sh.action_target = aim_pt
						p2_sh.skill_id = "cavadinha"
						orders.set_phase2(p.player_id, p2_sh)
					else:
						p1.action_type = SimConstantsScript.ActionType.SHOOT
						p1.action_target = aim_pt
						p1.skill_id = "cavadinha"
				else:
					p1.action_type = SimConstantsScript.ActionType.SHOOT
					p1.action_target = aim_pt
				orders.set_phase1(p.player_id, p1)
				continue

			if fast_break_target != null and (fast_break_target.position.x - p.position.x) * attack_dir > 0.5:
				var d_pass: float = p.position.distance_to(fast_break_target.position)
				var p_ground_max: float = AttributeFormulasScript.max_ground_pass_distance(p.pot)
				p1.action_type = SimConstantsScript.ActionType.PASS_HIGH if d_pass > p_ground_max else SimConstantsScript.ActionType.PASS_LOW
				p1.action_target = fast_break_target.position
				p1.target_player_id = fast_break_target.player_id
				if d_pass > 6.5 and p.is_skill_available("lancamento_cirurgico", state.turn_number):
					p1.action_type = SimConstantsScript.ActionType.PASS_HIGH
					p1.skill_id = "lancamento_cirurgico"
				elif d_pass <= p_ground_max and p.is_skill_available("passe_em_profundidade", state.turn_number):
					p1.skill_id = "passe_em_profundidade"
				elif p.is_skill_available("parede_pivo", state.turn_number):
					p1.skill_id = "parede_pivo"
				orders.set_phase1(p.player_id, p1)
			else:
				var budget_d: float = p.get_mov_budget()
				if p.is_skill_available("arrancada", state.turn_number):
					p1.skill_id = "arrancada"
					budget_d += 2.0
				elif p.is_skill_available("parede_pivo", state.turn_number):
					p1.skill_id = "parede_pivo"
				var step_d: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(goal_x, 6.0), budget_d)
				if step_d != p.position:
					p1.waypoints.append(step_d)
				if not p1.waypoints.is_empty() or not p1.skill_id.is_empty():
					orders.set_phase1(p.player_id, p1)
			continue

		if carrier != null and carrier.team_id == team_id:
			var po_m: PhaseOrderScript = PhaseOrderScript.new()
			var sup_b: float = p.get_mov_budget()
			if p.is_skill_available("arrancada", state.turn_number):
				po_m.skill_id = "arrancada"
				sup_b += 2.0
			var sup_x: float = clampf(p.position.x + attack_dir * 3.0, 2.0, 20.0)
			if p.slot_index <= 2:
				sup_x = clampf(lerpf(own_goal_x, carrier.position.x, 0.45), 2.0, 20.0)
			var sup_target: Vector2 = _dispersed_target(mates, p, Vector2(sup_x, clampf(p.position.y, 2.0, 10.0)))
			var sup_step: Vector2 = _find_safe_step(state, team_id, p.position, sup_target, sup_b)
			if sup_step != p.position:
				po_m.waypoints.append(sup_step)
				orders.set_phase1(p.player_id, po_m)
			continue

		# Low block defense
		var block_x: float = lerpf(own_goal_x, state.ball.position.x, 0.38 if p.slot_index <= 3 else 0.60)
		var block_pt: Vector2 = _dispersed_target(
			mates,
			p,
			Vector2(clampf(block_x, 1.5, 20.5), clampf(state.ball.position.y + float(p.slot_index - 3) * 1.2, 1.5, 10.5))
		)

		if (
			not used_antecipacao
			and not is_set_piece_any
			and carrier != null
			and carrier.team_id != team_id
			and p.is_skill_available("antecipacao", state.turn_number)
			and p.position.distance_to(carrier.position) <= 8.5
		):
			var lane_dir: Vector2 = (carrier.position - p.position).normalized()
			var seg_center: Vector2 = p.position + lane_dir * 0.4
			var perp: Vector2 = Vector2(-lane_dir.y, lane_dir.x)
			var seg_a: Vector2 = Vector2(clampf(seg_center.x - perp.x * 1.3, 0.5, 21.5), clampf(seg_center.y - perp.y * 1.3, 0.5, 11.5))
			var seg_b: Vector2 = Vector2(clampf(seg_center.x + perp.x * 1.3, 0.5, 21.5), clampf(seg_center.y + perp.y * 1.3, 0.5, 11.5))
			if seg_a.distance_to(seg_b) > 0.5 and p.position.distance_to(seg_a) <= p.get_mov_budget() and p.position.distance_to(seg_b) <= p.get_mov_budget():
				var po_ant: PhaseOrderScript = PhaseOrderScript.new()
				po_ant.skill_id = "antecipacao"
				po_ant.skill_params = {"seg_start": seg_a, "seg_end": seg_b}
				orders.set_phase1(p.player_id, po_ant)
				used_antecipacao = true
				continue

		var po_d: PhaseOrderScript = PhaseOrderScript.new()
		var def_b: float = p.get_mov_budget()
		if not is_set_piece_any and not used_marcacao and carrier != null and carrier.team_id != team_id and p.is_skill_available("marcacao_cerrada", state.turn_number):
			po_d.skill_id = "marcacao_cerrada"
			po_d.target_player_id = carrier.player_id
			po_d.skill_params = {"target_player_id": carrier.player_id}
			used_marcacao = true
		elif not is_set_piece_any and p.is_skill_available("bote_limpo", state.turn_number) and _find_nearest_opponent(p.position, opps) != null:
			po_d.skill_id = "bote_limpo"
		var step_def: Vector2 = _find_safe_step(state, team_id, p.position, block_pt, def_b)
		if step_def != p.position:
			po_d.waypoints.append(step_def)
		if not po_d.waypoints.is_empty() or not po_d.skill_id.is_empty():
			orders.set_phase1(p.player_id, po_d)

	return _sanitize_orders(state, orders)
