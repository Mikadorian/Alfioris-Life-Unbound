extends SceneTree
var out_dir := "user://quests"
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
func _run() -> void:
	var Game = root.get_node("Game")
	var Q = root.get_node("Quests")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(1)
	Game.set_time(10.2)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	Game.loyalty["baker_teobald"] = 15.0
	Game.loyalty["hunter_orvelin"] = 15.0
	world._on_hour(10)
	for id in world.npcs:
		var n = world.npcs[id]
		n.teleport_to(n._spot_key(n._entry_for_hour(10)))
	var b = world.npcs["baker_teobald"]
	world.player.position = b.position + Vector2(-60, 40)
	b.greeted_day = Game.day_index()
	yield(wait(80), "completed")
	shot("marker")
	world._start_dialogue("baker_teobald")
	yield(wait(5), "completed")
	shot("dialogue")
	world._on_dialogue_choice("qoffer:oven_wood")
	yield(wait(5), "completed")
	shot("offer")
	world._on_dialogue_choice("qaccept:oven_wood")
	world._end_dialogue()
	Game.add_item("wood", 2, false)
	Q.accept("fox_scare")
	yield(wait(5), "completed")
	world.hud.toggle_panel("journal")
	yield(wait(8), "completed")
	shot("journal")
	world.hud.close_panels()
	yield(wait(5), "completed")
	shot("tracker")
	quit()
