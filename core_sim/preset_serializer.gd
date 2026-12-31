class_name PresetSerializer
extends RefCounted

## Pure GDScript JSON & shareable-code serializer, default generator, and
## side-mirroring utility for TeamPreset (GDD v1.7 Sections 6.1-6.4, 7.1).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")

const SCHEMA_VERSION: int = 1
const SHARE_CODE_PREFIX: String = "TTS1:"
const MAX_PRESET_SLOTS: int = 3

const BADGE_IDS: Array[String] = [
	"shield_classic",
	"crest_stripes",
	"diamond_star",
	"crown_fc",
	"hex_tactical",
	"roundel",
	"winged_crest",
	"star_spangled",
	"chevron_shield",
	"default",
]

const UNIFORM_PATTERNS: Array[String] = [
	"solid",
	"vertical_stripes",
	"horizontal_hoops",
	"diagonal_sash",
	"halves",
	"chest_band",
	"chevron",
	"raglan_sleeves",
]

const ERR_EMPTY_CODE: String = "ERR_EMPTY_CODE"
const ERR_INVALID_PREFIX: String = "ERR_INVALID_PREFIX"
const ERR_INVALID_BASE64: String = "ERR_INVALID_BASE64"
const ERR_INVALID_JSON: String = "ERR_INVALID_JSON"
const ERR_UNSUPPORTED_SCHEMA: String = "ERR_UNSUPPORTED_SCHEMA"
const ERR_INVALID_PRESET_DATA: String = "ERR_INVALID_PRESET_DATA"


static func create_default_preset(
	preset_name: String = "Preset 1",
	team_side: int = SimConstantsScript.TeamSide.LEFT
) -> TeamPresetScript:
	var preset: TeamPresetScript = TeamPresetScript.new()
	preset.preset_name = preset_name
	preset.club_name = "Tabletop FC"
	preset.primary_color = Color(0.15, 0.45, 0.90, 1.0)
	preset.secondary_color = Color(0.95, 0.95, 0.95, 1.0)
	preset.badge_id = "shield_classic"
	preset.uniform_pattern = "solid"
	preset.team_side = SimConstantsScript.TeamSide.LEFT
	preset.corner_defense_corner = SimConstantsScript.CORNER_TOP_LEFT

	var ko: Array[Vector2i] = [
		Vector2i(0, 6),
		Vector2i(3, 3),
		Vector2i(3, 9),
		Vector2i(6, 6),
		Vector2i(9, 4),
		Vector2i(9, 8),
	]
	var ko_atk: Array[Vector2i] = [
		Vector2i(0, 6),
		Vector2i(3, 3),
		Vector2i(3, 9),
		Vector2i(6, 6),
		Vector2i(9, 4),
		Vector2i(11, 6),
	]
	var ko_def: Array[Vector2i] = [
		Vector2i(0, 6),
		Vector2i(3, 3),
		Vector2i(3, 9),
		Vector2i(6, 6),
		Vector2i(8, 4),
		Vector2i(8, 8),
	]
	var ca: Array[Vector2i] = [
		Vector2i(1, 6),
		Vector2i(22, 0),
		Vector2i(20, 4),
		Vector2i(20, 6),
		Vector2i(20, 8),
		Vector2i(18, 6),
	]
	var cd: Array[Vector2i] = [
		Vector2i(0, 6),
		Vector2i(2, 2),
		Vector2i(3, 0),
		Vector2i(3, 4),
		Vector2i(4, 6),
		Vector2i(6, 5),
	]
	var names: Array[String] = [
		"Goleiro",
		"Zagueiro",
		"Lateral",
		"Volante",
		"Meia",
		"Atacante",
	]

	for i: int in range(SimConstantsScript.TEAM_SIZE):
		var p: PlayerPresetScript = PlayerPresetScript.new()
		p.player_name = names[i]
		p.role = SimConstantsScript.PlayerRole.GOALKEEPER if i == 0 else SimConstantsScript.PlayerRole.OUTFIELD
		if i == 0:
			# Cost: 8 + 12 + 12 + 8 + 6 + 4 = 50 pts
			p.mov = 8
			p.alc = 10
			p.fir = 10
			p.pas = 8
			p.pot = 6
			p.fis = 4
		else:
			# Cost: 12 + 12 + 8 + 6 + 4 + 3 + 3 = 48 pts each -> 5*48 + 50 = 290 <= 310 pts
			p.mov = 10
			p.pas = 10
			p.pot = 8
			p.fis = 6
			p.fin = 4
			p.dri = 3
			p.def = 3
		p.kickoff_position = ko[i]
		p.kickoff_attack_position = ko_atk[i]
		p.kickoff_defense_position = ko_def[i]
		p.corner_attack_position = ca[i]
		p.corner_defense_position = cd[i]
		preset.players.append(p)

	if team_side == SimConstantsScript.TeamSide.RIGHT:
		return mirror_preset_to_side(preset, SimConstantsScript.TeamSide.RIGHT)
	return preset


