class_name LocalMatchHost
extends RefCounted

## In-memory local match adapter for Offline Training Mode (Sandbox & Bots)
## using the exact same ServerProtocol / MatchRoom message interface
## (GDD v1.7 Sections 1, 7.2, 8.2).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const BallStateScript: GDScript = preload("res://core_sim/ball_state.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const BotBaseScript: GDScript = preload("res://bots/bot_base.gd")
const BotFactoryScript: GDScript = preload("res://bots/bot_factory.gd")

enum HostMode {
	SANDBOX = 0,
	BOT_MATCH = 1,
}

var mode: int = HostMode.SANDBOX
var dummy_opponent_enabled: bool = false
var bot_profile_id: String = ""
var active_bot: BotBaseScript = null

var _room: MatchRoomScript = null
var _checkpoint: Dictionary = {}


func get_room() -> MatchRoomScript:
	return _room


func get_match_state() -> MatchStateScript:
	if _room == null:
		return null
	return _room.match_state


func setup_sandbox(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript,
	control_both_teams: bool = true
) -> Dictionary:
	mode = HostMode.SANDBOX
	dummy_opponent_enabled = not control_both_teams
	bot_profile_id = ""
	active_bot = null

	var cfg: MatchRoomScript.RoomConfig = MatchRoomScript.RoomConfig.new()
	cfg.turns_per_half = 999
	cfg.clocks_enabled = false
	cfg.afk_enabled = false
	cfg.ranked_mode = false
	cfg.tiebreaker_mode = "draw"

	_room = MatchRoomScript.new("local_sandbox", cfg)
	var l_join: Dictionary = _room.join_player(SimConstantsScript.TeamSide.LEFT, "local_left", left_preset)
	if not bool(l_join.get("ok", false)):
		return l_join
	var r_join: Dictionary = _room.join_player(SimConstantsScript.TeamSide.RIGHT, "local_right", right_preset)
	if not bool(r_join.get("ok", false)):
		return r_join

	_save_checkpoint_internal()
	return {
		"ok": true,
		"mode": mode,
		"dummy_opponent_enabled": dummy_opponent_enabled,
	}


func setup_bot_match(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript = null,
	p_config: MatchRoomScript.RoomConfig = null,
	p_bot_profile_id: String = ""
) -> Dictionary:
	mode = HostMode.BOT_MATCH
	dummy_opponent_enabled = false
	bot_profile_id = p_bot_profile_id
	active_bot = BotFactoryScript.create_bot(p_bot_profile_id) if not p_bot_profile_id.is_empty() else null

	var effective_right: TeamPresetScript = right_preset
	if effective_right == null and active_bot != null:
		effective_right = active_bot.build_default_preset(SimConstantsScript.TeamSide.RIGHT)

	var cfg: MatchRoomScript.RoomConfig = p_config
	if cfg == null:
		cfg = MatchRoomScript.RoomConfig.new()
		cfg.ranked_mode = false
		cfg.clocks_enabled = false
		cfg.afk_enabled = false

	_room = MatchRoomScript.new("local_bot_match", cfg)
	var l_join: Dictionary = _room.join_player(SimConstantsScript.TeamSide.LEFT, "local_player", left_preset)
	if not bool(l_join.get("ok", false)):
		return l_join
	var r_join: Dictionary = _room.join_player(SimConstantsScript.TeamSide.RIGHT, "local_bot", effective_right)
	if not bool(r_join.get("ok", false)):
		return r_join

	_checkpoint.clear()
	return {"ok": true, "mode": mode, "bot_profile_id": bot_profile_id}


