extends Spatial
# World — сцена гри: будує зону, створює гравця, NPC, істот, камеру, HUD
# і обробляє взаємодії (збір, торгівля, діалоги з канону, приготування, сон, двері).

const WorldBuilder = preload("res://scripts/world/world_builder.gd")
const Atmosphere = preload("res://scripts/world/atmosphere.gd")
const Player = preload("res://scripts/actors/player.gd")
const NPC = preload("res://scripts/actors/npc.gd")
const Creature = preload("res://scripts/actors/creature.gd")
const SpriteActor = preload("res://scripts/actors/sprite_actor.gd")
const IsoCamera = preload("res://scripts/camera/iso_camera.gd")
const HUD = preload("res://scripts/ui/hud.gd")
const Interactable = preload("res://scripts/world/interactable.gd")

export var menu_mode := false   # true — фон головного меню (без гравця й HUD)

var info = {}
var atmosphere
var player
var camera
var hud
var npcs = {}
var creatures = []
var interactables = []
var current_interactable = null
var talking_npc = ""
var in_interior = false
var shadow_mat: Material
var busy = false
var menu_cam_t = 0.0

func _ready() -> void:
	var builder = WorldBuilder.new()
	info = builder.build(self, Settings.p("decor"))
	interactables = info["interactables"]
	shadow_mat = SpriteActor.shadow_material()
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	atmosphere.setup(self, info["materials"], info["lamps"], info["chimneys"], info["season_groups"])
	if info.has("waterfall_foam"):
		atmosphere.make_foam(info["waterfall_foam"], info["waterfall_width"])
	camera = Spatial.new()
	camera.set_script(IsoCamera)
	add_child(camera)
	camera.set_far(Settings.p("view_distance") + 10.0)
	_spawn_npcs()
	_spawn_creatures()
	if menu_mode:
		camera.input_enabled = false
		camera.distance_target = 27.0
		camera.yaw_target = deg2rad(-20)
		camera.translation = Vector3(4, 0, -4)
		camera.snap()
		atmosphere.set_follow(camera)
	else:
		player = KinematicBody.new()
		player.set_script(Player)
		player.name = "Player"
		add_child(player)
		player.translation = Game.player_pos
		camera.target = player
		camera.snap()
		atmosphere.set_follow(player)
		for c in creatures:
			c.player = player
		hud = HUD.new()
		add_child(hud)
		hud.connect("dialogue_choice", self, "_on_dialogue_choice")
		hud.connect("cook_choice", self, "_on_cook")
		hud.connect("pause_action", self, "_on_pause_action")
		hud.connect("item_used", self, "_on_item_used")
		in_interior = Game.player_pos.x > 150.0
		if in_interior:
			_set_interior(true)
		Game.time_running = true
		Music.play()
	Game.connect("hour_changed", self, "_on_hour")
	Game.connect("season_changed", self, "_on_season")
	Game.connect("weather_changed", self, "_on_weather")
	Game.connect("time_tick", self, "_on_tick")
	Settings.connect("changed", self, "_on_settings")
	atmosphere.update_season()
	atmosphere.update_time()
	_refresh_resources()
	_tint_actors()

func _exit_tree() -> void:
	Game.time_running = false

func _spawn_npcs() -> void:
	for id in Data.npcs.keys():
		var n = Spatial.new()
		n.set_script(NPC)
		n.name = "NPC_" + id
		add_child(n)
		n.setup(id, Data.npcs[id], info["spots"], shadow_mat)
		var it = Spatial.new()
		it.set_script(Interactable)
		it.kind = "npc"
		it.params = {"npc_id": id}
		it.radius = 2.4
		n.add_child(it)
		n.interact_node = it
		n._apply_hidden()
		interactables.append(it)
		npcs[id] = n

