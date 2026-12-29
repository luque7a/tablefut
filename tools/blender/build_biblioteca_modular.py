"""
build_biblioteca_modular.py
===============================================================================
Biblioteca Procedural Modular de Personagens 3D Estilizados
"Projeto Tabletop Soccer" (Godot 4) — Tema base: Goleiro Verde #1
Inspiração estética: "Just Volleyball" + 3º personagem da imagem de referência.

Dependências: apenas bpy, bmesh, mathutils, os e math (zero libs externas).
Compatibilidade: Blender 4.x e Blender 5.x (Actions clássicas e layered/slotted).

Estrutura de coleções exportáveis:
  - 00_BaseRig      -> base/atleta_base.glb   (rig + corpo base + 10 NLA Actions)
  - 01_TorsoStyles  -> torso/*.glb            (4 variações em Socket_Torso)
  - 02_Hair         -> hair/*.glb             (12 estilos em Socket_Head)
  - 03_HeadAcc      -> head_acc/*.glb         (7 acessórios em Socket_Head)
  - 04_FaceAcc      -> face_acc/*.glb         (5 acessórios em Socket_Head)
  - 05_Gear         -> gear/*.glb             (7 peças em sockets de mão/joelho/pé)

Regra de Ouro dos Pivôs Modulares:
  Cada peça modular é posicionada em `obj.location = SOCKETS[socket_name]`,
  com os vértices deslocados por `-SOCKETS[socket_name]` (espaço local do socket).
  Ao exportar em lote, `obj.location` é temporariamente zerado para (0, 0, 0),
  garantindo encaixe com Transform3D.IDENTITY nos BoneAttachment3D do Godot 4.
===============================================================================
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler


# =============================================================================
# 1. PARÂMETROS GLOBAIS, SOCKETS E OS 13 MATERIAIS PADRONIZADOS
# =============================================================================

FPS = 30
EPS = 1e-5

# Dimensões do atleta (~0.92m de altura, frente em +Y, origem no chão entre os pés)
HEAD_CENTER = Vector((0.0, 0.0, 0.705))
HEAD_RADII = Vector((0.218, 0.202, 0.210))

TORSO_Z_MIN = 0.308
TORSO_Z_MAX = 0.508

SHORTS_Z_LEG_BOTTOM = 0.218
LEG_X = 0.082
HIP_POS_Y, HIP_POS_Z = 0.002, 0.258
KNEE_POS_Y, KNEE_POS_Z = 0.018, 0.168
ANKLE_POS_Y, ANKLE_POS_Z = -0.006, 0.056
CLEAT_Z_MIN = 0.000
CLEAT_Y_BACK, CLEAT_Y_FRONT = -0.058, 0.116

HAND_POS_X, HAND_POS_Y, HAND_POS_Z = 0.208, 0.052, 0.374

# Coordenadas de referência dos 8 Sockets (pivôs modulares -> Godot BoneAttachment3D)
SOCKETS = {
    "Socket_Head":   Vector((0.0, 0.0, 0.705)),
    "Socket_Torso":  Vector((0.0, 0.0, 0.408)),
    "Socket_Hand_L": Vector((-HAND_POS_X, HAND_POS_Y, HAND_POS_Z)),
    "Socket_Hand_R": Vector(( HAND_POS_X, HAND_POS_Y, HAND_POS_Z)),
    "Socket_Knee_L": Vector((-LEG_X, KNEE_POS_Y, KNEE_POS_Z)),
    "Socket_Knee_R": Vector(( LEG_X, KNEE_POS_Y, KNEE_POS_Z)),
    "Socket_Foot_L": Vector((-LEG_X, ANKLE_POS_Y, CLEAT_Z_MIN)),
    "Socket_Foot_R": Vector(( LEG_X, ANKLE_POS_Y, CLEAT_Z_MIN)),
}

# Mapeamento (coleção -> subpasta do export)
COLLECTION_EXPORT_MAP = {
    "01_TorsoStyles": "torso",
    "02_Hair":        "hair",
    "03_HeadAcc":     "head_acc",
    "04_FaceAcc":     "face_acc",
    "05_Gear":        "gear",
}

# Os 13 materiais padronizados (tema: 3º personagem — goleiro verde #1)
MATERIAL_DEFS = {
    "MAT_Skin":          ((0.95, 0.76, 0.61, 1.0), 0.64, 0.00),
    "MAT_Jersey":        ((0.85, 0.91, 0.13, 1.0), 0.56, 0.00),  # Amarelo-limão vibrante
    "MAT_Collar":        ((0.11, 0.49, 0.27, 1.0), 0.58, 0.00),  # Verde goleiro
    "MAT_Shorts":        ((0.11, 0.49, 0.27, 1.0), 0.60, 0.00),  # Verde goleiro
    "MAT_Sock_L":        ((0.71, 0.84, 0.15, 1.0), 0.64, 0.00),  # Limão independente L
    "MAT_Sock_R":        ((0.71, 0.84, 0.15, 1.0), 0.64, 0.00),  # Limão independente R
    "MAT_Hair":          ((0.36, 0.20, 0.10, 1.0), 0.62, 0.00),  # Castanho (gradiente UV V)
    "MAT_Acc_Primary":   ((0.78, 0.88, 0.14, 1.0), 0.52, 0.00),  # Verde-limão boné
    "MAT_Acc_Secondary": ((0.95, 0.39, 0.07, 1.0), 0.42, 0.02),  # Laranja esportivo vibrante
    "MAT_Gear":          ((0.96, 0.78, 0.09, 1.0), 0.50, 0.00),  # Amarelo luva / gear
    "MAT_Cleat":         ((0.23, 0.25, 0.29, 1.0), 0.48, 0.06),  # Grafite esportivo
    "MAT_Face":          ((1.00, 1.00, 1.00, 1.0), 0.62, 0.00),
    "MAT_Number":        ((1.00, 1.00, 1.00, 1.0), 0.52, 0.00),
}


# =============================================================================
# 2. HELPERS DE COMPATIBILIDADE (BLENDER 4.x / 5.x) E MALHAS MODULARES
# =============================================================================

def clear_scene():
    """Limpa a cena atual sem usar read_factory_settings (preserva add-ons/atalhos)."""
    scene = bpy.context.scene
    if bpy.context.active_object and bpy.context.active_object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')

    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(scene.collection.children):
        scene.collection.children.unlink(col)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)

    for datablocks in (
        bpy.data.meshes,
        bpy.data.armatures,
        bpy.data.actions,
        bpy.data.materials,
        bpy.data.images,
        bpy.data.lights,
        bpy.data.cameras,
        bpy.data.worlds,
    ):
        for db in list(datablocks):
            datablocks.remove(db, do_unlink=True)

    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = FPS
    scene.render.fps_base = 1.0


def ensure_collection(name):
    """Cria ou retorna coleção na raiz da cena."""
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def apply_shade_smooth(mesh):
    """Ativa Shade Smooth em todas as faces (Blender 4.x e 5.x)."""
    if hasattr(mesh, "shade_smooth"):
        mesh.shade_smooth()
    elif len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def finalize_bmesh(bm, name, collection, material, weld_dist=EPS, recalc_normals=True):
    """Solda vértices, recalcula normais, aplica smooth e cria Object na origem (0,0,0)."""
    if weld_dist > 0.0 and len(bm.verts) > 0:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld_dist)
    if recalc_normals and len(bm.faces) > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    apply_shade_smooth(mesh)

    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if material is not None:
        obj.data.materials.append(material)
    return obj


def _tag_new_faces(bm, before_faces, mat_index=1):
    """Marca f.material_index diretamente no BMesh (preservado após remove_doubles)."""
    for f in bm.faces:
        if f not in before_faces:
            f.material_index = mat_index


def finalize_modular_bmesh(bm, name, collection, socket_name, material, secondary_mat=None, weld_dist=EPS, recalc_normals=True):
    """
    Aplica a Regra de Ouro dos Pivôs Modulares:
      1. Solda vértices e recalcula normais (preservando f.material_index).
      2. Desloca todos os vértices por -SOCKETS[socket_name] (espaço local do socket).
      3. Posiciona obj.location = SOCKETS[socket_name] para preview exato no Blender.
      4. Grava obj["socket_name"] = socket_name para exportação automática em lote.
    """
    pivot = SOCKETS[socket_name]
    if weld_dist > 0.0 and len(bm.verts) > 0:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld_dist)
    if recalc_normals and len(bm.faces) > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.translate(bm, vec=-pivot, verts=bm.verts)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    apply_shade_smooth(mesh)

    obj = bpy.data.objects.new(name, mesh)
    obj.location = pivot.copy()
    obj["socket_name"] = socket_name
    collection.objects.link(obj)
    if material is not None:
        obj.data.materials.append(material)
    if secondary_mat is not None:
        obj.data.materials.append(secondary_mat)
    return obj


def set_material_on_faces(obj, face_indices, mat):
    """Adiciona material secundário ao objeto e atribui às faces informadas."""
    names = [m.name for m in obj.data.materials if m]
    if mat.name not in names:
        obj.data.materials.append(mat)
        names.append(mat.name)
    slot_idx = names.index(mat.name)
    for fi in face_indices:
        if 0 <= fi < len(obj.data.polygons):
            obj.data.polygons[fi].material_index = slot_idx


def head_surface_point(az_rad, el_rad, radial_offset=0.0):
    """Retorna (ponto, normal_externa) sobre o elipsoide da cabeça (0 rad = frente +Y)."""
    rx, ry, rz = HEAD_RADII.x, HEAD_RADII.y, HEAD_RADII.z
    cos_e = math.cos(el_rad)
    d = Vector((cos_e * math.sin(az_rad), cos_e * math.cos(az_rad), math.sin(el_rad)))
    base_pt = Vector((HEAD_CENTER.x + rx * d.x, HEAD_CENTER.y + ry * d.y, HEAD_CENTER.z + rz * d.z))
    n = Vector((d.x / rx, d.y / ry, d.z / rz)).normalized()
    return base_pt + n * radial_offset, n


def head_cheek_point(az_rad, el_rad, radial_offset=0.0):
    """Igual a head_surface_point, compensando o leve volume das bochechas da malha Head."""
    pt, n = head_surface_point(az_rad, el_rad, 0.0)
    t_z = (pt.z - HEAD_CENTER.z) / HEAD_RADII.z
    cb = 1.0 + 0.04 * math.exp(-((t_z + 0.20) / 0.35) ** 2)
    adj = Vector((
        HEAD_CENTER.x + (pt.x - HEAD_CENTER.x) * cb,
        HEAD_CENTER.y + (pt.y - HEAD_CENTER.y) * cb,
        pt.z,
    ))
    return adj + n * radial_offset, n


def _add_ellipsoid(bm, center, radii, rot_euler=(0.0, 0.0, 0.0), u_segs=16, v_segs=10, uv_layer=None, uv_v_mode=None, ref_origin=None, ref_normal=None):
    """Adiciona elipsoide suavizado ao BMesh com UV vertical opcional."""
    temp = bmesh.new()
    bmesh.ops.create_uvsphere(temp, u_segments=u_segs, v_segments=v_segs, radius=1.0)
    mat = Matrix.Translation(Vector(center)) @ Euler(rot_euler, 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    bmesh.ops.transform(temp, matrix=mat, verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        nf = bm.faces.new([vmap[v.index] for v in f.verts])
        if uv_layer is not None:
            for lp in nf.loops:
                if uv_v_mode == "radial" and ref_origin is not None and ref_normal is not None:
                    val = (lp.vert.co - ref_origin).dot(ref_normal) / max(EPS, 2.0 * max(radii))
                    lp[uv_layer].uv = (0.5, max(0.0, min(1.0, val)))
                elif uv_v_mode == "z_norm":
                    vz = (lp.vert.co.z - (center[2] - radii[2])) / max(EPS, 2.0 * radii[2])
                    lp[uv_layer].uv = (0.5, max(0.0, min(1.0, vz)))
                else:
                    lp[uv_layer].uv = (0.5, 0.8)
    temp.free()


def _add_tube_between(bm, p0, p1, r0, r1, segs=18, rings=5, bulge=0.0, cap=True, uv_layer=None, v0=0.0, v1=1.0):
    """Cria tubo suave entre p0 e p1 com interpolação radial e UV vertical opcional."""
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
        r = r0 + (r1 - r0) * t + bulge * math.sin(math.pi * t)
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            ring.append(bm.verts.new(c + (x_dir * math.cos(ang) + y_dir * math.sin(ang)) * r))
        all_rings.append(ring)

    for j in range(rings):
        va = v0 + (v1 - v0) * (j / rings)
        vb = v0 + (v1 - v0) * ((j + 1) / rings)
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((all_rings[j][s], all_rings[j][sn], all_rings[j + 1][sn], all_rings[j + 1][s]))
            if uv_layer is not None:
                ua = s / segs
                ub = 1.0 if sn == 0 else sn / segs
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


def _add_rounded_box(bm, center, half_size, rot_euler=(0.0, 0.0, 0.0), bevel_offset=0.004, bevel_segs=2, uv_layer=None, v_val=0.5):
    """Adiciona bloco suavizado com bevel (ótimo para cabelos e acessórios estilizados)."""
    temp = bmesh.new()
    bmesh.ops.create_cube(temp, size=2.0)
    bmesh.ops.scale(temp, vec=Vector(half_size), verts=temp.verts)
    if bevel_offset > 0.0:
        bmesh.ops.bevel(temp, geom=temp.edges[:], offset=bevel_offset, segments=bevel_segs, affect='EDGES', clamp_overlap=True)
    mat = Matrix.Translation(Vector(center)) @ Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(temp, matrix=mat, verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        nf = bm.faces.new([vmap[v.index] for v in f.verts])
        if uv_layer is not None:
            for lp in nf.loops:
                lp[uv_layer].uv = (0.5, v_val)
    temp.free()


def get_or_create_fcurve(action, obj, data_path, index=0):
    """Compatível com Blender 4.0-4.3 e Blender 4.4+/5.x (layered/slotted actions)."""
    if hasattr(action, "fcurve_ensure_for_datablock"):
        return action.fcurve_ensure_for_datablock(obj, data_path, index=index)
    fc = action.fcurves.find(data_path=data_path, index=index)
    if fc is None:
        fc = action.fcurves.new(data_path=data_path, index=index)
    return fc


def iter_action_fcurves(action):
    """Itera todas as FCurves de uma Action em Blender 4.x ou 5.x."""
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    result = []
    for layer in getattr(action, "layers", []):
        for strip in getattr(layer, "strips", []):
            if hasattr(strip, "channelbags"):
                for bag in strip.channelbags:
                    result.extend(bag.fcurves)
    return result


# =============================================================================
# 3. TEXTURAS PROCEDURAIS E OS 13 MATERIAIS PADRONIZADOS
# =============================================================================

def _blend_pixel(buf, w, h, x, y, r, g, b, a):
    if x < 0 or x >= w or y < 0 or y >= h or a <= 0.0:
        return
    idx = (y * w + x) * 4
    da = buf[idx + 3]
    oa = a + da * (1.0 - a)
    if oa <= EPS:
        return
    buf[idx + 0] = (r * a + buf[idx + 0] * da * (1.0 - a)) / oa
    buf[idx + 1] = (g * a + buf[idx + 1] * da * (1.0 - a)) / oa
    buf[idx + 2] = (b * a + buf[idx + 2] * da * (1.0 - a)) / oa
    buf[idx + 3] = oa


def _draw_ellipse(buf, w, h, cx, cy, rx, ry, col, feather=1.6):
    r, g, b, a = col
    for y in range(max(0, int(cy - ry - feather - 2)), min(h, int(cy + ry + feather + 3))):
        dy = (y - cy) / ry
        for x in range(max(0, int(cx - rx - feather - 2)), min(w, int(cx + rx + feather + 3))):
            dx = (x - cx) / rx
            edge = (math.sqrt(dx * dx + dy * dy) - 1.0) * min(rx, ry)
            if edge < feather:
                cov = 1.0 if edge <= -feather else (feather - edge) / (2.0 * feather)
                _blend_pixel(buf, w, h, x, y, r, g, b, a * max(0.0, min(1.0, cov)))


def _draw_capsule_2d(buf, w, h, x0, y0, x1, y1, radius, col, feather=1.4):
    r, g, b, a = col
    vx, vy = x1 - x0, y1 - y0
    l2 = vx * vx + vy * vy
    for y in range(max(0, int(min(y0, y1) - radius - feather - 2)), min(h, int(max(y0, y1) + radius + feather + 3))):
        for x in range(max(0, int(min(x0, x1) - radius - feather - 2)), min(w, int(max(x0, x1) + radius + feather + 3))):
            t = 0.0 if l2 < EPS else max(0.0, min(1.0, ((x - x0) * vx + (y - y0) * vy) / l2))
            dist = math.sqrt((x - (x0 + vx * t)) ** 2 + (y - (y0 + vy * t)) ** 2) - radius
            if dist < feather:
                cov = 1.0 if dist <= -feather else (feather - dist) / (2.0 * feather)
                _blend_pixel(buf, w, h, x, y, r, g, b, a * max(0.0, min(1.0, cov)))


def create_face_texture(name="TEX_Face_GK", size=256):
    """Rostinho alegre do goleiro #1: olhos em pontinhos, sobrancelhas macias, bochechas e sorriso aberto."""
    buf = [0.0] * (size * size * 4)
    s = float(size)

    # Bochechas rosadas redondas
    blush = (0.95, 0.48, 0.45, 0.62)
    _draw_ellipse(buf, size, size, 0.19 * s, 0.36 * s, 0.105 * s, 0.080 * s, blush, feather=4.0)
    _draw_ellipse(buf, size, size, 0.81 * s, 0.36 * s, 0.105 * s, 0.080 * s, blush, feather=4.0)

    # Olhos em pontinhos ovais expressivos
    eye = (0.11, 0.07, 0.05, 1.0)
    hi = (1.0, 1.0, 1.0, 0.90)
    for ex in (0.31, 0.69):
        _draw_ellipse(buf, size, size, ex * s, 0.54 * s, 0.062 * s, 0.088 * s, eye, feather=1.8)
        _draw_ellipse(buf, size, size, (ex - 0.017) * s, 0.58 * s, 0.018 * s, 0.023 * s, hi, feather=1.0)

    # Sobrancelhas leves castanhas
    brow = (0.38, 0.21, 0.10, 1.0)
    _draw_capsule_2d(buf, size, size, 0.22 * s, 0.76 * s, 0.38 * s, 0.82 * s, 0.020 * s, brow)
    _draw_capsule_2d(buf, size, size, 0.78 * s, 0.76 * s, 0.62 * s, 0.82 * s, 0.020 * s, brow)

    # Sorriso aberto alegre (semicírculo vermelho/coral escuro com língua suave)
    mouth_dark = (0.48, 0.12, 0.12, 1.0)
    tongue = (0.90, 0.36, 0.34, 1.0)
    mx, my, rx, ry = 0.50 * s, 0.33 * s, 0.13 * s, 0.11 * s
    for y in range(int(my - ry - 2), int(my + 2)):
        for x in range(int(mx - rx - 2), int(mx + rx + 3)):
            dx = (x - mx) / rx
            dy = (y - my) / ry
            if dx * dx + dy * dy <= 1.0 and y <= my:
                _blend_pixel(buf, size, size, x, y, *mouth_dark)
    _draw_ellipse(buf, size, size, mx, my - 0.075 * s, 0.08 * s, 0.042 * s, tongue, feather=1.2)
    _draw_capsule_2d(buf, size, size, mx - 0.125 * s, my, mx + 0.125 * s, my, 0.011 * s, (0.24, 0.08, 0.07, 1.0))

    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