# ------------------------------------------------------------------------------
# Unified ServerProtocol Message Interface
# ------------------------------------------------------------------------------
func send_client_message(team_id: int, msg: Dictionary) -> Dictionary:
	if _room == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ROOM_NOT_FOUND}

	var msg_type: String = str(msg.get("type", ""))
	if _is_sandbox_message(msg_type):
		if mode != HostMode.SANDBOX:
			_send_host_error(team_id, ServerProtocolScript.ERR_SANDBOX_NOT_ALLOWED, "Sandbox commands are only allowed in SANDBOX mode.")
			return {"ok": false, "error_code": ServerProtocolScript.ERR_SANDBOX_NOT_ALLOWED}
		return _handle_sandbox_message(team_id, msg_type, msg.get("payload", {}) as Dictionary)

	var res: Dictionary = _room.handle_client_message(team_id, msg)

	# In Sandbox with static dummy opponent, auto-confirm empty RIGHT orders once LEFT confirms
	if (
		mode == HostMode.SANDBOX
		and dummy_opponent_enabled
		and team_id == SimConstantsScript.TeamSide.LEFT
		and msg_type == ServerProtocolScript.MSG_SUBMIT_ORDERS
		and bool(res.get("ok", false))
		and _room.room_state == MatchRoomScript.RoomState.PLANNING
		and _room.match_state != null
	):
		var dummy_orders: TurnOrdersScript = TurnOrdersScript.new()
		dummy_orders.team_id = SimConstantsScript.TeamSide.RIGHT
		dummy_orders.turn_number = _room.match_state.turn_number
		_room.submit_turn_orders(SimConstantsScript.TeamSide.RIGHT, dummy_orders)
	elif (
		mode == HostMode.BOT_MATCH
		and active_bot != null
		and team_id == SimConstantsScript.TeamSide.LEFT
		and bool(res.get("ok", false))
		and _room.match_state != null
	):
		if msg_type == ServerProtocolScript.MSG_SUBMIT_ORDERS and _room.room_state == MatchRoomScript.RoomState.PLANNING:
			var bot_orders: TurnOrdersScript = active_bot.generate_orders(_room.match_state, SimConstantsScript.TeamSide.RIGHT)
			_room.submit_turn_orders(SimConstantsScript.TeamSide.RIGHT, bot_orders)
		elif msg_type == ServerProtocolScript.MSG_SUBMIT_PENALTY and _room.room_state == MatchRoomScript.RoomState.PENALTY_PLANNING:
			var kick_team: int = _room.penalty_shootout.next_kicking_team if _room.penalty_shootout != null else SimConstantsScript.TeamSide.LEFT
			var bot_is_kicker: bool = (kick_team == SimConstantsScript.TeamSide.RIGHT)
			var bot_y: float = active_bot.choose_penalty_y(_room.match_state, SimConstantsScript.TeamSide.RIGHT, bot_is_kicker)
			_room.submit_penalty_choice(SimConstantsScript.TeamSide.RIGHT, bot_y)

	return res


func poll(delta: float) -> void:
	if _room == null:
		return
	_room.poll(delta)
	if mode == HostMode.BOT_MATCH and active_bot != null and _room.match_state != null:
		var left_slot: MatchRoomScript.PlayerSlot = _room.get_slot(SimConstantsScript.TeamSide.LEFT)
		var right_slot: MatchRoomScript.PlayerSlot = _room.get_slot(SimConstantsScript.TeamSide.RIGHT)
		if _room.room_state == MatchRoomScript.RoomState.PLANNING:
			if left_slot != null and right_slot != null and left_slot.confirmed and not right_slot.confirmed:
				var bot_orders: TurnOrdersScript = active_bot.generate_orders(_room.match_state, SimConstantsScript.TeamSide.RIGHT)
				_room.submit_turn_orders(SimConstantsScript.TeamSide.RIGHT, bot_orders)
		elif _room.room_state == MatchRoomScript.RoomState.PENALTY_PLANNING:
			if left_slot != null and right_slot != null and left_slot.penalty_submitted and not right_slot.penalty_submitted:
				var kick_team: int = _room.penalty_shootout.next_kicking_team if _room.penalty_shootout != null else SimConstantsScript.TeamSide.LEFT
				var bot_is_kicker: bool = (kick_team == SimConstantsScript.TeamSide.RIGHT)
				var bot_y: float = active_bot.choose_penalty_y(_room.match_state, SimConstantsScript.TeamSide.RIGHT, bot_is_kicker)
				_room.submit_penalty_choice(SimConstantsScript.TeamSide.RIGHT, bot_y)


func pop_messages(team_id: int) -> Array[Dictionary]:
	if _room == null:
		return []
	return _room.pop_messages(team_id)


func peek_messages(team_id: int) -> Array[Dictionary]:
	if _room == null:
		return []
	return _room.peek_messages(team_id)


# ------------------------------------------------------------------------------
# Sandbox-Only Handlers (Free Placement, Checkpoint Save/Reset, Set-Piece Setup)
# ------------------------------------------------------------------------------
func _is_sandbox_message(msg_type: String) -> bool:
	return (
		msg_type == ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS
		or msg_type == ServerProtocolScript.MSG_SANDBOX_SAVE_CHECKPOINT
		or msg_type == ServerProtocolScript.MSG_SANDBOX_RESET_CHECKPOINT
		or msg_type == ServerProtocolScript.MSG_SANDBOX_SETUP_SET_PIECE
		or msg_type == ServerProtocolScript.MSG_SANDBOX_SET_DUMMY_OPPONENT
	)


