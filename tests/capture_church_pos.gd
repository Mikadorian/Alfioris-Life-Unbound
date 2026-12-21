extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.time_running = false
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	yield(wait(10), "completed")
	Game.set_time(12.0)
	world.npcs["priest_anselm"].teleport_to("church_door")
	world.player.position = Vector2(1330, 1540)
	yield(wait(90), "completed")
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("/home/claude/shots_priest3/church_pos.png")
	quit()
