extends Node
# Atmosphere — добовий цикл (сонце, небо, ліхтарі, вікна), сезони (кольори трави/листя,
# сніг на дахах, опале листя), погода (дощ, сніг, туман, листопад) з урахуванням профілю якості.

var world_env: WorldEnvironment
var env: Environment
var sun: DirectionalLight
var materials = {}
var lamp_lights = []
var lamp_positions = []
var season_groups = {}
var root: Spatial
var follow: Spatial
var particles = {}   # rain/snow/leaves -> CPUParticles
var smoke = []
var interior_mode = false
var interior_light: OmniLight
var hearth_particles: CPUParticles
var actors_tint = Color(1, 1, 1)
var weather_fog = 0.0

# Ключові кадри доби: [година, колір сонця, енергія, колір неба/фону, ambient, ambient energy]
const KEYS = [
	[0.0,  Color(0.4, 0.48, 0.8), 0.22, Color(0.05, 0.06, 0.13), Color(0.36, 0.42, 0.66), 0.75],
	[5.0,  Color(0.48, 0.5, 0.8), 0.26, Color(0.1, 0.1, 0.18), Color(0.4, 0.42, 0.62), 0.75],
	[6.5,  Color(1.0, 0.62, 0.38), 0.55, Color(0.55, 0.42, 0.38), Color(0.62, 0.5, 0.48), 0.7],
	[9.0,  Color(1.0, 0.93, 0.8), 1.0, Color(0.55, 0.7, 0.85), Color(0.7, 0.68, 0.66), 0.75],
	[15.0, Color(1.0, 0.9, 0.75), 1.0, Color(0.55, 0.68, 0.82), Color(0.72, 0.66, 0.6), 0.75],
	[18.0, Color(1.0, 0.6, 0.32), 0.7, Color(0.75, 0.45, 0.3), Color(0.68, 0.5, 0.42), 0.7],
	[20.0, Color(0.6, 0.4, 0.55), 0.3, Color(0.2, 0.15, 0.25), Color(0.4, 0.34, 0.5), 0.6],
	[22.0, Color(0.4, 0.48, 0.8), 0.22, Color(0.05, 0.06, 0.13), Color(0.36, 0.42, 0.66), 0.75],
	[24.0, Color(0.4, 0.48, 0.8), 0.22, Color(0.05, 0.06, 0.13), Color(0.36, 0.42, 0.66), 0.75],
]

# Сезонні кольори: трава, крона A/B/C, яблуня, хвоя
const SEASON_COLORS = {
	"spring": {"grass": Color(0.55, 0.78, 0.38), "a": Color(0.62, 0.85, 0.42), "b": Color(0.98, 0.78, 0.86), "c": Color(0.5, 0.78, 0.36), "apple": Color(0.95, 0.85, 0.9), "pine": Color(0.3, 0.52, 0.32)},
	"summer": {"grass": Color(0.45, 0.68, 0.3), "a": Color(0.36, 0.62, 0.26), "b": Color(0.45, 0.7, 0.3), "c": Color(0.3, 0.55, 0.24), "apple": Color(0.38, 0.62, 0.28), "pine": Color(0.24, 0.45, 0.28)},
	"autumn": {"grass": Color(0.8, 0.64, 0.34), "a": Color(0.98, 0.55, 0.16), "b": Color(0.9, 0.3, 0.12), "c": Color(1.0, 0.75, 0.25), "apple": Color(0.85, 0.6, 0.22), "pine": Color(0.26, 0.42, 0.28)},
	"winter": {"grass": Color(1.0, 1.0, 1.0), "a": Color(0.9, 0.94, 1.0), "b": Color(0.86, 0.9, 0.97), "c": Color(0.94, 0.96, 1.0), "apple": Color(0.9, 0.93, 1.0), "pine": Color(0.78, 0.88, 0.92)},
}

