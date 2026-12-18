#!/usr/bin/env python3
"""M9 Blender 高模 PBR 程序化建模：機器人 / 巨型機甲 / Boss -> GLB。

用法（本機或 CI）：
  blender -b --factory-startup -P tools/blender/build_models.py
輸出 assets/models/{robot,mech,boss}.glb（PBR 貼圖內嵌）。

設計座標沿用 Godot 空間（x 右、y 上、z 前/面朝 +z），轉 Blender (x,-z,y)。
機器人七部位掛載點 Mount_<part> 與 M8 robot_builder 位置一致，裝備掛載不變。
材質：Principled BSDF + 程序化產生 albedo/roughness/metallic/normal 貼圖
（面板刻線、磨損、噪點），glTF 匯出自動打包。無外部資產、無授權問題。
"""
import base64
import json
import math
import os
import random
import sys
import tempfile

import bpy
from mathutils import Euler, Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "models")
os.makedirs(OUT, exist_ok=True)

# Godot -> Blender 座標轉換矩陣 C：(x,y,z)_godot -> (x,-z,y)_blender
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def P(x, y, z):
    return Vector((x, -z, y))


def S(sx, sy, sz):
    return (sx, sz, sy)


def rot_matrix(rot_deg):
    if rot_deg == (0, 0, 0):
        return Matrix.Identity(3)
    r = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix()
    return C @ r @ C.transposed()


# ---------------------------------------------------------------- 貼圖產生
def _noise_grid(rng, cells):
    return [[rng.random() for _ in range(cells + 1)] for _ in range(cells + 1)]


def _sample(grid, u, v):
    cells = len(grid) - 1
    x, y = u * cells, v * cells
    x0, y0 = int(x) % cells, int(y) % cells
    x1, y1 = (x0 + 1) % cells, (y0 + 1) % cells
    fx, fy = x - int(x), y - int(y)
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = grid[y0][x0] * (1 - fx) + grid[y0][x1] * fx
    b = grid[y1][x0] * (1 - fx) + grid[y1][x1] * fx
    return a * (1 - fy) + b * fy


def make_pbr_textures(name, base_rough=0.34, seed=7, size=256):
    """產生 albedo(灰階細節)/roughness/metallic/normal 四張貼圖，回傳 bpy images。"""
    rng = random.Random(seed)
    g1, g2, g3 = _noise_grid(rng, 8), _noise_grid(rng, 32), _noise_grid(rng, 128)
    height = [0.0] * (size * size)
    alb = [0.0] * (size * size * 4)
    rgh = [0.0] * (size * size * 4)
    met = [0.0] * (size * size * 4)
    panel = 128  # 面板格線間距 px
    for y in range(size):
        for x in range(size):
            u, v = x / size, y / size
            n = 0.55 * _sample(g1, u, v) + 0.3 * _sample(g2, u, v) + 0.15 * _sample(g3, u, v)
            groove = 0.0
            if x % panel < 2 or y % panel < 2:
                groove = 1.0
            rivet = 0.0
            rx, ry = x % panel, y % panel
            if (rx - 10) ** 2 + (ry - 10) ** 2 < 9 or (rx - panel + 10) ** 2 + (ry - 10) ** 2 < 9:
                rivet = 1.0
            wear = max(0.0, n - 0.72) * 2.2  # 磨損亮斑
            i = y * size + x
            height[i] = 0.6 + 0.25 * (n - 0.5) - 0.55 * groove + 0.3 * rivet
            a = 0.86 + 0.14 * (n - 0.5) - 0.38 * groove + 0.10 * wear + 0.12 * rivet
            r = base_rough + 0.10 + 0.28 * (n - 0.5) + 0.18 * groove - 0.12 * wear
            m = 0.40 + 0.25 * wear - 0.15 * groove
            alb[i * 4:i * 4 + 4] = [a, a, a, 1.0]
            rgh[i * 4:i * 4 + 4] = [r, r, r, 1.0]
            met[i * 4:i * 4 + 4] = [m, m, m, 1.0]
    nrm = [0.0] * (size * size * 4)
    strength = 2.4
    for y in range(size):
        for x in range(size):
            hl = height[y * size + (x - 1) % size]
            hr = height[y * size + (x + 1) % size]
            hd = height[((y - 1) % size) * size + x]
            hu = height[((y + 1) % size) * size + x]
            nx, ny, nz = (hl - hr) * strength, (hd - hu) * strength, 1.0
            ln = math.sqrt(nx * nx + ny * ny + nz * nz)
            i = (y * size + x) * 4
            nrm[i:i + 4] = [nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5, 1.0]

    def img(suffix, pixels, srgb):
        im = bpy.data.images.new(name + suffix, size, size, alpha=True)
        # 注意：設定 colorspace 會清空 generated image 像素，必須先設再寫入
        im.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        im.pixels.foreach_set(pixels)
        im.update()
        im.pack()
        return im

    return {
        "albedo": img("_albedo", alb, True),
        "rough": img("_rough", rgh, False),
        "metal": img("_metal", met, False),
        "normal": img("_normal", nrm, False),
    }


def load_external_textures():
    """M18 B型裝甲細節貼圖：ambientCG MetalPlates013（CC0）512px 四圖，
    以 base64 JSON 入 repo（GitHub App 不能推二進位），CI/本機皆可重建。
    albedo 已去色提亮作細節乘算層，部位色由材質 Base Color 決定。"""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                        "textures", "metal_detail_b64.json")
    if not os.path.exists(path):
        print("WARN external textures missing, fallback procedural")
        return None
    data = json.load(open(path))
    out = {}
    tmp = tempfile.mkdtemp(prefix="btex_")
    for key, b64 in data.items():
        fp = os.path.join(tmp, key + ".jpg")
        open(fp, "wb").write(base64.b64decode(b64))
        im = bpy.data.images.load(fp)
        im.name = "bmetal_" + key
        im.colorspace_settings.name = "sRGB" if key == "albedo" else "Non-Color"
        im.pack()
        out[key] = im
    print("external PBR textures loaded:", sorted(out))
    return out


def make_material(name, color, textures=None, metallic=0.85, roughness=0.34,
                  emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if textures:
        nt = mat.node_tree
        def tex(image, socket, x, y):
            node = nt.nodes.new("ShaderNodeTexImage")
            node.image = image
            node.location = (x, y)
            nt.links.new(node.outputs["Color"], bsdf.inputs[socket])
            return node
        tex(textures["albedo"], "Base Color", -700, 300)
        # baseColorFactor 乘貼圖：必須用 ShaderNodeMix，舊 MixRGB 匯出器不認
        # （M18實測：MixRGB 匯出的 GLB 無 baseColorFactor，顏色全失只剩灰貼圖）
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        mix.inputs[7].default_value = (*color, 1.0)
        mix.location = (-420, 300)
        alb_node = [n for n in nt.nodes if n.type == "TEX_IMAGE"][0]
        nt.links.new(alb_node.outputs["Color"], mix.inputs[6])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        tex(textures["rough"], "Roughness", -700, 0)
        tex(textures["metal"], "Metallic", -700, -260)
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.85
        nmap.location = (-420, -520)
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = textures["normal"]
        ntex.location = (-700, -520)
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


# ---------------------------------------------------------------- 幾何工具
def box_uv(obj):
    """依面法線軸投影 UV（面板貼圖密度一致）。"""
    mesh = obj.data
    uv = mesh.uv_layers.new(name="UVMap")
    scale = 0.55
    for poly in mesh.polygons:
        n = poly.normal
        axis = max(range(3), key=lambda i: abs(n[i]))
        others = [i for i in range(3) if i != axis]
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            uv.data[li].uv = (v[others[0]] * scale + 0.5, v[others[1]] * scale + 0.5)


def finish(obj, parent, mat, smooth=False):
    if mat:
        obj.data.materials.append(mat)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    box_uv(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def add_box(parent, size, pos, mat, rot=(0, 0, 0), name="", bevel=0.035):
    bpy.ops.mesh.primitive_cube_add(location=P(*pos))
    obj = bpy.context.active_object
    obj.dimensions = S(*size)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if rot != (0, 0, 0):
        obj.rotation_euler = rot_matrix(rot).to_euler()
    bw = min(bevel, min(size) * 0.22)
    if bw > 0.004:
        mod = obj.modifiers.new("bev", "BEVEL")
        mod.width = bw
        mod.segments = 1
    if name:
        obj.name = name
    return finish(obj, parent, mat)


def add_cyl(parent, r_top, r_bottom, h, pos, mat, rot=(0, 0, 0), name="", verts=18):
    # Godot CylinderMesh 軸向 Y；Blender 圓柱軸向 Z，經 C 轉換後對齊
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r_bottom, radius2=r_top,
                                    depth=h, location=P(*pos))
    obj = bpy.context.active_object
    base = Matrix.Rotation(math.radians(90), 3, "X")  # Blender Z 軸 -> Godot Y 軸對應
    obj.rotation_euler = (rot_matrix(rot) @ base).to_euler()
    if name:
        obj.name = name
    return finish(obj, parent, mat, smooth=True)


def add_sphere(parent, r, pos, mat, scale=(1, 1, 1), name=""):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=P(*pos),
                                         segments=20, ring_count=12)
    obj = bpy.context.active_object
    obj.scale = S(*scale)
    if name:
        obj.name = name
    return finish(obj, parent, mat, smooth=True)


