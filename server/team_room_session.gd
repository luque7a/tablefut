class_name TeamRoomSession
extends RefCounted

## Authoritative TEAM_COOP PvP room session wrapping MatchRoom/CoreSim cleanly.
## Supports 1..6 human peers per team (2v2, 3v3, 6v6, asymmetric 2v3, etc.),
## strict per-athlete ownership validation, allies-only TEAM_DRAFT_UPDATE broadcast,
## individual peer_ready toggling, shared team clocks, and automatic athlete
## redistribution/restoration on disconnect/reconnect within 60s.

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const TeamRosterAllocatorScript: GDScript = preload("res://server/team_roster_allocator.gd")

const MODE_TEAM_COOP: String = "TEAM_COOP"

const TEAMMATE_COLORS: Array[String] = [
	"#38BDF8", # sky blue
	"#4ADE80", # emerald green
	"#FACC15", # gold
	"#FB923C", # orange
	"#C084FC", # violet
	"#F472B6", # pink
]


class TeamPeerInfo:
	extends RefCounted

	var peer_id: int = -1
	var player_uid: String = ""
	var display_name: String = ""
	var team_id: int = SimConstantsScript.TeamSide.LEFT
	var session_token: String = ""
	var connected: bool = true
	var color_index: int = 0
	var color_hex: String = TEAMMATE_COLORS[0]
	var is_captain: bool = false


var room_id: String = ""
var room_code: String = ""
var mode: String = MODE_TEAM_COOP
var core_room: MatchRoomScript = null
var allocator: TeamRosterAllocatorScript = TeamRosterAllocatorScript.new()

var _peers: Dictionary = {} # peer_id (int) -> TeamPeerInfo
var _peer_outboxes: Dictionary = {} # peer_id (int) -> Array[Dictionary]
var _team_order_peers: Dictionary = {
	SimConstantsScript.TeamSide.LEFT: [] as Array[int],
	SimConstantsScript.TeamSide.RIGHT: [] as Array[int],
}
var _peer_ready: Dictionary = {} # peer_id (int) -> bool
var _team_drafts: Dictionary = {
	SimConstantsScript.TeamSide.LEFT: TurnOrdersScript.new(),
	SimConstantsScript.TeamSide.RIGHT: TurnOrdersScript.new(),
}
var _idx_to_pid: Dictionary = {
	SimConstantsScript.TeamSide.LEFT: {},
	SimConstantsScript.TeamSide.RIGHT: {},
}
var _pid_to_idx: Dictionary = {
	SimConstantsScript.TeamSide.LEFT: {},
	SimConstantsScript.TeamSide.RIGHT: {},
}
var _lobby_presets: Dictionary = {
	SimConstantsScript.TeamSide.LEFT: null,
	SimConstantsScript.TeamSide.RIGHT: null,
}
var _rematch_peer_requests: Dictionary = {} # peer_id (int) -> bool
var _seq_counter: int = 0


func _init(
	p_room_id: String,
	p_room_code: String,
	p_config: MatchRoomScript.RoomConfig = null
) -> void:
	room_id = p_room_id
	room_code = p_room_code
	var cfg: MatchRoomScript.RoomConfig = p_config if p_config != null else MatchRoomScript.RoomConfig.new()
	cfg.ranked_mode = false
	cfg.sync_playback_window = true
	core_room = MatchRoomScript.new(p_room_id, cfg)
	_team_drafts[SimConstantsScript.TeamSide.LEFT] = TurnOrdersScript.new()
	_team_drafts[SimConstantsScript.TeamSide.RIGHT] = TurnOrdersScript.new()
	(_team_drafts[SimConstantsScript.TeamSide.LEFT] as TurnOrdersScript).team_id = SimConstantsScript.TeamSide.LEFT
	(_team_drafts[SimConstantsScript.TeamSide.RIGHT] as TurnOrdersScript).team_id = SimConstantsScript.TeamSide.RIGHT


func get_peer(peer_id: int) -> TeamPeerInfo:
	return _peers.get(peer_id, null) as TeamPeerInfo


func get_connected_peer_count() -> int:
	var n: int = 0
	for p_var: Variant in _peers.values():
		var info: TeamPeerInfo = p_var as TeamPeerInfo
		if info != null and info.connected:
			n += 1
	return n


func get_team_peers(team_id: int, connected_only: bool = false) -> Array[int]:
	var raw: Array = _team_order_peers.get(team_id, []) as Array
	var out: Array[int] = []
	for pid_var: Variant in raw:
		var pid: int = int(pid_var)
		var info: TeamPeerInfo = get_peer(pid)
		if info == null:
			continue
		if connected_only and not info.connected:
			continue
		out.append(pid)
	return out


func get_team_captain_id(team_id: int) -> int:
	var list: Array[int] = get_team_peers(team_id, true)
	if not list.is_empty():
		return list[0]
	var all_list: Array[int] = get_team_peers(team_id, false)
	return all_list[0] if not all_list.is_empty() else -1