func _spawn_creatures() -> void:
	var meadow: Rect2 = info["meadow"]
	var forest: Rect2 = info["forest_edge"]
	var hares = 4 if Settings.preset != "low" else 2
	for i in range(hares):
		var c = Spatial.new()
		c.set_script(Creature)
		add_child(c)
		c.setup("hare", "res://assets/sprites/hare.png", 0.0085, meadow, shadow_mat, 100 + i)
		creatures.append(c)
	var fox = Spatial.new()
	fox.set_script(Creature)
	add_child(fox)
	fox.setup("fox", "res://assets/sprites/fox.png", 0.0085, forest, shadow_mat, 77)
	creatures.append(fox)

# ---------------------------------------------------------------- цикл
func _process(delta: float) -> void:
	if menu_mode:
		menu_cam_t += delta
		camera.translation = Vector3(4 + sin(menu_cam_t * 0.05) * 3.0, 0, -4 + cos(menu_cam_t * 0.04) * 2.0)
		return
	camera.target = player
	player.cam_yaw = camera.yaw
	var locked: bool = hud.dialogue_panel.visible or hud.any_panel_open() or busy
	player.input_enabled = not locked
	camera.input_enabled = not locked
	_update_prompt()

func _update_prompt() -> void:
	var best = null
	var best_d = 999.0
	var pp: Vector3 = player.global_transform.origin
	for it in interactables:
		if not is_instance_valid(it) or not it.enabled or not it.is_visible_in_tree():
			continue
		var d = it.global_transform.origin.distance_to(pp)
		if d < it.radius and d < best_d:
			best = it
			best_d = d
	current_interactable = best
	if best and not hud.dialogue_panel.visible and not hud.any_panel_open():
		hud.set_prompt(best.prompt())
	else:
		hud.set_prompt("")

func _unhandled_input(event: InputEvent) -> void:
	if menu_mode or hud == null:
		return
	if event.is_action_pressed("pause"):
		if hud.dialogue_panel.visible:
			_end_dialogue()
		elif hud.any_panel_open():
			hud.close_panels()
		else:
			hud.toggle_panel("pause")
		get_tree().set_input_as_handled()
		return
	if get_tree().paused:
		return
	if event.is_action_pressed("interact") and not hud.dialogue_panel.visible and not hud.any_panel_open():
		if current_interactable:
			interact(current_interactable)
			get_tree().set_input_as_handled()
	elif event.is_action_pressed("inventory") and not hud.dialogue_panel.visible:
		hud.toggle_panel("inventory")
	elif event.is_action_pressed("skills") and not hud.dialogue_panel.visible:
		hud.toggle_panel("skills")
	elif event.is_action_pressed("map") and not hud.dialogue_panel.visible:
		hud.toggle_panel("map")
	elif event.is_action_pressed("quicksave"):
		Game.save_game()
	elif event.is_action_pressed("quickload"):
		_load_game()
	elif event.is_action_pressed("debug_overlay"):
		hud.toggle_debug()
	elif event.is_action_pressed("debug_season"):
		Game.set_season((Game.season() + 1) % 4)
	elif event.is_action_pressed("debug_weather"):
		Game.cycle_weather_debug()
	elif event.is_action_pressed("debug_time"):
		Game.set_time(fmod(Game.hour() + 3, 24))
	else:
		for i in range(5):
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				hud.select_hotbar(i)

# ---------------------------------------------------------------- взаємодія
func interact(it) -> void:
	match it.kind:
		"apple_tree", "garden_bed", "herb", "rock":
			_gather(it)
		"well":
			Game.add_item("water_clean", 1)
			Game.change_stat("cleanliness", 100.0)
			hud.show_toast(I18n.t("washed"), "water_bucket")
		"door_in":
			_go_interior(true)
		"door_out":
			_go_interior(false)
		"bed":
			_sleep()
		"hearth":
			_open_cooking()
		"npc":
			_start_dialogue(it.params["npc_id"])