static func mirror_preset_to_side(
	preset: TeamPresetScript,
	target_side: int
) -> TeamPresetScript:
	if preset == null:
		return null
	var copy: TeamPresetScript = preset.duplicate_preset() as TeamPresetScript
	if copy.team_side == target_side:
		return copy

	var max_x: int = SimConstantsScript.GRID_MAX_X
	var eff_corner: Vector2i = copy.get_effective_defensive_corner()
	copy.corner_defense_corner = Vector2i(max_x - eff_corner.x, eff_corner.y)
	copy.team_side = target_side

	for p: PlayerPresetScript in copy.players:
		if p == null:
			continue
		p.kickoff_position = Vector2i(max_x - p.kickoff_position.x, p.kickoff_position.y)
		if p.kickoff_attack_position != Vector2i(-1, -1):
			p.kickoff_attack_position = Vector2i(max_x - p.kickoff_attack_position.x, p.kickoff_attack_position.y)
		if p.kickoff_defense_position != Vector2i(-1, -1):
			p.kickoff_defense_position = Vector2i(max_x - p.kickoff_defense_position.x, p.kickoff_defense_position.y)
		p.corner_attack_position = Vector2i(max_x - p.corner_attack_position.x, p.corner_attack_position.y)
		p.corner_defense_position = Vector2i(max_x - p.corner_defense_position.x, p.corner_defense_position.y)

	return copy


static func to_dict(preset: TeamPresetScript) -> Dictionary:
	if preset == null:
		return {}
	var p_list: Array[Dictionary] = []
	for p: PlayerPresetScript in preset.players:
		if p == null:
			continue
		var skills_copy: Array[String] = []
		skills_copy.assign(p.skills)
		var p_dict: Dictionary = {
			"player_name": p.player_name,
			"role": p.role,
			"mov": p.mov,
			"pas": p.pas,
			"pot": p.pot,
			"fis": p.fis,
			"fin": p.fin,
			"dri": p.dri,
			"def": p.def,
			"alc": p.alc,
			"fir": p.fir,
			"skills": skills_copy,
			"kickoff_position": _vec2i_to_dict(p.kickoff_position),
			"kickoff_attack_position": _vec2i_to_dict(p.kickoff_attack_position),
			"kickoff_defense_position": _vec2i_to_dict(p.kickoff_defense_position),
			"corner_attack_position": _vec2i_to_dict(p.corner_attack_position),
			"corner_defense_position": _vec2i_to_dict(p.corner_defense_position),
		}
		if not p.appearance.is_empty():
			p_dict["appearance"] = _serialize_appearance_dict(p.appearance)
		p_list.append(p_dict)

	return {
		"schema_version": SCHEMA_VERSION,
		"preset_name": preset.preset_name,
		"club_name": preset.club_name,
		"primary_color": [
			preset.primary_color.r,
			preset.primary_color.g,
			preset.primary_color.b,
			preset.primary_color.a,
		],
		"secondary_color": [
			preset.secondary_color.r,
			preset.secondary_color.g,
			preset.secondary_color.b,
			preset.secondary_color.a,
		],
		"badge_id": preset.badge_id,
		"uniform_pattern": preset.uniform_pattern,
		"team_side": preset.team_side,
		"corner_defense_corner": _vec2i_to_dict(preset.corner_defense_corner),
		"players": p_list,
	}


