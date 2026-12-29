"""
build_atleta_modular.py
===============================================================================
Gerador procedural do personagem base modular estilizado para o jogo
"Projeto Tabletop Soccer" (futebol tático 6v6 sobre grid, Godot 4).

Inspiração estética: "Just Volleyball" (cabeça grande compacta, sem pescoço,
mãos flutuantes sem braços, rosto decal 2D minimalista, silhuetas limpas para
leitura tática 3D / Top-Down e compatibilidade com outline inverted-hull).

Compatibilidade: Blender 4.x e Blender 5.x (Actions clássicas e layered/slotted).
Dependências: apenas bpy, bmesh, mathutils e math (stdlib + Blender).

Convenções (Padrão Godot 4 / glTF 2.0):
  - 1 unidade Blender = 1.0 m = 1 casa do grid.
  - Altura do corpo base: ~0.92 m (largura máxima <= 0.55 m).
  - Frente do personagem: +Y  (glTF +Y Up -> Godot -Z nativo em look_at()).
  - Esquerda do personagem (_L): -X | Direita (_R): +X | Cima: +Z.
  - Origem (0, 0, 0) exatamente no chão entre os pés.
===============================================================================
"""

import bpy
import bmesh
import math
from mathutils import Vector, Matrix, Euler


# =============================================================================
# 1. PARÂMETROS GLOBAIS & DIMENSÕES DO ATLETA (em metros)
# =============================================================================

FPS = 30
EPS = 1e-5

# Cabeça (elipsoide levemente achatado, ~46% da altura total de 0.92m)
HEAD_CENTER = Vector((0.0, 0.0, 0.705))
HEAD_RADII = Vector((0.218, 0.202, 0.210))   # Topo em Z = 0.915, base em Z = 0.495

# Tronco ("feijão" compacto apoiando a cabeça diretamente, sem pescoço)
TORSO_Z_MIN = 0.308
TORSO_Z_MAX = 0.508

# Calção (duas pernas curtas claramente separadas da camisa)
SHORTS_Z_TOP = 0.322
SHORTS_Z_LEG_BOTTOM = 0.218
LEG_X = 0.082

# Articulações das pernas (leve flexão atlética para frente em +Y)
HIP_POS_Y = 0.002
HIP_POS_Z = 0.258
KNEE_POS_Y = 0.018
KNEE_POS_Z = 0.168
ANKLE_POS_Y = -0.006
ANKLE_POS_Z = 0.056

# Chuteiras (sola plana exatamente em Z = 0.000, alongadas para +Y)
CLEAT_Z_MIN = 0.000
CLEAT_Y_BACK = -0.058
CLEAT_Y_FRONT = 0.116

# Mãos flutuantes (sem braços cilíndricos)
HAND_POS_X = 0.205
HAND_POS_Y = 0.052
HAND_POS_Z = 0.376

# Nomes exatos dos 16 materiais padronizados para pipeline Godot 4
MATERIAL_DEFS = {
    "MAT_Skin":        ((0.95, 0.74, 0.58, 1.0), 0.65, 0.0),
    "MAT_Jersey":      ((0.08, 0.40, 0.90, 1.0), 0.58, 0.0),
    "MAT_Shorts":      ((0.95, 0.96, 0.99, 1.0), 0.62, 0.0),
    "MAT_Sock_L":      ((0.08, 0.40, 0.90, 1.0), 0.64, 0.0),
    "MAT_Sock_R":      ((0.08, 0.40, 0.90, 1.0), 0.64, 0.0),
    "MAT_KneePad_L":   ((0.12, 0.14, 0.18, 1.0), 0.68, 0.0),
    "MAT_KneePad_R":   ((0.12, 0.14, 0.18, 1.0), 0.68, 0.0),
    "MAT_Cleat_L":     ((0.16, 0.21, 0.30, 1.0), 0.48, 0.06),
    "MAT_Cleat_R":     ((0.16, 0.21, 0.30, 1.0), 0.48, 0.06),
    "MAT_Glove_L":     ((0.98, 0.80, 0.08, 1.0), 0.50, 0.0),
    "MAT_Glove_R":     ((0.96, 0.38, 0.06, 1.0), 0.50, 0.0),
    "MAT_Hair":        ((0.32, 0.17, 0.08, 1.0), 0.62, 0.0),
    "MAT_Accessory_A": ((0.98, 0.72, 0.06, 1.0), 0.52, 0.0),
    "MAT_Accessory_B": ((0.95, 0.44, 0.14, 1.0), 0.46, 0.0),
    "MAT_Face":        ((1.00, 1.00, 1.00, 1.0), 0.62, 0.0),
    "MAT_Number":      ((1.00, 1.00, 1.00, 1.0), 0.52, 0.0),
}


# =============================================================================
# 2. HELPERS DE COMPATIBILIDADE (BLENDER 4.x E 5.x) E MALHA LIMPA
# =============================================================================

def clear_scene():
    """
    Limpa objetos, malhas, armatures, ações, materiais, imagens e coleções
    da cena atual SEM usar read_factory_settings (preserva add-ons e atalhos).
    """
    scene = bpy.context.scene
    if bpy.context.active_object and bpy.context.active_object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')

    # Remove todos os objetos existentes
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)

    # Remove coleções antigas filhas da Scene Collection
    for col in list(scene.collection.children):
        scene.collection.children.unlink(col)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)

    # Limpa todos os datablocks da cena anterior (inclui Actions com fake_user=True)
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


def ensure_collection(name, parent=None):
    """Cria ou retorna uma coleção com o nome especificado."""
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    if parent is None:
        bpy.context.scene.collection.children.link(col)
    else:
        parent.children.link(col)
    return col


def apply_shade_smooth(mesh):
    """Ativa Shade Smooth em todas as faces (compatível com Blender 4.x e 5.x)."""
    if hasattr(mesh, "shade_smooth"):
        mesh.shade_smooth()
    elif len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def finalize_bmesh(bm, name, collection, material, weld_dist=EPS, recalc_normals=True):
    """Solda vértices nas costuras, recalcula normais, aplica smooth e cria Object."""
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


def set_material_on_faces(obj, face_indices, mat):
    """Adiciona segundo material ao objeto e atribui às faces indicadas."""
    if mat.name not in [m.name for m in obj.data.materials if m]:
        obj.data.materials.append(mat)
    slot_idx = [m.name for m in obj.data.materials].index(mat.name)
    for fi in face_indices:
        if 0 <= fi < len(obj.data.polygons):
            obj.data.polygons[fi].material_index = slot_idx


def head_surface_point(az_rad, el_rad, radial_offset=0.0):
    """
    Retorna (ponto, normal_externa) sobre o elipsoide da cabeça.
      az_rad = 0 -> frente (+Y)
      az_rad > 0 -> lado direito do personagem (+X)
      az_rad < 0 -> lado esquerdo do personagem (-X)
      el_rad = 0 -> equador da cabeça (Z = HEAD_CENTER.z)
      el_rad > 0 -> acima do equador (topo em +pi/2)
    """
    rx, ry, rz = HEAD_RADII.x, HEAD_RADII.y, HEAD_RADII.z
    cos_e = math.cos(el_rad)
    dir_local = Vector((
        cos_e * math.sin(az_rad),
        cos_e * math.cos(az_rad),
        math.sin(el_rad),
    ))
    base_pt = Vector((
        HEAD_CENTER.x + rx * dir_local.x,
        HEAD_CENTER.y + ry * dir_local.y,
        HEAD_CENTER.z + rz * dir_local.z,
    ))
    # Normal exata de superfície de um elipsoide: gradiente (dx/rx^2, dy/ry^2, dz/rz^2)
    n = Vector((
        dir_local.x / rx,
        dir_local.y / ry,
        dir_local.z / rz,
    )).normalized()
    return base_pt + n * radial_offset, n


def get_or_create_fcurve(action, obj, data_path, index=0):
    """
    Compatível com Blender 4.0-4.3 (action.fcurves) e Blender 4.4+/5.x
    (layered/slotted actions via fcurve_ensure_for_datablock).
    """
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
# 3. GERAÇÃO PROCEDURAL DE TEXTURAS E MATERIAIS PADRONIZADOS
# =============================================================================

def _blend_pixel(buf, w, h, x, y, r, g, b, a):
    """Mistura alpha src-over em buffer RGBA float."""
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


def _draw_ellipse(buf, w, h, cx, cy, rx, ry, col, feather=1.5):
    """Desenha elipse anti-aliased."""
    x0 = max(0, int(cx - rx - feather - 2))
    x1 = min(w - 1, int(cx + rx + feather + 2))
    y0 = max(0, int(cy - ry - feather - 2))
    y1 = min(h - 1, int(cy + ry + feather + 2))
    r, g, b, a = col
    for y in range(y0, y1 + 1):
        dy = (y - cy) / ry
        for x in range(x0, x1 + 1):
            dx = (x - cx) / rx
            d = math.sqrt(dx * dx + dy * dy)
            edge = (d - 1.0) * min(rx, ry)
            if edge < feather:
                cov = 1.0 if edge <= -feather else (feather - edge) / (2.0 * feather)
                _blend_pixel(buf, w, h, x, y, r, g, b, a * max(0.0, min(1.0, cov)))


def _draw_capsule_2d(buf, w, h, x0, y0, x1, y1, radius, col, feather=1.4):
    """Desenha segmento arredondado anti-aliased (sobrancelhas, boca, dígitos)."""
    r, g, b, a = col
    vx, vy = x1 - x0, y1 - y0
    l2 = vx * vx + vy * vy
    min_x = max(0, int(min(x0, x1) - radius - feather - 2))
    max_x = min(w - 1, int(max(x0, x1) + radius + feather + 2))
    min_y = max(0, int(min(y0, y1) - radius - feather - 2))
    max_y = min(h - 1, int(max(y0, y1) + radius + feather + 2))
    for y in range(min_y, max_y + 1):
        for x in range(min_x, max_x + 1):
            t = 0.0 if l2 < EPS else max(0.0, min(1.0, ((x - x0) * vx + (y - y0) * vy) / l2))
            px = x0 + vx * t
            py = y0 + vy * t
            dist = math.sqrt((x - px) ** 2 + (y - py) ** 2) - radius
            if dist < feather:
                cov = 1.0 if dist <= -feather else (feather - dist) / (2.0 * feather)
                _blend_pixel(buf, w, h, x, y, r, g, b, a * max(0.0, min(1.0, cov)))


def create_face_texture(name="TEX_Face_Default", size=256):
    """
    Gera textura RGBA minimalista estilo Just Volleyball / Mii para Face_Decal:
    olhos em pontinhos escuros com brilho sutil, sobrancelhas simples, bochechas
    suaves e sorriso limpo. Pronta para ser trocada por um atlas no Godot 4.
    """
    buf = [0.0] * (size * size * 4)
    s = float(size)

    # Bochechas rosadas sutis (mais expressivas em câmera tática)
    blush_col = (0.95, 0.46, 0.44, 0.58)
    _draw_ellipse(buf, size, size, 0.19 * s, 0.36 * s, 0.105 * s, 0.068 * s, blush_col, feather=5.5)
    _draw_ellipse(buf, size, size, 0.81 * s, 0.36 * s, 0.105 * s, 0.068 * s, blush_col, feather=5.5)

    # Olhos em pontinhos ovais maiores e bem legíveis
    eye_col = (0.11, 0.07, 0.05, 1.0)
    hi_col = (1.0, 1.0, 1.0, 0.90)
    for ex in (0.30, 0.70):
        _draw_ellipse(buf, size, size, ex * s, 0.54 * s, 0.066 * s, 0.088 * s, eye_col, feather=1.8)
        _draw_ellipse(buf, size, size, (ex - 0.018) * s, 0.575 * s, 0.018 * s, 0.023 * s, hi_col, feather=1.0)

    # Sobrancelhas limpas arqueadas
    brow_col = (0.24, 0.12, 0.06, 1.0)
    _draw_capsule_2d(buf, size, size, 0.20 * s, 0.75 * s, 0.38 * s, 0.81 * s, 0.022 * s, brow_col)
    _draw_capsule_2d(buf, size, size, 0.80 * s, 0.75 * s, 0.62 * s, 0.81 * s, 0.022 * s, brow_col)

    # Sorriso minimalista carismático
    mouth_col = (0.25, 0.09, 0.07, 1.0)
    pts = []
    for i in range(13):
        t = i / 12.0
        mx = (0.37 + 0.26 * t) * s
        my = (0.29 - 0.082 * math.sin(math.pi * t)) * s
        pts.append((mx, my))
    for i in range(len(pts) - 1):
        _draw_capsule_2d(buf, size, size, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], 0.020 * s, mouth_col)

    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