def create_number_texture(name="TEX_Number_1", size=256):
    """Dígito '1' de alto contraste em verde-escuro (tema do 3º personagem)."""
    buf = [0.0] * (size * size * 4)
    s = float(size)
    col = (0.09, 0.44, 0.24, 1.0)
    outline = (0.04, 0.22, 0.12, 0.85)
    for c, th in ((outline, 0.078 * s), (col, 0.058 * s)):
        _draw_capsule_2d(buf, size, size, 0.52 * s, 0.20 * s, 0.52 * s, 0.80 * s, th, c)
        _draw_capsule_2d(buf, size, size, 0.37 * s, 0.67 * s, 0.52 * s, 0.80 * s, th * 0.85, c)
        _draw_capsule_2d(buf, size, size, 0.36 * s, 0.20 * s, 0.68 * s, 0.20 * s, th * 0.78, c)
    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


def set_material_blend_alpha(mat):
    if hasattr(mat, "blend_method"):
        mat.blend_method = 'CLIP'
    if hasattr(mat, "alpha_threshold"):
        mat.alpha_threshold = 0.45
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = 'DITHERED'


def create_materials():
    """Cria e retorna dicionário com os 13 materiais padronizados."""
    mats = {}
    for name, (rgba, roughness, metallic) in MATERIAL_DEFS.items():
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.28
        mat.diffuse_color = rgba
        mats[name] = mat

    # Gradiente vertical V=0 (raiz) -> V=1 (pontas) em MAT_Hair
    nt = mats["MAT_Hair"].node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.19, 0.095, 0.042, 1.0)
    ramp.color_ramp.elements[1].position = 1.0
    ramp.color_ramp.elements[1].color = (0.55, 0.31, 0.145, 1.0)
    nt.links.new(tc.outputs["UV"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Y"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    # MAT_Face
    f_mat = mats["MAT_Face"]
    f_nt = f_mat.node_tree
    f_bsdf = f_nt.nodes.get("Principled BSDF")
    f_tex = f_nt.nodes.new("ShaderNodeTexImage")
    f_tex.image = create_face_texture()
    f_tex.extension = 'CLIP'
    f_nt.links.new(f_tex.outputs["Color"], f_bsdf.inputs["Base Color"])
    f_nt.links.new(f_tex.outputs["Alpha"], f_bsdf.inputs["Alpha"])
    set_material_blend_alpha(f_mat)

    # MAT_Number
    n_mat = mats["MAT_Number"]
    n_nt = n_mat.node_tree
    n_bsdf = n_nt.nodes.get("Principled BSDF")
    n_tex = n_nt.nodes.new("ShaderNodeTexImage")
    n_tex.image = create_number_texture()
    n_tex.extension = 'CLIP'
    n_nt.links.new(n_tex.outputs["Color"], n_bsdf.inputs["Base Color"])
    n_nt.links.new(n_tex.outputs["Alpha"], n_bsdf.inputs["Alpha"])
    set_material_blend_alpha(n_mat)

    return mats


# =============================================================================
# 4. CATEGORIA A — 00_BaseRig (base/atleta_base.glb)
# =============================================================================

def _torso_profile(t):
    """Perfil 'feijão' compartilhado por todas as camisas e pelos patches de número."""
    z = TORSO_Z_MIN + (TORSO_Z_MAX - TORSO_Z_MIN) * t
    if t < 0.08:
        s = 0.94 + 0.06 * (t / 0.08)
        rx, ry = 0.132 * s, 0.104 * s
    elif t < 0.72:
        u = (t - 0.08) / 0.64
        rx = 0.132 - 0.012 * u + 0.006 * math.sin(math.pi * u)
        ry = 0.104 - 0.008 * u + 0.005 * math.sin(math.pi * u)
    else:
        u = (t - 0.72) / 0.28
        dome = math.sqrt(max(0.0, 1.0 - (u ** 2.2) * 0.65))
        rx, ry = 0.120 * dome, 0.096 * dome
    return rx, ry, z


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
    """Rig_Atleta com esqueleto base + os 8 bones Socket_* orientados em Identity (+Z)."""
    arm_data = bpy.data.armatures.new("Rig_Atleta_Data")
    arm_obj = bpy.data.objects.new("Rig_Atleta", arm_data)
    col.objects.link(arm_obj)
    arm_obj.show_in_front = True

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_data.edit_bones

    b_root = _make_bone(eb, "Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.14))
    b_pelvis = _make_bone(eb, "Pelvis", (0.0, 0.0, 0.258), (0.0, 0.0, 0.320), parent=b_root)
    b_torso = _make_bone(eb, "Torso", (0.0, 0.0, 0.320), (0.0, 0.0, 0.502), parent=b_pelvis, use_connect=True)
    b_head = _make_bone(eb, "Head", (0.0, 0.0, 0.502), (0.0, 0.0, 0.915), parent=b_torso, use_connect=True)

    hand_bones = {}
    for tag, side in (("L", -1.0), ("R", 1.0)):
        hand_bones[tag] = _make_bone(
            eb, f"Hand_{tag}",
            (side * HAND_POS_X, HAND_POS_Y, HAND_POS_Z),
            (side * HAND_POS_X, HAND_POS_Y + 0.08, HAND_POS_Z),
            parent=b_torso, use_connect=False, roll_axis=Vector((0.0, 0.0, 1.0)),
        )

    shin_bones, foot_bones = {}, {}
    for tag, side in (("L", -1.0), ("R", 1.0)):
        cx = side * LEG_X
        b_th = _make_bone(eb, f"Thigh_{tag}", (cx, HIP_POS_Y, HIP_POS_Z), (cx, KNEE_POS_Y, KNEE_POS_Z), parent=b_pelvis)
        b_sh = _make_bone(eb, f"Shin_{tag}", (cx, KNEE_POS_Y, KNEE_POS_Z), (cx, ANKLE_POS_Y, ANKLE_POS_Z), parent=b_th, use_connect=True)
        b_ft = _make_bone(eb, f"Foot_{tag}", (cx, ANKLE_POS_Y, ANKLE_POS_Z), (cx, CLEAT_Y_FRONT - 0.015, 0.022), parent=b_sh, use_connect=True, roll_axis=Vector((0.0, 0.0, 1.0)))
        shin_bones[tag] = b_sh
        foot_bones[tag] = b_ft

    # 8 bones de Socket — TODOS apontam exatamente para +Z com roll (0,-1,0)
    # para que o glTF exporte rotação Identity em BoneAttachment3D no Godot 4!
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
    for sname, s_parent in socket_parents.items():
        pos = SOCKETS[sname]
        _make_bone(eb, sname, pos, pos + Vector((0.0, 0.0, 0.08)), parent=s_parent, use_connect=False, roll_axis=Vector((0.0, -1.0, 0.0)))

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


def bind_shorts_weighted(shorts_obj, arm_obj):
    shorts_obj.parent = arm_obj
    vg_pel = shorts_obj.vertex_groups.new(name="Pelvis")
    vg_l = shorts_obj.vertex_groups.new(name="Thigh_L")
    vg_r = shorts_obj.vertex_groups.new(name="Thigh_R")
    for v in shorts_obj.data.vertices:
        if v.co.z >= 0.285:
            vg_pel.add([v.index], 1.0, 'REPLACE')
        else:
            t_leg = max(0.0, min(1.0, (0.285 - v.co.z) / (0.285 - SHORTS_Z_LEG_BOTTOM)))
            w_leg = 0.25 + 0.70 * t_leg
            vg_pel.add([v.index], 1.0 - w_leg, 'REPLACE')
            (vg_l if v.co.x < 0.0 else vg_r).add([v.index], w_leg, 'REPLACE')
    mod = shorts_obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj


def _build_base_head_and_face(col, mats):
    bm_h = bmesh.new()
    bmesh.ops.create_uvsphere(bm_h, u_segments=32, v_segments=20, radius=1.0)
    for v in bm_h.verts:
        cb = 1.0 + 0.04 * math.exp(-((v.co.z + 0.20) / 0.35) ** 2)
        v.co = Vector((
            v.co.x * HEAD_RADII.x * cb + HEAD_CENTER.x,
            v.co.y * HEAD_RADII.y * cb + HEAD_CENTER.y,
            v.co.z * HEAD_RADII.z + HEAD_CENTER.z,
        ))
    head = finalize_bmesh(bm_h, "Head", col, mats["MAT_Skin"])

    ears = []
    for tag, side in (("L", -1.0), ("R", 1.0)):
        bm_e = bmesh.new()
        _add_ellipsoid(bm_e, (side * 0.214, -0.012, HEAD_CENTER.z - 0.025), (0.032, 0.042, 0.052),
                       rot_euler=(0.0, 0.0, math.radians(-12.0 * side)), u_segs=16, v_segs=12)
        ears.append(finalize_bmesh(bm_e, f"Ear_{tag}", col, mats["MAT_Skin"]))

    # Face_Decal com offset exato de 0.003m e UV quadrada 0..1 sem espelhamento
    bm_f = bmesh.new()
    uv_f = bm_f.loops.layers.uv.new("UVMap")
    nu, nv = 14, 12
    az_max, el_min, el_max = math.radians(44.0), math.radians(-28.0), math.radians(17.0)
    grid = []
    for j in range(nv + 1):
        vf = j / nv
        el = el_min + (el_max - el_min) * vf
        row = []
        for i in range(nu + 1):
            uf = i / nu
            az = az_max - 2.0 * az_max * uf  # Olhando de +Y: u=0 em +X, u=1 em -X
            pt, _ = head_cheek_point(az, el, 0.003)
            row.append((bm_f.verts.new(pt), uf, vf))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            v00, u00, w00 = grid[j][i]
            v10, u10, w10 = grid[j][i + 1]
            v11, u11, w11 = grid[j + 1][i + 1]
            v01, u01, w01 = grid[j + 1][i]
            f = bm_f.faces.new((v00, v01, v11, v10))
            for lp, uv in zip(f.loops, ((u00, w00), (u01, w01), (u11, w11), (u10, w10))):
                lp[uv_f].uv = uv
    face_decal = finalize_bmesh(bm_f, "Face_Decal", col, mats["MAT_Face"], weld_dist=0.0, recalc_normals=False)
    return head, ears[0], ears[1], face_decal


def _build_number_patch(name, is_front, col, mat_number):
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    nu, nv = 8, 8
    t_min, t_max = 0.22, 0.72
    ang_half = math.radians(31.0)
    offset = 0.0060
    grid = []
    for j in range(nv + 1):
        vf = j / nv
        rx, ry, z = _torso_profile(t_min + (t_max - t_min) * vf)
        row = []
        for i in range(nu + 1):
            uf = i / nu
            az = (ang_half - 2.0 * ang_half * uf) if is_front else (-ang_half + 2.0 * ang_half * uf)
            cx = math.sin(az)
            cy = math.cos(az) if is_front else -math.cos(az)
            n = Vector((cx / rx, cy / ry, 0.0)).normalized()
            row.append((bm.verts.new(Vector((rx * cx, ry * cy, z)) + n * offset), uf, vf))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            v00, u00, w00 = grid[j][i]
            v10, u10, w10 = grid[j][i + 1]
            v11, u11, w11 = grid[j + 1][i + 1]
            v01, u01, w01 = grid[j + 1][i]
            f = bm.faces.new((v00, v01, v11, v10))
            for lp, uv in zip(f.loops, ((u00, w00), (u01, w01), (u11, w11), (u10, w10))):
                lp[uv_l].uv = uv
    return finalize_bmesh(bm, name, col, mat_number, weld_dist=0.0, recalc_normals=False)


def _build_base_lower_body(col, mats):
    # Calção com duas pernas curtas bem separadas
    bm_s = bmesh.new()
    segs = 24
    p_rings = []
    for z, rx, ry in ((0.264, 0.128, 0.100), (0.292, 0.132, 0.103), (0.320, 0.126, 0.098), (0.326, 0.114, 0.090)):
        p_rings.append([bm_s.verts.new(Vector((rx * math.cos(2 * math.pi * s / segs), ry * math.sin(2 * math.pi * s / segs), z))) for s in range(segs)])
    for k in range(len(p_rings) - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            bm_s.faces.new((p_rings[k][s], p_rings[k][sn], p_rings[k + 1][sn], p_rings[k + 1][s]))
    bm_s.faces.new(list(reversed(p_rings[0])))
    bm_s.faces.new(p_rings[-1])

    lsegs = 18
    for side in (-1.0, 1.0):
        cx = side * LEG_X
        rings = []
        for z, rx, ry, dy in (
            (SHORTS_Z_LEG_BOTTOM + 0.004, 0.056, 0.060, 0.002),
            (SHORTS_Z_LEG_BOTTOM,         0.062, 0.066, 0.002),
            (0.246,                       0.066, 0.070, 0.001),
            (0.284,                       0.064, 0.072, 0.000),
            (0.302,                       0.056, 0.064, 0.000),
        ):
            rings.append([bm_s.verts.new(Vector((cx + rx * math.cos(2 * math.pi * s / lsegs), dy + ry * math.sin(2 * math.pi * s / lsegs), z))) for s in range(lsegs)])
        for k in range(len(rings) - 1):
            for s in range(lsegs):
                sn = (s + 1) % lsegs
                bm_s.faces.new((rings[k][s], rings[k][sn], rings[k + 1][sn], rings[k + 1][s]))
        bm_s.faces.new(list(reversed(rings[0])))
        bm_s.faces.new(rings[-1])
    shorts = finalize_bmesh(bm_s, "Shorts", col, mats["MAT_Shorts"])

    legs, socks = [], []
    for tag, side in (("L", -1.0), ("R", 1.0)):
        cx = side * LEG_X
        bm_l = bmesh.new()
        _add_tube_between(bm_l, (cx, KNEE_POS_Y, KNEE_POS_Z - 0.008), (cx, HIP_POS_Y, HIP_POS_Z + 0.006), 0.043, 0.050, segs=18, rings=5, bulge=0.002)
        legs.append(finalize_bmesh(bm_l, f"Leg_{tag}", col, mats["MAT_Skin"]))

        bm_sk = bmesh.new()
        _add_tube_between(bm_sk, (cx, ANKLE_POS_Y, ANKLE_POS_Z - 0.004), (cx, KNEE_POS_Y, KNEE_POS_Z - 0.002), 0.040, 0.046, segs=18, rings=6, bulge=0.002)
        _add_tube_between(bm_sk, (cx, KNEE_POS_Y - 0.002, KNEE_POS_Z - 0.024), (cx, KNEE_POS_Y, KNEE_POS_Z + 0.002), 0.049, 0.049, segs=18, rings=2, bulge=0.002)
        socks.append(finalize_bmesh(bm_sk, f"Sock_{tag}", col, mats[f"MAT_Sock_{tag}"]))

    return shorts, legs[0], legs[1], socks[0], socks[1]


def build_base_rig(mats=None):
    """Constrói somente a coleção 00_BaseRig + animações NLA (permite validar a base isolada)."""
    if mats is None:
        clear_scene()
        mats = create_materials()

    col_base = ensure_collection("00_BaseRig")
    arm_obj = build_armature(col_base)

    head, ear_l, ear_r, face_decal = _build_base_head_and_face(col_base, mats)
    num_front = _build_number_patch("Number_Front", True, col_base, mats["MAT_Number"])
    num_back = _build_number_patch("Number_Back", False, col_base, mats["MAT_Number"])
    shorts, leg_l, leg_r, sock_l, sock_r = _build_base_lower_body(col_base, mats)

    for o in (head, ear_l, ear_r, face_decal):
        bind_rigid(o, arm_obj, "Head")
    for o in (num_front, num_back):
        bind_rigid(o, arm_obj, "Torso")
    bind_shorts_weighted(shorts, arm_obj)
    bind_rigid(leg_l, arm_obj, "Thigh_L")
    bind_rigid(leg_r, arm_obj, "Thigh_R")
    bind_rigid(sock_l, arm_obj, "Shin_L")
    bind_rigid(sock_r, arm_obj, "Shin_R")

    build_all_animations(arm_obj)
    return arm_obj, mats


# =============================================================================
# 5. CATEGORIA B — 01_TorsoStyles (Socket_Torso -> pasta torso/)
# =============================================================================

def _build_torso_bean_bm(bm, uv_layer, segs=28, profile_ts=(0.0, 0.04, 0.14, 0.28, 0.44, 0.60, 0.74, 0.86, 0.94, 1.0)):
    """Cápsula 'feijão' com UV cilíndrica/frontal limpa (U: 0..1, V: 0..1)."""
    rings = []
    for idx, t in enumerate(profile_ts):
        rx, ry, z = _torso_profile(t)
        if idx == 0:
            rx *= 0.88
            ry *= 0.88
            z += 0.004
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            # Começa em -Y (costas) e varre em volta para que frente (+Y) fique em U=0.5
            x = rx * math.sin(ang)
            y = -ry * math.cos(ang)
            ring.append((bm.verts.new(Vector((x, y, z))), s / segs, t))
        rings.append(ring)

    for r_idx in range(len(rings) - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            v00, u0, t0 = rings[r_idx][s]
            v10, u1, _ = rings[r_idx][sn]
            v11, _, t1 = rings[r_idx + 1][sn]
            v01, _, _ = rings[r_idx + 1][s]
            u1_fix = 1.0 if sn == 0 else u1
            f = bm.faces.new((v00, v10, v11, v01))
            for lp, uv in zip(f.loops, ((u0, t0), (u1_fix, t0), (u1_fix, t1), (u0, t1))):
                lp[uv_layer].uv = uv
    fb = bm.faces.new([v for v, _, _ in reversed(rings[0])])
    ft = bm.faces.new([v for v, _, _ in rings[-1]])
    for lp in fb.loops:
        lp[uv_layer].uv = (0.5, 0.0)
    for lp in ft.loops:
        lp[uv_layer].uv = (0.5, 1.0)


def _add_collar_ring(bm, uv_layer, r_x=0.095, r_y=0.080, z_base=0.494, thick=0.008, segs=24):
    c_rings = []
    for rad_s, dz in ((0.98, -0.002), (1.06, thick), (0.98, thick * 2.0), (0.88, thick)):
        c_rings.append([
            bm.verts.new(Vector((r_x * rad_s * math.cos(2 * math.pi * s / segs), r_y * rad_s * math.sin(2 * math.pi * s / segs), z_base + dz)))
            for s in range(segs)
        ])
    for k in range(4):
        r0, r1 = c_rings[k], c_rings[(k + 1) % 4]
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            for lp in f.loops:
                lp[uv_layer].uv = (s / segs, 1.0)


def build_torso_short_sleeve(col, mats):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_bean_bm(bm, uv)
    for side in (-1.0, 1.0):
        _add_ellipsoid(bm, (side * 0.132, 0.002, 0.450), (0.040, 0.056, 0.044), rot_euler=(0.0, math.radians(24.0 * side), 0.0), u_segs=14, v_segs=10, uv_layer=uv, uv_v_mode="z_norm")
    before = set(bm.faces)
    _add_collar_ring(bm, uv)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_short_sleeve", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"])


def build_torso_long_sleeve(col, mats):
    """Camisa manga longa estilo goleiro #1 (tronco limão, mangas/gola verdes)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_bean_bm(bm, uv)
    before = set(bm.faces)
    _add_collar_ring(bm, uv, thick=0.009)
    for side in (-1.0, 1.0):
        p_shoulder = Vector((side * 0.106, 0.005, 0.464))
        p_wrist = Vector((side * 0.178, 0.036, 0.398))
        _add_tube_between(bm, p_shoulder, p_wrist, 0.046, 0.034, segs=16, rings=5, bulge=0.004, uv_layer=uv, v0=0.8, v1=0.2)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_long_sleeve", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"])


def build_torso_collar_polo(col, mats):
    """Camisa com gola polo dobrada e peitilho frontal em MAT_Collar."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_bean_bm(bm, uv)
    for side in (-1.0, 1.0):
        _add_ellipsoid(bm, (side * 0.130, 0.002, 0.450), (0.038, 0.054, 0.042), rot_euler=(0.0, math.radians(22.0 * side), 0.0), u_segs=14, v_segs=10, uv_layer=uv, uv_v_mode="z_norm")
    before = set(bm.faces)
    _add_collar_ring(bm, uv, r_x=0.100, r_y=0.086, z_base=0.492, thick=0.011)
    for side in (-1.0, 1.0):
        _add_rounded_box(bm, (side * 0.048, 0.072, 0.496), (0.036, 0.018, 0.014), rot_euler=(math.radians(26.0), math.radians(-18.0 * side), math.radians(-22.0 * side)), bevel_offset=0.004, uv_layer=uv, v_val=1.0)
    _add_rounded_box(bm, (0.0, 0.098, 0.464), (0.016, 0.008, 0.032), rot_euler=(math.radians(-6.0), 0.0, 0.0), bevel_offset=0.003, uv_layer=uv, v_val=0.8)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_collar_polo", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"])


def build_torso_sleeveless(col, mats):
    """Regata / colete tático sem mangas com acabamento contrastante."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    _build_torso_bean_bm(bm, uv)
    before = set(bm.faces)
    _add_collar_ring(bm, uv, r_x=0.098, r_y=0.082, z_base=0.495, thick=0.007)
    for side in (-1.0, 1.0):
        _add_ellipsoid(bm, (side * 0.118, 0.0, 0.450), (0.010, 0.052, 0.048), uv_layer=uv, uv_v_mode="z_norm")
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "torso_sleeveless", col, "Socket_Torso", mats["MAT_Jersey"], secondary_mat=mats["MAT_Collar"])


TORSO_BUILDERS = [
    build_torso_short_sleeve,
    build_torso_long_sleeve,
    build_torso_collar_polo,
    build_torso_sleeveless,
]


# =============================================================================
# 6. CATEGORIA C — 02_Hair (12 estilos em Socket_Head, UV V=0 raiz -> V=1 ponta)
# =============================================================================

def _hair_limit_default(az):
    a = abs(az)
    if a < math.radians(48.0):
        return math.radians(17.0)
    if a < math.radians(96.0):
        t = (a - math.radians(48.0)) / math.radians(48.0)
        return math.radians(17.0) * (1.0 - t) + math.radians(-16.0) * t
    return math.radians(-24.0)


def _hair_limit_fringe(az):
    a = abs(az)
    if a < math.radians(48.0):
        wave = math.cos(az * 4.5) * 0.5 + 0.5
        return math.radians(16.0 - 2.6 * wave)
    if a < math.radians(96.0):
        t = (a - math.radians(48.0)) / math.radians(48.0)
        return math.radians(16.0) * (1.0 - t) + math.radians(-16.0) * t
    return math.radians(-24.0)


def _add_scalp_shell(bm, uv_layer, az_steps=38, el_steps=12, thickness=0.014, base_offset=0.002, el_limit_fn=_hair_limit_default):
    in_g, out_g = [], []
    el_top = math.radians(87.0)
    for j in range(el_steps + 1):
        vf = j / el_steps
        ri, ro = [], []
        for i in range(az_steps):
            az = -math.pi + 2.0 * math.pi * (i / az_steps)
            el = el_limit_fn(az) + (el_top - el_limit_fn(az)) * vf
            p_in, n = head_surface_point(az, el, base_offset)
            puff = thickness * (0.68 + 0.48 * math.sin(math.pi * min(1.0, vf * 0.92 + 0.08)))
            ri.append((bm.verts.new(p_in), i / az_steps, vf))
            ro.append((bm.verts.new(p_in + n * puff), i / az_steps, vf))
        in_g.append(ri)
        out_g.append(ro)
    for j in range(el_steps):
        for i in range(az_steps):
            inext = (i + 1) % az_steps
            vo00, u0, v0 = out_g[j][i]
            vo10, u1, _ = out_g[j][inext]
            vo11, _, v1 = out_g[j + 1][inext]
            vo01, _, _ = out_g[j + 1][i]
            uf1 = 1.0 if inext == 0 else u1
            fo = bm.faces.new((vo00, vo10, vo11, vo01))
            for lp, uv in zip(fo.loops, ((u0, v0), (uf1, v0), (uf1, v1), (u0, v1))):
                lp[uv_layer].uv = uv
            fi = bm.faces.new((in_g[j][i][0], in_g[j + 1][i][0], in_g[j + 1][inext][0], in_g[j][inext][0]))
            for lp, uv in zip(fi.loops, ((u0, v0), (u0, v1), (uf1, v1), (uf1, v0))):
                lp[uv_layer].uv = uv
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        vo0, u0, _ = out_g[0][i]
        vo1, u1, _ = out_g[0][inext]
        uf1 = 1.0 if inext == 0 else u1
        f = bm.faces.new((vo0, in_g[0][i][0], in_g[0][inext][0], vo1))
        for lp, uv in zip(f.loops, ((u0, 0.0), (u0, 0.0), (uf1, 0.0), (uf1, 0.0))):
            lp[uv_layer].uv = uv
    p_to, _ = head_surface_point(0.0, math.pi * 0.5, base_offset + thickness * 0.88)
    p_ti, _ = head_surface_point(0.0, math.pi * 0.5, base_offset)
    vto, vti = bm.verts.new(p_to), bm.verts.new(p_ti)
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        vo0, u0, _ = out_g[-1][i]
        vo1, u1, _ = out_g[-1][inext]
        uf1 = 1.0 if inext == 0 else u1
        fo = bm.faces.new((vo0, vo1, vto))
        for lp, uv in zip(fo.loops, ((u0, 1.0), (uf1, 1.0), (0.5, 1.0))):
            lp[uv_layer].uv = uv
        fi = bm.faces.new((in_g[-1][inext][0], in_g[-1][i][0], vti))
        for lp, uv in zip(fi.loops, ((uf1, 1.0), (u0, 1.0), (0.5, 1.0))):
            lp[uv_layer].uv = uv


def _add_spike(bm, uv_layer, az_deg, el_deg, wx, wz, length, tilt=Vector((0, 0, 0))):
    base_pt, n = head_surface_point(math.radians(az_deg), math.radians(el_deg), 0.006)
    fwd = (n + tilt).normalized()
    up_ref = Vector((0.0, 0.0, 1.0)) if abs(fwd.z) < 0.92 else Vector((0.0, -1.0, 0.0))
    right = fwd.cross(up_ref).normalized()
    up = right.cross(fwd).normalized()
    segs = 6
    rings = []
    for fl, fr, vv in ((0.0, 1.0, 0.0), (0.35, 0.84, 0.36), (0.72, 0.48, 0.72), (1.0, 0.09, 1.0)):
        c = base_pt + fwd * (length * fl)
        rings.append([(bm.verts.new(c + right * (math.cos(2 * math.pi * s / segs) * wx * fr) + up * (math.sin(2 * math.pi * s / segs) * wz * fr)), s / segs, vv) for s in range(segs)])
    for k in range(len(rings) - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            v00, u0, v0 = rings[k][s]
            v10, u1, _ = rings[k][sn]
            v11, _, v1 = rings[k + 1][sn]
            v01, _, _ = rings[k + 1][s]
            uf1 = 1.0 if sn == 0 else u1
            f = bm.faces.new((v00, v10, v11, v01))
            for lp, uv in zip(f.loops, ((u0, v0), (uf1, v0), (uf1, v1), (u0, v1))):
                lp[uv_layer].uv = uv
    tip = bm.verts.new(base_pt + fwd * (length * 1.03))
    for s in range(segs):
        sn = (s + 1) % segs
        f = bm.faces.new((rings[-1][s][0], rings[-1][sn][0], tip))
        for lp in f.loops:
            lp[uv_layer].uv = (0.5, 1.0)
    fb = bm.faces.new([v for v, _, _ in reversed(rings[0])])
    for lp in fb.loops:
        lp[uv_layer].uv = (0.5, 0.0)


def build_hair_fringe(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=44, el_steps=14, thickness=0.015, base_offset=0.002, el_limit_fn=_hair_limit_fringe)
    return finalize_modular_bmesh(bm, "hair_fringe", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_spiky(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=34, el_steps=12, thickness=0.015, base_offset=0.002)
    for args in (
        (0, 74, 0.056, 0.050, 0.125, Vector((0, -0.10, 0.50))),
        (-28, 62, 0.054, 0.048, 0.118, Vector((-0.14, -0.02, 0.45))),
        (28, 62, 0.054, 0.048, 0.118, Vector((0.14, -0.02, 0.45))),
        (-56, 48, 0.050, 0.044, 0.104, Vector((-0.24, -0.06, 0.35))),
        (56, 48, 0.050, 0.044, 0.104, Vector((0.24, -0.06, 0.35))),
        (-20, 40, 0.048, 0.040, 0.100, Vector((-0.08, 0.08, 0.62))),
        (20, 40, 0.048, 0.040, 0.100, Vector((0.08, 0.08, 0.62))),
        (0, 48, 0.052, 0.044, 0.112, Vector((0, 0.04, 0.66))),
        (-100, 32, 0.048, 0.040, 0.092, Vector((-0.20, -0.22, 0.28))),
        (100, 32, 0.048, 0.040, 0.092, Vector((0.20, -0.22, 0.28))),
        (180, 46, 0.054, 0.044, 0.102, Vector((0, -0.30, 0.34))),
        (180, 14, 0.050, 0.040, 0.086, Vector((0, -0.30, 0.08))),
    ):
        _add_spike(bm, uv, *args)
    return finalize_modular_bmesh(bm, "hair_spiky", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_afro_curly(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=30, el_steps=10, thickness=0.014, base_offset=0.002)
    for el_d, count, rad, az0, az1 in (
        (82, 1, 0.064, 0, 0),
        (60, 8, 0.056, -180, 135),
        (36, 12, 0.052, -180, 150),
        (14, 9, 0.044, 64, 296),
        (-8, 7, 0.042, 82, 278),
    ):
        for k in range(count):
            az_d = 0.0 if count == 1 else az0 + (az1 - az0) * (k / (count - 1))
            p, n = head_surface_point(math.radians(az_d), math.radians(el_d), rad * 0.26)
            _add_ellipsoid(bm, p, (rad, rad, rad), u_segs=12, v_segs=8, uv_layer=uv, uv_v_mode="radial", ref_origin=p - n * rad, ref_normal=n)
    return finalize_modular_bmesh(bm, "hair_afro_curly", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_mohawk(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=30, el_steps=10, thickness=0.008, base_offset=0.002)
    for el_d, length, wz, tilt_y in (
        (28, 0.088, 0.036, 0.25),
        (46, 0.118, 0.040, 0.10),
        (66, 0.128, 0.042, -0.05),
        (86, 0.122, 0.042, -0.22),
        (108, 0.108, 0.040, -0.35),
        (128, 0.092, 0.038, -0.45),
        (148, 0.072, 0.034, -0.50),
    ):
        az = 0.0 if el_d <= 90 else math.pi
        el = math.radians(el_d if el_d <= 90 else 180.0 - el_d)
        _add_spike(bm, uv, math.degrees(az), math.degrees(el), 0.038, wz, length, Vector((0, tilt_y, 0.22)))
    return finalize_modular_bmesh(bm, "hair_mohawk", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_pompadour(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=34, el_steps=12, thickness=0.015, base_offset=0.002)
    # Topete alto estilizado projetado suavemente para frente e cima
    _add_ellipsoid(bm, (0.0, 0.078, HEAD_CENTER.z + 0.228), (0.115, 0.126, 0.074), rot_euler=(math.radians(-22.0), 0.0, 0.0), u_segs=20, v_segs=12, uv_layer=uv, uv_v_mode="z_norm")
    _add_ellipsoid(bm, (0.0, 0.132, HEAD_CENTER.z + 0.214), (0.090, 0.076, 0.056), rot_euler=(math.radians(-10.0), 0.0, 0.0), u_segs=18, v_segs=10, uv_layer=uv, uv_v_mode="z_norm")
    _add_ellipsoid(bm, (0.0, -0.025, HEAD_CENTER.z + 0.214), (0.112, 0.110, 0.052), u_segs=16, v_segs=10, uv_layer=uv, uv_v_mode="z_norm")
    return finalize_modular_bmesh(bm, "hair_pompadour", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_ponytail(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=36, el_steps=12, thickness=0.015, base_offset=0.002)
    p0, _ = head_surface_point(math.pi, math.radians(16.0), 0.012)
    p1 = p0 + Vector((0.0, -0.075, -0.012))
    p2 = p1 + Vector((0.0, -0.058, -0.095))
    _add_tube_between(bm, p0, p1, 0.036, 0.056, segs=14, rings=4, uv_layer=uv, v0=0.0, v1=0.5)
    _add_tube_between(bm, p1, p2, 0.056, 0.022, segs=14, rings=5, bulge=0.010, uv_layer=uv, v0=0.5, v1=1.0)
    return finalize_modular_bmesh(bm, "hair_ponytail", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_topknot(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=34, el_steps=12, thickness=0.014, base_offset=0.002)
    base_pt, _ = head_surface_point(math.pi, math.radians(74.0), 0.010)
    _add_tube_between(bm, base_pt, base_pt + Vector((0.0, -0.018, 0.048)), 0.040, 0.032, segs=14, rings=3, uv_layer=uv, v0=0.1, v1=0.45)
    _add_ellipsoid(bm, base_pt + Vector((0.0, -0.022, 0.078)), (0.068, 0.068, 0.054), u_segs=18, v_segs=12, uv_layer=uv, uv_v_mode="z_norm")
    return finalize_modular_bmesh(bm, "hair_topknot", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_buzz(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=36, el_steps=12, thickness=0.007, base_offset=0.002)
    return finalize_modular_bmesh(bm, "hair_buzz", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_parted_mid(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=38, el_steps=12, thickness=0.017, base_offset=0.002)
    # Duas cortinas laterais médias com repartição limpa acima dos olhos
    for side in (-1.0, 1.0):
        _add_ellipsoid(bm, (side * 0.118, 0.105, HEAD_CENTER.z + 0.125), (0.095, 0.068, 0.076),
                       rot_euler=(math.radians(14.0), math.radians(-26.0 * side), math.radians(-24.0 * side)),
                       u_segs=16, v_segs=10, uv_layer=uv, uv_v_mode="z_norm")
        _add_ellipsoid(bm, (side * 0.212, 0.010, HEAD_CENTER.z + 0.032), (0.046, 0.088, 0.088),
                       rot_euler=(0.0, math.radians(-10.0 * side), 0.0),
                       u_segs=14, v_segs=10, uv_layer=uv, uv_v_mode="z_norm")
    return finalize_modular_bmesh(bm, "hair_parted_mid", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_twin_buns(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=34, el_steps=12, thickness=0.015, base_offset=0.002)
    for side in (-1.0, 1.0):
        p, n = head_surface_point(math.radians(52.0 * side), math.radians(56.0), 0.056)
        _add_ellipsoid(bm, p, (0.072, 0.068, 0.072), u_segs=16, v_segs=10, uv_layer=uv, uv_v_mode="radial", ref_origin=p - n * 0.072, ref_normal=n)
    return finalize_modular_bmesh(bm, "hair_twin_buns", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_dreads_block(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=32, el_steps=10, thickness=0.016, base_offset=0.002)
    for az_deg in (-165, -142, -120, -96, 96, 120, 142, 165, 180):
        az = math.radians(az_deg)
        p0, n = head_surface_point(az, math.radians(16.0), 0.014)
        p1 = p0 + Vector((n.x * 0.025, n.y * 0.025, -0.155))
        _add_tube_between(bm, p0, p1, 0.030, 0.024, segs=8, rings=4, uv_layer=uv, v0=0.0, v1=1.0)
    for az_deg in (-148, -110, 110, 148, 180):
        az = math.radians(az_deg)
        p0, n = head_surface_point(az, math.radians(48.0), 0.014)
        p1 = p0 + Vector((n.x * 0.048, n.y * 0.048, -0.130))
        _add_tube_between(bm, p0, p1, 0.028, 0.022, segs=8, rings=4, uv_layer=uv, v0=0.0, v1=1.0)
    return finalize_modular_bmesh(bm, "hair_dreads_block", col, "Socket_Head", mats["MAT_Hair"])


def build_hair_swept_back(col, mats):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    _add_scalp_shell(bm, uv, az_steps=36, el_steps=12, thickness=0.016, base_offset=0.002)
    _add_ellipsoid(bm, (0.0, -0.028, HEAD_CENTER.z + 0.195), (0.148, 0.172, 0.064), rot_euler=(math.radians(16.0), 0.0, 0.0), u_segs=20, v_segs=12, uv_layer=uv, uv_v_mode="z_norm")
    _add_ellipsoid(bm, (0.0, -0.142, HEAD_CENTER.z + 0.132), (0.125, 0.095, 0.056), rot_euler=(math.radians(32.0), 0.0, 0.0), u_segs=16, v_segs=10, uv_layer=uv, uv_v_mode="z_norm")
    return finalize_modular_bmesh(bm, "hair_swept_back", col, "Socket_Head", mats["MAT_Hair"])


HAIR_BUILDERS = [
    build_hair_fringe,
    build_hair_spiky,
    build_hair_afro_curly,
    build_hair_mohawk,
    build_hair_pompadour,
    build_hair_ponytail,
    build_hair_topknot,
    build_hair_buzz,
    build_hair_parted_mid,
    build_hair_twin_buns,
    build_hair_dreads_block,
    build_hair_swept_back,
]


# =============================================================================
# 7. CATEGORIA D — 03_HeadAcc (7 acessórios em Socket_Head, acima dos olhos)
# =============================================================================

def _add_head_band_mesh(bm, el_bot_deg, el_top_deg, in_off, out_off, segs=44):
    rings = []
    for el_d, off in ((el_bot_deg, in_off), (el_bot_deg, out_off), (el_top_deg, out_off), (el_top_deg, in_off)):
        el = math.radians(el_d)
        rings.append([bm.verts.new(head_surface_point(2 * math.pi * i / segs, el, off)[0]) for i in range(segs)])
    for k in range(4):
        r0, r1 = rings[k], rings[(k + 1) % 4]
        for i in range(segs):
            inext = (i + 1) % segs
            bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))


def _add_cap_dome_and_brim(bm, brim_az_center=0.0, el_min_deg=19.5, in_off=0.018, out_off=0.044, brim_len=0.112, brim_pitch=-0.12):
    az_steps, el_steps = 40, 10
    el_min, el_max = math.radians(el_min_deg), math.radians(88.0)
    in_g, out_g = [], []
    for j in range(el_steps + 1):
        el = el_min + (el_max - el_min) * (j / el_steps)
        ri, ro = [], []
        for i in range(az_steps):
            az = 2.0 * math.pi * i / az_steps
            ri.append(bm.verts.new(head_surface_point(az, el, in_off)[0]))
            ro.append(bm.verts.new(head_surface_point(az, el, out_off)[0]))
        in_g.append(ri)
        out_g.append(ro)
    for j in range(el_steps):
        for i in range(az_steps):
            inext = (i + 1) % az_steps
            bm.faces.new((out_g[j][i], out_g[j][inext], out_g[j + 1][inext], out_g[j + 1][i]))
            bm.faces.new((in_g[j][i], in_g[j + 1][i], in_g[j + 1][inext], in_g[j][inext]))
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        bm.faces.new((out_g[0][i], in_g[0][i], in_g[0][inext], out_g[0][inext]))
    vto = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, out_off)[0])
    vti = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, in_off)[0])
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        bm.faces.new((out_g[-1][i], out_g[-1][inext], vto))
        bm.faces.new((in_g[-1][inext], in_g[-1][i], vti))

    # Aba curva
    bu, bv = 16, 6
    b_top, b_bot = [], []
    for j in range(bv + 1):
        vt = j / bv
        rt, rb = [], []
        for i in range(bu + 1):
            ut = i / bu
            az = brim_az_center + (ut - 0.5) * math.radians(92.0)
            base_pt, _ = head_surface_point(az, el_min + math.radians(2.0), out_off - 0.004)
            proj = Vector((math.sin(az) * 0.30, math.cos(az), brim_pitch)).normalized() * (brim_len * vt)
            arch_z = -0.013 * ((ut - 0.5) * 2.0) ** 2 * vt
            p = base_pt + proj + Vector((0.0, 0.0, arch_z))
            rt.append(bm.verts.new(p + Vector((0.0, 0.0, 0.007))))
            rb.append(bm.verts.new(p - Vector((0.0, 0.0, 0.007))))
        b_top.append(rt)
        b_bot.append(rb)
    for j in range(bv):
        for i in range(bu):
            bm.faces.new((b_top[j][i], b_top[j][i + 1], b_top[j + 1][i + 1], b_top[j + 1][i]))
            bm.faces.new((b_bot[j][i], b_bot[j + 1][i], b_bot[j + 1][i + 1], b_bot[j][i + 1]))
    for i in range(bu):
        bm.faces.new((b_top[-1][i], b_bot[-1][i], b_bot[-1][i + 1], b_top[-1][i + 1]))
    for j in range(bv):
        bm.faces.new((b_top[j][0], b_top[j + 1][0], b_bot[j + 1][0], b_bot[j][0]))
        bm.faces.new((b_top[j][-1], b_bot[j][-1], b_bot[j + 1][-1], b_top[j + 1][-1]))


def _add_rear_knot(bm, el_deg=22.0, offset=0.046):
    kp, _ = head_surface_point(math.pi, math.radians(el_deg), offset)
    _add_ellipsoid(bm, kp, (0.028, 0.022, 0.022), u_segs=12, v_segs=10)
    _add_ellipsoid(bm, kp + Vector((0.032, -0.026, -0.032)), (0.017, 0.011, 0.046), rot_euler=(math.radians(-26.0), math.radians(-38.0), 0.0), u_segs=12, v_segs=10)
    _add_ellipsoid(bm, kp + Vector((-0.032, -0.026, -0.030)), (0.017, 0.011, 0.042), rot_euler=(math.radians(-24.0), math.radians(36.0), 0.0), u_segs=12, v_segs=10)


def build_acc_headband_clean(col, mats):
    bm = bmesh.new()
    _add_head_band_mesh(bm, 16.5, 30.0, 0.015, 0.040)
    return finalize_modular_bmesh(bm, "acc_headband_clean", col, "Socket_Head", mats["MAT_Acc_Primary"])


def build_acc_headband_knot(col, mats):
    bm = bmesh.new()
    _add_head_band_mesh(bm, 16.5, 30.0, 0.015, 0.040)
    before = set(bm.faces)
    _add_rear_knot(bm)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_headband_knot", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"])


def build_acc_cap_forward(col, mats):
    bm = bmesh.new()
    _add_cap_dome_and_brim(bm, brim_az_center=0.0, brim_len=0.114, brim_pitch=-0.10)
    before = set(bm.faces)
    _add_ellipsoid(bm, head_surface_point(0.0, math.pi * 0.5, 0.052)[0], (0.022, 0.022, 0.011), u_segs=12, v_segs=8)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_cap_forward", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"])


def build_acc_cap_backward(col, mats):
    """Boné virado para trás — assinatura do 3º personagem (goleiro verde #1)."""
    bm = bmesh.new()
    _add_cap_dome_and_brim(bm, brim_az_center=math.pi, brim_len=0.108, brim_pitch=-0.18)
    before = set(bm.faces)
    _add_ellipsoid(bm, head_surface_point(0.0, math.pi * 0.5, 0.052)[0], (0.022, 0.022, 0.011), u_segs=12, v_segs=8)
    _add_rounded_box(bm, head_surface_point(0.0, math.radians(22.0), 0.044)[0], (0.058, 0.010, 0.018), bevel_offset=0.003)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_cap_backward", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Collar"])


