class_name AthleteMiniature
extends Node3D

## Stylized modular 3D tabletop miniature athlete for GL Compatibility (WebGL) renderer.
## Supports both instantiation from `res://client/visuals/athlete_miniature.tscn` and
## direct `AthleteMiniature.new()`, preserving all rig node paths and deterministic
## sub-tick scrubbing with AnimationPlayer + 2D facial expressions + cel-shading.

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AthleteAnimMachineScript: GDScript = preload("res://client/athlete_anim_machine.gd")
const AthleteAppearanceManagerScript: GDScript = preload("res://client/visuals/athlete_appearance_manager.gd")
const AthleteMeshFactoryScript: GDScript = preload("res://client/visuals/athlete_mesh_factory.gd")
const AthleteAtlasGeneratorScript: GDScript = preload("res://client/visuals/athlete_atlas_generator.gd")
const AthleteAnimLibraryScript: GDScript = preload("res://client/visuals/athlete_anim_library.gd")
const AtletaModularScript: GDScript = preload("res://client/modular/AtletaModular.gd")
const ModularPartCatalogScript: GDScript = preload("res://client/modular/data/ModularPartCatalog.gd")

const BASE_RADIUS: float = 0.34
const BASE_HEIGHT: float = 0.0
const LEG_HEIGHT: float = 0.20

var player_id: int = -1
var team_id: int = 0
var is_goalkeeper: bool = false
var slot_index: int = 0

var _built: bool = false
var _anim_machine: AthleteAnimMachineScript = AthleteAnimMachineScript.new()
var _appearance_manager: AthleteAppearanceManagerScript = null
var _modular_visual: AtletaModularScript = null
var _anim_player: AnimationPlayer = null

var _primary_color: Color = Color(0.14, 0.48, 0.92, 1.0)
var _secondary_color: Color = Color(0.96, 0.97, 0.98, 1.0)
var _uniform_pattern: String = "solid"
var _appearance_data: Dictionary = {}
var _is_celebrating_goal: bool = false

var _contact_shadow: MeshInstance3D = null
var _body_pivot: Node3D = null
var _torso_pivot: Node3D = null
var _head_pivot: Node3D = null
var _left_arm_pivot: Node3D = null
var _right_arm_pivot: Node3D = null
var _left_leg_pivot: Node3D = null
var _right_leg_pivot: Node3D = null
var _selection_ring: MeshInstance3D = null
var _coop_owner_ring: MeshInstance3D = null
var _coop_badge_label: Label3D = null
var _coop_ownership_mode: String = "none"
var _action_aura: MeshInstance3D = null
var _ball_owner_ring: MeshInstance3D = null
var _ball_beacon: MeshInstance3D = null
var _display_name: String = ""
var _name_label: Label3D = null
var _has_ball: bool = false
var _pulse_time: float = 0.0

var _mat_selection: StandardMaterial3D = null
var _mat_coop_owner: StandardMaterial3D = null
var _mat_aura: StandardMaterial3D = null
var _mat_ball_owner: StandardMaterial3D = null
var _mat_contact_shadow: StandardMaterial3D = null

var _last_clip_name: String = ""


static func uniform_pattern_to_int(pattern_name: String) -> int:
	return AthleteAppearanceManagerScript.uniform_pattern_to_int(pattern_name)


func setup(p_player_id: int, p_team_id: int, p_is_gk: bool, p_slot_index: int = -1) -> void:
	player_id = p_player_id
	team_id = p_team_id
	is_goalkeeper = p_is_gk
	slot_index = p_slot_index if p_slot_index >= 0 else (0 if p_is_gk else (maxi(0, p_player_id) % 6))
	_anim_machine.player_id = p_player_id
	_anim_machine.team_id = p_team_id
	_anim_machine.is_goalkeeper = p_is_gk
	_build_visuals()
	if _appearance_manager != null:
		_appearance_manager.bind_rig(self, is_goalkeeper, slot_index)
		_appearance_manager.apply_club_kit(_primary_color, _secondary_color, _uniform_pattern)
		_appearance_manager.apply_appearance(_appearance_data, slot_index)


