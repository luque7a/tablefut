class_name AtletaModular
extends Node3D

## Real-time modular athlete assembler consuming res://assets/modular/*.glb.
## Attaches BoneAttachment3D nodes to all 8 Socket_* bones, applies matte 2-tone
## cel shaders + adjustable inverted-hull outline, generates crisp 0..99 jersey
## numbers and modular 2D faces, and renders a flat contact shadow disc at Y=0.01.

const CelJerseyShader: Shader = preload("res://client/modular/shaders/cel_jersey_modular.gdshader")
const CelToonShader: Shader = preload("res://client/modular/shaders/cel_toon_base.gdshader")
const CelDecalAlphaShader: Shader = preload("res://client/modular/shaders/cel_decal_alpha.gdshader")
const CelHairShader: Shader = preload("res://client/modular/shaders/cel_hair_gradient.gdshader")
const OutlineHullShader: Shader = preload("res://client/modular/shaders/outline_hull.gdshader")
const AthleteAppearanceScript: GDScript = preload("res://client/visuals/athlete_appearance.gd")

const SOCKET_NAMES: Array[String] = [
	"Socket_Head",
	"Socket_Torso",
	"Socket_Hand_L",
	"Socket_Hand_R",
	"Socket_Knee_L",
	"Socket_Knee_R",
	"Socket_Foot_L",
	"Socket_Foot_R",
]

static var _mirrored_mesh_cache: Dictionary = {}
static var _face_tex_cache: Dictionary = {}
static var _number_tex_cache: Dictionary = {}
const DETAIL_OUTLINE_SCALE: float = 0.62

var _catalog: ModularPartCatalog = null
var _base_instance: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _sockets: Dictionary = {}  # socket_name -> BoneAttachment3D
var _shadow_disc: MeshInstance3D = null

var _outline_mat: ShaderMaterial = null
var _outline_mat_detail: ShaderMaterial = null
var _outline_width: float = 0.0072
var _current_expression: String = "neutral"
var _show_blush: bool = false
var _face_cfg: Dictionary = {}
var _appearance: AtletaAppearanceData = null
var _kit: ClubKitData = null
var _is_goalkeeper: bool = false
var shadow_budget_mode: bool = false
var _attached_part_ids: Dictionary = {}
var _last_parts_sig: String = ""
var _bandage_mode: int = 0
var _torso_shadow_assigned: bool = false
var _last_synced_clip: String = ""
var _last_face_sig: String = ""
var _last_number_sig: String = ""
var _body_height: float = 1.0
var _body_weight: float = 1.0

# Shared instance materials updated dynamically on apply_appearance()
var _mat_skin: ShaderMaterial = null
var _mat_nose_3d: ShaderMaterial = null
var _mat_jersey: ShaderMaterial = null
var _mat_sleeve: ShaderMaterial = null
var _mat_collar: ShaderMaterial = null
var _mat_shorts: ShaderMaterial = null
var _mat_sock_l: ShaderMaterial = null
var _mat_sock_r: ShaderMaterial = null
var _mat_hair: ShaderMaterial = null
var _mat_acc_a: ShaderMaterial = null
var _mat_acc_b: ShaderMaterial = null
var _mat_face_acc: ShaderMaterial = null
var _mat_face_frame: ShaderMaterial = null
var _mat_face_lens: ShaderMaterial = null
var _mat_wristband: ShaderMaterial = null
var _mat_glove_l: ShaderMaterial = null
var _mat_glove_r: ShaderMaterial = null
var _mat_kneepad: ShaderMaterial = null
var _mat_cleat: ShaderMaterial = null
var _mat_face: ShaderMaterial = null
var _mat_number: ShaderMaterial = null


func _ready() -> void:
	ensure_initialized()


func ensure_initialized(catalog_override: ModularPartCatalog = null) -> bool:
	if _base_instance != null:
		return true
	_catalog = catalog_override if catalog_override != null else ModularPartCatalog.get_singleton()
	var base_scene: PackedScene = _catalog.get_base_scene()
	if base_scene == null:
		return false

	_ensure_materials()
	_base_instance = base_scene.instantiate() as Node3D
	_base_instance.name = "BaseRig"
	add_child(_base_instance)

	_skeleton = _find_node_of_type(_base_instance, Skeleton3D) as Skeleton3D
	_anim_player = _find_node_of_type(_base_instance, AnimationPlayer) as AnimationPlayer
	_create_socket_attachments()
	_apply_materials_recursive(_base_instance, "base")
	_ensure_shadow_disc()
	return true


func apply_appearance(appearance: AtletaAppearanceData, kit: ClubKitData, is_goalkeeper: bool = false) -> void:
	if not ensure_initialized():
		return
	_appearance = appearance if appearance != null else AtletaAppearanceData.new()
	_kit = kit if kit != null else ClubKitData.new()
	_is_goalkeeper = is_goalkeeper

	_update_material_parameters()
	_rebuild_modular_parts()
	_face_cfg = {
		"eye_style": _appearance.eye_style_id,
		"brow_style": _appearance.brow_style_id,
		"nose_style": _appearance.nose_style_id,
		"mouth_style": _appearance.mouth_style_id,
		"eye_color": _appearance.eye_color,
		"brow_color": _appearance.brow_color,
		"eye_scale": _appearance.eye_scale,
		"eye_pos_y": _appearance.eye_pos_y,
		"eye_spacing": _appearance.eye_spacing,
		"brow_scale": _appearance.brow_scale,
		"brow_pos_y": _appearance.brow_pos_y,
		"nose_scale": _appearance.nose_scale,
		"nose_pos_y": _appearance.nose_pos_y,
		"mouth_scale": _appearance.mouth_scale,
		"mouth_pos_y": _appearance.mouth_pos_y,
	}
	_update_number_texture(_appearance.jersey_number, _kit.number_color)
	_update_face_texture(_current_expression)
	_sync_nose_3d()
	_apply_body_proportions(_appearance.body_height, _appearance.body_weight)
	_apply_materials_recursive(_base_instance, "base")


