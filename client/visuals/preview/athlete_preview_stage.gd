class_name AthletePreviewStage
extends Control

## Interactive 3D turntable preview stage (SubViewport) for CustomizationMenu.
## Headless-safe (never crashes when RenderingServer is dummy). Uses a single
## clean directional light matching PitchView to showcase 2-tone matte cel-shading.

const AthleteMiniatureScene: PackedScene = preload("res://client/visuals/athlete_miniature.tscn")
const AthleteMiniatureScript: GDScript = preload("res://client/athlete_miniature.gd")
const CelMatteShader: Shader = preload("res://client/shaders/cel_matte_2tone.gdshader")

var _built: bool = false
var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _stage_root: Node3D = null
var _turntable: Node3D = null
var _miniature: AthleteMiniatureScript = null
var _camera: Camera3D = null
var _dir_light: DirectionalLight3D = null

var _dragging: bool = false
var _yaw: float = -0.35
var _auto_rotate: bool = true
var _preview_expr: int = 0


func _ready() -> void:
	build_stage()


func _process(delta: float) -> void:
	if _turntable == null:
		return
	if _auto_rotate and not _dragging:
		_yaw += delta * 0.45
	_turntable.rotation.y = _yaw


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_auto_rotate = false
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_yaw += mm.relative.x * 0.015
		if _turntable != null:
			_turntable.rotation.y = _yaw
		accept_event()


func build_stage() -> void:
	if _built:
		return
	_built = true
	custom_minimum_size = Vector2(220.0, 210.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_viewport_container = get_node_or_null("PreviewViewportContainer") as SubViewportContainer
	if _viewport_container == null:
		_viewport_container = SubViewportContainer.new()
		_viewport_container.name = "PreviewViewportContainer"
		_viewport_container.stretch = true
		_viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_viewport_container)

	_viewport = _viewport_container.get_node_or_null("PreviewViewport") as SubViewport
	if _viewport == null:
		_viewport = SubViewport.new()
		_viewport.name = "PreviewViewport"
		_viewport.size = Vector2i(320, 220)
		_viewport.own_world_3d = true
		_viewport.transparent_bg = false
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_viewport_container.add_child(_viewport)

	_stage_root = _viewport.get_node_or_null("StageRoot") as Node3D
	if _stage_root == null:
		_stage_root = Node3D.new()
		_stage_root.name = "StageRoot"
		_viewport.add_child(_stage_root)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.19, 0.27, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.82, 0.90, 1.0)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var w_env: WorldEnvironment = WorldEnvironment.new()
	w_env.environment = env
	_stage_root.add_child(w_env)

	_dir_light = DirectionalLight3D.new()
	_dir_light.name = "PreviewSunLight"
	_dir_light.rotation_degrees = Vector3(-36.0, -32.0, 0.0)
	_dir_light.light_color = Color(1.0, 0.98, 0.94, 1.0)
	_dir_light.light_energy = 1.12
	_dir_light.shadow_enabled = true
	_dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_stage_root.add_child(_dir_light)

	_camera = Camera3D.new()
	_camera.name = "PreviewCamera"
	_camera.position = Vector3(1.85, 0.86, 0.0)
	_camera.look_at_from_position(Vector3(1.85, 0.86, 0.0), Vector3(0.0, 0.48, 0.0), Vector3.UP)
	_camera.fov = 38.0
	_camera.current = true
	_stage_root.add_child(_camera)

	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_turntable.rotation.y = _yaw
	_stage_root.add_child(_turntable)

	# Matte grass podium disc
	var podium_mesh: CylinderMesh = CylinderMesh.new()
	podium_mesh.top_radius = 0.56
	podium_mesh.bottom_radius = 0.60
	podium_mesh.height = 0.06
	podium_mesh.radial_segments = 24
	var podium_mat: ShaderMaterial = ShaderMaterial.new()
	podium_mat.shader = CelMatteShader
	podium_mat.set_shader_parameter("albedo_color", Color(0.22, 0.64, 0.27, 1.0))
	var podium_mi: MeshInstance3D = MeshInstance3D.new()
	podium_mi.name = "GrassPodium"
	podium_mi.mesh = podium_mesh
	podium_mi.material_override = podium_mat
	podium_mi.position = Vector3(0.0, -0.03, 0.0)
	podium_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turntable.add_child(podium_mi)

	_miniature = AthleteMiniatureScene.instantiate() as AthleteMiniatureScript
	_miniature.name = "PreviewAthlete"
	_turntable.add_child(_miniature)
	_miniature.setup(0, 0, false, 0)


func update_preview(
	slot_idx: int,
	is_gk: bool,
	primary: Color,
	secondary: Color,
	pattern: String,
	appearance_data: Dictionary
) -> void:
	build_stage()
	if _miniature == null:
		return
	var need_rebind: bool = (_miniature.is_goalkeeper != is_gk or _miniature.slot_index != slot_idx)
	if need_rebind:
		_miniature.setup(slot_idx, 0, is_gk, slot_idx)
	_miniature.apply_club_style(primary, secondary, pattern)
	_miniature.apply_appearance(appearance_data, slot_idx)
	_miniature.set_expression(_preview_expr)


func set_preview_expression(expr_id: int) -> void:
	_preview_expr = expr_id
	if _miniature != null:
		_miniature.set_expression(expr_id)


func set_auto_rotate(enabled: bool) -> void:
	_auto_rotate = enabled


func get_miniature() -> AthleteMiniatureScript:
	build_stage()
	return _miniature
