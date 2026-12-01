class_name ObstacleSpec
extends RefCounted
## Pure-data hazard volume in chunk-local space (z runs 0 -> -length).
## size meaning per kind:
##   BOX:    half extents
##   SPHERE: x = radius
##   CYL_V:  x = radius, y = half height (axis = Y)
##   CYL_H:  x = half length (axis = X), y = radius

enum Kind { BOX, SPHERE, CYL_V, CYL_H }
## Moving hazards. All motion stays in the cross-section plane (x/y), so a
## hazard never changes which slices it occupies.
##   DRIFT: centre += amp * sin(phase)          (drifting rocks, blast doors)
##   SWING: pendulum about a pivot `arm` metres above (+) / below (-) centre,
##          angle = amp.x * sin(phase)
##   LASER: static bar that is switched on for `duty` of each cycle
## Fairness: the validator treats the WHOLE swept volume (and a laser as
## always on) as solid, so the certified route is safe at every moment; the
## motion only adds risk to lines off that route.
enum Motion { NONE, DRIFT, SWING, LASER }

var kind: int = Kind.BOX
var center: Vector3 = Vector3.ZERO
var size: Vector3 = Vector3.ONE
var group_id: int = 0
var variant: int = 0
var motion: int = Motion.NONE
var amp: Vector3 = Vector3.ZERO
var arm: float = 0.0
var period: float = 3.0
var phase: float = 0.0       ## 0..1 of a cycle
var duty: float = 0.6        ## LASER: on fraction of the cycle
var label: String = ""       ## hazard name override ("a blast door")
var hot: bool = false        ## burning meteor look
# live state, written on the main thread by animate()
var live_offset: Vector3 = Vector3.ZERO
var live_rot: float = 0.0
var live_on: bool = true
var live_warn: bool = false  ## LASER: about to switch on (flicker)

const LASER_WARN := 0.45


static func box(c: Vector3, half: Vector3, group: int) -> ObstacleSpec:
	return _make(Kind.BOX, c, half, group)


static func box_span(x0: float, x1: float, y0: float, y1: float, z: float, depth: float, group: int) -> ObstacleSpec:
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z)
	var h := Vector3(absf(x1 - x0) * 0.5, absf(y1 - y0) * 0.5, depth * 0.5)
	return _make(Kind.BOX, c, h, group)


static func sphere(c: Vector3, r: float, group: int) -> ObstacleSpec:
	return _make(Kind.SPHERE, c, Vector3(r, r, r), group)


static func pillar(c: Vector3, r: float, half_h: float, group: int) -> ObstacleSpec:
	return _make(Kind.CYL_V, c, Vector3(r, half_h, r), group)


static func beam(c: Vector3, half_len: float, r: float, group: int) -> ObstacleSpec:
	return _make(Kind.CYL_H, c, Vector3(half_len, r, r), group)


static func _make(k: int, c: Vector3, s: Vector3, group: int) -> ObstacleSpec:
	var o := ObstacleSpec.new()
	o.kind = k
	o.center = c
	o.size = s
	o.group_id = group
	return o


func is_moving() -> bool:
	return motion != Motion.NONE


func drift(a: Vector3, p_period: float, p_phase: float) -> ObstacleSpec:
	motion = Motion.DRIFT
	amp = a
	period = p_period
	phase = p_phase
	return self


func swing(angle: float, p_arm: float, p_period: float, p_phase: float) -> ObstacleSpec:
	motion = Motion.SWING
	amp = Vector3(angle, 0, 0)
	arm = p_arm
	period = p_period
	phase = p_phase
	return self


func laser(p_period: float, p_phase: float, p_duty: float) -> ObstacleSpec:
	motion = Motion.LASER
	period = p_period
	phase = p_phase
	duty = p_duty
	label = "a laser fence"
	return self


## Pose for a motion parameter s in [-1, 1].
func pose(s: float) -> Array:
	match motion:
		Motion.DRIFT:
			return [amp * s, 0.0]
		Motion.SWING:
			var a := amp.x * s
			return [Vector3(arm * sin(a), arm * (1.0 - cos(a)), 0.0), a]
	return [Vector3.ZERO, 0.0]


## Advances the live pose to run time t (seconds).
func animate(t: float) -> void:
	if motion == Motion.NONE:
		return
	var cyc := fposmod(t / maxf(period, 0.01) + phase, 1.0)
	if motion == Motion.LASER:
		live_on = cyc < duty
		live_warn = not live_on and cyc > 1.0 - LASER_WARN / maxf(period, 0.01)
		return
	var ps := pose(sin(cyc * TAU))
	live_offset = ps[0]
	live_rot = ps[1]


func reset_live() -> void:
	live_offset = Vector3.ZERO
	live_rot = 0.0
	live_on = true
	live_warn = false


## Samples needed to cover the swept volume with <= 0.5 m between poses.
func _sweep_samples() -> int:
	match motion:
		Motion.DRIFT:
			return clampi(int(ceil(amp.length() * 2.0 / 0.5)) + 1, 3, 25)
		Motion.SWING:
			var reach := absf(arm) + maxf(size.x, size.y)
			return clampi(int(ceil(amp.x * 2.0 * reach / 0.5)) + 1, 3, 41)
	return 1


## Distance to the union of every pose the hazard can take (lasers count as
## always on). This is what the fairness validator certifies against.
func swept_distance(p: Vector3) -> float:
	var q := p - center
	var dz := absf(q.z) - half_z()
	if motion == Motion.NONE or motion == Motion.LASER:
		return _sd_local(q)
	if dz > 3.0:
		return dz  # motion is x/y only: a lower bound, plenty for callers
	var n := _sweep_samples()
	var best := INF
	for i in n:
		var s := -1.0 + 2.0 * float(i) / float(n - 1)
		var ps := pose(s)
		var lq: Vector3 = q - (ps[0] as Vector3)
		var r: float = ps[1]
		if r != 0.0:
			lq = lq.rotated(Vector3.BACK, -r)
		best = minf(best, _sd_local(lq))
		if best < 0.0:
			break
	return best


func half_z() -> float:
	match kind:
		Kind.BOX:
			return size.z
		Kind.SPHERE, Kind.CYL_V:
			return size.x
		_:
			return size.y


## Signed distance from point p (chunk-local) to the hazard surface in its
## current (live) pose. A laser that is off is no hazard.
func surface_distance(p: Vector3) -> float:
	if not live_on:
		return 1e9
	var q := p - center - live_offset
	if live_rot != 0.0:
		q = q.rotated(Vector3.BACK, -live_rot)
	return _sd_local(q)


func _sd_local(q: Vector3) -> float:
	match kind:
		Kind.BOX:
			var a := q.abs() - size
			var outside := Vector3(maxf(a.x, 0.0), maxf(a.y, 0.0), maxf(a.z, 0.0)).length()
			var inside := minf(maxf(a.x, maxf(a.y, a.z)), 0.0)
			return outside + inside
		Kind.SPHERE:
			return q.length() - size.x
		Kind.CYL_V:
			var dr := Vector2(q.x, q.z).length() - size.x
			var dy := absf(q.y) - size.y
			return Vector2(maxf(dr, 0.0), maxf(dy, 0.0)).length() + minf(maxf(dr, dy), 0.0)
		_:
			var dr2 := Vector2(q.y, q.z).length() - size.y
			var dx := absf(q.x) - size.x
			return Vector2(maxf(dr2, 0.0), maxf(dx, 0.0)).length() + minf(maxf(dr2, dx), 0.0)
