class_name RoadGraph
extends RefCounted
## Road network for the launch map, generated from data/world/layout.json.
## Nodes are junctions; edges are road segments. Traffic, pedestrians, job
## routing and the minimap all use this graph. Left-hand driving.

var nodes: Array[Vector3] = []          # junction positions (y = 0)
var adj: Array = []                     # node index -> Array of neighbour indices
var edge_width: Dictionary = {}         # "a:b" (a<b) -> road width in metres
var edges: Array = []                   # [[a, b, width], ...]
var spacing: float = 150.0
var coast: Array = []
var east_edge: Array = []
var north_z: float = -8400.0
var local_w: float = 9.0
var arterial_w: float = 16.0
var sidewalk_w: float = 3.0
var _bucket: Dictionary = {}            # spatial hash for nearest-node lookups
const BUCKET := 300.0

func build(layout: Dictionary) -> void:
	spacing = float(layout.get("grid_spacing", 150))
	coast = layout.get("coast", [])
	east_edge = layout.get("east_edge", [])
	north_z = float(layout.get("boundary_z_north", -8400))
	local_w = float(layout.get("local_road_width", 9.0))
	arterial_w = float(layout.get("arterial_road_width", 16.0))
	sidewalk_w = float(layout.get("sidewalk_width", 3.0))
	var every := int(layout.get("arterial_every", 4))
	nodes.clear(); adj.clear(); edges.clear(); edge_width.clear(); _bucket.clear()
	if bool(layout.get("osm", false)) and _build_osm(layout):
		return
	var rows := int(round(-north_z / spacing)) + 1
	var row_nodes: Array = []     # per row: Dictionary column -> node index (column -1 = coastal)
	for r in rows:
		var z := -r * spacing
		var cx := coast_x(z) + 40.0
		var ex := east_x(z) - 30.0
		var cols := {}
		cols[-1] = _add_node(Vector3(cx, 0, z))
		var k := int(ceil((cx + 70.0) / spacing))
		while k * spacing < ex:
			cols[k] = _add_node(Vector3(k * spacing, 0, z))
			k += 1
		row_nodes.append(cols)
	for r in rows:
		var cols: Dictionary = row_nodes[r]
		var keys: Array = cols.keys()
		keys.sort()
		var row_art := (r % every) == 0
		# horizontal edges along the row (coastal node joins the first column)
		for i in range(keys.size() - 1):
			_add_edge(cols[keys[i]], cols[keys[i + 1]], arterial_w if row_art else local_w)
		# vertical edges to the next row
		if r + 1 < rows:
			var nxt: Dictionary = row_nodes[r + 1]
			for c in keys:
				if nxt.has(c):
					var art: bool = c == -1 or (int(c) % every) == 0
					_add_edge(cols[c], nxt[c], arterial_w if art else local_w)

func _build_osm(layout: Dictionary) -> bool:
	var path: String = str(layout.get("osm_path", "res://data/world/osm_roads.json"))
	if not FileAccess.file_exists(path):
		push_warning("RoadGraph: OSM file missing (%s), falling back to grid" % path)
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = parsed as Dictionary
	var raw_nodes: Variant = data.get("nodes", [])
	var raw_edges: Variant = data.get("edges", [])
	if typeof(raw_nodes) != TYPE_ARRAY or typeof(raw_edges) != TYPE_ARRAY:
		return false
	var rn: Array = raw_nodes as Array
	var re: Array = raw_edges as Array
	if rn.is_empty() or re.is_empty():
		return false
	var parsed_nodes: Array[Vector3] = []
	for p_v: Variant in rn:
		if typeof(p_v) != TYPE_ARRAY:
			return false
		var p: Array = p_v as Array
		if p.size() < 2:
			return false
		parsed_nodes.append(Vector3(float(p[0]), 0.0, float(p[1])))
	var parsed_edges: Array = []
	var n_count: int = parsed_nodes.size()
	for e_v: Variant in re:
		if typeof(e_v) != TYPE_ARRAY:
			continue
		var e: Array = e_v as Array
		if e.size() < 2:
			continue
		var a: int = int(e[0])
		var b: int = int(e[1])
		var w: float = float(e[2]) if e.size() >= 3 else local_w
		if a >= 0 and b >= 0 and a < n_count and b < n_count and a != b:
			parsed_edges.append([a, b, w])
	if parsed_edges.is_empty():
		return false
	for pt: Vector3 in parsed_nodes:
		_add_node(pt)
	for pe: Variant in parsed_edges:
		var earr: Array = pe as Array
		_add_edge(int(earr[0]), int(earr[1]), float(earr[2]))
	return not edges.is_empty()

func coast_x(z: float) -> float:
	return _interp(coast, z)

func east_x(z: float) -> float:
	return _interp(east_edge, z)

func is_land(x: float, z: float) -> bool:
	return z <= 30.0 and z >= north_z - 60.0 and x > coast_x(z) and x < east_x(z)

func _interp(pts: Array, z: float) -> float:
	if pts.is_empty():
		return 0.0
	if z >= float(pts[0][0]):
		return float(pts[0][1])
	for i in range(pts.size() - 1):
		var z0 := float(pts[i][0]); var z1 := float(pts[i + 1][0])
		if z <= z0 and z >= z1:
			var t := (z - z0) / (z1 - z0)
			return lerpf(float(pts[i][1]), float(pts[i + 1][1]), t)
	return float(pts[pts.size() - 1][1])

