class_name AtletaAppearanceData
extends Resource

## Individual modular customization data for each athlete in a 6-player squad.

const SHARE_PREFIX: String = "ATLETA1:"

@export var skin_color: Color = Color(0.95, 0.76, 0.61, 1.0)
@export var head_id: String = "head_oval"
@export var torso_id: String = "torso_short_sleeve"
@export var hair_id: String = "hair_fringe"
@export var hair_root_color: Color = Color(0.19, 0.09, 0.04, 1.0)
@export var hair_tip_color: Color = Color(0.55, 0.31, 0.14, 1.0)
@export_range(0.0, 1.0) var hair_gradient_pos: float = 0.45

@export var head_acc_id: String = "none"
@export var head_acc_color_a: Color = Color(0.78, 0.88, 0.14, 1.0)
@export var head_acc_color_b: Color = Color(0.95, 0.39, 0.07, 1.0)

@export var face_acc_id: String = "none"
@export var face_acc_color: Color = Color(0.95, 0.39, 0.07, 1.0)

@export_range(0, 5) var eye_style_id: int = 0
@export_range(0, 4) var brow_style_id: int = 0
@export_range(0, 4) var nose_style_id: int = 0
@export_range(0, 5) var mouth_style_id: int = 0
@export var eye_color: Color = Color(0.14, 0.13, 0.44, 1.0)
@export var brow_color: Color = Color(0.06, 0.05, 0.06, 1.0)
@export_range(0.65, 1.45) var eye_scale: float = 1.0
@export_range(-0.22, 0.22) var eye_pos_y: float = 0.0
@export_range(-0.18, 0.22) var eye_spacing: float = 0.0
@export_range(0.65, 1.45) var brow_scale: float = 1.0
@export_range(-0.22, 0.22) var brow_pos_y: float = 0.0
@export_range(0.55, 1.55) var nose_scale: float = 1.0
@export_range(-0.22, 0.22) var nose_pos_y: float = 0.0
@export_range(0.65, 1.45) var mouth_scale: float = 1.0
@export_range(-0.22, 0.22) var mouth_pos_y: float = 0.0
@export_range(0.85, 1.15) var body_height: float = 1.0
@export_range(0.82, 1.24) var body_weight: float = 1.0

@export var use_gk_gloves: bool = false
@export var glove_l_color: Color = Color(0.98, 0.80, 0.08, 1.0)
@export var glove_r_color: Color = Color(0.96, 0.38, 0.06, 1.0)
@export var sock_l_color: Color = Color(0.10, 0.42, 0.88, 1.0)
@export var sock_r_color: Color = Color(0.10, 0.42, 0.88, 1.0)
@export var show_kneepad_l: bool = false
@export var show_kneepad_r: bool = false
@export var show_wristband_l: bool = false
@export var show_wristband_r: bool = false

@export var cleat_id: String = "cleat_classic"
@export var cleat_color: Color = Color(0.22, 0.25, 0.30, 1.0)
@export_range(0, 99) var jersey_number: int = 10


func to_dict() -> Dictionary:
	return {
		"skin_color": skin_color.to_html(true),
		"head_id": head_id,
		"torso_id": torso_id,
		"hair_id": hair_id,
		"hair_root_color": hair_root_color.to_html(true),
		"hair_tip_color": hair_tip_color.to_html(true),
		"hair_gradient_pos": hair_gradient_pos,
		"head_acc_id": head_acc_id,
		"head_acc_color_a": head_acc_color_a.to_html(true),
		"head_acc_color_b": head_acc_color_b.to_html(true),
		"face_acc_id": face_acc_id,
		"face_acc_color": face_acc_color.to_html(true),
		"eye_style_id": clampi(eye_style_id, 0, 5),
		"brow_style_id": clampi(brow_style_id, 0, 4),
		"nose_style_id": clampi(nose_style_id, 0, 4),
		"mouth_style_id": clampi(mouth_style_id, 0, 5),
		"eye_color": eye_color.to_html(true),
		"brow_color": brow_color.to_html(true),
		"eye_scale": eye_scale,
		"eye_pos_y": eye_pos_y,
		"eye_spacing": eye_spacing,
		"brow_scale": brow_scale,
		"brow_pos_y": brow_pos_y,
		"nose_scale": nose_scale,
		"nose_pos_y": nose_pos_y,
		"mouth_scale": mouth_scale,
		"mouth_pos_y": mouth_pos_y,
		"body_height": body_height,
		"body_weight": body_weight,
		"use_gk_gloves": use_gk_gloves,
		"glove_l_color": glove_l_color.to_html(true),
		"glove_r_color": glove_r_color.to_html(true),
		"sock_l_color": sock_l_color.to_html(true),
		"sock_r_color": sock_r_color.to_html(true),
		"show_kneepad_l": show_kneepad_l,
		"show_kneepad_r": show_kneepad_r,
		"show_wristband_l": show_wristband_l,
		"show_wristband_r": show_wristband_r,
		"cleat_id": cleat_id,
		"cleat_color": cleat_color.to_html(true),
		"jersey_number": clampi(jersey_number, 0, 99),
	}


