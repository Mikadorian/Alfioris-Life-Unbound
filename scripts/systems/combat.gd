extends Reference
# Combat — характеристики зброї й формула шкоди з канону (data/game/combat.json).

static func data() -> Dictionary:
	var f = File.new()
	if f.open("res://data/game/combat.json", File.READ) != OK:
		return {}
	var r = JSON.parse(f.get_as_text())
	f.close()
	return r.result if r.error == OK else {}

static func weapon(d: Dictionary, wtype: String) -> Dictionary:
	var ws = d.get("weapons", {})
	return ws.get(wtype, ws.get("", {}))

# База × рідкість × (1 + навичка/100) × (1 + стат×10/100) − захист, мінімум 1.
static func damage(d: Dictionary, item: String, wtype: String, skill_level: float, defense: float) -> float:
	var w = weapon(d, wtype)
	var rar = str(Data.items.get(item, {}).get("rarity", "common")) if item != "" else "common"
	var rm = float(d.get("rarity_mult", {}).get(rar, 1.0))
	var stat = float(Game.attributes.get(str(w.get("stat", "strength")), 5)) * 10.0
	var dmg = float(w.get("base", 4)) * rm * (1.0 + skill_level / 100.0) * (1.0 + stat / 100.0) - defense
	return max(1.0, dmg)
