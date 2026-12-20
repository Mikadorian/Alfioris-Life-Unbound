extends Reference
# WorldBuilder — процедурно будує тестову зону Мізавали (околиці Кавасато, DRAFT):
# перехрестя бруківки, дві річки з кам'яними мостами, 4 фахверкові будинки (пекарня),
# город, яблуневий сад, узлісся, луки, колодязь, ліхтарі, паркани, декор.
# Також будує інтер'єр дому гравця (окрема ділянка далеко від села).

const MeshKit = preload("res://scripts/world/mesh_kit.gd")
const Interactable = preload("res://scripts/world/interactable.gd")

const INTERIOR_ORIGIN = Vector3(200, 0, 0)

var kit
var root: Spatial
var colliders: StaticBody
var rng = RandomNumberGenerator.new()
var decor_factor = 1.0

# Результати для world.gd
var info = {
	"spots": {},          # name -> {"pos": Vector3, "road": Vector3}
	"lamps": [],          # Vector3 позиції ліхтарів
	"chimneys": [],       # Vector3 верхівки димарів
	"interactables": [],
	"season_groups": {},  # season-key -> Array of Spatial
	"spawn": Vector3(-7, 0, -2.6),
	"interior_spawn": INTERIOR_ORIGIN + Vector3(0, 0, 2.2),
	"interior_light_pos": INTERIOR_ORIGIN + Vector3(3.2, 1.2, -2.0),
	"meadow": Rect2(Vector2(-30, 18), Vector2(60, 18)),
	"forest_edge": Rect2(Vector2(-30, -30), Vector2(60, 8)),
}

func build(parent: Spatial, decor := 1.0) -> Dictionary:
	root = parent
	decor_factor = decor
	rng.seed = 41237
	kit = MeshKit.new()
	_make_materials()
	colliders = StaticBody.new()
	colliders.name = "Colliders"
	root.add_child(colliders)
	# підлога для фізики
	var floor_shape = CollisionShape.new()
	var ps = PlaneShape.new()
	ps.plane = Plane(Vector3.UP, 0)
	floor_shape.shape = ps
	colliders.add_child(floor_shape)

	_terrain()
	_rivers_and_bridges()
	_houses()
	_well(Vector3(-3.0, 0, 3.0))
	_lamps()
	_fences_and_props()
	_garden()
	_orchard()
	_forest()
	_meadow()
	_market()
	_waterfall(-17.0, -12.0, -27.0)
	_seasonal_flowers()
	_autumn_leaves()
	_interior()
	_bounds()
	var n: int = kit.commit(root)
	info["mesh_instances"] = n
	info["materials"] = kit.materials
	return info

# ------------------------------------------------------------------ матеріали
func _tex_mat(tex: String, col := Color(1, 1, 1)) -> SpatialMaterial:
	var m = SpatialMaterial.new()
	m.albedo_texture = load("res://assets/textures/%s.png" % tex)
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic_specular = 0.15
	return m

func _paint_mat(col := Color(1, 1, 1)) -> SpatialMaterial:
	var m = SpatialMaterial.new()
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic_specular = 0.1
	return m

func _make_materials() -> void:
	var M = kit.materials
	M["grass"] = _tex_mat("grass", Color(0.78, 0.62, 0.32))
	M["dirt"] = _tex_mat("dirt")
	M["cobble"] = _tex_mat("cobble")
	M["plaster"] = _tex_mat("plaster")
	M["timber"] = _tex_mat("timber")
	M["planks"] = _tex_mat("planks")
	M["stonewall"] = _tex_mat("stonewall")
	M["roof_slate"] = _tex_mat("roof_slate")
	M["roof_tile"] = _tex_mat("roof_tile")
	M["thatch"] = _tex_mat("thatch")
	M["soil"] = _tex_mat("soil")
	M["bark"] = _tex_mat("bark")
	M["door"] = _tex_mat("door")
	var w = ShaderMaterial.new()
	w.shader = load("res://shaders/water.shader")
	w.set_shader_param("tex", load("res://assets/textures/water.png"))
	w.set_shader_param("tex_ice", load("res://assets/textures/snow.png"))
	w.set_shader_param("frozen", 0.0)
	M["water"] = w
	M["snow_roof"] = _tex_mat("snow")
	var win = _tex_mat("window")
	win.emission_enabled = true
	win.emission = Color(1.0, 0.72, 0.38)
	win.emission_energy = 0.0
	win.emission_texture = load("res://assets/textures/window.png")
	M["window"] = win
	var glow = _paint_mat(Color(1.0, 0.85, 0.55))
	glow.flags_unshaded = true
	M["glow"] = glow
	for k in ["foliage_a", "foliage_b", "foliage_c", "foliage_apple", "foliage_pine"]:
		M[k] = _tex_mat("foliage")
	M["crop"] = _paint_mat(Color(0.45, 0.7, 0.3))
	# сезонний декор — окремі матеріали, щоб вмикати групи за порою року
	M["flowers_spring"] = _paint_mat()
	M["flowers_summer"] = _paint_mat()
	M["decor_autumn"] = _paint_mat()
	M["decor_winter"] = _tex_mat("snow")
	var wf = ShaderMaterial.new()
	wf.shader = load("res://shaders/waterfall.shader")
	wf.set_shader_param("tex", load("res://assets/textures/water.png"))
	wf.set_shader_param("frozen", 0.0)
	M["waterfall"] = wf
	M["paint"] = _paint_mat()
	M["rock"] = _tex_mat("stonewall", Color(0.85, 0.85, 0.82))
	var leaves = SpatialMaterial.new()
	leaves.albedo_texture = load("res://assets/textures/leaves_decal.png")
	leaves.flags_transparent = true
	leaves.params_use_alpha_scissor = true
	leaves.params_alpha_scissor_threshold = 0.5
	leaves.roughness = 1.0
	M["leaves_decal"] = leaves

# ------------------------------------------------------------------ рельєф
func _terrain() -> void:
	# трава: три смуги між річками (річки x∈[-17,-12] та [12,16])
	for r in [[-44.0, -17.0], [-12.0, 12.0], [16.0, 44.0]]:
		kit.floor_rect("grass", r[0], -44.0, r[1], 44.0, 0.0, 0.85)
	# бруківка: перехрестя
	kit.floor_rect("cobble", -2.0, -44.0, 2.0, -2.0, 0.012, 1.4)
	kit.floor_rect("cobble", -2.0, 2.0, 2.0, 44.0, 0.012, 1.4)
	kit.floor_rect("cobble", -12.0, -2.0, 12.0, 2.0, 0.012, 1.4)
	kit.floor_rect("dirt", -44.0, -1.8, -17.0, 1.8, 0.012, 0.9)
	kit.floor_rect("dirt", 16.0, -1.8, 44.0, 1.8, 0.012, 0.9)
	# бордюр бруківки (темніші камені)
	for z in [-2.0, 2.0]:
		for seg in [[-12.0, -2.0], [2.0, 12.0]]:
			kit.box("stonewall", Vector3((seg[0] + seg[1]) / 2, 0.03, z), Vector3(seg[1] - seg[0], 0.06, 0.18), 0, 1.0, Color(0.8, 0.78, 0.75))
	# доріжки до дверей
	kit.floor_rect("dirt", -7.6, -4.4, -6.4, -2.0, 0.01, 0.9)
	kit.floor_rect("dirt", 6.4, -4.4, 7.6, -2.0, 0.01, 0.9)
	kit.floor_rect("dirt", -7.6, 2.0, -6.4, 4.4, 0.01, 0.9)
	kit.floor_rect("dirt", 6.4, 2.0, 7.6, 4.4, 0.01, 0.9)

