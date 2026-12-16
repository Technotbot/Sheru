# Replacing the placeholder map with OpenStreetMap data (future)

The launch map is generated from `data/world/layout.json` (coast polyline, grid roads, landmarks). To move to real streets:

1. Download the Mumbai extract (Geofabrik "western-zone" India PBF) on a machine with internet.
2. Clip it to the launch bounds (Fort → Sion) with `osmium extract`.
3. Convert `highway=*` ways into the road graph format (`nodes`, `edges` with width by highway class) and building footprints into block lists, projected to metres with Fort as origin, north = −Z.
4. Run `python3 art_src/osm_import.py` (writes `data/world/osm_roads.json`, a Derived Database under ODbL — keep `data/world/OSM_LICENSE.txt` alongside it). `RoadGraph.build()` and `CityBuilder` read it when `osm: true` in `data/world/layout.json`, falling back cleanly to the procedural grid when false or missing.
5. Move anchors in `anchors.json` to the new streets and run `tests/test_data.tscn` and `tests/autoplay.tscn`.

OSM data is ODbL: credit "© OpenStreetMap contributors" in the game credits.
