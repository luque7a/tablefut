class_name AthleteAtlasGenerator
extends RefCounted

## Generates crisp, anti-aliased, statically cached ImageTextures for:
##  - 5x4 stylized facial atlas (5 expressions x 4 eye/brow styles)
##  - 10x1 bold athletic jersey digits strip (0..9)
##  - Ground contact shadow disc
## Fully headless-safe and GL Compatibility friendly. PNG textures can override
## the static custom_* fields at runtime with zero shader changes.

const FACE_COLS: int = 5
const FACE_ROWS: int = 4
const FACE_CELL_W: int = 128
const FACE_CELL_H: int = 128

const DIGIT_CELL_W: int = 64
const DIGIT_CELL_H: int = 96

static var custom_face_atlas: Texture2D = null
static var custom_digits_atlas: Texture2D = null
static var _cached_face_atlas: ImageTexture = null
static var _cached_digits_atlas: ImageTexture = null
static var _cached_contact_shadow: ImageTexture = null

const INK_DARK: Color = Color(0.16, 0.11, 0.09, 1.0)
const INK_MOUTH: Color = Color(0.58, 0.19, 0.18, 1.0)
const INK_TONGUE: Color = Color(0.92, 0.42, 0.38, 1.0)
const WHITE_PURE: Color = Color(0.99, 0.99, 1.0, 1.0)


