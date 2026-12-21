extends Node
const Progression = preload("res://scripts/systems/progression.gd")
# Economy — запаси й гаманці торговців, купівля/продаж, сезонність, дефіцит, насичення попиту,
# ліміт підробітку. Дані — data/game/economy.json. Стан зберігається (Game.register_saver).

var E = {}
var stock = {}        # npc -> {item: qty}
var purse = {}        # npc -> монети в торговця
var saturation = {}   # npc -> {item: проданих гравцем нещодавно}
var restocked = {}    # npc -> day index останнього поповнення
var work_day = -1
var work_done = 0

const SEASONS = ["spring", "summer", "autumn", "winter"]

func _ready() -> void:
	var f = File.new()
	if f.open("res://data/game/economy.json", File.READ) == OK:
		var r = JSON.parse(f.get_as_text())
		f.close()
		if r.error == OK:
			E = r.result
	Game.register_saver("economy", self)
	Game.connect("day_changed", self, "_on_day")

func merchants() -> Array:
	var out = []
	for k in Data.npcs.keys():
		if not str(k).begins_with("_") and Data.npcs[k].has("shop"):
			out.append(k)
	return out

func in_season(item: String) -> bool:
	var s = E.get("seasons", {}).get(item, [])
	return s.empty() or s.has(SEASONS[Game.season()])

func base_qty(item: String) -> int:
	var it: Dictionary = Data.items.get(item, {})
	if it.has("tool") or it.has("weapon"):
		return int(E.get("tool_stock", 2))
	if it.has("spellbook"):
		return 1 if it.has("min_tier") else 2
	return int(E.get("base_stock", {}).get(str(it.get("rarity", "common")), 6))

func _ensure(npc: String) -> void:
	if stock.has(npc):
		# нові товари в асортименті (оновлення гри) додаються до старих збережень
		for item in Data.npcs[npc].get("shop", []):
			if not stock[npc].has(item):
				stock[npc][item] = base_qty(item) if in_season(item) else 0
		return
	stock[npc] = {}
	for item in Data.npcs[npc].get("shop", []):
		stock[npc][item] = base_qty(item) if in_season(item) else 0
	purse[npc] = int(E.get("purse", {}).get(npc, E.get("purse", {}).get("default", 180)))
	saturation[npc] = {}
	restocked[npc] = Game.day_index()

# Рідкісні товари (епічні/легендарні книги) продаються лише тому, хто заслужив довіру продавця.
func unlocked_for(npc: String, item: String) -> bool:
	var need = int(Data.items.get(item, {}).get("min_tier", 0))
	return need <= 0 or Society.tier_index(npc) >= need

func qty(npc: String, item: String) -> int:
	_ensure(npc)
	return int(stock[npc].get(item, 0))

func npc_purse(npc: String) -> int:
	_ensure(npc)
	return int(purse[npc])

# ---------------- ціни ----------------
func buy_price(npc: String, item: String) -> int:
	var lo = max(float(Game.loyalty.get(npc, 0.0)), 0.0)
	var p = float(Data.item_price(item, lo))
	if qty(npc, item) <= 1:
		p *= 1.25                    # дефіцит
	p *= 1.0 - Progression.buy_discount()
	return int(max(1, round(p)))

func buys(npc: String, item: String) -> bool:
	if E.get("never_buy", []).has(item) or not Data.items.has(item):
		return false
	var it: Dictionary = Data.items[item]
	for b in E.get("buys", {}).get(npc, []):
		if b == "*" or b == item:
			return true
		if b == "@tool" and it.has("tool"):
			return true
		if b == "@spellbook" and it.has("spellbook"):
			return true
		if b == "@weapon" and it.has("weapon"):
			return true
		if b == "@wear" and it.has("wear"):
			return true
		if b == "@fish" and item.begins_with("fish_"):
			return true
	return false

func demand(npc: String, item: String) -> float:
	_ensure(npc)
	var n = float(saturation[npc].get(item, 0.0))
	var d = 1.0 / (1.0 + n * float(E.get("saturation_step", 0.12)))
	if E.get("buys", {}).get(npc, []).has("*"):
		d *= float(E.get("trader_ratio", 0.7))
	return d

