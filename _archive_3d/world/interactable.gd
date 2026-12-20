extends Spatial
# Interactable — точка взаємодії (дерево, грядка, колодязь, NPC, двері, ліжко...).
# Обробку виконує world.gd за полем kind; тут лише дані й видимий стан.

var kind = ""          # apple_tree | garden_bed | herb | rock | well | door_in | door_out | bed | hearth | npc
var node_id = ""       # стабільний id для збереження стану ресурсу
var label_key = ""     # ключ I18n для підказки
var params = {}        # item, count, skill, regrow_minutes, npc_id...
var radius = 1.7
var visual: Spatial     # що ховати, коли ресурс зібрано
var enabled = true

func _ready() -> void:
	add_to_group("interactable")

func is_ready() -> bool:
	if not enabled:
		return false
	if node_id != "" and params.has("regrow_minutes"):
		return Game.node_ready(node_id)
	return true

func prompt() -> String:
	var verb = ""
	match kind:
		"npc":
			verb = I18n.t("talk")
		"apple_tree", "garden_bed", "herb", "rock":
			verb = I18n.t("gather")
		"well":
			verb = I18n.t("draw_water") + " / " + I18n.t("wash")
		"door_in":
			verb = I18n.t("enter_home")
		"door_out":
			verb = I18n.t("exit_home")
		"bed":
			verb = I18n.t("sleep")
		"hearth":
			verb = I18n.t("cook")
		_:
			verb = I18n.t("interact")
	var title = I18n.t(label_key) if label_key != "" else ""
	if kind == "npc":
		var n: Dictionary = Data.npcs.get(params.get("npc_id", ""), {})
		title = n.get("name_en", "") if I18n.lang == "en" else n.get("name", "")
	elif kind == "garden_bed":
		title = Data.item_name(params.get("item", ""))
	if not is_ready() and params.has("regrow_minutes"):
		return "%s — %s" % [title, I18n.t("regrowing")]
	return "%s — %s" % [title, verb] if title != "" else verb

func refresh_visual() -> void:
	if visual and params.has("regrow_minutes"):
		visual.visible = Game.node_ready(node_id)
