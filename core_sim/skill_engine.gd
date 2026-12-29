class_name SkillEngine
extends "res://core_sim/skill_hooks.gd"

## Wave 1, 2, 3, 4 & 5 Skills Implementation (GDD v1.7 Section 6.5):
## Wave 1 (Attack & Finishing): voleio, chute_colocado, cavadinha, bombeta, corte_seco
## Wave 2 (Mobility & Playmaking): arrancada, lancamento_cirurgico, passe_de_trivela, passe_em_profundidade, toca_e_passa
## Wave 3 (Control & Reactive Defense): dominio_orientado, parede_pivo, antecipacao, marcacao_cerrada
## Wave 4 (Physical Defense): espelhamento, jogo_de_corpo, bote_limpo
## Wave 5 (Goalkeeper): ponte, reposicao_relampago, saida_de_libero, lancamento_teleguiado

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")

const WAVE1_SKILLS: Array[String] = [
	"voleio",
	"chute_colocado",
	"cavadinha",
	"bombeta",
	"corte_seco",
]
const WAVE2_SKILLS: Array[String] = [
	"arrancada",
	"lancamento_cirurgico",
	"passe_de_trivela",
	"passe_em_profundidade",
	"toca_e_passa",
]
const WAVE3_SKILLS: Array[String] = [
	"dominio_orientado",
	"parede_pivo",
	"antecipacao",
	"marcacao_cerrada",
]
const WAVE4_SKILLS: Array[String] = [
	"espelhamento",
	"jogo_de_corpo",
	"bote_limpo",
]
const WAVE5_SKILLS: Array[String] = [
	"ponte",
	"reposicao_relampago",
	"saida_de_libero",
	"lancamento_teleguiado",
]
const IMMEDIATE_SKILLS: Array[String] = [
	"corte_seco",
	"arrancada",
	"dominio_orientado",
	"parede_pivo",
	"espelhamento",
	"jogo_de_corpo",
	"bote_limpo",
	"ponte",
	"saida_de_libero",
]

const REACTIVE_COOLDOWN_NO_TRIGGER: int = 3
const ANTECIPACAO_MAX_LENGTH: float = 3.0
const ANTECIPACAO_WIDTH: float = 1.0
const ANTECIPACAO_SPEED: float = 4.0
const MARCACAO_CERRADA_MAX_DISTANCE: float = 2.0
const ESPELHAMENTO_MAX_INIT_DIST: float = 4.0
const ESPELHAMENTO_LATERAL_OFFSET: float = 0.35
const ESPELHAMENTO_BLIND_CONE_IGNORE_DIST: float = 0.50
const JOGO_DE_CORPO_PUSH_DIST: float = 1.0
const JOGO_DE_CORPO_CONTACT_RADIUS: float = 0.60
const BOTE_LIMPO_DEF_BONUS: int = 4
const BOTE_LIMPO_RADIUS_BONUS: float = 0.35
const PONTE_WIDTH_MULT: float = 1.30
const PONTE_WIDTH_CAP: float = 3.4
const REPOSICAO_WINDUP_MULT: float = 0.50
const REPOSICAO_SPEED_MULT: float = 1.25
const SAIDA_LIBERO_MOV_BONUS: float = 2.0
const SAIDA_LIBERO_DEF_GK_BONUS: int = 5

