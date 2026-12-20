extends Node
# Game — стан гравця і світу, час/сезони/погода, навички, лояльність, збереження.
# Світ (сцена) лише відображає цей стан і викликає методи звідси.

signal stats_changed
signal inventory_changed
signal money_changed
signal time_tick            # кожну ігрову хвилину
signal hour_changed(hour)
signal day_changed(day)
signal season_changed(season)
signal weather_changed(weather)
signal toast(text, icon_name)
signal skill_changed(skill_id, value)
signal loyalty_changed(npc_id, value)

const SAVE_PATH = "user://saves/slot1.json"
const SAVE_VERSION = 1

# Константи часу: «Константи» → time_scale_hours_per_week = 1 (1 реальна година = 1 ігровий тиждень)
var game_minutes_per_second = 2.8
var time_running = false

const STAT_KEYS = ["health", "stamina", "mana", "hunger", "cleanliness"]
const WEATHERS = ["clear", "rain", "storm", "wind", "fog", "snow"]

var profile = {}
var stats = {}
var attributes = {}
var skills = {}
var inventory = {}       # item_id -> count
var inventory_order = [] # порядок у сітці
var money = 0
var loyalty = {}         # npc_id -> float (-100..100)
var talked_today = {}    # npc_id -> day index
var day_of_year = 184    # Осінь, день 4 (як на референсному скріншоті)
var year = 412           # Календар: current_year_after_peace
var minutes = 9 * 60.0   # хвилини від півночі
var weather = "clear"
var world_flags = {}     # resource node id -> day*1440+minute коли відросте
var player_pos = Vector3(0, 0, 6)
var player_facing = 0
var player_pos2d = Vector2(-1, -1)   # 2D-світ: позиція в пікселях карти (-1 — точка появи)
var hotbar_selected = 0
const HOTBAR_SIZE = 5
var containers = {}       # id скрині -> {item: count}
var unlocked = {}         # id дверей/скрині -> день, коли зламано (до кінця доби відчинено)
var hotbar = []           # id предметів на панелі швидкого вибору ("" — порожньо)
var new_game_pending = false
var _acc_minutes = 0.0
var _weather_timer = 360.0
var rng = RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	pause_mode = Node.PAUSE_MODE_STOP
	reset_new_game({})

# ---------------- Новий персонаж ----------------
func reset_new_game(p: Dictionary) -> void:
	profile = {
		"name": p.get("name", "Ейра"),
		"gender": p.get("gender", "f"),
		"race": p.get("race", "human"),
		"homeland": p.get("homeland", "mizavala"),
		"age": int(p.get("age", 16)),
	}
	attributes = p.get("attributes", {"strength": 5, "agility": 5, "endurance": 5, "mind": 5, "charisma": 5, "luck": 5}).duplicate()
	stats = {"health": 100.0, "stamina": 100.0, "mana": 60.0, "hunger": 70.0, "cleanliness": 80.0}
	skills = {}
	for r in Data.canon.get("skills", []):
		if typeof(r) == TYPE_DICTIONARY:
			skills[str(r.get("id"))] = 0.0
	# DRAFT: стартові навички сільської дитини Мізавали
	skills["cooking"] = 5.0
	skills["farming"] = 2.0
	skills["lockpicking"] = 3.0
	skills["stealth"] = 2.0
	inventory = {}
	inventory_order = []
	add_item("apple", 2, false)
	add_item("pot_clay", 1, false)
	add_item("staff_wood", 1, false)
	add_item("lockpick", 3, false)
	money = 40  # «Денний прибуток гравця» з Баланс_цін
	loyalty = {}
	talked_today = {}
	for nid in Data.npcs.keys():
		loyalty[nid] = 0.0
	day_of_year = 184
	year = 412
	minutes = 9 * 60.0
	weather = "clear"
	world_flags = {}
	player_pos = Vector3(-7, 0, -2.4)
	player_facing = 0
	player_pos2d = Vector2(-1, -1)
	hotbar_selected = 0
	hotbar = []
	for i in range(HOTBAR_SIZE):
		hotbar.append("")
	containers = {"chest_h0_f0": {"axe": 1, "fishing_rod": 1}}   # старі інструменти вдома
	unlocked = {}

# ---------------- Час ----------------
func _process(delta: float) -> void:
	if not time_running:
		return
	advance_minutes(delta * game_minutes_per_second)

func advance_minutes(m: float) -> void:
	_acc_minutes += m
	while _acc_minutes >= 1.0:
		_acc_minutes -= 1.0
		_tick_minute()

