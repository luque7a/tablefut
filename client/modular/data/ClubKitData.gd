class_name ClubKitData
extends Resource

## Shared club uniform palette (field players + goalkeeper alternative kit).

@export var primary_color: Color = Color(0.10, 0.42, 0.88, 1.0)
@export var secondary_color: Color = Color(0.96, 0.97, 0.98, 1.0)
@export var accent_color: Color = Color(0.96, 0.74, 0.12, 1.0)
@export var shorts_color: Color = Color(0.95, 0.96, 0.98, 1.0)
@export var number_color: Color = Color(0.98, 0.98, 0.99, 1.0)
@export_range(0, 7) var jersey_pattern_id: int = 0

@export var gk_primary: Color = Color(0.84, 0.91, 0.14, 1.0)
@export var gk_secondary: Color = Color(0.11, 0.49, 0.27, 1.0)
@export var gk_shorts: Color = Color(0.11, 0.49, 0.27, 1.0)


func get_active_primary(is_goalkeeper: bool) -> Color:
	return gk_primary if is_goalkeeper else primary_color


func get_active_secondary(is_goalkeeper: bool) -> Color:
	return gk_secondary if is_goalkeeper else secondary_color


func get_active_shorts(is_goalkeeper: bool) -> Color:
	return gk_shorts if is_goalkeeper else shorts_color


func to_dict() -> Dictionary:
	return {
		"primary_color": primary_color.to_html(true),
		"secondary_color": secondary_color.to_html(true),
		"accent_color": accent_color.to_html(true),
		"shorts_color": shorts_color.to_html(true),
		"number_color": number_color.to_html(true),
		"jersey_pattern_id": clampi(jersey_pattern_id, 0, 7),
		"gk_primary": gk_primary.to_html(true),
		"gk_secondary": gk_secondary.to_html(true),
		"gk_shorts": gk_shorts.to_html(true),
	}


static func from_dict(data: Dictionary) -> ClubKitData:
	var kit: ClubKitData = ClubKitData.new()
	if data.has("primary_color"):
		kit.primary_color = _parse_color(data["primary_color"], kit.primary_color)
	if data.has("secondary_color"):
		kit.secondary_color = _parse_color(data["secondary_color"], kit.secondary_color)
	if data.has("accent_color"):
		kit.accent_color = _parse_color(data["accent_color"], kit.accent_color)
	if data.has("shorts_color"):
		kit.shorts_color = _parse_color(data["shorts_color"], kit.shorts_color)
	if data.has("number_color"):
		kit.number_color = _parse_color(data["number_color"], kit.number_color)
	if data.has("jersey_pattern_id"):
		kit.jersey_pattern_id = clampi(int(data["jersey_pattern_id"]), 0, 7)
	if data.has("gk_primary"):
		kit.gk_primary = _parse_color(data["gk_primary"], kit.gk_primary)
	if data.has("gk_secondary"):
		kit.gk_secondary = _parse_color(data["gk_secondary"], kit.gk_secondary)
	if data.has("gk_shorts"):
		kit.gk_shorts = _parse_color(data["gk_shorts"], kit.gk_shorts)
	return kit


static func _parse_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	if raw is String:
		return Color.from_string(raw as String, fallback)
	return fallback
