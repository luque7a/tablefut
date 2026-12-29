class_name CameraRig
extends Node3D

## Tactical 3D inclined camera + instant Top-Down (V) toggle + Cinematic Replay mode
## with pure plane-ray intersection onto the pitch (GDD v1.7 Section 2).

signal mode_changed(new_mode: int)

enum CameraMode {
	TACTICAL_3D = 0,
	TOP_DOWN = 1,
	CINEMATIC_REPLAY = 2,
}

const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")

const TACTICAL_POS: Vector3 = Vector3(11.0, 18.5, 19.5)
const TACTICAL_TARGET: Vector3 = Vector3(11.0, 0.0, 5.8)
const TACTICAL_FOV: float = 38.0

const TOP_DOWN_POS: Vector3 = Vector3(11.0, 24.0, 6.0)
const TOP_DOWN_ORTHO_SIZE: float = 15.0

const PAN_LIMIT_X: float = 8.0
const PAN_LIMIT_Y: float = 5.0
const ZOOM_MIN: float = 0.55
const ZOOM_MAX: float = 1.35
const ZOOM_STEP: float = 0.10

var _mode: int = CameraMode.TACTICAL_3D
var _pre_cinematic_mode: int = CameraMode.TACTICAL_3D
var _camera: Camera3D = null
var _pan_offset: Vector2 = Vector2.ZERO
var _zoom_level: float = 1.0
var _panning: bool = false
var _pan_last_screen: Vector2 = Vector2.ZERO
var _pan_button: int = MOUSE_BUTTON_NONE
var pan_sensitivity: float = 1.0
var zoom_sensitivity: float = 1.0


func _ready() -> void:
	ensure_camera()
	_apply_mode_instant()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if handle_key_event(key_ev):
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
		return

	if is_cinematic_mode():
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			adjust_zoom(-ZOOM_STEP * zoom_sensitivity)
			var vp_wu: Viewport = get_viewport()
			if vp_wu != null:
				vp_wu.set_input_as_handled()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			adjust_zoom(ZOOM_STEP * zoom_sensitivity)
			var vp_wd: Viewport = get_viewport()
			if vp_wd != null:
				vp_wd.set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				begin_pan(mb.position, MOUSE_BUTTON_MIDDLE)
			elif _panning and _pan_button == MOUSE_BUTTON_MIDDLE:
				end_pan()
			var vp_mm: Viewport = get_viewport()
			if vp_mm != null:
				vp_mm.set_input_as_handled()
			return

	if event is InputEventMouseMotion and _panning and _pan_button == MOUSE_BUTTON_MIDDLE:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if update_pan(mm.position):
			var vp_m: Viewport = get_viewport()
			if vp_m != null:
				vp_m.set_input_as_handled()


func ensure_camera() -> Camera3D:
	if _camera != null:
		return _camera
	_camera = Camera3D.new()
	_camera.name = "MatchCamera"
	_camera.near = 0.2
	_camera.far = 120.0
	_camera.current = true
	add_child(_camera)
	_apply_mode_instant()
	return _camera


func get_camera() -> Camera3D:
	return ensure_camera()


func get_mode() -> int:
	return _mode


func is_cinematic_mode() -> bool:
	return _mode == CameraMode.CINEMATIC_REPLAY


func set_mode(new_mode: int) -> void:
	if new_mode != CameraMode.TACTICAL_3D and new_mode != CameraMode.TOP_DOWN:
		return
	var changed: bool = (_mode != new_mode)
	_mode = new_mode
	_pre_cinematic_mode = new_mode
	reset_view()
	if changed:
		mode_changed.emit(_mode)


func toggle_mode() -> int:
	if is_cinematic_mode():
		return _mode
	var next_mode: int = CameraMode.TOP_DOWN if _mode == CameraMode.TACTICAL_3D else CameraMode.TACTICAL_3D
	set_mode(next_mode)
	return _mode


func enter_cinematic_mode() -> void:
	if _mode != CameraMode.CINEMATIC_REPLAY:
		end_pan()
		_pre_cinematic_mode = _mode
		_mode = CameraMode.CINEMATIC_REPLAY
		var cam: Camera3D = ensure_camera()
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		mode_changed.emit(_mode)


func exit_cinematic_mode() -> void:
	if _mode == CameraMode.CINEMATIC_REPLAY:
		var restore_mode: int = _pre_cinematic_mode
		if restore_mode != CameraMode.TACTICAL_3D and restore_mode != CameraMode.TOP_DOWN:
			restore_mode = CameraMode.TACTICAL_3D
		_mode = restore_mode
		reset_view()
		mode_changed.emit(_mode)


func reset_view() -> void:
	_pan_offset = Vector2.ZERO
	_zoom_level = 1.0
	_panning = false
	_pan_button = MOUSE_BUTTON_NONE
	_apply_mode_instant()


func get_pan_offset() -> Vector2:
	return _pan_offset


func get_zoom_level() -> float:
	return _zoom_level


func is_panning() -> bool:
	return _panning


