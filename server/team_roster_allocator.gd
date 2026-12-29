class_name TeamRosterAllocator
extends RefCounted

## Pure deterministic athlete allocator for TEAM_COOP PvP mode.
## Each team always has 6 athletes:
##   - indices 0..4: 5 outfield players (ordered attack -> defense)
##   - index 5: Goalkeeper (ALWAYS allocated last)
## Distributes outfield round-robin (i % player_count), then assigns GK to the
## peer with the fewest athletes (ties broken by the LAST peer in the list).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")

const ATHLETES_PER_TEAM: int = 6
const OUTFIELD_INDICES: Array[int] = [0, 1, 2, 3, 4]
const GK_INDEX: int = 5
const RECONNECT_RESTORE_WINDOW_SEC: float = 60.0

const ERR_INVALID_TEAM: String = "ERR_INVALID_TEAM"
const ERR_INVALID_ATHLETE_INDEX: String = "ERR_INVALID_ATHLETE_INDEX"
const ERR_PEER_NOT_FOUND: String = "ERR_PEER_NOT_FOUND"
const ERR_TEAM_EMPTY: String = "ERR_TEAM_EMPTY"


class TeamAllocationState:
	extends RefCounted

	var ordered_peers: Array[int] = []
	var online_peers: Array[int] = []
	var athlete_owner: Dictionary = {} # athlete_idx (int) -> peer_id (int)
	var shared_gk_on_five: bool = false
	var disconnected_backups: Dictionary = {} # peer_id (int) -> {"athletes": Array[int], "disconnected_at": float}


var _teams: Dictionary = {} # team_id (int) -> TeamAllocationState


func _init() -> void:
	_teams[SimConstantsScript.TeamSide.LEFT] = TeamAllocationState.new()
	_teams[SimConstantsScript.TeamSide.RIGHT] = TeamAllocationState.new()


# ------------------------------------------------------------------------------
# Pure Static Allocation Algorithm (N = 1..6)
# ------------------------------------------------------------------------------
static func allocate(peer_ids: Array[int]) -> Dictionary:
	var ordered: Array[int] = []
	for pid: int in peer_ids:
		if not ordered.has(pid):
			ordered.append(pid)
		if ordered.size() >= ATHLETES_PER_TEAM:
			break

	var n: int = ordered.size()
	if n == 0:
		return {}

	var ownership: Dictionary = {}
	var counts: Dictionary = {}
	for pid: int in ordered:
		counts[pid] = 0

	# 1. Distribute the 5 outfield athletes (indices 0..4) in round-robin
	for i: int in OUTFIELD_INDICES:
		var owner_pid: int = ordered[i % n]
		ownership[i] = owner_pid
		counts[owner_pid] = int(counts[owner_pid]) + 1

	# 2. Allocate GK (index 5) LAST to peer with fewest athletes; ties -> LAST peer
	var best_pid: int = ordered[0]
	var min_count: int = int(counts[best_pid])
	for idx: int in range(1, n):
		var cand_pid: int = ordered[idx]
		var cand_cnt: int = int(counts[cand_pid])
		if cand_cnt <= min_count:
			min_count = cand_cnt
			best_pid = cand_pid

	ownership[GK_INDEX] = best_pid
	return ownership


