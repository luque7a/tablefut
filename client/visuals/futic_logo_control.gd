class_name FuticLogoControl
extends Control

## Pure vector _draw() renderer for the official FUTIC symbol (#m), geometric wordmark (#w),
## lockups, and subtle Padrão Turno background pattern. Zero shadows, strict aspect ratio,
## crisp at any DPI, 100% GL Compatibility & headless safe.

enum Mode {
	SYMBOL = 0,
	WORDMARK = 1,
	LOCKUP_HORIZONTAL = 2,
	LOCKUP_VERTICAL = 3,
	TURN_PATTERN_BG = 4,
}

const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")

const SYMBOL_STRETCH_X: float = 1.4
const SYMBOL_VIEW_W: float = 280.0
const SYMBOL_VIEW_H: float = 200.0

@export var mode: int = Mode.SYMBOL:
	set(value):
		mode = value
		queue_redraw()

@export var primary_color: Color = Color(0.949, 0.937, 0.902, 1.0): # CHALK #F2EFE6
	set(value):
		primary_color = value
		queue_redraw()

@export var diamond_color: Color = Color(0.788, 0.643, 0.361, 1.0): # GOLD #C9A45C
	set(value):
		diamond_color = value
		queue_redraw()

@export var pattern_alpha: float = 0.06:
	set(value):
		pattern_alpha = value
		queue_redraw()


func _init(
	p_mode: int = Mode.SYMBOL,
	p_primary: Color = FuticBrandScript.CHALK,
	p_diamond: Color = FuticBrandScript.GOLD
) -> void:
	mode = p_mode
	primary_color = p_primary
	diamond_color = p_diamond
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func configure(p_mode: int, p_primary: Color, p_diamond: Color, min_sz: Vector2 = Vector2.ZERO) -> void:
	mode = p_mode
	primary_color = p_primary
	diamond_color = p_diamond
	if min_sz != Vector2.ZERO:
		custom_minimum_size = min_sz
	queue_redraw()


func _draw() -> void:
	var w: float = maxf(1.0, size.x)
	var h: float = maxf(1.0, size.y)
	match mode:
		Mode.SYMBOL:
			var sc: float = minf(w / SYMBOL_VIEW_W, h / SYMBOL_VIEW_H)
			var draw_w: float = SYMBOL_VIEW_W * sc
			var draw_h: float = SYMBOL_VIEW_H * sc
			_draw_symbol(Vector2((w - draw_w) * 0.5, (h - draw_h) * 0.5), sc, primary_color, diamond_color)
		Mode.WORDMARK:
			var scale_w: float = minf(w / 434.0, h / 100.0)
			var draw_w: float = 434.0 * scale_w
			var draw_h: float = 100.0 * scale_w
			_draw_wordmark(Vector2((w - draw_w) * 0.5, (h - draw_h) * 0.5), scale_w, primary_color)
		Mode.LOCKUP_HORIZONTAL:
			# Preserve 1.4:1 stretched symbol + gap + wordmark
			var sym_h: float = minf(h, (w * 0.34) / SYMBOL_STRETCH_X)
			var sym_w: float = sym_h * SYMBOL_STRETCH_X
			var sym_sc: float = sym_h / SYMBOL_VIEW_H
			var gap: float = sym_h * 0.28
			var wm_scale: float = minf((w - sym_w - gap) / 434.0, (sym_h * 0.58) / 100.0)
			var wm_w: float = 434.0 * wm_scale
			var wm_h: float = 100.0 * wm_scale
			var total_w: float = sym_w + gap + wm_w
			var sx: float = (w - total_w) * 0.5
			var sy: float = (h - sym_h) * 0.5
			_draw_symbol(Vector2(sx, sy), sym_sc, primary_color, diamond_color)
			_draw_wordmark(Vector2(sx + sym_w + gap, (h - wm_h) * 0.5), wm_scale, primary_color)
		Mode.LOCKUP_VERTICAL:
			var sym_hv: float = minf((w * 0.68) / SYMBOL_STRETCH_X, h * 0.58)
			var sym_wv: float = sym_hv * SYMBOL_STRETCH_X
			var sym_scv: float = sym_hv / SYMBOL_VIEW_H
			var gap_v: float = sym_hv * 0.20
			var wm_s: float = minf(w / 434.0, (h - sym_hv - gap_v) / 100.0)
			var wm_wv: float = 434.0 * wm_s
			var wm_hv: float = 100.0 * wm_s
			var total_h: float = sym_hv + gap_v + wm_hv
			var top_y: float = (h - total_h) * 0.5
			_draw_symbol(Vector2((w - sym_wv) * 0.5, top_y), sym_scv, primary_color, diamond_color)
			_draw_wordmark(Vector2((w - wm_wv) * 0.5, top_y + sym_hv + gap_v), wm_s, primary_color)
		Mode.TURN_PATTERN_BG:
			_draw_turn_pattern(w, h)


static func get_diamond_polygon(origin: Vector2, sc: float) -> PackedVector2Array:
	# Strictly 1:1 unstretched central gold diamond centered at (140, 100)
	return PackedVector2Array([
		origin + Vector2(140.0, 78.0) * sc,
		origin + Vector2(162.0, 100.0) * sc,
		origin + Vector2(140.0, 122.0) * sc,
		origin + Vector2(118.0, 100.0) * sc,
	])


