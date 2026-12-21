extends Node
# Game — стан гравця і світу, час/сезони/погода, навички, лояльність, збереження.
# Світ (сцена) лише відображає цей стан і викликає методи звідси.

signal gift_revealed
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
const SAVE_VERSION = 2          # 1 → 2: додано розділ "ext" (модулі: суспільство, економіка, квести…); v1 читається з міграцією
const SAVE_BAK = "user://saves/slot1.bak.json"
const SAVE_TMP = "user://saves/slot1.tmp.json"
var savers = {}
var location = "kavasato"       # поточна локація (data/world2d/regions.json)                 # ім'я → вузол із save_state() / load_state(d) / reset_state()
var last_load_error = ""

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
	profile["gift"] = p.get("gift", roll_gift(null))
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
	# TEST: навички магії для перевірки (прибрати перед релізом)
	for m_id in ["magic_fire", "magic_water", "magic_earth", "magic_air", "magic_light", "magic_dark"]:
		skills[m_id] = 10.0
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
	_init_birth()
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
	location = "kavasato"
	for k in savers.keys():
		if is_instance_valid(savers[k]):
			savers[k].reset_state()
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
	var mmax = max_stat("mana")
	stats["mana"] = min(mmax, stats["mana"] + 3.0 / 60.0 * max(1.0, mmax / 60.0))      # більший запас — швидше відновлення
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

# ---------------- Прихований магічний дар ----------------
# 70% без дару, 20% слабкий (1), 8% середній (2), 2% сильний (3). Стихій: 1 (рідко 2), сильний — 2 (рідко 3).
# Гравцю дар НЕ показується: він лише відчувається (сила/ціна заклинань, запас мани), а точно його називає перевірка.
const GIFT_ELEMENTS = ["fire", "water", "earth", "air", "light", "dark"]

func roll_gift(rng) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var r = rng.randf()
	var tier = 0
	if r >= 0.98:
		tier = 3
	elif r >= 0.90:
		tier = 2
	elif r >= 0.70:
		tier = 1
	var n = 0
	if tier > 0:
		n = tier if tier < 3 else 2
		if tier == 1:
			n = 1
		elif tier == 2:
			n = 1 + (1 if rng.randf() < 0.35 else 0)
		else:
			n = 2 + (1 if rng.randf() < 0.25 else 0)
	var pool = GIFT_ELEMENTS.duplicate()
	var els = []
	for i in range(n):
		var k = rng.randi() % pool.size()
		els.append(pool[k])
		pool.remove(k)
	return {"tier": tier, "elements": els, "revealed": false}

# Тиха перевірка схильності (кристал): відкриває дар гравцю, один раз і назавжди.
func reveal_gift() -> void:
	var gf: Dictionary = profile.get("gift", {})
	gf["revealed"] = true
	profile["gift"] = gf
	var sps = get_node_or_null("/root/Spells")
	var els = []
	for e in gf.get("elements", []):
		var nm = str(e)
		if sps != null:
			nm = str(sps.data.get("elements", {}).get(e, {}).get("en" if I18n.lang == "en" else "uk", e))
		els.append(nm)
	if int(gf.get("tier", 0)) == 0:
		emit_signal("toast", I18n.t("gift_none"), "crystal_blue")
	else:
		emit_signal("toast", I18n.t("gift_tier_%d" % int(gf["tier"])) + ": " + PoolStringArray(els).join(", "), "crystal_blue")
	emit_signal("gift_revealed")

func gift_revealed() -> bool:
	return bool(profile.get("gift", {}).get("revealed", false))

func gift_tier() -> int:
	return int(profile.get("gift", {}).get("tier", 0))

func has_affinity(element: String) -> bool:
	return element in profile.get("gift", {}).get("elements", [])

# Множник сили заклинання стихії: з нахилом сильніше, без нього слабше (у дарованого без цієї стихії — найслабше).
func gift_power_mult(element: String) -> float:
	if has_affinity(element):
		return 1.0 + 0.15 * gift_tier()
	return 0.8 if gift_tier() == 0 else 0.75

# Множник ціни мани.
func gift_cost_mult(element: String) -> float:
	if has_affinity(element):
		return 0.9 - 0.05 * gift_tier()
	return 1.25

# ---------------- Вік і життєві етапи ----------------
# День народження — випадковий, але стабільний для імені (зберігається в profile). Рік має 360 днів.
const AGING = {"human": 1.0, "elf": 3.0, "dwarf": 2.0, "beastfolk": 0.9}      # раси старіють по-різному
const ADULT_AGE = 18
const ELDER_AGE = 60.0                                                         # × множник раси

