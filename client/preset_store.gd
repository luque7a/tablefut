class_name PresetStore
extends RefCounted

## Local JSON preset store supporting up to 3 saved presets, duplication,
## deletion (min 1), and shareable code import/export (GDD v1.7 Section 6.1).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")

const MAX_SLOTS: int = 3
const DEFAULT_STORAGE_PATH: String = "user://tabletop_presets.json"

const ERR_MAX_PRESETS_REACHED: String = "ERR_MAX_PRESETS_REACHED"
const ERR_INVALID_SLOT_INDEX: String = "ERR_INVALID_SLOT_INDEX"
const ERR_CANNOT_DELETE_LAST_PRESET: String = "ERR_CANNOT_DELETE_LAST_PRESET"
const ERR_IO_ERROR: String = "ERR_IO_ERROR"

var storage_path: String = DEFAULT_STORAGE_PATH
var presets: Array[TeamPresetScript] = []
var active_index: int = 0


func _init(p_storage_path: String = DEFAULT_STORAGE_PATH) -> void:
	storage_path = p_storage_path
	_ensure_default_preset()


func _ensure_default_preset() -> void:
	if presets.is_empty():
		presets.append(PresetSerializerScript.create_default_preset("Preset 1", SimConstantsScript.TeamSide.LEFT))
		active_index = 0


func get_slot_count() -> int:
	return presets.size()


func get_preset(index: int) -> TeamPresetScript:
	if index < 0 or index >= presets.size():
		return null
	return presets[index]


func get_active_preset() -> TeamPresetScript:
	_ensure_default_preset()
	active_index = clampi(active_index, 0, presets.size() - 1)
	return presets[active_index]


func set_active_index(index: int) -> bool:
	if index < 0 or index >= presets.size():
		return false
	active_index = index
	return true


func save_preset_at(
	index: int,
	preset: TeamPresetScript,
	write_disk: bool = true
) -> Dictionary:
	if index < 0 or index >= presets.size():
		return {"ok": false, "error_code": ERR_INVALID_SLOT_INDEX, "error": "Índice de slot inválido."}
	if preset == null:
		return {"ok": false, "error_code": PresetValidatorScript.ERR_NULL_PRESET, "error": "Preset nulo."}
	presets[index] = preset.duplicate_preset() as TeamPresetScript
	if write_disk:
		var io_res: Dictionary = save_to_disk()
		if not bool(io_res.get("ok", false)):
			return io_res
	return {"ok": true, "index": index}


func create_preset(preset_name: String = "", write_disk: bool = false) -> Dictionary:
	if presets.size() >= MAX_SLOTS:
		return {
			"ok": false,
			"error_code": ERR_MAX_PRESETS_REACHED,
			"error": "Limite máximo de %d presets atingido." % MAX_SLOTS,
		}
	var next_num: int = presets.size() + 1
	var final_name: String = preset_name.strip_edges()
	if final_name.is_empty():
		final_name = "Preset %d" % next_num
	var created: TeamPresetScript = PresetSerializerScript.create_default_preset(
		final_name,
		SimConstantsScript.TeamSide.LEFT
	)
	presets.append(created)
	active_index = presets.size() - 1
	if write_disk:
		var io_res: Dictionary = save_to_disk()
		if not bool(io_res.get("ok", false)):
			return io_res
	return {"ok": true, "index": active_index, "preset": created}


func duplicate_preset(
	source_index: int,
	new_name: String = "",
	write_disk: bool = false
) -> Dictionary:
	if source_index < 0 or source_index >= presets.size():
		return {"ok": false, "error_code": ERR_INVALID_SLOT_INDEX, "error": "Índice de origem inválido."}
	if presets.size() >= MAX_SLOTS:
		return {
			"ok": false,
			"error_code": ERR_MAX_PRESETS_REACHED,
			"error": "Limite máximo de %d presets atingido." % MAX_SLOTS,
		}

	var src: TeamPresetScript = presets[source_index]
	var dup: TeamPresetScript = src.duplicate_preset() as TeamPresetScript
	var trimmed_name: String = new_name.strip_edges()
	if trimmed_name.is_empty():
		var base_name: String = src.preset_name.strip_edges()
		if base_name.is_empty():
			base_name = "Preset %d" % (source_index + 1)
		dup.preset_name = "%s (Cópia)" % base_name
	else:
		dup.preset_name = trimmed_name

	presets.append(dup)
	active_index = presets.size() - 1
	if write_disk:
		var io_res: Dictionary = save_to_disk()
		if not bool(io_res.get("ok", false)):
			return io_res
	return {"ok": true, "index": active_index, "preset": dup}


func delete_preset(index: int, write_disk: bool = false) -> Dictionary:
	if index < 0 or index >= presets.size():
		return {"ok": false, "error_code": ERR_INVALID_SLOT_INDEX, "error": "Índice inválido."}
	if presets.size() <= 1:
		return {
			"ok": false,
			"error_code": ERR_CANNOT_DELETE_LAST_PRESET,
			"error": "É necessário manter ao menos 1 preset.",
		}
	presets.remove_at(index)
	active_index = clampi(active_index, 0, presets.size() - 1)
	if write_disk:
		var io_res: Dictionary = save_to_disk()
		if not bool(io_res.get("ok", false)):
			return io_res
	return {"ok": true, "active_index": active_index}


