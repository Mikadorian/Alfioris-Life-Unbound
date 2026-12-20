extends SceneTree
# Кадри v0.7: майстерні, нові НПС, рубання, рибальство, лежання.
var out_dir := "user://crafts"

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
	img.save_png("%s/%s.png" % [out_dir, name])

func look(world, p: Vector2, frames := 40) -> void:
	world.player.position = p
	world.camera.position = p + Vector2(0, -20)
	world.camera.reset_smoothing()
	yield(wait(frames), "completed")

func _run() -> void:
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	Settings.preset = "medium"
	Settings.apply(false)
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(1)
	Game.set_time(10.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	world._on_hour(10)
	for id in world.npcs:
		var n = world.npcs[id]
		n.teleport_to(n._spot_key(n._entry_for_hour(10)))
	yield(look(world, Vector2(330, 800), 60), "completed")
	shot("01_smithy")
	yield(look(world, Vector2(780, 1330), 60), "completed")
	shot("02_fishers")
	yield(look(world, Vector2(2380, 900)), "completed")
	shot("03_hunter_alchemist")
	yield(look(world, Vector2(230, 1080)), "completed")
	shot("04_miner")
	# рубання
	var tr = world.trees[0]
	for t in world.trees:
		if t["pos"].distance_to(Vector2(1000, 1150)) < tr["pos"].distance_to(Vector2(1000, 1150)):
			tr = t
	Game.add_item("axe", 1, false)
	Game.assign_hotbar(0, "axe")
	Game.hotbar_selected = 0
	yield(look(world, tr["pos"] + Vector2(-22, 6)), "completed")
	world.player.actor.face_vector(Vector2.RIGHT)
	world.player.attack()
	yield(wait(6), "completed")
	shot("05_axe_swing")
	for i in range(5):
		world._on_player_attack(tr["pos"] + Vector2(0, -10), Vector2.RIGHT, "axe")
	yield(wait(30), "completed")
	shot("06_stump")
	# рибальство
	var rv = world.map["rivers"][0]
	Game.add_item("fishing_rod", 1, false)
	Game.assign_hotbar(1, "fishing_rod")
	Game.hotbar_selected = 1
	yield(look(world, Vector2(rv[0] - 46, 520)), "completed")
	world.player.actor.face_vector(Vector2.RIGHT)
	world._on_use_tool("rod")
	yield(wait(30), "completed")
	shot("07_fishing")
	world.force_bite()
	yield(wait(10), "completed")
	world._on_use_tool("rod")
	yield(wait(8), "completed")
	shot("08_catch")
	# лягти
	Game.hotbar_selected = 4
	world.player.set_lying(true)
	yield(wait(30), "completed")
	shot("09_lying")
	quit()
