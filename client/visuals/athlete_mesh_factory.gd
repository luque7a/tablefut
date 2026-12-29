class_name AthleteMeshFactory
extends RefCounted

## Statically cached smooth stylized miniature meshes matching the chibi proportions
## (head ~48% height, NO neck, smooth rounded limbs, mitten GK gloves, blocky cleats,
## 6 blocky geometric hairstyles, and head/face accessory builders).
## Local axis convention: +X = Forward, -X = Back, +Y = Up, -Z = Left, +Z = Right.

static var _cache: Dictionary = {}


static func get_head_mesh() -> Mesh:
	if _cache.has("head"):
		return _cache["head"] as Mesh
	var m: SphereMesh = SphereMesh.new()
	m.radius = 0.215
	m.height = 0.41
	m.radial_segments = 24
	m.rings = 14
	_cache["head"] = m
	return m


static func get_ears_mesh() -> Mesh:
	if _cache.has("ears"):
		return _cache["ears"] as Mesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_ellipsoid(st, Vector3(-0.015, -0.02, -0.205), Vector3(0.042, 0.056, 0.036), 10, 8)
	_append_ellipsoid(st, Vector3(-0.015, -0.02, 0.205), Vector3(0.042, 0.056, 0.036), 10, 8)
	var arr: ArrayMesh = st.commit()
	_cache["ears"] = arr
	return arr


static func get_torso_mesh() -> Mesh:
	if _cache.has("torso"):
		return _cache["torso"] as Mesh
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = 0.165
	m.bottom_radius = 0.142
	m.height = 0.23
	m.radial_segments = 20
	m.rings = 2
	_cache["torso"] = m
	return m


static func get_shorts_mesh() -> Mesh:
	if _cache.has("shorts"):
		return _cache["shorts"] as Mesh
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = 0.145
	m.bottom_radius = 0.158
	m.height = 0.105
	m.radial_segments = 18
	m.rings = 1
	_cache["shorts"] = m
	return m


static func get_sleeve_mesh() -> Mesh:
	if _cache.has("sleeve"):
		return _cache["sleeve"] as Mesh
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = 0.062
	m.bottom_radius = 0.056
	m.height = 0.105
	m.radial_segments = 14
	_cache["sleeve"] = m
	return m


static func get_forearm_mesh() -> Mesh:
	if _cache.has("forearm"):
		return _cache["forearm"] as Mesh
	var m: CapsuleMesh = CapsuleMesh.new()
	m.radius = 0.044
	m.height = 0.14
	m.radial_segments = 12
	m.rings = 4
	_cache["forearm"] = m
	return m


static func get_wristband_mesh() -> Mesh:
	if _cache.has("wristband"):
		return _cache["wristband"] as Mesh
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = 0.052
	m.bottom_radius = 0.052
	m.height = 0.045
	m.radial_segments = 14
	_cache["wristband"] = m
	return m


static func get_hand_mesh() -> Mesh:
	if _cache.has("hand"):
		return _cache["hand"] as Mesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_ellipsoid(st, Vector3.ZERO, Vector3(0.052, 0.055, 0.050), 12, 8)
	_append_ellipsoid(st, Vector3(0.036, 0.008, 0.0), Vector3(0.024, 0.026, 0.022), 8, 6)
	var arr: ArrayMesh = st.commit()
	_cache["hand"] = arr
	return arr


static func get_gk_glove_mesh(is_left: bool) -> Mesh:
	var key: String = "gk_glove_l" if is_left else "gk_glove_r"
	if _cache.has(key):
		return _cache[key] as Mesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Blocky rounded goalkeeper mitten glove + cuff + thumb
	_append_ellipsoid(st, Vector3(0.0, -0.015, 0.0), Vector3(0.082, 0.088, 0.068), 14, 10)
	_append_cylinder(st, Vector3(0.0, 0.062, 0.0), 0.062, 0.070, 0.065, 14)
	var thumb_z: float = 0.052 if is_left else -0.052
	_append_ellipsoid(st, Vector3(0.058, 0.005, thumb_z * 0.35), Vector3(0.040, 0.046, 0.034), 10, 8)
	var arr: ArrayMesh = st.commit()
	_cache[key] = arr
	return arr


