extends SceneTree

## Headless Bot vs Bot comparative simulation across 3 scenarios (50 games each):
## 1. Baseline (No Skills)
## 2. Wave 1 (5 Attack & Finishing Skills)
## 3. Wave 1 + Wave 2 (10 Skills: Attack + Mobility & Playmaking)
## Execute via: godot --headless -s tests/sim_balance_wave2.gd

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const SkillHooksScript: GDScript = preload("res://core_sim/skill_hooks.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")

const NUM_GAMES: int = 50
const TURNS_PER_GAME: int = 16


func _initialize() -> void:
	print("=== Projeto Tabletop Soccer — Comparativo Bot vs Bot (Onda 1 + Onda 2) ===")
	print("Jogos por cenário: %d | Turnos por jogo: %d (%d turnos/cenário)" % [
		NUM_GAMES,
		TURNS_PER_GAME,
		NUM_GAMES * TURNS_PER_GAME,
	])

	var base_l: TeamPresetScript = _build_preset(SimConstantsScript.TeamSide.LEFT, 0)
	var base_r: TeamPresetScript = _build_preset(SimConstantsScript.TeamSide.RIGHT, 0)
	var w1_l: TeamPresetScript = _build_preset(SimConstantsScript.TeamSide.LEFT, 1)
	var w1_r: TeamPresetScript = _build_preset(SimConstantsScript.TeamSide.RIGHT, 1)
	var w2_l: TeamPresetScript = _build_preset(SimConstantsScript.TeamSide.LEFT, 2)
	var w2_r: TeamPresetScript = _build_preset(SimConstantsScript.TeamSide.RIGHT, 2)

	for p: TeamPresetScript in [base_l, base_r, w1_l, w1_r, w2_l, w2_r]:
		var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(p, false)
		if not val.is_valid:
			printerr("Preset inválido (%s): %s" % [p.preset_name, ", ".join(val.errors)])
			quit(1)
			return
		print("Preset '%s' validado: %d / %d pts" % [p.preset_name, val.total_cost, SimConstantsScript.SALARY_CAP_TOTAL])

	var res_base: Dictionary = _run_series(base_l, base_r, 0, SkillHooksScript.new())
	var res_w1: Dictionary = _run_series(w1_l, w1_r, 1, SkillEngineScript.new())
	var res_w2: Dictionary = _run_series(w2_l, w2_r, 2, SkillEngineScript.new())

	_print_report("1. Baseline (Sem Skills)", res_base)
	_print_report("2. Onda 1 (5 Skills Ataque)", res_w1)
	_print_report("3. Onda 1 + Onda 2 (10 Skills)", res_w2)

	var g0: float = float(res_base["goals_per_game"])
	var g1: float = float(res_w1["goals_per_game"])
	var g2: float = float(res_w2["goals_per_game"])
	print("--------------------------------------------------------")
	print("Gols/Jogo: %.3f (Base) -> %.3f (Onda 1) -> %.3f (Onda 1+2)" % [g0, g1, g2])
	print("Variação Onda 2 vs Base: %+.1f%% | Onda 2 vs Onda 1: %+.1f%%" % [
		((g2 - g0) / maxf(0.0001, g0)) * 100.0,
		((g2 - g1) / maxf(0.0001, g1)) * 100.0,
	])
	print("Usos por Skill (Onda 1+2): %s" % [JSON.stringify(res_w2["skill_uses"])])
	quit(0)


