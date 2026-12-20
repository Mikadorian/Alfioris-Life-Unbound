extends Node2D
const Art2D = preload("res://scripts/world2d/art2d.gd")
# BuildMode — облаштування дому (B, лише в домі героя, перший поверх).
# ЛКМ по предмету — взяти; ЛКМ — поставити; R / коліщатко — повернути (рівний, збоку, навскіс…);
# ПКМ або Delete — сховати в торбу (предмет fn_<база>); предмет з торби — клік по іконці в панелі.
# Перевірка місця: усередині підлоги, не на інших меблях, стовпах, дверях і сходах, і до дверей,
# сходів та всіх меблів можна дійти. Зміни зберігаються (HomeDeco.layout).

var world
var active = false
var room = null           # interior-запис дому (перший поверх)
var held = null           # {"pr": {...}, "views": [...], "vi": int, "from": rec або null, "item": id або ""}
var ghost: Sprite
var ok = false
var _last_key = ""
const GRID = 4.0

func setup(w) -> void:
	world = w
	ghost = Sprite.new()
	ghost.centered = false
	ghost.z_index = 50
	ghost.visible = false
	add_child(ghost)

func can_enter() -> bool:
	var it = world.cur_int
	return world.in_interior and it != null and str(it["e"].get("role", "")) == "home" and int(it["floor"]) == 0

func toggle() -> void:
	if active:
		exit()
	elif can_enter():
		enter()
	else:
		world.hud.show_toast(I18n.t("build_only_home"), "q_exclaim")

func enter() -> void:
	active = true
	room = world.cur_int
	world.player.input_enabled = false
	world.hud.show_build(true)
	world.hud.show_toast(I18n.t("build_on"), "hammer_iron")

func exit() -> void:
	if held != null:
		_cancel()
	active = false
	ghost.visible = false
	world.player.input_enabled = true
	world.hud.show_build(false)
	world.hud.show_toast(I18n.t("build_off"), "")

# ---------------------------------------------------------------- дані
func origin() -> Vector2:
	return room["rect"].position

func furn(sprite: String) -> Dictionary:
	return world.furniture_meta().get(sprite, {})

func _pr_from_view(view: Array, pos: Vector2, base_pr = null) -> Dictionary:
	var sp = str(view[0])
	var fm = furn(sp)
	var pr = {} if base_pr == null else base_pr.duplicate(true)
	pr["sprite"] = sp
	pr["flip"] = bool(view[1])
	pr["act"] = fm.get("act", "look")
	pr["base"] = fm.get("base", sp.substr(2))
	pr.erase("face")
	if fm.has("face"):
		var f = str(fm["face"])
		if view[1] and f in ["l", "r"]:
			f = "r" if f == "l" else "l"
		pr["face"] = f
	pr["pos"] = [int(pos.x), int(pos.y)]
	var item = HomeDeco.item_for_sprite(sp, str(pr["base"]))
	var wall = fm.get("wall", false) or (item != "" and Data.items[item].get("wall", false))
	var rug = fm.get("act", "") == "rug" or (item != "" and Data.items[item].get("rug", false))
	pr.erase("layer")
	pr.erase("col")
	pr.erase("colpoly")
	if wall:
		pr["layer"] = "wall"
	elif rug:
		pr["layer"] = "rug"
	elif fm.has("foot"):
		var sg = -1.0 if bool(view[1]) else 1.0
		var cpl = []
		for q in fm["foot"]:
			cpl.append([pos.x + sg * float(q[0]), pos.y + float(q[1])])
		pr["colpoly"] = cpl
	else:
		var cw = int(float(fm.get("w", 20)) * 0.8)
		var ch = int(min(14, max(6, float(fm.get("h", 20)) * 0.3)))
		if _on_gallery(pos.y):
			ch = 4
		pr["col"] = [int(pos.x) - cw / 2, int(pos.y) - ch, cw, ch]
	if not pr.has("id"):
		pr["id"] = HomeDeco.new_id() if pr["act"] != "store" else "store_" + HomeDeco.new_id()
	return pr

func _views_for(pr: Dictionary) -> Array:
	var item = HomeDeco.item_for_sprite(str(pr["sprite"]), str(pr.get("base", "")))
	var v = HomeDeco.views(item) if item != "" else []
	if v.empty():
		v = [[str(pr["sprite"]), bool(pr.get("flip", false))]]
	return v