# Сезонне світло: множник кольору сонця/неба (rgb) і яскравості (a)
const SEASON_LIGHT = {
	"spring": Color(1.0, 1.0, 0.98, 1.0),
	"summer": Color(1.04, 1.02, 0.94, 1.12),
	"autumn": Color(1.08, 0.94, 0.78, 0.98),
	"winter": Color(0.86, 0.93, 1.1, 0.92),
}
var foam: CPUParticles
var water_frozen = false

func make_foam(p: Vector3, width: float) -> void:
	foam = CPUParticles.new()
	foam.translation = p
	foam.amount = int(max(8, 28 * Settings.p("particles")))
	foam.lifetime = 1.1
	foam.emission_shape = CPUParticles.EMISSION_SHAPE_BOX
	foam.emission_box_extents = Vector3(width * 0.4, 0.05, 0.2)
	foam.direction = Vector3(0, 1, 0.6)
	foam.spread = 35.0
	foam.initial_velocity = 0.9
	foam.gravity = Vector3(0, -1.2, 0)
	var q = QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	foam.mesh = q
	var m = SpatialMaterial.new()
	m.flags_transparent = true
	m.flags_unshaded = true
	m.params_billboard_mode = SpatialMaterial.BILLBOARD_ENABLED
	m.albedo_texture = _soft_dot()
	m.albedo_color = Color(0.95, 0.97, 1.0, 0.7)
	foam.material_override = m
	foam.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	root.add_child(foam)

func setup(r: Spatial, mats: Dictionary, lamps: Array, chimneys: Array, groups: Dictionary) -> void:
	root = r
	materials = mats
	lamp_positions = lamps
	season_groups = groups
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_color = Color(0.7, 0.68, 0.66)
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_depth_enabled = true
	env.fog_height_enabled = false
	env.fog_depth_begin = 30.0
	env.fog_depth_end = 70.0
	env.fog_depth_curve = 1.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world_env = WorldEnvironment.new()
	world_env.environment = env
	root.add_child(world_env)
	sun = DirectionalLight.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.shadow_enabled = Settings.p("shadows")
	sun.directional_shadow_mode = DirectionalLight.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_bias = 0.08
	sun.light_specular = 0.2
	root.add_child(sun)
	for p in lamp_positions:
		var l = OmniLight.new()
		l.translation = p
		l.omni_range = 7.5
		l.light_color = Color(1.0, 0.72, 0.4)
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		root.add_child(l)
		lamp_lights.append(l)
	for c in chimneys:
		smoke.append(_make_smoke(c))
	_make_weather_particles()
	apply_quality()

func set_follow(n: Spatial) -> void:
	follow = n

func _make_smoke(p: Vector3) -> CPUParticles:
	var s = CPUParticles.new()
	s.translation = p
	s.amount = 10
	s.lifetime = 4.0
	s.direction = Vector3(0.3, 1, 0)
	s.spread = 12.0
	s.initial_velocity = 0.6
	s.gravity = Vector3(0.15, 0.05, 0)
	s.scale_amount = 0.6
	var curve = Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	s.scale_amount_curve = curve
	var q = QuadMesh.new()
	q.size = Vector2(0.6, 0.6)
	s.mesh = q
	var m = SpatialMaterial.new()
	m.flags_transparent = true
	m.flags_unshaded = true
	m.params_billboard_mode = SpatialMaterial.BILLBOARD_ENABLED
	m.albedo_color = Color(0.75, 0.75, 0.78, 0.28)
	m.albedo_texture = _soft_dot()
	s.material_override = m
	s.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	root.add_child(s)
	return s