func apply_legacy_appearance_dict(
	app: Dictionary,
	club_primary: Color,
	club_secondary: Color,
	uniform_pattern: String,
	is_gk: bool
) -> void:
	if not ensure_initialized():
		return

	var eff_primary: Color = club_primary
	var eff_secondary: Color = club_secondary
	var pat_id: int = 0
	match uniform_pattern:
		"diagonal_sash":
			pat_id = 1
		"vertical_stripes":
			pat_id = 2
		"horizontal_hoops":
			pat_id = 3
		"color_block":
			pat_id = 5
		"halves":
			pat_id = 4
		"chest_band":
			pat_id = 6
		"chevron":
			pat_id = 7
		"raglan_sleeves":
			pat_id = 5
		_:
			pat_id = 0

	if is_gk:
		eff_primary = Color(0.95, 0.88, 0.16, 1.0) if (club_primary.b > 0.45 or club_primary.r > 0.65) else Color(0.18, 0.80, 0.46, 1.0)
		eff_secondary = Color(0.12, 0.54, 0.28, 1.0) if eff_primary.g > 0.70 else Color(0.98, 0.84, 0.18, 1.0)
		pat_id = 5

	var luma: float = eff_primary.get_luminance()
	var default_num_col: Color = (
		Color(0.10, 0.40, 0.18, 1.0) if (is_gk and luma > 0.55)
		else (Color(0.12, 0.14, 0.18, 1.0) if luma > 0.62 else Color(0.98, 0.99, 1.0, 1.0))
	)
	var num_override: Color = app.get("number_color", Color(0.0, 0.0, 0.0, 0.0)) as Color
	var eff_num_col: Color = num_override if num_override.a > 0.5 else default_num_col

	var shorts_col: Color = eff_secondary
	if not is_gk and pat_id == 3:
		shorts_col = eff_primary.darkened(0.18)

	var kit: ClubKitData = ClubKitData.new()
	kit.primary_color = eff_primary
	kit.secondary_color = eff_secondary
	kit.accent_color = eff_secondary
	kit.shorts_color = shorts_col
	kit.number_color = eff_num_col
	kit.jersey_pattern_id = pat_id
	kit.gk_primary = eff_primary
	kit.gk_secondary = eff_secondary
	kit.gk_shorts = shorts_col

	var raw_head_shape: String = str(app.get("head_shape", "head_oval"))
	var raw_hair: String = str(app.get("hair_style", "bob"))
	var raw_head_acc: String = str(app.get("head_accessory", "none"))
	var raw_face_acc: String = str(app.get("face_accessory", "none"))
	var raw_torso: String = str(app.get("torso_style", ""))
	var raw_cleat: String = str(app.get("cleat_style", ""))

	var data: AtletaAppearanceData = AtletaAppearanceData.new()
	data.skin_color = app.get("skin_color", Color(0.96, 0.80, 0.67, 1.0)) as Color
	data.head_id = AthleteAppearanceScript.resolve_modular_head_id(raw_head_shape)
	data.torso_id = AthleteAppearanceScript.resolve_modular_torso_id(raw_torso, is_gk)
	data.hair_id = AthleteAppearanceScript.resolve_modular_hair_id(raw_hair)
	data.hair_root_color = app.get("hair_base_color", Color(0.36, 0.21, 0.12, 1.0)) as Color
	data.hair_tip_color = app.get("hair_tip_color", Color(0.56, 0.34, 0.19, 1.0)) as Color
	var legacy_grad_h: float = float(app.get("hair_grad_height", 0.12))
	data.hair_gradient_pos = clampf((legacy_grad_h + 0.20) / 0.55, 0.10, 0.90)

	data.head_acc_id = AthleteAppearanceScript.resolve_modular_head_acc_id(raw_head_acc)
	data.head_acc_color_a = app.get("head_accessory_color", Color(0.98, 0.82, 0.16, 1.0)) as Color
	data.head_acc_color_b = app.get("head_accessory_color_b", eff_secondary) as Color

	data.face_acc_id = AthleteAppearanceScript.resolve_modular_face_acc_id(raw_face_acc)
	data.face_acc_color = app.get("face_accessory_color", Color(0.18, 0.22, 0.24, 1.0)) as Color

	data.eye_style_id = clampi(int(app.get("eye_style", 0)), 0, 5)
	data.brow_style_id = clampi(int(app.get("brow_style", 0)), 0, 4)
	data.nose_style_id = clampi(int(app.get("nose_style", 0)), 0, 4)
	data.mouth_style_id = clampi(int(app.get("mouth_style", 0)), 0, 5)
	data.eye_color = app.get("eye_color", Color(0.14, 0.13, 0.44, 1.0)) as Color
	data.brow_color = app.get("brow_color", Color(0.06, 0.05, 0.06, 1.0)) as Color
	data.eye_scale = clampf(float(app.get("eye_scale", 1.0)), 0.65, 1.45)
	data.eye_pos_y = clampf(float(app.get("eye_pos_y", 0.0)), -0.22, 0.22)
	data.eye_spacing = clampf(float(app.get("eye_spacing", 0.0)), -0.18, 0.22)
	data.brow_scale = clampf(float(app.get("brow_scale", 1.0)), 0.65, 1.45)
	data.brow_pos_y = clampf(float(app.get("brow_pos_y", 0.0)), -0.22, 0.22)
	data.nose_scale = clampf(float(app.get("nose_scale", 1.0)), 0.55, 1.55)
	data.nose_pos_y = clampf(float(app.get("nose_pos_y", 0.0)), -0.22, 0.22)
	data.mouth_scale = clampf(float(app.get("mouth_scale", 1.0)), 0.65, 1.45)
	data.mouth_pos_y = clampf(float(app.get("mouth_pos_y", 0.0)), -0.22, 0.22)
	data.body_height = clampf(float(app.get("body_height", 1.0)), 0.85, 1.15)
	data.body_weight = clampf(float(app.get("body_weight", 1.0)), 0.82, 1.24)
	_face_cfg = {
		"eye_style": data.eye_style_id,
		"brow_style": data.brow_style_id,
		"nose_style": data.nose_style_id,
		"mouth_style": data.mouth_style_id,
		"eye_color": data.eye_color,
		"brow_color": data.brow_color,
		"eye_scale": data.eye_scale,
		"eye_pos_y": data.eye_pos_y,
		"eye_spacing": data.eye_spacing,
		"brow_scale": data.brow_scale,
		"brow_pos_y": data.brow_pos_y,
		"nose_scale": data.nose_scale,
		"nose_pos_y": data.nose_pos_y,
		"mouth_scale": data.mouth_scale,
		"mouth_pos_y": data.mouth_pos_y,
	}

	_show_blush = bool(app.get("show_blush", false))

	data.use_gk_gloves = is_gk
	data.glove_l_color = app.get("left_glove_color", Color(0.96, 0.44, 0.10, 1.0)) as Color
	data.glove_r_color = app.get("right_glove_color", Color(0.98, 0.86, 0.14, 1.0)) as Color

	var l_sock: Color = app.get("left_sock_color", Color(0.0, 0.0, 0.0, 0.0)) as Color
	var r_sock: Color = app.get("right_sock_color", Color(0.0, 0.0, 0.0, 0.0)) as Color
	data.sock_l_color = l_sock if l_sock.a > 0.5 else eff_primary
	data.sock_r_color = r_sock if r_sock.a > 0.5 else eff_primary

	data.show_kneepad_l = bool(app.get("left_knee_pad", false))
	data.show_kneepad_r = bool(app.get("right_knee_pad", false))
	data.show_wristband_l = bool(app.get("left_wristband", false))
	data.show_wristband_r = bool(app.get("right_wristband", false))
	data.cleat_id = AthleteAppearanceScript.resolve_modular_cleat_id(raw_cleat)
	data.cleat_color = app.get("cleat_color", Color(0.20, 0.22, 0.28, 1.0)) as Color
	data.jersey_number = int(app.get("jersey_number", 10))

	_appearance = data
	_kit = kit
	_is_goalkeeper = is_gk
	_torso_shadow_assigned = false

	_update_material_parameters()
	_mat_kneepad.set_shader_parameter("albedo_color", app.get("knee_pad_color", Color(0.14, 0.15, 0.18, 1.0)) as Color)
	_mat_wristband.set_shader_parameter("albedo_color", app.get("wristband_color", Color(0.96, 0.97, 0.98, 1.0)) as Color)
	_mat_face_frame.set_shader_parameter("albedo_color", app.get("face_accessory_color", Color(0.18, 0.22, 0.24, 1.0)) as Color)
	_mat_face_lens.set_shader_parameter("albedo_color", app.get("face_lens_color", Color(0.95, 0.46, 0.10, 1.0)) as Color)

	_bandage_mode = int(app.get("bandage_mode", 0))
	_rebuild_modular_parts()

	# Apply socket transform tweaks from CustomizationMenu sliders to attached head/face parts
	var head_acc_node: Node3D = _find_socket_child("Socket_Head", "head_acc")
	if head_acc_node != null:
		var h_off: Vector3 = app.get("head_acc_offset", Vector3.ZERO) as Vector3
		var h_rot: Vector3 = app.get("head_acc_rot_deg", Vector3.ZERO) as Vector3
		var h_scl: Vector3 = app.get("head_acc_scale", Vector3.ONE) as Vector3
		head_acc_node.position = Vector3(h_off.z, h_off.y, -h_off.x)
		head_acc_node.rotation_degrees = h_rot
		head_acc_node.scale = h_scl

	var face_acc_node: Node3D = _find_socket_child("Socket_Head", "face_acc")
	if face_acc_node != null:
		var f_off: Vector3 = app.get("face_acc_offset", Vector3.ZERO) as Vector3
		var f_rot: Vector3 = app.get("face_acc_rot_deg", Vector3.ZERO) as Vector3
		var f_scl: Vector3 = app.get("face_acc_scale", Vector3.ONE) as Vector3
		# Legacy sport_goggles defaulted to +0.11 Y offset; Blender's face_goggles_up is already pre-positioned high
		if raw_face_acc == "sport_goggles" and data.face_acc_id == "face_goggles_up":
			f_off = Vector3(f_off.x, f_off.y - 0.11, f_off.z)
		elif raw_face_acc == "sunglasses" and data.face_acc_id == "face_glasses_sport":
			f_off = Vector3(f_off.x, f_off.y - 0.10, f_off.z)
		face_acc_node.position = Vector3(f_off.z, f_off.y, -f_off.x)
		face_acc_node.rotation_degrees = f_rot
		face_acc_node.scale = f_scl

	_update_number_texture(_appearance.jersey_number, _kit.number_color)
	_update_face_texture(_current_expression)
	_sync_nose_3d()
	_apply_body_proportions(_appearance.body_height, _appearance.body_weight)
	_apply_materials_recursive(_base_instance, "base")