func _rivers_and_bridges() -> void:
	for r in [[-17.0, -12.0], [12.0, 16.0]]:
		var x0: float = r[0]
		var x1: float = r[1]
		# вода
		kit.floor_rect("water", x0, -44.0, x1, 44.0, -0.45, 0.6)
		# береги — кам'яні стінки
		for side in [[x0, 1.0], [x1, -1.0]]:
			var x: float = side[0]
			var dir: float = side[1]
			for seg in [[-44.0, -2.6], [2.6, 44.0]]:
				var seg_len: float = seg[1] - seg[0]
				var c = Vector3(x + dir * 0.0, -0.25, (seg[0] + seg[1]) / 2)
				kit.box("stonewall", c, Vector3(0.35, 0.6, seg_len), 0, 1.0, Color(0.9, 0.88, 0.84), ["bottom"])
				_collider(Vector3(x, 1.0, (seg[0] + seg[1]) / 2), Vector3(0.4, 2.0, seg_len))
			# стінка під мостом (видно у воді)
			kit.box("stonewall", Vector3(x, -0.25, 0), Vector3(0.35, 0.6, 5.2), 0, 1.0, Color(0.9, 0.88, 0.84))
		# колізія самої води (щоб не зайти з торців світу)
		# міст
		var cx = (x0 + x1) / 2
		var w = x1 - x0 + 1.6
		kit.box("stonewall", Vector3(cx, -0.06, 0), Vector3(w, 0.2, 4.6), 0, 1.0, Color(0.95, 0.93, 0.9), ["bottom"], "cobble")
		# арка (дві опори + перемичка)
		for s in [-1.0, 1.0]:
			kit.box("stonewall", Vector3(cx + s * (w / 2 - 0.9), -0.5, 0), Vector3(1.0, 0.8, 4.4), 0, 1.0, Color(0.85, 0.83, 0.8))
		# парапети
		for z in [-2.45, 2.45]:
			kit.box("stonewall", Vector3(cx, 0.3, z), Vector3(w, 0.6, 0.35), 0, 1.0, Color(0.92, 0.9, 0.86))
			_collider(Vector3(cx, 0.6, z), Vector3(w, 1.2, 0.4))
			for e in [-1.0, 1.0]:
				kit.box("stonewall", Vector3(cx + e * w / 2, 0.45, z), Vector3(0.45, 0.9, 0.45), 0, 1.0, Color(0.88, 0.86, 0.82))
		# човен біля західної річки
		if x0 < 0:
			_boat(Vector3(cx + 0.6, -0.38, 9.0))

func _boat(p: Vector3) -> void:
	kit.box("planks", p, Vector3(1.0, 0.25, 2.6), 0.1, 1.0, Color(0.8, 0.65, 0.5))
	kit.box("planks", p + Vector3(0, 0.12, 1.25), Vector3(0.7, 0.2, 0.3), 0.1, 1.0, Color(0.7, 0.55, 0.4))

# ------------------------------------------------------------------ будинки
func _houses() -> void:
	# [центр, ширина(x), глибина(z), матеріал даху, поворот, роль]
	_house(Vector3(-7, 0, -7), 6.0, 5.0, "roof_slate", 0.0, "home")
	_house(Vector3(7, 0, -7), 6.0, 5.0, "roof_tile", 0.0, "bakery")
	_house(Vector3(-7, 0, 7), 6.0, 5.0, "roof_slate", PI, "livia")
	_house(Vector3(7, 0, 7), 5.5, 4.6, "thatch", PI, "house")
	# далекі хати для силуету села
	_house(Vector3(-26, 0, -20), 5.0, 4.0, "roof_slate", 0.3, "far")
	_house(Vector3(28, 0, -19), 5.0, 4.0, "roof_tile", -0.2, "far")
	_house(Vector3(25, 0, 24), 5.0, 4.0, "thatch", PI + 0.2, "far")

func _house(c: Vector3, w: float, d: float, roof: String, rot: float, role: String) -> void:
	var b = Basis(Vector3.UP, rot)
	var stone_h = 1.1
	var wall_h = 4.2
	# кам'яний цоколь + тиньк
	kit.box("stonewall", c + Vector3(0, stone_h / 2, 0), Vector3(w, stone_h, d), rot, 0.9, Color(1, 1, 1), ["bottom", "top"])
	kit.box("plaster", c + Vector3(0, stone_h + (wall_h - stone_h) / 2, 0), Vector3(w - 0.05, wall_h - stone_h, d - 0.05), rot, 0.7, Color(1, 1, 1), ["bottom", "top"])
	# фахверк: кутові стовпи, пояс, вертикалі, діагоналі
	var hw = w / 2
	var hd = d / 2
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			kit.box("timber", c + b.xform(Vector3(sx * (hw - 0.05), wall_h / 2 + 0.3, sz * (hd - 0.05))), Vector3(0.22, wall_h - 0.4, 0.22), rot)
	for y in [stone_h, 2.6, wall_h - 0.1]:
		kit.box("timber", c + b.xform(Vector3(0, y, hd + 0.02)), Vector3(w + 0.05, 0.16, 0.08), rot)
		kit.box("timber", c + b.xform(Vector3(0, y, -hd - 0.02)), Vector3(w + 0.05, 0.16, 0.08), rot)
		kit.box("timber", c + b.xform(Vector3(hw + 0.02, y, 0)), Vector3(0.08, 0.16, d + 0.05), rot)
		kit.box("timber", c + b.xform(Vector3(-hw - 0.02, y, 0)), Vector3(0.08, 0.16, d + 0.05), rot)
	var nv = int(w / 1.5)
	for i in range(1, nv):
		var x = -hw + i * w / nv
		for zs in [hd + 0.02, -hd - 0.02]:
			kit.box("timber", c + b.xform(Vector3(x, (stone_h + wall_h) / 2, zs)), Vector3(0.12, wall_h - stone_h, 0.06), rot)
	# вікна (2 поверхи) і двері на фасаді (+z локально)
	var front = hd + 0.05
	for wx in [-hw * 0.55, hw * 0.55]:
		_window(c, b, rot, Vector3(wx, 1.9, front))
		_window(c, b, rot, Vector3(wx, 3.35, front))
	_window(c, b, rot, Vector3(0, 3.35, front))
	for wz in [-hd * 0.4, hd * 0.4]:
		_window_side(c, b, rot, Vector3(hw + 0.05, 2.0, wz), 1)
		_window_side(c, b, rot, Vector3(-hw - 0.05, 2.0, wz), -1)
	# віконниці та квіткові ящики під вікнами першого поверху
	var shutter_cols = [Color(0.25, 0.42, 0.3), Color(0.24, 0.33, 0.5), Color(0.5, 0.24, 0.2), Color(0.45, 0.4, 0.25)]
	var sc = shutter_cols[int(abs(c.x * 3 + c.z * 7)) % shutter_cols.size()]
	for wx in [-hw * 0.55, hw * 0.55]:
		for side in [-1.0, 1.0]:
			kit.box("paint", c + b.xform(Vector3(wx + side * 0.56, 1.9, front + 0.03)), Vector3(0.3, 0.92, 0.05), rot, 1.0, sc)
			kit.box("paint", c + b.xform(Vector3(wx + side * 0.56, 3.35, front + 0.03)), Vector3(0.3, 0.92, 0.05), rot, 1.0, sc)
		_flower_box(c + b.xform(Vector3(wx, 1.36, front + 0.16)), rot)
	# ліхтарик біля дверей
	var lantern = c + b.xform(Vector3(0.95, 2.05, front + 0.18))
	kit.box("timber", lantern + b.xform(Vector3(0, 0.22, -0.1)), Vector3(0.05, 0.05, 0.25), rot)
	kit.box("glow", lantern, Vector3(0.16, 0.24, 0.16), rot, 1.0, Color(1, 1, 1), [])
	kit.box("timber", lantern + Vector3(0, 0.14, 0), Vector3(0.22, 0.04, 0.22), rot)
	# двері
	var dc = c + b.xform(Vector3(0, 0.95, front))
	var dr = b.xform(Vector3(0.55, 0, 0))
	var du = Vector3(0, 0.95, 0)
	kit.quad("door", dc - dr - du, dc + dr - du, dc + dr + du, dc - dr + du, 1.0)
	kit.box("timber", c + b.xform(Vector3(0, 1.95, front + 0.02)), Vector3(1.4, 0.14, 0.1), rot)
	# ганок
	kit.box("stonewall", c + b.xform(Vector3(0, 0.08, hd + 0.45)), Vector3(1.6, 0.16, 0.8), rot, 1.0, Color(0.9, 0.9, 0.88))
	# дах
	var roof_c = c + Vector3(0, wall_h, 0)
	var roof_col = Color(1, 1, 1)
	kit.gable_roof(roof, "plaster", roof_c, w, d, 2.2, 0.45, rot, roof_col)
	kit.roof_snow("snow_roof", roof_c, w, d, 2.2, 0.45, rot)
	# гребінь даху
	kit.box("timber", roof_c + Vector3(0, 2.22, 0), Vector3(w + 1.0, 0.16, 0.18).rotated(Vector3.UP, 0) , rot)
	# димар
	var ch = c + b.xform(Vector3(hw * 0.5, 0, -hd * 0.25))
	kit.box("stonewall", ch + Vector3(0, wall_h + 1.6, 0), Vector3(0.7, 2.4, 0.7), rot, 1.0, Color(0.85, 0.85, 0.85), ["bottom"])
	info["chimneys"].append(ch + Vector3(0, wall_h + 2.9, 0))
	# колізія будинку
	_collider(c + Vector3(0, 2.0, 0), Vector3(w + 0.1, 4.0, d + 0.1), rot)
	# ролі
	var door_out = c + b.xform(Vector3(0, 0, hd + 0.9))
	match role:
		"home":
			var it = _interactable("door_in", "home_door", "home", door_out, {}, null, 1.4)
		"bakery":
			_awning(c, b, rot, front)
			_sign(c + b.xform(Vector3(1.6, 2.6, hd + 0.6)), "bread")
			_spot("bakery_door", c + b.xform(Vector3(1.7, 0, hd + 1.1)))
			_spot("baker_home", door_out)
			# прилавок із хлібом
			var counter = c + b.xform(Vector3(-1.9, 0.45, hd + 0.65))
			kit.box("planks", counter, Vector3(1.4, 0.9, 0.6), rot, 1.0, Color(0.85, 0.7, 0.55))
			_collider(counter, Vector3(1.4, 0.9, 0.6), rot)
			for i in range(3):
				kit.blob("paint", counter + b.xform(Vector3(-0.4 + i * 0.4, 0.55, 0)), Vector3(0.18, 0.1, 0.12), Color(0.78, 0.5, 0.22), rng)
			_barrel(c + b.xform(Vector3(hw + 0.5, 0, hd - 0.4)))
			_barrel(c + b.xform(Vector3(hw + 0.55, 0, hd - 1.2)))
			_crate(c + b.xform(Vector3(hw + 0.6, 0, hd + 0.5)), 0.3)
		"livia":
			_spot("livia_home", door_out)
		"house":
			_spot("trader_home", door_out)
			_crate(c + b.xform(Vector3(-hw - 0.6, 0, hd - 0.3)), 0.1)
			_crate(c + b.xform(Vector3(-hw - 0.6, 0.6, hd - 0.3)), 0.5)
			_logpile(c + b.xform(Vector3(hw + 0.7, 0, 0)), rot)