def build_acc_visor(col, mats):
    bm = bmesh.new()
    _add_head_band_mesh(bm, 16.5, 28.0, 0.016, 0.046)
    before = set(bm.faces)
    bu, bv = 18, 6
    b_top, b_bot = [], []
    for j in range(bv + 1):
        vt = j / bv
        rt, rb = [], []
        for i in range(bu + 1):
            ut = i / bu
            az = (ut - 0.5) * math.radians(98.0)
            base_pt, _ = head_surface_point(az, math.radians(19.0), 0.042)
            proj = Vector((math.sin(az) * 0.25, math.cos(az), -0.06)).normalized() * (0.105 * vt)
            arch_z = -0.014 * ((ut - 0.5) * 2.0) ** 2 * vt
            p = base_pt + proj + Vector((0.0, 0.0, arch_z))
            rt.append(bm.verts.new(p + Vector((0.0, 0.0, 0.007))))
            rb.append(bm.verts.new(p - Vector((0.0, 0.0, 0.007))))
        b_top.append(rt)
        b_bot.append(rb)
    for j in range(bv):
        for i in range(bu):
            bm.faces.new((b_top[j][i], b_top[j][i + 1], b_top[j + 1][i + 1], b_top[j + 1][i]))
            bm.faces.new((b_bot[j][i], b_bot[j + 1][i], b_bot[j + 1][i + 1], b_bot[j][i + 1]))
    for i in range(bu):
        bm.faces.new((b_top[-1][i], b_bot[-1][i], b_bot[-1][i + 1], b_top[-1][i + 1]))
    for j in range(bv):
        bm.faces.new((b_top[j][0], b_top[j + 1][0], b_bot[j + 1][0], b_bot[j][0]))
        bm.faces.new((b_top[j][-1], b_bot[j][-1], b_bot[j + 1][-1], b_top[j + 1][-1]))
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_visor", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"])


