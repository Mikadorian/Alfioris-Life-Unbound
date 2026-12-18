extends Node
# Music — фонова музика. Поки один тимчасовий трек автора (див. OPEN_QUESTIONS).

var player: AudioStreamPlayer

func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	player = AudioStreamPlayer.new()
	add_child(player)
	var s = load("res://assets/music/village_theme_placeholder.ogg")
	if s:
		if "loop" in s:
			s.loop = true
		player.stream = s

func play() -> void:
	if player.stream and not player.playing:
		player.play()

func stop() -> void:
	player.stop()