func sell_price(npc: String, item: String) -> int:
	if not buys(npc, item):
		return 0
	var base = float(Data.items[item].get("price", 10))
	var bonus = 1.0 + float(Game.skills.get("trading", 0.0)) * 0.003 + max(0, Society.tier_index(npc) - 2) * 0.04
	if (item.begins_with("fish_") and Society.tip_active("fish_demand")) or (item == "coal" and Society.tip_active("coal_demand")):
		bonus += 0.3
	var p = base * float(E.get("sell_ratio", 0.4)) * demand(npc, item) * bonus
	p = min(p, base * float(E.get("sell_cap", 0.75)))
	return int(max(1, floor(p)))

# ---------------- угоди ----------------
# Повертає "" при успіху або ключ причини відмови (для I18n).
func buy(npc: String, item: String, n := 1) -> String:
	_ensure(npc)
	if not unlocked_for(npc, item):
		return "out_of_stock"
	for i in range(n):
		if qty(npc, item) <= 0:
			return "out_of_stock" if i == 0 else ""
		var p = buy_price(npc, item)
		if Game.money < p:
			return "not_enough_money" if i == 0 else ""
		Game.add_money(-p)
		purse[npc] += p
		stock[npc][item] -= 1
		Game.add_item(item, 1, i == 0)
		Game.practice("trading", 0.6)
	return ""

func sell(npc: String, item: String, n := 1) -> String:
	_ensure(npc)
	if not buys(npc, item):
		return "not_buying"
	for i in range(n):
		if not Game.has_item(item):
			return ""
		var p = sell_price(npc, item)
		if purse[npc] < p:
			return "merchant_poor" if i == 0 else ""
		Game.remove_item(item, 1)
		Game.add_money(p)
		purse[npc] -= p
		saturation[npc][item] = float(saturation[npc].get(item, 0.0)) + 1.0
		if Data.npcs[npc].get("shop", []).has(item):
			stock[npc][item] = qty(npc, item) + 1
		Game.practice("trading", 0.6)
	return ""

# Підробіток: не більше work_per_day годин на день по всьому селу.
func can_work() -> bool:
	if work_day != Game.day_index():
		work_day = Game.day_index()
		work_done = 0
	return work_done < int(E.get("work_per_day", 3))

func work_pay(npc: String, skill_level: float) -> int:
	work_done += 1
	return int(6 + int(skill_level / 10.0) + max(0, Society.tier_index(npc) - 1) * 2)

# ---------------- щоденне ----------------
func _on_day(_d) -> void:
	var rd = int(E.get("restock_days", 3))
	for npc in merchants():
		_ensure(npc)
		purse[npc] = min(int(purse[npc]) + int(E.get("purse_daily", 60)), int(E.get("purse", {}).get(npc, E.get("purse", {}).get("default", 180))) * 2)
		for k in saturation[npc].keys():
			saturation[npc][k] = float(saturation[npc][k]) * float(E.get("saturation_recovery", 0.8))
		if Game.day_index() - int(restocked.get(npc, 0)) >= rd:
			restocked[npc] = Game.day_index()
			for item in Data.npcs[npc].get("shop", []):
				var target = base_qty(item) if in_season(item) else 0
				var q = qty(npc, item)
				if q < target:
					stock[npc][item] = q + int(ceil((target - q) / 2.0))
				elif not in_season(item):
					stock[npc][item] = 0

# ---------------- збереження ----------------
func save_state() -> Dictionary:
	return {"stock": stock, "purse": purse, "saturation": saturation, "restocked": restocked, "work_day": work_day, "work_done": work_done}

func load_state(d: Dictionary) -> void:
	stock = {}
	for k in d.get("stock", {}).keys():
		stock[k] = {}
		for it in d["stock"][k].keys():
			stock[k][it] = int(d["stock"][k][it])
	purse = {}
	for k2 in d.get("purse", {}).keys():
		purse[k2] = int(d["purse"][k2])
	saturation = d.get("saturation", {})
	restocked = d.get("restocked", {})
	work_day = int(d.get("work_day", -1))
	work_done = int(d.get("work_done", 0))

func reset_state() -> void:
	stock = {}
	purse = {}
	saturation = {}
	restocked = {}
	work_day = -1
	work_done = 0
