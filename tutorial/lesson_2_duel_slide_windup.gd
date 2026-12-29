class_name Lesson2DuelSlideWindup
extends "res://tutorial/tutorial_lesson.gd"

## Lição 2: Duelo DEF vs DRI + Carrinho + Wind-up (2 etapas).
## Etapa 0: Vencer duelo 1v1 com DEF > DRI.
## Etapa 1: Executar Carrinho (R) durante o wind-up (0,50s) de passe alto adversário.


func _init() -> void:
	lesson_number = 2
	lesson_id = "lesson_2_duel_slide_windup"
	title = "Lição 2: Duelo DEF vs DRI + Carrinho + Wind-up"
	description = "Domine a leitura de duelos 1v1 (DEF >= DRI) e a interceptação de wind-up com Carrinho."
	step_count = 2


func setup_current_step(host: LocalMatchHostScript) -> Dictionary:
	var state: MatchStateScript = host.get_match_state()
	if state == null:
		return {"ok": false}
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		if p != null:
			p.reset_cooldowns()
			p.mov = 12
			p.dri = 8
			p.def = 8

	var p1: PlayerStateScript = state.get_player(1)
	var r1: PlayerStateScript = state.get_player(7)
	var r2: PlayerStateScript = state.get_player(8)

	if step_index == 0:
		# Step 0: Duel DEF vs DRI (R1 DRI=10 dribbles toward P1 DEF=14)
		p1.def = 14
		p1.dri = 10
		r1.dri = 10
		r1.def = 4
		var placements0: Array[Dictionary] = [
			{"player_id": 1, "pos": {"x": 8.0, "y": 6.0}},
			{"player_id": 7, "pos": {"x": 11.0, "y": 6.0}},
		]
		_park_unused_players(host, [1], [7], placements0)
		host.send_client_message(
			SimConstantsScript.TeamSide.LEFT,
			ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS, {"ball_owner_id": 7})
		)
	else:
		# Step 1: R1 enters 0.50s PASS_HIGH wind-up; player P1 tackles through (10,6)
		p1.mov = 12
		r1.pas = 14
		r1.pot = 10
		var placements1: Array[Dictionary] = [
			{"player_id": 1, "pos": {"x": 8.0, "y": 6.0}},
			{"player_id": 7, "pos": {"x": 10.0, "y": 6.0}},
			{"player_id": 8, "pos": {"x": 16.0, "y": 6.0}},
		]
		_park_unused_players(host, [1], [7, 8], placements1)
		host.send_client_message(
			SimConstantsScript.TeamSide.LEFT,
			ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS, {"ball_owner_id": 7})
		)

	host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	_save_sandbox_checkpoint(host)
	return {"ok": true, "step": step_index}


func get_current_step_prompt() -> Dictionary:
	if step_index == 0:
		return {
			"lesson_number": lesson_number,
			"lesson_id": lesson_id,
			"title": title,
			"step_index": 0,
			"step_count": step_count,
			"completed": completed,
			"instruction": "Etapa 1/2: R1 (DRI 10) avança com a bola de (11,6) para (7,6). Arraste P1 (DEF 14) para (9,6) na frente da rota para vencer o duelo 1v1.",
			"controls": ["Arraste P1 (Interceptar rota)"],
		}
	return {
		"lesson_number": lesson_number,
		"lesson_id": lesson_id,
		"title": title,
		"step_index": 1,
		"step_count": step_count,
		"completed": completed,
		"instruction": "Etapa 2/2: R1 inicia wind-up de 0,50s (Passe Alto) em (10,6). Pressione R e clique em (10,6) para dar um Carrinho com P1 (8,6) durante o wind-up!",
		"controls": ["R + Clique (Carrinho no Wind-up)"],
	}


func get_scripted_opponent_orders(state: MatchStateScript) -> TurnOrdersScript:
	var ord: TurnOrdersScript = TurnOrdersScript.new()
	ord.team_id = SimConstantsScript.TeamSide.RIGHT
	ord.turn_number = state.turn_number
	var po: PhaseOrderScript = PhaseOrderScript.new()
	if step_index == 0:
		po.waypoints.append(Vector2(7.0, 6.0))
	else:
		po.action_type = SimConstantsScript.ActionType.PASS_HIGH
		po.action_target = Vector2(16.0, 6.0)
		po.target_player_id = 8
	ord.set_phase1(7, po)
	return ord


func evaluate_step_result(
	state: MatchStateScript,
	player_orders: TurnOrdersScript,
	packet: Dictionary
) -> Dictionary:
	if step_index == 0:
		var won_duel: bool = _has_event(packet, "duel_won_defender", 1)
		var p1: PlayerStateScript = state.get_player(1)
		if won_duel and p1 != null and p1.has_ball:
			step_index = 1
			last_feedback = "Duelo vencido (DEF 14 >= DRI 10)! Agora avance para o roubo com Carrinho durante o wind-up."
			return {"passed": true, "lesson_completed": false, "next_step": 1, "feedback": last_feedback}
		last_feedback = "Posicione P1 em frente ao portador R1 (não por trás no cone cego) para vencer o duelo DEF vs DRI."
		return {"passed": false, "lesson_completed": false, "feedback": last_feedback}

	var p1_ord: PhaseOrderScript = player_orders.get_phase1(1)
	var used_slide: bool = (p1_ord != null and p1_ord.is_slide_tackle())
	var stole_windup: bool = _has_event(packet, "windup_stolen_slide", 1)
	if used_slide and stole_windup:
		completed = true
		last_feedback = "Perfeito! O Carrinho a 4,0 casas/s acertou R1 antes dos 0,50s de wind-up e desviou a bola."
		return {"passed": true, "lesson_completed": true, "feedback": last_feedback}

	last_feedback = "Use Carrinho (R) de (8,6) passando por (10,6) antes do lançamento."
	return {"passed": false, "lesson_completed": false, "feedback": last_feedback}