func _gather(it) -> void:
	if not it.is_ready():
		hud.show_toast(I18n.t("regrowing"), "hourglass")
		return
	var cost = 6.0
	if Game.stats["stamina"] < cost:
		hud.show_toast(I18n.t("too_tired"), "q_exclaim")
		return
	Game.change_stat("stamina", -cost)
	var item: String = it.params["item"]
	var n = int(it.params.get("count", 1))
	# Удача трохи збільшує врожай
	if Game.rng.randf() < float(Game.attributes.get("luck", 5)) / 50.0:
		n += 1
	Game.add_item(item, n)
	Game.practice(it.params.get("skill", "farming"), float(it.params.get("difficulty", 1.0)))
	Game.node_harvested(it.node_id, int(it.params.get("regrow_minutes", 1440)))
	it.refresh_visual()
	Game.advance_minutes(5)

func _refresh_resources() -> void:
	for it in interactables:
		if is_instance_valid(it) and it.has_method("refresh_visual"):
			it.refresh_visual()

func _on_item_used(id: String) -> void:
	if Game.use_item(id):
		hud.refresh_inventory()

# ---------------------------------------------------------------- діалоги (канон: аркуш Діалоги)
func _fill(text: String, npc_id: String, item := "") -> String:
	var tg = {"ранок": "ранку", "день": "дня", "вечір": "вечора", "ніч": "ночі"}
	text = text.replace("{time_greeting}", tg.get(Game.time_of_day_key(), "дня"))
	text = text.replace("{player_name}", str(Game.profile.get("name", "")))
	if text.find("{rumor}") >= 0:
		var r = Data.rumors()
		text = text.replace("{rumor}", r[Game.rng.randi() % r.size()] if r.size() > 0 else "…")
	text = text.replace("{item}", item)
	return text

func pick_line(categories: Array, npc_id: String, extra_tags := []) -> String:
	var lo = float(Game.loyalty.get(npc_id, 0.0))
	var tod = Game.time_of_day_key()
	var season_uk: String = Data.SEASON_UK[Game.season()]
	var pool = []
	for r in Data.canon.get("dialogues", []):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		if not categories.has(str(r.get("категорія", ""))):
			continue
		if lo < float(r.get("лояльність від", -100)) or lo > float(r.get("лояльність до", 100)):
			continue
		var t = str(r.get("час", "будь-який"))
		if t != "будь-який" and t != tod:
			continue
		var s = str(r.get("сезон", "будь-який"))
		if s != "будь-який" and s != season_uk:
			continue
		var tag = str(r.get("тег", ""))
		if tag != "" and not extra_tags.has(tag):
			continue
		pool.append(str(r.get("текст", "")))
	if pool.empty():
		return "…"
	return pool[Game.rng.randi() % pool.size()]

func _npc_tags(npc_id: String) -> Array:
	var d: Dictionary = Data.npcs[npc_id]
	var tags = ["prof:" + str(d.get("profession", "")), "race:" + str(Game.profile.get("race", "human"))]
	tags.append("weather:" + {"rain": "rain", "snow": "snow", "fog": "fog"}.get(Game.weather, "none"))
	if Game.stats["cleanliness"] < float(Data.constant("hygiene_threshold", 30)):
		tags.append("hygiene_low")
	return tags

func _npc_display(npc_id: String) -> String:
	var d: Dictionary = Data.npcs[npc_id]
	return d.get("name_en", "") if I18n.lang == "en" else d.get("name", "")

func _start_dialogue(npc_id: String) -> void:
	talking_npc = npc_id
	var n = npcs[npc_id]
	n.talking = true
	n.face_towards(player.translation, camera.yaw)
	var tags = _npc_tags(npc_id)
	var text = ""
	if tags.has("hygiene_low"):
		text = pick_line(["реакція на запах"], npc_id, tags)
	else:
		var d: Dictionary = Data.npcs[npc_id]
		var first_item: String = Data.item_name(d.get("shop", ["bread"])[0]).to_lower()
		text = _fill(pick_line(["привітання"], npc_id, tags), npc_id)
		var flavour = pick_line(["професія", "погода", "сезон"], npc_id, tags)
		if flavour != "…":
			text += " " + _fill(flavour, npc_id, first_item)
	# лояльність: +1 за першу розмову за день (Соціальні механіки, DRAFT)
	if int(Game.talked_today.get(npc_id, -1)) != Game.day_index():
		Game.talked_today[npc_id] = Game.day_index()
		Game.change_loyalty(npc_id, 1.0)
		Game.practice("persuasion", 0.5)
	_show_main_dialogue(npc_id, text)

