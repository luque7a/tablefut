class_name TurnOrders
extends RefCounted

## Complete turn orders submitted by one team for Phase 1 (LMB) and Phase 2 (RMB).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")

var team_id: int = SimConstantsScript.TeamSide.LEFT
var turn_number: int = 1
var phase1_orders: Dictionary = {} # player_id (int) -> PhaseOrder
var phase2_orders: Dictionary = {} # player_id (int) -> PhaseOrder


func set_phase1(player_id: int, order: PhaseOrderScript) -> void:
	if order == null:
		phase1_orders.erase(player_id)
		return
	order.phase_index = 1
	phase1_orders[player_id] = order


func set_phase2(player_id: int, order: PhaseOrderScript) -> void:
	if order == null:
		phase2_orders.erase(player_id)
		return
	order.phase_index = 2
	phase2_orders[player_id] = order


func get_phase1(player_id: int) -> PhaseOrderScript:
	if not phase1_orders.has(player_id):
		return null
	return phase1_orders[player_id] as PhaseOrderScript


func get_phase2(player_id: int) -> PhaseOrderScript:
	if not phase2_orders.has(player_id):
		return null
	return phase2_orders[player_id] as PhaseOrderScript


func get_total_planned_mov(player_id: int, start_pos: Vector2) -> float:
	var p1: PhaseOrderScript = get_phase1(player_id)
	var p2: PhaseOrderScript = get_phase2(player_id)
	var dist_1: float = 0.0
	var end_1: Vector2 = start_pos
	if p1 != null:
		dist_1 = p1.compute_movement_distance(start_pos)
		end_1 = p1.get_end_position(start_pos)
	var dist_2: float = 0.0
	if p2 != null:
		dist_2 = p2.compute_movement_distance(end_1)
	return dist_1 + dist_2


func has_orders_for(player_id: int) -> bool:
	return phase1_orders.has(player_id) or phase2_orders.has(player_id)


func get_ordered_player_ids() -> Array[int]:
	var ids: Array[int] = []
	var seen: Dictionary = {}
	for key: Variant in phase1_orders.keys():
		var pid: int = int(key)
		seen[pid] = true
		ids.append(pid)
	for key: Variant in phase2_orders.keys():
		var pid: int = int(key)
		if not seen.has(pid):
			seen[pid] = true
			ids.append(pid)
	ids.sort()
	return ids


func clear_player(player_id: int) -> void:
	phase1_orders.erase(player_id)
	phase2_orders.erase(player_id)