func _handle_sandbox_message(
	team_id: int,
	msg_type: String,
	payload: Dictionary
) -> Dictionary:
	if _room == null or _room.match_state == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}

	match msg_type:
		ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS:
			return _apply_sandbox_positions(payload)
		ServerProtocolScript.MSG_SANDBOX_SAVE_CHECKPOINT:
			_save_checkpoint_internal()
			_emit_sandbox_updated("checkpoint_saved")
			return {"ok": true}
		ServerProtocolScript.MSG_SANDBOX_RESET_CHECKPOINT:
			if _checkpoint.is_empty():
				return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
			_restore_checkpoint_internal()
			_emit_sandbox_updated("checkpoint_restored")
			return {"ok": true}
		ServerProtocolScript.MSG_SANDBOX_SETUP_SET_PIECE:
			return _apply_sandbox_set_piece(payload)
		ServerProtocolScript.MSG_SANDBOX_SET_DUMMY_OPPONENT:
			dummy_opponent_enabled = bool(payload.get("enabled", true))
			_emit_sandbox_updated("dummy_opponent_toggled")
			return {"ok": true, "dummy_opponent_enabled": dummy_opponent_enabled}
		_:
			_send_host_error(team_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Unsupported sandbox message.")
			return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_MESSAGE}


func _apply_sandbox_positions(payload: Dictionary) -> Dictionary:
	var state: MatchStateScript = _room.match_state
	if payload.has("players") and payload["players"] is Array:
		for item: Variant in payload["players"] as Array:
			if not (item is Dictionary):
				continue
			var pd: Dictionary = item as Dictionary
			var pid: int = int(pd.get("player_id", -1))
			var p: PlayerStateScript = state.get_player(pid)
			if p == null:
				continue
			if pd.has("pos"):
				var pos: Vector2 = ServerProtocolScript.dict_to_vec2(pd["pos"], p.position)
				pos.x = clampf(pos.x, float(SimConstantsScript.GRID_MIN_X), float(SimConstantsScript.GRID_MAX_X))
				pos.y = clampf(pos.y, float(SimConstantsScript.GRID_MIN_Y), float(SimConstantsScript.GRID_MAX_Y))
				p.position = pos
				p.prev_position = pos
				p.velocity = Vector2.ZERO
			if p.is_goalkeeper():
				var own_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if p.team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
				p.is_gk_zone_active = own_pa.grow(SimConstantsScript.EPSILON).has_point(p.position)

	if payload.has("ball_owner_id"):
		var owner_id: int = int(payload["ball_owner_id"])
		for p: PlayerStateScript in state.players:
			if p != null:
				p.has_ball = (p.player_id == owner_id)
		if owner_id >= 0:
			var owner_p: PlayerStateScript = state.get_player(owner_id)
			if owner_p != null:
				state.ball.set_owned_by(owner_p.player_id, owner_p.team_id, owner_p.position)
		else:
			var b_pos: Vector2 = ServerProtocolScript.dict_to_vec2(payload.get("ball_pos", state.ball.position), state.ball.position)
			state.ball.set_loose_at(b_pos)
	elif payload.has("ball_pos"):
		var b_pos2: Vector2 = ServerProtocolScript.dict_to_vec2(payload["ball_pos"], state.ball.position)
		if state.ball.is_owned():
			var cur_owner: PlayerStateScript = state.get_player(state.ball.owner_id)
			if cur_owner != null:
				cur_owner.has_ball = false
		state.ball.set_loose_at(b_pos2)

	if payload.has("current_set_piece"):
		state.current_set_piece = int(payload["current_set_piece"])
	if payload.has("set_piece_team"):
		state.set_piece_team = int(payload["set_piece_team"])
	if payload.has("set_piece_spot"):
		state.set_piece_spot = ServerProtocolScript.dict_to_vec2(payload["set_piece_spot"], state.set_piece_spot)

	_clear_pending_turn_confirmations()
	_emit_sandbox_updated("positions_set")
	return {"ok": true}


