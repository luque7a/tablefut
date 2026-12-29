class_name DioramaStadium
extends Node3D

## Stylized miniature tabletop diorama stadium for Compatibility (WebGL) renderer
## (GDD v1.7 Sections 2, 8.4 — zero 3D physics nodes, single MultiMesh crowd draw call).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const CelMatteShader: Shader = preload("res://client/shaders/cel_matte_2tone.gdshader")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")

const PITCH_CENTER: Vector3 = Vector3(11.0, 0.0, 6.0)

var _built: bool = false
var _table_root: Node3D = null
var _stands_root: Node3D = null
var _boards_root: Node3D = null
var _details_root: Node3D = null

var _crowd_multimesh_node: MultiMeshInstance3D = null
var _crowd_multimesh: MultiMesh = null
var _crowd_entries: Array[Dictionary] = [] # { "team_side": int, "base_color": Color }

var _mat_wood_frame: ShaderMaterial = null
var _mat_brass_corner: ShaderMaterial = null
var _mat_slate_deck: ShaderMaterial = null
var _mat_apron_turf: ShaderMaterial = null
var _mat_concrete: ShaderMaterial = null
var _mat_canopy: ShaderMaterial = null
var _mat_metal_pole: ShaderMaterial = null
var _mat_led_emissive: StandardMaterial3D = null
var _mat_dugout_glass: StandardMaterial3D = null
var _mat_board_left: ShaderMaterial = null
var _mat_board_right: ShaderMaterial = null
var _mat_board_neutral: ShaderMaterial = null
var _mat_flag_left: ShaderMaterial = null
var _mat_flag_right: ShaderMaterial = null

var _left_primary: Color = Color(0.16, 0.45, 0.92, 1.0)
var _left_secondary: Color = Color(0.95, 0.95, 0.95, 1.0)
var _right_primary: Color = Color(0.88, 0.24, 0.22, 1.0)
var _right_secondary: Color = Color(0.96, 0.80, 0.22, 1.0)

var _stand_count: int = 0
var _floodlight_count: int = 0
var _corner_flag_count: int = 0
var _details_enabled: bool = true


func _ready() -> void:
	build_stadium()


func build_stadium() -> void:
	if _built:
		return
	_built = true

	_init_materials()

	_table_root = Node3D.new()
	_table_root.name = "TablePlinth"
	add_child(_table_root)

	_boards_root = Node3D.new()
	_boards_root.name = "PerimeterBoards"
	add_child(_boards_root)

	_stands_root = Node3D.new()
	_stands_root.name = "BleacherStands"
	add_child(_stands_root)

	_details_root = Node3D.new()
	_details_root.name = "StadiumDetails"
	add_child(_details_root)

	_build_table_plinth()
	_build_perimeter_boards_and_dugouts()
	_build_bleachers_and_crowd()
	_build_floodlights_and_flags()
	apply_team_colors(_left_primary, _left_secondary, _right_primary, _right_secondary)


func _make_cel_mat(col: Color, shadow_strength: float = 0.34) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = CelMatteShader
	sm.set_shader_parameter("albedo_color", col)
	sm.set_shader_parameter("shadow_strength", shadow_strength)
	return sm


func _init_materials() -> void:
	_mat_wood_frame = _make_cel_mat(Color(0.31, 0.22, 0.13, 1.0), 0.36)
	_mat_brass_corner = _make_cel_mat(FuticBrandScript.GOLD, 0.30)
	_mat_slate_deck = _make_cel_mat(FuticBrandScript.NIGHT_TURF, 0.32)
	_mat_apron_turf = _make_cel_mat(Color(0.10, 0.27, 0.21, 1.0), 0.34)
	_mat_concrete = _make_cel_mat(Color(0.38, 0.41, 0.38, 1.0), 0.34)
	_mat_canopy = _make_cel_mat(FuticBrandScript.NIGHT_TURF_CARD, 0.34)
	_mat_metal_pole = _make_cel_mat(FuticBrandScript.PARCHMENT.darkened(0.18), 0.28)

	_mat_led_emissive = StandardMaterial3D.new()
	_mat_led_emissive.albedo_color = FuticBrandScript.CHALK
	_mat_led_emissive.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_dugout_glass = StandardMaterial3D.new()
	_mat_dugout_glass.albedo_color = Color(FuticBrandScript.PARCHMENT, 0.28)
	_mat_dugout_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_dugout_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_board_left = _make_cel_mat(_left_primary, 0.32)
	_mat_board_right = _make_cel_mat(_right_primary, 0.32)
	_mat_board_neutral = _make_cel_mat(FuticBrandScript.NIGHT_TURF, 0.32)

	_mat_flag_left = _make_cel_mat(_left_primary, 0.28)
	_mat_flag_right = _make_cel_mat(_right_primary, 0.28)


