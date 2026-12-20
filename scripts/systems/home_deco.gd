extends Node
# HomeDeco — розстановка меблів у домі героя (перший поверх), яку гравець змінив сам (режим облаштування, B).
# layout = null — дім як у interiors.json; інакше — повний список предметів (як e.props в interiors.json).
# Меблі, прибрані з дому, лежать в інвентарі як предмети fn_<база> (data/game/items.json, поле "furniture").

var layout = null
var next_id = 0

func _ready() -> void:
	Game.register_saver("home_deco", self)

func save_state() -> Dictionary:
	return {"layout": layout, "next": next_id}

func load_state(d: Dictionary) -> void:
	layout = d.get("layout", null)
	if layout != null and typeof(layout) != TYPE_ARRAY:
		layout = null
	next_id = int(d.get("next", 0))

func reset_state() -> void:
	layout = null
	next_id = 0

func new_id() -> String:
	next_id += 1
	return "deco_h0_%d" % next_id

# Предмет-меблі для спрайта: fn_<база>, якщо такий є в items.json.
func item_for_sprite(sprite: String, base: String) -> String:
	var b = base if base != "" else sprite.substr(2)
	if b.ends_with("_f"):
		b = b.substr(0, b.length() - 2)
	var id = "fn_" + b
	return id if Data.items.has(id) else ""

# Вигляди предмета: [[спрайт, flip], ...]
func views(item: String) -> Array:
	return Data.items.get(item, {}).get("furniture", [])
