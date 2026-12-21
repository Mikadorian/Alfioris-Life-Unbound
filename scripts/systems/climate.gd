extends Node
# Climate — як пори року й погода впливають на гру (м'яко, без виживання):
# - що росте в який сезон, швидкість відростання (дощ пришвидшує, зима зупиняє городи);
# - яка риба клює в який сезон;
# - тепло: узимку (і в негоду пізно ввечері) надворі холодно — витривалість відновлюється повільніше
#   і трохи тратиться; біля вогню/вдома зігріваєшся на кілька годин;
# - швидкість ходи в дощ/сніг; туман — тварини помічають пізніше.
# Стан (тепло) зберігається.

const SEASON_KEYS = ["spring", "summer", "autumn", "winter"]
# що можна зібрати в який сезон
const GROWS = {
	"apple": ["summer", "autumn"],
	"mint": ["spring", "summer", "autumn"],
	"carrot": ["spring", "summer", "autumn"], "onion": ["spring", "summer", "autumn"],
	"cabbage": ["summer", "autumn"], "tomato": ["summer"], "pumpkin": ["autumn"],
	"stone": ["spring", "summer", "autumn", "winter"],
}
# базове відростання (хв) і множник сезону
const REGROW = {"apple": 1440 * 3, "mint": 1440, "carrot": 1440 * 2, "onion": 1440 * 2, "cabbage": 1440 * 3, "tomato": 1440 * 2, "pumpkin": 1440 * 4}
const SEASON_GROWTH = {"spring": 1.0, "summer": 0.8, "autumn": 1.2, "winter": 1.5}
# риба: множник шансу за сезоном
const FISH_SEASON = {
	"fish_carp": {"spring": 1.0, "summer": 1.4, "autumn": 0.8},
	"fish_perch": {"spring": 1.2, "summer": 1.0, "autumn": 1.0},
	"fish_trout": {"spring": 1.5, "summer": 0.6, "autumn": 1.3},
	"fish_pike": {"spring": 0.8, "summer": 0.7, "autumn": 1.6},
	"fish_catfish": {"spring": 0.6, "summer": 1.6, "autumn": 0.8},
	"fish_eel": {"spring": 0.8, "summer": 1.3, "autumn": 1.0},
	"fish_gold": {"spring": 1.0, "summer": 1.0, "autumn": 1.0},
}

var warm_until = -1        # абсолютна хвилина, до якої гравець зігрітий
var cold_notified_day = -1
var indoors = false        # оновлює світ

signal cold_changed(cold)

func _ready() -> void:
	Game.register_saver("climate", self)
	Game.connect("weather_changed", self, "_on_weather")

func season_key() -> String:
	return SEASON_KEYS[Game.season()]

func grows_now(item: String) -> bool:
	return GROWS.get(item, SEASON_KEYS).has(season_key())

func regrow_minutes(item: String, base: int) -> int:
	var b = float(REGROW.get(item, base))
	return int(b * float(SEASON_GROWTH.get(season_key(), 1.0)))

func fish_weight(fish: String) -> float:
	return float(FISH_SEASON.get(fish, {}).get(season_key(), 1.0))

# ---------------- тепло ----------------
func is_cold() -> bool:
	if indoors or Game.absolute_minute() < warm_until:
		return false
	var h = Game.hour()
	if season_key() == "winter":
		return true
	if season_key() == "autumn" and (h >= 21 or h < 6) and Game.weather in ["rain", "storm", "wind"]:
		return true
	return false

func warm_up(hours := 3.0) -> void:
	warm_until = Game.absolute_minute() + int(hours * 60.0)
	emit_signal("cold_changed", false)

# множник відновлення витривалості та втрата за хвилину
func stamina_regen_mult() -> float:
	return (0.5 if is_cold() else 1.0) * Game.age_body_mult() * Game.blessing_mult()

func cold_drain_per_minute() -> float:
	if not is_cold():
		return 0.0
	var lk = get_node_or_null("/root/Look")
	return 0.035 if lk != null and lk.head_is_warm() else 0.05

func move_mult() -> float:
	match Game.weather:
		"rain", "storm":
			return 0.92
		"snow":
			return 0.85
	return 1.0

func animal_alert_mult() -> float:
	return 0.6 if Game.weather == "fog" else (0.8 if Game.weather in ["rain", "storm"] else 1.0)

# Дощ поливає городи: усе, що відростає, стає готовим швидше (−8 ігрових годин за дощ).
func _on_weather(w) -> void:
	if str(w) != "rain":
		return
	var now = Game.absolute_minute()
	for k in Game.world_flags.keys():
		var key = str(k)
		if key.begins_with("bed_") or key.begins_with("mint_"):
			var t = int(Game.world_flags[k])
			if t > now:
				Game.world_flags[k] = max(now, t - 480)

func save_state() -> Dictionary:
	return {"warm_until": warm_until}

func load_state(d: Dictionary) -> void:
	warm_until = int(d.get("warm_until", -1))

func reset_state() -> void:
	warm_until = -1