const ERR_BOMBETA_REQUIRES_STATIONARY: String = "ERR_BOMBETA_REQUIRES_STATIONARY"
const ERR_SKILL_REQUIRES_SHOT: String = "ERR_SKILL_REQUIRES_SHOT"
const ERR_SKILL_REQUIRES_PHASE2_SHOT: String = "ERR_SKILL_REQUIRES_PHASE2_SHOT"
const ERR_SKILL_REQUIRES_PASS: String = "ERR_SKILL_REQUIRES_PASS"
const ERR_SKILL_REQUIRES_GROUND_PASS: String = "ERR_SKILL_REQUIRES_GROUND_PASS"
const ERR_SKILL_REQUIRES_PHASE1_GROUND_PASS: String = "ERR_SKILL_REQUIRES_PHASE1_GROUND_PASS"
const ERR_DOMINIO_CONFLICTS_WITH_ACTION: String = "ERR_DOMINIO_CONFLICTS_WITH_ACTION"
const ERR_PAREDE_CONFLICTS_WITH_SLIDE: String = "ERR_PAREDE_CONFLICTS_WITH_SLIDE"
const ERR_ANTECIPACAO_INVALID_SEGMENT: String = "ERR_ANTECIPACAO_INVALID_SEGMENT"
const ERR_ANTECIPACAO_OUT_OF_RANGE: String = "ERR_ANTECIPACAO_OUT_OF_RANGE"
const ERR_ANTECIPACAO_CONFLICTS_WITH_ACTION: String = "ERR_ANTECIPACAO_CONFLICTS_WITH_ACTION"
const ERR_MARCACAO_BLOCKED_ON_SET_PIECE: String = "ERR_MARCACAO_BLOCKED_ON_SET_PIECE"
const ERR_MARCACAO_REQUIRES_OPPONENT: String = "ERR_MARCACAO_REQUIRES_OPPONENT"
const ERR_ESPELHAMENTO_REQUIRES_OPPONENT: String = "ERR_ESPELHAMENTO_REQUIRES_OPPONENT"
const ERR_ESPELHAMENTO_TARGET_OUT_OF_RANGE: String = "ERR_ESPELHAMENTO_TARGET_OUT_OF_RANGE"
const ERR_ESPELHAMENTO_CONFLICTS_WITH_ACTION: String = "ERR_ESPELHAMENTO_CONFLICTS_WITH_ACTION"
const ERR_JOGO_DE_CORPO_CONFLICTS_WITH_ACTION: String = "ERR_JOGO_DE_CORPO_CONFLICTS_WITH_ACTION"
const ERR_BOTE_LIMPO_CONFLICTS_WITH_SLIDE: String = "ERR_BOTE_LIMPO_CONFLICTS_WITH_SLIDE"
const ERR_SKILL_ROLE_MISMATCH: String = "ERR_SKILL_ROLE_MISMATCH"
const ERR_PONTE_CONFLICTS_WITH_SLIDE: String = "ERR_PONTE_CONFLICTS_WITH_SLIDE"
const ERR_REPOSICAO_REQUIRES_PHASE2_PASS: String = "ERR_REPOSICAO_REQUIRES_PHASE2_PASS"
const ERR_LANCAMENTO_TELEGUIADO_REQUIRES_PA: String = "ERR_LANCAMENTO_TELEGUIADO_REQUIRES_PA"


static func is_point_in_own_penalty_area(team_id: int, pos: Vector2) -> bool:
	var pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
	var eps: float = SimConstantsScript.EPSILON
	return (
		pos.x >= pa.position.x - eps
		and pos.x <= pa.end.x + eps
		and pos.y >= pa.position.y - eps
		and pos.y <= pa.end.y + eps
	)


static func parse_param_vec2(raw: Variant) -> Dictionary:
	if raw is Vector2:
		return {"ok": true, "vec": raw}
	if raw is Dictionary:
		var d: Dictionary = raw
		if d.has("x") and d.has("y"):
			return {"ok": true, "vec": Vector2(float(d["x"]), float(d["y"]))}
	if raw is Array:
		var a: Array = raw
		if a.size() >= 2:
			return {"ok": true, "vec": Vector2(float(a[0]), float(a[1]))}
	return {"ok": false, "vec": Vector2.ZERO}


