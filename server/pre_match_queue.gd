class_name PreMatchQueue
extends RefCounted

## Basic PvP matchmaking queue enforcing pre-matchmaking preset validation & lock
## with anti counter-pick secrecy until kickoff (GDD v1.7 Sections 1, 7.1).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")

const ERR_ALREADY_IN_QUEUE: String = "ERR_ALREADY_IN_QUEUE"


class QueueEntry:
	extends RefCounted

	var peer_id: int = -1
	var player_uid: String = ""
	var preset: TeamPresetScript = null
	var total_cost: int = 0


var _queue: Array[QueueEntry] = []


func get_queue_size() -> int:
	return _queue.size()


func is_queued(peer_id: int) -> bool:
	for entry: QueueEntry in _queue:
		if entry != null and entry.peer_id == peer_id:
			return true
	return false


func enqueue(
	peer_id: int,
	player_uid: String,
	preset: TeamPresetScript
) -> Dictionary:
	if is_queued(peer_id):
		return {
			"ok": false,
			"matched": false,
			"error_code": ERR_ALREADY_IN_QUEUE,
			"error_codes": [ERR_ALREADY_IN_QUEUE],
			"errors": ["Peer %d is already in the matchmaking queue." % peer_id],
		}

	if preset == null:
		return {
			"ok": false,
			"matched": false,
			"error_code": PresetValidatorScript.ERR_NULL_PRESET,
			"error_codes": [PresetValidatorScript.ERR_NULL_PRESET],
			"errors": ["TeamPreset cannot be null."],
		}

	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(preset, false)
	if not val.is_valid:
		return {
			"ok": false,
			"matched": false,
			"error_code": val.error_codes[0] if not val.error_codes.is_empty() else "ERR_INVALID_PRESET",
			"error_codes": val.error_codes,
			"errors": val.errors,
			"total_cost": val.total_cost,
		}

	var entry: QueueEntry = QueueEntry.new()
	entry.peer_id = peer_id
	entry.player_uid = player_uid
	entry.preset = preset.duplicate_preset() as TeamPresetScript
	entry.total_cost = val.total_cost
	_queue.append(entry)

	if _queue.size() >= 2:
		var left_entry: QueueEntry = _queue.pop_front() as QueueEntry
		var right_entry: QueueEntry = _queue.pop_front() as QueueEntry
		left_entry.preset = PresetSerializerScript.mirror_preset_to_side(
			left_entry.preset,
			SimConstantsScript.TeamSide.LEFT
		)
		right_entry.preset = PresetSerializerScript.mirror_preset_to_side(
			right_entry.preset,
			SimConstantsScript.TeamSide.RIGHT
		)
		return {
			"ok": true,
			"matched": true,
			"left": left_entry,
			"right": right_entry,
			"total_cost": val.total_cost,
		}

	return {
		"ok": true,
		"matched": false,
		"queue_size": _queue.size(),
		"total_cost": val.total_cost,
	}


func dequeue(peer_id: int) -> bool:
	for idx: int in range(_queue.size()):
		var entry: QueueEntry = _queue[idx]
		if entry != null and entry.peer_id == peer_id:
			_queue.remove_at(idx)
			return true
	return false
