extends Node2D
# World2D — тестова зона Кавасато у 2D (вид згори 3/4, піксель-арт як на референсах автора).
# Карта: data/world2d/kavasato.json (той самий файл малює tools/art2d/*.py).
# Логіка гри (діалоги з канону, торгівля, кулінарія, сон, збір, збереження) — та сама, що в 3D-версії.

const Art2D = preload("res://scripts/world2d/art2d.gd")
const Progression = preload("res://scripts/systems/progression.gd")
const Combat = preload("res://scripts/systems/combat.gd")
var combat_d = null
var perks = null
const Player2D = preload("res://scripts/world2d/player2d.gd")
const NPC2D = preload("res://scripts/world2d/npc2d.gd")
const Creature2D = preload("res://scripts/world2d/creature2d.gd")
const Interactable2D = preload("res://scripts/world2d/interactable2d.gd")
const HUD = preload("res://scripts/ui/hud.gd")
const GroundShader = preload("res://shaders/ground2d.shader")
const MAP = "res://data/world2d/kavasato.json"      # запасна карта, якщо локація без своєї
const Regions = preload("res://scripts/systems/regions.gd")
const Loading = preload("res://scripts/ui/loading.gd")
var regions = {}

export var menu_mode := false

var map = {}
var info = {}                 # spots, spawn, interior...
var ground: Sprite
var ground_mat: ShaderMaterial
var ysort: YSort
var glow_root: Node2D
var darkness: ColorRect
var fog_rect: ColorRect
var vignette: TextureRect
var colliders: StaticBody2D
var player
var camera: Camera2D
var hud
var npcs = {}
var creatures = []
var trees = []
var fires = []
var fire_glows = []
var fire_t = 0.0
var books = []
var reading = {}
var rocks = []
var tree_hp = {}
var rock_hp = {}
var fishing = {}
var last_catch = ""
var sway_t = 0.0
const SWAY = [0, 1, 2, 3, 2, 1]
var attack_hits = 0
var interactables = []
var current_interactable = null
var talking_npc = ""
var in_interior = false
var busy = false
var menu_t = 0.0

var occluders = []            # дерева/будинки, що стають напівпрозорими, коли за ними гравець
var seasonal = []             # [Sprite, шаблон з "{s}"]
var seasonal_lit = []         # [Sprite, шаблон]
var season_only = []          # [Node, "autumn"/"winter"...]
var lamp_glows = []           # Sprite (ореоли ліхтарів/вікон)
var lit_sprites = []          # усі *_lit спрайти
var smokes = []
var particles = {}
var waterfalls = []
var night = 0.0
var ambient = Color(1, 1, 1)
var shadow_root: Node2D
var shadow_mat: ShaderMaterial
var shadows = []              # [джерело, тінь]
var sun_state = {}
var current_season = ""
var road_x = 1280.0
var road_y = 840.0
var interior_rect = Rect2()

func _ready() -> void:
	VisualServer.set_default_clear_color(Color(0.04, 0.03, 0.03))
	regions = Regions.data()
	var loc = Regions.location(regions, Game.location)
	if not Regions.is_open(regions, Game.location):
		Game.location = str(regions.get("start", "kavasato"))
		loc = Regions.location(regions, Game.location)
	map = Art2D.load_json(str(loc.get("map", MAP)))
	road_x = (map["road_ns"][0] + map["road_ns"][1]) / 2.0
	road_y = (map["road_ew"][0] + map["road_ew"][1]) / 2.0
	_build_ground()
	_build_shadow_layer()
	ysort = YSort.new()
	ysort.name = "Objects"
	add_child(ysort)
	glow_root = Node2D.new()
	glow_root.name = "Glows"
	glow_root.z_index = 101
	colliders = StaticBody2D.new()
	colliders.name = "Colliders"
	add_child(colliders)
	_build_objects()
	_build_rivers()
	_build_bounds()
	_build_interior()
	_build_spots()
	_spawn_world_books()
	_spawn_altar()
	_build_atmosphere()
	add_child(glow_root)
	camera = Camera2D.new()
	camera.current = true
	camera.smoothing_enabled = true
	camera.smoothing_speed = 7.0
	add_child(camera)
	_spawn_npcs()
	_spawn_kids()
	if not Spells.is_connected("cast", self, "_on_spell_cast"):
		Spells.connect("cast", self, "_on_spell_cast")
	build = Node2D.new()
	build.set_script(BuildMode)
	add_child(build)
	build.setup(self)
	_spawn_creatures()
	_build_exits()
	_build_ambience()
	if menu_mode:
		camera.position = Vector2(1180, 700)
	else:
		player = KinematicBody2D.new()
		player.set_script(Player2D)
		player.name = "Player"
		ysort.add_child(player)
		player.connect("attack_hit", self, "_on_player_attack")
		player.connect("sneak_changed", self, "_on_sneak")
		player.connect("use_tool", self, "_on_use_tool")
		if not Game.is_connected("player_fainted", self, "_on_fainted"):
			Game.connect("player_fainted", self, "_on_fainted")
			Game.connect("player_hurt", self, "_on_player_hurt")
		player.connect("lie_changed", self, "_on_lie")
		var p: Vector2 = Game.player_pos2d
		if p.x < 0:
			p = info["spawn"]
		player.position = p
		for c in creatures:
			c.player = player
			c.add_collision_exception_with(player)
		hud = HUD.new()
		add_child(hud)
		hud.connect("dialogue_choice", self, "_on_dialogue_choice")
		hud.connect("cook_choice", self, "_on_cook")
		hud.connect("pause_action", self, "_on_pause_action")
		hud.connect("item_used", self, "_on_item_used")
		var ci = interior_at(p)
		if ci != null:
			cur_int = ci
			interior_rect = ci["rect"]
		in_interior = ci != null
		_set_interior(in_interior)
		camera.position = player.position
		Game.time_running = true
		Music.play(str(Regions.location(regions, Game.location).get("music", "village")))
	camera.reset_smoothing()
	Game.connect("hour_changed", self, "_on_hour")
	Game.connect("season_changed", self, "_on_season")
	Game.connect("weather_changed", self, "_on_weather")
	Game.connect("time_tick", self, "_on_tick")
	Settings.connect("changed", self, "_on_settings")
	update_season()
	update_time()
	update_weather()
	_refresh_resources()

func _exit_tree() -> void:
	Game.time_running = false
	if Spells.is_connected("cast", self, "_on_spell_cast"):
		Spells.disconnect("cast", self, "_on_spell_cast")

# ================================================================ ПОБУДОВА
func _build_ground() -> void:
	ground = Sprite.new()
	ground.name = "Ground"
	ground.centered = false
	ground.z_index = -10
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = GroundShader
	ground_mat.set_shader_param("mask", Art2D.tex("res://assets/art2d/water_mask.png"))
	ground_mat.set_shader_param("water", Art2D.tex("res://assets/art2d/water_tiles.png"))
	ground_mat.set_shader_param("tex_size", Vector2(map["size"][0], map["size"][1]))
	ground.material = ground_mat
	add_child(ground)

func pattern_for(o: Dictionary) -> String:
	var k: String = o["kind"]
	var x = int(o["x"])
	var y = int(o["y"])
	match k:
		"house":
			return "house_%s_%d_{s}" % [o["variant"], int(o["w"])]
		"tree":
			var v: String = o["variant"]
			if v.begins_with("oak_"):
				return "tree_oak%d_{s}" % "abc".find(v.right(v.length() - 1))
			var n = 2 if v == "apple" else 3
			return "tree_%s%d_{s}" % [v, (x * 7 + y * 3) % n]
		"bush":
			return "bush%d_{s}" % ((x + y) % 3)
		"flowerbush":
			return "flowerbush%d_{s}" % ((x / 7) % 2)
		"rock":
			if int(o.get("size", 1)) == 2:
				return "rock2_0_{s}"
			return "rock1_%d_{s}" % ((x + y) % 3)
		"crop_bed":
			return "crop_%s_{s}" % o["item"]
		"pumpkin":
			return "pumpkin%d" % ((x + y) % 3)
		"leafpile":
			return "leafpile%d" % ((x + y) % 3)
		"grass":
			return "grass%d_{s}" % ((x * 3 + y) % 2)
		"statue":
			return "deco_statue"
		"shrine":
			return "deco_shrine"
		"lamp", "barrel", "crate", "sack", "tomato", "scarecrow", "well", "stall", "herb", "boat", "sign_bread":
			return k + "_{s}"
		"forge", "anvil", "quench", "weapon_rack", "coal_crate", "cloth_rack", "fish_dryer", "rod_rack", "fish_crates", "fish_traps", "sawhorse", "spice_barrels", "lumber_rack":
			return k
	return ""

func _add_sprite(pattern: String, pos: Vector2, parent: Node = null) -> Sprite:
	var name0 = pattern.replace("{s}", "autumn")
	if not Art2D.has(name0):
		return null
	var s = Art2D.make_sprite(name0)
	s.position = pos
	s.set_meta("phase", int(abs(pos.x * 0.37 + pos.y * 0.11)) % 6)
	(parent if parent else ysort).add_child(s)
	if pattern.find("{s}") >= 0:
		seasonal.append([s, pattern])
	if Art2D.entry(name0).get("lit", false):
		var l = Sprite.new()
		l.centered = false
		l.texture = Art2D.sprite_tex(name0 + "_lit")
		l.offset = s.offset
		l.position = pos
		l.material = _add_mat()
		glow_root.add_child(l)
		lit_sprites.append(l)
		if pattern.find("{s}") >= 0:
			seasonal_lit.append([l, pattern + "_lit"])
		s.set_meta("lit", l)
	return s

func _add_mat() -> CanvasItemMaterial:
	var m = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m

func _rect_shape(r: Rect2, parent: CollisionObject2D = null) -> CollisionShape2D:
	var cs = CollisionShape2D.new()
	var sh = RectangleShape2D.new()
	sh.extents = r.size / 2.0
	cs.shape = sh
	cs.position = r.position + r.size / 2.0
	(parent if parent else colliders).add_child(cs)
	return cs

func _circle_shape(p: Vector2, r: float) -> void:
	var cs = CollisionShape2D.new()
	var sh = CircleShape2D.new()
	sh.radius = r
	cs.shape = sh
	cs.position = p
	colliders.add_child(cs)

func _build_objects() -> void:
	var idx = {"shrine": 0, "apple": 0, "bed": 0, "rock": 0, "herb": 0, "house": 0}
	for o in map["objects"]:
		var k: String = o["kind"]
		var pos = Vector2(o["x"], o["y"])
		if k == "fence_rect":
			_build_fence(o)
			continue
		if k == "bridge":
			continue
		var pat = pattern_for(o)
		if pat == "":
			continue
		var s = _add_sprite(pat, pos)
		if s == null:
			continue
		if k in SHADOW_KINDS:
			_add_shadow(s)
		if o.has("season"):
			season_only.append([s, o["season"]])
		if k == "grass":
			s.set_meta("seasonal_hide", true)
		if k == "tree" or k == "house":
			occluders.append(s)
		if k == "tree" and not o.get("resource", false) and pat.find("{s}") >= 0:
			trees.append({"s": s, "pat": pat, "id": "tree_%d" % trees.size(), "pos": pos, "entry": seasonal[seasonal.size() - 1]})
		if k == "rock":
			rocks.append({"s": s, "id": "rockhit_%d" % rocks.size(), "pos": pos, "big": int(o.get("size", 1)) == 2})
		# зіткнення
		match k:
			"house", "well", "stall":
				var c = o.get("collide", [-20, -16, 20, 0])
				_rect_shape(Rect2(pos + Vector2(c[0], c[1]), Vector2(c[2] - c[0], c[3] - c[1])))
			"tree":
				_circle_shape(pos + Vector2(0, -3), 7.0 if o["variant"] == "pine" else 9.0)
			"rock":
				if not o.get("resource", false):
					_circle_shape(pos + Vector2(0, -6), 22.0 if int(o.get("size", 1)) == 2 else 11.0)
			"barrel", "crate", "sack":
				_circle_shape(pos + Vector2(0, -4), 9.0)
			"statue", "shrine":
				var c3 = o.get("collide", [-17, -10, 17, 0])
				_rect_shape(Rect2(pos + Vector2(c3[0], c3[1]), Vector2(c3[2] - c3[0], c3[3] - c3[1])))
			"lamp", "scarecrow", "sign_bread":
				_circle_shape(pos + Vector2(0, -2), 4.0)
			"forge", "weapon_rack", "cloth_rack", "fish_dryer", "fish_crates", "fish_traps", "sawhorse", "spice_barrels", "lumber_rack":
				var c2 = o.get("collide", [-14, -8, 14, 0])
				_rect_shape(Rect2(pos + Vector2(c2[0], c2[1]), Vector2(c2[2] - c2[0], c2[3] - c2[1])))
			"anvil", "quench", "coal_crate", "rod_rack":
				_circle_shape(pos + Vector2(0, -4), 9.0)
		# вогні/дим
		var e: Dictionary = Art2D.entry(pat.replace("{s}", "autumn"))
		if e.has("smoke") and Settings.p("smoke"):
			for sp in e["smoke"]:
				smokes.append(_make_smoke(pos + Vector2(sp[0], sp[1])))
		if k == "lamp":
			lamp_glows.append(_make_glow(pos + Vector2(0, -75), 1.5))
		elif k == "house":
			var lp = e.get("lamp", [-24, -23])
			lamp_glows.append(_make_glow(pos + Vector2(lp[0], lp[1]), 0.9))
			lamp_glows.append(_make_glow(pos + Vector2(0, -70), 2.2, 0.35))
		# взаємодії
		match k:
			"house":
				_interactable("door_in", "door_h%d" % idx["house"], "home" if o.get("role", "") == "home" else ("church" if o.get("role", "") == "church" else "door"),
					pos + Vector2(0, 10), {"house": idx["house"], "locked": 0}, null, 30.0)
				idx["house"] += 1
			"well":
				_interactable("well", "well_main", "well", pos + Vector2(0, 8), {}, null, 46.0)
			"statue":
				_interactable("look", "statue_main", "f_statue", pos + Vector2(0, 10), {"furn": "statue"}, null, 48.0)
			"shrine":
				var shid = "shrine_%d" % idx["shrine"]
				var shit = _interactable("shrine", shid, "f_shrine", pos + Vector2(0, 10), {"shrine_id": shid}, s, 46.0)
				shrines.append({"s": s, "id": shid, "it": shit})
				idx["shrine"] += 1
			"tree":
				if o.get("resource", false):
					var it = _interactable("apple_tree", "apple_%d" % idx["apple"], "apple_tree", pos + Vector2(0, 6),
						{"item": "apple", "count": 2, "skill": "farming", "regrow_minutes": 1440}, s, 48.0)
					it.art_ready = pat
					it.art_empty = pat + "_picked"
					idx["apple"] += 1
			"crop_bed":
				var it2 = _interactable("garden_bed", "bed_%d" % idx["bed"], "garden_bed", pos,
					{"item": o["item"], "count": 2, "skill": "farming", "regrow_minutes": 1440 * 2}, s, 30.0)
				it2.art_ready = pat
				it2.art_empty = "crop_sprout_{s}"
				idx["bed"] += 1
			"rock":
				if o.get("resource", false):
					var it3 = _interactable("rock", "rock_%d" % idx["rock"], "rock", pos,
						{"item": "stone", "count": 1, "skill": "mining", "regrow_minutes": 720, "difficulty": 1.2}, s, 36.0)
					it3.art_ready = pat
					idx["rock"] += 1
			"herb":
				var it4 = _interactable("herb", "mint_%d" % idx["herb"], "herb_bush", pos,
					{"item": "mint", "count": 1, "skill": "herbalism", "regrow_minutes": 1440}, s, 32.0)
				it4.art_ready = pat
				idx["herb"] += 1
	# сніговик (лише взимку)
	var sm = _add_sprite("snowman", Vector2(1420, 1010))
	if sm:
		season_only.append([sm, "winter"])
	# водоспад: уступ + анімована вода
	for r in map["rivers"]:
		var cx = (r[0] + r[1]) / 2.0
		var wy = float(map["waterfall_y"])
		var ledge = _add_sprite("ledge_{s}", Vector2(cx, wy - 20))
		if ledge:
			ledge.z_index = 0
		var wf = Sprite.new()
		wf.texture = Art2D.sprite_tex("waterfall")
		wf.hframes = 4
		wf.centered = false
		wf.offset = -Art2D.anchor("waterfall")
		wf.position = Vector2(cx, wy - 8)
		wf.z_index = -5
		add_child(wf)
		waterfalls.append(wf)