func apply_club_style(
	primary: Color,
	secondary: Color,
	uniform_pattern: String = "solid"
) -> void:
	_primary_color = primary
	_secondary_color = secondary
	_uniform_pattern = uniform_pattern
	_build_visuals()
	if _appearance_manager != null:
		_appearance_manager.apply_club_kit(_primary_color, _secondary_color, _uniform_pattern)


func apply_appearance(appearance_data: Dictionary, p_slot_index: int = -1) -> void:
	if p_slot_index >= 0:
		slot_index = p_slot_index
	_appearance_data = appearance_data.duplicate(true)
	_build_visuals()
	if _appearance_manager != null:
		_appearance_manager.apply_appearance(_appearance_data, slot_index)


func set_expression(expr: int) -> void:
	_build_visuals()
	if _appearance_manager != null:
		_appearance_manager.set_expression(expr)


func get_expression() -> int:
	return _appearance_manager.get_expression() if _appearance_manager != null else 0


func set_celebrating_goal(celebrating: bool) -> void:
	_is_celebrating_goal = celebrating


func get_appearance_manager() -> AthleteAppearanceManagerScript:
	_build_visuals()
	return _appearance_manager


func get_animation_player() -> AnimationPlayer:
	_build_visuals()
	return _anim_player


func get_modular_visual() -> AtletaModularScript:
	_build_visuals()
	return _modular_visual


func get_club_style() -> Dictionary:
	return {
		"primary_color": _primary_color,
		"secondary_color": _secondary_color,
		"uniform_pattern": _uniform_pattern,
		"pattern_mode": uniform_pattern_to_int(_uniform_pattern),
		"is_goalkeeper": is_goalkeeper,
	}


func set_selected(selected: bool) -> void:
	_build_visuals()
	if _selection_ring != null:
		_selection_ring.visible = selected
	if _name_label != null:
		_name_label.modulate = Color(1.0, 0.94, 0.48, 1.0) if selected else Color(0.96, 0.98, 1.0, 0.96)


func is_selected() -> bool:
	return _selection_ring != null and _selection_ring.visible


func set_coop_ownership_visual(
	mode: String,
	badge_text: String = "",
	badge_color: Color = Color(0.22, 0.92, 1.0, 1.0)
) -> void:
	_build_visuals()
	_coop_ownership_mode = mode
	if _coop_owner_ring != null:
		_coop_owner_ring.visible = (mode == "local_owner" or mode == "shared_gk")
		if _mat_coop_owner != null:
			var ring_col: Color = Color(0.98, 0.88, 0.25, 0.95) if mode == "shared_gk" else Color(0.22, 0.96, 1.0, 0.95)
			_mat_coop_owner.albedo_color = ring_col
			_mat_coop_owner.emission = ring_col
	if _coop_badge_label != null:
		var show_badge: bool = ((mode == "teammate" or mode == "shared_gk") and not badge_text.is_empty())
		_coop_badge_label.visible = show_badge
		_coop_badge_label.text = badge_text
		_coop_badge_label.modulate = badge_color
		_update_name_label_transform()


func get_coop_ownership_mode() -> String:
	return _coop_ownership_mode


func set_display_name(p_name: String) -> void:
	_display_name = p_name.strip_edges()
	_build_visuals()
	if _name_label != null:
		_name_label.text = _display_name
		_name_label.visible = not _display_name.is_empty()
		_update_name_label_transform()


func get_display_name() -> String:
	return _display_name


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		_update_name_label_transform()


func _update_name_label_transform() -> void:
	if _name_label != null:
		_name_label.position = Vector3(0.0, 0.07, 0.56).rotated(Vector3.UP, -rotation.y)
	if _coop_badge_label != null:
		_coop_badge_label.position = Vector3(0.0, 0.09, -0.52).rotated(Vector3.UP, -rotation.y)


func set_has_ball(owned: bool) -> void:
	_build_visuals()
	_has_ball = owned
	if _ball_owner_ring != null:
		_ball_owner_ring.visible = owned
		if not owned:
			_ball_owner_ring.scale = Vector3(1.0, 0.14, 1.0)
	if not owned and _mat_ball_owner != null:
		_mat_ball_owner.emission_energy_multiplier = 1.25
	if _ball_beacon != null:
		_ball_beacon.visible = owned


