class_name BotPossessionTikiTaka
extends "res://bots/bot_base.gd"

const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")

## Perfil 2: Bot Posse / Tiki-Taka
## Prioriza triangulações curtas dentro do alcance confortável PAS,
## saída rápida com Reposição Relâmpago, Toca e Passa, Domínio Orientado, Trivela e Voleio/Chute Colocado.


func _init() -> void:
	profile_id = PROFILE_POSSESSION_TIKI_TAKA
	display_name = "Posse / Tiki-Taka"


func build_default_preset(team_side: int) -> TeamPresetScript:
	# Costs: GK 28 + 30(sk) = 58 | Outfielders 5*26=130 + 120(sk) = 250 -> Total 308 <= 310 pts!
	var skills_by_slot: Array = [
		["reposicao_relampago", "ponte"],            # 12 + 18 = 30
		["toca_e_passa", "passe_de_trivela"],        # 14 + 15 = 29
		["dominio_orientado", "toca_e_passa"],       # 12 + 14 = 26
		["parede_pivo", "corte_seco"],               # 10 + 15 = 25
		["chute_colocado", "dominio_orientado"],     # 18 + 12 = 30
		["voleio"],                                  # 14 -> total 154... let's trim: 30+29+26+25+18+14 = 142 -> 300!
	]
	skills_by_slot[4] = ["chute_colocado"]           # 18 -> Total = 28+30 + 130 + 112 = 300 <= 310 pts!
	return _build_base_team_preset(
		team_side,
		"Posse Tiki-Taka",
		{"mov": 6, "alc": 6, "fir": 6, "pas": 6, "pot": 2, "fis": 2},
		{"mov": 6, "pas": 7, "pot": 4, "fin": 4, "dri": 2, "def": 1, "fis": 2},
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
	var carrier: PlayerStateScript = state.get_player(state.ball.owner_id) if state.ball.is_owned() else null
	var salt: int = state.turn_number + team_id * 3

	var short_mate: PlayerStateScript = null
	if carrier != null and carrier.team_id == team_id:
		var best_score: float = -1e9
		var ground_max: float = AttributeFormulasScript.max_ground_pass_distance(carrier.pot)
		for m: PlayerStateScript in mates:
			if m.player_id == carrier.player_id or m.is_goalkeeper():
				continue
			var d_pass: float = carrier.position.distance_to(m.position)
			if d_pass > minf(9.0, ground_max):
				continue
			var d_goal: float = m.position.distance_to(Vector2(goal_x, 6.0))
			var score: float = -d_goal + (1.5 if d_pass <= 7.0 else 0.0) + (2.0 if m.is_skill_available("voleio", state.turn_number) else 0.0)
			if score > best_score:
				best_score = score
				short_mate = m

	for p: PlayerStateScript in mates:
		if p.is_goalkeeper():
			var gk_home_x: float = 1.2 if team_id == SimConstantsScript.TeamSide.LEFT else 20.8
			var gk_y: float = clampf(state.ball.position.y, 4.0, 8.0)
			var gk_p1: PhaseOrderScript = PhaseOrderScript.new()
			if p.has_ball and short_mate != null:
				gk_p1.action_type = SimConstantsScript.ActionType.PASS_LOW
				gk_p1.action_target = short_mate.position
				gk_p1.target_player_id = short_mate.player_id
				orders.set_phase1(p.player_id, gk_p1)
				continue
			var gk_step: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(gk_home_x, gk_y), p.get_mov_budget())
			if gk_step != p.position:
				gk_p1.waypoints.append(gk_step)
			if state.ball.position.distance_to(Vector2(own_goal_x, 6.0)) <= 12.0 and p.is_skill_available("ponte", state.turn_number):
				gk_p1.skill_id = "ponte"
			if not gk_p1.waypoints.is_empty() or not gk_p1.skill_id.is_empty():
				orders.set_phase1(p.player_id, gk_p1)

			if p.is_skill_available("reposicao_relampago", state.turn_number):
				var gk_pos_p2: Vector2 = gk_p1.get_end_position(p.position)
				var gk_ground_max: float = AttributeFormulasScript.max_ground_pass_distance(p.pot)
				var outlet: PlayerStateScript = null
				var best_out_d: float = INF
				for m_out: PlayerStateScript in mates:
					if m_out.player_id == p.player_id or m_out.is_goalkeeper():
						continue
					var d_out: float = gk_pos_p2.distance_to(m_out.position)
					if d_out <= gk_ground_max and d_out < best_out_d:
						best_out_d = d_out
						outlet = m_out
				if outlet != null:
					var gk_p2: PhaseOrderScript = PhaseOrderScript.new()
					gk_p2.action_type = SimConstantsScript.ActionType.PASS_LOW
					gk_p2.action_target = outlet.position
					gk_p2.target_player_id = outlet.player_id
					gk_p2.skill_id = "reposicao_relampago"
					orders.set_phase2(p.player_id, gk_p2)
			continue

		if p.has_ball:
			var p1: PhaseOrderScript = PhaseOrderScript.new()
			var aim_pt: Vector2 = Vector2(goal_x, 4.5 + float((salt + p.player_id) % 3) * 1.5)
			if p.position.distance_to(aim_pt) <= 8.5 and state.current_set_piece == SimConstantsScript.SetPieceType.NONE:
				var shot_step: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(p.position.x + attack_dir * 1.5, 6.0), p.get_mov_budget())
				var curve_side_val: int = 1 if (salt % 2 == 0) else -1
				if shot_step != p.position:
					p1.waypoints.append(shot_step)
					var p2_sh: PhaseOrderScript = PhaseOrderScript.new()
					p2_sh.phase_index = 2
					p2_sh.action_type = SimConstantsScript.ActionType.SHOOT
					p2_sh.action_target = aim_pt
					if p.is_skill_available("chute_colocado", state.turn_number):
						p2_sh.skill_id = "chute_colocado"
						p2_sh.skill_params = {"curve_side": curve_side_val}
					orders.set_phase2(p.player_id, p2_sh)
				else:
					p1.action_type = SimConstantsScript.ActionType.SHOOT
					p1.action_target = aim_pt
					if p.is_skill_available("chute_colocado", state.turn_number):
						p1.skill_id = "chute_colocado"
						p1.skill_params = {"curve_side": curve_side_val}
				orders.set_phase1(p.player_id, p1)
				continue

			if short_mate != null and (salt % 4 != 0 or state.current_set_piece != SimConstantsScript.SetPieceType.NONE):
				p1.action_type = SimConstantsScript.ActionType.PASS_LOW
				p1.action_target = short_mate.position
				p1.target_player_id = short_mate.player_id
				var p2_b: float = minf(2.0, p.get_mov_budget())
				if p.is_skill_available("toca_e_passa", state.turn_number):
					p1.skill_id = "toca_e_passa"
					p2_b = p.get_mov_budget() + 2.0
				elif p.is_skill_available("passe_de_trivela", state.turn_number) and short_mate.position.y >= 2.0 and short_mate.position.y <= 10.0:
					p1.skill_id = "passe_de_trivela"
					p1.skill_params = {"curve_side": 1 if p.position.y <= 6.0 else -1}
				elif p.is_skill_available("parede_pivo", state.turn_number):
					p1.skill_id = "parede_pivo"
				orders.set_phase1(p.player_id, p1)

				var p2_run: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(p.position.x + attack_dir * 3.0, clampf(p.position.y + (-1.0 if p.position.y > 6.0 else 1.0), 2.0, 10.0)), p2_b)
				if p2_run != p.position:
					var p2: PhaseOrderScript = PhaseOrderScript.new()
					p2.waypoints.append(p2_run)
					orders.set_phase2(p.player_id, p2)
			else:
				if p.is_skill_available("corte_seco", state.turn_number):
					p1.skill_id = "corte_seco"
				elif p.is_skill_available("parede_pivo", state.turn_number):
					p1.skill_id = "parede_pivo"
				var drib: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(goal_x, clampf(6.0 + float(p.slot_index - 3), 2.0, 10.0)), p.get_mov_budget())
				if drib != p.position:
					p1.waypoints.append(drib)
				if not p1.waypoints.is_empty() or not p1.skill_id.is_empty():
					orders.set_phase1(p.player_id, p1)
			continue

		if carrier != null and carrier.team_id == team_id:
			var po_m: PhaseOrderScript = PhaseOrderScript.new()
			if short_mate != null and short_mate.player_id == p.player_id:
				if short_mate.position.distance_to(Vector2(goal_x, 6.0)) <= 12.0 and p.is_skill_available("voleio", state.turn_number):
					po_m.action_type = SimConstantsScript.ActionType.SHOOT
					po_m.action_target = Vector2(goal_x, 4.6 if (salt % 2 == 0) else 7.4)
					po_m.skill_id = "voleio"
					orders.set_phase2(p.player_id, po_m)
					continue
				if p.is_skill_available("dominio_orientado", state.turn_number):
					var dom_exit: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(goal_x, clampf(p.position.y + (1.0 if p.slot_index % 2 == 0 else -1.0), 2.0, 10.0)), minf(2.5, p.get_mov_budget()))
					if dom_exit != p.position:
						po_m.waypoints.append(dom_exit)
						po_m.skill_id = "dominio_orientado"
						orders.set_phase2(p.player_id, po_m)
						continue
			var tri_x: float = clampf(carrier.position.x + attack_dir * (2.5 if p.slot_index >= 3 else -1.5), 2.0, 20.0)
			var tri_y: float = clampf(carrier.position.y + (2.5 if p.slot_index % 2 == 0 else -2.5), 1.5, 10.5)
			var tri_target: Vector2 = _dispersed_target(mates, p, Vector2(tri_x, tri_y))
			var tri_step: Vector2 = _find_safe_step(state, team_id, p.position, tri_target, p.get_mov_budget())
			if tri_step != p.position:
				po_m.waypoints.append(tri_step)
				orders.set_phase1(p.player_id, po_m)
			continue

		# Balanced midfield pressing when off-ball: each player holds a
		# slot-based zone around the ball instead of converging on one point.
		var zone_x: float = lerpf(own_goal_x, state.ball.position.x, 0.55) + float(p.slot_index - 3) * attack_dir * 1.5
		var zone_y: float = state.ball.position.y + float(p.slot_index - 3) * 1.6
		var zone_target: Vector2 = _dispersed_target(mates, p, Vector2(zone_x, zone_y))
		var def_pt: Vector2 = _find_safe_step(state, team_id, p.position, zone_target, p.get_mov_budget())
		if def_pt != p.position:
			var po_d: PhaseOrderScript = PhaseOrderScript.new()
			po_d.waypoints.append(def_pt)
			orders.set_phase1(p.player_id, po_d)

	return _sanitize_orders(state, orders)
