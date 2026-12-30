"""Writes the .DS_Store that lays out the disk image window: layout.py out alias

Finder can only be scripted with a permission prompt and an open desktop session, so the file is
written directly. It is a small B-tree with one leaf inside a buddy allocator.
"""
import plistlib, struct, sys

out, alias = sys.argv[1], open(sys.argv[2], "rb").read()

def record(name, code, kind, data):
    if kind == b"blob": data = struct.pack(">I", len(data)) + data
    return struct.pack(">I", len(name)) + name.encode("utf-16-be") + code + kind + data

def plist(value): return plistlib.dumps(value, fmt=plistlib.FMT_BINARY)
def place(x, y): return struct.pack(">IIII", x, y, 0xFFFFFFFF, 0xFFFF0000)

window = {"WindowBounds": "{{240, 160}, {660, 428}}", "ShowStatusBar": False, "ShowToolbar": False, "ShowTabView": False,
          "ShowSidebar": False, "ShowPathbar": False, "ContainerShowSidebar": False}
icons = {"viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": 112.0, "textSize": 13.0, "labelOnBottom": True,
         "showIconPreview": True, "showItemInfo": False, "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0,
         "scrollPositionX": 0.0, "scrollPositionY": 0.0, "backgroundType": 2, "backgroundImageAlias": alias,
         "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0}
# Sorted by name, then by code.
records = [record(".", b"bwsp", b"blob", plist(window)), record(".", b"icvp", b"blob", plist(icons)),
           record(".", b"vSrn", b"long", struct.pack(">I", 1)),
           record("Applications", b"Iloc", b"blob", place(480, 190)), record("Karecik.app", b"Iloc", b"blob", place(180, 190))]
leaf = struct.pack(">II", 0, len(records)) + b"".join(records)
assert len(leaf) <= 4096
tree = struct.pack(">IIIII", 2, 0, len(records), 1, 4096)

# Blocks are powers of two; an address holds the offset and the exponent.
root_at, tree_at, leaf_at = 0x800, 0x20, 0x1000
addresses = [root_at | 11, tree_at | 5, leaf_at | 12]
root = struct.pack(">II", len(addresses), 0) + struct.pack(">256I", *addresses, *[0] * 253)
root += struct.pack(">I", 1) + b"\x04DSDB" + struct.pack(">I", 1)
free = {n: [1 << n] for n in [*range(6, 11), *range(13, 31)]}
for n in range(32): root += struct.pack(f">I{len(free.get(n, []))}I", len(free.get(n, [])), *free.get(n, []))

data = bytearray(0x2000)
data[0:32] = b"Bud1" + struct.pack(">III", root_at, 2048, root_at) + bytes(16)
for at, block in ((tree_at, tree), (root_at, root), (leaf_at, leaf)): data[at:at + len(block)] = block
open(out, "wb").write(struct.pack(">I", 1) + data)