func export_slot_code(index: int) -> String:
	var p: TeamPresetScript = get_preset(index)
	if p == null:
		return ""
	return PresetSerializerScript.export_share_code(p)


func import_share_code(
	code: String,
	target_index: int = -1,
	require_valid: bool = true,
	write_disk: bool = false
) -> Dictionary:
	var imp: Dictionary = PresetSerializerScript.import_share_code(code, require_valid)
	if not bool(imp.get("ok", false)):
		return imp

	var imported_preset: TeamPresetScript = imp["preset"] as TeamPresetScript
	var dest_index: int = target_index
	if dest_index == -1:
		if presets.size() >= MAX_SLOTS:
			return {
				"ok": false,
				"error_code": ERR_MAX_PRESETS_REACHED,
				"error_codes": [ERR_MAX_PRESETS_REACHED],
				"errors": ["Limite máximo de %d presets atingido. Selecione um slot para substituir." % MAX_SLOTS],
			}
		presets.append(imported_preset)
		dest_index = presets.size() - 1
	else:
		if dest_index < 0 or dest_index >= MAX_SLOTS:
			return {
				"ok": false,
				"error_code": ERR_INVALID_SLOT_INDEX,
				"error_codes": [ERR_INVALID_SLOT_INDEX],
				"errors": ["Índice de slot destino inválido."],
			}
		while presets.size() <= dest_index:
			presets.append(PresetSerializerScript.create_default_preset("Preset %d" % (presets.size() + 1)))
		presets[dest_index] = imported_preset

	active_index = dest_index
	if write_disk:
		var io_res: Dictionary = save_to_disk()
		if not bool(io_res.get("ok", false)):
			return io_res

	return {
		"ok": true,
		"index": dest_index,
		"preset": imported_preset,
		"validation": imp.get("validation", null),
		"error_code": "",
		"error_codes": [],
		"errors": [],
	}


func to_storage_dict() -> Dictionary:
	var serialized: Array[Dictionary] = []
	var limit: int = mini(presets.size(), MAX_SLOTS)
	for i: int in range(limit):
		var p: TeamPresetScript = presets[i]
		if p != null:
			serialized.append(PresetSerializerScript.to_dict(p))
	return {
		"schema_version": PresetSerializerScript.SCHEMA_VERSION,
		"active_index": clampi(active_index, 0, maxi(0, serialized.size() - 1)),
		"presets": serialized,
	}


func from_storage_dict(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {"ok": false, "error_code": PresetSerializerScript.ERR_INVALID_JSON, "error": "Dados vazios."}
	var raw_list: Variant = data.get("presets", [])
	if not (raw_list is Array):
		return {"ok": false, "error_code": PresetSerializerScript.ERR_INVALID_PRESET_DATA, "error": "Campo 'presets' inválido."}

	var loaded: Array[TeamPresetScript] = []
	for item: Variant in raw_list as Array:
		if loaded.size() >= MAX_SLOTS:
			break
		if item is Dictionary:
			var p: TeamPresetScript = PresetSerializerScript.from_dict(item as Dictionary)
			if p != null:
				loaded.append(p)

	if loaded.is_empty():
		loaded.append(PresetSerializerScript.create_default_preset("Preset 1", SimConstantsScript.TeamSide.LEFT))

	presets = loaded
	active_index = clampi(int(data.get("active_index", 0)), 0, presets.size() - 1)
	return {"ok": true, "count": presets.size(), "active_index": active_index}


func save_to_disk(path: String = "") -> Dictionary:
	var target_path: String = storage_path if path.is_empty() else path
	if target_path.is_empty():
		return {"ok": false, "error_code": ERR_IO_ERROR, "error": "Caminho de arquivo vazio."}

	var dir_path: String = target_path.get_base_dir()
	if not dir_path.is_empty() and dir_path != "user://" and dir_path != "res://":
		DirAccess.make_dir_recursive_absolute(dir_path)

	var file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		return {
			"ok": false,
			"error_code": ERR_IO_ERROR,
			"error": "Falha ao abrir '%s' para escrita (erro %d)." % [target_path, FileAccess.get_open_error()],
		}
	file.store_string(JSON.stringify(to_storage_dict(), "\t"))
	file.close()
	return {"ok": true, "path": target_path}


func load_from_disk(path: String = "") -> Dictionary:
	var target_path: String = storage_path if path.is_empty() else path
	if target_path.is_empty():
		return {"ok": false, "error_code": ERR_IO_ERROR, "error": "Caminho de arquivo vazio."}

	if not FileAccess.file_exists(target_path):
		presets.clear()
		_ensure_default_preset()
		return {"ok": true, "created_default": true, "count": presets.size()}

	var file: FileAccess = FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		return {
			"ok": false,
			"error_code": ERR_IO_ERROR,
			"error": "Falha ao abrir '%s' para leitura." % target_path,
		}
	var text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {
			"ok": false,
			"error_code": PresetSerializerScript.ERR_INVALID_JSON,
			"error": "JSON corrompido no arquivo de presets.",
		}
	return from_storage_dict(parsed as Dictionary)
