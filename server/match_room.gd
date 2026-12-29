class_name MatchRoom
extends RefCounted

## Authoritative isolated match room managing CoreSim, pre-matchmaking preset lock,
## secrecy before lock, server-side order validation, crypto turn_seed, 20 Hz packets,
## clocks (25s + 60s bank), 45s tech pause, 60s reconnect token & replay history, and AFK rules
## (GDD v1.7 Sections 1, 7, 8.2).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const SimGeometryScript: GDScript = preload("res://core_sim/sim_geometry.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const TiebreakersScript: GDScript = preload("res://core_sim/tiebreakers.gd")
const SkillHooksScript: GDScript = preload("res://core_sim/skill_hooks.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")

enum RoomState {
	LOBBY = 0,
	PLANNING = 1,
	PAUSED_TECH = 2,
	PENALTY_PLANNING = 3,
	FINISHED = 4,
	RESOLVING = 5,
}


class RoomConfig:
	extends RefCounted

	var turns_per_half: int = 15
	var turn_time_seconds: float = 25.0
	var bank_time_seconds: float = 60.0
	var penalty_time_seconds: float = 10.0
	var reconnect_window_seconds: float = 60.0
	var tech_pause_max_seconds: float = 45.0
	var tech_pauses_per_player: int = 1
	var afk_warning_threshold: int = 2
	var afk_wo_threshold: int = 3
	var tiebreaker_mode: String = "ranked" # ranked | draw | golden_goal | tactical_penalties | auto_penalties
	var golden_goal_turns: int = 3
	var ranked_mode: bool = true
	var clocks_enabled: bool = true
	var afk_enabled: bool = true
	var sync_playback_window: bool = false
	var playback_margin_seconds: float = 1.0
	var playback_max_wait_seconds: float = 15.0


class PlayerSlot:
	extends RefCounted

	var team_id: int = SimConstantsScript.TeamSide.LEFT
	var player_uid: String = ""
	var display_name: String = ""
	var session_token: String = ""
	var joined: bool = false
	var connected: bool = false
	var preset: TeamPresetScript = null
	var preset_locked: bool = false

	var turn_remaining: float = 25.0
	var bank_remaining: float = 60.0
	var penalty_remaining: float = 10.0

	var tech_pauses_used: int = 0
	var consecutive_timeouts: int = 0
	var disconnected_elapsed: float = 0.0
	var reconnect_expired: bool = false

	var pending_orders: TurnOrdersScript = null
	var confirmed: bool = false
	var timed_out_this_turn: bool = false
	var playback_acked: bool = false
	var rematch_requested: bool = false

	var pending_penalty_y: float = SimConstantsScript.CENTER_Y
	var penalty_submitted: bool = false
	var penalty_timed_out: bool = false


var room_id: String = ""
var config: RoomConfig = RoomConfig.new()
var room_state: int = RoomState.LOBBY
var match_state: MatchStateScript = null
var skill_hooks: SkillHooksScript = SkillEngineScript.new()
var penalty_shootout: TiebreakersScript.TacticalPenaltyShootout = null
var finish_reason: String = ""

var turn_history: Array[Dictionary] = []
var penalty_history: Array[Dictionary] = []

var seed_generator: Callable = Callable(ServerProtocolScript, "generate_crypto_seed")
var token_generator: Callable = Callable(ServerProtocolScript, "generate_session_token")

var _slots: Dictionary = {} # team_id (int) -> PlayerSlot
var _outbox: Dictionary = {} # team_id (int) -> Array[Dictionary]
var _seq_counter: int = 0
var _phase_before_pause: int = RoomState.PLANNING
var _tech_pause_team: int = -1
var _tech_pause_remaining: float = 0.0
var _penalty_kick_index: int = 0
var _resolve_timer: float = 0.0
var _last_resolved_turn: int = 0
var _clock_sync_accum: float = 0.0


func _init(p_room_id: String = "room_0", p_config: RoomConfig = null) -> void:
	room_id = p_room_id
	if p_config != null:
		config = p_config
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = PlayerSlot.new()
		slot.team_id = side
		slot.turn_remaining = config.turn_time_seconds
		slot.bank_remaining = config.bank_time_seconds
		slot.penalty_remaining = config.penalty_time_seconds
		_slots[side] = slot
		_outbox[side] = []


func get_slot(team_id: int) -> PlayerSlot:
	return _slots.get(team_id, null) as PlayerSlot


func get_tech_pause_team() -> int:
	return _tech_pause_team


func get_tech_pause_remaining() -> float:
	return _tech_pause_remaining


func is_match_started() -> bool:
	return match_state != null


func get_clocks_dict() -> Dictionary:
	var left: PlayerSlot = get_slot(SimConstantsScript.TeamSide.LEFT)
	var right: PlayerSlot = get_slot(SimConstantsScript.TeamSide.RIGHT)
	return {
		"left": {
			"turn_remaining": left.turn_remaining,
			"bank_remaining": left.bank_remaining,
			"penalty_remaining": left.penalty_remaining,
			"tech_pauses_remaining": maxi(0, config.tech_pauses_per_player - left.tech_pauses_used),
			"consecutive_timeouts": left.consecutive_timeouts,
		},
		"right": {
			"turn_remaining": right.turn_remaining,
			"bank_remaining": right.bank_remaining,
			"penalty_remaining": right.penalty_remaining,
			"tech_pauses_remaining": maxi(0, config.tech_pauses_per_player - right.tech_pauses_used),
			"consecutive_timeouts": right.consecutive_timeouts,
		},
		"tech_pause_active": room_state == RoomState.PAUSED_TECH,
		"tech_pause_team": _tech_pause_team,
		"tech_pause_remaining": _tech_pause_remaining,
	}


func pop_messages(team_id: int) -> Array[Dictionary]:
	if not _outbox.has(team_id):
		return []
	var raw: Array = _outbox[team_id] as Array
	var out: Array[Dictionary] = []
	for item: Variant in raw:
		if item is Dictionary:
			out.append(item as Dictionary)
	raw.clear()
	return out


func peek_messages(team_id: int) -> Array[Dictionary]:
	if not _outbox.has(team_id):
		return []
	var raw: Array = _outbox[team_id] as Array
	var out: Array[Dictionary] = []
	for item: Variant in raw:
		if item is Dictionary:
			out.append((item as Dictionary).duplicate(true))
	return out


# ------------------------------------------------------------------------------
# Matchmaking / Preset Locking & Join Flow
# ------------------------------------------------------------------------------
func lock_preset_pre_matchmaking(team_id: int, preset: TeamPresetScript) -> Dictionary:
	return _lock_preset_internal(team_id, preset, false)


func join_player(
	team_id: int,
	player_uid: String,
	optional_preset: TeamPresetScript = null
) -> Dictionary:
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM, "error": "Invalid team_id."}
	var slot: PlayerSlot = get_slot(team_id)
	if slot.joined and slot.connected:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ROOM_FULL, "error": "Team slot already occupied."}

	slot.player_uid = player_uid
	if slot.session_token.is_empty():
		slot.session_token = str(token_generator.call())
	slot.joined = true
	slot.connected = true
	slot.disconnected_elapsed = 0.0
	slot.reconnect_expired = false

	_send_to_team(team_id, ServerProtocolScript.MSG_JOINED_ROOM, {
		"team_id": team_id,
		"player_uid": player_uid,
		"session_token": slot.session_token,
		"preset_locked": slot.preset_locked,
		"ranked_mode": config.ranked_mode,
		"turns_per_half": config.turns_per_half,
		"turn_time_seconds": config.turn_time_seconds,
		"bank_time_seconds": config.bank_time_seconds,
	})

	if optional_preset != null:
		var lock_res: Dictionary = lock_preset(team_id, optional_preset)
		if not bool(lock_res.get("ok", false)):
			return {
				"ok": false,
				"session_token": slot.session_token,
				"error_code": str(lock_res.get("error_code", "")),
				"error_codes": lock_res.get("error_codes", []),
				"errors": lock_res.get("errors", []),
			}
	else:
		start_match_if_ready()

	return {"ok": true, "team_id": team_id, "session_token": slot.session_token}


