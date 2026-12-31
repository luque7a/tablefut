class_name AthleteAppearanceManager
extends Node

## Modular appearance manager for AthleteMiniature:
##  - 2-tone matte cel-shaded uniform with 0-99 front/back jersey numbers
##  - Blocky hair with 2-color vertical gradient
##  - Flat 2D stylized facial atlas with instant expression sync
##  - Asymmetric socks, knee pads, wristbands, sleeves, and GK mitten gloves
##  - Free transform sockets for head & face accessories (procedural or .glb overrides)

const CelMatteShader: Shader = preload("res://client/shaders/cel_matte_2tone.gdshader")
const CelHairShader: Shader = preload("res://client/shaders/cel_hair_gradient.gdshader")
const CelFaceShader: Shader = preload("res://client/shaders/cel_face_atlas.gdshader")
const CelUniformShader: Shader = preload("res://client/shaders/cel_uniform.gdshader")
const CelOutlineShader: Shader = preload("res://client/shaders/cel_outline.gdshader")
const AthleteAppearanceScript: GDScript = preload("res://client/visuals/athlete_appearance.gd")
const AthleteMeshFactoryScript: GDScript = preload("res://client/visuals/athlete_mesh_factory.gd")
const AthleteAtlasGeneratorScript: GDScript = preload("res://client/visuals/athlete_atlas_generator.gd")
const AtletaModularScript: GDScript = preload("res://client/modular/AtletaModular.gd")
const HEAD_SOCKET_BASE_POS: Vector3 = Vector3(0.0, 0.195, 0.0)

enum FaceExpression {
	NEUTRAL = 0,
	FOCUSED_WINDUP = 1,
	SLIDE_TACKLE = 2,
	GK_SAVE = 3,
	GOAL_CELEBRATE = 4,
}

# Drop-in PackedScene registries so future Blender .glb assets replace procedural meshes cleanly
static var custom_hair_scenes: Dictionary = {}            # hair_style -> PackedScene
static var custom_head_accessory_scenes: Dictionary = {}  # acc_id -> PackedScene
static var custom_face_accessory_scenes: Dictionary = {}  # acc_id -> PackedScene

var _rig_root: Node3D = null
var _modular_visual: AtletaModularScript = null
var _is_goalkeeper: bool = false
var _slot_index: int = 0
var _club_primary: Color = Color(0.14, 0.48, 0.92, 1.0)
var _club_secondary: Color = Color(0.96, 0.97, 0.98, 1.0)
var _uniform_pattern: String = "solid"
var _appearance: Dictionary = {}
var _raw_appearance: Dictionary = {}
var _current_expression: int = FaceExpression.NEUTRAL

var _last_hair_style: String = ""
var _last_head_acc_id: String = "__init__"
var _last_face_acc_id: String = "__init__"

var _mat_jersey: ShaderMaterial = null
var _mat_face: ShaderMaterial = null
var _mat_hair: ShaderMaterial = null
var _mat_skin: ShaderMaterial = null
var _mat_shorts: ShaderMaterial = null
var _mat_left_sleeve: ShaderMaterial = null
var _mat_right_sleeve: ShaderMaterial = null
var _mat_left_sock: ShaderMaterial = null
var _mat_right_sock: ShaderMaterial = null
var _mat_left_hand: ShaderMaterial = null
var _mat_right_hand: ShaderMaterial = null
var _mat_knee_pad: ShaderMaterial = null
var _mat_wristband: ShaderMaterial = null
var _mat_boot: ShaderMaterial = null
var _mat_head_acc: ShaderMaterial = null
var _mat_face_frame: ShaderMaterial = null
var _mat_face_lens: ShaderMaterial = null
var _outline_mat: ShaderMaterial = null


func bind_rig(rig_root: Node3D, is_gk: bool, slot_idx: int = 0) -> void:
	_rig_root = rig_root
	_is_goalkeeper = is_gk
	_slot_index = maxi(0, slot_idx)
	_ensure_materials()
	_assign_static_materials()
	_update_hand_meshes()
	if _appearance.is_empty():
		_appearance = AthleteAppearanceScript.resolve_appearance(_raw_appearance, _slot_index, _is_goalkeeper)
	_sync_all_visuals()


func bind_modular_visual(mv: AtletaModularScript) -> void:
	_modular_visual = mv
	if _modular_visual != null:
		_modular_visual.set_expression(_legacy_expr_to_modular(_current_expression))
		if _rig_root != null and not _appearance.is_empty():
			_modular_visual.apply_legacy_appearance_dict(_appearance, _club_primary, _club_secondary, _uniform_pattern, _is_goalkeeper)


