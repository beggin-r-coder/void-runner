class_name ModuleLibrary
extends RefCounted
## Authored corridor modules with bounded randomness.
## Obstacles extend past the flight envelope (|x| <= 8, |y| <= 4.5) so walls
## read as solid; the fairness validator certifies every placement.

const W := 12.5   # walls reach the canyon sides
const H := 9.0    # and run floor-to-sky

const HAZARD_NAMES := [
	# BOX, SPHERE, CYL_V, CYL_H
	["a canyon wall", "a boulder", "a rock spire", "a stone arch"],
	["a derelict hull", "an asteroid", "an ice shard", "a drifting girder"],
	["a monolith", "a sentinel orb", "an ancient column", "a fallen beam"],
	["an ice wall", "a frozen boulder", "an ice pillar", "an ice bridge"],
	["a basalt wall", "a lava bomb", "a magma column", "a basalt arch"],
	["a coral wall", "a spore pod", "a coral stalk", "a vine bridge"],
]


static func definitions() -> Array[ChunkDefinition]:
	var d: Array[ChunkDefinition] = [
		ChunkDefinition.make(&"recovery", 80.0, 0.0, 0, true),
		ChunkDefinition.make(&"open", 90.0, 0.5, 0),
		ChunkDefinition.make(&"canyon_left", 100.0, 1.0, 0),
		ChunkDefinition.make(&"canyon_right", 100.0, 1.0, 0),
		ChunkDefinition.make(&"pillar_split", 100.0, 1.0, 0),
		ChunkDefinition.make(&"ring", 100.0, 1.0, 0),
		ChunkDefinition.make(&"debris_gap", 110.0, 1.0, 0),
		ChunkDefinition.make(&"beams", 100.0, 0.8, 1),
		ChunkDefinition.make(&"slalom", 120.0, 0.8, 1),
		ChunkDefinition.make(&"gauntlet", 120.0, 0.6, 2),
		# moving hazards (the swept volume is certified, see ObstacleSpec)
		ChunkDefinition.make(&"drift_field", 110.0, 0.7, 1),
		ChunkDefinition.make(&"blast_doors", 110.0, 0.7, 1),
		ChunkDefinition.make(&"laser_grid", 110.0, 0.7, 1),
		ChunkDefinition.make(&"pendulums", 110.0, 0.6, 2),
	]
	return d


static func hazard_name(theme: int, kind: int) -> String:
	return HAZARD_NAMES[clampi(theme, 0, HAZARD_NAMES.size() - 1)][kind]


static func generate(def: ChunkDefinition, rng: RandomNumberGenerator, band: int, density: float) -> Array:
	match def.id:
		&"canyon_left":
			return _canyon(rng, band, def.length, -1)
		&"canyon_right":
			return _canyon(rng, band, def.length, 1)
		&"pillar_split":
			return _pillars(rng, band, def.length)
		&"ring":
			return _rings(rng, band, def.length)
		&"debris_gap":
			return _debris(rng, band, def.length, density)
		&"beams":
			return _beams(rng, band, def.length)
		&"slalom":
			return _slalom(rng, band, def.length)
		&"gauntlet":
			return _gauntlet(rng, band, def.length, density)
		&"open":
			return _open(rng, band, def.length)
		&"drift_field":
			return _drift_field(rng, band, def.length, density)
		&"blast_doors":
			return _doors(rng, band, def.length)
		&"laser_grid":
			return _lasers(rng, band, def.length)
		&"pendulums":
			return _pendulums(rng, band, def.length)
	return []


## World-event meteors: burning rocks drifting across the corridor.
static func meteors(rng: RandomNumberGenerator, length: float, count: int, group0: int) -> Array:
	var out: Array = []
	for i in count:
		var z := rng.randf_range(-18.0, -length + 14.0)
		var r := rng.randf_range(0.9, 1.5)
		var c := Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(-3.5, 3.5), z)
		var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 0.2), 0.0).normalized()
		var s := ObstacleSpec.sphere(c, r, group0 + i).drift(dir * rng.randf_range(2.5, 4.0), rng.randf_range(2.2, 3.4), rng.randf())
		s.variant = rng.randi_range(0, 7)
		s.hot = true
		s.label = "a meteor"
		out.append(s)
	return out


