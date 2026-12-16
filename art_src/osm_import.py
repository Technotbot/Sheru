#!/usr/bin/env python3
"""
Download OpenStreetMap highways for Sheru's 4 launch zones (Z02, Z04, Z05, Z06)
at 1:1 metre scale via the Overpass API and build a simplified, connected
road graph in data/world/osm_roads.json.

Only the processed graph JSON is written (never a raw Overpass dump).
OSM data is © OpenStreetMap contributors, ODbL.
"""

from __future__ import annotations

import argparse
import json
import math
import pathlib
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from collections import deque
from typing import Dict, List, Optional, Set, Tuple

ROOT = pathlib.Path(__file__).resolve().parents[1]
LAYOUT_PATH = ROOT / "data" / "world" / "layout.json"
ANCHORS_PATH = ROOT / "data" / "world" / "anchors.json"
OUT_PATH = ROOT / "data" / "world" / "osm_roads.json"

OVERPASS_URLS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
]

# 1:1 projection constants at Mumbai's mean latitude (~18.98 deg N).
# Game world coordinates: +X = East, -Z = North, Y = 0 ground.
MEAN_LAT_DEG = 18.98
M_PER_DEG_LAT = 111320.0
M_PER_DEG_LON = 111320.0 * math.cos(math.radians(MEAN_LAT_DEG))

# Each launch area in Mumbai mapped at 1:1 metre scale into its data/zones.json
# vertical band [z_min, z_max], leaving space for seam connectors at zone edges.
ZONE_CONFIGS = [
    {
        "zone": "Z02",
        "name": "Fort, Churchgate, Marine Drive",
        "bbox": (18.9175, 72.8190, 18.9368, 72.8420),  # (south, west, north, east)
        "ref_latlon": (18.9220, 72.8347),              # Gateway of India
        "ref_xz": (1456.0, -190.0),                    # Aligns Marine Drive & Gateway
        "z_range": (-1885.0, 380.0),
    },
    {
        "zone": "Z04",
        "name": "Byculla, Mazgaon",
        "bbox": (18.9570, 72.8220, 18.9722, 72.8480),
        "ref_latlon": (18.9585, 72.8315),              # Chor Bazaar / Bhendi Bazaar
        "ref_xz": (1060.0, -2140.0),
        "z_range": (-3685.0, -1915.0),
    },
    {
        "zone": "Z05",
        "name": "Dadar, Matunga, Parel, Worli",
        "bbox": (19.0020, 72.8165, 19.0225, 72.8460),
        "ref_latlon": (19.0135, 72.8330),              # Prabhadevi / Dadar / Parel
        "ref_xz": (1320.0, -4750.0),
        "z_range": (-6085.0, -3715.0),
    },
    {
        "zone": "Z06",
        "name": "Mahim, Dharavi, Sion",
        "bbox": (19.0335, 72.8380, 19.0535, 72.8615),
        "ref_latlon": (19.0435, 72.8490),              # Mahim - Dharavi - Sion
        "ref_xz": (1350.0, -7300.0),
        "z_range": (-8380.0, -6115.0),
    },
]

HIGHWAY_WIDTH = {
    "motorway": 16.0,
    "motorway_link": 12.0,
    "trunk": 16.0,
    "trunk_link": 12.0,
    "primary": 16.0,
    "primary_link": 11.0,
    "secondary": 13.0,
    "secondary_link": 10.0,
    "tertiary": 10.0,
    "tertiary_link": 9.0,
    "residential": 9.0,
    "living_street": 8.0,
    "unclassified": 9.0,
}

HW_CLASS_REGEX = "^(motorway|motorway_link|trunk|trunk_link|primary|primary_link|secondary|secondary_link|tertiary|tertiary_link|residential|living_street|unclassified)$"

MERGE_RADIUS_M = 16.0
SIMPLIFY_EPSILON_M = 5.5
MIN_EDGE_LEN_M = 10.0