func apply_club_kit(primary: Color, secondary: Color, pattern: String) -> void:
	_club_primary = primary
	_club_secondary = secondary
	_uniform_pattern = pattern
	_sync_all_visuals()


func apply_appearance(appearance_data: Dictionary, roster_slot_index: int = -1) -> void:
	if roster_slot_index >= 0:
		_slot_index = roster_slot_index
	_raw_appearance = appearance_data.duplicate(true)
	_appearance = AthleteAppearanceScript.resolve_appearance(_raw_appearance, _slot_index, _is_goalkeeper)
	_sync_all_visuals()


func set_expression(expr: int) -> void:
	var clamped: int = clampi(expr, FaceExpression.NEUTRAL, FaceExpression.GOAL_CELEBRATE)
	if _current_expression == clamped:
		return
	_current_expression = clamped
	if _mat_face != null:
		_mat_face.set_shader_parameter("expression_id", _current_expression)
	if _modular_visual != null:
		_modular_visual.set_expression(_legacy_expr_to_modular(_current_expression))


func _legacy_expr_to_modular(expr: int) -> String:
	match expr:
		FaceExpression.FOCUSED_WINDUP:
			return "focused"
		FaceExpression.SLIDE_TACKLE, FaceExpression.GK_SAVE:
			return "effort"
		FaceExpression.GOAL_CELEBRATE:
			return "celebrate"
		_:
			return "neutral"


func get_expression() -> int:
	return _current_expression


func sync_expression_from_anim_state(anim_state_name: String, is_celebrating_goal: bool = false) -> void:
	if is_celebrating_goal:
		set_expression(FaceExpression.GOAL_CELEBRATE)
		return
	match anim_state_name:
		"windup", "shoot", "pass":
			set_expression(FaceExpression.FOCUSED_WINDUP)
		"slide_tackle":
			set_expression(FaceExpression.SLIDE_TACKLE)
		"gk_dive":
			set_expression(FaceExpression.GK_SAVE)
		_:
			set_expression(FaceExpression.NEUTRAL)


func get_appearance_snapshot() -> Dictionary:
	return _appearance.duplicate(true)


func get_jersey_shader_material() -> ShaderMaterial:
	return _mat_jersey


func get_hair_shader_material() -> ShaderMaterial:
	return _mat_hair


func get_face_shader_material() -> ShaderMaterial:
	return _mat_face


static func uniform_pattern_to_int(pattern_name: String) -> int:
	match pattern_name:
		"vertical_stripes":
			return 1
		"horizontal_hoops":
			return 2
		"diagonal_sash":
			return 3
		"color_block":
			return 4
		"halves":
			return 5
		"chest_band":
			return 6
		"chevron":
			return 7
		"raglan_sleeves":
			return 8
		_:
			return 0


func _ensure_materials() -> void:
	if _mat_jersey != null:
		return
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = CelOutlineShader
	_mat_jersey = _make_shader_mat(CelUniformShader)
	_mat_jersey.set_shader_parameter("digits_atlas", AthleteAtlasGeneratorScript.get_digits_atlas())
	_mat_face = _make_shader_mat(CelFaceShader)
	_mat_face.set_shader_parameter("face_atlas", AthleteAtlasGeneratorScript.get_face_atlas())
	_mat_hair = _make_shader_mat(CelHairShader)
	_mat_skin = _make_shader_mat(CelMatteShader)
	_mat_shorts = _make_shader_mat(CelMatteShader)
	_mat_left_sleeve = _make_shader_mat(CelMatteShader)
	_mat_right_sleeve = _make_shader_mat(CelMatteShader)
	_mat_left_sock = _make_shader_mat(CelMatteShader)
	_mat_right_sock = _make_shader_mat(CelMatteShader)
	_mat_left_hand = _make_shader_mat(CelMatteShader)
	_mat_right_hand = _make_shader_mat(CelMatteShader)
	_mat_knee_pad = _make_shader_mat(CelMatteShader)
	_mat_wristband = _make_shader_mat(CelMatteShader)
	_mat_boot = _make_shader_mat(CelMatteShader)
	_mat_head_acc = _make_shader_mat(CelMatteShader)
	_mat_face_frame = _make_shader_mat(CelMatteShader)
	_mat_face_lens = _make_shader_mat(CelMatteShader)


func _make_shader_mat(sh: Shader) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	if _outline_mat != null:
		sm.next_pass = _outline_mat
	return sm


