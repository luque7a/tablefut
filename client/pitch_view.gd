class_name PitchView
extends Node3D

## Vertical Slice 3D Diorama PitchView for Compatibility (WebGL) renderer
## (GDD v1.7 Sections 2, 3, 8.4 — zero 3D physics nodes, batched turf/grid, stylized miniatures).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const DioramaStadiumScript: GDScript = preload("res://client/diorama_stadium.gd")
const AthleteMiniatureScript: GDScript = preload("res://client/athlete_miniature.gd")
const AthleteMiniatureScene: PackedScene = preload("res://client/visuals/athlete_miniature.tscn")
const TurfShader: Shader = preload("res://client/shaders/diorama_turf.gdshader")
const NetShader: Shader = preload("res://client/shaders/diorama_net.gdshader")
const CelMatteShader: Shader = preload("res://client/shaders/cel_matte_2tone.gdshader")
const CelSoccerBallShader: Shader = preload("res://client/shaders/cel_soccer_ball.gdshader")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")

const LINE_HEIGHT: float = 0.012
const GRID_LINE_HEIGHT: float = 0.005
const LINE_THICKNESS: float = 0.055
const GOAL_POST_RADIUS: float = 0.055
const GOAL_CROSSBAR_HEIGHT: float = 1.35
const GOAL_DEPTH: float = 1.15
const PIECE_RADIUS: float = 0.34
const PIECE_HEIGHT: float = 0.65
const BALL_RADIUS: float = 0.18

var _built: bool = false
var _pitch_root: Node3D = null
var _lines_root: Node3D = null
var _goals_root: Node3D = null
var _pieces_root: Node3D = null
var _stadium: DioramaStadiumScript = null
var _turf_mesh_node: MeshInstance3D = null
var _turf_shader_mat: ShaderMaterial = null
var _net_shader_mat: ShaderMaterial = null

var _dir_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null

var _piece_nodes: Dictionary = {} # player_id (int) -> AthleteMiniature
var _ball_node: Node3D = null
var _ball_visual: Node3D = null
var _ball_loose_halo: MeshInstance3D = null
var _selected_player_id: int = -1

var _left_primary: Color = Color(0.14, 0.48, 0.92, 1.0)
var _left_secondary: Color = Color(0.96, 0.97, 0.98, 1.0)
var _left_pattern: String = "vertical_stripes"
var _left_preset_appearances: Array[Dictionary] = []
var _right_primary: Color = Color(0.90, 0.22, 0.22, 1.0)
var _right_secondary: Color = Color(0.98, 0.82, 0.16, 1.0)
var _right_pattern: String = "diagonal_sash"
var _right_preset_appearances: Array[Dictionary] = []

var _mat_line: ShaderMaterial = null
var _mat_grid: StandardMaterial3D = null
var _mat_ball: ShaderMaterial = null
var _mat_goal_frame: ShaderMaterial = null
var _grid_lines_node: MeshInstance3D = null


func _ready() -> void:
	build_pitch()