var _dot_tex: ImageTexture
func _soft_dot() -> ImageTexture:
	if _dot_tex:
		return _dot_tex
	var img = Image.new()
	img.create(16, 16, false, Image.FORMAT_RGBA8)
	img.lock()
	for y in range(16):
		for x in range(16):
			var d = Vector2(x - 7.5, y - 7.5).length() / 7.5
			img.set_pixel(x, y, Color(1, 1, 1, clamp(1.0 - d, 0.0, 1.0)))
	img.unlock()
	_dot_tex = ImageTexture.new()
	_dot_tex.create_from_image(img, Texture.FLAG_FILTER)
	return _dot_tex

func _make_weather_particles() -> void:
	# дощ
	var rain = CPUParticles.new()
	rain.amount = 400
	rain.lifetime = 0.9
	rain.emission_shape = CPUParticles.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(16, 0.5, 14)
	rain.direction = Vector3(0.1, -1, 0)
	rain.spread = 2.0
	rain.initial_velocity = 18.0
	rain.gravity = Vector3(0, -10, 0)
	var rq = QuadMesh.new()
	rq.size = Vector2(0.03, 0.5)
	rain.mesh = rq
	var rm = SpatialMaterial.new()
	rm.flags_transparent = true
	rm.flags_unshaded = true
	rm.params_billboard_mode = SpatialMaterial.BILLBOARD_FIXED_Y
	rm.albedo_color = Color(0.7, 0.8, 0.95, 0.45)
	rain.material_override = rm
	particles["rain"] = rain
	# сніг
	var snow = CPUParticles.new()
	snow.amount = 350
	snow.lifetime = 5.0
	snow.emission_shape = CPUParticles.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(16, 0.5, 14)
	snow.direction = Vector3(0.2, -1, 0)
	snow.spread = 25.0
	snow.initial_velocity = 1.6
	snow.gravity = Vector3(0, -0.4, 0)
	var sq = QuadMesh.new()
	sq.size = Vector2(0.16, 0.16)
	snow.mesh = sq
	var sm = SpatialMaterial.new()
	sm.flags_transparent = true
	sm.flags_unshaded = true
	sm.params_billboard_mode = SpatialMaterial.BILLBOARD_ENABLED
	sm.albedo_texture = _soft_dot()
	sm.albedo_color = Color(1, 1, 1, 0.9)
	snow.material_override = sm
	particles["snow"] = snow
	# листопад
	var leaves = CPUParticles.new()
	leaves.amount = 45
	leaves.lifetime = 7.0
	leaves.emission_shape = CPUParticles.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(15, 0.5, 13)
	leaves.direction = Vector3(1, -0.4, 0.2)
	leaves.spread = 40.0
	leaves.initial_velocity = 1.2
	leaves.gravity = Vector3(0.3, -0.5, 0)
	leaves.angular_velocity = 120.0
	leaves.angular_velocity_random = 1.0
	var lq = QuadMesh.new()
	lq.size = Vector2(0.08, 0.06)
	leaves.mesh = lq
	var lm = SpatialMaterial.new()
	lm.flags_unshaded = true
	lm.params_billboard_mode = SpatialMaterial.BILLBOARD_PARTICLES
	lm.vertex_color_use_as_albedo = true
	leaves.material_override = lm
	var grad = Gradient.new()
	grad.set_color(0, Color(0.95, 0.55, 0.15))
	grad.set_color(1, Color(0.8, 0.3, 0.1))
	leaves.color_ramp = grad
	particles["leaves"] = leaves
	for k in particles.keys():
		var p: CPUParticles = particles[k]
		p.local_coords = false
		p.emitting = false
		p.visible = false
		p.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)

func apply_quality() -> void:
	if sun:
		sun.shadow_enabled = Settings.p("shadows") and not interior_mode
	var pf: float = Settings.p("particles")
	if particles.has("rain"):
		particles["rain"].amount = int(max(40, 400 * pf))
		particles["snow"].amount = int(max(40, 350 * pf))
		particles["leaves"].amount = int(max(10, 45 * pf))
	for s in smoke:
		s.visible = Settings.p("smoke")
		s.emitting = Settings.p("smoke")
	var vd: float = Settings.p("view_distance")
	env.fog_depth_begin = vd * 0.45
	env.fog_depth_end = vd
	update_time()
	update_weather()