func _assign_static_materials() -> void:
	if _rig_root == null:
		return
	_set_mat("BodyPivot/Shorts", _mat_shorts)
	_set_mat("BodyPivot/TorsoPivot/JerseyTorso", _mat_jersey)
	_set_mat("BodyPivot/TorsoPivot/HeadPivot/Head", _mat_face)
	_set_mat("BodyPivot/TorsoPivot/HeadPivot/EarsMesh", _mat_skin)
	_set_mat("BodyPivot/TorsoPivot/LeftArmPivot/SleeveMesh", _mat_left_sleeve)
	_set_mat("BodyPivot/TorsoPivot/LeftArmPivot/ForearmMesh", _mat_skin)
	_set_mat("BodyPivot/TorsoPivot/LeftArmPivot/LeftWristband", _mat_wristband)
	_set_mat("BodyPivot/TorsoPivot/LeftArmPivot/HandOrGlove", _mat_left_hand)
	_set_mat("BodyPivot/TorsoPivot/RightArmPivot/SleeveMesh", _mat_right_sleeve)
	_set_mat("BodyPivot/TorsoPivot/RightArmPivot/ForearmMesh", _mat_skin)
	_set_mat("BodyPivot/TorsoPivot/RightArmPivot/RightWristband", _mat_wristband)
	_set_mat("BodyPivot/TorsoPivot/RightArmPivot/HandOrGlove", _mat_right_hand)
	_set_mat("BodyPivot/LeftLegPivot/ThighMesh", _mat_skin)
	_set_mat("BodyPivot/LeftLegPivot/LeftKneePad", _mat_knee_pad)
	_set_mat("BodyPivot/LeftLegPivot/LeftSockMesh", _mat_left_sock)
	_set_mat("BodyPivot/LeftLegPivot/Cleat", _mat_boot)
	_set_mat("BodyPivot/RightLegPivot/ThighMesh", _mat_skin)
	_set_mat("BodyPivot/RightLegPivot/RightKneePad", _mat_knee_pad)
	_set_mat("BodyPivot/RightLegPivot/RightSockMesh", _mat_right_sock)
	_set_mat("BodyPivot/RightLegPivot/Cleat", _mat_boot)


func _update_hand_meshes() -> void:
	if _rig_root == null:
		return
	var l_hand: MeshInstance3D = _rig_root.get_node_or_null("BodyPivot/TorsoPivot/LeftArmPivot/HandOrGlove") as MeshInstance3D
	var r_hand: MeshInstance3D = _rig_root.get_node_or_null("BodyPivot/TorsoPivot/RightArmPivot/HandOrGlove") as MeshInstance3D
	if l_hand != null:
		l_hand.mesh = AthleteMeshFactoryScript.get_gk_glove_mesh(true) if _is_goalkeeper else AthleteMeshFactoryScript.get_hand_mesh()
	if r_hand != null:
		r_hand.mesh = AthleteMeshFactoryScript.get_gk_glove_mesh(false) if _is_goalkeeper else AthleteMeshFactoryScript.get_hand_mesh()


func _set_mat(rel_path: String, mat: Material) -> void:
	var mi: MeshInstance3D = _rig_root.get_node_or_null(rel_path) as MeshInstance3D
	if mi != null:
		mi.material_override = mat