static func get_antecipacao_segment(player: PlayerStateScript, order: PhaseOrderScript) -> Dictionary:
	var invalid: Dictionary = {
		"ok": false,
		"start": Vector2.ZERO,
		"end": Vector2.ZERO,
		"dir": Vector2.RIGHT,
		"length": 0.0,
	}
	if order == null:
		return invalid
	var params: Dictionary = order.skill_params
	var has_start: bool = params.has("seg_start")
	var start_res: Dictionary = parse_param_vec2(params.get("seg_start", null))
	if not has_start and player != null:
		start_res = {"ok": true, "vec": player.position}
	var end_raw: Variant = params.get("seg_end", params.get("target_point", null))
	var end_res: Dictionary = parse_param_vec2(end_raw)
	if not bool(start_res["ok"]) or not bool(end_res["ok"]):
		return invalid
	var seg_start: Vector2 = start_res["vec"]
	var seg_end: Vector2 = end_res["vec"]
	var delta: Vector2 = seg_end - seg_start
	var length: float = delta.length()
	if length <= SimConstantsScript.EPSILON:
		return invalid
	return {
		"ok": true,
		"start": seg_start,
		"end": seg_end,
		"dir": delta / length,
		"length": length,
	}


static func build_chute_colocado_trajectory(
	origin: Vector2,
	target: Vector2,
	curve_side: int = 1
) -> TrajectorySpec:
	var spec: TrajectorySpec = TrajectorySpec.new()
	var chord: Vector2 = target - origin
	var d: float = chord.length()
	if d <= 1e-9:
		spec.is_curved = false
		spec.p0 = origin
		spec.control_point = origin
		spec.p2 = target
		spec.sagitta = 0.0
		return spec

	var sagitta: float = minf(1.6, 0.20 * d)
	var chord_dir: Vector2 = chord / d
	var side: float = -1.0 if curve_side < 0 else 1.0
	var perp: Vector2 = Vector2(-chord_dir.y, chord_dir.x) * side
	var midpoint: Vector2 = origin.lerp(target, 0.5)

	spec.is_curved = true
	spec.p0 = origin
	spec.control_point = midpoint + perp * (2.0 * sagitta)
	spec.p2 = target
	spec.sagitta = sagitta
	return spec


static func build_passe_de_trivela_trajectory(
	origin: Vector2,
	target: Vector2,
	curve_side: int = 1
) -> TrajectorySpec:
	var spec: TrajectorySpec = TrajectorySpec.new()
	var chord: Vector2 = target - origin
	var d: float = chord.length()
	if d <= 1e-9:
		spec.is_curved = false
		spec.p0 = origin
		spec.control_point = origin
		spec.p2 = target
		spec.sagitta = 0.0
		return spec

	var sagitta: float = minf(1.5, 0.25 * d)
	var chord_dir: Vector2 = chord / d
	var side: float = -1.0 if curve_side < 0 else 1.0
	var perp: Vector2 = Vector2(-chord_dir.y, chord_dir.x) * side
	var midpoint: Vector2 = origin.lerp(target, 0.5)

	spec.is_curved = true
	spec.p0 = origin
	spec.control_point = midpoint + perp * (2.0 * sagitta)
	spec.p2 = target
	spec.sagitta = sagitta
	return spec