func _process(delta: float) -> void:
	if _has_ball and _ball_owner_ring != null and _ball_owner_ring.visible:
		_pulse_time += delta
		var s: float = sin(_pulse_time * 5.5)
		var p: float = 1.0 + 0.08 * s
		_ball_owner_ring.scale = Vector3(p, 0.14, p)
		if _mat_ball_owner != null:
			_mat_ball_owner.emission_energy_multiplier = 1.05 + 0.45 * (0.5 + 0.5 * s)


func has_ball_indicator() -> bool:
	return _has_ball


func bind_packet_timeline(
	frames: Array[Dictionary],
	events: Array[Dictionary],
	stoppage_reason: String
) -> void:
	_anim_machine.bind_packet_timeline(frames, events, stoppage_reason, player_id, is_goalkeeper)


func update_animation(t: float, speed: float, has_ball: bool) -> void:
	_build_visuals()
	var pose: AthleteAnimMachineScript.PoseResult = _anim_machine.compute_pose(t, speed, has_ball)
	_drive_animation_player(pose, t)
	_apply_overlay_pose(pose)
	if _appearance_manager != null:
		_appearance_manager.sync_expression_from_anim_state(pose.state_name, _is_celebrating_goal)


func reset_to_idle() -> void:
	_build_visuals()
	_is_celebrating_goal = false
	_anim_machine.reset()
	var pose: AthleteAnimMachineScript.PoseResult = _anim_machine.compute_pose(0.0, 0.0, false)
	_drive_animation_player(pose, 0.0)
	_apply_overlay_pose(pose)
	if _appearance_manager != null:
		_appearance_manager.set_expression(AthleteAppearanceManagerScript.FaceExpression.NEUTRAL)


func get_anim_machine() -> AthleteAnimMachineScript:
	return _anim_machine


func get_anim_state() -> int:
	return _anim_machine.current_state


func get_anim_state_name() -> String:
	return _anim_machine.get_state_name()


func _drive_animation_player(pose: AthleteAnimMachineScript.PoseResult, t: float) -> void:
	if _anim_player == null:
		return

	var clip_name: String = "idle"
	var seek_t: float = 0.0

	if _is_celebrating_goal:
		clip_name = "goal_celebrate"
		seek_t = fposmod(t, 0.90)
	else:
		match pose.state:
			AthleteAnimMachineScript.AnimState.IDLE:
				clip_name = "idle"
				seek_t = fposmod(t, 1.60)
			AthleteAnimMachineScript.AnimState.RUN:
				clip_name = "run"
				seek_t = fposmod(t, 0.50)
			AthleteAnimMachineScript.AnimState.DRIBBLE:
				clip_name = "dribble"
				seek_t = fposmod(t, 0.42)
			AthleteAnimMachineScript.AnimState.RECEIVE_PAUSE_020S:
				clip_name = "receive_pause_020s"
				seek_t = pose.progress * 0.20
			AthleteAnimMachineScript.AnimState.WINDUP:
				var dur: float = _anim_machine.state_duration
				if dur >= 0.42:
					clip_name = "windup_pass_high"
					seek_t = pose.progress * 0.50
				elif dur >= 0.31:
					clip_name = "windup_shoot"
					seek_t = pose.progress * 0.35
				else:
					clip_name = "windup_pass_low"
					seek_t = pose.progress * 0.28
			AthleteAnimMachineScript.AnimState.PASS:
				clip_name = "pass"
				seek_t = pose.progress * 0.32
			AthleteAnimMachineScript.AnimState.SHOOT:
				clip_name = "shoot"
				seek_t = pose.progress * 0.42
			AthleteAnimMachineScript.AnimState.SLIDE_TACKLE:
				clip_name = "slide_tackle"
				seek_t = pose.progress * 0.60
			AthleteAnimMachineScript.AnimState.GK_DIVE:
				clip_name = "gk_dive_right" if _anim_machine.dive_side >= 0.0 else "gk_dive_left"
				seek_t = pose.progress * 0.55

	if _anim_player.has_animation(clip_name):
		if _last_clip_name != clip_name:
			_anim_player.assigned_animation = clip_name
			_last_clip_name = clip_name
		_anim_player.seek(seek_t, true)
	if _modular_visual != null:
		_modular_visual.sync_legacy_animation(clip_name, seek_t)