def interp_poly(pts: List[List[float]], z: float) -> float:
    if not pts:
        return 0.0
    if z >= float(pts[0][0]):
        return float(pts[0][1])
    for i in range(len(pts) - 1):
        z0, x0 = float(pts[i][0]), float(pts[i][1])
        z1, x1 = float(pts[i + 1][0]), float(pts[i + 1][1])
        if z <= z0 and z >= z1:
            t = (z - z0) / (z1 - z0) if z1 != z0 else 0.0
            return x0 + (x1 - x0) * t
    return float(pts[-1][1])


def is_valid_land_point(x: float, z: float, layout: dict, z_range: Tuple[float, float]) -> bool:
    z_min, z_max = z_range
    if z < z_min or z > z_max:
        return False
    cx = interp_poly(layout.get("coast", []), z) + 32.0
    ex = interp_poly(layout.get("east_edge", []), z) - 24.0
    return cx <= x <= ex


def latlon_to_xz(lat: float, lon: float, cfg: dict) -> Tuple[float, float]:
    lat0, lon0 = cfg["ref_latlon"]
    x0, z0 = cfg["ref_xz"]
    x = x0 + (lon - lon0) * M_PER_DEG_LON
    z = z0 - (lat - lat0) * M_PER_DEG_LAT   # north = -Z
    return (x, z)


def fetch_osm_api_tiled(bbox: Tuple[float, float, float, float]) -> dict:
    """Fallback fetcher using official OpenStreetMap API v0.6 /map in small tiles."""
    s, w, n, e = bbox
    tile_step = 0.0085
    osm_nodes: Dict[int, Tuple[float, float]] = {}
    osm_ways: Dict[int, dict] = {}
    lat = s
    while lat < n - 1e-6:
        lat_top = min(n, lat + tile_step)
        lon = w
        while lon < e - 1e-6:
            lon_right = min(e, lon + tile_step)
            url = (
                "https://api.openstreetmap.org/api/0.6/map?"
                f"bbox={lon:.5f},{lat:.5f},{lon_right:.5f},{lat_top:.5f}"
            )
            xml_bytes: Optional[bytes] = None
            for attempt in range(6):
                req = urllib.request.Request(
                    url,
                    headers={"User-Agent": "SheruGameOSMImport/0.8"},
                )
                try:
                    with urllib.request.urlopen(req, timeout=35) as resp:
                        xml_bytes = resp.read()
                    break
                except (urllib.error.URLError, TimeoutError, ConnectionResetError, ssl.SSLError, OSError) as err:
                    if attempt == 5:
                        raise RuntimeError(f"OSM 0.6 tile failed ({url}): {err}") from err
                    wait_s = min(15.0, 1.5 * (attempt + 1))
                    print(f"    Retry {attempt + 1}/5 after {wait_s:.1f}s ({err})", file=sys.stderr)
                    time.sleep(wait_s)
            if xml_bytes:
                root = ET.fromstring(xml_bytes)
                for nd in root.findall("node"):
                    nid = int(nd.attrib["id"])
                    osm_nodes[nid] = (float(nd.attrib["lat"]), float(nd.attrib["lon"]))
                for way in root.findall("way"):
                    tags = {t.attrib["k"]: t.attrib["v"] for t in way.findall("tag") if "k" in t.attrib and "v" in t.attrib}
                    if tags.get("highway") not in HIGHWAY_WIDTH:
                        continue
                    wid = int(way.attrib["id"])
                    if wid not in osm_ways:
                        osm_ways[wid] = {
                            "type": "way",
                            "id": wid,
                            "tags": tags,
                            "nodes": [int(nr.attrib["ref"]) for nr in way.findall("nd") if "ref" in nr.attrib],
                        }
            time.sleep(0.25)
            lon = lon_right
        lat = lat_top
    elements: List[dict] = [{"type": "node", "id": nid, "lat": ll[0], "lon": ll[1]} for nid, ll in osm_nodes.items()]
    elements.extend(osm_ways.values())
    return {"elements": elements}


