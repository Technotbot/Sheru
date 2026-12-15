extends Node
## QA: "Save karke Menu" from the pause menu must reach the main menu and the
## game must start again from it (Hiri reported a hang, Dec 15).

var drv: Node

func _ready() -> void:
	drv = Node.new()
	drv.set_script(load("res://tests/quit_menu_driver.gd"))
	get_tree().root.call_deferred("add_child", drv)
	get_tree().call_deferred("change_scene_to_file", "res://scenes/main.tscn")
