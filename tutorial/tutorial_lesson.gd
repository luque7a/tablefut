class_name TutorialLesson
extends RefCounted

## Base class for interactive playable tutorial lessons running over LocalMatchHost Sandbox
## (GDD v1.7 Section 8.3).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const LocalMatchHostScript: GDScript = preload("res://server/local_match_host.gd")

var lesson_number: int = 0
var lesson_id: String = ""
var title: String = ""
var description: String = ""
var step_index: int = 0
var step_count: int = 1
var completed: bool = false
var last_feedback: String = ""


func reset_progress() -> void:
	step_index = 0
	completed = false
	last_feedback = ""


func setup_current_step(_host: LocalMatchHostScript) -> Dictionary:
	return {"ok": true}


func get_current_step_prompt() -> Dictionary:
	return {
		"lesson_number": lesson_number,
		"lesson_id": lesson_id,
		"title": title,
		"step_index": step_index,
		"step_count": step_count,
		"completed": completed,
		"instruction": description,
	}


func get_scripted_opponent_orders(state: MatchStateScript) -> TurnOrdersScript:
	var ord: TurnOrdersScript = TurnOrdersScript.new()
	ord.team_id = SimConstantsScript.TeamSide.RIGHT
	ord.turn_number = state.turn_number if state != null else 1
	return ord


func evaluate_step_result(
	_state: MatchStateScript,
	_player_orders: TurnOrdersScript,
	_packet: Dictionary
) -> Dictionary:
	return {"passed": true, "lesson_completed": true, "feedback": ""}


func _park_unused_players(
	host: LocalMatchHostScript,
	active_left_ids: Array[int],
	active_right_ids: Array[int],
	player_payloads: Array[Dictionary]
) -> void:
	for i: int in range(6):
		var lid: int = i
		if not active_left_ids.has(lid):
			player_payloads.append({"player_id": lid, "pos": {"x": float(i), "y": 0.0}})
		var rid: int = 6 + i
		if not active_right_ids.has(rid):
			player_payloads.append({"player_id": rid, "pos": {"x": float(22 - i), "y": 12.0}})
	host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS,
			{"players": player_payloads}
		)
	)
	host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	host.pop_messages(SimConstantsScript.TeamSide.RIGHT)


func _save_sandbox_checkpoint(host: LocalMatchHostScript) -> void:
	host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SAVE_CHECKPOINT)
	)
	host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	host.pop_messages(SimConstantsScript.TeamSide.RIGHT)


func _has_event(packet: Dictionary, ev_type: String, actor_id: int = -1) -> bool:
	var events: Array = packet.get("events", []) as Array
	for item: Variant in events:
		if not (item is Dictionary):
			continue
		var ev: Dictionary = item as Dictionary
		if str(ev.get("type", "")) == ev_type and (actor_id < 0 or int(ev.get("actor_id", -1)) == actor_id):
			return true
	return false
