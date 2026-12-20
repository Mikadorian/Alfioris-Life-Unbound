extends Reference
# Сонце: схід і захід залежать від пори року, висота й напрям визначають тіні та колір світла.
# Камера дивиться на північ: схід — праворуч, захід — ліворуч, опівдні сонце на півдні (ближче до глядача).
const SEASON = {
	"spring": [6.0, 19.5, 48.0],
	"summer": [5.0, 21.0, 60.0],
	"autumn": [7.0, 18.0, 38.0],
	"winter": [8.0, 16.0, 22.0],
}
const REF_RISE = 6.5      # схід/захід, під які налаштовані ключові кадри кольору (DAY_KEYS)
const REF_SET = 19.0

static func times(season: String) -> Array:
	return SEASON.get(season, SEASON["spring"])

# година доби → «умовна» година для кольорової шкали: схід і захід падають на REF_RISE/REF_SET
static func warp(h: float, season: String) -> float:
	var t = times(season)
	var sr: float = t[0]
	var ss: float = t[1]
	if h <= sr:
		return h / sr * REF_RISE
	if h >= ss:
		return REF_SET + (h - ss) / (24.0 - ss) * (24.0 - REF_SET)
	return REF_RISE + (h - sr) / (ss - sr) * (REF_SET - REF_RISE)

# стан сонця: a — частка денного шляху (0 схід … 1 захід), elev — висота в градусах, shadow — напрям тіні на екрані,
# shear — наскільки тінь зсувається вбік на одиницю висоти предмета, strength — яскравість тіні (0 уночі)
static func state(h: float, season: String, cloud: float = 1.0) -> Dictionary:
	var t = times(season)
	var a: float = clamp((h - t[0]) / (t[1] - t[0]), 0.0, 1.0)
	var up = h > t[0] and h < t[1]
	var elev = t[2] * sin(PI * a) if up else 0.0
	var az = PI * a
	var shadow = Vector2(-cos(az), -sin(az))
	var e_rad = deg2rad(max(elev, 7.0))
	var shear = clamp(0.5 / tan(e_rad), 0.2, 1.6)
	var s = smoothstep(0.0, 12.0, elev) * cloud
	return {"a": a, "up": up, "elev": elev, "az": az, "shadow": shadow, "shear": shear, "strength": s}
