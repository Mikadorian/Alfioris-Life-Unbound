extends Node
# Spells — магічні заклинання: вивчені (зберігаються), вибір, мана, перезарядка, вимоги до навички.
# Дані: data/game/spells.json (30 заклинань, 6 стихій × 5). Ефекти кожного заклинання роблять
# поетапно: spec["impl"] = true лише там, де ефект готовий і перевірений (інакше каст відмовляє,
# мана не витрачається). Сам ефект виконує світ (world2d.spell_effect) за сигналом "cast".

signal changed
signal cast(id, spec, power)
signal learned(id)

var data = {}
var defs = {}                 # id -> spec
var order = []                # id у порядку файлу (стихія, потім номер)
var known = {}                # id -> true (зберігається)
var selected = ""             # id вибраного заклинання (зберігається)
var cd = {}                   # id -> секунд до готовності (не зберігається)

func _ready() -> void:
	var f = File.new()
	if f.open("res://data/game/spells.json", File.READ) == OK:
		var r = JSON.parse(f.get_as_text())
		f.close()
		if r.error == OK:
			data = r.result
	for s in data.get("spells", []):
		defs[str(s["id"])] = s
		order.append(str(s["id"]))
	Game.register_saver("spells", self)

# Вогняний щит тощо: пул поглинання шкоди з таймером. Game.damage_player віддає шкоду сюди.
var shield_hp = 0.0
var shield_time = 0.0
var reduce_frac = 0.0        # повітряний бар'єр: частка шкоди, що гаситься
var reduce_time = 0.0
var skin_frac = 0.0          # кам'яна шкіра: окремий відсоток зменшення фізичної шкоди
var skin_time = 0.0
var ward_frac = 0.0          # щит світанку: зменшення шкоди
var ward_time = 0.0

func add_ward(frac: float, secs: float) -> void:
	ward_frac = clamp(frac, 0.0, 0.8)
	ward_time = secs

func add_skin(frac: float, secs: float) -> void:
	skin_frac = clamp(frac, 0.0, 0.8)
	skin_time = secs

func add_reduction(frac: float, secs: float) -> void:
	reduce_frac = clamp(frac, 0.0, 0.9)
	reduce_time = secs

func add_shield(hp: float, secs: float) -> void:
	shield_hp = hp
	shield_time = secs

# Повертає шкоду, що лишилась після поглинання.
func absorb_damage(amount: float) -> float:
	if reduce_time > 0.0:
		amount *= (1.0 - reduce_frac)
	if skin_time > 0.0:
		amount *= (1.0 - skin_frac)
	if ward_time > 0.0:
		amount *= (1.0 - ward_frac)
	if shield_time <= 0.0 or shield_hp <= 0.0:
		return amount
	var taken = min(shield_hp, amount)
	shield_hp -= taken
	if shield_hp <= 0.0:
		shield_time = 0.0
	return amount - taken

func _process(delta: float) -> void:
	if shield_time > 0.0:
		shield_time = max(0.0, shield_time - delta)
	if reduce_time > 0.0:
		reduce_time = max(0.0, reduce_time - delta)
	if skin_time > 0.0:
		skin_time = max(0.0, skin_time - delta)
	if ward_time > 0.0:
		ward_time = max(0.0, ward_time - delta)
	var any = false
	for k in cd.keys():
		cd[k] = max(0.0, float(cd[k]) - delta)
		if cd[k] <= 0.0:
			cd.erase(k)
		any = true
	if any:
		emit_signal("changed")

# Повертає ману й скидає перезарядку, якщо заклинанню не знайшлося цілі.
func refund(id: String) -> void:
	var s: Dictionary = defs.get(id, {})
	if s.empty():
		return
	Game.change_stat("mana", cost_of(id))
	cd.erase(id)
	emit_signal("changed")

