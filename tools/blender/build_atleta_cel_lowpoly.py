"""
build_atleta_cel_lowpoly.py
===============================================================================
Gerador procedural do zero — Atleta Low-Poly Cel-Shaded (2 Tons + Outline)
"Projeto Tabletop Soccer" (Godot 4)

Fidelidade visual à referência:
  - Altura total: ~0.95 m (escala 1:1 para grid 1.0, frente em +Y, pés em Z=0).
  - Silhueta esguia/atlética: cabeça low-poly (14x10) ~39% da altura, sem
    pescoço, orelhas semicirculares marcantes, tronco A-line/"garrafa" (12
    lados) fundindo ao calção curto reto, pernas tubulares finas (10 lados).
  - EXCEÇÃO OBRIGATÓRIA: braços tubulares finos (8 lados) conectados ao corpo
    em A-Pose (UpperArm_L/R -> Forearm_L/R -> Hand_L/R), SEM mãos flutuantes.
  - ZERO placas cinzas: rosto competitivo aplicado via textura RGBA 100%
    transparente na UV frontal da cabeça; número "9" e listras laranja aplicados
    direto na UV do tronco e calção.
  - Contorno preto grosso (Solidify inverted-hull, #0A0A0A, backface culling)
    e sombreamento cel-shaded seco de 2 tons (ColorRamp CONSTANT, Standard).
  - Exportador em lote desliga Solidify ("Outline_Hull") ao gerar .glb, pois o
    Godot 4 aplica o outline via `next_pass` (`cel_outline.gdshader`).

Compatibilidade: Blender 4.x e Blender 5.x (apenas bpy, bmesh, mathutils, os, math).
===============================================================================
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler


# =============================================================================
# 1. PARÂMETROS GLOBAIS E SOCKETS (~0.95m, esguio e low-poly)
# =============================================================================

FPS = 30
EPS = 1e-4

# Cabeça low-poly (16 segs x 12 rings, rebaixada para encaixar no pescoço -> altura ~0.90m)
HEAD_CENTER = Vector((0.0, 0.0, 0.714))
HEAD_RADII = Vector((0.175, 0.158, 0.184))  # Topo Z=0.898, queixo base Z=0.530

# Tronco contínuo em garrafa / A-line
TORSO_Z_MIN = 0.314
TORSO_Z_MAX = 0.538

# Calção curto reto (esguio)
SHORTS_Z_TOP = 0.322
SHORTS_Z_LEG_BOTTOM = 0.218

# Pernas tubulares finas e próximas (~10% mais curtas)
LEG_X = 0.056
HIP_Y, HIP_Z = 0.000, 0.242
KNEE_Y, KNEE_Z = 0.004, 0.166
ANKLE_Y, ANKLE_Z = 0.000, 0.062

# Braços orgânicos conectados ao corpo com levíssima flexão natural no cotovelo
SHOULDER_POS_R = Vector((0.078, 0.000, 0.488))
ELBOW_POS_R    = Vector((0.148, 0.014, 0.382))
WRIST_POS_R    = Vector((0.194, 0.032, 0.294))
HAND_POS_R     = Vector((0.200, 0.036, 0.278))

OUTLINE_THICKNESS = 0.0085

SOCKETS = {
    "Socket_Head":   HEAD_CENTER.copy(),
    "Socket_Torso":  Vector((0.0, 0.0, 0.426)),
    "Socket_Hand_L": Vector((-HAND_POS_R.x, HAND_POS_R.y, HAND_POS_R.z)),
    "Socket_Hand_R": HAND_POS_R.copy(),
    "Socket_Knee_L": Vector((-LEG_X, KNEE_Y, KNEE_Z)),
    "Socket_Knee_R": Vector(( LEG_X, KNEE_Y, KNEE_Z)),
    "Socket_Foot_L": Vector((-LEG_X, ANKLE_Y, 0.000)),
    "Socket_Foot_R": Vector(( LEG_X, ANKLE_Y, 0.000)),
}

COLLECTION_EXPORT_MAP = {
    "01_TorsoStyles": "torso",
    "02_Hair":        "hair",
    "03_HeadAcc":     "head_acc",
    "04_FaceAcc":     "face_acc",
    "05_Gear":        "gear",
    "06_HeadShapes":  "head",
}

HEAD_SHAPE_IDS = (
    "head_oval",
    "head_round",
    "head_square",
    "head_long",
    "head_wide",
    "head_pointed",
)


# =============================================================================
# 2. HELPERS BLENDER 4.x / 5.x, OUTLINE INVERTED-HULL E MALHA LIMPA
# =============================================================================

def clear_scene():
    """Limpa a cena preservando add-ons e configura Color Management Standard."""
    scene = bpy.context.scene
    if bpy.context.active_object and bpy.context.active_object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')

    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(scene.collection.children):
        scene.collection.children.unlink(col)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)
    for pool in (
        bpy.data.meshes, bpy.data.armatures, bpy.data.actions,
        bpy.data.materials, bpy.data.images, bpy.data.lights,
        bpy.data.cameras, bpy.data.worlds,
    ):
        for db in list(pool):
            pool.remove(db, do_unlink=True)

    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = FPS
    scene.render.fps_base = 1.0
    scene.render.engine = 'BLENDER_EEVEE'

    # Color Management = Standard (NUNCA AgX/Filmic — cores chapadas e fiéis!)
    vs = scene.view_settings
    for vt in ('Standard', 'Raw', 'NONE'):
        try:
            vs.view_transform = vt
            break
        except TypeError:
            continue
    try:
        vs.look = 'None'
    except TypeError:
        pass
    vs.exposure = 0.0
    vs.gamma = 1.0


def ensure_collection(name):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def apply_shade_smooth(mesh):
    if hasattr(mesh, "shade_smooth"):
        mesh.shade_smooth()
    elif len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def add_outline_modifier(obj, mat_outline, thickness=OUTLINE_THICKNESS):
    """Aplica contorno preto grosso estilo inverted-hull via Solidify."""
    if mat_outline is None:
        return
    names = [m.name for m in obj.data.materials if m]
    if mat_outline.name not in names:
        obj.data.materials.append(mat_outline)
        names.append(mat_outline.name)
    slot_idx = names.index(mat_outline.name)

    mod = obj.modifiers.new(name="Outline_Hull", type='SOLIDIFY')
    mod.thickness = thickness
    mod.offset = -1.0             # Mantém malha base no lugar e expande outline para fora
    mod.use_flip_normals = True   # Inverted hull
    mod.use_even_offset = False   # Evita espigões nas quinas low-poly
    mod.use_rim = False
    mod.material_offset = slot_idx


def _tag_new_faces(bm, before_faces, mat_index=1):
    for f in bm.faces:
        if f not in before_faces:
            f.material_index = mat_index


def finalize_bmesh(bm, name, collection, material, mat_outline=None, outline_thickness=OUTLINE_THICKNESS, weld_dist=EPS, recalc_normals=True, smooth=True):
    if weld_dist > 0.0 and len(bm.verts) > 0:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld_dist)
    if recalc_normals and len(bm.faces) > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        apply_shade_smooth(mesh)

    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if material is not None:
        obj.data.materials.append(material)
    if mat_outline is not None and outline_thickness > 0.0:
        add_outline_modifier(obj, mat_outline, thickness=outline_thickness)
    return obj


def finalize_modular_bmesh(bm, name, collection, socket_name, material, mat_outline=None, secondary_mat=None, outline_thickness=OUTLINE_THICKNESS, weld_dist=EPS, recalc_normals=True, smooth=True):
    pivot = SOCKETS[socket_name]
    if weld_dist > 0.0 and len(bm.verts) > 0:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld_dist)
    if recalc_normals and len(bm.faces) > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.translate(bm, vec=-pivot, verts=bm.verts)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        apply_shade_smooth(mesh)

    obj = bpy.data.objects.new(name, mesh)
    obj.location = pivot.copy()
    obj["socket_name"] = socket_name
    collection.objects.link(obj)
    if material is not None:
        obj.data.materials.append(material)
    if secondary_mat is not None:
        obj.data.materials.append(secondary_mat)
    if mat_outline is not None and outline_thickness > 0.0:
        add_outline_modifier(obj, mat_outline, thickness=outline_thickness)
    return obj


def _smoothstep(e0, e1, x):
    if abs(e1 - e0) < EPS:
        return 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def _head_shape_raw_point(az_rad, el_rad, shape_id="head_oval"):
    """
    Forma paramétrica de cabeça com CALOTA SUPERIOR PADRONIZADA (el >= ~19°)
    e BASE DO QUEIXO ALINHADA (z_raw <= -1.00) para nenhuma cabeça flutuar.
    """
    rx, ry, rz = HEAD_RADII.x, HEAD_RADII.y, HEAD_RADII.z
    cos_e = math.cos(el_rad)
    s_z = math.sin(el_rad)
    dx = cos_e * math.sin(az_rad)
    dy = cos_e * math.cos(az_rad)

    # t_lower = 0.0 na calota superior (el >= ~18.7°), 1.0 no queixo/maxilar
    t_lower = _smoothstep(0.32, -0.15, s_z)
    neg_z = max(0.0, -s_z)

    x_mul = 1.0
    y_mul = 1.0
    z_lower_mul = 1.0
    taper = 1.0 - 0.22 * (neg_z ** 1.38)
    jaw_sq = 0.0
    chin_flat = 0.0

    if shape_id == "head_round":
        x_mul = 1.07
        y_mul = 1.04
        z_lower_mul = 1.00
        taper = 1.0 - 0.05 * (neg_z ** 1.8)
    elif shape_id == "head_square":
        x_mul = 1.06
        y_mul = 1.02
        z_lower_mul = 1.04
        taper = 1.0 - 0.06 * (neg_z ** 2.2)
        jaw_sq = 0.16 * _smoothstep(-0.08, -0.68, s_z) * (1.0 - _smoothstep(-0.78, -0.99, s_z))
        chin_flat = 0.04 * _smoothstep(-0.72, -1.0, s_z)
    elif shape_id == "head_long":
        x_mul = 0.90
        y_mul = 0.94
        z_lower_mul = 1.09
        taper = 1.0 - 0.24 * (neg_z ** 1.30)
    elif shape_id == "head_wide":
        x_mul = 1.17
        y_mul = 1.07
        z_lower_mul = 1.00
        taper = 1.0 - 0.10 * (neg_z ** 1.65)
    elif shape_id == "head_pointed":
        x_mul = 0.98
        y_mul = 0.99
        z_lower_mul = 1.05
        taper = 1.0 - 0.42 * (neg_z ** 1.18)

    # Aplica variação de forma ponderada por t_lower para preservar o topo do crânio
    eff_x = 1.0 + (x_mul - 1.0) * t_lower
    eff_y = 1.0 + (y_mul - 1.0) * t_lower
    eff_taper = 1.0 + (taper - 1.0) * t_lower

    # Superelipse leve no maxilar para o formato quadrado
    if jaw_sq > 0.0:
        cx_abs = abs(math.sin(az_rad))
        cy_abs = abs(math.cos(az_rad))
        p_norm = (cx_abs ** 4.0 + cy_abs ** 4.0) ** 0.25
        sq_boost = (1.0 / max(0.35, p_norm) - 1.0) * jaw_sq
        eff_x *= (1.0 + sq_boost)
        eff_y *= (1.0 + sq_boost * 0.6)

    px = HEAD_CENTER.x + rx * dx * eff_x * eff_taper
    py = HEAD_CENTER.y + ry * dy * eff_y * eff_taper
    z_raw = s_z * (1.0 + (z_lower_mul - 1.0) * t_lower)
    if chin_flat > 0.0:
        z_raw += chin_flat * (neg_z ** 2.0)
    # Arredonda suavemente o topo do crânio (remove aspecto cônico/pontudo)
    if s_z > 0.30:
        crown_round = 1.0 + 0.048 * math.sin(math.pi * _smoothstep(0.30, 0.96, s_z))
        px = HEAD_CENTER.x + (px - HEAD_CENTER.x) * crown_round
        py = HEAD_CENTER.y + (py - HEAD_CENTER.y) * crown_round
        if s_z > 0.88:
            z_raw -= 0.028 * _smoothstep(0.88, 1.0, s_z)
    pz = HEAD_CENTER.z + rz * z_raw
    return Vector((px, py, pz))


def head_surface_point_shaped(az_rad, el_rad, radial_offset=0.0, shape_id="head_oval"):
    """Ponto e normal externa exata (via diferenças finitas) para qualquer formato de cabeça."""
    pt = _head_shape_raw_point(az_rad, el_rad, shape_id)
    d = 1e-3
    el_c = max(-math.pi * 0.495, min(math.pi * 0.495, el_rad))
    p_az = _head_shape_raw_point(az_rad + d, el_c, shape_id) - _head_shape_raw_point(az_rad - d, el_c, shape_id)
    p_el = _head_shape_raw_point(az_rad, min(math.pi * 0.498, el_c + d), shape_id) - _head_shape_raw_point(az_rad, max(-math.pi * 0.498, el_c - d), shape_id)
    n = p_el.cross(p_az)
    out_ref = pt - HEAD_CENTER
    if n.length < 1e-7:
        n = out_ref.normalized() if out_ref.length > EPS else Vector((0.0, 1.0, 0.0))
    else:
        n.normalize()
        if n.dot(out_ref) < 0.0:
            n = -n
    return pt + n * radial_offset, n


def head_surface_point(az_rad, el_rad, radial_offset=0.0):
    """Ponto e normal sobre a cabeça padrão (head_oval; az=0 -> frente +Y)."""
    return head_surface_point_shaped(az_rad, el_rad, radial_offset, "head_oval")


def _add_tube_between(bm, p0, p1, r0, r1, segs=8, rings=3, cap=True, uv_layer=None, v0=0.0, v1=1.0):
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    if axis.length < EPS:
        return
    z_dir = axis.normalized()
    ref = Vector((0.0, 1.0, 0.0)) if abs(z_dir.y) < 0.9 else Vector((1.0, 0.0, 0.0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    all_rings = []
    for j in range(rings + 1):
        t = j / rings
        c = p0.lerp(p1, t)
        r = r0 + (r1 - r0) * t
        all_rings.append([bm.verts.new(c + (x_dir * math.cos(2 * math.pi * s / segs) + y_dir * math.sin(2 * math.pi * s / segs)) * r) for s in range(segs)])
    for j in range(rings):
        va = v0 + (v1 - v0) * (j / rings)
        vb = v0 + (v1 - v0) * ((j + 1) / rings)
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((all_rings[j][s], all_rings[j][sn], all_rings[j + 1][sn], all_rings[j + 1][s]))
            if uv_layer is not None:
                ua, ub = s / segs, (1.0 if sn == 0 else sn / segs)
                for lp, uv in zip(f.loops, ((ua, va), (ub, va), (ub, vb), (ua, vb))):
                    lp[uv_layer].uv = uv
    if cap:
        f0 = bm.faces.new(list(reversed(all_rings[0])))
        f1 = bm.faces.new(all_rings[-1])
        if uv_layer is not None:
            for lp in f0.loops:
                lp[uv_layer].uv = (0.5, v0)
            for lp in f1.loops:
                lp[uv_layer].uv = (0.5, v1)


def _add_ellipsoid(bm, center, radii, rot_euler=(0.0, 0.0, 0.0), u_segs=10, v_segs=6, uv_layer=None, uv_v=0.5):
    temp = bmesh.new()
    bmesh.ops.create_uvsphere(temp, u_segments=u_segs, v_segments=v_segs, radius=1.0)
    m = Matrix.Translation(Vector(center)) @ Euler(rot_euler, 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    bmesh.ops.transform(temp, matrix=m, verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        nf = bm.faces.new([vmap[v.index] for v in f.verts])
        if uv_layer is not None:
            for lp in nf.loops:
                lp[uv_layer].uv = (0.5, uv_v)
    temp.free()


def get_or_create_fcurve(action, obj, data_path, index=0):
    if hasattr(action, "fcurve_ensure_for_datablock"):
        return action.fcurve_ensure_for_datablock(obj, data_path, index=index)
    fc = action.fcurves.find(data_path=data_path, index=index)
    if fc is None:
        fc = action.fcurves.new(data_path=data_path, index=index)
    return fc


def iter_action_fcurves(action):
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    res = []
    for layer in getattr(action, "layers", []):
        for strip in getattr(layer, "strips", []):
            for bag in getattr(strip, "channelbags", []):
                res.extend(bag.fcurves)
    return res


# =============================================================================
# 3. TEXTURAS PNG 100% TRANSPARENTES (ROSTO + UNIFORME #9 + CALÇÃO)
# =============================================================================

def _blend(buf, w, h, x, y, r, g, b, a):
    if x < 0 or x >= w or y < 0 or y >= h or a <= 0.0:
        return
    i = (y * w + x) * 4
    da = buf[i + 3]
    oa = a + da * (1.0 - a)
    if oa <= 1e-5:
        return
    buf[i + 0] = (r * a + buf[i + 0] * da * (1.0 - a)) / oa
    buf[i + 1] = (g * a + buf[i + 1] * da * (1.0 - a)) / oa
    buf[i + 2] = (b * a + buf[i + 2] * da * (1.0 - a)) / oa
    buf[i + 3] = oa


def _line(buf, w, h, x0, y0, x1, y1, radius, col, feather=1.0):
    r, g, b, a = col
    vx, vy = x1 - x0, y1 - y0
    l2 = vx * vx + vy * vy
    for y in range(max(0, int(min(y0, y1) - radius - feather - 2)), min(h, int(max(y0, y1) + radius + feather + 3))):
        for x in range(max(0, int(min(x0, x1) - radius - feather - 2)), min(w, int(max(x0, x1) + radius + feather + 3))):
            t = 0.0 if l2 < 1e-6 else max(0.0, min(1.0, ((x - x0) * vx + (y - y0) * vy) / l2))
            d = math.hypot(x - (x0 + vx * t), y - (y0 + vy * t)) - radius
            if d < feather:
                cov = 1.0 if d <= -feather else (feather - d) / (2.0 * feather)
                _blend(buf, w, h, x, y, r, g, b, a * max(0.0, min(1.0, cov)))


def _poly_fill(buf, w, h, pts, col):
    """Preenche polígono simples 2D via scanline."""
    r, g, b, a = col
    ys = [p[1] for p in pts]
    y0, y1 = max(0, int(min(ys))), min(h - 1, int(max(ys)) + 1)
    n = len(pts)
    for y in range(y0, y1 + 1):
        xs = []
        for i in range(n):
            p1, p2 = pts[i], pts[(i + 1) % n]
            if (p1[1] <= y < p2[1]) or (p2[1] <= y < p1[1]):
                t = (y - p1[1]) / (p2[1] - p1[1])
                xs.append(p1[0] + t * (p2[0] - p1[0]))
        xs.sort()
        for k in range(0, len(xs) - 1, 2):
            for x in range(max(0, int(xs[k])), min(w, int(xs[k + 1]) + 1)):
                _blend(buf, w, h, x, y, r, g, b, a)


def _ellipse(buf, w, h, cx, cy, rx, ry, col, feather=1.0):
    r, g, b, a = col
    for y in range(max(0, int(cy - ry - feather - 2)), min(h, int(cy + ry + feather + 3))):
        dy = (y - cy) / ry
        for x in range(max(0, int(cx - rx - feather - 2)), min(w, int(cx + rx + feather + 3))):
            dx = (x - cx) / rx
            edge = (math.hypot(dx, dy) - 1.0) * min(rx, ry)
            if edge < feather:
                cov = 1.0 if edge <= -feather else (feather - edge) / (2.0 * feather)
                _blend(buf, w, h, x, y, r, g, b, a * max(0.0, min(1.0, cov)))


def _srgb_to_linear_c(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(hex_str, alpha=1.0):
    """Converte '#RRGGBB' sRGB para RGBA linear exato (fidelidade com view_transform Standard)."""
    h = hex_str.lstrip("#")
    r = _srgb_to_linear_c(int(h[0:2], 16) / 255.0)
    g = _srgb_to_linear_c(int(h[2:4], 16) / 255.0)
    b = _srgb_to_linear_c(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def create_face_texture(name="TEX_Face_Competitive", size=512):
    """
    Textura RGBA com FUNDO 100% TRANSPARENTE aplicada diretamente na UV da
    própria cabeça (ZERO placa cinza): olhos competitivos grandes e expressivos
    com íris índigo, sobrancelhas firmes, nariz em "L" e boca reta séria.
    """
    buf = [0.0] * (size * size * 4)
    s = float(size)
    black = (0.01, 0.01, 0.012, 1.0)
    white = (0.98, 0.98, 0.99, 1.0)
    iris = (0.14, 0.13, 0.42, 1.0)
    pupil = (0.02, 0.02, 0.04, 1.0)

    for side in (-1.0, 1.0):
        # Olho em amêndoa angulada competitiva (bem grande e legível!)
        cx = 0.50 + side * 0.215
        cy = 0.575
        pts_sclera = [
            ((cx - side * 0.140) * s, (cy - 0.025) * s),  # canto interno baixo
            ((cx - side * 0.092) * s, (cy + 0.036) * s),  # pálpebra interna
            ((cx + side * 0.130) * s, (cy + 0.088) * s),  # canto externo alto
            ((cx + side * 0.134) * s, (cy + 0.022) * s),  # borda externa
            ((cx + side * 0.046) * s, (cy - 0.055) * s),  # base externa
            ((cx - side * 0.075) * s, (cy - 0.058) * s),  # base interna
        ]
        _poly_fill(buf, size, size, pts_sclera, white)

        # Íris índigo + pupila + brilho pontual
        ix = (cx - side * 0.010) * s
        iy = (cy + 0.006) * s
        _ellipse(buf, size, size, ix, iy, 0.054 * s, 0.054 * s, iris, feather=1.0)
        _ellipse(buf, size, size, ix, iy - 0.004 * s, 0.024 * s, 0.024 * s, pupil, feather=0.8)
        _ellipse(buf, size, size, ix - 0.016 * s, iy + 0.018 * s, 0.012 * s, 0.012 * s, white, feather=0.6)

        # Contorno preto grosso ao redor do olho + pálpebra superior forte
        for i in range(len(pts_sclera)):
            p0, p1 = pts_sclera[i], pts_sclera[(i + 1) % len(pts_sclera)]
            thick = (0.018 if i in (1, 2) else 0.0105) * s
            _line(buf, size, size, p0[0], p0[1], p1[0], p1[1], thick, black, feather=0.8)

        # Sobrancelha firme e angulada
        _line(buf, size, size, (cx - side * 0.165) * s, (cy + 0.052) * s, (cx + side * 0.130) * s, (cy + 0.160) * s, 0.0145 * s, black, feather=0.8)

    # Nariz minimalista em "L" angulado
    _line(buf, size, size, 0.506 * s, 0.440 * s, 0.472 * s, 0.362 * s, 0.011 * s, black, feather=0.8)
    _line(buf, size, size, 0.472 * s, 0.362 * s, 0.505 * s, 0.340 * s, 0.010 * s, black, feather=0.8)

    # Boca séria / reta e firme
    _line(buf, size, size, 0.395 * s, 0.215 * s, 0.605 * s, 0.215 * s, 0.012 * s, black, feather=0.8)

    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


def _draw_block_9(buf, w, h, cx, cy, scale_h, col):
    """Desenha dígito '9' angular esportivo de alto contraste direto na UV da camisa."""
    sh = scale_h
    sw = scale_h * 0.58
    t = scale_h * 0.135
    x0, x1 = cx - sw * 0.5, cx + sw * 0.5
    y0, y1 = cy - sh * 0.5, cy + sh * 0.5
    ym = cy + sh * 0.02
    segs = [
        (x0, y1, x1, y1),  # topo
        (x0, y1, x0, ym),  # esquerda cima
        (x1, y1, x1, y0),  # direita inteira
        (x0, ym, x1, ym),  # barra meio
        (x0, y0, x1, y0),  # base
    ]
    for a, b, c, d in segs:
        _line(buf, w, h, a, b, c, d, t * 0.5, col, feather=0.8)


def create_uniform_texture(name="TEX_Uniform_9", size=512):
    """
    Uniforme direto na UV cilíndrica do tronco (U=0.5 frente, U=0/1 costas,
    U=0.25 e 0.75 laterais): fundo transparente -> preto no material base +
    listras laterais laranja vibrantes + número '9' branco na frente e costas.
    """
    buf = [0.0] * (size * size * 4)
    s = float(size)
    orange = (0.93, 0.39, 0.08, 1.0)
    white = (0.96, 0.96, 0.97, 1.0)

    # Listras laterais laranja acompanhando a curva da silhueta A-line (número vai em Number_Front/Back)
    for u_side in (0.25, 0.75):
        _line(buf, size, size, u_side * s, 0.02 * s, u_side * s, 0.96 * s, 0.015 * s, orange, feather=0.8)

    # Pequeno detalhe laranja na frente/ombros (U=0.34 e 0.66 visível de frente!)
    for u_pip in (0.34, 0.66):
        _line(buf, size, size, u_pip * s, 0.02 * s, (u_pip + (0.04 if u_pip < 0.5 else -0.04)) * s, 0.95 * s, 0.010 * s, orange, feather=0.8)

    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


def create_shorts_texture(name="TEX_Shorts_Orange", size=256):
    """Listras laterais laranja direto na UV do calção (sem placas)."""
    buf = [0.0] * (size * size * 4)
    s = float(size)
    orange = (0.93, 0.39, 0.08, 1.0)
    for u_side in (0.25, 0.75):
        _line(buf, size, size, u_side * s, 0.0, u_side * s, s, 0.018 * s, orange, feather=0.8)
    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


# =============================================================================
# 4. MATERIAIS CEL-SHADED DUROS (2 TONS PUROS) + MAT_Outline (#0A0A0A)
# =============================================================================

def create_outline_material(name="MAT_Outline"):
    """Material preto puro unshaded com Backface Culling para Solidify inverted-hull."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = hex_rgba("#0A0A0A")
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    mat.diffuse_color = hex_rgba("#0A0A0A")
    if hasattr(mat, "use_backface_culling"):
        mat.use_backface_culling = True
    if hasattr(mat, "use_backface_culling_shadow"):
        mat.use_backface_culling_shadow = True
    return mat


