extends Reference
# MeshKit — будує статичну геометрію low-poly через SurfaceTool і зливає її
# у невелику кількість MeshInstance: один меш на (матеріал × чанк 16 м).
# Це тримає кількість draw calls низькою на слабких GPU (GLES2).

const CHUNK = 16.0

var materials = {}   # name -> SpatialMaterial
var _tools = {}      # "mat|cx|cz" -> SurfaceTool
var _counts = {}     # key -> vertex count

func material(name: String) -> SpatialMaterial:
	return materials[name]

func _tool(mat: String, pos: Vector3) -> SurfaceTool:
	var cx = int(floor(pos.x / CHUNK))
	var cz = int(floor(pos.z / CHUNK))
	var key = "%s|%d|%d" % [mat, cx, cz]
	if not _tools.has(key):
		var st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_counts[key] = 0
	_counts[key] += 1
	return _tools[key]

func tri(mat: String, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, col := Color(1, 1, 1), anchor = null) -> void:
	var n = (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var st = _tool(mat, anchor if anchor != null else (a + b + c) / 3.0)
	# n — зовнішня нормаль; Godot вважає лицьовими грані з обходом за годинниковою стрілкою,
	# тож вершини віддаються в порядку a, c, b
	for v in [[a, ua], [c, uc], [b, ub]]:
		st.add_color(col)
		st.add_normal(n)
		st.add_uv(v[1])
		st.add_vertex(v[0])

# Чотирикутник a-b-c-d проти годинникової стрілки, якщо дивитися з боку нормалі
# (a — низ-ліво, b — низ-право, c — верх-право, d — верх-ліво)
func quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv_scale := 1.0, col := Color(1, 1, 1), anchor = null) -> void:
	var w = (b - a).length() * uv_scale
	var h = (d - a).length() * uv_scale
	var an = anchor if anchor != null else (a + c) * 0.5
	tri(mat, a, b, c, Vector2(0, h), Vector2(w, h), Vector2(w, 0), col, an)
	tri(mat, a, c, d, Vector2(0, h), Vector2(w, 0), Vector2(0, 0), col, an)

# Горизонтальний прямокутник на висоті y (видно зверху)
func floor_rect(mat: String, x0: float, z0: float, x1: float, z1: float, y := 0.0, uv_scale := 0.5, col := Color(1, 1, 1)) -> void:
	# розбиваємо на чанки, щоб усе лягало в свої чанки
	var xs = _splits(x0, x1)
	var zs = _splits(z0, z1)
	for i in range(xs.size() - 1):
		for j in range(zs.size() - 1):
			var a = Vector3(xs[i], y, zs[j + 1])
			var b = Vector3(xs[i + 1], y, zs[j + 1])
			var c = Vector3(xs[i + 1], y, zs[j])
			var d = Vector3(xs[i], y, zs[j])
			tri(mat, a, b, c, Vector2(a.x, a.z) * uv_scale, Vector2(b.x, b.z) * uv_scale, Vector2(c.x, c.z) * uv_scale, col)
			tri(mat, a, c, d, Vector2(a.x, a.z) * uv_scale, Vector2(c.x, c.z) * uv_scale, Vector2(d.x, d.z) * uv_scale, col)

func _splits(a: float, b: float) -> Array:
	var out = [a]
	var k = floor(a / CHUNK) * CHUNK + CHUNK
	while k < b - 0.001:
		out.append(k)
		k += CHUNK
	out.append(b)
	return out

# Коробка з поворотом навколо Y. skip: масив назв граней для пропуску ("bottom","top")
func box(mat: String, center: Vector3, size: Vector3, rot_y := 0.0, uv_scale := 1.0, col := Color(1, 1, 1), skip := ["bottom"], top_mat := "") -> void:
	var hx = size.x * 0.5
	var hy = size.y * 0.5
	var hz = size.z * 0.5
	var basis = Basis(Vector3.UP, rot_y)
	var p = []
	for c in [Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz),
			Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)]:
		p.append(center + basis.xform(c))
	var an = center
	# front (+z)
	quad(mat, p[3], p[2], p[6], p[7], uv_scale, col, an)
	# back (-z)
	quad(mat, p[1], p[0], p[4], p[5], uv_scale, col, an)
	# right (+x)
	quad(mat, p[2], p[1], p[5], p[6], uv_scale, col, an)
	# left (-x)
	quad(mat, p[0], p[3], p[7], p[4], uv_scale, col, an)
	if not skip.has("top"):
		quad(top_mat if top_mat != "" else mat, p[7], p[6], p[5], p[4], uv_scale, col, an)
	if not skip.has("bottom"):
		quad(mat, p[0], p[1], p[2], p[3], uv_scale, col, an)

