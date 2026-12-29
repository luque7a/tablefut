class_name ModularPartCatalog
extends Resource

## Dynamic catalog scanning res://assets/modular/ for .glb parts by category.
## Works both as a standalone Resource singleton (get_singleton()) and as an Autoload.

const BASE_GLB_PATH: String = "res://assets/modular/base/atleta_base.glb"
const MODULAR_ROOT: String = "res://assets/modular"

const OPTIONAL_NONE_CATEGORIES: Array[String] = [
	"hair",
	"head_acc",
	"face_acc",
	"wristband",
	"kneepad",
]

# Explicit manifest fallback so exported PCK builds always discover all built-in parts
# even if DirAccess cannot enumerate .glb files inside the pack.
const BUILTIN_MANIFEST: Dictionary = {
	"head": [
		"head_long",
		"head_oval",
		"head_pointed",
		"head_round",
		"head_square",
		"head_wide",
	],
	"torso": [
		"torso_collar_polo",
		"torso_long_sleeve",
		"torso_short_sleeve",
		"torso_sleeveless",
	],
	"hair": [
		"hair_afro_curly",
		"hair_buzz",
		"hair_dreads_block",
		"hair_fringe",
		"hair_mohawk",
		"hair_parted_mid",
		"hair_pompadour",
		"hair_ponytail",
		"hair_spiky",
		"hair_swept_back",
		"hair_topknot",
		"hair_twin_buns",
	],
	"head_acc": [
		"acc_bandana",
		"acc_beanie",
		"acc_cap_backward",
		"acc_cap_forward",
		"acc_headband_clean",
		"acc_headband_knot",
		"acc_visor",
	],
	"face_acc": [
		"face_cheek_tape",
		"face_glasses_sport",
		"face_goggles_up",
		"face_nose_tape",
		"face_visor_shades",
	],
	"gear": [
		"cleat_classic",
		"cleat_hightop",
		"cleat_street",
		"glove_gk_chunky",
		"hand_default",
		"kneepad_sport",
		"wristband_band",
	],
}

static var _singleton: ModularPartCatalog = null

var _base_scene: PackedScene = null
var _categories: Dictionary = {}  # category: String -> Dictionary (id: String -> PackedScene)
var _scanned: bool = false


static func get_singleton() -> ModularPartCatalog:
	if _singleton == null:
		_singleton = ModularPartCatalog.new()
		_singleton.scan_default_directories()
	return _singleton


func scan_default_directories() -> void:
	_categories.clear()
	_base_scene = null
	if ResourceLoader.exists(BASE_GLB_PATH):
		_base_scene = ResourceLoader.load(BASE_GLB_PATH) as PackedScene

	scan_directory("head", MODULAR_ROOT + "/head")
	scan_directory("torso", MODULAR_ROOT + "/torso")
	scan_directory("hair", MODULAR_ROOT + "/hair")
	scan_directory("head_acc", MODULAR_ROOT + "/head_acc")
	scan_directory("face_acc", MODULAR_ROOT + "/face_acc")
	scan_directory("gear", MODULAR_ROOT + "/gear")

	# Sub-categories routed automatically from gear/ by filename prefix
	scan_directory("hand", MODULAR_ROOT + "/gear", ["hand_", "glove_"])
	scan_directory("wristband", MODULAR_ROOT + "/gear", ["wristband_"])
	scan_directory("kneepad", MODULAR_ROOT + "/gear", ["kneepad_"])
	scan_directory("cleat", MODULAR_ROOT + "/gear", ["cleat_"])

	# Guarantee "none" option on optional slots
	for opt_cat: String in OPTIONAL_NONE_CATEGORIES:
		if not _categories.has(opt_cat):
			_categories[opt_cat] = {}
		var cat_map: Dictionary = _categories[opt_cat] as Dictionary
		if not cat_map.has("none"):
			cat_map["none"] = null

	_scanned = true


