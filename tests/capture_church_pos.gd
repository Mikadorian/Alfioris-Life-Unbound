extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func grab(n) -> void:
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("/home/claude/shots_priest3/%s.png" % n)
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.time_running = false
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	yield(wait(10), "completed")
	Game.set_time(12.0)
	world.npcs["priest_anselm"].teleport_to("church_door")
	world.player.position = Vector2(1480, 1630)
	yield(wait(90), "completed")
	grab("plaza")
	world.player.position = Vector2(1395, 520)
	yield(wait(60), "completed")
	grab("shrine_idle")
	world._use_shrine(world.shrines[0]["it"])
	yield(wait(40), "completed")
	grab("shrine_blessed")
	print("DONE blessing=", Game.blessing_active())
	quit()