static func from_dict(data: Dictionary) -> TeamPresetScript:
	if data.is_empty():
		return null
	if data.has("schema_version") and int(data["schema_version"]) != SCHEMA_VERSION:
		return null

	var preset: TeamPresetScript = TeamPresetScript.new()
	preset.preset_name = str(data.get("preset_name", ""))
	preset.club_name = str(data.get("club_name", ""))
	if data.has("primary_color"):
		preset.primary_color = _parse_color(data["primary_color"], preset.primary_color)
	if data.has("secondary_color"):
		preset.secondary_color = _parse_color(data["secondary_color"], preset.secondary_color)
	preset.badge_id = str(data.get("badge_id", "default"))
	var pat: String = str(data.get("uniform_pattern", "solid"))
	preset.uniform_pattern = pat if UNIFORM_PATTERNS.has(pat) else "solid"
	preset.team_side = int(data.get("team_side", SimConstantsScript.TeamSide.LEFT))
	if data.has("corner_defense_corner"):
		preset.corner_defense_corner = _dict_to_vec2i(data["corner_defense_corner"], Vector2i(-1, -1))

	var raw_players: Variant = data.get("players", [])
	if raw_players is Array:
		for item: Variant in raw_players as Array:
			if not (item is Dictionary):
				continue
			var pd: Dictionary = item as Dictionary
			var pp: PlayerPresetScript = PlayerPresetScript.new()
			pp.player_name = str(pd.get("player_name", ""))
			pp.role = int(pd.get("role", SimConstantsScript.PlayerRole.OUTFIELD))
			pp.mov = int(pd.get("mov", 0))
			pp.pas = int(pd.get("pas", 0))
			pp.pot = int(pd.get("pot", 0))
			pp.fis = int(pd.get("fis", 0))
			pp.fin = int(pd.get("fin", 0))
			pp.dri = int(pd.get("dri", 0))
			pp.def = int(pd.get("def", 0))
			pp.alc = int(pd.get("alc", 0))
			pp.fir = int(pd.get("fir", 0))
			var raw_skills: Variant = pd.get("skills", [])
			if raw_skills is Array:
				for sk: Variant in raw_skills as Array:
					pp.skills.append(str(sk))
			pp.kickoff_position = _dict_to_vec2i(pd.get("kickoff_position", {}), Vector2i.ZERO)
			pp.kickoff_attack_position = _dict_to_vec2i(pd.get("kickoff_attack_position", {}), Vector2i(-1, -1))
			pp.kickoff_defense_position = _dict_to_vec2i(pd.get("kickoff_defense_position", {}), Vector2i(-1, -1))
			pp.corner_attack_position = _dict_to_vec2i(pd.get("corner_attack_position", {}), Vector2i.ZERO)
			pp.corner_defense_position = _dict_to_vec2i(pd.get("corner_defense_position", {}), Vector2i.ZERO)
			var raw_app: Variant = pd.get("appearance", {})
			if raw_app is Dictionary and not (raw_app as Dictionary).is_empty():
				pp.appearance = _deserialize_appearance_dict(raw_app as Dictionary)
			preset.players.append(pp)

	_ensure_dual_kickoff_positions(preset)
	return preset


