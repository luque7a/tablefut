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

# Full modular Blender .glb catalog IDs (res://assets/modular/)
const MODULAR_HEAD_SHAPES: Array[String] = [
	"head_oval",
	"head_round",
	"head_square",
	"head_long",
	"head_wide",
	"head_pointed",
]

const HEAD_SHAPE_LABELS: Dictionary = {
	"head_oval": "Oval (Clássica)",
	"head_round": "Redonda",
	"head_square": "Quadrada (Maxilar Forte)",
	"head_long": "Alongada (Esguia)",
	"head_wide": "Larga (Bochechuda)",
	"head_pointed": "Queixo Pontudo (V)",
}

const MODULAR_HAIR_STYLES: Array[String] = [
	"none",
	"hair_fringe",
	"hair_spiky",
	"hair_afro_curly",
	"hair_mohawk",
	"hair_pompadour",
	"hair_ponytail",
	"hair_topknot",
	"hair_buzz",
	"hair_parted_mid",
	"hair_twin_buns",
	"hair_dreads_block",
	"hair_swept_back",
]

const MODULAR_TORSO_STYLES: Array[String] = [
	"torso_short_sleeve",
	"torso_long_sleeve",
	"torso_collar_polo",
	"torso_sleeveless",
]

const MODULAR_HEAD_ACCESSORIES: Array[String] = [
	"none",
	"acc_headband_clean",
	"acc_headband_knot",
	"acc_cap_forward",
	"acc_cap_backward",
	"acc_visor",
	"acc_beanie",
	"acc_bandana",
]

const MODULAR_FACE_ACCESSORIES: Array[String] = [
	"none",
	"face_goggles_up",
	"face_glasses_sport",
	"face_visor_shades",
	"face_nose_tape",
	"face_cheek_tape",
]

const MODULAR_CLEAT_STYLES: Array[String] = [
	"cleat_classic",
	"cleat_hightop",
	"cleat_street",
]

const HAIR_LABELS: Dictionary = {
	"none": "Careca / Sem Cabelo",
	"hair_fringe": "Franja Clássica",
	"hair_spiky": "Espetado",
	"hair_afro_curly": "Afro / Cachos",
	"hair_mohawk": "Moicano",
	"hair_pompadour": "Topete (Pompadour)",
	"hair_ponytail": "Rabo de Cavalo",
	"hair_topknot": "Coque Samurai",
	"hair_buzz": "Raspado (Buzz)",
	"hair_parted_mid": "Repartido Médio",
	"hair_twin_buns": "Coques Duplos",
	"hair_dreads_block": "Dreads Blocados",
	"hair_swept_back": "Penteado p/ Trás",
}

const TORSO_LABELS: Dictionary = {
	"torso_short_sleeve": "Manga Curta",
	"torso_long_sleeve": "Manga Longa",
	"torso_collar_polo": "Gola Polo",
	"torso_sleeveless": "Regata / Colete",
}

const HEAD_ACC_LABELS: Dictionary = {
	"none": "Nenhum",
	"acc_headband_clean": "Faixa Lisa",
	"acc_headband_knot": "Faixa com Nó",
	"acc_cap_forward": "Boné (Frente)",
	"acc_cap_backward": "Boné (Trás)",
	"acc_visor": "Viseira Esportiva",
	"acc_beanie": "Touca (Beanie)",
	"acc_bandana": "Bandana",
}

const FACE_ACC_LABELS: Dictionary = {
	"none": "Nenhum",
	"face_goggles_up": "Óculos na Testa",
	"face_glasses_sport": "Óculos Esportivo",
	"face_visor_shades": "Visor Arcade",
	"face_nose_tape": "Esparadrapo Nariz",
	"face_cheek_tape": "Curativo Bochecha",
}

const CLEAT_LABELS: Dictionary = {
	"cleat_classic": "Chuteira Clássica",
	"cleat_hightop": "Cano Alto",
	"cleat_street": "Street / Futsal",
}

const FACE_STYLES: Array[String] = [
	"Clássico (Redondo)",
	"Determinado (Sobrancelha Forte)",
	"Alegre (Sorriso Aberto)",
	"Expressivo (Cílios)",
]

