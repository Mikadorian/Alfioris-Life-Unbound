extends Reference
# Progression — відчутні переваги рівнів навичок (data/game/perks.json). Статичні функції.

static func data() -> Dictionary:
	var f = File.new()
	if f.open("res://data/game/perks.json", File.READ) != OK:
		return {}
	var r = JSON.parse(f.get_as_text())
	f.close()
	return r.result if r.error == OK else {}

static func lvl(skill: String) -> float:
	return float(Game.skills.get(skill, 0.0))

static func fish_allowed(fish: String, d: Dictionary) -> bool:
	return lvl("fishing") >= float(d.get("fish_min_level", {}).get(fish, 0))

static func farming_bonus() -> int:
	return 2 if lvl("farming") >= 40 else (1 if lvl("farming") >= 15 else 0)

static func mining_bonus() -> int:
	return 1 if lvl("mining") >= 20 else 0

static func coal_chance() -> float:
	return 0.18 + (0.12 if lvl("mining") >= 30 else 0.0)

static func double_portion(skill: String) -> float:
	var v = lvl(skill)
	return 0.5 if v >= 50 else (0.25 if v >= 20 else 0.0)

static func buy_discount() -> float:
	var v = lvl("trading")
	return 0.10 if v >= 60 else (0.05 if v >= 30 else 0.0)

static func affinity_mult() -> float:
	var v = lvl("persuasion")
	return 1.2 if v >= 50 else (1.1 if v >= 25 else 1.0)

static func weapon_skill(weapon: String, d: Dictionary) -> String:
	return str(d.get("weapon_skill", {}).get(weapon, "fists"))

static func damage_mult(weapon: String, d: Dictionary) -> float:
	return 1.0 + lvl(weapon_skill(weapon, d)) / 100.0

# Рядки для вікна навичок: [рівень, текст, відкрито?]
static func perk_lines(skill: String, d: Dictionary) -> Array:
	var out = []
	for p in d.get("perks", {}).get(skill, []):
		out.append([int(p[0]), str(p[2] if I18n.lang == "en" else p[1]), lvl(skill) >= float(p[0])])
	return out
