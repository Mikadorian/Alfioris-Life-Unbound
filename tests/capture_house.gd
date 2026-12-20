extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func shot(path: String) -> void:
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png(path)
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_time(12.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(30), "completed")
	world._enter_house_instant(0)
	yield(wait(10), "completed")
	var e = world.cur_int["e"]
	var o = world.cur_int["rect"].position
	var sp = e["stairs_poly"]
	# на сходах (посередині) і на галереї
	var pts = [Vector2((sp[0][0] + sp[1][0]) / 2.0 * 0.5 + (sp[2][0] + sp[3][0]) / 2.0 * 0.5, (sp[0][1] + sp[2][1]) / 2.0),
		Vector2(e["gallery"][0][0] + 120, e["gallery"][2][1] - 6), Vector2(e["gallery"][0][0] + 420, e["gallery"][2][1] - 6)]
	var i = 0
	for q in pts:
		world.player.position = o + q
		world.player.actor.face_vector(Vector2.RIGHT)
		yield(wait(6), "completed")
		print("DBG set ", o + q, " now ", world.player.position, " vis ", world.player.visible, " int ", world.cur_int != null, " z ", world.player.z_index)
		shot("/tmp/house_%d.png" % i)
		i += 1
	quit()
