class_name AthleteAppearance
extends RefCounted

## Data schema, palettes, normalization, and 6 stylized default archetypes
## (modeled after the Projeto Tabletop Soccer miniature reference).

const HAIR_STYLES: Array[String] = [
	"bob",
	"spiky",
	"short_tufts",
	"afro",
	"mohawk",
	"ponytail",
]

const HEAD_ACCESSORIES: Array[String] = [
	"none",
	"headband",
	"headband_knot",
	"cap_back",
	"visor",
]

const FACE_ACCESSORIES: Array[String] = [
	"none",
	"sport_goggles",
	"sunglasses",
]

const FACE_STYLES: Array[String] = [
	"Clássico (Redondo)",
	"Determinado (Sobrancelha Forte)",
	"Alegre (Sorriso Aberto)",
	"Expressivo (Cílios)",
]

const BANDAGE_MODES: Array[String] = [
	"Nenhum",
	"Nariz",
	"Bochecha Esq.",
	"Bochecha Dir.",
]

const SKIN_PALETTE: Array[Color] = [
	Color(0.98, 0.86, 0.75, 1.0),
	Color(0.96, 0.80, 0.67, 1.0),
	Color(0.86, 0.61, 0.40, 1.0),
	Color(0.76, 0.52, 0.35, 1.0),
	Color(0.62, 0.41, 0.27, 1.0),
	Color(0.45, 0.29, 0.19, 1.0),
]

const COLOR_KEYS: Array[String] = [
	"skin_color",
	"hair_base_color",
	"hair_tip_color",
	"head_accessory_color",
	"face_accessory_color",
	"face_lens_color",
	"knee_pad_color",
	"wristband_color",
	"left_sock_color",
	"right_sock_color",
	"left_glove_color",
	"right_glove_color",
	"left_sleeve_override",
	"right_sleeve_override",
	"number_color",
]

const VEC3_KEYS: Array[String] = [
	"head_acc_offset",
	"head_acc_rot_deg",
	"head_acc_scale",
	"face_acc_offset",
	"face_acc_rot_deg",
	"face_acc_scale",
]