func _init_birth() -> void:
	var age0 = int(profile.get("age", 16))
	var bd = (int(abs(str(profile.get("name", "")).hash())) % 360) + 1
	profile["birth_day"] = bd
	profile["birth_year"] = year - age0 - (1 if bd > day_of_year else 0)

func age_years() -> int:
	if not profile.has("birth_year"):
		_init_birth()
	var a = year - int(profile["birth_year"]) - (1 if day_of_year < int(profile["birth_day"]) else 0)
	return int(max(0, a))

# "child" (до 13) | "teen" (13-17) | "adult" | "elder"
func age_stage() -> String:
	var a = age_years()
	var f = float(AGING.get(str(profile.get("race", "human")), 1.0))
	if a >= ELDER_AGE * f:
		return "elder"
	if a >= ADULT_AGE:
		return "adult"
	if a >= 13:
		return "teen"
	return "child"

# Вплив віку: підлітки вчаться швидше, старші — повільніше й слабші.
func age_learn_mult() -> float:
	match age_stage():
		"teen", "child":
			return 1.15
		"elder":
			return 0.9
	return 1.0

func age_body_mult() -> float:
	return 0.85 if age_stage() == "elder" else 1.0

func _check_birthday() -> void:
	if int(profile.get("birth_day", 0)) != day_of_year:
		return
	var a = age_years()
	emit_signal("toast", I18n.t("age_birthday") % a, "q_star")
	var st = age_stage()
	if st != str(profile.get("stage_seen", "")):
		if profile.has("stage_seen"):
			emit_signal("toast", I18n.t("age_stage_" + st), "")
		profile["stage_seen"] = st
	profile["age"] = a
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
	_check_birthday()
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
		return 40.0 + attributes.get("mind", 5) * 4.0 + magic_total() * MANA_PER_MAGIC + gift_tier() * 8.0
	return 100.0

# Запас мани росте з магічними навичками (шість стихій): сума навичок × MANA_PER_MAGIC.
const MANA_PER_MAGIC = 0.35
const MAGIC_SKILLS = ["magic_fire", "magic_water", "magic_earth", "magic_air", "magic_light", "magic_dark"]

func magic_total() -> float:
	var t = 0.0
	for k in MAGIC_SKILLS:
		t += float(skills.get(k, 0.0))
	return t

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
	return (float(Data.constant("carry_base", 20)) + attributes.get("strength", 5) * float(Data.constant("carry_strength", 0.5)) + attributes.get("endurance", 5) * float(Data.constant("carry_endurance", 0.3))) * age_body_mult()

func use_item(id: String) -> bool:
	var it: Dictionary = Data.items.get(id, {})
	if str(it.get("wear", "")) != "":
		var lk = get_node_or_null("/root/Look")
		return lk != null and lk.toggle_wear(id)
	if it.has("affinity_test"):
		if not remove_item(id, 1):
			return false
		reveal_gift()
		return true
	if it.has("spellbook"):
		var sps = get_node_or_null("/root/Spells")
		return sps != null and sps.read_book(id)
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

# ---------------- Шкода гравцю ----------------
signal player_hurt(amount)
signal player_fainted
var _invuln_until = 0

func damage_player(amount: float) -> bool:
	if amount <= 0.0 or OS.get_ticks_msec() < _invuln_until:
		return false
	var sps = get_node_or_null("/root/Spells")
	if sps != null:
		amount = sps.absorb_damage(amount)
		if amount <= 0.0:
			return false
	_invuln_until = OS.get_ticks_msec() + 1000
	stats["health"] = max(0.0, stats["health"] - amount)
	emit_signal("player_hurt", amount)
	emit_signal("stats_changed")
	if stats["health"] <= 0.0:
		emit_signal("player_fainted")
	return true

func add_money(delta: int) -> void:
	money = int(max(0, money + delta))
	emit_signal("money_changed")

# ---------------- Навички (аркуш Формули: skill_gain; Баланс_навичок) ----------------
const SKILL_STAT = {"farming": "endurance", "herbalism": "mind", "mining": "strength", "trading": "charisma",
	"cooking": "mind", "baking": "mind", "persuasion": "charisma"}

# Благословення (придорожні вівтарі): тимчасово +15% до навчання й відновлення витривалості.
const BLESSING_HOURS = 6

func start_blessing() -> void:
	world_flags["blessing_until"] = absolute_minute() + BLESSING_HOURS * 60

func blessing_active() -> bool:
	return int(world_flags.get("blessing_until", -1)) > absolute_minute()

func blessing_mult() -> float:
	return 1.15 if blessing_active() else 1.0

