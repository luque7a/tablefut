class_name CustomizadorUI
extends Control

## Interactive dressing-room / diorama prototype to test all modular .glb parts,
## cel-shaded kit patterns (0..7), colors, asymmetry, expressions, and outlines.

const PATTERN_NAMES: Array[String] = [
	"0: Liso + Gola",
	"1: Faixa Diagonal",
	"2: Listras Verticais",
	"3: Aros Horizontais",
	"4: Meio-a-Meio",
	"5: Mangas Raglan",
	"6: Faixa no Peito",
	"7: Chevron / V",
]

var _catalog: ModularPartCatalog = null
var _appearance: AtletaAppearanceData = null
var _kit: ClubKitData = null
var _is_goalkeeper: bool = false
var _athlete: AtletaModular = null

var _orbit_pivot: Node3D = null
var _camera: Camera3D = null
var _orbit_yaw: float = 0.35
var _orbit_pitch: float = -0.14
var _orbit_dist: float = 2.05
var _dragging: bool = false

var _labels: Dictionary = {}
var _code_label: LineEdit = null
var _outline_slider: HSlider = null


func _ready() -> void:
	_catalog = ModularPartCatalog.get_singleton()
	_appearance = AtletaAppearanceData.new()
	_kit = ClubKitData.new()
	build_ui()
	_refresh_athlete()


