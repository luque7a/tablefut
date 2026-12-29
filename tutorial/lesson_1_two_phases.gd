class_name Lesson1TwoPhases
extends "res://tutorial/tutorial_lesson.gd"

## Lição 1: LMB em 2 segmentos + RMB (Regra Pura do RMB).
## Jogador desvia de marcador estático em L (2 segmentos P1) + passe para companheiro,
## e programa corrida/condução de saída na Fase 2 (RMB) do receptor.


func _init() -> void:
	lesson_number = 1
	lesson_id = "lesson_1_two_phases"
	title = "Lição 1: Movimento em 2 Etapas + Passe"
	description = "Na Etapa 1 (LMB), arraste o atleta para contornar o marcador (7,6). Na Etapa 2 (RMB), passe a bola para P2 (10,6)."
	step_count = 1


func setup_current_step(host: LocalMatchHostScript) -> Dictionary:
	var state: MatchStateScript = host.get_match_state()
	if state == null:
		return {"ok": false}
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		if p != null:
			p.reset_cooldowns()
			p.mov = 12
			p.pas = 16
			p.pot = 10

	var placements: Array[Dictionary] = [
		{"player_id": 1, "pos": {"x": 5.0, "y": 6.0}},
		{"player_id": 2, "pos": {"x": 10.0, "y": 6.0}},
		{"player_id": 7, "pos": {"x": 7.0, "y": 6.0}}, # Static defender obstacle
	]
	_park_unused_players(host, [1, 2], [7], placements)
	host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS,
			{"ball_owner_id": 1}
		)
	)
	host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	_save_sandbox_checkpoint(host)
	return {"ok": true, "step": step_index}


func get_current_step_prompt() -> Dictionary:
	return {
		"lesson_number": lesson_number,
		"lesson_id": lesson_id,
		"title": title,
		"step_index": 0,
		"step_count": step_count,
		"completed": completed,
		"instruction": "Na Etapa 1 (LMB), arraste P1 (5,6) para contornar R1 (7,6). Em seguida, na Etapa 2 (RMB / alça amarela), passe a bola até P2 (10,6).",
		"controls": ["Arraste atleta (Etapa 1 LMB)", "Arraste alça amarela / duplo clique RMB (Etapa 2 Passe)"],
	}


func evaluate_step_result(
	state: MatchStateScript,
	player_orders: TurnOrdersScript,
	packet: Dictionary
) -> Dictionary:
	var p1_ord: PhaseOrderScript = player_orders.get_phase1(1)
	var p1_p2_ord: PhaseOrderScript = player_orders.get_phase2(1)
	var used_phase1_move: bool = (p1_ord != null and p1_ord.has_movement())
	var used_phase2_pass: bool = (p1_p2_ord != null and p1_p2_ord.has_ball_action())
	var pass_received: bool = _has_event(packet, "pass_received", 2)
	var p2_state: PlayerStateScript = state.get_player(2)
	var p2_has_ball: bool = (p2_state != null and p2_state.has_ball)

	if used_phase1_move and used_phase2_pass and pass_received and p2_has_ball:
		completed = true
		last_feedback = "Excelente! P1 contornou na Etapa 1 (LMB) e passou para P2 na Etapa 2 (RMB)."
		return {"passed": true, "lesson_completed": true, "feedback": last_feedback}

	if not used_phase1_move:
		last_feedback = "Arraste P1 na Etapa 1 (LMB) para contornar R1."
	elif not used_phase2_pass:
		last_feedback = "Passe a bola na Etapa 2 (alça amarela ou duplo clique RMB) até P2."
	else:
		last_feedback = "O passe foi interceptado ou P2 não recebeu a bola. Resete o lance e ajuste o ângulo."
	return {"passed": false, "lesson_completed": false, "feedback": last_feedback}