func validate_skill_order(
	state: MatchStateScript,
	player: PlayerStateScript,
	phase_idx: int,
	order: PhaseOrderScript
) -> Dictionary:
	if order == null or order.skill_id.is_empty():
		return {"ok": true, "error_code": "", "error": ""}

	if player != null and SimConstantsScript.is_valid_skill(order.skill_id):
		var expected_role: int = SimConstantsScript.get_skill_role(order.skill_id)
		if expected_role >= 0 and expected_role != player.role:
			return {
				"ok": false,
				"error_code": ERR_SKILL_ROLE_MISMATCH,
				"error": "Skill '%s' does not match athlete role." % order.skill_id,
			}

	match order.skill_id:
		"bombeta":
			if order.action_type != SimConstantsScript.ActionType.SHOOT:
				return {
					"ok": false,
					"error_code": ERR_SKILL_REQUIRES_SHOT,
					"error": "Bombeta requires a SHOOT order.",
				}
			if order.has_movement():
				return {
					"ok": false,
					"error_code": ERR_BOMBETA_REQUIRES_STATIONARY,
					"error": "Bombeta must be fired stationary (no movement in that phase).",
				}
		"chute_colocado", "cavadinha":
			if order.action_type != SimConstantsScript.ActionType.SHOOT:
				return {
					"ok": false,
					"error_code": ERR_SKILL_REQUIRES_SHOT,
					"error": "Skill '%s' requires a SHOOT order." % order.skill_id,
				}
		"voleio":
			if phase_idx != 2 or order.action_type != SimConstantsScript.ActionType.SHOOT:
				return {
					"ok": false,
					"error_code": ERR_SKILL_REQUIRES_PHASE2_SHOT,
					"error": "Voleio requires a Phase 2 SHOOT order.",
				}
		"corte_seco", "arrancada":
			pass
		"lancamento_cirurgico":
			if (
				order.action_type != SimConstantsScript.ActionType.PASS_HIGH
				and order.action_type != SimConstantsScript.ActionType.PASS_LOW
			):
				return {
					"ok": false,
					"error_code": ERR_SKILL_REQUIRES_PASS,
					"error": "Lançamento Cirúrgico requires a PASS order.",
				}
		"passe_de_trivela", "passe_em_profundidade":
			if order.action_type != SimConstantsScript.ActionType.PASS_LOW:
				return {
					"ok": false,
					"error_code": ERR_SKILL_REQUIRES_GROUND_PASS,
					"error": "Skill '%s' requires a ground PASS_LOW order." % order.skill_id,
				}
		"toca_e_passa":
			if phase_idx != 1 or order.action_type != SimConstantsScript.ActionType.PASS_LOW:
				return {
					"ok": false,
					"error_code": ERR_SKILL_REQUIRES_PHASE1_GROUND_PASS,
					"error": "Toca e Passa requires a Phase 1 ground PASS_LOW order.",
				}
		"dominio_orientado":
			if order.has_ball_action() or order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE:
				return {
					"ok": false,
					"error_code": ERR_DOMINIO_CONFLICTS_WITH_ACTION,
					"error": "Domínio Orientado cannot be combined with a pass, shot, or slide tackle.",
				}
		"parede_pivo":
			if order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE:
				return {
					"ok": false,
					"error_code": ERR_PAREDE_CONFLICTS_WITH_SLIDE,
					"error": "Parede / Pivô cannot be combined with a slide tackle.",
				}
		"antecipacao":
			if order.has_ball_action() or order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE or order.has_movement():
				return {
					"ok": false,
					"error_code": ERR_ANTECIPACAO_CONFLICTS_WITH_ACTION,
					"error": "Antecipação must be armed stationary without ball kicks or slide tackles.",
				}
			var seg: Dictionary = get_antecipacao_segment(player, order)
			if not bool(seg["ok"]):
				return {
					"ok": false,
					"error_code": ERR_ANTECIPACAO_INVALID_SEGMENT,
					"error": "Antecipação requires valid distinct seg_start and seg_end points.",
				}
			var seg_len: float = float(seg["length"])
			if seg_len > ANTECIPACAO_MAX_LENGTH + SimConstantsScript.EPSILON:
				return {
					"ok": false,
					"error_code": ERR_ANTECIPACAO_INVALID_SEGMENT,
					"error": "Antecipação segment exceeds max length of 3.0 cells.",
				}
			var seg_start: Vector2 = seg["start"]
			var seg_end: Vector2 = seg["end"]
			var bounds: Rect2 = SimConstantsScript.FIELD_BOUNDS.grow(SimConstantsScript.EPSILON)
			if not bounds.has_point(seg_start) or not bounds.has_point(seg_end):
				return {
					"ok": false,
					"error_code": ERR_ANTECIPACAO_OUT_OF_RANGE,
					"error": "Antecipação segment endpoints must stay inside the pitch.",
				}
			if player != null:
				var max_reach: float = float(player.get_mov_budget()) + SimConstantsScript.EPSILON
				if player.position.distance_to(seg_start) > max_reach or player.position.distance_to(seg_end) > max_reach:
					return {
						"ok": false,
						"error_code": ERR_ANTECIPACAO_OUT_OF_RANGE,
						"error": "Antecipação segment must lie within the athlete's MOV range.",
					}
		"marcacao_cerrada":
			if state != null and state.current_set_piece != SimConstantsScript.SetPieceType.NONE:
				return {
					"ok": false,
					"error_code": ERR_MARCACAO_BLOCKED_ON_SET_PIECE,
					"error": "Marcação Cerrada is forbidden on all set pieces.",
				}
			if order.has_ball_action() or order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE:
				return {
					"ok": false,
					"error_code": ERR_MARCACAO_REQUIRES_OPPONENT,
					"error": "Marcação Cerrada cannot be combined with a pass, shot, or slide tackle.",
				}
			var mark_target_id: int = order.target_player_id if order.target_player_id >= 0 else int(order.skill_params.get("target_player_id", -1))
			if mark_target_id < 0:
				return {
					"ok": false,
					"error_code": ERR_MARCACAO_REQUIRES_OPPONENT,
					"error": "Marcação Cerrada requires an opposing target_player_id.",
				}
			if state != null and player != null:
				var mark_target: PlayerStateScript = state.get_player(mark_target_id)
				if mark_target == null or mark_target.team_id == player.team_id:
					return {
						"ok": false,
						"error_code": ERR_MARCACAO_REQUIRES_OPPONENT,
						"error": "Marcação Cerrada target must be an opponent athlete.",
					}
		"espelhamento":
			if order.has_ball_action() or order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE or order.has_movement():
				return {
					"ok": false,
					"error_code": ERR_ESPELHAMENTO_CONFLICTS_WITH_ACTION,
					"error": "Espelhamento cannot be combined with fixed waypoints, ball kicks, or slide tackles.",
				}
			var esp_target_id: int = order.target_player_id if order.target_player_id >= 0 else int(order.skill_params.get("target_player_id", -1))
			if esp_target_id < 0:
				return {
					"ok": false,
					"error_code": ERR_ESPELHAMENTO_REQUIRES_OPPONENT,
					"error": "Espelhamento requires an opposing target_player_id.",
				}
			if state != null and player != null:
				var esp_target: PlayerStateScript = state.get_player(esp_target_id)
				if esp_target == null or esp_target.team_id == player.team_id:
					return {
						"ok": false,
						"error_code": ERR_ESPELHAMENTO_REQUIRES_OPPONENT,
						"error": "Espelhamento target must be an opponent athlete.",
					}
				if phase_idx == 1 and player.position.distance_to(esp_target.position) > ESPELHAMENTO_MAX_INIT_DIST + SimConstantsScript.EPSILON:
					return {
						"ok": false,
						"error_code": ERR_ESPELHAMENTO_TARGET_OUT_OF_RANGE,
						"error": "Espelhamento target must start within 4.0 cells.",
					}
		"jogo_de_corpo":
			if order.has_ball_action() or order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE:
				return {
					"ok": false,
					"error_code": ERR_JOGO_DE_CORPO_CONFLICTS_WITH_ACTION,
					"error": "Jogo de Corpo cannot be combined with a pass, shot, or slide tackle.",
				}
		"bote_limpo":
			if order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE:
				return {
					"ok": false,
					"error_code": ERR_BOTE_LIMPO_CONFLICTS_WITH_SLIDE,
					"error": "Bote Limpo cannot be combined with a slide tackle.",
				}
		"ponte":
			if order.action_type == SimConstantsScript.ActionType.SLIDE_TACKLE:
				return {
					"ok": false,
					"error_code": ERR_PONTE_CONFLICTS_WITH_SLIDE,
					"error": "Ponte / Defesa Elástica cannot be combined with a slide tackle.",
				}
		"reposicao_relampago":
			if phase_idx != 2 or (order.action_type != SimConstantsScript.ActionType.PASS_LOW and order.action_type != SimConstantsScript.ActionType.PASS_HIGH):
				return {
					"ok": false,
					"error_code": ERR_REPOSICAO_REQUIRES_PHASE2_PASS,
					"error": "Reposição Relâmpago requires a Phase 2 PASS order.",
				}
		"saida_de_libero":
			pass
		"lancamento_teleguiado":
			if order.action_type != SimConstantsScript.ActionType.PASS_HIGH and order.action_type != SimConstantsScript.ActionType.PASS_LOW:
				return {
					"ok": false,
					"error_code": ERR_SKILL_REQUIRES_PASS,
					"error": "Lançamento Teleguiado requires a PASS order.",
				}
			if player != null and phase_idx == 1:
				var launch_pos: Vector2 = order.get_end_position(player.position)
				if not is_point_in_own_penalty_area(player.team_id, launch_pos):
					return {
						"ok": false,
						"error_code": ERR_LANCAMENTO_TELEGUIADO_REQUIRES_PA,
						"error": "Lançamento Teleguiado must be launched from inside own Penalty Area.",
					}
		_:
			pass

	return {"ok": true, "error_code": "", "error": ""}


