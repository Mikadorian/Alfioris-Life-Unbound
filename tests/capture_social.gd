extends SceneTree
var out_dir := "user://social"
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
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(1)
	Game.set_time(13.2)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	world._on_hour(13)
	for id in world.npcs:
		var n = world.npcs[id]
		n.teleport_to(n._spot_key(n._entry_for_hour(13)))
	var a = world.npcs["baker_teobald"]
	var b = world.npcs["smith_ormond"]
	a.teleport_to("market")
	b.position = a.position + Vector2(40, 0)
	world.player.position = a.position + Vector2(-20, 70)
	world.camera.position = a.position
	world.camera.reset_smoothing()
	a.chat_cd = 0
	b.chat_cd = 0
	a.greeted_day = Game.day_index()
	b.greeted_day = Game.day_index()
	for i in range(240):
		yield(wait(1), "completed")
		if a.bubble_box.visible or b.bubble_box.visible:
			yield(wait(70), "completed")
			break
	print("BUBBLE ", a.bubble_box.visible, " '", a.bubble.text, "' ", b.bubble_box.visible, "' idle ", a.is_idle(), b.is_idle(), " in ", world.in_interior)
	world.camera.position = a.position
	shot("chatter")
	Game.loyalty["baker_teobald"] = 34.0
	world._start_dialogue("baker_teobald")
	yield(wait(10), "completed")
	world._on_dialogue_choice("about")
	yield(wait(10), "completed")
	shot("about_friend")
	world._end_dialogue()
	Game.add_item("fish_trout", 3, false)
	Game.add_item("wood", 6, false)
	Game.add_item("apple", 4, false)
	world.hud.show_shop("fisher_ravenar")
	yield(wait(10), "completed")
	shot("shop")
	world.hud.close_panels()
	Game.add_item("wood", 5, false)
	Game.add_item("ingot_iron", 2, false)
	Game.add_item("coal", 2, false)
	Game.skills["smithing"] = 6.0
	world.open_station("anvil_stump")
	yield(wait(10), "completed")
	shot("anvil")
	world.hud.close_panels()
	Game.skills["fishing"] = 9.0
	world.hud.toggle_panel("skills")
	world.hud.refresh_skills()
	yield(wait(6), "completed")
	var sc = world.hud.skills_list.get_parent()
	for c in world.hud.skills_list.get_children():
		if c is Label and c.text.find("Щука") >= 0:
			sc.scroll_vertical = int(c.rect_position.y) - 200
	yield(wait(6), "completed")
	shot("skills")
	quit()