# Прочитати книгу заклинання з інвентаря: вимагає навичку, вивчає, книга зникає (одноразова).
# Вже відоме заклинання — книгу не витрачаємо (її можна продати). Повертає true, якщо книгу прочитано.
func read_book(item_id: String) -> bool:
	var it: Dictionary = Data.items.get(item_id, {})
	var sid = str(it.get("spellbook", ""))
	if sid == "" or not defs.has(sid):
		return false
	if known.has(sid):
		Game.emit_signal("toast", I18n.t("spell_already"), "scroll")
		return false
	var s: Dictionary = defs[sid]
	if skill_level(sid) < float(s.get("skill_req", 0)):
		Game.emit_signal("toast", "%s (%d)" % [I18n.t("spell_skill"), int(s.get("skill_req", 0))], "scroll")
		return false
	if not Game.remove_item(item_id, 1):
		return false
	return learn(sid)

# ---------------- Вивчені ----------------
func has(id: String) -> bool:
	return known.has(id)

func known_list() -> Array:
	var out = []
	for id in order:
		if known.has(id):
			out.append(id)
	return out

# Вивчити заклинання. Повертає false, якщо воно невідоме грі або вже вивчене.
func learn(id: String) -> bool:
	if not defs.has(id) or known.has(id):
		return false
	known[id] = true
	if selected == "":
		selected = id
	emit_signal("learned", id)
	emit_signal("changed")
	return true

func spec(id: String) -> Dictionary:
	return defs.get(id, {})

func name_of(id: String) -> String:
	var s = defs.get(id, {})
	return str(s.get("en" if I18n.lang == "en" else "uk", id))

# ---------------- Вибір ----------------
func selected_id() -> String:
	if selected != "" and known.has(selected):
		return selected
	var l = known_list()
	return str(l[0]) if l.size() > 0 else ""

func cycle(dir: int) -> void:
	var l = known_list()
	if l.size() < 2:
		return
	var i = l.find(selected_id())
	selected = str(l[(i + dir + l.size()) % l.size()])
	emit_signal("changed")

# ---------------- Каст ----------------
# Повертає "" якщо можна, або ключ причини: unknown, not_impl, cooldown, mana, skill.
func check(id: String) -> String:
	if not known.has(id) or not defs.has(id):
		return "unknown"
	var s = defs[id]
	if not bool(s.get("impl", false)):
		return "not_impl"
	if cd.has(id) and float(cd[id]) > 0.0:
		return "cooldown"
	if float(Game.stats.get("mana", 0.0)) < cost_of(id):
		return "mana"
	return ""

func cost_of(id: String) -> float:
	var s = defs.get(id, {})
	return float(s.get("mana", 0)) * Game.gift_cost_mult(str(s.get("element", "")))

func skill_level(id: String) -> float:
	return float(Game.skills.get(str(defs.get(id, {}).get("skill", "")), 0.0))

# Сила: база × множник рідкості × (1 + навичка/100) — та сама логіка, що й у бою (combat.json).
func power_of(id: String) -> float:
	var s = defs.get(id, {})
	var combat_cls = load("res://scripts/systems/combat.gd")      # не preload: автозавантаження ще збирається
	var rm = float(combat_cls.data().get("rarity_mult", {}).get(str(s.get("rarity", "common")), 1.0))
	return float(s.get("power", 0)) * rm * (1.0 + skill_level(id) / 100.0) * Game.gift_power_mult(str(s.get("element", "")))

func cooldown_left(id: String) -> float:
	return float(cd.get(id, 0.0))

func try_cast(id: String) -> String:
	var why = check(id)
	if why != "":
		return why
	var s = defs[id]
	Game.change_stat("mana", -cost_of(id))
	cd[id] = float(s["cooldown"])
	Game.practice(str(s["skill"]), 0.6 + 0.3 * float(s["tier"]))
	emit_signal("cast", id, s, power_of(id))
	emit_signal("changed")
	return ""

# ---------------- Збереження ----------------
func save_state() -> Dictionary:
	return {"known": known.keys(), "selected": selected}

func load_state(d: Dictionary) -> void:
	known = {}
	for id in d.get("known", []):
		if defs.has(str(id)):
			known[str(id)] = true
	selected = str(d.get("selected", ""))
	cd = {}
	emit_signal("changed")

func reset_state() -> void:
	known = {}
	selected = ""
	cd = {}
	emit_signal("changed")
