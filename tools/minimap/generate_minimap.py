#!/usr/bin/env python3
"""Generate a fully revealed OTClient minimap (.otmm) and a map markers file from the server map.

Reads:
  * the world map (.otbm)                         tiles, towns, waypoints
  * data/items/appearances.dat                     automap colours, ground speed, blocking flags
  * the NPC spawn file and NPC scripts             banks, shops and boats
Writes:
  * minimap.otmm        OTMM v1, the format OTClient's g_minimap.loadOtmm() reads
  * map_markers.json    [{ "x", "y", "z", "type", "name" }] for the game_mapmarkers module

Usage (from the repository root):
  python tools/minimap/generate_minimap.py --out-dir <otclient>/data
"""

import argparse
import json
import math
import re
import struct
import sys
import time
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# OTBM node types
NODE_MAP_DATA = 2
NODE_TILE_AREA = 4
NODE_TILE = 5
NODE_ITEM = 6
NODE_TOWNS = 12
NODE_TOWN = 13
NODE_HOUSETILE = 14
NODE_WAYPOINT = 16

ATTR_TILE_FLAGS = 3
ATTR_ITEM = 9

# OTMM
OTMM_SIGNATURE = 0x4D4D544F
BLOCK = 64
FLAG_SEEN, FLAG_NOT_PATHABLE, FLAG_NOT_WALKABLE = 1, 2, 4

# Marker item ids (depots and crafting stations from data/libs/systems/jobs/recipes.lua).
MARKER_ITEMS = {
    "depot": {2449, 2450, 2451, 2452, 3497, 3498, 3499, 3500},
    "oven": {2535, 2536, 2537, 2538, 2539, 2540, 2541, 2542, 6355, 6356, 6357, 6358, 6359, 6360, 6361, 6362,
             34272, 34273, 34274, 34275, 34324, 34325},
    "forge": {35155, 35156, 35157},
    "anvil": {3458, 7843},
    "loom": {32588},
    "altar": {3515, 3516, 3517, 3518, 3523, 3524},
}
MARKER_ITEM_TYPE = {item: kind for kind, items in MARKER_ITEMS.items() for item in items}
# Merge markers of the same type closer than this (a depot has a row of lockers).
MARKER_MERGE_DISTANCE = 8

PROFESSION_TYPES = {"banker": "bank", "trader": "shop", "sailor": "boat"}


# Appearances (protobuf, decoded by hand to avoid a dependency) ---------------------------------

def read_varint(buf, pos):
    result = shift = 0
    while True:
        byte = buf[pos]
        pos += 1
        result |= (byte & 0x7F) << shift
        if byte < 0x80:
            return result, pos
        shift += 7


def iter_fields(buf, start=0, end=None):
    pos, end = start, len(buf) if end is None else end
    while pos < end:
        key, pos = read_varint(buf, pos)
        field, wire = key >> 3, key & 7
        if wire == 0:
            value, pos = read_varint(buf, pos)
            yield field, wire, value, None
        elif wire == 2:
            length, pos = read_varint(buf, pos)
            yield field, wire, pos, pos + length
            pos += length
        elif wire == 5:
            yield field, wire, struct.unpack_from("<I", buf, pos)[0], None
            pos += 4
        elif wire == 1:
            yield field, wire, struct.unpack_from("<Q", buf, pos)[0], None
            pos += 8
        else:
            raise ValueError(f"unsupported protobuf wire type {wire}")


class ItemInfo:
    __slots__ = ("color", "speed", "unpass", "avoid", "ground", "top_order")

    def __init__(self):
        self.color = 0
        self.speed = 0
        self.unpass = False
        self.avoid = False
        self.ground = False
        self.top_order = False


def load_appearances(path):
    buf = path.read_bytes()
    items = {}
    for field, wire, start, end in iter_fields(buf):
        if field != 1 or wire != 2:  # Appearances.object
            continue
        info, item_id = ItemInfo(), None
        for f, w, s, e in iter_fields(buf, start, end):
            if f == 1 and w == 0:
                item_id = s
            elif f == 3 and w == 2:  # flags
                for ff, fw, fs, fe in iter_fields(buf, s, e):
                    if ff == 1 and fw == 2:  # bank (ground)
                        info.ground = True
                        for bf, bw, bs, _ in iter_fields(buf, fs, fe):
                            if bf == 1 and bw == 0:
                                info.speed = bs
                    elif ff in (2, 3, 4) and fw == 0 and fs:  # clip, bottom, top
                        info.top_order = True
                    elif ff == 13 and fw == 0:
                        info.unpass = bool(fs)
                    elif ff == 16 and fw == 0:
                        info.avoid = bool(fs)
                    elif ff == 30 and fw == 2:  # automap
                        for af, aw, as_, _ in iter_fields(buf, fs, fe):
                            if af == 1 and aw == 0:
                                info.color = as_
        if item_id is not None:
            items[item_id] = info
    return items


# OTBM ---------------------------------------------------------------------------------------------