def create_cel_material(name, base_rgba, shadow_rgba, tex_image=None, threshold=0.38, clip_uv=True, hair_gradient_tip=None):
    """
    Cel-shading DURO de 2 tons puros (ZERO brilho plástico, ZERO specular,
    ZERO degradê suave):
      Diffuse BSDF (branco) -> ShaderToRGB -> RGBToBW -> ColorRamp (CONSTANT)
      -> Mix (shadow, lit) -> Emission -> Output.
    Se `tex_image` for fornecido (RGBA transparente), compõe o decal sobre as
    duas faixas (luz e sombra) sem nenhuma placa opaca cinza!
    """
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (760, 0)
    em = nt.nodes.new("ShaderNodeEmission"); em.location = (560, 0)
    em.inputs["Strength"].default_value = 1.0

    diff = nt.nodes.new("ShaderNodeBsdfDiffuse"); diff.location = (-520, -180)
    diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    diff.inputs["Roughness"].default_value = 1.0

    s2r = nt.nodes.new("ShaderNodeShaderToRGB"); s2r.location = (-320, -180)
    bw = nt.nodes.new("ShaderNodeRGBToBW"); bw.location = (-130, -180)
    ramp = nt.nodes.new("ShaderNodeValToRGB"); ramp.location = (40, -180)
    ramp.color_ramp.interpolation = 'CONSTANT'
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    ramp.color_ramp.elements[1].position = threshold
    ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)

    nt.links.new(diff.outputs["BSDF"], s2r.inputs["Shader"])
    nt.links.new(s2r.outputs["Color"], bw.inputs["Color"])
    nt.links.new(bw.outputs["Val"], ramp.inputs["Fac"])

    mix_cel = nt.nodes.new("ShaderNodeMix"); mix_cel.location = (330, 40)
    mix_cel.data_type = 'RGBA'
    mix_cel.inputs["A"].default_value = shadow_rgba
    mix_cel.inputs["B"].default_value = base_rgba
    nt.links.new(ramp.outputs["Color"], mix_cel.inputs["Factor"])

    if hair_gradient_tip is not None:
        tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-520, 180)
        sep = nt.nodes.new("ShaderNodeSeparateXYZ"); sep.location = (-320, 180)
        hramp = nt.nodes.new("ShaderNodeValToRGB"); hramp.location = (-120, 180)
        hramp.color_ramp.interpolation = 'CONSTANT'
        hramp.color_ramp.elements[0].position = 0.0
        hramp.color_ramp.elements[0].color = base_rgba
        hramp.color_ramp.elements[1].position = 0.55
        hramp.color_ramp.elements[1].color = hair_gradient_tip
        nt.links.new(tc.outputs["UV"], sep.inputs["Vector"])
        nt.links.new(sep.outputs["Y"], hramp.inputs["Fac"])
        nt.links.new(hramp.outputs["Color"], mix_cel.inputs["B"])

    if tex_image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage"); tex.location = (-260, 220)
        tex.image = tex_image
        tex.extension = 'CLIP' if clip_uv else 'REPEAT'
        # Mistura o decal RGBA sobre o resultado cel-shaded (fundo 100% transparente!)
        mix_dec = nt.nodes.new("ShaderNodeMix"); mix_dec.location = (450, 140)
        mix_dec.data_type = 'RGBA'
        # Escurece sutilmente o decal na sombra (preservando traço preto)
        mix_tex_sh = nt.nodes.new("ShaderNodeMix"); mix_tex_sh.location = (180, 220)
        mix_tex_sh.data_type = 'RGBA'
        mix_tex_sh.blend_type = 'MULTIPLY'
        mix_tex_sh.inputs["Factor"].default_value = 0.25
        mix_tex_sh.inputs["B"].default_value = (0.72, 0.72, 0.78, 1.0)
        nt.links.new(tex.outputs["Color"], mix_tex_sh.inputs["A"])

        mix_lit_sh_tex = nt.nodes.new("ShaderNodeMix"); mix_lit_sh_tex.location = (320, 220)
        mix_lit_sh_tex.data_type = 'RGBA'
        nt.links.new(ramp.outputs["Color"], mix_lit_sh_tex.inputs["Factor"])
        nt.links.new(mix_tex_sh.outputs["Result"], mix_lit_sh_tex.inputs["A"])
        nt.links.new(tex.outputs["Color"], mix_lit_sh_tex.inputs["B"])

        nt.links.new(tex.outputs["Alpha"], mix_dec.inputs["Factor"])
        nt.links.new(mix_cel.outputs["Result"], mix_dec.inputs["A"])
        nt.links.new(mix_lit_sh_tex.outputs["Result"], mix_dec.inputs["B"])
        nt.links.new(mix_dec.outputs["Result"], em.inputs["Color"])
    else:
        nt.links.new(mix_cel.outputs["Result"], em.inputs["Color"])

    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    mat.diffuse_color = base_rgba
    return mat