func _apply_overlay_pose(pose: AthleteAnimMachineScript.PoseResult) -> void:
	if _contact_shadow != null:
		var lift: float = maxf(0.0, pose.body_offset.y)
		var sh_scale: float = clampf(1.0 - lift * 1.15, 0.68, 1.18)
		if pose.state == AthleteAnimMachineScript.AnimState.SLIDE_TACKLE:
			sh_scale = 1.24
		_contact_shadow.scale = Vector3(sh_scale, 1.0, sh_scale)

	if _action_aura != null:
		_action_aura.visible = pose.aura_visible
		if pose.aura_visible:
			_action_aura.scale = Vector3(pose.aura_scale, 0.14, pose.aura_scale)
			if _mat_aura != null:
				_mat_aura.albedo_color = pose.aura_color
				_mat_aura.emission = Color(pose.aura_color.r, pose.aura_color.g, pose.aura_color.b, 1.0)


func _build_visuals() -> void:
	if _built:
		return
	_built = true
	set_notify_local_transform(true)
	_init_overlay_materials()

	# Bind existing .tscn nodes if instantiated from PackedScene; create them if spawned via .new()
	_contact_shadow = get_node_or_null("ContactShadow") as MeshInstance3D
	if _contact_shadow == null:
		_contact_shadow = MeshInstance3D.new()
		_contact_shadow.name = "ContactShadow"
		_contact_shadow.position = Vector3(0.0, 0.0135, 0.0)
		_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_contact_shadow)
	_contact_shadow.position.y = 0.0135
	_contact_shadow.mesh = AthleteMeshFactoryScript.get_contact_shadow_mesh()
	_contact_shadow.material_override = _mat_contact_shadow
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_selection_ring = _ensure_ring_node("SelectionRing", 0.34, 0.42, 0.0165, _mat_selection)
	if _mat_coop_owner == null:
		_mat_coop_owner = StandardMaterial3D.new()
		_mat_coop_owner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_coop_owner.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_coop_owner.albedo_color = Color(0.22, 0.96, 1.0, 0.95)
		_mat_coop_owner.emission_enabled = true
		_mat_coop_owner.emission = Color(0.22, 0.96, 1.0, 1.0)
		_mat_coop_owner.emission_energy_multiplier = 1.4
	_coop_owner_ring = _ensure_ring_node("CoopOwnerRing", 0.37, 0.45, 0.018, _mat_coop_owner)
	_coop_badge_label = get_node_or_null("CoopBadgeLabel") as Label3D
	if _coop_badge_label == null:
		_coop_badge_label = Label3D.new()
		_coop_badge_label.name = "CoopBadgeLabel"
		add_child(_coop_badge_label)
	_coop_badge_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_coop_badge_label.double_sided = true
	_coop_badge_label.no_depth_test = true
	_coop_badge_label.render_priority = 11
	_coop_badge_label.pixel_size = 0.0056
	_coop_badge_label.font_size = 26
	_coop_badge_label.outline_size = 8
	_coop_badge_label.outline_modulate = Color(0.03, 0.05, 0.08, 0.98)
	_coop_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coop_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_coop_badge_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coop_badge_label.visible = false
	_action_aura = _ensure_ring_node("ActionAura", 0.38, 0.46, 0.019, _mat_aura)
	_ball_owner_ring = _ensure_ring_node("BallOwnerRing", 0.44, 0.53, 0.015, _mat_ball_owner)

	_ball_beacon = get_node_or_null("BallBeacon") as MeshInstance3D
	if _ball_beacon == null:
		_ball_beacon = MeshInstance3D.new()
		_ball_beacon.name = "BallBeacon"
		_ball_beacon.position = Vector3(0.0, 1.32, 0.0)
		_ball_beacon.visible = false
		_ball_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ball_beacon)
	var beacon_mesh: CylinderMesh = CylinderMesh.new()
	beacon_mesh.top_radius = 0.14
	beacon_mesh.bottom_radius = 0.0
	beacon_mesh.height = 0.26
	beacon_mesh.radial_segments = 14
	_ball_beacon.mesh = beacon_mesh
	_ball_beacon.material_override = _mat_ball_owner
	_ball_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_name_label = get_node_or_null("NameLabel") as Label3D
	if _name_label == null:
		_name_label = Label3D.new()
		_name_label.name = "NameLabel"
		add_child(_name_label)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.double_sided = true
	_name_label.no_depth_test = true
	_name_label.render_priority = 10
	_name_label.pixel_size = 0.0068
	_name_label.font_size = 32
	_name_label.outline_size = 9
	_name_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.96)
	_name_label.modulate = Color(1.0, 0.94, 0.48, 1.0) if is_selected() else Color(0.96, 0.98, 1.0, 0.96)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_name_label.text = _display_name
	_name_label.visible = not _display_name.is_empty()
	_update_name_label_transform()

	_appearance_manager = get_node_or_null("AppearanceManager") as AthleteAppearanceManagerScript
	if _appearance_manager == null:
		_appearance_manager = AthleteAppearanceManagerScript.new()
		_appearance_manager.name = "AppearanceManager"
		add_child(_appearance_manager)

	_anim_player = get_node_or_null("AnimationPlayer") as AnimationPlayer
	if _anim_player == null:
		_anim_player = AnimationPlayer.new()
		_anim_player.name = "AnimationPlayer"
		add_child(_anim_player)
	if not _anim_player.has_animation_library(""):
		_anim_player.add_animation_library("", AthleteAnimLibraryScript.get_library())

	_ensure_rig_hierarchy()
	_populate_rig_meshes()
	_ensure_modular_visual()
	_appearance_manager.bind_rig(self, is_goalkeeper, slot_index)