static func get_default_archetype(slot_index: int, is_gk: bool) -> Dictionary:
	# 6 distinct archetypes matching the reference image line-up
	if is_gk or slot_index == 0:
		return {
			"jersey_number": 1,
			"skin_color": Color(0.96, 0.80, 0.67, 1.0),
			"face_style": 2,
			"show_blush": true,
			"bandage_mode": 0,
			"hair_style": "short_tufts",
			"hair_base_color": Color(0.42, 0.25, 0.14, 1.0),
			"hair_tip_color": Color(0.60, 0.38, 0.20, 1.0),
			"hair_grad_height": 0.10,
			"hair_grad_softness": 0.10,
			"head_accessory": "cap_back",
			"head_accessory_color": Color(0.76, 0.88, 0.16, 1.0),
			"head_acc_offset": Vector3.ZERO,
			"head_acc_rot_deg": Vector3.ZERO,
			"head_acc_scale": Vector3.ONE,
			"face_accessory": "sport_goggles",
			"face_accessory_color": Color(0.16, 0.24, 0.20, 1.0),
			"face_lens_color": Color(0.95, 0.44, 0.08, 1.0),
			"face_acc_offset": Vector3(0.0, 0.11, 0.0),
			"face_acc_rot_deg": Vector3(0.0, 0.0, -8.0),
			"face_acc_scale": Vector3.ONE,
			"left_knee_pad": true,
			"right_knee_pad": false,
			"knee_pad_color": Color(0.14, 0.15, 0.18, 1.0),
			"left_wristband": false,
			"right_wristband": false,
			"wristband_color": Color(0.96, 0.97, 0.98, 1.0),
			"left_sock_color": Color(0.0, 0.0, 0.0, 0.0),
			"right_sock_color": Color(0.0, 0.0, 0.0, 0.0),
			"left_glove_color": Color(0.96, 0.44, 0.10, 1.0),
			"right_glove_color": Color(0.98, 0.86, 0.14, 1.0),
		}

	match slot_index % 6:
		1: # #4 — spiky hair + yellow headband with knot + sunglasses + cheek bandage
			return {
				"jersey_number": 4,
				"skin_color": Color(0.86, 0.61, 0.40, 1.0),
				"face_style": 1,
				"show_blush": false,
				"bandage_mode": 2,
				"hair_style": "spiky",
				"hair_base_color": Color(0.16, 0.12, 0.10, 1.0),
				"hair_tip_color": Color(0.32, 0.23, 0.18, 1.0),
				"hair_grad_height": 0.15,
				"hair_grad_softness": 0.08,
				"head_accessory": "headband_knot",
				"head_accessory_color": Color(0.98, 0.82, 0.16, 1.0),
				"head_acc_offset": Vector3.ZERO,
				"head_acc_rot_deg": Vector3.ZERO,
				"head_acc_scale": Vector3.ONE,
				"face_accessory": "sunglasses",
				"face_accessory_color": Color(0.98, 0.82, 0.16, 1.0),
				"face_lens_color": Color(0.38, 0.30, 0.12, 1.0),
				"face_acc_offset": Vector3(0.0, 0.10, 0.0),
				"face_acc_rot_deg": Vector3(0.0, 0.0, -10.0),
				"face_acc_scale": Vector3.ONE,
				"left_knee_pad": false,
				"right_knee_pad": false,
				"knee_pad_color": Color(0.14, 0.15, 0.18, 1.0),
				"left_wristband": true,
				"right_wristband": false,
				"wristband_color": Color(0.98, 0.82, 0.16, 1.0),
				"left_sock_color": Color(0.0, 0.0, 0.0, 0.0),
				"right_sock_color": Color(0.0, 0.0, 0.0, 0.0),
			}
		2: # #8 — cyan afro with gradient + coral visor + white wristband
			return {
				"jersey_number": 8,
				"skin_color": Color(0.68, 0.46, 0.32, 1.0),
				"face_style": 3,
				"show_blush": true,
				"bandage_mode": 0,
				"hair_style": "afro",
				"hair_base_color": Color(0.12, 0.62, 0.72, 1.0),
				"hair_tip_color": Color(0.28, 0.88, 0.90, 1.0),
				"hair_grad_height": 0.12,
				"hair_grad_softness": 0.14,
				"head_accessory": "visor",
				"head_accessory_color": Color(0.98, 0.50, 0.48, 1.0),
				"head_acc_offset": Vector3.ZERO,
				"head_acc_rot_deg": Vector3.ZERO,
				"head_acc_scale": Vector3.ONE,
				"face_accessory": "none",
				"face_accessory_color": Color(0.18, 0.22, 0.24, 1.0),
				"face_lens_color": Color(0.95, 0.46, 0.10, 1.0),
				"face_acc_offset": Vector3.ZERO,
				"face_acc_rot_deg": Vector3.ZERO,
				"face_acc_scale": Vector3.ONE,
				"left_knee_pad": false,
				"right_knee_pad": false,
				"knee_pad_color": Color(0.14, 0.15, 0.18, 1.0),
				"left_wristband": true,
				"right_wristband": false,
				"wristband_color": Color(0.96, 0.97, 0.98, 1.0),
				"left_sock_color": Color(0.0, 0.0, 0.0, 0.0),
				"right_sock_color": Color(0.0, 0.0, 0.0, 0.0),
			}
		3: # #6 — blocky mohawk + right knee pad + right wristband
			return {
				"jersey_number": 6,
				"skin_color": Color(0.78, 0.55, 0.38, 1.0),
				"face_style": 1,
				"show_blush": false,
				"bandage_mode": 0,
				"hair_style": "mohawk",
				"hair_base_color": Color(0.15, 0.14, 0.18, 1.0),
				"hair_tip_color": Color(0.95, 0.66, 0.18, 1.0),
				"hair_grad_height": 0.16,
				"hair_grad_softness": 0.06,
				"head_accessory": "none",
				"head_accessory_color": Color(0.96, 0.97, 0.98, 1.0),
				"head_acc_offset": Vector3.ZERO,
				"head_acc_rot_deg": Vector3.ZERO,
				"head_acc_scale": Vector3.ONE,
				"face_accessory": "none",
				"face_accessory_color": Color(0.18, 0.22, 0.24, 1.0),
				"face_lens_color": Color(0.95, 0.46, 0.10, 1.0),
				"face_acc_offset": Vector3.ZERO,
				"face_acc_rot_deg": Vector3.ZERO,
				"face_acc_scale": Vector3.ONE,
				"left_knee_pad": false,
				"right_knee_pad": true,
				"knee_pad_color": Color(0.14, 0.15, 0.18, 1.0),
				"left_wristband": false,
				"right_wristband": true,
				"wristband_color": Color(0.96, 0.97, 0.98, 1.0),
				"left_sock_color": Color(0.0, 0.0, 0.0, 0.0),
				"right_sock_color": Color(0.0, 0.0, 0.0, 0.0),
			}
		4: # #10 — brown bob + yellow headband + nose bandage + left knee pad + left wristband
			return {
				"jersey_number": 10,
				"skin_color": Color(0.96, 0.81, 0.68, 1.0),
				"face_style": 0,
				"show_blush": false,
				"bandage_mode": 1,
				"hair_style": "bob",
				"hair_base_color": Color(0.36, 0.21, 0.12, 1.0),
				"hair_tip_color": Color(0.56, 0.34, 0.19, 1.0),
				"hair_grad_height": 0.12,
				"hair_grad_softness": 0.10,
				"head_accessory": "headband",
				"head_accessory_color": Color(0.98, 0.80, 0.16, 1.0),
				"head_acc_offset": Vector3.ZERO,
				"head_acc_rot_deg": Vector3.ZERO,
				"head_acc_scale": Vector3.ONE,
				"face_accessory": "none",
				"face_accessory_color": Color(0.18, 0.22, 0.24, 1.0),
				"face_lens_color": Color(0.95, 0.46, 0.10, 1.0),
				"face_acc_offset": Vector3.ZERO,
				"face_acc_rot_deg": Vector3.ZERO,
				"face_acc_scale": Vector3.ONE,
				"left_knee_pad": true,
				"right_knee_pad": false,
				"knee_pad_color": Color(0.14, 0.15, 0.18, 1.0),
				"left_wristband": true,
				"right_wristband": false,
				"wristband_color": Color(0.96, 0.97, 0.98, 1.0),
				"left_sock_color": Color(0.0, 0.0, 0.0, 0.0),
				"right_sock_color": Color(0.0, 0.0, 0.0, 0.0),
			}
		_: # #9 — ponytail with red/orange gradient + white headband + right cheek bandage
			return {
				"jersey_number": 9,
				"skin_color": Color(0.92, 0.74, 0.58, 1.0),
				"face_style": 2,
				"show_blush": true,
				"bandage_mode": 3,
				"hair_style": "ponytail",
				"hair_base_color": Color(0.84, 0.24, 0.22, 1.0),
				"hair_tip_color": Color(0.98, 0.60, 0.22, 1.0),
				"hair_grad_height": 0.14,
				"hair_grad_softness": 0.09,
				"head_accessory": "headband",
				"head_accessory_color": Color(0.96, 0.97, 0.98, 1.0),
				"head_acc_offset": Vector3.ZERO,
				"head_acc_rot_deg": Vector3.ZERO,
				"head_acc_scale": Vector3.ONE,
				"face_accessory": "none",
				"face_accessory_color": Color(0.18, 0.22, 0.24, 1.0),
				"face_lens_color": Color(0.95, 0.46, 0.10, 1.0),
				"face_acc_offset": Vector3.ZERO,
				"face_acc_rot_deg": Vector3.ZERO,
				"face_acc_scale": Vector3.ONE,
				"left_knee_pad": false,
				"right_knee_pad": true,
				"knee_pad_color": Color(0.14, 0.15, 0.18, 1.0),
				"left_wristband": false,
				"right_wristband": true,
				"wristband_color": Color(0.96, 0.97, 0.98, 1.0),
				"left_sock_color": Color(0.0, 0.0, 0.0, 0.0),
				"right_sock_color": Color(0.0, 0.0, 0.0, 0.0),
			}