def build_acc_beanie(col, mats):
    bm = bmesh.new()
    az_steps, el_steps = 36, 10
    el_min, el_max = math.radians(20.0), math.radians(88.0)
    in_g, out_g = [], []
    for j in range(el_steps + 1):
        t = j / el_steps
        el = el_min + (el_max - el_min) * t
        ri, ro = [], []
        for i in range(az_steps):
            az = 2.0 * math.pi * i / az_steps
            ri.append(bm.verts.new(head_surface_point(az, el, 0.017)[0]))
            ro.append(bm.verts.new(head_surface_point(az, el, 0.042 + 0.010 * math.sin(math.pi * t))[0]))
        in_g.append(ri); out_g.append(ro)
    for j in range(el_steps):
        for i in range(az_steps):
            inext = (i + 1) % az_steps
            bm.faces.new((out_g[j][i], out_g[j][inext], out_g[j + 1][inext], out_g[j + 1][i]))
            bm.faces.new((in_g[j][i], in_g[j + 1][i], in_g[j + 1][inext], in_g[j][inext]))
    vto = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, 0.045)[0])
    vti = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, 0.017)[0])
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        bm.faces.new((out_g[-1][i], out_g[-1][inext], vto))
        bm.faces.new((in_g[-1][inext], in_g[-1][i], vti))
    before = set(bm.faces)
    _add_head_band_mesh(bm, 18.0, 30.0, 0.018, 0.056)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_beanie", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"])