# ---------------------------------------------------------------- взяти / поставити
func prop_at(p: Vector2):
	var best = null
	var bd = 1e9
	for rec in world.home_props:
		var spr: Sprite = rec["spr"]
		if not is_instance_valid(spr) or spr.texture == null:
			continue
		var r = Rect2(spr.global_position + spr.offset, spr.texture.get_size())
		if r.has_point(p):
			var d = p.distance_to(spr.global_position)
			# предмети на стіні й килими — у другу чергу
			var lay = str(rec["pr"].get("layer", ""))
			if lay != "":
				d += 400.0
			if d < bd:
				bd = d
				best = rec
	return best

func pick(rec) -> void:
	var v = _views_for(rec["pr"])
	var vi = 0
	for i in range(v.size()):
		if str(v[i][0]) == str(rec["pr"]["sprite"]) and bool(v[i][1]) == bool(rec["pr"].get("flip", false)):
			vi = i
	held = {"pr": rec["pr"].duplicate(true), "views": v, "vi": vi, "from": rec, "item": ""}
	rec["spr"].visible = false
	if rec.get("shape"):
		rec["shape"].disabled = true
	_update_ghost_tex()

func take_item(item: String) -> void:
	if held != null:
		_cancel()
	if not Game.has_item(item):
		return
	var v = HomeDeco.views(item)
	if v.empty():
		return
	held = {"pr": null, "views": v, "vi": 0, "from": null, "item": item}
	_update_ghost_tex()

func turn(step := 1) -> void:
	if held == null:
		return
	held["vi"] = (int(held["vi"]) + step + held["views"].size()) % held["views"].size()
	_update_ghost_tex()

func _update_ghost_tex() -> void:
	var v = held["views"][held["vi"]]
	ghost.texture = Art2D.sprite_tex(str(v[0]))
	ghost.flip_h = bool(v[1])
	ghost.visible = true

func _cancel() -> void:
	if held != null and held["from"] != null:
		var rec = held["from"]
		rec["spr"].visible = true
		if rec.get("shape"):
			rec["shape"].disabled = false
	held = null
	ghost.visible = false

func place() -> bool:
	if held == null:
		return false
	var view = held["views"][held["vi"]]
	var p = wall_snap(view, _snap(get_global_mouse_position()) - origin())
	var base_pr = null
	if held["from"] != null:
		base_pr = held["from"]["pr"]
	var pr = _pr_from_view(view, p, base_pr)
	if pr.get("layer", "") == "wall":
		pr["pos"][1] = int(_wall_y(p.y))
	var why = check(pr, held["from"])
	if why != "":
		world.hud.show_toast(I18n.t(why), "q_exclaim")
		return false
	if held["from"] != null:
		world._remove_prop(held["from"])
		world.home_props.erase(held["from"])
	else:
		Game.remove_item(held["item"], 1)
	var rec = world._spawn_prop(origin(), pr, int(room["house"]), true, 0)
	world.home_props.append(rec)
	held = null
	ghost.visible = false
	_save()
	world.hud.refresh_build()
	return true

func store(rec) -> bool:
	var pr: Dictionary = rec["pr"]
	var item = HomeDeco.item_for_sprite(str(pr["sprite"]), str(pr.get("base", "")))
	if item == "":
		world.hud.show_toast(I18n.t("build_cant_store"), "q_exclaim")
		return false
	if str(pr.get("id", "")) == str(room["e"].get("chest_main", "")):
		world.hud.show_toast(I18n.t("build_keep_chest"), "q_exclaim")
		return false
	if str(pr.get("act", "")) == "bed":
		var beds = 0
		for r in world.home_props:
			if str(r["pr"].get("act", "")) == "bed":
				beds += 1
		if beds <= 1:
			world.hud.show_toast(I18n.t("build_keep_bed"), "q_exclaim")
			return false
	if str(pr.get("act", "")) == "store" and not Game.container(str(pr.get("id", ""))).empty():
		world.hud.show_toast(I18n.t("build_not_empty"), "q_exclaim")
		return false
	world._remove_prop(rec)
	world.home_props.erase(rec)
	Game.add_item(item, 1, false)
	world.hud.show_toast(I18n.t("build_stored") % Data.item_name(item), str(Data.items[item].get("icon", "")))
	_save()
	world.hud.refresh_build()
	return true