func _window(c: Vector3, b: Basis, rot: float, local: Vector3) -> void:
	var p = c + b.xform(local)
	var r = b.xform(Vector3(0.38, 0, 0))
	var u = Vector3(0, 0.45, 0)
	kit.quad("window", p - r - u, p + r - u, p + r + u, p - r + u, 1.0 / 0.76)
	kit.box("timber", c + b.xform(local + Vector3(0, -0.5, 0.06)), Vector3(0.95, 0.1, 0.16), rot)

func _window_side(c: Vector3, b: Basis, rot: float, local: Vector3, sgn: int) -> void:
	var p = c + b.xform(local)
	var r = b.xform(Vector3(0, 0, -0.35 * sgn))
	var u = Vector3(0, 0.42, 0)
	kit.quad("window", p - r - u, p + r - u, p + r + u, p - r + u, 1.0 / 0.7)

func _awning(c: Vector3, b: Basis, rot: float, front: float) -> void:
	# смугастий навіс над входом пекарні
	var n = 8
	var width = 3.4
	for i in range(n):
		var x0 = -width / 2 + i * width / n
		var x1 = x0 + width / n
		var col = Color(0.86, 0.36, 0.26) if i % 2 == 0 else Color(0.95, 0.9, 0.8)
		var a = c + b.xform(Vector3(x0, 2.35, front + 1.0))
		var bb = c + b.xform(Vector3(x1, 2.35, front + 1.0))
		var cc = c + b.xform(Vector3(x1, 2.9, front))
		var d = c + b.xform(Vector3(x0, 2.9, front))
		kit.quad("paint", a, bb, cc, d, 1.0, col)
		kit.quad("paint", d, cc, bb, a, 1.0, col * 0.6)

func _sign(p: Vector3, icon: String) -> void:
	kit.box("timber", p + Vector3(0, 0.45, 0), Vector3(0.08, 0.5, 0.08))
	kit.box("planks", p, Vector3(1.0, 0.55, 0.08), 0, 1.0, Color(0.75, 0.6, 0.45))
	var s = Sprite3D.new()
	s.texture = Data.load_icon(icon)
	s.pixel_size = 0.009
	s.translation = p + Vector3(0, 0, 0.06)
	s.shaded = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	root.add_child(s)

func _barrel(p: Vector3) -> void:
	kit.cylinder("planks", p, 0.33, 0.85, 8, Color(0.8, 0.62, 0.45), 0.3)
	kit.cylinder("timber", p + Vector3(0, 0.2, 0), 0.345, 0.06, 8)
	kit.cylinder("timber", p + Vector3(0, 0.62, 0), 0.335, 0.06, 8)
	_collider(p + Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 0.6))

func _crate(p: Vector3, rot: float) -> void:
	kit.box("planks", p + Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6), rot, 1.2, Color(0.9, 0.75, 0.55), ["bottom"])
	_collider(p + Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6), rot)

func _logpile(p: Vector3, rot: float) -> void:
	var b = Basis(Vector3.UP, rot)
	for i in range(3):
		for j in range(3 - i):
			var q = p + b.xform(Vector3(0, 0.18 + i * 0.3, -0.35 + j * 0.35 + i * 0.17))
			kit.box("bark", q, Vector3(1.2, 0.3, 0.3), rot)
	_collider(p + Vector3(0, 0.5, 0), Vector3(1.3, 1.0, 1.1), rot)

func _well(p: Vector3) -> void:
	kit.cylinder("stonewall", p, 0.75, 0.8, 8, Color(0.9, 0.9, 0.88))
	kit.cylinder("water", p + Vector3(0, 0.02, 0), 0.6, 0.75, 8)
	for s in [-1.0, 1.0]:
		kit.box("timber", p + Vector3(s * 0.65, 1.3, 0), Vector3(0.12, 1.4, 0.12))
	kit.gable_roof("roof_slate", "timber", p + Vector3(0, 2.0, 0), 1.6, 1.2, 0.6, 0.1, 0.0)
	kit.box("timber", p + Vector3(0, 1.6, 0), Vector3(1.3, 0.1, 0.1))
	_collider(p + Vector3(0, 0.5, 0), Vector3(1.5, 1.0, 1.5))
	_interactable("well", "well_main", "well", p + Vector3(0.0, 0, 0.0), {}, null, 1.9)
	_spot("well", p + Vector3(0.4, 0, 1.2))

