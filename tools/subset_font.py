#!/usr/bin/env python3
"""字型四步之一：掃描 scripts/scenes/project.godot 全部字元，由 Noto Sans CJK TC 子集化。
用法：python3 tools/subset_font.py && godot --headless --script tools/make_font.gd -- /tmp/myrobot_subset.ttf
"""
import glob
import os
import string

from fontTools import subset
from fontTools.ttLib import TTCollection

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
chars = set(string.printable)
for pat in ["scripts/**/*.gd", "scenes/*.tscn", "project.godot"]:
    for f in glob.glob(os.path.join(ROOT, pat), recursive=True):
        chars |= set(open(f, encoding="utf-8").read())
chars.discard("\n")
chars.discard("\r")
chars.discard("\t")
print("CHARS", len(chars))
ttc = TTCollection("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc")
font = None
for f in ttc.fonts:
    names = [n.toUnicode() for n in f["name"].names if n.nameID == 1]
    if any("TC" in n for n in names):
        font = f
        print("FACE", names[:2])
        break
assert font, "Noto Sans CJK TC face not found"
ss = subset.Subsetter(options=subset.Options())
ss.populate(text="".join(sorted(chars)))
ss.subset(font)
font.save("/tmp/myrobot_subset.ttf")
print("SUBSET_SAVED /tmp/myrobot_subset.ttf")
