class_name Lesson3OffsideDispersionFin
extends "res://tutorial/tutorial_lesson.gd"

## Lição 3: Impedimento + Dispersão de Passe + FIN% vs FIR (3 etapas).
## Etapa 0: Escolher recebedor em posição legal evitando impedimento.
## Etapa 1: Realizar passe dentro do alcance confortável (PAS -> dispersão 0).
## Etapa 2: Finalizar dentro de <= 6 casas com Fura-Luva (FIN_ef >= FIR + 10).


func _init() -> void:
	lesson_number = 3
	lesson_id = "lesson_3_offside_dispersion_fin"
	title = "Lição 3: Impedimento + Dispersão + FIN% vs FIR"
	description = "Identifique posição de impedimento, respeite o alcance confortável do PAS e maximize FIN% vs FIR."
	step_count = 3


func setup_current_step(host: LocalMatchHostScript) -> Dictionary:
	var state: MatchStateScript = host.get_match_state()
	if state == null:
		return {"ok": false}
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		if p != null:
			p.reset_cooldowns()
			p.mov = 12
			p.pas = 10
			p.pot = 10
			p.fin = 10

	var p1: PlayerStateScript = state.get_player(1)
	var gk_r: PlayerStateScript = state.get_goalkeeper(SimConstantsScript.TeamSide.RIGHT)

	if step_index == 0:
		# Step 0: Offside vs Onside receiver (last R defender at x=13 -> P2 at x=16 is offside, P3 at x=11 is onside)
		p1.pas = 16
		var placements0: Array[Dictionary] = [
			{"player_id": 1, "pos": {"x": 9.0, "y": 6.0}},
			{"player_id": 2, "pos": {"x": 16.0, "y": 4.0}}, # Offside!
			{"player_id": 3, "pos": {"x": 11.0, "y": 8.0}}, # Onside!
			{"player_id": 7, "pos": {"x": 13.0, "y": 6.0}}, # Penultimate opp
			{"player_id": 6, "pos": {"x": 22.0, "y": 6.0}}, # Opp GK
		]
		_park_unused_players(host, [1, 2, 3], [6, 7], placements0)
		host.send_client_message(
			SimConstantsScript.TeamSide.LEFT,
			ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS, {"ball_owner_id": 1})
		)
	elif step_index == 1:
		# Step 1: Pass dispersion (PAS=10 -> comfortable range 7.0 cells). P2 at (12,6) is 6.0 <= 7.0 (0 dispersion)
		p1.pas = 10
		var placements1: Array[Dictionary] = [
			{"player_id": 1, "pos": {"x": 6.0, "y": 6.0}},
			{"player_id": 2, "pos": {"x": 12.0, "y": 6.0}},
			{"player_id": 3, "pos": {"x": 18.0, "y": 6.0}}, # 12 cells away -> risky extreme dispersion!
			{"player_id": 6, "pos": {"x": 22.0, "y": 6.0}},
		]
		_park_unused_players(host, [1, 2, 3], [6], placements1)
		host.send_client_message(
			SimConstantsScript.TeamSide.LEFT,
			ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS, {"ball_owner_id": 1})
		)
	else:
		# Step 2: FIN% vs FIR (P1 FIN=18 closes from x=15 to x=17, <= 6 cells from goal -> FIN_eff=18 >= FIR(8)+10)
		p1.fin = 18
		p1.pot = 10
		gk_r.alc = 10
		gk_r.fir = 8
		var placements2: Array[Dictionary] = [
			{"player_id": 1, "pos": {"x": 15.0, "y": 6.0}},
			{"player_id": 6, "pos": {"x": 21.5, "y": 6.0}},
		]
		_park_unused_players(host, [1], [6], placements2)
		host.send_client_message(
			SimConstantsScript.TeamSide.LEFT,
			ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS, {"ball_owner_id": 1})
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
			"instruction": "Etapa 1/3 (Impedimento): P2 (16,4) está à frente da linha de R1 (13,6), enquanto P3 (11,8) está em posição legal. Arraste a bola de P1 até P3!",
			"controls": ["Arraste bola de P1 até P3"],
		}
	if step_index == 1:
		return {
			"lesson_number": lesson_number,
			"lesson_id": lesson_id,
			"title": title,
			"step_index": 1,
			"step_count": step_count,
			"completed": completed,
			"instruction": "Etapa 2/3 (Dispersão): P1 tem PAS 10 (alcance confortável 7,0 casas). Arraste a bola de P1 até P2 em (12,6) para passe rasteiro sem dispersão.",
			"controls": ["Arraste bola de P1 até P2"],
		}
	return {
		"lesson_number": lesson_number,
		"lesson_id": lesson_id,
		"title": title,
		"step_index": 2,
		"step_count": step_count,
		"completed": completed,
		"instruction": "Etapa 3/3 (FIN% vs FIR): Na Etapa 1, arraste P1 (FIN 18) para (17,6). Na Etapa 2, arraste a alça amarela até o gol contra GK (FIR 8) para ativar Fura-Luva (FIN_ef >= FIR + 10)!",
		"controls": ["Arraste P1 até (17,6) na Etapa 1 + chute na Etapa 2"],
	}