func _process(_delta: float) -> void:
	if follow:
		var p = follow.global_transform.origin
		for k in particles.keys():
			particles[k].translation = p + Vector3(0, 9 if k != "leaves" else 3.5, 0)

func update_time() -> void:
	var h = Game.minutes / 60.0
	var a: Array = KEYS[0]
	var b: Array = KEYS[KEYS.size() - 1]
	for i in range(KEYS.size() - 1):
		if h >= KEYS[i][0] and h <= KEYS[i + 1][0]:
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var t = 0.0
	if b[0] > a[0]:
		t = (h - a[0]) / (b[0] - a[0])
	var sun_col: Color = a[1].linear_interpolate(b[1], t)
	var st: Color = SEASON_LIGHT[Game.season_key()]
	sun_col = Color(sun_col.r * st.r, sun_col.g * st.g, sun_col.b * st.b)
	var sun_e: float = lerp(a[2], b[2], t)
	var sky: Color = a[3].linear_interpolate(b[3], t)
	var amb: Color = a[4].linear_interpolate(b[4], t)
	var amb_e: float = lerp(a[5], b[5], t)
	amb = Color(amb.r * st.r, amb.g * st.g, amb.b * st.b)
	sun_e *= st.a
	# хмарність/дощ приглушують
	var dim = 1.0
	if Game.weather == "rain":
		dim = 0.6
	elif Game.weather == "fog":
		dim = 0.75
	elif Game.weather == "snow":
		dim = 0.8
	if interior_mode:
		sun.light_energy = 0.0
		env.background_color = Color(0.02, 0.015, 0.01)
		env.ambient_light_color = Color(0.55, 0.42, 0.32)
		env.ambient_light_energy = 0.55
		actors_tint = Color(1.0, 0.86, 0.72)
	else:
		sun.light_color = sun_col
		sun.light_energy = sun_e * dim
		# сонце рухається небом
		var day_t = clamp((h - 6.0) / 13.0, 0.0, 1.0)
		var elev = 25.0 + 40.0 * sin(day_t * PI)
		if h < 5.5 or h > 20.5:
			elev = 50.0  # «місячне» світло згори
		sun.rotation_degrees = Vector3(-elev, -60.0 + day_t * 120.0, 0)
		env.background_color = sky * dim
		env.ambient_light_color = amb
		env.ambient_light_energy = amb_e * (0.85 + 0.15 * dim)
		var bright: float = clamp(sun_e * dim * 0.55 + amb_e * 0.6, 0.35, 1.0)
		actors_tint = Color(bright, bright, bright).linear_interpolate(sun_col, 0.18)
		actors_tint.a = 1.0
	env.fog_color = env.background_color.linear_interpolate(Color(0.7, 0.72, 0.75), 0.25 if Game.weather == "fog" else 0.0)
	# ніч: вікна світяться, ліхтарі горять
	var night: float = clamp((0.75 - sun_e) / 0.5, 0.0, 1.0)
	if materials.has("window"):
		materials["window"].emission_energy = night * 0.85 + (0.15 if Game.weather != "clear" else 0.0)
	if materials.has("glow"):
		materials["glow"].albedo_color = Color(1.0, 0.85, 0.55).linear_interpolate(Color(0.55, 0.5, 0.42), 1.0 - night)
	var lights_on = Settings.p("lights") and night > 0.3 and not interior_mode
	for l in lamp_lights:
		l.visible = lights_on
		l.light_energy = 1.8 * night
	if interior_light:
		interior_light.visible = interior_mode

