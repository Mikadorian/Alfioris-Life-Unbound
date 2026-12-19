extends Node
# Music — фонова музика автора за контекстом (меню / село …) з плавним переходом між треками.
# Список треків — data/music.json; відсутні файли пропускаються (напр. пісня меню, поки її немає).

const FADE = 2.5
var players = []
var cur = 0
var context = ""
var playlist = []
var idx = 0
var tracks = {}
var _fade_t = 0.0

func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	for i in range(2):
		var p = AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		p.connect("finished", self, "_on_finished", [i])
		players.append(p)
	var f = File.new()
	if f.open("res://data/music.json", File.READ) == OK:
		var r = JSON.parse(f.get_as_text())
		f.close()
		if r.error == OK:
			tracks = r.result

func _streams_for(ctx: String) -> Array:
	var out = []
	for path in tracks.get(ctx, {}).get("tracks", []):
		if ResourceLoader.exists(path):
			var s = load(path)
			if s:
				if "loop" in s:
					s.loop = false
				out.append(s)
	if out.empty() and tracks.get(ctx, {}).has("fallback"):
		return _streams_for(tracks[ctx]["fallback"])
	return out

func play(ctx := "") -> void:
	if ctx == "":
		ctx = context if context != "" else "village"
	if ctx == context and players[cur].playing:
		return
	context = ctx
	playlist = _streams_for(ctx)
	idx = 0
	if playlist.empty():
		return
	_start(playlist[0])

func _start(stream) -> void:
	var nxt = 1 - cur
	players[nxt].stream = stream
	players[nxt].volume_db = -40.0
	players[nxt].play()
	cur = nxt
	_fade_t = FADE

func _process(delta: float) -> void:
	if _fade_t > 0.0:
		_fade_t = max(0.0, _fade_t - delta)
		var k = 1.0 - _fade_t / FADE
		players[cur].volume_db = linear2db(max(0.0001, k))
		var other = players[1 - cur]
		if other.playing:
			other.volume_db = linear2db(max(0.0001, 1.0 - k))
			if _fade_t == 0.0:
				other.stop()
	# м'який перехід до наступного треку за кілька секунд до кінця
	var p = players[cur]
	if p.playing and p.stream and _fade_t == 0.0 and playlist.size() > 0:
		var left = p.stream.get_length() - p.get_playback_position()
		if left < FADE and left > 0.0:
			_next()

func _next() -> void:
	if playlist.empty():
		return
	idx = (idx + 1) % playlist.size()
	_start(playlist[idx])

func _on_finished(i: int) -> void:
	if i == cur:
		_next()

func stop() -> void:
	for p in players:
		p.stop()
	context = ""

func current_track() -> String:
	var p = players[cur]
	return p.stream.resource_path if p.stream else ""
