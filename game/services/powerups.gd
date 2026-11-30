class_name Powerups
extends RefCounted
## Timed power-ups. Pure state: RunRoot applies the effects.
##   SHIELD     absorbs one crash (or expires)
##   MAGNET     pulls nearby energy orbs in
##   TIME_WARP  slows the run down for a breather
##   DOUBLE     doubles all points earned while active

enum Type { SHIELD, MAGNET, TIME_WARP, DOUBLE }

const INFO := {
	Type.SHIELD: {"name": "SHIELD", "short": "SH", "duration": 14.0, "color": Color(0.35, 0.75, 1.0)},
	Type.MAGNET: {"name": "MAGNET", "short": "MG", "duration": 10.0, "color": Color(1.0, 0.32, 0.4)},
	Type.TIME_WARP: {"name": "TIME WARP", "short": "TW", "duration": 7.0, "color": Color(0.45, 1.0, 0.55)},
	Type.DOUBLE: {"name": "DOUBLE SCORE", "short": "x2", "duration": 10.0, "color": Color(0.75, 0.45, 1.0)},
}

var remaining: Dictionary = {}  # Type -> seconds left


func reset() -> void:
	remaining.clear()


func activate(t: int) -> void:
	remaining[t] = float(INFO[t]["duration"])


func is_active(t: int) -> bool:
	return float(remaining.get(t, 0.0)) > 0.0


## Consumes the shield (on a hit). Returns true if one was active.
func consume_shield() -> bool:
	if not is_active(Type.SHIELD):
		return false
	remaining.erase(Type.SHIELD)
	return true


func tick(delta: float) -> void:
	for t in remaining.keys():
		remaining[t] = float(remaining[t]) - delta
		if remaining[t] <= 0.0:
			remaining.erase(t)


## Type -> 0..1 time left, for the HUD.
func fractions() -> Dictionary:
	var out := {}
	for t in remaining:
		out[t] = clampf(float(remaining[t]) / float(INFO[t]["duration"]), 0.0, 1.0)
	return out


static func name_of(t: int) -> String:
	return INFO[t]["name"]


static func color_of(t: int) -> Color:
	return INFO[t]["color"]
