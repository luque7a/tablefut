class_name PresetPersistence
extends RefCounted

## Server-side basic preset persistence by player_uid, enforcing the max 3 presets
## limit and full PresetValidator checks before persisting (GDD v1.7 Sections 6.1, 7.1).

const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")

const MAX_PRESETS_PER_PLAYER: int = 3
const ERR_EMPTY_PLAYER_UID: String = "ERR_EMPTY_PLAYER_UID"
const ERR_MAX_PRESETS_REACHED: String = "ERR_MAX_PRESETS_REACHED"
const ERR_IO_ERROR: String = "ERR_IO_ERROR"

var backing_file_path: String = ""
var _storage: Dictionary = {} # player_uid (String) -> Array[Dictionary]


func _init(p_backing_file_path: String = "") -> void:
	backing_file_path = p_backing_file_path
	if not backing_file_path.is_empty() and FileAccess.file_exists(backing_file_path):
		load_from_file(backing_file_path)


func has_player(player_uid: String) -> bool:
	return _storage.has(player_uid)


func get_player_count() -> int:
	return _storage.size()


func save_player_presets(player_uid: String, raw_presets: Array) -> Dictionary:
	var uid: String = player_uid.strip_edges()
	if uid.is_empty():
		return {
			"ok": false,
			"error_code": ERR_EMPTY_PLAYER_UID,
			"error_codes": [ERR_EMPTY_PLAYER_UID],
			"errors": ["player_uid cannot be empty."],
		}

	if raw_presets.size() > MAX_PRESETS_PER_PLAYER:
		return {
			"ok": false,
			"error_code": ERR_MAX_PRESETS_REACHED,
			"error_codes": [ERR_MAX_PRESETS_REACHED],
			"errors": ["Player cannot save more than %d presets." % MAX_PRESETS_PER_PLAYER],
		}

	var validated_dicts: Array[Dictionary] = []
	for idx: int in range(raw_presets.size()):
		var item: Variant = raw_presets[idx]
		var preset: TeamPresetScript = null
		if item is TeamPresetScript:
			preset = (item as TeamPresetScript).duplicate_preset() as TeamPresetScript
		elif item is Dictionary:
			preset = PresetSerializerScript.from_dict(item as Dictionary)
		else:
			return {
				"ok": false,
				"error_code": PresetSerializerScript.ERR_INVALID_PRESET_DATA,
				"error_codes": [PresetSerializerScript.ERR_INVALID_PRESET_DATA],
				"errors": ["Preset slot %d has invalid format." % idx],
			}

		if preset == null:
			return {
				"ok": false,
				"error_code": PresetSerializerScript.ERR_INVALID_PRESET_DATA,
				"error_codes": [PresetSerializerScript.ERR_INVALID_PRESET_DATA],
				"errors": ["Could not deserialize preset slot %d." % idx],
			}

		var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(preset, false)
		if not val.is_valid:
			return {
				"ok": false,
				"slot_index": idx,
				"error_code": val.error_codes[0] if not val.error_codes.is_empty() else PresetSerializerScript.ERR_INVALID_PRESET_DATA,
				"error_codes": val.error_codes,
				"errors": val.errors,
			}

		validated_dicts.append(PresetSerializerScript.to_dict(preset))

	_storage[uid] = validated_dicts

	if not backing_file_path.is_empty():
		var io_res: Dictionary = save_to_file(backing_file_path)
		if not bool(io_res.get("ok", false)):
			return io_res

	return {
		"ok": true,
		"player_uid": uid,
		"count": validated_dicts.size(),
	}


func load_player_presets(player_uid: String) -> Array[Dictionary]:
	var uid: String = player_uid.strip_edges()
	if not _storage.has(uid):
		return []
	var raw_list: Array = _storage[uid] as Array
	var copy_list: Array[Dictionary] = []
	for item: Variant in raw_list:
		if item is Dictionary:
			copy_list.append((item as Dictionary).duplicate(true))
	return copy_list


func save_to_file(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "error_code": ERR_IO_ERROR, "errors": ["Empty file path."]}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {
			"ok": false,
			"error_code": ERR_IO_ERROR,
			"errors": ["Failed to open '%s' for writing." % path],
		}
	file.store_string(JSON.stringify({
		"schema_version": PresetSerializerScript.SCHEMA_VERSION,
		"players": _storage,
	}, "\t"))
	file.close()
	return {"ok": true, "path": path}


func load_from_file(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {"ok": false, "error_code": ERR_IO_ERROR, "errors": ["File does not exist."]}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error_code": ERR_IO_ERROR, "errors": ["Failed to open '%s'." % path]}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "error_code": PresetSerializerScript.ERR_INVALID_JSON, "errors": ["Invalid JSON."]}
	var root: Dictionary = parsed as Dictionary
	var players_var: Variant = root.get("players", {})
	if not (players_var is Dictionary):
		return {"ok": false, "error_code": PresetSerializerScript.ERR_INVALID_PRESET_DATA, "errors": ["Invalid players map."]}

	_storage.clear()
	var players_dict: Dictionary = players_var as Dictionary
	for uid_var: Variant in players_dict.keys():
		var uid: String = str(uid_var)
		var arr_var: Variant = players_dict[uid_var]
		if arr_var is Array:
			var clamped: Array[Dictionary] = []
			for item: Variant in arr_var as Array:
				if clamped.size() >= MAX_PRESETS_PER_PLAYER:
					break
				if item is Dictionary:
					clamped.append((item as Dictionary).duplicate(true))
			_storage[uid] = clamped
	return {"ok": true, "player_count": _storage.size()}
