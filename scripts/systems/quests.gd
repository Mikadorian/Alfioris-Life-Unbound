extends Node
# Quests — завдання жителів: прийняти / відмовитися, цілі й підцілі, прогрес від подій гри,
# нагороди, провал за терміном, щоденні доручення. Дані — data/game/quests.json. Стан зберігається.

signal changed

var Q = {}
var defs = {}            # id -> def (і звичайні, і щоденні)
var state = {}           # id -> {status: active|done|failed, day, prog: [числа], talked: []}
var declined = {}        # id -> day (не пропонувати ще раз цього ж дня)
var daily_done = {}      # id -> day

func _ready() -> void:
	var f = File.new()
	if f.open("res://data/game/quests.json", File.READ) == OK:
		var r = JSON.parse(f.get_as_text())
		f.close()
		if r.error == OK:
			Q = r.result
	for q in Q.get("quests", []):
		defs[q["id"]] = q
	for d in Q.get("daily", []):
		d["type"] = "daily"
		defs[d["id"]] = d
	Game.register_saver("quests", self)
	Game.connect("day_changed", self, "_on_day")

func t(q: Dictionary, key: String) -> String:
	if I18n.lang == "en" and q.has(key + "_en"):
		return str(q[key + "_en"])
	return str(q.get(key, ""))

func is_active(id: String) -> bool:
	return state.has(id) and state[id]["status"] == "active"

func is_done(id: String) -> bool:
	return state.has(id) and state[id]["status"] == "done"

func active_ids() -> Array:
	var out = []
	for id in state.keys():
		if state[id]["status"] == "active":
			out.append(id)
	return out

# ---------------- доступність ----------------
func _req_ok(q: Dictionary) -> bool:
	var r = q.get("req", {})
	if r.has("tier") and Society.tier_index(str(q["giver"])) < int(r["tier"]):
		return false
	if r.has("quest") and not is_done(str(r["quest"])):
		return false
	return true

func todays_daily(npc: String) -> String:
	var mine = []
	for d in Q.get("daily", []):
		if d["giver"] == npc:
			mine.append(d["id"])
	if mine.empty():
		return ""
	return str(mine[int(abs(hash(npc + str(Game.day_index())))) % mine.size()])

func available_for(npc: String) -> Array:
	var out = []
	for q in Q.get("quests", []):
		if q["giver"] == npc and not state.has(q["id"]) and not q.get("auto", false) and _req_ok(q) \
				and int(declined.get(q["id"], -1)) != Game.day_index():
			out.append(q["id"])
	var did = todays_daily(npc)
	if did != "" and not is_active(did) and int(daily_done.get(did, -1)) != Game.day_index() \
			and int(declined.get(did, -1)) != Game.day_index() and Society.tier_index(npc) >= 1 and out.empty():
		out.append(did)
	return out

func active_for(npc: String) -> Array:
	var out = []
	for id in active_ids():
		if defs[id]["giver"] == npc:
			out.append(id)
	return out

# ---------------- прийняти / відмовитися / провалити ----------------
func accept(id: String) -> bool:
	if not defs.has(id) or is_active(id):
		return false
	var q = defs[id]
	var prog = []
	for g in q["goals"]:
		prog.append(0)
	state[id] = {"status": "active", "day": Game.day_index(), "prog": prog, "talked": []}
	for it in q.get("start_items", {}).keys():
		Game.add_item(it, int(q["start_items"][it]))
	Game.emit_signal("toast", "%s: %s" % [I18n.t("quest_new"), t(q, "title")], "scroll")
	emit_signal("changed")
	return true

func decline(id: String) -> void:
	declined[id] = Game.day_index()

func abandon(id: String) -> void:
	if not is_active(id):
		return
	_fail(id)

func _fail(id: String) -> void:
	var q = defs[id]
	if q.get("type", "") == "daily":
		state.erase(id)
	else:
		state[id]["status"] = "failed"
	Society.deed("quest_failed", str(q["giver"]), str(q["giver"]))
	Game.emit_signal("toast", "%s: %s" % [I18n.t("quest_failed"), t(q, "title")], "q_exclaim")
	emit_signal("changed")

# ---------------- цілі ----------------
func _count_item(item: String) -> int:
	if item == "@fish":
		var n = 0
		for k in Game.inventory.keys():
			if str(k).begins_with("fish_"):
				n += int(Game.inventory[k])
		return n
	return int(Game.inventory.get(item, 0))

func goal_progress(id: String, gi: int) -> int:
	var g = defs[id]["goals"][gi]
	match str(g["type"]):
		"deliver":
			return int(min(_count_item(str(g["item"])), int(g["n"])))
		"talk":
			return int(min(state[id]["talked"].size(), int(g["n"])))
		_:
			return int(min(int(state[id]["prog"][gi]), int(g.get("n", 1))))

func goal_done(id: String, gi: int) -> bool:
	return goal_progress(id, gi) >= int(defs[id]["goals"][gi].get("n", 1))

func ready(id: String) -> bool:
	if not is_active(id):
		return false
	for gi in range(defs[id]["goals"].size()):
		if not goal_done(id, gi):
			return false
	return true

func goal_text(id: String, gi: int) -> String:
	var g = defs[id]["goals"][gi]
	return "%s %d/%d" % [t(g, "text"), goal_progress(id, gi), int(g.get("n", 1))]

