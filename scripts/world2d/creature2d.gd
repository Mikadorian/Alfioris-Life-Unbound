extends KinematicBody2D
# Creature2D — заєць/лисиця: блукає в межах зони, тікає від гравця.
# Фізичне тіло: не проходить крізь воду, стіни, дерева, паркани (ті ж колізії, що й у гравця).

const Art2D = preload("res://scripts/world2d/art2d.gd")

var creature_id = "hare"
var area = Rect2()
var sprite: Sprite
var target = Vector2.ZERO
var speed = 40.0
var status = {}          # slow / root / blind / drain: секунд, що лишилось (від заклинань)
var status_power = {}    # slow: частка зниження швидкості
var flee_speed = 170.0
var wait = 0.0
var hop = 0.0
var hop_height = 4.0
var player: Node2D
var rng = RandomNumberGenerator.new()
var scared = 0.0
var flash = 0.0
var stuck = 0.0
var alert = 0.0          # 0..1 — наскільки тварина помітила гравця (скрадання зменшує)
var others = []          # усі тварини світу (заєць тікає від лисиці, лисиця полює)
var food_spots = []      # точки їжі (грядки, трави) — заєць ходить «поїсти»
var hp = 10.0
var max_hp = 10.0
var cdef = {}
var alive = true
var hidden = false       # поза годинами активності / узимку
var index = 0
var eating = 0.0
var chase = null
signal bit(amount)
signal died(creature)

func configure(d: Dictionary, idx: int) -> void:
	cdef = d
	index = idx
	max_hp = float(d.get("hp", 10))
	hp = max_hp

# Шкода від гравця. Повертає true, якщо тварина впала.
func take_damage(amount: float, from: Vector2, knock := 10.0) -> bool:
	if not alive or hidden:
		return false
	hp -= amount
	hit(from, knock)
	if hp <= 0.0:
		die()
		return true
	# лисиця, загнана в кут або поранена зблизька, може вкусити
	if creature_id == "fox" and player and position.distance_to(player.position) < 40.0 and rng.randf() < float(cdef.get("bite_chance", 0.0)):
		emit_signal("bit", float(cdef.get("bite", 0)))
	return false

func die() -> void:
	alive = false
	visible = false
	set_physics_process(false)
	for c in get_children():
		if c is CollisionShape2D:
			c.disabled = true
	emit_signal("died", self)

func revive() -> void:
	alive = true
	hp = max_hp
	visible = not hidden
	position = _random_point()
	settle()
	set_physics_process(true)
	for c in get_children():
		if c is CollisionShape2D:
			c.disabled = false

func set_hidden(h: bool) -> void:
	if h == hidden:
		return
	hidden = h
	if alive:
		visible = not h
		set_physics_process(not h)
		if not h:
			position = _random_point()
			settle()

# Статуси від заклинань: slow (повільніше), root (стоїть), blind (не помічає гравця).
func apply_status(kind: String, secs: float, power := 0.5) -> void:
	if not alive or hidden:
		return
	status[kind] = max(float(status.get(kind, 0.0)), secs)
	status_power[kind] = power

func has_status(kind: String) -> bool:
	return float(status.get(kind, 0.0)) > 0.0

func _tick_status(delta: float) -> void:
	for k in status.keys():
		status[k] = float(status[k]) - delta
		if status[k] <= 0.0:
			status.erase(k)
			status_power.erase(k)
	if flash <= 0.0 and sprite:
		var col = Color(1, 1, 1)
		if has_status("root"):
			col = Color(0.65, 1.0, 0.65)
		elif has_status("slow"):
			col = Color(0.7, 0.85, 1.0)
		elif has_status("blind"):
			col = Color(1.0, 1.0, 0.7)
		sprite.modulate = col

# Влучання: тварина відскакує й довго тікає.
func hit(from: Vector2, knock := 10.0) -> void:
	scared = 4.0
	flash = 0.25
	var away = (position - from).normalized()
	if away == Vector2.ZERO:
		away = Vector2.RIGHT
	move_and_collide(away * knock)
	target = position + away * 220.0
	target.x = clamp(target.x, area.position.x, area.end.x)
	target.y = clamp(target.y, area.position.y, area.end.y)
	wait = 0.0

func setup(id: String, zone: Rect2, seed_v: int) -> void:
	creature_id = id
	area = zone
	rng.seed = seed_v
	var sh = Sprite.new()
	sh.texture = Art2D.sprite_tex("shadow_small")
	sh.modulate = Color(1, 1, 1, 0.4)
	sh.scale = Vector2(0.8, 0.8)
	sh.set_meta("base_scale", Vector2(0.8, 0.8))
	sh.add_to_group("blob_shadow")
	add_child(sh)
	sprite = Sprite.new()
	sprite.texture = Art2D.sprite_tex("char_" + id)
	sprite.centered = false
	sprite.offset = Vector2(-sprite.texture.get_width() / 2.0, -sprite.texture.get_height() + 1)
	add_child(sprite)
	if id == "fox":
		hop_height = 0.0
		speed = 55.0
	collision_layer = 0
	collision_mask = 1
	var cs = CollisionShape2D.new()
	var c = CircleShape2D.new()
	c.radius = 5.0
	cs.shape = c
	cs.position = Vector2(0, -3)
	add_child(cs)
	position = _random_point()
	target = _random_point()

