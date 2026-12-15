# T9 (Antigravity): v0.8 real Mumbai street layout from OpenStreetMap (after T6)

## Goal
Make the street grid follow the real layout of the 4 launch areas (Z02, Z04, Z05, Z06; see data/world/zones.json) at 1:1 scale, from OpenStreetMap.

## Licence
OSM data is ODbL. Add the credit "Map data © OpenStreetMap contributors, ODbL" to the credits screen and to README.

## Files you own
New: art_src/osm_import.py, data/world/osm_roads.json. Changes to world/road_graph.gd and world/city_builder.gd behind a setting `layout.osm = true` in data/world/layout.json, so the old grid still works when it is false.

## Steps
1. Write a script that downloads OSM highways for a bounding box (Overpass API) and turns them into a simplified road graph: nodes, edges, width class. Commit the processed JSON, not the raw dump.
2. Make RoadGraph load that graph, and make CityBuilder build roads and blocks from it.
3. Keep every existing anchor reachable. If an anchor ends up inside a building, list it in REPORT.md with a proposed new position. Do not move anchors yourself.

## Limit
This is a big change: commit in small steps, and say clearly in REPORT.md what works and what doesn't.