func skill_gain_amount(skill_id: String, difficulty := 1.0) -> float:
	var level = float(skills.get(skill_id, 0.0))
	var stat = float(attributes.get(SKILL_STAT.get(skill_id, "mind"), 5))
	var stat_bonus = stat / 25.0      # 5 → 0.2 (припущення з Баланс_навичок)
	var base = 0.02                   # «База приросту за дію»
	return base * (1.0 + stat_bonus) * difficulty * age_learn_mult() * blessing_mult() / (1.0 + level / 50.0)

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
		"ext": _ext_state(),
		"location": location,
	}

# ---------------- Модулі, що зберігають свій стан ----------------
func register_saver(name: String, node) -> void:
	savers[name] = node

func _ext_state() -> Dictionary:
	var out = {}
	for k in savers.keys():
		if is_instance_valid(savers[k]):
			out[k] = savers[k].save_state()
	return out

func _ext_load(ext: Dictionary) -> void:
	for k in savers.keys():
		if not is_instance_valid(savers[k]):
			continue
		if ext.has(k) and typeof(ext[k]) == TYPE_DICTIONARY:
			savers[k].load_state(ext[k])
		else:
			savers[k].reset_state()

# Міграція старих збережень: кожен крок піднімає версію на 1.
func migrate(d: Dictionary) -> Dictionary:
	var v = int(d.get("version", 0))
	if v < 1:
		return {}
	if v == 1:
		d["ext"] = {}
		d["version"] = 2
	return d

func from_dict(d: Dictionary) -> bool:
	d = migrate(d)
	if int(d.get("version", 0)) != SAVE_VERSION:
		last_load_error = "version"
		return false
	for key in ["profile", "stats", "attributes", "skills", "inventory", "money", "loyalty", "day_of_year", "year", "minutes"]:
		if not d.has(key):
			last_load_error = "missing:" + key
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
	location = str(d.get("location", "kavasato"))
	_ext_load(d.get("ext", {}))
	return true

# Безпечний запис: тимчасовий файл → перевірка читанням → попереднє збереження стає .bak → заміна.
func save_game() -> bool:
	var dir = Directory.new()
	dir.make_dir_recursive("user://saves")
	var text = JSON.print(to_dict(), "  ")
	var f = File.new()
	if f.open(SAVE_TMP, File.WRITE) != OK:
		emit_signal("toast", I18n.t("save_failed"), "q_exclaim")
		return false
	f.store_string(text)
	f.close()
	if _read_save(SAVE_TMP).empty():
		emit_signal("toast", I18n.t("save_failed"), "q_exclaim")
		return false
	if dir.file_exists(SAVE_PATH):
		if dir.file_exists(SAVE_BAK):
			dir.remove(SAVE_BAK)
		dir.rename(SAVE_PATH, SAVE_BAK)
	if dir.rename(SAVE_TMP, SAVE_PATH) != OK:
		emit_signal("toast", I18n.t("save_failed"), "q_exclaim")
		return false
	emit_signal("toast", I18n.t("saved"), "scroll")
	return true

func _read_save(path: String) -> Dictionary:
	var f = File.new()
	if not f.file_exists(path) or f.open(path, File.READ) != OK:
		return {}
	var res = JSON.parse(f.get_as_text())
	f.close()
	if res.error != OK or typeof(res.result) != TYPE_DICTIONARY:
		return {}
	return res.result

func has_save() -> bool:
	var f = File.new()
	return f.file_exists(SAVE_PATH) or f.file_exists(SAVE_BAK)

# Завантаження: основний файл; якщо він пошкоджений — резервна копія (.bak) з повідомленням.
func load_game() -> bool:
	last_load_error = ""
	var snapshot = to_dict()
	var ok = false
	var used_bak = false
	var d = _read_save(SAVE_PATH)
	if not d.empty():
		ok = from_dict(d)
	if not ok:
		var b = _read_save(SAVE_BAK)
		if not b.empty():
			ok = from_dict(b)
			used_bak = ok
	if not ok:
		if last_load_error == "":
			last_load_error = "corrupt"
		from_dict(snapshot)          # стан гри не змінюється, якщо обидва файли непридатні
		emit_signal("toast", I18n.t("load_failed"), "q_exclaim")
		return false
	if used_bak:
		emit_signal("toast", I18n.t("load_from_backup"), "q_exclaim")
	emit_signal("stats_changed"); emit_signal("inventory_changed"); emit_signal("money_changed")
	emit_signal("season_changed", season()); emit_signal("weather_changed", weather); emit_signal("time_tick")
	return ok
