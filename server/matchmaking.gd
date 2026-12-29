class_name MatchmakingService
extends RefCounted

## Ranked MMR Matchmaking Queue + Configurable Private Rooms by Code
## enforcing pre-queue preset lock & anti counter-pick secrecy until kickoff
## (GDD v1.7 Sections 1, 7.1).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchRoomScript: GDScript = preload("res://server/match_room.gd")
const PlayerProfileStoreScript: GDScript = preload("res://server/player_profile_store.gd")

const MMR_WINDOW_BASE: int = 100
const MMR_WINDOW_STEP: int = 50
const MMR_WINDOW_STEP_SEC: float = 10.0
const MMR_WINDOW_MAX: int = 500
const PRIVATE_CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PRIVATE_CODE_LEN: int = 6

const ERR_ALREADY_IN_QUEUE: String = "ERR_ALREADY_IN_QUEUE"
const ERR_EMPTY_UID: String = "ERR_EMPTY_PLAYER_UID"
const ERR_PRIVATE_ROOM_NOT_FOUND: String = "ERR_PRIVATE_ROOM_NOT_FOUND"
const ERR_PRIVATE_ROOM_FULL: String = "ERR_PRIVATE_ROOM_FULL"
const ERR_NOT_ROOM_MEMBER: String = "ERR_NOT_ROOM_MEMBER"
const ERR_PRESET_ALREADY_LOCKED: String = "ERR_PRESET_ALREADY_LOCKED"
const ERR_ROOM_NOT_FOUND: String = "ERR_ROOM_NOT_FOUND"


class RankedTicket:
	extends RefCounted

	var peer_id: int = -1
	var player_uid: String = ""
	var mmr: int = PlayerProfileStoreScript.DEFAULT_MMR
	var wait_seconds: float = 0.0
	var locked_preset: TeamPresetScript = null
	var total_cost: int = 0


class PrivateRoomRecord:
	extends RefCounted

	var code: String = ""
	var room_id: String = ""
	var config: MatchRoomScript.RoomConfig = null
	var host_uid: String = ""
	var guest_uid: String = ""
	var host_preset: TeamPresetScript = null
	var guest_preset: TeamPresetScript = null
	var host_locked: bool = false
	var guest_locked: bool = false
	var match_room: MatchRoomScript = null
	var started: bool = false


var profile_store: PlayerProfileStoreScript = null
var _ranked_queue: Array[RankedTicket] = []
var _rooms: Dictionary = {} # room_id -> MatchRoom
var _ranked_match_meta: Dictionary = {} # room_id -> {"left_uid": String, "right_uid": String, "settled": bool}
var _private_rooms: Dictionary = {} # code (String) -> PrivateRoomRecord
var _next_room_seq: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(p_profile_store: PlayerProfileStoreScript = null, p_seed: int = 733109) -> void:
	profile_store = p_profile_store if p_profile_store != null else PlayerProfileStoreScript.new()
	_rng.seed = p_seed


func get_ranked_queue_size() -> int:
	return _ranked_queue.size()


func is_player_queued(player_uid: String) -> bool:
	var uid: String = player_uid.strip_edges()
	for t: RankedTicket in _ranked_queue:
		if t != null and t.player_uid == uid:
			return true
	return false


func get_room(room_id: String) -> MatchRoomScript:
	return _rooms.get(room_id, null) as MatchRoomScript


func get_private_room(code: String) -> PrivateRoomRecord:
	return _private_rooms.get(code.strip_edges().to_upper(), null) as PrivateRoomRecord


# ------------------------------------------------------------------------------
# 1. Ranked Queue by MMR + Pre-Queue Preset Lock
# ------------------------------------------------------------------------------
func enqueue_ranked(
	peer_id: int,
	player_uid: String,
	preset: TeamPresetScript
) -> Dictionary:
	var uid: String = player_uid.strip_edges()
	if uid.is_empty():
		return {"ok": false, "matched": false, "error_code": ERR_EMPTY_UID, "error_codes": [ERR_EMPTY_UID]}
	if is_player_queued(uid):
		return {"ok": false, "matched": false, "error_code": ERR_ALREADY_IN_QUEUE, "error_codes": [ERR_ALREADY_IN_QUEUE]}
	if preset == null:
		return {
			"ok": false,
			"matched": false,
			"error_code": PresetValidatorScript.ERR_NULL_PRESET,
			"error_codes": [PresetValidatorScript.ERR_NULL_PRESET],
		}

	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(preset, false)
	if not val.is_valid:
		return {
			"ok": false,
			"matched": false,
			"error_code": val.error_codes[0] if not val.error_codes.is_empty() else "ERR_INVALID_PRESET",
			"error_codes": val.error_codes,
			"errors": val.errors,
		}

	profile_store.get_or_create_profile(uid)
	var ticket: RankedTicket = RankedTicket.new()
	ticket.peer_id = peer_id
	ticket.player_uid = uid
	ticket.mmr = profile_store.get_mmr(uid)
	ticket.wait_seconds = 0.0
	ticket.locked_preset = preset.duplicate_preset() as TeamPresetScript
	ticket.total_cost = val.total_cost
	_ranked_queue.append(ticket)

	var matches: Array[Dictionary] = poll_ranked_queue(0.0)
	for m: Dictionary in matches:
		var l_uid: String = str(m.get("left_uid", ""))
		var r_uid: String = str(m.get("right_uid", ""))
		if l_uid == uid or r_uid == uid:
			return {
				"ok": true,
				"matched": true,
				"match": m,
				"queue_size": _ranked_queue.size(),
			}

	return {
		"ok": true,
		"matched": false,
		"mmr": ticket.mmr,
		"total_cost": ticket.total_cost,
		"queue_size": _ranked_queue.size(),
	}