func _tick_minute() -> void:
	var old_hour = int(minutes) / 60
	minutes += 1.0
	if minutes >= 1440.0:
		minutes -= 1440.0
		_next_day()
	var h = int(minutes) / 60
	# потреби тіла (за ігрову хвилину)
	stats["hunger"] = max(0.0, stats["hunger"] - 4.0 / 60.0)
	stats["cleanliness"] = max(0.0, stats["cleanliness"] - 2.0 / 60.0)
	stats["mana"] = min(max_stat("mana"), stats["mana"] + 3.0 / 60.0)
	if stats["hunger"] <= 0.0:
		stats["health"] = max(1.0, stats["health"] - 3.0 / 60.0)
	elif stats["hunger"] > 30.0:
		stats["health"] = min(100.0, stats["health"] + 1.0 / 60.0)
	_weather_timer -= 1.0
	if _weather_timer <= 0.0:
		_roll_weather()
	emit_signal("time_tick")
	if h != old_hour:
		emit_signal("hour_changed", h)
		emit_signal("stats_changed")

func _next_day() -> void:
	var old_season = season()
	day_of_year += 1
	if day_of_year > 360:
		day_of_year = 1
		year += 1
	# гігієна: штраф лояльності (Константи: hygiene_threshold / hygiene_loyalty_penalty)
	if stats["cleanliness"] < float(Data.constant("hygiene_threshold", 30)):
		for nid in loyalty.keys():
			change_loyalty(nid, -float(Data.constant("hygiene_loyalty_penalty", 0.5)), false)
	emit_signal("day_changed", day_of_year)
	if season() != old_season:
		if season() != 3 and weather == "snow":
			set_weather("clear")
		emit_signal("season_changed", season())

func hour() -> int:
	return int(minutes) / 60

func clock_text() -> String:
	return "%02d:%02d" % [int(minutes) / 60, int(minutes) % 60]

func season() -> int:
	return Data.season_of_day(day_of_year)

func season_key() -> String:
	return Data.SEASON_KEYS[season()]

func day_in_season() -> int:
	return (day_of_year - 1) % 90 + 1

func time_of_day_key() -> String:
	var h = hour()
	if h >= 5 and h < 11:
		return "ранок"
	if h >= 11 and h < 17:
		return "день"
	if h >= 17 and h < 22:
		return "вечір"
	return "ніч"

func set_time(h: float) -> void:
	minutes = clamp(h * 60.0, 0.0, 1439.0)
	emit_signal("time_tick")
	emit_signal("hour_changed", hour())

func set_season(s: int) -> void:
	day_of_year = s * 90 + 4
	if s != 3 and weather == "snow":
		weather = "clear"
	if s == 3 and weather == "rain":
		weather = "snow"
	emit_signal("season_changed", s)
	emit_signal("weather_changed", weather)

func _roll_weather() -> void:
	_weather_timer = rng.randf_range(240.0, 600.0)
	var s = season()
	var roll = rng.randf()
	var w = "clear"
	if s == 3:
		w = "snow" if roll < 0.35 else ("fog" if roll < 0.45 else "clear")
	else:
		w = "storm" if roll < 0.06 and s != 0 else ("rain" if roll < 0.22 else ("fog" if roll < 0.30 else ("wind" if roll < 0.40 else "clear")))
	set_weather(w)

func set_weather(w: String) -> void:
	if w == weather:
		return
	weather = w
	emit_signal("weather_changed", w)

func cycle_weather_debug() -> void:
	var i = WEATHERS.find(weather)
	var w: String = WEATHERS[(i + 1) % WEATHERS.size()]
	if w == "snow" and season() != 3:
		w = "clear"
	set_weather(w)

# ---------------- Стати ----------------
func max_stat(key: String) -> float:
	if key == "mana":
		return 40.0 + attributes.get("mind", 5) * 4.0
	return 100.0

func change_stat(key: String, delta: float) -> void:
	stats[key] = clamp(stats.get(key, 0.0) + delta, 0.0, max_stat(key))
	emit_signal("stats_changed")

# ---------------- Інвентар ----------------
func add_item(id: String, count := 1, notify := true) -> void:
	if not Data.items.has(id):
		push_warning("unknown item " + id)
		return
	inventory[id] = inventory.get(id, 0) + count
	if not inventory_order.has(id):
		inventory_order.append(id)
	emit_signal("inventory_changed")
	if notify:
		emit_signal("toast", "%s: %s +%d" % [I18n.t("got"), Data.item_name(id), count], Data.items[id].get("icon", ""))