def create_number_texture(name="TEX_Number_10", size=256):
    """
    Gera textura RGBA com numeração "10" de alto contraste em branco com leve
    contorno escuro para validar imediatamente a UV de Number_Front / Number_Back.
    """
    buf = [0.0] * (size * size * 4)
    s = float(size)

    def draw_digits(col, thickness):
        # Dígito "1"
        _draw_capsule_2d(buf, size, size, 0.28 * s, 0.22 * s, 0.28 * s, 0.78 * s, thickness, col)
        _draw_capsule_2d(buf, size, size, 0.20 * s, 0.69 * s, 0.28 * s, 0.78 * s, thickness * 0.85, col)
        _draw_capsule_2d(buf, size, size, 0.20 * s, 0.22 * s, 0.36 * s, 0.22 * s, thickness * 0.8, col)

        # Dígito "0" (oval arredondado com segmentos suaves)
        cx, cy = 0.65 * s, 0.50 * s
        rx, ry = 0.165 * s, 0.275 * s
        steps = 28
        for i in range(steps):
            a0 = 2.0 * math.pi * i / steps
            a1 = 2.0 * math.pi * (i + 1) / steps
            _draw_capsule_2d(
                buf, size, size,
                cx + rx * math.cos(a0), cy + ry * math.sin(a0),
                cx + rx * math.cos(a1), cy + ry * math.sin(a1),
                thickness, col,
            )

    draw_digits((0.04, 0.10, 0.24, 0.90), 0.056 * s)
    draw_digits((1.00, 1.00, 1.00, 1.00), 0.039 * s)

    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


def set_material_blend_alpha(mat):
    """Configura transparência alpha compatível com Blender 4.x e 5.x."""
    if hasattr(mat, "blend_method"):
        mat.blend_method = 'CLIP'
    if hasattr(mat, "alpha_threshold"):
        mat.alpha_threshold = 0.45
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = 'DITHERED'


def create_materials():
    """Cria e retorna dicionário com os 16 materiais padronizados."""
    mats = {}
    for name, (rgba, roughness, metallic) in MATERIAL_DEFS.items():
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        links = mat.node_tree.links
        bsdf = nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.28
        mat.diffuse_color = rgba
        mats[name] = mat

    # MAT_Hair: demonstra shader de gradiente vertical V=0 (raiz) -> V=1 (pontas)
    hair_mat = mats["MAT_Hair"]
    nt = hair_mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    tex_coord.location = (-680, 120)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep.location = (-460, 120)
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (-240, 120)
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.16, 0.075, 0.032, 1.0)  # Raiz escura e rica
    ramp.color_ramp.elements[1].position = 1.0
    ramp.color_ramp.elements[1].color = (0.48, 0.250, 0.105, 1.0)  # Pontas quentes/claras
    nt.links.new(tex_coord.outputs["UV"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Y"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    # MAT_Face: textura RGBA limpa com UV 0..1
    face_mat = mats["MAT_Face"]
    f_img = create_face_texture()
    f_nt = face_mat.node_tree
    f_bsdf = f_nt.nodes.get("Principled BSDF")
    f_tex = f_nt.nodes.new("ShaderNodeTexImage")
    f_tex.image = f_img
    f_tex.extension = 'CLIP'
    f_tex.location = (-360, 160)
    f_nt.links.new(f_tex.outputs["Color"], f_bsdf.inputs["Base Color"])
    f_nt.links.new(f_tex.outputs["Alpha"], f_bsdf.inputs["Alpha"])
    set_material_blend_alpha(face_mat)

    # MAT_Number: textura RGBA de alto contraste ("10") com UV 0..1
    num_mat = mats["MAT_Number"]
    n_img = create_number_texture()
    n_nt = num_mat.node_tree
    n_bsdf = n_nt.nodes.get("Principled BSDF")
    n_tex = n_nt.nodes.new("ShaderNodeTexImage")
    n_tex.image = n_img
    n_tex.extension = 'CLIP'
    n_tex.location = (-360, 160)
    n_nt.links.new(n_tex.outputs["Color"], n_bsdf.inputs["Base Color"])
    n_nt.links.new(n_tex.outputs["Alpha"], n_bsdf.inputs["Alpha"])
    set_material_blend_alpha(num_mat)

    return mats


# =============================================================================
# 4. CONSTRUTORES DE GEOMETRIA — 01_BaseBody
# =============================================================================

def build_head(col, mat_skin):
    """Cabeça estilo Just Volleyball: esfera levemente achatada, sem pescoço."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=20, radius=1.0)
    for v in bm.verts:
        # Pequeno achatamento inferior para apoiar nos ombros com carisma
        t_z = v.co.z
        cheek_boost = 1.0 + 0.04 * math.exp(-((t_z + 0.20) / 0.35) ** 2)
        v.co.x = v.co.x * HEAD_RADII.x * cheek_boost + HEAD_CENTER.x
        v.co.y = v.co.y * HEAD_RADII.y * cheek_boost + HEAD_CENTER.y
        v.co.z = v.co.z * HEAD_RADII.z + HEAD_CENTER.z
    return finalize_bmesh(bm, "Head", col, mat_skin)


def build_ear(name, side, col, mat_skin):
    """Orelha pequena e arredondada encaixada na lateral da cabeça."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=1.0)
    for v in bm.verts:
        v.co.x *= 0.032
        v.co.y *= 0.042
        v.co.z *= 0.052
    rot = Matrix.Rotation(math.radians(-12.0 * side), 4, 'Z')
    bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
    pos = Vector((side * 0.214, -0.012, HEAD_CENTER.z - 0.025))
    bmesh.ops.translate(bm, vec=pos, verts=bm.verts)
    return finalize_bmesh(bm, name, col, mat_skin)


def build_face_decal(col, mat_face):
    """
    Malha frontal sutilmente colada à superfície da cabeça (offset 0.002m) com
    UV quadrada 0..1 limpa. Sem nariz ou bochechas 3D.
    Olhando de +Y (frente): esquerda da tela = +X (u=0), direita = -X (u=1).
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    nu, nv = 14, 12
    az_max = math.radians(44.0)
    el_min = math.radians(-28.0)
    el_max = math.radians(17.0)
    offset = 0.0022  # Compensa o leve cheek_boost e garante zero z-fighting

    grid = []
    for j in range(nv + 1):
        v_frac = j / nv
        el = el_min + (el_max - el_min) * v_frac
        row = []
        for i in range(nu + 1):
            u_frac = i / nu
            # u=0 em +X (esquerda do espectador olhando de +Y), u=1 em -X
            az = az_max - 2.0 * az_max * u_frac
            pt, n = head_surface_point(az, el, 0.0)
            # Compensa o pequeno volume das bochechas da cabeça
            t_z = (pt.z - HEAD_CENTER.z) / HEAD_RADII.z
            cheek_boost = 1.0 + 0.04 * math.exp(-((t_z + 0.20) / 0.35) ** 2)
            adj = Vector((
                HEAD_CENTER.x + (pt.x - HEAD_CENTER.x) * cheek_boost,
                HEAD_CENTER.y + (pt.y - HEAD_CENTER.y) * cheek_boost,
                pt.z,
            )) + n * offset
            row.append((bm.verts.new(adj), u_frac, v_frac))
        grid.append(row)

    for j in range(nv):
        for i in range(nu):
            v00, u00, w00 = grid[j][i]
            v10, u10, w10 = grid[j][i + 1]
            v11, u11, w11 = grid[j + 1][i + 1]
            v01, u01, w01 = grid[j + 1][i]
            # Ordem de vértices com normal apontando para +Y (fora da cabeça)
            f = bm.faces.new((v00, v01, v11, v10))
            uvs = ((u00, w00), (u01, w01), (u11, w11), (u10, w10))
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    return finalize_bmesh(bm, "Face_Decal", col, mat_face, weld_dist=0.0, recalc_normals=False)


def _torso_profile(t):
    """
    Retorna (rx, ry, z) da cápsula compacta estilo 'feijão' do tronco.
    t in [0, 1] de TORSO_Z_MIN até TORSO_Z_MAX.
    """
    z = TORSO_Z_MIN + (TORSO_Z_MAX - TORSO_Z_MIN) * t
    if t < 0.08:
        s = 0.94 + 0.06 * (t / 0.08)
        rx = 0.132 * s
        ry = 0.104 * s
    elif t < 0.72:
        u = (t - 0.08) / 0.64
        # Barriga levemente cheia e ombros arredondados
        rx = 0.132 - 0.012 * u + 0.006 * math.sin(math.pi * u)
        ry = 0.104 - 0.008 * u + 0.005 * math.sin(math.pi * u)
    else:
        u = (t - 0.72) / 0.28
        dome = math.sqrt(max(0.0, 1.0 - (u ** 2.2) * 0.65))
        rx = 0.120 * dome
        ry = 0.096 * dome
    return rx, ry, z


def build_torso_jersey(col, mat_jersey):
    """Tronco compacto estilo 'feijão' com barra inferior nítida e gola discreta."""
    bm = bmesh.new()
    segs = 28
    # Perfil com barra inferior fechada (tampa para baixo) para volume fechado
    profile_ts = [0.00, 0.04, 0.12, 0.26, 0.42, 0.58, 0.72, 0.84, 0.93, 1.00]
    rings = []

    for idx, t in enumerate(profile_ts):
        rx, ry, z = _torso_profile(t)
        if idx == 0:
            # Anel interno da barra para criar espessura de camisa real
            rx *= 0.88
            ry *= 0.88
            z += 0.004
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            x = rx * math.cos(ang)
            y = ry * math.sin(ang)
            ring.append(bm.verts.new(Vector((x, y, z))))
        rings.append(ring)

    for r_idx in range(len(rings) - 1):
        r0 = rings[r_idx]
        r1 = rings[r_idx + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    # Fechamento inferior e superior (malha estanque para outline inverted-hull)
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])

    # Gola arredondada sutil no encaixe com a cabeça
    collar_segs = 24
    c_rings = []
    for k, (rad_scale, dz) in enumerate(((1.00, -0.002), (1.06, 0.006), (0.98, 0.014), (0.90, 0.006))):
        ring = []
        for s in range(collar_segs):
            ang = 2.0 * math.pi * s / collar_segs
            x = 0.095 * rad_scale * math.cos(ang)
            y = 0.080 * rad_scale * math.sin(ang)
            ring.append(bm.verts.new(Vector((x, y, 0.494 + dz))))
        c_rings.append(ring)
    for k in range(len(c_rings)):
        r0 = c_rings[k]
        r1 = c_rings[(k + 1) % len(c_rings)]
        for s in range(collar_segs):
            sn = (s + 1) % collar_segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    return finalize_bmesh(bm, "Torso_Jersey", col, mat_jersey)


def build_number_patch(name, is_front, col, mat_number):
    """
    Plano leve colado ao peito (+Y) ou às costas (-Y) de Torso_Jersey com
    offset mínimo de 0.0025m e UV 0..1 orientada corretamente (sem espelhamento).
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    nu, nv = 8, 8
    t_min, t_max = 0.22, 0.72
    ang_half = math.radians(31.0)
    offset = 0.0028

    grid = []
    for j in range(nv + 1):
        v_frac = j / nv
        t = t_min + (t_max - t_min) * v_frac
        rx, ry, z = _torso_profile(t)
        row = []
        for i in range(nu + 1):
            u_frac = i / nu
            if is_front:
                # Olhando de +Y: esquerda = +X (u=0), direita = -X (u=1)
                az = ang_half - 2.0 * ang_half * u_frac
                cx = math.sin(az)
                cy = math.cos(az)
            else:
                # Olhando de -Y: esquerda = -X (u=0), direita = +X (u=1)
                az = -ang_half + 2.0 * ang_half * u_frac
                cx = math.sin(az)
                cy = -math.cos(az)
            pt = Vector((rx * cx, ry * cy, z))
            n = Vector((cx / rx, cy / ry, 0.0)).normalized()
            row.append((bm.verts.new(pt + n * offset), u_frac, v_frac))
        grid.append(row)

    for j in range(nv):
        for i in range(nu):
            v00, u00, w00 = grid[j][i]
            v10, u10, w10 = grid[j][i + 1]
            v11, u11, w11 = grid[j + 1][i + 1]
            v01, u01, w01 = grid[j + 1][i]
            f = bm.faces.new((v00, v01, v11, v10))
            uvs = ((u00, w00), (u01, w01), (u11, w11), (u10, w10))
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    return finalize_bmesh(bm, name, col, mat_number, weld_dist=0.0, recalc_normals=False)


def build_shorts(col, mat_shorts):
    """
    Calção com cós fechado e duas pernas curtas claramente separadas
    (nunca um cilindro único estilo vestido).
    """
    bm = bmesh.new()

    # 1. Cós / bloco da pelve
    pelvis_segs = 24
    pelvis_levels = [
        (0.264, 0.128, 0.100),
        (0.292, 0.132, 0.103),
        (0.320, 0.126, 0.098),
        (0.326, 0.114, 0.090),
    ]
    p_rings = []
    for z, rx, ry in pelvis_levels:
        ring = []
        for s in range(pelvis_segs):
            ang = 2.0 * math.pi * s / pelvis_segs
            ring.append(bm.verts.new(Vector((rx * math.cos(ang), ry * math.sin(ang), z))))
        p_rings.append(ring)
    for k in range(len(p_rings) - 1):
        for s in range(pelvis_segs):
            sn = (s + 1) % pelvis_segs
            bm.faces.new((p_rings[k][s], p_rings[k][sn], p_rings[k + 1][sn], p_rings[k + 1][s]))
    bm.faces.new(list(reversed(p_rings[0])))
    bm.faces.new(p_rings[-1])

    # 2. Duas pernas curtas independentes com fenda clara entre elas
    leg_segs = 18
    for side in (-1.0, 1.0):
        cx = side * LEG_X
        l_levels = [
            (SHORTS_Z_LEG_BOTTOM + 0.004, 0.056, 0.060, 0.002),
            (SHORTS_Z_LEG_BOTTOM,         0.062, 0.066, 0.002),
            (0.246,                       0.066, 0.070, 0.001),
            (0.284,                       0.064, 0.072, 0.000),
            (0.302,                       0.056, 0.064, 0.000),
        ]
        rings = []
        for z, rx, ry, dy in l_levels:
            ring = []
            for s in range(leg_segs):
                ang = 2.0 * math.pi * s / leg_segs
                x = cx + rx * math.cos(ang)
                y = dy + ry * math.sin(ang)
                ring.append(bm.verts.new(Vector((x, y, z))))
            rings.append(ring)
        for k in range(len(rings) - 1):
            for s in range(leg_segs):
                sn = (s + 1) % leg_segs
                bm.faces.new((rings[k][s], rings[k][sn], rings[k + 1][sn], rings[k + 1][s]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])

    return finalize_bmesh(bm, "Shorts", col, mat_shorts)


def _add_ellipsoid(bm, center, radii, rot_euler=(0.0, 0.0, 0.0), u_segs=18, v_segs=12):
    """Adiciona elipsoide suavizado dentro de um BMesh existente."""
    temp = bmesh.new()
    bmesh.ops.create_uvsphere(temp, u_segments=u_segs, v_segments=v_segs, radius=1.0)
    scale_m = Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    rot_m = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(center))
    bmesh.ops.transform(temp, matrix=trans_m @ rot_m @ scale_m, verts=temp.verts)
    vert_map = {}
    for v in temp.verts:
        vert_map[v.index] = bm.verts.new(v.co)
    for f in temp.faces:
        bm.faces.new([vert_map[v.index] for v in f.verts])
    temp.free()


def _add_tube_between(bm, p0, p1, r0, r1, segs=18, rings=5, bulge=0.0, cap=True):
    """Constrói tubo suave entre p0 e p1 com interpolação linear e bulge opcional."""
    p0 = Vector(p0)
    p1 = Vector(p1)
    axis = (p1 - p0)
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
            pos = c + (x_dir * math.cos(ang) + y_dir * math.sin(ang)) * r
            ring.append(bm.verts.new(pos))
        all_rings.append(ring)

    for j in range(rings):
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((all_rings[j][s], all_rings[j][sn], all_rings[j + 1][sn], all_rings[j + 1][s]))
    if cap:
        bm.faces.new(list(reversed(all_rings[0])))
        bm.faces.new(all_rings[-1])


def build_hand(name, side, col, mat_skin):
    """Mão simples arredondada flutuante (sem braço) com polegar estilizado."""
    bm = bmesh.new()
    base = Vector((side * HAND_POS_X, HAND_POS_Y, HAND_POS_Z))
    # Palma arredondada levemente inclinada
    _add_ellipsoid(
        bm,
        base,
        (0.044, 0.048, 0.052),
        rot_euler=(math.radians(15.0), math.radians(-18.0 * side), math.radians(-12.0 * side)),
        u_segs=18, v_segs=14,
    )
    # Polegar voltado para dentro/frente
    thumb_pos = base + Vector((-side * 0.026, 0.030, 0.016))
    _add_ellipsoid(
        bm,
        thumb_pos,
        (0.020, 0.024, 0.030),
        rot_euler=(math.radians(35.0), math.radians(28.0 * side), 0.0),
        u_segs=14, v_segs=10,
    )
    return finalize_bmesh(bm, name, col, mat_skin)


def build_gk_glove(name, side, col, mat_glove):
    """Luva de goleiro em formato mitene blocada/arredondada com polegar e punho."""
    bm = bmesh.new()
    base = Vector((side * (HAND_POS_X + 0.010), HAND_POS_Y + 0.008, HAND_POS_Z))

    # Mitene principal acolchoada
    _add_ellipsoid(
        bm,
        base,
        (0.056, 0.064, 0.068),
        rot_euler=(math.radians(12.0), math.radians(-16.0 * side), math.radians(-10.0 * side)),
        u_segs=18, v_segs=14,
    )
    # Polegar volumoso
    thumb_pos = base + Vector((-side * 0.042, 0.038, 0.006))
    _add_ellipsoid(
        bm,
        thumb_pos,
        (0.026, 0.030, 0.038),
        rot_euler=(math.radians(32.0), math.radians(36.0 * side), 0.0),
        u_segs=14, v_segs=10,
    )
    # Punho/munhequeira traseira da luva
    cuff_p0 = base + Vector((side * 0.012, -0.048, 0.028))
    cuff_p1 = base + Vector((side * 0.004, -0.015, 0.012))
    _add_tube_between(bm, cuff_p0, cuff_p1, 0.048, 0.052, segs=18, rings=3, cap=True)

    return finalize_bmesh(bm, name, col, mat_glove)


def build_thigh(name, side, col, mat_skin):
    """Coxa tubular curta conectando o calção ao joelho em leve flexão."""
    bm = bmesh.new()
    cx = side * LEG_X
    _add_tube_between(
        bm,
        (cx, KNEE_POS_Y, KNEE_POS_Z - 0.008),
        (cx, HIP_POS_Y, HIP_POS_Z + 0.006),
        0.043, 0.050, segs=18, rings=5, bulge=0.002,
    )
    return finalize_bmesh(bm, name, col, mat_skin)


def build_sock(name, side, col, mat_sock):
    """Meião tubular ajustado à canela com pequena barra superior."""
    bm = bmesh.new()
    cx = side * LEG_X
    _add_tube_between(
        bm,
        (cx, ANKLE_POS_Y, ANKLE_POS_Z - 0.004),
        (cx, KNEE_POS_Y, KNEE_POS_Z - 0.002),
        0.040, 0.046, segs=18, rings=6, bulge=0.002,
    )
    # Barra/dobra superior do meião
    _add_tube_between(
        bm,
        (cx, KNEE_POS_Y - 0.002, KNEE_POS_Z - 0.024),
        (cx, KNEE_POS_Y, KNEE_POS_Z + 0.002),
        0.049, 0.049, segs=18, rings=2, bulge=0.002,
    )
    return finalize_bmesh(bm, name, col, mat_sock)


def build_kneepad(name, side, col, mat_pad):
    """Joelheira arredondada independente sobre o joelho (toggle individual)."""
    bm = bmesh.new()
    cx = side * LEG_X
    # Manga envolvendo o joelho + almofada frontal saliente
    _add_tube_between(
        bm,
        (cx, KNEE_POS_Y - 0.004, KNEE_POS_Z - 0.022),
        (cx, KNEE_POS_Y - 0.001, KNEE_POS_Z + 0.024),
        0.051, 0.052, segs=18, rings=4, bulge=0.002,
    )
    _add_ellipsoid(
        bm,
        (cx, KNEE_POS_Y + 0.036, KNEE_POS_Z + 0.002),
        (0.038, 0.026, 0.029),
        u_segs=14, v_segs=10,
    )
    return finalize_bmesh(bm, name, col, mat_pad)


def build_cleat(name, side, col, mat_cleat):
    """
    Chuteira em formato blocado/angular claramente alongado para a frente (+Y),
    com sola exatamente plana em Z = 0.000 e cantos suavizados por bevel.
    """
    bm = bmesh.new()
    cx = side * LEG_X

    # Cria caixa-base e esculpe perfil esportivo da chuteira
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=2, use_grid_fill=True)
    for v in bm.verts:
        # Normaliza t_y em [0 (calcanhar), 1 (bico)]
        t_y = v.co.y + 0.5
        t_z = v.co.z + 0.5
        t_x = v.co.x  # [-0.5, 0.5]

        y = CLEAT_Y_BACK + (CLEAT_Y_FRONT - CLEAT_Y_BACK) * t_y

        # Largura mais cheia no meio/frente e arredondada no bico e calcanhar
        width = 0.094
        if t_y < 0.22:
            width *= 0.86 + 0.14 * (t_y / 0.22)
        elif t_y > 0.72:
            width *= 1.0 - 0.24 * ((t_y - 0.72) / 0.28)
        x = cx + t_x * width

        # Altura cai suavemente do tornozelo até o bico
        top_h = 0.074 - 0.026 * (t_y ** 1.35)
        if t_y > 0.78:
            top_h -= 0.010 * ((t_y - 0.78) / 0.22)
        z = CLEAT_Z_MIN + t_z * top_h

        # Suave arredondamento nas laterais superiores
        if t_z > 0.5:
            x = cx + (x - cx) * (0.94 - 0.12 * (t_z - 0.5))

        v.co = Vector((x, y, z))

    # Bevel leve nas arestas para silhueta estilizada macia sem facetar
    bmesh.ops.bevel(
        bm,
        geom=bm.edges[:],
        offset=0.008,
        segments=2,
        affect='EDGES',
        clamp_overlap=True,
    )
    # Garante que nenhum vértice da sola fique abaixo ou flutuando de Z=0.000
    min_z = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= min_z

    # Pequenos cravos/travas baixas discretas sob a sola (base continua em Z=0.000)
    return finalize_bmesh(bm, name, col, mat_cleat)


