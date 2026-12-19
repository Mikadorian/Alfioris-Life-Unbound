extends Node
# Data — завантажує канонічні таблиці (конвертовані з alfioris_data.xlsx у data/canon/*.json)
# та ігрові таблиці тестової зони (data/game/*.json). Логіка гри лише читає звідси.

const CANON_DIR = "res://data/canon/"
const GAME_DIR = "res://data/game/"

var canon = {}        # sheet_id -> Array of rows (Dictionary) або сирі рядки
var items = {}        # item_id -> Dictionary
var npcs = {}         # npc_id -> Dictionary
var by_id = {}        # sheet_id -> {id: row}
var errors = []

const SEASON_KEYS = ["spring", "summer", "autumn", "winter"]
const SEASON_UK = ["весна", "літо", "осінь", "зима"]

func _ready() -> void:
	load_all()

func load_all() -> void:
	canon.clear(); by_id.clear(); errors.clear()
	var idx = _read_json(CANON_DIR + "_index.json")
	if typeof(idx) != TYPE_DICTIONARY:
		errors.append("canon index missing")
		return
	for sheet in idx.keys():
		var d = _read_json(CANON_DIR + sheet + ".json")
		if typeof(d) != TYPE_DICTIONARY:
			errors.append("bad sheet " + sheet)
			continue
		canon[sheet] = d.get("rows", [])
		if d.get("tabular", false):
			var m = {}
			for r in canon[sheet]:
				if typeof(r) == TYPE_DICTIONARY and r.has("id") and str(r["id"]) != "":
					m[str(r["id"])] = r
			by_id[sheet] = m
	# додаткові навички гри (не з аркуша автора) — DRAFT
	var extra = _read_json(GAME_DIR + "skills_extra.json")
	if typeof(extra) == TYPE_DICTIONARY and canon.has("skills"):
		for r in extra.get("rows", []):
			if not by_id.get("skills", {}).has(str(r["id"])):
				canon["skills"].append(r)
				by_id["skills"][str(r["id"])] = r
	items = _strip_meta(_read_json(GAME_DIR + "items.json"))
	npcs = _strip_meta(_read_json(GAME_DIR + "npcs.json"))

func _strip_meta(d) -> Dictionary:
	var out = {}
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for k in d.keys():
		if not str(k).begins_with("_"):
			out[k] = d[k]
	return out

func _read_json(path: String):
	var f = File.new()
	if f.open(path, File.READ) != OK:
		errors.append("cannot open " + path)
		return null
	var txt = f.get_as_text()
	f.close()
	var res = JSON.parse(txt)
	if res.error != OK:
		errors.append("json error %s: %s" % [path, res.error_string])
		return null
	return res.result

func row(sheet: String, id: String) -> Dictionary:
	return by_id.get(sheet, {}).get(id, {})

func constant(id: String, default_value = 0):
	var r = row("constants", id)
	return r.get("значення", default_value) if not r.empty() else default_value

# ---------- Предмети ----------
func item_name(id: String) -> String:
	var it: Dictionary = items.get(id, {})
	if I18n.lang == "en" and it.has("en"):
		return it["en"]
	var src = str(it.get("source", ""))
	if src != "":
		var r = row(src, id)
		if not r.empty() and r.has("назва"):
			return str(r["назва"])
	return str(it.get("uk", id))

func item_icon(id: String) -> Texture:
	var it: Dictionary = items.get(id, {})
	return load_icon(str(it.get("icon", "q_question")))

func load_icon(name: String) -> Texture:
	var p = "res://assets/ui/icons/%s.png" % name
	if ResourceLoader.exists(p):
		return load(p) as Texture
	return load("res://assets/ui/icons/q_question.png") as Texture