func dequeue_ranked(player_uid: String) -> bool:
	var uid: String = player_uid.strip_edges()
	for i: int in range(_ranked_queue.size()):
		if _ranked_queue[i].player_uid == uid:
			_ranked_queue.remove_at(i)
			return true
	return false


func poll_ranked_queue(delta_seconds: float) -> Array[Dictionary]:
	if delta_seconds > 0.0:
		for t: RankedTicket in _ranked_queue:
			if t != null:
				t.wait_seconds += delta_seconds

	var created_matches: Array[Dictionary] = []
	while _ranked_queue.size() >= 2:
		var best_i: int = -1
		var best_j: int = -1
		var best_diff: int = 9999999

		for i: int in range(_ranked_queue.size()):
			var ti: RankedTicket = _ranked_queue[i]
			for j: int in range(i + 1, _ranked_queue.size()):
				var tj: RankedTicket = _ranked_queue[j]
				var diff: int = absi(ti.mmr - tj.mmr)
				var win_i: int = _compute_mmr_window(ti.wait_seconds)
				var win_j: int = _compute_mmr_window(tj.wait_seconds)
				var allowed_window: int = maxi(win_i, win_j)
				if diff <= allowed_window and diff < best_diff:
					best_diff = diff
					best_i = i
					best_j = j

		if best_i < 0 or best_j < 0:
			break

		var left_t: RankedTicket = _ranked_queue[best_i]
		var right_t: RankedTicket = _ranked_queue[best_j]
		_ranked_queue.remove_at(best_j)
		_ranked_queue.remove_at(best_i)

		var room_id: String = "ranked_%d" % _next_room_seq
		_next_room_seq += 1

		var cfg: MatchRoomScript.RoomConfig = MatchRoomScript.RoomConfig.new()
		cfg.turns_per_half = 15
		cfg.turn_time_seconds = 25.0
		cfg.bank_time_seconds = 60.0
		cfg.tiebreaker_mode = "ranked"
		cfg.golden_goal_turns = 3
		cfg.ranked_mode = true
		cfg.clocks_enabled = true
		cfg.afk_enabled = true

		var l_preset: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(left_t.locked_preset, SimConstantsScript.TeamSide.LEFT)
		var r_preset: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(right_t.locked_preset, SimConstantsScript.TeamSide.RIGHT)

		var room: MatchRoomScript = MatchRoomScript.new(room_id, cfg)
		room.lock_preset_pre_matchmaking(SimConstantsScript.TeamSide.LEFT, l_preset)
		room.lock_preset_pre_matchmaking(SimConstantsScript.TeamSide.RIGHT, r_preset)
		_rooms[room_id] = room
		_ranked_match_meta[room_id] = {
			"left_uid": left_t.player_uid,
			"right_uid": right_t.player_uid,
			"settled": false,
		}

		created_matches.append({
			"room_id": room_id,
			"room": room,
			"left_uid": left_t.player_uid,
			"right_uid": right_t.player_uid,
			"left_mmr": left_t.mmr,
			"right_mmr": right_t.mmr,
			"mmr_diff": best_diff,
			"left_notice": get_match_found_payload(room_id, left_t.player_uid, right_t.player_uid, right_t.mmr, SimConstantsScript.TeamSide.LEFT),
			"right_notice": get_match_found_payload(room_id, right_t.player_uid, left_t.player_uid, left_t.mmr, SimConstantsScript.TeamSide.RIGHT),
		})

	return created_matches


static func get_match_found_payload(
	room_id: String,
	_self_uid: String,
	opponent_uid: String,
	opponent_mmr: int,
	team_side: int
) -> Dictionary:
	# Strictly zero opponent preset / roster / club / skill leak prior to kickoff
	return {
		"room_id": room_id,
		"team_side": team_side,
		"opponent_uid": opponent_uid,
		"opponent_mmr": opponent_mmr,
		"preset_locked": true,
		"presets_revealed": false,
	}


