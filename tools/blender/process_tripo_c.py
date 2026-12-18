#!/usr/bin/env python3
"""M15 Tripo C型外觀處理（免費非商用，僅造型測試）。

輸入：Tripo 匯出的 GLB（單一網格、高面數、4K 貼圖）
處理：減面至手機可用、貼圖縮至 1024、依空間區域拆七部位、
      建立與 A/B 型一致的 Mount_<part> 掛載點、縮放至遊戲高度。
輸出：assets/models/robot_c.glb + assets/models/robot_c.b64（base64 文字，
      供 Godot 執行期解碼載入，免 CI 生成、免二進位推送）

用法：blender -b --factory-startup -P tools/blender/process_tripo_c.py -- <tripo.glb>
授權：Tripo 免費版模型公開、非商用；正式上架前必須移除或取得授權。
"""
import base64
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "models")
os.makedirs(OUT, exist_ok=True)

TARGET_HEIGHT = 3.6      # 與 A/B 型機器人展示高度一致
DECIMATE_RATIO = 0.04    # 449,868 -> 約 18,000 面
TEXTURE_SIZE = 1024

# 七掛載點（Godot 座標 x右 y上 z前）-> Blender (x,-z,y)
MOUNTS_GODOT = {
    "head": (0, 2.78, 0), "torso": (0, 1.55, 0),
    "arm_l": (-0.88, 2.28, 0), "arm_r": (0.88, 2.28, 0),
    "leg_l": (-0.34, 0, 0), "leg_r": (0.34, 0, 0),
    "backpack": (0, 1.98, -0.5),
}


def classify(c):
    """正規化座標 c=(x,y,z)，z=0..1 高度，x 左右，y 前後（+y 為背面）。"""
    x, y, z = c
    if z > 0.82 and abs(x) < 0.17:
        return "head"
    if abs(x) > 0.21 and z > 0.42:
        return "arm_l" if x < 0 else "arm_r"
    if z < 0.50:
        return "leg_l" if x < 0 else "leg_r"
    if y > 0.055 and abs(x) < 0.20 and 0.52 < z < 0.84:
        return "backpack"
    return "torso"


def main():
    src = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert len(meshes) == 1, f"預期單一網格，實際 {len(meshes)}"
    obj = meshes[0]
    print("SOURCE", obj.name, "verts", len(obj.data.vertices),
          "polys", len(obj.data.polygons), "dim", tuple(obj.dimensions))

    # 貼圖縮小（手機記憶體）
    for img in bpy.data.images:
        if img.size[0] > TEXTURE_SIZE:
            img.scale(TEXTURE_SIZE, TEXTURE_SIZE)
            print("TEXTURE", img.name, "->", TEXTURE_SIZE)

    # 材質改名（避免 model_loader 基底色覆蓋 Tripo 貼圖顏色）
    for mat in bpy.data.materials:
        mat.name = "tripo_c"

    # 減面
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("decimate", "DECIMATE")
    mod.ratio = DECIMATE_RATIO
    bpy.ops.object.modifier_apply(modifier=mod.name)
    print("DECIMATED polys", len(obj.data.polygons))

    # 正規化座標分類（原始尺寸：高 1.0，腳底 z=0）
    bb = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    minv = Vector((min(v[i] for v in bb) for i in range(3)))
    maxv = Vector((max(v[i] for v in bb) for i in range(3)))
    size = maxv - minv
    print("BOUNDS min", tuple(minv), "max", tuple(maxv))

    def norm(world):
        return ((world.x - minv.x) / size.x - 0.5,
                (world.y - minv.y) / size.y - 0.5,
                (world.z - minv.z) / size.z)

    # 依分類拆七部位：複製網格後刪除不屬於該部位的面
    scale = TARGET_HEIGHT / size.z
    root = bpy.data.objects.new("RobotC", None)
    bpy.context.collection.objects.link(root)
    counts = {}
    for pid, gpos in MOUNTS_GODOT.items():
        mount = bpy.data.objects.new("Mount_" + pid, None)
        mount.location = (gpos[0], -gpos[2], gpos[1])
        bpy.context.collection.objects.link(mount)
        mount.parent = root

        part = obj.copy()
        part.data = obj.data.copy()
        part.name = "Part_" + pid
        bpy.context.collection.objects.link(part)
        bm = bmesh.new()
        bm.from_mesh(part.data)
        kill = [f for f in bm.faces
                if classify(norm(part.matrix_world @ f.calc_center_median())) != pid]
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(part.data)
        bm.free()
        counts[pid] = len(part.data.polygons)
        # 縮放至遊戲高度（腳底貼地、置中）
        part.scale = (scale, scale, scale)
        part.location = (-(minv.x + size.x / 2) * scale,
                         -(minv.y + size.y / 2) * scale,
                         -minv.z * scale)
        # 部位掛 root（世界座標已校正），Mount 為獨立掛載點，避免變換重複
        part.parent = root
        print("PART", pid, "polys", counts[pid])
    bpy.data.objects.remove(obj, do_unlink=True)

    path = os.path.join(OUT, "robot_c.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
                              export_apply=True, export_yup=True,
                              export_tangents=False)
    data = open(path, "rb").read()
    b64 = base64.b64encode(data).decode()
    with open(os.path.join(OUT, "robot_c.b64"), "w") as f:
        for i in range(0, len(b64), 100):
            f.write(b64[i:i + 100] + "\n")
    print("EXPORTED", path, len(data), "bytes b64", len(b64),
          "total_polys", sum(counts.values()))


if __name__ == "__main__":
    main()