func _build_fence(o: Dictionary) -> void:
	var g = o.get("gate", [])
	var x0 = int(o["x0"])
	var x1 = int(o["x1"])
	var y0 = int(o["y0"])
	var y1 = int(o["y1"])
	var x = x0
	while x < x1:
		for side in ["top", "bottom"]:
			var yy = y0 if side == "top" else y1
			if g.size() == 3 and g[0] == side and x + 15 >= int(g[1]) and x + 15 <= int(g[2]):
				continue
			_add_sprite("fence_h_{s}", Vector2(x, yy))
		x += 30
	var y = y0 + 14
	while y < y1:
		_add_sprite("fence_v_{s}", Vector2(x0, y))
		_add_sprite("fence_v_{s}", Vector2(x1, y))
		y += 14
	# зіткнення: чотири сторони з проходом у хвіртці
	for side in ["top", "bottom"]:
		var yy2 = y0 if side == "top" else y1
		if g.size() == 3 and g[0] == side:
			_rect_shape(Rect2(x0, yy2 - 6, int(g[1]) - x0, 8))
			_rect_shape(Rect2(int(g[2]), yy2 - 6, x1 - int(g[2]), 8))
		else:
			_rect_shape(Rect2(x0, yy2 - 6, x1 - x0, 8))
	_rect_shape(Rect2(x0 - 3, y0, 6, y1 - y0))
	_rect_shape(Rect2(x1 - 3, y0, 6, y1 - y0))

func _build_rivers() -> void:
	var H = float(map["size"][1])
	var ry0 = float(map["road_ew"][0]) - 4
	var ry1 = float(map["road_ew"][1]) + 2
	for r in map["rivers"]:
		_rect_shape(Rect2(r[0] - 2, 0, r[1] - r[0] + 4, ry0))
		_rect_shape(Rect2(r[0] - 2, ry1, r[1] - r[0] + 4, H - ry1))

func _build_bounds() -> void:
	var W = float(map["size"][0])
	var H = float(map["size"][1])
	_rect_shape(Rect2(-40, -40, W + 80, 140))      # ліс на півночі: прохід до y≈100
	_rect_shape(Rect2(-40, H - 20, W + 80, 60))
	_rect_shape(Rect2(-40, 0, 60, H))
	_rect_shape(Rect2(W - 20, 0, 60, H))

# ================================================================ БУДИНКИ ЗСЕРЕДИНИ
# Кімнати генеруються (tools/art2d/interiors.py) для кожного будинку; двоповерхові мають 2 поверхи.
var interiors = []            # [{rect, e, house}]
var cur_int = null
var houses = []               # об'єкти будинків з карти (індекс = номер будинку)

func _build_interior() -> void:
	houses = []
	for o in map["objects"]:
		if o["kind"] == "house":
			houses.append(o)
	var d = Art2D.load_json("res://data/world2d/interiors.json")
	if d == null:
		return
	for e in d["interiors"]:
		var o = Vector2(e["origin"][0], e["origin"][1])
		var sz = Vector2(e["size"][0], e["size"][1])
		if e.get("draw", true):
			var room = Art2D.make_sprite(e["id"])
			room.position = o
			room.z_index = -9
			add_child(room)
			var l = Sprite.new()
			l.centered = false
			l.texture = Art2D.sprite_tex(e["id"] + "_lit")
			l.position = o
			l.material = _add_mat()
			l.modulate = Color(1, 1, 1, 0.8)
			glow_root.add_child(l)
			l.set_meta("interior", true)
		if e.has("walk"):
			# межа підлоги (розріз автора): гравець не виходить за контур
			var cp = CollisionPolygon2D.new()
			cp.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
			var pts = PoolVector2Array()
			for q in e["walk"]:
				pts.append(o + Vector2(q[0], q[1]))
			pts.append(o + Vector2(e["walk"][0][0], e["walk"][0][1]))
			cp.polygon = pts
			colliders.add_child(cp)
		for c in e["colliders"]:
			_rect_shape(Rect2(o.x + c[0], o.y + c[1], c[2], c[3]))
		var hi0 = int(e["house"])
		var home0 = str(e["role"]) == "home"
		# меблі (v0.8): окремі спрайти; на стіні й килими — під гравцем, решта — у YSort разом із гравцем
		var k_store = 0
		var plist = e.get("props", [])
		var deco = get_node_or_null("/root/HomeDeco")
		if home0 and int(e.get("floor", 0)) == 0 and deco != null and deco.layout != null:
			plist = deco.layout          # дім, облаштований гравцем
		for pr in plist:
			var rec = _spawn_prop(o, pr, hi0, home0, k_store)
			if home0 and int(e.get("floor", 0)) == 0:
				home_props.append(rec)
			if str(pr["act"]) == "store":
				k_store += 1
		# стовпи й поруччя галереї: закривають гравця, коли він за ними
		for ov in e.get("overlays", []):
			var os_ = Art2D.make_sprite(str(ov["sprite"]))
			os_.position = o + Vector2(ov["pos"][0], ov["pos"][1])
			ysort.add_child(os_)
			if ov.get("banister", false):
				banisters.append({"spr": os_, "rect": it_rect_of(e, o)})
		var fsorts: Array = e.get("fire_sort", [])
		for fi in range(e.get("fires", []).size()):
			var fp = e["fires"][fi]
			var fire = Art2D.make_sprite("fire_anim")
			fire.set_meta("sway", false)
			var sy = int(fsorts[fi]) if fi < fsorts.size() else 0
			if sy > 0:
				# вогонь у каміні: сортується одразу після каміна (накладки), щоб не ховатися під ним
				var wrap = Node2D.new()
				wrap.position = o + Vector2(fp[0], sy)
				ysort.add_child(wrap)
				fire.position = Vector2(0, fp[1] - sy)
				wrap.add_child(fire)
			else:
				fire.position = o + Vector2(fp[0], fp[1])
				fire.z_index = -7
				add_child(fire)
			fires.append(fire)
			var g = Sprite.new()
			g.texture = _soft_tex()
			g.position = fire.global_position + Vector2(0, -10)
			g.scale = Vector2(1.6, 1.3)
			g.material = _add_mat()
			g.modulate = Color(1.0, 0.62, 0.3, 0.55)
			glow_root.add_child(g)
			fire_glows.append(g)
			if home0 and e.get("floor", 0) == 0:
				_interactable("hearth", "hearth_h%d" % hi0, "hearth", fire.global_position + Vector2(0, 26), {}, null, 44.0)
			else:
				_interactable("warm", "warm_h%d_%d" % [hi0, fires.size()], "hearth", fire.global_position + Vector2(0, 26), {}, null, 44.0)
		var hi = int(e["house"])
		var f = int(e["floor"])
		var home = str(e["role"]) == "home"
		if e.has("door"):
			_interactable("door_out", "exit_h%d" % hi, "door", o + Vector2(e["door"][0], e["door"][1]), {"house": hi}, null, 34.0)
		if e.has("stairs"):
			var to = 1 - f
			_interactable("stairs", "stairs_h%d_f%d" % [hi, f], "stairs", o + Vector2(e["stairs"][0], e["stairs"][1]),
				{"house": hi, "floor": f, "to_floor": to}, null, 34.0)
		if e.has("bed"):
			_interactable("bed" if home else "bed_other", "bed_h%d_f%d" % [hi, f], "bed", o + Vector2(e["bed"][0], e["bed"][1]), {}, null, 40.0)
		if e.has("hearth") and home:
			_interactable("hearth", "hearth_h%d" % hi, "hearth", o + Vector2(e["hearth"][0], e["hearth"][1]), {}, null, 44.0)
		if e.has("chest"):
			var cid = "chest_h%d_f%d" % [hi, f]
			var lvl = 0 if home else 1 + (hi + f) % 2
			_interactable("chest", cid, "chest", o + Vector2(e["chest"][0], e["chest"][1]),
				{"chest_id": cid, "lock_level": lvl, "locked": lvl, "house": hi, "home": home}, null, 34.0)
		interiors.append({"rect": Rect2(o, sz), "e": e, "house": hi, "floor": f})
	# сумісність зі старим кодом/тестами: дім, 1-й поверх
	for it in interiors:
		if str(it["e"]["role"]) == "home" and it["floor"] == 0:
			interior_rect = it["rect"]
			info["interior_spawn"] = it["rect"].position + Vector2(it["e"]["spawn"][0], it["e"]["spawn"][1])
			cur_int = it
	_refresh_locks()

const BuildMode = preload("res://scripts/world2d/build_mode.gd")
var build = null
var _furn_meta = null

func furniture_meta() -> Dictionary:
	if _furn_meta == null:
		_furn_meta = Art2D.load_json("res://data/world2d/furniture.json")
	return _furn_meta

var banisters = []            # поруччя сходів: над героєм, коли він на сходах

func it_rect_of(e: Dictionary, o: Vector2) -> Dictionary:
	var pts = PoolVector2Array()
	for q in e.get("stairs_poly", []):
		pts.append(o + Vector2(q[0], q[1]))
	return {"poly": pts}

func _update_banisters() -> void:
	if banisters.empty() or player == null:
		return
	for b in banisters:
		var on = b["rect"]["poly"].size() > 2 and Geometry.is_point_in_polygon(player.position, b["rect"]["poly"])
		b["spr"].z_index = 2 if on else 0

var home_props = []           # предмети в домі героя (перший поверх): {pr, spr, shape, it}

func _spawn_prop(o: Vector2, pr: Dictionary, hi: int, home: bool, k_store: int) -> Dictionary:
	var fs = Sprite.new() if pr.get("invisible", false) else Art2D.make_sprite(str(pr["sprite"]))
	fs.position = o + Vector2(pr["pos"][0], pr["pos"][1])
	fs.flip_h = pr.get("flip", false)
	var layer = str(pr.get("layer", ""))
	if layer == "wall" or layer == "rug":
		fs.z_index = -8
		add_child(fs)
	else:
		ysort.add_child(fs)
	var shape = null
	if pr.has("col"):
		var c: Array = pr["col"]
		shape = _rect_shape(Rect2(o.x + c[0], o.y + c[1], c[2], c[3]))
	elif pr.has("colpoly"):
		# меблі під скошеною стіною: слід на підлозі — паралелограм уздовж стіни
		var cp = CollisionPolygon2D.new()
		var pts = PoolVector2Array()
		for q in pr["colpoly"]:
			pts.append(o + Vector2(q[0], q[1]))
		cp.polygon = pts
		colliders.add_child(cp)
		shape = cp
	var it = _furniture_interactable(pr, fs, hi, home, k_store)
	return {"pr": pr, "spr": fs, "shape": shape, "it": it}

func _remove_prop(rec: Dictionary) -> void:
	if rec.get("spr") and is_instance_valid(rec["spr"]):
		rec["spr"].queue_free()
	if rec.get("shape") and is_instance_valid(rec["shape"]):
		rec["shape"].queue_free()
	var it = rec.get("it")
	if it and is_instance_valid(it):
		interactables.erase(it)
		if current_interactable == it:
			current_interactable = null
		it.queue_free()

func interior_at(p: Vector2):
	for it in interiors:
		if it["rect"].grow(8).has_point(p):
			return it
	return null

func interior_of(house: int, floor_i: int):
	for it in interiors:
		if it["house"] == house and it["floor"] == floor_i:
			return it
	return null

# Замки: дім — відчинено; пекарня й хати НПС — зачинено вночі; дальні хати — завжди (замок складніший).
func door_lock_level(hi: int) -> int:
	if Game.is_unlocked("door_h%d" % hi):
		return 0
	var role = str(houses[hi].get("role", "far"))
	var h = Game.hour()
	match role:
		"home":
			return 0
		"church":
			return 0                                  # храм відчинений завжди
		"bakery":
			return 0 if h >= 7 and h < 20 else 1
		"livia", "trader_home":
			return 0 if h >= 8 and h < 20 else 1
	return 2

func _refresh_locks() -> void:
	for it in interactables:
		if it.kind == "door_in":
			it.params["locked"] = door_lock_level(int(it.params["house"]))
		elif it.kind == "chest":
			it.params["locked"] = 0 if Game.is_unlocked(it.params["chest_id"]) else int(it.params["lock_level"])

func _enter_house(hi: int, floor_i := 0) -> void:
	var it = interior_of(hi, floor_i)
	if it == null:
		hud.show_toast(I18n.t("door_locked"), "q_exclaim")
		return
	busy = true
	yield(hud.fade_to(1.0, 0.25), "completed")
	cur_int = it
	interior_rect = it["rect"]
	var e = it["e"]
	if floor_i == 0 and not in_interior:
		player.position = it["rect"].position + Vector2(e["spawn"][0], e["spawn"][1])
	elif e.has("arrive") or e.has("stairs"):
		var ar = e.get("arrive", e.get("stairs"))
		player.position = it["rect"].position + Vector2(ar[0], ar[1])
	else:
		player.position = it["rect"].position + Vector2(e["spawn"][0], e["spawn"][1])
	_set_interior(true)
	camera.position = interior_rect.position + interior_rect.size / 2.0
	camera.reset_smoothing()
	yield(hud.fade_to(0.0, 0.25), "completed")
	busy = false

func _exit_house() -> void:
	var hi = int(cur_int["house"]) if cur_int else 0
	busy = true
	yield(hud.fade_to(1.0, 0.25), "completed")
	var h = houses[hi]
	player.position = Vector2(h["x"], h["y"]) + Vector2(0, 26)
	_set_interior(false)
	camera.position = player.position
	camera.reset_smoothing()
	yield(hud.fade_to(0.0, 0.25), "completed")
	busy = false

# Злам замка: шанс від навички, спритності, скрадання і складності; відмичка може зламатися;
# якщо поруч НПС не спить — він бачить (стосунки падають).
func try_pick_lock(lock_id: String, level: int) -> bool:
	if not Game.has_item("lockpick"):
		hud.show_toast(I18n.t("no_lockpick"), "q_exclaim")
		return false
	var sk = float(Game.skills.get("lockpicking", 0.0))
	var chance = 0.30 + sk * 0.012 + float(Game.attributes.get("agility", 5)) * 0.01 - float(level - 1) * 0.18
	if player.sneaking:
		chance += 0.08
	chance = clamp(chance, 0.05, 0.95)
	Game.advance_minutes(5)
	var witness = _witness()
	if witness != "":
		var nm = Data.npcs.get(witness, {}).get("name", witness)
		hud.show_toast(I18n.t("seen_picking") % nm, "q_exclaim")
		Society.deed("lockpick", witness, witness)
		if npcs.has(witness):
			npcs[witness].say(I18n.t("npc_seen_lock"))
	var ok = Game.rng.randf() < chance
	if ok:
		Game.unlocked[lock_id] = Game.day_index()
		Game.practice("lockpicking", 1.0 + level * 0.5)
		hud.show_toast(I18n.t("lock_opened"), "q_star")
	else:
		Game.practice("lockpicking", 0.4)
		if Game.rng.randf() < 0.45:
			Game.remove_item("lockpick", 1)
			hud.show_toast(I18n.t("lockpick_broke"), "q_exclaim")
		else:
			hud.show_toast(I18n.t("lock_failed"), "q_exclaim")
	_refresh_locks()
	return ok

func _witness_except(skip: String) -> String:
	for id in npcs.keys():
		var n = npcs[id]
		if id != skip and n.visible and n.position.distance_to(player.position) < 200.0:
			return id
	return ""

# Власник будинку (хто живе в будинку hi) — за роллю будинку.
const ROLE_OWNER = {"bakery": "baker_teobald", "livia": "farmer_livia", "trader_home": "trader_goran", "smith": "smith_ormond",
	"tailor": "tailor_adelin", "fisher": "fisher_ravenar", "hunter": "hunter_orvelin", "alchemist": "alchemist_mirana", "miner": "miner_lavren"}

func house_owner(hi: int) -> String:
	if hi < 0 or hi >= houses.size():
		return ""
	return str(ROLE_OWNER.get(str(houses[hi].get("role", "")), ""))

# Узяли з чужої скрині/шафи: крадіжка. Бачить господар, якщо він удома й не спить.
func on_take_from_container(cid: String, item: String) -> void:
	var hi = -1
	var rx = RegEx.new()
	rx.compile("_h(\\d+)")
	var m = rx.search(cid)
	if m:
		hi = int(m.get_string(1))
	if hi < 0 or (houses.size() > hi and str(houses[hi].get("role", "")) == "home"):
		return
	var owner = house_owner(hi)
	Game.world_flags["stolen_" + cid] = int(Game.world_flags.get("stolen_" + cid, 0)) + 1
	if owner == "" or not npcs.has(owner):
		return
	var n = npcs[owner]
	var h = Game.hour()
	var at_home = n.hidden_at_home and h >= 6 and h < 22
	var in_room = in_interior and cur_int and int(cur_int["house"]) == hi
	if at_home and in_room and not player.sneaking:
		hud.show_toast(I18n.t("seen_stealing") % Data.npcs[owner].get("name", owner), "q_exclaim")
		Society.deed("theft", owner, owner)

func _witness() -> String:
	if in_interior:
		return ""
	for id in npcs.keys():
		var n = npcs[id]
		if n.visible and n.position.distance_to(player.position) < (90.0 if player.sneaking else 200.0):
			return id
	return ""

# Скриня: дім — склад гравця; чужі — з випадковим вмістом (раз, зерно = id).
func _open_chest(it) -> void:
	var cid = it.params["chest_id"]
	if not Game.containers.has(cid) and not it.params.get("home", false):
		var r = RandomNumberGenerator.new()
		r.seed = hash(cid)
		var loot = Game.container(cid)
		var pool = ["apple", "bread", "carrot", "onion", "mint", "flour", "honey", "lockpick", "salt_i", "stone"]
		for i in range(r.randi_range(1, 4)):
			var id = pool[r.randi() % pool.size()]
			loot[id] = loot.get(id, 0) + r.randi_range(1, 3)
	hud.show_chest(cid)