static func get_thigh_mesh() -> Mesh:
	if _cache.has("thigh"):
		return _cache["thigh"] as Mesh
	var m: CapsuleMesh = CapsuleMesh.new()
	m.radius = 0.052
	m.height = 0.135
	m.radial_segments = 12
	m.rings = 3
	_cache["thigh"] = m
	return m


static func get_knee_pad_mesh() -> Mesh:
	if _cache.has("knee_pad"):
		return _cache["knee_pad"] as Mesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3.ZERO, 0.060, 0.060, 0.052, 14)
	_append_ellipsoid(st, Vector3(0.038, 0.0, 0.0), Vector3(0.030, 0.028, 0.036), 10, 6)
	var arr: ArrayMesh = st.commit()
	_cache["knee_pad"] = arr
	return arr


static func get_sock_mesh() -> Mesh:
	if _cache.has("sock"):
		return _cache["sock"] as Mesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3.ZERO, 0.054, 0.050, 0.115, 14)
	_append_cylinder(st, Vector3(0.0, 0.046, 0.0), 0.058, 0.058, 0.022, 14)
	var arr: ArrayMesh = st.commit()
	_cache["sock"] = arr
	return arr


static func get_cleat_mesh() -> Mesh:
	if _cache.has("cleat"):
		return _cache["cleat"] as Mesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Smooth blocky cleat pointing +X
	_append_ellipsoid(st, Vector3(0.030, 0.012, 0.0), Vector3(0.095, 0.038, 0.056), 14, 8)
	_append_ellipsoid(st, Vector3(-0.025, 0.026, 0.0), Vector3(0.052, 0.034, 0.050), 10, 6)
	# Subtle sole plate
	_append_ellipsoid(st, Vector3(0.026, -0.012, 0.0), Vector3(0.090, 0.014, 0.054), 12, 4)
	var arr: ArrayMesh = st.commit()
	_cache["cleat"] = arr
	return arr


static func get_contact_shadow_mesh() -> Mesh:
	if _cache.has("contact_shadow"):
		return _cache["contact_shadow"] as Mesh
	var p: PlaneMesh = PlaneMesh.new()
	p.size = Vector2(0.76, 0.64)
	_cache["contact_shadow"] = p
	return p


