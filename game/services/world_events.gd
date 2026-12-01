class_name WorldEvents
extends RefCounted
## Sector-specific world events. They are planned by distance into the
## corridor (CorridorDirector), so gameplay changes (meteors) are part of the
## certified layout; RunRoot plays the warning, atmosphere and reward.

enum Type { FLARE, METEORS, BLACKOUT }

## per sector (theme index): event type + display name
const BY_THEME := [
	[Type.FLARE, "SOLAR FLARE"],        # Crimson Reach
	[Type.METEORS, "METEOR SHOWER"],    # Shattered Belt
	[Type.FLARE, "SOLAR STORM"],        # Frozen Expanse
	[Type.BLACKOUT, "POWER FAILURE"],   # Silent Spires: the lights go out
	[Type.METEORS, "ERUPTION"],         # Molten Core: lava bombs
	[Type.BLACKOUT, "DEEP DARK"],       # Lumina Reef
]
const LENGTH := 520.0          ## metres of corridor an event covers
const WARN_AHEAD := 170.0      ## warning shown this far before it starts
const REWARD := 250            ## bonus points for flying through it


static func type_for(theme: int) -> int:
	return BY_THEME[theme % BY_THEME.size()][0]


static func name_for(theme: int) -> String:
	return BY_THEME[theme % BY_THEME.size()][1]