func evaluate_step_result(
	state: MatchStateScript,
	player_orders: TurnOrdersScript,
	packet: Dictionary
) -> Dictionary:
	if step_index == 0:
		if _has_event(packet, "offside_called"):
			last_feedback = "Impedimento marcado! P2 estava atrás do penúltimo defensor. Use Reset do Sandbox e passe para P3."
			return {"passed": false, "lesson_completed": false, "feedback": last_feedback}
		var p3: PlayerStateScript = state.get_player(3)
		if _has_event(packet, "pass_received", 3) and p3 != null and p3.has_ball:
			step_index = 1
			last_feedback = "Passe legal para P3 sem impedimento! Agora avance para a etapa de Dispersão."
			return {"passed": true, "lesson_completed": false, "next_step": 1, "feedback": last_feedback}
		last_feedback = "Envie o passe para o companheiro em posição legal (P3 em 11,8)."
		return {"passed": false, "lesson_completed": false, "feedback": last_feedback}

	if step_index == 1:
		var p1_ord: PhaseOrderScript = player_orders.get_phase1(1)
		var was_ground: bool = (p1_ord != null and p1_ord.action_type == SimConstantsScript.ActionType.PASS_LOW)
		var deviated: bool = _has_event(packet, "pass_deviated", 1)
		var p2: PlayerStateScript = state.get_player(2)
		if was_ground and not deviated and _has_event(packet, "pass_received", 2) and p2 != null and p2.has_ball:
			step_index = 2
			last_feedback = "Passe dentro do alcance confortável (6,0 <= 7,0): 100% preciso e dispersão zero! Última etapa: FIN% vs FIR."
			return {"passed": true, "lesson_completed": false, "next_step": 2, "feedback": last_feedback}
		last_feedback = "Execute um passe rasteiro dentro das 7,0 casas para P2 em (12,6)."
		return {"passed": false, "lesson_completed": false, "feedback": last_feedback}

	var is_goal: bool = (str(packet.get("stoppage_reason", "")) == "goal")
	if is_goal and _has_event(packet, "gk_pierced"):
		completed = true
		last_feedback = "Gol com Fura-Luva! FIN_ef 18 >= FIR 8 + 10 furou a defesa do goleiro."
		return {"passed": true, "lesson_completed": true, "feedback": last_feedback}
	if is_goal:
		completed = true
		last_feedback = "Golaço! Finalização curta maximizou FIN% e superou o goleiro."
		return {"passed": true, "lesson_completed": true, "feedback": last_feedback}

	last_feedback = "Aproxime até <= 6 casas (ex: 17,6) para evitar decaimento de FIN e chute em y=[3.5..8.5]."
	return {"passed": false, "lesson_completed": false, "feedback": last_feedback}