# =============================================================================
# 5. CONSTRUTORES DE CABELOS — 02_HairStyles (UV V: 0.0 raiz -> 1.0 pontas)
# =============================================================================

def _hair_front_limit_el(az):
    """
    Linha de elevação mínima frontal do cabelo na testa para NUNCA cobrir
    os olhos nem as sobrancelhas (olhos em elev ≈ -1°, sobrancelhas em +6°).
    """
    a = abs(az)
    if a < math.radians(48.0):
        return math.radians(17.5)
    if a < math.radians(96.0):
        t = (a - math.radians(48.0)) / math.radians(48.0)
        return math.radians(17.5) * (1.0 - t) + math.radians(-16.0) * t
    return math.radians(-24.0)


def _add_scalp_shell_with_uv(bm, uv_layer, az_steps=36, el_steps=14, thickness=0.018, base_offset=0.004, el_limit_fn=_hair_front_limit_el):
    """
    Gera calota justa fechada sobre a cabeça com UV vertical V=0.0 na base/raiz
    (borda frontal/nuca) e V=1.0 nas pontas/coroa para shader de gradiente 2 cores.
    """
    inner_grid = []
    outer_grid = []
    el_top = math.radians(87.0)

    for j in range(el_steps + 1):
        v_frac = j / el_steps  # 0 = raiz/borda, 1 = topo
        in_row = []
        out_row = []
        for i in range(az_steps):
            az = -math.pi + 2.0 * math.pi * (i / az_steps)
            el_min = el_limit_fn(az)
            el = el_min + (el_top - el_min) * v_frac
            p_in, n = head_surface_point(az, el, base_offset)
            # Volume suave maior no topo da calota
            puff = thickness * (0.65 + 0.55 * math.sin(math.pi * min(1.0, v_frac * 0.92 + 0.08)))
            p_out = p_in + n * puff
            in_row.append((bm.verts.new(p_in), i / az_steps, v_frac))
            out_row.append((bm.verts.new(p_out), i / az_steps, v_frac))
        inner_grid.append(in_row)
        outer_grid.append(out_row)

    # Casca externa e interna
    for j in range(el_steps):
        for i in range(az_steps):
            inext = (i + 1) % az_steps
            # Externa
            vo00, u0, v0 = outer_grid[j][i]
            vo10, u1, _ = outer_grid[j][inext]
            vo11, _, v1 = outer_grid[j + 1][inext]
            vo01, _, _ = outer_grid[j + 1][i]
            u1_fix = 1.0 if inext == 0 else u1
            f_out = bm.faces.new((vo00, vo10, vo11, vo01))
            for lp, uv in zip(f_out.loops, ((u0, v0), (u1_fix, v0), (u1_fix, v1), (u0, v1))):
                lp[uv_layer].uv = uv

            # Interna (invertida)
            vi00 = inner_grid[j][i][0]
            vi10 = inner_grid[j][inext][0]
            vi11 = inner_grid[j + 1][inext][0]
            vi01 = inner_grid[j + 1][i][0]
            f_in = bm.faces.new((vi00, vi01, vi11, vi10))
            for lp, uv in zip(f_in.loops, ((u0, v0), (u0, v1), (u1_fix, v1), (u1_fix, v0))):
                lp[uv_layer].uv = uv

    # Borda inferior (costura fechando casca externa e interna)
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        vo0, u0, _ = outer_grid[0][i]
        vo1, u1, _ = outer_grid[0][inext]
        vi1 = inner_grid[0][inext][0]
        vi0 = inner_grid[0][i][0]
        u1_fix = 1.0 if inext == 0 else u1
        f = bm.faces.new((vo0, vi0, vi1, vo1))
        for lp, uv in zip(f.loops, ((u0, 0.0), (u0, 0.0), (u1_fix, 0.0), (u1_fix, 0.0))):
            lp[uv_layer].uv = uv

    # Tampa superior (coroa)
    p_top_out, n_top = head_surface_point(0.0, math.pi * 0.5, base_offset + thickness * 0.90)
    p_top_in, _ = head_surface_point(0.0, math.pi * 0.5, base_offset)
    v_top_out = bm.verts.new(p_top_out)
    v_top_in = bm.verts.new(p_top_in)
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        vo0, u0, _ = outer_grid[el_steps][i]
        vo1, u1, _ = outer_grid[el_steps][inext]
        u1_fix = 1.0 if inext == 0 else u1
        fo = bm.faces.new((vo0, vo1, v_top_out))
        for lp, uv in zip(fo.loops, ((u0, 1.0), (u1_fix, 1.0), (0.5, 1.0))):
            lp[uv_layer].uv = uv
        vi0 = inner_grid[el_steps][i][0]
        vi1 = inner_grid[el_steps][inext][0]
        fi = bm.faces.new((vi1, vi0, v_top_in))
        for lp, uv in zip(fi.loops, ((u1_fix, 1.0), (u0, 1.0), (0.5, 1.0))):
            lp[uv_layer].uv = uv