func _save() -> void:
	var out = []
	for r in world.home_props:
		out.append(r["pr"])
	HomeDeco.layout = out

# ---------------------------------------------------------------- перевірка місця
func _snap(p: Vector2) -> Vector2:
	return Vector2(round(p.x / GRID) * GRID, round(p.y / GRID) * GRID)

# Пристиковка до стіни (p — у координатах кімнати): рівний предмет біля задньої стіни стає впритул до неї;
# косий (старий аркуш) — до скошеної стіни, якою він повернутий: як є — до правої, віддзеркалений — до лівої.
func wall_snap(view: Array, p: Vector2) -> Vector2:
	var e: Dictionary = room["e"]
	var fm = furn(str(view[0]))
	if fm.get("wall", false) or fm.get("act", "") == "rug":
		return p
	var back = _back_for(p.y)
	if fm.get("angled", false) and not _on_gallery(p.y):
		var side = "L" if bool(view[1]) else "R"
		var seg = e.get("wall_vis", {}).get(side, null)
		if seg == null:
			return p
		var x0 = float(seg[0][0])
		var y0 = float(seg[0][1])
		var x1 = float(seg[1][0])
		var y1 = float(seg[1][1])
		var ds = float(fm.get("dside", 8))
		var w = float(fm.get("w", 20))
		var wx = x0 + (p.y - ds - y0) * (x1 - x0) / (y1 - y0)
		var fx = wx - w / 2.0 if side == "R" else wx + w / 2.0
		if abs(fx - p.x) < 70.0 and p.y >= min(y0, y1) and p.y <= max(y0, y1) + 30.0:
			return Vector2(round(fx), p.y)
		return p
	var fy = back + float(fm.get("dz", 8))
	if p.y < fy + 40.0:
		return Vector2(p.x, fy)
	return p

# Рівень: галерея (другий поверх) чи перший поверх — за висотою точки в кімнаті.
func _on_gallery(y: float) -> bool:
	var gal = room["e"].get("gallery", [])
	return gal.size() > 0 and y < float(room["e"].get("back_y", 0)) - 90.0

func _back_for(y: float) -> float:
	if _on_gallery(y):
		return float(room["e"]["gallery"][0][1])
	return float(room["e"].get("back_y", 0))

func _wall_y(y: float) -> float:
	var back = _back_for(y)
	return clamp(y, back - 80.0, back - 18.0)

func _poly() -> PoolVector2Array:
	var pts = PoolVector2Array()
	for q in room["e"]["walk"]:
		pts.append(Vector2(q[0], q[1]))
	return pts

func _rect_of(pr: Dictionary) -> Rect2:
	if pr.has("colpoly"):
		var r = Rect2(Vector2(pr["colpoly"][0][0], pr["colpoly"][0][1]), Vector2.ZERO)
		for q in pr["colpoly"]:
			r = r.expand(Vector2(q[0], q[1]))
		return r
	var c: Array = pr["col"]
	return Rect2(c[0], c[1], c[2], c[3])

func _foot(pr: Dictionary) -> PoolVector2Array:
	var pts = PoolVector2Array()
	if pr.has("colpoly"):
		for q in pr["colpoly"]:
			pts.append(Vector2(q[0], q[1]))
	else:
		var r = _rect_of(pr)
		pts = PoolVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
	return pts

func _has_foot(pr: Dictionary) -> bool:
	return pr.has("col") or pr.has("colpoly")

func _overlap(a: PoolVector2Array, b: PoolVector2Array) -> bool:
	return not Geometry.intersect_polygons_2d(a, b).empty()

