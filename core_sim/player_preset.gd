class_name PlayerPreset
extends Resource

## Pre-match player configuration stored inside a TeamPreset (GDD v1.7 Sections 6.1-6.4).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")

@export var player_name: String = ""
@export var role: int = SimConstantsScript.PlayerRole.OUTFIELD

# Shared attributes (0-20)
@export var mov: int = 0
@export var pas: int = 0
@export var pot: int = 0
@export var fis: int = 0

# Outfield-only attributes (0-20)
@export var fin: int = 0
@export var dri: int = 0
@export var def: int = 0

# Goalkeeper-only attributes (0-20)
@export var alc: int = 0
@export var fir: int = 0

@export var skills: Array[String] = []
@export var kickoff_position: Vector2i = Vector2i.ZERO
@export var kickoff_attack_position: Vector2i = Vector2i(-1, -1)
@export var kickoff_defense_position: Vector2i = Vector2i(-1, -1)
@export var corner_attack_position: Vector2i = Vector2i.ZERO
@export var corner_defense_position: Vector2i = Vector2i.ZERO
@export var appearance: Dictionary = {}


func is_goalkeeper() -> bool:
	return role == SimConstantsScript.PlayerRole.GOALKEEPER


func get_active_attributes() -> Dictionary:
	if is_goalkeeper():
		return {
			"mov": mov,
			"alc": alc,
			"fir": fir,
			"pas": pas,
			"pot": pot,
			"fis": fis,
		}
	return {
		"mov": mov,
		"pas": pas,
		"pot": pot,
		"fin": fin,
		"dri": dri,
		"def": def,
		"fis": fis,
	}


func get_effective_def() -> int:
	if is_goalkeeper():
		return AttributeFormulasScript.gk_derived_def(alc, fis)
	return def


func get_effective_dri() -> int:
	if is_goalkeeper():
		return AttributeFormulasScript.gk_derived_dri(pas, mov)
	return dri


func duplicate_preset() -> Resource:
	var copy: Resource = get_script().new()
	copy.set("player_name", player_name)
	copy.set("role", role)
	copy.set("mov", mov)
	copy.set("pas", pas)
	copy.set("pot", pot)
	copy.set("fis", fis)
	copy.set("fin", fin)
	copy.set("dri", dri)
	copy.set("def", def)
	copy.set("alc", alc)
	copy.set("fir", fir)
	var skills_copy: Array[String] = []
	skills_copy.assign(skills)
	copy.set("skills", skills_copy)
	copy.set("kickoff_position", kickoff_position)
	copy.set("kickoff_attack_position", kickoff_attack_position)
	copy.set("kickoff_defense_position", kickoff_defense_position)
	copy.set("corner_attack_position", corner_attack_position)
	copy.set("corner_defense_position", corner_defense_position)
	copy.set("appearance", appearance.duplicate(true))
	return copy