func _build_preset(team_side: int, wave_tier: int) -> TeamPresetScript:
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = "T%d_%s" % [wave_tier, "L" if team_side == 0 else "R"]
	team.club_name = team.preset_name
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

	# Wave 1 + Wave 2 skills cost: 74 + (12+15+15+12+14 = 68) = 142 pts total
	# Remaining attribute budget for Wave 2: 310 - 142 = 168 pts (e.g., GK 28 + 5 * 28 = 168 -> 310 pts!)
	for i: int in range(6):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = "P_%d_%d" % [team_side, i]
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		if i == 0:
			if wave_tier == 0:
				p.mov = 8; p.alc = 10; p.fir = 10; p.pas = 8; p.pot = 6; p.fis = 4 # 50 pts
			elif wave_tier == 1:
				p.mov = 8; p.alc = 8; p.fir = 8; p.pas = 8; p.pot = 4; p.fis = 4 # 40 pts
			else:
				p.mov = 6; p.alc = 6; p.fir = 6; p.pas = 4; p.pot = 4; p.fis = 2 # 28 pts
		else:
			if wave_tier == 0:
				p.mov = 10; p.pas = 10; p.pot = 8; p.fin = 8; p.dri = 4; p.def = 4; p.fis = 4 # 52 pts
			elif wave_tier == 1:
				p.mov = 8; p.pas = 8; p.pot = 6; p.fin = 8; p.dri = 3; p.def = 3; p.fis = 2 # 38 pts
			else:
				p.mov = 6; p.pas = 6; p.pot = 4; p.fin = 6; p.dri = 2; p.def = 2; p.fis = 2 # 28 pts
		p.kickoff_position = ko[i]
		p.corner_attack_position = ca[i]
		p.corner_defense_position = cd[i]
		team.players.append(p)

	if wave_tier >= 1:
		team.players[3].skills.append("corte_seco")     # 15
		team.players[4].skills.append("chute_colocado") # 18
		team.players[4].skills.append("voleio")         # 14
		team.players[5].skills.append("bombeta")        # 12
		team.players[5].skills.append("cavadinha")      # 15

	if wave_tier >= 2:
		team.players[1].skills.append("lancamento_cirurgico")  # 15
		team.players[1].skills.append("arrancada")             # 12
		team.players[2].skills.append("passe_de_trivela")      # 15
		team.players[2].skills.append("passe_em_profundidade") # 12
		team.players[3].skills.append("toca_e_passa")          # 14

	return team