func _build_table_plinth() -> void:
	# Outer walnut tabletop plinth (top y = -0.090)
	_add_box(_table_root, "TableBase", Vector3(30.6, 0.85, 20.4), Vector3(11.0, -0.515, 6.0), _mat_wood_frame)
	# Dark slate inner stadium deck (top y = -0.045)
	_add_box(_table_root, "SlateDeck", Vector3(28.0, 0.08, 18.0), Vector3(11.0, -0.085, 6.0), _mat_slate_deck)
	# Green turf run-off apron surrounding [-0.5, 22.5] x [-0.5, 12.5] (top y = -0.020)
	_add_box(_table_root, "TurfApron", Vector3(26.6, 0.03, 16.6), Vector3(11.0, -0.035, 6.0), _mat_apron_turf)

	# Raised wooden diorama tabletop trim rails (anchored into TableBase, top y = 0.150)
	_add_box(_table_root, "TableRailNorth", Vector3(30.8, 0.26, 0.55), Vector3(11.0, 0.02, -4.15), _mat_wood_frame)
	_add_box(_table_root, "TableRailSouth", Vector3(30.8, 0.26, 0.55), Vector3(11.0, 0.02, 16.15), _mat_wood_frame)
	_add_box(_table_root, "TableRailWest", Vector3(0.55, 0.26, 20.6), Vector3(-4.25, 0.02, 6.0), _mat_wood_frame)
	_add_box(_table_root, "TableRailEast", Vector3(0.55, 0.26, 20.6), Vector3(26.25, 0.02, 6.0), _mat_wood_frame)

	# Four corner brass tabletop brackets (anchored into TableBase, top y = 0.210)
	var corner_coords: Array[Vector3] = [
		Vector3(-4.25, 0.05, -4.15),
		Vector3(26.25, 0.05, -4.15),
		Vector3(-4.25, 0.05, 16.15),
		Vector3(26.25, 0.05, 16.15),
	]
	for idx: int in range(corner_coords.size()):
		_add_box(_table_root, "BrassCorner_%d" % idx, Vector3(0.75, 0.32, 0.75), corner_coords[idx], _mat_brass_corner)


func _build_perimeter_boards_and_dugouts() -> void:
	# North perimeter advertising boards split into Left / Neutral / Right accents (bottom y = -0.05, top y = 0.36)
	_add_box(_boards_root, "BoardNorth_Left", Vector3(8.5, 0.41, 0.14), Vector3(2.8, 0.155, -1.95), _mat_board_left)
	_add_box(_boards_root, "BoardNorth_Center", Vector3(7.6, 0.41, 0.14), Vector3(11.0, 0.155, -1.95), _mat_board_neutral)
	_add_box(_boards_root, "BoardNorth_GoldTrim", Vector3(7.6, 0.05, 0.16), Vector3(11.0, 0.385, -1.95), _mat_brass_corner)
	_add_box(_boards_root, "BoardNorth_Right", Vector3(8.5, 0.41, 0.14), Vector3(19.2, 0.155, -1.95), _mat_board_right)

	# West & East boards behind goals (excluding low profile around goal nets; bottom y = -0.05, top y = 0.36)
	_add_box(_boards_root, "BoardWest_Top", Vector3(0.14, 0.41, 5.2), Vector3(-2.35, 0.155, 0.7), _mat_board_left)
	_add_box(_boards_root, "BoardWest_Bot", Vector3(0.14, 0.41, 5.2), Vector3(-2.35, 0.155, 11.3), _mat_board_left)
	_add_box(_boards_root, "BoardEast_Top", Vector3(0.14, 0.41, 5.2), Vector3(24.35, 0.155, 0.7), _mat_board_right)
	_add_box(_boards_root, "BoardEast_Bot", Vector3(0.14, 0.41, 5.2), Vector3(24.35, 0.155, 11.3), _mat_board_right)

	# Low South tabletop edge rail & miniature team dugouts (unobstructed camera view; bottom y = -0.05, top y = 0.20)
	_add_box(_boards_root, "BoardSouth_Left", Vector3(6.2, 0.25, 0.12), Vector3(2.2, 0.075, 14.0), _mat_board_left)
	_add_box(_boards_root, "BoardSouth_Center", Vector3(4.0, 0.25, 0.12), Vector3(11.0, 0.075, 14.0), _mat_board_neutral)
	_add_box(_boards_root, "BoardSouth_GoldTrim", Vector3(4.0, 0.04, 0.14), Vector3(11.0, 0.22, 14.0), _mat_brass_corner)
	_add_box(_boards_root, "BoardSouth_Right", Vector3(6.2, 0.25, 0.12), Vector3(19.8, 0.075, 14.0), _mat_board_right)

	_build_dugout("DugoutLeft", Vector3(7.4, 0.0, 13.75), _mat_board_left)
	_build_dugout("DugoutRight", Vector3(14.6, 0.0, 13.75), _mat_board_right)


