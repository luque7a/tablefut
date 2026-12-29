class_name ServerProtocol
extends RefCounted

## Shared message contract, error codes, crypto helpers, and pure serialization
## for MatchRoom, WsServer (WSS/WebSocket), and LocalMatchHost (GDD v1.7 Sections 1, 7, 8.2).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")

const PROTOCOL_VERSION: int = 1

# ------------------------------------------------------------------------------
# Client -> Server Message Types
# ------------------------------------------------------------------------------
const MSG_JOIN_ROOM: String = "join_room"
const MSG_LOCK_PRESET: String = "lock_preset"
const MSG_SUBMIT_ORDERS: String = "submit_orders"
const MSG_SUBMIT_PENALTY: String = "submit_penalty"
const MSG_RECONNECT: String = "reconnect"
const MSG_REQUEST_SNAPSHOT: String = "request_snapshot"
const MSG_PING: String = "ping"
const MSG_SAVE_PRESETS: String = "save_presets"
const MSG_LOAD_PRESETS: String = "load_presets"
const MSG_QUEUE_ENTER: String = "queue_enter"
const MSG_QUEUE_LEAVE: String = "queue_leave"
const MSG_CREATE_PRIVATE_ROOM: String = "create_private_room"
const MSG_JOIN_PRIVATE_ROOM: String = "join_private_room"
const MSG_LEAVE_PRIVATE_ROOM: String = "leave_private_room"
const MSG_UPDATE_PRIVATE_RULES: String = "update_private_rules"
const MSG_PLAYBACK_ACK: String = "playback_ack"
const MSG_FORFEIT_MATCH: String = "forfeit_match"
const MSG_REQUEST_REMATCH: String = "request_rematch"
const MSG_CREATE_TEAM_ROOM: String = "create_team_room"
const MSG_JOIN_TEAM_ROOM: String = "join_team_room"
const MSG_TEAM_SWITCH_SIDE: String = "team_switch_side"
const MSG_TEAM_SWAP_ATHLETES: String = "team_swap_athletes"
const MSG_TEAM_TOGGLE_SHARED_GK: String = "team_toggle_shared_gk"
const MSG_TEAM_LOCK_PRESET: String = "team_lock_preset"
const MSG_TEAM_DRAFT_UPDATE: String = "team_draft_update"
const MSG_TEAM_TOGGLE_READY: String = "team_toggle_ready"
const MSG_TEAM_RECONNECT: String = "team_reconnect"

# Sandbox-only (LocalMatchHost)
const MSG_SANDBOX_SET_POSITIONS: String = "sandbox_set_positions"
const MSG_SANDBOX_SAVE_CHECKPOINT: String = "sandbox_save_checkpoint"
const MSG_SANDBOX_RESET_CHECKPOINT: String = "sandbox_reset_checkpoint"
const MSG_SANDBOX_SETUP_SET_PIECE: String = "sandbox_setup_set_piece"
const MSG_SANDBOX_SET_DUMMY_OPPONENT: String = "sandbox_set_dummy_opponent"