# ------------------------------------------------------------------------------
# Blocky Geometric Hairstyles (6 archetypes)
# ------------------------------------------------------------------------------
static func get_hair_mesh(style_id: String) -> Mesh:
	var key: String = "hair_" + style_id
	if _cache.has(key):
		return _cache[key] as Mesh

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match style_id:
		"spiky":
			# Base dome covering upper/back head without covering face (+X, low Y)
			_append_ellipsoid(st, Vector3(-0.025, 0.085, 0.0), Vector3(0.220, 0.165, 0.232), 18, 10)
			_append_ellipsoid(st, Vector3(-0.105, -0.015, 0.0), Vector3(0.145, 0.150, 0.215), 14, 8)
			# Sideburns
			_append_ellipsoid(st, Vector3(0.04, 0.01, -0.202), Vector3(0.055, 0.085, 0.038), 10, 6)
			_append_ellipsoid(st, Vector3(0.04, 0.01, 0.202), Vector3(0.055, 0.085, 0.038), 10, 6)
			# Chunky geometric crown spikes
			var spikes: Array[Array] = [
				[Vector3(0.04, 0.20, 0.0), Vector3(0.08, 0.35, 0.0), 0.078],
				[Vector3(0.00, 0.20, -0.10), Vector3(0.02, 0.33, -0.16), 0.068],
				[Vector3(0.00, 0.20, 0.10), Vector3(0.02, 0.33, 0.16), 0.068],
				[Vector3(-0.07, 0.19, -0.06), Vector3(-0.12, 0.32, -0.10), 0.068],
				[Vector3(-0.07, 0.19, 0.06), Vector3(-0.12, 0.32, 0.10), 0.068],
				[Vector3(-0.11, 0.16, 0.0), Vector3(-0.20, 0.28, 0.0), 0.072],
				[Vector3(0.08, 0.16, -0.08), Vector3(0.15, 0.26, -0.12), 0.058],
				[Vector3(0.08, 0.16, 0.08), Vector3(0.15, 0.26, 0.12), 0.058],
			]
			for sp: Array in spikes:
				_append_cone_segment(st, sp[0] as Vector3, sp[1] as Vector3, float(sp[2]), 0.008, 8)
		"short_tufts":
			# Layered short hair peeking under backwards cap
			_append_ellipsoid(st, Vector3(-0.035, 0.075, 0.0), Vector3(0.212, 0.155, 0.225), 16, 10)
			_append_ellipsoid(st, Vector3(-0.105, -0.025, 0.0), Vector3(0.145, 0.125, 0.210), 14, 8)
			# Cute peeking front bangs (kept safely above eyebrows)
			_append_cone_segment(st, Vector3(0.11, 0.125, -0.08), Vector3(0.205, 0.068, -0.105), 0.056, 0.014, 8)
			_append_cone_segment(st, Vector3(0.12, 0.125, 0.00), Vector3(0.212, 0.064, 0.01), 0.060, 0.014, 8)
			_append_cone_segment(st, Vector3(0.11, 0.125, 0.08), Vector3(0.205, 0.068, 0.105), 0.056, 0.014, 8)
			# Rear neck tufts
			_append_cone_segment(st, Vector3(-0.16, -0.05, -0.09), Vector3(-0.26, -0.11, -0.12), 0.054, 0.014, 8)
			_append_cone_segment(st, Vector3(-0.17, -0.06, 0.00), Vector3(-0.27, -0.12, 0.00), 0.058, 0.014, 8)
			_append_cone_segment(st, Vector3(-0.16, -0.05, 0.09), Vector3(-0.26, -0.11, 0.12), 0.054, 0.014, 8)
		"afro":
			# Voluminous smooth bulbous cloud (character #8 style)
			_append_ellipsoid(st, Vector3(-0.045, 0.105, 0.0), Vector3(0.265, 0.225, 0.285), 18, 12)
			var puffs: Array[Vector3] = [
				Vector3(0.06, 0.22, -0.14), Vector3(0.06, 0.22, 0.14), Vector3(0.04, 0.26, 0.0),
				Vector3(-0.08, 0.25, -0.16), Vector3(-0.08, 0.25, 0.16), Vector3(-0.10, 0.28, 0.0),
				Vector3(-0.20, 0.15, -0.18), Vector3(-0.20, 0.15, 0.18), Vector3(-0.24, 0.14, 0.0),
				Vector3(-0.12, 0.04, -0.25), Vector3(-0.12, 0.04, 0.25),
				Vector3(0.00, 0.12, -0.25), Vector3(0.00, 0.12, 0.25),
				Vector3(-0.16, -0.04, -0.18), Vector3(-0.16, -0.04, 0.18), Vector3(-0.20, -0.05, 0.0),
			]
			for pf: Vector3 in puffs:
				_append_ellipsoid(st, pf, Vector3(0.115, 0.108, 0.115), 10, 8)
		"mohawk":
			# Tapered tight base cap + sculpted central geometric crest
			_append_ellipsoid(st, Vector3(-0.025, 0.075, 0.0), Vector3(0.212, 0.150, 0.220), 16, 10)
			_append_ellipsoid(st, Vector3(-0.115, -0.015, 0.0), Vector3(0.130, 0.120, 0.195), 12, 8)
			var fins: Array[Array] = [
				[Vector3(0.12, 0.16, 0.0), Vector3(0.18, 0.29, 0.0), 0.068],
				[Vector3(0.04, 0.19, 0.0), Vector3(0.07, 0.35, 0.0), 0.078],
				[Vector3(-0.05, 0.19, 0.0), Vector3(-0.04, 0.34, 0.0), 0.076],
				[Vector3(-0.13, 0.15, 0.0), Vector3(-0.16, 0.28, 0.0), 0.068],
				[Vector3(-0.18, 0.07, 0.0), Vector3(-0.25, 0.16, 0.0), 0.056],
			]
			for fin: Array in fins:
				_append_cone_segment(st, fin[0] as Vector3, fin[1] as Vector3, float(fin[2]), 0.018, 8)
		"ponytail":
			# Smooth hair dome + chunky swept ponytail at back (-X)
			_append_ellipsoid(st, Vector3(-0.02, 0.09, 0.0), Vector3(0.225, 0.165, 0.238), 18, 12)
			_append_ellipsoid(st, Vector3(-0.105, -0.01, 0.0), Vector3(0.145, 0.150, 0.215), 14, 10)
			# Soft front side-swept bang
			_append_ellipsoid(st, Vector3(0.145, 0.115, -0.065), Vector3(0.095, 0.068, 0.125), 12, 8)
			_append_ellipsoid(st, Vector3(0.140, 0.125, 0.095), Vector3(0.085, 0.058, 0.095), 12, 8)
			# Ponytail knot + sweeping chunky tail
			_append_ellipsoid(st, Vector3(-0.23, 0.09, 0.0), Vector3(0.065, 0.065, 0.065), 10, 8)
			_append_cone_segment(st, Vector3(-0.24, 0.09, 0.0), Vector3(-0.37, -0.06, 0.0), 0.086, 0.042, 10)
			_append_cone_segment(st, Vector3(-0.36, -0.05, 0.0), Vector3(-0.38, -0.18, 0.0), 0.050, 0.018, 8)
		_: # "bob" — chunky smooth bowl/fringe cap (character #10 style)
			_append_ellipsoid(st, Vector3(-0.025, 0.095, 0.0), Vector3(0.228, 0.172, 0.240), 20, 12)
			_append_ellipsoid(st, Vector3(-0.115, -0.020, 0.0), Vector3(0.145, 0.165, 0.222), 16, 10)
			# Chunky front bangs framing forehead (kept above eyebrows)
			_append_cone_segment(st, Vector3(0.130, 0.135, -0.105), Vector3(0.198, 0.068, -0.125), 0.064, 0.022, 8)
			_append_cone_segment(st, Vector3(0.148, 0.142, -0.02), Vector3(0.208, 0.070, -0.01), 0.070, 0.022, 8)
			_append_cone_segment(st, Vector3(0.138, 0.138, 0.08), Vector3(0.202, 0.068, 0.10), 0.066, 0.022, 8)
			# Side framing locks
			_append_ellipsoid(st, Vector3(0.03, -0.01, -0.208), Vector3(0.068, 0.115, 0.048), 10, 8)
			_append_ellipsoid(st, Vector3(0.03, -0.01, 0.208), Vector3(0.068, 0.115, 0.048), 10, 8)

	var arr: ArrayMesh = st.commit()
	_cache[key] = arr
	return arr


