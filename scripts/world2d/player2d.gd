extends KinematicBody2D
# Player2D — рух WASD/стрілки у 8 напрямках, біг з витратою витривалості.

const Actor2D = preload("res://scripts/world2d/actor2d.gd")

signal moved
signal attack_hit(point, dir, kind)
signal sneak_changed(on)
signal use_tool(tl)
signal lie_changed(on)

const Held2D = preload("res://scripts/world2d/held2d.gd")
var held: Sprite
var lying = false
var busy_tool = false
var attack_t = 0.0
var staff_sheet = false
var cur_anim = ""
var weak_magic = false
var reading_pose = false
var stuck_t = 0.0
var sitting = false
var stand_pos = Vector2.ZERO        # рибалить тощо — рух заблоковано

const ATTACK_COST = 4.0
const ATTACK_REACH = 30.0
const PUNCH_COST = 2.0
const PUNCH_REACH = 18.0
const Combat = preload("res://scripts/systems/combat.gd")
var combat = null
var wstat = {}
var attacking = false
var attack_kind = ""         # "staff" | "punch"
var sneaking = false
var is_running = false

# Скрадання (C / Ctrl): повільніше, тихіше — тварини помічають лише зблизька.
func set_sneak(on: bool) -> void:
	sneaking = on
	actor.scale = Vector2(1.0, 0.92) if on else Vector2(1, 1)
	actor.modulate = Color(0.82, 0.84, 0.92) if on else Color(1, 1, 1)
	emit_signal("sneak_changed", on)

# Радіус, з якого тварини помічають гравця.
func noise_radius() -> float:
	if sneaking:
		return 26.0 if velocity.length() < 8.0 else 48.0
	if is_running:
		return 190.0
	return 130.0 if velocity.length() > 8.0 else 95.0
var attack_cd = 0.0
var test_attack = false     # для автотестів
var swoosh: AudioStreamPlayer

var actor
var walk_speed = 110.0
var run_speed = 190.0
var velocity = Vector2.ZERO
var input_enabled = true
var test_input = Vector2.ZERO   # для автотестів
var test_run = false

func _ready() -> void:
	var cs = CollisionShape2D.new()
	var sh = CapsuleShape2D.new()
	sh.radius = 7
	sh.height = 4
	cs.shape = sh
	cs.rotation_degrees = 90
	cs.position = Vector2(0, -3)
	add_child(cs)
	actor = Sprite.new()
	actor.set_script(Actor2D)
	add_child(actor)
	actor.setup("human_f" if Game.profile.get("gender", "f") == "f" else "human_m")
	actor.set_facing_index(int(Game.player_facing))
	var look = get_node_or_null("/root/Look")
	if look:
		look.connect("changed", self, "refresh_look")
		refresh_look()
	# м'яка тінь під ногами
	var sh_spr = Sprite.new()
	sh_spr.texture = preload("res://scripts/world2d/art2d.gd").sprite_tex("shadow_small")
	sh_spr.show_behind_parent = true
	sh_spr.modulate = Color(1, 1, 1, 0.5)
	sh_spr.add_to_group("blob_shadow")
	add_child(sh_spr)
	move_child(sh_spr, 0)
	actor.connect("one_shot_frame", self, "_on_attack_frame")
	actor.connect("one_shot_finished", self, "_on_attack_done")
	held = Sprite.new()
	held.set_script(Held2D)
	actor.add_child(held)
	swoosh = AudioStreamPlayer.new()
	swoosh.stream = load("res://assets/audio/sfx_swoosh.wav")
	swoosh.volume_db = -6.0
	add_child(swoosh)

func refresh_look() -> void:
	var look = get_node_or_null("/root/Look")
	if look == null or actor == null:
		return
	actor.set_textures(look.textures_for("f" if Game.profile.get("gender", "f") == "f" else "m"))

func facing_dir() -> Vector2:
	match actor.meta["directions"][actor.facing]:
		"left": return Vector2.LEFT
		"right": return Vector2.RIGHT
		"up": return Vector2.UP
	return Vector2.DOWN

func facing_name() -> String:
	return str(actor.meta["directions"][actor.facing])

