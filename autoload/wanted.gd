extends Node
## Wanted level, 0..6 stars. Part I police never use firearms: stars raise the
## number of units, search radius and pursuit pressure only.
##
## Heat model: a crime adds heat only if it was witnessed (a pedestrian or officer
## within witness range). Escaping: once no unit has seen the player for the
## search time, the wanted level clears.

const MAX_STARS := 6
const CRIME_STARS := {
	"assault": 1, "assault_police": 2, "vehicle_theft": 1, "hit_pedestrian": 1,
	"hit_police_vehicle": 2, "property_damage": 0, "evade": 1,
}

var stars: int = 0
var last_seen_pos: Vector3 = Vector3.ZERO
var unseen_time: float = 0.0
var player_seen: bool = false
var enabled: bool = true
var _minor_heat: float = 0.0

func _ready() -> void:
	Events.crime_committed.connect(_on_crime)

func search_radius() -> float:
	return 60.0 + 40.0 * stars

func search_time() -> float:
	return 8.0 + 3.0 * stars

func units_for_stars() -> Dictionary:
	## How many police the spawner keeps near the player at each level,
	## scaled by the difficulty setting.
	var base := {"foot": 0, "cars": 0}
	match stars:
		0: base = {"foot": 0, "cars": 0}
		1: base = {"foot": 1, "cars": 0}
		2: base = {"foot": 2, "cars": 1}
		3: base = {"foot": 2, "cars": 2}
		4: base = {"foot": 3, "cars": 3}
		5: base = {"foot": 3, "cars": 4}
		_: base = {"foot": 4, "cars": 5}
	var k := Settings.difficulty_mult("police")
	if stars > 0:
		base["foot"] = maxi(1, int(round(base["foot"] * k)))
		base["cars"] = int(round(base["cars"] * k))
	return base

func report_seen(pos: Vector3) -> void:
	## Police units call this every frame they can see the player.
	player_seen = true
	last_seen_pos = pos
	unseen_time = 0.0

func _process(delta: float) -> void:
	if stars <= 0:
		return
	if player_seen:
		player_seen = false
	else:
		unseen_time += delta
		if unseen_time >= search_time():
			clear()
			Events.toast.emit("Police ne peecha chhod diya. You lost them.")

func _on_crime(kind: String, pos: Vector3, _victim: Node) -> void:
	if not enabled:
		return
	if not _is_witnessed(pos, kind):
		return
	var add: int = int(CRIME_STARS.get(kind, 0))
	if add == 0:
		_minor_heat += 0.34
		if _minor_heat >= 1.0:
			_minor_heat = 0.0
			add = 1
	if add > 0:
		set_stars(mini(MAX_STARS, stars + add) if stars > 0 else add)
		last_seen_pos = pos
		unseen_time = 0.0

func _is_witnessed(pos: Vector3, kind: String) -> bool:
	if kind.ends_with("police"):
		return true
	var tree := get_tree()
	if tree == null:
		return false
	for n in tree.get_nodes_in_group("witness"):
		if n is Node3D and n.global_position.distance_to(pos) < 45.0:
			return true
	return false

func set_stars(n: int) -> void:
	n = clampi(n, 0, MAX_STARS)
	if n != stars:
		stars = n
		Events.wanted_changed.emit(stars)

func clear() -> void:
	unseen_time = 0.0
	_minor_heat = 0.0
	set_stars(0)