func _run_series(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript,
	wave_tier: int,
	hooks: SkillHooksScript
) -> Dictionary:
	var total_goals: int = 0
	var total_shots: int = 0
	var total_passes: int = 0
	var total_interceptions: int = 0
	var total_turns: int = 0
	var left_wins: int = 0
	var right_wins: int = 0
	var draws: int = 0
	var skill_uses: Dictionary = {
		"voleio": 0, "chute_colocado": 0, "cavadinha": 0, "bombeta": 0, "corte_seco": 0,
		"arrancada": 0, "lancamento_cirurgico": 0, "passe_de_trivela": 0, "passe_em_profundidade": 0, "toca_e_passa": 0,
	}

	for game_idx: int in range(NUM_GAMES):
		var kickoff_side: int = game_idx % 2
		var state: MatchStateScript = MatchStateScript.create_from_presets(left_preset, right_preset, TURNS_PER_GAME, kickoff_side)
		MatchRulesScript.setup_kickoff(state, kickoff_side)

		for turn_idx: int in range(TURNS_PER_GAME):
			state.turn_seed = 810000 + game_idx * 100 + turn_idx
			var l_ord: TurnOrdersScript = _generate_bot_orders(state, SimConstantsScript.TeamSide.LEFT, wave_tier, turn_idx + game_idx)
			var r_ord: TurnOrdersScript = _generate_bot_orders(state, SimConstantsScript.TeamSide.RIGHT, wave_tier, turn_idx + game_idx + 7)
			var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, r_ord, true, null, hooks)
			if not res.valid:
				printerr("Bot ordem inválida: %s" % ", ".join(res.validation_errors))
				continue

			total_turns += 1
			for ev: CoreSimScript.SimEvent in res.events:
				if ev.event_type == "ball_launched":
					var act: int = int(ev.meta.get("action", -1))
					if act == SimConstantsScript.ActionType.SHOOT:
						total_shots += 1
					elif act == SimConstantsScript.ActionType.PASS_LOW or act == SimConstantsScript.ActionType.PASS_HIGH:
						total_passes += 1
				elif ev.event_type == "pass_intercepted":
					total_interceptions += 1
				elif ev.event_type == "skill_triggered" or ev.event_type == "skill_activated":
					var sk_id: String = str(ev.meta.get("skill_id", ""))
					if skill_uses.has(sk_id):
						skill_uses[sk_id] = int(skill_uses[sk_id]) + 1

			if res.ended_by_stoppage:
				if res.next_set_piece == SimConstantsScript.SetPieceType.KICKOFF:
					MatchRulesScript.setup_kickoff(state, res.next_set_piece_team)
				elif res.next_set_piece == SimConstantsScript.SetPieceType.GOAL_KICK:
					MatchRulesScript.setup_goal_kick(state, res.next_set_piece_team)
				elif res.next_set_piece == SimConstantsScript.SetPieceType.CORNER:
					MatchRulesScript.setup_corner(state, res.next_set_piece_team, Vector2i(res.next_set_piece_spot))
				elif res.next_set_piece == SimConstantsScript.SetPieceType.THROW_IN:
					MatchRulesScript.setup_throw_in(state, res.next_set_piece_team, res.next_set_piece_spot)
				else:
					MatchRulesScript.setup_kickoff(state, 1 - state.ball.last_touch_team_id if state.ball.last_touch_team_id >= 0 else SimConstantsScript.TeamSide.LEFT)

		total_goals += state.score_left + state.score_right
		if state.score_left > state.score_right:
			left_wins += 1
		elif state.score_right > state.score_left:
			right_wins += 1
		else:
			draws += 1

	return {
		"games": NUM_GAMES,
		"turns": total_turns,
		"goals": total_goals,
		"shots": total_shots,
		"passes": total_passes,
		"interceptions": total_interceptions,
		"goals_per_game": float(total_goals) / float(NUM_GAMES),
		"goals_per_turn": float(total_goals) / maxf(1.0, float(total_turns)),
		"shot_conversion_pct": (float(total_goals) / maxf(1.0, float(total_shots))) * 100.0,
		"left_wins": left_wins,
		"right_wins": right_wins,
		"draws": draws,
		"skill_uses": skill_uses,
	}


