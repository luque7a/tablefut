class_name PlayerState
extends RefCounted

## Runtime simulation state for one athlete on the pitch (pure 2D, no 3D nodes).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")

var player_id: int = -1
var team_id: int = SimConstantsScript.TeamSide.LEFT
var slot_index: int = 0
var player_name: String = ""
var role: int = SimConstantsScript.PlayerRole.OUTFIELD

# Attributes (0-20)
var mov: int = 0
var pas: int = 0
var pot: int = 0
var fin: int = 0
var dri: int = 0
var def: int = 0
var fis: int = 0
var alc: int = 0
var fir: int = 0

# Skills & Cooldowns (N + cd semantics)
var equipped_skills: Array[String] = []
var skill_available_turn: Dictionary = {}
var slide_tackle_available_turn: int = 0

# 2D Continuous Spatial State
var position: Vector2 = Vector2.ZERO
var prev_position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2.RIGHT

# Runtime Turn Flags
var has_ball: bool = false
var is_offside_flagged: bool = false
var duels_won_this_turn: int = 0
var control_pause_remaining: float = 0.0
var is_gk_zone_active: bool = false


static func from_preset(
	preset: PlayerPresetScript,
	p_id: int,
	p_team_id: int,
	p_slot: int,
	start_pos: Vector2
) -> RefCounted:
	var script: GDScript = load("res://core_sim/player_state.gd") as GDScript
	var state: Variant = script.new()
	state.player_id = p_id
	state.team_id = p_team_id
	state.slot_index = p_slot
	state.player_name = preset.player_name
	state.role = preset.role
	state.mov = preset.mov
	state.pas = preset.pas
	state.pot = preset.pot
	state.fin = preset.fin
	state.dri = preset.dri
	state.def = preset.def
	state.fis = preset.fis
	state.alc = preset.alc
	state.fir = preset.fir
	state.equipped_skills.assign(preset.skills)
	for skill_id: String in state.equipped_skills:
		state.skill_available_turn[skill_id] = 0
	state.slide_tackle_available_turn = 0
	state.position = start_pos
	state.prev_position = start_pos
	state.velocity = Vector2.ZERO
	state.facing = Vector2.RIGHT if p_team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT
	state.is_gk_zone_active = (state.role == SimConstantsScript.PlayerRole.GOALKEEPER)
	return state


func is_goalkeeper() -> bool:
	return role == SimConstantsScript.PlayerRole.GOALKEEPER


func get_mov_budget() -> float:
	return AttributeFormulasScript.mov_budget(mov)


func get_slide_tackle_distance() -> float:
	return AttributeFormulasScript.slide_tackle_distance(mov)


func get_max_pass_distance(is_high_pass: bool) -> float:
	return AttributeFormulasScript.max_pass_distance(pot, is_high_pass)


func get_effective_def() -> int:
	if is_goalkeeper():
		return AttributeFormulasScript.gk_derived_def(alc, fis)
	return def


func get_effective_dri() -> int:
	var base_dri: int = AttributeFormulasScript.gk_derived_dri(pas, mov) if is_goalkeeper() else dri
	return AttributeFormulasScript.effective_dri_after_duels(base_dri, fis, duels_won_this_turn)


func get_interception_radius() -> float:
	return AttributeFormulasScript.interception_radius(get_effective_def())


func is_skill_available(skill_id: String, current_turn: int) -> bool:
	if not equipped_skills.has(skill_id):
		return false
	var ready_turn: int = int(skill_available_turn.get(skill_id, 0))
	return current_turn >= ready_turn


func mark_skill_used(skill_id: String, current_turn: int, cooldown_override: int = -1) -> void:
	var cd: int = cooldown_override if cooldown_override >= 0 else SimConstantsScript.get_skill_cooldown(skill_id)
	if cd < 0:
		cd = 0
	skill_available_turn[skill_id] = current_turn + cd


func is_slide_tackle_available(current_turn: int) -> bool:
	return current_turn >= slide_tackle_available_turn


func mark_slide_tackle_used(current_turn: int) -> void:
	slide_tackle_available_turn = current_turn + SimConstantsScript.SLIDE_TACKLE_COOLDOWN


func reset_cooldowns() -> void:
	slide_tackle_available_turn = 0
	for skill_id: String in equipped_skills:
		skill_available_turn[skill_id] = 0