def build_acc_bandana(col, mats):
    bm = bmesh.new()
    az_steps, el_steps = 36, 10
    el_min, el_max = math.radians(17.5), math.radians(88.0)
    in_g, out_g = [], []
    for j in range(el_steps + 1):
        el = el_min + (el_max - el_min) * (j / el_steps)
        ri, ro = [], []
        for i in range(az_steps):
            az = 2.0 * math.pi * i / az_steps
            ri.append(bm.verts.new(head_surface_point(az, el, 0.016)[0]))
            ro.append(bm.verts.new(head_surface_point(az, el, 0.036)[0]))
        in_g.append(ri); out_g.append(ro)
    for j in range(el_steps):
        for i in range(az_steps):
            inext = (i + 1) % az_steps
            bm.faces.new((out_g[j][i], out_g[j][inext], out_g[j + 1][inext], out_g[j + 1][i]))
            bm.faces.new((in_g[j][i], in_g[j + 1][i], in_g[j + 1][inext], in_g[j][inext]))
    vto = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, 0.038)[0])
    vti = bm.verts.new(head_surface_point(0.0, math.pi * 0.5, 0.016)[0])
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        bm.faces.new((out_g[-1][i], out_g[-1][inext], vto))
        bm.faces.new((in_g[-1][inext], in_g[-1][i], vti))
    before = set(bm.faces)
    _add_rear_knot(bm, el_deg=18.0, offset=0.044)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "acc_bandana", col, "Socket_Head", mats["MAT_Acc_Primary"], secondary_mat=mats["MAT_Acc_Secondary"])


