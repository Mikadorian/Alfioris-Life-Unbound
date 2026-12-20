extends SceneTree
# Кадри для візуального рев'ю: огляд села, деталі, світло й погода, інтер'єри, проблемні місця.
var out_dir := "user://review"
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
	yield(wait(2), "completed")
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("%s/%s.png" % [out_dir, name])
func at(world, p: Vector2, n := 40) -> void:
	world.player.position = p
	world.camera.position = p + Vector2(0, -20)
	world.camera.reset_smoothing()
	yield(wait(n), "completed")
func cond(world, Game, season: int, weather: String, t: float) -> void:
	Game.set_season(season)
	Game.set_weather(weather)
	Game.set_time(t)
	world.update_season()
	world.update_weather()
	world.update_time()
	world._on_hour(int(t))
	for id in world.npcs:
		var n = world.npcs[id]
		n.teleport_to(n._spot_key(n._entry_for_hour(int(t))))
	yield(wait(30), "completed")
func _run() -> void:
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	Settings.preset = "high"
	Settings.apply(false)
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	world.hud.visible = false
	yield(cond(world, Game, 1, "clear", 10.5), "completed")
	yield(at(world, Vector2(1280, 840)), "completed")
	yield(shot("01_square_summer_day"), "completed")
	yield(at(world, Vector2(330, 790)), "completed")
	yield(shot("02_smithy_detail"), "completed")
	yield(at(world, Vector2(1560, 640)), "completed")
	yield(shot("03_waterfall_river"), "completed")
	yield(at(world, Vector2(780, 1330)), "completed")
	yield(shot("04_fishers_shore"), "completed")
	yield(cond(world, Game, 2, "clear", 18.6), "completed")
	yield(at(world, Vector2(1280, 840)), "completed")
	yield(shot("05_autumn_sunset"), "completed")
	yield(cond(world, Game, 2, "clear", 22.5), "completed")
	yield(shot("06_autumn_night_lamps"), "completed")
	yield(cond(world, Game, 0, "rain", 14.0), "completed")
	yield(at(world, Vector2(1100, 600)), "completed")
	yield(shot("07_spring_rain"), "completed")
	yield(cond(world, Game, 3, "snow", 12.0), "completed")
	yield(at(world, Vector2(1280, 840)), "completed")
	yield(shot("08_winter_snow"), "completed")
	yield(cond(world, Game, 1, "fog", 7.0), "completed")
	yield(at(world, Vector2(2380, 900)), "completed")
	yield(shot("09_fog_morning_edge"), "completed")
	yield(cond(world, Game, 1, "clear", 19.5), "completed")
	world._enter_house(0)
	yield(wait(50), "completed")
	yield(shot("10_interior_home_evening"), "completed")
	world._exit_house()
	yield(wait(40), "completed")
	world._enter_house(3)
	yield(wait(50), "completed")
	yield(shot("11_interior_trader"), "completed")
	world._exit_house()
	yield(wait(40), "completed")
	yield(cond(world, Game, 1, "clear", 12.0), "completed")
	world.camera.zoom = Vector2(2.2, 2.2)
	yield(at(world, Vector2(1280, 840), 40), "completed")
	yield(shot("12_village_overview_zoomout"), "completed")
	world.camera.zoom = Vector2(1, 1)
	world.hud.visible = true
	yield(at(world, Vector2(1240, 880)), "completed")
	yield(shot("13_gameplay_with_hud"), "completed")
	quit()