func _sync_all_visuals() -> void:
	if _rig_root == null:
		return
	_ensure_materials()
	if _appearance.is_empty():
		_appearance = AthleteAppearanceScript.resolve_appearance(_raw_appearance, _slot_index, _is_goalkeeper)

	var eff_primary: Color = _club_primary
	var eff_secondary: Color = _club_secondary
	var eff_pattern_id: int = uniform_pattern_to_int(_uniform_pattern)
	if _is_goalkeeper:
		# Distinct goalkeeper kit with high visibility against both clubs
		eff_primary = Color(0.95, 0.88, 0.16, 1.0) if (_club_primary.b > 0.45 or _club_primary.r > 0.65) else Color(0.18, 0.80, 0.46, 1.0)
		eff_secondary = Color(0.12, 0.54, 0.28, 1.0) if eff_primary.g > 0.70 else Color(0.98, 0.84, 0.18, 1.0)
		eff_pattern_id = 4

	var luma: float = eff_primary.get_luminance()
	var default_num_col: Color = (
		Color(0.10, 0.40, 0.18, 1.0) if (_is_goalkeeper and luma > 0.55)
		else (Color(0.12, 0.14, 0.18, 1.0) if luma > 0.62 else Color(0.98, 0.99, 1.0, 1.0))
	)
	var num_override: Color = _appearance.get("number_color", Color(0.0, 0.0, 0.0, 0.0)) as Color
	var eff_num_col: Color = num_override if num_override.a > 0.5 else default_num_col

	_mat_jersey.set_shader_parameter("primary_color", eff_primary)
	_mat_jersey.set_shader_parameter("secondary_color", eff_secondary)
	_mat_jersey.set_shader_parameter("number_color", eff_num_col)
	_mat_jersey.set_shader_parameter("pattern_mode", eff_pattern_id)
	_mat_jersey.set_shader_parameter("jersey_number", int(_appearance.get("jersey_number", 10)))

	# Skin & 2D facial atlas
	var skin: Color = _appearance.get("skin_color", Color(0.96, 0.80, 0.67, 1.0)) as Color
	_mat_skin.set_shader_parameter("albedo_color", skin)
	_mat_face.set_shader_parameter("skin_color", skin)
	_mat_face.set_shader_parameter("face_style", int(_appearance.get("face_style", 0)))
	_mat_face.set_shader_parameter("show_blush", bool(_appearance.get("show_blush", true)))
	_mat_face.set_shader_parameter("bandage_mode", int(_appearance.get("bandage_mode", 0)))
	_mat_face.set_shader_parameter("expression_id", _current_expression)

	# Shorts, sleeves, independent socks & asymmetric GK gloves
	var shorts_col: Color = eff_secondary if not _is_goalkeeper else eff_secondary
	if not _is_goalkeeper and eff_secondary.get_luminance() > 0.82 and _club_primary.get_luminance() < 0.35:
		shorts_col = eff_secondary
	elif not _is_goalkeeper and eff_pattern_id == 3:
		shorts_col = eff_primary.darkened(0.18)
	_mat_shorts.set_shader_parameter("albedo_color", shorts_col)

	var l_sleeve_ovr: Color = _appearance.get("left_sleeve_override", Color(0, 0, 0, 0)) as Color
	var r_sleeve_ovr: Color = _appearance.get("right_sleeve_override", Color(0, 0, 0, 0)) as Color
	_mat_left_sleeve.set_shader_parameter(
		"albedo_color",
		l_sleeve_ovr if l_sleeve_ovr.a > 0.5 else (eff_secondary if _is_goalkeeper else eff_primary)
	)
	_mat_right_sleeve.set_shader_parameter(
		"albedo_color",
		r_sleeve_ovr if r_sleeve_ovr.a > 0.5 else (eff_primary.lerp(eff_secondary, 0.25) if _is_goalkeeper else eff_primary)
	)

	var l_sock: Color = _appearance.get("left_sock_color", Color(0, 0, 0, 0)) as Color
	var r_sock: Color = _appearance.get("right_sock_color", Color(0, 0, 0, 0)) as Color
	_mat_left_sock.set_shader_parameter("albedo_color", l_sock if l_sock.a > 0.5 else eff_primary)
	_mat_right_sock.set_shader_parameter("albedo_color", r_sock if r_sock.a > 0.5 else eff_primary)

	if _is_goalkeeper:
		_mat_left_hand.set_shader_parameter("albedo_color", _appearance.get("left_glove_color", Color(0.96, 0.44, 0.10, 1.0)))
		_mat_right_hand.set_shader_parameter("albedo_color", _appearance.get("right_glove_color", Color(0.98, 0.86, 0.14, 1.0)))
	else:
		_mat_left_hand.set_shader_parameter("albedo_color", skin)
		_mat_right_hand.set_shader_parameter("albedo_color", skin)

	_mat_knee_pad.set_shader_parameter("albedo_color", _appearance.get("knee_pad_color", Color(0.14, 0.15, 0.18, 1.0)))
	_mat_wristband.set_shader_parameter("albedo_color", _appearance.get("wristband_color", Color(0.96, 0.97, 0.98, 1.0)))
	_mat_boot.set_shader_parameter("albedo_color", Color(0.20, 0.22, 0.28, 1.0))

	# Asymmetric gear toggles
	_set_vis("BodyPivot/LeftLegPivot/LeftKneePad", bool(_appearance.get("left_knee_pad", false)))
	_set_vis("BodyPivot/RightLegPivot/RightKneePad", bool(_appearance.get("right_knee_pad", false)))
	_set_vis("BodyPivot/TorsoPivot/LeftArmPivot/LeftWristband", bool(_appearance.get("left_wristband", false)))
	_set_vis("BodyPivot/TorsoPivot/RightArmPivot/RightWristband", bool(_appearance.get("right_wristband", false)))

	# Hair with clean 2-color vertical gradient
	var hair_style: String = str(_appearance.get("hair_style", "bob"))
	_mat_hair.set_shader_parameter("base_color", _appearance.get("hair_base_color", Color(0.36, 0.21, 0.12, 1.0)))
	_mat_hair.set_shader_parameter("tip_color", _appearance.get("hair_tip_color", Color(0.56, 0.34, 0.19, 1.0)))
	_mat_hair.set_shader_parameter("gradient_height", float(_appearance.get("hair_grad_height", 0.12)))
	_mat_hair.set_shader_parameter("gradient_softness", float(_appearance.get("hair_grad_softness", 0.10)))
	if hair_style != _last_hair_style:
		_last_hair_style = hair_style
		_rebuild_socket(
			"BodyPivot/TorsoPivot/HeadPivot/HairSocket",
			hair_style,
			custom_hair_scenes,
			func(id: String) -> Node3D: return AthleteMeshFactoryScript.build_hair(id, _mat_hair)
		)

	# Head accessory socket (free offset/rot/scale)
	var head_acc_id: String = str(_appearance.get("head_accessory", "none"))
	_mat_head_acc.set_shader_parameter("albedo_color", _appearance.get("head_accessory_color", Color(0.98, 0.82, 0.16, 1.0)))
	var head_socket: Node3D = _rig_root.get_node_or_null("BodyPivot/TorsoPivot/HeadPivot/HeadAccessorySocket") as Node3D
	if head_acc_id != _last_head_acc_id:
		_last_head_acc_id = head_acc_id
		head_socket = _rebuild_socket(
			"BodyPivot/TorsoPivot/HeadPivot/HeadAccessorySocket",
			head_acc_id,
			custom_head_accessory_scenes,
			func(id: String) -> Node3D: return AthleteMeshFactoryScript.build_head_accessory(id, _mat_head_acc)
		)
	_apply_socket_transform(head_socket, "head_acc")

	# Face accessory socket (free offset/rot/scale)
	var face_acc_id: String = str(_appearance.get("face_accessory", "none"))
	_mat_face_frame.set_shader_parameter("albedo_color", _appearance.get("face_accessory_color", Color(0.18, 0.22, 0.24, 1.0)))
	_mat_face_lens.set_shader_parameter("albedo_color", _appearance.get("face_lens_color", Color(0.95, 0.46, 0.10, 1.0)))
	var face_socket: Node3D = _rig_root.get_node_or_null("BodyPivot/TorsoPivot/HeadPivot/FaceAccessorySocket") as Node3D
	if face_acc_id != _last_face_acc_id:
		_last_face_acc_id = face_acc_id
		face_socket = _rebuild_socket(
			"BodyPivot/TorsoPivot/HeadPivot/FaceAccessorySocket",
			face_acc_id,
			custom_face_accessory_scenes,
			func(id: String) -> Node3D: return AthleteMeshFactoryScript.build_face_accessory(id, _mat_face_frame, _mat_face_lens)
		)
	_apply_socket_transform(face_socket, "face_acc")

	if _modular_visual != null:
		_modular_visual.apply_legacy_appearance_dict(_appearance, _club_primary, _club_secondary, _uniform_pattern, _is_goalkeeper)