# Двосхилий дах: гребінь уздовж локальної осі X
func gable_roof(mat: String, gable_mat: String, center: Vector3, width: float, depth: float, height: float, overhang := 0.35, rot_y := 0.0, col := Color(1, 1, 1)) -> void:
	var basis = Basis(Vector3.UP, rot_y)
	var hx = width * 0.5 + overhang
	var hz = depth * 0.5 + overhang
	var y0 = -0.15
	var ridge_l = center + basis.xform(Vector3(-hx, height, 0))
	var ridge_r = center + basis.xform(Vector3(hx, height, 0))
	var fl = center + basis.xform(Vector3(-hx, y0, hz))
	var fr = center + basis.xform(Vector3(hx, y0, hz))
	var bl = center + basis.xform(Vector3(-hx, y0, -hz))
	var br = center + basis.xform(Vector3(hx, y0, -hz))
	quad(mat, fl, fr, ridge_r, ridge_l, 0.8, col, center)
	quad(mat, br, bl, ridge_l, ridge_r, 0.8, col, center)
	# фронтони (трикутні стіни) — трохи всередині звису
	var gx = width * 0.5
	var gz = depth * 0.5
	var gl_a = center + basis.xform(Vector3(-gx, y0, gz))
	var gl_b = center + basis.xform(Vector3(-gx, y0, -gz))
	var gl_t = center + basis.xform(Vector3(-gx, height - overhang * height / hz, 0))
	tri(gable_mat, gl_a, gl_t, gl_b, Vector2(0, 1), Vector2(0.5 * depth, 0), Vector2(depth, 1), col, center)
	var gr_a = center + basis.xform(Vector3(gx, y0, -gz))
	var gr_b = center + basis.xform(Vector3(gx, y0, gz))
	var gr_t = center + basis.xform(Vector3(gx, height - overhang * height / hz, 0))
	tri(gable_mat, gr_a, gr_t, gr_b, Vector2(0, 1), Vector2(0.5 * depth, 0), Vector2(depth, 1), col, center)
	# нижня сторона звису (щоб дах не був «паперовим» знизу)
	quad(mat, ridge_l, ridge_r, fr, fl, 0.8, col * 0.5, center)
	quad(mat, ridge_r, ridge_l, bl, br, 0.8, col * 0.5, center)

# Шар снігу на даху (окремий матеріал, видно лише взимку)
func roof_snow(mat: String, center: Vector3, width: float, depth: float, height: float, overhang := 0.35, rot_y := 0.0) -> void:
	var basis = Basis(Vector3.UP, rot_y)
	var hx = width * 0.5 + overhang + 0.02
	var hz = depth * 0.5 + overhang
	var off = 0.08
	var ridge_l = center + basis.xform(Vector3(-hx, height + off, 0))
	var ridge_r = center + basis.xform(Vector3(hx, height + off, 0))
	var fl = center + basis.xform(Vector3(-hx, -0.15 + off + height * 0.25, hz * 0.75))
	var fr = center + basis.xform(Vector3(hx, -0.15 + off + height * 0.25, hz * 0.75))
	var bl = center + basis.xform(Vector3(-hx, -0.15 + off + height * 0.25, -hz * 0.75))
	var br = center + basis.xform(Vector3(hx, -0.15 + off + height * 0.25, -hz * 0.75))
	quad(mat, fl, fr, ridge_r, ridge_l, 0.5, Color(1, 1, 1), center)
	quad(mat, br, bl, ridge_l, ridge_r, 0.5, Color(1, 1, 1), center)