static func build_hair(style_id: String, hair_mat: Material) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Hair_%s" % style_id
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "HairMesh"
	mi.mesh = get_hair_mesh(style_id)
	mi.material_override = hair_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


# ------------------------------------------------------------------------------
# Head Accessories (Headband, Headband with Knot, Backwards Cap, Visor)
# ------------------------------------------------------------------------------
static func build_head_accessory(acc_id: String, acc_mat: Material) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "HeadAcc_%s" % acc_id

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match acc_id:
		"headband":
			_append_band_ring(st, Vector3(-0.005, 0.090, 0.0), 0.222, 0.238, 0.048, 24)
		"headband_knot":
			_append_band_ring(st, Vector3(-0.005, 0.090, 0.0), 0.224, 0.240, 0.054, 24)
			# Side knot & two playful angled ribbon tails on back-right (-X, +Z)
			_append_ellipsoid(st, Vector3(-0.17, 0.090, 0.155), Vector3(0.046, 0.040, 0.044), 10, 6)
			_append_cone_segment(st, Vector3(-0.18, 0.090, 0.165), Vector3(-0.28, 0.140, 0.235), 0.032, 0.018, 6)
			_append_cone_segment(st, Vector3(-0.18, 0.084, 0.165), Vector3(-0.29, 0.012, 0.225), 0.034, 0.018, 6)
		"cap_back":
			# Rounded sporty cap dome + top button + rear brim pointing -X
			_append_ellipsoid(st, Vector3(-0.005, 0.120, 0.0), Vector3(0.218, 0.145, 0.234), 22, 12)
			_append_band_ring(st, Vector3(-0.005, 0.088, 0.0), 0.216, 0.232, 0.044, 24)
			_append_ellipsoid(st, Vector3(-0.008, 0.268, 0.0), Vector3(0.036, 0.024, 0.036), 10, 6)
			_append_ellipsoid(st, Vector3(-0.240, 0.075, 0.0), Vector3(0.130, 0.022, 0.170), 14, 6)
		"visor":
			# Wraparound band + curved forward visor brim pointing +X (character #8 style)
			_append_band_ring(st, Vector3(-0.005, 0.084, 0.0), 0.228, 0.244, 0.052, 24)
			_append_ellipsoid(st, Vector3(0.225, 0.066, 0.0), Vector3(0.122, 0.024, 0.180), 14, 6)
		_:
			return root

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "HeadAccMesh"
	mi.mesh = st.commit()
	mi.material_override = acc_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