static func from_dict(data: Dictionary) -> AtletaAppearanceData:
	var a: AtletaAppearanceData = AtletaAppearanceData.new()
	a.skin_color = _parse_color(data.get("skin_color"), a.skin_color)
	a.head_id = str(data.get("head_id", a.head_id))
	a.torso_id = str(data.get("torso_id", a.torso_id))
	a.hair_id = str(data.get("hair_id", a.hair_id))
	a.hair_root_color = _parse_color(data.get("hair_root_color"), a.hair_root_color)
	a.hair_tip_color = _parse_color(data.get("hair_tip_color"), a.hair_tip_color)
	a.hair_gradient_pos = clampf(float(data.get("hair_gradient_pos", a.hair_gradient_pos)), 0.0, 1.0)
	a.head_acc_id = str(data.get("head_acc_id", a.head_acc_id))
	a.head_acc_color_a = _parse_color(data.get("head_acc_color_a"), a.head_acc_color_a)
	a.head_acc_color_b = _parse_color(data.get("head_acc_color_b"), a.head_acc_color_b)
	a.face_acc_id = str(data.get("face_acc_id", a.face_acc_id))
	a.face_acc_color = _parse_color(data.get("face_acc_color"), a.face_acc_color)
	a.eye_style_id = clampi(int(data.get("eye_style_id", a.eye_style_id)), 0, 5)
	a.brow_style_id = clampi(int(data.get("brow_style_id", a.brow_style_id)), 0, 4)
	a.nose_style_id = clampi(int(data.get("nose_style_id", a.nose_style_id)), 0, 4)
	a.mouth_style_id = clampi(int(data.get("mouth_style_id", a.mouth_style_id)), 0, 5)
	a.eye_color = _parse_color(data.get("eye_color"), a.eye_color)
	a.brow_color = _parse_color(data.get("brow_color"), a.brow_color)
	a.eye_scale = clampf(float(data.get("eye_scale", a.eye_scale)), 0.65, 1.45)
	a.eye_pos_y = clampf(float(data.get("eye_pos_y", a.eye_pos_y)), -0.22, 0.22)
	a.eye_spacing = clampf(float(data.get("eye_spacing", a.eye_spacing)), -0.18, 0.22)
	a.brow_scale = clampf(float(data.get("brow_scale", a.brow_scale)), 0.65, 1.45)
	a.brow_pos_y = clampf(float(data.get("brow_pos_y", a.brow_pos_y)), -0.22, 0.22)
	a.nose_scale = clampf(float(data.get("nose_scale", a.nose_scale)), 0.55, 1.55)
	a.nose_pos_y = clampf(float(data.get("nose_pos_y", a.nose_pos_y)), -0.22, 0.22)
	a.mouth_scale = clampf(float(data.get("mouth_scale", a.mouth_scale)), 0.65, 1.45)
	a.mouth_pos_y = clampf(float(data.get("mouth_pos_y", a.mouth_pos_y)), -0.22, 0.22)
	a.body_height = clampf(float(data.get("body_height", a.body_height)), 0.85, 1.15)
	a.body_weight = clampf(float(data.get("body_weight", a.body_weight)), 0.82, 1.24)
	a.use_gk_gloves = bool(data.get("use_gk_gloves", a.use_gk_gloves))
	a.glove_l_color = _parse_color(data.get("glove_l_color"), a.glove_l_color)
	a.glove_r_color = _parse_color(data.get("glove_r_color"), a.glove_r_color)
	a.sock_l_color = _parse_color(data.get("sock_l_color"), a.sock_l_color)
	a.sock_r_color = _parse_color(data.get("sock_r_color"), a.sock_r_color)
	a.show_kneepad_l = bool(data.get("show_kneepad_l", a.show_kneepad_l))
	a.show_kneepad_r = bool(data.get("show_kneepad_r", a.show_kneepad_r))
	a.show_wristband_l = bool(data.get("show_wristband_l", a.show_wristband_l))
	a.show_wristband_r = bool(data.get("show_wristband_r", a.show_wristband_r))
	a.cleat_id = str(data.get("cleat_id", a.cleat_id))
	a.cleat_color = _parse_color(data.get("cleat_color"), a.cleat_color)
	a.jersey_number = clampi(int(data.get("jersey_number", a.jersey_number)), 0, 99)
	return a


func to_share_code() -> String:
	var json_str: String = JSON.stringify(to_dict())
	var b64: String = Marshalls.utf8_to_base64(json_str)
	return SHARE_PREFIX + b64