func _generate_bot_orders(
	state: MatchStateScript,
	team_id: int,
	wave_tier: int,
	salt: int
) -> TurnOrdersScript:
	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = team_id
	orders.turn_number = state.turn_number

	var goal_x: float = SimConstantsScript.GOAL_RIGHT_X if team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_LEFT_X
	var own_goal_x: float = SimConstantsScript.GOAL_LEFT_X if team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_RIGHT_X
	var attack_dir: float = 1.0 if team_id == SimConstantsScript.TeamSide.LEFT else -1.0
	var mates: Array[PlayerStateScript] = state.get_team_players(team_id)
	var is_set_piece_def: bool = (
		(state.current_set_piece == SimConstantsScript.SetPieceType.THROW_IN or state.current_set_piece == SimConstantsScript.SetPieceType.CORNER)
		and state.set_piece_team != team_id
	)
	var is_goal_kick_def: bool = (state.current_set_piece == SimConstantsScript.SetPieceType.GOAL_KICK and state.set_piece_team != team_id)
	var def_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if state.set_piece_team == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT

	var carrier: PlayerStateScript = state.get_player(state.ball.owner_id) if state.ball.is_owned() else null
	var max_pass_dist: float = 9.0
	if wave_tier >= 2 and carrier != null and carrier.team_id == team_id and carrier.is_skill_available("lancamento_cirurgico", state.turn_number):
		max_pass_dist = 13.0
	var pass_target_mate: PlayerStateScript = null
	if carrier != null and carrier.team_id == team_id:
		var best_score: float = -1e9
		for m: PlayerStateScript in mates:
			if m.player_id == carrier.player_id or m.is_goalkeeper():
				continue
			var d_pass: float = carrier.position.distance_to(m.position)
			if d_pass > max_pass_dist:
				continue
			var d_goal: float = m.position.distance_to(Vector2(goal_x, 6.0))
			var score: float = -d_goal + (2.5 if wave_tier >= 1 and m.is_skill_available("voleio", state.turn_number) else 0.0)
			if score > best_score:
				best_score = score
				pass_target_mate = m

	for p: PlayerStateScript in mates:
		if p.is_goalkeeper():
			var gk_target_y: float = clampf(state.ball.position.y, 4.0, 8.0)
			var gk_home_x: float = 1.0 if team_id == SimConstantsScript.TeamSide.LEFT else 21.0
			var gk_dest: Vector2 = _step_cell_toward(p.position, Vector2(gk_home_x, gk_target_y), p.get_mov_budget())
			if p.has_ball and pass_target_mate != null:
				var gk_po: PhaseOrderScript = PhaseOrderScript.new()
				gk_po.action_type = SimConstantsScript.ActionType.PASS_LOW
				gk_po.action_target = pass_target_mate.position
				gk_po.target_player_id = pass_target_mate.player_id
				orders.set_phase1(p.player_id, gk_po)
			elif gk_dest != p.position:
				var gk_mv: PhaseOrderScript = PhaseOrderScript.new()
				gk_mv.waypoints.append(gk_dest)
				orders.set_phase1(p.player_id, gk_mv)
			continue

		if p.has_ball:
			var aim_y: float = 4.6 + float((salt + p.player_id) % 3) * 1.4
			var aim_pt: Vector2 = Vector2(goal_x, aim_y)
			var dist_to_goal: float = p.position.distance_to(aim_pt)
			var p1: PhaseOrderScript = PhaseOrderScript.new()
			var p2: PhaseOrderScript = PhaseOrderScript.new()

			if state.current_set_piece == SimConstantsScript.SetPieceType.THROW_IN and state.set_piece_team == team_id:
				if pass_target_mate != null:
					p1.action_type = SimConstantsScript.ActionType.PASS_LOW
					p1.action_target = pass_target_mate.position
					p1.target_player_id = pass_target_mate.player_id
					orders.set_phase1(p.player_id, p1)
				continue

			if dist_to_goal <= 10.5:
				if wave_tier >= 1 and (salt % 2 == 0) and p.is_skill_available("bombeta", state.turn_number):
					p1.action_type = SimConstantsScript.ActionType.SHOOT
					p1.action_target = aim_pt
					p1.skill_id = "bombeta"
				else:
					var adv_x: float = clampf(p.position.x + attack_dir * minf(2.0, p.get_mov_budget()), 0.0, 22.0)
					var step_pt: Vector2 = Vector2(adv_x, clampf(round(lerpf(p.position.y, 6.0, 0.35)), 2.0, 10.0))
					if step_pt != p.position:
						p1.waypoints.append(step_pt)
					p1.action_type = SimConstantsScript.ActionType.SHOOT
					p1.action_target = aim_pt
					if wave_tier >= 1:
						if p.is_skill_available("cavadinha", state.turn_number):
							p1.skill_id = "cavadinha"
						elif p.is_skill_available("chute_colocado", state.turn_number):
							p1.skill_id = "chute_colocado"
							p1.skill_params = {"curve_side": 1 if (salt % 2 == 0) else -1}
						elif p.is_skill_available("bombeta", state.turn_number):
							p1.waypoints.clear()
							p1.skill_id = "bombeta"
				orders.set_phase1(p.player_id, p1)
				continue

			# Playmaking & mobility in Wave 2: pass forward with Lancamento Cirurgico / Trivela / Profundidade / Toca e Passa
			if pass_target_mate != null and (pass_target_mate.position.x - p.position.x) * attack_dir > 0.5:
				var d_pass: float = p.position.distance_to(pass_target_mate.position)
				p1.action_type = SimConstantsScript.ActionType.PASS_LOW
				p1.action_target = pass_target_mate.position
				p1.target_player_id = pass_target_mate.player_id
				var run_budget: float = minf(2.0, p.get_mov_budget())

				if wave_tier >= 2:
					if d_pass > 5.5 and p.is_skill_available("lancamento_cirurgico", state.turn_number):
						p1.action_type = SimConstantsScript.ActionType.PASS_HIGH
						p1.skill_id = "lancamento_cirurgico"
					elif p.is_skill_available("toca_e_passa", state.turn_number):
						p1.skill_id = "toca_e_passa"
						run_budget = p.get_mov_budget() + 2.0
					elif (salt % 2 == 0) and p.is_skill_available("passe_em_profundidade", state.turn_number):
						p1.skill_id = "passe_em_profundidade"
					elif p.is_skill_available("passe_de_trivela", state.turn_number) and pass_target_mate.position.y >= 2.0 and pass_target_mate.position.y <= 10.0:
						p1.skill_id = "passe_de_trivela"
						p1.skill_params = {"curve_side": 1 if p.position.y <= 6.0 else -1}
					elif p.is_skill_available("passe_em_profundidade", state.turn_number):
						p1.skill_id = "passe_em_profundidade"

				orders.set_phase1(p.player_id, p1)
				var run_pt: Vector2 = _step_cell_toward(p.position, Vector2(goal_x, p.position.y), run_budget)
				if run_pt != p.position:
					p2.waypoints.append(run_pt)
					orders.set_phase2(p.player_id, p2)
			else:
				var mov_cap: float = p.get_mov_budget()
				if wave_tier >= 1 and p.is_skill_available("corte_seco", state.turn_number):
					p1.skill_id = "corte_seco"
				elif wave_tier >= 2 and p.is_skill_available("arrancada", state.turn_number):
					p1.skill_id = "arrancada"
					mov_cap += 2.0
				var drib_pt: Vector2 = _step_cell_toward(p.position, Vector2(goal_x, 6.0), mov_cap)
				if drib_pt != p.position:
					p1.waypoints.append(drib_pt)
				orders.set_phase1(p.player_id, p1)
			continue

		# Teammate without ball
		if carrier != null and carrier.team_id == team_id:
			var po_m: PhaseOrderScript = PhaseOrderScript.new()
			if pass_target_mate != null and pass_target_mate.player_id == p.player_id and pass_target_mate.position.distance_to(Vector2(goal_x, 6.0)) <= 12.5:
				if wave_tier >= 1 and p.is_skill_available("voleio", state.turn_number):
					po_m.action_type = SimConstantsScript.ActionType.SHOOT
					po_m.action_target = Vector2(goal_x, 4.5 if (salt % 2 == 0) else 7.5)
					po_m.skill_id = "voleio"
					orders.set_phase2(p.player_id, po_m)
					continue
			var mov_sup: float = p.get_mov_budget()
			if wave_tier >= 2 and p.is_skill_available("arrancada", state.turn_number):
				po_m.skill_id = "arrancada"
				mov_sup += 2.0
			var sup_target: Vector2 = Vector2(clampf(p.position.x + attack_dir * (mov_sup + 0.5), 2.0, 20.0), clampf(p.position.y + (1.0 if p.slot_index % 2 == 0 else -1.0), 2.0, 10.0))
			var sup_cell: Vector2 = _step_cell_toward(p.position, sup_target, mov_sup)
			if sup_cell != p.position:
				po_m.waypoints.append(sup_cell)
				orders.set_phase1(p.player_id, po_m)
			continue

		# Defending or loose ball
		var target_pos: Vector2 = state.ball.position
		if p.slot_index <= 2:
			target_pos = Vector2(lerpf(own_goal_x, state.ball.position.x, 0.45), state.ball.position.y)
		var def_budget: float = p.get_mov_budget()
		var def_skill: String = ""
		if not is_set_piece_def and wave_tier >= 2 and p.is_skill_available("arrancada", state.turn_number) and p.position.distance_to(target_pos) > def_budget + 0.5:
			def_skill = "arrancada"
			def_budget += 2.0
		var step_def: Vector2 = _step_cell_toward(p.position, target_pos, def_budget)

		if is_set_piece_def and step_def.distance_to(state.set_piece_spot) <= SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS + 0.1:
			continue
		if is_goal_kick_def and _is_in_rect(step_def, def_pa):
			continue

		if step_def != p.position:
			var po_d: PhaseOrderScript = PhaseOrderScript.new()
			po_d.waypoints.append(step_def)
			po_d.skill_id = def_skill
			if (
				def_skill.is_empty()
				and not is_set_piece_def
				and carrier != null
				and carrier.team_id != team_id
				and p.is_slide_tackle_available(state.turn_number)
				and p.position.distance_to(carrier.position) <= p.get_slide_tackle_distance() - 0.1
				and p.position.distance_to(carrier.position) >= 0.9
			):
				po_d.waypoints[0] = Vector2(round(carrier.position.x), round(carrier.position.y))
				if po_d.waypoints[0].distance_to(p.position) <= p.get_slide_tackle_distance() + SimConstantsScript.EPSILON:
					po_d.action_type = SimConstantsScript.ActionType.SLIDE_TACKLE
			orders.set_phase1(p.player_id, po_d)

	return orders