const EYE_STYLES: Array[String] = [
	"Competitivo (Anime)",
	"Clássico (Redondo)",
	"Focado (Fino)",
	"Expressivo (Grande)",
	"Sorridente (Arco)",
	"Sério (Meia-Pálpebra)",
]

const BROW_STYLES: Array[String] = [
	"Firme (Angulada)",
	"Neutra (Reta)",
	"Curvada (Alegre)",
	"Grossa (Determinada)",
	"Fina (Leve)",
]

const NOSE_STYLES: Array[String] = [
	"Clássico em L",
	"Triângulo",
	"Botão Sutil",
	"Traço Reto",
	"Sem Nariz",
]

const MOUTH_STYLES: Array[String] = [
	"Reta (Séria)",
	"Sorriso Leve",
	"Sorriso Aberto",
	"Sorridente (Dentes)",
	"Determinada (Canto)",
	"Surpresa (O)",
]

const FACE_FLOAT_KEYS: Array[String] = [
	"eye_scale",
	"eye_pos_y",
	"eye_spacing",
	"brow_scale",
	"brow_pos_y",
	"nose_scale",
	"nose_pos_y",
	"mouth_scale",
	"mouth_pos_y",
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
	"cleat_color",
	"head_accessory_color_b",
	"eye_color",
	"brow_color",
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
			"head_shape": "head_round",
			"face_style": 2,
			"show_blush": false,
			"bandage_mode": 0,
			"hair_style": "short_tufts",
			"hair_base_color": Color(0.42, 0.25, 0.14, 1.0),
			"hair_tip_color": Color(0.60, 0.38, 0.20, 1.0),
			"hair_grad_height": 0.10,
			"hair_grad_softness": 0.10,
			"head_accessory": "cap_back",
			"head_accessory_color": Color(0.76, 0.88, 0.16, 1.0),
			"head_accessory_color_b": Color(0.95, 0.96, 0.98, 1.0),
			"torso_style": "torso_long_sleeve",
			"cleat_style": "cleat_classic",
			"cleat_color": Color(0.20, 0.22, 0.28, 1.0),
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
				"head_shape": "head_square",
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
				"head_shape": "head_oval",
				"face_style": 3,
				"show_blush": false,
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
				"head_shape": "head_pointed",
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
				"head_shape": "head_long",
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
				"head_shape": "head_wide",
				"face_style": 2,
				"show_blush": false,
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
	# Default distinct separated face identity per slot (used if raw omits explicit keys)
	var default_face: Dictionary = _default_face_for_slot(slot_index, is_gk)
	for fk_var: Variant in default_face.keys():
		var fk: String = str(fk_var)
		if not result.has(fk):
			result[fk] = default_face[fk]

	# Legacy preset fallback: map face_style (0..3) when explicit eye/brow/mouth absent
	var has_explicit_face: bool = (
		raw.has("eye_style") or raw.has("brow_style") or raw.has("nose_style") or raw.has("mouth_style")
	)
	for key_var: Variant in raw.keys():
		var key: String = str(key_var)
		var val: Variant = raw[key_var]
		if COLOR_KEYS.has(key):
			result[key] = _to_color(val, result.get(key, Color(0.0, 0.0, 0.0, 0.0)) as Color)
		elif VEC3_KEYS.has(key):
			result[key] = _to_vec3(val, result.get(key, Vector3.ZERO) as Vector3)
		else:
			result[key] = val

	if not has_explicit_face and raw.has("face_style"):
		var fs: int = clampi(int(raw["face_style"]), 0, FACE_STYLES.size() - 1)
		match fs:
			1:
				result["eye_style"] = 0
				result["brow_style"] = 0
				result["nose_style"] = 0
				result["mouth_style"] = 0
			2:
				result["eye_style"] = 1
				result["brow_style"] = 2
				result["nose_style"] = 1
				result["mouth_style"] = 2
			3:
				result["eye_style"] = 3
				result["brow_style"] = 4
				result["nose_style"] = 1
				result["mouth_style"] = 1
			_:
				result["eye_style"] = 1
				result["brow_style"] = 1
				result["nose_style"] = 0
				result["mouth_style"] = 1

	result["jersey_number"] = clampi(int(result.get("jersey_number", 10)), 0, 99)
	result["face_style"] = clampi(int(result.get("face_style", 0)), 0, FACE_STYLES.size() - 1)
	result["eye_style"] = clampi(int(result.get("eye_style", 0)), 0, EYE_STYLES.size() - 1)
	result["brow_style"] = clampi(int(result.get("brow_style", 0)), 0, BROW_STYLES.size() - 1)
	result["nose_style"] = clampi(int(result.get("nose_style", 0)), 0, NOSE_STYLES.size() - 1)
	result["mouth_style"] = clampi(int(result.get("mouth_style", 0)), 0, MOUTH_STYLES.size() - 1)
	result["eye_color"] = _to_color(result.get("eye_color", Color(0.14, 0.13, 0.44, 1.0)), Color(0.14, 0.13, 0.44, 1.0))
	result["brow_color"] = _to_color(result.get("brow_color", Color(0.06, 0.05, 0.06, 1.0)), Color(0.06, 0.05, 0.06, 1.0))
	result["eye_scale"] = clampf(float(result.get("eye_scale", 1.0)), 0.65, 1.45)
	result["eye_pos_y"] = clampf(float(result.get("eye_pos_y", 0.0)), -0.22, 0.22)
	result["eye_spacing"] = clampf(float(result.get("eye_spacing", 0.0)), -0.18, 0.22)
	result["brow_scale"] = clampf(float(result.get("brow_scale", 1.0)), 0.65, 1.45)
	result["brow_pos_y"] = clampf(float(result.get("brow_pos_y", 0.0)), -0.22, 0.22)
	result["nose_scale"] = clampf(float(result.get("nose_scale", 1.0)), 0.55, 1.55)
	result["nose_pos_y"] = clampf(float(result.get("nose_pos_y", 0.0)), -0.22, 0.22)
	result["mouth_scale"] = clampf(float(result.get("mouth_scale", 1.0)), 0.65, 1.45)
	result["mouth_pos_y"] = clampf(float(result.get("mouth_pos_y", 0.0)), -0.22, 0.22)
	result["body_height"] = clampf(float(result.get("body_height", 1.0)), 0.85, 1.15)
	result["body_weight"] = clampf(float(result.get("body_weight", 1.0)), 0.82, 1.24)
	result["bandage_mode"] = clampi(int(result.get("bandage_mode", 0)), 0, BANDAGE_MODES.size() - 1)
	result["hair_grad_height"] = clampf(float(result.get("hair_grad_height", 0.12)), -0.35, 0.50)
	result["hair_grad_softness"] = clampf(float(result.get("hair_grad_softness", 0.10)), 0.005, 0.35)

	var h_style: String = str(result.get("hair_style", "bob"))
	if not HAIR_STYLES.has(h_style) and not MODULAR_HAIR_STYLES.has(h_style):
		result["hair_style"] = "bob"
	var h_acc: String = str(result.get("head_accessory", "none"))
	if not HEAD_ACCESSORIES.has(h_acc) and not MODULAR_HEAD_ACCESSORIES.has(h_acc):
		result["head_accessory"] = "none"
	var f_acc: String = str(result.get("face_accessory", "none"))
	if not FACE_ACCESSORIES.has(f_acc) and not MODULAR_FACE_ACCESSORIES.has(f_acc):
		result["face_accessory"] = "none"
	# Legacy presets (non-empty dict without head_shape) default to head_oval.
	# Fresh empty dicts keep each slot archetype's varied head shape.
	if not raw.is_empty() and not raw.has("head_shape"):
		result["head_shape"] = "head_oval"
	result["head_shape"] = resolve_modular_head_id(str(result.get("head_shape", "head_oval")))
	result["torso_style"] = resolve_modular_torso_id(str(result.get("torso_style", "")), is_gk)
	result["cleat_style"] = resolve_modular_cleat_id(str(result.get("cleat_style", "")))
	if not result.has("cleat_color"):
		result["cleat_color"] = Color(0.20, 0.22, 0.28, 1.0)
	if not result.has("head_accessory_color_b"):
		result["head_accessory_color_b"] = Color(0.95, 0.96, 0.98, 1.0)
	return result


static func resolve_modular_head_id(raw_id: String) -> String:
	return raw_id if MODULAR_HEAD_SHAPES.has(raw_id) else "head_oval"


static func resolve_modular_hair_id(raw_id: String) -> String:
	match raw_id:
		"none", "":
			return "none"
		"bob", "short_tufts":
			return "hair_fringe"
		"spiky":
			return "hair_spiky"
		"afro":
			return "hair_afro_curly"
		"mohawk":
			return "hair_mohawk"
		"ponytail":
			return "hair_ponytail"
		_:
			return raw_id if MODULAR_HAIR_STYLES.has(raw_id) else "hair_fringe"


static func resolve_modular_head_acc_id(raw_id: String) -> String:
	match raw_id:
		"none", "":
			return "none"
		"headband":
			return "acc_headband_clean"
		"headband_knot":
			return "acc_headband_knot"
		"cap_back":
			return "acc_cap_backward"
		"visor":
			return "acc_visor"
		_:
			return raw_id if MODULAR_HEAD_ACCESSORIES.has(raw_id) else "none"


static func resolve_modular_face_acc_id(raw_id: String) -> String:
	match raw_id:
		"none", "":
			return "none"
		"sport_goggles":
			return "face_goggles_up"
		"sunglasses":
			return "face_glasses_sport"
		_:
			return raw_id if MODULAR_FACE_ACCESSORIES.has(raw_id) else "none"


static func resolve_modular_torso_id(raw_id: String, is_gk: bool) -> String:
	if MODULAR_TORSO_STYLES.has(raw_id):
		return raw_id
	return "torso_long_sleeve" if is_gk else "torso_short_sleeve"


static func resolve_modular_cleat_id(raw_id: String) -> String:
	if MODULAR_CLEAT_STYLES.has(raw_id):
		return raw_id
	return "cleat_classic"


static func _default_face_for_slot(slot_index: int, is_gk: bool) -> Dictionary:
	var base: Dictionary = {
		"eye_scale": 1.0,
		"eye_pos_y": 0.0,
		"eye_spacing": 0.0,
		"brow_scale": 1.0,
		"brow_pos_y": 0.0,
		"nose_scale": 1.0,
		"nose_pos_y": 0.0,
		"mouth_scale": 1.0,
		"mouth_pos_y": 0.0,
		"brow_color": Color(0.06, 0.05, 0.06, 1.0),
	}
	if is_gk or slot_index == 0:
		base["eye_style"] = 1
		base["brow_style"] = 2
		base["nose_style"] = 0
		base["mouth_style"] = 2
		base["eye_color"] = Color(0.14, 0.38, 0.22, 1.0)
	else:
		match slot_index % 6:
			1:
				base["eye_style"] = 0
				base["brow_style"] = 3
				base["nose_style"] = 0
				base["mouth_style"] = 4
				base["eye_color"] = Color(0.14, 0.13, 0.44, 1.0)
			2:
				base["eye_style"] = 3
				base["brow_style"] = 4
				base["nose_style"] = 1
				base["mouth_style"] = 1
				base["eye_color"] = Color(0.12, 0.48, 0.62, 1.0)
			3:
				base["eye_style"] = 5
				base["brow_style"] = 0
				base["nose_style"] = 1
				base["mouth_style"] = 0
				base["eye_color"] = Color(0.28, 0.16, 0.12, 1.0)
			4:
				base["eye_style"] = 2
				base["brow_style"] = 1
				base["nose_style"] = 3
				base["mouth_style"] = 3
				base["eye_color"] = Color(0.18, 0.28, 0.56, 1.0)
			_:
				base["eye_style"] = 4
				base["brow_style"] = 2
				base["nose_style"] = 0
				base["mouth_style"] = 2
				base["eye_color"] = Color(0.46, 0.14, 0.16, 1.0)
	return base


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