# Сісти на стілець/лаву/крісло: героїня стає на сидіння, обличчям до глядача; рух — встати.
func set_sitting(on: bool, seat := Vector2.ZERO, face := Vector2.DOWN) -> void:
	if on == sitting:
		return
	sitting = on
	if on:
		stand_pos = position
		# трохи перед сидінням, щоб фігура була поверх стільця; на стільці спинкою до нас — за спинкою
		position = seat + (Vector2(0, -6) if face == Vector2.UP else Vector2(0, 3))
		actor.face_vector(face)
		actor.position = Vector2(0, 2) if actor.has_anim("pose_sit") else Vector2(0, -10)
		actor.hold_anim = "pose_sit"
		collision_layer = 0
		collision_mask = 0
	else:
		position = stand_pos
		actor.hold_anim = ""
		actor.position = Vector2.ZERO
		collision_layer = 1
		collision_mask = 1

func set_lying(on: bool) -> void:
	if on == lying or (on and (attacking or busy_tool)):
		return
	lying = on
	if actor.has_anim("pose_lie"):
		actor.hold_anim = "pose_lie" if on else ""
		actor.position = Vector2(0, -6) if on else Vector2.ZERO
	else:
		actor.rotation_degrees = -90.0 if on else 0.0
		actor.position = Vector2(-14, -4) if on else Vector2.ZERO
	held.visible = not on and held.texture != null
	emit_signal("lie_changed", on)

# Атака: палиця в руці — удар палицею; інструмент (сокира, кайло, молот) — помах ним;
# вудка — закинути; інакше — кулак.
func attack() -> bool:
	if lying:
		set_lying(false)
		return false
	if sitting:
		set_sitting(false)
		return false
	var tl = str(Data.items.get(Game.held_item(), {}).get("tool", ""))
	if tl == "rod":
		emit_signal("use_tool", "rod")
		return true
	var wt = Game.held_weapon()
	var wanim = {"sword": "atk_sword", "knife": "atk_sword", "dagger": "atk_sword", "bow": "atk_bow", "staff": "atk_staff",
		"club": "atk_club", "mace": "atk_club", "spear": "atk_spear"}.get(wt, "")
	if wanim != "" and not actor.has_anim(wanim):
		wanim = "attack" if wt == "staff" and actor.has_anim("attack") else ""
	var staff_w = wanim != ""
	var staff = staff_w          # є окрема анімація зброї — предмет у руці ховаємо, його малює аркуш
	if combat == null:
		combat = Combat.data()
	var wkey = "" if tl in ["axe", "pickaxe", "hammer"] else wt
	wstat = Combat.weapon(combat, wkey)
	var cost = float(wstat.get("stamina", ATTACK_COST if staff_w else PUNCH_COST))
	if attacking or attack_cd > 0.0 or Game.stats.get("stamina", 0.0) < cost:
		return false
	attacking = true
	attack_t = 0.0
	attack_kind = "punch"
	if wt == "staff":
		attack_kind = "staff"
	elif wt in ["sword", "knife", "dagger"]:
		attack_kind = "blade"
	elif wt == "bow":
		attack_kind = "bow"
	elif wt != "":
		attack_kind = wt
	staff_sheet = staff
	if tl in ["axe", "pickaxe", "hammer"]:
		attack_kind = tl
		wanim = {"axe": "atk_axe", "pickaxe": "use_mine", "hammer": "atk_club"}[tl]
		staff = actor.has_anim(wanim)
		staff_sheet = staff
		if not staff:
			wanim = ""
	if not staff and attack_kind != "punch":
		held.start_swing()          # немає окремої анімації — махаємо предметом у руці
	attack_cd = float(wstat.get("cooldown", 0.3))
	var mana_cost = float(wstat.get("mana", 0))
	weak_magic = false
	if mana_cost > 0.0:
		if Game.stats.get("mana", 0.0) >= mana_cost:
			Game.stats["mana"] -= mana_cost
		else:
			weak_magic = true
	Game.stats["stamina"] = max(0.0, Game.stats["stamina"] - cost)
	if swoosh and swoosh.stream:
		swoosh.pitch_scale = rand_range(0.92, 1.08) * (1.0 if staff_w else 1.35)
		swoosh.volume_db = -6.0 if staff_w else -11.0
		swoosh.play()
	cur_anim = wanim if staff else "punch"
	if not actor.play_once(cur_anim):
		_on_attack_frame("punch", 1)
		yield(get_tree().create_timer(0.25), "timeout")
		attacking = false
	return true

# Якщо гравець тисне рух, а з місця не зрушує понад 1,5 с (затиснуло між деревами, тваринами тощо) —
# шукаємо найближче вільне місце й ставимо туди.
func _anti_stuck(delta: float, inp: Vector2, p0: Vector2) -> void:
	if inp.length() < 0.5 or position.distance_to(p0) > 0.3:
		stuck_t = 0.0
		return
	stuck_t += delta
	if stuck_t < 1.5:
		return
	stuck_t = 0.0
	unstick()