func _ensure_modular_visual() -> void:
	if _modular_visual != null:
		return
	var catalog: ModularPartCatalogScript = ModularPartCatalogScript.get_singleton()
	if catalog == null or catalog.get_base_scene() == null:
		return
	_modular_visual = get_node_or_null("ModularVisual") as AtletaModularScript
	if _modular_visual == null:
		_modular_visual = AtletaModularScript.new()
		_modular_visual.name = "ModularVisual"
		# Blender exports +Y forward as glTF -Z forward; rotate -90 deg around Y to face +X
		_modular_visual.rotation.y = -PI * 0.5
		_modular_visual.shadow_budget_mode = true
		add_child(_modular_visual)
	if not _modular_visual.ensure_initialized(catalog):
		_modular_visual.queue_free()
		_modular_visual = null
		return
	_modular_visual.set_shadow_disc_visible(false)
	if _body_pivot != null:
		_body_pivot.visible = false
		_disable_shadow_casting_recursive(_body_pivot)
	if _appearance_manager != null:
		_appearance_manager.bind_modular_visual(_modular_visual)


func _disable_shadow_casting_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_disable_shadow_casting_recursive(child)


func _ensure_ring_node(
	node_name: String,
	inner_r: float,
	outer_r: float,
	y_pos: float,
	mat: Material
) -> MeshInstance3D:
	var mi: MeshInstance3D = get_node_or_null(node_name) as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = node_name
		mi.position = Vector3(0.0, y_pos, 0.0)
		mi.scale = Vector3(1.0, 0.14, 1.0)
		mi.visible = false
		add_child(mi)
	var ring_mesh: TorusMesh = TorusMesh.new()
	ring_mesh.inner_radius = inner_r
	ring_mesh.outer_radius = outer_r
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 12
	mi.mesh = ring_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _ensure_rig_hierarchy() -> void:
	_body_pivot = get_node_or_null("BodyPivot") as Node3D
	if _body_pivot == null:
		_body_pivot = Node3D.new()
		_body_pivot.name = "BodyPivot"
		_body_pivot.position = Vector3(0.0, LEG_HEIGHT, 0.0)
		add_child(_body_pivot)

	_ensure_mesh_child(_body_pivot, "Shorts", Vector3(0.0, 0.032, 0.0), Vector3(0.92, 1.0, 1.06), false)

	_left_leg_pivot = _ensure_leg_node("LeftLegPivot", Vector3(0.0, -0.01, -0.082), "LeftKneePad", "LeftSockMesh")
	_right_leg_pivot = _ensure_leg_node("RightLegPivot", Vector3(0.0, -0.01, 0.082), "RightKneePad", "RightSockMesh")

	_torso_pivot = _body_pivot.get_node_or_null("TorsoPivot") as Node3D
	if _torso_pivot == null:
		_torso_pivot = Node3D.new()
		_torso_pivot.name = "TorsoPivot"
		_torso_pivot.position = Vector3(0.0, 0.08, 0.0)
		_body_pivot.add_child(_torso_pivot)

	_ensure_mesh_child(_torso_pivot, "JerseyTorso", Vector3(0.0, 0.115, 0.0), Vector3(0.90, 1.0, 1.06), true)

	_left_arm_pivot = _ensure_arm_node("LeftArmPivot", Vector3(0.0, 0.185, -0.185), -1.0, "LeftWristband")
	_right_arm_pivot = _ensure_arm_node("RightArmPivot", Vector3(0.0, 0.185, 0.185), 1.0, "RightWristband")

	_head_pivot = _torso_pivot.get_node_or_null("HeadPivot") as Node3D
	if _head_pivot == null:
		_head_pivot = Node3D.new()
		_head_pivot.name = "HeadPivot"
		_head_pivot.position = Vector3(0.0, 0.22, 0.0)
		_torso_pivot.add_child(_head_pivot)

	_ensure_mesh_child(_head_pivot, "Head", Vector3(0.0, 0.195, 0.0), Vector3(0.96, 1.0, 1.04), true)
	_ensure_mesh_child(_head_pivot, "EarsMesh", Vector3(0.0, 0.195, 0.0), Vector3.ONE, false)
	_ensure_socket(_head_pivot, "HairSocket", Vector3(0.0, 0.195, 0.0))
	_ensure_socket(_head_pivot, "HeadAccessorySocket", Vector3(0.0, 0.195, 0.0))
	_ensure_socket(_head_pivot, "FaceAccessorySocket", Vector3(0.0, 0.195, 0.0))


