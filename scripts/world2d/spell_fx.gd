extends Node2D
# SpellFx — візуальні ефекти й ефекти шкоди заклинань. Спрайти: assets/art2d/spells/<id>.png
# (смужка з 4 кадрів 178×178). Вузол — дитина світу, координати спільні зі світом.
# Кожне заклинання — функція cast_<id>(spec, power); оновлення — у _process (без зайвих вузлів).

var world = null
var live = []          # активні ефекти: словники з ключем "k" (вид)
var marks = []         # круги-позначки на землі {p, r, a}
var _tex = {}

const FRAME = 178.0

func _ready() -> void:
	z_index = 46

func _texture(id: String) -> Texture:
	if not _tex.has(id):
		_tex[id] = load("res://assets/art2d/spells/%s.png" % id)
	return _tex[id]

func _sprite(id: String, pos: Vector2, scale_: float, frame := 0) -> Sprite:
	var s = Sprite.new()
	s.texture = _texture(id)
	s.hframes = 4
	s.frame = frame
	s.scale = Vector2(scale_, scale_)
	s.position = pos
	add_child(s)
	return s

func _player_pos() -> Vector2:
	return world.player.position + Vector2(0, -14)

func _facing() -> Vector2:
	var d: Vector2 = world.player.facing_dir()
	return d.normalized() if d.length() > 0.01 else Vector2.DOWN

func has_cast(id: String) -> bool:
	return has_method("cast_" + id)

func cast(id: String, spec: Dictionary, power: float) -> void:
	if has_method("cast_" + id):
		call("cast_" + id, spec, power)

# ---------------------------------------------------------------- спільне
func _hurt_area(center: Vector2, radius: float, amount: float, knock: float) -> int:
	var n = 0
	for c in world.spell_targets(center, radius):
		Quests.notify("hit", c.creature_id)
		world.spell_hurt(c, amount, center, knock)
		n += 1
	return n

func _blocked(p: Vector2) -> bool:
	return not get_world_2d().direct_space_state.intersect_point(p + Vector2(0, 10), 1, [], 1).empty()

func _boom(pos: Vector2, scale_: float, secs := 0.45) -> void:
	var s = _sprite("fireball", pos, scale_, 3)
	live.append({"k": "fade", "s": s, "t": 0.0, "dur": secs, "grow": 0.35})