func remove_item(id: String, count := 1) -> bool:
	if inventory.get(id, 0) < count:
		return false
	inventory[id] -= count
	if inventory[id] <= 0:
		inventory.erase(id)
		inventory_order.erase(id)
		for i in range(hotbar.size()):
			if hotbar[i] == id:
				hotbar[i] = ""
	emit_signal("inventory_changed")
	return true

# ---- скрині (склад)
const CHEST_SLOTS = 24

func container(cid: String) -> Dictionary:
	if not containers.has(cid):
		containers[cid] = {}
	return containers[cid]

func move_to_container(cid: String, id: String, count: int) -> int:
	var c = container(cid)
	if not c.has(id) and c.size() >= CHEST_SLOTS:
		return 0
	var n = min(count, inventory.get(id, 0))
	if n <= 0 or not remove_item(id, n):
		return 0
	c[id] = c.get(id, 0) + n
	emit_signal("inventory_changed")
	return n

func take_from_container(cid: String, id: String, count: int) -> int:
	var c = container(cid)
	var n = min(count, c.get(id, 0))
	if n <= 0:
		return 0
	c[id] -= n
	if c[id] <= 0:
		c.erase(id)
	add_item(id, n, false)
	return n

func is_unlocked(lock_id: String) -> bool:
	return int(unlocked.get(lock_id, -1)) == day_index()

# ---- панель швидкого вибору
func assign_hotbar(slot: int, id: String) -> void:
	if slot < 0 or slot >= HOTBAR_SIZE:
		return
	for i in range(HOTBAR_SIZE):
		if hotbar[i] == id:
			hotbar[i] = ""
	hotbar[slot] = id
	emit_signal("inventory_changed")

func held_item() -> String:
	if hotbar.size() <= hotbar_selected:
		return ""
	var id = hotbar[hotbar_selected]
	return id if inventory.has(id) else ""

func held_weapon() -> String:
	var id = held_item()
	return str(Data.items.get(id, {}).get("weapon", "")) if id != "" else ""

func has_item(id: String, count := 1) -> bool:
	return inventory.get(id, 0) >= count

func carried_weight() -> float:
	var w = 0.0
	for id in inventory.keys():
		w += float(Data.items[id].get("weight", 0.1)) * inventory[id]
	return w

func carry_capacity() -> float:
	return float(Data.constant("carry_base", 20)) + attributes.get("strength", 5) * float(Data.constant("carry_strength", 0.5)) + attributes.get("endurance", 5) * float(Data.constant("carry_endurance", 0.3))

func use_item(id: String) -> bool:
	var it: Dictionary = Data.items.get(id, {})
	if not it.has("food") and not it.has("stamina"):
		return false
	if not remove_item(id, 1):
		return false
	if it.has("food"):
		change_stat("hunger", float(it["food"]))
	if it.has("stamina"):
		change_stat("stamina", float(it["stamina"]))
	emit_signal("toast", "%s: %s" % [I18n.t("ate"), Data.item_name(id)], it.get("icon", ""))
	return true

func add_money(delta: int) -> void:
	money = int(max(0, money + delta))
	emit_signal("money_changed")

# ---------------- Навички (аркуш Формули: skill_gain; Баланс_навичок) ----------------
const SKILL_STAT = {"farming": "endurance", "herbalism": "mind", "mining": "strength", "trading": "charisma",
	"cooking": "mind", "baking": "mind", "persuasion": "charisma"}

func skill_gain_amount(skill_id: String, difficulty := 1.0) -> float:
	var level = float(skills.get(skill_id, 0.0))
	var stat = float(attributes.get(SKILL_STAT.get(skill_id, "mind"), 5))
	var stat_bonus = stat / 25.0      # 5 → 0.2 (припущення з Баланс_навичок)
	var base = 0.02                   # «База приросту за дію»
	return base * (1.0 + stat_bonus) * difficulty / (1.0 + level / 50.0)

func practice(skill_id: String, difficulty := 1.0) -> float:
	if not skills.has(skill_id):
		return 0.0
	var before = float(skills[skill_id])
	var g = skill_gain_amount(skill_id, difficulty)
	skills[skill_id] = min(100.0, before + g)
	emit_signal("skill_changed", skill_id, skills[skill_id])
	if int(skills[skill_id]) > int(before):
		emit_signal("toast", "%s: %s %d!" % [I18n.t("skill_up"), Data.skill_name(skill_id), int(skills[skill_id])], "q_star")
	else:
		emit_signal("toast", "%s: %s +%.2f" % [I18n.t("skill"), Data.skill_name(skill_id), g], "scroll")
	return g