# ------------------------------------------------------------------------------
# CoreSim Mapping Helpers (Attack -> Defense for 0..4, GK -> 5)
# ------------------------------------------------------------------------------
static func build_athlete_index_map(state: MatchStateScript, team_id: int) -> Dictionary:
	var idx_to_pid: Dictionary = {}
	var pid_to_idx: Dictionary = {}
	if state == null:
		return {"idx_to_pid": idx_to_pid, "pid_to_idx": pid_to_idx}

	var team_players: Array[PlayerStateScript] = state.get_team_players(team_id)
	var outfield: Array[PlayerStateScript] = []
	var gk: PlayerStateScript = null

	for p: PlayerStateScript in team_players:
		if p == null:
			continue
		if p.is_goalkeeper():
			gk = p
		else:
			outfield.append(p)

	var is_left: bool = (team_id == SimConstantsScript.TeamSide.LEFT)
	outfield.sort_custom(func(a: PlayerStateScript, b: PlayerStateScript) -> bool:
		if absf(a.position.x - b.position.x) > SimConstantsScript.EPSILON:
			return a.position.x > b.position.x if is_left else a.position.x < b.position.x
		if absf(a.position.y - b.position.y) > SimConstantsScript.EPSILON:
			return a.position.y < b.position.y
		return a.slot_index < b.slot_index
	)

	for i: int in range(mini(outfield.size(), OUTFIELD_INDICES.size())):
		var op: PlayerStateScript = outfield[i]
		idx_to_pid[i] = op.player_id
		pid_to_idx[op.player_id] = i

	if gk != null:
		idx_to_pid[GK_INDEX] = gk.player_id
		pid_to_idx[gk.player_id] = GK_INDEX

	return {"idx_to_pid": idx_to_pid, "pid_to_idx": pid_to_idx}


static func build_athlete_index_map_from_preset(preset: TeamPresetScript) -> Dictionary:
	var idx_to_slot: Dictionary = {}
	var slot_to_idx: Dictionary = {}
	if preset == null:
		return {"idx_to_slot": idx_to_slot, "slot_to_idx": slot_to_idx}

	var outfield: Array[Dictionary] = []
	var gk_slot: int = -1
	var is_left: bool = (preset.team_side == SimConstantsScript.TeamSide.LEFT)

	for slot: int in range(preset.players.size()):
		var pp: PlayerPresetScript = preset.players[slot]
		if pp == null:
			continue
		if pp.role == SimConstantsScript.PlayerRole.GOALKEEPER:
			gk_slot = slot
		else:
			outfield.append({"slot": slot, "pos": pp.kickoff_position})

	outfield.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector2i = a["pos"] as Vector2i
		var pb: Vector2i = b["pos"] as Vector2i
		if pa.x != pb.x:
			return pa.x > pb.x if is_left else pa.x < pb.x
		if pa.y != pb.y:
			return pa.y < pb.y
		return int(a["slot"]) < int(b["slot"])
	)

	for i: int in range(mini(outfield.size(), OUTFIELD_INDICES.size())):
		var s: int = int(outfield[i]["slot"])
		idx_to_slot[i] = s
		slot_to_idx[s] = i

	if gk_slot >= 0:
		idx_to_slot[GK_INDEX] = gk_slot
		slot_to_idx[gk_slot] = GK_INDEX

	return {"idx_to_slot": idx_to_slot, "slot_to_idx": slot_to_idx}


# ------------------------------------------------------------------------------
# Stateful Multi-Team Management
# ------------------------------------------------------------------------------
func _get_team(team_id: int) -> TeamAllocationState:
	return _teams.get(team_id, null) as TeamAllocationState


func set_team_peers(team_id: int, peer_ids: Array[int], shared_gk: bool = false) -> Dictionary:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts == null:
		return {"ok": false, "error_code": ERR_INVALID_TEAM}

	var dedup: Array[int] = []
	for pid: int in peer_ids:
		if not dedup.has(pid):
			dedup.append(pid)
		if dedup.size() >= ATHLETES_PER_TEAM:
			break

	ts.ordered_peers = dedup.duplicate()
	ts.online_peers = dedup.duplicate()
	ts.shared_gk_on_five = shared_gk
	ts.disconnected_backups.clear()
	ts.athlete_owner = allocate(ts.online_peers)
	return {"ok": true, "ownership": ts.athlete_owner.duplicate(true)}


func set_shared_gk_on_five(team_id: int, enabled: bool) -> void:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts != null:
		ts.shared_gk_on_five = enabled


func get_shared_gk_on_five(team_id: int) -> bool:
	var ts: TeamAllocationState = _get_team(team_id)
	return ts.shared_gk_on_five if ts != null else false


func is_shared_gk_active(team_id: int) -> bool:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts == null:
		return false
	return ts.shared_gk_on_five and ts.online_peers.size() == 5


func get_team_ownership(team_id: int) -> Dictionary:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts == null:
		return {}
	return ts.athlete_owner.duplicate(true)


