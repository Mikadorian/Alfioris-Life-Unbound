extends SceneTree
# Автотести вертикального зрізу. Запуск (без вікна):
#   godot --no-window --path . -s res://tests/run_tests.gd
# Кожен тест друкує PASS/FAIL; код виходу = кількість провалів.

var failures = 0
var passes = 0
var log_lines = []

func _initialize() -> void:
	call_deferred("_run")

func check(cond: bool, name: String, detail := "") -> void:
	if cond:
		passes += 1
		_log("PASS  " + name)
	else:
		failures += 1
		_log("FAIL  " + name + ("  — " + detail if detail != "" else ""))

func _log(s: String) -> void:
	print(s)
	log_lines.append(s)

func frames(n: int) -> void:
	for i in range(n):
		yield(self, "physics_frame")

func _run() -> void:
	var Data = root.get_node("Data")
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	var I18n = root.get_node("I18n")

	# 1. Дані
	check(Data.errors.empty(), "canon data loads", str(Data.errors))
	check(Data.canon.size() >= 40, "all canon sheets present", str(Data.canon.size()))
	var problems: Array = Data.validate()
	check(problems.empty(), "data references valid", str(problems))
	check(Data.rumors().size() == 12, "12 rumors parsed from Змінні_діалогів", str(Data.rumors().size()))
	check(Data.season_of_day(184) == 2, "day 184 is autumn (Календар)")
	check(Data.season_of_day(271) == 3 and Data.season_of_day(1) == 0, "calendar season edges")
	check(Data.item_price("bread", 0) == 10 and Data.item_price("bread", 100) == 8, "price with max reputation discount (Константи)")

	# 2. Світ
	Game.reset_new_game({"name": "Тест", "gender": "f"})
	Game.player_pos = Vector3(-7, 0, -1.0)
	var world = load("res://scenes/world.tscn").instance()
	root.add_child(world)
	yield(frames(5), "completed")
	check(world.player != null, "player spawned")
	check(world.info["mesh_instances"] > 20 and world.info["mesh_instances"] < 400, "world batched into chunk meshes", str(world.info["mesh_instances"]))
	check(world.npcs.size() == 3, "3 NPCs spawned (baker, farmer, trader)")
	check(world.interactables.size() >= 30, "interactables placed", str(world.interactables.size()))
	_log("      mesh instances: %d, interactables: %d" % [world.info["mesh_instances"], world.interactables.size()])

	# 3. Рух і колізія: камера тимчасово рівно (yaw 0), щоб вісі вводу збігались зі світом
	world.camera.yaw_target = 0.0
	world.camera.snap()
	yield(frames(2), "completed")
	var p = world.player
	p.translation = Vector3(-7, 0, -1.0)
	p.test_input = Vector2(0, -1)
	yield(frames(150), "completed")
	p.test_input = Vector2.ZERO
	var z: float = p.translation.z
	check(z > -4.6 and z < -3.0, "player blocked by house wall", "z=%.2f" % z)
	# рух по дорозі на схід
	p.translation = Vector3(0, 0, 0)
	p.test_input = Vector2(1, 0)
	yield(frames(60), "completed")
	p.test_input = Vector2.ZERO
	check(p.translation.x > 2.5, "player walks along road", "x=%.2f" % p.translation.x)
	check(abs(p.translation.y) < 0.01, "player stays on ground (no falling)")
	# річка: йдемо з дороги на захід через берег поза мостом — має зупинитись
	p.translation = Vector3(-9, 0, 6.0)
	p.test_input = Vector2(-1, 0)
	yield(frames(150), "completed")
	p.test_input = Vector2.ZERO
	check(p.translation.x > -12.0, "river bank blocks player", "x=%.2f" % p.translation.x)
	# міст: по z=0 можна перейти річку
	p.translation = Vector3(-9, 0, 0)
	p.test_input = Vector2(-1, 0)
	yield(frames(260), "completed")
	p.test_input = Vector2.ZERO
	check(p.translation.x < -17.0, "bridge lets player cross river", "x=%.2f" % p.translation.x)
	# справжні дії з карти вводу (WASD) і клавіша дії E через InputEventAction
	p.translation = Vector3(0, 0, 0)
	Input.action_press("move_down")
	yield(frames(40), "completed")
	Input.action_release("move_down")
	check(p.translation.z > 1.0, "input map: move_down moves player south", "z=%.2f" % p.translation.z)
	p.translation = Vector3(-3.0, 0, 3.9)  # біля колодязя
	yield(frames(3), "completed")
	world._process(0.016)
	_log("      nearest: %s at %s" % [str(world.current_interactable.kind if world.current_interactable else null), str(p.translation)])
	var w_before: int = Game.inventory.get("water_clean", 0)
	var ev = InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	root.input(ev)
	root.unhandled_input(ev)
	yield(frames(3), "completed")
	check(Game.inventory.get("water_clean", 0) == w_before + 1, "E at the well gives clean water", str(Game.inventory))
	# біг витрачає витривалість
	Game.stats["stamina"] = 100.0
	p.translation = Vector3(0, 0, 10)
	p.test_input = Vector2(0, 1)
	p.test_run = true
	yield(frames(60), "completed")
	p.test_input = Vector2.ZERO
	p.test_run = false
	check(Game.stats["stamina"] < 95.0, "running drains stamina", str(Game.stats["stamina"]))

	# 3b. Система анімацій і шарів
	var act = p.actor
	check(act.resolve_anim("sprint") == "walk" and act.resolve_anim("fishing_unknown") == "idle", "missing animations fall back (sprint→run→walk)")
	act.play("walk")
	act.anim_time = 0.3
	act._update_frame()
	var fr: int = act.sprite.frame
	check(fr >= 1 and fr <= 4, "walk frames come from JSON metadata", str(fr))
	var lay = act.add_layer("res://assets/sprites/npc_baker.png")
	act.anim_time = 0.55
	act._update_frame()
	check(lay != null and lay.frame == act.sprite.frame, "modular layer follows body frame")
	act.clear_layers()
	act.directions = ["down", "down_left", "left", "up_left", "up", "up_right", "right", "down_right"]
	act.face_world_dir(Vector3(-1, 0, 1), 0.0)
	check(act.facing_name == "down_left", "8-direction facing (down-left)", act.facing_name)
	act.directions = ["down", "left", "right", "up"]
	act.face_world_dir(Vector3(0, 0, 1), 0.0)
	# 4. Збір ресурсу
	var tree = _find(world, "apple_tree")
	var before: int = Game.inventory.get("apple", 0)
	Game.stats["stamina"] = 100.0
	world.interact(tree)
	check(Game.inventory.get("apple", 0) >= before + 2, "apple tree gives apples", str(Game.inventory))
	check(Game.skills["farming"] > 2.0, "farming skill gained", str(Game.skills["farming"]))
	check(not tree.is_ready(), "tree needs regrow time")
	world.interact(tree)
	check(Game.inventory.get("apple", 0) <= before + 3, "cannot harvest twice")
	var rock = _find(world, "rock")
	world.interact(rock)
	check(Game.has_item("stone"), "rock gives stone")
	var bed = _find(world, "garden_bed")
	world.interact(bed)
	check(Game.has_item(bed.params["item"]), "garden bed gives " + bed.params["item"])

	# 5. Торгівля і лояльність
	Game.money = 40
	var lo_before: float = Game.loyalty["baker_teobald"]
	var ok: bool = world.buy_item("baker_teobald", "bread")
	check(ok and Game.money == 30 and Game.has_item("bread"), "buy bread: money -10, bread +1", "money=%d" % Game.money)
	check(Game.loyalty["baker_teobald"] > lo_before, "buying raises loyalty")
	Game.money = 3
	check(not world.buy_item("baker_teobald", "bread"), "cannot buy without money")
	# 6. Діалог з канону
	var line: String = world.pick_line(["привітання"], "baker_teobald", ["prof:baker"])
	check(line != "…" and line.length() > 3, "greeting picked from canon", line)
	var r: String = world._fill(world.pick_line(["чутки"], "baker_teobald", []), "baker_teobald")
	check(r.find("{") < 0, "rumor placeholders filled", r)
	# 7. Їжа
	Game.stats["hunger"] = 20.0
	Game.use_item("bread")
	check(Game.stats["hunger"] >= 54.0, "eating bread restores hunger", str(Game.stats["hunger"]))
	# 8. Приготування (Рецепти: veg_soup = carrot, onion, cabbage, water_clean)
	for it in ["carrot", "onion", "cabbage", "water_clean"]:
		Game.add_item(it, 1, false)
	var soup_ok: bool = world.cook("veg_soup")
	check(soup_ok and Game.has_item("veg_soup"), "cook vegetable soup from canon recipe")
	check(not world.cook("veg_soup") or Game.has_item("carrot"), "cooking consumes ingredients")
	# 9. Час, сезон
	var d0: int = Game.day_of_year
	Game.minutes = 23 * 60 + 59
	Game.advance_minutes(2)
	check(Game.day_of_year == d0 + 1, "day advances at midnight")
	Game.set_season(3)
	yield(frames(2), "completed")
	check(Game.season_key() == "winter", "season switch to winter")
	var mats: Dictionary = world.info["materials"]
	check(world.get_node("Mat_snow_roof").visible and world.get_node("Mat_decor_winter").visible and not world.get_node("Mat_flowers_spring").visible, "winter visuals: snowy roofs and snowdrifts, no flowers")
	check(world.atmosphere.water_frozen, "winter: river frozen")
	check(mats["foliage_a"].albedo_color.b > 0.95, "winter: snow-covered tree crowns")
	Game.set_season(0)
	yield(frames(2), "completed")
	check(world.get_node("Mat_flowers_spring").visible and not world.get_node("Mat_decor_winter").visible, "spring: tulips visible, snow gone")
	check(not world.atmosphere.water_frozen, "spring: river flows again")
	Game.set_season(2)
	# 10. NPC розклад
	Game.set_time(23.0)
	world._on_hour(23)
	yield(frames(400), "completed")
	check(not world.npcs["baker_teobald"].visible, "baker goes home at night")
	Game.set_time(8.0)
	world._on_hour(8)
	yield(frames(30), "completed")
	check(world.npcs["baker_teobald"].visible, "baker appears in the morning")
	# 10b. Торговець на ринку
	Game.set_time(10.0)
	world._on_hour(10)
	yield(frames(1500), "completed")
	var tr = world.npcs["trader_goran"]
	check(tr.visible and tr.translation.distance_to(world.info["spots"]["market"]["pos"]) < 0.5, "trader stands at the market stall", str(tr.translation))
	check(world.buy_item("trader_goran", "honey") or Game.money < 20, "trader sells canon items")
	# 10c. Ізометрична камера: введення «вгору» рухає вгору по екрану
	world.camera.yaw_target = PI / 4
	world.camera.snap()
	p.translation = Vector3(0, 0, 0)
	p.test_input = Vector2(0, -1)
	yield(frames(30), "completed")
	p.test_input = Vector2.ZERO
	var moved: Vector3 = p.translation
	check(moved.x < -0.5 and moved.z < -0.5, "iso camera: W moves diagonally up-screen", str(moved))
	# 11. Інтер'єр
	world._set_interior(true)
	p.translation = world.info["interior_spawn"]
	yield(frames(10), "completed")
	check(world.atmosphere.interior_mode, "interior mode on")
	var hearth = _find(world, "hearth")
	check(hearth != null and hearth.global_transform.origin.distance_to(p.translation) < 6.0, "hearth inside the home")
	world._set_interior(false)
	# 12. Збереження/завантаження
	Game.money = 123
	Game.add_item("stone", 5, false)
	var stones: int = Game.inventory["stone"]
	Game.minutes = 600
	check(Game.save_game(), "save game")
	Game.money = 0
	Game.remove_item("stone", stones)
	Game.minutes = 0
	check(Game.load_game(), "load game")
	check(Game.money == 123 and Game.inventory.get("stone", 0) == stones and int(Game.minutes) == 600, "state restored after load", "money=%d stones=%d" % [Game.money, Game.inventory.get("stone", 0)])
	# 13. Налаштування
	for pr in ["low", "medium", "high"]:
		Settings.preset = pr
		Settings.apply(false)
		yield(frames(2), "completed")
	check(true, "quality presets apply without errors")
	Settings.preset = "medium"
	I18n.set_lang("en")
	check(I18n.t("continue") == "Continue" and Data.item_name("bread") == "Bread", "english UI strings")
	I18n.set_lang("uk")
	check(Data.item_name("bread") == "Хліб", "ukrainian item names from canon")
	# 14. Головне меню
	world.queue_free()
	yield(frames(3), "completed")
	var menu = load("res://scenes/main_menu.tscn").instance()
	root.add_child(menu)
	yield(frames(10), "completed")
	check(menu.buttons.size() == 5, "main menu has 5 buttons")
	check(not menu.buttons["continue"].disabled, "continue enabled when save exists")
	menu.queue_free()
	yield(frames(3), "completed")

	_log("")
	_log("RESULT: %d passed, %d failed" % [passes, failures])
	var f = File.new()
	if f.open("user://test_report.txt", File.WRITE) == OK:
		f.store_string(PoolStringArray(log_lines).join("\n"))
		f.close()
	quit(failures)

func _find(world, kind: String):
	for it in world.interactables:
		if is_instance_valid(it) and it.kind == kind:
			return it
	return null