static func resolve_appearance(raw: Dictionary, slot_index: int, is_gk: bool) -> Dictionary:
	var result: Dictionary = get_default_archetype(slot_index, is_gk)
	for key_var: Variant in raw.keys():
		var key: String = str(key_var)
		var val: Variant = raw[key_var]
		if COLOR_KEYS.has(key):
			result[key] = _to_color(val, result.get(key, Color(0.0, 0.0, 0.0, 0.0)) as Color)
		elif VEC3_KEYS.has(key):
			result[key] = _to_vec3(val, result.get(key, Vector3.ZERO) as Vector3)
		else:
			result[key] = val

	result["jersey_number"] = clampi(int(result.get("jersey_number", 10)), 0, 99)
	result["face_style"] = clampi(int(result.get("face_style", 0)), 0, FACE_STYLES.size() - 1)
	result["bandage_mode"] = clampi(int(result.get("bandage_mode", 0)), 0, BANDAGE_MODES.size() - 1)
	result["hair_grad_height"] = clampf(float(result.get("hair_grad_height", 0.12)), -0.35, 0.50)
	result["hair_grad_softness"] = clampf(float(result.get("hair_grad_softness", 0.10)), 0.005, 0.35)

	var h_style: String = str(result.get("hair_style", "bob"))
	if not HAIR_STYLES.has(h_style):
		result["hair_style"] = "bob"
	var h_acc: String = str(result.get("head_accessory", "none"))
	if not HEAD_ACCESSORIES.has(h_acc):
		result["head_accessory"] = "none"
	var f_acc: String = str(result.get("face_accessory", "none"))
	if not FACE_ACCESSORIES.has(f_acc):
		result["face_accessory"] = "none"
	return result


static func _to_color(val: Variant, fallback: Color) -> Color:
	if val is Color:
		return val as Color
	if val is String:
		return Color.html(str(val))
	if val is Array:
		var arr: Array = val as Array
		if arr.size() >= 4:
			return Color(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))
		if arr.size() == 3:
			return Color(float(arr[0]), float(arr[1]), float(arr[2]), 1.0)
	return fallback


static func _to_vec3(val: Variant, fallback: Vector3) -> Vector3:
	if val is Vector3:
		return val as Vector3
	if val is Array:
		var arr: Array = val as Array
		if arr.size() >= 3:
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback
