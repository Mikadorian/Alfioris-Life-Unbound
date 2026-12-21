extends Node2D
# Interactable2D — точка взаємодії у 2D-світі (той самий API, що й 3D interactable.gd).

const Art2D = preload("res://scripts/world2d/art2d.gd")

var kind = ""
var node_id = ""
var label_key = ""
var params = {}
var radius = 44.0
var visual: Sprite          # спрайт, що міняється після збору
var art_ready = ""          # базове ім'я спрайту «є врожай» (без сезону)
var art_empty = ""          # базове ім'я спрайту «зібрано» ("" — сховати)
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
		"altar":
			verb = I18n.t("v_altar")
		"shrine":
			verb = I18n.t("v_pray")
		"well":
			verb = I18n.t("draw_water") + " / " + I18n.t("wash")
		"door_in":
			verb = I18n.t("enter_home")
			if int(params.get("locked", 0)) > 0:
				return "%s — %s" % [I18n.t("door_locked"), I18n.t("pick_lock") % Game.inventory.get("lockpick", 0)]
		"stairs":
			verb = I18n.t("stairs_up") if int(params.get("to_floor", 0)) > int(params.get("floor", 0)) else I18n.t("stairs_down")
		"chest":
			verb = I18n.t("open_chest") if not params.has("furn") or params["furn"].begins_with("chest") or params["furn"].begins_with("trunk") else I18n.t("v_open")
			if int(params.get("locked", 0)) > 0:
				return "%s — %s" % [I18n.t("chest_locked"), I18n.t("pick_lock") % Game.inventory.get("lockpick", 0)]
		"bed_other":
			verb = I18n.t("not_your_bed")
		"door_out":
			verb = I18n.t("exit_home")
		"bed":
			verb = I18n.t("sleep")
		"hearth":
			verb = I18n.t("cook")
		"travel":
			return "%s — %s" % [I18n.t("v_travel"), str(params.get("label", ""))]
		"sit", "read", "drink", "wash", "lamp", "clock", "mirror", "look", "table", "map_table", "craft", "plant", "woodpile", "feast", "warm", "cook_other":
			verb = I18n.t("v_" + kind)
		"kid":
			verb = I18n.t("v_kid")
		_:
			verb = I18n.t("interact")
	var title = I18n.t(label_key) if label_key != "" else ""
	if kind == "npc":
		var n: Dictionary = Data.npcs.get(params.get("npc_id", ""), {})
		title = n.get("name_en", "") if I18n.lang == "en" else n.get("name", "")
	elif kind == "kid":
		title = str(params.get("name", ""))
	elif kind == "garden_bed":
		title = Data.item_name(params.get("item", ""))
	if not is_ready() and params.has("regrow_minutes"):
		return "%s — %s" % [title, I18n.t("regrowing")]
	return "%s — %s" % [title, verb] if title != "" else verb

func refresh_visual() -> void:
	# art_ready / art_empty — шаблони імен спрайтів з "{s}" замість пори року
	if visual == null or not params.has("regrow_minutes"):
		return
	var season = Game.season_key()
	if Game.node_ready(node_id):
		visual.visible = true
		if art_ready != "":
			Art2D.set_sprite(visual, art_ready.replace("{s}", season))
	elif art_empty != "" and Art2D.has(art_empty.replace("{s}", season)):
		visual.visible = true
		Art2D.set_sprite(visual, art_empty.replace("{s}", season))
	else:
		visual.visible = false