func _draw_symbol(origin: Vector2, sc: float, arc_col: Color, diam_col: Color) -> void:
	# Official stretched viewBox 0 0 280 200 (arcs stretched 1.4x horizontally, diamond 1:1):
	# Arc 1: original center (92, 92), r=64, left semicircle (PI/2 .. 3*PI/2)
	# Arc 2: original center (108, 108), r=64, right semicircle (-PI/2 .. PI/2)
	_draw_stretched_arc_ribbon(origin, sc, 92.0, 92.0, 64.0, 13.0, PI * 0.5, PI * 1.5, arc_col, 64)
	_draw_stretched_arc_ribbon(origin, sc, 108.0, 108.0, 64.0, 13.0, -PI * 0.5, PI * 0.5, arc_col, 64)

	var diam: PackedVector2Array = get_diamond_polygon(origin, sc)
	draw_colored_polygon(diam, diam_col)
	var diam_loop: PackedVector2Array = diam.duplicate()
	diam_loop.append(diam[0])
	draw_polyline(diam_loop, diam_col, maxf(0.8, 0.9), true)


func _draw_stretched_arc_ribbon(
	origin: Vector2,
	sc: float,
	cx_orig: float,
	cy_orig: float,
	radius: float,
	half_stroke: float,
	start_ang: float,
	end_ang: float,
	col: Color,
	segs: int = 64
) -> void:
	var outer_pts: PackedVector2Array = PackedVector2Array()
	var inner_pts: PackedVector2Array = PackedVector2Array()
	var r_out: float = radius + half_stroke
	var r_in: float = maxf(1.0, radius - half_stroke)
	outer_pts.resize(segs + 1)
	inner_pts.resize(segs + 1)
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var ang: float = lerpf(start_ang, end_ang, t)
		var ca: float = cos(ang)
		var sa: float = sin(ang)
		var ox_orig: float = cx_orig + ca * r_out
		var oy_orig: float = cy_orig + sa * r_out
		var ix_orig: float = cx_orig + ca * r_in
		var iy_orig: float = cy_orig + sa * r_in
		outer_pts[i] = origin + Vector2(140.0 + (ox_orig - 100.0) * SYMBOL_STRETCH_X, oy_orig) * sc
		inner_pts[i] = origin + Vector2(140.0 + (ix_orig - 100.0) * SYMBOL_STRETCH_X, iy_orig) * sc

	var poly: PackedVector2Array = PackedVector2Array()
	poly.resize((segs + 1) * 2)
	for i: int in range(segs + 1):
		poly[i] = outer_pts[i]
		poly[(segs + 1) * 2 - 1 - i] = inner_pts[i]

	draw_colored_polygon(poly, col)
	var aa_w: float = maxf(0.8, 0.9)
	draw_polyline(outer_pts, col, aa_w, true)
	draw_polyline(inner_pts, col, aa_w, true)


func _draw_wordmark(origin: Vector2, sc: float, col: Color) -> void:
	# Official viewBox 0 0 434 100, stroke-width 18:
	var sw: float = maxf(1.5, 18.0 * sc)
	# F: M9 100 V9 H66 | M9 51 H56
	draw_polyline(PackedVector2Array([
		origin + Vector2(9.0, 100.0) * sc,
		origin + Vector2(9.0, 9.0) * sc,
		origin + Vector2(66.0, 9.0) * sc,
	]), col, sw, true)
	draw_line(origin + Vector2(9.0, 51.0) * sc, origin + Vector2(56.0, 51.0) * sc, col, sw, true)

	# U: M101 0 V60 A31 31 0 0 0 163 60 V0
	draw_line(origin + Vector2(101.0, 0.0) * sc, origin + Vector2(101.0, 60.0) * sc, col, sw, true)
	draw_arc(origin + Vector2(132.0, 60.0) * sc, 31.0 * sc, 0.0, PI, 48, col, sw, true)
	draw_line(origin + Vector2(163.0, 60.0) * sc, origin + Vector2(163.0, 0.0) * sc, col, sw, true)

	# T: M198 9 H272 | M235 9 V100
	draw_line(origin + Vector2(198.0, 9.0) * sc, origin + Vector2(272.0, 9.0) * sc, col, sw, true)
	draw_line(origin + Vector2(235.0, 9.0) * sc, origin + Vector2(235.0, 100.0) * sc, col, sw, true)

	# I: M307 0 V100
	draw_line(origin + Vector2(307.0, 0.0) * sc, origin + Vector2(307.0, 100.0) * sc, col, sw, true)

	# C: arc centered around (394, 50) r=41 matching M423.4 23.6 A41 41 0 1 0 423.4 76.4
	var c_ang: float = atan2(26.4, 29.4) # ~0.731 rad
	draw_arc(origin + Vector2(394.0, 50.0) * sc, 41.0 * sc, c_ang, TAU - c_ang, 64, col, sw, true)


func _draw_turn_pattern(w: float, h: float) -> void:
	var tile_w: float = 144.0
	var tile_h: float = 120.0
	var col: Color = Color(primary_color.r, primary_color.g, primary_color.b, pattern_alpha)
	var cols: int = int(ceil(w / tile_w)) + 1
	var rows: int = int(ceil(h / tile_h)) + 1
	var pat_sc: float = 30.0 / 64.0
	for ry: int in range(rows):
		for cx: int in range(cols):
			var ox: float = float(cx) * tile_w
			var oy: float = float(ry) * tile_h
			var orig: Vector2 = Vector2(ox + 6.0, oy + 12.0)
			_draw_stretched_arc_ribbon(orig, pat_sc, 92.0, 92.0, 64.0, 12.8, PI * 0.5, PI * 1.5, col, 32)
			_draw_stretched_arc_ribbon(orig, pat_sc, 108.0, 108.0, 64.0, 12.8, -PI * 0.5, PI * 0.5, col, 32)