HEAD_ACC_BUILDERS = [
    build_acc_headband_clean,
    build_acc_headband_knot,
    build_acc_cap_forward,
    build_acc_cap_backward,
    build_acc_visor,
    build_acc_beanie,
    build_acc_bandana,
]


# =============================================================================
# 8. CATEGORIA E — 04_FaceAcc (5 acessórios em Socket_Head)
# =============================================================================

def _add_face_tape(bm, az_deg, el_deg, roll_deg, half_w, half_h):
    center, n = head_cheek_point(math.radians(az_deg), math.radians(el_deg), 0.007)
    right = n.cross(Vector((0.0, 0.0, 1.0))).normalized()
    up = right.cross(n).normalized()
    rr = Matrix.Rotation(math.radians(roll_deg), 3, n)
    right, up = rr @ right, rr @ up
    temp = bmesh.new()
    bmesh.ops.create_cube(temp, size=1.0)
    bmesh.ops.scale(temp, vec=Vector((half_w * 2.0, 0.004, half_h * 2.0)), verts=temp.verts)
    bmesh.ops.bevel(temp, geom=temp.edges[:], offset=0.0018, segments=2, affect='EDGES', clamp_overlap=True)
    basis = Matrix((right, -n, up)).transposed().to_4x4()
    bmesh.ops.transform(temp, matrix=Matrix.Translation(center) @ basis, verts=temp.verts)
    vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
    for f in temp.faces:
        bm.faces.new([vmap[v.index] for v in f.verts])
    temp.free()


def build_face_goggles_up(col, mats):
    """Óculos esportivos descansando acima da testa/sobre o boné (assinatura #1)."""
    bm = bmesh.new()
    _add_head_band_mesh(bm, 26.0, 32.5, 0.036, 0.052, segs=42)
    for side in (-1.0, 1.0):
        p, _ = head_surface_point(math.radians(21.0 * side), math.radians(28.5), 0.062)
        _add_ellipsoid(bm, p, (0.066, 0.028, 0.044), rot_euler=(math.radians(-18.0), 0.0, math.radians(-21.0 * side)), u_segs=16, v_segs=10)
    p_mid, _ = head_surface_point(0.0, math.radians(29.0), 0.064)
    _add_ellipsoid(bm, p_mid, (0.036, 0.022, 0.016), rot_euler=(math.radians(-18.0), 0.0, 0.0), u_segs=10, v_segs=8)
    before = set(bm.faces)
    for side in (-1.0, 1.0):
        p, _ = head_surface_point(math.radians(21.0 * side), math.radians(28.5), 0.079)
        _add_ellipsoid(bm, p, (0.050, 0.017, 0.031), rot_euler=(math.radians(-18.0), 0.0, math.radians(-21.0 * side)), u_segs=16, v_segs=10)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "face_goggles_up", col, "Socket_Head", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Secondary"])


def build_face_glasses_sport(col, mats):
    bm = bmesh.new()
    for side in (-1.0, 1.0):
        p, _ = head_cheek_point(math.radians(20.0 * side), math.radians(-2.0), 0.022)
        _add_ellipsoid(bm, p, (0.058, 0.016, 0.042), rot_euler=(0.0, 0.0, math.radians(-18.0 * side)), u_segs=16, v_segs=10)
        p_h0, _ = head_cheek_point(math.radians(38.0 * side), math.radians(-2.0), 0.018)
        p_h1, _ = head_surface_point(math.radians(82.0 * side), math.radians(-4.0), 0.018)
        _add_tube_between(bm, p_h0, p_h1, 0.008, 0.007, segs=8, rings=3)
    p_mid, _ = head_cheek_point(0.0, math.radians(-1.5), 0.024)
    _add_rounded_box(bm, p_mid, (0.024, 0.010, 0.010), bevel_offset=0.003)
    before = set(bm.faces)
    for side in (-1.0, 1.0):
        p, _ = head_cheek_point(math.radians(20.0 * side), math.radians(-2.0), 0.032)
        _add_ellipsoid(bm, p, (0.046, 0.010, 0.030), rot_euler=(0.0, 0.0, math.radians(-18.0 * side)), u_segs=14, v_segs=8)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "face_glasses_sport", col, "Socket_Head", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Secondary"])


def build_face_visor_shades(col, mats):
    bm = bmesh.new()
    segs = 18
    in_r, out_r = [], []
    for i in range(segs + 1):
        az = math.radians(-46.0 + 92.0 * (i / segs))
        p_top_i, _ = head_cheek_point(az, math.radians(6.0), 0.020)
        p_bot_i, _ = head_cheek_point(az, math.radians(-11.0), 0.020)
        p_top_o, _ = head_cheek_point(az, math.radians(6.0), 0.034)
        p_bot_o, _ = head_cheek_point(az, math.radians(-11.0), 0.034)
        in_r.append((bm.verts.new(p_bot_i), bm.verts.new(p_top_i)))
        out_r.append((bm.verts.new(p_bot_o), bm.verts.new(p_top_o)))
    for i in range(segs):
        bm.faces.new((out_r[i][0], out_r[i][1], out_r[i + 1][1], out_r[i + 1][0]))
        bm.faces.new((in_r[i][0], in_r[i + 1][0], in_r[i + 1][1], in_r[i][1]))
        bm.faces.new((out_r[i][1], in_r[i][1], in_r[i + 1][1], out_r[i + 1][1]))
        bm.faces.new((in_r[i][0], out_r[i][0], out_r[i + 1][0], in_r[i + 1][0]))
    bm.faces.new((in_r[0][0], in_r[0][1], out_r[0][1], out_r[0][0]))
    bm.faces.new((out_r[-1][0], out_r[-1][1], in_r[-1][1], in_r[-1][0]))
    return finalize_modular_bmesh(bm, "face_visor_shades", col, "Socket_Head", mats["MAT_Acc_Secondary"])


def build_face_nose_tape(col, mats):
    bm = bmesh.new()
    _add_face_tape(bm, 0.0, -5.5, 0.0, 0.032, 0.012)
    return finalize_modular_bmesh(bm, "face_nose_tape", col, "Socket_Head", mats["MAT_Acc_Secondary"])


def build_face_cheek_tape(col, mats):
    bm = bmesh.new()
    _add_face_tape(bm, 24.0, -15.5, -26.0, 0.028, 0.011)
    return finalize_modular_bmesh(bm, "face_cheek_tape", col, "Socket_Head", mats["MAT_Acc_Secondary"])


FACE_ACC_BUILDERS = [
    build_face_goggles_up,
    build_face_glasses_sport,
    build_face_visor_shades,
    build_face_nose_tape,
    build_face_cheek_tape,
]


# =============================================================================
# 9. CATEGORIA F — 05_Gear (7 peças em sockets de mãos, joelhos e pés)
# =============================================================================

def build_hand_default(col, mats):
    bm = bmesh.new()
    c = SOCKETS["Socket_Hand_R"]
    _add_ellipsoid(bm, c, (0.044, 0.048, 0.052), rot_euler=(math.radians(15.0), math.radians(-18.0), math.radians(-12.0)), u_segs=18, v_segs=14)
    _add_ellipsoid(bm, c + Vector((-0.026, 0.030, 0.016)), (0.020, 0.024, 0.030), rot_euler=(math.radians(35.0), math.radians(28.0), 0.0), u_segs=14, v_segs=10)
    return finalize_modular_bmesh(bm, "hand_default", col, "Socket_Hand_R", mats["MAT_Skin"])


def build_glove_gk_chunky(col, mats):
    bm = bmesh.new()
    c = SOCKETS["Socket_Hand_R"]
    _add_ellipsoid(bm, c + Vector((0.008, 0.008, 0.0)), (0.056, 0.064, 0.068), rot_euler=(math.radians(12.0), math.radians(-16.0), math.radians(-10.0)), u_segs=18, v_segs=14)
    _add_ellipsoid(bm, c + Vector((-0.034, 0.044, 0.006)), (0.026, 0.030, 0.038), rot_euler=(math.radians(32.0), math.radians(36.0), 0.0), u_segs=14, v_segs=10)
    before = set(bm.faces)
    _add_tube_between(bm, c + Vector((0.020, -0.042, 0.028)), c + Vector((0.012, -0.010, 0.012)), 0.048, 0.052, segs=18, rings=3)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "glove_gk_chunky", col, "Socket_Hand_R", mats["MAT_Gear"], secondary_mat=mats["MAT_Acc_Secondary"])


def build_wristband_band(col, mats):
    bm = bmesh.new()
    c = SOCKETS["Socket_Hand_R"]
    _add_tube_between(bm, c + Vector((-0.024, -0.026, 0.026)), c + Vector((-0.008, -0.008, 0.010)), 0.040, 0.042, segs=18, rings=2)
    return finalize_modular_bmesh(bm, "wristband_band", col, "Socket_Hand_R", mats["MAT_Acc_Primary"])


def build_kneepad_sport(col, mats):
    bm = bmesh.new()
    c = SOCKETS["Socket_Knee_L"]
    _add_tube_between(bm, c + Vector((0, -0.004, -0.022)), c + Vector((0, -0.001, 0.024)), 0.051, 0.052, segs=18, rings=4, bulge=0.002)
    _add_ellipsoid(bm, c + Vector((0, 0.036, 0.002)), (0.038, 0.026, 0.029), u_segs=14, v_segs=10)
    return finalize_modular_bmesh(bm, "kneepad_sport", col, "Socket_Knee_L", mats["MAT_Gear"])