func check(pr: Dictionary, ignore) -> String:
	var e: Dictionary = room["e"]
	var poly = _poly()
	if pr.get("layer", "") == "wall":
		var w = float(furn(str(pr["sprite"])).get("w", 20))
		var x = float(pr["pos"][0])
		var row = e["gallery"] if _on_gallery(float(pr["pos"][1])) else e.get("walk_ground", e["walk"])
		var x0 = float(row[0][0])
		var x1 = float(row[1][0])
		if x - w / 2 < x0 or x + w / 2 > x1:
			return "build_bad_place"
		for r in world.home_props:
			if r == ignore or str(r["pr"].get("layer", "")) != "wall":
				continue
			var ow = float(furn(str(r["pr"]["sprite"])).get("w", 20))
			if abs(float(r["pr"]["pos"][0]) - x) < (w + ow) / 2 and abs(float(r["pr"]["pos"][1]) - float(pr["pos"][1])) < 40:
				return "build_overlap"
		return ""
	var p = Vector2(pr["pos"][0], pr["pos"][1])
	if pr.get("layer", "") == "rug":
		return "" if Geometry.is_point_in_polygon(p, poly) else "build_bad_place"
	var r = _rect_of(pr)
	var fp = _foot(pr)
	for q in fp:
		if not Geometry.is_point_in_polygon(q, poly):
			return "build_bad_place"
	for rec in world.home_props:
		if rec == ignore or not _has_foot(rec["pr"]):
			continue
		if _overlap(fp, _foot(rec["pr"])):
			return "build_overlap"
	for c in e.get("colliders", []):
		var cr = Rect2(c[0], c[1], c[2], c[3])
		if _overlap(fp, PoolVector2Array([cr.position, cr.position + Vector2(cr.size.x, 0), cr.end, cr.position + Vector2(0, cr.size.y)])):
			return "build_overlap"
	# сходи лишаються вільними
	var sp_: Array = e.get("stairs_poly", [])
	if sp_.size() > 2:
		var spoly = PoolVector2Array()
		for q in sp_:
			spoly.append(Vector2(q[0], q[1]))
		for q in [r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y), r.position + r.size / 2]:
			if Geometry.is_point_in_polygon(q, spoly):
				return "build_block_pass"
	for key in ["door", "spawn"]:
		if e.has(key):
			var q = Vector2(e[key][0], e[key][1])
			if r.grow(4).has_point(q) or q.distance_to(r.position + r.size / 2) < 30.0:
				return "build_block_pass"
	if not _reachable(pr, ignore):
		return "build_block_pass"
	return ""

# До дверей, сходів і кожного предмета можна дійти від точки появи (сітка 6 px).
func _reachable(newpr: Dictionary, ignore) -> bool:
	var e: Dictionary = room["e"]
	var sz: Vector2 = room["rect"].size
	var g = 6.0
	var gw = int(sz.x / g) + 1
	var gh = int(sz.y / g) + 1
	var poly = _poly()
	var blocks = []
	for c in e.get("colliders", []):
		blocks.append(Rect2(c[0], c[1], c[2], c[3]).grow(5))
	var polys = []
	for rec in world.home_props:
		if rec != ignore and rec["pr"].has("col"):
			blocks.append(_rect_of(rec["pr"]).grow(5))
		elif rec != ignore and rec["pr"].has("colpoly"):
			polys.append(_foot(rec["pr"]))
	if newpr.has("col"):
		blocks.append(_rect_of(newpr).grow(5))
	elif newpr.has("colpoly"):
		polys.append(_foot(newpr))
	var free = PoolByteArray()
	free.resize(gw * gh)
	for y in range(gh):
		for x in range(gw):
			var q = Vector2(x * g + g / 2, y * g + g / 2)
			var f = Geometry.is_point_in_polygon(q, poly)
			if f:
				for b in blocks:
					if b.has_point(q):
						f = false
						break
			if f:
				for pg in polys:
					if Geometry.is_point_in_polygon(q, pg) or Geometry.is_point_in_polygon(q + Vector2(5, 0), pg) or Geometry.is_point_in_polygon(q - Vector2(5, 0), pg) or Geometry.is_point_in_polygon(q + Vector2(0, 5), pg) or Geometry.is_point_in_polygon(q - Vector2(0, 5), pg):
						f = false
						break
			free[y * gw + x] = 1 if f else 0
	var sp = Vector2(e["spawn"][0], e["spawn"][1])
	var start = int(sp.y / g) * gw + int(sp.x / g)
	if start < 0 or start >= free.size() or free[start] == 0:
		return false
	var seen = PoolByteArray()
	seen.resize(gw * gh)
	for i in range(seen.size()):
		seen[i] = 0
	var stack = [start]
	seen[start] = 1
	while not stack.empty():
		var i = stack.pop_back()
		var cx = i % gw
		var cy = i / gw
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx = cx + d[0]
			var ny = cy + d[1]
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var j = ny * gw + nx
			if free[j] == 1 and seen[j] == 0:
				seen[j] = 1
				stack.append(j)
	var targets = []
	if e.has("door"):
		targets.append(Vector2(e["door"][0], e["door"][1]))
	var gl: Array = e.get("gallery", [])
	if gl.size() > 2:
		targets.append(Vector2((float(gl[0][0]) + float(gl[1][0])) / 2.0, (float(gl[0][1]) + float(gl[2][1])) / 2.0))
	var all = []
	for rec in world.home_props:
		if rec != ignore:
			all.append(rec["pr"])
	all.append(newpr)
	for pr in all:
		if pr.get("layer", "") == "rug":
			continue
		if pr.get("layer", "") == "wall":
			var sn = str(pr["sprite"])
			if sn.ends_with("_wl"):
				targets.append(Vector2(pr["pos"][0], pr["pos"][1]) + Vector2(60, 72))
			elif sn.ends_with("_wr"):
				targets.append(Vector2(pr["pos"][0], pr["pos"][1]) + Vector2(-60, 72))
			else:
				targets.append(Vector2(pr["pos"][0], _back_for(float(pr["pos"][1])) + 14.0))
		else:
			targets.append(Vector2(pr["pos"][0], pr["pos"][1] + 12.0))
	for t in targets:
		var found = false
		if OS.has_feature("debug_reach") or OS.get_cmdline_args().has("--debug-reach"):
			pass
		var rr = int(30.0 / g)
		for yy in range(int(t.y / g) - rr, int(t.y / g) + rr + 1):
			for xx in range(int(t.x / g) - rr, int(t.x / g) + rr + 1):
				if xx >= 0 and yy >= 0 and xx < gw and yy < gh and seen[yy * gw + xx] == 1:
					if Vector2(xx * g + g / 2, yy * g + g / 2).distance_to(t) <= 34.0:
						found = true
						break
			if found:
				break
		if not found:
			if OS.get_cmdline_args().has("--debug-reach"):
				print("DBG unreachable target ", t)
			return false
	return true