# ------------------------------------------------------------------------------
# Face Accessories (Sport Goggles & Sunglasses — perched on brow/cap or eyes)
# ------------------------------------------------------------------------------
static func build_face_accessory(
	acc_id: String,
	frame_mat: Material,
	lens_mat: Material
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "FaceAcc_%s" % acc_id
	if acc_id == "none" or acc_id.is_empty():
		return root

	var st_frame: SurfaceTool = SurfaceTool.new()
	st_frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_lens: SurfaceTool = SurfaceTool.new()
	st_lens.begin(Mesh.PRIMITIVE_TRIANGLES)

	if acc_id == "sport_goggles":
		# Bold curved sport goggles hugging cap/brow (character #1 style)
		_append_band_ring(st_frame, Vector3(-0.005, -0.005, 0.0), 0.222, 0.238, 0.028, 24)
		# Left & right frame housings
		_append_ellipsoid(st_frame, Vector3(0.205, -0.010, -0.074), Vector3(0.034, 0.048, 0.064), 12, 8)
		_append_ellipsoid(st_frame, Vector3(0.205, -0.010, 0.074), Vector3(0.034, 0.048, 0.064), 12, 8)
		# Bridge
		_append_ellipsoid(st_frame, Vector3(0.216, -0.003, 0.0), Vector3(0.022, 0.018, 0.032), 8, 6)
		# Tinted rounded sporty lenses
		_append_ellipsoid(st_lens, Vector3(0.224, -0.010, -0.074), Vector3(0.024, 0.037, 0.050), 12, 8)
		_append_ellipsoid(st_lens, Vector3(0.224, -0.010, 0.074), Vector3(0.024, 0.037, 0.050), 12, 8)
	elif acc_id == "sunglasses":
		# Chunky stylish sunglasses hugging brow/headband (character #4 style)
		_append_ellipsoid(st_frame, Vector3(0.208, -0.010, -0.072), Vector3(0.026, 0.045, 0.062), 12, 8)
		_append_ellipsoid(st_frame, Vector3(0.208, -0.010, 0.072), Vector3(0.026, 0.045, 0.062), 12, 8)
		_append_ellipsoid(st_frame, Vector3(0.216, -0.001, 0.0), Vector3(0.022, 0.015, 0.032), 8, 6)
		# Temple arms curving back along head sides
		_append_cone_segment(st_frame, Vector3(0.194, 0.0, -0.128), Vector3(-0.02, -0.005, -0.232), 0.016, 0.013, 6)
		_append_cone_segment(st_frame, Vector3(0.194, 0.0, 0.128), Vector3(-0.02, -0.005, 0.232), 0.016, 0.013, 6)
		# Lenses
		_append_ellipsoid(st_lens, Vector3(0.223, -0.010, -0.072), Vector3(0.016, 0.033, 0.047), 12, 8)
		_append_ellipsoid(st_lens, Vector3(0.223, -0.010, 0.072), Vector3(0.016, 0.033, 0.047), 12, 8)

	var frame_mi: MeshInstance3D = MeshInstance3D.new()
	frame_mi.name = "Frames"
	frame_mi.mesh = st_frame.commit()
	frame_mi.material_override = frame_mat
	frame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(frame_mi)

	var lens_mi: MeshInstance3D = MeshInstance3D.new()
	lens_mi.name = "Lenses"
	lens_mi.mesh = st_lens.commit()
	lens_mi.material_override = lens_mat
	lens_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lens_mi)

	return root


