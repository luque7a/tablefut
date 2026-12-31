class_name ClubBadgePreview
extends Control

## Lightweight 2D badge & uniform preview compatible with Compatibility (WebGL) renderer
## (GDD v1.7 Section 6.1).

const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")

var primary_color: Color = Color(0.15, 0.45, 0.90, 1.0)
var secondary_color: Color = Color(0.95, 0.95, 0.95, 1.0)
var badge_id: String = "shield_classic"
var uniform_pattern: String = "solid"


func _init() -> void:
	custom_minimum_size = Vector2(148.0, 64.0)


func configure(
	p_primary: Color,
	p_secondary: Color,
	p_badge_id: String,
	p_uniform_pattern: String = "solid"
) -> void:
	primary_color = p_primary
	secondary_color = p_secondary
	badge_id = p_badge_id
	uniform_pattern = p_uniform_pattern
	queue_redraw()


func _draw() -> void:
	var panel_rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(panel_rect, Color(FuticBrandScript.NIGHT_TURF, 0.95), true)
	draw_rect(panel_rect, FuticBrandScript.BRONZE, false, 1.5)

	var badge_center: Vector2 = Vector2(36.0, size.y * 0.5)
	_draw_badge(badge_center, 22.0)

	var jersey_center: Vector2 = Vector2(104.0, size.y * 0.5)
	_draw_jersey(jersey_center, 22.0)


func _draw_badge(center: Vector2, r: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	match badge_id:
		"diamond_star":
			pts = PackedVector2Array([
				center + Vector2(0.0, -r),
				center + Vector2(r * 0.88, 0.0),
				center + Vector2(0.0, r),
				center + Vector2(-r * 0.88, 0.0),
			])
		"crown_fc":
			pts = PackedVector2Array([
				center + Vector2(-r * 0.85, r * 0.75),
				center + Vector2(-r * 0.95, -r * 0.55),
				center + Vector2(-r * 0.40, -r * 0.10),
				center + Vector2(0.0, -r * 0.95),
				center + Vector2(r * 0.40, -r * 0.10),
				center + Vector2(r * 0.95, -r * 0.55),
				center + Vector2(r * 0.85, r * 0.75),
			])
		"hex_tactical":
			for k: int in range(6):
				var ang: float = deg_to_rad(float(k) * 60.0 - 90.0)
				pts.append(center + Vector2(cos(ang), sin(ang)) * r * 0.92)
		"roundel":
			for k: int in range(24):
				var ang: float = deg_to_rad(float(k) * 15.0)
				pts.append(center + Vector2(cos(ang), sin(ang)) * r * 0.92)
		_:
			pts = PackedVector2Array([
				center + Vector2(-r * 0.80, -r * 0.85),
				center + Vector2(r * 0.80, -r * 0.85),
				center + Vector2(r * 0.80, r * 0.10),
				center + Vector2(0.0, r * 0.98),
				center + Vector2(-r * 0.80, r * 0.10),
			])

	draw_colored_polygon(pts, primary_color)
	var outline: PackedVector2Array = pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, secondary_color, 2.5, true)

	if badge_id == "crest_stripes":
		draw_line(
			center + Vector2(-r * 0.28, -r * 0.78),
			center + Vector2(-r * 0.28, r * 0.58),
			secondary_color,
			3.0
		)
		draw_line(
			center + Vector2(r * 0.28, -r * 0.78),
			center + Vector2(r * 0.28, r * 0.58),
			secondary_color,
			3.0
		)
	elif badge_id == "diamond_star":
		draw_circle(center, r * 0.26, secondary_color)
	elif badge_id == "roundel":
		draw_circle(center, r * 0.30, secondary_color)
		draw_circle(center, r * 0.16, primary_color)
	elif badge_id == "winged_crest":
		# Side wings flanking the shield
		var wing_l: PackedVector2Array = PackedVector2Array([
			center + Vector2(-r * 0.78, -r * 0.30),
			center + Vector2(-r * 1.30, -r * 0.62),
			center + Vector2(-r * 0.95, r * 0.10),
		])
		var wing_r: PackedVector2Array = PackedVector2Array([
			center + Vector2(r * 0.78, -r * 0.30),
			center + Vector2(r * 1.30, -r * 0.62),
			center + Vector2(r * 0.95, r * 0.10),
		])
		draw_colored_polygon(wing_l, secondary_color)
		draw_colored_polygon(wing_r, secondary_color)
		draw_circle(center, r * 0.20, secondary_color)
	elif badge_id == "star_spangled":
		# Scattered star studs around the shield
		var star_offsets: Array[Vector2] = [
			Vector2(0.0, -r * 0.55), Vector2(-r * 0.50, -r * 0.15),
			Vector2(r * 0.50, -r * 0.15), Vector2(-r * 0.32, r * 0.42),
			Vector2(r * 0.32, r * 0.42),
		]
		for off: Vector2 in star_offsets:
			draw_circle(center + off, r * 0.11, secondary_color)
	elif badge_id == "chevron_shield":
		# Bold V chevron across the shield
		draw_line(
			center + Vector2(-r * 0.62, -r * 0.10),
			center + Vector2(0.0, r * 0.42),
			secondary_color, 4.0
		)
		draw_line(
			center + Vector2(r * 0.62, -r * 0.10),
			center + Vector2(0.0, r * 0.42),
			secondary_color, 4.0
		)
	else:
		draw_circle(center, r * 0.22, secondary_color)