func scan_directory(category: String, dir_path: String, prefixes: Array = []) -> int:
	if not _categories.has(category):
		_categories[category] = {}
	var cat_map: Dictionary = _categories[category] as Dictionary
	var loaded_count: int = 0

	var seen_ids: Dictionary = {}
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir != null:
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while not entry.is_empty():
			if not dir.current_is_dir():
				var clean_name: String = entry
				if clean_name.ends_with(".remap"):
					clean_name = clean_name.substr(0, clean_name.length() - 6)
				elif clean_name.ends_with(".import"):
					clean_name = clean_name.substr(0, clean_name.length() - 7)
				if clean_name.ends_with(".glb"):
					var part_id: String = clean_name.get_basename()
					if not seen_ids.has(part_id) and _matches_any_prefix(part_id, prefixes):
						seen_ids[part_id] = true
						var full_path: String = "%s/%s" % [dir_path, clean_name]
						if ResourceLoader.exists(full_path):
							var res: Resource = ResourceLoader.load(full_path)
							if res is PackedScene:
								cat_map[part_id] = res as PackedScene
								loaded_count += 1
			entry = dir.get_next()
		dir.list_dir_end()

	# Exported PCK safety net: fall back to manifest entries if DirAccess yielded 0 items
	if loaded_count == 0:
		var manifest_cat: String = "gear" if (dir_path == MODULAR_ROOT + "/gear") else category
		var fallback_ids: Array = BUILTIN_MANIFEST.get(manifest_cat, []) as Array
		for raw_id: Variant in fallback_ids:
			var fid: String = str(raw_id)
			if not seen_ids.has(fid) and _matches_any_prefix(fid, prefixes):
				var fpath: String = "%s/%s.glb" % [dir_path, fid]
				if ResourceLoader.exists(fpath):
					var fres: Resource = ResourceLoader.load(fpath)
					if fres is PackedScene:
						seen_ids[fid] = true
						cat_map[fid] = fres as PackedScene
						loaded_count += 1

	return loaded_count


func register_part(category: String, part_id: String, scene: PackedScene) -> void:
	if not _categories.has(category):
		_categories[category] = {}
	(_categories[category] as Dictionary)[part_id] = scene


func get_base_scene() -> PackedScene:
	if not _scanned:
		scan_default_directories()
	return _base_scene


func get_part_scene(category: String, part_id: String) -> PackedScene:
	if not _scanned:
		scan_default_directories()
	if part_id == "none" or part_id.is_empty():
		return null
	if not _categories.has(category):
		return null
	var cat_map: Dictionary = _categories[category] as Dictionary
	return cat_map.get(part_id, null) as PackedScene


func get_part_ids(category: String) -> Array[String]:
	if not _scanned:
		scan_default_directories()
	var result: Array[String] = []
	if not _categories.has(category):
		return result
	var cat_map: Dictionary = _categories[category] as Dictionary
	var has_none: bool = cat_map.has("none")
	for k: Variant in cat_map.keys():
		var id: String = str(k)
		if id != "none":
			result.append(id)
	result.sort()
	if has_none:
		result.push_front("none")
	return result


func has_part(category: String, part_id: String) -> bool:
	if not _scanned:
		scan_default_directories()
	if not _categories.has(category):
		return false
	return (_categories[category] as Dictionary).has(part_id)


func get_total_registered_parts() -> int:
	if not _scanned:
		scan_default_directories()
	var total: int = 0
	for cat_name: String in ["head", "torso", "hair", "head_acc", "face_acc", "gear"]:
		if _categories.has(cat_name):
			var m: Dictionary = _categories[cat_name] as Dictionary
			for k: Variant in m.keys():
				if str(k) != "none":
					total += 1
	return total


func _matches_any_prefix(part_id: String, prefixes: Array) -> bool:
	if prefixes.is_empty():
		return true
	for p: Variant in prefixes:
		if part_id.begins_with(str(p)):
			return true
	return false