static func get_face_atlas() -> Texture2D:
	if custom_face_atlas != null:
		return custom_face_atlas
	if _cached_face_atlas != null:
		return _cached_face_atlas

	var img: Image = Image.create(FACE_COLS * FACE_CELL_W, FACE_ROWS * FACE_CELL_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	for style_idx: int in range(FACE_ROWS):
		for expr_idx: int in range(FACE_COLS):
			_draw_face_cell(img, expr_idx, style_idx)

	_cached_face_atlas = ImageTexture.create_from_image(img)
	return _cached_face_atlas


static func get_digits_atlas() -> Texture2D:
	if custom_digits_atlas != null:
		return custom_digits_atlas
	if _cached_digits_atlas != null:
		return _cached_digits_atlas

	var img: Image = Image.create(10 * DIGIT_CELL_W, DIGIT_CELL_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	for d: int in range(10):
		_draw_digit_cell(img, d)

	_cached_digits_atlas = ImageTexture.create_from_image(img)
	return _cached_digits_atlas


static func get_contact_shadow_texture() -> ImageTexture:
	if _cached_contact_shadow != null:
		return _cached_contact_shadow

	var size: int = 256
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(127.5, 127.5)
	for y: int in range(size):
		for x: int in range(size):
			var dist: float = Vector2(float(x), float(y)).distance_to(center) / 120.0
			# Crisp flat cel-shaded contact shadow disc (alpha ~0.38, zero muddy blur)
			var alpha: float = 1.0 - smoothstep(0.92, 0.96, dist)
			img.set_pixel(x, y, Color(0.06, 0.12, 0.09, alpha * 0.38))

	img.generate_mipmaps()
	_cached_contact_shadow = ImageTexture.create_from_image(img)
	return _cached_contact_shadow


# ------------------------------------------------------------------------------
# Facial Atlas Drawing (5 Expressions x 4 Styles)
# ------------------------------------------------------------------------------
static func _draw_face_cell(img: Image, expr_id: int, style_id: int) -> void:
	var ox: int = expr_id * FACE_CELL_W
	var oy: int = style_id * FACE_CELL_H

	var eye_y: float = 58.0
	var lx: float = 36.0
	var rx: float = 92.0
	var brow_y: float = 33.0

	# Draw eyebrows tailored to style + expression
	var brow_tilt: float = 0.0
	var brow_drop: float = 0.0
	var brow_thick: float = 5.5 if style_id == 1 else 3.8
	match expr_id:
		0: # NEUTRAL
			brow_tilt = 0.24 if style_id == 1 else 0.0
			brow_drop = 0.0
		1: # FOCUSED_WINDUP
			brow_tilt = 0.34
			brow_drop = 5.0
		2: # SLIDE_TACKLE
			brow_tilt = 0.42
			brow_drop = 7.0
		3: # GK_SAVE
			brow_tilt = -0.18
			brow_drop = -3.0
		4: # GOAL_CELEBRATE
			brow_tilt = -0.12
			brow_drop = -5.0

	if expr_id == 0 and style_id != 1:
		# Friendly gently arched eyebrows for neutral classic styles (#1, #8, #10)
		_draw_arc_stroke(img, ox, oy, Vector2(lx, brow_y + 11.0), 17.5, PI * 1.18, PI * 1.82, 4.2, INK_DARK)
		_draw_arc_stroke(img, ox, oy, Vector2(rx, brow_y + 11.0), 17.5, PI * 1.18, PI * 1.82, 4.2, INK_DARK)
	else:
		_draw_eyebrow(img, ox, oy, Vector2(lx, brow_y + brow_drop), 18.0, brow_tilt, brow_thick, false)
		_draw_eyebrow(img, ox, oy, Vector2(rx, brow_y + brow_drop), 18.0, brow_tilt, brow_thick, true)

	# Draw eyes
	if expr_id == 4:
		# Happy arched ^ ^ eyes for goal celebration
		_draw_arc_stroke(img, ox, oy, Vector2(lx, eye_y + 4.0), 10.5, PI * 1.12, PI * 1.88, 4.4, INK_DARK)
		_draw_arc_stroke(img, ox, oy, Vector2(rx, eye_y + 4.0), 10.5, PI * 1.12, PI * 1.88, 4.4, INK_DARK)
	elif expr_id == 2:
		# Determined squinted >< eyes for slide tackle
		_draw_capsule(img, ox, oy, Vector2(lx - 9.0, eye_y - 5.0), Vector2(lx + 9.0, eye_y + 1.0), 3.4, INK_DARK)
		_draw_capsule(img, ox, oy, Vector2(lx - 9.0, eye_y + 7.0), Vector2(lx + 9.0, eye_y + 1.0), 3.4, INK_DARK)
		_draw_capsule(img, ox, oy, Vector2(rx + 9.0, eye_y - 5.0), Vector2(rx - 9.0, eye_y + 1.0), 3.4, INK_DARK)
		_draw_capsule(img, ox, oy, Vector2(rx + 9.0, eye_y + 7.0), Vector2(rx - 9.0, eye_y + 1.0), 3.4, INK_DARK)
	else:
		_draw_style_eye(img, ox, oy, Vector2(lx, eye_y), style_id, expr_id, false)
		_draw_style_eye(img, ox, oy, Vector2(rx, eye_y), style_id, expr_id, true)

	# Draw mouth
	var mx: float = 64.0
	var my: float = 91.0
	match expr_id:
		0: # NEUTRAL
			if style_id == 2:
				_draw_open_smile(img, ox, oy, Vector2(mx, my - 2.0), 15.0, 11.0)
			else:
				_draw_arc_stroke(img, ox, oy, Vector2(mx, my - 10.0), 15.0, PI * 0.20, PI * 0.80, 3.4, INK_DARK)
		1: # FOCUSED_WINDUP
			_draw_capsule(img, ox, oy, Vector2(mx - 12.0, my + 2.0), Vector2(mx + 12.0, my - 1.0), 2.8, INK_DARK)
		2: # SLIDE_TACKLE (gritted teeth shout)
			_draw_grit_mouth(img, ox, oy, Vector2(mx, my), 15.0, 7.5)
		3: # GK_SAVE (alert open O mouth)
			_draw_ellipse(img, ox, oy, Vector2(mx, my + 1.0), Vector2(9.5, 11.0), INK_MOUTH)
			_draw_ellipse(img, ox, oy, Vector2(mx, my + 6.5), Vector2(6.0, 4.0), INK_TONGUE)
		4: # GOAL_CELEBRATE (big happy grin)
			_draw_open_smile(img, ox, oy, Vector2(mx, my - 4.0), 19.0, 15.0)


static func _draw_eyebrow(
	img: Image,
	ox: int,
	oy: int,
	center: Vector2,
	half_w: float,
	tilt: float,
	thick: float,
	is_right: bool
) -> void:
	var sign_x: float = -1.0 if is_right else 1.0
	var dy: float = half_w * tilt
	var p0: Vector2 = center + Vector2(-half_w * sign_x, -dy)
	var p1: Vector2 = center + Vector2(half_w * sign_x, dy)
	_draw_capsule(img, ox, oy, p0, p1, thick, INK_DARK)


static func _draw_style_eye(
	img: Image,
	ox: int,
	oy: int,
	center: Vector2,
	style_id: int,
	expr_id: int,
	is_right: bool
) -> void:
	var scale_y: float = 1.15 if expr_id == 3 else (0.85 if expr_id == 1 else 1.0)
	match style_id:
		1: # Sharp determined eyes with sclera + dark iris (character #4 style)
			_draw_ellipse(img, ox, oy, center, Vector2(12.5, 9.0 * scale_y), WHITE_PURE)
			_draw_arc_stroke(img, ox, oy, center + Vector2(0.0, 1.5), 11.2, PI * 1.10, PI * 1.90, 3.0, INK_DARK)
			var pupil_off: float = -1.5 if is_right else 1.5
			_draw_ellipse(img, ox, oy, center + Vector2(pupil_off, 1.0), Vector2(6.5, 7.2 * scale_y), INK_DARK)
			_draw_ellipse(img, ox, oy, center + Vector2(pupil_off - 2.0, -2.0), Vector2(2.1, 2.1), WHITE_PURE)
		3: # Big expressive eyes with lashes & highlight (character #8 style)
			_draw_ellipse(img, ox, oy, center, Vector2(12.5, 13.0 * scale_y), INK_DARK)
			_draw_ellipse(img, ox, oy, center, Vector2(9.2, 9.8 * scale_y), WHITE_PURE)
			_draw_ellipse(img, ox, oy, center + Vector2(0.0, 0.8), Vector2(7.0, 7.6 * scale_y), Color(0.22, 0.14, 0.11, 1.0))
			_draw_ellipse(img, ox, oy, center + Vector2(-2.4, -3.0), Vector2(3.0, 3.0), WHITE_PURE)
			var lash_dir: float = 1.0 if is_right else -1.0
			_draw_capsule(
				img,
				ox,
				oy,
				center + Vector2(lash_dir * 9.5, -7.0),
				center + Vector2(lash_dir * 16.0, -11.5),
				2.8,
				INK_DARK
			)
		_: # Classic dark pill/round eyes (characters #1 & #10 style)
			var r_x: float = 8.4 if style_id == 2 else 7.8
			var r_y: float = (10.8 if style_id == 2 else 10.0) * scale_y
			_draw_ellipse(img, ox, oy, center, Vector2(r_x, r_y), INK_DARK)
			_draw_ellipse(img, ox, oy, center + Vector2(-2.0, -3.2), Vector2(2.4, 2.6), WHITE_PURE)


static func _draw_open_smile(
	img: Image,
	ox: int,
	oy: int,
	top_center: Vector2,
	half_w: float,
	height: float
) -> void:
	var min_x: int = maxi(0, int(floor(top_center.x - half_w - 2.0)))
	var max_x: int = mini(FACE_CELL_W - 1, int(ceil(top_center.x + half_w + 2.0)))
	var min_y: int = maxi(0, int(floor(top_center.y - 2.0)))
	var max_y: int = mini(FACE_CELL_H - 1, int(ceil(top_center.y + height + 2.0)))

	for ly: int in range(min_y, max_y + 1):
		for lx: int in range(min_x, max_x + 1):
			var px: float = (float(lx) - top_center.x) / half_w
			var py: float = (float(ly) - top_center.y) / height
			if py < -0.05:
				continue
			var d_semi: float = sqrt(px * px + py * py)
			var a_top: float = clampf((py + 0.05) * 14.0, 0.0, 1.0)
			var a_arc: float = 1.0 - smoothstep(0.92, 1.04, d_semi)
			var alpha: float = a_top * a_arc
			if alpha > 0.01:
				var col: Color = INK_MOUTH
				if py > 0.56 and absf(px) < 0.65:
					col = INK_TONGUE
				elif py < 0.16 and absf(px) < 0.85:
					col = WHITE_PURE
				_blend_pixel(img, ox + lx, oy + ly, Color(col.r, col.g, col.b, alpha))


static func _draw_grit_mouth(
	img: Image,
	ox: int,
	oy: int,
	center: Vector2,
	half_w: float,
	half_h: float
) -> void:
	var min_x: int = maxi(0, int(floor(center.x - half_w - 2.0)))
	var max_x: int = mini(FACE_CELL_W - 1, int(ceil(center.x + half_w + 2.0)))
	var min_y: int = maxi(0, int(floor(center.y - half_h - 2.0)))
	var max_y: int = mini(FACE_CELL_H - 1, int(ceil(center.y + half_h + 2.0)))
	for ly: int in range(min_y, max_y + 1):
		for lx: int in range(min_x, max_x + 1):
			var qx: float = absf(float(lx) - center.x) - half_w + 3.0
			var qy: float = absf(float(ly) - center.y) - half_h + 3.0
			var dist: float = minf(maxf(qx, qy), 0.0) + Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() - 3.0
			var alpha: float = 1.0 - smoothstep(-0.5, 0.9, dist)
			if alpha > 0.01:
				var col: Color = INK_DARK if dist > -2.2 else WHITE_PURE
				if absf(float(ly) - center.y) < 0.9 and dist <= -2.2:
					col = INK_DARK
				_blend_pixel(img, ox + lx, oy + ly, Color(col.r, col.g, col.b, alpha))


# ------------------------------------------------------------------------------
# Jersey Digits Strip Drawing (0..9 bold athletic rounded font)
# ------------------------------------------------------------------------------
static func _draw_digit_cell(img: Image, digit: int) -> void:
	var ox: int = digit * DIGIT_CELL_W
	var r: float = 7.4
	var x0: float = 16.0
	var x1: float = 48.0
	var xm: float = 32.0
	var y0: float = 16.0
	var ym: float = 48.0
	var y1: float = 80.0

	match digit:
		0:
			_draw_digit_seg(img, ox, Vector2(x0, y0 + 10.0), Vector2(x0, y1 - 10.0), r)
			_draw_digit_seg(img, ox, Vector2(x1, y0 + 10.0), Vector2(x1, y1 - 10.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 8.0, y0), Vector2(x1 - 8.0, y0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 8.0, y1), Vector2(x1 - 8.0, y1), r)
		1:
			_draw_digit_seg(img, ox, Vector2(xm + 4.0, y0), Vector2(xm + 4.0, y1), r)
			_draw_digit_seg(img, ox, Vector2(xm - 10.0, y0 + 12.0), Vector2(xm + 4.0, y0), r * 0.9)
			_draw_digit_seg(img, ox, Vector2(x0 + 5.0, y1), Vector2(x1 - 4.0, y1), r * 0.85)
		2:
			_draw_digit_seg(img, ox, Vector2(x0 + 3.0, y0 + 5.0), Vector2(x1 - 4.0, y0), r)
			_draw_digit_seg(img, ox, Vector2(x1, y0 + 4.0), Vector2(x1, ym - 4.0), r)
			_draw_digit_seg(img, ox, Vector2(x1, ym - 2.0), Vector2(x0, y1 - 2.0), r)
			_draw_digit_seg(img, ox, Vector2(x0, y1), Vector2(x1, y1), r)
		3:
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y0), Vector2(x1 - 4.0, y0), r)
			_draw_digit_seg(img, ox, Vector2(x1, y0 + 4.0), Vector2(x1, ym - 4.0), r)
			_draw_digit_seg(img, ox, Vector2(xm - 6.0, ym), Vector2(x1 - 2.0, ym), r)
			_draw_digit_seg(img, ox, Vector2(x1, ym + 4.0), Vector2(x1, y1 - 4.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y1), Vector2(x1 - 4.0, y1), r)
		4:
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y0), Vector2(x0 + 2.0, ym + 6.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, ym + 6.0), Vector2(x1 + 2.0, ym + 6.0), r)
			_draw_digit_seg(img, ox, Vector2(x1 - 4.0, y0), Vector2(x1 - 4.0, y1), r)
		5:
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y0), Vector2(x1, y0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y0), Vector2(x0 + 2.0, ym - 2.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, ym - 2.0), Vector2(x1 - 4.0, ym - 2.0), r)
			_draw_digit_seg(img, ox, Vector2(x1, ym + 2.0), Vector2(x1, y1 - 4.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y1), Vector2(x1 - 4.0, y1), r)
		6:
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y0 + 8.0), Vector2(x0 + 2.0, y1 - 6.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 8.0, y0), Vector2(x1 - 4.0, y0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 4.0, ym), Vector2(x1 - 4.0, ym), r)
			_draw_digit_seg(img, ox, Vector2(x1, ym + 4.0), Vector2(x1, y1 - 6.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 8.0, y1), Vector2(x1 - 4.0, y1), r)
		7:
			_draw_digit_seg(img, ox, Vector2(x0, y0), Vector2(x1, y0), r)
			_draw_digit_seg(img, ox, Vector2(x1, y0 + 2.0), Vector2(xm - 6.0, y1), r)
		8:
			_draw_digit_seg(img, ox, Vector2(x0 + 4.0, y0 + 6.0), Vector2(x0 + 4.0, ym - 4.0), r)
			_draw_digit_seg(img, ox, Vector2(x1 - 4.0, y0 + 6.0), Vector2(x1 - 4.0, ym - 4.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, ym + 4.0), Vector2(x0 + 2.0, y1 - 6.0), r)
			_draw_digit_seg(img, ox, Vector2(x1 - 2.0, ym + 4.0), Vector2(x1 - 2.0, y1 - 6.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 8.0, y0), Vector2(x1 - 8.0, y0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 6.0, ym), Vector2(x1 - 6.0, ym), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 8.0, y1), Vector2(x1 - 8.0, y1), r)
		9:
			_draw_digit_seg(img, ox, Vector2(x0 + 2.0, y0 + 6.0), Vector2(x0 + 2.0, ym - 4.0), r)
			_draw_digit_seg(img, ox, Vector2(x1 - 2.0, y0 + 6.0), Vector2(x1 - 2.0, y1 - 8.0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 6.0, y0), Vector2(x1 - 6.0, y0), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 6.0, ym), Vector2(x1 - 2.0, ym), r)
			_draw_digit_seg(img, ox, Vector2(x0 + 6.0, y1), Vector2(x1 - 6.0, y1), r)


