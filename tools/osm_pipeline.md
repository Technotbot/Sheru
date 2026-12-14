# Replacing the placeholder map with OpenStreetMap data (future)

The launch map is generated from `data/world/layout.json` (coast polyline, grid roads, landmarks). To move to real streets:

1. Download the Mumbai extract (Geofabrik "western-zone" India PBF) on a machine with internet.
2. Clip it to the launch bounds (Fort → Sion) with `osmium extract`.
3. Convert `highway=*` ways into the road graph format (`nodes`, `edges` with width by highway class) and building footprints into block lists, projected to metres with Fort as origin, north = −Z.
4. Write the result as `data/world/roads.json` and `data/world/blocks.json`, then teach `RoadGraph.build()` and `CityBuilder` to read them when present (the generator stays as a fallback).
5. Move anchors in `anchors.json` to the new streets and run `tests/test_data.tscn` and `tests/autoplay.tscn`.

OSM data is ODbL: credit "© OpenStreetMap contributors" in the game credits.