func unstick() -> bool:
	var t = global_transform
	for r2 in [8, 14, 20, 28, 36, 48, 64]:
		for i in range(16):
			var off2 = Vector2(r2, 0).rotated(i * PI / 8.0)
			var tt2 = t
			tt2.origin = t.origin + off2
			if not test_move(tt2, Vector2(3, 0)) and not test_move(tt2, Vector2(-3, 0)) and not test_move(tt2, Vector2(0, 3)) and not test_move(tt2, Vector2(0, -3)):
				position += off2
				return true
	return false

func _on_attack_frame(name: String, f: int) -> void:
	if not (name in ["attack", "punch", "use_mine"] or name.begins_with("atk_")):
		return
	var hf = int(actor.meta.get("animations", {}).get(name, {}).get("hit_frame", 1))
	if f == hf:
		var d = facing_dir()
		var reach = float(wstat.get("reach", PUNCH_REACH if attack_kind == "punch" else ATTACK_REACH))
		if attack_kind == "bow":
			reach = 30.0
		emit_signal("attack_hit", position + Vector2(0, -12) + d * reach, d, attack_kind)

func _on_attack_done(_name: String) -> void:
	attacking = false

func _physics_process(delta: float) -> void:
	var inp = test_input
	if input_enabled and test_input == Vector2.ZERO:
		inp = Vector2(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			Input.get_action_strength("move_down") - Input.get_action_strength("move_up"))
	if not input_enabled and test_input == Vector2.ZERO:
		inp = Vector2.ZERO
	if inp.length() > 1.0:
		inp = inp.normalized()
	attack_cd = max(0.0, attack_cd - delta)
	if test_attack:
		test_attack = false
		attack()
	if input_enabled and Input.is_action_just_pressed("attack"):
		attack()
	if input_enabled and Input.is_action_just_pressed("sneak"):
		set_sneak(not sneaking)
	if input_enabled and Input.is_action_just_pressed("lie"):
		set_lying(not lying)
	if lying and inp.length() > 0.1 and input_enabled:
		set_lying(false)
	if sitting:
		if inp.length() > 0.1 and input_enabled:
			set_sitting(false)
		inp = Vector2.ZERO
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 8.0 * delta * Climate.stamina_regen_mult())
	# предмет у руці
	var hid = Game.held_item()
	if held.item != hid:
		held.set_item(hid)
	held.visible = held.texture != null and not lying and not (attacking and staff_sheet)
	# запобіжник: атака не може «зависнути» і заблокувати керування
	if attacking:
		attack_t += delta
		if attack_t > 1.2:
			attacking = false
	var hold = actor.hold_anim
	if not sitting and not lying:
		hold = ""
		if busy_tool and actor.has_anim("pose_fish"):
			hold = "pose_fish"
		elif reading_pose and actor.has_anim("pose_read"):
			hold = "pose_read"
		actor.hold_anim = hold
	if hold != "":
		held.visible = false
	held.tick(delta, facing_name())
	if lying or busy_tool:
		inp = Vector2.ZERO
	if attacking:
		inp = Vector2.ZERO
	var running: bool = (test_run or (input_enabled and Input.is_action_pressed("run"))) and Game.stats.get("stamina", 0.0) > 1.0 and inp.length() > 0.1
	if running and sneaking:
		set_sneak(false)
	var speed: float = run_speed if running else walk_speed
	if sneaking:
		speed = walk_speed * 0.5
	if Game.carried_weight() > Game.carry_capacity():
		speed *= 0.6
	speed *= Climate.move_mult()
	var p0 = position
	velocity = move_and_slide(inp * speed)
	var moving = velocity.length() > 8.0
	_anti_stuck(delta, inp, p0)
	if inp.length() > 0.1:
		actor.face_vector(inp)
	actor.animate(delta, moving, 1.5 if running else (0.6 if sneaking else 1.0))
	is_running = running and moving
	if running and moving:
		Game.stats["stamina"] = max(0.0, Game.stats["stamina"] - 9.0 * delta)
	elif lying:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 14.0 * delta * Climate.stamina_regen_mult())
	elif not moving:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 4.0 * delta * Climate.stamina_regen_mult())
	else:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 1.0 * delta * Climate.stamina_regen_mult())
	Game.player_pos2d = position
	Game.player_facing = actor.facing
	if moving:
		emit_signal("moved")