func get_head_bone_index() -> int:
	if _skeleton == null:
		return -1
	var idx: int = _skeleton.find_bone("Head")
	if idx >= 0:
		return idx
	var socket_idx: int = _skeleton.find_bone("Socket_Head")
	if socket_idx >= 0:
		return _skeleton.get_bone_parent(socket_idx)
	return -1


func _apply_body_proportions(height_s: float, weight_s: float) -> void:
	_body_height = clampf(height_s, 0.85, 1.15)
	_body_weight = clampf(weight_s, 0.82, 1.24)
	if _base_instance == null:
		return
	var h_xz: float = lerpf(1.0, _body_height, 0.45)
	_base_instance.scale = Vector3(h_xz * _body_weight, _body_height, h_xz * _body_weight)
	if _skeleton != null:
		var head_idx: int = get_head_bone_index()
		if head_idx >= 0:
			var comp: float = lerpf(1.0, _body_weight, 0.88)
			_skeleton.set_bone_pose_scale(head_idx, Vector3(1.0 / maxf(0.5, comp), 1.0, 1.0 / maxf(0.5, comp)))


func get_body_proportions() -> Vector2:
	return Vector2(_body_height, _body_weight)


func set_shadow_disc_visible(vis: bool) -> void:
	if _shadow_disc != null:
		_shadow_disc.visible = vis


func get_attached_part_ids() -> Dictionary:
	return _attached_part_ids.duplicate(true)


func sync_legacy_animation(clip_name: String, seek_t: float) -> void:
	if _anim_player == null:
		return
	var target_clip: String = "idle"
	match clip_name:
		"idle", "goal_celebrate":
			target_clip = "idle"
		"run":
			target_clip = "run"
		"dribble":
			target_clip = "dribble"
		"receive_pause_020s":
			target_clip = "trap_pause"
		"windup_pass_low":
			target_clip = "windup_pass"
		"windup_shoot":
			target_clip = "windup_shot"
		"windup_pass_high":
			target_clip = "windup_lob"
		"pass", "shoot":
			target_clip = "kick"
		"slide_tackle":
			target_clip = "slide_tackle"
		"gk_dive_left", "gk_dive_right":
			target_clip = "gk_dive"
		_:
			target_clip = "idle"

	if not _anim_player.has_animation(target_clip):
		return
	if _last_synced_clip != target_clip:
		_anim_player.assigned_animation = target_clip
		_last_synced_clip = target_clip
	var anim: Animation = _anim_player.get_animation(target_clip)
	if anim != null and anim.length > 0.001:
		var clamped_t: float = fposmod(seek_t, anim.length) if target_clip in ["idle", "run", "dribble"] else clampf(seek_t, 0.0, anim.length)
		_anim_player.seek(clamped_t, true)
	_apply_body_proportions(_body_height, _body_weight)


func set_expression(expr: String) -> void:
	var valid: String = expr.to_lower()
	if valid not in ["neutral", "focused", "effort", "celebrate"]:
		valid = "neutral"
	_current_expression = valid
	if _appearance != null and _mat_face != null:
		_update_face_texture(_current_expression)


func get_expression() -> String:
	return _current_expression


func set_outline_width(width: float) -> void:
	_outline_width = clampf(width, 0.0, 0.05)
	if _outline_mat != null:
		_outline_mat.set_shader_parameter("outline_width", _outline_width)
	if _outline_mat_detail != null:
		_outline_mat_detail.set_shader_parameter("outline_width", _outline_width * DETAIL_OUTLINE_SCALE)


func get_outline_width() -> float:
	return _outline_width


func get_socket_attachment(socket_name: String) -> BoneAttachment3D:
	return _sockets.get(socket_name, null) as BoneAttachment3D


func get_shadow_disc() -> MeshInstance3D:
	return _shadow_disc


func get_jersey_material() -> ShaderMaterial:
	return _mat_jersey


func get_hair_material() -> ShaderMaterial:
	return _mat_hair


func get_face_material() -> ShaderMaterial:
	return _mat_face


func get_number_material() -> ShaderMaterial:
	return _mat_number


func get_available_animations() -> PackedStringArray:
	if _anim_player == null:
		return PackedStringArray()
	return _anim_player.get_animation_list()


func play_animation(anim_name: String) -> bool:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return false
	_anim_player.play(anim_name)
	return true


func _ensure_materials() -> void:
	if _mat_jersey != null:
		return
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = OutlineHullShader
	_outline_mat.set_shader_parameter("outline_color", Color(0.04, 0.04, 0.04, 1.0))
	_outline_mat.set_shader_parameter("outline_width", _outline_width)

	_outline_mat_detail = ShaderMaterial.new()
	_outline_mat_detail.shader = OutlineHullShader
	_outline_mat_detail.set_shader_parameter("outline_color", Color(0.04, 0.04, 0.04, 1.0))
	_outline_mat_detail.set_shader_parameter("outline_width", _outline_width * DETAIL_OUTLINE_SCALE)

	_mat_skin = _make_toon_mat()
	# 3D nose uses pure matte 2-tone cel shading with NO hull outline (zero double contour!)
	_mat_nose_3d = ShaderMaterial.new()
	_mat_nose_3d.shader = CelToonShader
	_mat_nose_3d.next_pass = null

	_mat_sleeve = _make_toon_mat()
	_mat_collar = _make_toon_mat(_outline_mat_detail)
	_mat_shorts = _make_toon_mat()
	_mat_sock_l = _make_toon_mat()
	_mat_sock_r = _make_toon_mat()
	_mat_acc_a = _make_toon_mat(_outline_mat_detail)
	_mat_acc_b = _make_toon_mat(_outline_mat_detail)
	_mat_face_acc = _make_toon_mat(_outline_mat_detail)
	_mat_face_frame = _make_toon_mat(_outline_mat_detail)
	_mat_face_lens = _make_toon_mat(_outline_mat_detail)
	_mat_wristband = _make_toon_mat(_outline_mat_detail)
	_mat_glove_l = _make_toon_mat()
	_mat_glove_r = _make_toon_mat()
	_mat_kneepad = _make_toon_mat(_outline_mat_detail)
	_mat_cleat = _make_toon_mat(_outline_mat_detail)

	_mat_jersey = ShaderMaterial.new()
	_mat_jersey.shader = CelJerseyShader
	_mat_jersey.next_pass = _outline_mat

	_mat_hair = ShaderMaterial.new()
	_mat_hair.shader = CelHairShader
	_mat_hair.next_pass = _outline_mat

	# Decals (face and jersey numbers) use smooth alpha-blended mipmapped AA without hull outline
	_mat_face = ShaderMaterial.new()
	_mat_face.shader = CelDecalAlphaShader
	_mat_number = ShaderMaterial.new()
	_mat_number.shader = CelDecalAlphaShader


func _make_toon_mat(outline_pass: ShaderMaterial = null) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = CelToonShader
	sm.next_pass = outline_pass if outline_pass != null else _outline_mat
	return sm