# Після додавання у світ: зсунути зі стіни/води, якщо випадкова точка всередині перешкоди.
func settle(space_ok_func = null) -> void:
	for i in range(30):
		if not test_move(transform, Vector2(0.1, 0)) and not test_move(transform, Vector2(-0.1, 0)):
			return
		position = _random_point()

func _flee_from_predator() -> bool:
	if creature_id != "hare":
		return false
	for o in others:
		if o != self and o.creature_id == "fox" and o.alive and not o.hidden and o.position.distance_to(position) < 110.0:
			target = position - (o.position - position).normalized() * 150.0
			target.x = clamp(target.x, area.position.x - 80, area.end.x + 80)
			target.y = clamp(target.y, area.position.y - 80, area.end.y + 80)
			wait = 0.0
			eating = 0.0
			return true
	return false

# Лисиця полює: женеться за найближчим зайцем; «зловивши», відпускає (без крові) — заєць тікає.
func _hunt() -> bool:
	if creature_id != "fox":
		return false
	var best = null
	var bd = 140.0
	for o in others:
		if o != self and o.creature_id == "hare" and o.alive and not o.hidden:
			var dd = o.position.distance_to(position)
			if dd < bd:
				bd = dd
				best = o
	if best == null:
		return false
	target = best.position
	wait = 0.0
	if bd < 10.0:
		best.hit(position, 6.0)
		wait = 2.0
	return true

func _random_point() -> Vector2:
	return Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))

var _skip = 0
var _acc = 0.0

func _physics_process(delta: float) -> void:
	# далеко від гравця — оновлюємося 4 рази рідше (економія на слабких ПК)
	if player and scared <= 0.0 and position.distance_squared_to(player.position) > 640000.0:
		_acc += delta
		_skip = (_skip + 1) % 4
		if _skip != 0:
			return
		delta = _acc
	_acc = 0.0
	_tick_status(delta)
	var sp = speed
	if flash > 0.0:
		flash -= delta
		sprite.modulate = Color(1, 0.55, 0.55) if flash > 0.0 else Color(1, 1, 1)
	if scared > 0.0:
		scared -= delta
		sp = flee_speed * 1.15
	elif _flee_from_predator():
		sp = flee_speed
	elif _hunt():
		sp = flee_speed * 0.75
	elif player and player.is_inside_tree() and not has_status("blind"):
		var to_p: Vector2 = player.global_position - global_position
		var rad = (player.noise_radius() if player.has_method("noise_radius") else 130.0) * Climate.animal_alert_mult()
		if to_p.length() < rad:
			target = position - to_p.normalized() * 160.0
			target.x = clamp(target.x, area.position.x, area.end.x)
			target.y = clamp(target.y, area.position.y, area.end.y)
			sp = flee_speed
			wait = 0.0
	if wait > 0.0:
		wait -= delta
		sprite.position.y = 0.0
		if eating > 0.0:
			eating -= delta
			sprite.position.y = -abs(sin(eating * 9.0)) * 1.0      # жує
		return
	var d = target - position
	if d.length() < 4.0:
		wait = rng.randf_range(1.0, 4.0)
		# заєць інколи йде «поїсти» до грядки чи трав
		if creature_id == "hare" and not food_spots.empty() and rng.randf() < 0.35:
			var fs: Vector2 = food_spots[rng.randi() % food_spots.size()]
			if area.grow(60).has_point(fs):
				target = fs + Vector2(rng.randf_range(-12, 12), rng.randf_range(4, 14))
				return
		if d.length() < 4.0 and creature_id == "hare" and rng.randf() < 0.5:
			eating = wait
		target = _random_point()
		return
	if has_status("root"):
		return
	if has_status("slow"):
		sp *= 1.0 - float(status_power.get("slow", 0.5))
	var vel = d.normalized() * sp
	var before = position
	move_and_slide(vel)
	var step = position - before
	if step.length() < sp * delta * 0.3:
		stuck += delta
		if stuck > 0.35:
			# уперлися в перешкоду: нова ціль в інший бік
			stuck = 0.0
			target = _random_point()
			wait = rng.randf_range(0.2, 0.8)
	else:
		stuck = 0.0
	if abs(step.x) > 0.001:
		sprite.flip_h = step.x > 0
	hop += delta * sp * 0.12
	sprite.position.y = -abs(sin(hop)) * hop_height
