class_name BallState
extends RefCounted

## Runtime simulation state of the ball in 2D pitch coordinates.

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")

var position: Vector2 = SimConstantsScript.KICKOFF_POS
var prev_position: Vector2 = SimConstantsScript.KICKOFF_POS
var velocity: Vector2 = Vector2.ZERO

var owner_id: int = -1
var last_touch_player_id: int = -1
var last_touch_team_id: int = -1

var is_airborne: bool = false
var is_loose: bool = true
var in_flight: bool = false

var origin_position: Vector2 = SimConstantsScript.KICKOFF_POS
var target_position: Vector2 = SimConstantsScript.KICKOFF_POS
var intended_receiver_id: int = -1
var flight_distance_remaining: float = 0.0
var shot_fin_effective: int = 0
var is_shot: bool = false
var is_deflection: bool = false
var is_deviated_pass: bool = false
var is_forward_pass: bool = false
var is_gk_rebound: bool = false
var is_block_deflection: bool = false
var gk_already_tested: bool = false
var is_on_target_shot: bool = true
var original_shot_team_id: int = -1

var is_curved: bool = false
var bezier_p0: Vector2 = Vector2.ZERO
var bezier_p1: Vector2 = Vector2.ZERO
var bezier_p2: Vector2 = Vector2.ZERO
var bezier_t: float = 0.0
var bezier_arc_length: float = 0.0
var bezier_speed: float = 0.0
var shot_chord_dir: Vector2 = Vector2.ZERO
var is_cavadinha: bool = false
var ignore_block_shadow: bool = false


func is_owned() -> bool:
	return owner_id >= 0


func set_owned_by(p_owner_id: int, p_team_id: int, owner_pos: Vector2) -> void:
	owner_id = p_owner_id
	last_touch_player_id = p_owner_id
	last_touch_team_id = p_team_id
	position = owner_pos
	prev_position = owner_pos
	velocity = Vector2.ZERO
	is_airborne = false
	is_loose = false
	in_flight = false
	intended_receiver_id = -1
	flight_distance_remaining = 0.0
	is_shot = false
	is_deflection = false
	is_deviated_pass = false
	is_forward_pass = false
	is_gk_rebound = false
	is_block_deflection = false
	gk_already_tested = false
	is_on_target_shot = true
	original_shot_team_id = -1
	is_curved = false
	bezier_p0 = Vector2.ZERO
	bezier_p1 = Vector2.ZERO
	bezier_p2 = Vector2.ZERO
	bezier_t = 0.0
	bezier_arc_length = 0.0
	bezier_speed = 0.0
	shot_chord_dir = Vector2.ZERO
	is_cavadinha = false
	ignore_block_shadow = false


func set_loose_at(pos: Vector2) -> void:
	owner_id = -1
	position = pos
	prev_position = pos
	velocity = Vector2.ZERO
	is_airborne = false
	is_loose = true
	in_flight = false
	intended_receiver_id = -1
	flight_distance_remaining = 0.0
	is_shot = false
	is_deflection = false
	gk_already_tested = false
	is_on_target_shot = true
	is_curved = false
	bezier_p0 = Vector2.ZERO
	bezier_p1 = Vector2.ZERO
	bezier_p2 = Vector2.ZERO
	bezier_t = 0.0
	bezier_arc_length = 0.0
	bezier_speed = 0.0
	shot_chord_dir = Vector2.ZERO
	is_cavadinha = false
	ignore_block_shadow = false


func clone() -> RefCounted:
	var copy: Variant = (get_script() as GDScript).new()
	copy.position = position
	copy.prev_position = prev_position
	copy.velocity = velocity
	copy.owner_id = owner_id
	copy.last_touch_player_id = last_touch_player_id
	copy.last_touch_team_id = last_touch_team_id
	copy.is_airborne = is_airborne
	copy.is_loose = is_loose
	copy.in_flight = in_flight
	copy.origin_position = origin_position
	copy.target_position = target_position
	copy.intended_receiver_id = intended_receiver_id
	copy.flight_distance_remaining = flight_distance_remaining
	copy.shot_fin_effective = shot_fin_effective
	copy.is_shot = is_shot
	copy.is_deflection = is_deflection
	copy.is_deviated_pass = is_deviated_pass
	copy.is_forward_pass = is_forward_pass
	copy.is_gk_rebound = is_gk_rebound
	copy.is_block_deflection = is_block_deflection
	copy.gk_already_tested = gk_already_tested
	copy.is_on_target_shot = is_on_target_shot
	copy.original_shot_team_id = original_shot_team_id
	copy.is_curved = is_curved
	copy.bezier_p0 = bezier_p0
	copy.bezier_p1 = bezier_p1
	copy.bezier_p2 = bezier_p2
	copy.bezier_t = bezier_t
	copy.bezier_arc_length = bezier_arc_length
	copy.bezier_speed = bezier_speed
	copy.shot_chord_dir = shot_chord_dir
	copy.is_cavadinha = is_cavadinha
	copy.ignore_block_shadow = ignore_block_shadow
	return copy