func _draw_jersey(center: Vector2, r: float) -> void:
	var body: PackedVector2Array = PackedVector2Array([
		center + Vector2(-r * 0.50, -r * 0.85),
		center + Vector2(r * 0.50, -r * 0.85),
		center + Vector2(r * 1.05, -r * 0.25),
		center + Vector2(r * 0.75, r * 0.15),
		center + Vector2(r * 0.55, -r * 0.05),
		center + Vector2(r * 0.55, r * 0.90),
		center + Vector2(-r * 0.55, r * 0.90),
		center + Vector2(-r * 0.55, -r * 0.05),
		center + Vector2(-r * 0.75, r * 0.15),
		center + Vector2(-r * 1.05, -r * 0.25),
	])
	draw_colored_polygon(body, primary_color)

	match uniform_pattern:
		"vertical_stripes":
			draw_line(center + Vector2(-r * 0.22, -r * 0.82), center + Vector2(-r * 0.22, r * 0.88), secondary_color, 3.0)
			draw_line(center + Vector2(r * 0.22, -r * 0.82), center + Vector2(r * 0.22, r * 0.88), secondary_color, 3.0)
		"horizontal_hoops":
			draw_line(center + Vector2(-r * 0.52, -r * 0.25), center + Vector2(r * 0.52, -r * 0.25), secondary_color, 3.0)
			draw_line(center + Vector2(-r * 0.52, r * 0.30), center + Vector2(r * 0.52, r * 0.30), secondary_color, 3.0)
		"diagonal_sash":
			draw_line(center + Vector2(-r * 0.45, -r * 0.80), center + Vector2(r * 0.48, r * 0.84), secondary_color, 4.0)
		"halves":
			var half_pts: PackedVector2Array = PackedVector2Array([
				center + Vector2(0.0, -r * 0.85),
				center + Vector2(r * 0.50, -r * 0.85),
				center + Vector2(r * 1.05, -r * 0.25),
				center + Vector2(r * 0.75, r * 0.15),
				center + Vector2(r * 0.55, -r * 0.05),
				center + Vector2(r * 0.55, r * 0.90),
				center + Vector2(0.0, r * 0.90),
			])
			draw_colored_polygon(half_pts, secondary_color)
		"chest_band":
			draw_rect(
				Rect2(center + Vector2(-r * 0.55, -r * 0.28), Vector2(r * 1.10, r * 0.36)),
				secondary_color, true
			)
		"chevron":
			draw_line(center + Vector2(-r * 0.50, -r * 0.35), center + Vector2(0.0, r * 0.18), secondary_color, 4.0)
			draw_line(center + Vector2(r * 0.50, -r * 0.35), center + Vector2(0.0, r * 0.18), secondary_color, 4.0)
		"raglan_sleeves":
			var sleeve_l: PackedVector2Array = PackedVector2Array([
				center + Vector2(-r * 0.50, -r * 0.85),
				center + Vector2(-r * 0.55, -r * 0.05),
				center + Vector2(-r * 0.75, r * 0.15),
				center + Vector2(-r * 1.05, -r * 0.25),
			])
			var sleeve_r: PackedVector2Array = PackedVector2Array([
				center + Vector2(r * 0.50, -r * 0.85),
				center + Vector2(r * 0.55, -r * 0.05),
				center + Vector2(r * 0.75, r * 0.15),
				center + Vector2(r * 1.05, -r * 0.25),
			])
			draw_colored_polygon(sleeve_l, secondary_color)
			draw_colored_polygon(sleeve_r, secondary_color)
		_:
			draw_circle(center + Vector2(0.0, -r * 0.75), r * 0.18, secondary_color)

	var outline: PackedVector2Array = body.duplicate()
	outline.append(body[0])
	draw_polyline(outline, secondary_color, 1.8, true)