func set_pan_offset(offset: Vector2) -> void:
	_pan_offset = Vector2(
		clampf(offset.x, -PAN_LIMIT_X, PAN_LIMIT_X),
		clampf(offset.y, -PAN_LIMIT_Y, PAN_LIMIT_Y)
	)
	if not is_cinematic_mode():
		_apply_mode_instant()


func adjust_zoom(delta_zoom: float) -> float:
	_zoom_level = clampf(_zoom_level + delta_zoom, ZOOM_MIN, ZOOM_MAX)
	if not is_cinematic_mode():
		_apply_mode_instant()
	return _zoom_level


func begin_pan(screen_pos: Vector2, button_index: int = MOUSE_BUTTON_RIGHT) -> void:
	_panning = true
	_pan_last_screen = screen_pos
	_pan_button = button_index


func update_pan(screen_pos: Vector2) -> bool:
	if not _panning:
		return false
	var delta_sim: Vector2 = Vector2.ZERO
	if is_inside_tree() and get_viewport() != null:
		var prev_hit: Dictionary = screen_point_to_pitch(_pan_last_screen)
		var cur_hit: Dictionary = screen_point_to_pitch(screen_pos)
		if bool(prev_hit.get("hit", false)) and bool(cur_hit.get("hit", false)):
			delta_sim = (cur_hit["sim_pos"] as Vector2) - (prev_hit["sim_pos"] as Vector2)
	else:
		delta_sim = (screen_pos - _pan_last_screen) * (0.025 * _zoom_level)
	_pan_last_screen = screen_pos
	if delta_sim.length_squared() > 1e-8:
		set_pan_offset(_pan_offset - delta_sim * pan_sensitivity)
	return true


func apply_control_settings(settings: GameSettingsScript, apply_default_mode: bool = false) -> void:
	if settings == null:
		return
	var sens: float = clampf(settings.camera_sensitivity, 0.5, 2.0)
	pan_sensitivity = sens
	zoom_sensitivity = sens
	if apply_default_mode and not is_cinematic_mode():
		set_mode(settings.default_camera_mode)


func end_pan() -> void:
	_panning = false
	_pan_button = MOUSE_BUTTON_NONE


func apply_cinematic_pose(
	cam_pos: Vector3,
	look_target: Vector3,
	fov_deg: float = 34.0,
	smooth_weight: float = 1.0
) -> void:
	if _mode != CameraMode.CINEMATIC_REPLAY:
		enter_cinematic_mode()
	var cam: Camera3D = ensure_camera()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	var target_pos: Vector3 = Vector3(cam_pos.x, maxf(1.2, cam_pos.y), cam_pos.z)
	var w: float = clampf(smooth_weight, 0.0, 1.0)
	cam.position = cam.position.lerp(target_pos, w) if w < 1.0 else target_pos
	cam.fov = lerpf(cam.fov, clampf(fov_deg, 24.0, 60.0), w) if w < 1.0 else clampf(fov_deg, 24.0, 60.0)

	var forward: Vector3 = look_target - cam.position
	if forward.length_squared() <= 1e-6:
		return
	forward = forward.normalized()
	var up_ref: Vector3 = Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var right: Vector3 = forward.cross(up_ref).normalized()
	var up: Vector3 = right.cross(forward).normalized()
	var target_basis: Basis = Basis(right, up, -forward).orthonormalized()
	cam.basis = cam.basis.orthonormalized().slerp(target_basis, w) if w < 1.0 else target_basis


func handle_key_event(key_ev: InputEventKey) -> bool:
	if key_ev == null or not key_ev.pressed or key_ev.echo:
		return false
	if is_cinematic_mode():
		return false
	if key_ev.keycode == KEY_V:
		toggle_mode()
		return true
	return false


func screen_point_to_pitch(screen_pos: Vector2) -> Dictionary:
	var cam: Camera3D = ensure_camera()
	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos)
	var pitch_plane: Plane = Plane(Vector3.UP, 0.0)
	var hit_var: Variant = pitch_plane.intersects_ray(ray_origin, ray_dir)
	if hit_var == null:
		return {"hit": false, "world_pos": Vector3.ZERO, "sim_pos": Vector2.ZERO}
	var world_pos: Vector3 = hit_var as Vector3
	return {
		"hit": true,
		"world_pos": world_pos,
		"sim_pos": Vector2(world_pos.x, world_pos.z),
	}