func lock_preset(team_id: int, preset: TeamPresetScript) -> Dictionary:
	return _lock_preset_internal(team_id, preset, true)


func _lock_preset_internal(
	team_id: int,
	preset: TeamPresetScript,
	notify_players: bool
) -> Dictionary:
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM, "errors": ["Invalid team_id."]}

	var slot: PlayerSlot = get_slot(team_id)
	if slot.preset_locked or room_state != RoomState.LOBBY:
		if notify_players:
			_send_to_team(team_id, ServerProtocolScript.MSG_PRESET_REJECTED, {
				"team_id": team_id,
				"error_codes": [ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED],
				"errors": ["Preset is already locked for this match."],
			})
		return {
			"ok": false,
			"error_code": ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED,
			"error_codes": [ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED],
			"errors": ["Preset is already locked for this match."],
		}

	if preset == null:
		if notify_players:
			_send_to_team(team_id, ServerProtocolScript.MSG_PRESET_REJECTED, {
				"team_id": team_id,
				"error_codes": [PresetValidatorScript.ERR_NULL_PRESET],
				"errors": ["TeamPreset cannot be null."],
			})
		return {
			"ok": false,
			"error_code": PresetValidatorScript.ERR_NULL_PRESET,
			"error_codes": [PresetValidatorScript.ERR_NULL_PRESET],
			"errors": ["TeamPreset cannot be null."],
		}

	if preset.team_side != team_id:
		if notify_players:
			_send_to_team(team_id, ServerProtocolScript.MSG_PRESET_REJECTED, {
				"team_id": team_id,
				"error_codes": [PresetValidatorScript.ERR_INVALID_TEAM_SIDE],
				"errors": ["Preset team_side %d does not match slot team_id %d." % [preset.team_side, team_id]],
			})
		return {
			"ok": false,
			"error_code": PresetValidatorScript.ERR_INVALID_TEAM_SIDE,
			"error_codes": [PresetValidatorScript.ERR_INVALID_TEAM_SIDE],
			"errors": ["Preset team_side does not match slot team_id."],
		}

	var val_res: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(preset, false)
	if not val_res.is_valid:
		if notify_players:
			_send_to_team(team_id, ServerProtocolScript.MSG_PRESET_REJECTED, {
				"team_id": team_id,
				"error_codes": val_res.error_codes,
				"errors": val_res.errors,
				"total_cost": val_res.total_cost,
			})
		return {
			"ok": false,
			"error_code": val_res.error_codes[0] if not val_res.error_codes.is_empty() else "ERR_INVALID_PRESET",
			"error_codes": val_res.error_codes,
			"errors": val_res.errors,
			"total_cost": val_res.total_cost,
		}

	slot.preset = preset.duplicate_preset() as TeamPresetScript
	slot.preset_locked = true

	if notify_players:
		_send_to_team(team_id, ServerProtocolScript.MSG_PRESET_LOCKED, {
			"team_id": team_id,
			"total_cost": val_res.total_cost,
			"locked": true,
		})
		var opponent_id: int = 1 - team_id
		var opp_slot: PlayerSlot = get_slot(opponent_id)
		if opp_slot.joined:
			# Secrecy: opponent only learns readiness, NEVER attributes/skills/formation before kickoff
			_send_to_team(opponent_id, ServerProtocolScript.MSG_OPPONENT_READY, {
				"phase": "lobby",
				"team_id": team_id,
				"preset_locked": true,
			})

	start_match_if_ready()
	return {"ok": true, "total_cost": val_res.total_cost}


func start_match_if_ready() -> bool:
	if room_state != RoomState.LOBBY:
		return false
	var left: PlayerSlot = get_slot(SimConstantsScript.TeamSide.LEFT)
	var right: PlayerSlot = get_slot(SimConstantsScript.TeamSide.RIGHT)
	if not left.joined or not right.joined:
		return false
	if not left.preset_locked or not right.preset_locked:
		return false

	var kickoff_seed: int = _next_crypto_seed()
	var rng: RandomNumberGenerator = MatchRulesScript.make_rng(kickoff_seed)
	var kickoff_team: int = rng.randi() % 2

	match_state = MatchStateScript.create_from_presets(
		left.preset,
		right.preset,
		config.turns_per_half,
		kickoff_team
	)
	MatchRulesScript.setup_kickoff(match_state, kickoff_team)

	room_state = RoomState.PLANNING
	_reset_turn_planning_state(true)

	var left_dict: Dictionary = ServerProtocolScript.team_preset_to_dict(left.preset)
	var right_dict: Dictionary = ServerProtocolScript.team_preset_to_dict(right.preset)
	var state_dict: Dictionary = ServerProtocolScript.match_state_to_dict(match_state)

	_broadcast(ServerProtocolScript.MSG_MATCH_STARTED, {
		"kickoff_team": kickoff_team,
		"kickoff_seed": kickoff_seed,
		"presets": {
			"left": left_dict,
			"right": right_dict,
		},
		"state": state_dict,
		"clocks": get_clocks_dict(),
	})
	return true


# ------------------------------------------------------------------------------
# Message Dispatcher (Shared Interface with WsServer & LocalMatchHost)
# ------------------------------------------------------------------------------
func handle_client_message(team_id: int, msg: Dictionary) -> Dictionary:
	var msg_type: String = str(msg.get("type", ""))
	var payload_var: Variant = msg.get("payload", {})
	var payload: Dictionary = payload_var as Dictionary if payload_var is Dictionary else {}

	match msg_type:
		ServerProtocolScript.MSG_PING:
			_send_to_team(team_id, ServerProtocolScript.MSG_PONG, {
				"client_time": payload.get("client_time", 0),
			})
			return {"ok": true}
		ServerProtocolScript.MSG_LOCK_PRESET:
			var preset_raw: Variant = payload.get("preset", payload)
			if not (preset_raw is Dictionary):
				_send_error(team_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Invalid preset payload.")
				return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_MESSAGE}
			var preset: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(preset_raw as Dictionary)
			return lock_preset(team_id, preset)
		ServerProtocolScript.MSG_SUBMIT_ORDERS:
			var orders_raw: Variant = payload.get("orders", payload)
			if not (orders_raw is Dictionary):
				_send_error(team_id, ServerProtocolScript.ERR_MALFORMED_ORDERS, "Invalid orders payload.")
				return {"ok": false, "error_code": ServerProtocolScript.ERR_MALFORMED_ORDERS}
			return submit_turn_orders_dict(team_id, orders_raw as Dictionary)
		ServerProtocolScript.MSG_SUBMIT_PENALTY:
			var aim_y: float = float(payload.get("y", SimConstantsScript.CENTER_Y))
			return submit_penalty_choice(team_id, aim_y)
		ServerProtocolScript.MSG_RECONNECT:
			var token: String = str(payload.get("session_token", ""))
			return handle_reconnect(team_id, token)
		ServerProtocolScript.MSG_REQUEST_SNAPSHOT:
			return send_snapshot_to_team(team_id)
		ServerProtocolScript.MSG_PLAYBACK_ACK:
			var ack_turn: int = int(payload.get("turn_number", _last_resolved_turn))
			return handle_playback_ack(team_id, ack_turn)
		ServerProtocolScript.MSG_FORFEIT_MATCH:
			return handle_forfeit(team_id)
		ServerProtocolScript.MSG_REQUEST_REMATCH:
			return request_rematch(team_id)
		_:
			_send_error(team_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Unknown message type '%s'." % msg_type)
			return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_MESSAGE}