func _add_node(p: Vector3) -> int:
	nodes.append(p)
	adj.append([])
	var idx := nodes.size() - 1
	var key := _bkey(p)
	if not _bucket.has(key):
		_bucket[key] = []
	_bucket[key].append(idx)
	return idx

func _add_edge(a: int, b: int, w: float) -> void:
	if a == b or adj[a].has(b):
		return
	adj[a].append(b)
	adj[b].append(a)
	edge_width[_ekey(a, b)] = w
	edges.append([mini(a, b), maxi(a, b), w])

func width(a: int, b: int) -> float:
	return float(edge_width.get(_ekey(a, b), local_w))

func node_width(i: int) -> float:
	var w := local_w
	for j in adj[i]:
		w = maxf(w, width(i, j))
	return w

func _ekey(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]

func _bkey(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / BUCKET)), int(floor(p.z / BUCKET)))

func nearest_node(p: Vector3) -> int:
	var best := -1
	var best_d := INF
	var k := _bkey(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := Vector2i(k.x + dx, k.y + dz)
			if not _bucket.has(key):
				continue
			for i in _bucket[key]:
				var d := nodes[i].distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = i
	if best == -1:
		for i in nodes.size():
			var d2 := nodes[i].distance_squared_to(p)
			if d2 < best_d:
				best_d = d2
				best = i
	return best

func nodes_within(p: Vector3, radius: float) -> Array:
	var out := []
	var r := int(ceil(radius / BUCKET))
	var k := _bkey(p)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var key := Vector2i(k.x + dx, k.y + dz)
			if _bucket.has(key):
				for i in _bucket[key]:
					if nodes[i].distance_to(p) <= radius:
						out.append(i)
	return out

func lane_offset(a: int, b: int) -> Vector3:
	## Left-hand traffic: the lane sits to the LEFT of the travel direction.
	var dir := (nodes[b] - nodes[a]).normalized()
	var left := Vector3(dir.z, 0, -dir.x)   # rotate +90 deg around Y (left of travel when -Z is forward)
	var w := width(a, b)
	var off := 2.2 if w < 12.0 else 4.0
	return left * off

func lane_point(a: int, b: int, t: float) -> Vector3:
	return nodes[a].lerp(nodes[b], t) + lane_offset(a, b)

func sidewalk_point(a: int, b: int, t: float, side: float) -> Vector3:
	var dir := (nodes[b] - nodes[a]).normalized()
	var left := Vector3(dir.z, 0, -dir.x)
	var w := width(a, b)
	return nodes[a].lerp(nodes[b], t) + left * side * (w * 0.5 + sidewalk_w * 0.5)

func random_next(cur: int, prev: int, rng: RandomNumberGenerator) -> int:
	var opts: Array = adj[cur].duplicate()
	if opts.size() > 1 and prev >= 0:
		opts.erase(prev)
	if opts.is_empty():
		return prev
	return opts[rng.randi() % opts.size()]

func find_path(start: int, goal: int, max_iter: int = 0) -> Array:
	## A* over the junction graph using a binary min-heap open set.
	## Returns node indices start..goal, or [].
	if start < 0 or goal < 0 or start >= nodes.size() or goal >= nodes.size():
		return []
	if start == goal:
		return [start]
	var heap_n: Array[int] = [start]
	var heap_f: Array[float] = [nodes[start].distance_to(nodes[goal])]
	var closed: Dictionary = {}
	var came: Dictionary = {}
	var g: Dictionary = {start: 0.0}
	var it := 0
	while not heap_n.is_empty():
		if max_iter > 0 and it >= max_iter:
			break
		it += 1
		var cur: int = heap_n[0]
		var last_n: int = heap_n.pop_back()
		var last_f: float = heap_f.pop_back()
		if not heap_n.is_empty():
			heap_n[0] = last_n
			heap_f[0] = last_f
			var idx := 0
			var sz: int = heap_n.size()
			while true:
				var left := idx * 2 + 1
				if left >= sz:
					break
				var right := left + 1
				var smallest := left
				if right < sz and heap_f[right] < heap_f[left]:
					smallest = right
				if heap_f[smallest] >= heap_f[idx]:
					break
				var tn: int = heap_n[idx]
				var tf: float = heap_f[idx]
				heap_n[idx] = heap_n[smallest]
				heap_f[idx] = heap_f[smallest]
				heap_n[smallest] = tn
				heap_f[smallest] = tf
				idx = smallest
		if closed.has(cur):
			continue
		if cur == goal:
			var path := [cur]
			while came.has(cur):
				cur = came[cur]
				path.push_front(cur)
			return path
		closed[cur] = true
		var g_cur: float = float(g[cur])
		for nb_v: Variant in adj[cur]:
			var nb: int = int(nb_v)
			if closed.has(nb):
				continue
			var tg: float = g_cur + nodes[cur].distance_to(nodes[nb])
			if tg < float(g.get(nb, INF)):
				came[nb] = cur
				g[nb] = tg
				var nf: float = tg + nodes[nb].distance_to(nodes[goal])
				heap_n.append(nb)
				heap_f.append(nf)
				var c := heap_n.size() - 1
				while c > 0:
					var par := (c - 1) >> 1
					if heap_f[c] >= heap_f[par]:
						break
					var tn2: int = heap_n[c]
					var tf2: float = heap_f[c]
					heap_n[c] = heap_n[par]
					heap_f[c] = heap_f[par]
					heap_n[par] = tn2
					heap_f[par] = tf2
					c = par
	return []