static func _ensure_dual_kickoff_positions(preset: TeamPresetScript) -> void:
	if preset == null or preset.players.is_empty():
		return
	var has_atk: bool = false
	var has_def: bool = false
	for p: PlayerPresetScript in preset.players:
		if p == null:
			continue
		if p.kickoff_attack_position != Vector2i(-1, -1):
			has_atk = true
		if p.kickoff_defense_position != Vector2i(-1, -1):
			has_def = true

	if not has_atk:
		var taker_idx: int = -1
		for i: int in range(preset.players.size()):
			var p: PlayerPresetScript = preset.players[i]
			if p != null:
				p.kickoff_attack_position = p.kickoff_position
				if not p.is_goalkeeper():
					taker_idx = i
		var already_at_center: bool = false
		for p: PlayerPresetScript in preset.players:
			if p != null and not p.is_goalkeeper() and p.kickoff_attack_position == SimConstantsScript.KICKOFF_CELL:
				already_at_center = true
				break
		if not already_at_center and taker_idx >= 0:
			preset.players[taker_idx].kickoff_attack_position = SimConstantsScript.KICKOFF_CELL

	if not has_def:
		var used: Dictionary = {}
		var step_dir: int = -1 if preset.team_side == SimConstantsScript.TeamSide.LEFT else 1
		for p: PlayerPresetScript in preset.players:
			if p == null:
				continue
			var c: Vector2i = p.kickoff_position
			while (
				PresetValidatorScript.is_in_kickoff_exclusion_zone(Vector2(c))
				or not PresetValidatorScript.is_in_own_half(c, preset.team_side)
				or used.has(c)
			):
				var next_x: int = clampi(c.x + step_dir, SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X)
				if next_x == c.x:
					c.y = clampi((c.y + 1) % SimConstantsScript.GRID_ROWS, SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
				else:
					c.x = next_x
			p.kickoff_defense_position = c
			used[c] = true


static func to_json(preset: TeamPresetScript, pretty: bool = false) -> String:
	if preset == null:
		return ""
	var d: Dictionary = to_dict(preset)
	return JSON.stringify(d, "\t" if pretty else "")


static func from_json(json_text: String) -> Dictionary:
	var trimmed: String = json_text.strip_edges()
	if trimmed.is_empty():
		return {
			"ok": false,
			"preset": null,
			"error_code": ERR_INVALID_JSON,
			"error": "JSON vazio.",
		}
	var json_parser: JSON = JSON.new()
	var parse_err: Error = json_parser.parse(trimmed)
	if parse_err != OK or not (json_parser.data is Dictionary):
		return {
			"ok": false,
			"preset": null,
			"error_code": ERR_INVALID_JSON,
			"error": "JSON inválido para preset.",
		}
	var data: Dictionary = json_parser.data as Dictionary
	if data.has("schema_version") and int(data["schema_version"]) != SCHEMA_VERSION:
		return {
			"ok": false,
			"preset": null,
			"error_code": ERR_UNSUPPORTED_SCHEMA,
			"error": "Versão de schema não suportada: %s." % [str(data["schema_version"])],
		}
	var preset: TeamPresetScript = from_dict(data)
	if preset == null:
		return {
			"ok": false,
			"preset": null,
			"error_code": ERR_INVALID_PRESET_DATA,
			"error": "Dados de preset inválidos.",
		}
	return {
		"ok": true,
		"preset": preset,
		"error_code": "",
		"error": "",
	}


static func export_share_code(preset: TeamPresetScript) -> String:
	if preset == null:
		return ""
	var json_str: String = to_json(preset, false)
	if json_str.is_empty():
		return ""
	return SHARE_CODE_PREFIX + Marshalls.utf8_to_base64(json_str)


static func import_share_code(
	code: String,
	require_valid: bool = true
) -> Dictionary:
	var cleaned: String = code.strip_edges()
	if cleaned.is_empty():
		return {
			"ok": false,
			"preset": null,
			"validation": null,
			"error_code": ERR_EMPTY_CODE,
			"error_codes": [ERR_EMPTY_CODE],
			"errors": ["Código de importação vazio."],
		}
	if not cleaned.begins_with(SHARE_CODE_PREFIX):
		return {
			"ok": false,
			"preset": null,
			"validation": null,
			"error_code": ERR_INVALID_PREFIX,
			"error_codes": [ERR_INVALID_PREFIX],
			"errors": ["Código deve iniciar com '%s'." % SHARE_CODE_PREFIX],
		}

	var b64_payload: String = cleaned.substr(SHARE_CODE_PREFIX.length()).strip_edges()
	if b64_payload.is_empty() or (b64_payload.length() % 4) != 0:
		return {
			"ok": false,
			"preset": null,
			"validation": null,
			"error_code": ERR_INVALID_BASE64,
			"error_codes": [ERR_INVALID_BASE64],
			"errors": ["Payload Base64 inválido."],
		}

	var raw_bytes: PackedByteArray = Marshalls.base64_to_raw(b64_payload)
	if raw_bytes.is_empty():
		return {
			"ok": false,
			"preset": null,
			"validation": null,
			"error_code": ERR_INVALID_BASE64,
			"error_codes": [ERR_INVALID_BASE64],
			"errors": ["Falha ao decodificar Base64 do preset."],
		}

	var json_str: String = raw_bytes.get_string_from_utf8()
	var json_res: Dictionary = from_json(json_str)
	if not bool(json_res.get("ok", false)):
		var err_code: String = str(json_res.get("error_code", ERR_INVALID_JSON))
		var err_msg: String = str(json_res.get("error", "Código JSON inválido."))
		return {
			"ok": false,
			"preset": null,
			"validation": null,
			"error_code": err_code,
			"error_codes": [err_code],
			"errors": [err_msg],
		}

	var preset: TeamPresetScript = json_res["preset"] as TeamPresetScript
	var validation: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(preset, false)
	if require_valid and not validation.is_valid:
		return {
			"ok": false,
			"preset": preset,
			"validation": validation,
			"error_code": validation.error_codes[0] if not validation.error_codes.is_empty() else ERR_INVALID_PRESET_DATA,
			"error_codes": validation.error_codes,
			"errors": validation.errors,
		}

	return {
		"ok": true,
		"preset": preset,
		"validation": validation,
		"error_code": "",
		"error_codes": [],
		"errors": [],
	}


static func _vec2i_to_dict(v: Vector2i) -> Dictionary:
	return {"x": v.x, "y": v.y}


static func _dict_to_vec2i(d: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	if d is Vector2i:
		return d as Vector2i
	if d is Dictionary:
		var dd: Dictionary = d as Dictionary
		return Vector2i(int(dd.get("x", fallback.x)), int(dd.get("y", fallback.y)))
	return fallback


static func _parse_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	if raw is String:
		return Color.html(str(raw))
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 4:
			return Color(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))
		if arr.size() == 3:
			return Color(float(arr[0]), float(arr[1]), float(arr[2]), 1.0)
	return fallback


const _APPEARANCE_COLOR_KEYS: Array[String] = [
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

const _APPEARANCE_VEC3_KEYS: Array[String] = [
	"head_acc_offset",
	"head_acc_rot_deg",
	"head_acc_scale",
	"face_acc_offset",
	"face_acc_rot_deg",
	"face_acc_scale",
]


static func _serialize_appearance_dict(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k_var: Variant in raw.keys():
		var k: String = str(k_var)
		var v: Variant = raw[k_var]
		if v is Color:
			var c: Color = v as Color
			out[k] = [c.r, c.g, c.b, c.a]
		elif v is Vector3:
			var v3: Vector3 = v as Vector3
			out[k] = [v3.x, v3.y, v3.z]
		elif v is Vector2:
			var v2: Vector2 = v as Vector2
			out[k] = [v2.x, v2.y]
		else:
			out[k] = v
	return out


static func _deserialize_appearance_dict(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k_var: Variant in raw.keys():
		var k: String = str(k_var)
		var v: Variant = raw[k_var]
		if _APPEARANCE_COLOR_KEYS.has(k):
			out[k] = _parse_color(v, Color(0.0, 0.0, 0.0, 0.0))
		elif _APPEARANCE_VEC3_KEYS.has(k) and v is Array:
			var arr: Array = v as Array
			if arr.size() >= 3:
				out[k] = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
			else:
				out[k] = Vector3.ZERO
		else:
			out[k] = v
	return out