# ---------------- Лояльність ----------------
func change_loyalty(npc_id: String, delta: float, notify := true) -> void:
	var lo = float(Data.constant("loyalty_min", -100))
	var hi = float(Data.constant("loyalty_max", 100))
	loyalty[npc_id] = clamp(loyalty.get(npc_id, 0.0) + delta, lo, hi)
	emit_signal("loyalty_changed", npc_id, loyalty[npc_id])
	if notify:
		var n: Dictionary = Data.npcs.get(npc_id, {})
		var nm: String = n.get("name_en", "") if I18n.lang == "en" else n.get("name", npc_id)
		emit_signal("toast", "%s: %s %s%d" % [I18n.t("loyalty"), nm, "+" if delta >= 0 else "", int(round(delta))], "q_heart")

func day_index() -> int:
	return year * 360 + day_of_year

# ---------------- Ресурси світу ----------------
func node_ready(node_id: String) -> bool:
	var t = int(world_flags.get(node_id, 0))
	return absolute_minute() >= t

func node_harvested(node_id: String, regrow_minutes: int) -> void:
	world_flags[node_id] = absolute_minute() + regrow_minutes

func absolute_minute() -> int:
	return day_index() * 1440 + int(minutes)

# ---------------- Збереження ----------------
func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"profile": profile, "stats": stats, "attributes": attributes, "skills": skills,
		"inventory": inventory, "inventory_order": inventory_order, "money": money,
		"loyalty": loyalty, "talked_today": talked_today,
		"day_of_year": day_of_year, "year": year, "minutes": minutes, "weather": weather,
		"world_flags": world_flags,
		"player_pos": [player_pos.x, player_pos.y, player_pos.z], "player_facing": player_facing,
		"player_pos2d": [player_pos2d.x, player_pos2d.y],
		"hotbar_selected": hotbar_selected, "hotbar": hotbar, "containers": containers, "unlocked": unlocked,
	}

func from_dict(d: Dictionary) -> bool:
	if int(d.get("version", 0)) != SAVE_VERSION:
		return false
	profile = d["profile"]; stats = d["stats"]; attributes = d["attributes"]
	skills = d["skills"]; inventory = {}; inventory_order = []
	for r in Data.canon.get("skills", []):
		if typeof(r) == TYPE_DICTIONARY and not skills.has(str(r.get("id"))):
			skills[str(r.get("id"))] = 0.0
	for k in d.get("inventory_order", []):
		if d["inventory"].has(k):
			inventory[k] = int(d["inventory"][k]); inventory_order.append(k)
	money = int(d["money"]); loyalty = d["loyalty"]; talked_today = d.get("talked_today", {})
	day_of_year = int(d["day_of_year"]); year = int(d["year"]); minutes = float(d["minutes"])
	weather = str(d.get("weather", "clear")); world_flags = d.get("world_flags", {})
	var pp: Array = d.get("player_pos", [0, 0, 0])
	player_pos = Vector3(pp[0], pp[1], pp[2])
	player_facing = int(d.get("player_facing", 0))
	var p2: Array = d.get("player_pos2d", [-1, -1])
	player_pos2d = Vector2(p2[0], p2[1])
	hotbar_selected = int(d.get("hotbar_selected", 0))
	containers = {}
	var cs = d.get("containers", {})
	for cid in cs.keys():
		containers[cid] = {}
		for it in cs[cid].keys():
			containers[cid][it] = int(cs[cid][it])
	unlocked = d.get("unlocked", {})
	hotbar = []
	var hb = d.get("hotbar", [])
	for i in range(HOTBAR_SIZE):
		hotbar.append(str(hb[i]) if i < hb.size() and inventory.has(str(hb[i])) else "")
	return true

func save_game() -> bool:
	var dir = Directory.new()
	dir.make_dir_recursive("user://saves")
	var f = File.new()
	if f.open(SAVE_PATH, File.WRITE) != OK:
		return false
	f.store_string(JSON.print(to_dict(), "  "))
	f.close()
	emit_signal("toast", I18n.t("saved"), "scroll")
	return true

func has_save() -> bool:
	return File.new().file_exists(SAVE_PATH)

func load_game() -> bool:
	var f = File.new()
	if f.open(SAVE_PATH, File.READ) != OK:
		return false
	var res = JSON.parse(f.get_as_text())
	f.close()
	if res.error != OK or typeof(res.result) != TYPE_DICTIONARY:
		return false
	var ok = from_dict(res.result)
	if ok:
		emit_signal("stats_changed"); emit_signal("inventory_changed"); emit_signal("money_changed")
		emit_signal("season_changed", season()); emit_signal("weather_changed", weather); emit_signal("time_tick")
	return ok