func _show_main_dialogue(npc_id: String, text: String) -> void:
	var d: Dictionary = Data.npcs[npc_id]
	var opts = []
	var lo = float(Game.loyalty.get(npc_id, 0.0))
	if lo >= -39:
		for it in d.get("shop", []):
			var price = Data.item_price(it, max(lo, 0.0))
			opts.append({"id": "buy:" + it, "text": "%s %s (%d)" % [I18n.t("buy"), Data.item_name(it).to_lower(), price]})
			if opts.size() >= 2:
				break
	opts.append({"id": "rumors", "text": I18n.t("rumors")})
	opts.append({"id": "leave", "text": I18n.t("leave")})
	hud.show_dialogue(_npc_display(npc_id), d.get("portrait", "portrait_m"), text, opts)

func _on_dialogue_choice(id: String) -> void:
	var npc_id = talking_npc
	if npc_id == "":
		hud.hide_dialogue()
		return
	if id.begins_with("buy:"):
		var item = id.substr(4)
		buy_item(npc_id, item)
	elif id == "rumors":
		var line = _fill(pick_line(["чутки"], npc_id, _npc_tags(npc_id)), npc_id)
		_show_main_dialogue(npc_id, line)
	elif id == "leave":
		var bye = _fill(pick_line(["прощання"], npc_id, _npc_tags(npc_id)), npc_id)
		hud.show_toast("%s: %s" % [_npc_display(npc_id), bye], "q_heart")
		_end_dialogue()

func buy_item(npc_id: String, item: String) -> bool:
	var lo = float(Game.loyalty.get(npc_id, 0.0))
	var price = Data.item_price(item, max(lo, 0.0))
	if Game.money < price:
		var no = I18n.t("not_enough_money")
		if hud:
			_show_main_dialogue(npc_id, no)
		return false
	Game.add_money(-price)
	Game.add_item(item, 1)
	Game.practice("trading")
	Game.change_loyalty(npc_id, 1.0)
	if hud:
		var thanks = _fill(pick_line(["подяка"], npc_id, _npc_tags(npc_id)), npc_id)
		_show_main_dialogue(npc_id, "%s %s" % [I18n.t("bought") + ": " + Data.item_name(item) + ".", thanks])
	return true

func _end_dialogue() -> void:
	if talking_npc != "" and npcs.has(talking_npc):
		npcs[talking_npc].talking = false
	talking_npc = ""
	hud.hide_dialogue()

# ---------------------------------------------------------------- приготування (аркуш Рецепти)
func cooking_options() -> Array:
	var out = []
	for r in Data.canon.get("recipes", []):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var id = str(r.get("id", ""))
		if not Data.items.has(id):
			continue  # у тестовій зоні — лише страви з предметами
		var ings = []
		for s in str(r.get("інгредієнти", "")).split(","):
			if s.strip_edges() != "":
				ings.append(s.strip_edges())
		var tool = str(r.get("обладнання", ""))
		var skill = str(r.get("навичка", "cooking"))
		var need_lvl = float(r.get("мін. рівень", 0))
		var missing = []
		for i in ings:
			if not Game.has_item(i):
				missing.append(Data.item_name(i) if Data.items.has(i) else str(Data.row("ingredients", i).get("назва", i)))
		var tool_ok = tool == "" or Game.has_item(tool) or tool == "oven_stone"
		var lvl_ok = float(Game.skills.get(skill, 0.0)) >= need_lvl
		var needs = []
		for i in ings:
			needs.append(Data.item_name(i) if Data.items.has(i) else str(Data.row("ingredients", i).get("назва", i)))
		var line = ", ".join(needs)
		if missing.size() > 0:
			line += "  —  %s: %s" % [I18n.t("missing"), ", ".join(missing)]
		if not lvl_ok:
			line += "  —  %s %s %d" % [I18n.t("need_level"), Data.skill_name(skill), int(need_lvl)]
		if not tool_ok:
			line += "  —  %s: %s" % [I18n.t("need_tool"), str(Data.row("equipment", tool).get("назва", tool))]
		out.append({"id": id, "name": Data.item_name(id), "needs": line, "ok": missing.empty() and tool_ok and lvl_ok,
			"ings": ings, "skill": skill})
	return out