func complete_ranked_match(room_id: String) -> Dictionary:
	var room: MatchRoomScript = get_room(room_id)
	if room == null or room.match_state == null:
		return {"ok": false, "error_code": ERR_ROOM_NOT_FOUND}
	if not _ranked_match_meta.has(room_id):
		return {"ok": false, "error_code": ERR_ROOM_NOT_FOUND}
	var meta: Dictionary = _ranked_match_meta[room_id] as Dictionary
	if bool(meta.get("settled", false)):
		return {"ok": true, "already_settled": true}
	meta["settled"] = true
	var winner_side: int = room.match_state.winner_team
	var mmr_res: Dictionary = profile_store.record_match_result(
		str(meta["left_uid"]),
		str(meta["right_uid"]),
		winner_side
	)
	mmr_res["room_id"] = room_id
	mmr_res["winner_team"] = winner_side
	return mmr_res


# ------------------------------------------------------------------------------
# 2. Private Rooms by Code with Configurable Rules & Blind Preset Choice
# ------------------------------------------------------------------------------
func create_private_room(
	host_uid: String,
	rules: Dictionary = {}
) -> Dictionary:
	var uid: String = host_uid.strip_edges()
	if uid.is_empty():
		return {"ok": false, "error_code": ERR_EMPTY_UID}

	profile_store.get_or_create_profile(uid)
	var code: String = _generate_unique_room_code()
	var room_id: String = "priv_%s_%d" % [code, _next_room_seq]
	_next_room_seq += 1

	var cfg: MatchRoomScript.RoomConfig = _build_config_from_dict(rules)
	var room: MatchRoomScript = MatchRoomScript.new(room_id, cfg)
	_rooms[room_id] = room

	var rec: PrivateRoomRecord = PrivateRoomRecord.new()
	rec.code = code
	rec.room_id = room_id
	rec.config = cfg
	rec.host_uid = uid
	rec.match_room = room
	_private_rooms[code] = rec

	return {
		"ok": true,
		"code": code,
		"room_id": room_id,
		"team_side": SimConstantsScript.TeamSide.LEFT,
		"config": _config_to_dict(cfg),
	}


func join_private_room(code: String, guest_uid: String) -> Dictionary:
	var rec: PrivateRoomRecord = get_private_room(code)
	if rec == null:
		return {"ok": false, "error_code": ERR_PRIVATE_ROOM_NOT_FOUND}
	var uid: String = guest_uid.strip_edges()
	if uid.is_empty():
		return {"ok": false, "error_code": ERR_EMPTY_UID}
	if rec.host_uid == uid:
		return {
			"ok": true,
			"code": rec.code,
			"room_id": rec.room_id,
			"team_side": SimConstantsScript.TeamSide.LEFT,
			"config": _config_to_dict(rec.config),
		}
	if not rec.guest_uid.is_empty() and rec.guest_uid != uid:
		return {"ok": false, "error_code": ERR_PRIVATE_ROOM_FULL}

	profile_store.get_or_create_profile(uid)
	rec.guest_uid = uid
	return {
		"ok": true,
		"code": rec.code,
		"room_id": rec.room_id,
		"team_side": SimConstantsScript.TeamSide.RIGHT,
		"host_uid": rec.host_uid,
		"config": _config_to_dict(rec.config),
	}


func submit_private_preset(
	code: String,
	player_uid: String,
	preset: TeamPresetScript
) -> Dictionary:
	var rec: PrivateRoomRecord = get_private_room(code)
	if rec == null:
		return {"ok": false, "error_code": ERR_PRIVATE_ROOM_NOT_FOUND}
	var uid: String = player_uid.strip_edges()
	var is_host: bool = (uid == rec.host_uid)
	var is_guest: bool = (uid == rec.guest_uid)
	if not is_host and not is_guest:
		return {"ok": false, "error_code": ERR_NOT_ROOM_MEMBER}

	if (is_host and rec.host_locked) or (is_guest and rec.guest_locked):
		return {"ok": false, "error_code": ERR_PRESET_ALREADY_LOCKED}
	if preset == null:
		return {"ok": false, "error_code": PresetValidatorScript.ERR_NULL_PRESET}

	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(preset, false)
	if not val.is_valid:
		return {
			"ok": false,
			"error_code": val.error_codes[0] if not val.error_codes.is_empty() else "ERR_INVALID_PRESET",
			"error_codes": val.error_codes,
			"errors": val.errors,
		}

	if is_host:
		rec.host_preset = PresetSerializerScript.mirror_preset_to_side(preset, SimConstantsScript.TeamSide.LEFT)
		rec.host_locked = true
		rec.match_room.join_player(SimConstantsScript.TeamSide.LEFT, rec.host_uid, rec.host_preset)
	else:
		rec.guest_preset = PresetSerializerScript.mirror_preset_to_side(preset, SimConstantsScript.TeamSide.RIGHT)
		rec.guest_locked = true
		rec.match_room.join_player(SimConstantsScript.TeamSide.RIGHT, rec.guest_uid, rec.guest_preset)

	if rec.host_locked and rec.guest_locked:
		rec.started = rec.match_room.is_match_started()

	return {
		"ok": true,
		"code": rec.code,
		"room_id": rec.room_id,
		"started": rec.started,
		"host_locked": rec.host_locked,
		"guest_locked": rec.guest_locked,
	}