func cylinder(mat: String, base: Vector3, radius: float, height: float, segs := 6, col := Color(1, 1, 1), radius_top := -1.0) -> void:
	if radius_top < 0:
		radius_top = radius
	for i in range(segs):
		var a0 = TAU * i / segs
		var a1 = TAU * (i + 1) / segs
		var p0 = base + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 = base + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var q0 = base + Vector3(cos(a0) * radius_top, height, sin(a0) * radius_top)
		var q1 = base + Vector3(cos(a1) * radius_top, height, sin(a1) * radius_top)
		var u0 = float(i) / segs * 2.0
		var u1 = float(i + 1) / segs * 2.0
		tri(mat, p0, q1, p1, Vector2(u0, height), Vector2(u1, 0), Vector2(u1, height), col, base)
		tri(mat, p0, q0, q1, Vector2(u0, height), Vector2(u0, 0), Vector2(u1, 0), col, base)
		# кришка
		tri(mat, base + Vector3(0, height, 0), q1, q0, Vector2(0.5, 0.5), Vector2(u1, 0), Vector2(u0, 0), col, base)

func cone(mat: String, base: Vector3, radius: float, height: float, segs := 7, col := Color(1, 1, 1)) -> void:
	var top = base + Vector3(0, height, 0)
	for i in range(segs):
		var a0 = TAU * i / segs
		var a1 = TAU * (i + 1) / segs
		var p0 = base + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 = base + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		tri(mat, p0, top, p1, Vector2(0, 1), Vector2(0.5, 0), Vector2(1, 1), col, base)

# Низькополігональна «крона»: ікосаедр із шумом вершин, плоске затінення
const ICO_V = [
	Vector3(-1, 1.618, 0), Vector3(1, 1.618, 0), Vector3(-1, -1.618, 0), Vector3(1, -1.618, 0),
	Vector3(0, -1, 1.618), Vector3(0, 1, 1.618), Vector3(0, -1, -1.618), Vector3(0, 1, -1.618),
	Vector3(1.618, 0, -1), Vector3(1.618, 0, 1), Vector3(-1.618, 0, -1), Vector3(-1.618, 0, 1)]
const ICO_F = [
	[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
	[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]

func blob(mat: String, center: Vector3, radius: Vector3, col: Color, rng: RandomNumberGenerator, jitter := 0.18) -> void:
	var verts = []
	for v in ICO_V:
		var n: Vector3 = v.normalized()
		var j = 1.0 + rng.randf_range(-jitter, jitter)
		verts.append(center + Vector3(n.x * radius.x, n.y * radius.y, n.z * radius.z) * j)
	for f in ICO_F:
		var a: Vector3 = verts[f[0]]
		var b: Vector3 = verts[f[1]]
		var c: Vector3 = verts[f[2]]
		var shade = 0.85 + 0.3 * clamp((a.y + b.y + c.y) / 3.0 - center.y, -radius.y, radius.y) / max(radius.y, 0.01)
		var cc = Color(col.r * shade, col.g * shade, col.b * shade)
		tri(mat, a, b, c, Vector2(a.x, a.z) * 0.6, Vector2(b.x, b.z) * 0.6, Vector2(c.x, c.z) * 0.6, cc, center)

# Завершення: створює MeshInstance-и, згруповані за матеріалом (вузли Mat_<name>)
func commit(parent: Node) -> int:
	var groups = {}
	var count = 0
	for key in _tools.keys():
		var parts: PoolStringArray = key.split("|")
		var mat_name: String = parts[0]
		if not groups.has(mat_name):
			var g = Spatial.new()
			g.name = "Mat_" + mat_name
			parent.add_child(g)
			groups[mat_name] = g
		var st: SurfaceTool = _tools[key]
		var mesh: ArrayMesh = st.commit()
		var mi = MeshInstance.new()
		mi.mesh = mesh
		mi.material_override = materials[mat_name]
		mi.name = "%s_%s_%s" % [mat_name, parts[1], parts[2]]
		var m = materials[mat_name]
		if (m is SpatialMaterial and m.flags_transparent) or mat_name in ["water", "waterfall", "snow_roof", "leaves_decal", "glow"]:
			mi.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		groups[mat_name].add_child(mi)
		count += 1
	_tools.clear()
	_counts.clear()
	return count