static func _canyon(rng: RandomNumberGenerator, band: int, length: float, side: int) -> Array:
	var out: Array = []
	var n := 2 + (1 if band >= 2 else 0)
	var spacing := (length - 30.0) / n
	var g := 0
	for i in n:
		var z := -15.0 - i * spacing - rng.randf_range(0.0, spacing * 0.35)
		var edge := rng.randf_range(-3.0, 1.0 + band * 0.7)
		var depth := rng.randf_range(3.0, 6.0)
		var s := side if i % 2 == 0 or band < 1 else side * (1 if rng.randf() < 0.6 else -1)
		if s < 0:
			out.append(ObstacleSpec.box_span(-W, edge, -H, H, z, depth, g))
		else:
			out.append(ObstacleSpec.box_span(-edge, W, -H, H, z, depth, g))
		g += 1
		if band >= 1 and rng.randf() < 0.45:
			# a ledge across the open side forces a vertical choice too
			var low := rng.randf() < 0.5
			var ly := rng.randf_range(-2.5, -0.5) if low else rng.randf_range(0.5, 2.5)
			var lz := z - depth * 0.5 - rng.randf_range(6.0, 10.0)
			if s < 0:
				out.append(ObstacleSpec.box_span(edge - 1.0, W, -H if low else ly, ly if low else H, lz, 2.0, g))
			else:
				out.append(ObstacleSpec.box_span(-W, -edge + 1.0, -H if low else ly, ly if low else H, lz, 2.0, g))
			g += 1
	return out