func _build_spots() -> void:
	info["spawn"] = Vector2(map["spawn"][0], map["spawn"][1])
	info["spots"] = {}
	for k in map["spots"].keys():
		info["spots"][k] = Vector2(map["spots"][k][0], map["spots"][k][1])
	var m = map["meadow"]
	info["meadow"] = Rect2(m[0], m[1], m[2], m[3])
	var f = map["forest"]
	info["forest_edge"] = Rect2(f[0], f[1], f[2], f[3])

const SITE_PARTS = {
	"camp": [["f_log_pile", Vector2(-26, 8)], ["f_camp_pot", Vector2(0, 0)], ["f_crates_sacks", Vector2(30, 10)]],
	"stash": [["f_barrel_lying", Vector2(-24, 6)], ["f_crates_sacks", Vector2(6, 0)], ["f_chest_side", Vector2(36, 10)]],
}

func _spawn_world_books() -> void:
	# книги, що лежать не на полицях (where = "world"): покинута стоянка або схованка біля точки spot
	for b in _books():
		var sp = str(b.get("spot", ""))
		if str(b.get("where", "shelf")) != "world" or not info["spots"].has(sp):
			continue
		var bid = str(b["id"])
		var site = str(b.get("site", "camp"))
		var o = info["spots"][sp]
		var vis = null
		for part in SITE_PARTS.get(site, SITE_PARTS["camp"]):
			var spr = _add_sprite(part[0], o + part[1])
			if vis == null:
				vis = spr
		_interactable("read", "book_find_" + bid, "f_site_" + site, o + Vector2(0, 14), {"book_id": bid}, null, 46.0)

# ---------------- Кристалічний вівтар схильності (на площі) ----------------
# Спрайти: assets/art2d/altar/altar_<стихія>.png, 8 кадрів (згасає → спалахує → згасає).
var altar_sp: Sprite
var altar_tex = {}
var altar_seq = []          # стихії, які вівтар по черзі показує після перевірки
var altar_t = -1.0          # час анімації результату (-1: спокій)
const ALTAR_SHOW = 3.2      # секунд на одну стихію

func _altar_texture(e: String):
	if not altar_tex.has(e):
		altar_tex[e] = load("res://assets/art2d/altar/altar_%s.png" % e)
	return altar_tex[e]

func _spawn_altar() -> void:
	# кристал стоїть у церкві (лор: кристали в церквах, академіях, згодом у гільдії авантюристів)
	var room = null
	for it in interiors:
		if str(it["e"].get("role", "")) == "church":
			room = it
	if room == null:
		return
	var pos: Vector2 = room["rect"].position + Vector2(563, 382)
	altar_sp = Sprite.new()
	altar_sp.centered = false
	altar_sp.hframes = 8
	altar_sp.texture = _altar_texture("light")
	altar_sp.offset = Vector2(-50, -108)
	altar_sp.position = pos
	altar_sp.scale = Vector2(0.85, 0.85)
	ysort.add_child(altar_sp)
	_circle_shape(pos + Vector2(0, -6), 12.0)
	_interactable("altar", "affinity_altar", "f_altar", pos + Vector2(0, 10), {}, null, 52.0)

# Придорожній вівтар: молитва (10 хв) дає тимчасове благословення; раз на день на вівтар.
var shrines = []

func _use_shrine(it) -> void:
	var sid = str(it.params.get("shrine_id", ""))
	if int(Game.world_flags.get("pray_" + sid, -1)) == Game.day_index():
		hud.show_toast(I18n.t("shrine_done"), "")
		return
	Game.advance_minutes(10)
	Game.world_flags["pray_" + sid] = Game.day_index()
	Game.start_blessing()
	hud.show_toast(I18n.t("bless_gain"), "crystal_blue")
	_refresh_shrines()

func _refresh_shrines(_a = null) -> void:
	for r in shrines:
		if not is_instance_valid(r["s"]):
			continue
		var on = Game.blessing_active() and int(Game.world_flags.get("pray_" + str(r["id"]), -1)) == Game.day_index()
		r["s"].texture = Art2D.sprite_tex("deco_shrine_blessed" if on else "deco_shrine")

func _use_altar() -> void:
	if altar_t >= 0.0:
		return
	var gf: Dictionary = Game.profile.get("gift", {})
	Game.profile["gift"] = gf
	gf["revealed"] = true
	altar_seq = []
	for e in gf.get("elements", []):
		altar_seq.append(str(e))
	if altar_seq.empty():
		altar_seq = ["light"]
	altar_t = 0.0
	Game.reveal_gift()

func _tick_altar(delta: float) -> void:
	if altar_sp == null:
		return
	if altar_t < 0.0:
		# спокій: ледь пульсує (кадри 0–1)
		altar_sp.texture = _altar_texture("light")
		altar_sp.frame = 1 if int(OS.get_ticks_msec() / 900) % 2 == 1 else 0
		return
	altar_t += delta
	var gf: Dictionary = Game.profile.get("gift", {})
	var none = int(gf.get("tier", 0)) == 0
	var idx = int(altar_t / ALTAR_SHOW)
	if idx >= altar_seq.size():
		altar_t = -1.0
		return
	var ph = fmod(altar_t, ALTAR_SHOW) / ALTAR_SHOW         # 0..1 в межах стихії
	altar_sp.texture = _altar_texture(altar_seq[idx])
	# аркуш — повний цикл: 0 тьмяний → 4 пік → 7 тьмяний
	var tier = int(gf.get("tier", 0))
	var f = int(ph * 8.0)
	if tier == 1:
		f = int(round(sin(ph * PI) * 3.0))                      # слабкий дар: до кадру 3
	elif tier == 0:
		f = int(round(sin(ph * PI) * 1.0))                      # без дару: ледь ворухнеться
	altar_sp.frame = clamp(f, 0, 7)

func _interactable(kind: String, id: String, label: String, pos: Vector2, params: Dictionary, visual, radius: float):
	var n = Node2D.new()
	n.set_script(Interactable2D)
	n.kind = kind
	n.node_id = id
	n.label_key = label
	n.params = params
	n.visual = visual
	n.radius = radius
	n.position = pos
	add_child(n)
	interactables.append(n)
	return n

# Меблі: тип взаємодії з data/world2d/furniture.json ("act"). Майже все можна використати.
const FURN_KIND = {"sit": "sit", "read": "read", "store": "chest", "drink": "drink", "wash": "wash", "lamp": "lamp",
	"clock": "clock", "mirror": "mirror", "look": "look", "map": "map_table", "craft": "craft", "plant": "plant",
	"wood": "woodpile", "eat": "feast", "table": "table", "cook": "hearth", "fire": "hearth", "bed": "bed"}

func _perks() -> Dictionary:
	if perks == null:
		perks = Progression.data()
	return perks

func _furniture_interactable(pr: Dictionary, spr: Sprite, hi: int, home: bool, k_store: int):
	var act = str(pr["act"])
	if act == "rug" or not FURN_KIND.has(act):
		return null
	var kind: String = FURN_KIND[act]
	var name = str(pr.get("base", str(pr["sprite"]).substr(2)))
	var params = {"furn": name, "house": hi, "home": home}
	var pos = spr.position + Vector2(0, 12)
	if pr.get("layer", "") == "wall":
		var sn = str(pr["sprite"])
		if sn.ends_with("_wl"):
			pos = spr.position + Vector2(60, 72)       # на лівій бічній стіні (перед меблями під нею)
		elif sn.ends_with("_wr"):
			pos = spr.position + Vector2(-60, 72)      # на правій бічній стіні
		else:
			pos = Vector2(spr.position.x, interior_floor_y(spr.position))
	if kind == "chest":
		var cid = str(pr["id"])
		var lvl = 0 if (home or pr.get("open", false)) else 1 + (hi + k_store) % 2
		if cid.begins_with("store_") and not home and name in ["wardrobe", "wardrobe_carved", "wardrobe_white", "dresser", "nightstand", "hutch", "china_cabinet", "corner_cupboard", "crates", "flour_sacks", "herb_dresser", "display_case", "corner_shelf"]:
			lvl = 0          # шафи й ящики без замка (але чужі — це крадіжка, якщо бачать)
		params["chest_id"] = cid
		params["lock_level"] = lvl
		params["locked"] = lvl
		params["owned"] = home
	elif kind == "bed":
		kind = "bed" if home else "bed_other"
	elif kind == "hearth" and not home:
		kind = "warm" if act == "fire" else "cook_other"
	elif kind == "sit":
		params["seat"] = spr.position + Vector2(0, -2)
		params["face"] = {"l": Vector2.LEFT, "r": Vector2.RIGHT, "up": Vector2.UP}.get(str(pr.get("face", "")), Vector2.DOWN)
	elif kind == "read":
		params["book_seed"] = abs(hash(str(pr["id"])))
	return _interactable(kind, str(pr["id"]), "f_" + name, pos, params, spr, 30.0)

func interior_floor_y(p: Vector2) -> float:
	# предмет на стіні: точка взаємодії — на підлозі під ним (перший поверх або галерея)
	for it in interiors:
		if it["rect"].has_point(p):
			var e = it["e"]
			var back = float(e.get("back_y", 0))
			var gal = e.get("gallery", [])
			if gal.size() > 0 and p.y - it["rect"].position.y < back - 90.0:
				return it["rect"].position.y + float(gal[0][1]) + 14.0
			return it["rect"].position.y + back + 16.0
	return p.y + 40.0

func _books() -> Array:
	if books.empty():
		var d = Art2D.load_json("res://data/game/books.json")
		if d:
			books = d["books"]
	return books

func _read_book(it) -> void:
	var bs = _books()
	if bs.empty():
		return
	var shelf = []
	var bid = str(it.params.get("book_id", ""))
	if bid != "":
		for i in range(bs.size()):
			if str(bs[i]["id"]) == bid:
				shelf.append(i)
	else:
		# полиці мають випадковий набір книг (деякі порожні); книги з where = "world" тут не стоять
		var pool = []
		for i in range(bs.size()):
			if str(bs[i].get("where", "shelf")) == "shelf":
				pool.append(i)
		var seed_ = int(it.params.get("book_seed", 0))
		var n = [0, 1, 2, 2, 3][seed_ % 5]
		for i in range(min(n, pool.size())):
			shelf.append(pool[(seed_ + i * 7) % pool.size()])
		if shelf.empty():
			hud.show_toast(I18n.t("shelf_empty"), "")
			return
	if shelf.empty():
		return
	reading = {"shelf": shelf, "i": 0, "page": 0}
	player.reading_pose = true
	_show_book()

func _show_book() -> void:
	var b: Dictionary = _books()[reading["shelf"][reading["i"]]]
	if hud.book_panel == null:
		var br = BookReader.new()
		hud.add_child(br)
		hud.book_panel = br
		br.connect("closed", self, "_on_book_closed")
		br.connect("other_book", self, "_on_book_other")
		br.connect("reached_end", self, "_on_book_end")
	hud.book_panel.open_book(b, reading["shelf"].size() > 1)

func _on_book_end(bid: String) -> void:
	var key = "read_" + bid
	if Game.world_flags.has(key):
		return
	var b: Dictionary = {}
	for x in _books():
		if str(x["id"]) == bid:
			b = x
	Game.world_flags[key] = 1
	Game.practice("literacy", 1.0)
	if b.has("skill"):
		Game.practice(str(b["skill"]), 3.0)
	for sk in b.get("skills", []):
		Game.practice(str(sk), 3.0)
	if b.has("loot") and Data.items.has(str(b["loot"])):
		Game.add_item(str(b["loot"]), 1, true)       # у схованці лежала й книга заклинання (раз)
	for rid in b.get("unlocks", []):
		Game.world_flags["recipe_" + str(rid)] = 1
		hud.show_toast(I18n.t("recipe_learned") % Data.item_name(str(rid)), "scroll")

func _on_book_other() -> void:
	if reading.empty():
		return
	reading["i"] = (reading["i"] + 1) % reading["shelf"].size()
	_show_book()

func _on_book_closed() -> void:
	if reading.empty():
		return
	reading = {}
	player.reading_pose = false

func _on_book_choice(id: String) -> void:
	pass

func _use_furniture(it) -> void:
	var n = str(it.params.get("furn", ""))
	match it.kind:
		"sit":
			player.set_sitting(true, it.params["seat"], it.params.get("face", Vector2.DOWN))
			hud.show_toast(I18n.t("sit_on"), "")
		"read":
			_read_book(it)
		"drink":
			Game.change_stat("hunger", 3.0)
			Game.advance_minutes(2)
			hud.show_toast(I18n.t("drink_wine" if n in ["wine_barrel", "bar_counter"] else "drink_water"), "water_bucket")
		"wash":
			Game.change_stat("cleanliness", 60.0)
			Game.advance_minutes(10)
			hud.show_toast(I18n.t("washed"), "water_bucket")
		"lamp":
			if it.visual:
				var on = not it.params.get("off", false)
				it.params["off"] = on
				it.visual.modulate = Color(0.55, 0.55, 0.6) if on else Color(1, 1, 1)
			hud.show_toast(I18n.t("lamp_off" if it.params.get("off", false) else "lamp_on"), "")
		"clock":
			hud.show_toast(I18n.t("clock_says") % [Game.hour(), int(Game.minutes) % 60], "hourglass")
		"mirror":
			if it.params.get("home", false) or house_owner(int(it.params.get("house", -1))) == "":
				hud.show_mirror()
			else:
				hud.show_toast(I18n.t("mirror_look") % str(Game.profile.get("name", "")), "")
		"look", "table":
			hud.show_toast(I18n.t("look_" + n) if I18n.has("look_" + n) else I18n.t("look_generic"), "")
		"map_table":
			hud.toggle_panel("map")
		"craft":
			if craft_data().get("stations", {}).has(n):
				var owner = house_owner(int(it.params.get("house", -1)))
				if not it.params.get("home", false) and owner != "" and Society.tier_index(owner) < 2:
					hud.show_toast(I18n.t("ask_permission") % Data.npcs[owner].get("name", owner), "q_exclaim")
					return
				open_station(n)
				return
			var sk = {"spinning_wheel": "tailoring", "anvil_stump": "smithing", "workbench": "carpentry"}.get(n, "carpentry")
			if Game.stats["stamina"] < 10.0:
				hud.show_toast(I18n.t("too_tired"), "q_exclaim")
				return
			Game.change_stat("stamina", -10.0)
			Game.advance_minutes(60)
			Game.practice(sk, 1.5)
		"plant":
			hud.show_toast(I18n.t("plant_watered"), "")
		"woodpile":
			var wid = "woodpile_" + str(it.node_id)
			if Game.node_ready(wid):
				Game.add_item("wood", 1)
				Game.node_harvested(wid, 1440)
			else:
				hud.show_toast(I18n.t("regrowing"), "hourglass")
		"feast":
			if it.params.get("home", false) or Game.rng.randf() < 0.5:
				Game.change_stat("hunger", 15.0)
				hud.show_toast(I18n.t("feast_eat"), "bread")
			else:
				hud.show_toast(I18n.t("feast_not_yours"), "q_exclaim")
		"warm":
			Game.advance_minutes(15)
			Game.change_stat("stamina", 8.0)
			Climate.warm_up(3.0)
			hud.show_toast(I18n.t("warm_up"), "")
		"cook_other":
			hud.show_toast(I18n.t("cook_not_yours"), "q_exclaim")

func _spawn_npcs() -> void:
	for id in Data.npcs.keys():
		var n = Node2D.new()
		n.set_script(NPC2D)
		n.name = "NPC_" + id
		ysort.add_child(n)
		n.setup(id, Data.npcs[id], info["spots"], road_x, road_y)
		n.rivers = map["rivers"]
		var it = Node2D.new()
		it.set_script(Interactable2D)
		it.kind = "npc"
		it.params = {"npc_id": id}
		it.radius = 48.0
		n.add_child(it)
		n.interact_node = it
		n._apply_hidden()
		interactables.append(it)
		npcs[id] = n

# ---- діти (v1.2)
const Kid2D = preload("res://scripts/world2d/kid2d.gd")
var kids = {}

func _spawn_kids() -> void:
	var d = Art2D.load_json("res://data/game/kids.json")
	if d == null:
		return
	for k in d.get("kids", []):
		var kd: Dictionary = k.duplicate()
		kd["lines"] = d.get("lines", [])
		kd["lines_rain"] = d.get("lines_rain", [])
		kd["lines_winter"] = d.get("lines_winter", [])
		kd["play_spot"] = d.get("play_spot", "well")
		_add_kid(str(k["id"]), kd, false)
	var b = d.get("baby", {})
	if not b.empty():
		for it in interiors:
			if str(it["e"].get("role", "")) == str(b.get("house_role", "")) and int(it["floor"]) == 0:
				var bd = {"name": I18n.t("baby_name"), "name_en": "Baby", "sprite": "baby_crawl", "range": b.get("range", 80), "lines": []}
				var bn = _add_kid("baby", bd, true)
				bn.position = it["rect"].position + Vector2(b["pos"][0], b["pos"][1]) * 0.86
				bn.anchor = bn.position
				bn.target = bn.position
				break
	Game.connect("hour_changed", self, "_kids_reconsider")
	Game.connect("hour_changed", self, "_refresh_shrines")
	Game.connect("weather_changed", self, "_kids_reconsider")