func get_private_room_status(code: String, viewer_uid: String) -> Dictionary:
	var rec: PrivateRoomRecord = get_private_room(code)
	if rec == null:
		return {"ok": false, "error_code": ERR_PRIVATE_ROOM_NOT_FOUND}
	var uid: String = viewer_uid.strip_edges()
	var is_host: bool = (uid == rec.host_uid)
	var is_guest: bool = (uid == rec.guest_uid)
	if not is_host and not is_guest:
		return {"ok": false, "error_code": ERR_NOT_ROOM_MEMBER}

	# Anti counter-pick: opponent preset NEVER returned before kickoff (rec.started)
	return {
		"ok": true,
		"code": rec.code,
		"room_id": rec.room_id,
		"host_uid": rec.host_uid,
		"guest_uid": rec.guest_uid,
		"host_locked": rec.host_locked,
		"guest_locked": rec.guest_locked,
		"started": rec.started,
		"presets_revealed": rec.started,
		"config": _config_to_dict(rec.config),
	}


func _compute_mmr_window(wait_seconds: float) -> int:
	var steps: int = int(floor(maxf(0.0, wait_seconds) / MMR_WINDOW_STEP_SEC))
	return mini(MMR_WINDOW_MAX, MMR_WINDOW_BASE + steps * MMR_WINDOW_STEP)


func _generate_unique_room_code() -> String:
	for _attempt: int in range(64):
		var chars: PackedStringArray = []
		for _i: int in range(PRIVATE_CODE_LEN):
			var idx: int = _rng.randi_range(0, PRIVATE_CODE_ALPHABET.length() - 1)
			chars.append(PRIVATE_CODE_ALPHABET.substr(idx, 1))
		var code: String = "".join(chars)
		if not _private_rooms.has(code):
			return code
	return "PRIV%02d" % (_next_room_seq % 100)


static func _build_config_from_dict(rules: Dictionary) -> MatchRoomScript.RoomConfig:
	var cfg: MatchRoomScript.RoomConfig = MatchRoomScript.RoomConfig.new()
	if rules.has("turns_per_half"):
		cfg.turns_per_half = clampi(int(rules["turns_per_half"]), 1, 50)
	if rules.has("turn_time_seconds"):
		cfg.turn_time_seconds = clampf(float(rules["turn_time_seconds"]), 5.0, 300.0)
	if rules.has("bank_time_seconds"):
		cfg.bank_time_seconds = clampf(float(rules["bank_time_seconds"]), 0.0, 300.0)
	if rules.has("tiebreaker_mode"):
		var tb: String = str(rules["tiebreaker_mode"])
		if tb in ["ranked", "draw", "golden_goal", "tactical_penalties", "auto_penalties"]:
			cfg.tiebreaker_mode = tb
	if rules.has("golden_goal_turns"):
		cfg.golden_goal_turns = clampi(int(rules["golden_goal_turns"]), 1, 10)
	if rules.has("ranked_mode"):
		cfg.ranked_mode = bool(rules["ranked_mode"])
	else:
		cfg.ranked_mode = false
	if rules.has("clocks_enabled"):
		cfg.clocks_enabled = bool(rules["clocks_enabled"])
	if rules.has("afk_enabled"):
		cfg.afk_enabled = bool(rules["afk_enabled"])
	return cfg


static func _config_to_dict(cfg: MatchRoomScript.RoomConfig) -> Dictionary:
	if cfg == null:
		return {}
	return {
		"turns_per_half": cfg.turns_per_half,
		"turn_time_seconds": cfg.turn_time_seconds,
		"bank_time_seconds": cfg.bank_time_seconds,
		"tiebreaker_mode": cfg.tiebreaker_mode,
		"golden_goal_turns": cfg.golden_goal_turns,
		"ranked_mode": cfg.ranked_mode,
		"clocks_enabled": cfg.clocks_enabled,
		"afk_enabled": cfg.afk_enabled,
	}