# ------------------------------------------------------------------------------
# Server-Side Order Validation & Secrecy Lock
# ------------------------------------------------------------------------------
func submit_turn_orders(team_id: int, orders: TurnOrdersScript) -> Dictionary:
	return submit_turn_orders_dict(team_id, ServerProtocolScript.turn_orders_to_dict(orders))


func submit_turn_orders_dict(team_id: int, raw_orders_dict: Dictionary) -> Dictionary:
	var val: Dictionary = validate_server_orders(team_id, raw_orders_dict)
	if not bool(val.get("valid", false)):
		var err_codes: Array[String] = val.get("error_codes", []) as Array[String]
		var err_msgs: Array[String] = val.get("errors", []) as Array[String]
		_send_to_team(team_id, ServerProtocolScript.MSG_ORDERS_REJECTED, {
			"team_id": team_id,
			"turn_number": match_state.turn_number if match_state != null else 0,
			"error_codes": err_codes,
			"errors": err_msgs,
		})
		return {
			"ok": false,
			"error_codes": err_codes,
			"errors": err_msgs,
		}

	var slot: PlayerSlot = get_slot(team_id)
	var accepted_orders: TurnOrdersScript = val["orders"] as TurnOrdersScript
	slot.pending_orders = accepted_orders
	slot.confirmed = true
	slot.timed_out_this_turn = false
	slot.consecutive_timeouts = 0

	_send_to_team(team_id, ServerProtocolScript.MSG_ORDERS_ACCEPTED, {
		"team_id": team_id,
		"turn_number": match_state.turn_number,
		"confirmed": true,
	})

	var opponent_id: int = 1 - team_id
	_send_to_team(opponent_id, ServerProtocolScript.MSG_OPPONENT_READY, {
		"phase": "planning",
		"turn_number": match_state.turn_number,
		"team_id": team_id,
		"confirmed": true,
	})

	_try_resolve_locked_turn()
	return {"ok": true, "turn_number": match_state.turn_number}


func validate_server_orders(team_id: int, raw_orders_dict: Dictionary) -> Dictionary:
	var error_codes: Array[String] = []
	var errors: Array[String] = []

	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		error_codes.append(ServerProtocolScript.ERR_INVALID_TEAM)
		errors.append("[%s] Invalid team_id %d." % [ServerProtocolScript.ERR_INVALID_TEAM, team_id])
		return {"valid": false, "error_codes": error_codes, "errors": errors}

	if room_state != RoomState.PLANNING or match_state == null:
		error_codes.append(ServerProtocolScript.ERR_INVALID_PHASE)
		errors.append("[%s] Room is not in PLANNING phase." % ServerProtocolScript.ERR_INVALID_PHASE)
		return {"valid": false, "error_codes": error_codes, "errors": errors}

	var slot: PlayerSlot = get_slot(team_id)
	if slot.confirmed:
		error_codes.append(ServerProtocolScript.ERR_ALREADY_CONFIRMED)
		errors.append("[%s] Team %d already confirmed orders for turn %d." % [
			ServerProtocolScript.ERR_ALREADY_CONFIRMED,
			team_id,
			match_state.turn_number,
		])
		return {"valid": false, "error_codes": error_codes, "errors": errors}

	var raw_check: Dictionary = ServerProtocolScript.validate_raw_orders_dict(raw_orders_dict)
	if not bool(raw_check.get("valid", false)):
		return {
			"valid": false,
			"error_codes": raw_check.get("error_codes", []),
			"errors": raw_check.get("errors", []),
		}

	var orders: TurnOrdersScript = ServerProtocolScript.turn_orders_from_dict(raw_orders_dict)
	if orders == null:
		error_codes.append(ServerProtocolScript.ERR_MALFORMED_ORDERS)
		errors.append("[%s] Could not parse TurnOrders." % ServerProtocolScript.ERR_MALFORMED_ORDERS)
		return {"valid": false, "error_codes": error_codes, "errors": errors}

	if orders.turn_number != match_state.turn_number:
		error_codes.append(ServerProtocolScript.ERR_TURN_MISMATCH)
		errors.append("[%s] Expected turn %d, got %d." % [
			ServerProtocolScript.ERR_TURN_MISMATCH,
			match_state.turn_number,
			orders.turn_number,
		])
		return {"valid": false, "error_codes": error_codes, "errors": errors}

	# Authoritatively bind orders.team_id to the authenticated sender slot
	orders.team_id = team_id

	# 1. CoreSim geometric/MOV/slide-tackle/goal-aim/set-piece validation
	var core_val: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(
		match_state,
		orders,
		skill_hooks
	)
	if not core_val.is_valid:
		error_codes.append_array(core_val.error_codes)
		errors.append_array(core_val.errors)

	# 2. Server-side skill ownership, N + cd cooldowns, set-piece restrictions, and Voleio filter
	_validate_skills_and_cooldowns(orders, error_codes, errors)
	_validate_voleio_filter(orders, error_codes, errors)
	_validate_set_piece_exclusion_strict(orders, error_codes, errors)

	return {
		"valid": error_codes.is_empty(),
		"orders": orders,
		"error_codes": error_codes,
		"errors": errors,
	}


func _validate_skills_and_cooldowns(
	orders: TurnOrdersScript,
	error_codes: Array[String],
	errors: Array[String]
) -> void:
	var ordered_ids: Array[int] = orders.get_ordered_player_ids()
	for pid: int in ordered_ids:
		var p: PlayerStateScript = match_state.get_player(pid)
		if p == null or p.team_id != orders.team_id:
			continue

		var p1: PhaseOrderScript = orders.get_phase1(pid)
		var p2: PhaseOrderScript = orders.get_phase2(pid)

		if p1 != null and p2 != null and not p1.skill_id.is_empty() and p1.skill_id == p2.skill_id:
			error_codes.append(ServerProtocolScript.ERR_DUPLICATE_SKILL_IN_TURN)
			errors.append("[%s] Player %d cannot trigger skill '%s' twice in one turn." % [
				ServerProtocolScript.ERR_DUPLICATE_SKILL_IN_TURN,
				pid,
				p1.skill_id,
			])

		for po: PhaseOrderScript in [p1, p2]:
			if po == null or po.skill_id.is_empty():
				continue
			if not SimConstantsScript.is_valid_skill(po.skill_id):
				error_codes.append(PresetValidatorScript.ERR_UNKNOWN_SKILL)
				errors.append("[%s] Unknown skill '%s' on player %d." % [
					PresetValidatorScript.ERR_UNKNOWN_SKILL,
					po.skill_id,
					pid,
				])
				continue
			if not p.equipped_skills.has(po.skill_id):
				error_codes.append(ServerProtocolScript.ERR_SKILL_NOT_EQUIPPED)
				errors.append("[%s] Player %d does not have skill '%s' equipped." % [
					ServerProtocolScript.ERR_SKILL_NOT_EQUIPPED,
					pid,
					po.skill_id,
				])
				continue
			if not p.is_skill_available(po.skill_id, match_state.turn_number):
				var ready_turn: int = int(p.skill_available_turn.get(po.skill_id, 0))
				error_codes.append(ServerProtocolScript.ERR_SKILL_ON_COOLDOWN)
				errors.append("[%s] Skill '%s' on player %d is on cooldown until turn %d." % [
					ServerProtocolScript.ERR_SKILL_ON_COOLDOWN,
					po.skill_id,
					pid,
					ready_turn,
				])
			if (
				po.skill_id == "marcacao_cerrada"
				and match_state.current_set_piece != SimConstantsScript.SetPieceType.NONE
			):
				error_codes.append(ServerProtocolScript.ERR_SKILL_BLOCKED_ON_SET_PIECE)
				errors.append("[%s] Marcação Cerrada cannot be used on set pieces." % [
					ServerProtocolScript.ERR_SKILL_BLOCKED_ON_SET_PIECE,
				])