static func from_share_code(code: String) -> AtletaAppearanceData:
	var trimmed: String = code.strip_edges()
	if not trimmed.begins_with(SHARE_PREFIX):
		return null
	var b64: String = trimmed.substr(SHARE_PREFIX.length())
	var json_str: String = Marshalls.base64_to_utf8(b64)
	var parsed: Variant = JSON.parse_string(json_str)
	if parsed is Dictionary:
		return AtletaAppearanceData.from_dict(parsed as Dictionary)
	return null


func randomize_from_catalog(catalog: ModularPartCatalog, rng: RandomNumberGenerator = null) -> void:
	var gen: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		gen.randomize()

	var skin_palette: Array[Color] = [
		Color(0.98, 0.85, 0.74, 1.0),
		Color(0.95, 0.76, 0.61, 1.0),
		Color(0.86, 0.62, 0.44, 1.0),
		Color(0.68, 0.45, 0.30, 1.0),
		Color(0.47, 0.30, 0.20, 1.0),
	]
	var hair_palette: Array[Array] = [
		[Color(0.10, 0.08, 0.08, 1.0), Color(0.24, 0.20, 0.20, 1.0)],
		[Color(0.19, 0.09, 0.04, 1.0), Color(0.55, 0.31, 0.14, 1.0)],
		[Color(0.58, 0.40, 0.12, 1.0), Color(0.96, 0.82, 0.36, 1.0)],
		[Color(0.06, 0.45, 0.56, 1.0), Color(0.24, 0.86, 0.88, 1.0)],
		[Color(0.56, 0.12, 0.12, 1.0), Color(0.92, 0.36, 0.22, 1.0)],
		[Color(0.26, 0.14, 0.44, 1.0), Color(0.62, 0.38, 0.88, 1.0)],
	]
	var accent_palette: Array[Color] = [
		Color(0.96, 0.76, 0.12, 1.0),
		Color(0.95, 0.39, 0.07, 1.0),
		Color(0.78, 0.88, 0.14, 1.0),
		Color(0.95, 0.45, 0.45, 1.0),
		Color(0.16, 0.68, 0.94, 1.0),
		Color(0.16, 0.56, 0.34, 1.0),
		Color(0.20, 0.22, 0.26, 1.0),
		Color(0.96, 0.97, 0.98, 1.0),
	]

	skin_color = skin_palette[gen.randi() % skin_palette.size()]
	var hp: Array = hair_palette[gen.randi() % hair_palette.size()]
	hair_root_color = hp[0] as Color
	hair_tip_color = hp[1] as Color
	hair_gradient_pos = gen.randf_range(0.32, 0.68)

	var heads: Array[String] = catalog.get_part_ids("head")
	if not heads.is_empty():
		head_id = heads[gen.randi() % heads.size()]
	var torsos: Array[String] = catalog.get_part_ids("torso")
	if not torsos.is_empty():
		torso_id = torsos[gen.randi() % torsos.size()]
	var hairs: Array[String] = catalog.get_part_ids("hair")
	if not hairs.is_empty():
		hair_id = hairs[gen.randi() % hairs.size()]
	var head_accs: Array[String] = catalog.get_part_ids("head_acc")
	if not head_accs.is_empty():
		head_acc_id = head_accs[gen.randi() % head_accs.size()]
	var face_accs: Array[String] = catalog.get_part_ids("face_acc")
	if not face_accs.is_empty():
		face_acc_id = face_accs[gen.randi() % face_accs.size()]
	var cleats: Array[String] = catalog.get_part_ids("cleat")
	if not cleats.is_empty():
		cleat_id = cleats[gen.randi() % cleats.size()]

	head_acc_color_a = accent_palette[gen.randi() % accent_palette.size()]
	head_acc_color_b = accent_palette[gen.randi() % accent_palette.size()]
	face_acc_color = accent_palette[gen.randi() % accent_palette.size()]
	glove_l_color = accent_palette[gen.randi() % accent_palette.size()]
	glove_r_color = accent_palette[gen.randi() % accent_palette.size()]
	sock_l_color = accent_palette[gen.randi() % accent_palette.size()]
	sock_r_color = accent_palette[gen.randi() % accent_palette.size()]
	cleat_color = accent_palette[gen.randi() % accent_palette.size()]

	eye_style_id = gen.randi() % 4
	brow_style_id = gen.randi() % 4
	mouth_style_id = gen.randi() % 4

	show_kneepad_l = gen.randf() < 0.45
	show_kneepad_r = gen.randf() < 0.45
	show_wristband_l = gen.randf() < 0.45
	show_wristband_r = gen.randf() < 0.45
	jersey_number = gen.randi_range(1, 99)


static func _parse_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	if raw is String:
		return Color.from_string(raw as String, fallback)
	return fallback