func _lamps() -> void:
	for p in [Vector3(-10.6, 0, -2.7), Vector3(10.6, 0, -2.7), Vector3(-10.6, 0, 2.7), Vector3(10.6, 0, 2.7),
			Vector3(-2.7, 0, -11), Vector3(2.7, 0, 11), Vector3(2.7, 0, -18), Vector3(-2.7, 0, 18)]:
		kit.cylinder("timber", p, 0.08, 2.4, 5)
		kit.box("timber", p + Vector3(0.25, 2.35, 0), Vector3(0.55, 0.07, 0.07))
		kit.box("glow", p + Vector3(0.45, 2.08, 0), Vector3(0.22, 0.3, 0.22), 0, 1.0, Color(1, 1, 1), [])
		kit.box("timber", p + Vector3(0.45, 2.26, 0), Vector3(0.3, 0.06, 0.3))
		info["lamps"].append(p + Vector3(0.45, 2.0, 0))
		_collider(p + Vector3(0, 1.0, 0), Vector3(0.25, 2.0, 0.25))

func _fence_line(a: Vector3, b: Vector3, gap_from := -1.0, gap_to := -1.0) -> void:
	var d = b - a
	var seg_len = d.length()
	var n = int(max(1, round(seg_len / 1.5)))
	var rot = atan2(-d.z, d.x)
	for i in range(n + 1):
		var t = float(i) / n
		var p = a + d * t
		var along = t * seg_len
		if gap_from >= 0 and along > gap_from and along < gap_to:
			continue
		kit.box("timber", p + Vector3(0, 0.45, 0), Vector3(0.12, 0.9, 0.12), rot, 1.0, Color(1.1, 1.05, 1.0))
	for i in range(n):
		var t0 = float(i) / n
		var t1 = float(i + 1) / n
		var along = (t0 + t1) / 2 * seg_len
		if gap_from >= 0 and along > gap_from and along < gap_to:
			continue
		var mid = a + d * (t0 + t1) / 2
		for y in [0.35, 0.7]:
			kit.box("timber", mid + Vector3(0, y, 0), Vector3(seg_len / n, 0.08, 0.06), rot, 1.0, Color(1.15, 1.1, 1.05))
		_collider(mid + Vector3(0, 0.6, 0), Vector3(seg_len / n, 1.2, 0.2), rot)

func _fences_and_props() -> void:
	# паркани дворів
	_fence_line(Vector3(-11, 0, -3.2), Vector3(-11, 0, -11))
	_fence_line(Vector3(11, 0, -3.2), Vector3(11, 0, -11))
	_fence_line(Vector3(-11, 0, 3.2), Vector3(-11, 0, 11))
	_fence_line(Vector3(11, 0, 3.2), Vector3(11, 0, 11))
	# ящики/бочки біля дому гравця
	_barrel(Vector3(-10.2, 0, -4.0))
	_crate(Vector3(-3.6, 0, -5.4), 0.2)
	_crate(Vector3(-3.5, 0, -6.2), -0.1)
	# віз (біля луки, поза ринковою площею)
	var cart = Vector3(8.5, 0, 23.0)
	kit.box("planks", cart + Vector3(0, 0.75, 0), Vector3(1.4, 0.35, 2.2), 0.15, 1.0, Color(0.85, 0.7, 0.55))
	for s in [-1.0, 1.0]:
		kit.cylinder("timber", cart + Vector3(s * 0.8, 0.45, 0.6).rotated(Vector3.UP, 0.15) * Vector3(1, 1, 1), 0.45, 0.1, 8)
	_collider(cart + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 2.3), 0.15)
	# квіткові кущі біля будинків
	var cols = [Color(0.85, 0.35, 0.5), Color(0.95, 0.8, 0.3), Color(0.7, 0.5, 0.9)]
	for p in [Vector3(-9.3, 0, -3.9), Vector3(-4.6, 0, -3.9), Vector3(4.6, 0, 3.9), Vector3(9.4, 0, 3.9), Vector3(-4.6, 0, 4.0)]:
		kit.blob("foliage_c", p + Vector3(0, 0.28, 0), Vector3(0.45, 0.32, 0.4), Color(1, 1, 1), rng)
		for i in range(4):
			kit.blob("paint", p + Vector3(rng.randf_range(-0.3, 0.3), 0.5, rng.randf_range(-0.3, 0.3)), Vector3(0.08, 0.06, 0.08), cols[i % 3], rng)
	# дерева біля будинків
	for p in [Vector3(-12.5 + 1.0, 0, -12), Vector3(-3.5, 0, -12.5), Vector3(4.2, 0, -12.2), Vector3(10.0, 0, -12.8),
			Vector3(-9.8, 0, 12.4), Vector3(9.5, 0, 12.6), Vector3(-9.0, 0, 21.5), Vector3(9.8, 0, 19.0)]:
		_tree(p, rng.randf_range(0.9, 1.25), ["foliage_a", "foliage_b", "foliage_c"][rng.randi() % 3])

# ------------------------------------------------------------------ дерева
func _tree(p: Vector3, s: float, fol: String, collide := true) -> void:
	var trunk_h = 1.8 * s
	kit.cylinder("bark", p, 0.2 * s, trunk_h, 6, Color(1, 1, 1), 0.14 * s)
	var crown = p + Vector3(0, trunk_h + 0.9 * s, 0)
	kit.blob(fol, crown, Vector3(1.4, 1.15, 1.4) * s, Color(1, 1, 1), rng)
	for i in range(3):
		var off = Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.4, 0.5), rng.randf_range(-0.8, 0.8)) * s
		kit.blob(fol, crown + off, Vector3(0.9, 0.8, 0.9) * s * rng.randf_range(0.8, 1.1), Color(rng.randf_range(0.85, 1.1), rng.randf_range(0.85, 1.05), 1.0), rng)
	if collide:
		_collider(p + Vector3(0, 1.0, 0), Vector3(0.5 * s, 2.0, 0.5 * s))

func _pine(p: Vector3, s: float) -> void:
	kit.cylinder("bark", p, 0.18 * s, 1.2 * s, 5)
	for i in range(3):
		kit.cone("foliage_pine", p + Vector3(0, (0.9 + i * 0.9) * s, 0), (1.3 - i * 0.32) * s, 1.5 * s, 7, Color(1, 1, 1))
	_collider(p + Vector3(0, 1.0, 0), Vector3(0.5 * s, 2.0, 0.5 * s))