func _build_dugout(dugout_name: String, center_pos: Vector3, trim_mat: Material) -> void:
	var d_root: Node3D = Node3D.new()
	d_root.name = dugout_name
	d_root.position = center_pos
	_boards_root.add_child(d_root)

	_add_box(d_root, "Bench", Vector3(2.4, 0.16, 0.38), Vector3(0.0, 0.12, 0.0), trim_mat)
	_add_box(d_root, "Canopy", Vector3(2.6, 0.05, 0.55), Vector3(0.0, 0.42, 0.04), _mat_dugout_glass)
	_add_box(d_root, "BackGlass", Vector3(2.6, 0.42, 0.04), Vector3(0.0, 0.19, 0.28), _mat_dugout_glass)


func _build_bleachers_and_crowd() -> void:
	_stand_count = 0
	var seat_transforms: Array[Transform3D] = []
	_crowd_entries.clear()

	# 1. North Stand (3 tiers along z = -2.65 .. -3.85)
	var north_stand: Node3D = Node3D.new()
	north_stand.name = "NorthStand"
	_stands_root.add_child(north_stand)
	_stand_count += 1

	for tier: int in range(3):
		var tier_z: float = -2.65 - float(tier) * 0.55
		var tier_h: float = 0.45 + float(tier) * 0.38
		var box_h: float = tier_h + 0.095
		_add_box(north_stand, "Tier_%d" % tier, Vector3(23.6, box_h, 0.54), Vector3(11.0, tier_h - box_h * 0.5, tier_z), _mat_concrete)
		var seat_y: float = tier_h + 0.16
		for sx: int in range(28):
			var pos_x: float = 0.2 + float(sx) * 0.80
			var xf: Transform3D = Transform3D(Basis.IDENTITY, Vector3(pos_x, seat_y, tier_z))
			seat_transforms.append(xf)
			var side: int = SimConstantsScript.TeamSide.LEFT if pos_x < 10.6 else (SimConstantsScript.TeamSide.RIGHT if pos_x > 11.4 else -1)
			_crowd_entries.append({
				"team_side": side,
				"variant": (sx + tier) % 3,
			})

	# Slim roof canopy over North Stand
	_add_box(north_stand, "RoofCanopy", Vector3(24.0, 0.10, 1.95), Vector3(11.0, 2.38, -3.35), _mat_canopy)
	for col_idx: int in range(5):
		var col_x: float = -0.2 + float(col_idx) * 5.6
		_add_box(north_stand, "RoofPillar_%d" % col_idx, Vector3(0.12, 2.45, 0.12), Vector3(col_x, 1.13, -3.95), _mat_metal_pole)

	# 2. West Stand behind Left goal (3 tiers along x = -2.95 .. -3.85)
	var west_stand: Node3D = Node3D.new()
	west_stand.name = "WestStand"
	_stands_root.add_child(west_stand)
	_stand_count += 1

	for tier: int in range(3):
		var tier_x: float = -2.95 - float(tier) * 0.46
		var tier_h: float = 0.42 + float(tier) * 0.34
		var box_h: float = tier_h + 0.095
		_add_box(west_stand, "Tier_%d" % tier, Vector3(0.45, box_h, 12.6), Vector3(tier_x, tier_h - box_h * 0.5, 6.0), _mat_concrete)
		var seat_y: float = tier_h + 0.16
		for sz: int in range(15):
			var pos_z: float = 0.4 + float(sz) * 0.80
			var xf_w: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(tier_x, seat_y, pos_z))
			seat_transforms.append(xf_w)
			_crowd_entries.append({
				"team_side": SimConstantsScript.TeamSide.LEFT,
				"variant": (sz + tier) % 3,
			})

	# 3. East Stand behind Right goal (3 tiers along x = 24.95 .. 25.85)
	var east_stand: Node3D = Node3D.new()
	east_stand.name = "EastStand"
	_stands_root.add_child(east_stand)
	_stand_count += 1

	for tier: int in range(3):
		var tier_x: float = 24.95 + float(tier) * 0.46
		var tier_h: float = 0.42 + float(tier) * 0.34
		var box_h: float = tier_h + 0.095
		_add_box(east_stand, "Tier_%d" % tier, Vector3(0.45, box_h, 12.6), Vector3(tier_x, tier_h - box_h * 0.5, 6.0), _mat_concrete)
		var seat_y: float = tier_h + 0.16
		for sz: int in range(15):
			var pos_z: float = 0.4 + float(sz) * 0.80
			var xf_e: Transform3D = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(tier_x, seat_y, pos_z))
			seat_transforms.append(xf_e)
			_crowd_entries.append({
				"team_side": SimConstantsScript.TeamSide.RIGHT,
				"variant": (sz + tier) % 3,
			})

	# Single-draw-call MultiMesh for all miniature spectators across all 3 stands
	var peg_mesh: CapsuleMesh = CapsuleMesh.new()
	peg_mesh.radius = 0.11
	peg_mesh.height = 0.34
	peg_mesh.radial_segments = 8
	peg_mesh.rings = 1

	var crowd_mat: StandardMaterial3D = StandardMaterial3D.new()
	crowd_mat.vertex_color_use_as_albedo = true
	crowd_mat.roughness = 1.0
	crowd_mat.metallic = 0.0
	crowd_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	_crowd_multimesh = MultiMesh.new()
	_crowd_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_crowd_multimesh.use_colors = true
	_crowd_multimesh.mesh = peg_mesh
	_crowd_multimesh.instance_count = seat_transforms.size()

	for idx: int in range(seat_transforms.size()):
		_crowd_multimesh.set_instance_transform(idx, seat_transforms[idx])

	_crowd_multimesh_node = MultiMeshInstance3D.new()
	_crowd_multimesh_node.name = "SpectatorMultiMesh"
	_crowd_multimesh_node.multimesh = _crowd_multimesh
	_crowd_multimesh_node.material_override = crowd_mat
	_crowd_multimesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stands_root.add_child(_crowd_multimesh_node)


