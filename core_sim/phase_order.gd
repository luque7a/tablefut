class_name PhaseOrder
extends RefCounted

## Single phase order (Phase 1 / LMB or Phase 2 / RMB) for one athlete.

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")

var phase_index: int = 1
var waypoints: Array[Vector2] = []
var action_type: int = SimConstantsScript.ActionType.NONE
var action_target: Vector2 = Vector2.ZERO
var target_player_id: int = -1
var skill_id: String = ""
var skill_params: Dictionary = {}


func has_movement() -> bool:
	return not waypoints.is_empty()


func has_ball_action() -> bool:
	return (
		action_type == SimConstantsScript.ActionType.PASS_LOW
		or action_type == SimConstantsScript.ActionType.PASS_HIGH
		or action_type == SimConstantsScript.ActionType.SHOOT
	)


func is_slide_tackle() -> bool:
	return action_type == SimConstantsScript.ActionType.SLIDE_TACKLE


func compute_movement_distance(start_pos: Vector2) -> float:
	var total: float = 0.0
	var cursor: Vector2 = start_pos
	for wp: Vector2 in waypoints:
		total += cursor.distance_to(wp)
		cursor = wp
	return total


func get_end_position(start_pos: Vector2) -> Vector2:
	if waypoints.is_empty():
		return start_pos
	return waypoints[waypoints.size() - 1]


func clone() -> RefCounted:
	var copy: Variant = (get_script() as GDScript).new()
	copy.phase_index = phase_index
	copy.waypoints.assign(waypoints)
	copy.action_type = action_type
	copy.action_target = action_target
	copy.target_player_id = target_player_id
	copy.skill_id = skill_id
	copy.skill_params = skill_params.duplicate(true)
	return copy