func _forest() -> void:
	# узлісся на півночі
	var count = int(70 * (0.5 + 0.5 * decor_factor))
	for i in range(count):
		var p = Vector3(rng.randf_range(-42, 42), 0, rng.randf_range(-43, -24))
		if abs(p.x) < 3.2:
			continue
		if (p.x > -18 and p.x < -11) or (p.x > 11 and p.x < 17):
			continue
		if rng.randf() < 0.35:
			_pine(p, rng.randf_range(0.9, 1.4))
		else:
			_tree(p, rng.randf_range(0.9, 1.5), ["foliage_a", "foliage_b", "foliage_c"][rng.randi() % 3])
	# каміння і м'ята біля узлісся
	var rock_spots = [Vector3(-7, 0, -21), Vector3(6.5, 0, -22), Vector3(-22, 0, -16), Vector3(21, 0, -15)]
	for i in range(rock_spots.size()):
		var rp: Vector3 = rock_spots[i]
		var vis = MeshInstance.new()
		vis.mesh = _blob_mesh(Vector3(0.75, 0.5, 0.65), Color(0.78, 0.78, 0.76))
		vis.material_override = kit.materials["rock"]
		vis.translation = rp + Vector3(0, 0.3, 0)
		root.add_child(vis)
		kit.blob("rock", rp + Vector3(0.5, 0.15, 0.4), Vector3(0.35, 0.22, 0.3), Color(0.7, 0.7, 0.68), rng)
		_collider(rp + Vector3(0, 0.4, 0), Vector3(1.2, 0.8, 1.0))
		_interactable("rock", "rock_%d" % i, "rock", rp, {"item": "stone", "count": 1, "skill": "mining", "regrow_minutes": 720, "difficulty": 1.2}, vis, 1.9)
	var herb_spots = [Vector3(-4.5, 0, -19), Vector3(3.8, 0, -20.5), Vector3(-13.5 + 3, 0, -20), Vector3(9.5, 0, -20)]
	for i in range(herb_spots.size()):
		var hp: Vector3 = herb_spots[i]
		var vis = MeshInstance.new()
		vis.mesh = _blob_mesh(Vector3(0.4, 0.3, 0.4), Color(0.55, 0.85, 0.5))
		vis.material_override = kit.materials["crop"]
		vis.translation = hp + Vector3(0, 0.25, 0)
		root.add_child(vis)
		_interactable("herb", "mint_%d" % i, "herb_bush", hp, {"item": "mint", "count": 1, "skill": "herbalism", "regrow_minutes": 1440}, vis, 1.5)
	_spot("forest_edge", Vector3(0, 0, -20))

func _blob_mesh(radius: Vector3, col: Color) -> ArrayMesh:
	var k = MeshKit.new()
	k.materials = kit.materials
	k.blob("crop", Vector3.ZERO, radius, col, rng)
	var tmp = Spatial.new()
	k.commit(tmp)
	var mi: MeshInstance = tmp.get_child(0).get_child(0)
	var m: ArrayMesh = mi.mesh
	tmp.free()
	return m

# ------------------------------------------------------------------ город
func _garden() -> void:
	# город на захід від річки
	var x0 = -38.0
	var x1 = -20.0
	var z0 = -13.0
	var z1 = -3.0
	kit.floor_rect("soil", x0, z0, x1, z1, 0.015, 0.8)
	_fence_line(Vector3(x0 - 0.5, 0, z0 - 0.5), Vector3(x1 + 0.5, 0, z0 - 0.5))
	_fence_line(Vector3(x0 - 0.5, 0, z0 - 0.5), Vector3(x0 - 0.5, 0, z1 + 0.5))
	_fence_line(Vector3(x1 + 0.5, 0, z0 - 0.5), Vector3(x1 + 0.5, 0, z1 + 0.5))
	_fence_line(Vector3(x0 - 0.5, 0, z1 + 0.5), Vector3(x1 + 0.5, 0, z1 + 0.5), 12.0, 16.0)
	var crops = ["cabbage", "carrot", "onion"]
	var idx = 0
	for row in range(3):
		var z = z0 + 1.6 + row * 3.2
		for col in range(4):
			var x = x0 + 2.0 + col * 4.2
			var item: String = crops[(row + col) % 3]
			var vis = Spatial.new()
			vis.translation = Vector3(x, 0, z)
			root.add_child(vis)
			for k in range(3):
				var mi = MeshInstance.new()
				var col_c = Color(0.55, 0.8, 0.4)
				var rad = Vector3(0.32, 0.22, 0.32)
				if item == "carrot":
					rad = Vector3(0.18, 0.35, 0.18)
					col_c = Color(0.4, 0.75, 0.3)
				elif item == "onion":
					rad = Vector3(0.12, 0.4, 0.12)
					col_c = Color(0.5, 0.8, 0.45)
				mi.mesh = _blob_mesh(rad, col_c)
				mi.material_override = kit.materials["crop"]
				mi.translation = Vector3(-0.9 + k * 0.9, rad.y * 0.8, 0)
				vis.add_child(mi)
			_interactable("garden_bed", "bed_%d" % idx, "garden_bed", Vector3(x, 0, z),
				{"item": item, "count": 2, "skill": "farming", "regrow_minutes": 1440 * 2}, vis, 1.8)
			idx += 1
	# гарбузи
	for i in range(int(10 * decor_factor) + 3):
		var p = Vector3(rng.randf_range(-37, -21), 0.22, rng.randf_range(-1.5 + 4, 12))
		kit.blob("decor_autumn", p, Vector3(0.32, 0.24, 0.3), Color(0.95, 0.5, 0.12), rng, 0.1)
		kit.box("decor_autumn", p + Vector3(0, 0.25, 0), Vector3(0.05, 0.1, 0.05), 0, 1.0, Color(0.35, 0.5, 0.2))
	_spot("garden", Vector3(-23.0, 0, -2.2))
	# опудало
	var sc = Vector3(-29, 0, -8)
	kit.box("timber", sc + Vector3(0, 0.9, 0), Vector3(0.1, 1.8, 0.1))
	kit.box("timber", sc + Vector3(0, 1.35, 0), Vector3(1.2, 0.08, 0.08))
	kit.box("paint", sc + Vector3(0, 1.25, 0), Vector3(0.5, 0.55, 0.3), 0, 1.0, Color(0.55, 0.35, 0.25))
	kit.blob("paint", sc + Vector3(0, 1.75, 0), Vector3(0.2, 0.2, 0.2), Color(0.85, 0.75, 0.45), rng)
	kit.cone("thatch", sc + Vector3(0, 1.9, 0), 0.4, 0.35, 7)

# ------------------------------------------------------------------ сад
func _orchard() -> void:
	var i = 0
	for x in [21.0, 26.0, 31.0, 36.0]:
		for z in [-11.0, -5.5]:
			var p = Vector3(x + rng.randf_range(-0.4, 0.4), 0, z)
			_tree(p, 1.0, "foliage_apple")
			var vis = Spatial.new()
			vis.translation = p + Vector3(0, 2.6, 0)
			root.add_child(vis)
			for k in range(6):
				var a = MeshInstance.new()
				a.mesh = _blob_mesh(Vector3(0.12, 0.12, 0.12), Color(0.85, 0.15, 0.1))
				a.material_override = kit.materials["paint"]
				var ang = k * TAU / 6 + rng.randf()
				a.translation = Vector3(cos(ang) * 1.25, rng.randf_range(-0.5, 0.6), sin(ang) * 1.25)
				vis.add_child(a)
			_interactable("apple_tree", "apple_%d" % i, "apple_tree", p,
				{"item": "apple", "count": 2, "skill": "farming", "regrow_minutes": 1440}, vis, 2.0)
			i += 1
	_fence_line(Vector3(18.5, 0, -14), Vector3(39, 0, -14))
	_fence_line(Vector3(39, 0, -14), Vector3(39, 0, -2.5))
	_spot("orchard", Vector3(23.5, 0, -2.6))

# ------------------------------------------------------------------ луки
func _meadow() -> void:
	for i in range(int(14 * decor_factor) + 4):
		var p = Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(20, 40))
		if abs(p.x) < 3 or (p.x > -18 and p.x < -11) or (p.x > 11 and p.x < 17):
			continue
		if rng.randf() < 0.3:
			# копиця сіна
			kit.cylinder("thatch", p, 0.7, 0.9, 8, Color(1, 1, 1), 0.55)
			kit.cone("thatch", p + Vector3(0, 0.9, 0), 0.55, 0.45, 8)
			_collider(p + Vector3(0, 0.6, 0), Vector3(1.3, 1.2, 1.3))
		else:
			kit.blob("foliage_c", p + Vector3(0, 0.3, 0), Vector3(0.6, 0.4, 0.55), Color(1, 1, 1), rng)
	for i in range(int(8 * decor_factor) + 2):
		var p = Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(24, 42))
		if abs(p.x) < 4 or (p.x > -19 and p.x < -10) or (p.x > 10 and p.x < 18):
			continue
		_tree(p, rng.randf_range(1.0, 1.4), ["foliage_a", "foliage_b"][rng.randi() % 2])