func _validate_voleio_filter(
	orders: TurnOrdersScript,
	error_codes: Array[String],
	errors: Array[String]
) -> void:
	# GDD 4: Any Phase 2 shot after receiving a direct pass in the same turn requires Voleio.
	# If the player started with the ball (or ball started loose / after teammate P1 shot rebound),
	# shooting in Phase 2 is allowed without Voleio.
	var team_players: Array[PlayerStateScript] = match_state.get_team_players(orders.team_id)
	var team_has_p1_pass_to: Dictionary = {} # receiver_id -> bool
	var team_has_any_p1_pass: bool = false
	var team_has_p1_shot: bool = false

	for mate: PlayerStateScript in team_players:
		var mate_p1: PhaseOrderScript = orders.get_phase1(mate.player_id)
		if mate_p1 == null:
			continue
		if (
			mate_p1.action_type == SimConstantsScript.ActionType.PASS_LOW
			or mate_p1.action_type == SimConstantsScript.ActionType.PASS_HIGH
		):
			team_has_any_p1_pass = true
			if mate_p1.target_player_id >= 0:
				team_has_p1_pass_to[mate_p1.target_player_id] = true
		elif mate_p1.action_type == SimConstantsScript.ActionType.SHOOT:
			team_has_p1_shot = true

	for pid: int in orders.get_ordered_player_ids():
		var p: PlayerStateScript = match_state.get_player(pid)
		if p == null or p.team_id != orders.team_id:
			continue
		var p2: PhaseOrderScript = orders.get_phase2(pid)
		if p2 == null or p2.action_type != SimConstantsScript.ActionType.SHOOT:
			continue

		if p.has_ball or not match_state.ball.is_owned():
			continue

		# Teammate started with ball and is NOT shooting in P1 (so only way p shoots in P2 is after a pass)
		var is_direct_pass_receiver: bool = team_has_p1_pass_to.has(pid) or (team_has_any_p1_pass and not team_has_p1_shot)
		if not is_direct_pass_receiver:
			continue

		var has_voleio_ready: bool = (
			p.equipped_skills.has("voleio")
			and p.is_skill_available("voleio", match_state.turn_number)
		)
		if not has_voleio_ready:
			error_codes.append(CoreSimScript.ERR_VOLEIO_REQUIRED)
			errors.append("[%s] Player %d requires ready Voleio skill to shoot in Phase 2 after receiving a direct pass." % [
				CoreSimScript.ERR_VOLEIO_REQUIRED,
				pid,
			])


func _validate_set_piece_exclusion_strict(
	orders: TurnOrdersScript,
	error_codes: Array[String],
	errors: Array[String]
) -> void:
	if (
		match_state.current_set_piece != SimConstantsScript.SetPieceType.THROW_IN
		and match_state.current_set_piece != SimConstantsScript.SetPieceType.CORNER
	):
		return
	if orders.team_id == match_state.set_piece_team:
		return

	var eps: float = SimConstantsScript.EPSILON
	for pid: int in orders.get_ordered_player_ids():
		var p: PlayerStateScript = match_state.get_player(pid)
		if p == null or p.team_id != orders.team_id:
			continue
		var p1: PhaseOrderScript = orders.get_phase1(pid)
		if p1 != null and not p1.has_movement():
			if p.position.distance_to(match_state.set_piece_spot) <= SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS + eps:
				if not error_codes.has(CoreSimScript.ERR_EXCLUSION_ZONE_VIOLATION):
					error_codes.append(CoreSimScript.ERR_EXCLUSION_ZONE_VIOLATION)
					errors.append("[%s] Opponent %d starts inside <= 2.5 exclusion zone." % [
						CoreSimScript.ERR_EXCLUSION_ZONE_VIOLATION,
						pid,
					])


# ------------------------------------------------------------------------------
# Simulation Execution, Crypto turn_seed & 20 Hz + Events Broadcast
# ------------------------------------------------------------------------------
func _try_resolve_locked_turn() -> void:
	if room_state != RoomState.PLANNING or match_state == null:
		return
	var left: PlayerSlot = get_slot(SimConstantsScript.TeamSide.LEFT)
	var right: PlayerSlot = get_slot(SimConstantsScript.TeamSide.RIGHT)
	if not left.confirmed or not right.confirmed:
		return

	var l_orders: TurnOrdersScript = left.pending_orders
	if l_orders == null:
		l_orders = TurnOrdersScript.new()
		l_orders.team_id = SimConstantsScript.TeamSide.LEFT
		l_orders.turn_number = match_state.turn_number
	var r_orders: TurnOrdersScript = right.pending_orders
	if r_orders == null:
		r_orders = TurnOrdersScript.new()
		r_orders.team_id = SimConstantsScript.TeamSide.RIGHT
		r_orders.turn_number = match_state.turn_number

	# Crypto turn_seed drawn ONLY AFTER both players have locked
	var post_lock_seed: int = _next_crypto_seed()
	match_state.turn_seed = post_lock_seed
	var turn_played: int = match_state.turn_number

	var recorder: TurnRecorderScript = TurnRecorderScript.new()
	var turn_result: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(
		match_state,
		l_orders,
		r_orders,
		true,
		recorder,
		skill_hooks
	)

	var packet_bytes: PackedByteArray = PacketCodecScript.encode_turn_packet(recorder)
	var packet_dict: Dictionary = PacketCodecScript.to_dict(recorder)
	var packet_b64: String = Marshalls.raw_to_base64(packet_bytes)
	var playback_dur: float = maxf(0.5, recorder.duration)

	var history_entry: Dictionary = {
		"turn_number": turn_played,
		"turn_seed": post_lock_seed,
		"packet_b64": packet_b64,
	}
	turn_history.append(history_entry)

	var phase_transition: Dictionary = _apply_post_turn_progression(turn_result)

	_broadcast(ServerProtocolScript.MSG_TURN_RESOLVED, {
		"turn_number": turn_played,
		"turn_seed": post_lock_seed,
		"packet_b64": packet_b64,
		"packet": packet_dict,
		"playback_duration": playback_dur,
		"phase_transition": phase_transition,
		"state": ServerProtocolScript.match_state_to_dict(match_state),
		"clocks": get_clocks_dict(),
	})

	if room_state == RoomState.FINISHED:
		_broadcast(ServerProtocolScript.MSG_MATCH_FINISHED, {
			"winner_team": match_state.winner_team,
			"score_left": match_state.score_left,
			"score_right": match_state.score_right,
			"reason": finish_reason,
		})
	elif room_state == RoomState.PENALTY_PLANNING:
		_start_next_penalty_kick()
	elif config.sync_playback_window:
		room_state = RoomState.RESOLVING
		_last_resolved_turn = turn_played
		_resolve_timer = minf(config.playback_max_wait_seconds, playback_dur + config.playback_margin_seconds)
		for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
			var ack_slot: PlayerSlot = get_slot(side)
			if ack_slot != null:
				ack_slot.playback_acked = false
		_reset_turn_planning_state(false)
	else:
		_reset_turn_planning_state(false)