func pop_peer_messages(peer_id: int) -> Array[Dictionary]:
	if not _peer_outboxes.has(peer_id):
		return []
	var arr: Array = _peer_outboxes[peer_id] as Array
	var out: Array[Dictionary] = []
	for item: Variant in arr:
		if item is Dictionary:
			out.append(item as Dictionary)
	arr.clear()
	return out


# ------------------------------------------------------------------------------
# Lobby Membership, Sides, Athlete Swap, Shared GK & Captain Preset Lock
# ------------------------------------------------------------------------------
func add_peer(
	peer_id: int,
	player_uid: String,
	display_name: String,
	preferred_team: int = -1,
	shared_gk_on_five: bool = false
) -> Dictionary:
	if _peers.has(peer_id):
		var existing: TeamPeerInfo = _peers[peer_id] as TeamPeerInfo
		return {
			"ok": true,
			"team_id": existing.team_id,
			"session_token": existing.session_token,
		}

	var left_count: int = get_team_peers(SimConstantsScript.TeamSide.LEFT, false).size()
	var right_count: int = get_team_peers(SimConstantsScript.TeamSide.RIGHT, false).size()
	var team_id: int = preferred_team
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		team_id = SimConstantsScript.TeamSide.LEFT if left_count <= right_count else SimConstantsScript.TeamSide.RIGHT

	var target_count: int = left_count if team_id == SimConstantsScript.TeamSide.LEFT else right_count
	if target_count >= TeamRosterAllocatorScript.ATHLETES_PER_TEAM:
		var other_team: int = 1 - team_id
		var other_count: int = right_count if team_id == SimConstantsScript.TeamSide.LEFT else left_count
		if preferred_team < 0 and other_count < TeamRosterAllocatorScript.ATHLETES_PER_TEAM:
			team_id = other_team
		else:
			return {"ok": false, "error_code": ServerProtocolScript.ERR_TEAM_FULL, "error": "Time já atingiu o limite de 6 jogadores."}

	var clean_uid: String = player_uid.strip_edges()
	if clean_uid.is_empty():
		clean_uid = "peer_%d" % peer_id
	var clean_name: String = display_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Jogador %d" % peer_id

	var info: TeamPeerInfo = TeamPeerInfo.new()
	info.peer_id = peer_id
	info.player_uid = clean_uid
	info.display_name = clean_name
	info.team_id = team_id
	info.session_token = ServerProtocolScript.generate_session_token()
	info.connected = true
	_peers[peer_id] = info
	_peer_outboxes[peer_id] = []
	_peer_ready[peer_id] = false

	var order_arr: Array = _team_order_peers[team_id] as Array
	order_arr.append(peer_id)
	_refresh_team_peer_colors_and_captains(team_id)

	var keep_shared: bool = shared_gk_on_five or allocator.get_shared_gk_on_five(team_id)
	allocator.set_team_peers(team_id, get_team_peers(team_id, true), keep_shared)

	# Keep core_room aware that this team slot is joined (without locking preset yet)
	var core_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(team_id)
	if not core_slot.joined:
		core_room.join_player(team_id, clean_uid, null)
		core_room.pop_messages(team_id)
	elif not core_slot.connected:
		core_slot.connected = true

	broadcast_lobby_state()
	return {
		"ok": true,
		"team_id": team_id,
		"session_token": info.session_token,
	}


func remove_peer_in_lobby(peer_id: int) -> void:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return
	var team_id: int = info.team_id
	var order_arr: Array = _team_order_peers[team_id] as Array
	order_arr.erase(peer_id)
	_peers.erase(peer_id)
	_peer_outboxes.erase(peer_id)
	_peer_ready.erase(peer_id)
	_rematch_peer_requests.erase(peer_id)
	_refresh_team_peer_colors_and_captains(team_id)
	var remaining: Array[int] = get_team_peers(team_id, true)
	allocator.set_team_peers(team_id, remaining, allocator.get_shared_gk_on_five(team_id))
	if remaining.is_empty():
		var core_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(team_id)
		core_slot.joined = false
		core_slot.connected = false
		core_slot.preset = null
		core_slot.preset_locked = false
	broadcast_lobby_state()