# ------------------------------------------------------------------------------
# Spatial Conversions (2D Sim <-> 3D World)
# ------------------------------------------------------------------------------
static func sim_to_world(sim_pos: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(sim_pos.x, height, sim_pos.y)


static func world_to_sim(world_pos: Vector3) -> Vector2:
	return Vector2(world_pos.x, world_pos.z)


static func snap_sim_to_cell(sim_pos: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(round(sim_pos.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X),
		clampi(int(round(sim_pos.y)), SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
	)


static func is_inside_pitch(sim_pos: Vector2) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	return (
		sim_pos.x >= SimConstantsScript.FIELD_MIN_X - eps
		and sim_pos.x <= SimConstantsScript.FIELD_MAX_X + eps
		and sim_pos.y >= SimConstantsScript.FIELD_MIN_Y - eps
		and sim_pos.y <= SimConstantsScript.FIELD_MAX_Y + eps
	)


# ------------------------------------------------------------------------------
# Diorama Pitch, Markings, Stadium & Compatibility Lighting Setup
# ------------------------------------------------------------------------------
func build_pitch() -> void:
	if _built:
		return
	_built = true

	_init_materials()

	_pitch_root = Node3D.new()
	_pitch_root.name = "PitchRoot"
	add_child(_pitch_root)

	_lines_root = Node3D.new()
	_lines_root.name = "PitchLines"
	_pitch_root.add_child(_lines_root)

	_goals_root = Node3D.new()
	_goals_root.name = "Goals"
	_pitch_root.add_child(_goals_root)

	_pieces_root = Node3D.new()
	_pieces_root.name = "PiecesRoot"
	add_child(_pieces_root)

	_build_lighting_and_environment()
	_build_stadium_and_turf()
	_build_grid_lines()
	_build_official_markings()
	_build_goals()
	_ensure_ball_node()


func _init_materials() -> void:
	_mat_line = ShaderMaterial.new()
	_mat_line.shader = CelMatteShader
	_mat_line.set_shader_parameter("albedo_color", FuticBrandScript.CHALK)
	_mat_line.set_shader_parameter("shadow_strength", 0.30)

	_mat_grid = StandardMaterial3D.new()
	_mat_grid.albedo_color = Color(FuticBrandScript.CHALK, 0.16)
	_mat_grid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_grid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_ball = ShaderMaterial.new()
	_mat_ball.shader = CelSoccerBallShader

	_mat_goal_frame = ShaderMaterial.new()
	_mat_goal_frame.shader = CelMatteShader
	_mat_goal_frame.set_shader_parameter("albedo_color", FuticBrandScript.CHALK)
	_mat_goal_frame.set_shader_parameter("shadow_strength", 0.32)

	_turf_shader_mat = ShaderMaterial.new()
	_turf_shader_mat.shader = TurfShader

	_net_shader_mat = ShaderMaterial.new()
	_net_shader_mat.shader = NetShader


func _build_lighting_and_environment() -> void:
	# Single clean shadow-casting directional key light (SHADOW_ORTHOGONAL — WebGL optimal & crisp cel-shading)
	_dir_light = DirectionalLight3D.new()
	_dir_light.name = "DioramaSunLight"
	_dir_light.position = Vector3(11.0, 17.5, 6.0)
	_dir_light.rotation_degrees = Vector3(-50.0, -34.0, 0.0)
	_dir_light.light_color = Color(1.0, 0.98, 0.94, 1.0)
	_dir_light.light_energy = 1.08
	_dir_light.shadow_enabled = true
	_dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_dir_light.directional_shadow_max_distance = 44.0
	_dir_light.shadow_bias = 0.03
	_dir_light.shadow_normal_bias = 0.85
	add_child(_dir_light)

	# No secondary fill light — keeps 2-tone matte cel-shading razor clean
	_fill_light = null

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = FuticBrandScript.NIGHT_TURF
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.82, 0.90, 1.0)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.sdfgi_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.volumetric_fog_enabled = false

	_world_env = WorldEnvironment.new()
	_world_env.name = "DioramaEnvironment"
	_world_env.environment = env
	add_child(_world_env)


func _build_stadium_and_turf() -> void:
	_stadium = DioramaStadiumScript.new()
	_stadium.name = "DioramaStadium"
	_pitch_root.add_child(_stadium)
	_stadium.build_stadium()
	_stadium.apply_team_colors(_left_primary, _left_secondary, _right_primary, _right_secondary)

	# Single 23x13 turf PlaneMesh driven by procedural Compatibility mowing/wear shader
	var turf_plane: PlaneMesh = PlaneMesh.new()
	turf_plane.size = Vector2(float(SimConstantsScript.GRID_COLS), float(SimConstantsScript.GRID_ROWS))
	turf_plane.subdivide_width = 1
	turf_plane.subdivide_depth = 1

	_turf_mesh_node = MeshInstance3D.new()
	_turf_mesh_node.name = "TurfPitch"
	_turf_mesh_node.mesh = turf_plane
	_turf_mesh_node.material_override = _turf_shader_mat
	_turf_mesh_node.position = Vector3(11.0, 0.0, 6.0)
	_turf_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pitch_root.add_child(_turf_mesh_node)


func _build_grid_lines() -> void:
	# Batch all 24 vertical + 14 horizontal tactical grid strips into ONE ArrayMesh draw call
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var min_x: float = SimConstantsScript.FIELD_MIN_X
	var max_x: float = SimConstantsScript.FIELD_MAX_X
	var min_y: float = SimConstantsScript.FIELD_MIN_Y
	var max_y: float = SimConstantsScript.FIELD_MAX_Y
	var half_w: float = 0.01

	for x_i: int in range(SimConstantsScript.GRID_COLS + 1):
		var x_edge: float = min_x + float(x_i)
		_append_quad_strip(st, Vector2(x_edge, min_y), Vector2(x_edge, max_y), half_w, GRID_LINE_HEIGHT)

	for y_i: int in range(SimConstantsScript.GRID_ROWS + 1):
		var y_edge: float = min_y + float(y_i)
		_append_quad_strip(st, Vector2(min_x, y_edge), Vector2(max_x, y_edge), half_w, GRID_LINE_HEIGHT)

	var batch_mesh: ArrayMesh = st.commit()
	var grid_mi: MeshInstance3D = MeshInstance3D.new()
	grid_mi.name = "GridLinesBatch"
	grid_mi.mesh = batch_mesh
	grid_mi.material_override = _mat_grid
	grid_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid_lines_node = grid_mi
	_lines_root.add_child(grid_mi)


func set_shadows_enabled(enabled: bool) -> void:
	build_pitch()
	if _dir_light != null:
		_dir_light.shadow_enabled = enabled


func are_shadows_enabled() -> bool:
	build_pitch()
	return _dir_light != null and _dir_light.shadow_enabled


func set_grid_visible(vis: bool) -> void:
	build_pitch()
	if _grid_lines_node != null:
		_grid_lines_node.visible = vis


func is_grid_visible() -> bool:
	build_pitch()
	return _grid_lines_node != null and _grid_lines_node.visible


func set_grid_opacity(alpha: float) -> void:
	build_pitch()
	if _mat_grid != null:
		var c: Color = _mat_grid.albedo_color
		c.a = clampf(alpha, 0.05, 0.50)
		_mat_grid.albedo_color = c


func get_grid_opacity() -> float:
	build_pitch()
	return _mat_grid.albedo_color.a if _mat_grid != null else 0.18


func set_stadium_details_enabled(enabled: bool) -> void:
	build_pitch()
	if _stadium != null:
		_stadium.set_details_enabled(enabled)


func are_stadium_details_enabled() -> bool:
	build_pitch()
	return _stadium != null and _stadium.are_details_enabled()


func apply_graphics_settings(settings: GameSettingsScript) -> void:
	if settings == null:
		return
	build_pitch()
	set_shadows_enabled(settings.shadows_enabled)
	set_grid_visible(settings.grid_visible)
	set_grid_opacity(settings.grid_opacity)
	set_stadium_details_enabled(settings.stadium_details_enabled)


func _append_quad_strip(
	st: SurfaceTool,
	a: Vector2,
	b: Vector2,
	half_w: float,
	height_y: float
) -> void:
	var dir: Vector2 = b - a
	var len_v: float = dir.length()
	if len_v <= 1e-5:
		return
	var u_dir: Vector2 = dir / len_v
	var n_dir: Vector2 = Vector2(-u_dir.y, u_dir.x) * half_w
	var v0: Vector3 = Vector3(a.x - n_dir.x, height_y, a.y - n_dir.y)
	var v1: Vector3 = Vector3(a.x + n_dir.x, height_y, a.y + n_dir.y)
	var v2: Vector3 = Vector3(b.x + n_dir.x, height_y, b.y + n_dir.y)
	var v3: Vector3 = Vector3(b.x - n_dir.x, height_y, b.y - n_dir.y)

	st.set_normal(Vector3.UP)
	st.add_vertex(v0)
	st.set_normal(Vector3.UP)
	st.add_vertex(v1)
	st.set_normal(Vector3.UP)
	st.add_vertex(v2)

	st.set_normal(Vector3.UP)
	st.add_vertex(v0)
	st.set_normal(Vector3.UP)
	st.add_vertex(v2)
	st.set_normal(Vector3.UP)
	st.add_vertex(v3)


func _build_official_markings() -> void:
	var min_x: float = SimConstantsScript.FIELD_MIN_X
	var max_x: float = SimConstantsScript.FIELD_MAX_X
	var min_y: float = SimConstantsScript.FIELD_MIN_Y
	var max_y: float = SimConstantsScript.FIELD_MAX_Y

	# Outer touchlines & goal lines
	_add_rect_outline(Rect2(min_x, min_y, max_x - min_x, max_y - min_y), LINE_THICKNESS, "OuterBoundary")

	# Halfway line & center circle (radius 2.0)
	_add_flat_segment(Vector2(SimConstantsScript.MIDFIELD_X, min_y), Vector2(SimConstantsScript.MIDFIELD_X, max_y), LINE_THICKNESS, LINE_HEIGHT, _mat_line, "HalfwayLine")
	_add_spot_marker(SimConstantsScript.KICKOFF_POS, 0.14, "KickoffSpot")
	_add_circle_outline(SimConstantsScript.KICKOFF_POS, 2.0, 32, LINE_THICKNESS, "CenterCircle")

	# Penalty Areas (4x9: [-0.5, 3.5]x[1.5, 10.5] and [18.5, 22.5]x[1.5, 10.5])
	_add_rect_outline(SimConstantsScript.PENALTY_AREA_LEFT, LINE_THICKNESS, "PenaltyAreaLeft")
	_add_rect_outline(SimConstantsScript.PENALTY_AREA_RIGHT, LINE_THICKNESS, "PenaltyAreaRight")

	# Goal Areas (2x5: [-0.5, 1.5]x[3.5, 8.5] and [20.5, 22.5]x[3.5, 8.5])
	_add_rect_outline(SimConstantsScript.GOAL_AREA_LEFT, LINE_THICKNESS, "GoalAreaLeft")
	_add_rect_outline(SimConstantsScript.GOAL_AREA_RIGHT, LINE_THICKNESS, "GoalAreaRight")

	# Penalty Spots ((3.0, 6.0) and (19.0, 6.0)) + subtle penalty arcs & corner quarter-arcs
	_add_spot_marker(SimConstantsScript.PENALTY_SPOT_LEFT, 0.11, "PenaltySpotLeft")
	_add_spot_marker(SimConstantsScript.PENALTY_SPOT_RIGHT, 0.11, "PenaltySpotRight")
	_add_arc_outline(SimConstantsScript.PENALTY_SPOT_LEFT, 1.4, -0.78, 0.78, 12, LINE_THICKNESS, "PenaltyArcLeft")
	_add_arc_outline(SimConstantsScript.PENALTY_SPOT_RIGHT, 1.4, PI - 0.78, PI + 0.78, 12, LINE_THICKNESS, "PenaltyArcRight")
	_add_arc_outline(Vector2(min_x, min_y), 0.45, 0.0, PI * 0.5, 8, LINE_THICKNESS, "CornerArcTL")
	_add_arc_outline(Vector2(max_x, min_y), 0.45, PI * 0.5, PI, 8, LINE_THICKNESS, "CornerArcTR")
	_add_arc_outline(Vector2(max_x, max_y), 0.45, PI, PI * 1.5, 8, LINE_THICKNESS, "CornerArcBR")
	_add_arc_outline(Vector2(min_x, max_y), 0.45, PI * 1.5, TAU, 8, LINE_THICKNESS, "CornerArcBL")


func _build_goals() -> void:
	_create_single_goal(SimConstantsScript.GOAL_LEFT_X, -1.0, "GoalLeft")
	_create_single_goal(SimConstantsScript.GOAL_RIGHT_X, 1.0, "GoalRight")


func _create_single_goal(goal_x: float, out_dir_x: float, goal_name: String) -> void:
	var g_root: Node3D = Node3D.new()
	g_root.name = goal_name
	_goals_root.add_child(g_root)

	var min_z: float = SimConstantsScript.GOAL_MIN_Y
	var max_z: float = SimConstantsScript.GOAL_MAX_Y
	var width_z: float = SimConstantsScript.GOAL_WIDTH # 5.0
	var center_z: float = 0.5 * (min_z + max_z)
	var back_x: float = goal_x + out_dir_x * GOAL_DEPTH

	var post_mesh: CylinderMesh = CylinderMesh.new()
	post_mesh.top_radius = GOAL_POST_RADIUS
	post_mesh.bottom_radius = GOAL_POST_RADIUS
	post_mesh.height = GOAL_CROSSBAR_HEIGHT
	post_mesh.radial_segments = 12

	for idx: int in range(2):
		var z_pos: float = min_z if idx == 0 else max_z
		var post: MeshInstance3D = MeshInstance3D.new()
		post.name = "Post_%d" % idx
		post.mesh = post_mesh
		post.material_override = _mat_goal_frame
		post.position = Vector3(goal_x, GOAL_CROSSBAR_HEIGHT * 0.5, z_pos)
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		g_root.add_child(post)

		# Rear stanchion post & side ground/top support bars
		var rear_post: MeshInstance3D = MeshInstance3D.new()
		rear_post.name = "RearStanchion_%d" % idx
		rear_post.mesh = post_mesh
		rear_post.material_override = _mat_goal_frame
		rear_post.position = Vector3(back_x, GOAL_CROSSBAR_HEIGHT * 0.5, z_pos)
		rear_post.scale = Vector3(0.70, 1.0, 0.70)
		rear_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_root.add_child(rear_post)

		var side_bar_mesh: BoxMesh = BoxMesh.new()
		side_bar_mesh.size = Vector3(GOAL_DEPTH, 0.045, 0.045)
		var top_side: MeshInstance3D = MeshInstance3D.new()
		top_side.name = "TopSideBar_%d" % idx
		top_side.mesh = side_bar_mesh
		top_side.material_override = _mat_goal_frame
		top_side.position = Vector3(0.5 * (goal_x + back_x), GOAL_CROSSBAR_HEIGHT, z_pos)
		top_side.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_root.add_child(top_side)

		var bot_side: MeshInstance3D = MeshInstance3D.new()
		bot_side.name = "BottomSideBar_%d" % idx
		bot_side.mesh = side_bar_mesh
		bot_side.material_override = _mat_goal_frame
		bot_side.position = Vector3(0.5 * (goal_x + back_x), 0.025, z_pos)
		bot_side.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_root.add_child(bot_side)

	# Crossbar (spans exact 5.0 casas between z=3.5 and z=8.5)
	var bar_mesh: BoxMesh = BoxMesh.new()
	bar_mesh.size = Vector3(GOAL_POST_RADIUS * 2.0, GOAL_POST_RADIUS * 2.0, width_z + GOAL_POST_RADIUS * 2.0)
	var crossbar: MeshInstance3D = MeshInstance3D.new()
	crossbar.name = "Crossbar"
	crossbar.mesh = bar_mesh
	crossbar.material_override = _mat_goal_frame
	crossbar.position = Vector3(goal_x, GOAL_CROSSBAR_HEIGHT, center_z)
	crossbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	g_root.add_child(crossbar)

	# Rear ground bar
	var back_bar_mesh: BoxMesh = BoxMesh.new()
	back_bar_mesh.size = Vector3(0.05, 0.05, width_z)
	var back_bar: MeshInstance3D = MeshInstance3D.new()
	back_bar.name = "BackGroundBar"
	back_bar.mesh = back_bar_mesh
	back_bar.material_override = _mat_goal_frame
	back_bar.position = Vector3(back_x, 0.025, center_z)
	back_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g_root.add_child(back_bar)

	# Open-front 4-sided procedural woven net mesh (back + top + 2 sides)
	var net_mesh: ArrayMesh = _build_goal_net_mesh(goal_x, back_x, min_z, max_z, GOAL_CROSSBAR_HEIGHT)
	var net_node: MeshInstance3D = MeshInstance3D.new()
	net_node.name = "NetMesh"
	net_node.mesh = net_mesh
	net_node.material_override = _net_shader_mat
	net_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g_root.add_child(net_node)


func _build_goal_net_mesh(
	front_x: float,
	back_x: float,
	min_z: float,
	max_z: float,
	height_y: float
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var ftl: Vector3 = Vector3(front_x, height_y, min_z)
	var ftr: Vector3 = Vector3(front_x, height_y, max_z)
	var fbl: Vector3 = Vector3(front_x, 0.0, min_z)
	var fbr: Vector3 = Vector3(front_x, 0.0, max_z)
	var btl: Vector3 = Vector3(back_x, height_y, min_z)
	var btr: Vector3 = Vector3(back_x, height_y, max_z)
	var bbl: Vector3 = Vector3(back_x, 0.0, min_z)
	var bbr: Vector3 = Vector3(back_x, 0.0, max_z)

	# Back wall (5.0 wide x 1.35 high)
	_append_uv_quad(st, bbl, bbr, btr, btl, Vector2(3.6, 1.0))
	# Top roof (1.15 deep x 5.0 wide)
	_append_uv_quad(st, ftl, ftr, btr, btl, Vector2(3.6, 0.9))
	# Left side wall (1.15 deep x 1.35 high)
	_append_uv_quad(st, fbl, bbl, btl, ftl, Vector2(0.9, 1.0))
	# Right side wall
	_append_uv_quad(st, fbr, bbr, btr, ftr, Vector2(0.9, 1.0))

	return st.commit()


func _append_uv_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv_scale: Vector2
) -> void:
	var n: Vector3 = (p1 - p0).cross(p3 - p0).normalized()
	if n.length_squared() < 1e-6:
		n = Vector3.UP

	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_uv(Vector2(uv_scale.x, 0.0))
	st.add_vertex(p1)
	st.set_normal(n)
	st.set_uv(Vector2(uv_scale.x, uv_scale.y))
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_uv(Vector2(uv_scale.x, uv_scale.y))
	st.add_vertex(p2)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, uv_scale.y))
	st.add_vertex(p3)