def _add_tuft_spike(bm, uv_layer, az, el, width_x, width_z, length, tilt_vec=Vector((0.0, 0.0, 0.0))):
    """
    Adiciona mecha ou ponta geométrica recortada saindo da superfície da cabeça,
    com UV V=0.0 na raiz (encostada na calota) e V=1.0 na ponta.
    """
    base_pt, normal = head_surface_point(az, el, 0.008)
    fwd = (normal + tilt_vec).normalized()
    up_ref = Vector((0.0, 0.0, 1.0)) if abs(fwd.z) < 0.92 else Vector((0.0, -1.0, 0.0))
    right = fwd.cross(up_ref).normalized()
    up = right.cross(fwd).normalized()

    segs = 6
    rings_spec = [
        (0.00, 1.00, 0.0),
        (0.32, 0.86, 0.35),
        (0.68, 0.50, 0.72),
        (1.00, 0.08, 1.00),
    ]
    rings = []
    for f_len, f_rad, v_uv in rings_spec:
        center = base_pt + fwd * (length * f_len)
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            offset = right * (math.cos(a) * width_x * f_rad) + up * (math.sin(a) * width_z * f_rad)
            ring.append((bm.verts.new(center + offset), s / segs, v_uv))
        rings.append(ring)

    for k in range(len(rings) - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            v00, u0, v0 = rings[k][s]
            v10, u1, _ = rings[k][sn]
            v11, _, v1 = rings[k + 1][sn]
            v01, _, _ = rings[k + 1][s]
            u1_fix = 1.0 if sn == 0 else u1
            f = bm.faces.new((v00, v10, v11, v01))
            for lp, uv in zip(f.loops, ((u0, v0), (u1_fix, v0), (u1_fix, v1), (u0, v1))):
                lp[uv_layer].uv = uv

    # Fecha base e ponta
    tip_center = bm.verts.new(base_pt + fwd * (length * 1.03))
    for s in range(segs):
        sn = (s + 1) % segs
        v0, u0, _ = rings[-1][s]
        v1, u1, _ = rings[-1][sn]
        u1_fix = 1.0 if sn == 0 else u1
        f = bm.faces.new((v0, v1, tip_center))
        for lp, uv in zip(f.loops, ((u0, 0.98), (u1_fix, 0.98), (0.5, 1.0))):
            lp[uv_layer].uv = uv
    fb = bm.faces.new([v for v, _, _ in reversed(rings[0])])
    for lp in fb.loops:
        lp[uv_layer].uv = (0.5, 0.0)


def build_hair_fringe(col, mat_hair):
    """
    Hair_Fringe: calota justa com franja blocada curva acompanhando a testa
    (rente à cabeça, acima da linha dos olhos e sem atravessar faixa/boné).
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    def fringe_el_min(az):
        # Na testa frontal desce em pequenas pontas suaves blocadas, sempre acima das sobrancelhas
        a = abs(az)
        if a < math.radians(48.0):
            wave = math.cos(az * 4.5) * 0.5 + 0.5
            return math.radians(16.0 - 2.6 * wave)
        if a < math.radians(96.0):
            t = (a - math.radians(48.0)) / math.radians(48.0)
            return math.radians(16.0) * (1.0 - t) + math.radians(-16.0) * t
        return math.radians(-24.0)

    _add_scalp_shell_with_uv(
        bm, uv_layer, az_steps=44, el_steps=14,
        thickness=0.015, base_offset=0.002, el_limit_fn=fringe_el_min,
    )

    return finalize_bmesh(bm, "Hair_Fringe", col, mat_hair)


def build_hair_spiky(col, mat_hair):
    """Hair_Spiky: calota justa com pontas geométricas grandes e recortadas."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    def spiky_el_min(az):
        a = abs(az)
        if a < math.radians(46.0):
            return math.radians(18.5)
        if a < math.radians(92.0):
            t = (a - math.radians(46.0)) / math.radians(46.0)
            return math.radians(18.5) * (1.0 - t) + math.radians(-14.0) * t
        return math.radians(-24.0)

    _add_scalp_shell_with_uv(bm, uv_layer, az_steps=34, el_steps=12, thickness=0.016, base_offset=0.002, el_limit_fn=spiky_el_min)

    # Coroa frontal/superior de pontas grandes e gordinhas (silhueta icônica de leitura rápida)
    spikes = [
        # (az_deg, el_deg, width_x, width_z, length, tilt)
        (  0.0, 74.0, 0.056, 0.050, 0.125, Vector(( 0.00, -0.10, 0.50))),
        (-28.0, 62.0, 0.054, 0.048, 0.118, Vector((-0.14, -0.02, 0.45))),
        ( 28.0, 62.0, 0.054, 0.048, 0.118, Vector(( 0.14, -0.02, 0.45))),
        (-56.0, 48.0, 0.050, 0.044, 0.104, Vector((-0.24, -0.06, 0.35))),
        ( 56.0, 48.0, 0.050, 0.044, 0.104, Vector(( 0.24, -0.06, 0.35))),
        (-20.0, 40.0, 0.048, 0.040, 0.100, Vector((-0.08,  0.08, 0.62))),
        ( 20.0, 40.0, 0.048, 0.040, 0.100, Vector(( 0.08,  0.08, 0.62))),
        (  0.0, 48.0, 0.052, 0.044, 0.112, Vector(( 0.00,  0.04, 0.66))),
        # Traseira e laterais
        (-95.0, 32.0, 0.048, 0.040, 0.095, Vector((-0.20, -0.22, 0.28))),
        ( 95.0, 32.0, 0.048, 0.040, 0.095, Vector(( 0.20, -0.22, 0.28))),
        (-132.0, 34.0, 0.050, 0.042, 0.096, Vector((-0.16, -0.28, 0.28))),
        ( 132.0, 34.0, 0.050, 0.042, 0.096, Vector(( 0.16, -0.28, 0.28))),
        ( 180.0, 50.0, 0.054, 0.044, 0.106, Vector(( 0.00, -0.30, 0.34))),
        ( 180.0, 18.0, 0.050, 0.040, 0.088, Vector(( 0.00, -0.30, 0.08))),
        (-150.0,  2.0, 0.044, 0.036, 0.072, Vector((-0.14, -0.26, -0.06))),
        ( 150.0,  2.0, 0.044, 0.036, 0.072, Vector(( 0.14, -0.26, -0.06))),
    ]
    for az_d, el_d, wx, wz, ln, tilt in spikes:
        _add_tuft_spike(bm, uv_layer, math.radians(az_d), math.radians(el_d), wx, wz, ln, tilt)

    return finalize_bmesh(bm, "Hair_Spiky", col, mat_hair)


def build_hair_curly(col, mat_hair):
    """Hair_Curly: volume compacto de cachos geométricos arredondados rente à cabeça."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Calota base discreta para não deixar brechas entre os cachos
    _add_scalp_shell_with_uv(bm, uv_layer, az_steps=30, el_steps=10, thickness=0.014, base_offset=0.002)

    def add_puff(az_deg, el_deg, radius):
        p_surf, n = head_surface_point(math.radians(az_deg), math.radians(el_deg), radius * 0.26)
        temp = bmesh.new()
        bmesh.ops.create_uvsphere(temp, u_segments=12, v_segments=8, radius=radius)
        bmesh.ops.translate(temp, vec=p_surf, verts=temp.verts)
        vmap = {v.index: bm.verts.new(v.co) for v in temp.verts}
        for f in temp.faces:
            nf = bm.faces.new([vmap[v.index] for v in f.verts])
            for lp in nf.loops:
                rel = (lp.vert.co - (p_surf - n * radius)).dot(n) / (2.0 * radius)
                v_val = max(0.0, min(1.0, rel))
                lp[uv_layer].uv = (0.5, v_val)
        temp.free()

    # Anéis compactos mantendo largura total <= 0.54m
    rings_spec = [
        (82.0,  1, 0.064,    0.0,    0.0),
        (60.0,  8, 0.056, -180.0,  135.0),
        (36.0, 12, 0.052, -180.0,  150.0),
        (14.0,  9, 0.044,   64.0,  296.0),  # Deixa rosto frontal totalmente livre
        (-8.0,  7, 0.042,   82.0,  278.0),
    ]
    for el_d, count, rad, az0, az1 in rings_spec:
        if count == 1:
            add_puff(0.0, el_d, rad)
        else:
            for k in range(count):
                t = k / max(1, count - 1) if az1 != az0 + 360.0 else k / count
                az_d = az0 + (az1 - az0) * t
                add_puff(az_d, el_d, rad)

    return finalize_bmesh(bm, "Hair_Curly", col, mat_hair)


# =============================================================================
# 6. CONSTRUTORES DE ACESSÓRIOS — 03_Accessories (acima da linha dos olhos)
# =============================================================================

def _build_head_band_mesh(bm, el_bottom_deg, el_top_deg, inner_off, outer_off, segs=40):
    """Cria anel justo contornando a cabeça entre duas elevações."""
    rings = []
    specs = [
        (el_bottom_deg, inner_off),
        (el_bottom_deg, outer_off),
        (el_top_deg,    outer_off),
        (el_top_deg,    inner_off),
    ]
    for el_d, off in specs:
        el = math.radians(el_d)
        ring = []
        for i in range(segs):
            az = 2.0 * math.pi * i / segs
            pt, _ = head_surface_point(az, el, off)
            ring.append(bm.verts.new(pt))
        rings.append(ring)

    for k in range(4):
        r0 = rings[k]
        r1 = rings[(k + 1) % 4]
        for i in range(segs):
            inext = (i + 1) % segs
            bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))


def build_acc_headband(col, mat_a, mat_b):
    """Acc_Headband: faixa justa na testa + nó traseiro opcional (separado em objeto próprio)."""
    bm = bmesh.new()
    # Veste por fora da franja (elev 16.5°..30.0°) sem atravessar nada
    _build_head_band_mesh(bm, 16.5, 30.0, 0.015, 0.040, segs=44)
    band = finalize_bmesh(bm, "Acc_Headband", col, mat_a)

    # Nó traseiro com duas pontinhas esportivas caídas para baixo/trás
    bm_k = bmesh.new()
    knot_pos, _ = head_surface_point(math.pi, math.radians(22.5), 0.046)
    _add_ellipsoid(bm_k, knot_pos, (0.028, 0.022, 0.022), u_segs=12, v_segs=10)
    _add_ellipsoid(
        bm_k,
        knot_pos + Vector((0.032, -0.026, -0.032)),
        (0.017, 0.011, 0.046),
        rot_euler=(math.radians(-26.0), math.radians(-38.0), 0.0),
        u_segs=12, v_segs=10,
    )
    _add_ellipsoid(
        bm_k,
        knot_pos + Vector((-0.032, -0.026, -0.030)),
        (0.017, 0.011, 0.042),
        rot_euler=(math.radians(-24.0), math.radians(36.0), 0.0),
        u_segs=12, v_segs=10,
    )
    knot = finalize_bmesh(bm_k, "Acc_Headband_Knot", col, mat_b)
    return band, knot


def build_acc_cap_back(col, mat_a, mat_b):
    """Acc_CapBack: boné virado para trás vestindo justo na calota da cabeça."""
    bm = bmesh.new()
    az_steps, el_steps = 40, 10
    el_min = math.radians(19.5)
    el_max = math.radians(88.0)
    inner_off = 0.018
    outer_off = 0.044

    # Copa do boné (casca fechada)
    in_g, out_g = [], []
    for j in range(el_steps + 1):
        t = j / el_steps
        el = el_min + (el_max - el_min) * t
        ri, ro = [], []
        for i in range(az_steps):
            az = 2.0 * math.pi * i / az_steps
            p_in, _ = head_surface_point(az, el, inner_off)
            p_out, _ = head_surface_point(az, el, outer_off)
            ri.append(bm.verts.new(p_in))
            ro.append(bm.verts.new(p_out))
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

    top_out, _ = head_surface_point(0.0, math.pi * 0.5, outer_off)
    top_in, _ = head_surface_point(0.0, math.pi * 0.5, inner_off)
    vto = bm.verts.new(top_out)
    vti = bm.verts.new(top_in)
    for i in range(az_steps):
        inext = (i + 1) % az_steps
        bm.faces.new((out_g[-1][i], out_g[-1][inext], vto))
        bm.faces.new((in_g[-1][inext], in_g[-1][i], vti))

    # Aba curvada projetada para TRÁS (-Y)
    brim_u, brim_v = 16, 6
    b_top, b_bot = [], []
    for j in range(brim_v + 1):
        v_t = j / brim_v
        row_t, row_b = [], []
        for i in range(brim_u + 1):
            u_t = i / brim_u
            az = math.pi + (u_t - 0.5) * math.radians(88.0)
            base_pt, _ = head_surface_point(az, el_min + math.radians(2.0), outer_off - 0.004)
            # Projeção radial para trás com queda suave e curvatura lateral
            proj = Vector((math.sin(az) * 0.35, math.cos(az), -0.18)).normalized() * (0.105 * v_t)
            arch_z = -0.012 * ((u_t - 0.5) * 2.0) ** 2 * v_t
            p = base_pt + proj + Vector((0.0, 0.0, arch_z))
            row_t.append(bm.verts.new(p + Vector((0.0, 0.0, 0.007))))
            row_b.append(bm.verts.new(p - Vector((0.0, 0.0, 0.007))))
        b_top.append(row_t)
        b_bot.append(row_b)

    for j in range(brim_v):
        for i in range(brim_u):
            bm.faces.new((b_top[j][i], b_top[j][i + 1], b_top[j + 1][i + 1], b_top[j + 1][i]))
            bm.faces.new((b_bot[j][i], b_bot[j + 1][i], b_bot[j + 1][i + 1], b_bot[j][i + 1]))
    for i in range(brim_u):
        bm.faces.new((b_top[-1][i], b_bot[-1][i], b_bot[-1][i + 1], b_top[-1][i + 1]))
    for j in range(brim_v):
        bm.faces.new((b_top[j][0], b_top[j + 1][0], b_bot[j + 1][0], b_bot[j][0]))
        bm.faces.new((b_top[j][-1], b_bot[j][-1], b_bot[j + 1][-1], b_top[j + 1][-1]))

    cap_face_count = len(bm.faces)

    # Botão superior e detalhe frontal (material secundário MAT_Accessory_B)
    btn_pos, _ = head_surface_point(0.0, math.pi * 0.5, outer_off + 0.009)
    _add_ellipsoid(bm, btn_pos, (0.022, 0.022, 0.011), u_segs=12, v_segs=8)
    patch_pos, _ = head_surface_point(0.0, math.radians(23.5), outer_off + 0.002)
    _add_ellipsoid(bm, patch_pos, (0.056, 0.012, 0.022), u_segs=14, v_segs=8)

    obj = finalize_bmesh(bm, "Acc_CapBack", col, mat_a)
    set_material_on_faces(obj, range(cap_face_count, len(obj.data.polygons)), mat_b)
    return obj


def build_acc_visor(col, mat_a, mat_b):
    """Acc_Visor: viseira esportiva aberta no topo, aba para frente (+Y) acima dos olhos."""
    bm = bmesh.new()
    _build_head_band_mesh(bm, 16.5, 28.0, 0.016, 0.046, segs=44)
    band_face_count = len(bm.faces)

    # Aba frontal curvada para +Y, levemente inclinada para baixo e bem acima das sobrancelhas
    brim_u, brim_v = 18, 6
    b_top, b_bot = [], []
    for j in range(brim_v + 1):
        v_t = j / brim_v
        row_t, row_b = [], []
        for i in range(brim_u + 1):
            u_t = i / brim_u
            az = (u_t - 0.5) * math.radians(98.0)
            base_pt, _ = head_surface_point(az, math.radians(19.0), 0.042)
            proj = Vector((math.sin(az) * 0.25, math.cos(az), -0.06)).normalized() * (0.105 * v_t)
            arch_z = -0.014 * ((u_t - 0.5) * 2.0) ** 2 * v_t
            p = base_pt + proj + Vector((0.0, 0.0, arch_z))
            row_t.append(bm.verts.new(p + Vector((0.0, 0.0, 0.007))))
            row_b.append(bm.verts.new(p - Vector((0.0, 0.0, 0.007))))
        b_top.append(row_t)
        b_bot.append(row_b)

    for j in range(brim_v):
        for i in range(brim_u):
            bm.faces.new((b_top[j][i], b_top[j][i + 1], b_top[j + 1][i + 1], b_top[j + 1][i]))
            bm.faces.new((b_bot[j][i], b_bot[j + 1][i], b_bot[j + 1][i + 1], b_bot[j][i + 1]))
    for i in range(brim_u):
        bm.faces.new((b_top[-1][i], b_bot[-1][i], b_bot[-1][i + 1], b_top[-1][i + 1]))
    for j in range(brim_v):
        bm.faces.new((b_top[j][0], b_top[j + 1][0], b_bot[j + 1][0], b_bot[j][0]))
        bm.faces.new((b_top[j][-1], b_bot[j][-1], b_bot[j + 1][-1], b_top[j + 1][-1]))

    obj = finalize_bmesh(bm, "Acc_Visor", col, mat_a)
    set_material_on_faces(obj, range(band_face_count, len(obj.data.polygons)), mat_b)
    return obj


def build_acc_goggles_up(col, mat_a, mat_b):
    """Acc_GogglesUp: óculos esportivos descansando ACIMA da testa / sobre faixa ou boné."""
    bm = bmesh.new()
    # Tira elástica ajustada à testa (elev 26°..33°)
    _build_head_band_mesh(bm, 26.0, 33.0, 0.022, 0.048, segs=40)

    # Molduras duplas destacadas na testa frontal (elev ~29.5°)
    for side in (-1.0, 1.0):
        az = math.radians(22.0 * side)
        p, _ = head_surface_point(az, math.radians(29.5), 0.058)
        _add_ellipsoid(
            bm, p, (0.062, 0.028, 0.044),
            rot_euler=(math.radians(-18.0), 0.0, math.radians(-22.0 * side)),
            u_segs=16, v_segs=10,
        )
    # Ponte central
    p_mid, _ = head_surface_point(0.0, math.radians(30.0), 0.060)
    _add_ellipsoid(bm, p_mid, (0.036, 0.022, 0.016), rot_euler=(math.radians(-18.0), 0.0, 0.0), u_segs=10, v_segs=8)

    lens_start = len(bm.faces)
    # Lentes coloridas levemente projetadas para fora da moldura (MAT_Accessory_B)
    for side in (-1.0, 1.0):
        az = math.radians(22.0 * side)
        p, _ = head_surface_point(az, math.radians(29.5), 0.075)
        _add_ellipsoid(
            bm, p, (0.048, 0.018, 0.032),
            rot_euler=(math.radians(-18.0), 0.0, math.radians(-22.0 * side)),
            u_segs=16, v_segs=10,
        )

    obj = finalize_bmesh(bm, "Acc_GogglesUp", col, mat_a)
    set_material_on_faces(obj, range(lens_start, len(obj.data.polygons)), mat_b)
    return obj


def _build_face_tape(name, az_deg, el_deg, roll_deg, half_w, half_h, col, mat_tape):
    """Curativo esportivo simples e curvo colado à superfície do rosto."""
    bm = bmesh.new()
    pt, n = head_surface_point(math.radians(az_deg), math.radians(el_deg), 0.0)
    # Compensa o leve cheek_boost aplicado na cabeça
    t_z = (pt.z - HEAD_CENTER.z) / HEAD_RADII.z
    cb = 1.0 + 0.04 * math.exp(-((t_z + 0.20) / 0.35) ** 2)
    center = Vector((
        HEAD_CENTER.x + (pt.x - HEAD_CENTER.x) * cb,
        HEAD_CENTER.y + (pt.y - HEAD_CENTER.y) * cb,
        pt.z,
    )) + n * 0.006

    up_ref = Vector((0.0, 0.0, 1.0))
    right = n.cross(up_ref).normalized()
    up = right.cross(n).normalized()
    rot_roll = Matrix.Rotation(math.radians(roll_deg), 3, n)
    right = rot_roll @ right
    up = rot_roll @ up

    # Fita arredondada em 2 camadas (espelho fino fechado)
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((half_w * 2.0, 0.004, half_h * 2.0)), verts=bm.verts)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.0018, segments=2, affect='EDGES', clamp_overlap=True)
    basis = Matrix((right, -n, up)).transposed().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ basis, verts=bm.verts)
    return finalize_bmesh(bm, name, col, mat_tape)


# =============================================================================
# 7. ARMATURE (RIG_ATLETA), SOCKETS E SKINNING EXPLÍCITO
# =============================================================================

def _make_bone(edit_bones, name, head, tail, parent=None, use_connect=False, roll_axis=Vector((0.0, -1.0, 0.0))):
    """Cria osso com roll determinístico para rotações previsíveis."""
    b = edit_bones.new(name)
    b.head = Vector(head)
    b.tail = Vector(tail)
    if parent is not None:
        b.parent = parent
        b.use_connect = use_connect
    b.align_roll(roll_axis)
    return b


def build_armature(col):
    """
    Cria Rig_Atleta com hierarquia enxuta:
      Root -> Pelvis -> Torso -> Head -> (HairSocket, HeadAccSocket, FaceAccSocket)
      Torso -> Hand_L, Hand_R (livres para orbitar em arco)
      Pelvis -> Thigh_L -> Shin_L -> Foot_L
      Pelvis -> Thigh_R -> Shin_R -> Foot_R
    """
    arm_data = bpy.data.armatures.new("Rig_Atleta_Data")
    arm_obj = bpy.data.objects.new("Rig_Atleta", arm_data)
    col.objects.link(arm_obj)
    arm_obj.show_in_front = True

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_data.edit_bones

    b_root = _make_bone(eb, "Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.14), roll_axis=Vector((0.0, -1.0, 0.0)))
    b_pelvis = _make_bone(eb, "Pelvis", (0.0, 0.0, 0.258), (0.0, 0.0, 0.320), parent=b_root)
    b_torso = _make_bone(eb, "Torso", (0.0, 0.0, 0.320), (0.0, 0.0, 0.502), parent=b_pelvis, use_connect=True)
    b_head = _make_bone(eb, "Head", (0.0, 0.0, 0.502), (0.0, 0.0, 0.915), parent=b_torso, use_connect=True)

    # Sockets modulares filhos de Head
    _make_bone(eb, "HairSocket", (0.0, 0.0, HEAD_CENTER.z), (0.0, 0.0, HEAD_CENTER.z + 0.14), parent=b_head)
    _make_bone(eb, "HeadAccSocket", (0.0, 0.0, HEAD_CENTER.z + 0.08), (0.0, 0.08, HEAD_CENTER.z + 0.14), parent=b_head)
    _make_bone(eb, "FaceAccSocket", (0.0, HEAD_RADII.y, HEAD_CENTER.z - 0.02), (0.0, HEAD_RADII.y + 0.08, HEAD_CENTER.z - 0.02), parent=b_head)

    # Mãos flutuantes (filhas de Torso, desconectadas para orbitar livremente)
    for tag, side in (("L", -1.0), ("R", 1.0)):
        _make_bone(
            eb, f"Hand_{tag}",
            (side * HAND_POS_X, HAND_POS_Y, HAND_POS_Z),
            (side * HAND_POS_X, HAND_POS_Y + 0.08, HAND_POS_Z),
            parent=b_torso,
            use_connect=False,
            roll_axis=Vector((0.0, 0.0, 1.0)),
        )

    # Pernas
    for tag, side in (("L", -1.0), ("R", 1.0)):
        cx = side * LEG_X
        b_th = _make_bone(eb, f"Thigh_{tag}", (cx, HIP_POS_Y, HIP_POS_Z), (cx, KNEE_POS_Y, KNEE_POS_Z), parent=b_pelvis)
        b_sh = _make_bone(eb, f"Shin_{tag}", (cx, KNEE_POS_Y, KNEE_POS_Z), (cx, ANKLE_POS_Y, ANKLE_POS_Z), parent=b_th, use_connect=True)
        _make_bone(eb, f"Foot_{tag}", (cx, ANKLE_POS_Y, ANKLE_POS_Z), (cx, CLEAT_Y_FRONT - 0.015, 0.022), parent=b_sh, use_connect=True, roll_axis=Vector((0.0, 0.0, 1.0)))

    bpy.ops.object.mode_set(mode='OBJECT')

    # Padroniza rotação Euler XYZ em todos os PoseBones para curvas limpas
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = 'XYZ'

    return arm_obj


def bind_rigid(obj, arm_obj, bone_name):
    """Vincula objeto com peso 1.0 explícito ao osso alvo (skinning determinístico)."""
    obj.parent = arm_obj
    vg = obj.vertex_groups.get(bone_name) or obj.vertex_groups.new(name=bone_name)
    all_idx = [v.index for v in obj.data.vertices]
    if all_idx:
        vg.add(all_idx, 1.0, 'REPLACE')
    mod = obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj


def bind_shorts_weighted(shorts_obj, arm_obj):
    """Pesos suaves do calção entre Pelvis e Thigh_L/Thigh_R (evita rasgos ao correr)."""
    shorts_obj.parent = arm_obj
    vg_pelvis = shorts_obj.vertex_groups.new(name="Pelvis")
    vg_l = shorts_obj.vertex_groups.new(name="Thigh_L")
    vg_r = shorts_obj.vertex_groups.new(name="Thigh_R")
    for v in shorts_obj.data.vertices:
        z = v.co.z
        x = v.co.x
        if z >= 0.285:
            vg_pelvis.add([v.index], 1.0, 'REPLACE')
        else:
            t_leg = max(0.0, min(1.0, (0.285 - z) / (0.285 - SHORTS_Z_LEG_BOTTOM)))
            w_leg = 0.25 + 0.70 * t_leg
            w_pel = 1.0 - w_leg
            vg_pelvis.add([v.index], w_pel, 'REPLACE')
            if x < 0.0:
                vg_l.add([v.index], w_leg, 'REPLACE')
            else:
                vg_r.add([v.index], w_leg, 'REPLACE')
    mod = shorts_obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj


# =============================================================================
# 8. ANIMAÇÕES SINCRONIZADAS COM A SIMULAÇÃO (30 FPS -> NLA TRACKS)
# =============================================================================

def _reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _key_bone(action, arm_obj, bone_name, frame, loc=None, rot_deg=None, interp='BEZIER'):
    """Grava keyframes em um osso (compatível com Blender 4.x e 5.x)."""
    if loc is not None:
        dp = f'pose.bones["{bone_name}"].location'
        for idx in range(3):
            fc = get_or_create_fcurve(action, arm_obj, dp, index=idx)
            kp = fc.keyframe_points.insert(frame, loc[idx], options={'FAST'})
            kp.interpolation = interp
    if rot_deg is not None:
        dp = f'pose.bones["{bone_name}"].rotation_euler'
        for idx in range(3):
            fc = get_or_create_fcurve(action, arm_obj, dp, index=idx)
            kp = fc.keyframe_points.insert(frame, math.radians(rot_deg[idx]), options={'FAST'})
            kp.interpolation = interp


def _finalize_action_to_nla(arm_obj, action, start_frame=0.0):
    """Configura handles suaves, salva fake user e empurra Action para NLA Track."""
    for fc in iter_action_fcurves(action):
        fc.update()
    action.use_fake_user = True
    ad = arm_obj.animation_data
    track = ad.nla_tracks.new()
    track.name = action.name
    strip = track.strips.new(action.name, int(round(start_frame)), action)
    strip.name = action.name
    track.mute = True  # Evita somar todas as tracks ao mesmo tempo no viewport


def _pelvis_loc_world(dx, dy, dz):
    """
    Converte deslocamento no mundo (dx=+X, dy=+Y frente, dz=+Z cima) para o
    espaço local de Pelvis (local X=+X, local Y=+Z, local Z=-Y).
    """
    return (dx, dz, -dy)


def _body_rot(pitch_deg=0.0, yaw_deg=0.0, roll_deg=0.0):
    """
    Convenção intuitiva para Pelvis/Torso/Head (local X=+X, Y=+Z, Z=-Y):
      pitch_deg > 0 => inclina para TRÁS (-Y) | pitch_deg < 0 => inclina para FRENTE (+Y)
      yaw_deg   > 0 => gira frente para -X (esq.) | yaw_deg < 0 => gira para +X (dir.)
      roll_deg  > 0 => inclina topo para +X (dir.) | roll_deg < 0 => inclina para -X (esq.)
    """
    return (pitch_deg, yaw_deg, roll_deg)


def _build_pose_sequence(arm_obj, name, keyframes, is_loop=False):
    """
    keyframes: lista de (frame_float, dict_bone -> {"loc": (x,y,z), "rot": (rx,ry,rz)})
    """
    action = bpy.data.actions.new(name=name)
    arm_obj.animation_data.action = action
    for frame, bone_map in keyframes:
        for bname, vals in bone_map.items():
            _key_bone(
                action, arm_obj, bname, frame,
                loc=vals.get("loc"),
                rot_deg=vals.get("rot"),
                interp='BEZIER',
            )
    if is_loop:
        for fc in iter_action_fcurves(action):
            for kp in fc.keyframe_points:
                kp.handle_left_type = 'AUTO_CLAMPED'
                kp.handle_right_type = 'AUTO_CLAMPED'
    _finalize_action_to_nla(arm_obj, action)
    return action


def build_all_animations(arm_obj):
    """Cria as 10 Actions obrigatórias em NLA Tracks sincronizadas (30 fps)."""
    arm_obj.animation_data_create()
    _reset_pose(arm_obj)

    P = _pelvis_loc_world
    R = _body_rot

    # 1. idle — loop suave de prontidão esportiva (1.20s = 36 frames)
    _build_pose_sequence(arm_obj, "idle", [
        (0, {
            "Pelvis":  {"loc": P(0, 0, 0.000), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-4, 0, 0)},
            "Head":    {"rot": R(3, 0, 0)},
            "Hand_L":  {"loc": (0.00, 0.00, 0.000)},
            "Hand_R":  {"loc": (0.00, 0.00, 0.000)},
            "Thigh_L": {"rot": (-6, 0, 0)}, "Shin_L": {"rot": (8, 0, 0)},
            "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)},
        }),
        (18, {
            "Pelvis":  {"loc": P(0, 0, -0.022), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-8, 0, 0)},
            "Head":    {"rot": R(6, 0, 0)},
            "Hand_L":  {"loc": (0.00, 0.015, 0.022)},
            "Hand_R":  {"loc": (0.00, 0.015, 0.022)},
            "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)},
            "Thigh_R": {"rot": (-14, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)},
        }),
        (36, {
            "Pelvis":  {"loc": P(0, 0, 0.000), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-4, 0, 0)},
            "Head":    {"rot": R(3, 0, 0)},
            "Hand_L":  {"loc": (0.00, 0.00, 0.000)},
            "Hand_R":  {"loc": (0.00, 0.00, 0.000)},
            "Thigh_L": {"rot": (-6, 0, 0)}, "Shin_L": {"rot": (8, 0, 0)},
            "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)},
        }),
    ], is_loop=True)

    # 2. run — loop enérgico sem bola (calibrado para 2.0 casas/s -> 0.533s = 16 frames)
    _build_pose_sequence(arm_obj, "run", [
        (0, {
            "Pelvis":  {"loc": P(0, 0, -0.012), "rot": R(0, -6, 0)},
            "Torso":   {"rot": R(-16, 12, 0)},
            "Head":    {"rot": R(12, -5, 0)},
            "Hand_L":  {"loc": (-0.01, -0.07, 0.02)},
            "Hand_R":  {"loc": ( 0.01,  0.08, 0.03)},
            "Thigh_L": {"rot": (-40, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Foot_L": {"rot": (10, 0, 0)},
            "Thigh_R": {"rot": ( 32, 0, 0)}, "Shin_R": {"rot": (44, 0, 0)}, "Foot_R": {"rot": (20, 0, 0)},
        }),
        (4, {
            "Pelvis":  {"loc": P(0, 0, 0.028), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-14, 0, 0)},
            "Head":    {"rot": R(10, 0, 0)},
            "Hand_L":  {"loc": (0.00, 0.00, 0.01)},
            "Hand_R":  {"loc": (0.00, 0.00, 0.01)},
            "Thigh_L": {"rot": (-10, 0, 0)}, "Shin_L": {"rot": (28, 0, 0)}, "Foot_L": {"rot": (4, 0, 0)},
            "Thigh_R": {"rot": ( 10, 0, 0)}, "Shin_R": {"rot": (52, 0, 0)}, "Foot_R": {"rot": (14, 0, 0)},
        }),
        (8, {
            "Pelvis":  {"loc": P(0, 0, -0.012), "rot": R(0, 6, 0)},
            "Torso":   {"rot": R(-16, -12, 0)},
            "Head":    {"rot": R(12, 5, 0)},
            "Hand_L":  {"loc": (-0.01,  0.08, 0.03)},
            "Hand_R":  {"loc": ( 0.01, -0.07, 0.02)},
            "Thigh_L": {"rot": ( 32, 0, 0)}, "Shin_L": {"rot": (44, 0, 0)}, "Foot_L": {"rot": (20, 0, 0)},
            "Thigh_R": {"rot": (-40, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)}, "Foot_R": {"rot": (10, 0, 0)},
        }),
        (12, {
            "Pelvis":  {"loc": P(0, 0, 0.028), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-14, 0, 0)},
            "Head":    {"rot": R(10, 0, 0)},
            "Hand_L":  {"loc": (0.00, 0.00, 0.01)},
            "Hand_R":  {"loc": (0.00, 0.00, 0.01)},
            "Thigh_L": {"rot": ( 10, 0, 0)}, "Shin_L": {"rot": (52, 0, 0)}, "Foot_L": {"rot": (14, 0, 0)},
            "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (28, 0, 0)}, "Foot_R": {"rot": (4, 0, 0)},
        }),
        (16, {
            "Pelvis":  {"loc": P(0, 0, -0.012), "rot": R(0, -6, 0)},
            "Torso":   {"rot": R(-16, 12, 0)},
            "Head":    {"rot": R(12, -5, 0)},
            "Hand_L":  {"loc": (-0.01, -0.07, 0.02)},
            "Hand_R":  {"loc": ( 0.01,  0.08, 0.03)},
            "Thigh_L": {"rot": (-40, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Foot_L": {"rot": (10, 0, 0)},
            "Thigh_R": {"rot": ( 32, 0, 0)}, "Shin_R": {"rot": (44, 0, 0)}, "Foot_R": {"rot": (20, 0, 0)},
        }),
    ], is_loop=True)

    # 3. dribble — corrida inclinada conduzindo bola (1.7 casas/s -> 0.60s = 18 frames)
    _build_pose_sequence(arm_obj, "dribble", [
        (0, {
            "Pelvis":  {"loc": P(0, 0, -0.026), "rot": R(0, -8, 0)},
            "Torso":   {"rot": R(-24, 14, 0)},
            "Head":    {"rot": R(18, -5, 0)},
            "Hand_L":  {"loc": (-0.03, -0.04, 0.02)},
            "Hand_R":  {"loc": ( 0.03,  0.06, 0.02)},
            "Thigh_L": {"rot": (-30, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)},
            "Thigh_R": {"rot": ( 20, 0, 0)}, "Shin_R": {"rot": (38, 0, 0)},
        }),
        (9, {
            "Pelvis":  {"loc": P(0, 0, -0.014), "rot": R(0, 8, 0)},
            "Torso":   {"rot": R(-24, -14, 0)},
            "Head":    {"rot": R(18, 5, 0)},
            "Hand_L":  {"loc": (-0.03,  0.06, 0.02)},
            "Hand_R":  {"loc": ( 0.03, -0.04, 0.02)},
            "Thigh_L": {"rot": ( 20, 0, 0)}, "Shin_L": {"rot": (38, 0, 0)},
            "Thigh_R": {"rot": (-30, 0, 0)}, "Shin_R": {"rot": (22, 0, 0)},
        }),
        (18, {
            "Pelvis":  {"loc": P(0, 0, -0.026), "rot": R(0, -8, 0)},
            "Torso":   {"rot": R(-24, 14, 0)},
            "Head":    {"rot": R(18, -5, 0)},
            "Hand_L":  {"loc": (-0.03, -0.04, 0.02)},
            "Hand_R":  {"loc": ( 0.03,  0.06, 0.02)},
            "Thigh_L": {"rot": (-30, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)},
            "Thigh_R": {"rot": ( 20, 0, 0)}, "Shin_R": {"rot": (38, 0, 0)},
        }),
    ], is_loop=True)

    # 4. trap_pause — amortecimento de domínio (EXATO: 0.20s = 6.0 frames)
    _build_pose_sequence(arm_obj, "trap_pause", [
        (0.0, {
            "Pelvis":  {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-8, 0, 0)},
            "Head":    {"rot": R(6, 0, 0)},
            "Hand_L":  {"loc": (-0.02, 0.02, 0.01)},
            "Hand_R":  {"loc": ( 0.02, 0.02, 0.01)},
            "Thigh_R": {"rot": (-28, 0, 0)}, "Shin_R": {"rot": (32, 0, 0)}, "Foot_R": {"rot": (-12, 0, 0)},
        }),
        (3.0, {
            "Pelvis":  {"loc": P(0, -0.01, -0.045), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-18, 0, 0)},
            "Head":    {"rot": R(14, 0, 0)},
            "Hand_L":  {"loc": (-0.04, 0.03, -0.02)},
            "Hand_R":  {"loc": ( 0.04, 0.03, -0.02)},
            "Thigh_L": {"rot": (-20, 0, 0)}, "Shin_L": {"rot": (26, 0, 0)},
            "Thigh_R": {"rot": (-12, 0, 0)}, "Shin_R": {"rot": (20, 0, 0)}, "Foot_R": {"rot": (0, 0, 0)},
        }),
        (6.0, {
            "Pelvis":  {"loc": P(0, 0, -0.012), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-10, 0, 0)},
            "Head":    {"rot": R(8, 0, 0)},
            "Hand_L":  {"loc": (0.00, 0.00, 0.00)},
            "Hand_R":  {"loc": (0.00, 0.00, 0.00)},
            "Thigh_L": {"rot": (-8, 0, 0)}, "Shin_L": {"rot": (10, 0, 0)},
            "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)},
        }),
    ])

    # 5. windup_pass — preparo de passe rasteiro (EXATO: 0.28s = 8.4 frames)
    _build_pose_sequence(arm_obj, "windup_pass", [
        (0.0, {
            "Pelvis":  {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-4, 0, 0)},
            "Hand_L":  {"loc": (0, 0, 0)},
            "Hand_R":  {"loc": (0, 0, 0)},
            "Thigh_R": {"rot": (0, 0, 0)}, "Shin_R": {"rot": (0, 0, 0)}, "Foot_R": {"rot": (0, 0, 0)},
        }),
        (8.4, {
            "Pelvis":  {"loc": P(0, 0, -0.025), "rot": R(0, -14, 0)},
            "Torso":   {"rot": R(-6, 12, 0)},
            "Head":    {"rot": R(6, -2, 0)},
            "Hand_L":  {"loc": (-0.05, 0.06, 0.02)},
            "Hand_R":  {"loc": ( 0.04, -0.06, 0.01)},
            "Thigh_L": {"rot": (-12, 0, 0)}, "Shin_L": {"rot": (16, 0, 0)},
            "Thigh_R": {"rot": ( 28, -22, -8)}, "Shin_R": {"rot": (30, 0, 0)}, "Foot_R": {"rot": (0, -25, 0)},
        }),
    ])

    # 6. windup_shot — preparo de chute (EXATO: 0.35s = 10.5 frames)
    _build_pose_sequence(arm_obj, "windup_shot", [
        (0.0, {
            "Pelvis":  {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-4, 0, 0)},
            "Hand_L":  {"loc": (0, 0, 0)},
            "Hand_R":  {"loc": (0, 0, 0)},
            "Thigh_R": {"rot": (0, 0, 0)}, "Shin_R": {"rot": (0, 0, 0)},
        }),
        (10.5, {
            "Pelvis":  {"loc": P(0, -0.01, -0.032), "rot": R(0, -20, -4)},
            "Torso":   {"rot": R(8, 24, 4)},
            "Head":    {"rot": R(-4, -4, 0)},
            "Hand_L":  {"loc": (-0.06, 0.11, 0.06)},
            "Hand_R":  {"loc": ( 0.06, -0.10, 0.04)},
            "Thigh_L": {"rot": (-16, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)},
            "Thigh_R": {"rot": ( 48, -6, 0)}, "Shin_R": {"rot": (56, 0, 0)}, "Foot_R": {"rot": (18, 0, 0)},
        }),
    ])

    # 7. windup_lob — preparo amplo de passe alto / bombeta (EXATO: 0.50s = 15.0 frames)
    _build_pose_sequence(arm_obj, "windup_lob", [
        (0.0, {
            "Pelvis":  {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-4, 0, 0)},
            "Hand_L":  {"loc": (0, 0, 0)},
            "Hand_R":  {"loc": (0, 0, 0)},
            "Thigh_R": {"rot": (0, 0, 0)}, "Shin_R": {"rot": (0, 0, 0)},
        }),
        (7.5, {
            "Pelvis":  {"loc": P(0, -0.02, -0.040), "rot": R(0, -16, -6)},
            "Torso":   {"rot": R(10, 18, 6)},
            "Hand_L":  {"loc": (-0.07, 0.09, 0.08)},
            "Hand_R":  {"loc": ( 0.07, -0.08, 0.07)},
            "Thigh_L": {"rot": (-18, 0, 0)}, "Shin_L": {"rot": (24, 0, 0)},
            "Thigh_R": {"rot": ( 34, -4, 0)}, "Shin_R": {"rot": (42, 0, 0)},
        }),
        (15.0, {
            "Pelvis":  {"loc": P(0, -0.02, -0.048), "rot": R(0, -26, -8)},
            "Torso":   {"rot": R(18, 30, 8)},
            "Head":    {"rot": R(-10, -6, 0)},
            "Hand_L":  {"loc": (-0.09, 0.13, 0.11)},
            "Hand_R":  {"loc": ( 0.09, -0.13, 0.09)},
            "Thigh_L": {"rot": (-22, 0, 0)}, "Shin_L": {"rot": (28, 0, 0)},
            "Thigh_R": {"rot": ( 56, -8, 0)}, "Shin_R": {"rot": (66, 0, 0)}, "Foot_R": {"rot": (24, 0, 0)},
        }),
    ])

    # 8. kick — impacto e follow-through do chute/passe (0.40s = 12 frames)
    _build_pose_sequence(arm_obj, "kick", [
        (0.0, {
            "Pelvis":  {"loc": P(0, 0, -0.030), "rot": R(0, -18, -4)},
            "Torso":   {"rot": R(6, 22, 4)},
            "Hand_L":  {"loc": (-0.06, 0.10, 0.06)},
            "Hand_R":  {"loc": ( 0.06, -0.10, 0.03)},
            "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (20, 0, 0)},
            "Thigh_R": {"rot": ( 48, -6, 0)}, "Shin_R": {"rot": (54, 0, 0)},
        }),
        (3.0, {  # Impacto
            "Pelvis":  {"loc": P(0, 0.03, -0.012), "rot": R(0, 8, 0)},
            "Torso":   {"rot": R(-16, -10, -2)},
            "Head":    {"rot": R(12, 4, 0)},
            "Hand_L":  {"loc": (-0.04, -0.04, 0.02)},
            "Hand_R":  {"loc": ( 0.04,  0.07, 0.04)},
            "Thigh_L": {"rot": (-10, 0, 0)}, "Shin_L": {"rot": (10, 0, 0)},
            "Thigh_R": {"rot": (-42, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)}, "Foot_R": {"rot": (18, 0, 0)},
        }),
        (7.0, {  # Follow-through amplo
            "Pelvis":  {"loc": P(0, 0.04, 0.010), "rot": R(0, 20, 4)},
            "Torso":   {"rot": R(-22, -24, -4)},
            "Head":    {"rot": R(14, 8, 0)},
            "Hand_L":  {"loc": (-0.05, -0.09, 0.04)},
            "Hand_R":  {"loc": ( 0.06,  0.11, 0.07)},
            "Thigh_L": {"rot": (  4, 0, 0)}, "Shin_L": {"rot": (12, 0, 0)},
            "Thigh_R": {"rot": (-74, 6, 0)}, "Shin_R": {"rot": (10, 0, 0)}, "Foot_R": {"rot": (14, 0, 0)},
        }),
        (12.0, {  # Retorno estável
            "Pelvis":  {"loc": P(0, 0, 0.000), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-4, 0, 0)},
            "Head":    {"rot": R(3, 0, 0)},
            "Hand_L":  {"loc": (0, 0, 0)},
            "Hand_R":  {"loc": (0, 0, 0)},
            "Thigh_L": {"rot": (-6, 0, 0)}, "Shin_L": {"rot": (8, 0, 0)},
            "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)},
        }),
    ])

    # 9. slide_tackle — carrinho deslizando no gramado (4.0 casas/s -> 0.60s = 18 frames)
    _build_pose_sequence(arm_obj, "slide_tackle", [
        (0.0, {
            "Pelvis":  {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-12, 0, 0)},
            "Hand_L":  {"loc": (0, 0, 0)},
            "Hand_R":  {"loc": (0, 0, 0)},
            "Thigh_L": {"rot": (-10, 0, 0)}, "Shin_L": {"rot": (16, 0, 0)},
            "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (16, 0, 0)},
        }),
        (4.0, {
            "Pelvis":  {"loc": P(0, -0.08, -0.155), "rot": R(64, -6, -8)},
            "Torso":   {"rot": R(8, 6, 4)},
            "Head":    {"rot": R(-46, 0, 0)},
            "Hand_L":  {"loc": (-0.06, -0.10, -0.03)},
            "Hand_R":  {"loc": ( 0.06,  0.08,  0.03)},
            # Perna direita estendida baixa à frente (+Y); esquerda dobrada
            "Thigh_L": {"rot": (-36, 0, 18)}, "Shin_L": {"rot": (92, 0, 0)},
            "Thigh_R": {"rot": (-62, 0,  0)}, "Shin_R": {"rot": ( 4, 0, 0)}, "Foot_R": {"rot": (16, 0, 0)},
        }),
        (14.0, {
            "Pelvis":  {"loc": P(0, -0.08, -0.160), "rot": R(68, -8, -10)},
            "Torso":   {"rot": R(10, 8, 5)},
            "Head":    {"rot": R(-48, 0, 0)},
            "Hand_L":  {"loc": (-0.07, -0.11, -0.04)},
            "Hand_R":  {"loc": ( 0.07,  0.09,  0.03)},
            "Thigh_L": {"rot": (-40, 0, 20)}, "Shin_L": {"rot": (96, 0, 0)},
            "Thigh_R": {"rot": (-66, 0,  0)}, "Shin_R": {"rot": ( 4, 0, 0)}, "Foot_R": {"rot": (20, 0, 0)},
        }),
        (18.0, {
            "Pelvis":  {"loc": P(0, 0, 0.00), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-6, 0, 0)},
            "Head":    {"rot": R(4, 0, 0)},
            "Hand_L":  {"loc": (0, 0, 0)},
            "Hand_R":  {"loc": (0, 0, 0)},
            "Thigh_L": {"rot": (-6, 0, 0)}, "Shin_L": {"rot": (8, 0, 0)},
            "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (8, 0, 0)},
        }),
    ])

    # 10. gk_dive — salto lateral horizontal ("Ponte / Defesa Elástica", 0.60s = 18 frames)
    _build_pose_sequence(arm_obj, "gk_dive", [
        (0.0, {
            "Pelvis":  {"loc": P(0.00, 0, -0.03), "rot": R(0, 0, 0)},
            "Torso":   {"rot": R(-10, 0, 0)},
            "Hand_L":  {"loc": (-0.03, 0.03, 0.02)},
            "Hand_R":  {"loc": ( 0.03, 0.03, 0.02)},
            "Thigh_L": {"rot": (-22, 0, 0)}, "Shin_L": {"rot": (30, 0, 0)},
            "Thigh_R": {"rot": (-22, 0, 0)}, "Shin_R": {"rot": (30, 0, 0)},
        }),
        (5.0, {  # Impulso e extensão elástica horizontal para +X (roll Z < 0 leva topo para +X!)
            "Pelvis":  {"loc": P(-0.08, 0, 0.14), "rot": R(0, 0, -68)},
            "Torso":   {"rot": R(0, 0, -10)},
            "Head":    {"rot": R(-6, 0, 22)},
            "Hand_L":  {"loc": ( 0.10, 0.06, 0.54)},
            "Hand_R":  {"loc": (-0.10, 0.06, 0.58)},
            "Thigh_L": {"rot": (-14, 0, 6)}, "Shin_L": {"rot": (22, 0, 0)},
            "Thigh_R": {"rot": (  8, 0, -6)}, "Shin_R": {"rot": (10, 0, 0)},
        }),
        (12.0, {  # Pico horizontal da ponte (paralelo ao gramado, cabeça e mãos em +X)
            "Pelvis":  {"loc": P(-0.02, 0, 0.08), "rot": R(0, 0, -86)},
            "Torso":   {"rot": R(0, 0, -6)},
            "Head":    {"rot": R(-4, 0, 16)},
            "Hand_L":  {"loc": ( 0.11, 0.06, 0.60)},
            "Hand_R":  {"loc": (-0.11, 0.06, 0.64)},
            "Thigh_L": {"rot": (-10, 0, 8)}, "Shin_L": {"rot": (14, 0, 0)},
            "Thigh_R": {"rot": ( 12, 0, -8)}, "Shin_R": {"rot": (10, 0, 0)},
        }),
        (18.0, {  # Amortecimento na queda lateral
            "Pelvis":  {"loc": P(0.02, 0, -0.10), "rot": R(0, 0, -84)},
            "Torso":   {"rot": R(0, 0, 4)},
            "Head":    {"rot": R(0, 0, 14)},
            "Hand_L":  {"loc": ( 0.09, 0.05, 0.50)},
            "Hand_R":  {"loc": (-0.09, 0.05, 0.54)},
            "Thigh_L": {"rot": (-16, 0, 0)}, "Shin_L": {"rot": (26, 0, 0)},
            "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)},
        }),
    ])

    # Deixa a Action "idle" ativa por padrão para preview imediato no viewport
    idle_act = bpy.data.actions.get("idle")
    arm_obj.animation_data.action = idle_act
    if idle_act is not None and hasattr(arm_obj.animation_data, "action_slot") and getattr(idle_act, "slots", None):
        arm_obj.animation_data.action_slot = idle_act.slots[0]
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = 36
    bpy.context.scene.frame_set(0)


# =============================================================================
# 9. SETUP DE LUZ / CÂMERA DE ESTÚDIO E EXPORTAÇÃO GLTF 2.0 (GODOT 4)
# =============================================================================

def setup_preview_studio():
    """Adiciona câmera frontal-3/4 e iluminação suave apenas para pré-visualização."""
    col_prev = ensure_collection("99_PreviewStudio")

    # Luz principal quente
    key_data = bpy.data.lights.new("Preview_Key", type='AREA')
    key_data.energy = 85.0
    key_data.size = 2.0
    key = bpy.data.objects.new("Preview_Key", key_data)
    key.location = (1.6, 2.2, 2.4)
    key.rotation_euler = (math.radians(52.0), 0.0, math.radians(144.0))
    col_prev.objects.link(key)

    # Luz de preenchimento fria suave
    fill_data = bpy.data.lights.new("Preview_Fill", type='AREA')
    fill_data.energy = 30.0
    fill_data.color = (0.85, 0.92, 1.0)
    fill_data.size = 2.2
    fill = bpy.data.objects.new("Preview_Fill", fill_data)
    fill.location = (-1.8, 1.6, 1.6)
    fill.rotation_euler = (math.radians(66.0), 0.0, math.radians(-132.0))
    col_prev.objects.link(fill)

    # Câmera olhando para a frente (+Y) do personagem
    cam_data = bpy.data.cameras.new("Preview_Camera")
    cam_data.lens = 50.0
    cam = bpy.data.objects.new("Preview_Camera", cam_data)
    cam.location = (0.75, 2.15, 0.72)
    direction = Vector((0.0, 0.0, 0.48)) - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    col_prev.objects.link(cam)
    bpy.context.scene.camera = cam

    # Fundo claro neutro para visualização limpa
    world = bpy.data.worlds.new("Preview_World")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.88, 0.91, 0.95, 1.0)
        bg.inputs["Strength"].default_value = 0.75


def export_atleta_glb(filepath=None):
    """
    Exporta o atleta modular (com todas as coleções modulares, Rig_Atleta e
    NLA Tracks sincronizadas) para GLB compatível com Godot 4.

    Ignora automaticamente a coleção 99_PreviewStudio (câmera e luzes).
    """
    if filepath is None:
        filepath = bpy.path.abspath("//atleta_modular.glb")

    # Seleciona apenas malhas das coleções de produção + Armature (salva visibilidade para restaurar)
    bpy.ops.object.select_all(action='DESELECT')
    target_cols = ("01_BaseBody", "02_HairStyles", "03_Accessories")
    saved_vis = {}
    for cname in target_cols:
        col = bpy.data.collections.get(cname)
        if col is None:
            continue
        for obj in col.objects:
            if obj.type in ('MESH', 'ARMATURE'):
                saved_vis[obj.name] = (obj.hide_viewport, obj.hide_get())
                obj.hide_viewport = False
                obj.hide_set(False)
                obj.select_set(True)

    arm_obj = bpy.data.objects.get("Rig_Atleta")
    if arm_obj is not None:
        bpy.context.view_layer.objects.active = arm_obj
        # Restaura pose de repouso antes de exportar
        _reset_pose(arm_obj)

    export_kwargs = dict(
        filepath=filepath,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_skins=True,
        export_animations=True,
        export_def_bones=False,
        export_materials='EXPORT',
    )

    # Suporta Blender 4.x e 5.x (export_animation_mode='NLA_TRACKS' separa cada Action)
    props = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}
    if "export_animation_mode" in props:
        export_kwargs["export_animation_mode"] = 'NLA_TRACKS'
    if "export_nla_strips" in props:
        export_kwargs["export_nla_strips"] = True
    if "export_nla_strips_merged_animation_name" in props:
        export_kwargs["export_nla_strips_merged_animation_name"] = ""

    bpy.ops.export_scene.gltf(**export_kwargs)

    # Restaura visibilidade original do viewport
    for oname, (hv, hg) in saved_vis.items():
        o = bpy.data.objects.get(oname)
        if o is not None:
            o.hide_viewport = hv
            o.hide_set(hg)

    print(f"[Tabletop Soccer] Exportado com sucesso: {filepath}")
    return filepath


# =============================================================================
# 10. MONTAGEM COMPLETA
# =============================================================================

def build_atleta_modular():
    """Pipeline principal: limpa a cena, constrói coleções, rig, animações e preview."""
    clear_scene()
    mats = create_materials()

    col_base = ensure_collection("01_BaseBody")
    col_hair = ensure_collection("02_HairStyles")
    col_acc = ensure_collection("03_Accessories")

    # --- 01_BaseBody ---
    head = build_head(col_base, mats["MAT_Skin"])
    ear_l = build_ear("Ear_L", -1.0, col_base, mats["MAT_Skin"])
    ear_r = build_ear("Ear_R",  1.0, col_base, mats["MAT_Skin"])
    face_decal = build_face_decal(col_base, mats["MAT_Face"])

    torso = build_torso_jersey(col_base, mats["MAT_Jersey"])
    num_front = build_number_patch("Number_Front", True, col_base, mats["MAT_Number"])
    num_back = build_number_patch("Number_Back", False, col_base, mats["MAT_Number"])
    shorts = build_shorts(col_base, mats["MAT_Shorts"])

    hand_l = build_hand("Hand_L", -1.0, col_base, mats["MAT_Skin"])
    hand_r = build_hand("Hand_R",  1.0, col_base, mats["MAT_Skin"])
    glove_l = build_gk_glove("GK_Glove_L", -1.0, col_base, mats["MAT_Glove_L"])
    glove_r = build_gk_glove("GK_Glove_R",  1.0, col_base, mats["MAT_Glove_R"])

    thigh_l = build_thigh("Leg_Thigh_L", -1.0, col_base, mats["MAT_Skin"])
    thigh_r = build_thigh("Leg_Thigh_R",  1.0, col_base, mats["MAT_Skin"])
    sock_l = build_sock("Sock_L", -1.0, col_base, mats["MAT_Sock_L"])
    sock_r = build_sock("Sock_R",  1.0, col_base, mats["MAT_Sock_R"])
    kneepad_l = build_kneepad("KneePad_L", -1.0, col_base, mats["MAT_KneePad_L"])
    kneepad_r = build_kneepad("KneePad_R",  1.0, col_base, mats["MAT_KneePad_R"])
    cleat_l = build_cleat("Cleat_L", -1.0, col_base, mats["MAT_Cleat_L"])
    cleat_r = build_cleat("Cleat_R",  1.0, col_base, mats["MAT_Cleat_R"])

    # --- 02_HairStyles ---
    hair_fringe = build_hair_fringe(col_hair, mats["MAT_Hair"])
    hair_spiky = build_hair_spiky(col_hair, mats["MAT_Hair"])
    hair_curly = build_hair_curly(col_hair, mats["MAT_Hair"])

    # --- 03_Accessories ---
    acc_headband, acc_knot = build_acc_headband(col_acc, mats["MAT_Accessory_A"], mats["MAT_Accessory_B"])
    acc_cap = build_acc_cap_back(col_acc, mats["MAT_Accessory_A"], mats["MAT_Accessory_B"])
    acc_visor = build_acc_visor(col_acc, mats["MAT_Accessory_A"], mats["MAT_Accessory_B"])
    acc_goggles = build_acc_goggles_up(col_acc, mats["MAT_Accessory_A"], mats["MAT_Accessory_B"])
    acc_nose = _build_face_tape("Acc_NoseTape", 0.0, -5.5, 0.0, 0.032, 0.012, col_acc, mats["MAT_Accessory_B"])
    acc_cheek = _build_face_tape("Acc_CheekTape", 22.0, -14.5, -26.0, 0.028, 0.011, col_acc, mats["MAT_Accessory_B"])

    # --- Armature & Skinning explícito ---
    arm_obj = build_armature(col_base)

    for obj in (head, ear_l, ear_r, face_decal):
        bind_rigid(obj, arm_obj, "Head")
    for obj in (torso, num_front, num_back):
        bind_rigid(obj, arm_obj, "Torso")
    bind_shorts_weighted(shorts, arm_obj)

    bind_rigid(hand_l, arm_obj, "Hand_L")
    bind_rigid(hand_r, arm_obj, "Hand_R")
    bind_rigid(glove_l, arm_obj, "Hand_L")
    bind_rigid(glove_r, arm_obj, "Hand_R")

    bind_rigid(thigh_l, arm_obj, "Thigh_L")
    bind_rigid(thigh_r, arm_obj, "Thigh_R")
    bind_rigid(sock_l, arm_obj, "Shin_L")
    bind_rigid(sock_r, arm_obj, "Shin_R")
    bind_rigid(kneepad_l, arm_obj, "Shin_L")
    bind_rigid(kneepad_r, arm_obj, "Shin_R")
    bind_rigid(cleat_l, arm_obj, "Foot_L")
    bind_rigid(cleat_r, arm_obj, "Foot_R")

    for obj in (hair_fringe, hair_spiky, hair_curly):
        bind_rigid(obj, arm_obj, "HairSocket")
    for obj in (acc_headband, acc_knot, acc_cap, acc_visor, acc_goggles):
        bind_rigid(obj, arm_obj, "HeadAccSocket")
    for obj in (acc_nose, acc_cheek):
        bind_rigid(obj, arm_obj, "FaceAccSocket")

    # --- Animações (30 fps -> NLA Tracks) ---
    build_all_animations(arm_obj)

    # --- Visibilidade inicial limpa para showcase (todas as peças continuam no GLB) ---
    for obj in (glove_l, glove_r, hair_spiky, hair_curly, acc_cap, acc_visor, acc_goggles, acc_cheek):
        obj.hide_set(True)
        obj.hide_render = True

    setup_preview_studio()
    print("[Tabletop Soccer] Personagem modular construído com sucesso!")


if __name__ == "__main__":
    build_atleta_modular()
    # Descomente a linha abaixo para exportar automaticamente ao rodar o script:
    # export_atleta_glb()