func get_turn_modifiers(
	state: MatchStateScript,
	player: PlayerStateScript,
	p1_order: PhaseOrderScript,
	p2_order: PhaseOrderScript
) -> TurnStatModifiers:
	var mods: TurnStatModifiers = TurnStatModifiers.new()
	if state == null or player == null:
		return mods

	if (
		p1_order != null
		and p1_order.skill_id == "corte_seco"
		and player.is_skill_available("corte_seco", state.turn_number)
	):
		mods.dri_bonus += 8
		mods.dodge_slide_tackle = true

	var has_arrancada: bool = (
		((p1_order != null and p1_order.skill_id == "arrancada") or (p2_order != null and p2_order.skill_id == "arrancada"))
		and player.is_skill_available("arrancada", state.turn_number)
	)
	if has_arrancada:
		mods.mov_bonus += 2.0

	if (
		p1_order != null
		and p1_order.skill_id == "toca_e_passa"
		and p1_order.action_type == SimConstantsScript.ActionType.PASS_LOW
		and player.is_skill_available("toca_e_passa", state.turn_number)
	):
		mods.mov_bonus += 2.0

	if p2_order != null and p2_order.action_type == SimConstantsScript.ActionType.SHOOT:
		if (
			player.is_skill_available("voleio", state.turn_number)
			and (p2_order.skill_id == "voleio" or p2_order.skill_id.is_empty())
		):
			mods.allow_phase2_volley = true

	var has_dominio: bool = (
		((p1_order != null and p1_order.skill_id == "dominio_orientado") or (p2_order != null and p2_order.skill_id == "dominio_orientado"))
		and player.is_skill_available("dominio_orientado", state.turn_number)
	)
	if has_dominio:
		mods.skip_control_pause = true

	var has_parede: bool = (
		((p1_order != null and p1_order.skill_id == "parede_pivo") or (p2_order != null and p2_order.skill_id == "parede_pivo"))
		and player.is_skill_available("parede_pivo", state.turn_number)
	)
	if has_parede:
		mods.fis_bonus += 6
		mods.protect_flanks_and_rear = true

	var has_bote_limpo: bool = (
		((p1_order != null and p1_order.skill_id == "bote_limpo") or (p2_order != null and p2_order.skill_id == "bote_limpo"))
		and player.is_skill_available("bote_limpo", state.turn_number)
	)
	if has_bote_limpo:
		mods.def_bonus += BOTE_LIMPO_DEF_BONUS
		mods.interception_radius_bonus += BOTE_LIMPO_RADIUS_BONUS

	var has_ponte: bool = (
		((p1_order != null and p1_order.skill_id == "ponte") or (p2_order != null and p2_order.skill_id == "ponte"))
		and player.is_skill_available("ponte", state.turn_number)
	)
	if has_ponte:
		mods.gk_zone_width_mult = PONTE_WIDTH_MULT
		mods.gk_zone_width_cap = PONTE_WIDTH_CAP

	var has_libero: bool = (
		((p1_order != null and p1_order.skill_id == "saida_de_libero") or (p2_order != null and p2_order.skill_id == "saida_de_libero"))
		and player.is_skill_available("saida_de_libero", state.turn_number)
	)
	if has_libero:
		mods.mov_bonus += SAIDA_LIBERO_MOV_BONUS

	if p2_order != null and p2_order.skill_id == "reposicao_relampago" and player.is_skill_available("reposicao_relampago", state.turn_number):
		mods.skip_control_pause = true

	return mods