func _add_rect_outline(rect: Rect2, thickness: float, label: String) -> void:
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	_add_flat_segment(Vector2(x0, y0), Vector2(x1, y0), thickness, LINE_HEIGHT, _mat_line, "%s_Top" % label)
	_add_flat_segment(Vector2(x0, y1), Vector2(x1, y1), thickness, LINE_HEIGHT, _mat_line, "%s_Bot" % label)
	_add_flat_segment(Vector2(x0, y0), Vector2(x0, y1), thickness, LINE_HEIGHT, _mat_line, "%s_Left" % label)
	_add_flat_segment(Vector2(x1, y0), Vector2(x1, y1), thickness, LINE_HEIGHT, _mat_line, "%s_Right" % label)


func _add_circle_outline(center: Vector2, radius: float, segments: int, thickness: float, label: String) -> void:
	_add_arc_outline(center, radius, 0.0, TAU, segments, thickness, label)


func _add_arc_outline(
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float,
	segments: int,
	thickness: float,
	label: String
) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_t: float = thickness * 0.5
	for i: int in range(segments):
		var a0: float = lerpf(start_angle, end_angle, float(i) / float(segments))
		var a1: float = lerpf(start_angle, end_angle, float(i + 1) / float(segments))
		var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
		var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * radius
		_append_quad_strip(st, p0, p1, half_t, LINE_HEIGHT)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = _mat_line
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines_root.add_child(mi)


