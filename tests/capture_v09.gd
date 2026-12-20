extends SceneTree
var out_dir := "user://v09"
func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Directory.new().make_dir_recursive(out_dir)
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func shot(name: String) -> void:
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	var sp = root.get_node("World2D").player.get_global_transform_with_canvas().origin if root.has_node("World2D") else Vector2(640, 360)
	img = img.get_rect(Rect2(clamp(sp.x - 100, 0, 1080), clamp(sp.y - 90, 0, 590), 200, 130))
	img.save_png("%s/%s.png" % [out_dir, name])
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(1)
	Game.set_time(11.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	var p = world.player
	var spot = Vector2(1000, 1150)
	p.position = spot
	yield(wait(30), "completed")
	p.set_lying(true)
	yield(wait(10), "completed")
	shot("lie")
	p.set_lying(false)
	var rv = world.map["rivers"][0]
	for w in [["bow_simple", Vector2.RIGHT, 9], ["spear_iron", Vector2.RIGHT, 7], ["sword_iron", Vector2.DOWN, 7], ["axe", Vector2.LEFT, 8]]:
		Game.add_item(w[0], 1, false)
		Game.assign_hotbar(0, w[0])
		Game.hotbar_selected = 0
		p.actor.face_vector(w[1])
		yield(wait(3), "completed")
		p.attack()
		yield(wait(w[2]), "completed")
		shot("atk_" + w[0])
		yield(wait(40), "completed")
	Game.add_item("fishing_rod", 1, false)
	Game.assign_hotbar(1, "fishing_rod")
	Game.hotbar_selected = 1
	p.position = Vector2(rv[0] - 46, 520)
	p.actor.face_vector(Vector2.RIGHT)
	yield(wait(30), "completed")
	world._on_use_tool("rod")
	yield(wait(4), "completed")
	shot("fish_cast")
	quit()
