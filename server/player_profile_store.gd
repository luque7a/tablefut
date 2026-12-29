class_name PlayerProfileStore
extends RefCounted

## Server-side player profile & Elo MMR persistence in JSON (GDD v1.7 Sections 1, 7.1),
## complementing PresetPersistence with MMR ratings, W/D/L records, and validated presets.

const PresetPersistenceScript: GDScript = preload("res://server/preset_persistence.gd")

const DEFAULT_MMR: int = 1000
const MIN_MMR: int = 100
const ELO_K_FACTOR: float = 32.0
const ERR_EMPTY_UID: String = "ERR_EMPTY_PLAYER_UID"
const ERR_IO_ERROR: String = "ERR_IO_ERROR"

var backing_file_path: String = ""
var preset_persistence: PresetPersistenceScript = PresetPersistenceScript.new()
var _profiles: Dictionary = {} # player_uid (String) -> Dictionary


func _init(p_backing_file_path: String = "") -> void:
	backing_file_path = p_backing_file_path
	if not backing_file_path.is_empty() and FileAccess.file_exists(backing_file_path):
		load_from_file(backing_file_path)


func get_or_create_profile(player_uid: String, display_name: String = "") -> Dictionary:
	var uid: String = player_uid.strip_edges()
	if uid.is_empty():
		return {}
	if not _profiles.has(uid):
		_profiles[uid] = {
			"player_uid": uid,
			"display_name": display_name if not display_name.is_empty() else uid,
			"mmr": DEFAULT_MMR,
			"wins": 0,
			"draws": 0,
			"losses": 0,
			"matches_played": 0,
		}
		if not backing_file_path.is_empty():
			save_to_file(backing_file_path)
	elif not display_name.is_empty():
		var prof: Dictionary = _profiles[uid] as Dictionary
		prof["display_name"] = display_name
	return (_profiles[uid] as Dictionary).duplicate(true)


func has_profile(player_uid: String) -> bool:
	return _profiles.has(player_uid.strip_edges())


func get_profile_count() -> int:
	return _profiles.size()


func get_mmr(player_uid: String) -> int:
	var prof: Dictionary = get_or_create_profile(player_uid)
	if prof.is_empty():
		return DEFAULT_MMR
	return int(prof.get("mmr", DEFAULT_MMR))


func set_mmr(player_uid: String, new_mmr: int) -> Dictionary:
	var uid: String = player_uid.strip_edges()
	if uid.is_empty():
		return {"ok": false, "error_code": ERR_EMPTY_UID}
	get_or_create_profile(uid)
	var prof: Dictionary = _profiles[uid] as Dictionary
	prof["mmr"] = maxi(MIN_MMR, new_mmr)
	if not backing_file_path.is_empty():
		save_to_file(backing_file_path)
	return {"ok": true, "player_uid": uid, "mmr": int(prof["mmr"])}


func save_player_presets(player_uid: String, raw_presets: Array) -> Dictionary:
	var res: Dictionary = preset_persistence.save_player_presets(player_uid, raw_presets)
	if bool(res.get("ok", false)):
		get_or_create_profile(player_uid)
		if not backing_file_path.is_empty():
			save_to_file(backing_file_path)
	return res


func load_player_presets(player_uid: String) -> Array[Dictionary]:
	return preset_persistence.load_player_presets(player_uid)


func record_match_result(
	left_uid: String,
	right_uid: String,
	winner_side: int # 0=LEFT, 1=RIGHT, -1=DRAW
) -> Dictionary:
	var l_uid: String = left_uid.strip_edges()
	var r_uid: String = right_uid.strip_edges()
	if l_uid.is_empty() or r_uid.is_empty():
		return {"ok": false, "error_code": ERR_EMPTY_UID}

	get_or_create_profile(l_uid)
	get_or_create_profile(r_uid)
	var lp: Dictionary = _profiles[l_uid] as Dictionary
	var rp: Dictionary = _profiles[r_uid] as Dictionary

	var l_mmr: int = int(lp["mmr"])
	var r_mmr: int = int(rp["mmr"])
	var expected_l: float = 1.0 / (1.0 + pow(10.0, float(r_mmr - l_mmr) / 400.0))
	var expected_r: float = 1.0 - expected_l

	var actual_l: float = 0.5
	if winner_side == 0:
		actual_l = 1.0
		lp["wins"] = int(lp["wins"]) + 1
		rp["losses"] = int(rp["losses"]) + 1
	elif winner_side == 1:
		actual_l = 0.0
		rp["wins"] = int(rp["wins"]) + 1
		lp["losses"] = int(lp["losses"]) + 1
	else:
		lp["draws"] = int(lp["draws"]) + 1
		rp["draws"] = int(rp["draws"]) + 1

	var actual_r: float = 1.0 - actual_l
	var new_l_mmr: int = maxi(MIN_MMR, int(round(float(l_mmr) + ELO_K_FACTOR * (actual_l - expected_l))))
	var new_r_mmr: int = maxi(MIN_MMR, int(round(float(r_mmr) + ELO_K_FACTOR * (actual_r - expected_r))))

	lp["mmr"] = new_l_mmr
	rp["mmr"] = new_r_mmr
	lp["matches_played"] = int(lp["matches_played"]) + 1
	rp["matches_played"] = int(rp["matches_played"]) + 1

	if not backing_file_path.is_empty():
		save_to_file(backing_file_path)

	return {
		"ok": true,
		"left": {"player_uid": l_uid, "old_mmr": l_mmr, "new_mmr": new_l_mmr, "delta": new_l_mmr - l_mmr},
		"right": {"player_uid": r_uid, "old_mmr": r_mmr, "new_mmr": new_r_mmr, "delta": new_r_mmr - r_mmr},
	}


func save_to_file(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "error_code": ERR_IO_ERROR}
	var presets_map: Dictionary = {}
	for uid_var: Variant in _profiles.keys():
		var uid: String = str(uid_var)
		presets_map[uid] = preset_persistence.load_player_presets(uid)

	var root: Dictionary = {
		"schema_version": 1,
		"profiles": _profiles,
		"presets": presets_map,
	}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error_code": ERR_IO_ERROR, "errors": ["Failed to open '%s' for writing." % path]}
	file.store_string(JSON.stringify(root, "\t"))
	file.close()
	return {"ok": true, "path": path}


func load_from_file(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {"ok": false, "error_code": ERR_IO_ERROR}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error_code": ERR_IO_ERROR}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "error_code": ERR_IO_ERROR}
	var root: Dictionary = parsed as Dictionary

	_profiles.clear()
	var raw_profiles: Variant = root.get("profiles", {})
	if raw_profiles is Dictionary:
		for uid_var: Variant in (raw_profiles as Dictionary).keys():
			var uid: String = str(uid_var)
			var p_var: Variant = (raw_profiles as Dictionary)[uid_var]
			if p_var is Dictionary:
				_profiles[uid] = (p_var as Dictionary).duplicate(true)

	var raw_presets: Variant = root.get("presets", {})
	if raw_presets is Dictionary:
		for uid_var: Variant in (raw_presets as Dictionary).keys():
			var uid_p: String = str(uid_var)
			var arr_var: Variant = (raw_presets as Dictionary)[uid_var]
			if arr_var is Array:
				preset_persistence.save_player_presets(uid_p, arr_var as Array)

	return {"ok": true, "profile_count": _profiles.size()}