func _build_floodlights_and_flags() -> void:
	_floodlight_count = 0
	var tower_positions: Array[Vector3] = [
		Vector3(-2.7, 0.0, -2.3),
		Vector3(24.7, 0.0, -2.3),
		Vector3(-2.7, 0.0, 14.3),
		Vector3(24.7, 0.0, 14.3),
	]
	for idx: int in range(tower_positions.size()):
		var t_pos: Vector3 = tower_positions[idx]
		var tower: Node3D = Node3D.new()
		tower.name = "FloodlightTower_%d" % idx
		tower.position = t_pos
		var to_center: Vector3 = (PITCH_CENTER - t_pos)
		to_center.y = 0.0
		if to_center.length_squared() > 1e-4:
			tower.rotation.y = atan2(to_center.x, to_center.z)
		_details_root.add_child(tower)

		_add_cylinder(tower, "Mast", 0.08, 0.11, 3.66, Vector3(0.0, 1.77, 0.0), _mat_metal_pole)
		_add_box(tower, "HeadHousing", Vector3(0.95, 0.42, 0.22), Vector3(0.0, 3.65, 0.08), _mat_canopy)
		_add_box(tower, "HeadEmissive", Vector3(0.84, 0.30, 0.06), Vector3(0.0, 3.65, 0.18), _mat_led_emissive)
		_floodlight_count += 1

	_corner_flag_count = 0
	var flag_positions: Array[Vector2] = [
		Vector2(SimConstantsScript.FIELD_MIN_X, SimConstantsScript.FIELD_MIN_Y),
		Vector2(SimConstantsScript.FIELD_MAX_X, SimConstantsScript.FIELD_MIN_Y),
		Vector2(SimConstantsScript.FIELD_MIN_X, SimConstantsScript.FIELD_MAX_Y),
		Vector2(SimConstantsScript.FIELD_MAX_X, SimConstantsScript.FIELD_MAX_Y),
	]
	for f_idx: int in range(flag_positions.size()):
		var fp: Vector2 = flag_positions[f_idx]
		var f_root: Node3D = Node3D.new()
		f_root.name = "CornerFlag_%d" % f_idx
		f_root.position = Vector3(fp.x, 0.0, fp.y)
		_details_root.add_child(f_root)

		_add_cylinder(f_root, "Pole", 0.018, 0.018, 0.48, Vector3(0.0, 0.24, 0.0), _mat_metal_pole)
		var cloth: BoxMesh = BoxMesh.new()
		cloth.size = Vector3(0.22, 0.14, 0.016)
		var cloth_mi: MeshInstance3D = MeshInstance3D.new()
		cloth_mi.name = "Pennant"
		cloth_mi.mesh = cloth
		cloth_mi.material_override = _mat_flag_left if fp.x < 11.0 else _mat_flag_right
		cloth_mi.position = Vector3(0.11 if fp.x < 11.0 else -0.11, 0.40, 0.0)
		cloth_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f_root.add_child(cloth_mi)
		_corner_flag_count += 1