func _update_material_parameters() -> void:
	var p_col: Color = _kit.get_active_primary(_is_goalkeeper)
	var s_col: Color = _kit.get_active_secondary(_is_goalkeeper)
	var sh_col: Color = _kit.get_active_shorts(_is_goalkeeper)

	_mat_skin.set_shader_parameter("albedo_color", _appearance.skin_color)
	if _mat_nose_3d != null:
		_mat_nose_3d.set_shader_parameter("albedo_color", _appearance.skin_color)
	_mat_jersey.set_shader_parameter("primary_color", p_col)
	_mat_jersey.set_shader_parameter("secondary_color", s_col)
	_mat_jersey.set_shader_parameter("accent_color", _kit.accent_color)
	_mat_jersey.set_shader_parameter("pattern_id", clampi(_kit.jersey_pattern_id, 0, 7))
	_mat_sleeve.set_shader_parameter("albedo_color", s_col if (_is_goalkeeper and _kit.jersey_pattern_id == 5) else p_col)
	_mat_collar.set_shader_parameter("albedo_color", s_col)
	_mat_shorts.set_shader_parameter("albedo_color", sh_col)
	_mat_sock_l.set_shader_parameter("albedo_color", _appearance.sock_l_color)
	_mat_sock_r.set_shader_parameter("albedo_color", _appearance.sock_r_color)

	_mat_hair.set_shader_parameter("root_color", _appearance.hair_root_color)
	_mat_hair.set_shader_parameter("tip_color", _appearance.hair_tip_color)
	_mat_hair.set_shader_parameter("gradient_pos", _appearance.hair_gradient_pos)

	_mat_acc_a.set_shader_parameter("albedo_color", _appearance.head_acc_color_a)
	_mat_acc_b.set_shader_parameter("albedo_color", _appearance.head_acc_color_b)
	_mat_face_acc.set_shader_parameter("albedo_color", _appearance.face_acc_color)
	_mat_face_frame.set_shader_parameter("albedo_color", _appearance.face_acc_color)
	_mat_face_lens.set_shader_parameter("albedo_color", Color(0.95, 0.46, 0.10, 1.0))
	_mat_wristband.set_shader_parameter("albedo_color", _appearance.head_acc_color_b)
	_mat_glove_l.set_shader_parameter("albedo_color", _appearance.glove_l_color)
	_mat_glove_r.set_shader_parameter("albedo_color", _appearance.glove_r_color)
	_mat_kneepad.set_shader_parameter("albedo_color", Color(0.14, 0.16, 0.20, 1.0))
	_mat_cleat.set_shader_parameter("albedo_color", _appearance.cleat_color)


func _create_socket_attachments() -> void:
	_sockets.clear()
	_last_parts_sig = ""
	if _skeleton == null:
		return
	for sname: String in SOCKET_NAMES:
		var bone_idx: int = _skeleton.find_bone(sname)
		if bone_idx < 0:
			continue
		var ba: BoneAttachment3D = BoneAttachment3D.new()
		ba.name = sname + "_Attachment"
		ba.bone_name = sname
		_skeleton.add_child(ba)
		_sockets[sname] = ba


func _clear_socket(socket_name: String) -> void:
	var ba: BoneAttachment3D = _sockets.get(socket_name, null) as BoneAttachment3D
	if ba == null:
		return
	for child: Node in ba.get_children():
		ba.remove_child(child)
		child.queue_free()


func _attach_part(socket_name: String, category: String, part_id: String, role: String, mirror_x: bool = false) -> Node3D:
	var ba: BoneAttachment3D = _sockets.get(socket_name, null) as BoneAttachment3D
	if ba == null:
		return null
	var scene: PackedScene = _catalog.get_part_scene(category, part_id)
	if scene == null:
		return null
	var inst: Node3D = scene.instantiate() as Node3D
	if inst == null:
		return null
	inst.transform = Transform3D.IDENTITY
	inst.set_meta("modular_role", role)
	ba.add_child(inst)
	if mirror_x:
		_mirror_meshes_in_subtree(inst)
	_apply_materials_recursive(inst, role)
	return inst


func _find_socket_child(socket_name: String, role: String) -> Node3D:
	var ba: BoneAttachment3D = _sockets.get(socket_name, null) as BoneAttachment3D
	if ba == null:
		return null
	for child: Node in ba.get_children():
		if child.has_meta("modular_role") and str(child.get_meta("modular_role")) == role:
			return child as Node3D
	return null


func _rebuild_modular_parts() -> void:
	var use_gloves: bool = _appearance.use_gk_gloves or _is_goalkeeper
	var hand_part: String = "glove_gk_chunky" if use_gloves else "hand_default"
	var parts_sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%d" % [
		_appearance.head_id,
		_appearance.torso_id,
		_appearance.hair_id,
		_appearance.head_acc_id,
		_appearance.face_acc_id,
		hand_part,
		str(_appearance.show_wristband_r),
		str(_appearance.show_wristband_l),
		str(_appearance.show_kneepad_l),
		str(_appearance.show_kneepad_r),
		_appearance.cleat_id,
		_bandage_mode,
	]
	if parts_sig == _last_parts_sig:
		return
	_last_parts_sig = parts_sig

	_attached_part_ids.clear()
	_torso_shadow_assigned = false
	for sname: String in SOCKET_NAMES:
		_clear_socket(sname)

	var head_node: Node3D = _attach_part("Socket_Head", "head", _appearance.head_id, "head")
	_attached_part_ids["head"] = _appearance.head_id
	_set_base_head_visible(head_node == null)

	_attach_part("Socket_Torso", "torso", _appearance.torso_id, "torso")
	_attached_part_ids["torso"] = _appearance.torso_id
	_attach_part("Socket_Head", "hair", _appearance.hair_id, "hair")
	_attached_part_ids["hair"] = _appearance.hair_id
	_attach_part("Socket_Head", "head_acc", _appearance.head_acc_id, "head_acc")
	_attached_part_ids["head_acc"] = _appearance.head_acc_id
	_attach_part("Socket_Head", "face_acc", _appearance.face_acc_id, "face_acc")
	_attached_part_ids["face_acc"] = _appearance.face_acc_id

	if _bandage_mode == 1 and _appearance.face_acc_id != "face_nose_tape":
		_attach_part("Socket_Head", "face_acc", "face_nose_tape", "face_tape", false)
		_attached_part_ids["bandage"] = "face_nose_tape"
	elif _bandage_mode == 2:
		_attach_part("Socket_Head", "face_acc", "face_cheek_tape", "face_tape", true)
		_attached_part_ids["bandage"] = "face_cheek_tape_l"
	elif _bandage_mode == 3 and _appearance.face_acc_id != "face_cheek_tape":
		_attach_part("Socket_Head", "face_acc", "face_cheek_tape", "face_tape", false)
		_attached_part_ids["bandage"] = "face_cheek_tape_r"

	_attach_part("Socket_Hand_R", "hand", hand_part, "hand_r", false)
	_attach_part("Socket_Hand_L", "hand", hand_part, "hand_l", true)
	_attached_part_ids["hand"] = hand_part

	if _appearance.show_wristband_r:
		_attach_part("Socket_Hand_R", "wristband", "wristband_band", "wristband", false)
	if _appearance.show_wristband_l:
		_attach_part("Socket_Hand_L", "wristband", "wristband_band", "wristband", true)

	if _appearance.show_kneepad_l:
		_attach_part("Socket_Knee_L", "kneepad", "kneepad_sport", "kneepad", false)
	if _appearance.show_kneepad_r:
		_attach_part("Socket_Knee_R", "kneepad", "kneepad_sport", "kneepad", false)

	_attach_part("Socket_Foot_R", "cleat", _appearance.cleat_id, "cleat", false)
	_attach_part("Socket_Foot_L", "cleat", _appearance.cleat_id, "cleat", true)
	_attached_part_ids["cleat"] = _appearance.cleat_id
	_update_base_sleeves(_appearance.torso_id)