def fetch_overpass(bbox: Tuple[float, float, float, float], source: str = "auto") -> dict:
    if source == "osm06":
        return fetch_osm_api_tiled(bbox)
    s, w, n, e = bbox
    query = f"""[out:json][timeout:20];
(
  way["highway"]({s},{w},{n},{e});
);
(._;>;);
out body;"""
    payload = urllib.parse.urlencode({"data": query}).encode("utf-8")
    for url in OVERPASS_URLS:
        req = urllib.request.Request(
            url,
            data=payload,
            headers={
                "User-Agent": "SheruGameOSMImport/0.8",
                "Accept": "*/*",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=18) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as err:
            print(f"  Overpass {url} unavailable ({err}), checking next source...", file=sys.stderr)
    print(f"  Falling back to official OpenStreetMap 0.6 map API tiles for bbox {bbox}...", file=sys.stderr)
    return fetch_osm_api_tiled(bbox)


def dp_simplify(pts: List[Tuple[float, float]], eps: float) -> List[Tuple[float, float]]:
    if len(pts) <= 2:
        return pts
    ax, az = pts[0]
    bx, bz = pts[-1]
    abx, abz = bx - ax, bz - az
    ab2 = abx * abx + abz * abz
    best_i = 0
    best_d = -1.0
    for i in range(1, len(pts) - 1):
        px, pz = pts[i]
        if ab2 < 1e-9:
            d = math.hypot(px - ax, pz - az)
        else:
            t = max(0.0, min(1.0, ((px - ax) * abx + (pz - az) * abz) / ab2))
            qx, qz = ax + abx * t, az + abz * t
            d = math.hypot(px - qx, pz - qz)
        if d > best_d:
            best_d = d
            best_i = i
    if best_d > eps:
        left = dp_simplify(pts[: best_i + 1], eps)
        right = dp_simplify(pts[best_i:], eps)
        return left[:-1] + right
    return [pts[0], pts[-1]]


class SpatialGraphBuilder:
    def __init__(self, cell_size: float = MERGE_RADIUS_M):
        self.cell = cell_size
        self.nodes: List[List[float]] = []   # [x, z]
        self.buckets: Dict[Tuple[int, int], List[int]] = {}
        self.edges: Dict[Tuple[int, int], float] = {}

    def _bkey(self, x: float, z: float) -> Tuple[int, int]:
        return (int(math.floor(x / self.cell)), int(math.floor(z / self.cell)))

    def add_or_merge_node(self, x: float, z: float, radius: float = MERGE_RADIUS_M) -> int:
        bx, bz = self._bkey(x, z)
        best = -1
        best_d2 = radius * radius
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for idx in self.buckets.get((bx + dx, bz + dz), ()):
                    nx, nz = self.nodes[idx]
                    d2 = (nx - x) ** 2 + (nz - z) ** 2
                    if d2 <= best_d2:
                        best_d2 = d2
                        best = idx
        if best >= 0:
            return best
        idx = len(self.nodes)
        self.nodes.append([round(x, 2), round(z, 2)])
        self.buckets.setdefault((bx, bz), []).append(idx)
        return idx

    def add_edge(self, a: int, b: int, width: float) -> None:
        if a == b:
            return
        pa, pb = self.nodes[a], self.nodes[b]
        if math.hypot(pb[0] - pa[0], pb[1] - pa[1]) < MIN_EDGE_LEN_M:
            return
        key = (min(a, b), max(a, b))
        prev = self.edges.get(key, 0.0)
        if width > prev:
            self.edges[key] = width


def build_zone_graph(raw: dict, cfg: dict, layout: dict) -> SpatialGraphBuilder:
    osm_nodes: Dict[int, Tuple[float, float]] = {}
    ways: List[dict] = []
    for el in raw.get("elements", []):
        et = el.get("type")
        if et == "node":
            osm_nodes[int(el["id"])] = (float(el["lat"]), float(el["lon"]))
        elif et == "way":
            ways.append(el)

    gb = SpatialGraphBuilder(MERGE_RADIUS_M)
    z_range = cfg["z_range"]

    # Keep track of node frequency across ways so true intersections aren't over-simplified away.
    ref_counts: Dict[int, int] = {}
    for w in ways:
        for nid in w.get("nodes", []):
            ref_counts[int(nid)] = ref_counts.get(int(nid), 0) + 1

    for w in ways:
        tags = w.get("tags", {})
        hw = tags.get("highway", "")
        width = HIGHWAY_WIDTH.get(hw)
        if width is None:
            continue
        # Only take main carriageways + named/paved local roads inside OSM data
        raw_pts: List[Tuple[float, float, bool]] = []
        for idx, nid in enumerate(w.get("nodes", [])):
            ll = osm_nodes.get(int(nid))
            if ll is None:
                continue
            x, z = latlon_to_xz(ll[0], ll[1], cfg)
            is_junc = idx == 0 or idx == len(w["nodes"]) - 1 or ref_counts.get(int(nid), 0) > 1
            raw_pts.append((x, z, is_junc))
        if len(raw_pts) < 2:
            continue

        # Split into contiguous land runs while preserving junction vertices
        runs: List[List[Tuple[float, float, bool]]] = []
        cur: List[Tuple[float, float, bool]] = []
        for x, z, is_junc in raw_pts:
            if is_valid_land_point(x, z, layout, z_range):
                cur.append((x, z, is_junc))
            else:
                if len(cur) >= 2:
                    runs.append(cur)
                cur = []
        if len(cur) >= 2:
            runs.append(cur)

        for run in runs:
            # Break run at junctions so intersection nodes keep exact placement,
            # then Douglas-Peucker simplify spans between junctions.
            seg: List[Tuple[float, float]] = []
            poly_out: List[Tuple[float, float]] = []
            for x, z, is_junc in run:
                seg.append((x, z))
                if is_junc and len(seg) >= 2:
                    simp = dp_simplify(seg, SIMPLIFY_EPSILON_M)
                    if poly_out:
                        poly_out.extend(simp[1:])
                    else:
                        poly_out.extend(simp)
                    seg = [(x, z)]
            if len(seg) >= 2:
                simp = dp_simplify(seg, SIMPLIFY_EPSILON_M)
                if poly_out:
                    poly_out.extend(simp[1:])
                else:
                    poly_out.extend(simp)

            if len(poly_out) < 2:
                continue
            prev_idx = gb.add_or_merge_node(poly_out[0][0], poly_out[0][1], MERGE_RADIUS_M)
            for px, pz in poly_out[1:]:
                nxt_idx = gb.add_or_merge_node(px, pz, MERGE_RADIUS_M)
                if nxt_idx != prev_idx:
                    pa = gb.nodes[prev_idx]
                    pb = gb.nodes[nxt_idx]
                    if math.hypot(pb[0] - pa[0], pb[1] - pa[1]) >= MIN_EDGE_LEN_M:
                        gb.add_edge(prev_idx, nxt_idx, width)
                        prev_idx = nxt_idx

    return gb


def stitch_components(
    nodes: List[List[float]],
    edges: Dict[Tuple[int, int], float],
    max_bridge_m: float = 180.0,
) -> Tuple[List[List[float]], Dict[Tuple[int, int], float]]:
    """Connect disconnected subgraphs into a single connected road graph."""
    n = len(nodes)
    if n == 0:
        return nodes, edges

    def get_components() -> List[List[int]]:
        adj: List[List[int]] = [[] for _ in range(n)]
        for a, b in edges:
            adj[a].append(b)
            adj[b].append(a)
        seen = [False] * n
        comps: List[List[int]] = []
        for i in range(n):
            if seen[i] or not adj[i]:
                continue
            q = deque([i])
            seen[i] = True
            comp: List[int] = []
            while q:
                u = q.popleft()
                comp.append(u)
                for v in adj[u]:
                    if not seen[v]:
                        seen[v] = True
                        q.append(v)
            comps.append(comp)
        comps.sort(key=len, reverse=True)
        return comps

    comps = get_components()
    if not comps:
        return [], {}

    main = set(comps[0])
    for comp in comps[1:]:
        best_pair: Optional[Tuple[int, int]] = None
        best_d = max_bridge_m
        for u in comp:
            ux, uz = nodes[u]
            for v in main:
                vx, vz = nodes[v]
                d = math.hypot(vx - ux, vz - uz)
                if d < best_d:
                    best_d = d
                    best_pair = (u, v)
        if best_pair is not None and best_d >= MIN_EDGE_LEN_M:
            u, v = best_pair
            edges[(min(u, v), max(u, v))] = 10.0
            main.update(comp)

    # Prune back to largest connected component so 0 unreachable islands remain.
    comps = get_components()
    keep = comps[0]
    remap = {old: new for new, old in enumerate(keep)}
    out_nodes = [nodes[old] for old in keep]
    out_edges: Dict[Tuple[int, int], float] = {}
    for (a, b), w in edges.items():
        if a in remap and b in remap:
            ra, rb = remap[a], remap[b]
            out_edges[(min(ra, rb), max(ra, rb))] = w
    return out_nodes, out_edges


def merge_zones_and_connect(zone_graphs: List[Tuple[dict, SpatialGraphBuilder]]) -> Tuple[List[List[float]], List[List]]:
    all_nodes: List[List[float]] = []
    all_edges: Dict[Tuple[int, int], float] = {}
    zone_slices: List[Tuple[int, int]] = []

    for _cfg, gb in zone_graphs:
        cn, ce = stitch_components(gb.nodes, dict(gb.edges), max_bridge_m=140.0)
        offset = len(all_nodes)
        all_nodes.extend(cn)
        for (a, b), w in ce.items():
            all_edges[(a + offset, b + offset)] = w
        zone_slices.append((offset, offset + len(cn)))

    # Connect adjacent launch zones across seams (z = -1900, -3700, -6100) using
    # west/central/east arterial bridges so cross-city GPS routing never breaks.
    for i in range(len(zone_slices) - 1):
        s0, e0 = zone_slices[i]
        s1, e1 = zone_slices[i + 1]
        if e0 <= s0 or e1 <= s1:
            continue
        # Northernmost nodes of south zone, southernmost nodes of north zone across 3 X bands
        for x_lo, x_hi in [(-200.0, 850.0), (850.0, 1650.0), (1650.0, 3000.0)]:
            cand_s = [u for u in range(s0, e0) if x_lo <= all_nodes[u][0] <= x_hi]
            cand_n = [v for v in range(s1, e1) if x_lo <= all_nodes[v][0] <= x_hi]
            if not cand_s or not cand_n:
                cand_s = list(range(s0, e0))
                cand_n = list(range(s1, e1))
            cand_s.sort(key=lambda u: all_nodes[u][1])              # smallest z (most north)
            cand_n.sort(key=lambda v: all_nodes[v][1], reverse=True)  # largest z (most south)
            best_pair = None
            best_d = 1e9
            for u in cand_s[:25]:
                for v in cand_n[:25]:
                    d = math.hypot(all_nodes[v][0] - all_nodes[u][0], all_nodes[v][1] - all_nodes[u][1])
                    if d < best_d:
                        best_d = d
                        best_pair = (u, v)
            if best_pair is not None:
                u, v = best_pair
                all_edges[(min(u, v), max(u, v))] = 16.0

    # Add a clean coastal Marine Drive / Worli boulevard spine near edge if needed and verify 1 component
    final_nodes, final_edges = stitch_components(all_nodes, all_edges, max_bridge_m=600.0)
    edge_list = [[a, b, round(w, 1)] for (a, b), w in sorted(final_edges.items())]
    return final_nodes, edge_list


def check_anchors(nodes: List[List[float]], edges: List[List], layout: dict) -> None:
    anchors = json.loads(ANCHORS_PATH.read_text())["anchors"]
    sw = float(layout.get("sidewalk_width", 3.0))

    def dist_to_edge(px: float, pz: float, a: int, b: int) -> float:
        ax, az = nodes[a]
        bx, bz = nodes[b]
        vx, vz = bx - ax, bz - az
        l2 = vx * vx + vz * vz
        if l2 < 1e-6:
            return math.hypot(px - ax, pz - az)
        t = max(0.0, min(1.0, ((px - ax) * vx + (pz - az) * vz) / l2))
        return math.hypot(px - (ax + vx * t), pz - (az + vz * t))

    def closest_road_pt(px: float, pz: float) -> Tuple[float, float, float]:
        best_d = 1e9
        best_pt = (px, pz)
        for a, b, w in edges:
            ax, az = nodes[a]
            bx, bz = nodes[b]
            vx, vz = bx - ax, bz - az
            l2 = vx * vx + vz * vz
            if l2 < 1e-6:
                continue
            t = max(0.0, min(1.0, ((px - ax) * vx + (pz - az) * vz) / l2))
            qx, qz = ax + vx * t, az + vz * t
            d = math.hypot(px - qx, pz - qz)
            if d < best_d:
                best_d = d
                best_pt = (qx, qz)
        return best_d, best_pt[0], best_pt[1]

    off_road = []
    water = []
    for k, v in anchors.items():
        px, pz = float(v["pos"][0]), float(v["pos"][1])
        cx = interp_poly(layout.get("coast", []), pz)
        if px < cx:
            water.append((k, px, pz, cx))
        d, rx, rz = closest_road_pt(px, pz)
        # Sidewalk edge is ~8m from road centre; > 14m means inside an OSM block interior
        if d > 14.0 + sw:
            off_road.append((k, v.get("zone", "?"), (px, pz), d, (round(rx, 1), round(rz, 1))))

    print(f"Anchors checked: {len(anchors)}, water: {len(water)}, inside block (>17m from street centre): {len(off_road)}")
    for item in off_road:
        print("  BLOCK_INTERIOR:", item)
    for item in water:
        print("  WATER:", item)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true", help="Do not overwrite osm_roads.json")
    ap.add_argument("--check-only", action="store_true", help="Check existing osm_roads.json against anchors")
    ap.add_argument("--source", choices=["auto", "osm06"], default="auto", help="Map data source")
    ap.add_argument("--cache-dir", default="/tmp/sheru_osm_cache", help="Temporary processed zone cache (outside repo)")
    args = ap.parse_args()

    layout = json.loads(LAYOUT_PATH.read_text())

    if args.check_only:
        data = json.loads(OUT_PATH.read_text())
        check_anchors(data["nodes"], data["edges"], layout)
        return 0

    cache_dir = pathlib.Path(args.cache_dir)
    cache_dir.mkdir(parents=True, exist_ok=True)

    zone_graphs: List[Tuple[dict, SpatialGraphBuilder]] = []
    for cfg in ZONE_CONFIGS:
        zcache = cache_dir / f"{cfg['zone']}.json"
        if zcache.exists():
            cached = json.loads(zcache.read_text())
            gb = SpatialGraphBuilder(MERGE_RADIUS_M)
            gb.nodes = cached["nodes"]
            gb.edges = {(int(a), int(b)): float(w) for a, b, w in cached["edges"]}
            print(f"Loaded cached processed zone {cfg['zone']}: {len(gb.nodes)} nodes, {len(gb.edges)} edges", file=sys.stderr)
        else:
            print(f"Fetching OSM highways for {cfg['zone']} ({cfg['name']}) bbox={cfg['bbox']}...", file=sys.stderr)
            raw = fetch_overpass(cfg["bbox"], args.source)
            gb = build_zone_graph(raw, cfg, layout)
            print(f"  -> {len(gb.nodes)} nodes, {len(gb.edges)} edges", file=sys.stderr)
            zcache.write_text(json.dumps({
                "nodes": gb.nodes,
                "edges": [[a, b, w] for (a, b), w in sorted(gb.edges.items())],
            }))
        zone_graphs.append((cfg, gb))

    nodes, edges = merge_zones_and_connect(zone_graphs)
    print(f"Merged & connected OSM road graph: {len(nodes)} nodes, {len(edges)} edges", file=sys.stderr)

    out = {
        "_note": "Simplified real-Mumbai OpenStreetMap road graph (1:1 metre scale per launch zone). Generated by art_src/osm_import.py.",
        "attribution": "Map data © OpenStreetMap contributors, ODbL",
        "zones": [
            {
                "zone": c["zone"],
                "name": c["name"],
                "bbox": list(c["bbox"]),
                "ref_latlon": list(c["ref_latlon"]),
                "ref_xz": list(c["ref_xz"]),
                "z_range": list(c["z_range"]),
            }
            for c in ZONE_CONFIGS
        ],
        "nodes": nodes,
        "edges": edges,
    }
    if not args.dry_run:
        OUT_PATH.write_text(json.dumps(out, separators=(",", ":")) + "\n")
        print(f"Wrote {OUT_PATH} ({OUT_PATH.stat().st_size} bytes)", file=sys.stderr)
    check_anchors(nodes, edges, layout)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