class Node:
    __slots__ = ("type", "data", "props_done", "ctx")

    def __init__(self, node_type):
        self.type = node_type
        self.data = bytearray()
        self.props_done = False
        self.ctx = None


def read_string(data, pos):
    length = struct.unpack_from("<H", data, pos)[0]
    pos += 2
    return data[pos:pos + length].decode("latin-1"), pos + length


class MapReader:
    def __init__(self, appearances):
        self.items = appearances
        self.blocks = {}
        self.towns = []
        self.waypoints = []
        self.marker_hits = []
        self.area = (0, 0, 0)
        self.tiles = 0

    def on_props(self, node, parent):
        data = node.data
        if node.type == NODE_TILE_AREA:
            self.area = struct.unpack_from("<HHB", data, 0)
        elif node.type in (NODE_TILE, NODE_HOUSETILE):
            ax, ay, az = self.area
            x, y = ax + data[0], ay + data[1]
            pos = 2 + (4 if node.type == NODE_HOUSETILE else 0)
            items = []
            while pos < len(data):
                attr = data[pos]
                pos += 1
                if attr == ATTR_TILE_FLAGS:
                    pos += 4
                elif attr == ATTR_ITEM:
                    items.append(struct.unpack_from("<H", data, pos)[0])
                    pos += 2
                else:
                    break
            node.ctx = (x, y, az, items)
        elif node.type == NODE_ITEM and parent is not None and parent.ctx is not None and parent.type in (NODE_TILE, NODE_HOUSETILE):
            if len(data) >= 2:
                parent.ctx[3].append(struct.unpack_from("<H", data, 0)[0])
        elif node.type == NODE_TOWN:
            town_id = struct.unpack_from("<I", data, 0)[0]
            name, pos = read_string(data, 4)
            x, y, z = struct.unpack_from("<HHB", data, pos)
            self.towns.append({"id": town_id, "name": name, "x": x, "y": y, "z": z})
        elif node.type == NODE_WAYPOINT:
            name, pos = read_string(data, 0)
            x, y, z = struct.unpack_from("<HHB", data, pos)
            self.waypoints.append({"name": name, "x": x, "y": y, "z": z})

    def on_end(self, node):
        if node.type in (NODE_TILE, NODE_HOUSETILE) and node.ctx is not None:
            self.add_tile(*node.ctx)

    def add_tile(self, x, y, z, item_ids):
        self.tiles += 1
        lookup = self.items.get
        color = 0
        ground_color = 0
        speed = 0
        flags = FLAG_SEEN
        has_ground = False
        for item_id in item_ids:
            info = lookup(item_id)
            if info is None:
                continue
            if info.ground:
                has_ground = True
                speed = info.speed
                if info.color:
                    ground_color = info.color
            elif info.top_order and info.color:
                color = info.color
            if info.unpass:
                flags |= FLAG_NOT_WALKABLE | FLAG_NOT_PATHABLE
            if info.avoid:
                flags |= FLAG_NOT_PATHABLE
            kind = MARKER_ITEM_TYPE.get(item_id)
            if kind:
                self.marker_hits.append((kind, x, y, z))
        if not has_ground:
            flags |= FLAG_NOT_WALKABLE | FLAG_NOT_PATHABLE
        color = color or ground_color or 255
        speed_byte = min(math.ceil(speed / 10), 255) if speed else 10

        key = (x - x % BLOCK, y - y % BLOCK, z)
        block = self.blocks.get(key)
        if block is None:
            block = bytearray(b"\x00\xff\x0a" * (BLOCK * BLOCK))
            self.blocks[key] = block
        index = ((y % BLOCK) * BLOCK + (x % BLOCK)) * 3
        block[index] = flags
        block[index + 1] = color
        block[index + 2] = speed_byte

    def read(self, path):
        data = path.read_bytes()
        start = data.find(b"\xfe")
        if start < 0:
            raise ValueError("no OTBM root node")
        special = re.compile(rb"[\xfd\xfe\xff]")
        stack = []
        pos = start
        search = special.search
        while True:
            match = search(data, pos)
            if match is None:
                break
            index = match.start()
            if stack:
                stack[-1].data += data[pos:index]
            char = data[index]
            if char == 0xFD:
                if stack:
                    stack[-1].data.append(data[index + 1])
                pos = index + 2
            elif char == 0xFE:
                if stack and not stack[-1].props_done:
                    stack[-1].props_done = True
                    self.on_props(stack[-1], stack[-2] if len(stack) > 1 else None)
                stack.append(Node(data[index + 1]))
                pos = index + 2
            else:
                node = stack.pop()
                if not node.props_done:
                    node.props_done = True
                    self.on_props(node, stack[-1] if stack else None)
                self.on_end(node)
                pos = index + 1
                if not stack:
                    break