func switch_peer_side(peer_id: int, target_team_id: int) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if core_room.room_state != MatchRoomScript.RoomState.LOBBY:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_INVALID_PHASE, "Troca de lado permitida apenas no lobby.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	if target_team_id != SimConstantsScript.TeamSide.LEFT and target_team_id != SimConstantsScript.TeamSide.RIGHT:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if info.team_id == target_team_id:
		return {"ok": true, "team_id": target_team_id}
	if get_team_peers(target_team_id, false).size() >= TeamRosterAllocatorScript.ATHLETES_PER_TEAM:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_TEAM_FULL, "Time destino está cheio (6/6).")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_TEAM_FULL}

	var old_team: int = info.team_id
	(_team_order_peers[old_team] as Array).erase(peer_id)
	(_team_order_peers[target_team_id] as Array).append(peer_id)
	info.team_id = target_team_id

	_refresh_team_peer_colors_and_captains(old_team)
	_refresh_team_peer_colors_and_captains(target_team_id)
	allocator.set_team_peers(old_team, get_team_peers(old_team, true), allocator.get_shared_gk_on_five(old_team))
	allocator.set_team_peers(target_team_id, get_team_peers(target_team_id, true), allocator.get_shared_gk_on_five(target_team_id))

	var old_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(old_team)
	if get_team_peers(old_team, true).is_empty():
		old_slot.joined = false
		old_slot.connected = false
		old_slot.preset_locked = false
		old_slot.preset = null
	var new_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(target_team_id)
	if not new_slot.joined:
		core_room.join_player(target_team_id, info.player_uid, null)
		core_room.pop_messages(target_team_id)

	broadcast_lobby_state()
	return {"ok": true, "team_id": target_team_id}


func swap_athletes(peer_id: int, athlete_a: int, athlete_b: int) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if core_room.room_state != MatchRoomScript.RoomState.LOBBY:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_INVALID_PHASE, "Troca de atletas permitida apenas no lobby.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	var swap_res: Dictionary = allocator.swap_athlete_owner(info.team_id, athlete_a, athlete_b)
	if not bool(swap_res.get("ok", false)):
		_send_peer_error(peer_id, str(swap_res.get("error_code", "ERR_INVALID_ATHLETE_INDEX")), "Índices de atleta inválidos para troca.")
		return swap_res
	broadcast_lobby_state()
	_broadcast_ownership_updated(info.team_id, "swap")
	return swap_res


func toggle_shared_gk(peer_id: int, enabled: bool) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if not info.is_captain:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_NOT_TEAM_CAPTAIN, "Apenas o capitão pode alterar o goleiro compartilhado.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_NOT_TEAM_CAPTAIN}
	allocator.set_shared_gk_on_five(info.team_id, enabled)
	broadcast_lobby_state()
	_broadcast_ownership_updated(info.team_id, "shared_gk_toggled")
	return {"ok": true, "shared_gk_on_five": enabled}


func lock_team_preset(peer_id: int, raw_preset: TeamPresetScript) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_TEAM}
	if not info.is_captain:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_NOT_TEAM_CAPTAIN, "Apenas o capitão pode confirmar o preset do time.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_NOT_TEAM_CAPTAIN}
	if raw_preset == null:
		_send_peer_error(peer_id, "ERR_NULL_PRESET", "Preset inválido.")
		return {"ok": false, "error_code": "ERR_NULL_PRESET"}

	var mirrored: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(raw_preset, info.team_id)
	var lock_res: Dictionary = core_room.lock_preset(info.team_id, mirrored)
	if bool(lock_res.get("ok", false)):
		_lobby_presets[info.team_id] = mirrored.duplicate_preset()
	_drain_core_room_messages()
	if core_room.room_state == MatchRoomScript.RoomState.LOBBY:
		broadcast_lobby_state()
	return lock_res


# ------------------------------------------------------------------------------
# Authoritative Message Dispatch
# ------------------------------------------------------------------------------
func handle_peer_message(peer_id: int, msg: Dictionary) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ROOM_NOT_FOUND}

	var msg_type: String = str(msg.get("type", ""))
	var payload_var: Variant = msg.get("payload", {})
	var payload: Dictionary = payload_var as Dictionary if payload_var is Dictionary else {}

	match msg_type:
		ServerProtocolScript.MSG_PING:
			_send_to_peer(peer_id, ServerProtocolScript.MSG_PONG, {
				"client_time": payload.get("client_time", 0),
			})
			return {"ok": true}
		ServerProtocolScript.MSG_TEAM_SWITCH_SIDE:
			return switch_peer_side(peer_id, int(payload.get("team_id", 1 - info.team_id)))
		ServerProtocolScript.MSG_TEAM_SWAP_ATHLETES:
			return swap_athletes(peer_id, int(payload.get("athlete_a", -1)), int(payload.get("athlete_b", -1)))
		ServerProtocolScript.MSG_TEAM_TOGGLE_SHARED_GK:
			return toggle_shared_gk(peer_id, bool(payload.get("enabled", false)))
		ServerProtocolScript.MSG_TEAM_LOCK_PRESET, ServerProtocolScript.MSG_LOCK_PRESET:
			var p_raw: Variant = payload.get("preset", payload)
			if not (p_raw is Dictionary):
				_send_peer_error(peer_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Payload de preset inválido.")
				return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_MESSAGE}
			var parsed_p: TeamPresetScript = ServerProtocolScript.team_preset_from_dict(p_raw as Dictionary)
			return lock_team_preset(peer_id, parsed_p)
		ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE:
			return handle_draft_update(peer_id, payload)
		ServerProtocolScript.MSG_TEAM_TOGGLE_READY:
			return handle_toggle_ready(peer_id, payload)
		ServerProtocolScript.MSG_PLAYBACK_ACK:
			var ack_res: Dictionary = core_room.handle_playback_ack(info.team_id, int(payload.get("turn_number", 0)))
			_drain_core_room_messages()
			return ack_res
		ServerProtocolScript.MSG_FORFEIT_MATCH:
			var f_res: Dictionary = core_room.handle_forfeit(info.team_id)
			_drain_core_room_messages()
			return f_res
		ServerProtocolScript.MSG_SUBMIT_PENALTY:
			var pen_res: Dictionary = core_room.submit_penalty_choice(info.team_id, float(payload.get("y", SimConstantsScript.CENTER_Y)))
			_drain_core_room_messages()
			return pen_res
		ServerProtocolScript.MSG_REQUEST_REMATCH:
			return _handle_rematch_request(peer_id)
		_:
			_send_peer_error(peer_id, ServerProtocolScript.ERR_INVALID_MESSAGE, "Mensagem não suportada em TEAM_COOP: %s" % msg_type)
			return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_MESSAGE}