def create_materials():
    face_img = create_face_texture()
    uni_img = create_uniform_texture()
    shorts_img = create_shorts_texture()

    # Número simples "9" para preview no Blender em MAT_Number
    num_buf = [0.0] * (256 * 256 * 4)
    _draw_block_9(num_buf, 256, 256, 128.0, 128.0, 148.0, (0.97, 0.97, 0.98, 1.0))
    num_img = bpy.data.images.new("TEX_Number_9", width=256, height=256, alpha=True)
    num_img.pixels.foreach_set(num_buf)
    num_img.pack()

    # Cores convertidas de sRGB -> linear exato (para cores chapadas idênticas à referência!)
    mats = {
        "MAT_Outline":       create_outline_material("MAT_Outline"),
        "MAT_Head_Face":     create_cel_material("MAT_Head_Face", hex_rgba("#F2BA86"), hex_rgba("#C7915F"), tex_image=face_img, threshold=0.38, clip_uv=True),
        "MAT_Face":          create_cel_material("MAT_Face",      hex_rgba("#F2BA86"), hex_rgba("#C7915F"), tex_image=face_img, threshold=0.38, clip_uv=True),
        "MAT_Number":        create_cel_material("MAT_Number",    hex_rgba("#1A1B20"), hex_rgba("#0E0E12"), tex_image=num_img, threshold=0.38, clip_uv=True),
        "MAT_Skin":          create_cel_material("MAT_Skin",      hex_rgba("#F2BA86"), hex_rgba("#C7915F"), threshold=0.38),
        "MAT_Jersey":        create_cel_material("MAT_Jersey",    hex_rgba("#1A1B20"), hex_rgba("#0E0E12"), tex_image=uni_img, threshold=0.38, clip_uv=False),
        "MAT_Jersey_Plain":  create_cel_material("MAT_Jersey_Plain", hex_rgba("#1A1B20"), hex_rgba("#0E0E12"), threshold=0.38),
        "MAT_Collar":        create_cel_material("MAT_Collar",    hex_rgba("#EE681C"), hex_rgba("#BA4B0E"), threshold=0.38),
        "MAT_Shorts":        create_cel_material("MAT_Shorts",    hex_rgba("#1A1B20"), hex_rgba("#0E0E12"), tex_image=shorts_img, threshold=0.38, clip_uv=False),
        "MAT_Sock_L":        create_cel_material("MAT_Sock_L",    hex_rgba("#F2F2F4"), hex_rgba("#C6C9D2"), threshold=0.38),
        "MAT_Sock_R":        create_cel_material("MAT_Sock_R",    hex_rgba("#F2F2F4"), hex_rgba("#C6C9D2"), threshold=0.38),
        "MAT_KneePad":       create_cel_material("MAT_KneePad",   hex_rgba("#1C1D22"), hex_rgba("#0F1014"), threshold=0.38),
        "MAT_Cleat":         create_cel_material("MAT_Cleat",     hex_rgba("#1D1E23"), hex_rgba("#101115"), threshold=0.38),
        "MAT_Gear":          create_cel_material("MAT_Gear",      hex_rgba("#F4C41B"), hex_rgba("#C4960D"), threshold=0.38),
        "MAT_Hair":          create_cel_material("MAT_Hair",      hex_rgba("#09090C"), hex_rgba("#040406"), threshold=0.38, hair_gradient_tip=hex_rgba("#121218")),
        "MAT_Acc_Primary":   create_cel_material("MAT_Acc_Primary",   hex_rgba("#EE681C"), hex_rgba("#BA4B0E"), threshold=0.38),
        "MAT_Acc_Secondary": create_cel_material("MAT_Acc_Secondary", hex_rgba("#F4C41B"), hex_rgba("#C4960D"), threshold=0.38),
    }
    return mats


# =============================================================================
# 5. ARMATURE COM BRAÇOS CONECTADOS (UpperArm -> Forearm -> Hand) + 8 SOCKETS
# =============================================================================

def _make_bone(eb, name, head, tail, parent=None, use_connect=False, roll_axis=Vector((0.0, -1.0, 0.0))):
    b = eb.new(name)
    b.head = Vector(head)
    b.tail = Vector(tail)
    if parent is not None:
        b.parent = parent
        b.use_connect = use_connect
    b.align_roll(roll_axis)
    return b