def add_torus(parent, inner, outer, pos, mat, rot=(0, 0, 0), name=""):
    bpy.ops.mesh.primitive_torus_add(major_radius=(inner + outer) / 2,
                                     minor_radius=(outer - inner) / 2,
                                     major_segments=28, minor_segments=10,
                                     location=P(*pos))
    obj = bpy.context.active_object
    # Godot TorusMesh 環面在 XZ 平面（軸 Y）；Blender torus 環面 XY（軸 Z）
    base = Matrix.Rotation(math.radians(90), 3, "X")
    obj.rotation_euler = (rot_matrix(rot) @ base).to_euler()
    if name:
        obj.name = name
    return finish(obj, parent, mat, smooth=True)


def add_prism(parent, size, pos, mat, rot=(0, 0, 0), name=""):
    # 以倒角薄盒近似楔形裝甲尖
    return add_box(parent, size, pos, mat, rot, name, bevel=min(size) * 0.3)


def armor_plate(parent, size, pos, mat, glow, dark, rot=(0, 0, 0)):
    """分層裝甲：主板 + 斜切下緣 + 發光飾條 + 刻線（對應 M8 art_kit）。"""
    grp = add_empty(parent, pos, rot)
    add_box(grp, size, (0, 0, 0), mat)
    add_box(grp, (size[0] * 0.92, size[1] * 0.22, size[2] * 0.7),
            (0, -size[1] * 0.52, size[2] * 0.1), dark, (18, 0, 0))
    add_box(grp, (size[0] * 0.8, 0.035, 0.03),
            (0, size[1] * 0.34, size[2] / 2 + 0.012), glow)
    add_box(grp, (size[0] * 0.62, 0.025, 0.02),
            (0, -size[1] * 0.18, size[2] / 2 + 0.01), dark)
    return grp


def vents(parent, pos, width, count, mat, rot=(0, 0, 0)):
    grp = add_empty(parent, pos, rot)
    for i in range(count):
        add_box(grp, (width, 0.045, 0.035), (0, (i - (count - 1) / 2) * 0.11, 0), mat)
    return grp


def thruster(parent, pos, scale_f, body, flame, name="ThrusterFlame"):
    grp = add_empty(parent, pos)
    add_cyl(grp, 0.16 * scale_f, 0.27 * scale_f, 0.36 * scale_f, (0, 0, 0), body)
    add_torus(grp, 0.2 * scale_f, 0.27 * scale_f, (0, -0.16 * scale_f, 0), body)
    add_cyl(grp, 0.17 * scale_f, 0.02, 0.66 * scale_f,
            (0, -0.48 * scale_f, 0), flame, name=name)
    add_cyl(grp, 0.09 * scale_f, 0.01, 0.44 * scale_f,
            (0, -0.4 * scale_f, 0), flame)
    return grp


def add_empty(parent, pos=(0, 0, 0), rot=(0, 0, 0), name=""):
    obj = bpy.data.objects.new(name or "Empty", None)
    bpy.context.collection.objects.link(obj)
    obj.location = P(*pos)
    if rot != (0, 0, 0):
        obj.rotation_euler = rot_matrix(rot).to_euler()
    if parent is not None:
        obj.parent = parent
        # parent 已在場景座標，設定 parent 後保持世界變換
        obj.matrix_parent_inverse = parent.matrix_world.inverted()
    return obj


def piston(parent, pos, length, mat_outer, mat_inner, rot=(0, 0, 0)):
    grp = add_empty(parent, pos, rot)
    add_cyl(grp, 0.07, 0.07, length * 0.55, (0, length * 0.22, 0), mat_outer)
    add_cyl(grp, 0.045, 0.045, length * 0.55, (0, -length * 0.22, 0), mat_inner)
    return grp


# ---------------------------------------------------------------- 材質組
class Mats:
    def __init__(self):
        tex_armor = make_pbr_textures("armor", base_rough=0.55, seed=11) # M10 動畫風：低金屬高粗糙近賽璐璐
        tex_dark = make_pbr_textures("dark", base_rough=0.48, seed=23)
        self.tex = tex_armor
        self.dark = make_material("dark_frame", (0.10, 0.11, 0.15), tex_dark, 0.7, 0.48)
        self.joint = make_material("joint_metal", (0.42, 0.46, 0.54), tex_dark, 0.92, 0.26)
        self.glow = make_material("glow_cyan", (0.1, 0.5, 0.6), None, 0.1, 0.2,
                                  emission=(0.25, 0.9, 1.0), emission_strength=2.6)
        self.accent = make_material("glow_orange", (0.6, 0.3, 0.05), None, 0.1, 0.2,
                                    emission=(1.0, 0.62, 0.15), emission_strength=1.8)
        self.glow_red = make_material("glow_red", (0.6, 0.08, 0.04), None, 0.1, 0.2,
                                      emission=(1.0, 0.25, 0.1), emission_strength=2.7)
        self.white = make_material("armor_white", (0.88, 0.90, 0.94), tex_armor)
        self.blue = make_material("armor_blue", (0.16, 0.42, 0.85), tex_armor)
        self.red = make_material("armor_red", (0.55, 0.10, 0.14), tex_armor, roughness=0.42)

    def part(self, part_id, color):
        return make_material("armor_" + part_id, color, self.tex, metallic=0.25, roughness=0.55)

    # ---- M18 新B型「重裝突擊」材質：石墨黑/燃橙/沙色 + 琥珀光，
    # 與C型（白/藍/紅+V字天線）及A型明顯區隔；貼圖用 ambientCG CC0 金屬細節。
    @property
    def btex(self):
        if not hasattr(self, "_btex"):
            self._btex = load_external_textures() or self.tex
        return self._btex

    def part_b(self, part_id, color):
        return make_material("armor_" + part_id, color, self.btex,
                             metallic=0.55, roughness=0.42)

    @property
    def b_graphite(self):
        if not hasattr(self, "_bg"):
            self._bg = make_material("b_graphite", (0.22, 0.23, 0.27),
                                     self.btex, metallic=0.6, roughness=0.4)
        return self._bg

    @property
    def b_orange(self):
        if not hasattr(self, "_bo"):
            self._bo = make_material("b_orange", (0.95, 0.45, 0.12),
                                     self.btex, metallic=0.45, roughness=0.44)
        return self._bo

    @property
    def b_sand(self):
        if not hasattr(self, "_bs"):
            self._bs = make_material("b_sand", (0.83, 0.71, 0.50),
                                     self.btex, metallic=0.4, roughness=0.5)
        return self._bs

    @property
    def glow_amber(self):
        if not hasattr(self, "_ga"):
            self._ga = make_material("glow_amber", (0.65, 0.35, 0.04), None,
                                     0.1, 0.2, emission=(1.0, 0.62, 0.12),
                                     emission_strength=2.2)
        return self._ga