static func _draw_digit_seg(img: Image, ox: int, a: Vector2, b: Vector2, r: float) -> void:
	var min_x: int = maxi(0, int(floor(minf(a.x, b.x) - r - 2.0)))
	var max_x: int = mini(DIGIT_CELL_W - 1, int(ceil(maxf(a.x, b.x) + r + 2.0)))
	var min_y: int = maxi(0, int(floor(minf(a.y, b.y) - r - 2.0)))
	var max_y: int = mini(DIGIT_CELL_H - 1, int(ceil(maxf(a.y, b.y) + r + 2.0)))
	var ab: Vector2 = b - a
	var ab_len_sq: float = ab.length_squared()
	for ly: int in range(min_y, max_y + 1):
		for lx: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(lx), float(ly))
			var t: float = 0.0 if ab_len_sq <= 1e-5 else clampf((p - a).dot(ab) / ab_len_sq, 0.0, 1.0)
			var dist: float = p.distance_to(a + ab * t)
			var alpha: float = 1.0 - smoothstep(r - 0.8, r + 0.8, dist)
			if alpha > 0.01:
				var prev: Color = img.get_pixel(ox + lx, ly)
				img.set_pixel(ox + lx, ly, Color(1.0, 1.0, 1.0, maxf(prev.a, alpha)))