func _add_kid(id: String, kd: Dictionary, crawling: bool):
	var n = Node2D.new()
	n.set_script(Kid2D)
	n.name = "KID_" + id
	n.crawl = crawling
	ysort.add_child(n)
	n.setup(id, kd, info["spots"])
	var it = Node2D.new()
	it.set_script(Interactable2D)
	it.kind = "kid"
	it.params = {"kid": id, "name": kd.get("name_en", "") if I18n.lang == "en" else kd.get("name", "")}
	it.radius = 36.0
	n.add_child(it)
	n.interact_node = it
	interactables.append(it)
	kids[id] = n
	return n

func _kids_reconsider(_a = null) -> void:
	for k in kids.values():
		k.update_place()

func _update_kids() -> void:
	if player == null or not is_instance_valid(player):
		return
	for k in kids.values():
		if k.visible and k.chat_cd <= 0.0 and not k.crawl and k.position.distance_to(player.position) < 46.0 and randf() < 0.01:
			k.say(k.line(), 2.6)
			k.chat_cd = 25.0

func _talk_kid(it) -> void:
	var k = kids.get(str(it.params.get("kid", "")), null)
	if k == null:
		return
	if k.crawl:
		hud.show_toast(I18n.t("baby_coos"), "")
		return
	k.say(k.line(), 3.2)
	k.chat_cd = 12.0

func _on_sneak(on: bool) -> void:
	if hud:
		hud.show_toast(I18n.t("sneak_on" if on else "sneak_off"))

func _on_player_attack(point: Vector2, dir: Vector2, kind := "staff") -> void:
	for nid in npcs.keys():
		var nn = npcs[nid]
		if nn.visible and nn.position.distance_to(point + Vector2(0, 10)) < 20.0:
			Society.deed("attack", nid, nid)
			nn.say(I18n.t("npc_hit"))
			nn.flinch(dir)
			var w2 = _witness_except(nid)
			if w2 != "":
				Society.deed("attack", w2, nid)
			return
	if kind == "bow":
		_shoot_arrow(player.position + Vector2(0, -16), dir)
		return
	if kind == "axe" and _chop(point):
		play_fx("chips_wood", point, 12.0)
		return
	if kind == "pickaxe" and _mine(point):
		play_fx("chips_stone", point, 12.0)
		return
	# удар: шкода тваринам у радіусі зброї (формула канону), вони відскакують і тікають
	var w = Combat.weapon(_cdata(), "" if kind in ["axe", "pickaxe", "hammer"] else Game.held_weapon())
	var r = float(w.get("radius", 24.0))
	for c in creatures:
		if c.is_inside_tree() and c.alive and not c.hidden and c.position.distance_to(point) < r:
			_damage_creature(c, player.position, float(w.get("knock", 10)))
			attack_hits += 1

# Виходи з локації (кінці доріг). Відкрита локація — перехід із завантаженням; ще не створена — повідомлення.
func _build_exits() -> void:
	for ex in Regions.location(regions, Game.location).get("exits", []):
		var pos = Vector2(ex["pos"][0], ex["pos"][1])
		_interactable("travel", "exit_" + str(ex["id"]), "", pos, {"to": str(ex["to"]), "label": str(ex["en"] if I18n.lang == "en" else ex["uk"])}, null, 60.0)

func travel(to: String) -> bool:
	if not Regions.is_open(regions, to):
		hud.show_toast(I18n.t("road_closed") % Regions.name_of(regions, to), "q_exclaim")
		return false
	Game.location = to
	Game.save_game()
	Loading.go("res://scenes/world2d.tscn")
	return true

func _cdata() -> Dictionary:
	if combat_d == null:
		combat_d = Combat.data()
	return combat_d

func _spawn_creatures() -> void:
	var hares = 4 if Settings.preset != "low" else 3
	var food = []
	for it in interactables:
		if is_instance_valid(it) and it.kind in ["garden_bed", "herb"]:
			food.append(it.position)
	var list = []
	for i in range(hares):
		list.append(["hare", info["meadow"], 100 + i])
	list.append(["fox", info["forest_edge"], 77])
	for i2 in range(list.size()):
		var c = KinematicBody2D.new()
		c.set_script(Creature2D)
		ysort.add_child(c)
		c.setup(list[i2][0], list[i2][1], list[i2][2])
		c.configure(_cdata().get("creatures", {}).get(list[i2][0], {}), i2)
		c.food_spots = food
		c.connect("died", self, "_on_creature_died")
		c.connect("bit", self, "_on_creature_bit")
		creatures.append(c)
	for c2 in creatures:
		c2.others = creatures
	call_deferred("_settle_creatures")
	call_deferred("_refresh_creatures")

func _damage_creature(c, from: Vector2, knock: float) -> void:
	var wt = Game.held_weapon()
	var sk = Progression.weapon_skill(wt, _perks())
	var dmg = Combat.damage(_cdata(), Game.held_item(), wt, float(Game.skills.get(sk, 0.0)), float(c.cdef.get("defense", 0)))
	if player.weak_magic:
		dmg *= 0.5
	Quests.notify("hit", c.creature_id)
	Game.practice(sk, 0.8)
	c.take_damage(dmg, from, knock)

func _creature_flag(c) -> String:
	return "creature_%d" % c.index

func _on_creature_died(c) -> void:
	var d = c.cdef
	for item in d.get("drops", {}).keys():
		var r = d["drops"][item]
		var n = Game.rng.randi_range(int(r[0]), int(r[1]))
		if n > 0:
			Game.add_item(item, n)
	Game.practice("hunting", 1.5)
	Game.practice("butchering", 0.6)
	Quests.notify("hunt", c.creature_id)
	Game.node_harvested(_creature_flag(c), int(float(d.get("respawn_days", 2)) * 1440))
	hud.show_toast(I18n.t("hunted") % I18n.t("creature_" + c.creature_id), "q_star")

func _on_creature_bit(amount: float) -> void:
	if Game.damage_player(amount):
		hud.show_toast(I18n.t("bitten"), "q_exclaim")

# Хто з тварин активний зараз: години активності, зима (частина зайців у норах), відродження.
func _refresh_creatures() -> void:
	var h = Game.hour()
	for c in creatures:
		var act = c.cdef.get("active", [0, 24])
		var a0 = int(act[0])
		var a1 = int(act[1])
		var on = (h >= a0 and h < a1) if a0 < a1 else (h >= a0 or h < a1)
		if current_season == "winter" and c.creature_id == "hare" and c.index % 2 == 1:
			on = false
		c.set_hidden(not on)
		if not c.alive and Game.node_ready(_creature_flag(c)):
			c.revive()

func _settle_creatures() -> void:
	for c in creatures:
		c.settle()

# ================================================================ АТМОСФЕРА
func _soft_tex() -> Texture:
	return Art2D.sprite_tex("glow")

func _make_glow(p: Vector2, sc: float, alpha := 1.0) -> Sprite:
	var g = Sprite.new()
	g.texture = _soft_tex()
	g.position = p
	g.scale = Vector2(sc, sc * 0.8)
	g.material = _add_mat()
	g.set_meta("alpha", alpha)
	glow_root.add_child(g)
	return g

func _make_smoke(p: Vector2) -> CPUParticles2D:
	# Дим з димаря: клуби з'являються, ростуть, зносяться вітром і самі розчиняються.
	var s = CPUParticles2D.new()
	s.position = p
	s.texture = _soft_tex()
	s.amount = 14
	s.lifetime = 4.5
	s.lifetime_randomness = 0.3
	s.preprocess = 4.5
	s.randomness = 0.5
	s.direction = Vector2(0.15, -1)
	s.spread = 10
	s.gravity = Vector2(7, -3)
	s.initial_velocity = 16
	s.initial_velocity_random = 0.35
	s.damping = 2.0
	s.angular_velocity = 20
	s.angular_velocity_random = 1.0
	s.scale_amount = 0.15
	s.scale_amount_random = 0.35
	var grad = Gradient.new()
	grad.set_color(0, Color(0.78, 0.77, 0.80, 0.0))
	grad.set_color(1, Color(0.86, 0.86, 0.90, 0.0))
	grad.add_point(0.12, Color(0.70, 0.69, 0.72, 0.72))
	grad.add_point(0.55, Color(0.80, 0.80, 0.84, 0.36))
	s.color_ramp = grad
	var curve = Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(0.5, 1.3))
	curve.add_point(Vector2(1, 2.6))
	s.scale_amount_curve = curve
	s.local_coords = false
	s.z_index = 50
	add_child(s)
	return s

# Піч топлять зранку, ввечері, взимку та в негоду — тоді є дим; коли перестають,
# нові клуби не з'являються, а наявні самі розтають (emitting=false не обриває частинки).
func _smoke_wanted() -> bool:
	if Settings.preset == "low":
		return false
	var h = fmod(float(Game.minutes), 1440.0) / 60.0
	if current_season == "winter" or Game.weather in ["rain", "storm", "snow", "fog"]:
		return true
	return (h >= 5.5 and h < 10.0) or (h >= 17.0 and h < 23.5)

func _update_smoke() -> void:
	var on = _smoke_wanted()
	for s in smokes:
		if s.emitting != on:
			s.emitting = on

func _line_tex(w: int, h: int, col: Color) -> ImageTexture:
	var img = Image.new()
	img.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(col)
	var t = ImageTexture.new()
	t.create_from_image(img, 0)
	return t

func _build_atmosphere() -> void:
	darkness = ColorRect.new()
	darkness.name = "Darkness"
	darkness.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	darkness.material = m
	darkness.rect_size = Vector2(2400, 1400)
	var dh = Node2D.new()
	dh.z_index = 100
	add_child(dh)
	dh.add_child(darkness)
	vignette = TextureRect.new()
	vignette.texture = load("res://assets/art2d/vignette.png")
	vignette.expand = true
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm = CanvasItemMaterial.new()
	vm.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	vignette.material = vm
	dh.add_child(vignette)
	fog_rect = ColorRect.new()
	fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog_rect.rect_size = Vector2(2400, 1400)
	fog_rect.color = Color(0.8, 0.82, 0.86, 0.0)
	var fh = Node2D.new()
	fh.z_index = 102
	add_child(fh)
	fh.add_child(fog_rect)
	# погода: дощ / сніг / листопад (частинки біля камери)
	var rain = CPUParticles2D.new()
	rain.texture = _line_tex(1, 9, Color(0.75, 0.82, 0.95, 0.55))
	rain.amount = 260
	rain.lifetime = 0.8
	rain.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	rain.emission_rect_extents = Vector2(760, 20)
	rain.direction = Vector2(0.15, 1)
	rain.spread = 2
	rain.gravity = Vector2(0, 0)
	rain.initial_velocity = 900
	rain.z_index = 103
	particles["rain"] = rain
	var snow = CPUParticles2D.new()
	snow.texture = _line_tex(2, 2, Color(1, 1, 1, 0.9))
	snow.amount = 220
	snow.lifetime = 7.0
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(760, 20)
	snow.direction = Vector2(0.2, 1)
	snow.spread = 25
	snow.gravity = Vector2(4, 10)
	snow.initial_velocity = 60
	snow.initial_velocity_random = 0.5
	snow.preprocess = 7.0
	snow.z_index = 103
	particles["snow"] = snow
	var leaves = CPUParticles2D.new()
	leaves.texture = _line_tex(3, 2, Color(1, 1, 1, 1))
	leaves.amount = 26
	leaves.lifetime = 9.0
	leaves.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	leaves.emission_rect_extents = Vector2(760, 420)
	leaves.direction = Vector2(1, 0.4)
	leaves.spread = 30
	leaves.gravity = Vector2(4, 8)
	leaves.initial_velocity = 22
	leaves.angular_velocity = 90
	leaves.angular_velocity_random = 1.0
	leaves.preprocess = 9.0
	var lg = Gradient.new()
	lg.offsets = PoolRealArray([0.0, 0.15, 0.85, 1.0])
	lg.colors = PoolColorArray([Color(0.95, 0.55, 0.15, 0.0), Color(0.95, 0.6, 0.18, 1.0), Color(0.85, 0.35, 0.12, 1.0), Color(0.85, 0.35, 0.12, 0.0)])
	leaves.color_ramp = lg
	leaves.z_index = 99
	particles["leaves"] = leaves
	for k in particles.keys():
		particles[k].emitting = false
		add_child(particles[k])

func _view_rect() -> Rect2:
	var vs = get_viewport_rect().size * camera.zoom
	return Rect2(camera.get_camera_screen_center() - vs / 2.0, vs)

func _place_screen_fx() -> void:
	var r = _view_rect().grow(40)
	darkness.rect_position = r.position
	darkness.rect_size = r.size
	vignette.rect_position = r.position
	vignette.rect_size = r.size
	vignette.visible = Settings.preset != "low"
	fog_rect.rect_position = r.position
	fog_rect.rect_size = r.size
	var c = r.position + r.size / 2.0
	particles["rain"].position = Vector2(c.x, r.position.y - 10)
	particles["snow"].position = Vector2(c.x, r.position.y - 10)
	particles["leaves"].position = c


# ---------------------------------------------------------------- сонце й тіні
const Sun = preload("res://scripts/systems/sun.gd")
const SHADOW_KINDS = ["statue", "shrine", "tree", "house", "well", "stall", "rock", "lamp", "barrel", "crate", "sack", "scarecrow", "sign_bread",
	"forge", "weapon_rack", "cloth_rack", "fish_dryer", "fish_crates", "fish_traps", "sawhorse", "spice_barrels", "lumber_rack",
	"anvil", "quench", "coal_crate", "rod_rack"]
const BookReader = preload("res://scripts/ui/book_reader.gd")
const SHADOW_SHADER = """shader_type canvas_item;
uniform vec2 dir = vec2(-1.0, 0.0);
uniform float strength = 0.4;
void vertex() {
	float h = max(0.0, -VERTEX.y);
	VERTEX = vec2(VERTEX.x + dir.x * h, dir.y * h + max(VERTEX.y, 0.0));
}
void fragment() {
	COLOR = vec4(0.0, 0.0, 0.0, texture(TEXTURE, UV).a * strength);
}"""

func _build_shadow_layer() -> void:
	shadow_root = Node2D.new()
	shadow_root.name = "Shadows"
	add_child(shadow_root)
	var sh = Shader.new()
	sh.code = SHADOW_SHADER
	shadow_mat = ShaderMaterial.new()
	shadow_mat.shader = sh

func _add_shadow(src: Sprite) -> void:
	if not Settings.p("shadows"):
		return
	var sh = Sprite.new()
	sh.material = shadow_mat
	shadow_root.add_child(sh)
	sh.position = src.position
	_sync_shadow(src, sh)
	src.set_meta("shadow", sh)
	shadows.append([src, sh])

func _sync_shadow(src: Sprite, sh: Sprite) -> void:
	sh.texture = src.texture
	sh.centered = src.centered
	sh.offset = src.offset
	sh.hframes = src.hframes
	sh.vframes = src.vframes
	sh.frame = src.frame
	sh.flip_h = src.flip_h
	sh.visible = src.visible

func _sync_all_shadows() -> void:
	for e in shadows:
		_sync_shadow(e[0], e[1])

func _update_sun() -> void:
	var h = Game.minutes / 60.0
	var cloud = {"rain": 0.3, "storm": 0.12, "fog": 0.35, "snow": 0.5, "wind": 0.9}.get(Game.weather, 1.0)
	sun_state = Sun.state(h, Game.season_key(), cloud)
	var shear: float = sun_state["shear"]
	var d: Vector2 = sun_state["shadow"]
	var k = 0.0 if in_interior else float(sun_state["strength"])
	if shadow_mat:
		shadow_mat.set_shader_param("dir", Vector2(d.x * shear, d.y * shear * 0.5 - 0.2))
		shadow_mat.set_shader_param("strength", 0.5 * k)
	if shadow_root:
		shadow_root.visible = not in_interior and k > 0.01
	# круглі тіні під ногами: подовжуються й зсуваються від сонця
	for n in get_tree().get_nodes_in_group("blob_shadow"):
		if in_interior:
			n.position = Vector2.ZERO
			n.rotation = 0.0
			n.scale = n.get_meta("base_scale", Vector2.ONE)
			n.modulate.a = 0.5
		else:
			var v = Vector2(d.x, d.y * 0.5)
			n.position = v * (3.0 + 9.0 * shear) * k
			n.rotation = v.angle()
			n.scale = n.get_meta("base_scale", Vector2.ONE) * Vector2(1.0 + shear * 0.9 * k, 1.0)
			n.modulate.a = 0.22 + 0.3 * k

# Ключові кадри доби: [година, колір множення (освітлення)]
const DAY_KEYS = [
	[0.0, Color(0.20, 0.24, 0.42)],
	[4.5, Color(0.24, 0.27, 0.46)],
	[6.0, Color(0.62, 0.50, 0.56)],
	[7.5, Color(0.98, 0.86, 0.76)],
	[10.0, Color(1.0, 1.0, 1.0)],
	[16.0, Color(1.0, 0.98, 0.94)],
	[18.0, Color(1.0, 0.82, 0.64)],
	[19.5, Color(0.72, 0.52, 0.54)],
	[21.0, Color(0.32, 0.32, 0.52)],
	[24.0, Color(0.20, 0.24, 0.42)],
]
const SEASON_TINT = {"spring": Color(1.0, 1.0, 1.0), "summer": Color(1.02, 1.01, 0.96),
	"autumn": Color(1.04, 0.96, 0.86), "winter": Color(0.9, 0.95, 1.06)}