func update_season() -> void:
	var key = Game.season_key()
	var c: Dictionary = SEASON_COLORS[key]
	var winter = key == "winter"
	materials["grass"].albedo_texture = load("res://assets/textures/snow.png" if winter else "res://assets/textures/grass.png")
	materials["grass"].albedo_color = c["grass"]
	materials["foliage_a"].albedo_color = c["a"]
	materials["foliage_b"].albedo_color = c["b"]
	materials["foliage_c"].albedo_color = c["c"]
	materials["foliage_apple"].albedo_color = c["apple"]
	materials["foliage_pine"].albedo_color = c["pine"]
	water_frozen = winter
	materials["water"].set_shader_param("frozen", 1.0 if winter else 0.0)
	if materials.has("waterfall"):
		materials["waterfall"].set_shader_param("frozen", 1.0 if winter else 0.0)
	if foam:
		foam.emitting = not winter
		foam.visible = not winter
	materials["crop"].albedo_color = Color(0.9, 0.92, 0.95) if winter else Color(1, 1, 1)
	# взимку крони не зникають, а стають засніженими (білий відтінок)
	_set_group_visible("Mat_snow_roof", winter)
	_set_group_visible("Mat_flowers_spring", key == "spring")
	_set_group_visible("Mat_flowers_summer", key == "summer")
	_set_group_visible("Mat_decor_autumn", key == "autumn")
	_set_group_visible("Mat_decor_winter", winter)
	if season_groups.has("autumn_leaves"):
		season_groups["autumn_leaves"].visible = key == "autumn" and Settings.p("decor") > 0.3
	update_weather()

func _set_group_visible(name: String, v: bool) -> void:
	var g = root.get_node_or_null(name)
	if g:
		g.visible = v

func update_weather() -> void:
	if not particles.has("rain"):
		return
	var w = Game.weather
	var outdoor = not interior_mode
	_set_particles("rain", outdoor and w == "rain")
	_set_particles("snow", outdoor and w == "snow")
	_set_particles("leaves", outdoor and Game.season_key() == "autumn" and w != "rain" and Settings.p("particles") > 0.2)
	var vd: float = Settings.p("view_distance")
	if w == "fog" and outdoor:
		env.fog_depth_begin = 4.0
		env.fog_depth_end = 28.0
	else:
		env.fog_depth_begin = vd * 0.45
		env.fog_depth_end = vd
	update_time()

func _set_particles(k: String, on: bool) -> void:
	var p: CPUParticles = particles[k]
	p.visible = on
	p.emitting = on

func set_interior(on: bool, light_pos := Vector3.ZERO, fire_pos := Vector3.ZERO) -> void:
	interior_mode = on
	if on and interior_light == null:
		interior_light = OmniLight.new()
		interior_light.translation = light_pos + Vector3(0, 0.6, 1.0)
		interior_light.omni_range = 11.0
		interior_light.light_color = Color(1.0, 0.65, 0.35)
		interior_light.light_energy = 1.6
		root.add_child(interior_light)
		hearth_particles = CPUParticles.new()
		hearth_particles.translation = fire_pos
		hearth_particles.amount = 16
		hearth_particles.lifetime = 0.8
		hearth_particles.direction = Vector3(0, 1, 0)
		hearth_particles.spread = 15.0
		hearth_particles.initial_velocity = 0.8
		hearth_particles.gravity = Vector3(0, 0.6, 0)
		var q = QuadMesh.new()
		q.size = Vector2(0.12, 0.12)
		hearth_particles.mesh = q
		var m = SpatialMaterial.new()
		m.flags_unshaded = true
		m.flags_transparent = true
		m.params_billboard_mode = SpatialMaterial.BILLBOARD_ENABLED
		m.albedo_texture = _soft_dot()
		m.albedo_color = Color(1.0, 0.6, 0.2, 0.9)
		hearth_particles.material_override = m
		root.add_child(hearth_particles)
	if interior_light:
		interior_light.visible = on
		hearth_particles.emitting = on
	sun.shadow_enabled = Settings.p("shadows") and not on
	update_weather()