func _apply_sandbox_set_piece(payload: Dictionary) -> Dictionary:
	var state: MatchStateScript = _room.match_state
	var sp_type: int = int(payload.get("set_piece_type", SimConstantsScript.SetPieceType.CORNER))
	var sp_team: int = int(payload.get("team_id", SimConstantsScript.TeamSide.LEFT))

	match sp_type:
		SimConstantsScript.SetPieceType.KICKOFF:
			MatchRulesScript.setup_kickoff(state, sp_team)
		SimConstantsScript.SetPieceType.THROW_IN:
			var exit_pt: Vector2 = ServerProtocolScript.dict_to_vec2(payload.get("spot", Vector2(11.0, 0.0)), Vector2(11.0, 0.0))
			MatchRulesScript.setup_throw_in(state, sp_team, exit_pt)
		SimConstantsScript.SetPieceType.GOAL_KICK:
			MatchRulesScript.setup_goal_kick(state, sp_team)
		SimConstantsScript.SetPieceType.CORNER:
			var default_corner: Vector2i = SimConstantsScript.CORNER_TOP_RIGHT if sp_team == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.CORNER_TOP_LEFT
			var corner_cell: Vector2i = ServerProtocolScript.dict_to_vec2i(payload.get("corner_cell", default_corner), default_corner)
			MatchRulesScript.setup_corner(state, sp_team, corner_cell)
		_:
			state.current_set_piece = SimConstantsScript.SetPieceType.NONE

	_clear_pending_turn_confirmations()
	_emit_sandbox_updated("set_piece_setup")
	return {"ok": true}


func _save_checkpoint_internal() -> void:
	if _room == null or _room.match_state == null:
		return
	var state: MatchStateScript = _room.match_state
	var saved_players: Array[Dictionary] = []
	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		saved_players.append({
			"player_id": p.player_id,
			"position": p.position,
			"prev_position": p.prev_position,
			"facing": p.facing,
			"has_ball": p.has_ball,
			"is_offside_flagged": p.is_offside_flagged,
			"is_gk_zone_active": p.is_gk_zone_active,
			"slide_tackle_available_turn": p.slide_tackle_available_turn,
			"skill_available_turn": p.skill_available_turn.duplicate(true),
		})

	_checkpoint = {
		"turn_number": state.turn_number,
		"half": state.half,
		"half_turn_count": state.half_turn_count,
		"phase": state.phase,
		"score_left": state.score_left,
		"score_right": state.score_right,
		"winner_team": state.winner_team,
		"current_set_piece": state.current_set_piece,
		"set_piece_team": state.set_piece_team,
		"set_piece_spot": state.set_piece_spot,
		"ball": state.ball.clone(),
		"players": saved_players,
		"room_state": _room.room_state,
	}


func _restore_checkpoint_internal() -> void:
	if _room == null or _room.match_state == null or _checkpoint.is_empty():
		return
	var state: MatchStateScript = _room.match_state
	state.turn_number = int(_checkpoint["turn_number"])
	state.half = int(_checkpoint["half"])
	state.half_turn_count = int(_checkpoint["half_turn_count"])
	state.phase = int(_checkpoint["phase"])
	state.score_left = int(_checkpoint["score_left"])
	state.score_right = int(_checkpoint["score_right"])
	state.winner_team = int(_checkpoint["winner_team"])
	state.current_set_piece = int(_checkpoint["current_set_piece"])
	state.set_piece_team = int(_checkpoint["set_piece_team"])
	state.set_piece_spot = _checkpoint["set_piece_spot"] as Vector2
	state.ball = (_checkpoint["ball"] as BallStateScript).clone() as BallStateScript

	var saved_players: Array = _checkpoint["players"] as Array
	for item: Variant in saved_players:
		var pd: Dictionary = item as Dictionary
		var p: PlayerStateScript = state.get_player(int(pd["player_id"]))
		if p == null:
			continue
		p.position = pd["position"] as Vector2
		p.prev_position = pd["prev_position"] as Vector2
		p.facing = pd["facing"] as Vector2
		p.velocity = Vector2.ZERO
		p.has_ball = bool(pd["has_ball"])
		p.is_offside_flagged = bool(pd["is_offside_flagged"])
		p.is_gk_zone_active = bool(pd["is_gk_zone_active"])
		p.slide_tackle_available_turn = int(pd["slide_tackle_available_turn"])
		p.skill_available_turn = (pd["skill_available_turn"] as Dictionary).duplicate(true)

	_room.room_state = int(_checkpoint["room_state"])
	_clear_pending_turn_confirmations()


func _clear_pending_turn_confirmations() -> void:
	if _room == null:
		return
	for side: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var slot: MatchRoomScript.PlayerSlot = _room.get_slot(side)
		if slot != null:
			slot.pending_orders = null
			slot.confirmed = false
			slot.timed_out_this_turn = false


func _emit_sandbox_updated(reason: String) -> void:
	if _room == null:
		return
	var payload: Dictionary = {
		"reason": reason,
		"dummy_opponent_enabled": dummy_opponent_enabled,
		"state": ServerProtocolScript.match_state_to_dict(_room.match_state),
	}
	_room._broadcast(ServerProtocolScript.MSG_SANDBOX_UPDATED, payload)


func _send_host_error(team_id: int, error_code: String, error_msg: String) -> void:
	if _room != null:
		_room._send_error(team_id, error_code, error_msg)