func update_time() -> void:
	var h = Sun.warp(Game.minutes / 60.0, Game.season_key())
	var col: Color = DAY_KEYS[0][1]
	for i in range(DAY_KEYS.size() - 1):
		if h >= DAY_KEYS[i][0] and h <= DAY_KEYS[i + 1][0]:
			var t = (h - DAY_KEYS[i][0]) / max(0.001, DAY_KEYS[i + 1][0] - DAY_KEYS[i][0])
			col = DAY_KEYS[i][1].linear_interpolate(DAY_KEYS[i + 1][1], t)
			break
	var st: Color = SEASON_TINT.get(Game.season_key(), Color(1, 1, 1))
	col = Color(min(col.r * st.r, 1.0), min(col.g * st.g, 1.0), min(col.b * st.b, 1.0))
	var dim = {"rain": 0.72, "storm": 0.58, "fog": 0.85, "snow": 0.9, "wind": 0.95}.get(Game.weather, 1.0)
	col = Color(col.r * dim, col.g * dim, col.b * (dim * 0.5 + 0.5))
	night = clamp((0.8 - (col.r + col.g + col.b) / 3.0) / 0.45, 0.0, 1.0)
	if in_interior:
		col = Color(1.0, 0.97, 0.92)
		night = 1.0
	ambient = col
	darkness.color = col
	var lights_on = night if not in_interior else 0.0
	for l in lit_sprites:
		l.modulate = Color(1, 1, 1, lights_on * 0.95 + (0.08 if Game.weather != "clear" else 0.0) * (1.0 - lights_on))
	var glow_k = 0.85 if Settings.p("lights") or Settings.preset != "low" else 0.5
	for g in lamp_glows:
		g.modulate = Color(1, 1, 1, lights_on * glow_k * float(g.get_meta("alpha")))
	for c in glow_root.get_children():
		if c.has_meta("interior"):
			c.visible = in_interior
	_update_sun()

# ================================================================ ЗВУКИ АТМОСФЕРИ
# Дощ, вітер, річка, вогонь — петлі, гучність за погодою і місцем; гроза — спалах і грім із затримкою.
var amb = {}
var amb_vol = {}
var lightning_t = 8.0
var thunder_queue = []        # [секунд до грому, гучність]
var flash_rect: ColorRect
var flash_a = 0.0
var flash_seq = []

func _build_ambience() -> void:
	for k in ["rain", "wind", "river", "fire"]:
		var p = AudioStreamPlayer.new()
		p.stream = load("res://assets/audio/amb_%s.ogg" % k)
		if p.stream and "loop" in p.stream:
			p.stream.loop = true
		p.volume_db = -80.0
		add_child(p)
		amb[k] = p
		amb_vol[k] = 0.0
	var t = AudioStreamPlayer.new()
	t.name = "Thunder"
	add_child(t)
	amb["thunder"] = t
	var cl = CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	flash_rect = ColorRect.new()
	flash_rect.color = Color(0.92, 0.95, 1.0, 0.0)
	flash_rect.anchor_right = 1.0
	flash_rect.anchor_bottom = 1.0
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(flash_rect)

func _amb_targets() -> Dictionary:
	var w = Game.weather
	var tg = {"rain": 0.0, "wind": 0.07, "river": 0.0, "fire": 0.0}
	if w == "rain":
		tg["rain"] = 0.55
	elif w == "storm":
		tg["rain"] = 0.8
	tg["wind"] = {"wind": 0.5, "storm": 0.6, "snow": 0.28, "rain": 0.18}.get(w, 0.07)
	if current_season == "winter":
		tg["wind"] += 0.06
	if player == null or menu_mode:
		return tg
	var pp: Vector2 = player.position
	if in_interior:
		tg["rain"] *= 0.3
		tg["wind"] *= 0.25
		if cur_int and cur_int["e"].has("hearth"):
			var h = cur_int["e"]["hearth"]
			var d = pp.distance_to(interior_rect.position + Vector2(h[0], h[1] - 40))
			tg["fire"] = 0.55 * clamp(1.0 - d / 360.0, 0.15, 1.0)
	elif current_season != "winter":
		var dmin = 99999.0
		for r in map["rivers"]:
			var dx = 0.0
			if pp.x < r[0]:
				dx = r[0] - pp.x
			elif pp.x > r[1]:
				dx = pp.x - r[1]
			dmin = min(dmin, dx)
		var wfd = pp.distance_to(Vector2((map["rivers"][1][0] + map["rivers"][1][1]) / 2.0, map["waterfall_y"]))
		var v = pow(clamp(1.0 - dmin / 340.0, 0.0, 1.0), 2) * 0.45
		v = max(v, pow(clamp(1.0 - wfd / 420.0, 0.0, 1.0), 2) * 0.8)
		tg["river"] = v
	return tg

func _update_ambience(delta: float) -> void:
	if amb.empty():
		return
	var tg = _amb_targets()
	for k in tg.keys():
		amb_vol[k] = move_toward(amb_vol[k], tg[k], delta * 0.6)
		var p: AudioStreamPlayer = amb[k]
		var v = amb_vol[k]
		if v > 0.005:
			p.volume_db = linear2db(v)
			if not p.playing:
				p.play(randf() * 8.0)
		elif p.playing:
			p.stop()
	# гроза: блискавка, потім грім (затримка = відстань)
	if Game.weather == "storm" and not menu_mode:
		lightning_t -= delta
		if lightning_t <= 0.0:
			lightning_t = rand_range(7.0, 18.0)
			strike_lightning()
	var i = thunder_queue.size() - 1
	while i >= 0:
		thunder_queue[i][0] -= delta
		if thunder_queue[i][0] <= 0.0:
			var th: AudioStreamPlayer = amb["thunder"]
			th.stream = load("res://assets/audio/amb_thunder%d.ogg" % (1 + randi() % 2))
			th.pitch_scale = rand_range(0.85, 1.08)
			th.volume_db = linear2db(thunder_queue[i][1] * (0.4 if in_interior else 1.0))
			th.play()
			thunder_queue.remove(i)
		i -= 1
	# спалах: подвійне мерехтіння
	if flash_seq.size() > 0:
		flash_seq[0][0] -= delta
		if flash_seq[0][0] <= 0.0:
			flash_a = flash_seq[0][1]
			flash_seq.pop_front()
	flash_a = max(0.0, flash_a - delta * 2.6)
	flash_rect.color.a = flash_a * (0.35 if in_interior else 1.0)

# Курсор світу: що під мишею — те й показує (говорити, зібрати, замок, кайло, удар…)
func _update_cursor() -> void:
	if menu_mode or hud == null or player == null:
		return
	if busy:
		Cursors.set_world("wait")
		return
	if hud.any_panel_open() or hud.dialogue_panel.visible:
		Cursors.set_world("arrow")
		return
	var m = get_global_mouse_position()
	var best = null
	var bd = 34.0
	for it in interactables:
		if not is_instance_valid(it) or not it.is_inside_tree():
			continue
		var n = it
		if it.kind == "npc" and npcs.has(it.params.get("npc_id", "")):
			var np = npcs[it.params["npc_id"]]
			if not np.visible:
				continue
			if m.distance_to(np.position + Vector2(0, -28)) < bd:
				best = it
				bd = m.distance_to(np.position + Vector2(0, -28))
			continue
		var d = m.distance_to(n.global_position + Vector2(0, -10))
		if d < bd:
			bd = d
			best = it
	var c = "arrow"
	if best:
		match best.kind:
			"npc":
				c = "talk"
			"rock":
				c = "pickaxe"
			"well":
				c = "water"
			"garden_bed":
				c = "scythe"
			"door_in", "chest":
				c = "lock" if int(best.params.get("locked", 0)) > 0 else "hand"
			"bed_other":
				c = "no"
			_:
				c = "hand"
		if best.params.has("regrow_minutes") and not best.is_ready():
			c = "wait"
	else:
		for cr in creatures:
			if cr.is_inside_tree() and m.distance_to(cr.position + Vector2(0, -8)) < 22.0:
				c = "staff" if Game.held_weapon() == "staff" else "fist"
				break
	Cursors.set_world(c)

func amb_targets_for_test() -> Dictionary:
	return _amb_targets()

func strike_lightning() -> void:
	var dist = rand_range(0.3, 1.0)                  # 0.3 — близько, 1 — далеко
	flash_seq = [[0.0, 0.75 * (1.2 - dist)], [0.09, 0.15], [0.16, 0.6 * (1.2 - dist)]]
	thunder_queue.append([0.4 + dist * 2.8, clamp(1.15 - dist * 0.6, 0.3, 1.0)])

# Гойдання від вітру: кадри з аркушів автора (0-1-2-3-2-1), кожен об'єкт зі своєю фазою.
# У негоду вітер сильніший — кадри міняються швидше.
var _sway_last = -1
var _sway_list = []
var _frame_n = 0

func _update_sway(delta: float) -> void:
	var fps = 2.2
	if Game.weather in ["rain", "storm", "snow"]:
		fps = 4.0
	if Game.weather == "storm":
		fps = 6.0
	sway_t += delta * fps
	var base = int(sway_t)
	if base == _sway_last:
		return                       # кадр гойдання змінюється 2–6 разів на секунду, а не щокадру
	_sway_last = base
	if _sway_list.empty():
		for e in seasonal:
			if e[0].get_meta("sway") if e[0].has_meta("sway") else false:
				_sway_list.append(e[0])
	var vr = _view_rect().grow(120)
	for sp in _sway_list:
		if sp.hframes > 1 and vr.has_point(sp.global_position):
			sp.frame = SWAY[(base + int(sp.get_meta("phase"))) % 6] % sp.hframes
			if sp.has_meta("shadow"):
				sp.get_meta("shadow").frame = sp.frame

func update_season() -> void:
	var key = Game.season_key()
	if key != current_season:
		current_season = key
		_sway_list = []
		_sway_last = -1
		ground.texture = Art2D.tex("res://assets/art2d/ground_%s.png" % key)
		for e in seasonal:
			var n = e[1].replace("{s}", key)
			if Art2D.has(n):
				Art2D.set_sprite(e[0], n)
				if e[0].has_meta("seasonal_hide"):
					e[0].visible = true
			elif e[0].has_meta("seasonal_hide"):
				e[0].visible = false
		for e in seasonal_lit:
			var n2 = e[1].replace("{s}", key)
			e[0].texture = Art2D.sprite_tex(n2)
	for e in season_only:
		e[0].visible = e[1] == key
	_sync_all_shadows()
	ground_mat.set_shader_param("flow", 0.0 if key == "winter" else 1.0)
	for wf in waterfalls:
		wf.visible = key != "winter"
	_refresh_resources()
	update_weather()

func update_weather() -> void:
	var w = Game.weather
	var low = Settings.preset == "low"
	particles["rain"].emitting = w in ["rain", "storm"]
	particles["rain"].amount = (140 if low else 260) * (2 if w == "storm" else 1)
	particles["snow"].emitting = w == "snow" or (current_season == "winter" and w == "clear" and false)
	particles["leaves"].emitting = current_season == "autumn" and not (w in ["rain", "storm"]) and not low and not in_interior
	if in_interior:
		particles["rain"].emitting = false
		particles["snow"].emitting = false
	for k in particles.keys():
		particles[k].visible = particles[k].emitting
	fog_rect.color.a = 0.32 if w == "fog" and not in_interior else 0.0
	_update_smoke()

func apply_quality() -> void:
	update_weather()
	update_time()

# ================================================================ ЦИКЛ
var wf_t = 0.0

func _process(delta: float) -> void:
	_tick_altar(delta)
	wf_t += delta * 10.0
	for wf in waterfalls:
		wf.frame = int(wf_t) % 4
	fire_t += delta * 11.0
	for i in range(fires.size()):
		fires[i].frame = (int(fire_t) + i * 3) % 8
		fire_glows[i].modulate.a = 0.45 + 0.12 * sin(fire_t * 0.9 + i)
	_update_sway(delta)
	_update_ambience(delta)
	_update_fishing(delta)
	_update_fx(delta)
	_update_social(delta)
	_update_kids()
	_update_banisters()
	_frame_n += 1
	if _frame_n % 3 == 0:
		_update_cursor()
	if menu_mode:
		menu_t += delta
		camera.position = Vector2(1180 + sin(menu_t * 0.05) * 140.0, 700 + cos(menu_t * 0.04) * 60.0)
		_place_screen_fx()
		return
	if in_interior:
		camera.position = interior_rect.position + interior_rect.size / 2.0
	else:
		camera.position = player.position + Vector2(0, -20)
	var locked: bool = hud.dialogue_panel.visible or hud.any_panel_open() or busy
	player.input_enabled = not locked
	_place_screen_fx()
	if _frame_n % 2 == 0 or Input.is_action_just_pressed("interact"):
		_update_prompt()
	_update_occluders(delta)

var _alpha_cache = {}

func _alpha_image(t: Texture) -> Image:
	var k = t.resource_path
	if not _alpha_cache.has(k):
		var img = t.get_data()
		if img and not img.is_empty():
			img.lock()
		else:
			img = null
		_alpha_cache[k] = img
	return _alpha_cache[k]

# Чи перекриває непрозорий піксель спрайта тіло гравця (кілька точок від ніг до голови)
func _covers_player(s: Sprite, pp: Vector2) -> bool:
	var fs = s.texture.get_size() / Vector2(s.hframes, s.vframes)
	var r = Rect2(s.position + s.offset, fs)
	if not r.intersects(Rect2(pp + Vector2(-10, -56), Vector2(20, 56))):
		return false
	var img = _alpha_image(s.texture)
	for o in [Vector2(0, -44), Vector2(0, -26), Vector2(-6, -34), Vector2(6, -34), Vector2(0, -10)]:
		var q = pp + o - r.position
		if q.x < 0 or q.y < 0 or q.x >= r.size.x or q.y >= r.size.y:
			continue
		q.x += (s.frame % s.hframes) * fs.x
		if img == null or img.get_pixel(int(q.x), int(q.y)).a > 0.5:
			return true
	return false

func _update_occluders(delta: float) -> void:
	var pp: Vector2 = player.position
	for s in occluders:
		var target = 1.0
		if s.position.y > pp.y and abs(s.position.x - pp.x) < 200 and s.position.y - pp.y < 300:
			if _covers_player(s, pp):
				target = 0.42
		var a = s.modulate.a
		if abs(a - target) > 0.01:
			s.modulate.a = move_toward(a, target, delta * 3.0)
			if s.has_meta("lit"):
				s.get_meta("lit").self_modulate.a = s.modulate.a

func _update_prompt() -> void:
	var best = null
	var best_d = 99999.0
	var pp: Vector2 = player.global_position
	for it in interactables:
		if not is_instance_valid(it) or not it.enabled or not it.is_visible_in_tree():
			continue
		var d = it.global_position.distance_to(pp)
		if d < it.radius and d < best_d:
			best = it
			best_d = d
	current_interactable = best
	if best and not hud.dialogue_panel.visible and not hud.any_panel_open():
		hud.set_prompt(best.prompt())
	else:
		hud.set_prompt("")

func _unhandled_input(event: InputEvent) -> void:
	if menu_mode or hud == null:
		return
	if build != null and build.active:
		return
	if event.is_action_pressed("pause"):
		if hud.dialogue_panel.visible:
			_end_dialogue()
		elif hud.any_panel_open():
			hud.close_panels()
		else:
			hud.toggle_panel("pause")
		get_tree().set_input_as_handled()
		return
	if get_tree().paused:
		return
	if event.is_action_pressed("interact") and not hud.dialogue_panel.visible and not hud.any_panel_open():
		if current_interactable:
			interact(current_interactable)
			get_tree().set_input_as_handled()
	elif event.is_action_pressed("inventory") and not hud.dialogue_panel.visible:
		hud.toggle_panel("inventory")
	elif event.is_action_pressed("skills") and not hud.dialogue_panel.visible:
		hud.toggle_panel("skills")
	elif event.is_action_pressed("build") and not hud.dialogue_panel.visible and not hud.any_panel_open():
		build.toggle()
	elif event.is_action_pressed("journal") and not hud.dialogue_panel.visible:
		hud.toggle_panel("journal")
	elif event.is_action_pressed("map") and not hud.dialogue_panel.visible:
		hud.toggle_panel("map")
	elif event.is_action_pressed("quicksave"):
		Game.save_game()
	elif event.is_action_pressed("quickload"):
		_load_game()
	elif event.is_action_pressed("debug_overlay"):
		hud.toggle_debug()
	elif event.is_action_pressed("debug_season"):
		Game.set_season((Game.season() + 1) % 4)
	elif event.is_action_pressed("debug_weather"):
		Game.cycle_weather_debug()
	elif event.is_action_pressed("debug_time"):
		Game.set_time(fmod(Game.hour() + 3, 24))
	elif event.is_action_pressed("cast") and not hud.dialogue_panel.visible and not hud.any_panel_open():
		_cast_selected()
	elif event.is_action_pressed("spell_next") and not hud.any_panel_open():
		Spells.cycle(1)
	elif event.is_action_pressed("spell_prev") and not hud.any_panel_open():
		Spells.cycle(-1)
	elif event.is_action_pressed("use_held") and not hud.dialogue_panel.visible and not hud.any_panel_open():
		var held = Game.held_item()
		if str(Data.items.get(held, {}).get("tool", "")) == "rod":
			_on_use_tool("rod")
		elif held != "" and Game.use_item(held):
			hud.refresh_inventory()
	else:
		for i in range(Game.HOTBAR_SIZE):
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				hud.select_hotbar(i)
				var held2 = Game.held_item()
				if held2 != "":
					hud.show_toast(Data.item_name(held2), str(Data.items.get(held2, {}).get("icon", "")))