# ---------------------------------------------------------------- ВОГОНЬ
func cast_fireball(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var s = _sprite("fireball", _player_pos() + dir * 14.0, 0.42, 1)
	s.rotation = dir.angle()
	live.append({"k": "ball", "s": s, "dir": dir, "left": float(spec.get("range", 220)), "power": power, "t": 0.0})

func cast_fire_wall(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var side = dir.rotated(PI * 0.5)
	var center = world.player.position + dir * (float(spec.get("range", 110)) * 0.55)
	var segs = []
	for i in range(-1, 2):
		var p = center + side * (i * 34.0)
		var s = _sprite("fire_wall", p + Vector2(0, -22), 0.42, 0)
		segs.append({"s": s, "p": p})
	live.append({"k": "wall", "segs": segs, "t": 0.0, "dur": float(spec.get("duration", 6)), "tick": 0.0, "power": power})

func cast_meteor(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var origin: Vector2 = world.player.position
	var rng_ = float(spec.get("range", 180))
	var target = origin + dir * rng_ * 0.75
	var best = rng_
	for c in world.spell_targets(origin, rng_):
		var dd = origin.distance_to(c.position)
		if dd < best and (c.position - origin).normalized().dot(dir) > 0.2:
			best = dd
			target = c.position
	var s = _sprite("meteor", target + Vector2(-95, -175), 0.42, 0)
	marks.append({"p": target, "r": 40.0, "a": 0.05})
	live.append({"k": "meteor", "s": s, "from": target + Vector2(-95, -175), "to": target, "t": 0.0, "dur": 0.75, "power": power, "mark": marks[marks.size() - 1]})

func cast_flame_shield(spec: Dictionary, power: float) -> void:
	var secs = float(spec.get("duration", 10))
	Spells.add_shield(power * 0.8, secs)
	for e in live:
		if e["k"] == "shield":
			e["s"].queue_free()
			live.erase(e)
			break
	var s = _sprite("flame_shield", _player_pos(), 0.42, 0)
	live.append({"k": "shield", "s": s, "t": 0.0, "tick": 0.0, "power": power})

func cast_phoenix_breath(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var s = _sprite("phoenix_breath", _player_pos() + dir * 30.0, 0.5, 0)
	s.rotation = dir.angle()
	live.append({"k": "breath", "s": s, "dir": dir, "t": 0.0, "dur": 1.0, "len": float(spec.get("range", 140)),
		"power": power, "origin": world.player.position, "pulse": 0})

# ---------------------------------------------------------------- ВОДА
func cast_water_spear(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var s = _sprite("water_spear", _player_pos() + dir * 14.0, 0.5, 1)
	s.rotation = dir.angle()
	live.append({"k": "spear", "s": s, "dir": dir, "left": float(spec.get("range", 240)), "power": power, "hit": {}})

func cast_frost_ring(spec: Dictionary, power: float) -> void:
	var r = float(spec.get("range", 100))
	var s = _sprite("frost_ring", world.player.position + Vector2(0, -2), 0.3, 0)
	live.append({"k": "frost", "s": s, "t": 0.0, "r": r, "power": power, "slow": float(spec.get("duration", 3)), "hit": {}})

func cast_living_spring(spec: Dictionary, power: float) -> void:
	var s = _sprite("living_spring", world.player.position + Vector2(0, -22), 0.5, 0)
	live.append({"k": "spring", "s": s, "p": world.player.position, "t": 0.0, "dur": float(spec.get("duration", 8)), "heal": power * 1.5})

func cast_whirlpool(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var origin: Vector2 = world.player.position
	var rng_ = float(spec.get("range", 160))
	var target = origin + dir * rng_ * 0.6
	var best = rng_
	for c in world.spell_targets(origin, rng_):
		var dd = origin.distance_to(c.position)
		if dd < best and (c.position - origin).normalized().dot(dir) > 0.2:
			best = dd
			target = c.position
	var s = _sprite("whirlpool", target + Vector2(0, -4), 0.8, 0)
	live.append({"k": "vortex", "s": s, "p": target, "t": 0.0, "dur": float(spec.get("duration", 4)), "tick": 0.0, "power": power})

func cast_cleansing_rain(spec: Dictionary, power: float) -> void:
	var s = _sprite("cleansing_rain", world.player.position + Vector2(0, -34), 1.0, 0)
	live.append({"k": "rain", "s": s, "p": world.player.position, "t": 0.0, "dur": float(spec.get("duration", 6)), "heal": power * 0.8})

# ---------------------------------------------------------------- ПОВІТРЯ
func cast_air_blade(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var s = _sprite("air_blade", _player_pos() + dir * 14.0, 0.5, 1)
	s.rotation = dir.angle()
	live.append({"k": "blade", "s": s, "dir": dir, "left": float(spec.get("range", 220)), "power": power})

func cast_swift_gust(spec: Dictionary, power: float) -> void:
	var p = world.player
	var dir: Vector2 = p.velocity.normalized() if p.velocity.length() > 10.0 else _facing()
	var s = _sprite("swift_gust", _player_pos(), 0.55, 1)
	s.rotation = dir.angle()
	p.input_enabled = false
	live.append({"k": "dash", "s": s, "dir": dir, "left": float(spec.get("range", 80)), "power": power, "hit": {}, "t": 0.0})

func cast_twister(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var origin: Vector2 = world.player.position
	var rng_ = float(spec.get("range", 150))
	var target = origin + dir * rng_ * 0.6
	var best = rng_
	for c in world.spell_targets(origin, rng_):
		var dd = origin.distance_to(c.position)
		if dd < best and (c.position - origin).normalized().dot(dir) > 0.2:
			best = dd
			target = c.position
	var s = _sprite("twister", target + Vector2(0, -34), 0.7, 0)
	live.append({"k": "twister", "s": s, "p": target, "t": 0.0, "dur": float(spec.get("duration", 4)), "tick": 0.0, "power": power})

func cast_air_barrier(spec: Dictionary, power: float) -> void:
	var secs = float(spec.get("duration", 10))
	Spells.add_reduction(0.25 + power / 150.0, secs)
	var s = _sprite("air_barrier", _player_pos(), 0.5, 0)
	live.append({"k": "barrier", "s": s, "t": 0.0})

func cast_sky_step(spec: Dictionary, power: float) -> void:
	var p = world.player
	if p.collision_mask == 0 and p.get_meta("hover", false):
		return
	var s = _sprite("sky_step", p.position + Vector2(0, 4), 0.45, 0)
	p.set_meta("hover", true)
	p.collision_mask = 0                    # на час ширяння перешкоди не заважають
	p.actor.position = Vector2(0, -9)
	live.append({"k": "hover", "s": s, "t": 0.0, "dur": float(spec.get("duration", 3)), "origin": p.position})

# ---------------------------------------------------------------- ЗЕМЛЯ
# Ціль для заклинань «на ділянку»: найближча істота попереду, інакше точка попереду.
func _aim_point(rng_: float, k := 0.7) -> Vector2:
	var dir = _facing()
	var origin: Vector2 = world.player.position
	var target = origin + dir * rng_ * k
	var best = rng_
	for c in world.spell_targets(origin, rng_):
		var dd = origin.distance_to(c.position)
		if dd < best and (c.position - origin).normalized().dot(dir) > 0.2:
			best = dd
			target = c.position
	return target

func cast_stone_spikes(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var rng_ = float(spec.get("range", 90))
	var items = []
	for i in range(3):
		var d = rng_ * (0.35 + 0.325 * i)
		var p = world.player.position + dir * d
		items.append({"s": _sprite("stone_spikes", p + Vector2(0, -22), 0.3 + 0.05 * i, 0), "p": p})
	live.append({"k": "spikes", "items": items, "t": 0.0, "dur": 1.0 + float(spec.get("duration", 1)), "power": power, "hit": {}})

func cast_stone_skin(spec: Dictionary, power: float) -> void:
	var secs = float(spec.get("duration", 12))
	Spells.add_skin(0.15 + power / 200.0, secs)
	var s = _sprite("stone_skin", _player_pos(), 0.3, 0)
	live.append({"k": "skin", "s": s, "t": 0.0})

func cast_rockfall(spec: Dictionary, power: float) -> void:
	var target = _aim_point(float(spec.get("range", 180)))
	var s = _sprite("rockfall", target + Vector2(0, -150), 0.6, 0)
	var m = {"p": target, "r": 46.0, "a": 0.05}
	marks.append(m)
	live.append({"k": "rockfall", "s": s, "p": target, "t": 0.0, "power": power, "mark": m, "done": false})

func cast_root_trap(spec: Dictionary, power: float) -> void:
	var target = _aim_point(float(spec.get("range", 150)))
	var s = _sprite("root_trap", target + Vector2(0, -26), 0.7, 0)
	live.append({"k": "roots", "s": s, "p": target, "t": 0.0, "dur": float(spec.get("duration", 4)), "tick": 0.0, "power": power})

func cast_crystal_refuge(spec: Dictionary, power: float) -> void:
	var secs = float(spec.get("duration", 10))
	Spells.add_shield(power * 1.0, secs)
	var s = _sprite("crystal_refuge", _player_pos() + Vector2(0, 4), 0.4, 0)
	live.append({"k": "crystal", "s": s, "t": 0.0})

# ---------------------------------------------------------------- СВІТЛО
func cast_dawn_ray(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var origin = _player_pos() + dir * 10.0
	var rng_ = float(spec.get("range", 200))
	var len_ = 0.0                                     # промінь зупиняється на перешкоді
	while len_ < rng_ and not _blocked(origin + dir * len_):
		len_ += 8.0
	len_ = max(24.0, min(len_, rng_))
	var s = Sprite.new()
	s.texture = load("res://assets/art2d/spells/dawn_ray_beam.png")
	s.position = origin + dir * (len_ * 0.5)
	s.rotation = dir.angle()
	s.scale = Vector2(len_ / 330.0, 0.42)
	add_child(s)
	var hit = 0
	for c in world.spell_targets(origin + dir * (len_ * 0.5), len_ * 0.5 + 14.0):       # шкодить усім на лінії променя
		var v: Vector2 = c.position - origin
		var along = v.dot(dir)
		if along >= -6.0 and along <= len_ + 10.0 and abs(v.dot(dir.rotated(PI * 0.5))) <= 16.0:
			Quests.notify("hit", c.creature_id)
			world.spell_hurt(c, power, origin, 12.0)
			hit += 1
	live.append({"k": "fade", "s": s, "t": 0.0, "dur": 0.35, "grow": 0.0})
	var st = _sprite("dawn_ray", origin, 0.35, 0)
	live.append({"k": "fade", "s": st, "t": 0.0, "dur": 0.25, "grow": 0.5})

func cast_life_blessing(spec: Dictionary, power: float) -> void:
	Game.change_stat("health", power * 1.2)
	var s = _sprite("life_blessing", world.player.position + Vector2(0, -26), 0.55, 0)
	live.append({"k": "bless", "s": s, "t": 0.0})

func cast_dawn_shield(spec: Dictionary, power: float) -> void:
	var secs = float(spec.get("duration", 10))
	Spells.add_ward(0.2 + power / 160.0, secs)
	var s = _sprite("dawn_shield", _player_pos(), 0.36, 0)
	live.append({"k": "ward", "s": s, "t": 0.0})

func cast_truth_flash(spec: Dictionary, power: float) -> void:
	var rad = float(spec.get("range", 100))
	var secs = float(spec.get("duration", 3))
	var s = _sprite("truth_flash", world.player.position + Vector2(0, -8), 0.3, 0)
	live.append({"k": "flash", "s": s, "t": 0.0, "r": rad})
	for c in world.spell_targets(world.player.position, rad):
		c.apply_status("blind", secs, 1.0)
		if c.has_method("flinch"):
			pass
	# виявляє приховані місця: схованки й стоянки з книгами поруч позначаються іскрами на кілька секунд
	var marks_ = []
	for it in world.interactables:
		if is_instance_valid(it) and str(it.node_id).begins_with("book_find_") and it.position.distance_to(world.player.position) <= rad * 3.0:
			marks_.append(_sprite("dawn_ray", it.position + Vector2(0, -34), 0.3, 0))
	if not marks_.empty():
		live.append({"k": "sparks", "list": marks_, "t": 0.0, "dur": 8.0})

func cast_heavenly_judgment(spec: Dictionary, power: float) -> void:
	var center = _aim_point(float(spec.get("range", 170)), 0.7)
	var pillars = []
	for i in range(3):
		var off = Vector2(0, 0) if i == 0 else Vector2(1, 0).rotated(i * 2.1 + randf()) * 46.0
		var p = center + off
		var sp = _sprite("heavenly_judgment", p + Vector2(0, -50), 0.6, 0)
		sp.modulate.a = 0.0
		pillars.append({"s": sp, "p": p, "at": 0.3 * i, "done": false})
	live.append({"k": "judgment", "pillars": pillars, "t": 0.0, "power": power})

# ---------------------------------------------------------------- ТЕМРЯВА
# Найближча жива істота в радіусі (спершу ті, що попереду). Повертає null, якщо нікого.
func _nearest_target(rng_: float):
	var origin: Vector2 = world.player.position
	var dir = _facing()
	var best = null
	var best_score = 1e9
	for c in world.spell_targets(origin, rng_):
		var v: Vector2 = c.position - origin
		var score = v.length() + (60.0 if v.normalized().dot(dir) < 0.0 else 0.0)
		if score < best_score:
			best_score = score
			best = c
	return best

func _no_target(id: String) -> void:
	Spells.refund(id)
	if world.hud:
		world.hud.show_toast(I18n.t("spell_no_target"), "")

func cast_shadow_bolt(spec: Dictionary, power: float) -> void:
	var dir = _facing()
	var s = _sprite("shadow_bolt", _player_pos() + dir * 14.0, 0.42, 1)
	s.rotation = dir.angle()
	live.append({"k": "dbolt", "s": s, "dir": dir, "left": float(spec.get("range", 220)), "power": power})

func cast_shadow_step(spec: Dictionary, power: float) -> void:
	var p = world.player
	var dir: Vector2 = p.velocity.normalized() if p.velocity.length() > 10.0 else _facing()
	var rng_ = float(spec.get("range", 110))
	var from: Vector2 = p.position
	var dest = from
	if world.in_interior:
		p.move_and_collide(dir * rng_)                 # у будинку — лише до першої перешкоди
		dest = p.position
	else:
		var sz = world.map["size"]
		var d = rng_
		while d >= 10.0:
			var cand: Vector2 = from + dir * d
			var ok = cand.x > 12.0 and cand.y > 12.0 and cand.x < float(sz[0]) - 12.0 and cand.y < float(sz[1]) - 12.0 and not world.is_water(cand)
			if ok:
				var tr = Transform2D(0.0, cand)
				ok = not p.test_move(tr, Vector2(1.0, 0.0)) and not p.test_move(tr, Vector2(-1.0, 0.0)) and not p.test_move(tr, Vector2(0.0, 1.0)) and not p.test_move(tr, Vector2(0.0, -1.0))
			if ok:
				dest = cand
				break
			d -= 10.0
		p.position = dest
	var a = _sprite("shadow_step", from + Vector2(0, -18), 0.45, 0)
	live.append({"k": "fade", "s": a, "t": 0.0, "dur": 0.45, "grow": 0.3})
	var b = _sprite("shadow_step", dest + Vector2(0, -18), 0.45, 3)
	live.append({"k": "fade", "s": b, "t": 0.0, "dur": 0.5, "grow": 0.2})

func cast_dark_chains(spec: Dictionary, power: float) -> void:
	var c = _nearest_target(float(spec.get("range", 170)))
	if c == null:
		_no_target("dark_chains")
		return
	var secs = float(spec.get("duration", 4))
	c.apply_status("root", secs, 1.0)
	var s = _sprite("dark_chains", c.position + Vector2(0, -12), 0.4, 0)
	live.append({"k": "chains", "s": s, "c": c, "t": 0.0, "dur": secs, "tick": 0.0, "power": power})

func cast_essence_drain(spec: Dictionary, power: float) -> void:
	var rng_ = float(spec.get("range", 150))
	var c = _nearest_target(rng_)
	if c == null:
		_no_target("essence_drain")
		return
	var s = _sprite("essence_drain", c.position + Vector2(0, -12), 0.4, 0)
	live.append({"k": "drain", "s": s, "c": c, "t": 0.0, "dur": float(spec.get("duration", 5)), "tick": 0.0, "power": power, "rng": rng_ * 1.3})

func cast_abyss_echo(spec: Dictionary, power: float) -> void:
	var s = _sprite("abyss_echo", world.player.position + Vector2(24, -14), 0.24, 3)
	s.modulate = Color(0.85, 0.6, 1.0, 0.9)
	live.append({"k": "echo", "s": s, "t": 0.0, "dur": float(spec.get("duration", 8)), "cool": 0.0, "power": power})

# ---------------------------------------------------------------- оновлення
func _process(delta: float) -> void:
	for e in live.duplicate():
		match e["k"]:
			"ball":
				_upd_ball(e, delta)
			"fade":
				_upd_fade(e, delta)
			"wall":
				_upd_wall(e, delta)
			"meteor":
				_upd_meteor(e, delta)
			"shield":
				_upd_shield(e, delta)
			"breath":
				_upd_breath(e, delta)
			"spear":
				_upd_spear(e, delta)
			"frost":
				_upd_frost(e, delta)
			"spring":
				_upd_spring(e, delta)
			"vortex":
				_upd_vortex(e, delta)
			"rain":
				_upd_rain(e, delta)
			"blade":
				_upd_blade(e, delta)
			"dash":
				_upd_dash(e, delta)
			"twister":
				_upd_twister(e, delta)
			"barrier":
				_upd_barrier(e, delta)
			"hover":
				_upd_hover(e, delta)
			"spikes":
				_upd_spikes(e, delta)
			"skin":
				_upd_skin(e, delta)
			"rockfall":
				_upd_rockfall(e, delta)
			"roots":
				_upd_roots(e, delta)
			"crystal":
				_upd_crystal(e, delta)
			"bless":
				_upd_bless(e, delta)
			"ward":
				_upd_ward(e, delta)
			"flash":
				_upd_flash(e, delta)
			"sparks":
				_upd_sparks(e, delta)
			"judgment":
				_upd_judgment(e, delta)
			"dbolt":
				_upd_dbolt(e, delta)
			"chains":
				_upd_chains(e, delta)
			"drain":
				_upd_drain(e, delta)
			"echo":
				_upd_echo(e, delta)
	update()

var beams = []          # лінії витоку сутності {a, b}

func _draw() -> void:
	for bm in beams:
		draw_line(bm["a"], bm["b"], Color(0.55, 0.2, 0.8, 0.8), 3.0)
		draw_line(bm["a"], bm["b"], Color(0.9, 0.6, 1.0, 0.7), 1.0)
	for m in marks:
		draw_circle(m["p"], m["r"], Color(0.9, 0.25, 0.05, m["a"]))
		draw_arc(m["p"], m["r"], 0.0, TAU, 28, Color(1.0, 0.6, 0.15, min(1.0, m["a"] * 2.5)), 2.0)

func _end(e: Dictionary) -> void:
	live.erase(e)

func _upd_ball(e: Dictionary, delta: float) -> void:
	var s: Sprite = e["s"]
	var step = 260.0 * delta
	s.position += e["dir"] * step
	e["left"] -= step
	e["t"] += delta
	s.frame = 1
	s.scale = Vector2(0.42, 0.42) * (1.0 + 0.08 * sin(e["t"] * 30.0))
	var hit = e["left"] <= 0.0 or _blocked(s.position)
	if not hit:
		for c in world.spell_targets(s.position + Vector2(0, 8), 16.0):
			hit = true
			break
	if hit:
		_hurt_area(s.position + Vector2(0, 8), 34.0, e["power"], 14.0)
		_boom(s.position, 0.4)
		s.queue_free()
		_end(e)

func _upd_fade(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var k = clamp(e["t"] / e["dur"], 0.0, 1.0)
	var s: Sprite = e["s"]
	var base = s.get_meta("base", s.scale.x)
	s.set_meta("base", base)
	s.scale = Vector2.ONE * base * (1.0 + e["grow"] * k)
	s.modulate.a = 1.0 - k * k
	if k >= 1.0:
		s.queue_free()
		_end(e)

func _upd_wall(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["tick"] += delta
	var t: float = e["t"]
	var frame = 0
	if t < 0.25:
		frame = 0
	elif t < 0.5:
		frame = 1
	else:
		frame = 2 + (int(t * 6.0) % 2)
	var left = e["dur"] - t
	for sg in e["segs"]:
		sg["s"].frame = frame
		sg["s"].modulate.a = clamp(left / 0.6, 0.0, 1.0)
	if e["tick"] >= 0.5 and t > 0.3:
		e["tick"] = 0.0
		for sg in e["segs"]:
			_hurt_area(sg["p"], 24.0, e["power"] * 0.15, 6.0)
	if left <= 0.0:
		for sg in e["segs"]:
			sg["s"].queue_free()
		_end(e)

func _upd_meteor(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var k = clamp(e["t"] / e["dur"], 0.0, 1.0)
	var s: Sprite = e["s"]
	s.position = e["from"].linear_interpolate(e["to"], k * k)
	s.frame = 0 if k < 0.5 else 1
	e["mark"]["a"] = 0.05 + 0.17 * k
	if k >= 1.0:
		_hurt_area(e["to"], 52.0, e["power"], 22.0)
		_boom(e["to"] + Vector2(0, -10), 0.6, 0.6)
		marks.erase(e["mark"])
		s.queue_free()
		_end(e)

func _upd_shield(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["tick"] += delta
	var s: Sprite = e["s"]
	s.position = _player_pos()
	if e["t"] < 0.6:
		s.frame = int(e["t"] / 0.15)
	else:
		s.frame = 3
		s.rotation += delta * 0.9
		var left = Spells.shield_time
		s.scale = Vector2.ONE * 0.42 * (1.0 + 0.04 * sin(e["t"] * 6.0))
		s.modulate.a = clamp(left / 0.8, 0.0, 1.0) if left < 0.8 else 1.0
	if e["tick"] >= 0.5:
		e["tick"] = 0.0
		_hurt_area(s.position + Vector2(0, 12), 34.0, e["power"] * 0.1, 8.0)
	if Spells.shield_time <= 0.0 or Spells.shield_hp <= 0.0:
		Spells.shield_time = 0.0
		s.queue_free()
		_end(e)

func _upd_breath(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var k = clamp(e["t"] / e["dur"], 0.0, 1.0)
	var s: Sprite = e["s"]
	var dir: Vector2 = e["dir"]
	s.frame = min(3, int(k * 4.0))
	s.position = _player_pos() + dir * (30.0 + e["len"] * 0.55 * k)
	s.scale = Vector2.ONE * (0.5 + 0.55 * k)
	s.rotation = dir.angle() if s.frame < 3 else 0.0
	s.modulate.a = 1.0 - max(0.0, k - 0.75) * 4.0
	# два імпульси шкоди по конусу перед гравцем
	var due = 0 if k < 0.15 else (1 if k < 0.45 else 2)
	while e["pulse"] < due:
		e["pulse"] += 1
		var o: Vector2 = world.player.position
		for c in world.spell_targets(o, e["len"]):
			var v = (c.position - o)
			if v.length() < 8.0 or abs(dir.angle_to(v.normalized())) <= 0.65:
				Quests.notify("hit", c.creature_id)
				world.spell_hurt(c, e["power"] * 0.6, o, 18.0)
	if k >= 1.0:
		s.queue_free()
		_end(e)

# ---------------------------------------------------------------- вода: оновлення
func _upd_spear(e: Dictionary, delta: float) -> void:
	var s: Sprite = e["s"]
	var step = 330.0 * delta
	s.position += e["dir"] * step
	e["left"] -= step
	for c in world.spell_targets(s.position + Vector2(0, 8), 16.0):
		if not e["hit"].has(c):                      # пробиває наскрізь: кожну істоту б'є один раз
			e["hit"][c] = true
			Quests.notify("hit", c.creature_id)
			world.spell_hurt(c, e["power"], s.position - e["dir"] * 20.0, 10.0)
			_splash(s.position, 0.35)
	if e["left"] <= 0.0 or _blocked(s.position):
		_splash(s.position, 0.45)
		s.queue_free()
		_end(e)

func _splash(pos: Vector2, scale_: float) -> void:
	var s = _sprite("water_spear", pos, scale_, 2)
	live.append({"k": "fade", "s": s, "t": 0.0, "dur": 0.3, "grow": 0.25})

func _upd_frost(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	var grow = clamp(t / 0.5, 0.0, 1.0)
	var rad = e["r"] * grow
	s.position = world.player.position + Vector2(0, -2)
	s.frame = min(3, int(t / 0.12))
	s.scale = Vector2.ONE * (e["r"] * 2.3 / 178.0) * (0.45 + 0.55 * grow)
	s.modulate.a = 1.0 - clamp((t - 0.55) / 0.45, 0.0, 1.0)
	for c in world.spell_targets(world.player.position, rad):
		if not e["hit"].has(c):
			e["hit"][c] = true
			Quests.notify("hit", c.creature_id)
			world.spell_hurt(c, e["power"], world.player.position, 14.0)
			if c.alive:
				c.apply_status("slow", e["slow"], 0.5)
	if t >= 1.0:
		s.queue_free()
		_end(e)

func _upd_spring(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	s.frame = min(3, int(t / 0.2))
	var left = e["dur"] - t
	s.modulate.a = clamp(left / 0.6, 0.0, 1.0)
	if t > 0.4 and world.player.position.distance_to(e["p"]) <= 70.0:
		Game.change_stat("health", e["heal"] / e["dur"] * delta)
	if left <= 0.0:
		s.queue_free()
		_end(e)

func _upd_vortex(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["tick"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	s.frame = 0 if t < 0.3 else 1 + (int(t * 6.0) % 2)     # 4-й кадр аркуша з дефектом — не використовуємо
	s.rotation += delta * 1.6
	var left = e["dur"] - t
	s.modulate.a = clamp(left / 0.5, 0.0, 1.0)
	var center: Vector2 = e["p"]
	var radius = 70.0
	for c in world.spell_targets(center, radius):
		var v = center - c.position
		if v.length() > 6.0:
			c.position += v.normalized() * min(70.0 * delta, v.length())       # затягує до центру
		c.apply_status("slow", 0.4, 0.5)
	if e["tick"] >= 0.5 and t > 0.3:
		e["tick"] = 0.0
		_hurt_area(center, radius, e["power"] * 0.12, 4.0)
	if left <= 0.0:
		s.queue_free()
		_end(e)

func _upd_rain(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	s.frame = int(t * 5.0) % 4
	var left = e["dur"] - t
	s.modulate.a = clamp(left / 0.6, 0.0, 1.0) * clamp(t / 0.3, 0.0, 1.0)
	if world.player.position.distance_to(e["p"]) <= 80.0:
		Game.change_stat("health", e["heal"] / e["dur"] * delta)
		Game.change_stat("cleanliness", 60.0 / e["dur"] * delta)
	if left <= 0.0:
		s.queue_free()
		_end(e)

# ---------------------------------------------------------------- повітря: оновлення
func _upd_blade(e: Dictionary, delta: float) -> void:
	var s: Sprite = e["s"]
	var step = 380.0 * delta
	s.position += e["dir"] * step
	e["left"] -= step
	s.scale = Vector2.ONE * 0.5 * (1.0 + 0.05 * sin(e["left"] * 0.3))
	var hit = e["left"] <= 0.0 or _blocked(s.position)
	for c in world.spell_targets(s.position + Vector2(0, 8), 16.0):
		Quests.notify("hit", c.creature_id)
		world.spell_hurt(c, e["power"], s.position - e["dir"] * 20.0, 12.0)
		hit = true
		break
	if hit:
		var fx = _sprite("air_blade", s.position, 0.5, 2)
		live.append({"k": "fade", "s": fx, "t": 0.0, "dur": 0.3, "grow": 0.3})
		s.queue_free()
		_end(e)

# Ривок: рухається кроками з перевіркою зіткнень, води й меж карти; шкодить тим, кого зачепив.
func _upd_dash(e: Dictionary, delta: float) -> void:
	var p = world.player
	e["t"] += delta
	var step = min(520.0 * delta, e["left"])
	var move: Vector2 = e["dir"] * step
	var stop = step <= 0.0
	if not stop:
		var nxt: Vector2 = p.position + e["dir"] * (step + 6.0)
		var sz = world.map["size"]
		if world.is_water(nxt) or nxt.x < 8.0 or nxt.y < 8.0 or nxt.x > float(sz[0]) - 8.0 or nxt.y > float(sz[1]) - 8.0:
			stop = true
		else:
			var col = p.move_and_collide(move)
			if col != null:
				stop = true
			e["left"] -= step
	for c in world.spell_targets(p.position, 22.0):
		if not e["hit"].has(c):
			e["hit"][c] = true
			Quests.notify("hit", c.creature_id)
			world.spell_hurt(c, e["power"] * 0.4, p.position - e["dir"] * 10.0, 16.0)
	var s: Sprite = e["s"]
	s.position = _player_pos() - e["dir"] * 24.0
	s.modulate.a = clamp(1.0 - e["t"] / 0.4, 0.0, 1.0)
	if stop or e["left"] <= 0.0:
		p.input_enabled = true
		p.velocity = Vector2.ZERO
		e["left"] = 0.0
		if e["t"] > 0.4 or stop:
			s.queue_free()
			_end(e)

func _upd_twister(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["tick"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	s.frame = 0 if t < 0.25 else (1 if t < 0.5 else 2 + (int(t * 7.0) % 2))
	var left = e["dur"] - t
	s.modulate.a = clamp(left / 0.5, 0.0, 1.0)
	if e["tick"] >= 0.5 and t > 0.3:
		e["tick"] = 0.0
		for c in world.spell_targets(e["p"], 46.0):         # шкодить і відкидає від центру
			Quests.notify("hit", c.creature_id)
			world.spell_hurt(c, e["power"] * 0.15, e["p"], 20.0)
	if left <= 0.0:
		s.queue_free()
		_end(e)

func _upd_barrier(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var s: Sprite = e["s"]
	s.position = _player_pos()
	s.frame = int(e["t"] / 0.15) if e["t"] < 0.45 else (2 + int(e["t"] * 3.0) % 2)
	var left = Spells.reduce_time
	s.modulate.a = clamp(left / 0.8, 0.0, 1.0)
	if left <= 0.0:
		s.queue_free()
		_end(e)

# Ширяння: проходить крізь перешкоди; на посадці, якщо опинився в перешкоді чи воді, повертається в безпечне місце.
func _upd_hover(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var p = world.player
	var s: Sprite = e["s"]
	s.position = p.position + Vector2(0, 4)
	s.frame = int(e["t"] * 4.0) % 2
	var left = e["dur"] - e["t"]
	s.modulate.a = clamp(left / 0.5, 0.0, 1.0)
	if left <= 0.0:
		_land(p, e["origin"])
		s.queue_free()
		_end(e)

func _land(p, origin: Vector2) -> void:
	p.collision_mask = 1
	p.actor.position = Vector2.ZERO
	p.set_meta("hover", false)
	var bad = world.is_water(p.position) or p.test_move(p.global_transform, Vector2(0.5, 0.0)) or p.test_move(p.global_transform, Vector2(-0.5, 0.0))
	if bad:
		p.unstick()
		if world.is_water(p.position) or p.test_move(p.global_transform, Vector2(0.5, 0.0)):
			p.position = origin

# ---------------------------------------------------------------- земля: оновлення
func _upd_spikes(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var t: float = e["t"]
	var frame = min(3, int(t / 0.12))
	var left = e["dur"] - t
	for it in e["items"]:
		it["s"].frame = frame
		it["s"].modulate.a = clamp(left / 0.4, 0.0, 1.0)
		if t > 0.15:
			for c in world.spell_targets(it["p"], 26.0):
				if not e["hit"].has(c):
					e["hit"][c] = true
					Quests.notify("hit", c.creature_id)
					world.spell_hurt(c, e["power"], it["p"] + Vector2(0, 12), 14.0)
	if left <= 0.0:
		for it in e["items"]:
			it["s"].queue_free()
		_end(e)

func _upd_skin(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var s: Sprite = e["s"]
	s.position = _player_pos()
	if e["t"] < 0.5:
		s.frame = int(e["t"] / 0.125)
		s.modulate.a = 1.0
	else:
		s.frame = 1                                   # кільце уламків навколо героя, поки діє захист
		s.rotation += delta * 0.8
		s.modulate.a = 0.55 if Spells.skin_time > 0.6 else 0.55 * Spells.skin_time / 0.6
	if Spells.skin_time <= 0.0:
		s.queue_free()
		_end(e)

func _upd_rockfall(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	if t < 0.8:
		var k = t / 0.8
		s.frame = 0
		s.position = e["p"] + Vector2(0, -150.0 * (1.0 - k * k) - 20.0)
		e["mark"]["a"] = 0.05 + 0.15 * k
	elif t < 0.95:
		s.frame = 2
		s.position = e["p"] + Vector2(0, -26)
		if not e["done"]:
			e["done"] = true
			_hurt_area(e["p"], 50.0, e["power"], 20.0)
	else:
		s.frame = 3
		s.position = e["p"] + Vector2(0, -26)
		marks.erase(e["mark"])
		s.modulate.a = clamp(1.0 - (t - 1.6) / 0.8, 0.0, 1.0)
	if t >= 2.4:
		marks.erase(e["mark"])
		s.queue_free()
		_end(e)

func _upd_roots(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["tick"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	s.frame = min(3, int(t / 0.18))
	var left = e["dur"] - t
	s.modulate.a = clamp(left / 0.5, 0.0, 1.0)
	if t > 0.2:
		for c in world.spell_targets(e["p"], 62.0):
			c.apply_status("root", 0.6, 1.0)             # тримає, поки в зоні, плюс мить після виходу
	if e["tick"] >= 0.5 and t > 0.4:
		e["tick"] = 0.0
		_hurt_area(e["p"], 62.0, e["power"] * 0.08, 0.0)
	if left <= 0.0:
		s.queue_free()
		_end(e)

func _upd_crystal(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var s: Sprite = e["s"]
	s.position = _player_pos() + Vector2(0, 4)
	s.frame = min(3, int(e["t"] / 0.12))
	var left = Spells.shield_time
	s.modulate.a = 0.55 * (clamp(left / 0.8, 0.0, 1.0))
	if left <= 0.0 or Spells.shield_hp <= 0.0:
		Spells.shield_time = 0.0
		s.queue_free()
		_end(e)

# ---------------------------------------------------------------- світло: оновлення
func _upd_bless(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var s: Sprite = e["s"]
	s.position = world.player.position + Vector2(0, -26 - 14.0 * e["t"])
	s.frame = min(3, int(e["t"] / 0.15))
	s.modulate.a = 1.0 - clamp((e["t"] - 0.5) / 0.4, 0.0, 1.0)
	if e["t"] >= 0.9:
		s.queue_free()
		_end(e)

func _upd_ward(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var s: Sprite = e["s"]
	s.position = _player_pos()
	if e["t"] < 0.6:
		s.frame = int(e["t"] / 0.15)
		s.modulate.a = 1.0 - 0.45 * clamp((e["t"] - 0.45) / 0.15, 0.0, 1.0)
	else:
		s.frame = 0                                    # кільце іскор, поки діє щит
		s.rotation += delta * 0.7
		s.modulate.a = 0.55 if Spells.ward_time > 0.6 else 0.55 * Spells.ward_time / 0.6
	if Spells.ward_time <= 0.0:
		s.queue_free()
		_end(e)

func _upd_flash(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var t: float = e["t"]
	var s: Sprite = e["s"]
	s.position = world.player.position + Vector2(0, -8)
	s.frame = min(3, int(t / 0.1))
	s.scale = Vector2.ONE * (e["r"] * 2.2 / 178.0) * (0.4 + 0.6 * clamp(t / 0.35, 0.0, 1.0))
	s.modulate.a = 1.0 - clamp((t - 0.3) / 0.35, 0.0, 1.0)
	if t >= 0.7:
		s.queue_free()
		_end(e)

func _upd_sparks(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var left = e["dur"] - e["t"]
	for s in e["list"]:
		s.scale = Vector2.ONE * 0.3 * (1.0 + 0.2 * sin(e["t"] * 7.0))
		s.modulate.a = clamp(left / 1.0, 0.0, 1.0)
	if left <= 0.0:
		for s in e["list"]:
			s.queue_free()
		_end(e)

func _upd_judgment(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	var all_done = true
	for pl in e["pillars"]:
		var t = e["t"] - pl["at"]
		var s: Sprite = pl["s"]
		if t < 0.0:
			all_done = false
			continue
		if t < 0.5:
			s.frame = 0 if t < 0.25 else 1             # коло-попередження, потім світло наростає
			s.modulate.a = clamp(t / 0.15, 0.0, 1.0)
			all_done = false
		elif t < 1.1:
			s.frame = 2 if t < 0.8 else 3
			s.modulate.a = 1.0
			all_done = false
			if not pl["done"]:
				pl["done"] = true
				_hurt_area(pl["p"], 36.0, e["power"], 18.0)
		elif t < 1.5:
			s.frame = 3
			s.modulate.a = 1.0 - (t - 1.1) / 0.4
			all_done = false
		else:
			s.modulate.a = 0.0
	if all_done:
		for pl in e["pillars"]:
			pl["s"].queue_free()
		_end(e)

# ---------------------------------------------------------------- темрява: оновлення
func _upd_dbolt(e: Dictionary, delta: float) -> void:
	var s: Sprite = e["s"]
	var step = 300.0 * delta
	s.position += e["dir"] * step
	e["left"] -= step
	var hit = e["left"] <= 0.0 or _blocked(s.position)
	for c in world.spell_targets(s.position + Vector2(0, 8), 16.0):
		var before = c.hp
		Quests.notify("hit", c.creature_id)
		world.spell_hurt(c, e["power"], s.position - e["dir"] * 20.0, 12.0)
		var dealt = max(0.0, before - max(c.hp, 0.0))
		Game.change_stat("health", dealt * 0.35)         # частково висмоктує здоров'я
		hit = true
		break
	if hit:
		var fx = _sprite("shadow_bolt", s.position, 0.45, 2)
		live.append({"k": "fade", "s": fx, "t": 0.0, "dur": 0.35, "grow": 0.4})
		s.queue_free()
		_end(e)

func _upd_chains(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["tick"] += delta
	var s: Sprite = e["s"]
	var c = e["c"]
	var left = e["dur"] - e["t"]
	if not is_instance_valid(c) or not c.alive:
		left = 0.0
	else:
		s.position = c.position + Vector2(0, -12)
		c.apply_status("root", 0.5, 1.0)
		s.frame = min(3, 1 + int(e["t"] / 0.15)) if e["t"] < 0.45 else 3
		if e["tick"] >= 1.0:
			e["tick"] = 0.0
			world.spell_hurt(c, e["power"] * 0.1, c.position, 0.0)
	s.modulate.a = clamp(left / 0.5, 0.0, 1.0)
	if left <= 0.0:
		s.queue_free()
		_end(e)

func _upd_drain(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["tick"] += delta
	var s: Sprite = e["s"]
	var c = e["c"]
	var left = e["dur"] - e["t"]
	var ok = is_instance_valid(c) and c.alive and c.position.distance_to(world.player.position) <= e["rng"]
	if not ok:
		left = 0.0
	else:
		s.position = c.position + Vector2(0, -12)
		s.frame = 1 + (int(e["t"] * 5.0) % 2)
		s.rotation += delta * 1.2
		e["beam"] = {"a": c.position + Vector2(0, -12), "b": _player_pos()}
		if not beams.has(e["beam"]):
			beams.append(e["beam"])
		e["beam"]["a"] = c.position + Vector2(0, -12)
		e["beam"]["b"] = _player_pos()
		if e["tick"] >= 0.5:
			e["tick"] = 0.0
			var before = c.hp
			world.spell_hurt(c, e["power"] * 0.1, c.position, 0.0)
			Game.change_stat("health", max(0.0, before - max(c.hp, 0.0)) * 0.5)
	s.modulate.a = clamp(left / 0.5, 0.0, 1.0)
	if left <= 0.0:
		if e.has("beam"):
			beams.erase(e["beam"])
		s.queue_free()
		_end(e)

# Тіньова сфера-двійник: слідує за героєм, кидається на найближчу істоту й б'є її кілька секунд.
func _upd_echo(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["cool"] -= delta
	var s: Sprite = e["s"]
	var left = e["dur"] - e["t"]
	var target = null
	var best = 220.0
	for c in world.spell_targets(world.player.position, 220.0):
		var dd = c.position.distance_to(s.position)
		if dd < best:
			best = dd
			target = c
	var goal: Vector2 = world.player.position + Vector2(24, -14)
	if target != null:
		goal = target.position + Vector2(0, -12)
	var v = goal - s.position
	if v.length() > 4.0:
		s.position += v.normalized() * min(v.length(), 130.0 * delta)
	s.rotation += delta * 2.0
	s.modulate.a = clamp(left / 0.6, 0.0, 0.9)
	if target != null and e["cool"] <= 0.0 and s.position.distance_to(goal) < 26.0:
		e["cool"] = 0.8
		Quests.notify("hit", target.creature_id)
		world.spell_hurt(target, e["power"] * 0.35, s.position, 14.0)
		var fx = _sprite("shadow_bolt", target.position + Vector2(0, -12), 0.3, 2)
		live.append({"k": "fade", "s": fx, "t": 0.0, "dur": 0.3, "grow": 0.3})
	if left <= 0.0:
		s.queue_free()
		_end(e)