func _step_cell_toward(from_pos: Vector2, target_pos: Vector2, budget: float) -> Vector2:
	var diff: Vector2 = target_pos - from_pos
	var d: float = diff.length()
	if d <= 0.5:
		return from_pos
	var dir: Vector2 = diff / d
	for frac: float in [1.0, 0.85, 0.70, 0.50]:
		var step_len: float = minf(d, budget * frac)
		var raw: Vector2 = from_pos + dir * step_len
		var snapped: Vector2 = Vector2(
			clampf(round(raw.x), float(SimConstantsScript.GRID_MIN_X), float(SimConstantsScript.GRID_MAX_X)),
			clampf(round(raw.y), float(SimConstantsScript.GRID_MIN_Y), float(SimConstantsScript.GRID_MAX_Y))
		)
		if snapped != from_pos and from_pos.distance_to(snapped) <= budget + SimConstantsScript.EPSILON:
			return snapped
	return from_pos


func _is_in_rect(pos: Vector2, rect: Rect2) -> bool:
	return (
		pos.x >= rect.position.x - SimConstantsScript.EPSILON
		and pos.x <= rect.end.x + SimConstantsScript.EPSILON
		and pos.y >= rect.position.y - SimConstantsScript.EPSILON
		and pos.y <= rect.end.y + SimConstantsScript.EPSILON
	)


func _print_report(label: String, stats: Dictionary) -> void:
	print("--------------------------------------------------------")
	print("[%s]" % label)
	print("  Jogos: %d | Turnos: %d | V/E/D (Esq): %d/%d/%d" % [
		int(stats["games"]),
		int(stats["turns"]),
		int(stats["left_wins"]),
		int(stats["draws"]),
		int(stats["right_wins"]),
	])
	print("  Passes: %d | Interceptações: %d | Chutes: %d | Gols Totais: %d" % [
		int(stats["passes"]),
		int(stats["interceptions"]),
		int(stats["shots"]),
		int(stats["goals"]),
	])
	print("  Gols/Jogo: %.3f | Gols/Turno: %.4f | Conversão (Gols/Chute): %.2f%%" % [
		float(stats["goals_per_game"]),
		float(stats["goals_per_turn"]),
		float(stats["shot_conversion_pct"]),
	])