func _add_spot_marker(pos: Vector2, radius: float, label: String) -> void:
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.006
	disc.radial_segments = 12
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = label
	mi.mesh = disc
	mi.material_override = _mat_line
	mi.position = Vector3(pos.x, LINE_HEIGHT, pos.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines_root.add_child(mi)


func _add_flat_segment(
	a: Vector2,
	b: Vector2,
	thickness: float,
	height_y: float,
	mat: Material,
	seg_name: String
) -> void:
	var diff: Vector2 = b - a
	var length: float = diff.length()
	if length <= 1e-5:
		return
	var mid: Vector2 = (a + b) * 0.5
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(length + thickness * 0.5, 0.004, thickness)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = seg_name
	mi.mesh = box
	mi.material_override = mat
	mi.position = Vector3(mid.x, height_y, mid.y)
	mi.rotation.y = -diff.angle()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines_root.add_child(mi)


# ------------------------------------------------------------------------------
# 12 Stylized Miniatures + Ball Synchronization, Animation & Frame Playback
# ------------------------------------------------------------------------------
func _ensure_ball_node() -> void:
	if _ball_node != null:
		return
	_ball_node = Node3D.new()
	_ball_node.name = "Ball"

	_ball_visual = Node3D.new()
	_ball_visual.name = "BallVisual"
	_ball_node.add_child(_ball_visual)

	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = BALL_RADIUS
	sphere.height = BALL_RADIUS * 2.0
	sphere.radial_segments = 24
	sphere.rings = 14
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "BallMesh"
	mi.mesh = sphere
	mi.material_override = _mat_ball
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_ball_visual.add_child(mi)

	_ball_node.position = sim_to_world(SimConstantsScript.KICKOFF_POS, BALL_RADIUS)
	var halo_mesh: CylinderMesh = CylinderMesh.new()
	halo_mesh.top_radius = 0.36
	halo_mesh.bottom_radius = 0.36
	halo_mesh.height = 0.012
	halo_mesh.radial_segments = 20
	var halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	halo_mat.albedo_color = Color(0.82, 1.0, 0.55, 0.88)
	halo_mat.emission_enabled = true
	halo_mat.emission = Color(0.82, 1.0, 0.55, 1.0)
	halo_mat.emission_energy_multiplier = 1.0
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ball_loose_halo = MeshInstance3D.new()
	_ball_loose_halo.name = "BallLooseHalo"
	_ball_loose_halo.mesh = halo_mesh
	_ball_loose_halo.material_override = halo_mat
	_ball_loose_halo.position = Vector3(0.0, -BALL_RADIUS + 0.014, 0.0)
	_ball_loose_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ball_node.add_child(_ball_loose_halo)
	_pieces_root.add_child(_ball_node)


func sync_from_match_state(state: MatchStateScript) -> void:
	build_pitch()
	_ensure_ball_node()
	if state == null:
		return

	_ball_node.position = sim_to_world(state.ball.position, BALL_RADIUS)

	var owner_p: PlayerStateScript = state.get_player(state.ball.owner_id) if state.ball.is_owned() else null
	if _ball_visual != null:
		if owner_p != null:
			var fwd: Vector2 = owner_p.facing.normalized() if owner_p.facing.length_squared() > 1e-6 else (
				Vector2.RIGHT if owner_p.team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT
			)
			_ball_visual.position = Vector3(fwd.x * 0.48, 0.0, fwd.y * 0.48)
		else:
			_ball_visual.position = Vector3.ZERO
	if _ball_loose_halo != null:
		_ball_loose_halo.visible = (owner_p == null)

	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		var mini: AthleteMiniatureScript = _get_or_create_piece(p)
		mini.set_display_name(p.player_name)
		mini.position = sim_to_world(p.position, 0.0)
		if p.facing.length_squared() > 1e-6:
			mini.rotation.y = -p.facing.angle()
		mini.reset_to_idle()
		mini.set_has_ball(p.has_ball)


func bind_playback_timeline(
	frames: Array[Dictionary],
	events: Array[Dictionary],
	stoppage_reason: String
) -> void:
	build_pitch()
	for pid_var: Variant in _piece_nodes.keys():
		var mini: AthleteMiniatureScript = _piece_nodes[pid_var] as AthleteMiniatureScript
		if mini != null:
			mini.bind_packet_timeline(frames, events, stoppage_reason)


func apply_interpolated_frame(frame_data: Dictionary) -> void:
	build_pitch()
	_ensure_ball_node()

	if frame_data.has("ball_pos") and frame_data["ball_pos"] is Vector2:
		var b_pos: Vector2 = frame_data["ball_pos"] as Vector2
		var b_height: float = float(frame_data.get("ball_height", BALL_RADIUS))
		var old_ball_sim: Vector2 = world_to_sim(_ball_node.position)
		var ball_delta: Vector2 = b_pos - old_ball_sim
		_ball_node.position = sim_to_world(b_pos, b_height)
		if _ball_visual != null and ball_delta.length_squared() > 1e-6:
			var roll_dist: float = ball_delta.length()
			var move_axis: Vector3 = Vector3(ball_delta.y, 0.0, -ball_delta.x).normalized()
			if move_axis.length_squared() > 1e-4:
				_ball_visual.rotate(move_axis, roll_dist / BALL_RADIUS)

	var frame_time: float = float(frame_data.get("time", 0.0))
	var ball_owner_id: int = int(frame_data.get("ball_owner_id", -1))
	if _ball_visual != null:
		_ball_visual.position = Vector3.ZERO
	if _ball_loose_halo != null:
		_ball_loose_halo.visible = (ball_owner_id < 0)
	var vel_map: Dictionary = frame_data.get("player_velocities", {}) as Dictionary

	var players_var: Variant = frame_data.get("players", {})
	if players_var is Dictionary:
		var p_dict: Dictionary = players_var as Dictionary
		for pid_var: Variant in p_dict.keys():
			var pid: int = int(pid_var)
			var mini: AthleteMiniatureScript = _piece_nodes.get(pid, null) as AthleteMiniatureScript
			if mini == null:
				continue
			var pos_val: Variant = p_dict[pid_var]
			if pos_val is Vector2:
				var new_pos: Vector2 = pos_val as Vector2
				var old_pos: Vector2 = world_to_sim(mini.position)
				var delta_pos: Vector2 = new_pos - old_pos
				var vel_vec: Vector2 = vel_map.get(pid_var, delta_pos * 60.0) as Vector2
				var speed: float = vel_vec.length()
				if vel_vec.length_squared() > 1e-4:
					mini.rotation.y = -vel_vec.angle()
				elif delta_pos.length_squared() > 1e-6:
					mini.rotation.y = -delta_pos.angle()
				mini.position = sim_to_world(new_pos, 0.0)
				mini.set_has_ball(pid == ball_owner_id)
				mini.update_animation(frame_time, speed, pid == ball_owner_id)


func set_selected_player(player_id: int) -> void:
	_selected_player_id = player_id
	for pid_var: Variant in _piece_nodes.keys():
		var pid: int = int(pid_var)
		var mini: AthleteMiniatureScript = _piece_nodes[pid_var] as AthleteMiniatureScript
		if mini != null:
			mini.set_selected(pid == player_id)


func apply_coop_ownership_visuals(
	state: MatchStateScript,
	controlled_team_id: int,
	local_peer_id: int,
	pid_to_owner: Dictionary,
	peer_meta: Dictionary,
	shared_gk_pid: int = -1
) -> void:
	if state == null:
		return
	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		var mini: AthleteMiniatureScript = _piece_nodes.get(p.player_id, null) as AthleteMiniatureScript
		if mini == null:
			continue
		if p.team_id != controlled_team_id:
			mini.set_coop_ownership_visual("none")
			continue
		if shared_gk_pid >= 0 and p.player_id == shared_gk_pid:
			mini.set_coop_ownership_visual("shared_gk", "[GK*]", Color(0.98, 0.88, 0.25, 1.0))
			continue
		var owner_pid: int = -1
		if pid_to_owner.has(p.player_id):
			owner_pid = int(pid_to_owner[p.player_id])
		elif pid_to_owner.has(str(p.player_id)):
			owner_pid = int(pid_to_owner[str(p.player_id)])
		if owner_pid == local_peer_id:
			mini.set_coop_ownership_visual("local_owner")
		elif owner_pid >= 0:
			var meta_d: Dictionary = peer_meta.get(str(owner_pid), {}) as Dictionary
			var dname: String = str(meta_d.get("display_name", "P%d" % owner_pid)).strip_edges()
			var tag: String = dname.substr(0, 4).to_upper()
			var col_hex: String = str(meta_d.get("color_hex", "#38BDF8"))
			mini.set_coop_ownership_visual("teammate", "[%s]" % tag, Color.from_string(col_hex, Color(0.22, 0.74, 0.97, 1.0)))
		else:
			mini.set_coop_ownership_visual("none")


func clear_coop_ownership_visuals() -> void:
	for pid_var: Variant in _piece_nodes.keys():
		var mini: AthleteMiniatureScript = _piece_nodes[pid_var] as AthleteMiniatureScript
		if mini != null:
			mini.set_coop_ownership_visual("none")


func get_selected_player_id() -> int:
	return _selected_player_id


func get_piece_node(player_id: int) -> Node3D:
	return _piece_nodes.get(player_id, null) as Node3D


func get_miniature(player_id: int) -> AthleteMiniatureScript:
	return _piece_nodes.get(player_id, null) as AthleteMiniatureScript


func get_ball_node() -> Node3D:
	return _ball_node


func get_piece_count() -> int:
	return _piece_nodes.size()


func get_diorama_stadium() -> DioramaStadiumScript:
	return _stadium


func _get_or_create_piece(p: PlayerStateScript) -> AthleteMiniatureScript:
	if _piece_nodes.has(p.player_id):
		return _piece_nodes[p.player_id] as AthleteMiniatureScript

	var mini: AthleteMiniatureScript = AthleteMiniatureScene.instantiate() as AthleteMiniatureScript
	mini.name = "Piece_%d" % p.player_id
	mini.setup(p.player_id, p.team_id, p.is_goalkeeper(), p.slot_index)
	mini.set_display_name(p.player_name)
	_apply_team_style_to_miniature(mini)
	mini.set_selected(p.player_id == _selected_player_id)

	_pieces_root.add_child(mini)
	_piece_nodes[p.player_id] = mini
	return mini


func _apply_team_style_to_miniature(mini: AthleteMiniatureScript) -> void:
	if mini == null:
		return
	var slot_i: int = mini.slot_index
	if mini.team_id == SimConstantsScript.TeamSide.LEFT:
		mini.apply_club_style(_left_primary, _left_secondary, _left_pattern)
		var app_l: Dictionary = _left_preset_appearances[slot_i] if slot_i >= 0 and slot_i < _left_preset_appearances.size() else {}
		mini.apply_appearance(app_l, slot_i)
	else:
		mini.apply_club_style(_right_primary, _right_secondary, _right_pattern)
		var app_r: Dictionary = _right_preset_appearances[slot_i] if slot_i >= 0 and slot_i < _right_preset_appearances.size() else {}
		mini.apply_appearance(app_r, slot_i)


static func resolve_distinct_away_kit(
	left_primary: Color,
	_left_secondary: Color,
	left_pattern: String,
	right_primary: Color,
	right_secondary: Color,
	right_pattern: String
) -> Dictionary:
	var dist: float = Vector3(
		left_primary.r - right_primary.r,
		left_primary.g - right_primary.g,
		left_primary.b - right_primary.b
	).length()
	if dist >= 0.52:
		var pat_ok: String = right_pattern
		if pat_ok == left_pattern and dist < 0.72:
			pat_ok = "diagonal_sash" if left_pattern != "diagonal_sash" else "horizontal_hoops"
		return {
			"primary": right_primary,
			"secondary": right_secondary,
			"pattern": pat_ok,
			"swapped": false,
		}

	var candidates: Array[Dictionary] = [
		{"primary": Color(0.86, 0.16, 0.20, 1.0), "secondary": Color(0.98, 0.82, 0.20, 1.0), "pattern": "diagonal_sash"},
		{"primary": Color(0.14, 0.44, 0.92, 1.0), "secondary": Color(0.96, 0.97, 0.99, 1.0), "pattern": "vertical_stripes"},
		{"primary": Color(0.95, 0.72, 0.10, 1.0), "secondary": Color(0.12, 0.13, 0.16, 1.0), "pattern": "horizontal_hoops"},
		{"primary": Color(0.12, 0.68, 0.34, 1.0), "secondary": Color(0.96, 0.98, 0.96, 1.0), "pattern": "solid"},
		{"primary": Color(0.54, 0.18, 0.84, 1.0), "secondary": Color(0.94, 0.94, 0.98, 1.0), "pattern": "diagonal_sash"},
		{"primary": Color(0.95, 0.96, 0.98, 1.0), "secondary": Color(0.10, 0.18, 0.36, 1.0), "pattern": "horizontal_hoops"},
	]
	var best: Dictionary = candidates[0]
	var best_dist: float = -1.0
	for cand: Dictionary in candidates:
		var c_p: Color = cand["primary"] as Color
		var d: float = Vector3(
			left_primary.r - c_p.r,
			left_primary.g - c_p.g,
			left_primary.b - c_p.b
		).length()
		if d > best_dist:
			best_dist = d
			best = cand

	var chosen_pat: String = str(best["pattern"])
	if chosen_pat == left_pattern:
		chosen_pat = "diagonal_sash" if left_pattern != "diagonal_sash" else "horizontal_hoops"

	return {
		"primary": best["primary"] as Color,
		"secondary": best["secondary"] as Color,
		"pattern": chosen_pat,
		"swapped": true,
	}


func get_team_colors() -> Dictionary:
	return {
		"left_primary": _left_primary,
		"left_secondary": _left_secondary,
		"left_pattern": _left_pattern,
		"right_primary": _right_primary,
		"right_secondary": _right_secondary,
		"right_pattern": _right_pattern,
	}


func apply_team_presets(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript
) -> void:
	build_pitch()
	_left_preset_appearances.clear()
	_right_preset_appearances.clear()
	if left_preset != null:
		_left_primary = left_preset.primary_color
		_left_secondary = left_preset.secondary_color
		_left_pattern = left_preset.uniform_pattern
		for pl: Variant in left_preset.players:
			if pl != null and pl.get("appearance") is Dictionary:
				_left_preset_appearances.append((pl.get("appearance") as Dictionary).duplicate(true))
			else:
				_left_preset_appearances.append({})
	if right_preset != null:
		_right_primary = right_preset.primary_color
		_right_secondary = right_preset.secondary_color
		_right_pattern = right_preset.uniform_pattern
		for pr: Variant in right_preset.players:
			if pr != null and pr.get("appearance") is Dictionary:
				_right_preset_appearances.append((pr.get("appearance") as Dictionary).duplicate(true))
			else:
				_right_preset_appearances.append({})

	var resolved_away: Dictionary = resolve_distinct_away_kit(
		_left_primary,
		_left_secondary,
		_left_pattern,
		_right_primary,
		_right_secondary,
		_right_pattern
	)
	_right_primary = resolved_away["primary"] as Color
	_right_secondary = resolved_away["secondary"] as Color
	_right_pattern = str(resolved_away["pattern"])

	if _stadium != null:
		_stadium.apply_team_colors(_left_primary, _left_secondary, _right_primary, _right_secondary)

	for pid_var: Variant in _piece_nodes.keys():
		var mini: AthleteMiniatureScript = _piece_nodes[pid_var] as AthleteMiniatureScript
		_apply_team_style_to_miniature(mini)


func validate_compatibility_lighting() -> Dictionary:
	build_pitch()
	var renderer: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	var goal_left_ok: bool = false
	var goal_right_ok: bool = false
	if _goals_root != null:
		var gl: Node3D = _goals_root.get_node_or_null("GoalLeft") as Node3D
		var gr: Node3D = _goals_root.get_node_or_null("GoalRight") as Node3D
		if gl != null:
			var p0: Node3D = gl.get_node_or_null("Post_0") as Node3D
			var p1: Node3D = gl.get_node_or_null("Post_1") as Node3D
			if p0 != null and p1 != null:
				goal_left_ok = absf(absf(p1.position.z - p0.position.z) - SimConstantsScript.GOAL_WIDTH) <= SimConstantsScript.EPSILON
		if gr != null:
			var r0: Node3D = gr.get_node_or_null("Post_0") as Node3D
			var r1: Node3D = gr.get_node_or_null("Post_1") as Node3D
			if r0 != null and r1 != null:
				goal_right_ok = absf(absf(r1.position.z - r0.position.z) - SimConstantsScript.GOAL_WIDTH) <= SimConstantsScript.EPSILON

	return {
		"renderer_is_compatibility": renderer == "gl_compatibility",
		"has_directional_light": _dir_light != null,
		"shadow_enabled": _dir_light != null and _dir_light.shadow_enabled,
		"shadow_mode_orthogonal": _dir_light != null and _dir_light.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL,
		"has_world_environment": _world_env != null and _world_env.environment != null,
		"piece_count": get_piece_count(),
		"ball_present": _ball_node != null,
		"goal_width_left_5": goal_left_ok,
		"goal_width_right_5": goal_right_ok,
	}


func get_diorama_performance_report() -> Dictionary:
	build_pitch()
	var stats: Dictionary = {
		"mesh_instances": 0,
		"shadow_casting_meshes": 0,
		"shadow_casting_lights": 0,
		"physics_3d_nodes": 0,
	}
	_collect_subtree_stats(self, stats)

	var env: Environment = _world_env.environment if _world_env != null else null
	var forward_features_off: bool = (
		env != null
		and not env.sdfgi_enabled
		and not env.ssao_enabled
		and not env.ssil_enabled
		and not env.ssr_enabled
		and not env.volumetric_fog_enabled
	)
	var stadium_metrics: Dictionary = _stadium.get_metrics() if _stadium != null else {}
	var renderer: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))

	return {
		"renderer_is_compatibility": renderer == "gl_compatibility",
		"turf_uses_shader": _turf_mesh_node != null and (_turf_mesh_node.material_override is ShaderMaterial),
		"stadium_built": bool(stadium_metrics.get("built", false)),
		"bleacher_stand_count": int(stadium_metrics.get("stand_count", 0)),
		"seat_multimesh_instances": int(stadium_metrics.get("seat_instance_count", 0)),
		"floodlight_count": int(stadium_metrics.get("floodlight_count", 0)),
		"corner_flag_count": int(stadium_metrics.get("corner_flag_count", 0)),
		"total_mesh_instances": int(stats["mesh_instances"]),
		"shadow_casting_meshes": int(stats["shadow_casting_meshes"]),
		"shadow_casting_lights": int(stats["shadow_casting_lights"]),
		"single_pass_orthogonal_shadow": (
			int(stats["shadow_casting_lights"]) == 1
			and _dir_light != null
			and _dir_light.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL
		),
		"forbidden_forward_features_disabled": forward_features_off,
		"has_physics_3d_nodes": int(stats["physics_3d_nodes"]) > 0,
	}


func _collect_subtree_stats(node: Node, stats: Dictionary) -> void:
	if node is MeshInstance3D:
		stats["mesh_instances"] = int(stats["mesh_instances"]) + 1
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			stats["shadow_casting_meshes"] = int(stats["shadow_casting_meshes"]) + 1
	elif node is Light3D:
		var l: Light3D = node as Light3D
		if l.shadow_enabled:
			stats["shadow_casting_lights"] = int(stats["shadow_casting_lights"]) + 1
	elif node is CollisionObject3D:
		stats["physics_3d_nodes"] = int(stats["physics_3d_nodes"]) + 1

	for child: Node in node.get_children():
		_collect_subtree_stats(child, stats)