def write_otmm(path, blocks):
    with open(path, "wb") as out:
        description = b"OTMM 1.0 (generated from server map)"
        header = struct.pack("<IHHI", OTMM_SIGNATURE, 0, 1, 0) + struct.pack("<H", len(description)) + description
        start = len(header)
        header = struct.pack("<IHHI", OTMM_SIGNATURE, start, 1, 0) + header[12:]
        out.write(header)
        for (x, y, z), block in sorted(blocks.items(), key=lambda entry: (entry[0][2], entry[0][1], entry[0][0])):
            packed = zlib.compress(bytes(block), 6)
            out.write(struct.pack("<HHBH", x, y, z, len(packed)))
            out.write(packed)
        out.write(struct.pack("<HHB", 0xFFFF, 0xFFFF, 0xFF))


# Markers ------------------------------------------------------------------------------------------

def merge_hits(hits):
    markers = []
    for kind, x, y, z in hits:
        for marker in markers:
            if marker["type"] == kind and marker["z"] == z and abs(marker["x"] - x) <= MARKER_MERGE_DISTANCE and abs(marker["y"] - y) <= MARKER_MERGE_DISTANCE:
                break
        else:
            markers.append({"type": kind, "x": x, "y": y, "z": z})
    return markers


def npc_professions(npc_dir):
    professions = {}
    name_patterns = [re.compile(r'internalNpcName\s*=\s*"([^"]+)"'), re.compile(r'npcConfig\.name\s*=\s*"([^"]+)"')]
    profession_pattern = re.compile(r'profession\s*=\s*"([a-z ]+)"')
    for script in npc_dir.glob("*.lua"):
        text = script.read_text(encoding="utf-8", errors="ignore")
        profession = profession_pattern.search(text)
        if not profession or profession.group(1) not in PROFESSION_TYPES:
            continue
        for pattern in name_patterns:
            name = pattern.search(text)
            if name:
                professions[name.group(1).lower()] = PROFESSION_TYPES[profession.group(1)]
                break
    return professions


def npc_markers(spawn_file, npc_dir):
    professions = npc_professions(npc_dir)
    markers = []
    root = ET.parse(spawn_file).getroot()
    for spawn in root:
        cx, cy = int(spawn.get("centerx")), int(spawn.get("centery"))
        for npc in spawn:
            name = npc.get("name", "")
            kind = professions.get(name.lower())
            if kind:
                markers.append({
                    "type": kind,
                    "name": name,
                    "x": cx + int(npc.get("x", 0)),
                    "y": cy + int(npc.get("y", 0)),
                    "z": int(npc.get("z", spawn.get("centerz", 7))),
                })
    return markers


def label_markers(markers, towns):
    labels = {"depot": "Depot", "oven": "Oven", "forge": "Forge", "anvil": "Anvil", "loom": "Loom", "altar": "Altar"}

    def nearest_town(marker):
        best, best_distance = None, None
        for town in towns:
            distance = max(abs(town["x"] - marker["x"]), abs(town["y"] - marker["y"]))
            if best_distance is None or distance < best_distance:
                best, best_distance = town, distance
        return best["name"] if best and best_distance is not None and best_distance <= 250 else None

    for marker in markers:
        if "name" not in marker:
            town = nearest_town(marker)
            label = labels.get(marker["type"], marker["type"].title())
            marker["name"] = f"{label} ({town})" if town else label
    return markers


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--map", default=ROOT / "data-otservbr-global/world/otservbr.otbm", type=Path)
    parser.add_argument("--appearances", default=ROOT / "data/items/appearances.dat", type=Path)
    parser.add_argument("--npc-spawns", default=ROOT / "data-otservbr-global/world/otservbr-npc.xml", type=Path)
    parser.add_argument("--npc-dir", default=ROOT / "data-otservbr-global/npc", type=Path)
    parser.add_argument("--out-dir", default=Path("."), type=Path)
    args = parser.parse_args()

    began = time.time()
    appearances = load_appearances(args.appearances)
    print(f"appearances: {len(appearances)} items")

    reader = MapReader(appearances)
    reader.read(args.map)
    print(f"map: {reader.tiles} tiles in {len(reader.blocks)} blocks, {len(reader.towns)} towns, {len(reader.waypoints)} waypoints ({time.time() - began:.0f}s)")

    args.out_dir.mkdir(parents=True, exist_ok=True)
    otmm = args.out_dir / "minimap.otmm"
    write_otmm(otmm, reader.blocks)

    markers = [{"type": "temple", "name": f"{town['name']} Temple", "x": town["x"], "y": town["y"], "z": town["z"]} for town in reader.towns]
    markers += label_markers(merge_hits(reader.marker_hits), reader.towns)
    markers += npc_markers(args.npc_spawns, args.npc_dir)
    markers_file = args.out_dir / "map_markers.json"
    markers_file.write_text(json.dumps(markers, indent=1), encoding="utf-8")

    counts = {}
    for marker in markers:
        counts[marker["type"]] = counts.get(marker["type"], 0) + 1
    print(f"wrote {otmm} ({otmm.stat().st_size // 1024} KB) and {markers_file}: {counts} ({time.time() - began:.0f}s)")


if __name__ == "__main__":
    sys.exit(main())