def _build_cleat_shell(bm, cx, top_scale=1.0, toe_len=CLEAT_Y_FRONT):
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=2, use_grid_fill=True)
    for v in bm.verts:
        ty = v.co.y + 0.5
        tz = v.co.z + 0.5
        tx = v.co.x
        y = CLEAT_Y_BACK + (toe_len - CLEAT_Y_BACK) * ty
        w = 0.094 * (0.86 + 0.14 * (ty / 0.22) if ty < 0.22 else (1.0 - 0.24 * ((ty - 0.72) / 0.28) if ty > 0.72 else 1.0))
        x = cx + tx * w * (0.94 - 0.12 * max(0.0, tz - 0.5))
        th = (0.074 - 0.026 * (ty ** 1.35) - (0.010 * ((ty - 0.78) / 0.22) if ty > 0.78 else 0.0)) * top_scale
        v.co = Vector((x, y, CLEAT_Z_MIN + tz * th))
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.008, segments=2, affect='EDGES', clamp_overlap=True)
    mz = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= mz


def build_cleat_classic(col, mats):
    bm = bmesh.new()
    cx = SOCKETS["Socket_Foot_R"].x
    _build_cleat_shell(bm, cx)
    # Travas simples sob a sola
    for dx in (-0.024, 0.024):
        for dy in (-0.028, 0.036, 0.076):
            _add_ellipsoid(bm, (cx + dx, dy, 0.005), (0.010, 0.010, 0.007), u_segs=8, v_segs=6)
    return finalize_modular_bmesh(bm, "cleat_classic", col, "Socket_Foot_R", mats["MAT_Cleat"])


def build_cleat_hightop(col, mats):
    bm = bmesh.new()
    cx = SOCKETS["Socket_Foot_R"].x
    _build_cleat_shell(bm, cx, top_scale=1.08)
    before = set(bm.faces)
    _add_tube_between(bm, (cx, ANKLE_POS_Y, 0.056), (cx, ANKLE_POS_Y + 0.004, 0.106), 0.044, 0.046, segs=18, rings=3)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "cleat_hightop", col, "Socket_Foot_R", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Primary"])


def build_cleat_street(col, mats):
    bm = bmesh.new()
    cx = SOCKETS["Socket_Foot_R"].x
    _build_cleat_shell(bm, cx, top_scale=0.96, toe_len=0.106)
    before = set(bm.faces)
    _add_rounded_box(bm, (cx, 0.024, 0.010), (0.045, 0.080, 0.010), bevel_offset=0.005)
    _tag_new_faces(bm, before, 1)
    return finalize_modular_bmesh(bm, "cleat_street", col, "Socket_Foot_R", mats["MAT_Cleat"], secondary_mat=mats["MAT_Acc_Primary"])


GEAR_BUILDERS = [
    build_hand_default,
    build_glove_gk_chunky,
    build_wristband_band,
    build_kneepad_sport,
    build_cleat_classic,
    build_cleat_hightop,
    build_cleat_street,
]


# =============================================================================
# 10. ANIMAÇÕES SINCRONIZADAS (30 FPS -> NLA TRACKS)
# =============================================================================

def _reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _pelvis_loc_world(dx, dy, dz):
    return (dx, dz, -dy)


def _body_rot(pitch_deg=0.0, yaw_deg=0.0, roll_deg=0.0):
    return (pitch_deg, yaw_deg, roll_deg)


def _key_bone(action, arm_obj, bone_name, frame, loc=None, rot_deg=None):
    if loc is not None:
        dp = f'pose.bones["{bone_name}"].location'
        for i in range(3):
            fc = get_or_create_fcurve(action, arm_obj, dp, index=i)
            kp = fc.keyframe_points.insert(frame, loc[i], options={'FAST'})
            kp.interpolation = 'BEZIER'
    if rot_deg is not None:
        dp = f'pose.bones["{bone_name}"].rotation_euler'
        for i in range(3):
            fc = get_or_create_fcurve(action, arm_obj, dp, index=i)
            kp = fc.keyframe_points.insert(frame, math.radians(rot_deg[i]), options={'FAST'})
            kp.interpolation = 'BEZIER'


def _build_pose_sequence(arm_obj, name, keyframes, is_loop=False):
    action = bpy.data.actions.new(name=name)
    arm_obj.animation_data.action = action
    for frame, bmap in keyframes:
        for bn, vals in bmap.items():
            _key_bone(action, arm_obj, bn, frame, loc=vals.get("loc"), rot_deg=vals.get("rot"))
    for fc in iter_action_fcurves(action):
        if is_loop:
            for kp in fc.keyframe_points:
                kp.handle_left_type = 'AUTO_CLAMPED'
                kp.handle_right_type = 'AUTO_CLAMPED'
        fc.update()
    action.use_fake_user = True
    tr = arm_obj.animation_data.nla_tracks.new()
    tr.name = name
    tr.strips.new(name, 0, action).name = name
    tr.mute = True