func get_action_modifiers(
	state: MatchStateScript,
	player: PlayerStateScript,
	order: PhaseOrderScript
) -> TurnStatModifiers:
	var mods: TurnStatModifiers = TurnStatModifiers.new()
	if state == null or player == null or order == null or order.skill_id.is_empty():
		return mods
	if not player.is_skill_available(order.skill_id, state.turn_number):
		return mods

	match order.skill_id:
		"bombeta":
			mods.windup_override = SimConstantsScript.WINDUP_BOMBETA
			mods.fin_bonus = 4
			mods.fin_cap = 22
			mods.ball_speed_mult = 1.20
		"cavadinha":
			mods.ball_speed_mult = 0.65
			mods.ignore_block_shadow = true
			mods.is_cavadinha = true
		"corte_seco":
			mods.dri_bonus = 8
			mods.dodge_slide_tackle = true
		"voleio":
			mods.allow_phase2_volley = true
		"arrancada":
			mods.mov_bonus = 2.0
		"lancamento_cirurgico":
			mods.pass_accuracy_bonus = 0.15
			mods.pass_extreme_accuracy_cap = 0.50
			mods.dispersion_radius_delta = -1
		"passe_em_profundidade":
			mods.ball_speed_mult = 1.30
		"toca_e_passa":
			mods.mov_bonus = 2.0
		"dominio_orientado":
			mods.skip_control_pause = true
		"parede_pivo":
			mods.fis_bonus = 6
			mods.protect_flanks_and_rear = true
		"bote_limpo":
			mods.def_bonus = BOTE_LIMPO_DEF_BONUS
			mods.interception_radius_bonus = BOTE_LIMPO_RADIUS_BONUS
		"ponte":
			mods.gk_zone_width_mult = PONTE_WIDTH_MULT
			mods.gk_zone_width_cap = PONTE_WIDTH_CAP
		"reposicao_relampago":
			mods.skip_control_pause = true
			mods.windup_mult = REPOSICAO_WINDUP_MULT
			mods.ball_speed_mult = REPOSICAO_SPEED_MULT
		"saida_de_libero":
			mods.mov_bonus = SAIDA_LIBERO_MOV_BONUS
			mods.def_bonus = SAIDA_LIBERO_DEF_GK_BONUS
		"lancamento_teleguiado":
			mods.pass_accuracy_bonus = 0.15
			mods.pass_extreme_accuracy_cap = 0.50
			mods.dispersion_radius_delta = -1
		_:
			pass

	return mods