static func _pillars(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	var rows := 3 + (1 if band >= 2 else 0)
	var spacing := (length - 25.0) / rows
	var g := 0
	for r in rows:
		var z := -14.0 - r * spacing - rng.randf_range(0.0, spacing * 0.3)
		var count := 2 + (1 if band >= 1 and rng.randf() < 0.6 else 0)
		var xs: Array[float] = []
		var guard := 0
		while xs.size() < count and guard < 30:
			guard += 1
			var x := rng.randf_range(-8.5, 8.5)
			var ok := true
			for e in xs:
				if absf(e - x) < 5.0:
					ok = false
			if ok:
				xs.append(x)
		for x in xs:
			var rad := rng.randf_range(1.0, 1.6 + band * 0.2)
			out.append(ObstacleSpec.pillar(Vector3(x, 0.0, z + rng.randf_range(-3.0, 3.0)), rad, H, g))
			g += 1
	return out


static func _rings(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	var n := 2 + (1 if band >= 2 else 0)
	var spacing := (length - 30.0) / n
	for i in n:
		var z := -16.0 - i * spacing - rng.randf_range(0.0, spacing * 0.3)
		var hw := maxf(3.8 - band * 0.3, 2.9)
		var hh := maxf(3.0 - band * 0.2, 2.4)
		var hx := rng.randf_range(-8.0 + hw * 0.6, 8.0 - hw * 0.6)
		var hy := rng.randf_range(-4.5 + hh * 0.6, 4.5 - hh * 0.6)
		var d := 1.6
		# four frame pieces share one group id: a ring pays one near miss
		out.append(ObstacleSpec.box_span(-W, hx - hw, -H, H, z, d, i))
		out.append(ObstacleSpec.box_span(hx + hw, W, -H, H, z, d, i))
		out.append(ObstacleSpec.box_span(hx - hw, hx + hw, hy + hh, H, z, d, i))
		out.append(ObstacleSpec.box_span(hx - hw, hx + hw, -H, hy - hh, z, d, i))
	return out


static func _debris(rng: RandomNumberGenerator, band: int, length: float, density: float) -> Array:
	var out: Array = []
	var count := int(round((9.0 + band * 3.0) * density))
	for g in count:
		var z := rng.randf_range(-12.0, -length + 12.0)
		var r := rng.randf_range(0.9, 2.0 + band * 0.2)
		var s := ObstacleSpec.sphere(Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(-5.0, 5.0), z), r, g)
		s.variant = rng.randi_range(0, 7)
		if band >= 1 and rng.randf() < 0.3:
			var a := rng.randf() * TAU
			s.drift(Vector3(cos(a), sin(a) * 0.6, 0.0) * rng.randf_range(1.6, 2.8), rng.randf_range(3.0, 5.0), rng.randf())
		out.append(s)
	return out


static func _beams(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	var rows := 3
	var spacing := (length - 25.0) / rows
	var g := 0
	for r in rows:
		var z := -14.0 - r * spacing - rng.randf_range(0.0, spacing * 0.3)
		var y := rng.randf_range(-3.0, 3.0)
		out.append(ObstacleSpec.beam(Vector3(0.0, y, z), W, rng.randf_range(0.8, 1.2), g))
		g += 1
		if band >= 2 and rng.randf() < 0.6:
			out.append(ObstacleSpec.pillar(Vector3(rng.randf_range(-6.0, 6.0), 0.0, z - 2.0), 1.1, H, g))
			g += 1
	return out


static func _slalom(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	# Walls stay >= 30 m apart: a full side-to-side swing must fit the
	# top-speed reaction window (~0.45 s at 65 m/s). See docs/TUNING_LOG.md.
	var n := 3
	var spacing := (length - 30.0) / n
	var side := -1 if rng.randf() < 0.5 else 1
	for i in n:
		var z := -15.0 - i * spacing
		var reach := rng.randf_range(-0.5, 1.0)
		if side < 0:
			out.append(ObstacleSpec.box_span(-W, reach, -H, H, z, 3.0, i))
		else:
			out.append(ObstacleSpec.box_span(-reach, W, -H, H, z, 3.0, i))
		side = -side
	return out


static func _gauntlet(rng: RandomNumberGenerator, band: int, length: float, density: float) -> Array:
	# a ring followed by debris and a closing pillar row
	var out: Array = []
	var ring := _rings(rng, band, 50.0)
	for o in ring:
		(o as ObstacleSpec).group_id += 0
		out.append(o)
	var debris := _debris(rng, band, 50.0, density * 0.8)
	for o in debris:
		var s := o as ObstacleSpec
		s.center.z -= 50.0
		s.group_id += 10
		out.append(s)
	var pz := -length + 14.0
	var px := rng.randf_range(-4.0, 4.0)
	out.append(ObstacleSpec.pillar(Vector3(px - 5.0, 0.0, pz), 1.3, H, 100))
	out.append(ObstacleSpec.pillar(Vector3(px + 5.0, 0.0, pz), 1.3, H, 101))
	return out


static func _open(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	if band == 0:
		return out
	for g in rng.randi_range(1, 3):
		var x := rng.randf_range(4.5, 9.0) * (-1.0 if rng.randf() < 0.5 else 1.0)
		var s := ObstacleSpec.sphere(Vector3(x, rng.randf_range(-4.0, 4.0), rng.randf_range(-20.0, -length + 20.0)), rng.randf_range(0.9, 1.4), g)
		s.variant = rng.randi_range(0, 7)
		out.append(s)
	return out


## Slow-drifting boulders that sway across the lane.
static func _drift_field(rng: RandomNumberGenerator, band: int, length: float, density: float) -> Array:
	var out: Array = []
	var count := int(round((5.0 + band * 1.5) * maxf(density, 0.6)))
	for g in count:
		var z := -16.0 - (length - 30.0) * (float(g) + rng.randf_range(0.1, 0.9)) / count
		var r := rng.randf_range(1.2, 2.0 + band * 0.2)
		var c := Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(-3.5, 3.5), z)
		var a := rng.randf() * TAU
		var s := ObstacleSpec.sphere(c, r, g).drift(Vector3(cos(a), sin(a) * 0.5, 0.0) * rng.randf_range(2.0, 3.5), rng.randf_range(3.2, 5.0), rng.randf())
		s.variant = rng.randi_range(0, 7)
		out.append(s)
	return out


## Blast doors: two panels slide together and apart. At their closest a
## gap of >= 4.6 m (ship + margins, certified) always stays open; wide open
## the whole lane is free, so timing a door rewards a straighter line.
static func _doors(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	var n := 2 + (1 if band >= 2 else 0)
	var spacing := (length - 30.0) / n
	for i in n:
		var z := -18.0 - i * spacing - rng.randf_range(0.0, spacing * 0.3)
		var period := rng.randf_range(2.6, 3.4) - band * 0.1
		var phase := rng.randf()
		var vertical := band >= 2 and rng.randf() < 0.4
		var depth := 1.2
		if vertical:
			var gy := rng.randf_range(-1.5, 1.5)
			var hg := 2.3
			var a := rng.randf_range(1.2, 1.6)
			var top := ObstacleSpec.box(Vector3(0.0, gy + hg + a + 6.0, z), Vector3(W, 6.0, depth), i).drift(Vector3(0, -a, 0), period, phase)
			var bot := ObstacleSpec.box(Vector3(0.0, gy - hg - a - 6.0, z), Vector3(W, 6.0, depth), i).drift(Vector3(0, a, 0), period, phase)
			for d in [top, bot]:
				(d as ObstacleSpec).label = "a blast door"
				out.append(d)
		else:
			var gx := rng.randf_range(-4.0, 4.0)
			var hg := 2.4
			var a := rng.randf_range(1.8, 2.6)
			var left := ObstacleSpec.box(Vector3(gx - hg - a - 7.0, 0.0, z), Vector3(7.0, H, depth), i).drift(Vector3(a, 0, 0), period, phase)
			var right := ObstacleSpec.box(Vector3(gx + hg + a + 7.0, 0.0, z), Vector3(7.0, H, depth), i).drift(Vector3(-a, 0, 0), period, phase)
			for d in [left, right]:
				(d as ObstacleSpec).label = "a blast door"
				out.append(d)
	return out


## Laser fences: horizontal + vertical bars that blink in two alternating
## sets. One window (between bars) is never crossed by any bar; when a set
## is off, more of the fence opens up for a brave line.
static func _lasers(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	var n := 2 + (1 if band >= 2 else 0)
	var spacing := (length - 30.0) / n
	for i in n:
		var z := -18.0 - i * spacing - rng.randf_range(0.0, spacing * 0.3)
		var wx := rng.randf_range(-5.0, 5.0)
		var wy := rng.randf_range(-2.0, 2.0)
		var hw := 2.6   # window half size: ship + margin both sides, + bar radius
		var hh := 2.4
		var period := rng.randf_range(2.2, 2.8)
		var base_phase := rng.randf()
		var r := 0.28
		var k := 0
		# horizontal bars above / below the window
		var ys: Array[float] = []
		var y := wy + hh + rng.randf_range(0.0, 0.6)
		while y < 5.5:
			ys.append(y)
			y += rng.randf_range(2.0, 3.0)
		y = wy - hh - rng.randf_range(0.0, 0.6)
		while y > -5.5:
			ys.append(y)
			y -= rng.randf_range(2.0, 3.0)
		for by in ys:
			out.append(ObstacleSpec.beam(Vector3(0.0, by, z), W, r, i).laser(period, base_phase + 0.5 * (k % 2), 0.55))
			k += 1
		# vertical bars left / right of the window
		var xs: Array[float] = []
		var x := wx + hw + rng.randf_range(0.0, 1.0)
		while x < 9.0:
			xs.append(x)
			x += rng.randf_range(2.6, 3.6)
		x = wx - hw - rng.randf_range(0.0, 1.0)
		while x > -9.0:
			xs.append(x)
			x -= rng.randf_range(2.6, 3.6)
		for bx in xs:
			out.append(ObstacleSpec.pillar(Vector3(bx, 0.0, z), r, H, i).laser(period, base_phase + 0.5 * (k % 2), 0.55))
			k += 1
	return out


## Swinging pylons hanging from above (or rising from below) sweep across
## the lane like pendulums.
static func _pendulums(rng: RandomNumberGenerator, band: int, length: float) -> Array:
	var out: Array = []
	var n := 2 + (1 if band >= 3 and rng.randf() < 0.5 else 0)
	var spacing := (length - 30.0) / n
	for i in n:
		var z := -18.0 - i * spacing - rng.randf_range(0.0, spacing * 0.25)
		var from_top := rng.randf() < 0.6
		var hh := rng.randf_range(5.2, 6.2)        # half length of the pylon
		var pivot_y := 10.5 if from_top else -10.5
		var cy := pivot_y - hh if from_top else pivot_y + hh
		var arm := pivot_y - cy                    # + : pivot above the centre
		var px := rng.randf_range(-4.0, 4.0)
		var s := ObstacleSpec.pillar(Vector3(px, cy, z), rng.randf_range(0.9, 1.2), hh, i)
		s.swing(rng.randf_range(0.45, 0.7), arm, rng.randf_range(2.6, 3.4), rng.randf())
		s.label = "a swinging pylon"
		out.append(s)
	return out