# ------------------------------------------------------------------------------
# Anti-Aliased Vector Primitives
# ------------------------------------------------------------------------------
static func _draw_ellipse(img: Image, ox: int, oy: int, center: Vector2, radii: Vector2, col: Color) -> void:
	var min_x: int = maxi(0, int(floor(center.x - radii.x - 2.0)))
	var max_x: int = mini(FACE_CELL_W - 1, int(ceil(center.x + radii.x + 2.0)))
	var min_y: int = maxi(0, int(floor(center.y - radii.y - 2.0)))
	var max_y: int = mini(FACE_CELL_H - 1, int(ceil(center.y + radii.y + 2.0)))
	var inv_rx: float = 1.0 / maxf(1.0, radii.x)
	var inv_ry: float = 1.0 / maxf(1.0, radii.y)
	var feather: float = 1.4 / maxf(radii.x, radii.y)

	for ly: int in range(min_y, max_y + 1):
		for lx: int in range(min_x, max_x + 1):
			var dx: float = (float(lx) - center.x) * inv_rx
			var dy: float = (float(ly) - center.y) * inv_ry
			var d: float = sqrt(dx * dx + dy * dy)
			var alpha: float = (1.0 - smoothstep(1.0 - feather, 1.0 + feather, d)) * col.a
			if alpha > 0.01:
				_blend_pixel(img, ox + lx, oy + ly, Color(col.r, col.g, col.b, alpha))