func modify_ball_trajectory(
	_state: MatchStateScript,
	passer: PlayerStateScript,
	order: PhaseOrderScript,
	origin: Vector2,
	target: Vector2
) -> TrajectorySpec:
	if (
		passer != null
		and order != null
		and order.skill_id == "chute_colocado"
		and order.action_type == SimConstantsScript.ActionType.SHOOT
		and passer.equipped_skills.has("chute_colocado")
	):
		var curve_side: int = int(order.skill_params.get("curve_side", 1))
		return build_chute_colocado_trajectory(origin, target, curve_side)

	if (
		passer != null
		and order != null
		and order.skill_id == "passe_de_trivela"
		and order.action_type == SimConstantsScript.ActionType.PASS_LOW
		and passer.equipped_skills.has("passe_de_trivela")
	):
		var curve_side_triv: int = int(order.skill_params.get("curve_side", 1))
		return build_passe_de_trivela_trajectory(origin, target, curve_side_triv)

	return super.modify_ball_trajectory(_state, passer, order, origin, target)


func should_release_rmb_immediately_on_ball_launch(
	player: PlayerStateScript,
	p1_order: PhaseOrderScript
) -> bool:
	return (
		player != null
		and p1_order != null
		and p1_order.skill_id == "toca_e_passa"
		and p1_order.action_type == SimConstantsScript.ActionType.PASS_LOW
		and player.equipped_skills.has("toca_e_passa")
	)
