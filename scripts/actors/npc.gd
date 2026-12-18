extends Spatial
# NPC — розклад (data/game/npcs.json), хода між точками через дороги, діалог через world.gd.

const SpriteActor = preload("res://scripts/actors/sprite_actor.gd")

var npc_id = ""
var data = {}
var spots = {}
var actor
var path = []          # залишок маршруту (Vector3)
var speed = 1.7
var current_spot = ""
var hidden_at_home = false
var talking = false
var body: StaticBody
var interact_node: Spatial

func setup(id: String, d: Dictionary, spot_map: Dictionary, shadow_mat: Material) -> void:
	npc_id = id
	data = d
	spots = spot_map
	actor = Spatial.new()
	actor.set_script(SpriteActor)
	add_child(actor)
	actor.setup("res://assets/sprites/%s.png" % d.get("sprite", "human_m"), 0.0122, shadow_mat)
	body = StaticBody.new()
	var cs = CollisionShape.new()
	var sh = CylinderShape.new()
	sh.radius = 0.35
	sh.height = 1.6
	cs.shape = sh
	cs.translation = Vector3(0, 0.8, 0)
	body.add_child(cs)
	add_child(body)
	var entry: Dictionary = _entry_for_hour(Game.hour())
	teleport_to(_spot_key(entry))

func _spot_key(entry: Dictionary) -> String:
	var s: String = entry.get("spot", "")
	if s == "home":
		return "baker_home" if npc_id.begins_with("baker") else "livia_home"
	return s

func _entry_for_hour(h: int) -> Dictionary:
	for e in data.get("schedule", []):
		var a = int(e["from"])
		var b = int(e["to"])
		if a < b:
			if h >= a and h < b:
				return e
		else:
			if h >= a or h < b:
				return e
	return {}

func teleport_to(spot: String) -> void:
	if not spots.has(spot):
		return
	current_spot = spot
	translation = spots[spot]["pos"]
	path = []
	_apply_hidden()

func _apply_hidden() -> void:
	var e = _entry_for_hour(Game.hour())
	hidden_at_home = e.get("hidden", false) and path.empty() and current_spot == _spot_key(e)
	visible = not hidden_at_home
	body.get_child(0).disabled = hidden_at_home
	if interact_node:
		interact_node.enabled = not hidden_at_home

func on_hour(h: int) -> void:
	var e = _entry_for_hour(h)
	var target = _spot_key(e)
	if target == "" or target == current_spot or not spots.has(target):
		_apply_hidden()
		return
	go_to(target)

func go_to(target: String) -> void:
	var a: Dictionary = spots.get(current_spot, {"pos": translation, "road": translation})
	var b: Dictionary = spots[target]
	path = []
	var ra: Vector3 = a["road"]
	var rb: Vector3 = b["road"]
	path.append(ra)
	# дві дороги: z=0 (схід-захід) і x=0 (північ-південь) — через перехрестя, якщо треба
	var a_on_ew: bool = abs(ra.z) < 0.01
	var b_on_ew: bool = abs(rb.z) < 0.01
	if a_on_ew != b_on_ew:
		path.append(Vector3.ZERO)
	path.append(rb)
	path.append(b["pos"])
	current_spot = target
	visible = true
	body.get_child(0).disabled = false
	if interact_node:
		interact_node.enabled = true

func _physics_process(delta: float) -> void:
	if talking or path.empty():
		actor.animate(delta, false)
		return
	var tgt: Vector3 = path[0]
	var d = tgt - translation
	d.y = 0
	if d.length() < 0.08:
		path.pop_front()
		if path.empty():
			_apply_hidden()
			actor.facing = SpriteActor.Dir.DOWN
		return
	var step: Vector3 = d.normalized() * min(speed * delta, d.length())
	translation += step
	actor.face_world_dir(step, get_viewport().get_camera().global_transform.basis.get_euler().y if get_viewport().get_camera() else 0.0)
	actor.animate(delta, true)

func face_towards(p: Vector3, cam_yaw: float) -> void:
	actor.face_world_dir(p - translation, cam_yaw)
	actor.animate(0, false)