func _apply_post_turn_progression(turn_result: CoreSimScript.TurnResult) -> Dictionary:
	var info: Dictionary = {
		"half_ended": false,
		"match_ended": false,
		"tied": false,
		"entered_golden_goal": false,
		"entered_penalties": false,
		"extra_corner_granted": false,
	}

	if (
		match_state.phase == SimConstantsScript.MatchPhase.FIRST_HALF
		or match_state.phase == SimConstantsScript.MatchPhase.SECOND_HALF
	):
		var adv: Dictionary = MatchRulesScript.advance_half_or_match(match_state, turn_result)
		info["half_ended"] = bool(adv.get("half_ended", false))
		info["match_ended"] = bool(adv.get("match_ended", false))
		info["tied"] = bool(adv.get("tied", false))
		info["extra_corner_granted"] = bool(adv.get("extra_corner_granted", false))

		if bool(info["half_ended"]) and match_state.half == 2 and not bool(info["match_ended"]):
			_reset_banks_for_new_period()
			return info

		if bool(info["match_ended"]):
			room_state = RoomState.FINISHED
			finish_reason = "regulation_complete"
			return info

		if bool(info["tied"]):
			_enter_tiebreaker_after_regulation(info)
			return info

		_setup_next_set_piece_if_stoppage(turn_result)
		return info

	if match_state.phase == SimConstantsScript.MatchPhase.GOLDEN_GOAL:
		var gg_eval: Dictionary = TiebreakersScript.evaluate_golden_goal_turn(match_state)
		if bool(gg_eval.get("ended", false)):
			room_state = RoomState.FINISHED
			finish_reason = "golden_goal"
			info["match_ended"] = true
			return info
		if bool(gg_eval.get("go_to_penalties", false)):
			_start_penalty_tiebreaker(info)
			return info
		_setup_next_set_piece_if_stoppage(turn_result)
		return info

	return info


func _enter_tiebreaker_after_regulation(info: Dictionary) -> void:
	match config.tiebreaker_mode:
		"draw":
			match_state.phase = SimConstantsScript.MatchPhase.FINISHED
			match_state.winner_team = -1
			room_state = RoomState.FINISHED
			finish_reason = "draw"
			info["match_ended"] = true
		"tactical_penalties":
			_start_penalty_tiebreaker(info)
		"auto_penalties":
			var auto_seed: int = _next_crypto_seed()
			var auto_res: TiebreakersScript.AutoShootoutResult = TiebreakersScript.resolve_auto_penalty_shootout(
				match_state,
				auto_seed,
				SimConstantsScript.TeamSide.LEFT
			)
			match_state.phase = SimConstantsScript.MatchPhase.FINISHED
			match_state.winner_team = auto_res.winner_team
			room_state = RoomState.FINISHED
			finish_reason = "auto_penalties"
			info["match_ended"] = true
			info["auto_shootout"] = {
				"seed": auto_seed,
				"score_left": auto_res.score_left,
				"score_right": auto_res.score_right,
				"winner_team": auto_res.winner_team,
				"kicks": auto_res.kicks,
			}
		_:
			# "ranked" or "golden_goal": 1 block of Golden Goal (3 turns)
			var gg_seed: int = _next_crypto_seed()
			TiebreakersScript.start_golden_goal(match_state, gg_seed, config.golden_goal_turns)
			_reset_banks_for_new_period()
			info["entered_golden_goal"] = true


func _start_penalty_tiebreaker(info: Dictionary) -> void:
	if config.tiebreaker_mode == "auto_penalties":
		var auto_seed: int = _next_crypto_seed()
		var auto_res: TiebreakersScript.AutoShootoutResult = TiebreakersScript.resolve_auto_penalty_shootout(
			match_state,
			auto_seed,
			SimConstantsScript.TeamSide.LEFT
		)
		match_state.phase = SimConstantsScript.MatchPhase.FINISHED
		match_state.winner_team = auto_res.winner_team
		room_state = RoomState.FINISHED
		finish_reason = "auto_penalties"
		info["match_ended"] = true
		return

	match_state.phase = SimConstantsScript.MatchPhase.PENALTY_SHOOTOUT
	penalty_shootout = TiebreakersScript.create_tactical_shootout(
		match_state,
		SimConstantsScript.TeamSide.LEFT
	)
	_penalty_kick_index = 0
	room_state = RoomState.PENALTY_PLANNING
	info["entered_penalties"] = true


func _setup_next_set_piece_if_stoppage(turn_result: CoreSimScript.TurnResult) -> void:
	if turn_result == null or not turn_result.ended_by_stoppage:
		return
	match turn_result.next_set_piece:
		SimConstantsScript.SetPieceType.KICKOFF:
			MatchRulesScript.setup_kickoff(match_state, turn_result.next_set_piece_team)
		SimConstantsScript.SetPieceType.THROW_IN:
			MatchRulesScript.setup_throw_in(match_state, turn_result.next_set_piece_team, turn_result.next_set_piece_spot)
		SimConstantsScript.SetPieceType.GOAL_KICK:
			MatchRulesScript.setup_goal_kick(match_state, turn_result.next_set_piece_team)
		SimConstantsScript.SetPieceType.CORNER:
			MatchRulesScript.setup_corner(
				match_state,
				turn_result.next_set_piece_team,
				Vector2i(int(round(turn_result.next_set_piece_spot.x)), int(round(turn_result.next_set_piece_spot.y)))
			)
		SimConstantsScript.SetPieceType.NONE:
			if turn_result.stoppage_reason == "offside":
				_setup_offside_restart(turn_result.next_set_piece_team, turn_result.next_set_piece_spot)


