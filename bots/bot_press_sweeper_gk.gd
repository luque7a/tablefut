class_name BotPressSweeperGk
extends "res://bots/bot_base.gd"

const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")

## Perfil 3: Bot Pressão / Goleiro-Linha
## Marcação alta agressiva com Espelhamento, Jogo de Corpo, Bote Limpo, Carrinhos e
## saída corajosa do Goleiro fora da Grande Área com Saída de Líbero (+2 MOV, +5 DEF_GK).


func _init() -> void:
	profile_id = PROFILE_PRESS_SWEEPER_GK
	display_name = "Pressão / Goleiro-Linha"


func build_default_preset(team_side: int) -> TeamPresetScript:
	# Costs: GK 28 + 24(sk) = 52 | Outfielders 5*26=130 + 123(sk) = 253 -> Total 305 <= 310 pts!
	var skills_by_slot: Array = [
		["saida_de_libero", "lancamento_teleguiado"], # 12 + 12 = 24
		["espelhamento", "bote_limpo"],               # 15 + 12 = 27
		["jogo_de_corpo", "arrancada"],               # 12 + 12 = 24
		["espelhamento", "jogo_de_corpo"],            # 15 + 12 = 27
		["corte_seco", "arrancada"],                  # 15 + 12 = 27
		["bombeta"],                                  # 12 -> Total 141 sk + 158 attrs = 299... wait 305!
	]
	return _build_base_team_preset(
		team_side,
		"Pressão Goleiro-Linha",
		{"mov": 6, "alc": 6, "fir": 4, "pas": 4, "pot": 4, "fis": 4},
		{"mov": 7, "pas": 4, "pot": 4, "fin": 4, "dri": 2, "def": 3, "fis": 2},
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
	var salt: int = state.turn_number + team_id * 7

	for p: PlayerStateScript in mates:
		if p.is_goalkeeper():
			var gk_p1: PhaseOrderScript = PhaseOrderScript.new()
			if p.has_ball:
				var forward_mate: PlayerStateScript = null
				var best_adv: float = -1e9
				var gk_ground_max: float = AttributeFormulasScript.max_ground_pass_distance(p.pot)
				var gk_high_max: float = AttributeFormulasScript.max_high_pass_distance(p.pot)
				for m: PlayerStateScript in mates:
					if m.is_goalkeeper():
						continue
					var adv: float = (m.position.x - own_goal_x) * attack_dir
					if p.position.distance_to(m.position) <= minf(14.0, gk_high_max) and adv > best_adv:
						best_adv = adv
						forward_mate = m
				if forward_mate != null:
					var d_gk_fwd: float = p.position.distance_to(forward_mate.position)
					gk_p1.action_type = SimConstantsScript.ActionType.PASS_HIGH if d_gk_fwd > gk_ground_max else SimConstantsScript.ActionType.PASS_LOW
					gk_p1.action_target = forward_mate.position
					gk_p1.target_player_id = forward_mate.player_id
					if p.is_skill_available("lancamento_teleguiado", state.turn_number) and SkillEngineScript.is_point_in_own_penalty_area(team_id, p.position):
						gk_p1.action_type = SimConstantsScript.ActionType.PASS_HIGH
						gk_p1.skill_id = "lancamento_teleguiado"
					orders.set_phase1(p.player_id, gk_p1)
					continue

			var ball_dist_own: float = state.ball.position.distance_to(Vector2(own_goal_x, 6.0))
			if (
				not is_set_piece_any
				and (carrier == null or carrier.team_id != team_id)
				and ball_dist_own >= 3.2
				and ball_dist_own <= 9.5
				and p.is_skill_available("saida_de_libero", state.turn_number)
			):
				var rush_target: Vector2 = carrier.position if carrier != null else state.ball.position
				var lib_step: Vector2 = _find_safe_step(state, team_id, p.position, rush_target, p.get_mov_budget() + SkillEngineScript.SAIDA_LIBERO_MOV_BONUS)
				if lib_step != p.position:
					gk_p1.waypoints.append(lib_step)
					gk_p1.skill_id = "saida_de_libero"
					orders.set_phase1(p.player_id, gk_p1)
					continue

			var gk_home_x: float = 2.0 if team_id == SimConstantsScript.TeamSide.LEFT else 20.0
			var gk_dest: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(gk_home_x, clampf(state.ball.position.y, 4.0, 8.0)), p.get_mov_budget())
			if gk_dest != p.position:
				gk_p1.waypoints.append(gk_dest)
				orders.set_phase1(p.player_id, gk_p1)
			continue

		if p.has_ball:
			var p1: PhaseOrderScript = PhaseOrderScript.new()
			var aim_pt: Vector2 = Vector2(goal_x, 4.4 + float((salt + p.player_id) % 3) * 1.6)
			if p.position.distance_to(aim_pt) <= 10.5 and not is_set_piece_any:
				if p.is_skill_available("bombeta", state.turn_number):
					p1.action_type = SimConstantsScript.ActionType.SHOOT
					p1.action_target = aim_pt
					p1.skill_id = "bombeta"
				else:
					var sh_step: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(p.position.x + attack_dir * 2.0, 6.0), p.get_mov_budget())
					if sh_step != p.position:
						p1.waypoints.append(sh_step)
						var p2_sh: PhaseOrderScript = PhaseOrderScript.new()
						p2_sh.phase_index = 2
						p2_sh.action_type = SimConstantsScript.ActionType.SHOOT
						p2_sh.action_target = aim_pt
						orders.set_phase2(p.player_id, p2_sh)
					else:
						p1.action_type = SimConstantsScript.ActionType.SHOOT
						p1.action_target = aim_pt
				orders.set_phase1(p.player_id, p1)
				continue

			var mov_cap: float = p.get_mov_budget()
			if p.is_skill_available("corte_seco", state.turn_number):
				p1.skill_id = "corte_seco"
			elif p.is_skill_available("arrancada", state.turn_number):
				p1.skill_id = "arrancada"
				mov_cap += 2.0
			var drib_pt: Vector2 = _find_safe_step(state, team_id, p.position, Vector2(goal_x, 6.0), mov_cap)
			if drib_pt != p.position:
				p1.waypoints.append(drib_pt)
			if not p1.waypoints.is_empty() or not p1.skill_id.is_empty():
				orders.set_phase1(p.player_id, p1)
			continue

		if carrier != null and carrier.team_id == team_id:
			var po_m: PhaseOrderScript = PhaseOrderScript.new()
			var sup_b: float = p.get_mov_budget()
			if not is_set_piece_any and p.is_skill_available("jogo_de_corpo", state.turn_number):
				po_m.skill_id = "jogo_de_corpo"
			elif p.is_skill_available("arrancada", state.turn_number):
				po_m.skill_id = "arrancada"
				sup_b += 2.0
			var sup_target: Vector2 = _dispersed_target(
				mates,
				p,
				Vector2(clampf(p.position.x + attack_dir * 3.5, 2.0, 20.0), clampf(p.position.y + (1.0 if p.slot_index % 2 == 0 else -1.0), 1.5, 10.5))
			)
			var sup_pt: Vector2 = _find_safe_step(state, team_id, p.position, sup_target, sup_b)
			if sup_pt != p.position:
				po_m.waypoints.append(sup_pt)
			if not po_m.waypoints.is_empty() or not po_m.skill_id.is_empty():
				orders.set_phase1(p.player_id, po_m)
			continue

		# High press off-ball
		if (
			not is_set_piece_any
			and carrier != null
			and carrier.team_id != team_id
			and p.position.distance_to(carrier.position) <= SkillEngineScript.ESPELHAMENTO_MAX_INIT_DIST - 0.1
			and p.is_skill_available("espelhamento", state.turn_number)
		):
			var po_esp: PhaseOrderScript = PhaseOrderScript.new()
			po_esp.skill_id = "espelhamento"
			po_esp.target_player_id = carrier.player_id
			po_esp.skill_params = {"target_player_id": carrier.player_id}
			orders.set_phase1(p.player_id, po_esp)
			continue

		var press_base: Vector2 = carrier.position if (carrier != null and carrier.team_id != team_id) else state.ball.position
		# Only the single nearest field teammate presses the ball carrier;
		# the others hold a spread containment shape so the swarm does not
		# clump around the carrier.
		var presser: PlayerStateScript = p
		var presser_d: float = p.position.distance_to(press_base)
		for m: PlayerStateScript in mates:
			if m == null or m.is_goalkeeper():
				continue
			var md: float = m.position.distance_to(press_base)
			if md < presser_d:
				presser = m
				presser_d = md
		var press_target: Vector2
		if p.player_id == presser.player_id:
			press_target = press_base
		else:
			var contain_x: float = lerpf(own_goal_x, press_base.x, 0.55)
			press_target = _dispersed_target(mates, p, Vector2(contain_x, press_base.y + float(p.slot_index - 3) * 2.0))
		var nearest_opp: PlayerStateScript = _find_nearest_opponent(p.position, opps)
		var po_p: PhaseOrderScript = PhaseOrderScript.new()
		var press_b: float = p.get_mov_budget()
		if not is_set_piece_any and p.is_skill_available("bote_limpo", state.turn_number) and p.position.distance_to(press_target) <= 4.8:
			po_p.skill_id = "bote_limpo"
		elif not is_set_piece_any and nearest_opp != null and p.is_skill_available("jogo_de_corpo", state.turn_number):
			po_p.skill_id = "jogo_de_corpo"
		elif not is_set_piece_any and p.is_skill_available("arrancada", state.turn_number) and p.position.distance_to(press_target) > press_b + 0.5:
			po_p.skill_id = "arrancada"
			press_b += 2.0

		var press_step: Vector2 = _find_safe_step(state, team_id, p.position, press_target, press_b)
		if (
			po_p.skill_id.is_empty()
			and not is_set_piece_any
			and carrier != null
			and carrier.team_id != team_id
			and p.is_slide_tackle_available(state.turn_number)
			and p.position.distance_to(carrier.position) <= p.get_slide_tackle_distance() - 0.15
			and p.position.distance_to(carrier.position) >= 0.9
		):
			var slide_wp: Vector2 = Vector2(round(carrier.position.x), round(carrier.position.y))
			if slide_wp != p.position and slide_wp.distance_to(p.position) <= p.get_slide_tackle_distance() + SimConstantsScript.EPSILON and not _is_waypoint_forbidden_by_set_piece(state, team_id, slide_wp):
				po_p.waypoints.append(slide_wp)
				po_p.action_type = SimConstantsScript.ActionType.SLIDE_TACKLE
				po_p.action_target = slide_wp
				orders.set_phase1(p.player_id, po_p)
				continue

		if press_step != p.position:
			po_p.waypoints.append(press_step)
		if not po_p.waypoints.is_empty() or not po_p.skill_id.is_empty():
			orders.set_phase1(p.player_id, po_p)

	return _sanitize_orders(state, orders)