func build_ui() -> void:
	if _athlete != null:
		return
	if _catalog == null:
		_catalog = ModularPartCatalog.get_singleton()
	if _appearance == null:
		_appearance = AtletaAppearanceData.new()
	if _kit == null:
		_kit = ClubKitData.new()

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.11, 0.13, 0.17, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 12)
	add_child(hbox)

	# Left: 3D Diorama Turntable Viewport
	var vp_container: SubViewportContainer = SubViewportContainer.new()
	vp_container.name = "DioramaViewportContainer"
	vp_container.stretch = true
	vp_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vp_container.gui_input.connect(_on_viewport_gui_input)
	hbox.add_child(vp_container)

	var vp: SubViewport = SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(820, 720)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.use_debanding = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp_container.add_child(vp)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.18, 0.22, 0.28, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.90, 0.96, 1.0)
	env.ambient_light_energy = 0.25
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = env
	vp.add_child(world_env)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	vp.add_child(sun)

	# Tabletop turf disc plinth
	var plinth: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.72
	cyl.bottom_radius = 0.78
	cyl.height = 0.08
	cyl.radial_segments = 32
	plinth.mesh = cyl
	plinth.position = Vector3(0.0, -0.04, 0.0)
	var pmat: StandardMaterial3D = StandardMaterial3D.new()
	pmat.albedo_color = Color(0.20, 0.56, 0.26, 1.0)
	pmat.roughness = 1.0
	plinth.material_override = pmat
	vp.add_child(plinth)

	_orbit_pivot = Node3D.new()
	_orbit_pivot.position = Vector3(0.0, 0.46, 0.0)
	vp.add_child(_orbit_pivot)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_orbit_pivot.add_child(_camera)
	_apply_orbit_transform()

	_athlete = AtletaModular.new()
	_athlete.name = "AtletaPreview"
	vp.add_child(_athlete)
	_athlete.ensure_initialized(_catalog)

	# Right: Scrollable Controls Panel
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(390.0, 0.0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hbox.add_child(panel)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	var title: Label = Label.new()
	title.text = "CUSTOMIZADOR MODULAR (6v6)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var rand_btn: Button = Button.new()
	rand_btn.name = "RandomizeButton"
	rand_btn.text = "Aleatorizar Atleta"
	rand_btn.pressed.connect(randomize_athlete)
	vbox.add_child(rand_btn)

	# < > selectors
	_add_cycle_row(vbox, "Cabeça Forma", "head", func(d: int) -> void: _cycle_part("head", "head_id", d))
	_add_cycle_row(vbox, "Cabelo", "hair", func(d: int) -> void: _cycle_part("hair", "hair_id", d))
	_add_cycle_row(vbox, "Camisa", "torso", func(d: int) -> void: _cycle_part("torso", "torso_id", d))
	_add_cycle_row(vbox, "Estampa", "pattern", func(d: int) -> void:
		_kit.jersey_pattern_id = posmod(_kit.jersey_pattern_id + d, 8)
		_refresh_athlete()
	)
	_add_cycle_row(vbox, "Cabeça", "head_acc", func(d: int) -> void: _cycle_part("head_acc", "head_acc_id", d))
	_add_cycle_row(vbox, "Rosto Acc", "face_acc", func(d: int) -> void: _cycle_part("face_acc", "face_acc_id", d))
	_add_cycle_row(vbox, "Chuteira", "cleat", func(d: int) -> void: _cycle_part("cleat", "cleat_id", d))
	_add_cycle_row(vbox, "Olhos", "eyes", func(d: int) -> void:
		_appearance.eye_style_id = posmod(_appearance.eye_style_id + d, 4)
		_refresh_athlete()
	)
	_add_cycle_row(vbox, "Sobrancelha", "brows", func(d: int) -> void:
		_appearance.brow_style_id = posmod(_appearance.brow_style_id + d, 4)
		_refresh_athlete()
	)
	_add_cycle_row(vbox, "Boca", "mouth", func(d: int) -> void:
		_appearance.mouth_style_id = posmod(_appearance.mouth_style_id + d, 4)
		_refresh_athlete()
	)
	_add_cycle_row(vbox, "Número", "number", func(d: int) -> void:
		_appearance.jersey_number = posmod(_appearance.jersey_number + d, 100)
		_refresh_athlete()
	)

	# Toggles (Goalkeeper & Asymmetry)
	_add_toggle(vbox, "Modo Goleiro", _is_goalkeeper, func(v: bool) -> void: _is_goalkeeper = v; _refresh_athlete())
	_add_toggle(vbox, "Luvas GK", _appearance.use_gk_gloves, func(v: bool) -> void: _appearance.use_gk_gloves = v; _refresh_athlete())
	_add_toggle(vbox, "Joelheira E", _appearance.show_kneepad_l, func(v: bool) -> void: _appearance.show_kneepad_l = v; _refresh_athlete())
	_add_toggle(vbox, "Joelheira D", _appearance.show_kneepad_r, func(v: bool) -> void: _appearance.show_kneepad_r = v; _refresh_athlete())
	_add_toggle(vbox, "Munhequeira E", _appearance.show_wristband_l, func(v: bool) -> void: _appearance.show_wristband_l = v; _refresh_athlete())
	_add_toggle(vbox, "Munhequeira D", _appearance.show_wristband_r, func(v: bool) -> void: _appearance.show_wristband_r = v; _refresh_athlete())

	# Outline slider
	var ol_lbl: Label = Label.new()
	ol_lbl.text = "Outline (0.000 = desligado, 0.007 = padrão suave)"
	vbox.add_child(ol_lbl)
	_outline_slider = HSlider.new()
	_outline_slider.min_value = 0.0
	_outline_slider.max_value = 0.025
	_outline_slider.step = 0.001
	_outline_slider.value = _athlete.get_outline_width()
	_outline_slider.value_changed.connect(func(v: float) -> void: _athlete.set_outline_width(v))
	vbox.add_child(_outline_slider)

	# Color pickers
	_add_color_row(vbox, "Pele", _appearance.skin_color, func(c: Color) -> void: _appearance.skin_color = c; _refresh_athlete())
	_add_color_row(vbox, "Cabelo Raiz", _appearance.hair_root_color, func(c: Color) -> void: _appearance.hair_root_color = c; _refresh_athlete())
	_add_color_row(vbox, "Cabelo Ponta", _appearance.hair_tip_color, func(c: Color) -> void: _appearance.hair_tip_color = c; _refresh_athlete())
	_add_color_row(vbox, "Clube Primária", _kit.primary_color, func(c: Color) -> void: _kit.primary_color = c; _refresh_athlete())
	_add_color_row(vbox, "Clube Secundária", _kit.secondary_color, func(c: Color) -> void: _kit.secondary_color = c; _refresh_athlete())
	_add_color_row(vbox, "Luva E / D", _appearance.glove_l_color, func(c: Color) -> void: _appearance.glove_l_color = c; _refresh_athlete())
	_add_color_row(vbox, "Meia E", _appearance.sock_l_color, func(c: Color) -> void: _appearance.sock_l_color = c; _refresh_athlete())
	_add_color_row(vbox, "Meia D", _appearance.sock_r_color, func(c: Color) -> void: _appearance.sock_r_color = c; _refresh_athlete())
	_add_color_row(vbox, "Chuteira Cor", _appearance.cleat_color, func(c: Color) -> void: _appearance.cleat_color = c; _refresh_athlete())

	# Expression buttons
	var expr_row: HBoxContainer = HBoxContainer.new()
	for expr: String in ["neutral", "focused", "effort", "celebrate"]:
		var b: Button = Button.new()
		b.text = expr.capitalize()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap: String = expr
		b.pressed.connect(func() -> void: _athlete.set_expression(cap))
		expr_row.add_child(b)
	vbox.add_child(expr_row)

	# Animation preview buttons
	var anim_row: HBoxContainer = HBoxContainer.new()
	for an: String in ["idle", "run", "kick", "gk_dive"]:
		var b: Button = Button.new()
		b.text = an
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_a: String = an
		b.pressed.connect(func() -> void: _athlete.play_animation(cap_a))
		anim_row.add_child(b)
	vbox.add_child(anim_row)

	# Share code display
	_code_label = LineEdit.new()
	_code_label.editable = false
	_code_label.placeholder_text = "ATLETA1:..."
	vbox.add_child(_code_label)


func randomize_athlete() -> void:
	_appearance.randomize_from_catalog(_catalog)
	_kit.jersey_pattern_id = randi() % 8
	_refresh_athlete()


func get_athlete() -> AtletaModular:
	return _athlete


func get_appearance() -> AtletaAppearanceData:
	return _appearance


func _cycle_part(category: String, field: String, delta: int) -> void:
	var ids: Array[String] = _catalog.get_part_ids(category)
	if ids.is_empty():
		return
	var current: String = str(_appearance.get(field))
	var idx: int = ids.find(current)
	var next_idx: int = posmod((idx if idx >= 0 else 0) + delta, ids.size())
	_appearance.set(field, ids[next_idx])
	_refresh_athlete()


func _refresh_athlete() -> void:
	if _athlete == null:
		return
	_athlete.apply_appearance(_appearance, _kit, _is_goalkeeper)
	_athlete.play_animation("idle")
	_update_labels()


func _update_labels() -> void:
	if _labels.has("head"):
		(_labels["head"] as Label).text = _appearance.head_id
	if _labels.has("hair"):
		(_labels["hair"] as Label).text = _appearance.hair_id
	if _labels.has("torso"):
		(_labels["torso"] as Label).text = _appearance.torso_id
	if _labels.has("pattern"):
		(_labels["pattern"] as Label).text = PATTERN_NAMES[clampi(_kit.jersey_pattern_id, 0, 7)]
	if _labels.has("head_acc"):
		(_labels["head_acc"] as Label).text = _appearance.head_acc_id
	if _labels.has("face_acc"):
		(_labels["face_acc"] as Label).text = _appearance.face_acc_id
	if _labels.has("cleat"):
		(_labels["cleat"] as Label).text = _appearance.cleat_id
	if _labels.has("eyes"):
		(_labels["eyes"] as Label).text = "Estilo %d" % _appearance.eye_style_id
	if _labels.has("brows"):
		(_labels["brows"] as Label).text = "Estilo %d" % _appearance.brow_style_id
	if _labels.has("mouth"):
		(_labels["mouth"] as Label).text = "Estilo %d" % _appearance.mouth_style_id
	if _labels.has("number"):
		(_labels["number"] as Label).text = "#%d" % _appearance.jersey_number
	if _code_label != null:
		_code_label.text = _appearance.to_share_code()


func _add_cycle_row(parent: VBoxContainer, caption: String, key: String, on_step: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var cap_lbl: Label = Label.new()
	cap_lbl.text = caption
	cap_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	var prev_b: Button = Button.new()
	prev_b.text = "<"
	prev_b.pressed.connect(func() -> void: on_step.call(-1))
	var val_lbl: Label = Label.new()
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var next_b: Button = Button.new()
	next_b.text = ">"
	next_b.pressed.connect(func() -> void: on_step.call(1))
	row.add_child(cap_lbl)
	row.add_child(prev_b)
	row.add_child(val_lbl)
	row.add_child(next_b)
	parent.add_child(row)
	_labels[key] = val_lbl


func _add_toggle(parent: VBoxContainer, caption: String, initial: bool, on_toggle: Callable) -> void:
	var cb: CheckButton = CheckButton.new()
	cb.text = caption
	cb.button_pressed = initial
	cb.toggled.connect(on_toggle)
	parent.add_child(cb)


func _add_color_row(parent: VBoxContainer, caption: String, initial: Color, on_change: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cp: ColorPickerButton = ColorPickerButton.new()
	cp.color = initial
	cp.custom_minimum_size = Vector2(88.0, 26.0)
	cp.color_changed.connect(on_change)
	row.add_child(lbl)
	row.add_child(cp)
	parent.add_child(row)


func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_orbit_dist = clampf(_orbit_dist - 0.14, 1.0, 3.8)
			_apply_orbit_transform()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_dist = clampf(_orbit_dist + 0.14, 1.0, 3.8)
			_apply_orbit_transform()
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.012
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.008, -0.75, 0.25)
		_apply_orbit_transform()


func _apply_orbit_transform() -> void:
	if _orbit_pivot == null or _camera == null:
		return
	_orbit_pivot.rotation = Vector3(_orbit_pitch, _orbit_yaw, 0.0)
	_camera.position = Vector3(0.0, 0.0, _orbit_dist)