# ------------------------------------------------------------------ сезонний декор
func _flower_box(p: Vector3, rot: float) -> void:
	kit.box("planks", p, Vector3(0.85, 0.2, 0.24), rot, 1.0, Color(0.8, 0.6, 0.42))
	var b = Basis(Vector3.UP, rot)
	var spring = [Color(0.95, 0.3, 0.35), Color(1.0, 0.85, 0.3), Color(0.98, 0.6, 0.75)]
	var summer = [Color(0.95, 0.25, 0.2), Color(0.6, 0.45, 0.9), Color(1, 1, 0.95)]
	var autumn = [Color(0.95, 0.55, 0.12), Color(0.75, 0.25, 0.12), Color(0.95, 0.75, 0.2)]
	for i in range(4):
		var q = p + b.xform(Vector3(-0.3 + i * 0.2, 0.15, 0))
		kit.blob("flowers_spring", q, Vector3(0.07, 0.08, 0.07), spring[i % 3], rng)
		kit.blob("flowers_summer", q, Vector3(0.08, 0.07, 0.08), summer[i % 3], rng)
		kit.blob("decor_autumn", q, Vector3(0.08, 0.07, 0.08), autumn[i % 3], rng)
		kit.blob("crop", q + Vector3(0, -0.06, 0), Vector3(0.09, 0.05, 0.09), Color(0.5, 0.75, 0.4), rng)
	kit.box("decor_winter", p + Vector3(0, 0.12, 0), Vector3(0.8, 0.06, 0.22), rot, 1.0, Color(1, 1, 1))

func _tulip(p: Vector3, col: Color) -> void:
	kit.box("flowers_spring", p + Vector3(0, 0.15, 0), Vector3(0.03, 0.3, 0.03), 0, 1.0, Color(0.35, 0.6, 0.25))
	kit.blob("flowers_spring", p + Vector3(0, 0.34, 0), Vector3(0.06, 0.08, 0.06), col, rng, 0.05)

func _flower_patch(p: Vector3, radius: float, n: int) -> void:
	var tul = [Color(0.95, 0.25, 0.3), Color(1.0, 0.85, 0.25), Color(0.98, 0.55, 0.75), Color(1, 1, 1), Color(0.6, 0.35, 0.8)]
	var sum = [Color(0.95, 0.2, 0.15), Color(0.55, 0.45, 0.95), Color(1, 1, 0.92), Color(1.0, 0.75, 0.2)]
	var aut = [Color(0.95, 0.55, 0.12), Color(0.8, 0.3, 0.12), Color(0.92, 0.72, 0.2)]
	for i in range(n):
		var q = p + Vector3(rng.randf_range(-radius, radius), 0, rng.randf_range(-radius, radius))
		_tulip(q, tul[i % tul.size()])
		kit.blob("flowers_summer", q + Vector3(0.12, 0.18, 0.05), Vector3(0.07, 0.05, 0.07), sum[i % sum.size()], rng)
		kit.box("flowers_summer", q + Vector3(0.12, 0.08, 0.05), Vector3(0.025, 0.16, 0.025), 0, 1.0, Color(0.3, 0.55, 0.2))
		kit.blob("decor_autumn", q + Vector3(-0.08, 0.12, 0.08), Vector3(0.1, 0.08, 0.1), aut[i % aut.size()], rng)
	kit.blob("decor_winter", p + Vector3(0, 0.05, 0), Vector3(radius * 0.9, 0.14, radius * 0.9), Color(1, 1, 1), rng, 0.1)

func _seasonal_flowers() -> void:
	var spots = [Vector3(-9.2, 0, -3.6), Vector3(-4.8, 0, -3.6), Vector3(4.8, 0, -3.4), Vector3(9.3, 0, 3.6),
		Vector3(4.8, 0, 3.6), Vector3(-9.3, 0, 3.6), Vector3(-4.0, 0, 2.6), Vector3(-6.5, 0, 11.2), Vector3(6.8, 0, 11.2),
		Vector3(-7.5, 0, 20.6), Vector3(7.6, 0, 20.6)]
	for p in spots:
		_flower_patch(p, 0.45, 5)
	var n = int(20 * decor_factor) + 6
	for i in range(n):
		var p = Vector3(rng.randf_range(-36, 36), 0, rng.randf_range(24, 40))
		if abs(p.x) < 3 or (p.x > -18 and p.x < -11) or (p.x > 11 and p.x < 17):
			continue
		_flower_patch(p, 0.7, 4)
	# снігові замети біля парканів і будинків (зима)
	for p in [Vector3(-10.6, 0, -7), Vector3(10.6, 0, -7), Vector3(-10.6, 0, 7), Vector3(10.6, 0, 7), Vector3(-7, 0, -10.2), Vector3(7, 0, -10.2), Vector3(0, 0, 21.5)]:
		kit.blob("decor_winter", p + Vector3(0, 0.05, 0), Vector3(1.6, 0.22, 0.9), Color(1, 1, 1), rng, 0.15)
	# сніговик на ринковій площі
	var sm = Vector3(3.6, 0, 19.6)
	kit.blob("decor_winter", sm + Vector3(0, 0.38, 0), Vector3(0.42, 0.38, 0.42), Color(1, 1, 1), rng, 0.04)
	kit.blob("decor_winter", sm + Vector3(0, 0.95, 0), Vector3(0.3, 0.28, 0.3), Color(1, 1, 1), rng, 0.04)
	kit.blob("decor_winter", sm + Vector3(0, 1.38, 0), Vector3(0.2, 0.2, 0.2), Color(1, 1, 1), rng, 0.04)
	kit.cone("decor_winter", sm + Vector3(0, 1.38, 0.17), 0.04, 0.2, 5, Color(1.0, 0.5, 0.15))
	_collider(sm + Vector3(0, 0.6, 0), Vector3(0.8, 1.2, 0.8))

# ------------------------------------------------------------------ ринок
func _market() -> void:
	kit.floor_rect("cobble", -7.5, 11.0, 7.5, 21.5, 0.014, 1.4)
	for z in [11.0, 21.5]:
		kit.box("stonewall", Vector3(-4.75, 0.03, z), Vector3(5.5, 0.06, 0.18), 0, 1.0, Color(0.8, 0.78, 0.75))
		kit.box("stonewall", Vector3(4.75, 0.03, z), Vector3(5.5, 0.06, 0.18), 0, 1.0, Color(0.8, 0.78, 0.75))
	var red = Color(0.82, 0.3, 0.24)
	var blue = Color(0.26, 0.4, 0.62)
	var green = Color(0.32, 0.55, 0.32)
	_stall(Vector3(-5.2, 0, 15.0), PI / 2, red, ["apple", "cabbage", "pumpkin"])
	_stall(Vector3(5.2, 0, 15.0), -PI / 2, blue, ["bread", "honey", "flour"])
	_stall(Vector3(-4.5, 0, 20.3), 0.0, green, ["herbs", "pots", "cloth"])
	_spot("market", Vector3(-6.0, 0, 15.0))
	_spot("square", Vector3(2.4, 0, 13.6))
	# лавки
	for p in [Vector3(2.8, 0, 12.2), Vector3(-2.8, 0, 12.2)]:
		kit.box("planks", p + Vector3(0, 0.42, 0), Vector3(1.6, 0.08, 0.42), 0, 1.0, Color(0.85, 0.66, 0.48))
		for s in [-0.65, 0.65]:
			kit.box("timber", p + Vector3(s, 0.2, 0), Vector3(0.08, 0.4, 0.36))
		_collider(p + Vector3(0, 0.3, 0), Vector3(1.6, 0.6, 0.45))
	_barrel(Vector3(6.4, 0, 18.0))
	_barrel(Vector3(6.9, 0, 18.7))
	_crate(Vector3(-6.6, 0, 12.4), 0.2)
	_crate(Vector3(-6.4, 0.6, 12.4), 0.5)