# ================================================================ МАГІЯ
var spell_fx = null

func _ensure_spell_fx() -> void:
	if spell_fx == null:
		spell_fx = load("res://scripts/world2d/spell_fx.gd").new()
		spell_fx.world = self
		add_child(spell_fx)

func _cast_selected() -> void:
	var id = Spells.selected_id()
	if id == "":
		hud.show_toast(I18n.t("spell_none"), "")
		return
	var why = Spells.try_cast(id)
	if why != "":
		hud.show_toast(I18n.t("spell_" + why) % Spells.name_of(id) if why == "not_impl" else I18n.t("spell_" + why), "")

# Ефект заклинання: кожне робиться окремою функцією _spell_<id>(spec, power), коли воно готове.
func _on_spell_cast(id: String, spec: Dictionary, power: float) -> void:
	_ensure_spell_fx()
	if spell_fx != null and spell_fx.has_cast(id):
		spell_fx.cast(id, spec, power)
	elif has_method("_spell_" + id):
		call("_spell_" + id, spec, power)

# Спільні помічники для ефектів: найближчі істоти в радіусі та шкода з відкидом.
func spell_targets(center: Vector2, radius: float) -> Array:
	var out = []
	for c in creatures:
		if c.alive and not c.hidden and c.position.distance_to(center) <= radius:
			out.append(c)
	return out

func spell_hurt(c, amount: float, from: Vector2, knock := 12.0) -> bool:
	return c.take_damage(amount, from, knock)

# ================================================================ ВЗАЄМОДІЯ
func interact(it) -> void:
	match it.kind:
		"apple_tree", "garden_bed", "herb", "rock":
			_gather(it)
		"altar":
			_use_altar()
		"shrine":
			_use_shrine(it)
		"well":
			Game.add_item("water_clean", 1)
			Game.change_stat("cleanliness", 100.0)
			hud.show_toast(I18n.t("washed"), "water_bucket")
		"door_in":
			var hi = int(it.params["house"])
			var lvl = door_lock_level(hi)
			if lvl > 0:
				try_pick_lock("door_h%d" % hi, lvl)
			else:
				_enter_house(hi)
		"door_out":
			_exit_house()
		"stairs":
			_enter_house(int(it.params["house"]), int(it.params["to_floor"]))
		"chest":
			var cl = int(it.params.get("locked", 0))
			if cl > 0:
				if try_pick_lock(it.params["chest_id"], cl):
					_open_chest(it)
			else:
				_open_chest(it)
		"bed_other":
			hud.show_toast(I18n.t("not_your_bed"), "q_exclaim")
		"bed":
			_sleep()
		"hearth":
			_open_cooking()
		"travel":
			travel(str(it.params["to"]))
		"sit", "read", "drink", "wash", "lamp", "clock", "mirror", "look", "table", "map_table", "craft", "plant", "woodpile", "feast", "warm", "cook_other":
			_use_furniture(it)
		"npc":
			_start_dialogue(it.params["npc_id"])
		"kid":
			_talk_kid(it)

func _gather(it) -> void:
	if not it.is_ready():
		hud.show_toast(I18n.t("regrowing"), "hourglass")
		return
	if not Climate.grows_now(str(it.params.get("item", ""))):
		hud.show_toast(I18n.t("not_growing_season"), "snowflake")
		return
	var cost = 6.0
	if Game.stats["stamina"] < cost:
		hud.show_toast(I18n.t("too_tired"), "q_exclaim")
		return
	Game.change_stat("stamina", -cost)
	var item: String = it.params["item"]
	var n = int(it.params.get("count", 1))
	if str(it.params.get("skill", "")) == "farming":
		n += Progression.farming_bonus()
	if Game.rng.randf() < float(Game.attributes.get("luck", 5)) / 50.0:
		n += 1
	Game.add_item(item, n)
	Game.practice(it.params.get("skill", "farming"), float(it.params.get("difficulty", 1.0)))
	Game.node_harvested(it.node_id, Climate.regrow_minutes(str(it.params.get("item", "")), int(it.params.get("regrow_minutes", 1440))))
	it.refresh_visual()
	Game.advance_minutes(5)

func _refresh_resources() -> void:
	for it in interactables:
		if is_instance_valid(it) and it.has_method("refresh_visual"):
			it.refresh_visual()
	_refresh_trees()

# ================================================================ РУБАННЯ, КАМІНЬ, РИБАЛЬСТВО
func _refresh_trees() -> void:
	for t in trees:
		var stump = not Game.node_ready(t["id"])
		var want = ("stump_" + t["pat"].substr(5)) if stump else t["pat"]
		if t["entry"][1] != want:
			t["entry"][1] = want
			var n = want.replace("{s}", current_season if current_season != "" else Game.season_key())
			if Art2D.has(n):
				Art2D.set_sprite(t["s"], n)
			if stump:
				occluders.erase(t["s"])
				t["s"].modulate.a = 1.0
			elif not occluders.has(t["s"]):
				occluders.append(t["s"])
			if not stump:
				tree_hp.erase(t["id"])

func _shake(s: Sprite) -> void:
	var tw = Tween.new()
	add_child(tw)
	var x0 = s.position.x
	tw.interpolate_property(s, "position:x", x0 + 3, x0, 0.25, Tween.TRANS_ELASTIC, Tween.EASE_OUT)
	tw.start()
	yield(tw, "tween_all_completed")
	tw.queue_free()

func _chop(point: Vector2) -> bool:
	var best = null
	var bd = 30.0
	for t in trees:
		var d = point.distance_to(t["pos"] + Vector2(0, -10))
		if d < bd and Game.node_ready(t["id"]):
			bd = d
			best = t
	if best == null:
		return false
	_shake(best["s"])
	var hp = int(tree_hp.get(best["id"], 3 + (1 if best["pat"].find("pine") < 0 else 0))) - 1
	Game.practice("woodcutting", 0.4)
	if hp > 0:
		tree_hp[best["id"]] = hp
		return true
	var n = 2 + Game.rng.randi() % 2 + int(float(Game.skills.get("woodcutting", 0.0)) / 25.0)
	Game.add_item("wood", n)
	Quests.notify("chop", "", 1)
	Game.practice("woodcutting", 1.5)
	Game.node_harvested(best["id"], 1440 * 4)
	_refresh_trees()
	return true

func _mine(point: Vector2) -> bool:
	var best = null
	var bd = 34.0
	for r in rocks:
		var d = point.distance_to(r["pos"] + Vector2(0, -8))
		if d < bd:
			bd = d
			best = r
	if best == null:
		return false
	if not Game.node_ready(best["id"]):
		hud.show_toast(I18n.t("rock_spent"), "hourglass")
		return true
	_shake(best["s"])
	var hp = int(rock_hp.get(best["id"], 3 if best["big"] else 2)) - 1
	Game.practice("mining", 0.4)
	if hp > 0:
		rock_hp[best["id"]] = hp
		return true
	rock_hp.erase(best["id"])
	Game.add_item("stone", 1 + Game.rng.randi() % (3 if best["big"] else 2) + Progression.mining_bonus())
	if Game.rng.randf() < Progression.coal_chance() + (0.25 if Society.tip_active("coal_luck") else 0.0):
		Game.add_item("coal", 1)
	Game.practice("mining", 1.2)
	Quests.notify("mine", "", 1)
	Game.node_harvested(best["id"], 720)
	return true

func is_water(p: Vector2) -> bool:
	if current_season == "winter" or in_interior:
		return false
	if p.y >= map["road_ew"][0] - 6 and p.y <= map["road_ew"][1] + 6:
		return false
	for r in map["rivers"]:
		if p.x > r[0] + 4 and p.x < r[1] - 4:
			return true
	return false

func _on_use_tool(tl: String) -> void:
	if tl != "rod":
		return
	if not fishing.empty():
		_reel()
		return
	if current_season == "winter" and not in_interior:
		hud.show_toast(I18n.t("river_frozen"), "snowflake")
		return
	var d = player.facing_dir()
	var target = Vector2.ZERO
	for dist in [56, 80, 40, 100]:
		var q = player.position + d * dist + Vector2(0, -4)
		if is_water(q):
			target = q
			break
	if target == Vector2.ZERO:
		hud.show_toast(I18n.t("need_water"), "q_exclaim")
		return
	player.busy_tool = true
	player.held.start_swing()
	var b = Sprite.new()
	b.texture = Art2D.sprite_tex("bobber")
	b.position = target
	b.z_index = 40
	add_child(b)
	var sk = float(Game.skills.get("fishing", 0.0))
	fishing = {"phase": "wait", "t": rand_range(2.5, 7.0) * (1.0 - sk * 0.004), "b": b, "base": target, "tt": 0.0}
	play_fx("splash_anim", target + Vector2(0, 2), 9.0)
	hud.show_toast(I18n.t("cast_line"), "fish")

func _update_fishing(delta: float) -> void:
	if fishing.empty():
		return
	fishing["t"] -= delta
	fishing["tt"] += delta
	var b: Sprite = fishing["b"]
	if fishing["phase"] == "wait":
		b.position = fishing["base"] + Vector2(0, sin(fishing["tt"] * 2.2) * 1.2)
		if fishing["t"] <= 0.0:
			fishing["phase"] = "bite"
			fishing["t"] = 0.9 + float(Game.skills.get("fishing", 0.0)) * 0.012
			hud.show_toast(I18n.t("fish_bite"), "q_exclaim")
			play_fx("splash_anim", fishing["base"] + Vector2(0, 3), 12.0)
	elif fishing["phase"] == "bite":
		b.position = fishing["base"] + Vector2(0, 4 + sin(fishing["tt"] * 30.0) * 1.5)
		if fishing["t"] <= 0.0:
			hud.show_toast(I18n.t("fish_escaped"), "fish")
			_end_fishing()
	if player.position.distance_to(fishing["base"]) > 130.0:
		_end_fishing()

func force_bite() -> void:
	if not fishing.empty():
		fishing["phase"] = "bite"
		fishing["t"] = 1.0

func _reel() -> void:
	if fishing["phase"] == "bite":
		var sk = float(Game.skills.get("fishing", 0.0))
		var table = [["fish_carp", 30.0], ["fish_perch", 30.0], ["fish_trout", 15.0 + sk * 0.1], ["fish_pike", 12.0 + sk * 0.1],
			["fish_catfish", 8.0 + sk * 0.1], ["fish_eel", 4.0 + sk * 0.08], ["fish_gold", 0.5 + sk * 0.02]]
		var allowed = []
		for e0 in table:
			if Progression.fish_allowed(e0[0], _perks()):
				allowed.append([e0[0], float(e0[1]) * Climate.fish_weight(e0[0]) * (1.3 if Society.tip_active("fish_luck") and e0[0] == "fish_trout" else 1.0)])
		table = allowed
		var tot = 0.0
		for e in table:
			tot += e[1]
		var r = Game.rng.randf() * tot
		var fish = "fish_carp"
		for e in table:
			r -= e[1]
			if r <= 0.0:
				fish = e[0]
				break
		Game.add_item(fish, 2 if sk >= 60 and Game.rng.randf() < 0.15 else 1)
		play_fx("splash_anim", fishing["base"], 10.0)
		Quests.notify("catch", fish, 1)
		Game.practice("fishing", 1.5)
		last_catch = fish
	else:
		hud.show_toast(I18n.t("empty_hook"), "fish")
	_end_fishing()

func _end_fishing() -> void:
	if not fishing.empty():
		fishing["b"].queue_free()
	fishing = {}
	if player:
		player.busy_tool = false

# ---- живе село: розмови жителів між собою, привітання гравця
var social_t = 0.0

func _update_social(delta: float) -> void:
	social_t += delta
	if social_t < 1.0 or menu_mode or in_interior:
		return
	social_t = 0.0
	_update_cold()
	for sp in Quests.visit_targets():
		if info["spots"].has(sp) and player.position.distance_to(info["spots"][sp]) < 90.0:
			Quests.notify("visit", sp)
		elif sp == "waterfall" and player.position.distance_to(info["spots"]["waterfall_2"]) < 90.0:
			Quests.notify("visit", sp)      # обидва водоспади зараховуються
	_update_quest_markers()
	var ids = npcs.keys()
	for a in ids:
		var na = npcs[a]
		if not na.visible:
			continue
		# привітання: раз на день, коли гравець підходить
		if na.greeted_day != Game.day_index() and na.position.distance_to(player.position) < 50.0 and not na.talking:
			na.greeted_day = Game.day_index()
			na.face_towards(player.position)
			na.say(Society.greeting(a))
			continue
		if na.chat_cd > 0.0 or not na.is_idle():
			continue
		for b in ids:
			if b == a:
				continue
			var nb = npcs[b]
			if nb.chat_cd > 0.0 or not nb.is_idle() or na.position.distance_to(nb.position) > 70.0:
				continue
			var busy_near = false
			for c in ids:
				if npcs[c].bubble_box.visible and npcs[c].position.distance_to(na.position) < 160.0:
					busy_near = true
			if busy_near:
				break
			na.face_towards(nb.position)
			nb.face_towards(na.position)
			na.say(Society.chatter_line(a, b))
			nb.chat_cd = 22.0 + Game.rng.randf() * 10.0
			na.chat_cd = nb.chat_cd
			var tm = get_tree().create_timer(1.8)
			tm.connect("timeout", nb, "say", [Society.chatter_line(b, a), 2.6, 22.0 if abs(na.position.x - nb.position.x) < 120.0 else 0.0])
			break

var was_cold = false

func _update_cold() -> void:
	var c = Climate.is_cold()
	if c:
		Game.change_stat("stamina", -Climate.cold_drain_per_minute() * Game.game_minutes_per_second)
	if c != was_cold:
		was_cold = c
		hud.show_toast(I18n.t("cold_on") if c else I18n.t("cold_off"), "snowflake" if c else "")
		hud.set_cold(c)

# Мітки завдань: «!» над жителем із новим завданням, «★» — можна здати, над точкою «прийти сюди» — зірка.
var spot_markers = {}

func _update_quest_markers() -> void:
	var gives = Quests.give_targets()
	for id in npcs.keys():
		var m = ""
		for q in Quests.active_for(id):
			if Quests.ready(q):
				m = "q_star"
		if m == "" and gives.has(id):
			m = "q_star"
		if m == "" and not Quests.available_for(id).empty():
			m = "q_exclaim"
		npcs[id].set_marker(m)
	var want = Quests.visit_targets()
	for sp in spot_markers.keys():
		if not want.has(sp):
			spot_markers[sp].queue_free()
			spot_markers.erase(sp)
	for sp2 in want:
		if not spot_markers.has(sp2) and info["spots"].has(sp2):
			var mk = Sprite.new()
			mk.texture = Data.load_icon("q_star")
			mk.scale = Vector2(0.5, 0.5)
			mk.position = info["spots"][sp2] + Vector2(0, -30)
			mk.z_index = 50
			add_child(mk)
			spot_markers[sp2] = mk
	for sp3 in spot_markers.keys():
		spot_markers[sp3].position.y = info["spots"][sp3].y - 30 + sin(OS.get_ticks_msec() / 300.0) * 3.0

func _on_player_hurt(_a) -> void:
	if player:
		player.actor.modulate = Color(1, 0.5, 0.5)
		var t = get_tree().create_timer(0.2)
		t.connect("timeout", self, "_unflash_player")

func _unflash_player() -> void:
	if player:
		player.actor.modulate = Color(1, 1, 1)

# Знепритомніла: прокидаєшся вдома біля ліжка, частина грошей загублена, здоров'я — частково.
func _on_fainted() -> void:
	var P = _cdata().get("player", {})
	busy = true
	yield(hud.fade_to(1.0, 0.6), "completed")
	var lost = int(Game.money * float(P.get("faint_money_loss", 0.1)))
	Game.add_money(-lost)
	Game.stats["health"] = float(P.get("faint_health", 40))
	Game.advance_minutes(120)
	_enter_house_instant(0)
	hud.show_toast(I18n.t("fainted") % lost, "q_exclaim")
	yield(hud.fade_to(0.0, 0.6), "completed")
	busy = false

func _enter_house_instant(hi: int) -> void:
	var it = interior_of(hi, 0)
	if it == null:
		return
	cur_int = it
	interior_rect = it["rect"]
	var e = it["e"]
	player.position = it["rect"].position + Vector2(e["spawn"][0], e["spawn"][1])
	_set_interior(true)
	camera.position = interior_rect.position + interior_rect.size / 2.0
	camera.reset_smoothing()

# ---- ефекти й стріли
var fx_list = []
var arrows = []