# ------------------------------------------------------------------------------
# Strict Ownership Draft Validation & Allies-Only Broadcast
# ------------------------------------------------------------------------------
func handle_draft_update(peer_id: int, payload: Dictionary) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ROOM_NOT_FOUND}
	if core_room.room_state != MatchRoomScript.RoomState.PLANNING or core_room.match_state == null:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_INVALID_PHASE, "Rascunhos aceitos apenas durante PLANNING.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	var core_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(info.team_id)
	if core_slot.confirmed:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_ALREADY_CONFIRMED, "As ordens da equipe já foram travadas neste turno.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ALREADY_CONFIRMED}

	var athlete_idx: int = -1
	var player_id: int = -1
	if payload.has("athlete_idx"):
		athlete_idx = int(payload["athlete_idx"])
		player_id = int((_idx_to_pid[info.team_id] as Dictionary).get(athlete_idx, -1))
	if payload.has("player_id") and player_id < 0:
		player_id = int(payload["player_id"])
		athlete_idx = int((_pid_to_idx[info.team_id] as Dictionary).get(player_id, -1))
	if athlete_idx < 0 and player_id >= 0:
		athlete_idx = int((_pid_to_idx[info.team_id] as Dictionary).get(player_id, -1))

	if athlete_idx < 0 or not allocator.can_peer_control(info.team_id, peer_id, athlete_idx):
		_send_peer_error(
			peer_id,
			ServerProtocolScript.ERR_NOT_ATHLETE_OWNER,
			"Você não possui autoridade sobre o atleta %d." % athlete_idx
		)
		return {"ok": false, "error_code": ServerProtocolScript.ERR_NOT_ATHLETE_OWNER}

	var draft_orders: TurnOrdersScript = _team_drafts[info.team_id] as TurnOrdersScript
	draft_orders.team_id = info.team_id
	draft_orders.turn_number = core_room.match_state.turn_number

	var p1_dict: Variant = null
	var p2_dict: Variant = null
	if player_id >= 0:
		if payload.has("phase1"):
			var raw_p1: Variant = payload["phase1"]
			if raw_p1 is Dictionary and not (raw_p1 as Dictionary).is_empty():
				var po1: PhaseOrderScript = ServerProtocolScript.phase_order_from_dict(raw_p1 as Dictionary)
				draft_orders.set_phase1(player_id, po1)
				p1_dict = ServerProtocolScript.phase_order_to_dict(po1)
			else:
				draft_orders.set_phase1(player_id, null)
				p1_dict = {}
		if payload.has("phase2"):
			var raw_p2: Variant = payload["phase2"]
			if raw_p2 is Dictionary and not (raw_p2 as Dictionary).is_empty():
				var po2: PhaseOrderScript = ServerProtocolScript.phase_order_from_dict(raw_p2 as Dictionary)
				draft_orders.set_phase2(player_id, po2)
				p2_dict = ServerProtocolScript.phase_order_to_dict(po2)
			else:
				draft_orders.set_phase2(player_id, null)
				p2_dict = {}

	if bool(_peer_ready.get(peer_id, false)):
		_peer_ready[peer_id] = false
		_broadcast_team_ready_state(info.team_id)

	var out_payload: Dictionary = {
		"team_id": info.team_id,
		"from_peer_id": peer_id,
		"athlete_idx": athlete_idx,
		"player_id": player_id,
		"turn_number": core_room.match_state.turn_number,
	}
	if payload.has("phase1"):
		out_payload["phase1"] = p1_dict
	if payload.has("phase2"):
		out_payload["phase2"] = p2_dict

	# Broadcast STRICTLY to teammates on the SAME team_id (never to opponents!)
	_broadcast_to_team(info.team_id, ServerProtocolScript.MSG_TEAM_DRAFT_UPDATE, out_payload, peer_id)
	return {"ok": true, "athlete_idx": athlete_idx, "player_id": player_id}