# ------------------------------------------------------------------------------
# Smooth SurfaceTool Geometry Helpers
# ------------------------------------------------------------------------------
static func _append_ellipsoid(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	segs: int,
	rings: int
) -> void:
	for r_i: int in range(rings):
		var v0: float = float(r_i) / float(rings)
		var v1: float = float(r_i + 1) / float(rings)
		var phi0: float = lerpf(-PI * 0.5, PI * 0.5, v0)
		var phi1: float = lerpf(-PI * 0.5, PI * 0.5, v1)
		for s_i: int in range(segs):
			var u0: float = float(s_i) / float(segs)
			var u1: float = float(s_i + 1) / float(segs)
			var th0: float = u0 * TAU
			var th1: float = u1 * TAU

			var d00: Vector3 = Vector3(cos(phi0) * cos(th0), sin(phi0), cos(phi0) * sin(th0))
			var d10: Vector3 = Vector3(cos(phi0) * cos(th1), sin(phi0), cos(phi0) * sin(th1))
			var d11: Vector3 = Vector3(cos(phi1) * cos(th1), sin(phi1), cos(phi1) * sin(th1))
			var d01: Vector3 = Vector3(cos(phi1) * cos(th0), sin(phi1), cos(phi1) * sin(th0))

			var p00: Vector3 = center + Vector3(d00.x * radii.x, d00.y * radii.y, d00.z * radii.z)
			var p10: Vector3 = center + Vector3(d10.x * radii.x, d10.y * radii.y, d10.z * radii.z)
			var p11: Vector3 = center + Vector3(d11.x * radii.x, d11.y * radii.y, d11.z * radii.z)
			var p01: Vector3 = center + Vector3(d01.x * radii.x, d01.y * radii.y, d01.z * radii.z)

			var n00: Vector3 = Vector3(d00.x / radii.x, d00.y / radii.y, d00.z / radii.z).normalized()
			var n10: Vector3 = Vector3(d10.x / radii.x, d10.y / radii.y, d10.z / radii.z).normalized()
			var n11: Vector3 = Vector3(d11.x / radii.x, d11.y / radii.y, d11.z / radii.z).normalized()
			var n01: Vector3 = Vector3(d01.x / radii.x, d01.y / radii.y, d01.z / radii.z).normalized()

			_emit_tri(st, p00, n00, p11, n11, p10, n10)
			_emit_tri(st, p00, n00, p01, n01, p11, n11)


static func _append_cylinder(
	st: SurfaceTool,
	center: Vector3,
	top_r: float,
	bot_r: float,
	height: float,
	segs: int
) -> void:
	var hy: float = height * 0.5
	for i: int in range(segs):
		var a0: float = float(i) / float(segs) * TAU
		var a1: float = float(i + 1) / float(segs) * TAU
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var b0: Vector3 = center + Vector3(c0 * bot_r, -hy, s0 * bot_r)
		var b1: Vector3 = center + Vector3(c1 * bot_r, -hy, s1 * bot_r)
		var t1: Vector3 = center + Vector3(c1 * top_r, hy, s1 * top_r)
		var t0: Vector3 = center + Vector3(c0 * top_r, hy, s0 * top_r)
		var n0: Vector3 = Vector3(c0, 0.0, s0)
		var n1: Vector3 = Vector3(c1, 0.0, s1)
		_emit_tri(st, b0, n0, t1, n1, b1, n1)
		_emit_tri(st, b0, n0, t0, n0, t1, n1)
		_emit_tri(st, center + Vector3(0.0, hy, 0.0), Vector3.UP, t1, Vector3.UP, t0, Vector3.UP)
		_emit_tri(st, center + Vector3(0.0, -hy, 0.0), Vector3.DOWN, b0, Vector3.DOWN, b1, Vector3.DOWN)