func _set_base_head_visible(vis: bool) -> void:
	if _base_instance == null:
		return
	for hn: String in ["Head", "Face_Decal", "Nose_3D", "Ear_L", "Ear_R"]:
		var node: Node3D = _find_node_by_name(_base_instance, hn) as Node3D
		if node != null:
			node.visible = vis
			if node is GeometryInstance3D and not vis:
				(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _find_active_nose_3d() -> Node3D:
	var head_child: Node3D = _find_socket_child("Socket_Head", "head")
	if head_child != null:
		for n: Node in head_child.find_children("*", "MeshInstance3D", true, false):
			if n.name.begins_with("Nose_3D"):
				return n as Node3D
	if _base_instance != null:
		var fb: Node = _find_node_by_name(_base_instance, "Nose_3D")
		if fb is Node3D:
			return fb as Node3D
	return null


func _sync_nose_3d() -> void:
	var nose_style: int = int(_face_cfg.get("nose_style", 0))
	var nose_scl: float = clampf(float(_face_cfg.get("nose_scale", 1.0)), 0.55, 1.55)
	var nose_pos_y: float = clampf(float(_face_cfg.get("nose_pos_y", 0.0)), -0.22, 0.22)
	var nose_node: Node3D = _find_active_nose_3d()
	if nose_node != null:
		if not nose_node.has_meta("rest_pos"):
			nose_node.set_meta("rest_pos", nose_node.position)
		var rest: Vector3 = nose_node.get_meta("rest_pos") as Vector3
		nose_node.visible = (nose_style != 4)
		nose_node.scale = Vector3.ONE * nose_scl
		nose_node.position = rest + Vector3(0.0, nose_pos_y * 0.16, 0.0)

	# Keep nose bandage following the nose bridge when user shifts nose height
	var ba: BoneAttachment3D = _sockets.get("Socket_Head", null) as BoneAttachment3D
	if ba != null:
		for child: Node in ba.get_children():
			var role: String = str(child.get_meta("modular_role")) if child.has_meta("modular_role") else ""
			if role == "face_tape" and str(_attached_part_ids.get("bandage", "")) == "face_nose_tape":
				if not child.has_meta("rest_pos"):
					child.set_meta("rest_pos", (child as Node3D).position)
				var tr: Vector3 = child.get_meta("rest_pos") as Vector3
				(child as Node3D).position = tr + Vector3(0.0, nose_pos_y * 0.14, 0.0)
			elif role == "face_acc" and str(_attached_part_ids.get("face_acc", "")) == "face_nose_tape":
				var cur_p: Vector3 = (child as Node3D).position
				if not child.has_meta("rest_pos_base"):
					child.set_meta("rest_pos_base", cur_p)
				var fr: Vector3 = child.get_meta("rest_pos_base") as Vector3
				(child as Node3D).position = Vector3(cur_p.x, fr.y + nose_pos_y * 0.14, cur_p.z)


func _update_base_sleeves(torso_id: String) -> void:
	if _base_instance == null:
		return
	var show_short: bool = (torso_id != "torso_sleeveless")
	var show_long: bool = (torso_id == "torso_long_sleeve")
	for sn: String in ["SleeveShort_L", "SleeveShort_R"]:
		var node: Node3D = _find_node_by_name(_base_instance, sn) as Node3D
		if node != null:
			node.visible = show_short
	for ln: String in ["SleeveLong_L", "SleeveLong_R"]:
		var node: Node3D = _find_node_by_name(_base_instance, ln) as Node3D
		if node != null:
			node.visible = show_long


func _find_node_by_name(root: Node, target_name: String) -> Node:
	if root.name == target_name:
		return root
	for child: Node in root.get_children():
		var found: Node = _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null


func _apply_materials_recursive(node: Node, role: String) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var sc: int = mi.mesh.get_surface_count()
			for si: int in range(sc):
				var src_mat: Material = mi.mesh.surface_get_material(si)
				var mname: String = src_mat.resource_name if src_mat != null else ""
				var target_mat: ShaderMaterial = _resolve_material_for_slot(mi.name, mname, role)
				if target_mat != null:
					mi.set_surface_override_material(si, target_mat)
			if shadow_budget_mode:
				var cast_it: bool = false
				if role == "head" and mi.name.begins_with("Head"):
					cast_it = true
				elif role == "base" and mi.name == "Head" and mi.visible:
					cast_it = true
				elif role == "torso" and not _torso_shadow_assigned:
					cast_it = true
					_torso_shadow_assigned = true
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_it else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mi.name.begins_with("Face_") or mi.name.begins_with("Number_") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child: Node in node.get_children():
		if role == "base" and child is BoneAttachment3D:
			continue
		_apply_materials_recursive(child, role)


func _resolve_material_for_slot(mesh_name: String, mat_name: String, role: String) -> ShaderMaterial:
	if mesh_name.begins_with("Face_Decal") or mat_name == "MAT_Face":
		return _mat_face
	if mesh_name.begins_with("Nose_3D"):
		return _mat_nose_3d
	if mesh_name.begins_with("Number_") or mat_name == "MAT_Number":
		return _mat_number
	if role == "hand_l":
		return _mat_glove_l if (_appearance.use_gk_gloves or _is_goalkeeper) else _mat_skin
	if role == "hand_r":
		return _mat_glove_r if (_appearance.use_gk_gloves or _is_goalkeeper) else _mat_skin
	if role == "wristband":
		return _mat_wristband
	if role == "face_tape":
		return _mat_face_acc
	if role == "face_acc":
		return _mat_face_lens if mat_name == "MAT_Acc_Secondary" else _mat_face_frame
	if role == "kneepad":
		return _mat_kneepad
	if role == "cleat":
		return _mat_acc_a if mat_name == "MAT_Acc_Primary" else _mat_cleat
	if mesh_name.begins_with("SleeveShort_"):
		return _mat_sleeve
	if mesh_name.begins_with("SleeveLong_"):
		return _mat_collar if _is_goalkeeper else _mat_sleeve

	match mat_name:
		"MAT_Skin":
			return _mat_skin
		"MAT_Jersey":
			return _mat_jersey
		"MAT_Jersey_Plain":
			return _mat_sleeve
		"MAT_Collar":
			return _mat_collar
		"MAT_Shorts":
			return _mat_shorts
		"MAT_Sock_L":
			return _mat_sock_l
		"MAT_Sock_R":
			return _mat_sock_r
		"MAT_Hair":
			return _mat_hair
		"MAT_Acc_Primary":
			return _mat_acc_a
		"MAT_Acc_Secondary":
			return _mat_acc_b
		"MAT_Gear":
			return _mat_glove_r
		"MAT_Cleat":
			return _mat_cleat
		_:
			return _mat_jersey if role == "torso" else (_mat_hair if role == "hair" else _mat_skin)


func _mirror_meshes_in_subtree(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			mi.mesh = _get_or_create_mirrored_x_mesh(mi.mesh)
	for child: Node in node.get_children():
		_mirror_meshes_in_subtree(child)


func _get_or_create_mirrored_x_mesh(src: Mesh) -> ArrayMesh:
	var key: int = src.get_instance_id()
	if _mirrored_mesh_cache.has(key):
		return _mirrored_mesh_cache[key] as ArrayMesh
	var out: ArrayMesh = ArrayMesh.new()
	for s_i: int in range(src.get_surface_count()):
		var arrays: Array = src.surface_get_arrays(s_i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
		for i: int in range(verts.size()):
			verts[i] = Vector3(-verts[i].x, verts[i].y, verts[i].z)
		for i: int in range(norms.size()):
			norms[i] = Vector3(-norms[i].x, norms[i].y, norms[i].z)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		if not idx.is_empty():
			for t: int in range(0, idx.size(), 3):
				var tmp: int = idx[t + 1]
				idx[t + 1] = idx[t + 2]
				idx[t + 2] = tmp
			arrays[Mesh.ARRAY_INDEX] = idx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var smat: Material = src.surface_get_material(s_i)
		if smat != null:
			out.surface_set_material(s_i, smat)
	_mirrored_mesh_cache[key] = out
	return out


func _ensure_shadow_disc() -> void:
	if _shadow_disc != null:
		return
	_shadow_disc = MeshInstance3D.new()
	_shadow_disc.name = "ContactShadowDisc"
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2(0.56, 0.44)
	_shadow_disc.mesh = quad
	_shadow_disc.position = Vector3(0.0, 0.01, 0.0)
	_shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var img: Image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y: int in range(256):
		for x: int in range(256):
			var dx: float = (float(x) - 127.5) / 120.0
			var dy: float = (float(y) - 127.5) / 120.0
			var dist: float = sqrt(dx * dx + dy * dy)
			var a: float = (1.0 - smoothstep(0.92, 0.96, dist)) * 0.38
			img.set_pixel(x, y, Color(0.04, 0.08, 0.06, a))
	img.generate_mipmaps()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow_disc.material_override = mat
	add_child(_shadow_disc)


# =============================================================================
# Procedural 2D Face & Jersey Number Texture Generators (Zero External PNGs)
# =============================================================================

func _update_number_texture(num: int, color: Color) -> void:
	# 1024x1024 bold anti-aliased sports digits with crisp outline + mipmaps + static cache
	var n: int = clampi(num, 0, 99)
	var num_sig: String = "%d|%s" % [n, color.to_html(true)]
	if num_sig == _last_number_sig:
		return
	_last_number_sig = num_sig
	if _number_tex_cache.has(num_sig):
		_mat_number.set_shader_parameter("albedo_tex", _number_tex_cache[num_sig] as ImageTexture)
		return
	var img: Image = Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var text: String = str(n)
	var outline: Color = Color(0.03, 0.03, 0.05, 1.0)
	var fill_col: Color = color
	if fill_col.get_luminance() < 0.16:
		outline = Color(0.98, 0.98, 0.99, 1.0)
	if text.length() == 1:
		_draw_digit_7seg(img, text.unicode_at(0) - 48, 224, 88, 576, 848, 196, outline)
		_draw_digit_7seg(img, text.unicode_at(0) - 48, 224, 88, 576, 848, 114, fill_col)
	else:
		_draw_digit_7seg(img, text.unicode_at(0) - 48, 48, 96, 432, 832, 166, outline)
		_draw_digit_7seg(img, text.unicode_at(1) - 48, 544, 96, 432, 832, 166, outline)
		_draw_digit_7seg(img, text.unicode_at(0) - 48, 48, 96, 432, 832, 92, fill_col)
		_draw_digit_7seg(img, text.unicode_at(1) - 48, 544, 96, 432, 832, 92, fill_col)
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	if _number_tex_cache.size() >= 64:
		_number_tex_cache.clear()
	_number_tex_cache[num_sig] = tex
	_mat_number.set_shader_parameter("albedo_tex", tex)


func _draw_digit_7seg(img: Image, digit: int, x: int, y: int, w: int, h: int, th: int, col: Color) -> void:
	# Segments: a(top), b(tr), c(br), d(bot), e(bl), f(tl), g(mid)
	const SEG_TABLE: Array[int] = [
		0b1111110, 0b0110000, 0b1101101, 0b1111001, 0b0110011,
		0b1011011, 0b1011111, 0b1110000, 0b1111111, 0b1111011,
	]
	var mask: int = SEG_TABLE[clampi(digit, 0, 9)]
	var mid_y: int = y + h / 2
	var pad: int = 64
	if (mask & 0b1000000) != 0:
		_draw_capsule(img, x + pad, y + pad, x + w - pad, y + pad, th * 0.5, col)
	if (mask & 0b0100000) != 0:
		_draw_capsule(img, x + w - pad, y + pad, x + w - pad, mid_y, th * 0.5, col)
	if (mask & 0b0010000) != 0:
		_draw_capsule(img, x + w - pad, mid_y, x + w - pad, y + h - pad, th * 0.5, col)
	if (mask & 0b0001000) != 0:
		_draw_capsule(img, x + pad, y + h - pad, x + w - pad, y + h - pad, th * 0.5, col)
	if (mask & 0b0000100) != 0:
		_draw_capsule(img, x + pad, mid_y, x + pad, y + h - pad, th * 0.5, col)
	if (mask & 0b0000010) != 0:
		_draw_capsule(img, x + pad, y + pad, x + pad, mid_y, th * 0.5, col)
	if (mask & 0b0000001) != 0:
		_draw_capsule(img, x + pad, mid_y, x + w - pad, mid_y, th * 0.5, col)


func _update_face_texture(expr: String) -> void:
	# 1024x1024 modular stylized cel-shaded face renderer with SDF AA + mipmaps + static cache.
	var eye_id: int = clampi(int(_face_cfg.get("eye_style", 0)), 0, 5)
	var brow_id: int = clampi(int(_face_cfg.get("brow_style", 0)), 0, 4)
	var nose_id: int = clampi(int(_face_cfg.get("nose_style", 0)), 0, 4)
	var mouth_id: int = clampi(int(_face_cfg.get("mouth_style", 0)), 0, 5)
	var iris: Color = _face_cfg.get("eye_color", Color(0.14, 0.13, 0.44, 1.0)) as Color
	var brow_col: Color = _face_cfg.get("brow_color", Color(0.06, 0.05, 0.06, 1.0)) as Color

	var eye_scl_raw: float = clampf(float(_face_cfg.get("eye_scale", 1.0)), 0.65, 1.45)
	var eye_pos_y_raw: float = clampf(float(_face_cfg.get("eye_pos_y", 0.0)), -0.22, 0.22)
	var eye_sep_raw: float = clampf(float(_face_cfg.get("eye_spacing", 0.0)), -0.18, 0.22)
	var brow_scl_raw: float = clampf(float(_face_cfg.get("brow_scale", 1.0)), 0.65, 1.45)
	var brow_pos_y_raw: float = clampf(float(_face_cfg.get("brow_pos_y", 0.0)), -0.22, 0.22)
	var nose_scl_raw: float = clampf(float(_face_cfg.get("nose_scale", 1.0)), 0.55, 1.55)
	var nose_pos_y_raw: float = clampf(float(_face_cfg.get("nose_pos_y", 0.0)), -0.22, 0.22)
	var mouth_scl_raw: float = clampf(float(_face_cfg.get("mouth_scale", 1.0)), 0.65, 1.45)
	var mouth_pos_y_raw: float = clampf(float(_face_cfg.get("mouth_pos_y", 0.0)), -0.22, 0.22)

	var face_sig: String = "%s|%d|%d|%d|%d|%s|%s|%d|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f" % [
		expr, eye_id, brow_id, nose_id, mouth_id,
		iris.to_html(true), brow_col.to_html(true), int(_show_blush),
		eye_scl_raw, eye_pos_y_raw, eye_sep_raw,
		brow_scl_raw, brow_pos_y_raw,
		nose_scl_raw, nose_pos_y_raw,
		mouth_scl_raw, mouth_pos_y_raw,
	]
	if face_sig == _last_face_sig:
		return
	_last_face_sig = face_sig
	if _face_tex_cache.has(face_sig):
		_mat_face.set_shader_parameter("albedo_tex", _face_tex_cache[face_sig] as ImageTexture)
		return

	var sz: int = 1024
	var s: float = 2.0
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var black: Color = Color(0.03, 0.03, 0.04, 1.0)
	var white: Color = Color(0.98, 0.98, 0.99, 1.0)
	var pupil: Color = Color(0.02, 0.02, 0.04, 1.0)

	var eye_scl: float = eye_scl_raw
	var eye_y_off: float = eye_pos_y_raw * float(sz)
	var eye_sep_off: float = eye_sep_raw * float(sz) * 0.5
	var brow_scl: float = brow_scl_raw
	var brow_y_off: float = brow_pos_y_raw * float(sz)
	var nose_scl: float = nose_scl_raw * 1.42
	var nose_y_off: float = nose_pos_y_raw * float(sz)
	var mouth_scl: float = mouth_scl_raw * 1.28
	var mouth_y_off: float = mouth_pos_y_raw * float(sz)

	if _show_blush:
		var blush: Color = Color(0.95, 0.46, 0.44, 0.45)
		_draw_ellipse(img, 74.0 * s, 248.0 * s - eye_y_off * 0.25, 48.0 * s, 25.0 * s, blush)
		_draw_ellipse(img, 438.0 * s, 248.0 * s - eye_y_off * 0.25, 48.0 * s, 25.0 * s, blush)

	# --- 1. EYES (Balanced spacing on head equator el ≈ -0.3°, 1024x1024 SDF AA) ---
	var ey_base: float = 168.0 * s - eye_y_off
	var ex_spread: float = clampf(118.0 * s + eye_sep_off, 62.0 * s, 180.0 * s)
	var erx: float = 64.0 * s * eye_scl
	var ery: float = 52.0 * s * eye_scl
	if eye_id == 1:
		erx = 52.0 * s * eye_scl
		ery = 54.0 * s * eye_scl
	elif eye_id == 2:
		erx = 68.0 * s * eye_scl
		ery = 38.0 * s * eye_scl
	elif eye_id == 3:
		erx = 68.0 * s * eye_scl
		ery = 64.0 * s * eye_scl
	elif eye_id == 5:
		erx = 66.0 * s * eye_scl
		ery = 44.0 * s * eye_scl

	if expr == "effort":
		ery *= 0.62
	elif expr == "focused":
		ery *= 0.86

	for side: float in [-1.0, 1.0]:
		var ex: float = 512.0 + side * ex_spread
		if eye_id == 4:
			_draw_capsule(img, ex - erx * 0.82, ey_base + ery * 0.24, ex, ey_base - ery * 0.52, 11.5 * s * eye_scl, black)
			_draw_capsule(img, ex, ey_base - ery * 0.52, ex + erx * 0.82, ey_base + ery * 0.24, 11.5 * s * eye_scl, black)
		elif eye_id == 1:
			_draw_capsule(img, ex - erx * 0.92, ey_base - ery * 0.16, ex, ey_base - ery * 0.64, 9.5 * s * eye_scl, black)
			_draw_capsule(img, ex, ey_base - ery * 0.64, ex + erx * 0.92, ey_base - ery * 0.16, 9.5 * s * eye_scl, black)
			_draw_ellipse(img, ex, ey_base + 4.0 * s, erx * 0.72, ery * 0.72, black)
			_draw_ellipse(img, ex, ey_base + 8.0 * s, erx * 0.44, ery * 0.44, iris)
			_draw_ellipse(img, ex, ey_base + 8.0 * s, erx * 0.24, ery * 0.24, pupil)
			_draw_ellipse(img, ex - 12.0 * s * eye_scl, ey_base - 12.0 * s * eye_scl, 10.5 * s * eye_scl, 11.5 * s * eye_scl, white)
		elif eye_id == 0 or eye_id == 2:
			_draw_ellipse(img, ex, ey_base, erx + 9.0 * s, ery + 8.5 * s, black)
			_draw_ellipse(img, ex, ey_base + 2.0 * s, erx, ery - 2.0 * s, white)
			_draw_ellipse(img, ex - side * 5.0 * s, ey_base + 2.0 * s, ery * 0.66, ery * 0.74, iris)
			_draw_ellipse(img, ex - side * 5.0 * s, ey_base + 2.0 * s, ery * 0.30, ery * 0.34, pupil)
			_draw_ellipse(img, ex - side * 12.0 * s, ey_base - 11.0 * s, 10.5 * s * eye_scl, 10.5 * s * eye_scl, white)
			_draw_capsule(img, ex - side * (erx + 11.0 * s), ey_base - ery * 0.50, ex + side * (erx + 11.0 * s), ey_base - ery * 1.08, 10.0 * s * eye_scl, black)
		elif eye_id == 5:
			_draw_ellipse(img, ex, ey_base + 4.0 * s, erx + 8.5 * s, ery + 8.0 * s, black)
			_draw_ellipse(img, ex, ey_base + 7.0 * s, erx, ery - 4.0 * s, white)
			_draw_ellipse(img, ex, ey_base + 8.0 * s, ery * 0.62, ery * 0.66, iris)
			_draw_ellipse(img, ex, ey_base + 8.0 * s, ery * 0.28, ery * 0.30, pupil)
			_draw_ellipse(img, ex - 10.0 * s * eye_scl, ey_base - 3.0 * s, 8.8 * s * eye_scl, 8.8 * s * eye_scl, white)
			_draw_capsule(img, ex - erx - 9.0 * s, ey_base - ery * 0.44, ex + erx + 9.0 * s, ey_base - ery * 0.44, 11.0 * s * eye_scl, black)
		else:
			_draw_ellipse(img, ex, ey_base, erx + 8.5 * s, ery + 8.5 * s, black)
			_draw_ellipse(img, ex, ey_base, erx - 1.0 * s, ery - 1.0 * s, white)
			_draw_ellipse(img, ex, ey_base + 4.0 * s, ery * 0.62, ery * 0.70, iris)
			_draw_ellipse(img, ex, ey_base + 4.0 * s, ery * 0.30, ery * 0.34, pupil)
			_draw_ellipse(img, ex - 14.0 * s * eye_scl, ey_base - 16.0 * s * eye_scl, 12.0 * s * eye_scl, 13.0 * s * eye_scl, white)
			_draw_ellipse(img, ex + 12.0 * s * eye_scl, ey_base + 16.0 * s * eye_scl, 6.2 * s * eye_scl, 6.2 * s * eye_scl, white)
			_draw_capsule(img, ex - side * (erx + 4.0 * s), ey_base - ery * 0.86, ex + side * (erx + 12.0 * s), ey_base - ery * 1.02, 9.5 * s * eye_scl, black)

	# --- 2. EYEBROWS (Clean anti-aliased strokes: by_base=94, el ≈ +9.5°) ---
	var by_base: float = 94.0 * s - brow_y_off - eye_y_off * 0.55
	var b_half: float = 74.0 * s * brow_scl
	var b_thick: float = 13.0 * s * brow_scl
	var b_in_dy: float = 0.0
	var b_out_dy: float = 0.0
	match brow_id:
		0:
			b_in_dy = 22.0 * s * brow_scl
			b_out_dy = -20.0 * s * brow_scl
		1:
			b_in_dy = 0.0
			b_out_dy = 0.0
		2:
			b_in_dy = -16.0 * s * brow_scl
			b_out_dy = 14.0 * s * brow_scl
		3:
			b_thick = 19.0 * s * brow_scl
			b_in_dy = 18.0 * s * brow_scl
			b_out_dy = -16.0 * s * brow_scl
		4:
			b_thick = 8.2 * s * brow_scl
			b_in_dy = -6.0 * s * brow_scl
			b_out_dy = 6.0 * s * brow_scl

	if expr == "focused" or expr == "effort":
		b_in_dy += 22.0 * s
		b_out_dy -= 18.0 * s
	elif expr == "celebrate":
		b_in_dy -= 22.0 * s
		b_out_dy -= 12.0 * s

	for side: float in [-1.0, 1.0]:
		var bx: float = 512.0 + side * ex_spread
		var x_in: float = bx - side * b_half
		var x_out: float = bx + side * b_half
		_draw_capsule(img, x_in, by_base + b_in_dy, x_out, by_base + b_out_dy, b_thick + 2.5 * s, black)
		_draw_capsule(img, x_in, by_base + b_in_dy, x_out, by_base + b_out_dy, b_thick, brow_col)

	# --- 3. NOSE (Fine crisp vector stroke locked to 3D nose relief: ny=294, el=-17.0°) ---
	var ny: float = 294.0 * s - nose_y_off
	var n_stroke: float = 3.2 * s * nose_scl
	match nose_id:
		0: # Clássico em L fino e limpo
			_draw_capsule(img, 512.0 - 15.0 * s, ny - 22.0 * s * nose_scl, 512.0 - 26.0 * s, ny + 18.0 * s * nose_scl, n_stroke, black)
			_draw_capsule(img, 512.0 - 26.0 * s, ny + 18.0 * s * nose_scl, 512.0 - 8.0 * s, ny + 26.0 * s * nose_scl, n_stroke, black)
			_draw_capsule(img, 512.0 - 8.0 * s, ny + 26.0 * s * nose_scl, 512.0 + 12.0 * s, ny + 24.0 * s * nose_scl, n_stroke * 0.92, black)
		1: # Triângulo fino e limpo
			_draw_capsule(img, 512.0, ny - 20.0 * s * nose_scl, 512.0 - 22.0 * s, ny + 24.0 * s * nose_scl, n_stroke, black)
			_draw_capsule(img, 512.0 - 22.0 * s, ny + 24.0 * s * nose_scl, 512.0 + 22.0 * s, ny + 24.0 * s * nose_scl, n_stroke, black)
			_draw_capsule(img, 512.0, ny - 20.0 * s * nose_scl, 512.0 + 22.0 * s, ny + 24.0 * s * nose_scl, n_stroke * 0.85, black)
		2: # Botão sutil
			_draw_ellipse(img, 512.0 - 11.0 * s, ny + 20.0 * s * nose_scl, 5.2 * s * nose_scl, 4.0 * s * nose_scl, black)
			_draw_ellipse(img, 512.0 + 11.0 * s, ny + 20.0 * s * nose_scl, 5.2 * s * nose_scl, 4.0 * s * nose_scl, black)
		3: # Traço reto fino
			_draw_capsule(img, 512.0 - 12.0 * s, ny - 18.0 * s * nose_scl, 512.0 - 12.0 * s, ny + 22.0 * s * nose_scl, n_stroke, black)
		_: # 4 = Sem nariz
			pass

	# --- 4. MOUTH (Balanced 1:1.05 eye-nose / nose-mouth spacing: my=426, el ≈ -34.6°) ---
	var my: float = 426.0 * s - mouth_y_off
	var m_stroke: float = 5.4 * s * mouth_scl
	var eff_mouth: int = mouth_id
	if expr == "celebrate":
		eff_mouth = 2 if mouth_id != 3 else 3
	elif expr == "effort":
		eff_mouth = 0 if mouth_id != 3 else 3

	match eff_mouth:
		0: # Reta (limpa)
			_draw_capsule(img, 512.0 - 72.0 * s * mouth_scl, my, 512.0 + 72.0 * s * mouth_scl, my, m_stroke, black)
		1: # Sorriso leve
			_draw_capsule(img, 512.0 - 70.0 * s * mouth_scl, my - 11.0 * s * mouth_scl, 512.0, my + 18.0 * s * mouth_scl, m_stroke, black)
			_draw_capsule(img, 512.0, my + 18.0 * s * mouth_scl, 512.0 + 70.0 * s * mouth_scl, my - 11.0 * s * mouth_scl, m_stroke, black)
		2: # Sorriso aberto
			_draw_ellipse(img, 512.0, my, 58.0 * s * mouth_scl, 36.0 * s * mouth_scl, black)
			_draw_ellipse(img, 512.0, my, 50.0 * s * mouth_scl, 28.0 * s * mouth_scl, Color(0.54, 0.14, 0.14, 1.0))
			_draw_ellipse(img, 512.0, my + 16.0 * s * mouth_scl, 30.0 * s * mouth_scl, 13.0 * s * mouth_scl, Color(0.90, 0.36, 0.34, 1.0))
		3: # Sorridente com dentes
			_draw_ellipse(img, 512.0, my, 66.0 * s * mouth_scl, 30.0 * s * mouth_scl, black)
			_draw_ellipse(img, 512.0, my, 56.0 * s * mouth_scl, 21.0 * s * mouth_scl, white)
			_draw_capsule(img, 512.0 - 50.0 * s * mouth_scl, my, 512.0 + 50.0 * s * mouth_scl, my, 2.4 * s * mouth_scl, black)
		4: # Determinada (canto erguido)
			_draw_capsule(img, 512.0 - 62.0 * s * mouth_scl, my + 5.0 * s * mouth_scl, 512.0 + 18.0 * s * mouth_scl, my + 4.0 * s * mouth_scl, m_stroke, black)
			_draw_capsule(img, 512.0 + 18.0 * s * mouth_scl, my + 4.0 * s * mouth_scl, 512.0 + 72.0 * s * mouth_scl, my - 18.0 * s * mouth_scl, m_stroke, black)
		_: # 5 = Surpresa (O)
			_draw_ellipse(img, 512.0, my, 30.0 * s * mouth_scl, 34.0 * s * mouth_scl, black)
			_draw_ellipse(img, 512.0, my, 21.0 * s * mouth_scl, 25.0 * s * mouth_scl, Color(0.48, 0.12, 0.14, 1.0))

	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	if _face_tex_cache.size() >= 64:
		_face_tex_cache.clear()
	_face_tex_cache[face_sig] = tex
	_mat_face.set_shader_parameter("albedo_tex", tex)


func _blend_pixel_aa(img: Image, x: int, y: int, col: Color, cov: float) -> void:
	var src_a: float = clampf(col.a * cov, 0.0, 1.0)
	if src_a <= 0.002:
		return
	if src_a >= 0.998:
		img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
		return
	var dst: Color = img.get_pixel(x, y)
	var out_a: float = src_a + dst.a * (1.0 - src_a)
	if out_a <= 0.001:
		return
	var inv: float = 1.0 / out_a
	img.set_pixel(x, y, Color(
		(col.r * src_a + dst.r * dst.a * (1.0 - src_a)) * inv,
		(col.g * src_a + dst.g * dst.a * (1.0 - src_a)) * inv,
		(col.b * src_a + dst.b * dst.a * (1.0 - src_a)) * inv,
		out_a
	))


func _draw_ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var inv_rx: float = 1.0 / maxf(0.5, rx)
	var inv_ry: float = 1.0 / maxf(0.5, ry)
	var x0: int = maxi(0, int(cx - rx - 3.0))
	var x1: int = mini(img.get_width() - 1, int(cx + rx + 3.0))
	var y0: int = maxi(0, int(cy - ry - 3.0))
	var y1: int = mini(img.get_height() - 1, int(cy + ry + 3.0))
	var aa_pad: float = maxf(inv_rx, inv_ry) * 1.35
	for y: int in range(y0, y1 + 1):
		var dy: float = (float(y) - cy) * inv_ry
		for x: int in range(x0, x1 + 1):
			var dx: float = (float(x) - cx) * inv_rx
			var d: float = sqrt(dx * dx + dy * dy)
			if d < 1.0 + aa_pad:
				var cov: float = 1.0 - smoothstep(1.0 - aa_pad, 1.0 + aa_pad, d)
				_blend_pixel_aa(img, x, y, col, cov)


func _draw_capsule(img: Image, x0: float, y0: float, x1: float, y1: float, r: float, col: Color) -> void:
	var vx: float = x1 - x0
	var vy: float = y1 - y0
	var l2: float = vx * vx + vy * vy
	var bx0: int = maxi(0, int(minf(x0, x1) - r - 3.0))
	var bx1: int = mini(img.get_width() - 1, int(maxf(x0, x1) + r + 3.0))
	var by0: int = maxi(0, int(minf(y0, y1) - r - 3.0))
	var by1: int = mini(img.get_height() - 1, int(maxf(y0, y1) + r + 3.0))
	var outer: float = r + 1.1
	var outer_sq: float = outer * outer
	for y: int in range(by0, by1 + 1):
		for x: int in range(bx0, bx1 + 1):
			var t: float = 0.0 if l2 < 0.001 else clampf(((float(x) - x0) * vx + (float(y) - y0) * vy) / l2, 0.0, 1.0)
			var dx: float = float(x) - (x0 + vx * t)
			var dy: float = float(y) - (y0 + vy * t)
			var d_sq: float = dx * dx + dy * dy
			if d_sq <= outer_sq:
				var d: float = sqrt(d_sq)
				var cov: float = 1.0 - smoothstep(r - 0.9, outer, d)
				_blend_pixel_aa(img, x, y, col, cov)


func _find_node_of_type(root: Node, target_type: Variant) -> Node:
	if is_instance_of(root, target_type):
		return root
	for child: Node in root.get_children():
		var found: Node = _find_node_of_type(child, target_type)
		if found != null:
			return found
	return null