# ------------------------------------------------------------------------------
# Individual Ready Toggling & Team Lock
# ------------------------------------------------------------------------------
func handle_toggle_ready(peer_id: int, payload: Dictionary) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ROOM_NOT_FOUND}
	if core_room.room_state != MatchRoomScript.RoomState.PLANNING or core_room.match_state == null:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_INVALID_PHASE, "Ready disponível apenas durante PLANNING.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	var core_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(info.team_id)
	if core_slot.confirmed:
		return {"ok": true, "team_locked": true}

	# Optional partial orders submitted alongside ready toggle — validate strict ownership
	if payload.has("orders") and payload["orders"] is Dictionary:
		var merge_res: Dictionary = _merge_validated_peer_orders(peer_id, info.team_id, payload["orders"] as Dictionary)
		if not bool(merge_res.get("ok", false)):
			return merge_res

	var new_ready: bool = bool(payload["ready"]) if payload.has("ready") else (not bool(_peer_ready.get(peer_id, false)))
	_peer_ready[peer_id] = new_ready
	_broadcast_team_ready_state(info.team_id)

	var locked: bool = _try_lock_team_orders(info.team_id)
	return {"ok": true, "ready": new_ready, "team_locked": locked}


func _merge_validated_peer_orders(
	peer_id: int,
	team_id: int,
	raw_orders: Dictionary
) -> Dictionary:
	var pid_to_idx: Dictionary = _pid_to_idx[team_id] as Dictionary
	var parsed: TurnOrdersScript = ServerProtocolScript.turn_orders_from_dict(raw_orders)
	if parsed == null:
		return {"ok": true}

	var ordered_ids: Array[int] = parsed.get_ordered_player_ids()
	for pid: int in ordered_ids:
		var a_idx: int = int(pid_to_idx.get(pid, -1))
		if a_idx < 0 or not allocator.can_peer_control(team_id, peer_id, a_idx):
			_send_peer_error(
				peer_id,
				ServerProtocolScript.ERR_NOT_ATHLETE_OWNER,
				"Ordens incluem atleta %d pertencente a outro jogador." % pid
			)
			return {"ok": false, "error_code": ServerProtocolScript.ERR_NOT_ATHLETE_OWNER}

	var team_draft: TurnOrdersScript = _team_drafts[team_id] as TurnOrdersScript
	team_draft.team_id = team_id
	team_draft.turn_number = core_room.match_state.turn_number
	for pid: int in ordered_ids:
		team_draft.set_phase1(pid, parsed.get_phase1(pid))
		team_draft.set_phase2(pid, parsed.get_phase2(pid))
	return {"ok": true}


func _try_lock_team_orders(team_id: int) -> bool:
	if core_room.room_state != MatchRoomScript.RoomState.PLANNING or core_room.match_state == null:
		return false
	var core_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(team_id)
	if core_slot.confirmed:
		return true
	var online: Array[int] = get_team_peers(team_id, true)
	if online.is_empty():
		return false
	for pid: int in online:
		if not bool(_peer_ready.get(pid, false)):
			return false

	var merged: TurnOrdersScript = _team_drafts[team_id] as TurnOrdersScript
	merged.team_id = team_id
	merged.turn_number = core_room.match_state.turn_number
	var res: Dictionary = core_room.submit_turn_orders(team_id, merged)
	_drain_core_room_messages()
	if not bool(res.get("ok", false)):
		for pid: int in online:
			_peer_ready[pid] = false
		_broadcast_team_ready_state(team_id)
		return false
	return true


# ------------------------------------------------------------------------------
# Poll (Shared Clocks Timeout uses Merged Team Drafts!)
# ------------------------------------------------------------------------------
func poll(delta: float) -> void:
	if core_room == null:
		return
	if core_room.config.clocks_enabled and core_room.room_state == MatchRoomScript.RoomState.PLANNING and core_room.match_state != null:
		for team_id: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
			var slot: MatchRoomScript.PlayerSlot = core_room.get_slot(team_id)
			if slot.confirmed:
				continue
			if slot.turn_remaining + slot.bank_remaining <= delta + SimConstantsScript.EPSILON:
				var draft: TurnOrdersScript = _team_drafts[team_id] as TurnOrdersScript
				draft.team_id = team_id
				draft.turn_number = core_room.match_state.turn_number
				if core_room.match_state.current_set_piece != SimConstantsScript.SetPieceType.NONE and core_room.match_state.set_piece_team == team_id:
					draft = MatchRulesScript.generate_timeout_set_piece_order(core_room.match_state, team_id)
				var sub_res: Dictionary = core_room.submit_turn_orders(team_id, draft)
				if not bool(sub_res.get("ok", false)):
					core_room.poll(delta)
					_drain_core_room_messages()
					return
	core_room.poll(delta)
	_drain_core_room_messages()