static func _append_band_ring(
	st: SurfaceTool,
	center: Vector3,
	rx: float,
	rz: float,
	height: float,
	segs: int
) -> void:
	var hy: float = height * 0.5
	var inner_scale: float = 0.88
	for i: int in range(segs):
		var a0: float = float(i) / float(segs) * TAU
		var a1: float = float(i + 1) / float(segs) * TAU
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		var ob0: Vector3 = center + Vector3(c0 * rx, -hy, s0 * rz)
		var ob1: Vector3 = center + Vector3(c1 * rx, -hy, s1 * rz)
		var ot1: Vector3 = center + Vector3(c1 * rx, hy, s1 * rz)
		var ot0: Vector3 = center + Vector3(c0 * rx, hy, s0 * rz)
		var n0: Vector3 = Vector3(c0, 0.0, s0).normalized()
		var n1: Vector3 = Vector3(c1, 0.0, s1).normalized()
		_emit_tri(st, ob0, n0, ot1, n1, ob1, n1)
		_emit_tri(st, ob0, n0, ot0, n0, ot1, n1)

		var ib0: Vector3 = center + Vector3(c0 * rx * inner_scale, -hy, s0 * rz * inner_scale)
		var ib1: Vector3 = center + Vector3(c1 * rx * inner_scale, -hy, s1 * rz * inner_scale)
		var it1: Vector3 = center + Vector3(c1 * rx * inner_scale, hy, s1 * rz * inner_scale)
		var it0: Vector3 = center + Vector3(c0 * rx * inner_scale, hy, s0 * rz * inner_scale)
		_emit_tri(st, ot0, Vector3.UP, it1, Vector3.UP, ot1, Vector3.UP)
		_emit_tri(st, ot0, Vector3.UP, it0, Vector3.UP, it1, Vector3.UP)
		_emit_tri(st, ob0, Vector3.DOWN, ob1, Vector3.DOWN, ib1, Vector3.DOWN)
		_emit_tri(st, ob0, Vector3.DOWN, ib1, Vector3.DOWN, ib0, Vector3.DOWN)
		_emit_tri(st, ib0, -n0, ib1, -n1, it1, -n1)
		_emit_tri(st, ib0, -n0, it1, -n1, it0, -n0)


static func _append_cone_segment(
	st: SurfaceTool,
	base_pt: Vector3,
	tip_pt: Vector3,
	r_base: float,
	r_tip: float,
	segs: int
) -> void:
	var axis: Vector3 = tip_pt - base_pt
	if axis.length_squared() <= 1e-6:
		return
	var up: Vector3 = axis.normalized()
	var ref: Vector3 = Vector3.UP if absf(up.y) < 0.92 else Vector3.RIGHT
	var tangent: Vector3 = up.cross(ref).normalized()
	var bitangent: Vector3 = up.cross(tangent).normalized()

	for i: int in range(segs):
		var a0: float = float(i) / float(segs) * TAU
		var a1: float = float(i + 1) / float(segs) * TAU
		var dir0: Vector3 = tangent * cos(a0) + bitangent * sin(a0)
		var dir1: Vector3 = tangent * cos(a1) + bitangent * sin(a1)
		var b0: Vector3 = base_pt + dir0 * r_base
		var b1: Vector3 = base_pt + dir1 * r_base
		var t1: Vector3 = tip_pt + dir1 * r_tip
		var t0: Vector3 = tip_pt + dir0 * r_tip
		var n0: Vector3 = (dir0 + up * 0.35).normalized()
		var n1: Vector3 = (dir1 + up * 0.35).normalized()
		_emit_tri(st, b0, n0, t1, n1, b1, n1)
		_emit_tri(st, b0, n0, t0, n0, t1, n1)
		_emit_tri(st, tip_pt, up, t0, up, t1, up)
		_emit_tri(st, base_pt, -up, b1, -up, b0, -up)


static func _emit_tri(
	st: SurfaceTool,
	p0: Vector3, n0: Vector3,
	p1: Vector3, n1: Vector3,
	p2: Vector3, n2: Vector3
) -> void:
	# Godot 4 cull_back treats clockwise triangles as front-facing:
	# outward geometric normal is (p2 - p0).cross(p1 - p0).
	var geo_n: Vector3 = (p2 - p0).cross(p1 - p0)
	var avg_n: Vector3 = n0 + n1 + n2
	if geo_n.dot(avg_n) < 0.0:
		st.set_normal(n0)
		st.add_vertex(p0)
		st.set_normal(n2)
		st.add_vertex(p2)
		st.set_normal(n1)
		st.add_vertex(p1)
		return
	st.set_normal(n0)
	st.add_vertex(p0)
	st.set_normal(n1)
	st.add_vertex(p1)
	st.set_normal(n2)
	st.add_vertex(p2)