static func _draw_capsule(img: Image, ox: int, oy: int, a: Vector2, b: Vector2, radius: float, col: Color) -> void:
	var min_x: int = maxi(0, int(floor(minf(a.x, b.x) - radius - 2.0)))
	var max_x: int = mini(FACE_CELL_W - 1, int(ceil(maxf(a.x, b.x) + radius + 2.0)))
	var min_y: int = maxi(0, int(floor(minf(a.y, b.y) - radius - 2.0)))
	var max_y: int = mini(FACE_CELL_H - 1, int(ceil(maxf(a.y, b.y) + radius + 2.0)))
	var ab: Vector2 = b - a
	var ab_len_sq: float = ab.length_squared()
	for ly: int in range(min_y, max_y + 1):
		for lx: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(lx), float(ly))
			var t: float = 0.0 if ab_len_sq <= 1e-5 else clampf((p - a).dot(ab) / ab_len_sq, 0.0, 1.0)
			var d: float = p.distance_to(a + ab * t)
			var alpha: float = (1.0 - smoothstep(radius - 0.8, radius + 0.8, d)) * col.a
			if alpha > 0.01:
				_blend_pixel(img, ox + lx, oy + ly, Color(col.r, col.g, col.b, alpha))


static func _draw_arc_stroke(
	img: Image,
	ox: int,
	oy: int,
	center: Vector2,
	radius: float,
	start_ang: float,
	end_ang: float,
	thickness: float,
	col: Color
) -> void:
	var steps: int = 16
	var prev_pt: Vector2 = center + Vector2(cos(start_ang), sin(start_ang)) * radius
	for i: int in range(1, steps + 1):
		var ang: float = lerpf(start_ang, end_ang, float(i) / float(steps))
		var cur_pt: Vector2 = center + Vector2(cos(ang), sin(ang)) * radius
		_draw_capsule(img, ox, oy, prev_pt, cur_pt, thickness * 0.5, col)
		prev_pt = cur_pt


static func _blend_pixel(img: Image, x: int, y: int, src: Color) -> void:
	var dst: Color = img.get_pixel(x, y)
	var out_a: float = src.a + dst.a * (1.0 - src.a)
	if out_a <= 1e-4:
		return
	var r: float = (src.r * src.a + dst.r * dst.a * (1.0 - src.a)) / out_a
	var g: float = (src.g * src.a + dst.g * dst.a * (1.0 - src.a)) / out_a
	var b: float = (src.b * src.a + dst.b * dst.a * (1.0 - src.a)) / out_a
	img.set_pixel(x, y, Color(r, g, b, out_a))