PART_COLORS = { # M10 原創動畫風配色：白裝甲/藍四肢/紅胸甲/黃V字天線（不抄版權角色）
    "head": (0.95, 0.96, 0.98), "torso": (0.85, 0.16, 0.18),
    "arm_l": (0.12, 0.38, 0.95), "arm_r": (0.12, 0.38, 0.95),
    "leg_l": (0.92, 0.93, 0.96), "leg_r": (0.92, 0.93, 0.96),
    "backpack": (0.12, 0.38, 0.95),
}
MOUNTS = {
    "leg_l": (-0.34, 0, 0), "leg_r": (0.34, 0, 0), "torso": (0, 1.55, 0),
    "arm_l": (-0.88, 2.28, 0), "arm_r": (0.88, 2.28, 0),
    "head": (0, 2.78, 0), "backpack": (0, 1.98, -0.5),
}


# ---------------------------------------------------------------- 自訂網格（M13 正式美術：非方塊拼裝）
def add_mesh(parent, verts, faces, mat, name="", smooth=False):
    """verts/faces 以 Godot 座標給定，產生自訂網格（斜切/收腰/楔形裝甲）。"""
    mesh = bpy.data.meshes.new(name or "CustomMesh")
    mesh.from_pydata([tuple(P(*v)) for v in verts], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name or "CustomMesh", mesh)
    bpy.context.collection.objects.link(obj)
    mod = obj.modifiers.new("bev", "BEVEL")
    mod.width = 0.012
    mod.segments = 1
    mod.limit_method = "ANGLE"
    return finish(obj, parent, mat, smooth)


def tapered(parent, pos, h, w_bot, d_bot, w_top, d_top, mat, z_top=0.0, name=""):
    """收腰梯形體：上下截面不同寬深（胸甲/大腿/前臂/脛甲），取代方塊。"""
    x, y, z = pos
    yb, yt = y - h / 2, y + h / 2
    v = [(x - w_bot / 2, yb, z - d_bot / 2), (x + w_bot / 2, yb, z - d_bot / 2),
         (x + w_bot / 2, yb, z + d_bot / 2), (x - w_bot / 2, yb, z + d_bot / 2),
         (x - w_top / 2, yt, z + z_top - d_top / 2), (x + w_top / 2, yt, z + z_top - d_top / 2),
         (x + w_top / 2, yt, z + z_top + d_top / 2), (x - w_top / 2, yt, z + z_top + d_top / 2)]
    f = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return add_mesh(parent, v, f, mat, name)


def wedge(parent, pos, w, h, d, mat, flip=1, name=""):
    """楔形裝甲（腳尖/膝甲/裙甲尖）：前緣收尖。"""
    x, y, z = pos
    v = [(x - w / 2, y - h / 2, z - d / 2), (x + w / 2, y - h / 2, z - d / 2),
         (x + w / 2, y - h / 2, z + d / 2), (x - w / 2, y - h / 2, z + d / 2),
         (x - w / 2, y + h / 2, z - d / 2), (x + w / 2, y + h / 2, z - d / 2),
         (x + w * 0.18, y + h / 2 * flip, z + d / 2), (x - w * 0.18, y + h / 2 * flip, z + d / 2)]
    f = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return add_mesh(parent, v, f, mat, name)


