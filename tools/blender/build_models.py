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
import math
import os
import random
import sys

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
        # baseColorFactor 乘貼圖：用 MixRGB multiply 疊上零件色
        mix = nt.nodes.new("ShaderNodeMixRGB")
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        mix.inputs[2].default_value = (*color, 1.0)
        mix.location = (-420, 300)
        alb_node = [n for n in nt.nodes if n.type == "TEX_IMAGE"][0]
        nt.links.new(alb_node.outputs["Color"], mix.inputs[1])
        nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])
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


# ---------------------------------------------------------------- 機器人
def build_robot(M):
    root = add_empty(None, name="Robot")
    mounts = {}
    for pid, pos in MOUNTS.items():
        mounts[pid] = add_empty(root, pos, name="Mount_" + pid)
    pm = {pid: M.part(pid, PART_COLORS[pid]) for pid in MOUNTS}

    def head(m, mat):
        add_box(m, (0.52, 0.48, 0.54), (0, 0.26, 0), mat)
        add_box(m, (0.58, 0.16, 0.58), (0, 0.52, 0), M.dark)
        add_prism(m, (0.5, 0.2, 0.5), (0, 0.62, 0.02), mat)
        add_box(m, (0.44, 0.2, 0.05), (0, 0.3, 0.29), M.dark)
        add_box(m, (0.13, 0.055, 0.03), (-0.12, 0.32, 0.32), M.glow, name="EyeGlow")
        add_box(m, (0.13, 0.055, 0.03), (0.12, 0.32, 0.32), M.glow, name="EyeGlowR")
        add_box(m, (0.2, 0.06, 0.04), (0, 0.13, 0.3), M.joint)
        vents(m, (0, 0.13, 0.33), 0.16, 2, M.dark)
        add_box(m, (0.05, 0.42, 0.14), (-0.2, 0.78, 0.08), M.accent, (0, 0, 24))
        add_box(m, (0.05, 0.42, 0.14), (0.2, 0.78, 0.08), M.accent, (0, 0, -24))
        add_cyl(m, 0.018, 0.018, 0.5, (0.3, 0.82, -0.1), M.joint)
        add_sphere(m, 0.05, (0.3, 1.08, -0.1), M.accent, name="AntennaLight")
        for side in (-1, 1):
            add_cyl(m, 0.14, 0.14, 0.12, (side * 0.32, 0.28, 0), M.joint, (0, 0, 90))
            add_cyl(m, 0.07, 0.07, 0.05, (side * 0.4, 0.28, 0), M.glow, (0, 0, 90))
            armor_plate(m, (0.16, 0.34, 0.4), (side * 0.3, 0.3, -0.05), mat, M.glow, M.dark,
                        (0, side * 90, 0))

    def torso(m, mat):
        add_box(m, (0.62, 0.3, 0.5), (0, 0.78, 0), M.dark)
        add_cyl(m, 0.24, 0.28, 0.3, (0, 0.72, 0), M.joint)
        add_box(m, (1.08, 0.92, 0.64), (0, 0.42, 0), mat)
        armor_plate(m, (0.46, 0.52, 0.12), (-0.28, 0.58, 0.36), mat, M.glow, M.dark, (-6, 8, 0))
        armor_plate(m, (0.46, 0.52, 0.12), (0.28, 0.58, 0.36), mat, M.glow, M.dark, (-6, -8, 0))
        add_torus(m, 0.17, 0.24, (0, 0.58, 0.42), M.joint, (90, 0, 0), "CoreRing")
        add_sphere(m, 0.15, (0, 0.58, 0.44), M.glow, (1, 1, 0.55), "CoreGlow")
        vents(m, (-0.34, 0.12, 0.34), 0.3, 3, M.dark)
        vents(m, (0.34, 0.12, 0.34), 0.3, 3, M.dark)
        add_box(m, (0.84, 0.3, 0.58), (0, -0.14, 0), M.dark)
        add_box(m, (0.5, 0.1, 0.06), (0, -0.1, 0.31), M.accent)
        for side in (-1, 1):
            armor_plate(m, (0.42, 0.55, 0.1), (side * 0.42, -0.42, 0.22), mat, M.accent,
                        M.dark, (14, side * -10, side * 6))
            armor_plate(m, (0.4, 0.5, 0.1), (side * 0.58, -0.4, -0.12), mat, M.accent,
                        M.dark, (8, side * -55, side * 8))
            piston(m, (side * 0.48, 0.05, -0.3), 0.5, M.dark, M.joint, (12, 0, side * 8))

    def arm(m, mat, side):
        add_sphere(m, 0.3, (side * 0.1, 0, 0), M.joint)
        armor_plate(m, (0.52, 0.55, 0.62), (side * 0.22, 0.14, 0), mat, M.glow, M.dark,
                    (0, 0, side * -8))
        add_box(m, (0.56, 0.1, 0.66), (side * 0.24, 0.46, 0), M.dark, (0, 0, side * -8))
        add_cyl(m, 0.17, 0.14, 0.62, (side * 0.2, -0.48, 0), M.joint)
        piston(m, (side * 0.34, -0.5, -0.16), 0.55, M.dark, M.joint)
        add_sphere(m, 0.19, (side * 0.2, -0.82, 0), M.dark)
        armor_plate(m, (0.42, 0.78, 0.5), (side * 0.22, -1.22, 0.02), mat, M.accent, M.dark)
        add_box(m, (0.08, 0.5, 0.3), (side * 0.48, -1.2, 0), M.dark, (0, 0, side * 5))
        add_box(m, (0.28, 0.32, 0.32), (side * 0.22, -1.78, 0), M.dark)
        for i in range(3):
            add_box(m, (0.07, 0.22, 0.07),
                    (side * 0.22 + (i - 1) * 0.1, -2.02, 0.06), M.joint, (18, 0, 0))

    def leg(m, mat, side):
        armor_plate(m, (0.46, 0.82, 0.54), (0, 1.06, 0.02), mat, M.glow, M.dark)
        add_cyl(m, 0.21, 0.21, 0.34, (0, 0.58, 0), M.joint, (0, 0, 90))
        add_prism(m, (0.34, 0.34, 0.16), (0, 0.6, 0.3), M.accent)
        armor_plate(m, (0.5, 0.78, 0.6), (0, 0.3, 0.02), mat, M.accent, M.dark)
        vents(m, (side * 0.27, 0.42, 0), 0.34, 3, M.dark, (0, 90, 0))
        piston(m, (side * 0.2, 0.75, -0.28), 0.7, M.dark, M.joint, (-10, 0, 0))
        thruster(m, (0, 0.34, -0.42), 0.85, M.dark, M.glow)
        add_box(m, (0.48, 0.17, 0.86), (0, 0.09, 0.14), M.dark)
        add_prism(m, (0.44, 0.16, 0.34), (0, 0.1, 0.62), mat, (90, 0, 0))
        add_box(m, (0.5, 0.06, 0.1), (0, 0.2, 0.42), M.glow)

    def backpack(m, mat):
        add_box(m, (0.88, 1.02, 0.42), (0, 0, 0), mat)
        armor_plate(m, (0.7, 0.8, 0.1), (0, 0.05, -0.26), mat, M.accent, M.dark)
        vents(m, (0, 0.32, -0.34), 0.5, 3, M.dark)
        for side in (-1, 1):
            add_cyl(m, 0.19, 0.22, 1.05, (side * 0.34, 0.12, -0.3), M.joint)
            add_torus(m, 0.2, 0.25, (side * 0.34, 0.42, -0.3), M.accent)
            thruster(m, (side * 0.34, -0.52, -0.3), 1.25, M.dark, M.glow)
            add_box(m, (0.95, 0.07, 0.42), (side * 0.82, 0.52, -0.18), mat,
                    (0, side * -18, side * 22))
            add_box(m, (0.9, 0.04, 0.1), (side * 0.84, 0.56, -0.36), M.glow,
                    (0, side * -18, side * 22))
        add_box(m, (0.54, 0.2, 0.14), (0, 0.66, -0.08), M.dark)
        add_sphere(m, 0.09, (0, 0.66, -0.18), M.glow, name="BackpackLight")

    head(mounts["head"], pm["head"])
    torso(mounts["torso"], pm["torso"])
    arm(mounts["arm_l"], pm["arm_l"], -1)
    arm(mounts["arm_r"], pm["arm_r"], 1)
    leg(mounts["leg_l"], pm["leg_l"], -1)
    leg(mounts["leg_r"], pm["leg_r"], 1)
    backpack(mounts["backpack"], pm["backpack"])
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
              "WeakCore", "BossMuzzle"}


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
    export_one(build_robot, "robot.glb")
    export_one(build_mech, "mech.glb")
    export_one(build_boss, "boss.glb")
    print("BUILD_MODELS_DONE")
