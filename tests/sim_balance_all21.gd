extends SceneTree

## Headless 100-game Bot vs Bot Balance Simulation with ALL 21 Skills Enabled (Waves 1-5)
## Execute via: godot --headless -s tests/sim_balance_all21.gd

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
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")

const NUM_GAMES: int = 100
const TURNS_PER_GAME: int = 16

const ALL_21_SKILLS: Array[String] = [
	"voleio", "chute_colocado", "cavadinha", "bombeta", "corte_seco",
	"arrancada", "lancamento_cirurgico", "passe_de_trivela", "passe_em_profundidade", "toca_e_passa",
	"dominio_orientado", "parede_pivo", "antecipacao", "marcacao_cerrada",
	"espelhamento", "jogo_de_corpo", "bote_limpo",
	"ponte", "reposicao_relampago", "saida_de_libero", "lancamento_teleguiado",
]


func _initialize() -> void:
	print("=== Projeto Tabletop Soccer — Bateria de Balanceamento (100 Jogos Bot vs Bot | 21 Skills) ===")
	print("Jogos: %d | Turnos/Jogo: %d (%d turnos totais)" % [NUM_GAMES, TURNS_PER_GAME, NUM_GAMES * TURNS_PER_GAME])

	var presets_left: Array[TeamPresetScript] = []
	var presets_right: Array[TeamPresetScript] = []
	for arch_idx: int in range(4):
		var pl: TeamPresetScript = _build_archetype(SimConstantsScript.TeamSide.LEFT, arch_idx)
		var pr: TeamPresetScript = _build_archetype(SimConstantsScript.TeamSide.RIGHT, arch_idx)
		for p: TeamPresetScript in [pl, pr]:
			var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(p, false)
			if not val.is_valid:
				printerr("Preset inválido (%s): %s" % [p.preset_name, ", ".join(val.errors)])
				quit(1)
				return
		var val_l: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(pl, false)
		print("Arquétipo %d (%s): %d / %d pts" % [arch_idx, pl.preset_name, val_l.total_cost, SimConstantsScript.SALARY_CAP_TOTAL])
		presets_left.append(pl)
		presets_right.append(pr)

	var skill_stats: Dictionary = {}
	for sk: String in ALL_21_SKILLS:
		skill_stats[sk] = {
			"uses": 0,
			"team_games": 0,
			"wins": 0,
			"draws": 0,
			"losses": 0,
		}

	var arch_stats: Array[Dictionary] = []
	for a: int in range(4):
		arch_stats.append({"name": presets_left[a].preset_name, "games": 0, "wins": 0, "draws": 0, "losses": 0, "gf": 0, "ga": 0})

	var total_goals: int = 0
	var total_shots: int = 0
	var total_passes: int = 0
	var total_interceptions: int = 0
	var total_duels_def: int = 0
	var total_turns: int = 0
	var invalid_orders: int = 0
	var left_wins: int = 0
	var right_wins: int = 0
	var draws: int = 0
	var engine: SkillEngineScript = SkillEngineScript.new()

	for game_idx: int in range(NUM_GAMES):
		var arch_l: int = game_idx % 4
		var arch_r: int = (game_idx + 1 + int(game_idx / 4) % 3) % 4
		var kickoff_side: int = game_idx % 2

		var state: MatchStateScript = MatchStateScript.create_from_presets(
			presets_left[arch_l],
			presets_right[arch_r],
			TURNS_PER_GAME,
			kickoff_side
		)
		MatchRulesScript.setup_kickoff(state, kickoff_side)

		var used_left_in_game: Dictionary = {}
		var used_right_in_game: Dictionary = {}

		for turn_idx: int in range(TURNS_PER_GAME):
			state.turn_seed = 950000 + game_idx * 100 + turn_idx
			var l_ord: TurnOrdersScript = _generate_bot_orders(state, SimConstantsScript.TeamSide.LEFT, turn_idx + game_idx)
			var r_ord: TurnOrdersScript = _generate_bot_orders(state, SimConstantsScript.TeamSide.RIGHT, turn_idx + game_idx + 11)
			var res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(state, l_ord, r_ord, true, null, engine)
			if not res.valid:
				invalid_orders += 1
				printerr("Jogo %d turno %d ordem inválida: %s" % [game_idx, turn_idx, ", ".join(res.validation_errors)])
				continue

			total_turns += 1
			for ev: CoreSimScript.SimEvent in res.events:
				if ev.event_type == "ball_launched":
					var act: int = int(ev.meta.get("action", -1))
					if act == SimConstantsScript.ActionType.SHOOT:
						total_shots += 1
					elif act == SimConstantsScript.ActionType.PASS_LOW or act == SimConstantsScript.ActionType.PASS_HIGH:
						total_passes += 1
				elif ev.event_type == "pass_intercepted" or ev.event_type == "gk_high_pass_intercept":
					total_interceptions += 1
				elif ev.event_type == "duel_won_defender":
					total_duels_def += 1
				elif ev.event_type == "skill_triggered" or ev.event_type == "skill_activated":
					var sk_id: String = str(ev.meta.get("skill_id", ""))
					if skill_stats.has(sk_id):
						var st_d: Dictionary = skill_stats[sk_id] as Dictionary
						st_d["uses"] = int(st_d["uses"]) + 1
						var actor: PlayerStateScript = state.get_player(ev.actor_id)
						if actor != null:
							if actor.team_id == SimConstantsScript.TeamSide.LEFT:
								used_left_in_game[sk_id] = true
							else:
								used_right_in_game[sk_id] = true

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
		arch_stats[arch_l]["games"] = int(arch_stats[arch_l]["games"]) + 1
		arch_stats[arch_r]["games"] = int(arch_stats[arch_r]["games"]) + 1
		arch_stats[arch_l]["gf"] = int(arch_stats[arch_l]["gf"]) + state.score_left
		arch_stats[arch_l]["ga"] = int(arch_stats[arch_l]["ga"]) + state.score_right
		arch_stats[arch_r]["gf"] = int(arch_stats[arch_r]["gf"]) + state.score_right
		arch_stats[arch_r]["ga"] = int(arch_stats[arch_r]["ga"]) + state.score_left

		if state.score_left > state.score_right:
			left_wins += 1
			arch_stats[arch_l]["wins"] = int(arch_stats[arch_l]["wins"]) + 1
			arch_stats[arch_r]["losses"] = int(arch_stats[arch_r]["losses"]) + 1
		elif state.score_right > state.score_left:
			right_wins += 1
			arch_stats[arch_r]["wins"] = int(arch_stats[arch_r]["wins"]) + 1
			arch_stats[arch_l]["losses"] = int(arch_stats[arch_l]["losses"]) + 1
		else:
			draws += 1
			arch_stats[arch_l]["draws"] = int(arch_stats[arch_l]["draws"]) + 1
			arch_stats[arch_r]["draws"] = int(arch_stats[arch_r]["draws"]) + 1

		for sk_l: String in used_left_in_game.keys():
			var d_l: Dictionary = skill_stats[sk_l] as Dictionary
			d_l["team_games"] = int(d_l["team_games"]) + 1
			if state.score_left > state.score_right:
				d_l["wins"] = int(d_l["wins"]) + 1
			elif state.score_left < state.score_right:
				d_l["losses"] = int(d_l["losses"]) + 1
			else:
				d_l["draws"] = int(d_l["draws"]) + 1

		for sk_r: String in used_right_in_game.keys():
			var d_r: Dictionary = skill_stats[sk_r] as Dictionary
			d_r["team_games"] = int(d_r["team_games"]) + 1
			if state.score_right > state.score_left:
				d_r["wins"] = int(d_r["wins"]) + 1
			elif state.score_right < state.score_left:
				d_r["losses"] = int(d_r["losses"]) + 1
			else:
				d_r["draws"] = int(d_r["draws"]) + 1

	print("--------------------------------------------------------")
	print("[Resumo Geral — 100 Jogos]")
	print("  Jogos: %d | Turnos simulados: %d | Ordens inválidas: %d" % [NUM_GAMES, total_turns, invalid_orders])
	print("  V/E/D (Esq vs Dir): %d / %d / %d" % [left_wins, draws, right_wins])
	print("  Passes: %d | Interceptações: %d | Duelos DEF: %d | Chutes: %d | Gols: %d" % [
		total_passes, total_interceptions, total_duels_def, total_shots, total_goals
	])
	print("  Gols/Jogo: %.3f | Gols/Turno: %.4f | Conversão: %.2f%%" % [
		float(total_goals) / float(NUM_GAMES),
		float(total_goals) / maxf(1.0, float(total_turns)),
		(float(total_goals) / maxf(1.0, float(total_shots))) * 100.0,
	])

	print("--------------------------------------------------------")
	print("[Desempenho por Arquétipo]")
	for a_d: Dictionary in arch_stats:
		var g_cnt: int = maxi(1, int(a_d["games"]))
		var wr: float = ((float(a_d["wins"]) + 0.5 * float(a_d["draws"])) / float(g_cnt)) * 100.0
		print("  %-24s | J:%2d V:%2d E:%2d D:%2d | GP:%2d GC:%2d | Pontos%%/WR: %.1f%%" % [
			str(a_d["name"]),
			int(a_d["games"]),
			int(a_d["wins"]),
			int(a_d["draws"]),
			int(a_d["losses"]),
			int(a_d["gf"]),
			int(a_d["ga"]),
			wr,
		])

	print("--------------------------------------------------------")
	print("[Relatório de Uso & Vitórias — Todas as 21 Skills]")
	var zero_used: Array[String] = []
	for sk: String in ALL_21_SKILLS:
		var sd: Dictionary = skill_stats[sk] as Dictionary
		var u: int = int(sd["uses"])
		var tg: int = int(sd["team_games"])
		var wr_sk: float = ((float(sd["wins"]) + 0.5 * float(sd["draws"])) / float(maxi(1, tg))) * 100.0
		if u == 0:
			zero_used.append(sk)
		print("  %-22s | Usos:%4d (%.2f/jg) | Jogos-Time:%3d | V:%2d E:%2d D:%2d | WR: %5.1f%%" % [
			sk, u, float(u) / float(NUM_GAMES), tg, int(sd["wins"]), int(sd["draws"]), int(sd["losses"]), wr_sk
		])
	print("--------------------------------------------------------")
	if invalid_orders > 0 or not zero_used.is_empty():
		printerr("ATENÇÃO: invalid_orders=%d | skills_sem_uso=%s" % [invalid_orders, str(zero_used)])
		quit(1)
		return
	print("RESULTADO: Todas as 21 skills acionadas e validadas em 100 jogos com 0 ordens inválidas.")
	quit(0)