def fin(parent, pos, length, height, thick, mat, side=1, sweep=0.35, name=""):
    """掃掠鰭片（天線/肩鰭/背包翼）：三角掃掠造型。"""
    x, y, z = pos
    v = [(x, y, z - thick / 2), (x + side * length, y + height, z - sweep - thick / 2),
         (x + side * length * 0.25, y + height * 0.15, z - sweep * 0.4 - thick / 2),
         (x, y, z + thick / 2), (x + side * length, y + height, z - sweep + thick / 2),
         (x + side * length * 0.25, y + height * 0.15, z - sweep * 0.4 + thick / 2)]
    f = [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    return add_mesh(parent, v, f, mat, name)


# ---------------------------------------------------------------- 機器人 M13
def build_robot(M, variant=0):
    """正式基礎機器人：正常人形略厚重、完整頭盔/胸甲核心/關節四肢/背包推進。
    variant 0=A型（V字天線/圓肩/翼型背包），1=B型（獨角冠/層疊肩/炮塔背包）。
    七掛載點 Mount_* 與裝備 offset 不變，16+1 Slot 資料不受影響。"""
    root = add_empty(None, name="Robot")
    mounts = {}
    for pid, pos in MOUNTS.items():
        mounts[pid] = add_empty(root, pos, name="Mount_" + pid)
    pm = {pid: M.part(pid, PART_COLORS[pid]) for pid in MOUNTS}
    B = variant == 1

    def head(m, mat):
        # 頭盔：圓頂殼 + 收窄面甲 + 下巴護甲 + 後腦散熱（非方塊）
        add_sphere(m, 0.38, (0, 0.36, -0.02), mat, (0.94, 1.05, 1.02))
        tapered(m, (0, 0.2, 0.1), 0.42, 0.34, 0.34, 0.52, 0.44, mat, z_top=-0.06)
        wedge(m, (0, 0.02, 0.16), 0.3, 0.18, 0.3, M.dark)            # 下巴/頸護
        add_box(m, (0.5, 0.09, 0.1), (0, 0.47, 0.24), mat, (-14, 0, 0))  # 眉甲
        add_box(m, (0.42, 0.13, 0.04), (0, 0.36, 0.29), M.dark, (-8, 0, 0))  # 面罩
        add_box(m, (0.14, 0.05, 0.03), (-0.12, 0.37, 0.315), M.glow, name="EyeGlow")
        add_box(m, (0.14, 0.05, 0.03), (0.12, 0.37, 0.315), M.glow, name="EyeGlowR")
        vents(m, (0, 0.16, 0.3), 0.18, 2, M.dark)                    # 口部格柵
        vents(m, (0, 0.42, -0.32), 0.3, 3, M.dark)                   # 後腦散熱
        for side in (-1, 1):                                          # 側面感測艙+頰甲
            add_cyl(m, 0.15, 0.17, 0.14, (side * 0.31, 0.3, -0.02), M.joint, (0, 0, 90))
            add_cyl(m, 0.075, 0.075, 0.06, (side * 0.39, 0.3, -0.02), M.glow, (0, 0, 90))
            wedge(m, (side * 0.27, 0.1, 0.14), 0.14, 0.3, 0.34, mat)
        if B:  # B型頭：中央獨角冠 + 後掠側鰭
            fin(m, (0, 0.58, 0.16), 0.02, 0.62, 0.07, M.accent, 1, sweep=0.5)
            add_box(m, (0.07, 0.55, 0.16), (0, 0.82, -0.08), M.accent, (-32, 0, 0))
            for side in (-1, 1):
                fin(m, (side * 0.24, 0.44, -0.05), 0.42, 0.3, 0.05, mat, side, sweep=0.45)
        else:  # A型頭：V字天線鰭 + 通訊天線
            for side in (-1, 1):
                fin(m, (side * 0.06, 0.56, 0.18), 0.34, 0.42, 0.055, M.accent, side, sweep=0.12)
            add_cyl(m, 0.016, 0.016, 0.52, (0.3, 0.78, -0.16), M.joint, (-8, 0, -6))
            add_sphere(m, 0.05, (0.33, 1.05, -0.2), M.accent, name="AntennaLight")

    def torso(m, mat):
        add_cyl(m, 0.2, 0.26, 0.34, (0, 0.82, 0), M.joint)           # 頸部關節
        add_torus(m, 0.24, 0.32, (0, 0.72, 0), M.dark)               # 頸環
        tapered(m, (0, 0.42, 0), 0.78, 0.78, 0.52, 1.22, 0.68, mat, z_top=0.03)  # 收腰胸甲
        for side in (-1, 1):                                          # 立體胸肌甲（斜面）
            wedge(m, (side * 0.3, 0.6, 0.34), 0.52, 0.5, 0.16, mat)
            add_box(m, (0.4, 0.045, 0.03), (side * 0.3, 0.8, 0.42), M.glow, (0, side * -6, 0))
            vents(m, (side * 0.36, 0.24, 0.3), 0.3, 3, M.dark)
            piston(m, (side * 0.52, 0.02, -0.28), 0.52, M.dark, M.joint, (10, 0, side * 6))
        add_torus(m, 0.17, 0.25, (0, 0.58, 0.42), M.joint, (90, 0, 0), "CoreRing")
        add_sphere(m, 0.155, (0, 0.58, 0.44), M.glow, (1, 1, 0.55), "CoreGlow")
        for i in range(3):                                            # 腹部分節裝甲
            tapered(m, (0, -0.02 - i * 0.13, 0.06), 0.12, 0.62 - i * 0.05, 0.44,
                    0.66 - i * 0.05, 0.46, M.dark if i % 2 else mat)
        tapered(m, (0, -0.48, 0), 0.3, 0.92, 0.6, 0.74, 0.52, M.dark)  # 骨盆
        add_box(m, (0.34, 0.12, 0.05), (0, -0.44, 0.32), M.accent)   # 腰帶核心燈
        for side in (-1, 1):                                          # 裙甲（前/側/後）
            wedge(m, (side * 0.34, -0.72, 0.24), 0.44, 0.52, 0.12, mat)
            wedge(m, (side * 0.56, -0.7, -0.05), 0.14, 0.5, 0.52, mat)
            wedge(m, (side * 0.32, -0.72, -0.28), 0.42, 0.5, 0.12, mat)

    def arm(m, mat, side):
        add_sphere(m, 0.3, (side * 0.08, 0, 0), M.joint)             # 肩關節球（內構）
        if B:  # B型肩：三層疊甲 + 肩鰭
            for i in range(3):
                tapered(m, (side * (0.24 + i * 0.03), 0.34 - i * 0.24, 0), 0.26,
                        0.72 - i * 0.08, 0.78 - i * 0.06, 0.58 - i * 0.08, 0.66 - i * 0.06, mat)
            fin(m, (side * 0.3, 0.42, -0.1), 0.4, 0.34, 0.06, M.accent, side, sweep=0.3)
        else:  # A型肩：圓弧肩甲殼 + 下緣環
            add_sphere(m, 0.42, (side * 0.24, 0.2, 0), mat, (1.18, 0.6, 1.25))
            wedge(m, (side * 0.26, 0.42, 0), 0.72, 0.18, 0.86, mat)
            add_torus(m, 0.38, 0.48, (side * 0.24, -0.08, 0), M.dark)
            add_box(m, (0.5, 0.05, 0.06), (side * 0.24, 0.34, 0.42), M.glow)
        tapered(m, (side * 0.2, -0.52, 0), 0.58, 0.3, 0.32, 0.38, 0.4, M.joint)  # 上臂內構
        wedge(m, (side * 0.38, -0.5, 0), 0.14, 0.52, 0.4, mat)       # 上臂外甲
        piston(m, (side * 0.2, -0.55, -0.24), 0.55, M.dark, M.joint)
        add_cyl(m, 0.2, 0.2, 0.36, (side * 0.2, -0.86, 0), M.dark, (0, 0, 90))  # 肘軸
        add_cyl(m, 0.1, 0.1, 0.42, (side * 0.2, -0.86, 0), M.joint, (0, 0, 90))
        if B:  # B型前臂：重裝 + 刃鰭
            tapered(m, (side * 0.22, -1.28, 0.02), 0.8, 0.56, 0.6, 0.4, 0.44, mat)
            fin(m, (side * 0.42, -1.05, -0.05), 0.3, -0.55, 0.06, M.accent, side, sweep=0.25)
        else:  # A型前臂：流線收窄 + 外側鰭
            tapered(m, (side * 0.22, -1.28, 0.02), 0.8, 0.44, 0.5, 0.34, 0.4, mat, z_top=-0.03)
            wedge(m, (side * 0.46, -1.24, -0.02), 0.1, 0.62, 0.42, M.dark)
        add_box(m, (0.36, 0.05, 0.04), (side * 0.22, -1.02, 0.28), M.accent)
        add_cyl(m, 0.13, 0.13, 0.2, (side * 0.22, -1.74, 0), M.joint)  # 腕關節
        tapered(m, (side * 0.22, -1.92, 0.02), 0.26, 0.3, 0.32, 0.26, 0.28, M.dark)  # 拳
        for i in range(4):                                            # 手指（兩節）
            fx = side * 0.22 + (i - 1.5) * 0.085
            add_box(m, (0.065, 0.16, 0.07), (fx, -2.1, 0.08), M.joint, (24, 0, 0))
            add_box(m, (0.06, 0.13, 0.06), (fx, -2.2, 0.14), M.joint, (52, 0, 0))
        add_box(m, (0.07, 0.2, 0.07), (side * 0.08, -1.98, 0.12), M.joint, (18, 0, side * 30))

    def leg(m, mat, side):
        add_sphere(m, 0.3, (0, 1.42, 0), M.joint, (1, 0.9, 1))       # 髖關節
        tapered(m, (0, 1.08, 0.02), 0.72, 0.42, 0.48, 0.56, 0.6, mat, z_top=0.02)  # 大腿
        wedge(m, (side * 0.3, 1.12, 0), 0.14, 0.66, 0.52, mat)       # 大腿側甲
        add_box(m, (0.34, 0.05, 0.04), (0, 1.3, 0.32), M.glow)
        add_cyl(m, 0.22, 0.22, 0.4, (0, 0.66, 0), M.dark, (0, 0, 90))  # 膝軸
        wedge(m, (0, 0.68, 0.3), 0.38, 0.42, 0.2, M.accent)          # 膝甲尖
        if B:  # B型腿：重脛甲 + 大型小腿推進器
            tapered(m, (0, 0.32, 0.03), 0.62, 0.62, 0.68, 0.46, 0.52, mat)
            thruster(m, (0, 0.36, -0.48), 1.05, M.dark, M.glow)
            vents(m, (side * 0.33, 0.44, 0), 0.4, 3, M.dark, (0, 90, 0))
        else:  # A型腿：流線脛甲 + 腓腸隆起
            tapered(m, (0, 0.32, 0.04), 0.62, 0.5, 0.58, 0.4, 0.46, mat, z_top=-0.02)
            add_sphere(m, 0.3, (0, 0.42, -0.24), mat, (0.85, 1.15, 0.8))
            thruster(m, (0, 0.3, -0.46), 0.8, M.dark, M.glow)
        piston(m, (side * 0.18, 0.82, -0.3), 0.72, M.dark, M.joint, (-9, 0, 0))
        add_cyl(m, 0.16, 0.16, 0.32, (0, 0.14, -0.02), M.joint, (0, 0, 90))  # 腳踝
        wedge(m, (0, 0.09, 0.16), 0.46, 0.18, 0.92, M.dark)          # 腳掌楔形
        wedge(m, (0, 0.12, 0.52), 0.42, 0.14, 0.36, mat)             # 腳尖甲
        add_box(m, (0.48, 0.05, 0.12), (0, 0.2, 0.3), M.glow)
        add_box(m, (0.4, 0.16, 0.2), (0, 0.08, -0.34), M.dark)       # 腳跟支撐

    def backpack(m, mat):
        tapered(m, (0, 0, 0.02), 1.05, 0.82, 0.42, 0.98, 0.48, mat)  # 主能源模組
        wedge(m, (0, 0.08, -0.28), 0.72, 0.86, 0.14, mat)            # 後甲
        vents(m, (0, 0.36, -0.38), 0.52, 3, M.dark)                   # 散熱格柵
        add_box(m, (0.56, 0.18, 0.16), (0, 0.66, -0.05), M.dark)     # 上部掛載座（肩掛武器介面）
        add_sphere(m, 0.09, (0, 0.66, -0.16), M.glow, name="BackpackLight")
        for side in (-1, 1):
            add_cyl(m, 0.2, 0.24, 1.1, (side * 0.36, 0.1, -0.34), M.joint)  # 燃料罐
            add_torus(m, 0.21, 0.27, (side * 0.36, 0.44, -0.34), M.accent)
            thruster(m, (side * 0.36, -0.56, -0.34), 1.3, M.dark, M.glow)    # 主推進器
            if B:  # B型背包：雙炮塔模組
                tapered(m, (side * 0.62, 0.72, -0.15), 0.42, 0.4, 0.62, 0.34, 0.52, mat)
                add_cyl(m, 0.09, 0.11, 1.15, (side * 0.62, 0.78, 0.42), M.dark, (90, 0, 0))
                add_torus(m, 0.12, 0.18, (side * 0.62, 0.78, 0.72), M.glow, (90, 0, 0))
            else:  # A型背包：掃掠翼
                fin(m, (side * 0.4, 0.34, -0.22), 1.05, 0.55, 0.07, mat, side, sweep=0.5)
                fin(m, (side * 0.42, 0.4, -0.3), 0.95, 0.48, 0.035, M.glow, side, sweep=0.5)

    head(mounts["head"], pm["head"])
    torso(mounts["torso"], pm["torso"])
    arm(mounts["arm_l"], pm["arm_l"], -1)
    arm(mounts["arm_r"], pm["arm_r"], 1)
    leg(mounts["leg_l"], pm["leg_l"], -1)
    leg(mounts["leg_r"], pm["leg_r"], 1)
    backpack(mounts["backpack"], pm["backpack"])
    return root


# ---------------------------------------------------------------- 新B型 M18 重裝突擊
B_COLORS = {  # 與C型白藍紅完全區隔：石墨/燃橙/沙色
    "head": (0.23, 0.24, 0.28), "torso": (0.95, 0.45, 0.12),
    "arm_l": (0.27, 0.28, 0.33), "arm_r": (0.27, 0.28, 0.33),
    "leg_l": (0.83, 0.71, 0.50), "leg_r": (0.83, 0.71, 0.50),
    "backpack": (0.23, 0.24, 0.28),
}


def build_robot_b(M):
    """M18 新B型「重裝突擊」：自製（Blender程序化+ambientCG CC0 PBR細節貼圖）。
    造型與C型明顯差異：無V字天線、琥珀單眼面甲、後掠雙刃天線、巨型三層肩甲、
    燃橙胸甲+六角核心、雙飛彈莢艙背包（無翼）、爪足。七掛載點不變。"""
    root = add_empty(None, name="RobotB")
    mounts = {pid: add_empty(root, pos, name="Mount_" + pid)
              for pid, pos in MOUNTS.items()}
    pm = {pid: M.part_b(pid, B_COLORS[pid]) for pid in MOUNTS}
    G, O, S, A = M.b_graphite, M.b_orange, M.b_sand, M.glow_amber

    def bolts(m, cx, cy, cz, dx, dy, n=2):
        for i in range(n):
            for j in range(n):
                add_cyl(m, 0.028, 0.028, 0.03,
                        (cx + (i - (n - 1) / 2) * dx, cy + (j - (n - 1) / 2) * dy, cz),
                        M.joint, (90, 0, 0), verts=6)

    def head(m, mat):
        # 扁寬重裝頭盔：無天線鰭，單眼面甲
        tapered(m, (0, 0.34, -0.02), 0.52, 0.62, 0.6, 0.5, 0.52, mat, z_top=-0.05)
        wedge(m, (0, 0.62, 0.02), 0.56, 0.16, 0.58, O)               # 盔頂橙甲
        add_box(m, (0.58, 0.1, 0.08), (0, 0.5, 0.26), G, (-10, 0, 0))  # 眉簷
        add_box(m, (0.52, 0.16, 0.05), (0, 0.38, 0.28), M.dark, (-6, 0, 0))  # 面甲座
        add_box(m, (0.44, 0.055, 0.03), (0, 0.39, 0.31), A, name="EyeGlow")  # 琥珀單眼帶
        add_cyl(m, 0.055, 0.055, 0.04, (0, 0.39, 0.32), A, (90, 0, 0), "EyeGlowR", verts=6)
        wedge(m, (0, 0.1, 0.14), 0.42, 0.24, 0.36, G)                # 下巴護甲
        vents(m, (0, 0.16, 0.3), 0.24, 2, M.dark)
        add_sphere(m, 0.11, (0, 0.74, -0.12), G, (1, 0.75, 1))       # 頂部感測穹頂
        add_sphere(m, 0.045, (0, 0.8, -0.12), A, name="AntennaLight")
        for side in (-1, 1):
            add_cyl(m, 0.17, 0.19, 0.16, (side * 0.34, 0.32, -0.04), O, (0, 0, 90), verts=6)  # 六角耳艙
            add_cyl(m, 0.08, 0.08, 0.05, (side * 0.43, 0.32, -0.04), A, (0, 0, 90))
            # 後掠刃型天線（向後上方掃掠，與C型V字天線區隔）
            fin(m, (side * 0.2, 0.56, -0.18), 0.16, 0.5, 0.045, G, side, sweep=0.55)
            wedge(m, (side * 0.3, 0.12, 0.12), 0.16, 0.34, 0.4, S)   # 頰甲沙色
        vents(m, (0, 0.44, -0.32), 0.34, 3, M.dark)

    def torso(m, mat):
        add_cyl(m, 0.22, 0.28, 0.32, (0, 0.84, 0), M.joint)
        add_torus(m, 0.26, 0.35, (0, 0.74, 0), G)
        tapered(m, (0, 0.4, 0), 0.82, 0.86, 0.58, 1.34, 0.72, mat, z_top=0.02)  # 寬厚燃橙胸甲
        for side in (-1, 1):
            wedge(m, (side * 0.36, 0.62, 0.36), 0.58, 0.52, 0.18, mat)  # 胸肌斜甲
            # 雙進氣格柵（C型無此構造）
            add_box(m, (0.34, 0.3, 0.06), (side * 0.38, 0.34, 0.36), G)
            vents(m, (side * 0.38, 0.34, 0.4), 0.26, 3, M.dark)
            add_box(m, (0.44, 0.05, 0.03), (side * 0.36, 0.86, 0.4), A, (0, side * -5, 0))
            bolts(m, side * 0.58, 0.62, 0.42, 0.0, 0.3)
            piston(m, (side * 0.56, 0.0, -0.3), 0.54, G, M.joint, (10, 0, side * 6))
        # 六角琥珀核心（C型為圓形青色核心）
        add_cyl(m, 0.24, 0.24, 0.1, (0, 0.58, 0.42), G, (90, 0, 0), "CoreRing", verts=6)
        add_cyl(m, 0.16, 0.16, 0.08, (0, 0.58, 0.53), A, (90, 0, 0), "CoreGlow", verts=6)
        for i in range(3):
            tapered(m, (0, -0.04 - i * 0.13, 0.06), 0.12, 0.68 - i * 0.05, 0.48,
                    0.72 - i * 0.05, 0.5, G if i % 2 else S)
        tapered(m, (0, -0.5, 0), 0.3, 0.98, 0.64, 0.8, 0.56, G)
        add_box(m, (0.4, 0.13, 0.05), (0, -0.46, 0.34), A)
        for side in (-1, 1):  # 沙色裙甲
            wedge(m, (side * 0.38, -0.76, 0.26), 0.48, 0.56, 0.13, S)
            wedge(m, (side * 0.62, -0.74, -0.05), 0.15, 0.54, 0.56, S)
            wedge(m, (side * 0.36, -0.76, -0.3), 0.46, 0.54, 0.13, G)

    def arm(m, mat, side):
        add_sphere(m, 0.32, (side * 0.08, 0, 0), M.joint)
        # 巨型三層肩甲：橙/石墨/橙疊層 + 警示條紋（C型為翼型肩）
        for i, mm in enumerate([O, G, O]):
            tapered(m, (side * (0.28 + i * 0.04), 0.36 - i * 0.25, 0), 0.28,
                    0.84 - i * 0.09, 0.9 - i * 0.07, 0.66 - i * 0.09, 0.76 - i * 0.07, mm)
        for i in range(4):  # 警示條紋
            add_box(m, (0.09, 0.16, 0.03),
                    (side * (0.62) + (i - 1.5) * 0.13, 0.02, 0.44),
                    A if i % 2 else G, (0, 0, 32))
        bolts(m, side * 0.3, 0.44, 0.5, 0.5, 0.0)
        add_box(m, (0.6, 0.05, 0.04), (side * 0.32, 0.62, 0.46), A)
        tapered(m, (side * 0.22, -0.56, 0), 0.56, 0.34, 0.36, 0.42, 0.44, mat)  # 上臂(部位材質供換色)
        wedge(m, (side * 0.44, -0.54, 0), 0.15, 0.54, 0.44, O)
        piston(m, (side * 0.22, -0.58, -0.26), 0.56, G, M.joint)
        add_cyl(m, 0.21, 0.21, 0.4, (side * 0.22, -0.9, 0), G, (0, 0, 90))
        add_cyl(m, 0.1, 0.1, 0.46, (side * 0.22, -0.9, 0), A, (0, 0, 90))
        # 重型沙色前臂 + 橙色護腕環 + 外側盾甲
        tapered(m, (side * 0.24, -1.34, 0.02), 0.84, 0.54, 0.58, 0.42, 0.48, S)
        add_torus(m, 0.3, 0.38, (side * 0.24, -1.02, 0.02), O)
        wedge(m, (side * 0.56, -1.3, 0), 0.12, 0.78, 0.58, G)        # 前臂盾甲
        add_box(m, (0.4, 0.05, 0.04), (side * 0.24, -1.18, 0.34), A)
        bolts(m, side * 0.24, -1.5, 0.36, 0.34, 0.0)
        add_cyl(m, 0.14, 0.14, 0.2, (side * 0.24, -1.82, 0), M.joint)
        tapered(m, (side * 0.24, -2.0, 0.02), 0.28, 0.34, 0.36, 0.3, 0.32, G)  # 重拳
        for i in range(3):  # 三指爪拳（C型為五指手）
            fx = side * 0.24 + (i - 1) * 0.13
            add_box(m, (0.09, 0.2, 0.09), (fx, -2.22, 0.08), M.joint, (28, 0, 0))
            add_cyl(m, 0.005, 0.045, 0.2, (fx, -2.36, 0.16), O, (130, 0, 0), verts=8)
        add_box(m, (0.08, 0.22, 0.08), (side * 0.06, -2.06, 0.12), M.joint, (18, 0, side * 32))

    def leg(m, mat, side):
        add_sphere(m, 0.32, (0, 1.44, 0), M.joint, (1, 0.9, 1))
        tapered(m, (0, 1.1, 0.02), 0.74, 0.5, 0.56, 0.64, 0.68, G, z_top=0.02)  # 石墨大腿
        wedge(m, (side * 0.34, 1.14, 0), 0.16, 0.7, 0.58, O)         # 大腿側橙甲
        add_box(m, (0.38, 0.05, 0.04), (0, 1.34, 0.36), A)
        add_cyl(m, 0.23, 0.23, 0.44, (0, 0.68, 0), G, (0, 0, 90))
        add_cyl(m, 0.02, 0.14, 0.42, (0, 0.68, 0.42), O, (115, 0, 0), verts=8)  # 膝刺
        tapered(m, (0, 0.34, 0.04), 0.64, 0.66, 0.72, 0.5, 0.56, mat)  # 沙色重脛甲
        wedge(m, (0, 0.4, 0.38), 0.44, 0.6, 0.14, O)                 # 脛前橙甲
        vents(m, (side * 0.36, 0.46, 0), 0.42, 3, M.dark, (0, 90, 0))
        thruster(m, (0, 0.38, -0.52), 1.1, G, A)                     # 琥珀尾焰推進器
        piston(m, (side * 0.2, 0.84, -0.32), 0.74, G, M.joint, (-9, 0, 0))
        add_cyl(m, 0.17, 0.17, 0.36, (0, 0.15, -0.02), M.joint, (0, 0, 90))
        wedge(m, (0, 0.1, 0.14), 0.52, 0.2, 0.9, G)                  # 腳掌
        for i in range(3):  # 三趾爪足（C型為楔形腳）
            tx = (i - 1) * 0.19
            wedge(m, (tx, 0.09, 0.62), 0.16, 0.16, 0.42, O)
            add_cyl(m, 0.005, 0.05, 0.24, (tx, 0.07, 0.92), M.joint, (100, 0, 0), verts=8)
        add_box(m, (0.54, 0.05, 0.12), (0, 0.22, 0.3), A)
        add_box(m, (0.46, 0.18, 0.22), (0, 0.09, -0.36), G)

    def backpack(m, mat):
        tapered(m, (0, 0, 0.02), 1.1, 0.9, 0.46, 1.04, 0.52, mat)    # 石墨主模組
        wedge(m, (0, 0.1, -0.3), 0.78, 0.92, 0.15, G)
        vents(m, (0, 0.4, -0.4), 0.56, 3, M.dark)
        add_box(m, (0.6, 0.18, 0.16), (0, 0.7, -0.05), G)            # 肩掛介面座
        add_sphere(m, 0.09, (0, 0.7, -0.17), A, name="BackpackLight")
        thruster(m, (0, -0.62, -0.3), 1.7, G, A)                     # 中央大推進器
        for side in (-1, 1):
            # 雙飛彈莢艙：六聯發射管（C型為翼型背包，完全區隔）
            tapered(m, (side * 0.68, 0.52, -0.22), 0.98, 0.46, 0.52, 0.4, 0.46, O)
            add_box(m, (0.42, 0.86, 0.06), (side * 0.68, 0.52, -0.5), G)
            for r in range(3):
                for c in range(2):
                    tx = side * 0.68 + (c - 0.5) * 0.2
                    ty = 0.52 + (r - 1) * 0.28
                    add_cyl(m, 0.075, 0.075, 0.1, (tx, ty, -0.54), M.dark, (90, 0, 0), verts=12)
                    add_cyl(m, 0.045, 0.045, 0.05, (tx, ty, -0.58), A, (90, 0, 0), verts=12)
            add_cyl(m, 0.19, 0.23, 1.05, (side * 0.38, 0.08, -0.38), S)  # 沙色燃料罐
            add_torus(m, 0.2, 0.26, (side * 0.38, 0.42, -0.38), O)
            thruster(m, (side * 0.38, -0.56, -0.38), 1.25, G, A)

    head(mounts["head"], pm["head"])
    torso(mounts["torso"], pm["torso"])
    arm(mounts["arm_l"], pm["arm_l"], -1)
    arm(mounts["arm_r"], pm["arm_r"], 1)
    leg(mounts["leg_l"], pm["leg_l"], -1)
    leg(mounts["leg_r"], pm["leg_r"], 1)
    backpack(mounts["backpack"], pm["backpack"])
    return root


# ---------------------------------------------------------------- 武器 M13（2 種）
def build_weapon_a(M):
    """光束步槍：流線槍身+線圈+瞄準鏡+握把，原點在握把、槍口朝 +z。"""
    root = add_empty(None, name="BeamRifle")
    tapered(root, (0, 0.06, 0.18), 0.24, 0.16, 0.95, 0.13, 0.8, M.white)
    wedge(root, (0, 0.2, 0.3), 0.1, 0.1, 0.7, M.blue)
    add_cyl(root, 0.045, 0.055, 0.62, (0, 0.08, 0.92), M.dark, (90, 0, 0))
    for i in range(3):
        add_torus(root, 0.07, 0.115, (0, 0.08, 0.68 + i * 0.2), M.glow, (90, 0, 0))
    add_cyl(root, 0.02, 0.06, 0.16, (0, 0.08, 1.3), M.glow, (90, 0, 0), "MuzzleGlow")
    add_box(root, (0.07, 0.1, 0.3), (0, 0.28, 0.12), M.dark)         # 瞄準鏡
    add_cyl(root, 0.05, 0.05, 0.1, (0, 0.28, 0.3), M.glow, (90, 0, 0))
    add_box(root, (0.1, 0.34, 0.14), (0, -0.2, 0.02), M.dark, (14, 0, 0))   # 彈匣
    add_box(root, (0.09, 0.26, 0.11), (0, -0.16, -0.28), M.dark, (-18, 0, 0))  # 握把
    wedge(root, (0, 0.02, -0.48), 0.14, 0.26, 0.3, M.blue)           # 槍托
    return root


def build_weapon_b(M):
    """重型磁軌炮：粗炮身+四線圈+散熱鰭+彈藥箱，原點在握把、炮口朝 +z。"""
    root = add_empty(None, name="RailCannon")
    tapered(root, (0, 0.1, 0.22), 0.4, 0.38, 1.0, 0.32, 0.85, M.dark)
    wedge(root, (0, 0.34, 0.25), 0.3, 0.14, 0.8, M.red)
    add_cyl(root, 0.12, 0.14, 1.0, (0, 0.12, 1.15), M.joint, (90, 0, 0))
    for i in range(4):
        add_torus(root, 0.17, 0.25, (0, 0.12, 0.72 + i * 0.3), M.accent, (90, 0, 0))
    add_cyl(root, 0.05, 0.13, 0.22, (0, 0.12, 1.78), M.accent, (90, 0, 0), "MuzzleGlow")
    for i in range(4):                                                # 散熱鰭
        add_box(root, (0.44, 0.04, 0.1), (0, 0.32, -0.05 + i * 0.18), M.joint)
    add_box(root, (0.34, 0.3, 0.5), (0, -0.28, 0.1), M.red)          # 彈藥箱
    add_box(root, (0.1, 0.28, 0.12), (0, -0.2, -0.32), M.dark, (-16, 0, 0))
    wedge(root, (0, 0.06, -0.52), 0.3, 0.38, 0.3, M.dark)
    return root


# ---------------------------------------------------------------- 巨型機甲
def build_mech(M):
    root = add_empty(None, name="GiantMech")
    armor, white, dark, joint, glow, blade = M.blue, M.white, M.dark, M.joint, M.glow, M.accent
    for side in (-1, 1):
        armor_plate(root, (0.95, 1.75, 1.1), (side * 0.78, 2.2, 0.05), armor, glow, dark)
        add_cyl(root, 0.44, 0.44, 0.7, (side * 0.78, 1.18, 0), joint, (0, 0, 90))
        add_prism(root, (0.7, 0.7, 0.35), (side * 0.78, 1.25, 0.62), white, (90, 0, 0))
        armor_plate(root, (1.0, 1.55, 1.2), (side * 0.78, 0.58, 0.05), white, glow, dark)
        piston(root, (side * 0.78, 1.6, -0.62), 1.3, dark, joint, (-8, 0, 0))
        thruster(root, (side * 0.78, 0.85, -0.85), 1.7, dark, glow)
        add_box(root, (1.05, 0.34, 1.8), (side * 0.78, 0.17, 0.28), dark)
        add_prism(root, (0.95, 0.3, 0.6), (side * 0.78, 0.2, 1.25), armor, (90, 0, 0))
    add_box(root, (2.5, 2.0, 1.35), (0, 4.15, 0), armor)
    armor_plate(root, (1.05, 1.25, 0.28), (-0.62, 4.5, 0.72), white, glow, dark, (-5, 10, 0))
    armor_plate(root, (1.05, 1.25, 0.28), (0.62, 4.5, 0.72), white, glow, dark, (-5, -10, 0))
    add_torus(root, 0.4, 0.56, (0, 4.55, 0.9), joint, (90, 0, 0), "CoreRing")
    add_sphere(root, 0.36, (0, 4.55, 0.95), glow, (1, 1, 0.55), "CoreGlow")
    vents(root, (-0.75, 3.55, 0.72), 0.7, 4, dark)
    vents(root, (0.75, 3.55, 0.72), 0.7, 4, dark)
    add_box(root, (1.85, 0.62, 1.15), (0, 2.95, 0), dark)
    for side in (-1, 1):
        armor_plate(root, (0.95, 1.15, 0.22), (side * 0.95, 2.55, 0.45), armor, glow, dark,
                    (14, side * -12, side * 6))
    add_box(root, (1.95, 1.5, 0.72), (0, 4.3, -1.02), dark)
    vents(root, (0, 4.75, -1.42), 1.2, 4, joint)
    for side in (-1, 1):
        add_cyl(root, 0.36, 0.42, 1.5, (side * 0.62, 4.4, -1.5), armor)
        add_torus(root, 0.4, 0.5, (side * 0.62, 4.95, -1.5), glow)
        thruster(root, (side * 0.62, 3.55, -1.5), 2.1, dark, glow)
        add_box(root, (2.3, 0.14, 0.95), (side * 1.85, 5.25, -1.25), white,
                (0, side * -16, side * 18))
        add_box(root, (2.2, 0.07, 0.22), (side * 1.88, 5.32, -1.62), glow,
                (0, side * -16, side * 18))
    add_box(root, (0.88, 0.78, 0.88), (0, 5.68, 0), white)
    add_box(root, (0.94, 0.24, 0.94), (0, 6.1, 0), armor)
    add_box(root, (0.7, 0.26, 0.08), (0, 5.74, 0.46), dark)
    add_box(root, (0.2, 0.07, 0.04), (-0.18, 5.78, 0.51), glow, name="EyeGlow")
    add_box(root, (0.2, 0.07, 0.04), (0.18, 5.78, 0.51), glow, name="EyeGlowR")
    add_box(root, (0.09, 0.95, 0.3), (-0.42, 6.55, 0.1), blade, (0, 0, 22))
    add_box(root, (0.09, 0.95, 0.3), (0.42, 6.55, 0.1), blade, (0, 0, -22))
    # 左臂 + 盾 + 熱能刀
    add_sphere(root, 0.74, (-1.68, 4.98, 0), joint)
    armor_plate(root, (1.05, 1.1, 1.25), (-1.85, 5.25, 0), armor, glow, dark, (0, 0, 8))
    add_cyl(root, 0.4, 0.34, 1.5, (-1.9, 3.92, 0), dark)
    piston(root, (-1.9, 3.9, -0.5), 1.2, dark, joint)
    armor_plate(root, (0.85, 1.65, 0.95), (-1.95, 2.55, 0.02), armor, blade, dark)
    armor_plate(root, (0.22, 2.1, 1.35), (-2.55, 2.7, 0.15), white, glow, dark, (0, 12, 4))
    add_box(root, (0.2, 0.55, 0.42), (-1.95, 1.55, 0.3), dark)
    add_box(root, (0.13, 2.7, 0.52), (-1.95, 0.05, 0.42), blade, (6, 0, 0), "HeatBlade")
    add_box(root, (0.05, 2.7, 0.1), (-1.95, 0.05, 0.7), glow, (6, 0, 0))
    # 右臂 + 肩載磁軌炮
    add_sphere(root, 0.74, (1.68, 4.98, 0), joint)
    armor_plate(root, (1.05, 1.1, 1.25), (1.85, 5.25, 0), armor, glow, dark, (0, 0, -8))
    add_cyl(root, 0.4, 0.34, 1.5, (1.9, 3.92, 0), dark)
    piston(root, (1.9, 3.9, -0.5), 1.2, dark, joint)
    armor_plate(root, (0.85, 1.65, 0.95), (1.95, 2.55, 0.02), armor, glow, dark)
    add_box(root, (0.72, 0.72, 1.0), (1.68, 5.95, -0.55), white)
    add_box(root, (0.34, 0.34, 2.9), (1.68, 5.95, 0.85), dark)
    for i in range(4):
        add_torus(root, 0.3, 0.44, (1.68, 5.95, 0.15 + i * 0.62), glow, (90, 0, 0))
    add_cyl(root, 0.13, 0.2, 0.55, (1.68, 5.95, 2.45), glow, (90, 0, 0), "RailgunMuzzle")
    return root


# ---------------------------------------------------------------- Boss
def build_boss(M):
    root = add_empty(None, name="BossMech")
    armor, dark, joint, glow = M.red, M.dark, M.joint, M.glow_red
    for side in (-1, 1):
        armor_plate(root, (1.25, 2.0, 1.4), (side * 0.98, 2.55, 0.05), armor, glow, dark)
        add_cyl(root, 0.52, 0.52, 0.8, (side * 0.98, 1.45, 0), joint, (0, 0, 90))
        add_prism(root, (0.85, 0.85, 0.4), (side * 0.98, 1.55, 0.75), glow)
        armor_plate(root, (1.35, 1.8, 1.55), (side * 0.98, 0.78, 0.05), dark, glow, armor)
        piston(root, (side * 0.98, 1.9, -0.8), 1.5, dark, joint, (-8, 0, 0))
        thruster(root, (side * 0.98, 1.0, -1.0), 1.9, dark, glow)
        add_box(root, (1.4, 0.42, 2.2), (side * 0.98, 0.21, 0.32), dark)
        for claw_i in range(3):
            add_prism(root, (0.3, 0.28, 0.8),
                      (side * 0.98 + (claw_i - 1) * 0.42, 0.18, 1.55), joint, (90, 0, 0))
    add_box(root, (3.4, 2.5, 1.85), (0, 4.95, 0), armor)
    armor_plate(root, (1.35, 1.5, 0.3), (-0.85, 5.35, 0.95), armor, glow, dark, (-4, 12, 0))
    armor_plate(root, (1.35, 1.5, 0.3), (0.85, 5.35, 0.95), armor, glow, dark, (-4, -12, 0))
    add_torus(root, 0.58, 0.78, (0, 5.35, 1.12), joint, (90, 0, 0), "CoreRing")
    add_sphere(root, 0.52, (0, 5.35, 1.18), glow, (1, 1, 0.55), "WeakCore")
    vents(root, (-1.0, 4.15, 0.95), 0.9, 4, dark)
    vents(root, (1.0, 4.15, 0.95), 0.9, 4, dark)
    add_box(root, (2.45, 0.72, 1.45), (0, 3.42, 0), dark)
    for side in (-1, 1):
        add_box(root, (0.18, 2.2, 0.9), (side * 0.9, 5.9, -1.15), dark, (-14, 0, side * 12))
        add_box(root, (0.08, 2.0, 0.2), (side * 1.02, 5.95, -1.5), glow, (-14, 0, side * 12))
    add_box(root, (1.05, 0.9, 1.05), (0, 6.78, 0), dark)
    add_box(root, (0.85, 0.24, 0.08), (0, 6.88, 0.54), glow, name="EyeGlow")
    for side in (-1, 1):
        add_cyl(root, 0.02, 0.17, 1.35, (side * 0.72, 7.35, -0.1), joint, (-18, 0, side * -38))
        add_box(root, (0.5, 0.6, 0.7), (side * 0.68, 6.55, 0), armor, (0, 0, side * 10))
    for side in (-1, 1):
        add_sphere(root, 0.98, (side * 2.25, 5.85, 0), joint)
        armor_plate(root, (1.35, 1.35, 1.5), (side * 2.45, 6.15, 0), armor, glow, dark,
                    (0, 0, side * -8))
        add_cyl(root, 0.52, 0.44, 1.9, (side * 2.52, 4.45, 0), dark)
        armor_plate(root, (1.12, 2.05, 1.22), (side * 2.58, 2.72, 0.02), armor, glow, dark)
        for claw in (-0.36, 0.0, 0.36):
            add_cyl(root, 0.015, 0.13, 1.55, (side * 2.58 + claw, 1.05, 0.3), glow,
                    (14, 0, claw * 28.0))
        add_box(root, (0.78, 0.78, 1.1), (side * 2.25, 7.05, -0.6), dark)
        add_cyl(root, 0.24, 0.3, 3.0, (side * 2.25, 7.05, 0.95), joint, (90, 0, 0))
        for i in range(3):
            add_torus(root, 0.34, 0.47, (side * 2.25, 7.05, 0.35 + i * 0.85), glow, (90, 0, 0))
        add_cyl(root, 0.16, 0.24, 0.6, (side * 2.25, 7.05, 2.65), glow, (90, 0, 0), "BossMuzzle")
    return root


KEEP_NAMED = {"EyeGlow", "EyeGlowR", "CoreGlow", "CoreRing", "AntennaLight",
              "BackpackLight", "ThrusterFlame", "HeatBlade", "RailgunMuzzle",
              "WeakCore", "BossMuzzle", "MuzzleGlow"}


def join_meshes():
    """依（頂層掛載/根節點 + 材質）合併未命名 mesh，縮小 GLB；命名節點保留獨立。"""
    def ancestor(obj):
        p = obj.parent
        while p is not None and p.parent is not None and not p.name.startswith("Mount_"):
            p = p.parent
        return p.name if p else ""

    groups = {}
    for obj in list(bpy.data.objects):
        if obj.type != "MESH" or obj.name in KEEP_NAMED:
            continue
        mat = obj.data.materials[0].name if obj.data.materials else ""
        groups.setdefault((ancestor(obj), mat), []).append(obj)
    for objs in groups.values():
        if len(objs) < 2:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()


def export_one(builder, filename):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = Mats()
    builder(M)
    join_meshes()
    path = os.path.join(OUT, filename)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              export_yup=True, export_tangents=False)
    tris = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            tris += len(obj.data.loop_triangles)
    print("EXPORTED", path, os.path.getsize(path), "bytes tris", tris,
          "objects", len(bpy.data.objects))


if __name__ == "__main__":
    export_one(lambda M: build_robot(M, 0), "robot.glb")
    export_one(build_robot_b, "robot_b.glb")  # M18 新B型重裝突擊
    export_one(build_weapon_a, "weapon_a.glb")
    export_one(build_weapon_b, "weapon_b.glb")
    export_one(build_mech, "mech.glb")
    export_one(build_boss, "boss.glb")
    print("BUILD_MODELS_DONE")