func item_price(id: String, loyalty: float = 0.0) -> int:
	var it: Dictionary = items.get(id, {})
	var base = float(it.get("price", 10))
	# Знижка за репутацію: лінійно від лояльності 0..100, максимум max_rep_discount (Константи)
	var max_disc = float(constant("max_rep_discount", 0.2))
	var disc = clamp(loyalty / 100.0, 0.0, 1.0) * max_disc
	return int(max(1, round(base * (1.0 - disc))))

# ---------- Навички ----------
func skill_name(id: String) -> String:
	var r = row("skills", id)
	if I18n.lang == "en":
		return I18n.t("skill_" + id) if I18n.has("skill_" + id) else id
	return str(r.get("назва", id))

func skill_level_title(level: float) -> String:
	for r in canon.get("skill_levels", []):
		if typeof(r) == TYPE_DICTIONARY and level >= float(r.get("від", 0)) and level <= float(r.get("до", 0)) + 0.999:
			return I18n.t("rank_" + str(r.get("від"))) if I18n.lang == "en" else str(r.get("назва", ""))
	return ""

# ---------- Календар (аркуш Календар: 360 днів, 4 сезони по 90) ----------
func season_of_day(day_of_year: int) -> int:
	return int(clamp((day_of_year - 1) / 90, 0, 3))

func rumors() -> Array:
	for r in canon.get("dialogue_vars", []):
		if typeof(r) == TYPE_DICTIONARY and str(r.get("змінна", "")) == "{rumor}":
			var s = str(r.get("значення", ""))
			s = s.replace("Одне з:", "").strip_edges()
			var out = []
			for p in s.split("|"):
				out.append(p.strip_edges())
			return out
	return []

func names_for(kingdom: String, race_uk: String, gender_uk: String) -> Array:
	var out = []
	for r in canon.get("names", []):
		if typeof(r) == TYPE_DICTIONARY and str(r.get("королівство")) == kingdom and str(r.get("раса")) == race_uk and str(r.get("стать")) == gender_uk:
			out.append(str(r.get("ім'я")))
	return out

# ---------- Перевірка зв'язків між таблицями ----------
func validate() -> Array:
	var problems = []
	for sheet in by_id.keys():
		var seen = {}
		for r in canon[sheet]:
			if typeof(r) == TYPE_DICTIONARY and r.has("id"):
				var id = str(r["id"])
				if id == "":
					continue
				if seen.has(id):
					problems.append("duplicate id %s in %s" % [id, sheet])
				seen[id] = true
	for r in canon.get("recipes", []):
		for ing in str(r.get("інгредієнти", "")).split(","):
			ing = ing.strip_edges()
			if ing != "" and row("ingredients", ing).empty():
				problems.append("recipe %s: unknown ingredient %s" % [r.get("id"), ing])
		var eq = str(r.get("обладнання", ""))
		if eq != "" and row("equipment", eq).empty():
			problems.append("recipe %s: unknown equipment %s" % [r.get("id"), eq])
		if row("skills", str(r.get("навичка", ""))).empty():
			problems.append("recipe %s: unknown skill %s" % [r.get("id"), r.get("навичка")])
	for id in items.keys():
		var src = str(items[id].get("source", ""))
		if src != "" and row(src, id).empty():
			problems.append("item %s not found in sheet %s" % [id, src])
		var icon = "res://assets/ui/icons/%s.png" % items[id].get("icon", "")
		if not ResourceLoader.exists(icon):
			problems.append("item %s: missing icon %s" % [id, icon])
	for nid in npcs.keys():
		for it in npcs[nid].get("shop", []):
			if not items.has(it):
				problems.append("npc %s sells unknown item %s" % [nid, it])
		if row("professions", str(npcs[nid].get("profession", ""))).empty():
			problems.append("npc %s: unknown profession" % nid)
	return problems

func _exit_tree() -> void:
	# кеш шрифтів/теми живе в Engine meta — звільняємо до зупинки серверів
	if Engine.has_meta("ui_cache"):
		Engine.set_meta("ui_cache", null)