func _ensure_leg_node(
	pivot_name: String,
	pos: Vector3,
	knee_name: String,
	sock_name: String
) -> Node3D:
	var pivot: Node3D = _body_pivot.get_node_or_null(pivot_name) as Node3D
	if pivot == null:
		pivot = Node3D.new()
		pivot.name = pivot_name
		pivot.position = pos
		_body_pivot.add_child(pivot)
	_ensure_mesh_child(pivot, "ThighMesh", Vector3(0.0, -0.045, 0.0), Vector3.ONE, false)
	var knee: MeshInstance3D = _ensure_mesh_child(pivot, knee_name, Vector3(0.0, -0.075, 0.0), Vector3.ONE, false)
	if knee != null:
		knee.visible = false
	_ensure_mesh_child(pivot, sock_name, Vector3(0.0, -0.12, 0.0), Vector3.ONE, false)
	_ensure_mesh_child(pivot, "Cleat", Vector3(0.015, -0.17, 0.0), Vector3.ONE, false)
	return pivot


func _ensure_arm_node(
	pivot_name: String,
	pos: Vector3,
	side_sign: float,
	wristband_name: String
) -> Node3D:
	var pivot: Node3D = _torso_pivot.get_node_or_null(pivot_name) as Node3D
	if pivot == null:
		pivot = Node3D.new()
		pivot.name = pivot_name
		pivot.position = pos
		_torso_pivot.add_child(pivot)
	var sl: MeshInstance3D = _ensure_mesh_child(pivot, "SleeveMesh", Vector3(0.0, -0.032, 0.025 * side_sign), Vector3.ONE, false)
	if sl != null and sl.rotation == Vector3.ZERO:
		sl.rotation.x = -0.52 * side_sign
	var fa: MeshInstance3D = _ensure_mesh_child(pivot, "ForearmMesh", Vector3(0.0, -0.105, 0.058 * side_sign), Vector3.ONE, false)
	if fa != null and fa.rotation == Vector3.ZERO:
		fa.rotation.x = -0.35 * side_sign
	var wb: MeshInstance3D = _ensure_mesh_child(pivot, wristband_name, Vector3(0.0, -0.145, 0.072 * side_sign), Vector3.ONE, false)
	if wb != null:
		wb.visible = false
		if wb.rotation == Vector3.ZERO:
			wb.rotation.x = -0.35 * side_sign
	_ensure_mesh_child(pivot, "HandOrGlove", Vector3(0.0, -0.182, 0.085 * side_sign), Vector3.ONE, false)
	return pivot


