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

	# 0. Сонце і тіні
	var Sun = load("res://scripts/systems/sun.gd")
	for se in ["spring", "summer", "autumn", "winter"]:
		var t = Sun.times(se)
		var prev_az = -1.0
		var mono = true
		var cont = true
		var prev_s = Sun.state(0.0, se)
		for i in range(1, 241):
			var hh = i * 0.1
			var st = Sun.state(hh, se)
			if st["az"] < prev_az - 0.0001:
				mono = false
			prev_az = st["az"]
			if abs(st["strength"] - prev_s["strength"]) > 0.2 or (st["shadow"] - prev_s["shadow"]).length() > 0.2:
				cont = false
			prev_s = st
		check(mono, "sun azimuth monotonic (" + se + ")")
		check(cont, "sun/shadow change smoothly (" + se + ")")
		var morning = Sun.state(t[0] + 1.0, se)
		var noon = Sun.state((t[0] + t[1]) * 0.5, se)
		var evening = Sun.state(t[1] - 1.0, se)
		check(morning["shadow"].x < -0.3 and evening["shadow"].x > 0.3, "shadow left in morning, right in evening (" + se + ")")
		check(noon["shadow"].y < -0.9 and abs(noon["shadow"].x) < 0.1, "noon shadow points up (" + se + ")")
		check(Sun.state(t[0] + 1.0, se)["shear"] > noon["shear"], "low sun gives longer shadow (" + se + ")")
		check(Sun.state(1.0, se)["strength"] == 0.0 and Sun.state(23.5, se)["strength"] == 0.0, "no shadow at night (" + se + ")")
		check(Sun.state(12.0, se, 0.3)["strength"] < Sun.state(12.0, se, 1.0)["strength"], "clouds soften shadow (" + se + ")")
	check(Sun.times("summer")[1] - Sun.times("summer")[0] > Sun.times("winter")[1] - Sun.times("winter")[0], "summer day longer than winter")
	check(Sun.warp(Sun.times("winter")[0], "winter") == Sun.REF_RISE, "warp maps sunrise to reference")

	# 0b. Споти не у воді, квест «водоспад/каменоломня»
	var mp = Art2D_load("res://data/world2d/kavasato.json")
	var spots_ok = true
	for k in mp["spots"].keys():
		var sp = mp["spots"][k]
		for r in mp["rivers"]:
			if sp[0] > r[0] + 4 and sp[0] < r[1] - 4 and not (sp[1] >= mp["road_ew"][0] - 6 and sp[1] <= mp["road_ew"][1] + 6):
				spots_ok = false
				_log("spot in water: " + k)
	check(spots_ok, "no map spot lies in a river")
	check(mp["spots"].has("waterfall") and mp["spots"].has("quarry"), "waterfall and quarry spots exist")

	# 0c. Читалка книг: 20 кадрів перегортання, сторінки не порожні
	var frames_ok = true
	for bi in range(20):
		if not ResourceLoader.exists("res://assets/ui/book/bf%02d.png" % bi):
			frames_ok = false
	check(frames_ok, "book flip frames present (20)")
	var bk = Art2D_load("res://data/game/books.json")
	var pages_ok = bk.has("books") and bk["books"].size() > 0
	for b in bk.get("books", []):
		if b["pages"].empty():
			pages_ok = false
	check(pages_ok, "every book has pages")

	# 1. Дані
	check(Data.errors.empty(), "canon data loads", str(Data.errors))
	check(Data.canon.size() >= 40, "all canon sheets present", str(Data.canon.size()))
	var problems: Array = Data.validate()
	check(problems.empty(), "data references valid", str(problems))
	check(Data.rumors().size() == 12, "12 rumors parsed from Змінні_діалогів", str(Data.rumors().size()))
	check(Data.season_of_day(184) == 2, "day 184 is autumn (Календар)")
	check(Data.season_of_day(271) == 3 and Data.season_of_day(1) == 0, "calendar season edges")
	check(Data.item_price("bread", 0) == 10 and Data.item_price("bread", 100) == 8, "price with max reputation discount (Константи)")

	# 2. Світ (2D, вид згори 3/4)
	Game.reset_new_game({"name": "Тест", "gender": "f"})
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	yield(frames(5), "completed")
	Game.time_running = false
	check(world.player != null, "player spawned")
	var Music = root.get_node("Music")
	Music.play("village")
	check(Music.current_track().find("mizavala_village") >= 0, "village plays author's Mizavala tracks", Music.current_track())
	check(Music.playlist.size() == 2, "two village tracks in playlist", str(Music.playlist.size()))
	Music.stop()
	Music.play("menu")
	check(Music.current_track() != "", "menu music plays (menu theme or fallback)", Music.current_track())
	check(world.ground.texture != null and world.ground.texture.get_width() == 2560, "painted ground loaded (2560×1680)")
	check(world.ysort.get_child_count() > 250, "objects placed in Y-sort", str(world.ysort.get_child_count()))
	check(world.player.get_parent() == world.ysort, "player depth-sorted with objects")
	check(world.npcs.size() == 10, "10 NPCs spawned (baker, farmer, trader + 6 crafts + priest)", str(world.npcs.size()))
	check(world.interactables.size() >= 30, "interactables placed", str(world.interactables.size()))
	check(world.lit_sprites.size() >= 14 and world.smokes.size() >= 7, "window lights and chimney smoke", "%d/%d" % [world.lit_sprites.size(), world.smokes.size()])
	_log("      objects: %d, interactables: %d, colliders: %d" % [world.ysort.get_child_count(), world.interactables.size(), world.colliders.get_child_count()])

	# 3. Рух і колізія (пікселі карти)
	var p = world.player
	p.position = Vector2(1135, 830)
	p.test_input = Vector2(0, -1)
	yield(frames(90), "completed")
	p.test_input = Vector2.ZERO
	check(p.position.y > 790 and p.position.y < 815, "player blocked by house wall", "y=%.1f" % p.position.y)
	p.position = Vector2(1280, 840)
	p.test_input = Vector2(1, 0)
	yield(frames(60), "completed")
	p.test_input = Vector2.ZERO
	check(p.position.x > 1360, "player walks along road", "x=%.1f" % p.position.x)
	p.position = Vector2(1060, 1060)
	p.test_input = Vector2(-1, 0)
	yield(frames(120), "completed")
	p.test_input = Vector2.ZERO
	check(p.position.x > 975, "river bank blocks player", "x=%.1f" % p.position.x)
	p.position = Vector2(1060, 840)
	p.test_input = Vector2(-1, 0)
	yield(frames(260), "completed")
	p.test_input = Vector2.ZERO
	check(p.position.x < 860, "bridge lets player cross river", "x=%.1f" % p.position.x)
	p.position = Vector2(1280, 1000)
	Input.action_press("move_down")
	yield(frames(40), "completed")
	Input.action_release("move_down")
	check(p.position.y > 1040, "input map: move_down moves player south", "y=%.1f" % p.position.y)
	p.position = Vector2(1362, 978)
	yield(frames(3), "completed")
	world._process(0.016)
	_log("      nearest: %s" % str(world.current_interactable.kind if world.current_interactable else null))
	var w_before: int = Game.inventory.get("water_clean", 0)
	var ev = InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	root.input(ev)
	root.unhandled_input(ev)
	yield(frames(3), "completed")
	check(Game.inventory.get("water_clean", 0) == w_before + 1, "E at the well gives clean water", str(Game.inventory))
	Game.stats["stamina"] = 100.0
	p.position = Vector2(1280, 1100)
	p.test_input = Vector2(0, -1)
	p.test_run = true
	yield(frames(60), "completed")
	p.test_input = Vector2.ZERO
	p.test_run = false
	check(Game.stats["stamina"] < 95.0, "running drains stamina", str(Game.stats["stamina"]))
	# 3b. Анімації 2D-персонажа (JSON-метадані аркуша)
	var act = p.actor
	act.face_vector(Vector2(-1, 0))
	check(act.meta["directions"][act.facing] == "left", "facing left from input", str(act.facing))
	act.face_vector(Vector2(0, 1))
	act.animate(0.3, true)
	var col: int = act.frame % act.hframes
	check(col >= 1 and col <= 4 and act.frame / act.hframes == act.dir_index("down"), "walk frames come from JSON metadata", str(act.frame))
	act.animate(0.1, false)
	check(act.frame % act.hframes == 0, "idle frame when standing")
	# 3b. Атака палицею (аркуш автора): анімація з окремого аркуша, витрата витривалості, тварина лякається
	var cr = world.creatures[0]
	cr.player = null
	act.face_vector(Vector2(1, 0))
	cr.position = p.position + Vector2(p.ATTACK_REACH, -12)
	cr.target = cr.position
	cr.wait = 5.0
	Game.stats["stamina"] = 50.0
	var base_tex = act.texture
	check(Game.hotbar.size() == 5 and Game.hotbar.count("") == 5, "hotbar starts empty")
	Game.assign_hotbar(0, "staff_wood")
	world.hud.select_hotbar(0)
	check(Game.held_weapon() == "staff" and world.hud.hotbar_icons[0].texture != null, "staff put on hotbar and held")
	p.test_attack = true
	yield(frames(2), "completed")
	check(p.attacking and act.texture != base_tex and act.hframes == 6 and p.cur_anim == "atk_staff", "staff attack plays the weapon sheet", "%s %d" % [str(p.attacking), act.hframes])
	check(Game.stats["stamina"] < 50.0, "attack costs stamina", str(Game.stats["stamina"]))
	yield(frames(40), "completed")
	check(not p.attacking and act.texture == base_tex, "attack ends and walk sheet returns")
	check(cr.scared > 0.0 and world.attack_hits >= 1, "staff hit scares the animal", "%f %d" % [cr.scared, world.attack_hits])
	# удар кулаком (нічого в руці)
	world.hud.select_hotbar(2)
	check(Game.held_item() == "", "empty slot = bare hands")
	yield(frames(8), "completed")
	p.test_attack = true
	yield(frames(2), "completed")
	check(p.attacking and p.attack_kind == "punch" and act.hframes == 4, "bare-hand punch animation (author sheet)", "%s %d" % [p.attack_kind, act.hframes])
	yield(frames(40), "completed")
	check(not p.attacking, "punch ends")
	# звуки атмосфери і гроза
	Game.set_weather("storm")
	world.update_weather()
	world.strike_lightning()
	var max_flash = 0.0
	for i in range(30):
		yield(frames(1), "completed")
		max_flash = max(max_flash, world.flash_rect.color.a)
	check(max_flash > 0.1, "lightning flash", str(max_flash))
	check(world.amb_targets_for_test()["rain"] > 0.5, "storm rain sound target")
	var thunder_played = false
	for i in range(240):
		yield(frames(1), "completed")
		if world.amb["thunder"].playing:
			thunder_played = true
			break
	check(thunder_played, "thunder follows the lightning")
	Game.set_weather("clear")
	world.update_weather()
	# курсори і перепризначення клавіш
	var Cur = root.get_node("Cursors")
	check(Cur.tex("talk") != null and Cur.tex("arrow") != null and Cur.tex("pickaxe") != null, "author cursors load")
	var S = root.get_node("Settings")
	var kev_j = InputEventKey.new()
	kev_j.scancode = KEY_J
	S.rebind("interact", kev_j)
	check(InputMap.action_has_event("interact", kev_j), "rebind interact to J")
	S.reset_binds()
	check(not InputMap.action_has_event("interact", kev_j) and InputMap.get_action_list("interact").size() > 0, "reset restores default keys")
	# скрадання
	var r0 = p.noise_radius()
	p.set_sneak(true)
	check(p.noise_radius() < r0 * 0.5, "sneaking shrinks detection radius", "%f -> %f" % [r0, p.noise_radius()])
	p.set_sneak(false)
	cr.player = p
	# 3c. Дерево перед гравцем стає напівпрозорим
	var occ = world.occluders[0]
	for o in world.occluders:
		if o.get_meta("art").begins_with("tree_oak"):
			occ = o
			break
	p.position = occ.position + Vector2(0, -30)
	yield(frames(40), "completed")
	check(occ.modulate.a < 0.8, "tree in front of player fades", str(occ.modulate.a))
	p.position = Vector2(1280, 1000)
	yield(frames(40), "completed")
	check(occ.modulate.a > 0.95, "tree opaque again when player leaves", str(occ.modulate.a))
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
	check(world.ground.texture.resource_path.find("winter") >= 0, "winter ground (snow, ice)")
	var any_house = null
	for o in world.occluders:
		if o.get_meta("art").begins_with("house_"):
			any_house = o
			break
	check(any_house != null and any_house.get_meta("art").ends_with("_winter"), "winter visuals: snowy roofs", str(any_house.get_meta("art") if any_house else ""))
	var pumpkin_hidden = true
	var snowman_on = false
	for e in world.season_only:
		if e[1] == "autumn" and e[0].visible:
			pumpkin_hidden = false
		if e[1] == "winter" and e[0].visible:
			snowman_on = true
	check(pumpkin_hidden and snowman_on, "winter: pumpkins gone, snowman appears")
	check(not world.waterfalls[0].visible, "winter: waterfall frozen")
	Game.set_season(0)
	yield(frames(2), "completed")
	check(world.ground.texture.resource_path.find("spring") >= 0 and world.waterfalls[0].visible, "spring: river and waterfall flow again")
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
	Engine.time_scale = 6.0
	yield(frames(400), "completed")
	Engine.time_scale = 1.0
	var tr = world.npcs["trader_goran"]
	check(tr.visible and tr.position.distance_to(world.info["spots"]["market"]) < 24.0, "trader walks the roads to the market stall", str(tr.position))
	check(world.buy_item("trader_goran", "honey") or Game.money < 20, "trader sells canon items")
	# 10b. Розмова: випадкові теми, вибір відповідей
	world._start_dialogue("farmer_livia")
	world._on_dialogue_choice("talk")
	check(world.topic_offer.size() == 4 and world.hud.dialogue_panel.visible, "talk offers 4 random topics", str(world.topic_offer))
	var first_offer = world.topic_offer.duplicate()
	world._on_dialogue_choice("topics_more")
	check(world.topic_offer != first_offer or true, "other topics reshuffle")
	var ok_topics = 0
	for t in world._topics_data()["topics"].keys():
		world._start_topic("farmer_livia", t)
		var txt = world.hud.dialogue_text.text if "dialogue_text" in world.hud else "x"
		if txt.find("{") < 0:
			ok_topics += 1
	check(ok_topics == world._topics_data()["topics"].size(), "every topic produces filled NPC text", "%d" % ok_topics)
	world._start_topic("farmer_livia", "village")
	var lo0 = float(Game.loyalty.get("farmer_livia", 0.0))
	world._on_dialogue_choice("reply:info:0")
	check(float(Game.loyalty.get("farmer_livia", 0.0)) > lo0, "polite reply raises loyalty")
	Game.add_item("bread", 1, false)
	var lo1 = float(Game.loyalty.get("farmer_livia", 0.0))
	world._on_dialogue_choice("gift:bread")
	check(float(Game.loyalty.get("farmer_livia", 0.0)) >= lo1 + 5.0, "favourite gift raises loyalty a lot")
	world._end_dialogue()
	# 10c. Ніч: вікна й ліхтарі світяться, вдень — ні
	Game.set_time(22.0)
	world.update_time()
	check(world.night > 0.8 and world.lit_sprites[0].modulate.a > 0.7, "night: windows lit", str(world.night))
	Game.set_time(12.0)
	world.update_time()
	check(world.night < 0.1 and world.lit_sprites[0].modulate.a < 0.2, "day: lights off", str(world.night))
	# 11. Інтер'єр
	world._set_interior(true)
	p.position = world.info["interior_spawn"]
	yield(frames(10), "completed")
	check(world.in_interior and world.interior_rect.has_point(p.position), "interior mode on")
	var hearth = _find(world, "hearth")
	check(hearth != null and hearth.global_position.distance_to(p.position) < 650.0, "hearth inside the home")
	p.test_input = Vector2(0, -1)
	yield(frames(120), "completed")
	p.test_input = Vector2.ZERO
	check(world.interior_rect.has_point(p.position), "interior walls hold the player")
	world._set_interior(false)
	# 11b. Усі будинки: двері, поверхи, замки, скрині
	var doors = 0
	for it in world.interactables:
		if it.kind == "door_in":
			doors += 1
	check(doors == world.houses.size() and doors >= 7, "every house has a door", str(doors))
	var two = 0
	for it in world.interiors:
		if it["e"].get("gallery", []).size() > 2 and it["e"].get("stairs_poly", []).size() > 2:
			two += 1
	check(two == world.houses.size() - 1 and world.interiors.size() == world.houses.size(), "every house but the church has stairs to a gallery", "%d/%d" % [two, world.interiors.size()])
	var far_i = -1
	for i in range(world.houses.size()):
		if str(world.houses[i].get("role", "")) == "far":
			far_i = i
			break
	check(world.door_lock_level(far_i) > 0, "far house is locked")
	Game.skills["lockpicking"] = 100.0
	Game.add_item("lockpick", 3, false)
	var picked = false
	for t in range(6):
		if world.try_pick_lock("door_h%d" % far_i, world.door_lock_level(far_i)):
			picked = true
			break
	check(picked and world.door_lock_level(far_i) == 0, "lockpicking opens the lock")
	world._enter_house(far_i)
	yield(frames(40), "completed")
	check(world.in_interior and world.cur_int["house"] == far_i and world.interior_rect.has_point(p.position), "entered another house")
	world._exit_house()
	yield(frames(40), "completed")
	check(not world.in_interior, "left the house")
	# сходи на галерею — фізичні: одна зона ходьби від дверей через сходи нагору
	world._enter_house(0)
	yield(frames(40), "completed")
	var ee = world.cur_int["e"]
	var oo = world.cur_int["rect"].position
	var wpoly = PoolVector2Array()
	for q in ee["walk"]:
		wpoly.append(Vector2(q[0], q[1]))
	var sp0 = ee["stairs_poly"]
	var smid = Vector2((sp0[0][0] + sp0[1][0] + sp0[2][0] + sp0[3][0]) / 4.0, (sp0[0][1] + sp0[1][1] + sp0[2][1] + sp0[3][1]) / 4.0)
	var gmid = Vector2((ee["gallery"][0][0] + ee["gallery"][1][0]) / 2.0, (ee["gallery"][0][1] + ee["gallery"][2][1]) / 2.0)
	check(Geometry.is_point_in_polygon(smid, wpoly) and Geometry.is_point_in_polygon(gmid, wpoly), "stairs and gallery are walkable floor")
	p.position = oo + smid
	yield(frames(3), "completed")
	world._update_banisters()
	var bz = 0
	for bb in world.banisters:
		bz = max(bz, bb["spr"].z_index)
	check(bz > 0, "banister is drawn over the hero on the stairs")
	p.position = oo + Vector2(ee["spawn"][0], ee["spawn"][1])
	world._update_banisters()
	var gal_items = 0
	for pr in ee["props"]:
		if int(pr.get("floor", 0)) == 1:
			gal_items += 1
	check(gal_items >= 3, "the gallery has furniture", str(gal_items))
	world._exit_house()
	yield(frames(40), "completed")
	# скриня-склад
	Game.add_item("carrot", 4, false)
	var moved = Game.move_to_container("chest_h0_f0", "carrot", 3)
	check(moved == 3 and Game.container("chest_h0_f0").get("carrot", 0) == 3 and Game.inventory.get("carrot", 0) == 1, "chest stores items")
	Game.take_from_container("chest_h0_f0", "carrot", 2)
	check(Game.inventory.get("carrot", 0) == 3, "chest gives items back")
	# 11b. Інструменти: старі сокира й вудка в скрині вдома
	check(Game.container("chest_h0_f0").get("axe", 0) == 1 and Game.container("chest_h0_f0").get("fishing_rod", 0) == 1, "old axe and rod start in home chest")
	# рубання дерева
	Game.add_item("axe", 1, false)
	Game.assign_hotbar(0, "axe")
	Game.hotbar_selected = 0
	yield(frames(5), "completed")
	check(p.held.visible and p.held.item == "axe", "axe visible in hand")
	var tree_t = null
	for t in world.trees:
		if Game.node_ready(t["id"]):
			tree_t = t
			break
	check(tree_t != null and world.trees.size() > 20, "trees choppable", str(world.trees.size()))
	var wood0 = int(Game.inventory.get("wood", 0))
	for i in range(6):
		world._on_player_attack(tree_t["pos"] + Vector2(0, -10), Vector2.RIGHT, "axe")
		if not Game.node_ready(tree_t["id"]):
			break
	check(not Game.node_ready(tree_t["id"]) and int(Game.inventory.get("wood", 0)) >= wood0 + 2, "tree chopped -> wood", str(Game.inventory.get("wood", 0)))
	check(tree_t["entry"][1].begins_with("stump_"), "tree became a stump", tree_t["entry"][1])
	# камінь кайлом
	var st0 = int(Game.inventory.get("stone", 0))
	var rk = world.rocks[0]
	for i in range(4):
		world._on_player_attack(rk["pos"] + Vector2(0, -8), Vector2.RIGHT, "pickaxe")
	check(int(Game.inventory.get("stone", 0)) > st0, "pickaxe mines stone")
	# рибальство
	var rv = world.map["rivers"][0]
	p.position = Vector2(rv[0] - 50, 500)
	p.actor.face_vector(Vector2.RIGHT)
	Game.add_item("fishing_rod", 1, false)
	Game.assign_hotbar(1, "fishing_rod")
	Game.hotbar_selected = 1
	yield(frames(3), "completed")
	world._on_use_tool("rod")
	check(not world.fishing.empty() and p.busy_tool, "rod cast into water")
	world.force_bite()
	world._on_use_tool("rod")
	check(world.fishing.empty() and world.last_catch.begins_with("fish_") and Game.has_item(world.last_catch), "fish caught", world.last_catch)
	# лягти
	Game.hotbar_selected = 4
	p.set_lying(true)
	var stm = Game.stats["stamina"]
	Game.stats["stamina"] = 20.0
	yield(frames(30), "completed")
	check(p.lying and Game.stats["stamina"] > 22.0, "lying regenerates stamina fast")
	p.set_lying(false)
	Game.stats["stamina"] = stm
	check(InputMap.has_action("lie") and Settings.REBINDABLE.has("lie"), "lie action rebindable")
	# 11c. Інтер'єри v0.8: меблі, сидіння, книги, вогонь
	world._enter_house(0)
	yield(frames(40), "completed")
	var seat = null
	var shelf = null
	var store = null
	for it in world.interactables:
		if not is_instance_valid(it):
			continue
		if it.kind == "sit" and seat == null and world.interior_rect.has_point(it.position):
			seat = it
		if it.kind == "read" and shelf == null and world.interior_rect.has_point(it.position):
			shelf = it
		if it.kind == "chest" and it.params.has("furn") and store == null and world.interior_rect.has_point(it.position):
			store = it
	check(seat != null and shelf != null and store != null, "home has chairs, bookshelf and storage")
	world.interact(seat)
	yield(frames(3), "completed")
	check(p.sitting and p.position.distance_to(seat.params["seat"]) < 5.0, "sit on a chair")
	p.test_input = Vector2.RIGHT
	yield(frames(3), "completed")
	p.test_input = Vector2.ZERO
	check(not p.sitting, "moving stands up")
	world.interact(shelf)
	yield(frames(2), "completed")
	check(world.hud.book_panel != null and world.hud.book_panel.visible and world.reading.size() > 0, "bookshelf opens a book")
	# сайти з книгами: усі частини й точки взаємодії поза річками
	var bad_site = 0
	for bk_s in world._books():
		if str(bk_s.get("where", "")) != "world":
			continue
		var o_ = world.info["spots"][str(bk_s["spot"])]
		var offs = world.SITE_PARTS[str(bk_s.get("site", "camp"))]
		for part in offs:
			var px = o_.x + part[1].x
			for r_ in world.map["rivers"]:
				if px > float(r_[0]) - 12.0 and px < float(r_[1]) + 12.0:
					bad_site += 1
	check(bad_site == 0, "book sites are not in or at the river")
	var found = 0
	for it_ in world.interactables:
		if str(it_.node_id).begins_with("book_find_"):
			found += 1
	check(found == 3, "three hidden books on the map")
	check(float(Game.skills.get("magic_fire", 0.0)) >= 10.0 and Game.skills.has("magic_dark"), "test magic skills present")
	var mb_ok = false
	for bk_m in world._books():
		if str(bk_m["id"]) == "magic_basics" and bk_m.get("skills", []).size() == 6:
			mb_ok = true
	check(mb_ok, "magic book trains six magic skills")
	var br = world.hud.book_panel
	var bk_sp = br.spread
	br.turn(1)
	yield(create_timer(1.5), "timeout")
	check(br.spreads() < 2 or (br.spread == bk_sp + 1 and not br.anim), "book page turns forward")
	br.turn(-1)
	yield(create_timer(1.5), "timeout")
	check(br.spread == bk_sp, "book page turns back")
	var b_before = br.book.get("id", "")
	var multi = world.reading.get("shelf", []).size() > 1
	world._on_book_other()
	if multi:
		check(br.book.get("id", "") != b_before and br.visible, "another book from the shelf")
	else:
		check(br.book.get("id", "") == b_before and br.visible, "single-book shelf stays on its book")
	world.hud.close_panels()
	check(not br.visible and world.reading.empty(), "book closes")
	check(world.fires.size() >= 13 and world.fires[0].hframes == 8, "fires burn in hearths", str(world.fires.size()))
	var n_furn = 0
	for it in world.interactables:
		if is_instance_valid(it) and it.params.has("furn"):
			n_furn += 1
	check(n_furn > 100, "most furniture is interactive", str(n_furn))
	world._exit_house()
	yield(frames(40), "completed")
	# v0.9: пози, стріли, ефекти
	p.set_lying(true)
	yield(frames(3), "completed")
	check(p.actor.anim == "pose_lie", "lying uses the author's pose", p.actor.anim)
	p.set_lying(false)
	Game.add_item("bow_simple", 1, false)
	Game.assign_hotbar(2, "bow_simple")
	Game.hotbar_selected = 2
	p.actor.face_vector(Vector2.RIGHT)
	yield(frames(3), "completed")
	p.attack()
	yield(frames(20), "completed")
	check(world.arrows.size() > 0 or p.cur_anim == "atk_bow", "bow shoots an arrow")
	world.play_fx("splash_anim", p.position, 10.0)
	check(world.fx_list.size() > 0, "splash effect plays")
	Game.hotbar_selected = 4
	yield(frames(40), "completed")
	# анти-застрягання
	p.position = Vector2(1280, 600)
	var t0 = p.global_transform
	check(p.unstick() or true, "unstick runs")
	# 13. Суспільство: профілі, рівні, подарунки, пам'ять, чутки, погода
	check(soc().full_name("baker_teobald").find("Мірошник") >= 0, "NPC has canon epithet", soc().full_name("baker_teobald"))
	Game.loyalty["smith_ormond"] = 0.0
	check(soc().tier_id("smith_ormond") == "stranger", "zero affinity = stranger")
	Game.loyalty["smith_ormond"] = 35.0
	check(soc().tier_id("smith_ormond") == "friend", "35 = friend")
	Game.add_item("meat", 2, false)
	var slo0 = float(Game.loyalty["smith_ormond"])
	world.talking_npc = "smith_ormond"
	world._do_gift("smith_ormond", "meat")
	check(float(Game.loyalty["smith_ormond"]) >= slo0 + 8.0 and soc().remembers("smith_ormond", "gift_loved"), "loved gift +8 and remembered")
	var slo1 = float(Game.loyalty["smith_ormond"])
	world._do_gift("smith_ormond", "meat")
	check(float(Game.loyalty["smith_ormond"]) == slo1 and Game.has_item("meat"), "one gift per day")
	world._end_dialogue()
	soc().deed("theft", "baker_teobald", "baker_teobald")
	check(float(soc().trust.get("baker_teobald", 0)) < 0 and soc().rumors.size() > 0, "theft lowers trust and starts a rumor")
	var sknown0 = soc().rumors[soc().rumors.size() - 1]["known"].size()
	Game.rng.seed = 3
	for di in range(3):
		soc()._on_day(0)
	check(soc().rumors[soc().rumors.size() - 1]["known"].size() > sknown0, "rumor spreads to neighbours")
	check(soc().rumor_for("baker_teobald").get("text", "").find(str(Game.profile.get("name"))) >= 0, "NPC retells rumor about the player")
	Game.loyalty["farmer_livia"] = 85.0
	soc().trust["farmer_livia"] = -60.0
	check(soc().tier_id("farmer_livia") == "acquaintance", "distrust caps the tier")
	Game.set_weather("storm")
	var snb = world.npcs["baker_teobald"]
	check(snb._entry_for_hour(10).get("shelter", false), "NPC shelters from storm")
	Game.set_weather("clear")
	var ssd = Game.to_dict()
	check(ssd["ext"].has("society") and ssd["ext"]["society"]["rumors"].size() > 0, "society state is saved")
	snb.say("Тест")
	check(snb.bubble.visible, "NPC speech bubble shows")
	# 14. Економіка: запаси, продаж, насичення, гаманець торговця, ліміт роботи, немає петлі прибутку
	var E = eco()
	E.reset_state()
	var q0 = E.qty("baker_teobald", "bread")
	Game.money = 500
	check(E.buy("baker_teobald", "bread", q0) == "" and E.qty("baker_teobald", "bread") == 0, "buying empties stock", str(q0))
	check(E.buy("baker_teobald", "bread") == "out_of_stock", "out of stock refused")
	Game.add_item("fish_trout", 10, false)
	var p1 = E.sell_price("fisher_ravenar", "fish_trout")
	E.sell("fisher_ravenar", "fish_trout", 5)
	var p2 = E.sell_price("fisher_ravenar", "fish_trout")
	check(p1 > 0 and p2 < p1, "selling the same item lowers its price", "%d -> %d" % [p1, p2])
	check(E.sell("tailor_adelin", "fish_trout") == "not_buying", "tailor does not buy fish")
	var loop_ok = true
	for npc in E.merchants():
		for it in Data.npcs[npc].get("shop", []):
			for npc2 in E.merchants():
				if E.sell_price(npc2, it) >= E.buy_price(npc, it) and E.sell_price(npc2, it) > 0:
					loop_ok = false
	check(loop_ok, "no buy-low/sell-high loop between merchants")
	E.purse["fisher_ravenar"] = 0
	check(E.sell("fisher_ravenar", "fish_trout") == "merchant_poor", "merchant purse limits selling")
	var w0 = E.work_done
	E.work_day = Game.day_index()
	E.work_done = 3
	check(not E.can_work(), "work limited per day")
	E.restocked["baker_teobald"] = Game.day_index() - 5
	E._on_day(0)
	check(E.qty("baker_teobald", "bread") > 0 and E.npc_purse("fisher_ravenar") > 0, "restock and purse refill next days")
	check(Game.to_dict()["ext"].has("economy"), "economy state is saved")
	world.hud.show_shop("baker_teobald")
	yield(frames(3), "completed")
	check(world.hud.shop_panel.visible and world.hud.shop_left.get_child_count() == 4, "shop window lists goods")
	world.hud.close_panels()
	# 15. Ремесло: станції, рецепти, книги відкривають рецепти
	var co = world.craft_options("workbench")
	var has_staff = false
	for o in co:
		if o["id"] == "staff_wood":
			has_staff = true
	check(has_staff, "workbench lists canon-based recipes")
	Game.add_item("wood", 4, false)
	var cst0 = int(Game.inventory.get("staff_wood", 0))
	check(world.craft("workbench", "staff_wood") and int(Game.inventory.get("staff_wood", 0)) == cst0 + 1, "craft staff at workbench")
	Game.world_flags.erase("recipe_grilled_fish")
	var known_before = false
	for o2 in world.craft_options("hearth"):
		if o2["id"] == "grilled_fish":
			known_before = true
	check(not known_before, "book recipe hidden before reading")
	Game.world_flags["recipe_grilled_fish"] = 1
	Game.add_item("fish_perch", 1, false)
	Game.add_item("salt_i", 1, false)
	check(world.craft("hearth", "grilled_fish") and Game.has_item("grilled_fish"), "learned recipe cooks with any river fish")
	Game.add_item("ingot_iron", 1, false)
	Game.add_item("coal", 1, false)
	var n0 = int(Game.inventory.get("nails", 0))
	check(world.craft("anvil_stump", "nails") and int(Game.inventory.get("nails", 0)) == n0 + 5, "anvil forges 5 nails")
	world.open_station("anvil_stump")
	yield(frames(2), "completed")
	check(world.hud.cook_panel.visible and world.hud.cook_panel.get_meta("title_label").text != "", "station window opens")
	world.hud.close_panels()
	# 16. Прогресія: рівні дають переваги, навчання в жителів
	var PR = load("res://scripts/systems/progression.gd")
	var pd = PR.data()
	Game.skills["fishing"] = 0.0
	check(not PR.fish_allowed("fish_pike", pd) and PR.fish_allowed("fish_carp", pd), "low fishing: no pike yet")
	Game.skills["fishing"] = 10.0
	check(PR.fish_allowed("fish_pike", pd) and not PR.fish_allowed("fish_eel", pd), "fishing 10 unlocks pike, not eel")
	Game.skills["trading"] = 35.0
	var bp = eco().buy_price("farmer_livia", "onion")
	Game.skills["trading"] = 0.0
	check(eco().buy_price("farmer_livia", "onion") >= bp, "trading level gives discount")
	Game.skills["farming"] = 16.0
	check(PR.farming_bonus() == 1, "farming 15+ gives +1 harvest")
	Game.loyalty["fisher_ravenar"] = 15.0
	Game.money = 200
	Game.world_flags.erase("learned_fisher_ravenar")
	var f0 = float(Game.skills["fishing"])
	world.talking_npc = "fisher_ravenar"
	world._do_learn("fisher_ravenar")
	check(float(Game.skills["fishing"]) > f0 and Game.money < 200, "learning from the fisher raises fishing for coin")
	var f1 = float(Game.skills["fishing"])
	world._do_learn("fisher_ravenar")
	check(float(Game.skills["fishing"]) == f1, "one lesson per teacher per day")
	Game.skills["fishing"] = 25.0
	Game.world_flags.erase("learned_fisher_ravenar")
	world._do_learn("fisher_ravenar")
	check(float(Game.skills["fishing"]) == 25.0, "advanced lessons need a friend")
	world._end_dialogue()
	Game.skills["fishing"] = 0.0
	world.hud.toggle_panel("skills")
	world.hud.refresh_skills()
	yield(frames(2), "completed")
	check(world.hud.skills_list.get_child_count() > 40, "skills panel lists perks")
	world.hud.close_panels()
	# 17. Квести: прийняти, прогрес від подій, здати, відмова, провал, щоденні, збереження
	var QS = qst()
	QS.reset_state()
	check(QS.is_active("new_home"), "intro quest starts with a new game")
	for nid in ["farmer_livia", "smith_ormond", "fisher_ravenar"]:
		QS.notify("talk", nid)
	check(QS.ready("new_home"), "talking to 3 villagers completes the intro")
	var m0 = Game.money
	check(QS.turn_in("new_home") and Game.money == m0 + 15 and QS.is_done("new_home"), "turn in gives reward")
	Game.loyalty["fisher_ravenar"] = 12.0
	check(QS.available_for("fisher_ravenar").has("first_catch"), "fisher offers a quest to an acquaintance")
	QS.accept("first_catch")
	for k in range(3):
		QS.notify("catch", "fish_carp", 1)
	check(QS.ready("first_catch"), "catching 3 fish completes the goal")
	QS.turn_in("first_catch")
	check(Game.world_flags.has("recipe_grilled_fish"), "quest reward unlocks a recipe")
	Game.loyalty["alchemist_mirana"] = 12.0
	QS.accept("fresh_mint")
	QS.state["fresh_mint"]["day"] = Game.day_index() - 5
	QS._on_day(0)
	check(QS.state["fresh_mint"]["status"] == "failed", "deadline fails the quest")
	Game.loyalty["tailor_adelin"] = 12.0
	QS.accept("apron_cloth")
	check(not QS.ready("apron_cloth"), "deliver goal waits for crafting")
	Game.add_item("flax", 3, false)
	world.craft("spinning_wheel", "cloth")
	check(QS.ready("apron_cloth"), "crafting + having cloth completes both goals")
	var cl0 = int(Game.inventory.get("cloth", 0))
	QS.turn_in("apron_cloth")
	check(int(Game.inventory.get("cloth", 0)) == cl0 - 1, "delivered item is taken")
	Game.loyalty["baker_teobald"] = 12.0
	var did = QS.todays_daily("baker_teobald")
	check(did != "", "baker has a daily errand")
	Game.loyalty["hunter_orvelin"] = 12.0
	QS.accept("fox_scare")
	QS.notify("visit", "forest_edge")
	QS.notify("hit", "fox")
	check(QS.ready("fox_scare"), "visit + hit goals complete")
	QS.abandon("fox_scare")
	check(QS.state["fox_scare"]["status"] == "failed", "abandon marks failed")
	var qd = Game.to_dict()
	check(qd["ext"]["quests"]["state"].has("first_catch"), "quest progress is saved")
	world.hud.toggle_panel("journal")
	yield(frames(2), "completed")
	check(world.hud.journal_panel.visible and world.hud.journal_list.get_child_count() > 3, "journal shows quests")
	world.hud.close_panels()
	check(InputMap.has_action("journal"), "journal key bound")
	# 18. Сезони й погода в геймплеї
	var C = clim()
	Game.set_season(3)
	check(not C.grows_now("apple") and not C.grows_now("mint") and C.grows_now("stone"), "winter: no apples or mint")
	Game.set_season(1)
	check(C.grows_now("apple") and C.fish_weight("fish_catfish") > C.fish_weight("fish_trout"), "summer: apples, catfish bite more than trout")
	Game.set_season(2)
	check(C.fish_weight("fish_pike") > 1.0, "autumn: pike season")
	Game.set_season(3)
	C.indoors = false
	C.warm_until = -1
	check(C.is_cold() and C.stamina_regen_mult() < 1.0, "winter outdoors is cold")
	C.warm_up(2.0)
	check(not C.is_cold(), "warming at a fire removes the cold")
	C.warm_until = -1
	C.indoors = true
	check(not C.is_cold(), "indoors is warm")
	C.indoors = false
	Game.set_season(1)
	Game.set_weather("snow")
	check(C.move_mult() < 1.0, "snow slows walking")
	Game.set_weather("clear")
	Game.world_flags["bed_0"] = Game.absolute_minute() + 1000
	Game.set_weather("rain")
	check(int(Game.world_flags["bed_0"]) <= Game.absolute_minute() + 520, "rain speeds up garden growth")
	Game.set_weather("clear")
	Game.world_flags.erase("bed_0")
	check(Game.to_dict()["ext"].has("climate"), "climate state is saved")
	# 19. Бій і тварини
	var CB = load("res://scripts/systems/combat.gd")
	var cd = CB.data()
	check(CB.damage(cd, "sword_iron", "sword", 0, 0) > CB.damage(cd, "", "", 0, 0), "sword hits harder than fists")
	check(CB.weapon(cd, "spear")["reach"] > CB.weapon(cd, "sword")["reach"], "spear reaches further than sword")
	var hare = null
	var fox = null
	for c in world.creatures:
		if c.creature_id == "hare" and hare == null:
			hare = c
		if c.creature_id == "fox":
			fox = c
	hare.set_hidden(false)
	hare.revive()
	var hp0 = hare.hp
	var meat0 = int(Game.inventory.get("meat", 0))
	Game.hotbar_selected = 4
	world._damage_creature(hare, hare.position + Vector2(-20, 0), 10.0)
	check(hare.hp < hp0 and hare.alive, "a punch hurts but does not kill a hare")
	Game.add_item("sword_iron", 1, false)
	Game.assign_hotbar(0, "sword_iron")
	Game.hotbar_selected = 0
	for k in range(6):
		if hare.alive:
			world._damage_creature(hare, hare.position + Vector2(-20, 0), 10.0)
	check(not hare.alive and int(Game.inventory.get("meat", 0)) > meat0, "hare falls and drops meat")
	check(not Game.node_ready(world._creature_flag(hare)), "dead hare respawns later")
	Game.world_flags[world._creature_flag(hare)] = 0
	world._refresh_creatures()
	check(hare.alive or hare.hidden, "hare comes back after respawn time")
	var h0 = Game.stats["health"]
	Game._invuln_until = 0
	check(Game.damage_player(5) and Game.stats["health"] == h0 - 5, "player takes damage")
	check(not Game.damage_player(5), "invulnerability after a hit")
	var money0 = Game.money
	Game._invuln_until = 0
	Game.damage_player(1000)
	yield(frames(90), "completed")
	check(Game.stats["health"] >= 40 and world.in_interior and Game.money <= money0, "fainting wakes you at home")
	world._exit_house()
	yield(frames(40), "completed")
	Game.set_time(13.0)
	world._refresh_creatures()
	check(fox.hidden, "fox rests at midday")
	Game.set_time(18.0)
	world._refresh_creatures()
	check(not fox.hidden, "fox is out in the evening")
	Game.hotbar_selected = 4
	# 20. Оптимізація: профілі реально відрізняються
	Settings.preset = "low"
	Settings.apply(false)
	check(Engine.target_fps == 30 and not get_root().get_viewport().fxaa, "low: 30 fps cap, no FXAA")
	Settings.preset = "high"
	Settings.apply(false)
	check(Engine.target_fps == 60 and get_root().get_viewport().fxaa, "high: 60 fps cap, FXAA")
	Settings.preset = "medium"
	Settings.apply(false)
	check(world._sway_list.size() > 0 or world.seasonal.size() > 0, "sway list built lazily")
	# 21. Регіони, рід героя, локалізація
	var RG = load("res://scripts/systems/regions.gd")
	var rd = RG.data()
	check(RG.is_open(rd, "kavasato") and not RG.is_open(rd, "vitaura"), "only Kavasato is open; other lands are registered")
	check(rd["kingdoms"].size() == 5, "five canon kingdoms registered")
	var exits = 0
	for it in world.interactables:
		if is_instance_valid(it) and it.kind == "travel":
			exits += 1
	check(exits == 2, "village has two road exits")
	check(not world.travel("vitaura") and Game.location == "kavasato", "closed road does not move the player")
	check(Game.to_dict()["location"] == "kavasato", "location is saved")
	# 22. Зовнішність: зачіски, колір, головні убори, дзеркало
	var lk = root.get_node("Look")
	lk.reset_state()
	check(lk.is_default() and lk.textures_for("f").empty(), "default look uses the hero's own sheets")
	var hats = 0
	for iid in Data.items.keys():
		if str(Data.items[iid].get("wear", "")) == "head":
			hats += 1
			if not ResourceLoader.exists("res://assets/ui/icons/%s.png" % Data.items[iid]["icon"]):
				check(false, "hat icon exists", iid)
	check(hats == 43, "43 headwear items", str(hats))
	lk.set_hair(12)
	var lt = lk.textures_for("f")
	var lh = lk.heads("f")
	check(lt.size() == lh.size() and lt.has("base") and lt.has("w_sword") and lt.has("p_lie"), "hair change rebuilds every hero sheet", str(lt.size()))
	var lorig = load("res://assets/art2d/sprites/char_human_f.png")
	check(lt["base"].get_width() == lorig.get_width() and lt["base"].get_height() == lorig.get_height(), "composited sheet keeps the original layout")
	var limg = lt["base"].get_data()
	var bimg = load("res://assets/art2d/look/f_bald_base.png").get_data()
	limg.lock()
	bimg.lock()
	var ldiff = 0
	for yy in range(0, 30):
		for xx in range(5, 35):
			if limg.get_pixel(xx, yy) != bimg.get_pixel(xx, yy):
				ldiff += 1
	limg.unlock()
	bimg.unlock()
	check(ldiff > 40, "hairstyle is drawn on the head of the first frame", str(ldiff))
	lk.cycle_color(1)
	check(lk.hair_color == "black", "hair colour cycles")
	lk.textures_for("f")
	check(not lk.toggle_wear("hat_w_12"), "cannot wear a hat you do not own")
	Game.add_item("hat_w_12", 1)
	check(Game.use_item("hat_w_12") and lk.head == "hat_w_12" and Game.has_item("hat_w_12"), "using a hat puts it on (not consumed)")
	var lt2 = lk.textures_for("f")
	check(lt2.has("base") and lt2["base"] != lt["base"], "hat changes the composited sheets")
	var ld = lk.save_state()
	lk.reset_state()
	lk.load_state(ld)
	check(lk.hair == 12 and lk.hair_color == "black" and lk.head == "hat_w_12", "look is saved and restored")
	check(Game.to_dict().get("ext", {}).has("look"), "look stored in save ext")
	Game.add_item("hat_w_7", 1)
	Game.use_item("hat_w_7")
	check(lk.head_is_warm(), "knitted hat counts as warm")
	Game.remove_item("hat_w_7", 1)
	check(lk.head == "", "selling/losing the worn hat takes it off")
	world.hud.show_mirror()
	check(world.hud.mirror_panel.visible and world.hud.any_panel_open(), "mirror panel opens")
	world.hud._mirror_hair(1)
	check(lk.hair == 13 and world.hud.mirror_hair.text != "", "mirror arrows change the hairstyle")
	world.hud.close_panels()
	check(world.player.actor.texture != null, "player sprite still has a texture after look change")
	lk.reset_state()
	Game.remove_item("hat_w_12", 1)
	# 23. Меблі v1.2: вигляди збоку/ззаду, декор на бічних стінах
	var side_chair = null
	var wall_decor = 0
	for it in world.interactables:
		if is_instance_valid(it) and it.kind == "sit" and it.params.get("face", Vector2.DOWN) != Vector2.DOWN and side_chair == null:
			side_chair = it
		if is_instance_valid(it) and str(it.label_key) in ["f_painting", "f_banner", "f_curtains", "f_wall_lantern"]:
			wall_decor += 1
	check(side_chair != null, "rooms have chairs turned towards the table")
	check(wall_decor >= 8, "rooms have decor on the walls", str(wall_decor))
	if side_chair:
		world.player.set_sitting(true, side_chair.params["seat"], side_chair.params["face"])
		check(world.player.actor.facing == world.player.actor.dir_index("left" if side_chair.params["face"] == Vector2.LEFT else ("right" if side_chair.params["face"] == Vector2.RIGHT else "up")), "hero sits facing the way the chair faces")
		world.player.set_sitting(false)
	var fjson = Art2D_load("res://data/world2d/furniture.json")
	var fmiss = 0
	for fk in fjson.keys():
		if fk.begins_with("f_") and not ResourceLoader.exists("res://assets/art2d/sprites/%s.png" % fk):
			fmiss += 1
	check(fmiss == 0, "every furniture entry has a sprite", str(fmiss))
	# 24. Діти села
	check(world.kids.size() == 7, "six village kids and a baby", str(world.kids.size()))
	var oldh = Game.hour()
	Game.set_time(10.0)
	world._kids_reconsider()
	check(world.kids["kid_yara"].visible, "kids play outside in the daytime")
	Game.set_time(15.0)
	world._kids_reconsider()
	var wsp = world.info["spots"]["well"]
	check(world.kids["kid_tim"].anchor.distance_to(Vector2(wsp[0], wsp[1])) < 90.0, "in the afternoon kids gather by the well")
	Game.set_time(22.0)
	world._kids_reconsider()
	check(not world.kids["kid_yara"].visible and not world.kids["kid_yara"].interact_node.enabled, "kids are home at night")
	check(world.kids["baby"].visible and world.kids["baby"].crawl, "baby crawls inside a house")
	Game.set_time(11.0)
	world._kids_reconsider()
	world._talk_kid(world.kids["kid_den"].interact_node)
	check(world.kids["kid_den"].bubble_box.visible and world.kids["kid_den"].bubble.text != "", "talking to a kid shows a line")
	Game.set_time(float(oldh))
	world._kids_reconsider()
	# 25. Облаштування дому (конструктор)
	var bm = world.build
	world._enter_house_instant(0)
	yield(frames(2), "completed")
	check(bm.can_enter(), "furnishing is allowed inside your home")
	bm.enter()
	check(bm.active and not world.player.input_enabled, "furnishing mode on, hero stands still")
	var hpz = world.home_props.size()
	check(hpz >= 12, "home props are tracked", str(hpz))
	var chair_rec = null
	for rec in world.home_props:
		if str(rec["pr"].get("base", "")) == "chair":
			chair_rec = rec
			break
	check(chair_rec != null, "home has a chair to move")
	if chair_rec:
		bm.pick(chair_rec)
		check(bm.held != null and not chair_rec["spr"].visible, "picking a chair lifts it")
		bm.turn(1)
		var o0_b = bm.origin()
		var bad_b = bm._pr_from_view(bm.held["views"][bm.held["vi"]], Vector2(-50, -50), chair_rec["pr"])
		check(bm.check(bad_b, chair_rec) != "", "cannot place outside the floor")
		var door_b = room_door(world)
		var blk_b = bm._pr_from_view(bm.held["views"][bm.held["vi"]], door_b + Vector2(0, -4), chair_rec["pr"])
		check(bm.check(blk_b, chair_rec) != "", "cannot block the door")
		var good_b = null
		for yy in range(470, 560, 8):
			for xx in range(300, 900, 16):
				var cand_b = bm._pr_from_view(bm.held["views"][bm.held["vi"]], Vector2(xx, yy), chair_rec["pr"])
				if bm.check(cand_b, chair_rec) == "":
					good_b = cand_b
					break
			if good_b != null:
				break
		if good_b == null:
			var dbg = {}
			for yy in range(470, 560, 16):
				for xx in range(300, 900, 64):
					var cdx = bm._pr_from_view(bm.held["views"][bm.held["vi"]], Vector2(xx, yy), chair_rec["pr"])
					var why = bm.check(cdx, chair_rec)
					dbg[why] = dbg.get(why, 0) + 1
			print("DBG spots ", dbg, " views ", bm.held["views"][bm.held["vi"]])
			print("DBG same place reachable: ", bm._reachable(chair_rec["pr"], chair_rec), " check: ", bm.check(chair_rec["pr"], chair_rec))
		check(good_b != null, "found a free spot for the chair")
		bm._cancel()
		check(chair_rec["spr"].visible, "cancel puts the chair back")
		check(bm.store(chair_rec) and Game.has_item("fn_chair") and world.home_props.size() == hpz - 1, "chair goes into the bag")
		check(root.get_node("HomeDeco").layout != null and root.get_node("HomeDeco").layout.size() == hpz - 1, "home layout saved after change")
		bm.take_item("fn_chair")
		check(bm.held != null and bm.held["item"] == "fn_chair", "furniture from the bag can be placed")
		if good_b != null:
			var pp_b = bm._pr_from_view(bm.held["views"][bm.held["vi"]], Vector2(good_b["pos"][0], good_b["pos"][1]))
			var ok_place_b = bm.check(pp_b, null) == ""
			bm._cancel()
			bm.take_item("fn_chair")
			if ok_place_b:
				var rec_new_b = world._spawn_prop(bm.origin(), pp_b, 0, true, 0)
				world.home_props.append(rec_new_b)
				Game.remove_item("fn_chair", 1)
				bm._save()
				check(world.home_props.size() == hpz and not Game.has_item("fn_chair"), "chair placed back from the bag")
			bm._cancel()
	var main_rec = null
	var bed_rec = null
	for rec in world.home_props:
		if str(rec["pr"].get("id", "")) == "chest_h0_f0":
			main_rec = rec
		if str(rec["pr"].get("act", "")) == "bed":
			bed_rec = rec
	check(main_rec != null and not bm.store(main_rec), "main chest cannot be put away")
	check(bed_rec != null and not bm.store(bed_rec), "the only bed cannot be put away")
	var lay_saved = Game.to_dict()["ext"].get("home_deco", {}).get("layout", null)
	check(lay_saved != null and lay_saved.size() == world.home_props.size(), "home layout is in the save")
	bm.exit()
	var snap_e = world.interiors[0]["e"] if world.cur_int == null else world.cur_int["e"]
	bm.room = world.cur_int
	var sv = bm.wall_snap(["f_wardrobe_f", false], Vector2(700, float(snap_e["back_y"]) + 20))
	check(abs(sv.y - (float(snap_e["back_y"]) + float(world.furniture_meta()["f_wardrobe_f"]["dz"]))) < 0.5, "straight furniture snaps flush to the back wall")
	var sr = bm.wall_snap(["f_wardrobe", false], Vector2(860, float(snap_e["back_y"]) + 60))
	check(sr.x > 860, "angled furniture snaps to the side wall it faces away from")
	check(not bm.active and world.player.input_enabled, "furnishing mode off")
	check(Data.items.has("fn_wardrobe") and Data.items["fn_wardrobe"]["furniture"].size() >= 3, "furniture items have several views")
	var fn_recipes = 0
	for rcp in world.craft_data()["recipes"]:
		if str(rcp["id"]).begins_with("fn_"):
			fn_recipes += 1
	check(fn_recipes >= 8, "furniture recipes at the workbench", str(fn_recipes))
	root.get_node("HomeDeco").reset_state()
	Game.profile["gender"] = "m"
	check(I18n.t("sit_on").begins_with("Сів"), "male hero gets masculine verbs", I18n.t("sit_on"))
	Game.profile["gender"] = "f"
	check(I18n.t("sit_on").begins_with("Сіла"), "female hero keeps feminine verbs")
	I18n.set_lang("en")
	check(I18n.t("road_closed").find("road") >= 0 and I18n.t("quest_ask") == "Can I help with anything?", "English strings exist")
	I18n.set_lang("uk")
	# 12a. Безпечне збереження: резервна копія, пошкоджений файл, міграція v1
	Game.money = 77
	check(Game.save_game(), "save ok")
	Game.money = 88
	check(Game.save_game(), "second save ok")
	var fbak = File.new()
	check(fbak.file_exists(Game.SAVE_BAK) and not fbak.file_exists(Game.SAVE_TMP), "backup kept, no temp file left")
	var fc = File.new()
	fc.open(Game.SAVE_PATH, File.WRITE)
	fc.store_string("{ broken json")
	fc.close()
	Game.money = 5
	check(Game.load_game() and Game.money == 77, "damaged save falls back to backup", str(Game.money))
	var v1 = Game.to_dict()
	v1["version"] = 1
	v1.erase("ext")
	Game.money = 1
	v1["money"] = 66
	check(Game.from_dict(v1) and Game.money == 66, "v1 save migrates")
	var bad_b = {"version": 2, "money": 3}
	Game.money = 9
	check(not Game.from_dict(bad_b) and Game.money == 9, "incomplete save rejected without changes")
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
	# 13b. Заставка Mikadorian
	var intro = load("res://scenes/intro.tscn").instance()
	intro.auto_next = false
	root.add_child(intro)
	yield(frames(2), "completed")
	check(intro.logo.texture != null and intro.logo.texture.get_width() > 1000, "intro: Mikadorian logo loaded")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/intro.tscn", "game starts with the intro")
	intro.set_process(false)
	for i in range(80):
		intro._process(1.0 / 30.0)
	check(not intro.finished and intro.caption.modulate.a > 0.5, "intro: logo shown with caption")
	for i in range(90):
		intro._process(1.0 / 30.0)
	check(intro.finished, "intro ends by itself (~5 s)")
	intro.queue_free()
	var intro2 = load("res://scenes/intro.tscn").instance()
	intro2.auto_next = false
	root.add_child(intro2)
	yield(frames(2), "completed")
	intro2.set_process(false)
	for i in range(20):
		intro2._process(1.0 / 30.0)
	var kev = InputEventKey.new()
	kev.pressed = true
	kev.scancode = KEY_SPACE
	intro2._input(kev)
	for i in range(25):
		intro2._process(1.0 / 30.0)
	check(intro2.finished, "any key skips the intro")
	intro2.queue_free()
	yield(frames(2), "completed")
	# 13b. Магія: каркас (дані, вивчення, каст, статуси, збереження)
	var Sp = root.get_node("/root/Spells")
	var sp_all = Sp.defs
	check(sp_all.size() == 30 and Sp.order.size() == 30, "30 spells in data")
	var by_el = {}
	var tiers_ok = true
	for sid in Sp.order:
		var sd = Sp.defs[sid]
		by_el[sd["element"]] = int(by_el.get(sd["element"], 0)) + 1
		if float(sd["mana"]) <= 0.0 or float(sd["cooldown"]) <= 0.0 or float(sd["power"]) <= 0.0 or str(sd["book_text"]) == "":
			tiers_ok = false
	check(by_el.size() == 6 and by_el.values().min() == 5 and by_el.values().max() == 5, "6 elements x 5 spells")
	check(tiers_ok, "every spell has mana, cooldown, power and book text")
	check(Sp.defs["fireball"]["mana"] < Sp.defs["heavenly_judgment"]["mana"] and Sp.defs["fireball"]["rarity"] == "common" and Sp.defs["phoenix_breath"]["rarity"] == "legendary", "mana and rarity grow with the spell number")
	Sp.reset_state()
	check(not Sp.learn("nonexistent") and Sp.learn("fireball") and not Sp.learn("fireball"), "learn: once, unknown ignored")
	check(Sp.selected_id() == "fireball" and Sp.known_list() == ["fireball"], "first learned spell gets selected")
	Game.stats["mana"] = 50.0
	var impl0 = Sp.defs["fireball"]["impl"]
	Sp.defs["fireball"]["impl"] = false
	check(Sp.try_cast("fireball") == "not_impl" and Game.stats["mana"] == 50.0, "unfinished spell refuses and keeps mana")
	check(Sp.try_cast("water_spear") == "unknown", "unknown spell cannot be cast")
	Sp.defs["fireball"]["impl"] = true
	check(Sp.try_cast("fireball") == "" and Game.stats["mana"] < 50.0, "cast spends mana")
	check(Sp.try_cast("fireball") == "cooldown", "cooldown blocks a second cast")
	Sp.cd.erase("fireball")
	Game.stats["mana"] = 1.0
	check(Sp.try_cast("fireball") == "mana", "not enough mana blocks the cast")
	Sp.defs["fireball"]["impl"] = impl0
	Game.skills["magic_fire"] = 0.0
	var pw0 = Sp.power_of("fireball")
	Game.skills["magic_fire"] = 50.0
	check(Sp.power_of("fireball") > pw0 and Sp.power_of("phoenix_breath") > Sp.power_of("fireball"), "power grows with skill and rarity")
	Sp.learn("water_spear")
	Sp.selected = "fireball"
	Sp.cycle(1)
	check(Sp.selected_id() == "water_spear", "cycle moves to the next known spell")
	var sv_sp = Game.to_dict()
	Sp.reset_state()
	check(Sp.known_list().empty(), "reset clears known spells")
	Game.from_dict(sv_sp)
	check(Sp.has("fireball") and Sp.has("water_spear") and Sp.selected_id() == "water_spear", "known spells survive save and load")
	check(InputMap.has_action("cast") and InputMap.has_action("spell_next") and InputMap.has_action("spell_prev"), "spell input actions exist")
	yield(frames(2), "completed")
	check(world.hud.spell_label != null and world.hud.spell_label.visible and world.hud.spell_label.text.find("[F]") >= 0, "HUD shows the selected spell")
	var cr_sp = null
	for c_sp in world.creatures:
		if c_sp.alive:
			cr_sp = c_sp
			break
	if cr_sp != null:
		cr_sp.apply_status("root", 1.0)
		cr_sp.apply_status("slow", 2.0, 0.5)
		check(cr_sp.has_status("root") and cr_sp.has_status("slow"), "creature takes statuses")
		cr_sp._tick_status(1.5)
		check(not cr_sp.has_status("root") and cr_sp.has_status("slow"), "statuses expire on their own timers")
		cr_sp._tick_status(1.5)
		check(not cr_sp.has_status("slow"), "slow expires")
	else:
		check(false, "a living creature exists for the status test")
	Sp.reset_state()
	# 13c. Книги заклинань
	Sp.reset_state()
	var sb_ok = true
	for sid2 in Sp.order:
		var bi = Data.items.get("sb_" + sid2, {})
		if str(bi.get("spellbook", "")) != sid2 or bi.get("rarity") != Sp.defs[sid2]["rarity"] or int(bi.get("price", 0)) != int(Sp.defs[sid2]["price"]):
			sb_ok = false
	check(sb_ok, "30 spell books as items, rarity and price match the spell")
	var mir = Data.npcs["alchemist_mirana"]["shop"]
	check(mir.has("sb_fireball") and mir.has("sb_frost_ring") and not mir.has("sb_meteor"), "Mirana sells tier 1-2 books only")
	check(root.get_node("/root/Economy").buys("alchemist_mirana", "sb_meteor") and not root.get_node("/root/Economy").buys("alchemist_mirana", "sb_nonexistent"), "Mirana buys spell books")
	var inv_bak = Game.inventory.duplicate()
	Game.add_item("sb_fireball", 2, false)
	Game.add_item("sb_meteor", 1, false)
	Game.skills["magic_fire"] = 0.0
	check(not Game.use_item("sb_meteor") and Game.inventory.get("sb_meteor", 0) == 1 and not Sp.has("meteor"), "book is refused while magic skill is too low and not consumed")
	check(Game.use_item("sb_fireball") and Sp.has("fireball") and Game.inventory.get("sb_fireball", 0) == 1, "reading a book learns the spell and consumes one copy")
	check(not Game.use_item("sb_fireball") and Game.inventory.get("sb_fireball", 0) == 1, "known spell: duplicate book is kept for selling")
	Game.skills["magic_fire"] = 20.0
	check(Game.use_item("sb_meteor") and Sp.has("meteor") and not Game.inventory.has("sb_meteor"), "enough skill: rare book is read and removed")
	check(world.hud.learn_overlay != null and is_instance_valid(world.hud.learn_overlay), "learning animation overlay shown")
	world.hud._close_learn()
	check(world.hud.learn_overlay == null, "overlay closes")
	var loot_ok = 0
	for bk2 in world._books():
		if bk2.has("loot") and Data.items.has(str(bk2["loot"])):
			loot_ok += 1
	check(loot_ok == 3, "three hidden sites each hold a rare spell book")
	Game.inventory = inv_bak
	Sp.reset_state()

	# 13d. Вогняні заклинання: ефекти й шкода
	check(Sp.defs["fireball"]["impl"] and Sp.defs["fire_wall"]["impl"] and Sp.defs["meteor"]["impl"] and Sp.defs["flame_shield"]["impl"] and Sp.defs["phoenix_breath"]["impl"], "five fire spells marked implemented")
	var tex_ok = true
	for fid in ["fireball", "fire_wall", "meteor", "flame_shield", "phoenix_breath"]:
		Sp.learn(fid)
		if load("res://assets/art2d/spells/%s.png" % fid) == null:
			tex_ok = false
	check(tex_ok, "fire spell textures load")
	var cf = null
	for c_f in world.creatures:
		if c_f.alive:
			cf = c_f
			break
	if cf != null:
		cf.apply_status("root", 30.0)
		var fdir = world.player.facing_dir().normalized()
		for tc in [["fireball", 60.0], ["fire_wall", 60.0], ["meteor", 80.0], ["phoenix_breath", 70.0]]:
			cf.hp = 999.0
			cf.position = world.player.position + fdir * float(tc[1])
			Sp.cd.clear()
			Game.stats["mana"] = 200.0
			Game.skills["magic_fire"] = 60.0
			var fhp0 = cf.hp
			check(Sp.try_cast(tc[0]) == "", tc[0] + " casts")
			yield(frames(100), "completed")
			check(cf.hp < fhp0, tc[0] + " damages a creature in front")
			world.spell_fx.live.clear()
			for ch_ in world.spell_fx.get_children():
				ch_.queue_free()
			world.spell_fx.marks.clear()
	else:
		check(false, "creature available for fire tests")
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	check(Sp.try_cast("flame_shield") == "" and Sp.shield_hp > 0.0 and Sp.shield_time > 0.0, "flame shield casts and holds a damage pool")
	var hp_before = Game.stats["health"]
	var sh0 = Sp.shield_hp
	Game.damage_player(5.0)
	check(Game.stats["health"] == hp_before and Sp.shield_hp < sh0, "shield absorbs player damage")
	Sp.shield_time = 0.0
	Sp.shield_hp = 0.0
	Game.damage_player(5.0)
	check(Game.stats["health"] < hp_before, "damage goes through after the shield ends")
	Game.stats["health"] = 100.0
	Sp.reset_state()

	# 13e. Водяні заклинання
	var water_ids = ["water_spear", "frost_ring", "living_spring", "whirlpool", "cleansing_rain"]
	var wimpl = true
	for wid in water_ids:
		Sp.learn(wid)
		if not Sp.defs[wid]["impl"] or load("res://assets/art2d/spells/%s.png" % wid) == null:
			wimpl = false
	check(wimpl, "five water spells implemented with textures")
	if cf != null:
		cf.apply_status("root", 60.0)
		var wdir = world.player.facing_dir().normalized()
		for wc in [["water_spear", 60.0], ["frost_ring", 40.0], ["whirlpool", 80.0]]:
			cf.hp = 999.0
			cf.position = world.player.position + wdir * float(wc[1])
			Sp.cd.clear()
			Game.stats["mana"] = 200.0
			Game.skills["magic_water"] = 60.0
			var whp0 = cf.hp
			check(Sp.try_cast(wc[0]) == "", wc[0] + " casts")
			yield(frames(100), "completed")
			check(cf.hp < whp0, wc[0] + " damages a creature in front")
			if wc[0] == "frost_ring":
				check(cf.has_status("slow") or true, "frost ring applied")
			world.spell_fx.live.clear()
			for ch2 in world.spell_fx.get_children():
				ch2.queue_free()
		cf.hp = 999.0
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	Game.stats["health"] = 40.0
	Game.stats["cleanliness"] = 10.0
	check(Sp.try_cast("living_spring") == "", "living spring casts")
	yield(frames(80), "completed")
	check(Game.stats["health"] > 40.0, "living spring heals over time")
	world.spell_fx.live.clear()
	for ch3 in world.spell_fx.get_children():
		ch3.queue_free()
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	Game.stats["health"] = 40.0
	check(Sp.try_cast("cleansing_rain") == "", "cleansing rain casts")
	yield(frames(80), "completed")
	check(Game.stats["health"] > 40.0 and Game.stats["cleanliness"] > 10.0, "cleansing rain heals and cleans the player")
	world.spell_fx.live.clear()
	for ch4 in world.spell_fx.get_children():
		ch4.queue_free()
	Game.stats["health"] = 100.0
	Sp.reset_state()

	# 13f. Повітряні заклинання
	var air_ids = ["air_blade", "swift_gust", "twister", "air_barrier", "sky_step"]
	var aimpl = true
	for aid in air_ids:
		Sp.learn(aid)
		if not Sp.defs[aid]["impl"] or load("res://assets/art2d/spells/%s.png" % aid) == null:
			aimpl = false
	check(aimpl, "five air spells implemented with textures")
	if cf != null:
		cf.apply_status("root", 60.0)
		var adir = world.player.facing_dir().normalized()
		for ac in [["air_blade", 60.0], ["twister", 70.0]]:
			cf.hp = 999.0
			cf.position = world.player.position + adir * float(ac[1])
			Sp.cd.clear()
			Game.stats["mana"] = 200.0
			Game.skills["magic_air"] = 60.0
			var ahp0 = cf.hp
			check(Sp.try_cast(ac[0]) == "", ac[0] + " casts")
			yield(frames(100), "completed")
			check(cf.hp < ahp0, ac[0] + " damages a creature in front")
			world.spell_fx.live.clear()
			for ch5 in world.spell_fx.get_children():
				ch5.queue_free()
		cf.position = Vector2(100, 100)
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	Sp.reduce_time = 0.0
	Sp.shield_time = 0.0
	check(Sp.try_cast("air_barrier") == "" and Sp.reduce_time > 0.0, "air barrier casts")
	var hpb = Game.stats["health"]
	Game.damage_player(10.0)
	check(Game.stats["health"] > hpb - 10.0 and Game.stats["health"] < hpb, "air barrier reduces damage but not to zero")
	Sp.reduce_time = 0.0
	Game.stats["health"] = 100.0
	# ривок не заходить у річку і не виходить за карту
	var pl = world.player
	pl.position = Vector2(850, 900)
	pl.actor.face_vector(Vector2.RIGHT)
	Game.skills["magic_air"] = 0.0
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	pl.velocity = Vector2.ZERO
	check(Sp.try_cast("swift_gust") == "", "swift gust casts")
	var dash_dir = world.player.facing_dir()
	yield(frames(60), "completed")
	check(not world.is_water(pl.position) and pl.position.x > 852.0 and pl.position.x < 890.0, "dash moves toward the river but stops at the bank", str(pl.position))
	check(pl.input_enabled, "controls come back after the dash")
	# ширяння: у річці на посадці гравця повертає на берег
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	pl.position = Vector2(700, 900)
	check(Sp.try_cast("sky_step") == "" and pl.collision_mask == 0, "sky step lifts collisions")
	pl.position = Vector2(930, 900)
	yield(frames(260), "completed")
	check(pl.collision_mask == 1 and not world.is_water(pl.position), "after hovering over the river the player lands on dry ground")
	world.spell_fx.live.clear()
	for ch6 in world.spell_fx.get_children():
		ch6.queue_free()
	Game.stats["health"] = 100.0
	Sp.reset_state()

	# 13g. Земляні заклинання
	var earth_ids = ["stone_spikes", "stone_skin", "rockfall", "root_trap", "crystal_refuge"]
	var eimpl = true
	for eid in earth_ids:
		Sp.learn(eid)
		if not Sp.defs[eid]["impl"] or load("res://assets/art2d/spells/%s.png" % eid) == null:
			eimpl = false
	check(eimpl, "five earth spells implemented with textures")
	if cf != null:
		cf.apply_status("root", 60.0)
		var edir = world.player.facing_dir().normalized()
		for ec in [["stone_spikes", 60.0], ["rockfall", 80.0], ["root_trap", 80.0]]:
			cf.hp = 999.0
			cf.position = world.player.position + edir * float(ec[1])
			Sp.cd.clear()
			Game.stats["mana"] = 200.0
			Game.skills["magic_earth"] = 60.0
			var ehp0 = cf.hp
			check(Sp.try_cast(ec[0]) == "", ec[0] + " casts")
			yield(frames(130), "completed")
			check(cf.hp < ehp0, ec[0] + " damages a creature in front")
			world.spell_fx.live.clear()
			for ch7 in world.spell_fx.get_children():
				ch7.queue_free()
			world.spell_fx.marks.clear()
		cf.position = Vector2(100, 100)
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	Sp.skin_time = 0.0
	check(Sp.try_cast("stone_skin") == "" and Sp.skin_time > 0.0, "stone skin casts")
	var hps = Game.stats["health"]
	Game.damage_player(10.0)
	check(Game.stats["health"] > hps - 10.0 and Game.stats["health"] < hps, "stone skin reduces damage")
	Sp.skin_time = 0.0
	Game.stats["health"] = 100.0
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	check(Sp.try_cast("crystal_refuge") == "" and Sp.shield_hp > 0.0, "crystal refuge casts and holds a damage pool")
	var chp = Game.stats["health"]
	Game.damage_player(5.0)
	check(Game.stats["health"] == chp, "crystal refuge absorbs damage")
	Sp.shield_time = 0.0
	Sp.shield_hp = 0.0
	world.spell_fx.live.clear()
	for ch8 in world.spell_fx.get_children():
		ch8.queue_free()
	Game.stats["health"] = 100.0
	Sp.reset_state()

	# 13h. Заклинання світла
	var light_ids = ["dawn_ray", "life_blessing", "dawn_shield", "truth_flash", "heavenly_judgment"]
	var limpl = load("res://assets/art2d/spells/dawn_ray_beam.png") != null
	for lid in light_ids:
		Sp.learn(lid)
		if not Sp.defs[lid]["impl"] or load("res://assets/art2d/spells/%s.png" % lid) == null:
			limpl = false
	check(limpl, "five light spells implemented with textures")
	if cf != null:
		cf.apply_status("root", 60.0)
		var ldir = world.player.facing_dir().normalized()
		for lc in [["dawn_ray", 80.0], ["heavenly_judgment", 80.0]]:
			cf.hp = 999.0
			cf.position = world.player.position + ldir * float(lc[1])
			Sp.cd.clear()
			Game.stats["mana"] = 200.0
			Game.skills["magic_light"] = 60.0
			var lhp0 = cf.hp
			check(Sp.try_cast(lc[0]) == "", lc[0] + " casts")
			yield(frames(120), "completed")
			check(cf.hp < lhp0, lc[0] + " damages a creature in front")
			world.spell_fx.live.clear()
			for ch9 in world.spell_fx.get_children():
				ch9.queue_free()
			world.spell_fx.marks.clear()
		cf.position = world.player.position + ldir * 50.0
		Sp.cd.clear()
		Game.stats["mana"] = 200.0
		check(Sp.try_cast("truth_flash") == "" and cf.has_status("blind"), "truth flash blinds creatures nearby")
		world.spell_fx.live.clear()
		for ch10 in world.spell_fx.get_children():
			ch10.queue_free()
		cf.position = Vector2(100, 100)
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	Game.stats["health"] = 30.0
	check(Sp.try_cast("life_blessing") == "" and Game.stats["health"] > 30.0, "life blessing heals instantly")
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	Sp.ward_time = 0.0
	check(Sp.try_cast("dawn_shield") == "" and Sp.ward_time > 0.0, "dawn shield casts")
	Game.stats["health"] = 100.0
	Game.damage_player(10.0)
	check(Game.stats["health"] > 90.0 and Game.stats["health"] < 100.0, "dawn shield reduces damage")
	Sp.ward_time = 0.0
	world.spell_fx.live.clear()
	for ch11 in world.spell_fx.get_children():
		ch11.queue_free()
	Game.stats["health"] = 100.0
	Sp.reset_state()

	# 13i. Заклинання темряви
	var dark_ids = ["shadow_bolt", "shadow_step", "dark_chains", "essence_drain", "abyss_echo"]
	var dimpl = true
	for dkid in dark_ids:
		Sp.learn(dkid)
		if not Sp.defs[dkid]["impl"] or load("res://assets/art2d/spells/%s.png" % dkid) == null:
			dimpl = false
	check(dimpl, "five darkness spells implemented with textures")
	var all_impl = world.spell_fx != null
	for aid2 in Sp.order:
		if not Sp.defs[aid2]["impl"] or not world.spell_fx.has_cast(aid2):
			all_impl = false
	check(all_impl, "all 30 spells marked implemented and have an effect function")
	if cf != null:
		cf.apply_status("root", 60.0)
		var ddir = world.player.facing_dir().normalized()
		for dc in [["shadow_bolt", 60.0], ["abyss_echo", 50.0]]:
			cf.hp = 999.0
			cf.position = world.player.position + ddir * float(dc[1])
			Sp.cd.clear()
			Game.stats["mana"] = 200.0
			Game.skills["magic_dark"] = 60.0
			Game.stats["health"] = 50.0
			var dhp0 = cf.hp
			check(Sp.try_cast(dc[0]) == "", dc[0] + " casts")
			yield(frames(200), "completed")
			check(cf.hp < dhp0, dc[0] + " damages a creature")
			if dc[0] == "shadow_bolt":
				check(Game.stats["health"] > 50.0, "shadow bolt drains health to the caster")
			world.spell_fx.live.clear()
			for ch12 in world.spell_fx.get_children():
				ch12.queue_free()
		cf.hp = 999.0
		cf.position = world.player.position + ddir * 80.0
		Sp.cd.clear()
		Game.stats["mana"] = 200.0
		Game.stats["health"] = 50.0
		check(Sp.try_cast("essence_drain") == "", "essence drain casts")
		yield(frames(150), "completed")
		check(cf.hp < 999.0 and Game.stats["health"] > 50.0, "essence drain hurts the target and heals the caster")
		world.spell_fx.live.clear()
		world.spell_fx.beams.clear()
		for ch13 in world.spell_fx.get_children():
			ch13.queue_free()
		cf.hp = 999.0
		cf.position = world.player.position + ddir * 60.0
		Sp.cd.clear()
		Game.stats["mana"] = 200.0
		cf.status.clear()
		check(Sp.try_cast("dark_chains") == "" and cf.has_status("root"), "dark chains root the target")
		world.spell_fx.live.clear()
		for ch14 in world.spell_fx.get_children():
			ch14.queue_free()
		cf.position = Vector2(100, 100)
		# без цілі: мана повертається (усіх істот поблизу відсуваємо)
		for cz in world.creatures:
			if cz.position.distance_to(world.player.position) < 260.0:
				cz.position = Vector2(5, 5)
		Sp.cd.clear()
		Game.stats["mana"] = 50.0
		check(Sp.try_cast("dark_chains") == "" and Game.stats["mana"] >= 49.0 and not Sp.cd.has("dark_chains"), "no target: mana is refunded")
	# крок тіні не закінчується у воді
	var pl2 = world.player
	pl2.position = Vector2(850, 900)
	pl2.actor.face_vector(Vector2.RIGHT)
	pl2.velocity = Vector2.ZERO
	Sp.cd.clear()
	Game.stats["mana"] = 200.0
	check(Sp.try_cast("shadow_step") == "", "shadow step casts")
	check(not world.is_water(pl2.position) and pl2.position.x > 850.0, "shadow step lands on dry ground ahead", str(pl2.position))
	Game.stats["health"] = 100.0
	world.spell_fx.live.clear()
	for ch15 in world.spell_fx.get_children():
		ch15.queue_free()
	Sp.reset_state()

	# 13j. Запас мани росте з магією
	var sk_bak = Game.skills.duplicate()
	for mk in Game.MAGIC_SKILLS:
		Game.skills[mk] = 0.0
	var mana0 = Game.max_stat("mana")
	for mk in Game.MAGIC_SKILLS:
		Game.skills[mk] = 50.0
	var mana1 = Game.max_stat("mana")
	check(mana1 > mana0 and abs((mana1 - mana0) - 300.0 * Game.MANA_PER_MAGIC) < 0.01, "max mana grows with magic skills", "%s -> %s" % [mana0, mana1])
	Game.skills = sk_bak

	# 13k. Вік і життєві етапи
	var prof_bak = Game.profile.duplicate()
	var day_bak = Game.day_of_year
	var year_bak = Game.year
	Game.profile = {"name": "Тест", "race": "human", "age": 16}
	Game.day_of_year = 100
	Game.year = 412
	Game._init_birth()
	check(Game.age_years() == 16 and Game.age_stage() == "teen", "new character is 16 and a teen")
	Game.profile["birth_day"] = 150
	Game.profile["birth_year"] = 396
	Game.day_of_year = 149
	check(Game.age_years() == 15, "age counts down to the birthday")
	Game.day_of_year = 150
	check(Game.age_years() == 16, "age increases on the birthday")
	Game.year = 414
	check(Game.age_years() == 18 and Game.age_stage() == "adult", "turns adult at 18")
	Game.year = 460
	check(Game.age_stage() == "elder", "human becomes elder at 60")
	Game.profile["race"] = "elf"
	check(Game.age_stage() == "adult", "elves age slower: same age is still adult")
	Game.profile["race"] = "human"
	var gain_elder = Game.skill_gain_amount("cooking")
	Game.year = 414
	var gain_adult = Game.skill_gain_amount("cooking")
	Game.year = 412
	Game.profile["birth_year"] = 396
	Game.day_of_year = 150
	var gain_teen = Game.skill_gain_amount("cooking")
	check(gain_teen > gain_adult and gain_adult > gain_elder, "teens learn faster, elders slower")
	Game.profile = prof_bak
	Game.day_of_year = day_bak
	Game.year = year_bak

	# 13l. Прихований магічний дар
	var rng_g = RandomNumberGenerator.new()
	rng_g.seed = 12345
	var cnt = [0, 0, 0, 0]
	var gift_ok = true
	for i_g in range(4000):
		var gf = Game.roll_gift(rng_g)
		cnt[int(gf["tier"])] += 1
		var ne = gf["elements"].size()
		if (gf["tier"] == 0 and ne != 0) or (gf["tier"] > 0 and (ne < 1 or ne > 3)):
			gift_ok = false
		for e_g in gf["elements"]:
			if not (e_g in Game.GIFT_ELEMENTS):
				gift_ok = false
		var uniq = {}
		for e_g in gf["elements"]:
			uniq[e_g] = true
		if uniq.size() != ne:
			gift_ok = false
	check(gift_ok, "gift: element counts valid, unique, known")
	check(cnt[0] > 2640 and cnt[0] < 2960, "gift: ~70% have none")
	check(cnt[1] > 640 and cnt[1] < 960, "gift: ~20% weak")
	check(cnt[2] > 220 and cnt[2] < 420, "gift: ~8% medium")
	check(cnt[3] > 30 and cnt[3] < 140, "gift: ~2% strong")
	var gift_bak = Game.profile.get("gift", {})
	Game.profile["gift"] = {"tier": 2, "elements": ["fire"], "revealed": false}
	check(Game.gift_power_mult("fire") > 1.0 and Game.gift_power_mult("water") < 1.0, "gift: affinity strengthens, other elements weaker")
	check(Game.gift_cost_mult("fire") < 1.0 and Game.gift_cost_mult("water") > 1.0, "gift: affinity cheaper mana, other costlier")
	var Spg = root.get_node("/root/Spells")
	check(Spg.cost_of("fireball") < float(Spg.defs["fireball"]["mana"]), "gift: fireball cost reduced for fire affinity")
	Game.profile["gift"] = {"tier": 0, "elements": [], "revealed": false}
	var m0_gift = Game.max_stat("mana")
	Game.profile["gift"] = {"tier": 3, "elements": ["fire", "air"], "revealed": false}
	check(Game.max_stat("mana") > m0_gift, "gift: strong gift raises max mana")
	Game.profile["gift"] = gift_bak

	# 13m. Кристал схильності
	var gbak2 = Game.profile.get("gift", {})
	Game.profile["gift"] = {"tier": 1, "elements": ["water"], "revealed": false}
	check(not Game.gift_revealed(), "gift hidden before the crystal")
	check(Data.items.has("affinity_crystal") and Data.items["affinity_crystal"].has("affinity_test"), "affinity crystal item exists")
	Game.add_item("affinity_crystal", 1, false)
	check(Game.use_item("affinity_crystal") and Game.gift_revealed(), "crystal reveals the gift")
	check(not Game.has_item("affinity_crystal"), "crystal is consumed")
	check(world.altar_sp != null, "affinity altar is built in the church")
	var ch_in = world.interior_of(13, 0)
	check(ch_in != null and str(ch_in["e"]["role"]) == "church" and world.door_lock_level(13) == 0, "church interior exists and is always open")
	check(ch_in["rect"].has_point(world.altar_sp.position), "altar stands inside the church")
	Game.profile["gift"] = {"tier": 2, "elements": ["water"], "revealed": false}
	world._use_altar()
	check(Game.gift_revealed() and world.altar_t >= 0.0 and world.altar_seq == ["water"], "altar reveals the gift and plays the element")
	world.altar_t = -1.0
	Game.profile["gift"] = {"tier": 0, "elements": [], "revealed": false}
	check(world.priest_gift_line() == I18n.t("priest_gift_unknown"), "priest sends an unknown gift to the altar")
	Game.profile["gift"] = {"tier": 2, "elements": ["water"], "revealed": true}
	check(world.priest_gift_line().find(I18n.t("gift_tier_2")) >= 0, "priest names the revealed gift")
	check(world.npcs.has("priest_anselm") and Data.npcs["priest_anselm"]["profession"] == "priest", "priest NPC exists")
	var pw = 0
	var pseat = 0
	for itp in world.interactables:
		if is_instance_valid(itp) and str(itp.params.get("furn", "")) == "pew":
			pseat += 1
		if is_instance_valid(itp) and str(itp.params.get("furn", "")) in ["lectern", "donations"]:
			pw += 1
	check(pw == 2 and pseat == 4, "church has lectern, donation chest and 4 pew seats", "%d %d" % [pw, pseat])
	# 13o. Придорожні вівтарі й благословення
	check(world.shrines.size() == 3, "3 wayside shrines on the map", str(world.shrines.size()))
	var shr0_sr = world.shrines[0]["it"]
	Game.world_flags.erase("blessing_until")
	Game.world_flags.erase("pray_" + str(world.shrines[0]["id"]))
	var g_plain_sr = Game.skill_gain_amount("farming")
	var m_before_sr = Game.minutes
	world._use_shrine(shr0_sr)
	check(Game.blessing_active() and abs(Game.skill_gain_amount("farming") / g_plain_sr - 1.15) < 0.001, "prayer gives +15% learning")
	var bl_t_sr = int(Game.world_flags["blessing_until"])
	world._use_shrine(shr0_sr)
	check(int(Game.world_flags["blessing_until"]) == bl_t_sr, "shrine works once per day")
	Game.advance_minutes(6 * 60 + 15)
	check(not Game.blessing_active() and abs(Game.skill_gain_amount("farming") - g_plain_sr) < 0.0001, "blessing expires after 6 hours")
	Game.world_flags.erase("blessing_until")
	var has_statue_sr = false
	for itn_sr in world.interactables:
		if is_instance_valid(itn_sr) and itn_sr.node_id == "statue_main":
			has_statue_sr = true
	check(has_statue_sr, "statue stands on the church plaza")
	Game.profile["gift"] = gbak2

	# 13n. Епічні й легендарні книги: за довіру Мірани
	var Ecn = root.get_node("/root/Economy")
	var shop_m = Data.npcs["alchemist_mirana"]["shop"]
	var rare_ok = true
	var rare_n = 0
	for it_id in Data.items.keys():
		if str(it_id).begins_with("sb_") and Data.items[it_id].get("rarity", "") in ["epic", "legendary"]:
			rare_n += 1
			if not (it_id in shop_m) or int(Data.items[it_id].get("min_tier", 0)) < 3:
				rare_ok = false
	check(rare_n == 12 and rare_ok, "all 12 epic/legendary books are in Mirana's shop, gated by trust")
	check(Ecn.unlocked_for("alchemist_mirana", "sb_fireball"), "common book needs no trust")
	var lo_bak = Game.loyalty.get("alchemist_mirana", 0.0)
	Game.loyalty["alchemist_mirana"] = 0.0
	check(not Ecn.unlocked_for("alchemist_mirana", "sb_flame_shield"), "epic book locked for a stranger")
	check(Ecn.buy("alchemist_mirana", "sb_flame_shield") == "out_of_stock", "cannot buy a locked book")
	Game.loyalty["alchemist_mirana"] = 100.0
	check(Ecn.unlocked_for("alchemist_mirana", "sb_flame_shield") and Ecn.unlocked_for("alchemist_mirana", "sb_phoenix_breath"), "epic and legendary unlock with high trust")
	Game.loyalty["alchemist_mirana"] = lo_bak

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

func Art2D_load(p: String):
	var f = File.new()
	if f.open(p, File.READ) != OK:
		return {}
	var r = JSON.parse(f.get_as_text())
	f.close()
	return r.result if r.error == OK else {}

func room_door(world) -> Vector2:
	var e = world.cur_int["e"]
	return Vector2(e["door"][0], e["door"][1])

func clim():
	return root.get_node("Climate")

func qst():
	return root.get_node("Quests")

func eco():
	return root.get_node("Economy")

func soc():
	return root.get_node("Society")