# ---------------------------------------------------------------- кадр і введення
func _process(_delta: float) -> void:
	if not active:
		return
	if world.cur_int != room:
		exit()
		return
	if held == null:
		ghost.visible = false
		return
	var view = held["views"][held["vi"]]
	var p = origin() + wall_snap(view, _snap(get_global_mouse_position()) - origin())
	var base_pr = held["from"]["pr"] if held["from"] != null else null
	var pr = _pr_from_view(view, p - origin(), base_pr)
	if pr.get("layer", "") == "wall":
		pr["pos"][1] = int(_wall_y(p.y - origin().y))
	var tex: Texture = ghost.texture
	if tex:
		var gp = origin() + Vector2(pr["pos"][0], pr["pos"][1])
		ghost.position = gp - Vector2(tex.get_width() / 2, tex.get_height() - 1)
	var key = str(pr["pos"]) + str(held["vi"])
	if key != _last_key:
		_last_key = key
		ok = check(pr, held["from"]) == ""
	ghost.modulate = Color(0.7, 1.0, 0.7, 0.8) if ok else Color(1.0, 0.5, 0.5, 0.7)

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == BUTTON_LEFT:
			if held != null:
				place()
			else:
				var rec = prop_at(get_global_mouse_position())
				if rec != null:
					pick(rec)
			get_tree().set_input_as_handled()
		elif event.button_index == BUTTON_RIGHT:
			if held != null:
				if held["from"] != null:
					var rec = held["from"]
					_cancel()
					store(rec)
				else:
					_cancel()
			else:
				var rec2 = prop_at(get_global_mouse_position())
				if rec2 != null:
					store(rec2)
			get_tree().set_input_as_handled()
		elif event.button_index == BUTTON_WHEEL_UP or event.button_index == BUTTON_WHEEL_DOWN:
			turn(1 if event.button_index == BUTTON_WHEEL_UP else -1)
			get_tree().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.scancode == KEY_R:
			turn(1)
			get_tree().set_input_as_handled()
		elif event.scancode == KEY_DELETE:
			if held != null and held["from"] != null:
				var rec3 = held["from"]
				_cancel()
				store(rec3)
			get_tree().set_input_as_handled()
		elif event.is_action_pressed("pause") or event.is_action_pressed("build"):
			if held != null:
				_cancel()
			else:
				exit()
			get_tree().set_input_as_handled()
