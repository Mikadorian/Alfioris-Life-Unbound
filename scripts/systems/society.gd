extends Node
const Progression = preload("res://scripts/systems/progression.gd")
# Society — жителі як особистості: профілі, рівні стосунків, довіра, пам'ять про вчинки гравця,
# подарунки за смаками, чутки (правдиві й перекручені), поради про ресурси.
# Дані — data/game/npc_profiles.json. Стан зберігається через Game.register_saver("society", …).

signal rumor_spread(npc_id, text)
signal memory_added(npc_id, kind)

var P = {}                 # профілі з JSON
var trust = {}             # npc_id -> -100..100 (окремо від симпатії/лояльності)
var memory = {}            # npc_id -> [{kind, day, note}] (останні 12)
var rumors = []            # [{kind, owner, true, day, known: [npc_id…]}]
var gifts_today = {}       # npc_id -> day index
var tip_today = {}         # effect -> day index (поради діють один день)

const MEMORY_MAX = 12
const RUMOR_DAYS = 10

func _ready() -> void:
	var f = File.new()
	if f.open("res://data/game/npc_profiles.json", File.READ) == OK:
		var r = JSON.parse(f.get_as_text())
		f.close()
		if r.error == OK:
			P = r.result
	Game.register_saver("society", self)
	if not Game.is_connected("day_changed", self, "_on_day"):
		Game.connect("day_changed", self, "_on_day")

func profile(npc_id: String) -> Dictionary:
	return P.get("npcs", {}).get(npc_id, {})

# ---------------- імена й рівні стосунків ----------------
func full_name(npc_id: String) -> String:
	var d: Dictionary = Data.npcs.get(npc_id, {})
	var pr = profile(npc_id)
	if I18n.lang == "en":
		return ("%s %s" % [d.get("name_en", npc_id), pr.get("epithet_en", "")]).strip_edges()
	return ("%s %s" % [d.get("name", npc_id), pr.get("epithet", "")]).strip_edges()

func affinity(npc_id: String) -> float:
	return float(Game.loyalty.get(npc_id, 0.0))

func tier(npc_id: String) -> Dictionary:
	var a = affinity(npc_id)
	var best = {}
	for t in P.get("tiers", []):
		if a >= float(t["min"]):
			best = t
	# недовіра не пускає вище «Знайомого»
	if float(trust.get(npc_id, 0.0)) < -30.0 and best.get("id", "") in ["friend", "close_friend", "confidant"]:
		for t in P.get("tiers", []):
			if t["id"] == "acquaintance":
				best = t
	return best

func tier_id(npc_id: String) -> String:
	return str(tier(npc_id).get("id", "stranger"))

func tier_name(npc_id: String) -> String:
	var t = tier(npc_id)
	return str(t.get("en" if I18n.lang == "en" else "uk", ""))

func tier_index(npc_id: String) -> int:
	var ids = ["hostile", "stranger", "acquaintance", "friend", "close_friend", "confidant"]
	return ids.find(tier_id(npc_id))

# ---------------- пам'ять і довіра ----------------
func remember(npc_id: String, kind: String, note := "") -> void:
	if not memory.has(npc_id):
		memory[npc_id] = []
	memory[npc_id].append({"kind": kind, "day": Game.day_index(), "note": note})
	while memory[npc_id].size() > MEMORY_MAX:
		memory[npc_id].pop_front()
	emit_signal("memory_added", npc_id, kind)

func remembers(npc_id: String, kind: String, within_days := 9999) -> bool:
	for m in memory.get(npc_id, []):
		if m["kind"] == kind and Game.day_index() - int(m["day"]) <= within_days:
			return true
	return false

func change_trust(npc_id: String, delta: float) -> void:
	trust[npc_id] = clamp(float(trust.get(npc_id, 0.0)) + delta, -100.0, 100.0)

# Вчинок гравця, який хтось бачив. Свідок пам'ятає, втрачає довіру; народжується чутка.
const DEED = {
	"theft": {"trust": -15.0, "loyalty": -8.0, "rumor": true},
	"lockpick": {"trust": -8.0, "loyalty": -6.0, "rumor": true},
	"attack": {"trust": -25.0, "loyalty": -15.0, "rumor": true},
	"help": {"trust": 4.0, "loyalty": 0.0, "rumor": true},
	"gift_loved": {"trust": 3.0, "loyalty": 0.0, "rumor": true},
	"quest_done": {"trust": 8.0, "loyalty": 0.0, "rumor": true},
	"quest_failed": {"trust": -10.0, "loyalty": -4.0, "rumor": false},
	"promise_kept": {"trust": 6.0, "loyalty": 2.0, "rumor": false},
}

func deed(kind: String, witness: String, owner := "") -> void:
	if witness == "":
		return
	var d = DEED.get(kind, {})
	change_trust(witness, float(d.get("trust", 0.0)))
	if float(d.get("loyalty", 0.0)) != 0.0:
		Game.change_loyalty(witness, float(d.get("loyalty", 0.0)))
	remember(witness, kind, owner)
	if d.get("rumor", false):
		var rk = {"gift_loved": "gift", "quest_done": "quest"}.get(kind, kind)
		rumors.append({"kind": rk, "owner": owner if owner != "" else witness, "day": Game.day_index(),
			"twisted": Game.rng.randf() < 0.35, "known": [witness]})

# ---------------- подарунки ----------------
func gift_reaction(npc_id: String, item: String) -> String:
	var pr = profile(npc_id)
	if pr.get("loved", []).has(item):
		return "loved"
	if pr.get("liked", []).has(item):
		return "liked"
	if pr.get("disliked", []).has(item):
		return "disliked"
	return "neutral"