func play_fx(name: String, pos: Vector2, fps := 10.0) -> void:
	if not Art2D.has(name):
		return
	var f = Art2D.make_sprite(name)
	f.position = pos
	f.z_index = 45
	add_child(f)
	fx_list.append({"s": f, "t": 0.0, "fps": fps, "n": f.hframes})

func _shoot_arrow(from: Vector2, dir: Vector2) -> void:
	var d = "right"
	if abs(dir.y) > abs(dir.x):
		d = "down" if dir.y > 0 else "up"
	elif dir.x < 0:
		d = "left"
	var a = Art2D.make_sprite("arrow_" + d)
	a.position = from
	a.z_index = 44
	add_child(a)
	arrows.append({"s": a, "dir": dir.normalized(), "left": 230.0})

func _update_fx(delta: float) -> void:
	for e in fx_list.duplicate():
		e["t"] += delta * e["fps"]
		if int(e["t"]) >= e["n"]:
			e["s"].queue_free()
			fx_list.erase(e)
		else:
			e["s"].frame = int(e["t"])
	for a in arrows.duplicate():
		var step = 340.0 * delta
		a["s"].position += a["dir"] * step
		a["left"] -= step
		var hit = false
		for cr in creatures:
			if cr.is_inside_tree() and cr.alive and not cr.hidden and cr.position.distance_to(a["s"].position + Vector2(0, 8)) < 14.0:
				_damage_creature(cr, a["s"].position - a["dir"] * 20.0, 8.0)
				hit = true
				break
		if not hit and not get_world_2d().direct_space_state.intersect_point(a["s"].position + Vector2(0, 10), 1, [], 1).empty():
			play_fx("chips_wood", a["s"].position, 14.0)
			hit = true
		if is_water(a["s"].position) and a["left"] < 120.0:
			play_fx("splash_anim", a["s"].position, 9.0)
			hit = true
		if hit or a["left"] <= 0.0:
			a["s"].queue_free()
			arrows.erase(a)

func _on_lie(on: bool) -> void:
	if hud:
		hud.show_toast(I18n.t("lie_on" if on else "lie_off"), "moon" if on else "")

func _on_item_used(id: String) -> void:
	if Game.use_item(id):
		hud.refresh_inventory()

# ---------------------------------------------------------------- діалоги (канон: аркуш Діалоги)
func _fill(text: String, npc_id: String, item := "") -> String:
	var tg = {"ранок": "ранку", "день": "дня", "вечір": "вечора", "ніч": "ночі"}
	text = text.replace("{time_greeting}", tg.get(Game.time_of_day_key(), "дня"))
	text = text.replace("{player_name}", str(Game.profile.get("name", "")))
	if text.find("{rumor}") >= 0:
		var r = Data.rumors()
		text = text.replace("{rumor}", r[Game.rng.randi() % r.size()] if r.size() > 0 else "…")
	text = text.replace("{item}", item)
	return text

func pick_line(categories: Array, npc_id: String, extra_tags := []) -> String:
	var lo = float(Game.loyalty.get(npc_id, 0.0))
	var tod = Game.time_of_day_key()
	var season_uk: String = Data.SEASON_UK[Game.season()]
	var pool = []
	for r in Data.canon.get("dialogues", []):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		if not categories.has(str(r.get("категорія", ""))):
			continue
		if lo < float(r.get("лояльність від", -100)) or lo > float(r.get("лояльність до", 100)):
			continue
		var t = str(r.get("час", "будь-який"))
		if t != "будь-який" and t != tod:
			continue
		var s = str(r.get("сезон", "будь-який"))
		if s != "будь-який" and s != season_uk:
			continue
		var tag = str(r.get("тег", ""))
		if tag != "" and not extra_tags.has(tag):
			continue
		pool.append(str(r.get("текст", "")))
	if pool.empty():
		return "…"
	return pool[Game.rng.randi() % pool.size()]

func _npc_tags(npc_id: String) -> Array:
	var d: Dictionary = Data.npcs[npc_id]
	var tags = ["prof:" + str(d.get("profession", "")), "race:" + str(Game.profile.get("race", "human"))]
	tags.append("weather:" + {"rain": "rain", "storm": "rain", "snow": "snow", "fog": "fog"}.get(Game.weather, "none"))
	if Game.stats["cleanliness"] < float(Data.constant("hygiene_threshold", 30)):
		tags.append("hygiene_low")
	return tags

func _npc_display(npc_id: String) -> String:
	return "%s · %s" % [Society.full_name(npc_id), Society.tier_name(npc_id)]

func _start_dialogue(npc_id: String) -> void:
	talking_npc = npc_id
	Quests.notify("talk", npc_id)
	var n = npcs[npc_id]
	n.talking = true
	n.face_towards(player.position)
	var tags = _npc_tags(npc_id)
	var text = ""
	if tags.has("hygiene_low"):
		text = pick_line(["реакція на запах"], npc_id, tags)
	else:
		var d: Dictionary = Data.npcs[npc_id]
		var first_item: String = Data.item_name(d.get("shop", ["bread"])[0]).to_lower()
		text = _fill(pick_line(["привітання"], npc_id, tags), npc_id)
		var flavour = pick_line(["професія", "погода", "сезон"], npc_id, tags)
		if flavour != "…":
			text += " " + _fill(flavour, npc_id, first_item)
	if int(Game.talked_today.get(npc_id, -1)) != Game.day_index():
		Game.talked_today[npc_id] = Game.day_index()
		Game.change_loyalty(npc_id, 1.0)
		Game.practice("persuasion", 0.5)
	_show_main_dialogue(npc_id, text)

func _show_main_dialogue(npc_id: String, text: String) -> void:
	var d: Dictionary = Data.npcs[npc_id]
	var opts = []
	var lo = float(Game.loyalty.get(npc_id, 0.0))
	if lo >= -39 and d.has("shop"):
		opts.append({"id": "trade", "text": I18n.t("trade")})
	opts.append({"id": "talk", "text": I18n.t("talk_topic")})
	if npc_id == "priest_anselm":
		opts.append({"id": "priest_gift", "text": I18n.t("priest_ask_gift")})
	for qid in Quests.active_for(npc_id):
		if Quests.ready(qid):
			opts.push_front({"id": "qdone:" + qid, "text": "%s: %s" % [I18n.t("quest_turn_in"), Quests.t(Quests.defs[qid], "title")]})
		else:
			opts.append({"id": "qinfo:" + qid, "text": "%s: %s" % [I18n.t("quest_about"), Quests.t(Quests.defs[qid], "title")]})
	var avq = Quests.available_for(npc_id)
	if not avq.empty():
		opts.push_front({"id": "qoffer:" + str(avq[0]), "text": I18n.t("quest_ask")})
	opts.append({"id": "news", "text": I18n.t("ask_news")})
	opts.append({"id": "about", "text": I18n.t("ask_about")})
	opts.append({"id": "leave", "text": I18n.t("leave")})
	hud.show_dialogue(_npc_display(npc_id), d.get("portrait", "portrait_m"), text, opts)

# ================================================================ РОЗМОВИ: випадкові теми й вибір відповідей
# Тексти НПС — з аркушів автора; теми/реакції — data/game/topics.json. Характер НПС (привітний,
# буркотливий, балакучий) — випадковий, але сталий (зерно = id НПС): впливає на реакції.
var _topics = null
var topic_offer = []
var topic_shuffle = 0
var last_topic = ""

func _topics_data() -> Dictionary:
	if _topics == null:
		_topics = Art2D.load_json("res://data/game/topics.json")
		if _topics == null:
			_topics = {}
	return _topics

func npc_temperament(npc_id: String) -> String:
	var pt = str(Society.profile(npc_id).get("temperament", ""))
	if pt != "":
		return pt
	var t = ["friendly", "grumpy", "talkative"]
	return t[int(abs(hash(npc_id))) % 3]

func _pick(arr: Array) -> String:
	return str(arr[Game.rng.randi() % arr.size()]) if arr.size() > 0 else "…"

func _show_topics(npc_id: String, text := "") -> void:
	var td = _topics_data()
	var all = td.get("topics", {}).keys()
	var r = RandomNumberGenerator.new()
	r.seed = hash(npc_id) + Game.day_index() * 31 + topic_shuffle * 977
	var pool = all.duplicate()
	topic_offer = []
	while topic_offer.size() < 4 and pool.size() > 0:
		var i = r.randi() % pool.size()
		topic_offer.append(pool[i])
		pool.remove(i)
	var opts = []
	for t in topic_offer:
		opts.append({"id": "topic:" + t, "text": str(td["topics"][t]["ask"])})
	opts.append({"id": "topics_more", "text": str(td.get("other_topics", "Інші теми"))})
	opts.append({"id": "back", "text": str(td.get("back", "Назад"))})
	if text == "":
		text = "…" if npc_temperament(npc_id) == "grumpy" else I18n.t("npc_listening")
	var d: Dictionary = Data.npcs[npc_id]
	hud.show_dialogue(_npc_display(npc_id), d.get("portrait", "portrait_m"), text, opts)

func _fill_npc(text: String, npc_id: String) -> String:
	var d: Dictionary = Data.npcs[npc_id]
	var prof = Data.row("professions", str(d.get("profession", "")))
	var race = Data.row("races", str(d.get("race", "human")))
	var k = Data.row("kingdoms", "mizavala")
	var td = _topics_data()
	var female = str(d.get("gender", "m")) == "f"
	text = text.replace("{race}", str(race.get("назва", "людина")).to_lower())
	text = text.replace("{profession_l}", str(prof.get("назва", "")).to_lower())
	text = text.replace("{profession_c}", str(prof.get("назва", "")))
	text = text.replace("{prof_note}", str(prof.get("примітки", "")))
	text = text.replace("{village}", Regions.name_of(regions, Game.location))
	text = text.replace("{capital}", str(k.get("столиця", "")))
	text = text.replace("{famous}", str(k.get("славиться", "")).to_lower())
	text = text.replace("{terrain}", str(k.get("місцевість", "")).to_lower())
	text = text.replace("{race_main}", str(k.get("основна раса", "люди")).to_lower() + "и" if str(k.get("основна раса", "")) == "Людина" else str(k.get("основна раса", "")))
	text = text.replace("{currency}", str(k.get("валюта (чернетка)", "")))
	text = text.replace("{religion}", str(k.get("основна релігія", "")))
	var likes: Dictionary = td.get("likes", {})
	text = text.replace("{likes}", str(likes.get(str(d.get("profession", "")), likes.get("_", ""))))
	text = text.replace("{suffix}", "")
	text = text.replace("{k}", "ця" if str(Game.profile.get("gender", "m")) == "f" else "к")
	text = text.replace("{k_past}", "а" if str(Game.profile.get("gender", "m")) == "f" else "")
	return _fill(text, npc_id)

func _topic_text(npc_id: String, t: String, more := false) -> String:
	var td = _topics_data()
	var src = str(td["topics"][t]["source"])
	match src:
		"dialogues:чутки":
			return _fill(pick_line(["чутки"], npc_id, _npc_tags(npc_id)), npc_id)
		"dialogues:погода":
			return _fill(pick_line(["погода"], npc_id, _npc_tags(npc_id)), npc_id)
		"dialogues:сезон":
			return _fill(pick_line(["сезон"], npc_id, _npc_tags(npc_id)), npc_id)
		"self":
			return _fill_npc(_pick(td["self_more"] if more else td["self_lines"]), npc_id)
		"kingdom":
			return _fill_npc(_pick(td["kingdom_lines"]), npc_id)
		"faith":
			var line = _pick(td["faith_lines"])
			var rel = {}
			for r in Data.canon.get("religions", []):
				if str(r.get("назва", "")) == str(Data.row("kingdoms", "mizavala").get("основна релігія", "")):
					rel = r
			var gods = Data.canon.get("gods", [])
			var g = gods[Game.rng.randi() % gods.size()] if gods.size() > 0 else {}
			line = line.replace("{first_god}", str(rel.get("шанує першим", "")))
			line = line.replace("{god}", str(g.get("назва", "")))
			line = line.replace("{god_spheres}", str(g.get("сфери", "")))
			return _fill_npc(line, npc_id)
		"holiday":
			var best = null
			var bd = 999
			for h in Data.canon.get("holidays", []):
				var dd = int(h.get("день року", 0)) - Game.day_of_year
				if dd < 0:
					dd += 360
				if dd < bd:
					bd = dd
					best = h
			if best == null:
				return "…"
			var hl = _pick(td["holiday_lines"])
			hl = hl.replace("{holiday}", str(best.get("назва", ""))).replace("{holiday_desc}", str(best.get("опис", "")))
			hl = hl.replace("{days}", str(bd))
			return _fill_npc(hl, npc_id)
		"event":
			var season_uk: String = Data.SEASON_UK[Game.season()]
			var ev = []
			for e in Data.canon.get("events", []):
				var kk = str(e.get("королівство", ""))
				if str(e.get("сезон", "")) in [season_uk, "будь-який", "усі"] and (kk.find("Мізавала") >= 0 or kk == "усі"):
					ev.append(e)
			if ev.empty():
				return I18n.t("nothing_new")
			var e2 = ev[Game.rng.randi() % ev.size()]
			var el = _pick(td["event_lines"])
			el = el.replace("{event_name}", str(e2.get("назва", ""))).replace("{event_name_l}", str(e2.get("назва", "")).to_lower())
			el = el.replace("{event_desc}", str(e2.get("опис", ""))).replace("{event_desc_l}", str(e2.get("опис", "")).to_lower())
			el = el.replace("{event_effect}", str(e2.get("наслідки", "")))
			return _fill_npc(el, npc_id)
	return "…"

func _start_topic(npc_id: String, t: String) -> void:
	var td = _topics_data()
	var d: Dictionary = Data.npcs[npc_id]
	var port = d.get("portrait", "portrait_m")
	var src = str(td["topics"][t]["source"])
	last_topic = t
	var temper = td.get("temperaments", {}).get(npc_temperament(npc_id), {})
	match src:
		"work":
			var w = td["work"]
			hud.show_dialogue(_npc_display(npc_id), port, _fill_npc(_pick(w["offer"]), npc_id),
				[{"id": "work_yes", "text": w["yes"]}, {"id": "topics", "text": w["no"]}])
		"learn":
			var l = td["learn"]
			if float(Game.loyalty.get(npc_id, 0.0)) < 12.0:
				_show_topics(npc_id, _fill_npc(_pick(l["low"]), npc_id))
			else:
				var ks = teach_skill(npc_id)
				hud.show_dialogue(_npc_display(npc_id), port, "%s (%s — %d)" % [_fill_npc(_pick(l["offer"]), npc_id), Data.skill_name(ks), learn_cost(npc_id)],
					[{"id": "learn_yes", "text": l["yes"]}, {"id": "topics", "text": l["no"]}])
		"gift":
			var g = td["gift"]
			var opts = []
			for id in Game.inventory_order:
				if id in ["lockpick"]:
					continue
				opts.append({"id": "gift:" + id, "text": Data.item_name(id)})
				if opts.size() >= 6:
					break
			if opts.empty():
				_show_topics(npc_id, str(g["none"]))
				return
			opts.append({"id": "topics", "text": g["back"]})
			hud.show_dialogue(_npc_display(npc_id), port, "?", opts)
		"joke":
			var line = _fill_npc(_pick(temper.get("joke", ["Ха."])), npc_id)
			Game.change_loyalty(npc_id, float(temper.get("joke_loyalty", 0)))
			_reply_menu(npc_id, line, "joke")
		_:
			var kind = "self" if src == "self" else "info"
			_reply_menu(npc_id, _topic_text(npc_id, t), kind)

func _reply_menu(npc_id: String, text: String, kind: String) -> void:
	var td = _topics_data()
	var opts = []
	var reps = td.get("replies", {}).get(kind, [])
	for i in range(reps.size()):
		opts.append({"id": "reply:%s:%d" % [kind, i], "text": str(reps[i][0])})
	var d: Dictionary = Data.npcs[npc_id]
	hud.show_dialogue(_npc_display(npc_id), d.get("portrait", "portrait_m"), text, opts)

func _on_reply(npc_id: String, kind: String, i: int) -> void:
	var td = _topics_data()
	var rep = td["replies"][kind][i]
	if float(rep[1]) != 0.0:
		Game.change_loyalty(npc_id, float(rep[1]), false)
	var temper = td.get("temperaments", {}).get(npc_temperament(npc_id), {})
	match str(rep[2]):
		"more":
			_reply_menu(npc_id, _topic_text(npc_id, last_topic, true), kind)
		"rude":
			Game.change_loyalty(npc_id, float(temper.get("rude_loyalty", -1)), false)
			_show_topics(npc_id, _fill_npc(_pick(temper.get("rude", ["…"])), npc_id))
		"joke":
			_start_topic(npc_id, "joke")
		_:
			Game.practice("persuasion", 0.3)
			_show_topics(npc_id)