# ------------------------------------------------------------------------------
# Disconnect Redistribution & 60s Reconnect Restoration
# ------------------------------------------------------------------------------
func handle_peer_disconnect(peer_id: int, now_sec: float = -1.0) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ROOM_NOT_FOUND}

	if core_room.room_state == MatchRoomScript.RoomState.LOBBY:
		remove_peer_in_lobby(peer_id)
		return {"ok": true, "removed_in_lobby": true}

	info.connected = false
	_peer_ready.erase(peer_id)
	var red: Dictionary = allocator.redistribute_on_disconnect(peer_id, now_sec)
	_broadcast_ownership_updated(info.team_id, "disconnect_redistributed")

	if bool(red.get("all_team_offline", false)):
		core_room.handle_disconnect(info.team_id)
		_drain_core_room_messages()
	else:
		_broadcast_team_ready_state(info.team_id)
		_try_lock_team_orders(info.team_id)

	return red


func handle_peer_reconnect(
	new_peer_id: int,
	session_token: String,
	now_sec: float = -1.0
) -> Dictionary:
	var found_info: TeamPeerInfo = null
	var old_peer_id: int = -1
	for pid_var: Variant in _peers.keys():
		var candidate: TeamPeerInfo = _peers[pid_var] as TeamPeerInfo
		if candidate != null and not session_token.is_empty() and candidate.session_token == session_token:
			found_info = candidate
			old_peer_id = int(pid_var)
			break

	if found_info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_SESSION_TOKEN}

	if old_peer_id != new_peer_id:
		_peers.erase(old_peer_id)
		_peer_outboxes.erase(old_peer_id)
		found_info.peer_id = new_peer_id
		_peers[new_peer_id] = found_info
		_peer_outboxes[new_peer_id] = []
		var order_arr: Array = _team_order_peers[found_info.team_id] as Array
		for i: int in range(order_arr.size()):
			if int(order_arr[i]) == old_peer_id:
				order_arr[i] = new_peer_id
		allocator.rebind_peer_id(old_peer_id, new_peer_id)

	found_info.connected = true
	_peer_ready[new_peer_id] = false
	var rest: Dictionary = allocator.restore_on_reconnect(new_peer_id, now_sec)
	_refresh_team_peer_colors_and_captains(found_info.team_id)

	var core_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(found_info.team_id)
	if not core_slot.connected:
		core_room.handle_reconnect(found_info.team_id, core_slot.session_token)
	else:
		core_room.send_snapshot_to_team(found_info.team_id)
		# Only deliver snapshot to the reconnecting peer, not teammates
		var team_msgs: Array[Dictionary] = core_room.pop_messages(found_info.team_id)
		for m: Dictionary in team_msgs:
			if str(m.get("type", "")) == ServerProtocolScript.MSG_RECONNECT_SNAPSHOT:
				var p: Dictionary = (m.get("payload", {}) as Dictionary).duplicate(true)
				_enrich_payload_with_coop(p, found_info.team_id, new_peer_id)
				p["team_drafts"] = ServerProtocolScript.turn_orders_to_dict(_team_drafts[found_info.team_id] as TurnOrdersScript)
				_send_to_peer(new_peer_id, ServerProtocolScript.MSG_RECONNECT_SNAPSHOT, p)
	_drain_core_room_messages()

	_broadcast_ownership_updated(found_info.team_id, "reconnect_restored" if bool(rest.get("restored", false)) else "reconnect_reallocated")
	_broadcast_team_ready_state(found_info.team_id)
	return {
		"ok": true,
		"team_id": found_info.team_id,
		"restored": bool(rest.get("restored", false)),
		"expired": bool(rest.get("expired", false)),
	}


func _handle_rematch_request(peer_id: int) -> Dictionary:
	var info: TeamPeerInfo = get_peer(peer_id)
	if info == null:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_ROOM_NOT_FOUND}
	if core_room.room_state != MatchRoomScript.RoomState.FINISHED:
		_send_peer_error(peer_id, ServerProtocolScript.ERR_INVALID_PHASE, "Revanche disponível apenas ao fim da partida.")
		return {"ok": false, "error_code": ServerProtocolScript.ERR_INVALID_PHASE}
	_rematch_peer_requests[peer_id] = true
	var left_online: Array[int] = get_team_peers(SimConstantsScript.TeamSide.LEFT, true)
	var right_online: Array[int] = get_team_peers(SimConstantsScript.TeamSide.RIGHT, true)
	var left_all: bool = not left_online.is_empty()
	for pid: int in left_online:
		if not bool(_rematch_peer_requests.get(pid, false)):
			left_all = false
	var right_all: bool = not right_online.is_empty()
	for pid: int in right_online:
		if not bool(_rematch_peer_requests.get(pid, false)):
			right_all = false
	_broadcast_all(ServerProtocolScript.MSG_REMATCH_STATUS, {
		"left_requested": left_all,
		"right_requested": right_all,
	})
	if left_all and right_all:
		_rematch_peer_requests.clear()
		core_room.reset_for_rematch()
		_reset_turn_drafts_and_ready()
		_drain_core_room_messages()
		broadcast_lobby_state()
		return {"ok": true, "rematch_started": true}
	return {"ok": true, "rematch_started": false}