func can_gift_today(npc_id: String) -> bool:
	return int(gifts_today.get(npc_id, -1)) != Game.day_index()

# Повертає реакцію; зміна симпатії за смаками, раз на день.
func give_gift(npc_id: String, item: String) -> String:
	var r = gift_reaction(npc_id, item)
	gifts_today[npc_id] = Game.day_index()
	var ge = float(P.get("gift_effect", {}).get(r, 2))
	Game.change_loyalty(npc_id, ge * (Progression.affinity_mult() if ge > 0 else 1.0))
	if r == "loved":
		deed("gift_loved", npc_id, npc_id)
	else:
		remember(npc_id, "gift_" + r, item)
	return r

# ---------------- чутки ----------------
func _player_name() -> String:
	return str(Game.profile.get("name", "Ейра"))

const MASC = {"поцупила": "поцупив", "обчистила": "обчистив", "длубалася": "длубався", "злодійка": "злодій",
	"вдарила": "вдарив", "напала": "напав", "допомогла": "допоміг", "працювала": "працював",
	"подарувала": "подарував", "задарувала": "задарував", "виконала": "виконав", "на неї": "на нього"}

func rumor_text(r: Dictionary) -> String:
	var tpl = P.get("rumor_templates", {}).get(r["kind"], {})
	var t = str(tpl.get("twisted" if r.get("twisted", false) else "true", ""))
	if str(Game.profile.get("gender", "f")) == "m":
		for k in MASC.keys():
			t = t.replace(k, MASC[k])
	var owner = str(r.get("owner", ""))
	var on = str(Data.npcs.get(owner, {}).get("name", owner))
	return t.replace("{player}", _player_name()).replace("{owner}", on)

# Що цей житель розповість, коли спитаєш «Що нового?»
func rumor_for(npc_id: String) -> Dictionary:
	for r in rumors:
		if r["known"].has(npc_id):
			return {"text": rumor_text(r), "kind": r["kind"]}
	# порада про місце / ресурс: раз на день, одна на жителя
	var tips: Array = P.get("tips", [])
	if tips.size() > 0:
		var i = int(abs(hash(npc_id + str(Game.day_index())))) % tips.size()
		var tp: Dictionary = tips[i]
		tip_today[str(tp["effect"])] = Game.day_index()
		return {"text": str(tp["en"] if I18n.lang == "en" else tp["text"]), "kind": "tip"}
	return {}

func tip_active(effect: String) -> bool:
	return int(tip_today.get(effect, -1)) == Game.day_index()

func _on_day(_d) -> void:
	# чутки поширюються зв'язками між жителями; старі забуваються
	for r in rumors:
		var add = []
		for k in r["known"]:
			for other in profile(k).get("relations", {}).keys():
				if not r["known"].has(other) and not add.has(other) and Game.rng.randf() < 0.6:
					add.append(other)
		for o in add:
			r["known"].append(o)
			# почуте впливає на думку, але слабше, ніж побачене
			var d = DEED.get({"gift": "gift_loved", "quest": "quest_done"}.get(r["kind"], r["kind"]), {})
			change_trust(o, float(d.get("trust", 0.0)) * 0.3)
			emit_signal("rumor_spread", o, rumor_text(r))
	var keep = []
	for r2 in rumors:
		if Game.day_index() - int(r2["day"]) <= RUMOR_DAYS:
			keep.append(r2)
	rumors = keep
	# довіра повільно повертається до нуля
	for k2 in trust.keys():
		trust[k2] = float(trust[k2]) * 0.97

# ---------------- репліки ----------------
func greeting(npc_id: String) -> String:
	var g = P.get("greet_en" if I18n.lang == "en" else "greet", {}).get(tier_id(npc_id), [])
	if g.empty():
		return ""
	return str(g[Game.rng.randi() % g.size()]).replace("{name}", _player_name())

var _last_line = ""

func chatter_line(a: String, b: String) -> String:
	var rel = str(profile(a).get("relations", {}).get(b, "neutral"))
	var lines = P.get("chatter_en" if I18n.lang == "en" else "chatter", {}).get(rel, [])
	if lines.empty():
		return ""
	var l = str(lines[Game.rng.randi() % lines.size()])
	if l == _last_line and lines.size() > 1:
		l = str(lines[(lines.find(l) + 1) % lines.size()])
	_last_line = l
	return l

func relation_label(a: String, b: String) -> String:
	var rel = str(profile(a).get("relations", {}).get(b, ""))
	var n = P.get("relation_names", {}).get(rel, [])
	return str(n[1] if I18n.lang == "en" else n[0]) if n.size() == 2 else ""

func about(npc_id: String) -> String:
	var pr = profile(npc_id)
	var lines = []
	lines.append("%s, %d %s." % [full_name(npc_id), int(pr.get("age", 30)), "years" if I18n.lang == "en" else "років"])
	if tier_index(npc_id) >= 2:
		lines.append(str(pr.get("bio", "")))
	if tier_index(npc_id) >= 3:
		lines.append(str(pr.get("habits", "")))
		lines.append(str(pr.get("needs", "")))
	return PoolStringArray(lines).join(" ")

# ---------------- збереження ----------------
func save_state() -> Dictionary:
	return {"trust": trust, "memory": memory, "rumors": rumors, "gifts_today": gifts_today, "tip_today": tip_today}

func load_state(d: Dictionary) -> void:
	trust = d.get("trust", {})
	memory = d.get("memory", {})
	rumors = d.get("rumors", [])
	gifts_today = d.get("gifts_today", {})
	tip_today = d.get("tip_today", {})

func reset_state() -> void:
	trust = {}
	memory = {}
	rumors = []
	gifts_today = {}
	tip_today = {}