static func distance_ray_to_vertical_segment(
	ray_origin: Vector3,
	ray_dir: Vector3,
	base_pos: Vector3,
	height: float
) -> float:
	var d_norm: Vector3 = ray_dir.normalized() if ray_dir.length_squared() > 1e-8 else Vector3.DOWN
	var h: float = maxf(0.0, height)
	var u: Vector3 = Vector3.UP
	var w0: Vector3 = ray_origin - base_pos
	var b: float = d_norm.dot(u)
	var d: float = d_norm.dot(w0)
	var e: float = u.dot(w0)
	var denom: float = 1.0 - b * b

	var best_dist_sq: float = INF

	if denom > 1e-6:
		var t_uc: float = (b * e - d) / denom
		var s_uc: float = (e - b * d) / denom
		if t_uc >= 0.0 and s_uc >= 0.0 and s_uc <= h:
			var p_ray: Vector3 = ray_origin + d_norm * t_uc
			var p_seg: Vector3 = base_pos + u * s_uc
			best_dist_sq = minf(best_dist_sq, p_ray.distance_squared_to(p_seg))

	# Boundary s = 0
	var t_s0: float = maxf(0.0, -d)
	best_dist_sq = minf(best_dist_sq, (ray_origin + d_norm * t_s0).distance_squared_to(base_pos))

	# Boundary s = height
	var t_sh: float = maxf(0.0, -d + b * h)
	best_dist_sq = minf(best_dist_sq, (ray_origin + d_norm * t_sh).distance_squared_to(base_pos + u * h))

	# Boundary t = 0
	var s_t0: float = clampf(e, 0.0, h)
	best_dist_sq = minf(best_dist_sq, ray_origin.distance_squared_to(base_pos + u * s_t0))

	return sqrt(maxf(0.0, best_dist_sq))


func pick_player_from_screen(
	screen_pos: Vector2,
	players: Array,
	max_radius: float = 0.62,
	piece_height: float = 1.0
) -> Variant:
	if not is_inside_tree() or get_viewport() == null:
		return null
	var cam: Camera3D = ensure_camera()
	if cam == null or not cam.is_inside_tree():
		return null
	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos).normalized()

	var best_player: Variant = null
	var best_dist: float = max_radius
	for item: Variant in players:
		if item == null:
			continue
		var pos_var: Variant = item.get("position")
		if not (pos_var is Vector2):
			continue
		var sim_pos: Vector2 = pos_var as Vector2
		var base_pos: Vector3 = Vector3(sim_pos.x, 0.0, sim_pos.y)
		var dist: float = distance_ray_to_vertical_segment(ray_origin, ray_dir, base_pos, piece_height)
		if dist <= best_dist:
			best_dist = dist
			best_player = item
	return best_player


func pick_handle_from_screen(
	screen_pos: Vector2,
	handles: Array[Dictionary],
	max_screen_px: float = 28.0,
	fallback_sim_radius: float = 0.56
) -> Dictionary:
	if handles.is_empty():
		return {}

	var best_handle: Dictionary = {}
	var best_prio: int = -999999
	var best_dist: float = INF

	if is_inside_tree() and get_viewport() != null:
		var cam: Camera3D = ensure_camera()
		if cam != null and cam.is_inside_tree():
			for h: Dictionary in handles:
				var pos_var: Variant = h.get("pos")
				if not (pos_var is Vector2):
					continue
				var sim_pos: Vector2 = pos_var as Vector2
				var height: float = float(h.get("height", 0.08))
				var world_pt: Vector3 = Vector3(sim_pos.x, height, sim_pos.y)
				if cam.is_position_behind(world_pt):
					continue
				var proj: Vector2 = cam.unproject_position(world_pt)
				var d_px: float = proj.distance_to(screen_pos)
				if d_px <= max_screen_px:
					var prio: int = int(h.get("priority", 0))
					if prio > best_prio or (prio == best_prio and d_px < best_dist):
						best_prio = prio
						best_dist = d_px
						best_handle = h
			return best_handle

	var hit: Dictionary = screen_point_to_pitch(screen_pos)
	if not bool(hit.get("hit", false)):
		return {}
	var hit_sim: Vector2 = hit["sim_pos"] as Vector2
	for h: Dictionary in handles:
		var pos_var: Variant = h.get("pos")
		if not (pos_var is Vector2):
			continue
		var sim_pos: Vector2 = pos_var as Vector2
		var d_sim: float = sim_pos.distance_to(hit_sim)
		if d_sim <= fallback_sim_radius:
			var prio: int = int(h.get("priority", 0))
			if prio > best_prio or (prio == best_prio and d_sim < best_dist):
				best_prio = prio
				best_dist = d_sim
				best_handle = h
	return best_handle


func _apply_mode_instant() -> void:
	var cam: Camera3D = ensure_camera()
	if _mode == CameraMode.TACTICAL_3D:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = TACTICAL_FOV
		var target: Vector3 = TACTICAL_TARGET + Vector3(_pan_offset.x, 0.0, _pan_offset.y)
		cam.position = target + (TACTICAL_POS - TACTICAL_TARGET) * _zoom_level
		# Safe non-collinear up vector look_at
		var forward: Vector3 = (target - cam.position).normalized()
		var right: Vector3 = forward.cross(Vector3.UP).normalized()
		var up: Vector3 = right.cross(forward).normalized()
		cam.basis = Basis(right, up, -forward).orthonormalized()
	elif _mode == CameraMode.TOP_DOWN:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = TOP_DOWN_ORTHO_SIZE * _zoom_level
		cam.position = Vector3(TOP_DOWN_POS.x + _pan_offset.x, TOP_DOWN_POS.y, TOP_DOWN_POS.z + _pan_offset.y)
		# Look straight down (-Y) with screen-top aligned to -Z (sim y=0 at top, y=12 at bottom)
		cam.basis = Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0))