# ------------------------------------------------------------------------------
# Fan-Out Bridge from MatchRoom -> Per-Peer Outboxes
# ------------------------------------------------------------------------------
func _drain_core_room_messages() -> void:
	for team_id: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var msgs: Array[Dictionary] = core_room.pop_messages(team_id)
		for m: Dictionary in msgs:
			var m_type: String = str(m.get("type", ""))
			var base_payload: Dictionary = (m.get("payload", {}) as Dictionary).duplicate(true)

			if m_type == ServerProtocolScript.MSG_MATCH_STARTED:
				_recompute_team_athlete_maps_from_state()
				_reset_turn_drafts_and_ready()
			elif m_type == ServerProtocolScript.MSG_PLANNING_STARTED:
				_recompute_team_athlete_maps_from_state()
				_reset_turn_drafts_and_ready()

			for pid: int in get_team_peers(team_id, true):
				var p_copy: Dictionary = base_payload.duplicate(true)
				if (
					m_type == ServerProtocolScript.MSG_MATCH_STARTED
					or m_type == ServerProtocolScript.MSG_PLANNING_STARTED
					or m_type == ServerProtocolScript.MSG_RECONNECT_SNAPSHOT
				):
					_enrich_payload_with_coop(p_copy, team_id, pid)
				if m_type == ServerProtocolScript.MSG_RECONNECT_SNAPSHOT:
					p_copy["team_drafts"] = ServerProtocolScript.turn_orders_to_dict(_team_drafts[team_id] as TurnOrdersScript)
				_send_to_peer(pid, m_type, p_copy)


func _recompute_team_athlete_maps_from_state() -> void:
	if core_room.match_state == null:
		return
	for team_id: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var m: Dictionary = TeamRosterAllocatorScript.build_athlete_index_map(core_room.match_state, team_id)
		_idx_to_pid[team_id] = m["idx_to_pid"]
		_pid_to_idx[team_id] = m["pid_to_idx"]


func _reset_turn_drafts_and_ready() -> void:
	for team_id: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var to: TurnOrdersScript = TurnOrdersScript.new()
		to.team_id = team_id
		to.turn_number = core_room.match_state.turn_number if core_room.match_state != null else 1
		_team_drafts[team_id] = to
	for pid_var: Variant in _peers.keys():
		_peer_ready[int(pid_var)] = false


func _enrich_payload_with_coop(payload: Dictionary, team_id: int, peer_id: int) -> void:
	payload["mode"] = MODE_TEAM_COOP
	payload["team_id"] = team_id
	payload["self_peer_id"] = peer_id
	payload["athlete_owner"] = allocator.get_team_ownership(team_id)
	payload["idx_to_pid"] = (_idx_to_pid[team_id] as Dictionary).duplicate(true)
	payload["pid_to_owner"] = _build_pid_to_owner(team_id)
	payload["peer_meta"] = _build_team_peer_meta(team_id)
	payload["shared_gk_on_five"] = allocator.get_shared_gk_on_five(team_id)
	payload["shared_gk_active"] = allocator.is_shared_gk_active(team_id)


func _build_pid_to_owner(team_id: int) -> Dictionary:
	var out: Dictionary = {}
	var ownership: Dictionary = allocator.get_team_ownership(team_id)
	var i2p: Dictionary = _idx_to_pid[team_id] as Dictionary
	for a_idx_var: Variant in ownership.keys():
		var a_idx: int = int(a_idx_var)
		if i2p.has(a_idx):
			out[int(i2p[a_idx])] = int(ownership[a_idx_var])
	return out


func _build_team_peer_meta(team_id: int) -> Dictionary:
	var meta: Dictionary = {}
	for pid: int in get_team_peers(team_id, false):
		var info: TeamPeerInfo = get_peer(pid)
		if info == null:
			continue
		meta[str(pid)] = {
			"peer_id": info.peer_id,
			"display_name": info.display_name,
			"color_hex": info.color_hex,
			"is_captain": info.is_captain,
			"connected": info.connected,
			"ready": bool(_peer_ready.get(pid, false)),
		}
	return meta