func _stall(c: Vector3, rot: float, cloth: Color, goods: Array) -> void:
	var b = Basis(Vector3.UP, rot)
	var w = 2.6
	var d = 1.4
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			kit.box("timber", c + b.xform(Vector3(sx * w / 2, 1.15, sz * d / 2)), Vector3(0.1, 2.3 + (0.3 if sz < 0 else 0.0), 0.1), rot)
	# прилавок
	var counter = c + b.xform(Vector3(0, 0.45, d / 2 - 0.2))
	kit.box("planks", counter, Vector3(w - 0.1, 0.9, 0.55), rot, 1.0, Color(0.85, 0.66, 0.48))
	_collider(c + Vector3(0, 0.6, 0), Vector3(w + 0.2, 1.2, d + 0.2), rot)
	# смугастий навіс
	var n = 6
	for i in range(n):
		var x0 = -w / 2 - 0.1 + i * (w + 0.2) / n
		var x1 = x0 + (w + 0.2) / n
		var col = cloth if i % 2 == 0 else Color(0.95, 0.9, 0.8)
		var a = c + b.xform(Vector3(x0, 2.25, d / 2 + 0.35))
		var bb = c + b.xform(Vector3(x1, 2.25, d / 2 + 0.35))
		var cc = c + b.xform(Vector3(x1, 2.7, -d / 2))
		var dd = c + b.xform(Vector3(x0, 2.7, -d / 2))
		kit.quad("paint", a, bb, cc, dd, 1.0, col)
		kit.quad("paint", dd, cc, bb, a, 1.0, col * 0.6)
	# товари на прилавку
	var top = counter + Vector3(0, 0.5, 0)
	for i in range(3):
		var q = top + b.xform(Vector3(-0.8 + i * 0.8, 0, 0))
		kit.box("planks", q + Vector3(0, -0.02, 0), Vector3(0.6, 0.1, 0.4), rot, 1.0, Color(0.7, 0.52, 0.36))
		var g = goods[i % goods.size()]
		var col = Color(0.85, 0.15, 0.1)
		var r = Vector3(0.09, 0.09, 0.09)
		var cnt = 6
		match g:
			"cabbage":
				col = Color(0.55, 0.78, 0.42)
				r = Vector3(0.13, 0.12, 0.13)
				cnt = 4
			"pumpkin":
				col = Color(0.95, 0.5, 0.12)
				r = Vector3(0.18, 0.13, 0.17)
				cnt = 2
			"bread":
				col = Color(0.8, 0.52, 0.24)
				r = Vector3(0.16, 0.08, 0.1)
				cnt = 3
			"honey":
				col = Color(0.95, 0.7, 0.2)
				r = Vector3(0.08, 0.11, 0.08)
				cnt = 4
			"flour":
				col = Color(0.92, 0.88, 0.78)
				r = Vector3(0.16, 0.16, 0.14)
				cnt = 2
			"herbs":
				col = Color(0.4, 0.7, 0.35)
				r = Vector3(0.12, 0.07, 0.1)
				cnt = 4
			"pots":
				col = Color(0.72, 0.42, 0.26)
				r = Vector3(0.12, 0.13, 0.12)
				cnt = 3
			"cloth":
				col = Color(0.55, 0.35, 0.6)
				r = Vector3(0.2, 0.06, 0.14)
				cnt = 2
		for k in range(cnt):
			var off = Vector3(rng.randf_range(-0.2, 0.2), r.y + 0.03 + (0.06 if k >= 4 else 0.0), rng.randf_range(-0.12, 0.12))
			kit.blob("paint", q + b.xform(off), r, col * rng.randf_range(0.9, 1.08), rng, 0.08)
	# ящики позаду
	_crate(c + b.xform(Vector3(-0.8, 0, -d / 2 - 0.5)), rot + 0.2)

# ------------------------------------------------------------------ водоспад
func _waterfall(x0: float, x1: float, z: float) -> void:
	var cx = (x0 + x1) / 2
	var w = x1 - x0
	# скелястий поріг через річку
	for i in range(7):
		var x = x0 - 1.2 + i * (w + 2.4) / 6.0
		var h = 1.4 if (i == 0 or i == 6) else 0.9
		kit.blob("rock", Vector3(x, h * 0.4 - 0.3, z - 0.4), Vector3(1.0, h, 0.9), Color(0.75, 0.75, 0.72), rng, 0.2)
	for side in [x0 - 1.6, x1 + 1.6]:
		kit.blob("rock", Vector3(side, 0.7, z - 1.2), Vector3(1.4, 1.5, 1.4), Color(0.7, 0.7, 0.68), rng, 0.25)
		kit.blob("rock", Vector3(side, 0.3, z + 0.4), Vector3(0.8, 0.6, 0.7), Color(0.72, 0.72, 0.7), rng, 0.25)
		_collider(Vector3(side, 1.0, z - 0.6), Vector3(2.4, 2.0, 2.6))
	# падаюча вода (шейдер прокрутки)
	for i in range(3):
		var xa = x0 + 0.5 + i * (w - 1.0) / 3.0
		var xb = xa + (w - 1.0) / 3.0 - 0.2
		var top = 0.75
		var a = Vector3(xa, -0.45, z + 0.2)
		var bb = Vector3(xb, -0.45, z + 0.2)
		var cc = Vector3(xb, top, z - 0.35)
		var dd = Vector3(xa, top, z - 0.35)
		kit.quad("waterfall", a, bb, cc, dd, 1.0)
	info["waterfall_foam"] = Vector3(cx, -0.35, z + 0.4)
	info["waterfall_width"] = w

func _autumn_leaves() -> void:
	# опале листя — окрема група, видима лише восени
	var g = Spatial.new()
	g.name = "AutumnLeaves"
	root.add_child(g)
	var k = MeshKit.new()
	k.materials = kit.materials
	var n = int(90 * decor_factor) + 20
	for i in range(n):
		var p = Vector3(rng.randf_range(-24, 24), 0.03, rng.randf_range(-24, 24))
		if (p.x > -17.5 and p.x < -11.5) or (p.x > 11.5 and p.x < 16.5):
			continue
		var s = rng.randf_range(0.6, 1.4)
		var a = p + Vector3(-s, 0, s)
		var b = p + Vector3(s, 0, s)
		var c = p + Vector3(s, 0, -s)
		var d = p + Vector3(-s, 0, -s)
		k.quad("leaves_decal", a, b, c, d, 0.5 / s)
	k.commit(g)
	info["season_groups"]["autumn_leaves"] = g