func _setup_offside_restart(defending_team: int, spot: Vector2) -> void:
	var best_p: PlayerStateScript = null
	var best_dist: float = 1e9
	for p: PlayerStateScript in match_state.players:
		if p == null:
			continue
		p.has_ball = false
		p.is_offside_flagged = false
		if p.team_id == defending_team:
			var d: float = p.position.distance_to(spot)
			if d < best_dist:
				best_dist = d
				best_p = p
	var restart_cell: Vector2i = Vector2i(
		clampi(int(round(spot.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X),
		clampi(int(round(spot.y)), SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
	)
	var restart_pos: Vector2 = Vector2(restart_cell)
	if best_p != null:
		best_p.position = restart_pos
		best_p.prev_position = restart_pos
		best_p.has_ball = true
		match_state.ball.set_owned_by(best_p.player_id, best_p.team_id, restart_pos)
	else:
		match_state.ball.set_loose_at(restart_pos)


# ------------------------------------------------------------------------------
# Tactical Penalty Shootout Planning
# ------------------------------------------------------------------------------
func _start_next_penalty_kick() -> void:
	if penalty_shootout == null or penalty_shootout.finished:
		return
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		slot.penalty_remaining = config.penalty_time_seconds
		slot.penalty_submitted = false
		slot.penalty_timed_out = false
		slot.pending_penalty_y = SimConstantsScript.CENTER_Y

	var kicker: PlayerStateScript = penalty_shootout.get_next_kicker()
	var gk: PlayerStateScript = penalty_shootout.get_next_defending_gk()
	_broadcast(ServerProtocolScript.MSG_PENALTY_STARTED, {
		"kick_index": _penalty_kick_index,
		"kicking_team": penalty_shootout.next_kicking_team,
		"kicker_id": kicker.player_id if kicker != null else -1,
		"gk_id": gk.player_id if gk != null else -1,
		"score_left": penalty_shootout.score_left,
		"score_right": penalty_shootout.score_right,
		"penalty_time_seconds": config.penalty_time_seconds,
	})


func submit_penalty_choice(team_id: int, y_coord: float) -> Dictionary:
	if room_state != RoomState.PENALTY_PLANNING or penalty_shootout == null:
		_send_error(team_id, ServerProtocolScript.ERR_INVALID_PHASE, "Not in PENALTY_PLANNING phase.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}

	var slot: PlayerSlot = get_slot(team_id)
	if slot.penalty_submitted:
		_send_error(team_id, ServerProtocolScript.ERR_ALREADY_CONFIRMED, "Penalty choice already submitted.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ALREADY_CONFIRMED}

	if not is_finite(y_coord) or y_coord < SimConstantsScript.GOAL_MIN_Y - SimConstantsScript.EPSILON or y_coord > SimConstantsScript.GOAL_MAX_Y + SimConstantsScript.EPSILON:
		_send_error(team_id, ServerProtocolScript.ERR_PENALTY_AIM_OUT_OF_GOAL, "Penalty y must be in [3.5, 8.5].")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_PENALTY_AIM_OUT_OF_GOAL}

	slot.pending_penalty_y = clampf(y_coord, SimConstantsScript.GOAL_MIN_Y, SimConstantsScript.GOAL_MAX_Y)
	slot.penalty_submitted = true
	slot.penalty_timed_out = false
	slot.consecutive_timeouts = 0

	var opponent_id: int = 1 - team_id
	_send_to_team(opponent_id, ServerProtocolScript.MSG_OPPONENT_READY, {
		"phase": "penalty",
		"kick_index": _penalty_kick_index,
		"team_id": team_id,
		"confirmed": true,
	})

	_try_resolve_penalty_kick()
	return {"ok": true}


func _try_resolve_penalty_kick() -> void:
	if room_state != RoomState.PENALTY_PLANNING or penalty_shootout == null:
		return
	var left: PlayerSlot = get_slot(SimConstantsScript.TeamSide.LEFT)
	var right: PlayerSlot = get_slot(SimConstantsScript.TeamSide.RIGHT)
	if not left.penalty_submitted or not right.penalty_submitted:
		return

	var kicking_team: int = penalty_shootout.next_kicking_team
	var kicker_slot: PlayerSlot = get_slot(kicking_team)
	var gk_slot: PlayerSlot = get_slot(1 - kicking_team)
	var kick_seed: int = _next_crypto_seed()

	var res: TiebreakersScript.PenaltyKickResult = penalty_shootout.execute_next_kick(
		kicker_slot.pending_penalty_y,
		gk_slot.pending_penalty_y,
		kick_seed,
		kicker_slot.penalty_timed_out,
		gk_slot.penalty_timed_out
	)

	var kick_summary: Dictionary = {
		"kick_index": _penalty_kick_index,
		"kicking_team": kicking_team,
		"kick_seed": kick_seed,
		"kicker_id": res.kicker_id,
		"gk_id": res.gk_id,
		"aim_y": res.aim_y,
		"gk_center_y": res.gk_center_y,
		"gk_zone_width": res.gk_zone_width,
		"shot_accuracy": res.shot_accuracy,
		"on_target": res.on_target,
		"in_gk_zone": res.in_gk_zone,
		"gk_outcome": res.gk_outcome,
		"scored": res.scored,
		"reason": res.reason,
		"score_left": penalty_shootout.score_left,
		"score_right": penalty_shootout.score_right,
		"finished": penalty_shootout.finished,
		"winner_team": penalty_shootout.winner_team,
	}
	penalty_history.append(kick_summary)
	_penalty_kick_index += 1

	_broadcast(ServerProtocolScript.MSG_PENALTY_RESOLVED, kick_summary)

	if penalty_shootout.finished:
		match_state.phase = SimConstantsScript.MatchPhase.FINISHED
		match_state.winner_team = penalty_shootout.winner_team
		room_state = RoomState.FINISHED
		finish_reason = "tactical_penalties"
		_broadcast(ServerProtocolScript.MSG_MATCH_FINISHED, {
			"winner_team": match_state.winner_team,
			"score_left": match_state.score_left,
			"score_right": match_state.score_right,
			"penalty_score_left": penalty_shootout.score_left,
			"penalty_score_right": penalty_shootout.score_right,
			"reason": finish_reason,
		})
	else:
		_start_next_penalty_kick()


# ------------------------------------------------------------------------------
# Resiliency: Clocks (25s + 60s), 45s Tech Pause, 60s Reconnect Token & AFK (2/3)
# ------------------------------------------------------------------------------
func poll(delta: float) -> void:
	if delta <= 0.0:
		return
	if room_state == RoomState.LOBBY or room_state == RoomState.FINISHED:
		return

	# Track disconnected elapsed time toward 60s reconnect window
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		if slot.joined and not slot.connected:
			slot.disconnected_elapsed += delta
			if slot.disconnected_elapsed > config.reconnect_window_seconds + SimConstantsScript.EPSILON:
				slot.reconnect_expired = true

	if room_state == RoomState.PAUSED_TECH:
		_tech_pause_remaining = maxf(0.0, _tech_pause_remaining - delta)
		_tick_clock_sync(delta)
		if _tech_pause_remaining <= SimConstantsScript.EPSILON:
			var paused_team: int = _tech_pause_team
			room_state = _phase_before_pause
			_tech_pause_team = -1
			_tech_pause_remaining = 0.0
			_broadcast(ServerProtocolScript.MSG_TECH_PAUSE_ENDED, {
				"team_id": paused_team,
				"reason": "timeout",
				"clocks": get_clocks_dict(),
			})
		return

	if room_state == RoomState.RESOLVING:
		_resolve_timer = maxf(0.0, _resolve_timer - delta)
		if _resolve_timer <= SimConstantsScript.EPSILON:
			_finish_resolving_into_planning("timeout")
		return

	if not config.clocks_enabled:
		return

	if room_state == RoomState.PLANNING:
		_poll_planning_clocks(delta)
		if room_state == RoomState.PLANNING:
			_tick_clock_sync(delta)
	elif room_state == RoomState.PENALTY_PLANNING:
		_poll_penalty_clocks(delta)
		if room_state == RoomState.PENALTY_PLANNING:
			_tick_clock_sync(delta)


func _tick_clock_sync(delta: float) -> void:
	_clock_sync_accum += delta
	if _clock_sync_accum >= 1.0:
		_clock_sync_accum = fmod(_clock_sync_accum, 1.0)
		_broadcast(ServerProtocolScript.MSG_CLOCK_SYNC, {
			"room_state": room_state,
			"clocks_enabled": config.clocks_enabled,
			"clocks": get_clocks_dict(),
		})


func handle_playback_ack(team_id: int, turn_number: int) -> Dictionary:
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if room_state != RoomState.RESOLVING:
		return {"ok": true, "ignored": true}
	var slot: PlayerSlot = get_slot(team_id)
	if slot != null and (turn_number <= 0 or turn_number == _last_resolved_turn):
		slot.playback_acked = true
	var left: PlayerSlot = get_slot(SimConstantsScript.TeamSide.LEFT)
	var right: PlayerSlot = get_slot(SimConstantsScript.TeamSide.RIGHT)
	var left_done: bool = left.playback_acked or not left.connected
	var right_done: bool = right.playback_acked or not right.connected
	if left_done and right_done:
		_finish_resolving_into_planning("all_acked")
	return {"ok": true}


func _finish_resolving_into_planning(reason: String) -> void:
	if room_state != RoomState.RESOLVING:
		return
	room_state = RoomState.PLANNING
	_resolve_timer = 0.0
	_clock_sync_accum = 0.0
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		if slot != null:
			slot.playback_acked = false
	_broadcast(ServerProtocolScript.MSG_PLANNING_STARTED, {
		"turn_number": match_state.turn_number if match_state != null else 1,
		"reason": reason,
		"clocks_enabled": config.clocks_enabled,
		"clocks": get_clocks_dict(),
	})


func handle_forfeit(team_id: int) -> Dictionary:
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if (
		room_state != RoomState.PLANNING
		and room_state != RoomState.RESOLVING
		and room_state != RoomState.PAUSED_TECH
		and room_state != RoomState.PENALTY_PLANNING
	):
		_send_error(team_id, ServerProtocolScript.ERR_INVALID_PHASE, "Cannot forfeit in current phase.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	var winner: int = 1 - team_id
	if match_state != null:
		match_state.phase = SimConstantsScript.MatchPhase.FINISHED
		match_state.winner_team = winner
	room_state = RoomState.FINISHED
	_tech_pause_team = -1
	_tech_pause_remaining = 0.0
	_resolve_timer = 0.0
	finish_reason = "forfeit"
	_broadcast(ServerProtocolScript.MSG_MATCH_FINISHED, {
		"winner_team": winner,
		"forfeiting_team": team_id,
		"score_left": match_state.score_left if match_state != null else 0,
		"score_right": match_state.score_right if match_state != null else 0,
		"reason": finish_reason,
	})
	return {"ok": true, "winner_team": winner}


func request_rematch(team_id: int) -> Dictionary:
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if room_state != RoomState.FINISHED:
		_send_error(team_id, ServerProtocolScript.ERR_INVALID_PHASE, "Rematch is only available after match finishes.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	var slot: PlayerSlot = get_slot(team_id)
	if slot != null:
		slot.rematch_requested = true
	var left: PlayerSlot = get_slot(SimConstantsScript.TeamSide.LEFT)
	var right: PlayerSlot = get_slot(SimConstantsScript.TeamSide.RIGHT)
	_broadcast(ServerProtocolScript.MSG_REMATCH_STATUS, {
		"left_requested": left.rematch_requested,
		"right_requested": right.rematch_requested,
	})
	if left.rematch_requested and right.rematch_requested:
		reset_for_rematch()
		return {"ok": true, "rematch_started": true}
	return {"ok": true, "rematch_started": false}


func reset_for_rematch() -> void:
	room_state = RoomState.LOBBY
	match_state = null
	penalty_shootout = null
	turn_history.clear()
	penalty_history.clear()
	finish_reason = ""
	_tech_pause_team = -1
	_tech_pause_remaining = 0.0
	_penalty_kick_index = 0
	_resolve_timer = 0.0
	_last_resolved_turn = 0
	_clock_sync_accum = 0.0
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		if slot == null:
			continue
		slot.preset = null
		slot.preset_locked = false
		slot.pending_orders = null
		slot.confirmed = false
		slot.timed_out_this_turn = false
		slot.playback_acked = false
		slot.rematch_requested = false
		slot.penalty_submitted = false
		slot.penalty_timed_out = false
		slot.pending_penalty_y = SimConstantsScript.CENTER_Y
		slot.tech_pauses_used = 0
		slot.consecutive_timeouts = 0
		slot.turn_remaining = config.turn_time_seconds
		slot.bank_remaining = config.bank_time_seconds
		slot.penalty_remaining = config.penalty_time_seconds
	_broadcast(ServerProtocolScript.MSG_REMATCH_STARTED, {
		"room_id": room_id,
		"turns_per_half": config.turns_per_half,
		"turn_time_seconds": config.turn_time_seconds,
		"bank_time_seconds": config.bank_time_seconds,
		"clocks_enabled": config.clocks_enabled,
		"tiebreaker_mode": config.tiebreaker_mode,
	})


func _poll_planning_clocks(delta: float) -> void:
	var wo_declared: bool = false
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		if slot.confirmed:
			continue
		var rem_delta: float = delta
		if slot.turn_remaining > 0.0:
			var used_turn: float = minf(slot.turn_remaining, rem_delta)
			slot.turn_remaining -= used_turn
			rem_delta -= used_turn
		if rem_delta > 0.0 and slot.bank_remaining > 0.0:
			var used_bank: float = minf(slot.bank_remaining, rem_delta)
			slot.bank_remaining -= used_bank
			rem_delta -= used_bank

		if slot.turn_remaining <= SimConstantsScript.EPSILON and slot.bank_remaining <= SimConstantsScript.EPSILON:
			slot.turn_remaining = 0.0
			slot.bank_remaining = 0.0
			slot.timed_out_this_turn = true
			slot.confirmed = true

			if (
				match_state.current_set_piece != SimConstantsScript.SetPieceType.NONE
				and match_state.set_piece_team == side
			):
				slot.pending_orders = MatchRulesScript.generate_timeout_set_piece_order(match_state, side)
			else:
				var empty_ord: TurnOrdersScript = TurnOrdersScript.new()
				empty_ord.team_id = side
				empty_ord.turn_number = match_state.turn_number
				slot.pending_orders = empty_ord

			if config.afk_enabled:
				slot.consecutive_timeouts += 1
				if slot.consecutive_timeouts == config.afk_warning_threshold:
					_broadcast(ServerProtocolScript.MSG_AFK_WARNING, {
						"team_id": side,
						"consecutive_timeouts": slot.consecutive_timeouts,
						"wo_threshold": config.afk_wo_threshold,
					})
				elif slot.consecutive_timeouts >= config.afk_wo_threshold:
					_declare_afk_wo(side)
					wo_declared = true
					break

	if not wo_declared:
		_try_resolve_locked_turn()


func _poll_penalty_clocks(delta: float) -> void:
	var wo_declared: bool = false
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		if slot.penalty_submitted:
			continue
		slot.penalty_remaining = maxf(0.0, slot.penalty_remaining - delta)
		if slot.penalty_remaining <= SimConstantsScript.EPSILON:
			slot.penalty_remaining = 0.0
			slot.penalty_timed_out = true
			slot.penalty_submitted = true
			slot.pending_penalty_y = SimConstantsScript.CENTER_Y
			if config.afk_enabled:
				slot.consecutive_timeouts += 1
				if slot.consecutive_timeouts == config.afk_warning_threshold:
					_broadcast(ServerProtocolScript.MSG_AFK_WARNING, {
						"team_id": side,
						"consecutive_timeouts": slot.consecutive_timeouts,
						"wo_threshold": config.afk_wo_threshold,
					})
				elif slot.consecutive_timeouts >= config.afk_wo_threshold:
					_declare_afk_wo(side)
					wo_declared = true
					break

	if not wo_declared:
		_try_resolve_penalty_kick()


func _declare_afk_wo(offending_team: int) -> void:
	var winner: int = 1 - offending_team
	if match_state != null:
		match_state.phase = SimConstantsScript.MatchPhase.FINISHED
		match_state.winner_team = winner
	room_state = RoomState.FINISHED
	finish_reason = "afk_wo"
	_broadcast(ServerProtocolScript.MSG_MATCH_FINISHED, {
		"winner_team": winner,
		"forfeiting_team": offending_team,
		"score_left": match_state.score_left if match_state != null else 0,
		"score_right": match_state.score_right if match_state != null else 0,
		"reason": finish_reason,
	})


func handle_disconnect(team_id: int) -> void:
	var slot: PlayerSlot = get_slot(team_id)
	if slot == null or not slot.joined:
		return
	slot.connected = false
	slot.disconnected_elapsed = 0.0
	slot.reconnect_expired = false

	var triggered_pause: bool = false
	if (
		(
			room_state == RoomState.PLANNING
			or room_state == RoomState.PENALTY_PLANNING
			or room_state == RoomState.RESOLVING
		)
		and slot.tech_pauses_used < config.tech_pauses_per_player
	):
		slot.tech_pauses_used += 1
		_phase_before_pause = room_state
		room_state = RoomState.PAUSED_TECH
		_tech_pause_team = team_id
		_tech_pause_remaining = config.tech_pause_max_seconds
		triggered_pause = true

	_broadcast(ServerProtocolScript.MSG_PLAYER_DISCONNECTED, {
		"team_id": team_id,
		"reconnect_window_seconds": config.reconnect_window_seconds,
		"tech_pause_triggered": triggered_pause,
	})

	if triggered_pause:
		_broadcast(ServerProtocolScript.MSG_TECH_PAUSE_STARTED, {
			"team_id": team_id,
			"duration_seconds": _tech_pause_remaining,
			"tech_pause_remaining": _tech_pause_remaining,
			"reconnect_window_seconds": config.reconnect_window_seconds,
			"clocks": get_clocks_dict(),
		})


func handle_reconnect(team_id: int, session_token: String) -> Dictionary:
	var slot: PlayerSlot = get_slot(team_id)
	if slot == null or not slot.joined:
		_send_error(team_id, ServerProtocolScript.ERR_INVALID_TEAM, "Team slot not joined.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}

	if session_token.is_empty() or session_token != slot.session_token:
		_send_error(team_id, ServerProtocolScript.ERR_INVALID_SESSION_TOKEN, "Invalid session token.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_SESSION_TOKEN}

	if slot.reconnect_expired or slot.disconnected_elapsed > config.reconnect_window_seconds + SimConstantsScript.EPSILON:
		slot.reconnect_expired = true
		_send_error(team_id, ServerProtocolScript.ERR_RECONNECT_WINDOW_EXPIRED, "Reconnect window (60s) expired.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_RECONNECT_WINDOW_EXPIRED}

	slot.connected = true
	slot.disconnected_elapsed = 0.0

	if room_state == RoomState.PAUSED_TECH and _tech_pause_team == team_id:
		room_state = _phase_before_pause
		_tech_pause_team = -1
		_tech_pause_remaining = 0.0
		_broadcast(ServerProtocolScript.MSG_TECH_PAUSE_ENDED, {
			"team_id": team_id,
			"reason": "player_reconnected",
			"clocks": get_clocks_dict(),
		})

	send_snapshot_to_team(team_id)
	_send_to_team(1 - team_id, ServerProtocolScript.MSG_PLAYER_RECONNECTED, {
		"team_id": team_id,
	})
	return {"ok": true, "team_id": team_id}


func send_snapshot_to_team(team_id: int) -> Dictionary:
	var slot: PlayerSlot = get_slot(team_id)
	var opp_slot: PlayerSlot = get_slot(1 - team_id)
	if slot == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}

	var presets_payload: Dictionary = {}
	if is_match_started():
		presets_payload = {
			"left": ServerProtocolScript.team_preset_to_dict(get_slot(SimConstantsScript.TeamSide.LEFT).preset),
			"right": ServerProtocolScript.team_preset_to_dict(get_slot(SimConstantsScript.TeamSide.RIGHT).preset),
		}
	elif slot.preset_locked:
		presets_payload = {
			"self": ServerProtocolScript.team_preset_to_dict(slot.preset),
		}

	var penalty_payload: Dictionary = {}
	if penalty_shootout != null:
		penalty_payload = {
			"score_left": penalty_shootout.score_left,
			"score_right": penalty_shootout.score_right,
			"kicks_taken_left": penalty_shootout.kicks_taken_left,
			"kicks_taken_right": penalty_shootout.kicks_taken_right,
			"next_kicking_team": penalty_shootout.next_kicking_team,
			"finished": penalty_shootout.finished,
			"winner_team": penalty_shootout.winner_team,
			"history": penalty_history.duplicate(true),
		}

	var snapshot: Dictionary = {
		"team_id": team_id,
		"room_state": room_state,
		"match_started": is_match_started(),
		"finish_reason": finish_reason,
		"presets": presets_payload,
		"state": ServerProtocolScript.match_state_to_dict(match_state),
		"clocks": get_clocks_dict(),
		"clocks_enabled": config.clocks_enabled,
		"resolve_remaining": _resolve_timer,
		"self_confirmed": slot.confirmed,
		"opponent_confirmed": opp_slot.confirmed if opp_slot != null else false,
		"rematch_status": {
			"left_requested": get_slot(SimConstantsScript.TeamSide.LEFT).rematch_requested,
			"right_requested": get_slot(SimConstantsScript.TeamSide.RIGHT).rematch_requested,
		},
		"turn_history": turn_history.duplicate(true),
		"penalty_state": penalty_payload,
	}
	_send_to_team(team_id, ServerProtocolScript.MSG_RECONNECT_SNAPSHOT, snapshot)
	return {"ok": true}


# ------------------------------------------------------------------------------
# Internal Helpers
# ------------------------------------------------------------------------------
func _reset_turn_planning_state(reset_banks: bool) -> void:
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		slot.pending_orders = null
		slot.confirmed = false
		slot.timed_out_this_turn = false
		slot.turn_remaining = config.turn_time_seconds
		if reset_banks:
			slot.bank_remaining = config.bank_time_seconds


func _reset_banks_for_new_period() -> void:
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: PlayerSlot = get_slot(side)
		slot.bank_remaining = config.bank_time_seconds


func _next_crypto_seed() -> int:
	return int(seed_generator.call())


func _send_to_team(team_id: int, msg_type: String, payload: Dictionary) -> void:
	if not _outbox.has(team_id):
		return
	_seq_counter += 1
	var msg: Dictionary = ServerProtocolScript.make_message(msg_type, payload, room_id, _seq_counter)
	(_outbox[team_id] as Array).append(msg)


func _broadcast(msg_type: String, payload: Dictionary) -> void:
	_send_to_team(SimConstantsScript.TeamSide.LEFT, msg_type, payload)
	_send_to_team(SimConstantsScript.TeamSide.RIGHT, msg_type, payload)


func _send_error(team_id: int, error_code: String, message: String) -> void:
	_send_to_team(team_id, ServerProtocolScript.MSG_ERROR, {
		"error_code": error_code,
		"error": message,
	})