func get_online_peers(team_id: int) -> Array[int]:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts == null:
		return []
	var out: Array[int] = []
	out.assign(ts.online_peers)
	return out


func get_ordered_peers(team_id: int) -> Array[int]:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts == null:
		return []
	var out: Array[int] = []
	out.assign(ts.ordered_peers)
	return out


func get_peer_team(peer_id: int) -> int:
	for tid: int in [SimConstantsScript.TeamSide.LEFT, SimConstantsScript.TeamSide.RIGHT]:
		var ts: TeamAllocationState = _get_team(tid)
		if ts != null and ts.ordered_peers.has(peer_id):
			return tid
	return -1


func get_peer_athletes(team_id: int, peer_id: int) -> Array[int]:
	var ts: TeamAllocationState = _get_team(team_id)
	var out: Array[int] = []
	if ts == null:
		return out
	for i: int in range(ATHLETES_PER_TEAM):
		if int(ts.athlete_owner.get(i, -1)) == peer_id:
			out.append(i)
	return out


func can_peer_control(team_id: int, peer_id: int, athlete_idx: int) -> bool:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts == null:
		return false
	if athlete_idx < 0 or athlete_idx >= ATHLETES_PER_TEAM:
		return false
	if not ts.online_peers.has(peer_id):
		return false
	if int(ts.athlete_owner.get(athlete_idx, -1)) == peer_id:
		return true
	if athlete_idx == GK_INDEX and is_shared_gk_active(team_id):
		return true
	return false


func swap_athlete_owner(team_id: int, athlete_a: int, athlete_b: int) -> Dictionary:
	var ts: TeamAllocationState = _get_team(team_id)
	if ts == null:
		return {"ok": false, "error_code": ERR_INVALID_TEAM}
	if athlete_a < 0 or athlete_a >= ATHLETES_PER_TEAM or athlete_b < 0 or athlete_b >= ATHLETES_PER_TEAM:
		return {"ok": false, "error_code": ERR_INVALID_ATHLETE_INDEX}
	if athlete_a == athlete_b:
		return {"ok": true, "ownership": ts.athlete_owner.duplicate(true)}

	var owner_a: int = int(ts.athlete_owner.get(athlete_a, -1))
	var owner_b: int = int(ts.athlete_owner.get(athlete_b, -1))
	ts.athlete_owner[athlete_a] = owner_b
	ts.athlete_owner[athlete_b] = owner_a
	return {
		"ok": true,
		"team_id": team_id,
		"ownership": ts.athlete_owner.duplicate(true),
	}


func rebind_peer_id(old_peer_id: int, new_peer_id: int) -> int:
	if old_peer_id == new_peer_id:
		return get_peer_team(old_peer_id)
	var team_id: int = get_peer_team(old_peer_id)
	if team_id < 0:
		return -1
	var ts: TeamAllocationState = _get_team(team_id)
	for i: int in range(ts.ordered_peers.size()):
		if ts.ordered_peers[i] == old_peer_id:
			ts.ordered_peers[i] = new_peer_id
	for i: int in range(ts.online_peers.size()):
		if ts.online_peers[i] == old_peer_id:
			ts.online_peers[i] = new_peer_id
	for a_idx_var: Variant in ts.athlete_owner.keys():
		if int(ts.athlete_owner[a_idx_var]) == old_peer_id:
			ts.athlete_owner[a_idx_var] = new_peer_id
	if ts.disconnected_backups.has(old_peer_id):
		var bk: Dictionary = ts.disconnected_backups[old_peer_id] as Dictionary
		ts.disconnected_backups.erase(old_peer_id)
		ts.disconnected_backups[new_peer_id] = bk
	return team_id


