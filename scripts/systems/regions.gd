extends Reference
# Regions — реєстр локацій (data/world2d/regions.json). Світ бере карту, музику й виходи поточної
# локації звідси; нова локація = новий запис + її карта, без змін у базових системах.

static func data() -> Dictionary:
	var f = File.new()
	if f.open("res://data/world2d/regions.json", File.READ) != OK:
		return {}
	var r = JSON.parse(f.get_as_text())
	f.close()
	return r.result if r.error == OK else {}

static func location(d: Dictionary, id: String) -> Dictionary:
	return d.get("locations", {}).get(id, {})

static func is_open(d: Dictionary, id: String) -> bool:
	var l = location(d, id)
	return str(l.get("map", "")) != "" and File.new().file_exists(str(l["map"]))

static func name_of(d: Dictionary, id: String) -> String:
	var l = location(d, id)
	return str(l.get("en" if I18n.lang == "en" else "uk", id))