# Події гри: craft(item, n), catch(item), chop, mine, hit(creature), visit(spot), talk(npc), gift(npc, item)
func notify(event: String, a = "", b = 1) -> void:
	var touched = false
	for id in active_ids():
		var q = defs[id]
		for gi in range(q["goals"].size()):
			var g = q["goals"][gi]
			var gt = str(g["type"])
			if gt == event and (event == "catch" or event == "chop" or event == "mine") :
				state[id]["prog"][gi] = int(state[id]["prog"][gi]) + int(b)
				touched = true
			elif gt == "craft" and event == "craft" and str(g["item"]) == str(a):
				state[id]["prog"][gi] = int(state[id]["prog"][gi]) + int(b)
				touched = true
			elif gt == "hit" and event == "hit" and str(g["creature"]) == str(a):
				state[id]["prog"][gi] = int(state[id]["prog"][gi]) + 1
				touched = true
			elif gt == "visit" and event == "visit" and str(g["spot"]) == str(a) and int(state[id]["prog"][gi]) == 0:
				state[id]["prog"][gi] = 1
				touched = true
			elif gt == "talk" and event == "talk" and not state[id]["talked"].has(a) and str(a) != str(q["giver"]):
				state[id]["talked"].append(a)
				touched = true
			elif gt == "give_to" and event == "talk" and str(g["npc"]) == str(a) and int(state[id]["prog"][gi]) < int(g["n"]):
				if Game.remove_item(str(g["item"]), int(g["n"])):
					state[id]["prog"][gi] = int(g["n"])
					touched = true
	if touched:
		for id2 in active_ids():
			if ready(id2):
				Game.emit_signal("toast", "%s: %s" % [I18n.t("quest_ready"), t(defs[id2], "title")], "q_star")
		emit_signal("changed")

# Чи є у відкритих завданнях ціль «прийти в точку» — для мітки на карті.
func visit_targets() -> Array:
	var out = []
	for id in active_ids():
		var q = defs[id]
		for gi in range(q["goals"].size()):
			var g = q["goals"][gi]
			if str(g["type"]) == "visit" and int(state[id]["prog"][gi]) == 0:
				out.append(str(g["spot"]))
	return out

func give_targets() -> Array:
	var out = []
	for id in active_ids():
		for gi in range(defs[id]["goals"].size()):
			var g = defs[id]["goals"][gi]
			if str(g["type"]) == "give_to" and not goal_done(id, gi):
				out.append(str(g["npc"]))
	return out

# ---------------- здати ----------------
func turn_in(id: String) -> bool:
	if not ready(id):
		return false
	var q = defs[id]
	for g in q["goals"]:
		if str(g["type"]) == "deliver":
			var need = int(g["n"])
			if str(g["item"]) == "@fish":
				for k in Game.inventory_order.duplicate():
					if need <= 0:
						break
					if str(k).begins_with("fish_"):
						var take = int(min(need, Game.inventory.get(k, 0)))
						Game.remove_item(k, take)
						need -= take
			else:
				Game.remove_item(str(g["item"]), need)
	var rw = q.get("reward", {})
	Game.add_money(int(rw.get("money", 0)))
	for it in rw.get("items", {}).keys():
		Game.add_item(it, int(rw["items"][it]))
	for n in rw.get("loyalty", {}).keys():
		Game.change_loyalty(n, float(rw["loyalty"][n]))
	for sk in rw.get("skill", {}).keys():
		Game.practice(sk, float(rw["skill"][sk]) * 2.0)
	if rw.has("recipe"):
		Game.world_flags["recipe_" + str(rw["recipe"])] = 1
	Society.deed("quest_done", str(q["giver"]), str(q["giver"]))
	if q.get("type", "") == "daily":
		daily_done[id] = Game.day_index()
		state.erase(id)
	else:
		state[id]["status"] = "done"
	Game.emit_signal("toast", "%s: %s (+%d)" % [I18n.t("quest_done"), t(q, "title"), int(rw.get("money", 0))], "q_star")
	emit_signal("changed")
	return true

# ---------------- день ----------------
func _on_day(_d) -> void:
	for id in active_ids():
		var q = defs[id]
		if q.get("type", "") == "daily" and Game.day_index() > int(state[id]["day"]):
			state.erase(id)              # щоденне доручення згоряє без штрафу
			continue
		if q.has("deadline") and Game.day_index() - int(state[id]["day"]) >= int(q["deadline"]):
			_fail(id)
	emit_signal("changed")

func tracker_lines() -> Array:
	var out = []
	for id in active_ids():
		var q = defs[id]
		var lines = [t(q, "title")]
		for gi in range(q["goals"].size()):
			lines.append(("+ " if goal_done(id, gi) else "• ") + goal_text(id, gi))
		if ready(id):
			lines.append(I18n.t("quest_return") % Data.npcs.get(q["giver"], {}).get("name", q["giver"]))
		out.append(lines)
	return out

# ---------------- збереження ----------------
func save_state() -> Dictionary:
	return {"state": state, "declined": declined, "daily_done": daily_done}

func load_state(d: Dictionary) -> void:
	state = {}
	var s = d.get("state", {})
	for k in s.keys():
		if defs.has(k):
			state[k] = s[k]
	declined = d.get("declined", {})
	daily_done = d.get("daily_done", {})
	emit_signal("changed")

func reset_state() -> void:
	state = {}
	declined = {}
	daily_done = {}
	for q in Q.get("quests", []):
		if q.get("auto", false):
			var prog = []
			for g in q["goals"]:
				prog.append(0)
			state[q["id"]] = {"status": "active", "day": Game.day_index(), "prog": prog, "talked": []}
	emit_signal("changed")