def build_armature(col):
    arm_data = bpy.data.armatures.new("Rig_Atleta_Data")
    arm_obj = bpy.data.objects.new("Rig_Atleta", arm_data)
    col.objects.link(arm_obj)
    arm_obj.show_in_front = True

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_data.edit_bones

    b_root = _make_bone(eb, "Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.12))
    b_pelvis = _make_bone(eb, "Pelvis", (0.0, 0.0, HIP_Z), (0.0, 0.0, 0.318), parent=b_root)
    b_torso = _make_bone(eb, "Torso", (0.0, 0.0, 0.318), (0.0, 0.0, 0.530), parent=b_pelvis, use_connect=True)
    b_head = _make_bone(eb, "Head", (0.0, 0.0, 0.530), (0.0, 0.0, 0.898), parent=b_torso, use_connect=True)

    hand_bones = {}
    for tag, side in (("L", -1.0), ("R", 1.0)):
        sh = Vector((side * SHOULDER_POS_R.x, SHOULDER_POS_R.y, SHOULDER_POS_R.z))
        el = Vector((side * ELBOW_POS_R.x, ELBOW_POS_R.y, ELBOW_POS_R.z))
        wr = Vector((side * WRIST_POS_R.x, WRIST_POS_R.y, WRIST_POS_R.z))
        hd = Vector((side * HAND_POS_R.x, HAND_POS_R.y, HAND_POS_R.z))
        b_ua = _make_bone(eb, f"UpperArm_{tag}", sh, el, parent=b_torso, use_connect=False)
        b_fa = _make_bone(eb, f"Forearm_{tag}", el, wr, parent=b_ua, use_connect=True)
        b_hn = _make_bone(eb, f"Hand_{tag}", wr, hd + Vector((0, 0, -0.025)), parent=b_fa, use_connect=True)
        hand_bones[tag] = b_hn

    shin_bones, foot_bones = {}, {}
    for tag, side in (("L", -1.0), ("R", 1.0)):
        cx = side * LEG_X
        b_th = _make_bone(eb, f"Thigh_{tag}", (cx, HIP_Y, HIP_Z), (cx, KNEE_Y, KNEE_Z), parent=b_pelvis)
        b_sh = _make_bone(eb, f"Shin_{tag}", (cx, KNEE_Y, KNEE_Z), (cx, ANKLE_Y, ANKLE_Z), parent=b_th, use_connect=True)
        b_ft = _make_bone(eb, f"Foot_{tag}", (cx, ANKLE_Y, ANKLE_Z), (cx, 0.088, 0.022), parent=b_sh, use_connect=True, roll_axis=Vector((0.0, 0.0, 1.0)))
        shin_bones[tag] = b_sh
        foot_bones[tag] = b_ft

    socket_parents = {
        "Socket_Head":   b_head,
        "Socket_Torso":  b_torso,
        "Socket_Hand_L": hand_bones["L"],
        "Socket_Hand_R": hand_bones["R"],
        "Socket_Knee_L": shin_bones["L"],
        "Socket_Knee_R": shin_bones["R"],
        "Socket_Foot_L": foot_bones["L"],
        "Socket_Foot_R": foot_bones["R"],
    }
    for sn, par in socket_parents.items():
        p = SOCKETS[sn]
        _make_bone(eb, sn, p, p + Vector((0.0, 0.0, 0.075)), parent=par, use_connect=False, roll_axis=Vector((0.0, -1.0, 0.0)))

    bpy.ops.object.mode_set(mode='OBJECT')
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = 'XYZ'
    return arm_obj


def bind_rigid(obj, arm_obj, bone_name):
    obj.parent = arm_obj
    vg = obj.vertex_groups.get(bone_name) or obj.vertex_groups.new(name=bone_name)
    idx = [v.index for v in obj.data.vertices]
    if idx:
        vg.add(idx, 1.0, 'REPLACE')
    mod = obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj


def bind_arm_tube(obj, arm_obj, tag, side):
    """Pesos suaves entre UpperArm e Forearm para dobra natural do cotovelo."""
    obj.parent = arm_obj
    vg_u = obj.vertex_groups.new(name=f"UpperArm_{tag}")
    vg_f = obj.vertex_groups.new(name=f"Forearm_{tag}")
    el_z = ELBOW_POS_R.z
    for v in obj.data.vertices:
        t = max(0.0, min(1.0, (el_z + 0.032 - v.co.z) / 0.064))
        vg_u.add([v.index], 1.0 - t, 'REPLACE')
        vg_f.add([v.index], t, 'REPLACE')
    mod = obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj


def bind_shorts_weighted(obj, arm_obj):
    obj.parent = arm_obj
    vg_p = obj.vertex_groups.new(name="Pelvis")
    vg_l = obj.vertex_groups.new(name="Thigh_L")
    vg_r = obj.vertex_groups.new(name="Thigh_R")
    for v in obj.data.vertices:
        if v.co.z >= 0.280:
            vg_p.add([v.index], 1.0, 'REPLACE')
        else:
            t = max(0.0, min(1.0, (0.280 - v.co.z) / (0.280 - SHORTS_Z_LEG_BOTTOM)))
            w = 0.25 + 0.65 * t
            vg_p.add([v.index], 1.0 - w, 'REPLACE')
            (vg_l if v.co.x < 0 else vg_r).add([v.index], w, 'REPLACE')
    mod = obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj


# =============================================================================
# 6. CONSTRUTOR DA BASE LOW-POLY — 00_BaseRig
# =============================================================================

def _torso_aline_profile(t):
    """
    Silhueta orgânica em A-line (t=0 quadril -> t=1 ombro estreito)
    com curvas suaves na cintura e no topo dos ombros.
    """
    z = TORSO_Z_MIN + (TORSO_Z_MAX - TORSO_Z_MIN) * t
    waist_curve = math.sin(math.pi * max(0.0, min(1.0, t))) * 0.004
    if t < 0.28:
        u = _smoothstep(0.0, 0.28, t)
        rx = 0.112 - 0.024 * u
        ry = 0.082 - 0.017 * u
    elif t < 0.80:
        u = (t - 0.28) / 0.52
        rx = 0.088 - 0.014 * u + waist_curve
        ry = 0.065 - 0.011 * u + waist_curve * 0.7
    else:
        u = (t - 0.80) / 0.20
        dome = math.sqrt(max(0.0, 1.0 - (u ** 1.85) * 0.76))
        rx = 0.074 * dome
        ry = 0.054 * dome
    return rx, ry, z


def _assign_unified_hair_uv(bm, uv):
    """Atribui UV unificada em TODO o cabelo: V=0 na base (raiz) -> V=1 no topo (ponta)."""
    if len(bm.verts) == 0:
        return
    z_min = min(v.co.z for v in bm.verts)
    z_max = max(v.co.z for v in bm.verts)
    z_span = max(EPS, z_max - z_min)
    for f in bm.faces:
        for lp in f.loops:
            d = lp.vert.co - HEAD_CENTER
            u = (math.atan2(d.x, d.y) + math.pi) / (2.0 * math.pi)
            v = max(0.0, min(1.0, (lp.vert.co.z - z_min) / z_span))
            lp[uv].uv = (u, v)


def _add_rounded_box(bm, center, half_size, rot_euler=(0.0, 0.0, 0.0), bevel_offset=0.004, bevel_segs=1, uv_layer=None, v_val=0.5):
    temp = bmesh.new()
    bmesh.ops.create_cube(temp, size=2.0)
    bmesh.ops.scale(temp, vec=Vector(half_size), verts=temp.verts)
    if bevel_offset > 0.0:
        bmesh.ops.bevel(temp, geom=temp.edges[:], offset=bevel_offset, segments=bevel_segs, affect='EDGES', clamp_overlap=True)
    m = Matrix.Translation(Vector(center)) @ Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(temp, matrix=m, verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        nf = bm.faces.new([vmap[v.index] for v in f.verts])
        if uv_layer is not None:
            for lp in nf.loops:
                lp[uv_layer].uv = (0.5, v_val)
    temp.free()


def _build_head_lowpoly(col, mats, shape_id="head_oval", name="Head", pivot=None):
    """Cabeça suave 24 segs x 16 rings estanque moldada por head_surface_point_shaped (MAT_Skin)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=1.0)
    for v in bm.verts:
        horiz = math.hypot(v.co.x, v.co.y)
        az = math.atan2(v.co.x, v.co.y) if horiz > 1e-6 else 0.0
        el = math.atan2(v.co.z, horiz)
        v.co = _head_shape_raw_point(az, el, shape_id)
    for f in bm.faces:
        for lp in f.loops:
            d = lp.vert.co - HEAD_CENTER
            lp[uv].uv = ((math.atan2(d.x, d.y) + math.pi) / (2.0 * math.pi), (d.z / HEAD_RADII.z) * 0.5 + 0.5)
    if pivot is not None:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=EPS)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.translate(bm, vec=-pivot, verts=bm.verts)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        apply_shade_smooth(mesh)
        obj = bpy.data.objects.new(name, mesh)
        obj.location = pivot.copy()
        col.objects.link(obj)
        obj.data.materials.append(mats["MAT_Skin"])
        add_outline_modifier(obj, mats["MAT_Outline"], thickness=0.011)
        return obj
    return finalize_bmesh(bm, name, col, mats["MAT_Skin"], mat_outline=mats["MAT_Outline"], outline_thickness=0.011, weld_dist=EPS, smooth=True)


def _build_face_decal(col, mats, shape_id="head_oval", name="Face_Decal", pivot=None):
    """
    Patch frontal curvo expandido estilizado (az ±52°, el -46°..+22°) com offset 0.006m
    ajustado exatamente à superfície de cada formato de cabeça e normais +Y verificadas.
    """
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    nu, nv = 18, 14
    az_max = math.radians(52.0)
    el_min, el_max = math.radians(-46.0), math.radians(22.0)
    grid = []
    for j in range(nv + 1):
        vf = j / nv
        el = el_min + (el_max - el_min) * vf
        row = []
        for i in range(nu + 1):
            uf = i / nu
            az = az_max - 2.0 * az_max * uf  # Olhando de +Y: u=0 em +X, u=1 em -X
            pt, n = head_surface_point_shaped(az, el, 0.006, shape_id)
            row.append((bm.verts.new(pt), uf, vf, n))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            v00, u00, w00, n00 = grid[j][i]
            v10, u10, w10, _ = grid[j][i + 1]
            v11, u11, w11, _ = grid[j + 1][i + 1]
            v01, u01, w01, _ = grid[j + 1][i]
            f = bm.faces.new((v00, v10, v11, v01))
            f.normal_update()
            if f.normal.dot(n00) < 0.0:
                f.normal_flip()
            uv_map = {v00: (u00, w00), v10: (u10, w10), v11: (u11, w11), v01: (u01, w01)}
            for lp in f.loops:
                lp[uv].uv = uv_map[lp.vert]
    if pivot is not None:
        bmesh.ops.translate(bm, vec=-pivot, verts=bm.verts)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        apply_shade_smooth(mesh)
        obj = bpy.data.objects.new(name, mesh)
        obj.location = pivot.copy()
        col.objects.link(obj)
        obj.data.materials.append(mats["MAT_Face"])
        return obj
    return finalize_bmesh(bm, name, col, mats["MAT_Face"], mat_outline=None, outline_thickness=0.0, weld_dist=0.0, recalc_normals=False, smooth=True)


def _add_continuous_tube(bm, stations, segs=8, cap_start=True, cap_end=True, uv_layer=None, v0=0.0, v1=1.0):
    """Constrói UM único tubo contínuo passando por [(pos, radius), ...] SEM tampas internas."""
    pts = [Vector(p) for p, _ in stations]
    rads = [float(r) for _, r in stations]
    n_st = len(pts)
    if n_st < 2:
        return
    all_rings = []
    prev_x = None
    for idx in range(n_st):
        if idx == 0:
            tangent = (pts[1] - pts[0]).normalized()
        elif idx == n_st - 1:
            tangent = (pts[-1] - pts[-2]).normalized()
        else:
            t_in = (pts[idx] - pts[idx - 1]).normalized()
            t_out = (pts[idx + 1] - pts[idx]).normalized()
            tangent = (t_in + t_out)
            tangent = t_out if tangent.length < EPS else tangent.normalized()
        if prev_x is None:
            ref = Vector((0.0, 1.0, 0.0)) if abs(tangent.y) < 0.9 else Vector((1.0, 0.0, 0.0))
            x_dir = ref.cross(tangent).normalized()
        else:
            proj = prev_x - tangent * prev_x.dot(tangent)
            if proj.length < EPS:
                ref = Vector((0.0, 1.0, 0.0)) if abs(tangent.y) < 0.9 else Vector((1.0, 0.0, 0.0))
                x_dir = ref.cross(tangent).normalized()
            else:
                x_dir = proj.normalized()
        y_dir = tangent.cross(x_dir).normalized()
        prev_x = x_dir
        c = pts[idx]
        r = rads[idx]
        all_rings.append([
            bm.verts.new(c + (x_dir * math.cos(2 * math.pi * s / segs) + y_dir * math.sin(2 * math.pi * s / segs)) * r)
            for s in range(segs)
        ])
    for j in range(n_st - 1):
        va = v0 + (v1 - v0) * (j / (n_st - 1))
        vb = v0 + (v1 - v0) * ((j + 1) / (n_st - 1))
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((all_rings[j][s], all_rings[j][sn], all_rings[j + 1][sn], all_rings[j + 1][s]))
            if uv_layer is not None:
                ua, ub = s / segs, (1.0 if sn == 0 else sn / segs)
                for lp, uv in zip(f.loops, ((ua, va), (ub, va), (ub, vb), (ua, vb))):
                    lp[uv_layer].uv = uv
    if cap_start:
        f0 = bm.faces.new(list(reversed(all_rings[0])))
        if uv_layer is not None:
            for lp in f0.loops:
                lp[uv_layer].uv = (0.5, v0)
    if cap_end:
        f1 = bm.faces.new(all_rings[-1])
        if uv_layer is not None:
            for lp in f1.loops:
                lp[uv_layer].uv = (0.5, v1)


def _build_number_patch(name, is_front, col, mats):
    """Patch curvo de número posicionado com respiro limpo abaixo da gola (frente +Y / costas -Y)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    nu, nv = 12, 10
    t_min, t_max = 0.15, 0.72
    ang_half = math.radians(36.0)
    offset = 0.006
    grid = []
    for j in range(nv + 1):
        vf = j / nv
        rx, ry, z = _torso_aline_profile(t_min + (t_max - t_min) * vf)
        row = []
        for i in range(nu + 1):
            uf = i / nu
            az = (ang_half - 2.0 * ang_half * uf) if is_front else (-ang_half + 2.0 * ang_half * uf)
            cx = math.sin(az)
            cy = math.cos(az) if is_front else -math.cos(az)
            n = Vector((cx / rx, cy / ry, 0.0)).normalized()
            row.append((bm.verts.new(Vector((rx * cx, ry * cy, z)) + n * offset), uf, vf, n))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            v00, u00, w00, n00 = grid[j][i]
            v10, u10, w10, _ = grid[j][i + 1]
            v11, u11, w11, _ = grid[j + 1][i + 1]
            v01, u01, w01, _ = grid[j + 1][i]
            f = bm.faces.new((v00, v10, v11, v01))
            f.normal_update()
            if f.normal.dot(n00) < 0.0:
                f.normal_flip()
            uv_map = {v00: (u00, w00), v10: (u10, w10), v11: (u11, w11), v01: (u01, w01)}
            for lp in f.loops:
                lp[uv].uv = uv_map[lp.vert]
    return finalize_bmesh(bm, name, col, mats["MAT_Number"], mat_outline=None, outline_thickness=0.0, weld_dist=0.0, recalc_normals=False, smooth=True)


def _build_ears_lowpoly(col, mats, shape_id="head_oval", suffix="", pivot=None):
    ears = []
    for tag, side in (("L", -1.0), ("R", 1.0)):
        bm = bmesh.new()
        pt, _ = head_surface_point_shaped(math.radians(92.0 * side), math.radians(-10.0), 0.002, shape_id)
        _add_ellipsoid(bm, pt, (0.041, 0.022, 0.045),
                       rot_euler=(0.0, 0.0, math.radians(-10.0 * side)), u_segs=16, v_segs=12)
        obj_name = f"Ear_{tag}{suffix}"
        if pivot is not None:
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=EPS)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bmesh.ops.translate(bm, vec=-pivot, verts=bm.verts)
            mesh = bpy.data.meshes.new(obj_name)
            bm.to_mesh(mesh)
            bm.free()
            apply_shade_smooth(mesh)
            obj = bpy.data.objects.new(obj_name, mesh)
            obj.location = pivot.copy()
            col.objects.link(obj)
            obj.data.materials.append(mats["MAT_Skin"])
            add_outline_modifier(obj, mats["MAT_Outline"], thickness=0.011)
            ears.append(obj)
        else:
            ears.append(finalize_bmesh(bm, obj_name, col, mats["MAT_Skin"], mat_outline=mats["MAT_Outline"], outline_thickness=0.011))
    return ears


def _build_nose_3d(col, mats, shape_id="head_oval", name="Nose_3D", relative_to_socket=False):
    """
    Nariz 3D estilizado em MAT_Skin com perfil lateral pronunciado (+0.020m em +Y).
    Na coleção 06_HeadShapes, o pivô local fica exatamente na raiz do nariz para
    acompanhar em tempo real os sliders Nariz Tamanho e Nariz Altura Y no Godot.
    """
    anchor, _ = head_surface_point_shaped(0.0, math.radians(-17.0), 0.0, shape_id)
    bm = bmesh.new()
    # 4 estações verticais (ponte superior -> meio -> ponta -> base), 6 lados por anel
    ring_specs = [
        # (dy_back_to_front, dz, half_w, depth_y)
        (-0.006,  0.019, 0.0055, 0.008),
        ( 0.006,  0.005, 0.0085, 0.015),
        ( 0.012, -0.006, 0.0115, 0.019),
        (-0.005, -0.015, 0.0085, 0.008),
    ]
    segs = 14
    rings = []
    for cy_off, cz_off, hw, dy in ring_specs:
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * (s / segs)
            px = math.cos(ang) * hw
            # Mantém a parte traseira embutida dentro da cabeça (-0.008) e a frente saliente
            py = cy_off + (math.sin(ang) * dy * 0.55 if math.sin(ang) > 0.0 else -0.006)
            pz = cz_off + math.sin(ang) * 0.002
            ring.append(bm.verts.new(anchor + Vector((px, py, pz))))
        rings.append(ring)
    for k in range(len(rings) - 1):
        r0, r1 = rings[k], rings[k + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    # Tampa superior e tampa inferior para malha 100% manifold e estanque
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=EPS)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if relative_to_socket:
        bmesh.ops.translate(bm, vec=-anchor, verts=bm.verts)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        apply_shade_smooth(mesh)
        obj = bpy.data.objects.new(name, mesh)
        obj.location = anchor.copy()
        obj["relative_to_socket"] = True
        col.objects.link(obj)
        obj.data.materials.append(mats["MAT_Skin"])
        return obj
    return finalize_bmesh(bm, name, col, mats["MAT_Skin"], mat_outline=None, outline_thickness=0.0, weld_dist=EPS, smooth=True)


def _build_neck_lowpoly(col, mats):
    """Pescoço curto e suave em MAT_Skin conectando ombros ao queixo de todas as cabeças."""
    bm = bmesh.new()
    _add_continuous_tube(bm, [
        (Vector((0.0, 0.0, 0.496)), 0.044),
        (Vector((0.0, 0.0, 0.528)), 0.038),
        (Vector((0.0, 0.0, 0.562)), 0.036),
    ], segs=16, cap_start=True, cap_end=True)
    return finalize_bmesh(bm, "Neck", col, mats["MAT_Skin"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0065)


def _build_head_variant_objects(col, mats, shape_id):
    """Cria o conjunto modular (Head, Face_Decal, Ear_L, Ear_R, Nose_3D) com pivô em Socket_Head."""
    pivot = SOCKETS["Socket_Head"]
    sfx = f"_{shape_id}"
    objs = [
        _build_head_lowpoly(col, mats, shape_id=shape_id, name=f"Head{sfx}", pivot=pivot),
        _build_face_decal(col, mats, shape_id=shape_id, name=f"Face_Decal{sfx}", pivot=pivot),
        _build_nose_3d(col, mats, shape_id=shape_id, name=f"Nose_3D{sfx}", relative_to_socket=True),
    ]
    objs.extend(_build_ears_lowpoly(col, mats, shape_id=shape_id, suffix=sfx, pivot=pivot))
    for o in objs:
        o["head_shape_id"] = shape_id
        o["socket_name"] = "Socket_Head"
    return objs


def _build_shorts_lowpoly(col, mats):
    """
    Calção curto suave (20 vértices na cintura -> 10 por perna), 100% MANIFOLD
    e estanque com barras levemente arredondadas (ZERO cortes quadrados secos).
    """
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")

    def _waist_pts(rx, ry, z, dx=0.007):
        # 20 verts CCW vistos de cima:
        #   0: back-R, 1..8: right outer (back->front), 9: front-R,
        #   10: front-L, 11..18: left outer (front->back), 19: back-L
        pts = [(dx, -ry, z)]
        for k in range(1, 9):
            ang = math.radians(-80.0 + 160.0 * ((k - 1) / 7.0))
            pts.append((max(dx + 0.005, rx * math.cos(ang)), ry * math.sin(ang), z))
        pts.append((dx, ry, z))
        pts.append((-dx, ry, z))
        for k in range(1, 9):
            ang = math.radians(80.0 - 160.0 * ((k - 1) / 7.0))
            pts.append((-max(dx + 0.005, rx * math.cos(ang)), ry * math.sin(ang), z))
        pts.append((-dx, -ry, z))
        return pts

    waist_levels = [
        (0.104, 0.074, 0.318),
        (0.109, 0.080, 0.298),
        (0.110, 0.081, 0.278),
        (0.106, 0.078, 0.258),
    ]
    w_rings = []
    for rx, ry, z in waist_levels:
        t_v = (z - SHORTS_Z_LEG_BOTTOM) / (SHORTS_Z_TOP - SHORTS_Z_LEG_BOTTOM)
        row = []
        for idx, p in enumerate(_waist_pts(rx, ry, z)):
            u_ang = (math.atan2(p[0], -p[1]) + math.pi) / (2.0 * math.pi)
            row.append((bm.verts.new(Vector(p)), u_ang, t_v))
        w_rings.append(row)

    n_w = 20
    for k in range(len(w_rings) - 1):
        for i in range(n_w):
            inext = (i + 1) % n_w
            v00, u0, t0 = w_rings[k][i]
            v10, u1, _ = w_rings[k][inext]
            v11, _, t1 = w_rings[k + 1][inext]
            v01, _, _ = w_rings[k + 1][i]
            f = bm.faces.new((v00, v01, v11, v10))
            for lp, c_uv in zip(f.loops, ((u0, t0), (u0, t1), (u1, t1), (u1, t0))):
                lp[uv].uv = c_uv

    f_top = bm.faces.new([v for v, _, _ in w_rings[0]])
    for lp in f_top.loops:
        lp[uv].uv = (0.5, 1.0)

    bot_w = w_rings[-1]
    f_crotch = bm.faces.new((bot_w[9][0], bot_w[10][0], bot_w[19][0], bot_w[0][0]))
    for lp in f_crotch.loops:
        lp[uv].uv = (0.5, 0.35)

    def _leg_ring(side, z, rx, ry):
        cx = side * LEG_X
        if side > 0.0:
            angs = [math.radians(-115.0 + 230.0 * (i / 9.0)) for i in range(10)]
            return [bm.verts.new(Vector((cx + rx * math.cos(a), ry * math.sin(a), z))) for a in angs]
        else:
            angs = [math.radians(65.0 + 230.0 * (i / 9.0)) for i in range(10)]
            return [bm.verts.new(Vector((cx + rx * math.cos(a), ry * math.sin(a), z))) for a in angs]

    r_top = [bot_w[i][0] for i in range(0, 10)]
    l_top = [bot_w[i][0] for i in range(10, 20)]

    for side, top_cycle in ((1.0, r_top), (-1.0, l_top)):
        mid_cycle = _leg_ring(side, 0.240, 0.052, 0.056)
        cuff_cycle = _leg_ring(side, 0.223, 0.050, 0.054)
        bot_cycle = _leg_ring(side, SHORTS_Z_LEG_BOTTOM, 0.044, 0.048)
        chain = [(top_cycle, 0.42), (mid_cycle, 0.24), (cuff_cycle, 0.08), (bot_cycle, 0.0)]
        for k in range(len(chain) - 1):
            c0, t0 = chain[k]
            c1, t1 = chain[k + 1]
            for i in range(10):
                inext = (i + 1) % 10
                f = bm.faces.new((c0[i], c1[i], c1[inext], c0[inext]))
                for lp in f.loops:
                    co = lp.vert.co
                    lp[uv].uv = ((math.atan2(co.x - side * LEG_X, -co.y) + math.pi) / (2.0 * math.pi), t0 if lp.vert in c0 else t1)
        f_hem = bm.faces.new(list(reversed(bot_cycle)))
        for lp in f_hem.loops:
            lp[uv].uv = (0.5, 0.0)

    return finalize_bmesh(bm, "Shorts", col, mats["MAT_Shorts"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


def _build_arms_connected(col, mats):
    """Braços orgânicos afilados (14 lados) com levíssima flexão natural no cotovelo + mangas."""
    objs = []
    for tag, side in (("L", -1.0), ("R", 1.0)):
        sh = Vector((side * SHOULDER_POS_R.x, SHOULDER_POS_R.y, SHOULDER_POS_R.z))
        el = Vector((side * ELBOW_POS_R.x, ELBOW_POS_R.y, ELBOW_POS_R.z))
        wr = Vector((side * WRIST_POS_R.x, WRIST_POS_R.y, WRIST_POS_R.z))
        sl_end = sh.lerp(el, 0.56)

        # Manga curta suave (14 lados, barra arredondada)
        bm_ss = bmesh.new()
        _add_continuous_tube(bm_ss, [
            (sh + Vector((-side * 0.010, 0, 0.008)), 0.031),
            (sh.lerp(sl_end, 0.45), 0.0295),
            (sh.lerp(sl_end, 0.85), 0.0278),
            (sl_end, 0.0258),
        ], segs=14, cap_start=True, cap_end=True)
        ss_obj = finalize_bmesh(bm_ss, f"SleeveShort_{tag}", col, mats["MAT_Jersey_Plain"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0070)
        objs.append((ss_obj, f"UpperArm_{tag}", "rigid"))

        # Manga longa afilada contínua (14 lados, ZERO tampas internas no cotovelo!)
        bm_sl = bmesh.new()
        _add_continuous_tube(bm_sl, [
            (sh.lerp(el, 0.42), 0.0275),
            (sh.lerp(el, 0.78), 0.0252),
            (el, 0.0235),
            (el.lerp(wr, 0.5), 0.0210),
            (wr, 0.0178),
        ], segs=14, cap_start=True, cap_end=True)
        sl_obj = finalize_bmesh(bm_sl, f"SleeveLong_{tag}", col, mats["MAT_Collar"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0070)
        objs.append((sl_obj, tag, "arm"))

        # Braço orgânico afilado do ombro até o punho (14 lados, ZERO tampas internas!)
        bm_ar = bmesh.new()
        _add_continuous_tube(bm_ar, [
            (sh.lerp(el, 0.16), 0.0245),
            (sh.lerp(el, 0.55), 0.0225),
            (el, 0.0195),
            (el.lerp(wr, 0.52), 0.0172),
            (wr, 0.0142),
        ], segs=14, cap_start=True, cap_end=True)
        ar_obj = finalize_bmesh(bm_ar, f"Arm_{tag}", col, mats["MAT_Skin"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0070)
        objs.append((ar_obj, tag, "arm"))
    return objs


def bind_leg_weighted(obj, arm_obj, tag):
    """Pesos suaves entre Thigh e Shin para evitar rasgo/penetração no calção."""
    obj.parent = arm_obj
    vg_t = obj.vertex_groups.new(name=f"Thigh_{tag}")
    vg_s = obj.vertex_groups.new(name=f"Shin_{tag}")
    for v in obj.data.vertices:
        t = max(0.0, min(1.0, (KNEE_Z + 0.025 - v.co.z) / 0.050))
        vg_t.add([v.index], 1.0 - t, 'REPLACE')
        vg_s.add([v.index], t, 'REPLACE')
    mod = obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj


def _build_legs_and_socks(col, mats):
    objs = []
    for tag, side in (("L", -1.0), ("R", 1.0)):
        cx = side * LEG_X
        # Perna orgânica (14 lados) com leve curva anatômica e afilamento até o tornozelo
        bm_l = bmesh.new()
        _add_continuous_tube(bm_l, [
            (Vector((cx, 0.000, 0.098)), 0.0195),
            (Vector((cx, -0.002, 0.134)), 0.0260),
            (Vector((cx, 0.005, 0.166)), 0.0245),
            (Vector((cx, 0.002, 0.194)), 0.0285),
            (Vector((cx, 0.000, 0.224)), 0.0315),
        ], segs=14, cap_start=True, cap_end=True)
        l_obj = finalize_bmesh(bm_l, f"Leg_{tag}", col, mats["MAT_Skin"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0070)
        objs.append((l_obj, tag, "leg"))

        # Meia curta orgânica afilada (14 lados)
        bm_sk = bmesh.new()
        _add_continuous_tube(bm_sk, [
            (Vector((cx, ANKLE_Y, 0.050)), 0.0225),
            (Vector((cx, ANKLE_Y, 0.080)), 0.0260),
            (Vector((cx, ANKLE_Y, 0.106)), 0.0285),
        ], segs=14, cap_start=True, cap_end=True)
        sk_obj = finalize_bmesh(bm_sk, f"Sock_{tag}", col, mats[f"MAT_Sock_{tag}"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0070)
        objs.append((sk_obj, f"Shin_{tag}", "rigid"))
    return objs


def build_base_rig(mats=None):
    if mats is None:
        clear_scene()
        mats = create_materials()

    col = ensure_collection("00_BaseRig")
    arm_obj = build_armature(col)

    head = _build_head_lowpoly(col, mats)
    face_decal = _build_face_decal(col, mats)
    nose_3d = _build_nose_3d(col, mats, shape_id="head_oval", name="Nose_3D", relative_to_socket=False)
    ear_l, ear_r = _build_ears_lowpoly(col, mats)
    neck = _build_neck_lowpoly(col, mats)
    num_front = _build_number_patch("Number_Front", True, col, mats)
    num_back = _build_number_patch("Number_Back", False, col, mats)
    shorts = _build_shorts_lowpoly(col, mats)

    for o in (head, face_decal, nose_3d, ear_l, ear_r):
        bind_rigid(o, arm_obj, "Head")
    for o in (neck, num_front, num_back):
        bind_rigid(o, arm_obj, "Torso")
    bind_shorts_weighted(shorts, arm_obj)

    for o, target, mode in _build_arms_connected(col, mats):
        if mode == "arm":
            bind_arm_tube(o, arm_obj, target, -1.0 if target == "L" else 1.0)
        else:
            bind_rigid(o, arm_obj, target)

    for o, target, mode in _build_legs_and_socks(col, mats):
        if mode == "leg":
            bind_leg_weighted(o, arm_obj, target)
        else:
            bind_rigid(o, arm_obj, target)

    build_all_animations(arm_obj)
    return arm_obj, mats


# =============================================================================
# 7. CATÁLOGO MODULAR LOW-POLY (8–14 lados, pivô zerado no socket)
# =============================================================================

def _build_torso_mesh(bm, uv, segs=20, ts=(0.0, 0.10, 0.22, 0.36, 0.50, 0.64, 0.78, 0.88, 0.95, 1.0)):
    rings = []
    for t in ts:
        rx, ry, z = _torso_aline_profile(t)
        rings.append([(bm.verts.new(Vector((rx * math.sin(2 * math.pi * s / segs), -ry * math.cos(2 * math.pi * s / segs), z))), s / segs, t) for s in range(segs)])
    for k in range(len(rings) - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            v00, u0, t0 = rings[k][s]
            v10, u1, _ = rings[k][sn]
            v11, _, t1 = rings[k + 1][sn]
            v01, _, _ = rings[k + 1][s]
            uf1 = 1.0 if sn == 0 else u1
            f = bm.faces.new((v00, v10, v11, v01))
            for lp, c_uv in zip(f.loops, ((u0, t0), (uf1, t0), (uf1, t1), (u0, t1))):
                lp[uv].uv = c_uv
    fb = bm.faces.new([v for v, _, _ in reversed(rings[0])])
    ft = bm.faces.new([v for v, _, _ in rings[-1]])
    for lp in fb.loops:
        lp[uv].uv = (0.5, 0.0)
    for lp in ft.loops:
        lp[uv].uv = (0.5, 1.0)


def _add_collar_rim(bm, uv, r_x=0.052, r_y=0.043, z_base=0.524, thick=0.0042, segs=20):
    c_rings = []
    for rad_s, dz in ((0.96, -0.001), (1.04, thick), (0.96, thick * 1.8), (0.88, thick)):
        c_rings.append([
            bm.verts.new(Vector((r_x * rad_s * math.sin(2 * math.pi * s / segs), -r_y * rad_s * math.cos(2 * math.pi * s / segs), z_base + dz)))
            for s in range(segs)
        ])
    for k in range(4):
        r0, r1 = c_rings[k], c_rings[(k + 1) % 4]
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            for lp in f.loops:
                lp[uv].uv = (s / segs, 1.0)


def build_torso_short_sleeve(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_mesh(bm, uv, segs=20)
    before = set(bm.faces)
    _add_collar_rim(bm, uv, r_x=0.052, r_y=0.043, z_base=0.524, thick=0.0042, segs=20)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_short_sleeve", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


def build_torso_long_sleeve(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_mesh(bm, uv, segs=20)
    before = set(bm.faces)
    _add_collar_rim(bm, uv, r_x=0.053, r_y=0.044, z_base=0.524, thick=0.0048, segs=20)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_long_sleeve", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


def build_torso_collar_polo(col, mats):
    """
    Gola polo fina, lisa e justa em malha única estanque (24 segs):
    abraça o decote em Z=[0.518..0.534] com lapelas suaves que param em Z>=0.504,
    deixando amplo respiro acima do número no peito.
    """
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_mesh(bm, uv, segs=20)
    before = set(bm.faces)

    segs = 24
    rings = []
    for s in range(segs):
        az = 2.0 * math.pi * (s / segs)
        a_deg = abs(math.degrees(az if az <= math.pi else az - 2.0 * math.pi))
        lapel = _smoothstep(16.0, 42.0, a_deg) * (1.0 - _smoothstep(54.0, 78.0, a_deg))
        v_dip = 0.007 * (1.0 - _smoothstep(0.0, 26.0, a_deg))

        sa, ca = math.sin(az), math.cos(az)
        in_rx, in_ry = 0.045, 0.040
        out_rx, out_ry = 0.056 + 0.007 * lapel, 0.049 + 0.008 * lapel
        z_in_b = 0.518 - v_dip * 0.6
        z_in_t = 0.534 - v_dip * 0.5
        z_out_t = 0.532 - v_dip * 0.5
        z_out_b = 0.512 - 0.008 * lapel - v_dip * 0.3

        rings.append([
            bm.verts.new(Vector((in_rx * sa, in_ry * ca, z_in_b))),
            bm.verts.new(Vector((in_rx * 1.03 * sa, in_ry * 1.03 * ca, z_in_t))),
            bm.verts.new(Vector((out_rx * sa, out_ry * ca, z_out_t))),
            bm.verts.new(Vector((out_rx * 1.04 * sa, out_ry * 1.04 * ca, z_out_b))),
        ])
    for s in range(segs):
        sn = (s + 1) % segs
        r0, r1 = rings[s], rings[sn]
        for k in range(4):
            kn = (k + 1) % 4
            f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
            for lp in f.loops:
                lp[uv].uv = (s / segs, 1.0)

    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_collar_polo", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


def build_torso_sleeveless(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_mesh(bm, uv, segs=20)
    before = set(bm.faces)
    _add_collar_rim(bm, uv, r_x=0.053, r_y=0.044, z_base=0.524, thick=0.0044, segs=20)
    for side in (-1.0, 1.0):
        _add_ellipsoid(bm, (side * 0.076, 0.0, 0.486), (0.007, 0.034, 0.032), u_segs=14, v_segs=10, uv_layer=uv, uv_v=0.9)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_sleeveless", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


# --- Cabelos low-poly (12 estilos MONOLÍTICOS: 1 única malha contínua sem linhas internas!) ---

def _hair_lim_full_skull(az):
    """Linha de corte cobrindo TODA a cabeça (testa, têmporas, laterais atrás da orelha e nuca)."""
    a = abs(az)
    if a < math.radians(52.0):
        return math.radians(20.0)
    if a < math.radians(98.0):
        t = (a - math.radians(52.0)) / math.radians(46.0)
        return math.radians(20.0) * (1.0 - t) + math.radians(-22.0) * t
    return math.radians(-42.0)


def _add_sculpted_single_hair_shell(
    bm, uv, az_steps=36, el_steps=6, thick=0.022, base_offset=0.004,
    el_limit_fn=None, thick_fn=None, top_cap_offset=None, inner_offset=-0.006,
):
    """
    Gera UMA ÚNICA casca sólida contínua e estanque com parede interna recolhida
    dentro da cabeça (inner_offset < 0) e borda inferior arredondada (rim bevel)
    para que o outline inverted-hull abrace a silhueta da franja sem deslocar.
    """
    lim = el_limit_fn or _hair_lim_full_skull
    in_g, out_g = [], []
    rim_ring = []
    el_top = math.radians(86.0)
    for j in range(el_steps + 1):
        vf = j / el_steps
        ri, ro = [], []
        for i in range(az_steps):
            az = -math.pi + 2.0 * math.pi * (i / az_steps)
            el0 = lim(az)
            el = el0 + (el_top - el0) * vf
            pi, _ = head_surface_point(az, el, inner_offset)
            pb, n = head_surface_point(az, el, base_offset)
            loc_t = thick_fn(az, vf) if thick_fn is not None else (thick * (0.52 + 0.52 * math.sin(math.pi * max(0.05, vf))))
            if vf < 0.01:
                loc_t *= 0.62
            po = pb + n * max(0.008, loc_t)
            ri.append((bm.verts.new(pi), i / az_steps, vf))
            ro.append((bm.verts.new(po), i / az_steps, vf))
            if j == 0:
                pr, _ = head_surface_point(az, el0 - 0.004, base_offset + 0.004)
                rim_ring.append(bm.verts.new(pr))
        in_g.append(ri); out_g.append(ro)
    for j in range(el_steps):
        for i in range(az_steps):
            inext = (i + 1) % az_steps
            v00, u0, v0 = out_g[j][i]
            v10, u1, _ = out_g[j][inext]
            v11, _, v1 = out_g[j + 1][inext]
            v01, _, _ = out_g[j + 1][i]
            uf1 = 1.0 if inext == 0 else u1
            fo = bm.faces.new((v00, v10, v11, v01))
            for lp, c_uv in zip(fo.loops, ((u0, v0), (uf1, v0), (uf1, v1), (u0, v1))):
                lp[uv].uv = c_uv
            fi = bm.faces.new((in_g[j][i][0], in_g[j + 1][i][0], in_g[j + 1][inext][0], in_g[j][inext][0]))
            for lp in fi.loops:
                lp[uv].uv = (0.5, v0)
    # Borda inferior arredondada em dois anéis (out -> rim -> in) para normais suaves no outline
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        f1 = bm.faces.new((out_g[0][i][0], rim_ring[i], rim_ring[inext], out_g[0][inext][0]))
        f2 = bm.faces.new((rim_ring[i], in_g[0][i][0], in_g[0][inext][0], rim_ring[inext]))
        for f in (f1, f2):
            for lp in f.loops:
                lp[uv].uv = (0.5, 0.0)
    tc = top_cap_offset if top_cap_offset is not None else (base_offset + thick * 0.60)
    vto = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, tc)[0])
    vti = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, inner_offset)[0])
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        fo = bm.faces.new((out_g[-1][i][0], out_g[-1][inext][0], vto))
        for lp in fo.loops:
            lp[uv].uv = (0.5, 1.0)
        fi = bm.faces.new((in_g[-1][inext][0], in_g[-1][i][0], vti))
        for lp in fi.loops:
            lp[uv].uv = (0.5, 1.0)


def _add_lowpoly_hair_cap(bm, uv, az_steps=14, el_steps=5, thick=0.026, base_offset=0.006, el_limit_fn=None):
    """Compatibilidade para bonés/toucas/bandanas (casca única limpa)."""
    _add_sculpted_single_hair_shell(
        bm, uv, az_steps=az_steps, el_steps=el_steps,
        thick=thick, base_offset=base_offset, el_limit_fn=el_limit_fn,
    )


def _add_solid_hair_cap(bm, uv, az_steps=28, el_steps=8, thick=0.032, inner_offset=-0.010, outer_offset=0.024, el_limit_fn=None):
    """Casca de cabelo espessa e fechada (inner dentro da cabeça) pronta para Voxel Remesh."""
    lim = el_limit_fn or _hair_lim_full_skull
    in_g, out_g = [], []
    el_top = math.radians(86.0)
    for j in range(el_steps + 1):
        vf = j / el_steps
        ri, ro = [], []
        for i in range(az_steps):
            az = -math.pi + 2.0 * math.pi * (i / az_steps)
            el0 = lim(az)
            el = el0 + (el_top - el0) * vf
            pi, _ = head_surface_point(az, el, inner_offset)
            po, _ = head_surface_point(az, el, outer_offset + (thick - outer_offset) * 0.25 * math.sin(math.pi * vf))
            ri.append(bm.verts.new(pi))
            ro.append(bm.verts.new(po))
        in_g.append(ri); out_g.append(ro)
    for j in range(el_steps):
        for i in range(az_steps):
            inext = (i + 1) % az_steps
            bm.faces.new((out_g[j][i], out_g[j][inext], out_g[j + 1][inext], out_g[j + 1][i]))
            bm.faces.new((in_g[j][i], in_g[j + 1][i], in_g[j + 1][inext], in_g[j][inext]))
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        bm.faces.new((out_g[0][i], in_g[0][i], in_g[0][inext], out_g[0][inext]))
    vto = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, outer_offset)[0])
    vti = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, inner_offset)[0])
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        bm.faces.new((out_g[-1][i], out_g[-1][inext], vto))
        bm.faces.new((in_g[-1][inext], in_g[-1][i], vti))


def _fuse_hair_volumes_to_single_block(
    bm, name, col, mats, voxel_size=0.0055, target_faces=860,
    smooth_factor=0.38, smooth_iters=2, outline_thickness=0.011,
):
    """
    Funde TODAS as sub-formas de cabelo em 1 ÚNICO bloco sólido estanque via
    Voxel Remesh + Smooth (elimina quinas côncavas que criavam linhas pretas
    internas) + Decimate (mantém orçamento low-poly leve para WebGL).
    """
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    tmp_mesh = bpy.data.meshes.new(f"__tmp_{name}")
    bm.to_mesh(tmp_mesh)
    bm.free()
    tmp_obj = bpy.data.objects.new(f"__tmp_{name}", tmp_mesh)
    col.objects.link(tmp_obj)

    bpy.ops.object.select_all(action='DESELECT')
    tmp_obj.select_set(True)
    bpy.context.view_layer.objects.active = tmp_obj

    rem = tmp_obj.modifiers.new("Fuse_Voxel", type='REMESH')
    rem.mode = 'VOXEL'
    rem.voxel_size = voxel_size
    rem.adaptivity = 0.003
    rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rem.name)

    if smooth_iters > 0:
        sm = tmp_obj.modifiers.new("Fuse_Smooth", type='SMOOTH')
        sm.factor = smooth_factor
        sm.iterations = smooth_iters
        bpy.ops.object.modifier_apply(modifier=sm.name)

    cur_faces = max(1, len(tmp_obj.data.polygons))
    if cur_faces > target_faces:
        dec = tmp_obj.modifiers.new("Fuse_Decimate", type='DECIMATE')
        dec.decimate_type = 'COLLAPSE'
        dec.ratio = max(0.04, min(0.95, float(target_faces) / float(cur_faces)))
        bpy.ops.object.modifier_apply(modifier=dec.name)

    out_bm = bmesh.new()
    out_bm.from_mesh(tmp_obj.data)
    # Remove any old UV layers and assign unified root->tip UV
    while len(out_bm.loops.layers.uv) > 0:
        out_bm.loops.layers.uv.remove(out_bm.loops.layers.uv[0])
    uv = out_bm.loops.layers.uv.new("UVMap")
    _assign_unified_hair_uv(out_bm, uv)

    bpy.data.objects.remove(tmp_obj, do_unlink=True)
    bpy.data.meshes.remove(tmp_mesh, do_unlink=True)

    return finalize_modular_bmesh(
        out_bm, name, col, "Socket_Head", mats["MAT_Hair"],
        mat_outline=mats["MAT_Outline"], outline_thickness=outline_thickness,
    )


def _add_lofted_wave(bm, uv, slices, close_ends=True):
    """Lofta uma sequência de seções transversais fechadas (mesmo nº de vértices) em uma única casca contínua."""
    rings = []
    for pts in slices:
        rings.append([bm.verts.new(Vector(p)) for p in pts])
    n = len(rings[0])
    for k in range(len(rings) - 1):
        r0, r1 = rings[k], rings[k + 1]
        for i in range(n):
            inext = (i + 1) % n
            f = bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
            for lp in f.loops:
                lp[uv].uv = (i / n, k / max(1, len(rings) - 1))
    if close_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def _add_tri_bang(bm, uv, az_left_deg, az_right_deg, el_top_deg, el_tip_deg, az_tip_deg, off_base=0.026, off_tip=0.020):
    rows_out, rows_in = [], []
    for f in (0.0, 0.45, 0.80):
        az_l = az_left_deg + (az_tip_deg - az_left_deg) * f
        az_r = az_right_deg + (az_tip_deg - az_right_deg) * f
        el = el_top_deg + (el_tip_deg - el_top_deg) * f
        off = off_base + (off_tip - off_base) * f
        thick = 0.024 * (1.0 - 0.25 * f)
        pl, nl = head_surface_point(math.radians(az_l), math.radians(el), off)
        pr, nr = head_surface_point(math.radians(az_r), math.radians(el), off)
        rows_out.append((bm.verts.new(pl), bm.verts.new(pr), f))
        rows_in.append((bm.verts.new(pl - nl * thick), bm.verts.new(pr - nr * thick), f))
    pt, nt = head_surface_point(math.radians(az_tip_deg), math.radians(el_tip_deg), off_tip)
    v_to, v_ti = bm.verts.new(pt), bm.verts.new(pt - nt * 0.012)
    for k in range(len(rows_out) - 1):
        l0o, r0o, f0 = rows_out[k]; l1o, r1o, _ = rows_out[k + 1]
        l0i, r0i, _  = rows_in[k];  l1i, r1i, _  = rows_in[k + 1]
        for verts in ((l0o, l1o, r1o, r0o), (l0i, r0i, r1i, l1i), (l0o, l0i, l1i, l1o), (r0o, r1o, r1i, r0i)):
            fc = bm.faces.new(verts)
            for lp in fc.loops:
                lp[uv].uv = (0.5, f0)
    lo, ro, _ = rows_out[-1]; li, ri, _ = rows_in[-1]
    for verts in ((lo, v_to, ro), (li, ri, v_ti), (lo, li, v_ti, v_to), (ro, v_to, v_ti, ri)):
        fc = bm.faces.new(verts)
        for lp in fc.loops:
            lp[uv].uv = (0.5, 1.0)
    bm.faces.new((rows_out[0][0], rows_out[0][1], rows_in[0][1], rows_in[0][0]))


def build_hair_fringe(col, mats):
    """Franja clássica estilizada: 1 ÚNICA casca sólida contínua com dentes esculpidos na borda inferior."""
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    def fringe_lim(az):
        a_deg = abs(math.degrees(az))
        if a_deg <= 50.0:
            # 5 pontas triangulares simétricas direto na borda da casca
            tooth = abs(math.cos(math.radians(a_deg * 3.6)))
            return math.radians(24.0 - 15.0 * tooth)
        if a_deg <= 74.0:
            # Costeletas laterais contínuas emoldurando o rosto
            t = (a_deg - 50.0) / 24.0
            return math.radians(16.0 - 38.0 * t)
        if a_deg <= 98.0:
            t = (a_deg - 74.0) / 24.0
            return math.radians(-22.0 - 20.0 * t)
        return math.radians(-42.0)
    _add_sculpted_single_hair_shell(
        bm, uv, az_steps=48, el_steps=8, thick=0.022, base_offset=0.003,
        el_limit_fn=fringe_lim,
    )
    _assign_unified_hair_uv(bm, uv)
    return finalize_modular_bmesh(bm, "hair_fringe", col, "Socket_Head", mats["MAT_Hair"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


def build_hair_spiky(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.030, inner_offset=-0.012, outer_offset=0.022)
    for az_d, el_d, l in (
        (0, 74, 0.125), (-32, 58, 0.115), (32, 58, 0.115), (0, 44, 0.110),
        (-65, 38, 0.105), (65, 38, 0.105), (-115, 34, 0.100), (115, 34, 0.100),
        (180, 46, 0.110), (180, 16, 0.098),
    ):
        p, n = head_surface_point(math.radians(az_d), math.radians(el_d), 0.004)
        _add_tube_between(bm, p, p + (n + Vector((0, 0, 0.45))).normalized() * l, 0.056, 0.010, segs=7, rings=2, uv_layer=uv)
    return _fuse_hair_volumes_to_single_block(bm, "hair_spiky", col, mats, voxel_size=0.006, target_faces=900, smooth_factor=0.35, smooth_iters=2)


def build_hair_afro_curly(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.048, inner_offset=-0.012, outer_offset=0.044)
    for el_d, count, rad, az0, az1 in (
        (82, 1, 0.072, 0, 0),
        (58, 7, 0.064, -180, 130),
        (34, 9, 0.060, -180, 145),
        (12, 7, 0.052, 70, 290),
    ):
        for k in range(count):
            az_d = 0.0 if count == 1 else az0 + (az1 - az0) * (k / (count - 1))
            p, _ = head_surface_point(math.radians(az_d), math.radians(el_d), 0.032)
            _add_ellipsoid(bm, p, (rad, rad, rad), u_segs=10, v_segs=6, uv_layer=uv)
    return _fuse_hair_volumes_to_single_block(bm, "hair_afro_curly", col, mats, voxel_size=0.007, target_faces=950, smooth_factor=0.38, smooth_iters=2)


def build_hair_mohawk(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.026, inner_offset=-0.012, outer_offset=0.020)
    for el_d in (28, 48, 68, 88, 110, 132, 152):
        az = 0.0 if el_d <= 90 else math.pi
        el = math.radians(el_d if el_d <= 90 else 180.0 - el_d)
        p, n = head_surface_point(az, el, 0.004)
        _add_tube_between(bm, p, p + (n + Vector((0, 0, 0.25))).normalized() * 0.112, 0.044, 0.010, segs=7, rings=2, uv_layer=uv)
    return _fuse_hair_volumes_to_single_block(bm, "hair_mohawk", col, mats, voxel_size=0.006, target_faces=840, smooth_factor=0.36, smooth_iters=2)


def build_hair_pompadour(col, mats):
    """
    Topete pompadour MONOLÍTICO cobrindo TODO o crânio (testa, laterais,
    costeletas e nuca) fundido em 1 único bloco sem linhas internas.
    """
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.032, inner_offset=-0.012, outer_offset=0.024, el_limit_fn=_hair_lim_full_skull)
    _add_tri_bang(bm, uv, -72, -46, 24, -24, -64, off_base=0.028, off_tip=0.018)
    _add_tri_bang(bm, uv, 46, 72, 24, -24, 64, off_base=0.028, off_tip=0.018)

    profile_specs = [
        ( 0.190, HEAD_CENTER.z + 0.085, HEAD_CENTER.z + 0.238, 0.100),
        ( 0.145, HEAD_CENTER.z + 0.060, HEAD_CENTER.z + 0.278, 0.126),
        ( 0.075, HEAD_CENTER.z + 0.055, HEAD_CENTER.z + 0.282, 0.138),
        (-0.005, HEAD_CENTER.z + 0.055, HEAD_CENTER.z + 0.264, 0.142),
        (-0.085, HEAD_CENTER.z + 0.045, HEAD_CENTER.z + 0.228, 0.134),
        (-0.148, HEAD_CENTER.z + 0.000, HEAD_CENTER.z + 0.168, 0.118),
        (-0.172, HEAD_CENTER.z - 0.085, HEAD_CENTER.z + 0.078, 0.098),
    ]
    slices = []
    for y, zb, zt, hw in profile_specs:
        zm = (zb + zt) * 0.5
        slices.append([
            (-hw * 0.88, y, zb),
            (-hw,        y, zm + (zt - zm) * 0.15),
            (-hw * 0.62, y, zt - (zt - zb) * 0.04),
            ( 0.0,       y, zt),
            ( hw * 0.62, y, zt - (zt - zb) * 0.04),
            ( hw,        y, zm + (zt - zm) * 0.15),
            ( hw * 0.88, y, zb),
            ( 0.0,       y, zb),
        ])
    _add_lofted_wave(bm, uv, slices, close_ends=True)
    return _fuse_hair_volumes_to_single_block(bm, "hair_pompadour", col, mats, voxel_size=0.006, target_faces=900, smooth_factor=0.40, smooth_iters=2)


def build_hair_ponytail(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.030, inner_offset=-0.012, outer_offset=0.022)
    _add_tri_bang(bm, uv, -70, -46, 22, -20, -62, off_base=0.026, off_tip=0.018)
    _add_tri_bang(bm, uv, 46, 70, 22, -20, 62, off_base=0.026, off_tip=0.018)
    p0, _ = head_surface_point(math.pi, math.radians(18.0), 0.004)
    p1 = p0 + Vector((0, -0.076, -0.012))
    p2 = p1 + Vector((0, -0.056, -0.108))
    _add_tube_between(bm, p0, p1, 0.044, 0.058, segs=10, rings=2, uv_layer=uv)
    _add_tube_between(bm, p1, p2, 0.058, 0.016, segs=10, rings=2, uv_layer=uv)
    return _fuse_hair_volumes_to_single_block(bm, "hair_ponytail", col, mats, voxel_size=0.006, target_faces=860, smooth_factor=0.40, smooth_iters=2)


def build_hair_topknot(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=28, el_steps=8, thick=0.030, inner_offset=-0.012, outer_offset=0.022)
    p0, _ = head_surface_point(math.pi, math.radians(76.0), 0.002)
    _add_tube_between(bm, p0, p0 + Vector((0.0, -0.014, 0.042)), 0.044, 0.038, segs=14, rings=2, uv_layer=uv)
    _add_ellipsoid(bm, p0 + Vector((0.0, -0.016, 0.068)), (0.072, 0.070, 0.056), u_segs=16, v_segs=10, uv_layer=uv)
    return _fuse_hair_volumes_to_single_block(bm, "hair_topknot", col, mats, voxel_size=0.0055, target_faces=960, smooth_factor=0.45, smooth_iters=3, outline_thickness=0.0072)


def build_hair_buzz(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_sculpted_single_hair_shell(bm, uv, az_steps=28, el_steps=8, thick=0.018, base_offset=0.004)
    _assign_unified_hair_uv(bm, uv)
    return finalize_modular_bmesh(bm, "hair_buzz", col, "Socket_Head", mats["MAT_Hair"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


def build_hair_parted_mid(col, mats):
    """Repartido médio: 1 ÚNICA casca sólida contínua com risca em V invertido na testa."""
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    def parted_lim(az):
        a_deg = abs(math.degrees(az))
        if a_deg <= 34.0:
            t = a_deg / 34.0
            return math.radians(32.0 - 30.0 * t)
        if a_deg <= 64.0:
            t = (a_deg - 34.0) / 30.0
            return math.radians(2.0 - 24.0 * t)
        if a_deg <= 98.0:
            t = (a_deg - 64.0) / 34.0
            return math.radians(-22.0 - 20.0 * t)
        return math.radians(-42.0)
    def parted_thick(az, vf):
        a_deg = abs(math.degrees(az))
        side_puff = 0.012 * _smoothstep(18.0, 56.0, a_deg) * (1.0 - _smoothstep(78.0, 120.0, a_deg)) * (1.0 - vf * 0.5)
        return (0.022 + side_puff) * (0.56 + 0.48 * math.sin(math.pi * max(0.05, vf)))
    _add_sculpted_single_hair_shell(
        bm, uv, az_steps=44, el_steps=8, thick=0.024, base_offset=0.003,
        el_limit_fn=parted_lim, thick_fn=parted_thick,
    )
    _assign_unified_hair_uv(bm, uv)
    return finalize_modular_bmesh(bm, "hair_parted_mid", col, "Socket_Head", mats["MAT_Hair"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0072)


def build_hair_twin_buns(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.030, inner_offset=-0.012, outer_offset=0.022)
    for side in (-1.0, 1.0):
        p, _ = head_surface_point(math.radians(54.0 * side), math.radians(56.0), 0.046)
        _add_ellipsoid(bm, p, (0.070, 0.066, 0.068), u_segs=10, v_segs=6, uv_layer=uv)
    return _fuse_hair_volumes_to_single_block(bm, "hair_twin_buns", col, mats, voxel_size=0.006, target_faces=840, smooth_factor=0.40, smooth_iters=2)


def build_hair_dreads_block(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.032, inner_offset=-0.012, outer_offset=0.024)
    for az_deg in (-162, -135, -106, 106, 135, 162, 180):
        p0, n = head_surface_point(math.radians(az_deg), math.radians(18.0), 0.012)
        _add_tube_between(bm, p0, p0 + Vector((n.x * 0.024, n.y * 0.024, -0.155)), 0.034, 0.026, segs=8, rings=2, uv_layer=uv)
    for az_deg in (-145, -110, 110, 145, 180):
        p0, n = head_surface_point(math.radians(az_deg), math.radians(48.0), 0.014)
        _add_tube_between(bm, p0, p0 + Vector((n.x * 0.046, n.y * 0.046, -0.125)), 0.032, 0.024, segs=8, rings=2, uv_layer=uv)
    return _fuse_hair_volumes_to_single_block(bm, "hair_dreads_block", col, mats, voxel_size=0.0065, target_faces=960, smooth_factor=0.38, smooth_iters=2)


def build_hair_swept_back(col, mats):
    """
    Penteado para trás MONOLÍTICO cobrindo TODO o crânio (testa inteira, laterais
    atrás das orelhas e volume aerodinâmico até a nuca) fundido em 1 bloco.
    """
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    def swept_lim(az):
        a = abs(az)
        if a < math.radians(52.0):
            return math.radians(20.0)
        if a < math.radians(96.0):
            t = (a - math.radians(52.0)) / math.radians(44.0)
            return math.radians(20.0) * (1.0 - t) + math.radians(-26.0) * t
        return math.radians(-46.0)
    _add_solid_hair_cap(bm, uv, az_steps=20, el_steps=6, thick=0.032, inner_offset=-0.012, outer_offset=0.024, el_limit_fn=swept_lim)
    _add_tri_bang(bm, uv, -72, -46, 24, -24, -76, off_base=0.028, off_tip=0.020)
    _add_tri_bang(bm, uv, 46, 72, 24, -24, 76, off_base=0.028, off_tip=0.020)

    profile_specs = [
        ( 0.165, HEAD_CENTER.z + 0.065, HEAD_CENTER.z + 0.194, 0.110),
        ( 0.105, HEAD_CENTER.z + 0.055, HEAD_CENTER.z + 0.236, 0.156),
        ( 0.015, HEAD_CENTER.z + 0.050, HEAD_CENTER.z + 0.242, 0.172),
        (-0.082, HEAD_CENTER.z + 0.030, HEAD_CENTER.z + 0.226, 0.166),
        (-0.158, HEAD_CENTER.z - 0.022, HEAD_CENTER.z + 0.184, 0.144),
        (-0.205, HEAD_CENTER.z - 0.095, HEAD_CENTER.z + 0.108, 0.108),
    ]
    slices = []
    for y, zb, zt, hw in profile_specs:
        zm = (zb + zt) * 0.5
        slices.append([
            (-hw * 0.88, y, zb),
            (-hw,        y, zm + (zt - zm) * 0.18),
            (-hw * 0.62, y, zt - (zt - zb) * 0.03),
            ( 0.0,       y, zt + 0.008),
            ( hw * 0.62, y, zt - (zt - zb) * 0.03),
            ( hw,        y, zm + (zt - zm) * 0.18),
            ( hw * 0.88, y, zb),
            ( 0.0,       y, zb),
        ])
    _add_lofted_wave(bm, uv, slices, close_ends=True)

    for sx in (-0.064, 0.0, 0.064):
        _add_tube_between(
            bm,
            Vector((sx * 0.90, -0.095, HEAD_CENTER.z + 0.025)),
            Vector((sx * 1.08, -0.222, HEAD_CENTER.z - 0.086)),
            0.052, 0.018, segs=8, rings=2, uv_layer=uv,
        )
    return _fuse_hair_volumes_to_single_block(bm, "hair_swept_back", col, mats, voxel_size=0.0055, target_faces=960, smooth_factor=0.38, smooth_iters=2)


# --- Acessórios de Cabeça (03_HeadAcc — 7 itens, folga sobre cabelo) ---

def _add_band(bm, el0_d, el1_d, off0, off1, segs=24):
    rings = [[bm.verts.new(head_surface_point(2 * math.pi * i / segs, math.radians(el), off)[0]) for i in range(segs)]
             for el, off in ((el0_d, off0), (el0_d, off1), (el1_d, off1), (el1_d, off0))]
    for k in range(4):
        r0, r1 = rings[k], rings[(k + 1) % 4]
        for i in range(segs):
            inext = (i + 1) % segs
            bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))


def build_acc_headband_clean(col, mats):
    bm = bmesh.new()
    _add_band(bm, 18.0, 29.0, 0.027, 0.045, segs=24)
    return finalize_modular_bmesh(bm, "acc_headband_clean", col, "Socket_Head", mats["MAT_Acc_Primary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.005)


def build_acc_headband_knot(col, mats):
    bm = bmesh.new()
    _add_band(bm, 18.0, 29.0, 0.027, 0.045, segs=24)
    p_back, _ = head_surface_point(math.pi, math.radians(23.5), 0.045)
    _add_ellipsoid(bm, p_back, (0.028, 0.024, 0.026), u_segs=14, v_segs=10)
    for side in (-1.0, 1.0):
        _add_rounded_box(bm, p_back + Vector((side * 0.042, -0.028, -0.024)), (0.036, 0.009, 0.016),
                         rot_euler=(math.radians(20.0), math.radians(-18.0 * side), math.radians(-30.0 * side)), bevel_offset=0.003)
    return finalize_modular_bmesh(bm, "acc_headband_knot", col, "Socket_Head", mats["MAT_Acc_Primary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.005)


def _add_cap_brim(bm, brim_az_center=0.0, el_deg=21.0, width=0.19, length=0.115, pitch_deg=10.0, radial_off=0.045):
    p, _ = head_surface_point(brim_az_center, math.radians(el_deg), radial_off)
    dir_y = 1.0 if abs(brim_az_center) < 0.5 else -1.0
    b_bm = bmesh.new()
    bmesh.ops.create_cube(b_bm, size=1.0)
    bmesh.ops.scale(b_bm, vec=Vector((width, length, 0.016)), verts=b_bm.verts)
    rot_x = math.radians(pitch_deg if dir_y > 0 else -pitch_deg)
    bmesh.ops.transform(b_bm, matrix=Matrix.Translation(p + Vector((0.0, dir_y * 0.050, -0.008))) @ Euler((rot_x, 0.0, 0.0)).to_matrix().to_4x4(), verts=b_bm.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in b_bm.verts}
    for f in b_bm.faces:
        bm.faces.new([vmap[v.index] for v in f.verts])
    b_bm.free()


def build_acc_cap_forward(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_lowpoly_hair_cap(bm, uv, az_steps=24, el_steps=6, thick=0.022, base_offset=0.027, el_limit_fn=lambda az: math.radians(20.0))
    _add_cap_brim(bm, 0.0, 21.0, 0.19, 0.115, 8.0, radial_off=0.046)
    before = set(bm.faces)
    _add_ellipsoid(bm, head_surface_point(0.0, math.pi * 0.5, 0.051)[0], (0.018, 0.018, 0.012), u_segs=12, v_segs=8)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_cap_forward", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0055)


def build_acc_cap_backward(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_lowpoly_hair_cap(bm, uv, az_steps=24, el_steps=6, thick=0.022, base_offset=0.027, el_limit_fn=lambda az: math.radians(20.0))
    _add_cap_brim(bm, math.pi, 21.0, 0.19, 0.115, 10.0, radial_off=0.046)
    before = set(bm.faces)
    _add_ellipsoid(bm, head_surface_point(0.0, math.pi * 0.5, 0.051)[0], (0.018, 0.018, 0.012), u_segs=12, v_segs=8)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_cap_backward", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0055)


def build_acc_visor(col, mats):
    bm = bmesh.new()
    _add_band(bm, 18.0, 27.0, 0.027, 0.045, segs=24)
    _add_cap_brim(bm, 0.0, 20.0, 0.21, 0.105, 8.0, radial_off=0.045)
    return finalize_modular_bmesh(bm, "acc_visor", col, "Socket_Head", mats["MAT_Acc_Primary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.005)


def build_acc_beanie(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_lowpoly_hair_cap(bm, uv, az_steps=24, el_steps=6, thick=0.028, base_offset=0.027, el_limit_fn=lambda az: math.radians(17.0))
    before = set(bm.faces)
    _add_band(bm, 16.0, 29.0, 0.027, 0.058, segs=24)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_beanie", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0055)


def build_acc_bandana(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_lowpoly_hair_cap(bm, uv, az_steps=24, el_steps=6, thick=0.020, base_offset=0.027, el_limit_fn=lambda az: math.radians(20.0))
    before = set(bm.faces)
    _add_band(bm, 18.0, 28.0, 0.027, 0.050, segs=24)
    p_back, _ = head_surface_point(math.pi, math.radians(22.0), 0.049)
    _add_ellipsoid(bm, p_back, (0.026, 0.022, 0.024), u_segs=14, v_segs=10)
    for side in (-1.0, 1.0):
        _add_rounded_box(bm, p_back + Vector((side * 0.036, -0.028, -0.036)), (0.028, 0.008, 0.026),
                         rot_euler=(math.radians(18.0), 0.0, math.radians(-24.0 * side)), bevel_offset=0.003)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_bandana", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0055)


# --- Acessórios de Rosto (04_FaceAcc — 5 itens, folga sobre Face_Decal) ---

def build_face_goggles_up(col, mats):
    bm = bmesh.new()
    _add_band(bm, 27.0, 34.0, 0.030, 0.046, segs=14)
    before = set(bm.faces)
    for side in (-1.0, 1.0):
        p, _ = head_surface_point(math.radians(22.0 * side), math.radians(31.0), 0.056)
        _add_ellipsoid(bm, p, (0.048, 0.020, 0.030), u_segs=8, v_segs=6)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "face_goggles_up", col, "Socket_Head", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.008)


def build_face_glasses_sport(col, mats):
    bm = bmesh.new()
    _add_band(bm, -2.0, 4.0, 0.016, 0.026, segs=14)
    before = set(bm.faces)
    for side in (-1.0, 1.0):
        p, _ = head_surface_point(math.radians(21.0 * side), math.radians(1.0), 0.032)
        _add_ellipsoid(bm, p, (0.048, 0.014, 0.030), u_segs=8, v_segs=6)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "face_glasses_sport", col, "Socket_Head", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.007)


def build_face_visor_shades(col, mats):
    bm = bmesh.new()
    _add_band(bm, -2.0, 4.0, 0.016, 0.026, segs=14)
    before = set(bm.faces)
    p, _ = head_surface_point(0.0, math.radians(1.0), 0.034)
    _add_rounded_box(bm, p, (0.128, 0.018, 0.034), bevel_offset=0.005)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "face_visor_shades", col, "Socket_Head", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.007)


def build_face_nose_tape(col, mats):
    """Esparadrapo curvo posicionado ACIMA da ponta do nariz 3D (sobre a ponte nasal, abaixo dos olhos)."""
    bm = bmesh.new()
    segs = 8
    az_max = math.radians(15.0)
    el_bot, el_top = math.radians(-10.5), math.radians(-6.5)
    off_in, off_out = 0.019, 0.024
    rings = []
    for i in range(segs + 1):
        az = -az_max + 2.0 * az_max * (i / segs)
        pi_b, _ = head_surface_point(az, el_bot, off_in)
        po_b, _ = head_surface_point(az, el_bot, off_out)
        po_t, _ = head_surface_point(az, el_top, off_out)
        pi_t, _ = head_surface_point(az, el_top, off_in)
        rings.append([bm.verts.new(pi_b), bm.verts.new(po_b), bm.verts.new(po_t), bm.verts.new(pi_t)])
    for i in range(segs):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            bm.faces.new((r0[k], r1[k], r1[kn], r0[kn]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return finalize_modular_bmesh(bm, "face_nose_tape", col, "Socket_Head", mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.003)


def build_face_cheek_tape(col, mats):
    bm = bmesh.new()
    p, _ = head_surface_point(math.radians(30.0), math.radians(-18.0), 0.014)
    _add_rounded_box(bm, p, (0.024, 0.004, 0.010), rot_euler=(0.0, math.radians(-24.0), math.radians(-26.0)), bevel_offset=0.001)
    return finalize_modular_bmesh(bm, "face_cheek_tape", col, "Socket_Head", mats["MAT_Acc_Secondary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.003)


# --- Equipamentos (05_Gear — 7 itens, lado DIREITO em sockets *_R) ---

def build_hand_default(col, mats):
    """Mão estilizada arredondada (16x12) com transição suave ao punho e polegar sutil."""
    bm = bmesh.new()
    hand_c = WRIST_POS_R.lerp(HAND_POS_R, 0.90)
    _add_ellipsoid(bm, hand_c, (0.024, 0.026, 0.031), rot_euler=(math.radians(10.0), math.radians(-24.0), 0.0), u_segs=16, v_segs=12)
    _add_ellipsoid(bm, hand_c + Vector((-0.015, 0.015, 0.006)), (0.010, 0.012, 0.012), u_segs=12, v_segs=8)
    return finalize_modular_bmesh(bm, "hand_default", col, "Socket_Hand_R", mats["MAT_Skin"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0065)


def build_glove_gk_chunky(col, mats):
    """Luva de goleiro suave (16x12) em formato mitene arredondada com polegar integrado."""
    bm = bmesh.new()
    glove_c = WRIST_POS_R.lerp(HAND_POS_R, 0.95)
    _add_ellipsoid(bm, glove_c, (0.039, 0.043, 0.049), rot_euler=(math.radians(10.0), math.radians(-24.0), 0.0), u_segs=16, v_segs=12)
    _add_ellipsoid(bm, glove_c + Vector((-0.026, 0.022, 0.006)), (0.017, 0.022, 0.018), u_segs=12, v_segs=8)
    return finalize_modular_bmesh(bm, "glove_gk_chunky", col, "Socket_Hand_R", mats["MAT_Gear"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0068)


def build_wristband_band(col, mats):
    """Munhequeira suave e rente ao pulso afilado (14 lados)."""
    bm = bmesh.new()
    p_top = ELBOW_POS_R.lerp(WRIST_POS_R, 0.78)
    p_mid = ELBOW_POS_R.lerp(WRIST_POS_R, 0.92)
    p_bot = WRIST_POS_R.lerp(HAND_POS_R, 0.14)
    _add_continuous_tube(bm, [
        (p_bot, 0.0185),
        (p_mid, 0.0195),
        (p_top, 0.0185),
    ], segs=14, cap_start=True, cap_end=True)
    return finalize_modular_bmesh(bm, "wristband_band", col, "Socket_Hand_R", mats["MAT_Acc_Primary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0045)


def build_kneepad_sport(col, mats):
    """Joelheira esportiva suave envolvendo o joelho afilado (16 lados)."""
    bm = bmesh.new()
    _add_continuous_tube(bm, [
        (Vector((LEG_X, KNEE_Y, KNEE_Z - 0.026)), 0.0295),
        (Vector((LEG_X, KNEE_Y, KNEE_Z)), 0.0325),
        (Vector((LEG_X, KNEE_Y, KNEE_Z + 0.026)), 0.0300),
    ], segs=16, cap_start=True, cap_end=True)
    return finalize_modular_bmesh(bm, "kneepad_sport", col, "Socket_Knee_R", mats["MAT_KneePad"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0048)


def _build_organic_cleat(bm, cx, height_scale=1.0, sole_band=False):
    """Chuteira orgânica em formato cápsula/gota (20x14), bico arredondado e sola plana em z=0."""
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=1.0)
    for v in bm.verts:
        nx, ny, nz = v.co.x, v.co.y, v.co.z
        # ty: 0 = calcanhar (-Y), 1 = bico (+Y)
        ty = max(0.0, min(1.0, (ny + 1.0) * 0.5))
        # Largura em gota: calcanhar justo -> peito mais cheio -> bico arredondado
        width_profile = 0.038 * (0.86 + 0.20 * math.sin(math.pi * max(0.0, min(1.0, ty))))
        if ty > 0.65:
            width_profile *= (1.0 - 0.22 * _smoothstep(0.65, 1.0, ty))
        x = cx + nx * width_profile
        y = -0.048 + 0.148 * ty

        # Altura: sola achatada em z=0, peito do pé suave, bico mais baixo e arredondado
        if nz < 0.0:
            z = max(0.0, (nz + 1.0) * 0.008)
        else:
            instep = 0.056 * (1.0 - 0.42 * (ty ** 1.35))
            z = (0.008 + nz * instep) * height_scale
        v.co = Vector((x, y, z))

    mz = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= mz
    if sole_band:
        for f in bm.faces:
            if f.calc_center_median().z <= 0.014:
                f.material_index = 1


def build_cleat_classic(col, mats):
    bm = bmesh.new(); _build_organic_cleat(bm, LEG_X, height_scale=1.0, sole_band=False)
    return finalize_modular_bmesh(bm, "cleat_classic", col, "Socket_Foot_R", mats["MAT_Cleat"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0055)


def build_cleat_hightop(col, mats):
    bm = bmesh.new(); _build_organic_cleat(bm, LEG_X, height_scale=1.05, sole_band=False)
    before = set(bm.faces)
    _add_continuous_tube(bm, [
        (Vector((LEG_X, ANKLE_Y, 0.036)), 0.0265),
        (Vector((LEG_X, ANKLE_Y, 0.072)), 0.0280),
        (Vector((LEG_X, ANKLE_Y, 0.098)), 0.0272),
    ], segs=14, cap_start=True, cap_end=True)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "cleat_hightop", col, "Socket_Foot_R", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Primary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0055)


def build_cleat_street(col, mats):
    bm = bmesh.new(); _build_organic_cleat(bm, LEG_X, height_scale=0.92, sole_band=True)
    return finalize_modular_bmesh(bm, "cleat_street", col, "Socket_Foot_R", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Primary"], mat_outline=mats["MAT_Outline"], outline_thickness=0.0055)


# =============================================================================
# 8. ANIMAÇÕES (30 FPS -> NLA TRACKS COM BRAÇOS CONECTADOS)
# =============================================================================

def _reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.scale = (1, 1, 1)


def _pelvis_loc_world(dx, dy, dz):
    return (dx, dz, -dy)


def _body_rot(pitch=0.0, yaw=0.0, roll=0.0):
    return (pitch, yaw, roll)


def _key_bone(action, arm_obj, bn, frame, loc=None, rot=None):
    if loc is not None:
        dp = f'pose.bones["{bn}"].location'
        for i in range(3):
            fc = get_or_create_fcurve(action, arm_obj, dp, index=i)
            kp = fc.keyframe_points.insert(frame, loc[i], options={'FAST'})
            kp.interpolation = 'BEZIER'
    if rot is not None:
        dp = f'pose.bones["{bn}"].rotation_euler'
        for i in range(3):
            fc = get_or_create_fcurve(action, arm_obj, dp, index=i)
            kp = fc.keyframe_points.insert(frame, math.radians(rot[i]), options={'FAST'})
            kp.interpolation = 'BEZIER'


def _build_action(arm_obj, name, keyframes, is_loop=False):
    act = bpy.data.actions.new(name=name)
    arm_obj.animation_data.action = act
    for frame, bmap in keyframes:
        for bn, vals in bmap.items():
            _key_bone(act, arm_obj, bn, frame, loc=vals.get("loc"), rot=vals.get("rot"))
    for fc in iter_action_fcurves(act):
        if is_loop:
            for kp in fc.keyframe_points:
                kp.handle_left_type = 'AUTO_CLAMPED'
                kp.handle_right_type = 'AUTO_CLAMPED'
        fc.update()
    act.use_fake_user = True
    tr = arm_obj.animation_data.nla_tracks.new()
    tr.name = name
    tr.strips.new(name, 0, act).name = name
    tr.mute = True


def build_all_animations(arm_obj):
    arm_obj.animation_data_create()
    _reset_pose(arm_obj)
    P, R = _pelvis_loc_world, _body_rot

    _build_action(arm_obj, "idle", [
        (0,  {"Pelvis": {"loc": P(0, 0, 0.000)}, "UpperArm_L": {"rot": (4, 0, 0)}, "UpperArm_R": {"rot": (4, 0, 0)}}),
        (18, {"Pelvis": {"loc": P(0, 0, -0.018)}, "Torso": {"rot": R(-4, 0, 0)}, "UpperArm_L": {"rot": (-6, 0, 4)}, "UpperArm_R": {"rot": (-6, 0, -4)}, "Thigh_L": {"rot": (-8, 0, 0)}, "Shin_L": {"rot": (12, 0, 0)}, "Thigh_R": {"rot": (-8, 0, 0)}, "Shin_R": {"rot": (12, 0, 0)}}),
        (36, {"Pelvis": {"loc": P(0, 0, 0.000)}, "UpperArm_L": {"rot": (4, 0, 0)}, "UpperArm_R": {"rot": (4, 0, 0)}}),
    ], is_loop=True)

    _build_action(arm_obj, "run", [
        (0,  {"Pelvis": {"loc": P(0, 0, -0.01), "rot": R(0, -6, 0)}, "Torso": {"rot": R(-14, 12, 0)}, "UpperArm_L": {"rot": (32, 0, 0)}, "Forearm_L": {"rot": (-35, 0, 0)}, "UpperArm_R": {"rot": (-32, 0, 0)}, "Forearm_R": {"rot": (-42, 0, 0)}, "Thigh_L": {"rot": (-38, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Thigh_R": {"rot": (30, 0, 0)}, "Shin_R": {"rot": (42, 0, 0)}}),
        (8,  {"Pelvis": {"loc": P(0, 0, -0.01), "rot": R(0, 6, 0)},  "Torso": {"rot": R(-14, -12, 0)}, "UpperArm_L": {"rot": (-32, 0, 0)}, "Forearm_L": {"rot": (-42, 0, 0)}, "UpperArm_R": {"rot": (32, 0, 0)}, "Forearm_R": {"rot": (-35, 0, 0)}, "Thigh_L": {"rot": (30, 0, 0)}, "Shin_L": {"rot": (42, 0, 0)}, "Thigh_R": {"rot": (-38, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)}}),
        (16, {"Pelvis": {"loc": P(0, 0, -0.01), "rot": R(0, -6, 0)}, "Torso": {"rot": R(-14, 12, 0)}, "UpperArm_L": {"rot": (32, 0, 0)}, "Forearm_L": {"rot": (-35, 0, 0)}, "UpperArm_R": {"rot": (-32, 0, 0)}, "Forearm_R": {"rot": (-42, 0, 0)}, "Thigh_L": {"rot": (-38, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Thigh_R": {"rot": (30, 0, 0)}, "Shin_R": {"rot": (42, 0, 0)}}),
    ], is_loop=True)

    _build_action(arm_obj, "dribble", [
        (0,  {"Pelvis": {"loc": P(0, 0, -0.02), "rot": R(0, -8, 0)}, "Torso": {"rot": R(-22, 12, 0)}, "UpperArm_L": {"rot": (22, 0, 12)}, "UpperArm_R": {"rot": (-22, 0, -12)}, "Thigh_L": {"rot": (-28, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (20, 0, 0)}, "Shin_R": {"rot": (36, 0, 0)}}),
        (9,  {"Pelvis": {"loc": P(0, 0, -0.01), "rot": R(0, 8, 0)},  "Torso": {"rot": R(-22, -12, 0)}, "UpperArm_L": {"rot": (-22, 0, 12)}, "UpperArm_R": {"rot": (22, 0, -12)}, "Thigh_L": {"rot": (20, 0, 0)}, "Shin_L": {"rot": (36, 0, 0)}, "Thigh_R": {"rot": (-28, 0, 0)}, "Shin_R": {"rot": (22, 0, 0)}}),
        (18, {"Pelvis": {"loc": P(0, 0, -0.02), "rot": R(0, -8, 0)}, "Torso": {"rot": R(-22, 12, 0)}, "UpperArm_L": {"rot": (22, 0, 12)}, "UpperArm_R": {"rot": (-22, 0, -12)}, "Thigh_L": {"rot": (-28, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (20, 0, 0)}, "Shin_R": {"rot": (36, 0, 0)}}),
    ], is_loop=True)

    _build_action(arm_obj, "trap_pause", [
        (0.0, {"Pelvis": {"loc": P(0, 0, 0.00)}, "Thigh_R": {"rot": (-26, 0, 0)}, "Shin_R": {"rot": (30, 0, 0)}}),
        (3.0, {"Pelvis": {"loc": P(0, 0, -0.04)}, "Torso": {"rot": R(-14, 0, 0)}, "UpperArm_L": {"rot": (-12, 0, 18)}, "UpperArm_R": {"rot": (-12, 0, -18)}}),
        (6.0, {"Pelvis": {"loc": P(0, 0, -0.01)}, "Torso": {"rot": R(-6, 0, 0)}}),
    ])

    _build_action(arm_obj, "windup_pass", [
        (0.0, {"Pelvis": {"loc": P(0, 0, 0.00)}}),
        (8.4, {"Pelvis": {"loc": P(0, 0, -0.02), "rot": R(0, -14, 0)}, "Torso": {"rot": R(-6, 12, 0)}, "UpperArm_L": {"rot": (-28, 0, 18)}, "UpperArm_R": {"rot": (24, 0, -12)}, "Thigh_R": {"rot": (28, -20, -6)}, "Shin_R": {"rot": (30, 0, 0)}}),
    ])

    _build_action(arm_obj, "windup_shot", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, 0.00)}}),
        (10.5, {"Pelvis": {"loc": P(0, 0, -0.03), "rot": R(0, -20, -4)}, "Torso": {"rot": R(8, 22, 4)}, "UpperArm_L": {"rot": (-38, 0, 26)}, "UpperArm_R": {"rot": (32, 0, -18)}, "Thigh_R": {"rot": (48, -6, 0)}, "Shin_R": {"rot": (54, 0, 0)}}),
    ])

    _build_action(arm_obj, "windup_lob", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, 0.00)}}),
        (15.0, {"Pelvis": {"loc": P(0, 0, -0.045), "rot": R(0, -24, -6)}, "Torso": {"rot": R(16, 28, 6)}, "UpperArm_L": {"rot": (-48, 0, 32)}, "UpperArm_R": {"rot": (40, 0, -22)}, "Thigh_R": {"rot": (54, -8, 0)}, "Shin_R": {"rot": (62, 0, 0)}}),
    ])

    _build_action(arm_obj, "kick", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, -0.028), "rot": R(0, -18, -4)}, "Torso": {"rot": R(6, 20, 4)}, "Thigh_R": {"rot": (46, 0, 0)}, "Shin_R": {"rot": (52, 0, 0)}}),
        (3.0,  {"Pelvis": {"loc": P(0, 0.03, -0.01), "rot": R(0, 8, 0)}, "Torso": {"rot": R(-14, -10, 0)}, "UpperArm_L": {"rot": (24, 0, 12)}, "UpperArm_R": {"rot": (-28, 0, -14)}, "Thigh_R": {"rot": (-42, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
        (7.0,  {"Pelvis": {"loc": P(0, 0.04, 0.01), "rot": R(0, 18, 4)}, "Torso": {"rot": R(-18, -22, -4)}, "Thigh_R": {"rot": (-72, 0, 0)}, "Shin_R": {"rot": (10, 0, 0)}}),
        (12.0, {"Pelvis": {"loc": P(0, 0, 0.00)}, "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
    ])

    _build_action(arm_obj, "slide_tackle", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, 0.00)}}),
        (4.0,  {"Pelvis": {"loc": P(0, -0.08, -0.155), "rot": R(64, -6, -8)}, "Torso": {"rot": R(8, 6, 4)}, "Head": {"rot": R(-46, 0, 0)}, "UpperArm_L": {"rot": (34, 0, 22)}, "UpperArm_R": {"rot": (-28, 0, -18)}, "Thigh_L": {"rot": (-36, 0, 18)}, "Shin_L": {"rot": (92, 0, 0)}, "Thigh_R": {"rot": (-62, 0, 0)}, "Shin_R": {"rot": (4, 0, 0)}}),
        (14.0, {"Pelvis": {"loc": P(0, -0.08, -0.160), "rot": R(68, -8, -10)}, "Torso": {"rot": R(10, 8, 5)}, "Head": {"rot": R(-48, 0, 0)}, "UpperArm_L": {"rot": (38, 0, 26)}, "UpperArm_R": {"rot": (-32, 0, -20)}, "Thigh_L": {"rot": (-40, 0, 20)}, "Shin_L": {"rot": (96, 0, 0)}, "Thigh_R": {"rot": (-66, 0, 0)}, "Shin_R": {"rot": (4, 0, 0)}}),
        (18.0, {"Pelvis": {"loc": P(0, 0, 0.00)}}),
    ])

    _build_action(arm_obj, "gk_dive", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, -0.03)}}),
        (12.0, {"Pelvis": {"loc": P(-0.02, 0, 0.08), "rot": R(0, 0, -86)}, "Torso": {"rot": R(0, 0, -6)}, "Head": {"rot": R(-4, 0, 14)}, "UpperArm_L": {"rot": (-12, 0, 132)}, "UpperArm_R": {"rot": (-12, 0, -132)}, "Thigh_L": {"rot": (-10, 0, 8)}, "Thigh_R": {"rot": (12, 0, -8)}}),
        (18.0, {"Pelvis": {"loc": P(0.02, 0, -0.10), "rot": R(0, 0, -84)}, "Torso": {"rot": R(0, 0, 4)}, "UpperArm_L": {"rot": (-10, 0, 120)}, "UpperArm_R": {"rot": (-10, 0, -120)}}),
    ])

    idle_act = bpy.data.actions.get("idle")
    arm_obj.animation_data.action = idle_act
    if idle_act and hasattr(arm_obj.animation_data, "action_slot") and getattr(idle_act, "slots", None):
        arm_obj.animation_data.action_slot = idle_act.slots[0]
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = 36
    bpy.context.scene.frame_set(0)


# =============================================================================
# 9. ESTÚDIO BRANCO PURO (1 SUN KEY) + EXPORTADOR GLB (DESLIGA OUTLINE HULL)
# =============================================================================

def setup_cel_studio():
    col = ensure_collection("99_PreviewStudio")
    sun_data = bpy.data.lights.new("Cel_Key_Sun", type='SUN')
    sun_data.energy = 3.5
    sun_data.angle = 0.0
    sun = bpy.data.objects.new("Cel_Key_Sun", sun_data)
    # Luz diagonal superior-esquerda -> sombra dura diagonal no lado direito igual à referência!
    sun.rotation_euler = (math.radians(52.0), math.radians(0.0), math.radians(218.0))
    col.objects.link(sun)

    cam_d = bpy.data.cameras.new("Preview_Camera")
    cam_d.lens = 65.0
    cam = bpy.data.objects.new("Preview_Camera", cam_d)
    cam.location = (0.0, 2.55, 0.50)
    cam.rotation_euler = (Vector((0.0, 0.0, 0.48)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(cam)
    bpy.context.scene.camera = cam

    # Fundo branco puro APENAS para a câmera; luz ambiente = 0.0 para sombra 2-tons nítida!
    world = bpy.data.worlds.new("Cel_White_World")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    lp = nt.nodes.new("ShaderNodeLightPath")
    bg_cam = nt.nodes.new("ShaderNodeBackground")
    bg_cam.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    bg_cam.inputs["Strength"].default_value = 1.0
    bg_dark = nt.nodes.new("ShaderNodeBackground")
    bg_dark.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    bg_dark.inputs["Strength"].default_value = 0.0
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
    nt.links.new(bg_dark.outputs["Background"], mix.inputs[1])
    nt.links.new(bg_cam.outputs["Background"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])


def _set_outline_enabled(obj, enabled):
    mod = obj.modifiers.get("Outline_Hull")
    if mod is not None:
        mod.show_viewport = enabled
        mod.show_render = enabled


def export_modular_library(output_dir):
    """
    Exporta base/atleta_base.glb + todas as peças modulares sem o modificador
    Solidify ("Outline_Hull") para evitar malha duplicada no Godot 4 (que usa
    next_pass = cel_outline.gdshader). Restaura o Solidify após exportar.
    """
    output_dir = os.path.abspath(output_dir)
    os.makedirs(os.path.join(output_dir, "base"), exist_ok=True)
    for sub in COLLECTION_EXPORT_MAP.values():
        os.makedirs(os.path.join(output_dir, sub), exist_ok=True)

    props = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}

    def _export_objs(objs, filepath, is_base=False):
        saved = []
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            saved.append((o, o.hide_viewport, o.hide_get(), o.location.copy(), o.modifiers.get("Outline_Hull").show_viewport if o.modifiers.get("Outline_Hull") else None))
            o.hide_viewport = False
            o.hide_set(False)
            _set_outline_enabled(o, False)
            if not is_base and o.type == 'MESH':
                if o.get("relative_to_socket"):
                    sock_name = o.get("socket_name", "Socket_Head")
                    o.location = o.location - SOCKETS.get(sock_name, Vector((0.0, 0.0, 0.0)))
                else:
                    o.location = Vector((0.0, 0.0, 0.0))
            o.select_set(True)
        if is_base:
            arm = bpy.data.objects.get("Rig_Atleta")
            bpy.context.view_layer.objects.active = arm
            _reset_pose(arm)
        else:
            bpy.context.view_layer.objects.active = objs[0]

        kw = dict(
            filepath=filepath,
            export_format='GLB',
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_skins=is_base,
            export_animations=is_base,
            export_materials='EXPORT',
        )
        if is_base and "export_animation_mode" in props:
            kw["export_animation_mode"] = 'NLA_TRACKS'
        if is_base and "export_nla_strips" in props:
            kw["export_nla_strips"] = True
        bpy.ops.export_scene.gltf(**kw)

        for o, hv, hg, loc, ol in saved:
            o.hide_viewport = hv
            o.hide_set(hg)
            o.location = loc
            if ol is not None:
                _set_outline_enabled(o, ol)

    exported = []
    base_objs = [o for o in bpy.data.collections["00_BaseRig"].objects if o.type in ('MESH', 'ARMATURE')]
    bp = os.path.join(output_dir, "base", "atleta_base.glb")
    _export_objs(base_objs, bp, is_base=True)
    exported.append(bp)

    for cname, sub in COLLECTION_EXPORT_MAP.items():
        if cname == "06_HeadShapes":
            groups = {}
            for o in bpy.data.collections[cname].objects:
                if o.type != 'MESH':
                    continue
                sid = o.get("head_shape_id", "")
                if sid:
                    groups.setdefault(sid, []).append(o)
            for sid, grp_objs in sorted(groups.items()):
                p = os.path.join(output_dir, sub, f"{sid}.glb")
                _export_objs(grp_objs, p, is_base=False)
                exported.append(p)
            continue
        for o in bpy.data.collections[cname].objects:
            if o.type != 'MESH':
                continue
            p = os.path.join(output_dir, sub, f"{o.name}.glb")
            _export_objs([o], p, is_base=False)
            exported.append(p)

    print(f"[Tabletop Soccer] Exportados {len(exported)} GLBs (outlines desligados no GLB) em {output_dir}")
    return exported


def build_atleta_cel_lowpoly():
    clear_scene()
    mats = create_materials()
    arm_obj, mats = build_base_rig(mats=mats)

    col_torso = ensure_collection("01_TorsoStyles")
    col_hair = ensure_collection("02_Hair")
    col_head_acc = ensure_collection("03_HeadAcc")
    col_face_acc = ensure_collection("04_FaceAcc")
    col_gear = ensure_collection("05_Gear")
    col_heads = ensure_collection("06_HeadShapes")

    for fn in (build_torso_short_sleeve, build_torso_long_sleeve, build_torso_collar_polo, build_torso_sleeveless):
        fn(col_torso, mats)
    for fn in (
        build_hair_fringe, build_hair_spiky, build_hair_afro_curly, build_hair_mohawk,
        build_hair_pompadour, build_hair_ponytail, build_hair_topknot, build_hair_buzz,
        build_hair_parted_mid, build_hair_twin_buns, build_hair_dreads_block, build_hair_swept_back,
    ):
        fn(col_hair, mats)
    for fn in (
        build_acc_headband_clean, build_acc_headband_knot, build_acc_cap_forward,
        build_acc_cap_backward, build_acc_visor, build_acc_beanie, build_acc_bandana,
    ):
        fn(col_head_acc, mats)
    for fn in (
        build_face_goggles_up, build_face_glasses_sport, build_face_visor_shades,
        build_face_nose_tape, build_face_cheek_tape,
    ):
        fn(col_face_acc, mats)
    for fn in (
        build_hand_default, build_glove_gk_chunky, build_wristband_band,
        build_kneepad_sport, build_cleat_classic, build_cleat_hightop, build_cleat_street,
    ):
        fn(col_gear, mats)
    for shape_id in HEAD_SHAPE_IDS:
        _build_head_variant_objects(col_heads, mats, shape_id)

    # Deixa visível o showcase fiel à referência (com braços conectados!)
    show_default = {"torso_short_sleeve", "hair_fringe", "hand_default", "kneepad_sport", "cleat_classic"}
    for cname in COLLECTION_EXPORT_MAP:
        for o in bpy.data.collections[cname].objects:
            vis = o.name in show_default
            o.hide_set(not vis)
            o.hide_render = not vis
    for sl_name in ("SleeveLong_L", "SleeveLong_R"):
        sl = bpy.data.objects.get(sl_name)
        if sl:
            sl.hide_set(True)
            sl.hide_render = True

    setup_cel_studio()
    bpy.context.view_layer.update()
    print("[Tabletop Soccer] Atleta Low-Poly Cel-Shaded (biblioteca completa 42 GLBs) construído com sucesso!")
    return arm_obj


if __name__ == "__main__":
    build_atleta_cel_lowpoly()
    # export_modular_library(bpy.path.abspath("//biblioteca_cel_lowpoly"))
