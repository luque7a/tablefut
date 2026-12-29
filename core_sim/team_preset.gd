class_name TeamPreset
extends Resource

## Club identity, 6-player roster, and set-piece formations (GDD v1.7 Sections 6.1-6.2).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")

@export var preset_name: String = ""
@export var club_name: String = ""
@export var primary_color: Color = Color(0.15, 0.45, 0.90, 1.0)
@export var secondary_color: Color = Color(0.95, 0.95, 0.95, 1.0)
@export var badge_id: String = "default"
@export var uniform_pattern: String = "solid"
@export var team_side: int = SimConstantsScript.TeamSide.LEFT
@export var corner_defense_corner: Vector2i = Vector2i(-1, -1)
@export var players: Array[PlayerPresetScript] = []


func get_effective_defensive_corner() -> Vector2i:
	if corner_defense_corner != Vector2i(-1, -1):
		return corner_defense_corner
	if team_side == SimConstantsScript.TeamSide.RIGHT:
		return SimConstantsScript.CORNER_TOP_RIGHT
	return SimConstantsScript.CORNER_TOP_LEFT


func get_goalkeepers() -> Array[PlayerPresetScript]:
	var result: Array[PlayerPresetScript] = []
	for p: PlayerPresetScript in players:
		if p != null and p.is_goalkeeper():
			result.append(p)
	return result


func get_outfield_players() -> Array[PlayerPresetScript]:
	var result: Array[PlayerPresetScript] = []
	for p: PlayerPresetScript in players:
		if p != null and not p.is_goalkeeper():
			result.append(p)
	return result


func duplicate_preset() -> Resource:
	var copy: Resource = get_script().new()
	copy.set("preset_name", preset_name)
	copy.set("club_name", club_name)
	copy.set("primary_color", primary_color)
	copy.set("secondary_color", secondary_color)
	copy.set("badge_id", badge_id)
	copy.set("uniform_pattern", uniform_pattern)
	copy.set("team_side", team_side)
	copy.set("corner_defense_corner", corner_defense_corner)
	var copied_players: Array[PlayerPresetScript] = []
	for p: PlayerPresetScript in players:
		if p != null:
			copied_players.append(p.duplicate_preset() as PlayerPresetScript)
		else:
			copied_players.append(null)
	copy.set("players", copied_players)
	return copy