func _do_work(npc_id: String) -> void:
	var w = _topics_data()["work"]
	if Game.stats["stamina"] < 20.0:
		_show_topics(npc_id, str(w["tired"]))
		return
	if not Economy.can_work():
		_show_topics(npc_id, I18n.t("no_more_work"))
		return
	Game.advance_minutes(60)
	Game.change_stat("stamina", -18.0)
	var prof0 = Data.row("professions", str(Data.npcs[npc_id].get("profession", "")))
	var k0 = str(prof0.get("ключові навички", "")).split(",")[0].strip_edges()
	var pay = Economy.work_pay(npc_id, float(Game.skills.get(k0, 0.0)))
	Game.add_money(pay)
	Game.change_loyalty(npc_id, 3.0)
	Society.deed("help", npc_id, npc_id)
	var prof = Data.row("professions", str(Data.npcs[npc_id].get("profession", "")))
	var keys = str(prof.get("ключові навички", "")).split(",")
	if keys.size() > 0 and Game.skills.has(keys[0].strip_edges()):
		Game.practice(keys[0].strip_edges(), 1.5)
	_show_topics(npc_id, "%s (+%d)" % [_fill_npc(_pick(w["done"]), npc_id), pay])

# Навчання у жителя: його головна навичка (аркуш Професії). Ціна росте з рівнем; від рівня 20
# учитель береться лише за друга; раз на день у кожного вчителя.
func teach_skill(npc_id: String) -> String:
	var prof = Data.row("professions", str(Data.npcs[npc_id].get("profession", "")))
	for sk in str(prof.get("ключові навички", "")).split(","):
		var k = sk.strip_edges()
		if Game.skills.has(k):
			return k
	return ""

func learn_cost(npc_id: String) -> int:
	var L = _perks().get("learn", {})
	var k = teach_skill(npc_id)
	return int(L.get("base_cost", 10)) + int(float(Game.skills.get(k, 0.0)) * float(L.get("cost_per_level", 2)))

func _do_learn(npc_id: String) -> void:
	var l = _topics_data()["learn"]
	var L = _perks().get("learn", {})
	var k = teach_skill(npc_id)
	if k == "":
		_show_topics(npc_id, "…")
		return
	if int(Game.world_flags.get("learned_" + npc_id, -1)) == Game.day_index():
		_show_topics(npc_id, I18n.t("learn_tomorrow"))
		return
	if float(Game.skills.get(k, 0.0)) >= float(L.get("friend_from_level", 20)) and Society.tier_index(npc_id) < 3:
		_show_topics(npc_id, I18n.t("learn_need_friend"))
		return
	var cost = learn_cost(npc_id)
	if Game.money < cost:
		_show_topics(npc_id, str(l["poor"]))
		return
	Game.add_money(-cost)
	Game.advance_minutes(60)
	Game.world_flags["learned_" + npc_id] = Game.day_index()
	Game.practice(k, float(L.get("gain", 6.0)))
	Game.change_loyalty(npc_id, 1.0)
	_show_topics(npc_id, "%s (%s, −%d)" % [_fill_npc(_pick(l["done"]), npc_id), Data.skill_name(k), cost])

func _do_gift(npc_id: String, item: String) -> void:
	var g = _topics_data()["gift"]
	if not Society.can_gift_today(npc_id):
		_show_topics(npc_id, I18n.t("gift_already"))
		return
	if not Game.remove_item(item, 1):
		_show_topics(npc_id)
		return
	var r = Society.give_gift(npc_id, item)
	match r:
		"loved":
			_show_topics(npc_id, _fill_npc(_pick(g["love"]), npc_id))
		"disliked":
			_show_topics(npc_id, I18n.t("gift_disliked"))
		_:
			_show_topics(npc_id, _fill_npc(_pick(g["thanks"]), npc_id))

# Священник про дар: до перевірки кристалом шле до вівтаря, після — коментує результат.
func priest_gift_line() -> String:
	if not Game.gift_revealed():
		return I18n.t("priest_gift_unknown")
	var t = Game.gift_tier()
	if t <= 0:
		return I18n.t("priest_gift_none")
	var els = []
	for e in Game.profile.get("gift", {}).get("elements", []):
		els.append(str(Spells.data.get("elements", {}).get(e, {}).get("en" if I18n.lang == "en" else "uk", e)))
	return I18n.t("priest_gift_tier") % [I18n.t("gift_tier_%d" % t), PoolStringArray(els).join(", ")]

func _on_dialogue_choice(id: String) -> void:
	if id.begins_with("book:"):
		_on_book_choice(id)
		return
	var npc_id = talking_npc
	if npc_id == "":
		hud.hide_dialogue()
		return
	if id.begins_with("buy:"):
		buy_item(npc_id, id.substr(4))
	elif id.begins_with("qoffer:"):
		var qid = id.substr(7)
		var q = Quests.defs[qid]
		hud.show_dialogue(_npc_display(npc_id), Data.npcs[npc_id].get("portrait", "portrait_m"),
			"%s\n\n%s" % [Quests.t(q, "title"), Quests.t(q, "desc")],
			[{"id": "qaccept:" + qid, "text": I18n.t("quest_accept")}, {"id": "qdecline:" + qid, "text": I18n.t("quest_decline")}])
	elif id.begins_with("qaccept:"):
		Quests.accept(id.substr(8))
		_show_main_dialogue(npc_id, I18n.t("quest_thanks"))
	elif id.begins_with("qdecline:"):
		Quests.decline(id.substr(9))
		_show_main_dialogue(npc_id, I18n.t("quest_maybe_later"))
	elif id.begins_with("qinfo:"):
		var qi = id.substr(6)
		var lines = []
		for gi in range(Quests.defs[qi]["goals"].size()):
			lines.append("• " + Quests.goal_text(qi, gi))
		hud.show_dialogue(_npc_display(npc_id), Data.npcs[npc_id].get("portrait", "portrait_m"),
			"%s\n%s" % [Quests.t(Quests.defs[qi], "desc"), "\n".join(lines)],
			[{"id": "back", "text": I18n.t("back")}, {"id": "qabandon:" + qi, "text": I18n.t("quest_abandon")}])
	elif id.begins_with("qabandon:"):
		Quests.abandon(id.substr(9))
		_show_main_dialogue(npc_id, I18n.t("quest_disappointed"))
	elif id.begins_with("qdone:"):
		Quests.turn_in(id.substr(6))
		_show_main_dialogue(npc_id, I18n.t("quest_thank_you"))
	elif id == "trade":
		var tn = npc_id
		_end_dialogue()
		hud.show_shop(tn)
	elif id == "priest_gift":
		_show_main_dialogue(npc_id, priest_gift_line())
	elif id == "news":
		var rn = Society.rumor_for(npc_id)
		_show_main_dialogue(npc_id, str(rn.get("text", "…")))
	elif id == "about":
		_show_main_dialogue(npc_id, Society.about(npc_id))
	elif id == "rumors":
		_show_main_dialogue(npc_id, _fill(pick_line(["чутки"], npc_id, _npc_tags(npc_id)), npc_id))
	elif id == "talk" or id == "topics":
		_show_topics(npc_id)
	elif id == "topics_more":
		topic_shuffle += 1
		_show_topics(npc_id)
	elif id == "back":
		_show_main_dialogue(npc_id, "…")
	elif id.begins_with("topic:"):
		_start_topic(npc_id, id.substr(6))
	elif id.begins_with("reply:"):
		var parts = id.split(":")
		_on_reply(npc_id, parts[1], int(parts[2]))
	elif id == "work_yes":
		_do_work(npc_id)
	elif id == "learn_yes":
		_do_learn(npc_id)
	elif id.begins_with("gift:"):
		_do_gift(npc_id, id.substr(5))
	elif id == "leave":
		var bye = _fill(pick_line(["прощання"], npc_id, _npc_tags(npc_id)), npc_id)
		hud.show_toast("%s: %s" % [_npc_display(npc_id), bye], "q_heart")
		_end_dialogue()

func buy_item(npc_id: String, item: String) -> bool:
	var err = Economy.buy(npc_id, item, 1)
	if err != "":
		if hud:
			_show_main_dialogue(npc_id, I18n.t(err))
		return false
	Game.change_loyalty(npc_id, 1.0)
	if hud:
		var thanks = _fill(pick_line(["подяка"], npc_id, _npc_tags(npc_id)), npc_id)
		_show_main_dialogue(npc_id, "%s %s" % [I18n.t("bought") + ": " + Data.item_name(item) + ".", thanks])
	return true

func _end_dialogue() -> void:
	if talking_npc != "" and npcs.has(talking_npc):
		npcs[talking_npc].talking = false
	talking_npc = ""
	hud.hide_dialogue()

# ---------------------------------------------------------------- приготування (аркуш Рецепти)
func cooking_options() -> Array:
	var out = []
	for r in Data.canon.get("recipes", []):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var id = str(r.get("id", ""))
		if not Data.items.has(id):
			continue
		var ings = []
		for s in str(r.get("інгредієнти", "")).split(","):
			if s.strip_edges() != "":
				ings.append(s.strip_edges())
		var tl = str(r.get("обладнання", ""))
		var skill = str(r.get("навичка", "cooking"))
		var need_lvl = float(r.get("мін. рівень", 0))
		var missing = []
		for i in ings:
			if not Game.has_item(i):
				missing.append(Data.item_name(i) if Data.items.has(i) else str(Data.row("ingredients", i).get("назва", i)))
		var tool_ok = tl == "" or Game.has_item(tl) or tl == "oven_stone"
		var lvl_ok = float(Game.skills.get(skill, 0.0)) >= need_lvl
		var needs = []
		for i in ings:
			needs.append(Data.item_name(i) if Data.items.has(i) else str(Data.row("ingredients", i).get("назва", i)))
		var line = ", ".join(needs)
		if missing.size() > 0:
			line += "  —  %s: %s" % [I18n.t("missing"), ", ".join(missing)]
		if not lvl_ok:
			line += "  —  %s %s %d" % [I18n.t("need_level"), Data.skill_name(skill), int(need_lvl)]
		if not tool_ok:
			line += "  —  %s: %s" % [I18n.t("need_tool"), str(Data.row("equipment", tl).get("назва", tl))]
		out.append({"id": id, "name": Data.item_name(id), "needs": line, "ok": missing.empty() and tool_ok and lvl_ok,
			"ings": ings, "skill": skill})
	return out

var _craft = null
var craft_station = "hearth"

func craft_data() -> Dictionary:
	if _craft == null:
		_craft = Art2D.load_json("res://data/game/crafting.json")
		if _craft == null:
			_craft = {}
	return _craft

func recipe_known(r: Dictionary) -> bool:
	return not r.has("book") or Game.world_flags.has("recipe_" + str(r["id"]))

func _ing_have(ing: String, n: int) -> String:
	# повертає предмет, яким можна покрити інгредієнт (з урахуванням псевдонімів канону), або ""
	var opts = craft_data().get("aliases", {}).get(ing, [ing])
	for o in opts:
		if Game.inventory.get(o, 0) >= n:
			return o
	return ""

func _ing_name(ing: String) -> String:
	if Data.items.has(ing):
		return Data.item_name(ing)
	var al = craft_data().get("aliases", {}).get(ing, [])
	if al.size() > 0:
		return "%s (%s)" % [Data.item_name(al[0]), I18n.t("any_kind")]
	return str(Data.row("ingredients", ing).get("назва", ing))

func craft_options(station: String) -> Array:
	var out = []
	if station == "hearth":
		var own = []
		for r0 in craft_data().get("recipes", []):
			own.append(r0["id"])
		for c in cooking_options():
			if not own.has(c["id"]):
				out.append(c)
	var st = craft_data().get("stations", {}).get(station, {})
	for r in craft_data().get("recipes", []):
		if r["station"] != station or not recipe_known(r):
			continue
		var skill = str(r.get("skill", st.get("skill", "carpentry")))
		var lvl_ok = float(Game.skills.get(skill, 0.0)) >= float(r.get("lvl", 0))
		var needs = []
		var missing = []
		for ing in r["ings"].keys():
			var n = int(r["ings"][ing])
			needs.append("%s ×%d" % [_ing_name(ing), n])
			if _ing_have(ing, n) == "":
				missing.append(_ing_name(ing))
		var line = ", ".join(needs)
		if missing.size() > 0:
			line += "  —  %s: %s" % [I18n.t("missing"), ", ".join(missing)]
		if not lvl_ok:
			line += "  —  %s %s %d" % [I18n.t("need_level"), Data.skill_name(skill), int(r.get("lvl", 0))]
		var nm = Data.item_name(r["id"])
		if int(r.get("out", 1)) > 1:
			nm += " ×%d" % int(r["out"])
		out.append({"id": r["id"], "name": nm, "needs": line, "ok": missing.empty() and lvl_ok, "skill": skill,
			"craft": r, "minutes": int(st.get("minutes", 30))})
	return out

func open_station(station: String) -> void:
	craft_station = station
	var st = craft_data().get("stations", {}).get(station, {})
	var title = str(st.get("en" if I18n.lang == "en" else "uk", I18n.t("cook")))
	var verb = str(st.get("verb_en" if I18n.lang == "en" else "verb_uk", I18n.t("cook")))
	hud.show_cook(craft_options(station), title if station != "hearth" else "", verb if station != "hearth" else "")

func craft(station: String, recipe_id: String) -> bool:
	for o in craft_options(station):
		if o["id"] != recipe_id or not o["ok"]:
			continue
		if not o.has("craft"):
			return cook(recipe_id)
		var r: Dictionary = o["craft"]
		if Game.stats["stamina"] < 8.0:
			hud.show_toast(I18n.t("too_tired"), "q_exclaim")
			return false
		for ing in r["ings"].keys():
			Game.remove_item(_ing_have(ing, int(r["ings"][ing])), int(r["ings"][ing]))
		Game.add_item(recipe_id, int(r.get("out", 1)))
		Quests.notify("craft", recipe_id, int(r.get("out", 1)))
		Game.change_stat("stamina", -6.0)
		Game.practice(o["skill"], 1.5 + float(r.get("lvl", 0)) * 0.1)
		Game.advance_minutes(o["minutes"])
		return true
	return false

func _open_cooking() -> void:
	Climate.warm_up(3.0)
	open_station("hearth")

func cook(recipe_id: String) -> bool:
	for o in cooking_options():
		if o["id"] == recipe_id and o["ok"]:
			for i in o["ings"]:
				Game.remove_item(i, 1)
			var portions = 2 if Game.rng.randf() < Progression.double_portion(o["skill"]) else 1
			Game.add_item(recipe_id, portions)
			Quests.notify("craft", recipe_id, portions)
			Game.practice(o["skill"], 1.0)
			Game.advance_minutes(30)
			return true
	return false

func _on_cook(recipe_id) -> void:
	if craft(craft_station, recipe_id):
		hud.show_toast("%s: %s" % [I18n.t("crafted") if craft_station != "hearth" else I18n.t("cooked"), Data.item_name(recipe_id)], "soup")
	open_station(craft_station)

# ---------------------------------------------------------------- сон і двері
func _sleep() -> void:
	busy = true
	yield(hud.fade_to(1.0, 0.6), "completed")
	var need: float = fmod(7 * 60 - Game.minutes + 1440.0, 1440.0)
	if need < 60.0:
		need += 1440.0
	Game.advance_minutes(need)
	Climate.warm_up(4.0)
	Game.change_stat("stamina", 100)
	Game.change_stat("health", 25)
	_refresh_resources()
	update_time()
	yield(hud.fade_to(0.0, 0.6), "completed")
	hud.show_toast(I18n.t("slept"), "moon")
	busy = false

func _go_interior(enter: bool) -> void:
	if enter:
		_enter_house(0)
	else:
		_exit_house()

func _set_interior(on: bool) -> void:
	in_interior = on
	Climate.indoors = on
	if on:
		Climate.warm_up(1.0)
	if on:
		camera.limit_left = -10000000
		camera.limit_top = -10000000
		camera.limit_right = 10000000
		camera.limit_bottom = 10000000
	else:
		camera.limit_left = 0
		camera.limit_top = 0
		camera.limit_right = int(map["size"][0])
		camera.limit_bottom = int(map["size"][1])
	for s in smokes:
		s.visible = not on
	update_time()
	update_weather()

# ---------------------------------------------------------------- події часу
func _npcs_reconsider() -> void:
	for id in npcs.keys():
		if id != talking_npc:
			npcs[id].on_hour(Game.hour())

func _on_hour(h: int) -> void:
	if creatures.size() > 0:
		_refresh_creatures()
	_update_smoke()
	_refresh_locks()
	for id in npcs.keys():
		if id != talking_npc:
			npcs[id].on_hour(h)
	_refresh_resources()

func _on_tick() -> void:
	update_time()

func _on_season(_s) -> void:
	update_season()

func _on_weather(w) -> void:
	update_weather()
	update_time()
	var wl = Society.P.get("weather_lines", {}).get(str(w), [])
	if not wl.empty():
		for id in npcs.keys():
			if npcs[id].visible and Game.rng.randf() < 0.6:
				npcs[id].say(str(wl[Game.rng.randi() % wl.size()]))
	_npcs_reconsider()

func _on_settings() -> void:
	apply_quality()

# ---------------------------------------------------------------- меню паузи
func _on_pause_action(a: String) -> void:
	match a:
		"resume":
			hud.close_panels()
		"save":
			Game.save_game()
		"load":
			_load_game()
		"main_menu":
			get_tree().paused = false
			Game.time_running = false
			get_tree().change_scene("res://scenes/main_menu.tscn")
		"exit":
			get_tree().quit()

func _load_game() -> void:
	if not Game.has_save():
		hud.show_toast(I18n.t("no_save"), "q_exclaim")
		return
	get_tree().paused = false
	if Game.load_game():
		get_tree().reload_current_scene()