# ------------------------------------------------------------------------------
# Server -> Client Message Types
# ------------------------------------------------------------------------------
const MSG_JOINED_ROOM: String = "joined_room"
const MSG_PRESET_LOCKED: String = "preset_locked"
const MSG_PRESET_REJECTED: String = "preset_rejected"
const MSG_MATCH_STARTED: String = "match_started"
const MSG_ORDERS_ACCEPTED: String = "orders_accepted"
const MSG_ORDERS_REJECTED: String = "orders_rejected"
const MSG_OPPONENT_READY: String = "opponent_ready"
const MSG_TURN_RESOLVED: String = "turn_resolved"
const MSG_PENALTY_STARTED: String = "penalty_started"
const MSG_PENALTY_RESOLVED: String = "penalty_resolved"
const MSG_TECH_PAUSE_STARTED: String = "tech_pause_started"
const MSG_TECH_PAUSE_ENDED: String = "tech_pause_ended"
const MSG_PLAYER_DISCONNECTED: String = "player_disconnected"
const MSG_PLAYER_RECONNECTED: String = "player_reconnected"
const MSG_RECONNECT_SNAPSHOT: String = "reconnect_snapshot"
const MSG_AFK_WARNING: String = "afk_warning"
const MSG_MATCH_FINISHED: String = "match_finished"
const MSG_SANDBOX_UPDATED: String = "sandbox_updated"
const MSG_ERROR: String = "error"
const MSG_PONG: String = "pong"
const MSG_PRESETS_SAVED: String = "presets_saved"
const MSG_PRESETS_LOADED: String = "presets_loaded"
const MSG_QUEUE_JOINED: String = "queue_joined"
const MSG_QUEUE_REJECTED: String = "queue_rejected"
const MSG_QUEUE_LEFT: String = "queue_left"
const MSG_MATCH_FOUND: String = "match_found"
const MSG_PRIVATE_ROOM_CREATED: String = "private_room_created"
const MSG_PRIVATE_ROOM_JOINED: String = "private_room_joined"
const MSG_PRIVATE_ROOM_STATE: String = "private_room_state"
const MSG_PLANNING_STARTED: String = "planning_started"
const MSG_CLOCK_SYNC: String = "clock_sync"
const MSG_REMATCH_STATUS: String = "rematch_status"
const MSG_REMATCH_STARTED: String = "rematch_started"
const MSG_TEAM_ROOM_CREATED: String = "team_room_created"
const MSG_TEAM_ROOM_JOINED: String = "team_room_joined"
const MSG_TEAM_LOBBY_STATE: String = "team_lobby_state"
const MSG_OWNERSHIP_UPDATED: String = "ownership_updated"
const MSG_TEAM_READY_STATE: String = "team_ready_state"

# ------------------------------------------------------------------------------
# Server-Side Error Codes
# ------------------------------------------------------------------------------
const ERR_INVALID_MESSAGE: String = "ERR_INVALID_MESSAGE"
const ERR_ROOM_NOT_FOUND: String = "ERR_ROOM_NOT_FOUND"
const ERR_ROOM_FULL: String = "ERR_ROOM_FULL"
const ERR_INVALID_TEAM: String = "ERR_INVALID_TEAM"
const ERR_PRESET_ALREADY_LOCKED: String = "ERR_PRESET_ALREADY_LOCKED"
const ERR_INVALID_PHASE: String = "ERR_INVALID_PHASE"
const ERR_TURN_MISMATCH: String = "ERR_TURN_MISMATCH"
const ERR_ALREADY_CONFIRMED: String = "ERR_ALREADY_CONFIRMED"
const ERR_MALFORMED_ORDERS: String = "ERR_MALFORMED_ORDERS"
const ERR_SKILL_NOT_EQUIPPED: String = "ERR_SKILL_NOT_EQUIPPED"
const ERR_SKILL_ON_COOLDOWN: String = "ERR_SKILL_ON_COOLDOWN"
const ERR_DUPLICATE_SKILL_IN_TURN: String = "ERR_DUPLICATE_SKILL_IN_TURN"
const ERR_SKILL_BLOCKED_ON_SET_PIECE: String = "ERR_SKILL_BLOCKED_ON_SET_PIECE"
const ERR_INVALID_SESSION_TOKEN: String = "ERR_INVALID_SESSION_TOKEN"
const ERR_RECONNECT_WINDOW_EXPIRED: String = "ERR_RECONNECT_WINDOW_EXPIRED"
const ERR_PENALTY_AIM_OUT_OF_GOAL: String = "ERR_PENALTY_AIM_OUT_OF_GOAL"
const ERR_PENALTY_WRONG_ROLE: String = "ERR_PENALTY_WRONG_ROLE"
const ERR_SANDBOX_NOT_ALLOWED: String = "ERR_SANDBOX_NOT_ALLOWED"
const ERR_MAX_PRESETS_REACHED: String = "ERR_MAX_PRESETS_REACHED"
const ERR_ALREADY_IN_QUEUE: String = "ERR_ALREADY_IN_QUEUE"
const ERR_NOT_IN_QUEUE: String = "ERR_NOT_IN_QUEUE"
const ERR_PRIVATE_ROOM_NOT_FOUND: String = "ERR_PRIVATE_ROOM_NOT_FOUND"
const ERR_PRIVATE_ROOM_FULL: String = "ERR_PRIVATE_ROOM_FULL"
const ERR_NOT_HOST: String = "ERR_NOT_HOST"
const ERR_NOT_ATHLETE_OWNER: String = "ERR_NOT_ATHLETE_OWNER"
const ERR_NOT_TEAM_CAPTAIN: String = "ERR_NOT_TEAM_CAPTAIN"
const ERR_TEAM_FULL: String = "ERR_TEAM_FULL"
const ERR_TEAM_EMPTY: String = "ERR_TEAM_EMPTY"


