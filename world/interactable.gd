class_name Interactable
extends Node3D
## Something the player can use with the interact button (E / hand button):
## shops, safehouse save points, mission pickups, doors.

var prompt := "E: Use"
var on_use: Callable
var available: Callable
var once := false

func _ready() -> void:
	add_to_group("interactable")

func prompt_text() -> String:
	return prompt

func is_available() -> bool:
	return available.is_null() or available.call()

func interact(player: Node) -> void:
	if on_use.is_valid():
		on_use.call(player)
	if once:
		queue_free()