func _refresh_team_peer_colors_and_captains(team_id: int) -> void:
	var list: Array[int] = get_team_peers(team_id, false)
	var cap_id: int = get_team_captain_id(team_id)
	for idx: int in range(list.size()):
		var info: TeamPeerInfo = get_peer(list[idx])
		if info == null:
			continue
		info.color_index = idx % TEAMMATE_COLORS.size()
		info.color_hex = TEAMMATE_COLORS[info.color_index]
		info.is_captain = (info.peer_id == cap_id)


# ------------------------------------------------------------------------------
# Broadcast Helpers
# ------------------------------------------------------------------------------
func broadcast_lobby_state() -> void:
	var payload: Dictionary = {
		"mode": MODE_TEAM_COOP,
		"code": room_code,
		"room_id": room_id,
		"room_state": core_room.room_state,
		"config": {
			"turns_per_half": core_room.config.turns_per_half,
			"turn_time_seconds": core_room.config.turn_time_seconds,
			"bank_time_seconds": core_room.config.bank_time_seconds,
			"tiebreaker_mode": core_room.config.tiebreaker_mode,
			"clocks_enabled": core_room.config.clocks_enabled,
		},
		"left": _build_team_lobby_dict(SimConstantsScript.TeamSide.LEFT),
		"right": _build_team_lobby_dict(SimConstantsScript.TeamSide.RIGHT),
	}
	_broadcast_all(ServerProtocolScript.MSG_TEAM_LOBBY_STATE, payload)


func _build_team_lobby_dict(team_id: int) -> Dictionary:
	var core_slot: MatchRoomScript.PlayerSlot = core_room.get_slot(team_id)
	var preset_locked: bool = core_slot.preset_locked
	var peers_arr: Array[Dictionary] = []
	for pid: int in get_team_peers(team_id, false):
		var info: TeamPeerInfo = get_peer(pid)
		if info != null:
			peers_arr.append({
				"peer_id": info.peer_id,
				"display_name": info.display_name,
				"color_hex": info.color_hex,
				"is_captain": info.is_captain,
				"connected": info.connected,
			})
	return {
		"team_id": team_id,
		"peers": peers_arr,
		"athlete_owner": allocator.get_team_ownership(team_id),
		"shared_gk_on_five": allocator.get_shared_gk_on_five(team_id),
		"shared_gk_active": allocator.is_shared_gk_active(team_id),
		"preset_locked": preset_locked,
		"captain_peer_id": get_team_captain_id(team_id),
	}


func _broadcast_ownership_updated(team_id: int, reason: String) -> void:
	var payload: Dictionary = {
		"team_id": team_id,
		"reason": reason,
		"athlete_owner": allocator.get_team_ownership(team_id),
		"idx_to_pid": (_idx_to_pid[team_id] as Dictionary).duplicate(true),
		"pid_to_owner": _build_pid_to_owner(team_id),
		"peer_meta": _build_team_peer_meta(team_id),
		"shared_gk_on_five": allocator.get_shared_gk_on_five(team_id),
		"shared_gk_active": allocator.is_shared_gk_active(team_id),
	}
	_broadcast_to_team(team_id, ServerProtocolScript.MSG_OWNERSHIP_UPDATED, payload)


func _broadcast_team_ready_state(team_id: int) -> void:
	var online: Array[int] = get_team_peers(team_id, true)
	var ready_map: Dictionary = {}
	var ready_count: int = 0
	for pid: int in online:
		var is_r: bool = bool(_peer_ready.get(pid, false))
		ready_map[str(pid)] = is_r
		if is_r:
			ready_count += 1
	_broadcast_to_team(team_id, ServerProtocolScript.MSG_TEAM_READY_STATE, {
		"team_id": team_id,
		"ready_map": ready_map,
		"ready_count": ready_count,
		"online_count": online.size(),
		"peer_meta": _build_team_peer_meta(team_id),
	})


func _broadcast_to_team(
	team_id: int,
	msg_type: String,
	payload: Dictionary,
	exclude_peer_id: int = -1
) -> void:
	for pid: int in get_team_peers(team_id, true):
		if pid == exclude_peer_id:
			continue
		_send_to_peer(pid, msg_type, payload)


func _broadcast_all(msg_type: String, payload: Dictionary) -> void:
	for pid_var: Variant in _peers.keys():
		var info: TeamPeerInfo = _peers[pid_var] as TeamPeerInfo
		if info != null and info.connected:
			_send_to_peer(info.peer_id, msg_type, payload)


func _send_to_peer(peer_id: int, msg_type: String, payload: Dictionary) -> void:
	if not _peer_outboxes.has(peer_id):
		return
	_seq_counter += 1
	var msg: Dictionary = ServerProtocolScript.make_message(msg_type, payload, room_id, _seq_counter)
	(_peer_outboxes[peer_id] as Array).append(msg)


func _send_peer_error(peer_id: int, error_code: String, error_msg: String) -> void:
	_send_to_peer(peer_id, ServerProtocolScript.MSG_ERROR, {
		"error_code": error_code,
		"error": error_msg,
	})
