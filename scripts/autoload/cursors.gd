extends Node
# Cursors — курсори автора (assets/ui/cursors). Стрілка, рука над кнопками, пісочний годинник,
# у світі — курсор за тим, що під мишею (говорити, зібрати, замок, кайло…). Вимикається в налаштуваннях.

const DIR = "res://assets/ui/cursors/"
const HOT = {"arrow": Vector2(4, 3), "point": Vector2(6, 3)}
var current = ""
var cache = {}

func _ready() -> void:
	call_deferred("refresh")

func tex(n: String) -> Texture:
	if not cache.has(n):
		cache[n] = load(DIR + n + ".png") if ResourceLoader.exists(DIR + n + ".png") else null
	return cache[n]

func _hot(n: String) -> Vector2:
	return HOT.get(n, Vector2(20, 20))

func refresh() -> void:
	current = ""
	if not Settings.cursor_style:
		for s in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_BUSY, Input.CURSOR_WAIT, Input.CURSOR_FORBIDDEN]:
			Input.set_custom_mouse_cursor(null, s)
		return
	Input.set_custom_mouse_cursor(tex("point"), Input.CURSOR_POINTING_HAND, _hot("point"))
	Input.set_custom_mouse_cursor(tex("wait"), Input.CURSOR_BUSY, _hot("wait"))
	Input.set_custom_mouse_cursor(tex("wait"), Input.CURSOR_WAIT, _hot("wait"))
	Input.set_custom_mouse_cursor(tex("no"), Input.CURSOR_FORBIDDEN, _hot("no"))
	set_world("arrow")

# Головний курсор (стрілка або курсор світу)
func set_world(n: String) -> void:
	if not Settings.cursor_style or n == current:
		return
	var t = tex(n)
	if t == null:
		return
	current = n
	Input.set_custom_mouse_cursor(t, Input.CURSOR_ARROW, _hot(n))