func _ensure_mesh_child(
	parent: Node3D,
	node_name: String,
	pos: Vector3,
	scl: Vector3,
	casts_shadow: bool
) -> MeshInstance3D:
	var mi: MeshInstance3D = parent.get_node_or_null(node_name) as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = node_name
		mi.position = pos
		mi.scale = scl
		parent.add_child(mi)
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	return mi


func _ensure_socket(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
	var n: Node3D = parent.get_node_or_null(node_name) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = node_name
		n.position = pos
		parent.add_child(n)
	return n


func _populate_rig_meshes() -> void:
	_assign_mesh("BodyPivot/Shorts", AthleteMeshFactoryScript.get_shorts_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/JerseyTorso", AthleteMeshFactoryScript.get_torso_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/HeadPivot/Head", AthleteMeshFactoryScript.get_head_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/HeadPivot/EarsMesh", AthleteMeshFactoryScript.get_ears_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/LeftArmPivot/SleeveMesh", AthleteMeshFactoryScript.get_sleeve_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/LeftArmPivot/ForearmMesh", AthleteMeshFactoryScript.get_forearm_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/LeftArmPivot/LeftWristband", AthleteMeshFactoryScript.get_wristband_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/RightArmPivot/SleeveMesh", AthleteMeshFactoryScript.get_sleeve_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/RightArmPivot/ForearmMesh", AthleteMeshFactoryScript.get_forearm_mesh())
	_assign_mesh("BodyPivot/TorsoPivot/RightArmPivot/RightWristband", AthleteMeshFactoryScript.get_wristband_mesh())
	_assign_mesh("BodyPivot/LeftLegPivot/ThighMesh", AthleteMeshFactoryScript.get_thigh_mesh())
	_assign_mesh("BodyPivot/LeftLegPivot/LeftKneePad", AthleteMeshFactoryScript.get_knee_pad_mesh())
	_assign_mesh("BodyPivot/LeftLegPivot/LeftSockMesh", AthleteMeshFactoryScript.get_sock_mesh())
	_assign_mesh("BodyPivot/LeftLegPivot/Cleat", AthleteMeshFactoryScript.get_cleat_mesh())
	_assign_mesh("BodyPivot/RightLegPivot/ThighMesh", AthleteMeshFactoryScript.get_thigh_mesh())
	_assign_mesh("BodyPivot/RightLegPivot/RightKneePad", AthleteMeshFactoryScript.get_knee_pad_mesh())
	_assign_mesh("BodyPivot/RightLegPivot/RightSockMesh", AthleteMeshFactoryScript.get_sock_mesh())
	_assign_mesh("BodyPivot/RightLegPivot/Cleat", AthleteMeshFactoryScript.get_cleat_mesh())


func _assign_mesh(rel_path: String, mesh: Mesh) -> void:
	var mi: MeshInstance3D = get_node_or_null(rel_path) as MeshInstance3D
	if mi != null:
		mi.mesh = mesh


func _init_overlay_materials() -> void:
	_mat_contact_shadow = StandardMaterial3D.new()
	_mat_contact_shadow.albedo_texture = AthleteAtlasGeneratorScript.get_contact_shadow_texture()
	_mat_contact_shadow.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_mat_contact_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_contact_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_contact_shadow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_mat_selection = StandardMaterial3D.new()
	_mat_selection.albedo_color = Color(1.0, 0.92, 0.20, 0.92)
	_mat_selection.emission_enabled = true
	_mat_selection.emission = Color(1.0, 0.85, 0.15, 1.0)
	_mat_selection.emission_energy_multiplier = 0.75
	_mat_selection.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_selection.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_aura = StandardMaterial3D.new()
	_mat_aura.albedo_color = Color(1.0, 0.82, 0.22, 0.65)
	_mat_aura.emission_enabled = true
	_mat_aura.emission = Color(1.0, 0.82, 0.22, 1.0)
	_mat_aura.emission_energy_multiplier = 0.90
	_mat_aura.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_aura.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_ball_owner = StandardMaterial3D.new()
	_mat_ball_owner.albedo_color = Color(0.22, 1.0, 0.42, 0.94)
	_mat_ball_owner.emission_enabled = true
	_mat_ball_owner.emission = Color(0.35, 1.0, 0.45, 1.0)
	_mat_ball_owner.emission_energy_multiplier = 1.25
	_mat_ball_owner.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_ball_owner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