# ------------------------------------------------------------------ інтер'єр
func _interior() -> void:
	var o = INTERIOR_ORIGIN
	var w = 10.0
	var d = 7.0
	kit.floor_rect("planks", o.x - w / 2, o.z - d / 2, o.x + w / 2, o.z + d / 2, 0.0, 0.6)
	# задня і бічні стіни (зріз «лялькового будинку»)
	kit.box("stonewall", o + Vector3(0, 0.6, -d / 2 - 0.15), Vector3(w + 0.6, 1.2, 0.3), 0, 0.9, Color(1, 1, 1), ["bottom"])
	kit.box("plaster", o + Vector3(0, 2.3, -d / 2 - 0.15), Vector3(w + 0.6, 2.2, 0.3), 0, 0.7, Color(1, 1, 1), ["bottom"])
	for s in [-1.0, 1.0]:
		kit.box("stonewall", o + Vector3(s * (w / 2 + 0.15), 0.6, 0), Vector3(0.3, 1.2, d + 0.3), 0, 0.9, Color(1, 1, 1), ["bottom"])
		kit.box("plaster", o + Vector3(s * (w / 2 + 0.15), 2.3, -0.5), Vector3(0.3, 2.2, d - 1.0), 0, 0.7, Color(1, 1, 1), ["bottom"])
		_collider(o + Vector3(s * (w / 2 + 0.15), 1.5, 0), Vector3(0.3, 3.0, d + 0.3))
	_collider(o + Vector3(0, 1.5, -d / 2 - 0.15), Vector3(w + 0.6, 3.0, 0.3))
	# низька передня стінка з проходом
	for s in [-1.0, 1.0]:
		kit.box("stonewall", o + Vector3(s * (w / 4 + 0.6), 0.25, d / 2 + 0.15), Vector3(w / 2 - 1.2, 0.5, 0.3), 0, 0.9)
		_collider(o + Vector3(s * (w / 4 + 0.6), 1.0, d / 2 + 0.15), Vector3(w / 2 - 1.2, 2.0, 0.3))
	# балки
	for x in [-3.0, 0.0, 3.0]:
		kit.box("timber", o + Vector3(x, 1.7, -d / 2 + 0.02), Vector3(0.18, 3.4, 0.12))
	kit.box("timber", o + Vector3(0, 3.35, -d / 2 + 0.05), Vector3(w, 0.2, 0.15))
	# вікно на задній стіні
	_window(o + Vector3(-2.2, 0, -d / 2), Basis(), 0.0, Vector3(0, 2.0, 0.02))
	# килими
	kit.floor_rect("paint", o.x - 1.8, o.z - 0.6, o.x + 1.4, o.z + 1.8, 0.01, 1.0, Color(0.25, 0.4, 0.28))
	kit.floor_rect("paint", o.x - 1.6, o.z - 0.4, o.x + 1.2, o.z + 1.6, 0.012, 1.0, Color(0.55, 0.3, 0.2))
	# ліжко (ліво-зад)
	var bed = o + Vector3(-3.6, 0, -2.0)
	kit.box("planks", bed + Vector3(0, 0.3, 0), Vector3(1.6, 0.6, 2.4), 0, 1.0, Color(0.8, 0.6, 0.45), ["bottom"])
	kit.box("paint", bed + Vector3(0, 0.65, 0.3), Vector3(1.5, 0.12, 1.8), 0, 1.0, Color(0.3, 0.45, 0.3), ["bottom"])
	kit.box("paint", bed + Vector3(0, 0.68, -0.85), Vector3(1.2, 0.14, 0.45), 0, 1.0, Color(0.92, 0.88, 0.8), ["bottom"])
	_collider(bed + Vector3(0, 0.4, 0), Vector3(1.6, 0.8, 2.4))
	_interactable("bed", "bed", "bed", bed + Vector3(1.2, 0, 0.6), {}, null, 1.6)
	# вогнище (право-зад)
	var hearth = o + Vector3(3.2, 0, -2.85)
	kit.box("stonewall", hearth + Vector3(0, 0.9, 0), Vector3(2.0, 1.8, 0.9), 0, 1.0, Color(0.85, 0.85, 0.85), ["bottom"])
	kit.box("paint", hearth + Vector3(0, 0.45, 0.42), Vector3(1.0, 0.7, 0.1), 0, 1.0, Color(0.08, 0.05, 0.04), ["bottom"])
	kit.box("glow", hearth + Vector3(0, 0.3, 0.46), Vector3(0.7, 0.3, 0.05), 0, 1.0, Color(1.0, 0.55, 0.2), ["bottom"])
	kit.box("stonewall", hearth + Vector3(0, 2.6, 0), Vector3(1.2, 1.6, 0.7), 0, 1.0, Color(0.8, 0.8, 0.8), ["bottom"])
	_collider(hearth + Vector3(0, 0.9, 0), Vector3(2.0, 1.8, 0.9))
	_interactable("hearth", "hearth", "hearth", hearth + Vector3(0, 0, 1.3), {}, null, 1.6)
	info["hearth_fire"] = hearth + Vector3(0, 0.35, 0.5)
	# стіл і лавки
	var table = o + Vector3(-0.2, 0, 0.6)
	kit.box("planks", table + Vector3(0, 0.75, 0), Vector3(2.2, 0.12, 1.1), 0, 1.0, Color(0.85, 0.65, 0.48))
	for sx in [-0.95, 0.95]:
		for sz in [-0.45, 0.45]:
			kit.box("timber", table + Vector3(sx, 0.36, sz), Vector3(0.1, 0.72, 0.1))
	for sz in [-0.9, 0.9]:
		kit.box("planks", table + Vector3(0, 0.42, sz), Vector3(2.0, 0.1, 0.35), 0, 1.0, Color(0.8, 0.6, 0.45))
	_collider(table + Vector3(0, 0.45, 0), Vector3(2.2, 0.9, 2.1))
	kit.blob("paint", table + Vector3(-0.4, 0.86, 0), Vector3(0.2, 0.08, 0.2), Color(0.85, 0.8, 0.7), rng, 0.05)
	kit.blob("paint", table + Vector3(0.5, 0.9, 0.1), Vector3(0.18, 0.12, 0.12), Color(0.8, 0.5, 0.22), rng)
	# полиці з книжками
	var shelf = o + Vector3(0.6, 0, -3.15)
	kit.box("planks", shelf + Vector3(0, 1.1, 0), Vector3(1.6, 2.2, 0.45), 0, 1.0, Color(0.7, 0.5, 0.38), ["bottom"])
	var bcols = [Color(0.55, 0.2, 0.18), Color(0.2, 0.35, 0.5), Color(0.3, 0.45, 0.25), Color(0.6, 0.5, 0.25)]
	for row in range(3):
		for i in range(6):
			kit.box("paint", shelf + Vector3(-0.6 + i * 0.24, 0.55 + row * 0.6, 0.25), Vector3(0.18, 0.4, 0.06), 0, 1.0, bcols[(i + row) % 4], ["bottom"])
	_collider(shelf + Vector3(0, 1.0, 0), Vector3(1.6, 2.0, 0.5))
	_barrel(o + Vector3(4.4, 0, 0.6))
	_crate(o + Vector3(4.3, 0, 1.6), 0.2)
	# вихід
	_interactable("door_out", "home_exit", "home", o + Vector3(0, 0, d / 2 - 0.3), {}, null, 1.5)

# ------------------------------------------------------------------ межі світу
func _bounds() -> void:
	var L = 43.0
	_collider(Vector3(0, 1, -L), Vector3(2 * L, 2, 0.5))
	_collider(Vector3(0, 1, L), Vector3(2 * L, 2, 0.5))
	_collider(Vector3(-L, 1, 0), Vector3(0.5, 2, 2 * L))
	_collider(Vector3(L, 1, 0), Vector3(0.5, 2, 2 * L))

# ------------------------------------------------------------------ допоміжні
func _collider(center: Vector3, size: Vector3, rot_y := 0.0) -> void:
	var cs = CollisionShape.new()
	var bs = BoxShape.new()
	bs.extents = size * 0.5
	cs.shape = bs
	cs.transform = Transform(Basis(Vector3.UP, rot_y), center)
	colliders.add_child(cs)

func _interactable(kind: String, id: String, label: String, pos: Vector3, params: Dictionary, visual, radius: float):
	var n = Spatial.new()
	n.set_script(Interactable)
	n.name = "I_" + id
	n.kind = kind
	n.node_id = id
	n.label_key = label
	n.params = params
	n.visual = visual
	n.radius = radius
	n.translation = pos
	root.add_child(n)
	info["interactables"].append(n)
	return n

func _spot(name: String, pos: Vector3) -> void:
	var road = pos
	if abs(pos.z) > abs(pos.x):
		road = Vector3(0, 0, pos.z)
	else:
		road = Vector3(pos.x, 0, 0)
	info["spots"][name] = {"pos": pos, "road": road}