static func make_message(
	msg_type: String,
	payload: Dictionary = {},
	room_id: String = "",
	seq: int = 0
) -> Dictionary:
	return {
		"version": PROTOCOL_VERSION,
		"type": msg_type,
		"room_id": room_id,
		"seq": seq,
		"payload": payload.duplicate(true),
	}


static func generate_crypto_seed() -> int:
	var crypto: Crypto = Crypto.new()
	var bytes: PackedByteArray = crypto.generate_random_bytes(8)
	if bytes.size() < 8:
		return 1
	var raw_val: int = bytes.decode_s64(0) & 0x7FFFFFFFFFFFFFFF
	if raw_val == 0:
		return 1
	return raw_val


static func generate_session_token() -> String:
	var crypto: Crypto = Crypto.new()
	var bytes: PackedByteArray = crypto.generate_random_bytes(24)
	return bytes.hex_encode()


static func vec2_to_dict(v: Vector2) -> Dictionary:
	return {"x": v.x, "y": v.y}


static func vec2i_to_dict(v: Vector2i) -> Dictionary:
	return {"x": v.x, "y": v.y}


static func dict_to_vec2(d: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if d is Vector2:
		return d as Vector2
	if d is Dictionary:
		var dd: Dictionary = d as Dictionary
		return Vector2(float(dd.get("x", fallback.x)), float(dd.get("y", fallback.y)))
	return fallback


static func dict_to_vec2i(d: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	if d is Vector2i:
		return d as Vector2i
	if d is Dictionary:
		var dd: Dictionary = d as Dictionary
		return Vector2i(int(dd.get("x", fallback.x)), int(dd.get("y", fallback.y)))
	return fallback


static func _is_valid_numeric_pair(d: Variant) -> bool:
	if d is Vector2:
		var v: Vector2 = d as Vector2
		return is_finite(v.x) and is_finite(v.y)
	if not (d is Dictionary):
		return false
	var dd: Dictionary = d as Dictionary
	if not dd.has("x") or not dd.has("y"):
		return false
	var x_val: Variant = dd["x"]
	var y_val: Variant = dd["y"]
	if not (x_val is int or x_val is float) or not (y_val is int or y_val is float):
		return false
	return is_finite(float(x_val)) and is_finite(float(y_val))


static func team_preset_to_dict(preset: TeamPresetScript) -> Dictionary:
	return PresetSerializerScript.to_dict(preset)


static func team_preset_from_dict(data: Dictionary) -> TeamPresetScript:
	return PresetSerializerScript.from_dict(data)


static func phase_order_to_dict(po: PhaseOrderScript) -> Dictionary:
	if po == null:
		return {}
	var wps: Array[Dictionary] = []
	for wp: Vector2 in po.waypoints:
		wps.append(vec2_to_dict(wp))
	return {
		"phase_index": po.phase_index,
		"waypoints": wps,
		"action_type": po.action_type,
		"action_target": vec2_to_dict(po.action_target),
		"target_player_id": po.target_player_id,
		"skill_id": po.skill_id,
		"skill_params": po.skill_params.duplicate(true),
	}


static func phase_order_from_dict(data: Dictionary) -> PhaseOrderScript:
	if data.is_empty():
		return null
	var po: PhaseOrderScript = PhaseOrderScript.new()
	po.phase_index = int(data.get("phase_index", 1))
	var raw_wps: Variant = data.get("waypoints", [])
	if raw_wps is Array:
		for wp_item: Variant in raw_wps as Array:
			po.waypoints.append(dict_to_vec2(wp_item))
	po.action_type = int(data.get("action_type", SimConstantsScript.ActionType.NONE))
	if data.has("action_target"):
		po.action_target = dict_to_vec2(data["action_target"], Vector2.ZERO)
	po.target_player_id = int(data.get("target_player_id", -1))
	po.skill_id = str(data.get("skill_id", ""))
	if data.has("skill_params") and data["skill_params"] is Dictionary:
		po.skill_params = (data["skill_params"] as Dictionary).duplicate(true)
	return po


static func turn_orders_to_dict(orders: TurnOrdersScript) -> Dictionary:
	if orders == null:
		return {}
	var p1_dict: Dictionary = {}
	for pid_key: Variant in orders.phase1_orders.keys():
		var po1: PhaseOrderScript = orders.phase1_orders[pid_key] as PhaseOrderScript
		if po1 != null:
			p1_dict[str(pid_key)] = phase_order_to_dict(po1)
	var p2_dict: Dictionary = {}
	for pid_key: Variant in orders.phase2_orders.keys():
		var po2: PhaseOrderScript = orders.phase2_orders[pid_key] as PhaseOrderScript
		if po2 != null:
			p2_dict[str(pid_key)] = phase_order_to_dict(po2)
	return {
		"team_id": orders.team_id,
		"turn_number": orders.turn_number,
		"phase1_orders": p1_dict,
		"phase2_orders": p2_dict,
	}


static func turn_orders_from_dict(data: Dictionary) -> TurnOrdersScript:
	if data.is_empty():
		return null
	var orders: TurnOrdersScript = TurnOrdersScript.new()
	orders.team_id = int(data.get("team_id", SimConstantsScript.TeamSide.LEFT))
	orders.turn_number = int(data.get("turn_number", 1))

	var raw_p1: Variant = data.get("phase1_orders", {})
	if raw_p1 is Dictionary:
		for pid_key: Variant in (raw_p1 as Dictionary).keys():
			var pid: int = int(pid_key)
			var po_val: Variant = (raw_p1 as Dictionary)[pid_key]
			if po_val is Dictionary:
				var po1: PhaseOrderScript = phase_order_from_dict(po_val as Dictionary)
				if po1 != null:
					orders.set_phase1(pid, po1)

	var raw_p2: Variant = data.get("phase2_orders", {})
	if raw_p2 is Dictionary:
		for pid_key: Variant in (raw_p2 as Dictionary).keys():
			var pid: int = int(pid_key)
			var po_val: Variant = (raw_p2 as Dictionary)[pid_key]
			if po_val is Dictionary:
				var po2: PhaseOrderScript = phase_order_from_dict(po_val as Dictionary)
				if po2 != null:
					orders.set_phase2(pid, po2)

	return orders


static func validate_raw_orders_dict(data: Dictionary) -> Dictionary:
	var error_codes: Array[String] = []
	var errors: Array[String] = []

	if data.is_empty():
		error_codes.append(ERR_MALFORMED_ORDERS)
		errors.append("[%s] Orders payload cannot be empty." % ERR_MALFORMED_ORDERS)
		return {"valid": false, "error_codes": error_codes, "errors": errors}

	if not data.has("turn_number") or not (data["turn_number"] is int or data["turn_number"] is float):
		error_codes.append(ERR_MALFORMED_ORDERS)
		errors.append("[%s] Orders missing valid turn_number." % ERR_MALFORMED_ORDERS)

	for phase_key: String in ["phase1_orders", "phase2_orders"]:
		if not data.has(phase_key):
			continue
		var phase_val: Variant = data[phase_key]
		if not (phase_val is Dictionary):
			error_codes.append(ERR_MALFORMED_ORDERS)
			errors.append("[%s] %s must be a Dictionary." % [ERR_MALFORMED_ORDERS, phase_key])
			continue
		var phase_dict: Dictionary = phase_val as Dictionary
		for pid_key: Variant in phase_dict.keys():
			if not str(pid_key).is_valid_int():
				error_codes.append(ERR_MALFORMED_ORDERS)
				errors.append("[%s] Invalid player_id key '%s' in %s." % [ERR_MALFORMED_ORDERS, str(pid_key), phase_key])
				continue
			var po_raw: Variant = phase_dict[pid_key]
			if not (po_raw is Dictionary):
				error_codes.append(ERR_MALFORMED_ORDERS)
				errors.append("[%s] PhaseOrder for player %s must be a Dictionary." % [ERR_MALFORMED_ORDERS, str(pid_key)])
				continue
			var po_dict: Dictionary = po_raw as Dictionary
			var action_type: int = int(po_dict.get("action_type", SimConstantsScript.ActionType.NONE))
			if action_type < SimConstantsScript.ActionType.NONE or action_type > SimConstantsScript.ActionType.SLIDE_TACKLE:
				error_codes.append(ERR_MALFORMED_ORDERS)
				errors.append("[%s] Invalid action_type %d for player %s." % [ERR_MALFORMED_ORDERS, action_type, str(pid_key)])

			if po_dict.has("waypoints"):
				var wps_raw: Variant = po_dict["waypoints"]
				if not (wps_raw is Array):
					error_codes.append(ERR_MALFORMED_ORDERS)
					errors.append("[%s] waypoints for player %s must be an Array." % [ERR_MALFORMED_ORDERS, str(pid_key)])
				else:
					for wp_item: Variant in wps_raw as Array:
						if not _is_valid_numeric_pair(wp_item):
							error_codes.append(ERR_MALFORMED_ORDERS)
							errors.append("[%s] Invalid/non-finite waypoint for player %s." % [ERR_MALFORMED_ORDERS, str(pid_key)])
							break

			if po_dict.has("action_target"):
				if not _is_valid_numeric_pair(po_dict["action_target"]):
					error_codes.append(ERR_MALFORMED_ORDERS)
					errors.append("[%s] Invalid/non-finite action_target for player %s." % [ERR_MALFORMED_ORDERS, str(pid_key)])

	return {
		"valid": error_codes.is_empty(),
		"error_codes": error_codes,
		"errors": errors,
	}


static func match_state_to_dict(state: MatchStateScript) -> Dictionary:
	if state == null:
		return {}
	var players_list: Array[Dictionary] = []
	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		var skills_copy: Array[String] = []
		skills_copy.assign(p.equipped_skills)
		players_list.append({
			"player_id": p.player_id,
			"team_id": p.team_id,
			"slot_index": p.slot_index,
			"player_name": p.player_name,
			"role": p.role,
			"mov": p.mov,
			"pas": p.pas,
			"pot": p.pot,
			"fin": p.fin,
			"dri": p.dri,
			"def": p.def,
			"fis": p.fis,
			"alc": p.alc,
			"fir": p.fir,
			"equipped_skills": skills_copy,
			"skill_available_turn": p.skill_available_turn.duplicate(true),
			"slide_tackle_available_turn": p.slide_tackle_available_turn,
			"position": vec2_to_dict(p.position),
			"facing": vec2_to_dict(p.facing),
			"has_ball": p.has_ball,
			"is_offside_flagged": p.is_offside_flagged,
			"is_gk_zone_active": p.is_gk_zone_active,
		})

	return {
		"turn_number": state.turn_number,
		"half": state.half,
		"turns_per_half": state.turns_per_half,
		"half_turn_count": state.half_turn_count,
		"phase": state.phase,
		"score_left": state.score_left,
		"score_right": state.score_right,
		"winner_team": state.winner_team,
		"golden_goal_turns_remaining": state.golden_goal_turns_remaining,
		"extra_corner_turn_granted": state.extra_corner_turn_granted,
		"kickoff_team_first_half": state.kickoff_team_first_half,
		"current_set_piece": state.current_set_piece,
		"set_piece_team": state.set_piece_team,
		"set_piece_spot": vec2_to_dict(state.set_piece_spot),
		"turn_seed": state.turn_seed,
		"offside_line_left_x": state.offside_line_left_x,
		"offside_line_right_x": state.offside_line_right_x,
		"ball": {
			"position": vec2_to_dict(state.ball.position),
			"owner_id": state.ball.owner_id,
			"last_touch_player_id": state.ball.last_touch_player_id,
			"last_touch_team_id": state.ball.last_touch_team_id,
			"is_airborne": state.ball.is_airborne,
			"is_loose": state.ball.is_loose,
			"in_flight": state.ball.in_flight,
		},
		"players": players_list,
	}


static func match_state_from_dict(
	data: Dictionary,
	left_preset: TeamPresetScript = null,
	right_preset: TeamPresetScript = null
) -> MatchStateScript:
	if data.is_empty():
		return null
	var state: MatchStateScript = MatchStateScript.new()
	state.turn_number = int(data.get("turn_number", 1))
	state.half = int(data.get("half", 1))
	state.turns_per_half = int(data.get("turns_per_half", 15))
	state.half_turn_count = int(data.get("half_turn_count", 0))
	state.phase = int(data.get("phase", SimConstantsScript.MatchPhase.FIRST_HALF))
	state.score_left = int(data.get("score_left", 0))
	state.score_right = int(data.get("score_right", 0))
	state.winner_team = int(data.get("winner_team", -1))
	state.golden_goal_turns_remaining = int(data.get("golden_goal_turns_remaining", 0))
	state.extra_corner_turn_granted = bool(data.get("extra_corner_turn_granted", false))
	state.kickoff_team_first_half = int(data.get("kickoff_team_first_half", SimConstantsScript.TeamSide.LEFT))
	state.current_set_piece = int(data.get("current_set_piece", SimConstantsScript.SetPieceType.NONE))
	state.set_piece_team = int(data.get("set_piece_team", SimConstantsScript.TeamSide.LEFT))
	state.set_piece_spot = dict_to_vec2(data.get("set_piece_spot", SimConstantsScript.KICKOFF_POS), SimConstantsScript.KICKOFF_POS)
	state.turn_seed = int(data.get("turn_seed", 0))
	state.offside_line_left_x = float(data.get("offside_line_left_x", SimConstantsScript.MIDFIELD_X))
	state.offside_line_right_x = float(data.get("offside_line_right_x", SimConstantsScript.MIDFIELD_X))
	state.preset_left = left_preset
	state.preset_right = right_preset

	var ball_var: Variant = data.get("ball", {})
	if ball_var is Dictionary:
		var bd: Dictionary = ball_var as Dictionary
		var b_pos: Vector2 = dict_to_vec2(bd.get("position", SimConstantsScript.KICKOFF_POS), SimConstantsScript.KICKOFF_POS)
		state.ball.position = b_pos
		state.ball.prev_position = b_pos
		state.ball.owner_id = int(bd.get("owner_id", -1))
		state.ball.last_touch_player_id = int(bd.get("last_touch_player_id", -1))
		state.ball.last_touch_team_id = int(bd.get("last_touch_team_id", -1))
		state.ball.is_airborne = bool(bd.get("is_airborne", false))
		state.ball.is_loose = bool(bd.get("is_loose", state.ball.owner_id < 0))
		state.ball.in_flight = bool(bd.get("in_flight", false))

	state.players.clear()
	var raw_players: Variant = data.get("players", [])
	if raw_players is Array:
		for item: Variant in raw_players as Array:
			if not (item is Dictionary):
				continue
			var pd: Dictionary = item as Dictionary
			var ps: PlayerStateScript = PlayerStateScript.new()
			ps.player_id = int(pd.get("player_id", -1))
			ps.team_id = int(pd.get("team_id", SimConstantsScript.TeamSide.LEFT))
			ps.slot_index = int(pd.get("slot_index", 0))
			ps.player_name = str(pd.get("player_name", ""))
			ps.role = int(pd.get("role", SimConstantsScript.PlayerRole.OUTFIELD))
			ps.mov = int(pd.get("mov", 0))
			ps.pas = int(pd.get("pas", 0))
			ps.pot = int(pd.get("pot", 0))
			ps.fin = int(pd.get("fin", 0))
			ps.dri = int(pd.get("dri", 0))
			ps.def = int(pd.get("def", 0))
			ps.fis = int(pd.get("fis", 0))
			ps.alc = int(pd.get("alc", 0))
			ps.fir = int(pd.get("fir", 0))
			var raw_skills: Variant = pd.get("equipped_skills", [])
			if raw_skills is Array:
				for sk: Variant in raw_skills as Array:
					ps.equipped_skills.append(str(sk))
			var raw_cd: Variant = pd.get("skill_available_turn", {})
			if raw_cd is Dictionary:
				for k: Variant in (raw_cd as Dictionary).keys():
					ps.skill_available_turn[str(k)] = int((raw_cd as Dictionary)[k])
			ps.slide_tackle_available_turn = int(pd.get("slide_tackle_available_turn", 0))
			var p_pos: Vector2 = dict_to_vec2(pd.get("position", Vector2.ZERO), Vector2.ZERO)
			ps.position = p_pos
			ps.prev_position = p_pos
			ps.facing = dict_to_vec2(
				pd.get("facing", Vector2.RIGHT if ps.team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT),
				Vector2.RIGHT if ps.team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT
			)
			ps.has_ball = bool(pd.get("has_ball", false))
			ps.is_offside_flagged = bool(pd.get("is_offside_flagged", false))
			ps.is_gk_zone_active = bool(pd.get("is_gk_zone_active", false))
			state.players.append(ps)

	return state