func _build_archetype(team_side: int, arch_idx: int) -> TeamPresetScript:
	var names: Array[String] = [
		"A0_Ataque_Ponte",
		"A1_Controle_Libero",
		"A2_Defesa_Reativa",
		"A3_Fisico_Hibrido",
	]
	var team: TeamPresetScript = TeamPresetScript.new()
	team.preset_name = names[arch_idx]
	team.club_name = "%s_%s" % [names[arch_idx], "L" if team_side == 0 else "R"]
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

	for i: int in range(6):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = "A%d_%s_%d" % [arch_idx, "L" if is_left else "R", i]
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		if i == 0:
			p.mov = 6; p.alc = 6; p.fir = 6; p.pas = 4; p.pot = 4; p.fis = 2 # 28 pts
		else:
			p.mov = 6; p.pas = 5; p.pot = 4; p.fin = 4; p.dri = 2; p.def = 2; p.fis = 2 # 25 pts
		p.kickoff_position = ko[i]
		p.corner_attack_position = ca[i]
		p.corner_defense_position = cd[i]
		team.players.append(p)

	match arch_idx:
		0: # 146 skills + 153 attrs = 299 pts
			team.players[0].skills = ["ponte", "reposicao_relampago"]
			team.players[1].skills = ["lancamento_cirurgico", "arrancada"]
			team.players[2].skills = ["passe_de_trivela"]
			team.players[3].skills = ["corte_seco"]
			team.players[4].skills = ["chute_colocado", "voleio"]
			team.players[5].skills = ["bombeta", "cavadinha"]
		1: # 155 skills + 153 attrs = 308 pts
			team.players[0].skills = ["saida_de_libero", "lancamento_teleguiado"]
			team.players[1].skills = ["toca_e_passa", "passe_em_profundidade"]
			team.players[2].skills = ["dominio_orientado", "passe_de_trivela"]
			team.players[3].skills = ["parede_pivo", "corte_seco"]
			team.players[4].skills = ["bombeta", "voleio"]
			team.players[5].skills = ["lancamento_cirurgico", "arrancada"]
		2: # 151 skills + 153 attrs = 304 pts
			team.players[0].skills = ["ponte", "lancamento_teleguiado"]
			team.players[1].skills = ["antecipacao", "bote_limpo"]
			team.players[2].skills = ["marcacao_cerrada", "jogo_de_corpo"]
			team.players[3].skills = ["espelhamento", "parede_pivo"]
			team.players[4].skills = ["dominio_orientado", "chute_colocado"]
			team.players[5].skills = ["antecipacao"]
		3: # 152 skills + 153 attrs = 305 pts
			team.players[0].skills = ["reposicao_relampago", "saida_de_libero"]
			team.players[1].skills = ["marcacao_cerrada", "passe_em_profundidade"]
			team.players[2].skills = ["espelhamento", "toca_e_passa"]
			team.players[3].skills = ["jogo_de_corpo", "bote_limpo"]
			team.players[4].skills = ["cavadinha", "voleio"]
			team.players[5].skills = ["parede_pivo", "dominio_orientado"]

	return team