func _open_cooking() -> void:
	hud.show_cook(cooking_options())

func cook(recipe_id: String) -> bool:
	for o in cooking_options():
		if o["id"] == recipe_id and o["ok"]:
			for i in o["ings"]:
				Game.remove_item(i, 1)
			Game.add_item(recipe_id, 1)
			Game.practice(o["skill"], 1.0)
			Game.advance_minutes(30)
			return true
	return false

func _on_cook(recipe_id) -> void:
	if cook(recipe_id):
		hud.show_toast("%s: %s" % [I18n.t("cooked"), Data.item_name(recipe_id)], "soup")
	_open_cooking()

# ---------------------------------------------------------------- сон і двері
func _sleep() -> void:
	busy = true
	yield(hud.fade_to(1.0, 0.6), "completed")
	var need: float = fmod(7 * 60 - Game.minutes + 1440.0, 1440.0)
	if need < 60.0:
		need += 1440.0
	Game.advance_minutes(need)
	Game.change_stat("stamina", 100)
	Game.change_stat("health", 25)
	_refresh_resources()
	atmosphere.update_time()
	yield(hud.fade_to(0.0, 0.6), "completed")
	hud.show_toast(I18n.t("slept"), "moon")
	busy = false

func _go_interior(enter: bool) -> void:
	busy = true
	yield(hud.fade_to(1.0, 0.3), "completed")
	_set_interior(enter)
	player.translation = info["interior_spawn"] if enter else info["spawn"]
	camera.snap()
	yield(hud.fade_to(0.0, 0.3), "completed")
	busy = false

func _set_interior(on: bool) -> void:
	in_interior = on
	atmosphere.set_interior(on, info["interior_light_pos"], info.get("hearth_fire", Vector3.ZERO))
	camera.distance_target = 13.0 if on else 24.0
	camera.min_distance = 7.0 if on else 8.0

# ---------------------------------------------------------------- події часу
func _on_hour(h: int) -> void:
	for id in npcs.keys():
		if id != talking_npc:
			npcs[id].on_hour(h)
	_refresh_resources()

func _on_tick() -> void:
	atmosphere.update_time()
	_tint_actors()

func _tint_actors() -> void:
	var t: Color = atmosphere.actors_tint
	if player:
		player.actor.set_light_tint(t)
	for id in npcs.keys():
		npcs[id].actor.set_light_tint(t)
	for c in creatures:
		c.set_light_tint(t)

func _on_season(_s) -> void:
	atmosphere.update_season()

func _on_weather(_w) -> void:
	atmosphere.update_weather()

func _on_settings() -> void:
	atmosphere.apply_quality()
	atmosphere.update_season()
	camera.set_far(Settings.p("view_distance") + 10.0)

# ---------------------------------------------------------------- меню паузи
func _on_pause_action(a: String) -> void:
	match a:
		"resume":
			hud.close_panels()
		"save":
			Game.save_game()
		"load":
			_load_game()
		"main_menu":
			get_tree().paused = false
			Game.time_running = false
			get_tree().change_scene("res://scenes/main_menu.tscn")
		"exit":
			get_tree().quit()

func _load_game() -> void:
	if not Game.has_save():
		hud.show_toast(I18n.t("no_save"), "q_exclaim")
		return
	get_tree().paused = false
	if Game.load_game():
		get_tree().reload_current_scene()