func _rebuild_socket(
	rel_path: String,
	item_id: String,
	scene_registry: Dictionary,
	procedural_builder: Callable
) -> Node3D:
	var socket: Node3D = _rig_root.get_node_or_null(rel_path) as Node3D
	if socket == null:
		return null
	for c: Node in socket.get_children():
		socket.remove_child(c)
		c.queue_free()
	if item_id.is_empty() or item_id == "none":
		return socket
	if scene_registry.has(item_id) and scene_registry[item_id] is PackedScene:
		var inst: Node = (scene_registry[item_id] as PackedScene).instantiate()
		socket.add_child(inst)
	else:
		var built: Node3D = procedural_builder.call(item_id) as Node3D
		if built != null:
			socket.add_child(built)
	return socket


func _apply_socket_transform(socket: Node3D, prefix: String) -> void:
	if socket == null:
		return
	socket.position = HEAD_SOCKET_BASE_POS + (_appearance.get("%s_offset" % prefix, Vector3.ZERO) as Vector3)
	socket.rotation_degrees = _appearance.get("%s_rot_deg" % prefix, Vector3.ZERO) as Vector3
	socket.scale = _appearance.get("%s_scale" % prefix, Vector3.ONE) as Vector3


func _set_vis(rel_path: String, is_vis: bool) -> void:
	var n: Node3D = _rig_root.get_node_or_null(rel_path) as Node3D
	if n != null:
		n.visible = is_vis
