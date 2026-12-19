extends KinematicBody2D
# Player2D — рух WASD/стрілки у 8 напрямках, біг з витратою витривалості.

const Actor2D = preload("res://scripts/world2d/actor2d.gd")

signal moved
signal attack_hit(point, dir, kind)
signal sneak_changed(on)

const ATTACK_COST = 4.0
const ATTACK_REACH = 30.0
const PUNCH_COST = 2.0
const PUNCH_REACH = 18.0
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
	# м'яка тінь під ногами
	var sh_spr = Sprite.new()
	sh_spr.texture = preload("res://scripts/world2d/art2d.gd").sprite_tex("shadow_small")
	sh_spr.show_behind_parent = true
	sh_spr.modulate = Color(1, 1, 1, 0.5)
	add_child(sh_spr)
	move_child(sh_spr, 0)
	actor.connect("one_shot_frame", self, "_on_attack_frame")
	actor.connect("one_shot_finished", self, "_on_attack_done")
	swoosh = AudioStreamPlayer.new()
	swoosh.stream = load("res://assets/audio/sfx_swoosh.wav")
	swoosh.volume_db = -6.0
	add_child(swoosh)

func facing_dir() -> Vector2:
	match actor.meta["directions"][actor.facing]:
		"left": return Vector2.LEFT
		"right": return Vector2.RIGHT
		"up": return Vector2.UP
	return Vector2.DOWN

# Атака: палиця в руці (панель швидкого вибору) — удар палицею; інакше — кулаком.
func attack() -> bool:
	var staff = Game.held_weapon() == "staff" and actor.has_anim("attack")
	var cost = ATTACK_COST if staff else PUNCH_COST
	if attacking or attack_cd > 0.0 or Game.stats.get("stamina", 0.0) < cost:
		return false
	attacking = true
	attack_kind = "staff" if staff else "punch"
	attack_cd = 0.15
	Game.stats["stamina"] = max(0.0, Game.stats["stamina"] - cost)
	if swoosh and swoosh.stream:
		swoosh.pitch_scale = rand_range(0.92, 1.08) * (1.0 if staff else 1.35)
		swoosh.volume_db = -6.0 if staff else -11.0
		swoosh.play()
	if not actor.play_once("attack" if staff else "punch"):
		_on_attack_frame(attack_kind, 1)
		yield(get_tree().create_timer(0.25), "timeout")
		_on_attack_done(attack_kind)
	return true

func _on_attack_frame(name: String, f: int) -> void:
	if not (name in ["attack", "punch", "staff"]):
		return
	var hf = int(actor.meta.get("animations", {}).get(name, {}).get("hit_frame", 1))
	if f == hf:
		var d = facing_dir()
		var reach = ATTACK_REACH if attack_kind == "staff" else PUNCH_REACH
		emit_signal("attack_hit", position + Vector2(0, -12) + d * reach, d, attack_kind)

func _on_attack_done(name: String) -> void:
	if name in ["attack", "punch", "staff"]:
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
	velocity = move_and_slide(inp * speed)
	var moving = velocity.length() > 8.0
	if inp.length() > 0.1:
		actor.face_vector(inp)
	actor.animate(delta, moving, 1.5 if running else (0.6 if sneaking else 1.0))
	is_running = running and moving
	if running and moving:
		Game.stats["stamina"] = max(0.0, Game.stats["stamina"] - 9.0 * delta)
	elif not moving:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 4.0 * delta)
	else:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 1.0 * delta)
	Game.player_pos2d = position
	Game.player_facing = actor.facing
	if moving:
		emit_signal("moved")