func _generate_bot_orders(
	state: MatchStateScript,
	team_id: int,
	salt: int
) -> TurnOrdersScript:
	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = team_id
	orders.turn_number = state.turn_number

	var goal_x: float = SimConstantsScript.GOAL_RIGHT_X if team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_LEFT_X
	var own_goal_x: float = SimConstantsScript.GOAL_LEFT_X if team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_RIGHT_X
	var attack_dir: float = 1.0 if team_id == SimConstantsScript.TeamSide.LEFT else -1.0
	var mates: Array[PlayerStateScript] = state.get_team_players(team_id)
	var opps: Array[PlayerStateScript] = state.get_team_players(1 - team_id)

	var is_set_piece_any: bool = (state.current_set_piece != SimConstantsScript.SetPieceType.NONE)
	var is_set_piece_def: bool = (
		(state.current_set_piece == SimConstantsScript.SetPieceType.THROW_IN or state.current_set_piece == SimConstantsScript.SetPieceType.CORNER)
		and state.set_piece_team != team_id
	)
	var is_goal_kick_def: bool = (state.current_set_piece == SimConstantsScript.SetPieceType.GOAL_KICK and state.set_piece_team != team_id)
	var def_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if state.set_piece_team == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT

	var carrier: PlayerStateScript = state.get_player(state.ball.owner_id) if state.ball.is_owned() else null
	var max_pass_dist: float = 9.0
	if carrier != null and carrier.team_id == team_id and (carrier.is_skill_available("lancamento_cirurgico", state.turn_number) or carrier.is_skill_available("lancamento_teleguiado", state.turn_number)):
		max_pass_dist = 14.0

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
			var score: float = -d_goal + (2.5 if m.is_skill_available("voleio", state.turn_number) or m.is_skill_available("dominio_orientado", state.turn_number) else 0.0)
			if score > best_score:
				best_score = score
				pass_target_mate = m

	var used_antecipacao_this_team: bool = false
	var used_marcacao_this_team: bool = false

	for p: PlayerStateScript in mates:
		if p.is_goalkeeper():
			var gk_home_x: float = 1.0 if team_id == SimConstantsScript.TeamSide.LEFT else 21.0
			var gk_target_y: float = clampf(state.ball.position.y, 4.0, 8.0)
			var gk_p1: PhaseOrderScript = PhaseOrderScript.new()
			var gk_p2: PhaseOrderScript = PhaseOrderScript.new()

			if p.has_ball and pass_target_mate != null:
				gk_p1.action_type = SimConstantsScript.ActionType.PASS_LOW
				gk_p1.action_target = pass_target_mate.position
				gk_p1.target_player_id = pass_target_mate.player_id
				if p.is_skill_available("lancamento_teleguiado", state.turn_number) and SkillEngineScript.is_point_in_own_penalty_area(team_id, p.position):
					gk_p1.action_type = SimConstantsScript.ActionType.PASS_HIGH
					gk_p1.skill_id = "lancamento_teleguiado"
				orders.set_phase1(p.player_id, gk_p1)
				continue

			# Expecting opposing shot or attack: arm Ponte or Saída de Líbero or Reposição Relâmpago (Phase 2)
			var ball_dist_own_goal: float = state.ball.position.distance_to(Vector2(own_goal_x, 6.0))
			if (
				not is_set_piece_def
				and not is_goal_kick_def
				and carrier != null
				and carrier.team_id != team_id
				and ball_dist_own_goal > 3.6
				and ball_dist_own_goal < 8.5
				and p.is_skill_available("saida_de_libero", state.turn_number)
			):
				var lib_step: Vector2 = _step_cell_toward(p.position, carrier.position, p.get_mov_budget() + SkillEngineScript.SAIDA_LIBERO_MOV_BONUS)
				if lib_step != p.position:
					gk_p1.waypoints.append(lib_step)
					gk_p1.skill_id = "saida_de_libero"
					orders.set_phase1(p.player_id, gk_p1)
					continue

			var gk_dest: Vector2 = _step_cell_toward(p.position, Vector2(gk_home_x, gk_target_y), p.get_mov_budget())
			if gk_dest != p.position and not is_set_piece_def:
				gk_p1.waypoints.append(gk_dest)
			if ball_dist_own_goal <= 12.5 and p.is_skill_available("ponte", state.turn_number):
				gk_p1.skill_id = "ponte"
			if not gk_p1.waypoints.is_empty() or not gk_p1.skill_id.is_empty():
				orders.set_phase1(p.player_id, gk_p1)

			if p.is_skill_available("reposicao_relampago", state.turn_number):
				var gk_outlet: PlayerStateScript = mates[mini(2, mates.size() - 1)]
				gk_p2.action_type = SimConstantsScript.ActionType.PASS_LOW
				gk_p2.action_target = gk_outlet.position
				gk_p2.target_player_id = gk_outlet.player_id
				gk_p2.skill_id = "reposicao_relampago"
				orders.set_phase2(p.player_id, gk_p2)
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
				if (salt % 2 == 0) and p.is_skill_available("bombeta", state.turn_number):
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
					if p.is_skill_available("cavadinha", state.turn_number):
						p1.skill_id = "cavadinha"
					elif p.is_skill_available("chute_colocado", state.turn_number):
						p1.skill_id = "chute_colocado"
						p1.skill_params = {"curve_side": 1 if (salt % 2 == 0) else -1}
					elif p.is_skill_available("bombeta", state.turn_number):
						p1.waypoints.clear()
						p1.skill_id = "bombeta"
					elif p.is_skill_available("parede_pivo", state.turn_number):
						p1.skill_id = "parede_pivo"
				orders.set_phase1(p.player_id, p1)
				continue

			if (salt % 3 != 0) and pass_target_mate != null and ((pass_target_mate.position.x - p.position.x) * attack_dir > 0.5 or p.is_skill_available("parede_pivo", state.turn_number)):
				var d_pass: float = p.position.distance_to(pass_target_mate.position)
				p1.action_type = SimConstantsScript.ActionType.PASS_LOW
				p1.action_target = pass_target_mate.position
				p1.target_player_id = pass_target_mate.player_id
				var run_budget: float = minf(2.0, p.get_mov_budget())

				if d_pass > 5.5 and p.is_skill_available("lancamento_cirurgico", state.turn_number):
					p1.action_type = SimConstantsScript.ActionType.PASS_HIGH
					p1.skill_id = "lancamento_cirurgico"
				elif (salt % 2 == 0) and p.is_skill_available("passe_em_profundidade", state.turn_number):
					p1.skill_id = "passe_em_profundidade"
				elif p.is_skill_available("toca_e_passa", state.turn_number):
					p1.skill_id = "toca_e_passa"
					run_budget = p.get_mov_budget() + 2.0
				elif p.is_skill_available("passe_de_trivela", state.turn_number) and pass_target_mate.position.y >= 2.0 and pass_target_mate.position.y <= 10.0:
					p1.skill_id = "passe_de_trivela"
					p1.skill_params = {"curve_side": 1 if p.position.y <= 6.0 else -1}
				elif p.is_skill_available("passe_em_profundidade", state.turn_number):
					p1.skill_id = "passe_em_profundidade"
				elif p.is_skill_available("parede_pivo", state.turn_number):
					p1.skill_id = "parede_pivo"

				orders.set_phase1(p.player_id, p1)
				var run_pt: Vector2 = _step_cell_toward(p.position, Vector2(goal_x, p.position.y), run_budget)
				if run_pt != p.position:
					p2.waypoints.append(run_pt)
					orders.set_phase2(p.player_id, p2)
			else:
				var mov_cap: float = p.get_mov_budget()
				if p.is_skill_available("corte_seco", state.turn_number):
					p1.skill_id = "corte_seco"
				elif p.is_skill_available("parede_pivo", state.turn_number):
					p1.skill_id = "parede_pivo"
				elif p.is_skill_available("arrancada", state.turn_number):
					p1.skill_id = "arrancada"
					mov_cap += 2.0
				var drib_pt: Vector2 = _step_cell_toward(p.position, Vector2(goal_x, 6.0), mov_cap)
				if drib_pt != p.position:
					p1.waypoints.append(drib_pt)
				orders.set_phase1(p.player_id, p1)
			continue

		# Teammate without ball (own team has ball)
		if carrier != null and carrier.team_id == team_id:
			var po_m: PhaseOrderScript = PhaseOrderScript.new()
			if pass_target_mate != null and pass_target_mate.player_id == p.player_id:
				if pass_target_mate.position.distance_to(Vector2(goal_x, 6.0)) <= 12.5 and p.is_skill_available("voleio", state.turn_number):
					po_m.action_type = SimConstantsScript.ActionType.SHOOT
					po_m.action_target = Vector2(goal_x, 4.5 if (salt % 2 == 0) else 7.5)
					po_m.skill_id = "voleio"
					orders.set_phase2(p.player_id, po_m)
					continue
				if p.is_skill_available("dominio_orientado", state.turn_number):
					var dom_pt: Vector2 = _step_cell_toward(p.position, Vector2(goal_x, clampf(p.position.y + (1.0 if p.slot_index % 2 == 0 else -1.0), 1.0, 11.0)), minf(2.0, p.get_mov_budget()))
					if dom_pt != p.position:
						po_m.waypoints.append(dom_pt)
						po_m.skill_id = "dominio_orientado"
						orders.set_phase2(p.player_id, po_m)
						continue

			var mov_sup: float = p.get_mov_budget()
			if p.is_skill_available("arrancada", state.turn_number):
				po_m.skill_id = "arrancada"
				mov_sup += 2.0
			elif not is_set_piece_def and p.is_skill_available("jogo_de_corpo", state.turn_number):
				po_m.skill_id = "jogo_de_corpo"
			var sup_target: Vector2 = Vector2(clampf(p.position.x + attack_dir * (mov_sup + 0.5), 2.0, 20.0), clampf(p.position.y + (1.0 if p.slot_index % 2 == 0 else -1.0), 2.0, 10.0))
			var sup_cell: Vector2 = _step_cell_toward(p.position, sup_target, mov_sup)
			if sup_cell != p.position:
				po_m.waypoints.append(sup_cell)
				orders.set_phase1(p.player_id, po_m)
			continue

		# Defending or loose ball
		var nearest_opp: PlayerStateScript = _find_nearest_opponent(p.position, opps)
		if (
			not is_set_piece_def
			and not is_goal_kick_def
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

		if (
			not used_antecipacao_this_team
			and not is_set_piece_def
			and not is_goal_kick_def
			and carrier != null
			and carrier.team_id != team_id
			and p.is_skill_available("antecipacao", state.turn_number)
			and p.position.distance_to(carrier.position) <= 9.0
		):
			var lane_dir: Vector2 = (carrier.position - p.position).normalized()
			var seg_center: Vector2 = p.position + lane_dir * 0.4
			var seg_perp: Vector2 = Vector2(-lane_dir.y, lane_dir.x)
			var seg_a: Vector2 = Vector2(clampf(seg_center.x - seg_perp.x * 1.4, 0.5, 21.5), clampf(seg_center.y - seg_perp.y * 1.4, 0.5, 11.5))
			var seg_b: Vector2 = Vector2(clampf(seg_center.x + seg_perp.x * 1.4, 0.5, 21.5), clampf(seg_center.y + seg_perp.y * 1.4, 0.5, 11.5))
			if seg_a.distance_to(seg_b) > 0.5 and seg_a.distance_to(seg_b) <= 3.0 and p.position.distance_to(seg_a) <= p.get_mov_budget() and p.position.distance_to(seg_b) <= p.get_mov_budget():
				var po_ant: PhaseOrderScript = PhaseOrderScript.new()
				po_ant.skill_id = "antecipacao"
				po_ant.skill_params = {"seg_start": seg_a, "seg_end": seg_b}
				orders.set_phase1(p.player_id, po_ant)
				used_antecipacao_this_team = true
				continue

		var target_pos: Vector2 = state.ball.position
		if p.slot_index <= 2:
			target_pos = Vector2(lerpf(own_goal_x, state.ball.position.x, 0.45), state.ball.position.y)
		var def_budget: float = p.get_mov_budget()
		var def_skill: String = ""
		var def_target_id: int = -1
		var def_params: Dictionary = {}

		if not is_set_piece_any and not used_marcacao_this_team and carrier != null and carrier.team_id != team_id and p.is_skill_available("marcacao_cerrada", state.turn_number):
			def_skill = "marcacao_cerrada"
			def_target_id = carrier.player_id
			def_params = {"target_player_id": carrier.player_id}
			used_marcacao_this_team = true
		elif not is_set_piece_def and p.is_skill_available("bote_limpo", state.turn_number) and ((carrier != null and p.position.distance_to(carrier.position) <= 4.5) or p.position.distance_to(state.ball.position) <= 3.5):
			def_skill = "bote_limpo"
		elif not is_set_piece_def and nearest_opp != null and p.is_skill_available("jogo_de_corpo", state.turn_number):
			def_skill = "jogo_de_corpo"
		elif not is_set_piece_def and p.is_skill_available("arrancada", state.turn_number) and p.position.distance_to(target_pos) > def_budget + 0.5:
			def_skill = "arrancada"
			def_budget += 2.0

		var step_def: Vector2 = _step_cell_toward(p.position, target_pos, def_budget)
		if is_set_piece_def and step_def.distance_to(state.set_piece_spot) <= SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS + 0.1:
			continue
		if is_goal_kick_def and _is_in_rect(step_def, def_pa):
			continue

		if step_def != p.position or not def_skill.is_empty():
			var po_d: PhaseOrderScript = PhaseOrderScript.new()
			if step_def != p.position:
				po_d.waypoints.append(step_def)
			po_d.skill_id = def_skill
			po_d.target_player_id = def_target_id
			po_d.skill_params = def_params
			if (
				def_skill.is_empty()
				and not is_set_piece_def
				and carrier != null
				and carrier.team_id != team_id
				and p.is_slide_tackle_available(state.turn_number)
				and p.position.distance_to(carrier.position) <= p.get_slide_tackle_distance() - 0.1
				and p.position.distance_to(carrier.position) >= 0.9
			):
				po_d.waypoints = [Vector2(round(carrier.position.x), round(carrier.position.y))]
				if po_d.waypoints[0].distance_to(p.position) <= p.get_slide_tackle_distance() + SimConstantsScript.EPSILON:
					po_d.action_type = SimConstantsScript.ActionType.SLIDE_TACKLE
			orders.set_phase1(p.player_id, po_d)

	return orders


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