def build_all_animations(arm_obj):
    arm_obj.animation_data_create()
    _reset_pose(arm_obj)
    P, R = _pelvis_loc_world, _body_rot

    _build_pose_sequence(arm_obj, "idle", [
        (0,  {"Pelvis": {"loc": P(0, 0, 0.000), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-4, 0, 0)}, "Head": {"rot": R(3, 0, 0)}, "Hand_L": {"loc": (0, 0, 0)}, "Hand_R": {"loc": (0, 0, 0)}, "Thigh_L": {"rot": (-6, 0, 0)}, "Shin_L": {"rot": (8, 0, 0)}, "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
        (18, {"Pelvis": {"loc": P(0, 0, -0.022), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-8, 0, 0)}, "Head": {"rot": R(6, 0, 0)}, "Hand_L": {"loc": (0, 0.015, 0.022)}, "Hand_R": {"loc": (0, 0.015, 0.022)}, "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Thigh_R": {"rot": (-14, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)}}),
        (36, {"Pelvis": {"loc": P(0, 0, 0.000), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-4, 0, 0)}, "Head": {"rot": R(3, 0, 0)}, "Hand_L": {"loc": (0, 0, 0)}, "Hand_R": {"loc": (0, 0, 0)}, "Thigh_L": {"rot": (-6, 0, 0)}, "Shin_L": {"rot": (8, 0, 0)}, "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
    ], is_loop=True)

    _build_pose_sequence(arm_obj, "run", [
        (0,  {"Pelvis": {"loc": P(0, 0, -0.012), "rot": R(0, -6, 0)}, "Torso": {"rot": R(-16, 12, 0)}, "Head": {"rot": R(12, -5, 0)}, "Hand_L": {"loc": (-0.01, -0.07, 0.02)}, "Hand_R": {"loc": (0.01, 0.08, 0.03)}, "Thigh_L": {"rot": (-40, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Thigh_R": {"rot": (32, 0, 0)}, "Shin_R": {"rot": (44, 0, 0)}}),
        (4,  {"Pelvis": {"loc": P(0, 0, 0.028), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-14, 0, 0)}, "Head": {"rot": R(10, 0, 0)}, "Hand_L": {"loc": (0, 0, 0.01)}, "Hand_R": {"loc": (0, 0, 0.01)}, "Thigh_L": {"rot": (-10, 0, 0)}, "Shin_L": {"rot": (28, 0, 0)}, "Thigh_R": {"rot": (10, 0, 0)}, "Shin_R": {"rot": (52, 0, 0)}}),
        (8,  {"Pelvis": {"loc": P(0, 0, -0.012), "rot": R(0, 6, 0)}, "Torso": {"rot": R(-16, -12, 0)}, "Head": {"rot": R(12, 5, 0)}, "Hand_L": {"loc": (-0.01, 0.08, 0.03)}, "Hand_R": {"loc": (0.01, -0.07, 0.02)}, "Thigh_L": {"rot": (32, 0, 0)}, "Shin_L": {"rot": (44, 0, 0)}, "Thigh_R": {"rot": (-40, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)}}),
        (12, {"Pelvis": {"loc": P(0, 0, 0.028), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-14, 0, 0)}, "Head": {"rot": R(10, 0, 0)}, "Hand_L": {"loc": (0, 0, 0.01)}, "Hand_R": {"loc": (0, 0, 0.01)}, "Thigh_L": {"rot": (10, 0, 0)}, "Shin_L": {"rot": (52, 0, 0)}, "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (28, 0, 0)}}),
        (16, {"Pelvis": {"loc": P(0, 0, -0.012), "rot": R(0, -6, 0)}, "Torso": {"rot": R(-16, 12, 0)}, "Head": {"rot": R(12, -5, 0)}, "Hand_L": {"loc": (-0.01, -0.07, 0.02)}, "Hand_R": {"loc": (0.01, 0.08, 0.03)}, "Thigh_L": {"rot": (-40, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Thigh_R": {"rot": (32, 0, 0)}, "Shin_R": {"rot": (44, 0, 0)}}),
    ], is_loop=True)

    _build_pose_sequence(arm_obj, "dribble", [
        (0,  {"Pelvis": {"loc": P(0, 0, -0.026), "rot": R(0, -8, 0)}, "Torso": {"rot": R(-24, 14, 0)}, "Head": {"rot": R(18, -5, 0)}, "Hand_L": {"loc": (-0.03, -0.04, 0.02)}, "Hand_R": {"loc": (0.03, 0.06, 0.02)}, "Thigh_L": {"rot": (-30, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (20, 0, 0)}, "Shin_R": {"rot": (38, 0, 0)}}),
        (9,  {"Pelvis": {"loc": P(0, 0, -0.014), "rot": R(0, 8, 0)}, "Torso": {"rot": R(-24, -14, 0)}, "Head": {"rot": R(18, 5, 0)}, "Hand_L": {"loc": (-0.03, 0.06, 0.02)}, "Hand_R": {"loc": (0.03, -0.04, 0.02)}, "Thigh_L": {"rot": (20, 0, 0)}, "Shin_L": {"rot": (38, 0, 0)}, "Thigh_R": {"rot": (-30, 0, 0)}, "Shin_R": {"rot": (22, 0, 0)}}),
        (18, {"Pelvis": {"loc": P(0, 0, -0.026), "rot": R(0, -8, 0)}, "Torso": {"rot": R(-24, 14, 0)}, "Head": {"rot": R(18, -5, 0)}, "Hand_L": {"loc": (-0.03, -0.04, 0.02)}, "Hand_R": {"loc": (0.03, 0.06, 0.02)}, "Thigh_L": {"rot": (-30, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (20, 0, 0)}, "Shin_R": {"rot": (38, 0, 0)}}),
    ], is_loop=True)

    _build_pose_sequence(arm_obj, "trap_pause", [
        (0.0, {"Pelvis": {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-8, 0, 0)}, "Thigh_R": {"rot": (-28, 0, 0)}, "Shin_R": {"rot": (32, 0, 0)}}),
        (3.0, {"Pelvis": {"loc": P(0, -0.01, -0.045), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-18, 0, 0)}, "Thigh_L": {"rot": (-20, 0, 0)}, "Shin_L": {"rot": (26, 0, 0)}, "Thigh_R": {"rot": (-12, 0, 0)}, "Shin_R": {"rot": (20, 0, 0)}}),
        (6.0, {"Pelvis": {"loc": P(0, 0, -0.012), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-10, 0, 0)}, "Thigh_L": {"rot": (-8, 0, 0)}, "Shin_L": {"rot": (10, 0, 0)}, "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
    ])

    _build_pose_sequence(arm_obj, "windup_pass", [
        (0.0, {"Pelvis": {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-4, 0, 0)}, "Thigh_R": {"rot": (0, 0, 0)}, "Shin_R": {"rot": (0, 0, 0)}}),
        (8.4, {"Pelvis": {"loc": P(0, 0, -0.025), "rot": R(0, -14, 0)}, "Torso": {"rot": R(-6, 12, 0)}, "Hand_L": {"loc": (-0.05, 0.06, 0.02)}, "Hand_R": {"loc": (0.04, -0.06, 0.01)}, "Thigh_L": {"rot": (-12, 0, 0)}, "Shin_L": {"rot": (16, 0, 0)}, "Thigh_R": {"rot": (28, -22, -8)}, "Shin_R": {"rot": (30, 0, 0)}}),
    ])

    _build_pose_sequence(arm_obj, "windup_shot", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-4, 0, 0)}, "Thigh_R": {"rot": (0, 0, 0)}, "Shin_R": {"rot": (0, 0, 0)}}),
        (10.5, {"Pelvis": {"loc": P(0, -0.01, -0.032), "rot": R(0, -20, -4)}, "Torso": {"rot": R(8, 24, 4)}, "Hand_L": {"loc": (-0.06, 0.11, 0.06)}, "Hand_R": {"loc": (0.06, -0.10, 0.04)}, "Thigh_L": {"rot": (-16, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (48, -6, 0)}, "Shin_R": {"rot": (56, 0, 0)}}),
    ])

    _build_pose_sequence(arm_obj, "windup_lob", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-4, 0, 0)}, "Thigh_R": {"rot": (0, 0, 0)}, "Shin_R": {"rot": (0, 0, 0)}}),
        (7.5,  {"Pelvis": {"loc": P(0, -0.02, -0.040), "rot": R(0, -16, -6)}, "Torso": {"rot": R(10, 18, 6)}, "Hand_L": {"loc": (-0.07, 0.09, 0.08)}, "Hand_R": {"loc": (0.07, -0.08, 0.07)}, "Thigh_R": {"rot": (34, -4, 0)}, "Shin_R": {"rot": (42, 0, 0)}}),
        (15.0, {"Pelvis": {"loc": P(0, -0.02, -0.048), "rot": R(0, -26, -8)}, "Torso": {"rot": R(18, 30, 8)}, "Head": {"rot": R(-10, -6, 0)}, "Hand_L": {"loc": (-0.09, 0.13, 0.11)}, "Hand_R": {"loc": (0.09, -0.13, 0.09)}, "Thigh_L": {"rot": (-22, 0, 0)}, "Shin_L": {"rot": (28, 0, 0)}, "Thigh_R": {"rot": (56, -8, 0)}, "Shin_R": {"rot": (66, 0, 0)}}),
    ])

    _build_pose_sequence(arm_obj, "kick", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, -0.030), "rot": R(0, -18, -4)}, "Torso": {"rot": R(6, 22, 4)}, "Hand_L": {"loc": (-0.06, 0.10, 0.06)}, "Hand_R": {"loc": (0.06, -0.10, 0.03)}, "Thigh_R": {"rot": (48, -6, 0)}, "Shin_R": {"rot": (54, 0, 0)}}),
        (3.0,  {"Pelvis": {"loc": P(0, 0.03, -0.012), "rot": R(0, 8, 0)}, "Torso": {"rot": R(-16, -10, -2)}, "Hand_L": {"loc": (-0.04, -0.04, 0.02)}, "Hand_R": {"loc": (0.04, 0.07, 0.04)}, "Thigh_R": {"rot": (-42, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
        (7.0,  {"Pelvis": {"loc": P(0, 0.04, 0.010), "rot": R(0, 20, 4)}, "Torso": {"rot": R(-22, -24, -4)}, "Hand_L": {"loc": (-0.05, -0.09, 0.04)}, "Hand_R": {"loc": (0.06, 0.11, 0.07)}, "Thigh_R": {"rot": (-74, 6, 0)}, "Shin_R": {"rot": (10, 0, 0)}}),
        (12.0, {"Pelvis": {"loc": P(0, 0, 0.000), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-4, 0, 0)}, "Hand_L": {"loc": (0, 0, 0)}, "Hand_R": {"loc": (0, 0, 0)}, "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
    ])

    _build_pose_sequence(arm_obj, "slide_tackle", [
        (0.0,  {"Pelvis": {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-12, 0, 0)}, "Thigh_L": {"rot": (-10, 0, 0)}, "Shin_L": {"rot": (16, 0, 0)}, "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (16, 0, 0)}}),
        (4.0,  {"Pelvis": {"loc": P(0, -0.08, -0.155), "rot": R(64, -6, -8)}, "Torso": {"rot": R(8, 6, 4)}, "Head": {"rot": R(-46, 0, 0)}, "Hand_L": {"loc": (-0.06, -0.10, -0.03)}, "Hand_R": {"loc": (0.06, 0.08, 0.03)}, "Thigh_L": {"rot": (-36, 0, 18)}, "Shin_L": {"rot": (92, 0, 0)}, "Thigh_R": {"rot": (-62, 0, 0)}, "Shin_R": {"rot": (4, 0, 0)}}),
        (14.0, {"Pelvis": {"loc": P(0, -0.08, -0.160), "rot": R(68, -8, -10)}, "Torso": {"rot": R(10, 8, 5)}, "Head": {"rot": R(-48, 0, 0)}, "Hand_L": {"loc": (-0.07, -0.11, -0.04)}, "Hand_R": {"loc": (0.07, 0.09, 0.03)}, "Thigh_L": {"rot": (-40, 0, 20)}, "Shin_L": {"rot": (96, 0, 0)}, "Thigh_R": {"rot": (-66, 0, 0)}, "Shin_R": {"rot": (4, 0, 0)}}),
        (18.0, {"Pelvis": {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-6, 0, 0)}, "Head": {"rot": R(4, 0, 0)}, "Hand_L": {"loc": (0, 0, 0)}, "Hand_R": {"loc": (0, 0, 0)}, "Thigh_L": {"rot": (-6, 0, 0)}, "Shin_L": {"rot": (8, 0, 0)}, "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}}),
    ])

    _build_pose_sequence(arm_obj, "gk_dive", [
        (0.0,  {"Pelvis": {"loc": P(0.00, 0, -0.03), "rot": R(0, 0, 0)}, "Torso": {"rot": R(-10, 0, 0)}, "Hand_L": {"loc": (-0.03, 0.03, 0.02)}, "Hand_R": {"loc": (0.03, 0.03, 0.02)}, "Thigh_L": {"rot": (-22, 0, 0)}, "Shin_L": {"rot": (30, 0, 0)}, "Thigh_R": {"rot": (-22, 0, 0)}, "Shin_R": {"rot": (30, 0, 0)}}),
        (5.0,  {"Pelvis": {"loc": P(-0.08, 0, 0.14), "rot": R(0, 0, -68)}, "Torso": {"rot": R(0, 0, -10)}, "Head": {"rot": R(-6, 0, 22)}, "Hand_L": {"loc": (0.10, 0.06, 0.54)}, "Hand_R": {"loc": (-0.10, 0.06, 0.58)}, "Thigh_L": {"rot": (-14, 0, 6)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (8, 0, -6)}, "Shin_R": {"rot": (10, 0, 0)}}),
        (12.0, {"Pelvis": {"loc": P(-0.02, 0, 0.08), "rot": R(0, 0, -86)}, "Torso": {"rot": R(0, 0, -6)}, "Head": {"rot": R(-4, 0, 16)}, "Hand_L": {"loc": (0.11, 0.06, 0.60)}, "Hand_R": {"loc": (-0.11, 0.06, 0.64)}, "Thigh_L": {"rot": (-10, 0, 8)}, "Shin_L": {"rot": (14, 0, 0)}, "Thigh_R": {"rot": (12, 0, -8)}, "Shin_R": {"rot": (10, 0, 0)}}),
        (18.0, {"Pelvis": {"loc": P(0.02, 0, -0.10), "rot": R(0, 0, -84)}, "Torso": {"rot": R(0, 0, 4)}, "Head": {"rot": R(0, 0, 14)}, "Hand_L": {"loc": (0.09, 0.05, 0.50)}, "Hand_R": {"loc": (-0.09, 0.05, 0.54)}, "Thigh_L": {"rot": (-16, 0, 0)}, "Shin_L": {"rot": (26, 0, 0)}, "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)}}),
    ])

    idle_act = bpy.data.actions.get("idle")
    arm_obj.animation_data.action = idle_act
    if idle_act is not None and hasattr(arm_obj.animation_data, "action_slot") and getattr(idle_act, "slots", None):
        arm_obj.animation_data.action_slot = idle_act.slots[0]
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = 36
    bpy.context.scene.frame_set(0)


# =============================================================================
# 11. PREVIEW DE ESTÚDIO, BATCH EXPORTER E PIPELINE PRINCIPAL
# =============================================================================

def setup_preview_studio():
    col = ensure_collection("99_PreviewStudio")
    for nm, energy, loc, rot, color in (
        ("Preview_Key", 85.0, (1.6, 2.2, 2.4), (52, 0, 144), (1.0, 0.98, 0.94)),
        ("Preview_Fill", 32.0, (-1.8, 1.6, 1.6), (66, 0, -132), (0.86, 0.92, 1.0)),
    ):
        ld = bpy.data.lights.new(nm, type='AREA')
        ld.energy = energy
        ld.size = 2.0
        ld.color = color
        lo = bpy.data.objects.new(nm, ld)
        lo.location = loc
        lo.rotation_euler = tuple(math.radians(a) for a in rot)
        col.objects.link(lo)

    cd = bpy.data.cameras.new("Preview_Camera")
    cd.lens = 50.0
    cam = bpy.data.objects.new("Preview_Camera", cd)
    cam.location = (0.72, 2.15, 0.72)
    cam.rotation_euler = (Vector((0.0, 0.0, 0.48)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(cam)
    bpy.context.scene.camera = cam

    world = bpy.data.worlds.new("Preview_World")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.88, 0.92, 0.95, 1.0)
        bg.inputs["Strength"].default_value = 0.75


def export_modular_library(output_dir):
    """
    Exporta toda a biblioteca modular para `output_dir`:
      - base/atleta_base.glb  (00_BaseRig + Rig_Atleta + 10 NLA Tracks)
      - torso/<item>.glb, hair/<item>.glb, head_acc/<item>.glb,
        face_acc/<item>.glb, gear/<item>.glb  (pivô zerado no socket!)
    """
    output_dir = os.path.abspath(output_dir)
    base_dir = os.path.join(output_dir, "base")
    os.makedirs(base_dir, exist_ok=True)
    for sub in COLLECTION_EXPORT_MAP.values():
        os.makedirs(os.path.join(output_dir, sub), exist_ok=True)

    props = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}

    def _save_and_show(objs):
        saved = {}
        for o in objs:
            saved[o.name] = (o.hide_viewport, o.hide_get(), o.location.copy())
            o.hide_viewport = False
            o.hide_set(False)
        return saved

    def _restore(saved):
        for name, (hv, hg, loc) in saved.items():
            o = bpy.data.objects.get(name)
            if o is not None:
                o.hide_viewport = hv
                o.hide_set(hg)
                o.location = loc

    # 1. Exporta base/atleta_base.glb
    col_base = bpy.data.collections.get("00_BaseRig")
    base_objs = [o for o in col_base.objects if o.type in ('MESH', 'ARMATURE')]
    saved_base = _save_and_show(base_objs)
    bpy.ops.object.select_all(action='DESELECT')
    for o in base_objs:
        o.select_set(True)
    arm_obj = bpy.data.objects.get("Rig_Atleta")
    if arm_obj is not None:
        bpy.context.view_layer.objects.active = arm_obj
        _reset_pose(arm_obj)

    base_kwargs = dict(
        filepath=os.path.join(base_dir, "atleta_base.glb"),
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_skins=True,
        export_animations=True,
        export_def_bones=False,
        export_materials='EXPORT',
    )
    if "export_animation_mode" in props:
        base_kwargs["export_animation_mode"] = 'NLA_TRACKS'
    if "export_nla_strips" in props:
        base_kwargs["export_nla_strips"] = True
    if "export_nla_strips_merged_animation_name" in props:
        base_kwargs["export_nla_strips_merged_animation_name"] = ""
    bpy.ops.export_scene.gltf(**base_kwargs)
    _restore(saved_base)

    exported = [base_kwargs["filepath"]]

    # 2. Exporta cada peça modular individual com pivô zerado (0, 0, 0) no socket
    for cname, subdir in COLLECTION_EXPORT_MAP.items():
        col = bpy.data.collections.get(cname)
        if col is None:
            continue
        for obj in list(col.objects):
            if obj.type != 'MESH':
                continue
            saved = _save_and_show([obj])
            bpy.ops.object.select_all(action='DESELECT')
            obj.location = Vector((0.0, 0.0, 0.0))
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj

            out_path = os.path.join(output_dir, subdir, f"{obj.name}.glb")
            bpy.ops.export_scene.gltf(
                filepath=out_path,
                export_format='GLB',
                use_selection=True,
                export_yup=True,
                export_apply=True,
                export_skins=False,
                export_animations=False,
                export_materials='EXPORT',
            )
            _restore(saved)
            exported.append(out_path)

    print(f"[Tabletop Soccer] Biblioteca exportada: {len(exported)} arquivos GLB em {output_dir}")
    return exported


def apply_goalkeeper_showcase():
    """Deixa visível no viewport apenas o visual do 3º personagem (goleiro verde #1)."""
    visible_set = {
        "torso_long_sleeve",
        "hair_fringe",
        "acc_cap_backward",
        "face_goggles_up",
        "glove_gk_chunky",
        "kneepad_sport",
        "cleat_classic",
    }
    for cname in COLLECTION_EXPORT_MAP:
        col = bpy.data.collections.get(cname)
        if col is None:
            continue
        for obj in col.objects:
            vis = obj.name in visible_set
            obj.hide_set(not vis)
            obj.hide_render = not vis


def build_biblioteca_modular(include_catalog=True):
    """Pipeline completo: constrói 00_BaseRig e (opcionalmente) todas as 35 peças modulares."""
    clear_scene()
    mats = create_materials()
    arm_obj, mats = build_base_rig(mats=mats)

    if include_catalog:
        for col_name, builders in (
            ("01_TorsoStyles", TORSO_BUILDERS),
            ("02_Hair",        HAIR_BUILDERS),
            ("03_HeadAcc",     HEAD_ACC_BUILDERS),
            ("04_FaceAcc",     FACE_ACC_BUILDERS),
            ("05_Gear",        GEAR_BUILDERS),
        ):
            col = ensure_collection(col_name)
            for fn in builders:
                fn(col, mats)
        apply_goalkeeper_showcase()

    setup_preview_studio()
    bpy.context.view_layer.update()
    print("[Tabletop Soccer] Biblioteca modular construída com sucesso!")
    return arm_obj


if __name__ == "__main__":
    build_biblioteca_modular(include_catalog=True)
    # Descomente para exportar automaticamente todos os 36 arquivos .glb:
    # export_modular_library(bpy.path.abspath("//biblioteca_modular"))