func redistribute_on_disconnect(disconnected_peer_id: int, now_sec: float = -1.0) -> Dictionary:
	var team_id: int = get_peer_team(disconnected_peer_id)
	if team_id < 0:
		return {"ok": false, "error_code": ERR_PEER_NOT_FOUND}
	var ts: TeamAllocationState = _get_team(team_id)
	var t_now: float = now_sec if now_sec >= 0.0 else Time.get_unix_time_from_system()

	var orphaned: Array[int] = []
	for i: int in range(ATHLETES_PER_TEAM):
		if int(ts.athlete_owner.get(i, -1)) == disconnected_peer_id:
			orphaned.append(i)

	ts.disconnected_backups[disconnected_peer_id] = {
		"athletes": orphaned.duplicate(),
		"disconnected_at": t_now,
	}
	ts.online_peers.erase(disconnected_peer_id)

	var reassigned: Dictionary = {}
	if ts.online_peers.is_empty():
		return {
			"ok": true,
			"team_id": team_id,
			"all_team_offline": true,
			"reassigned_athletes": reassigned,
			"ownership": ts.athlete_owner.duplicate(true),
		}

	# Count current athletes held by each online teammate
	var counts: Dictionary = {}
	for pid: int in ts.online_peers:
		counts[pid] = 0
	for i: int in range(ATHLETES_PER_TEAM):
		var cur_owner: int = int(ts.athlete_owner.get(i, -1))
		if counts.has(cur_owner):
			counts[cur_owner] = int(counts[cur_owner]) + 1

	# Reassign outfield orphaned athletes first, GK last, to fewest-owned (tie -> last online)
	for a_idx: int in orphaned:
		var best_pid: int = ts.online_peers[0]
		var min_cnt: int = int(counts[best_pid])
		for idx: int in range(1, ts.online_peers.size()):
			var cand_pid: int = ts.online_peers[idx]
			var cand_cnt: int = int(counts[cand_pid])
			if cand_cnt <= min_cnt:
				min_cnt = cand_cnt
				best_pid = cand_pid
		ts.athlete_owner[a_idx] = best_pid
		counts[best_pid] = int(counts[best_pid]) + 1
		reassigned[a_idx] = best_pid

	return {
		"ok": true,
		"team_id": team_id,
		"all_team_offline": false,
		"reassigned_athletes": reassigned,
		"ownership": ts.athlete_owner.duplicate(true),
	}


func restore_on_reconnect(reconnected_peer_id: int, now_sec: float = -1.0) -> Dictionary:
	var team_id: int = get_peer_team(reconnected_peer_id)
	if team_id < 0:
		return {"ok": false, "error_code": ERR_PEER_NOT_FOUND}
	var ts: TeamAllocationState = _get_team(team_id)
	var t_now: float = now_sec if now_sec >= 0.0 else Time.get_unix_time_from_system()

	if not ts.online_peers.has(reconnected_peer_id):
		var rebuilt_online: Array[int] = []
		for p: int in ts.ordered_peers:
			if p == reconnected_peer_id or ts.online_peers.has(p):
				rebuilt_online.append(p)
		ts.online_peers = rebuilt_online

	if not ts.disconnected_backups.has(reconnected_peer_id):
		return {
			"ok": true,
			"restored": false,
			"expired": false,
			"team_id": team_id,
			"ownership": ts.athlete_owner.duplicate(true),
		}

	var backup: Dictionary = ts.disconnected_backups[reconnected_peer_id] as Dictionary
	ts.disconnected_backups.erase(reconnected_peer_id)
	var disconnected_at: float = float(backup.get("disconnected_at", 0.0))
	var elapsed: float = t_now - disconnected_at

	if elapsed <= RECONNECT_RESTORE_WINDOW_SEC + SimConstantsScript.EPSILON:
		var saved_athletes: Array = backup.get("athletes", []) as Array
		for a_var: Variant in saved_athletes:
			var a_idx: int = int(a_var)
			if a_idx >= 0 and a_idx < ATHLETES_PER_TEAM:
				ts.athlete_owner[a_idx] = reconnected_peer_id
		return {
			"ok": true,
			"restored": true,
			"expired": false,
			"team_id": team_id,
			"ownership": ts.athlete_owner.duplicate(true),
		}

	# Expired (> 60s): reallocate cleanly across currently online peers
	ts.athlete_owner = allocate(ts.online_peers)
	return {
		"ok": true,
		"restored": false,
		"expired": true,
		"team_id": team_id,
		"ownership": ts.athlete_owner.duplicate(true),
	}