func apply_team_colors(
	left_primary: Color,
	left_secondary: Color,
	right_primary: Color,
	right_secondary: Color
) -> void:
	_left_primary = left_primary
	_left_secondary = left_secondary
	_right_primary = right_primary
	_right_secondary = right_secondary

	if _mat_board_left != null:
		_mat_board_left.set_shader_parameter("albedo_color", left_primary)
	if _mat_board_right != null:
		_mat_board_right.set_shader_parameter("albedo_color", right_primary)
	if _mat_flag_left != null:
		_mat_flag_left.set_shader_parameter("albedo_color", left_primary)
	if _mat_flag_right != null:
		_mat_flag_right.set_shader_parameter("albedo_color", right_primary)

	if _crowd_multimesh != null:
		for idx: int in range(_crowd_entries.size()):
			var entry: Dictionary = _crowd_entries[idx]
			var side: int = int(entry.get("team_side", -1))
			var variant: int = int(entry.get("variant", 0))
			var col: Color = Color(0.70, 0.73, 0.78, 1.0)
			if side == SimConstantsScript.TeamSide.LEFT:
				if variant == 0:
					col = left_primary
				elif variant == 1:
					col = left_secondary
				else:
					col = left_primary.lerp(left_secondary, 0.35)
			elif side == SimConstantsScript.TeamSide.RIGHT:
				if variant == 0:
					col = right_primary
				elif variant == 1:
					col = right_secondary
				else:
					col = right_primary.lerp(right_secondary, 0.35)
			elif variant == 1:
				col = Color(0.56, 0.60, 0.66, 1.0)
			_crowd_multimesh.set_instance_color(idx, col)


func set_details_enabled(enabled: bool) -> void:
	_details_enabled = enabled
	if _crowd_multimesh_node != null:
		_crowd_multimesh_node.visible = enabled
	if _details_root != null:
		_details_root.visible = enabled


func are_details_enabled() -> bool:
	return _details_enabled


func get_metrics() -> Dictionary:
	return {
		"built": _built,
		"stand_count": _stand_count,
		"seat_instance_count": _crowd_multimesh.instance_count if _crowd_multimesh != null else 0,
		"floodlight_count": _floodlight_count,
		"corner_flag_count": _corner_flag_count,
		"has_crowd_multimesh": _crowd_multimesh_node != null,
		"details_enabled": _details_enabled,
	}


func _add_box(
	parent: Node3D,
	node_name: String,
	box_size: Vector3,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var box: BoxMesh = BoxMesh.new()
	box.size = box_size
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_cylinder(
	parent: Node3D,
	node_name: String,
	top_r: float,
	bot_r: float,
	h: float,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = h
	cyl.radial_segments = 10
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
