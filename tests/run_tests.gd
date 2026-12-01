extends SceneTree
## Headless acceptance checks (docs/ACCEPTANCE.md).
## Run: godot --headless --path . --script res://tests/run_tests.gd [-- --seeds=1000]

const HANDLING := preload("res://game/data/handling_default.tres")
const DIFFICULTY := preload("res://game/data/difficulty_default.tres")

var failures: int = 0
var passes: int = 0
var seeds_per_band: int = 200
var only: String = ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds_per_band = int(a.substr(8))
		elif a.begins_with("--only="):
			only = a.substr(7)
	print("== Void Runner acceptance checks ==")
	if _want("scoring"): test_scoring()
	if _want("nearmiss"): test_near_miss_integrity()
	if _want("session"): test_run_session()
	if _want("seed"): test_seed_determinism()
	if _want("reach"): test_reachability()
	if _want("bot"): test_bot_survival()
	if _want("movers"): test_moving_hazards()
	if _want("wormhole"): test_wormhole()
	if _want("events"): test_world_events()
	if _want("decor"): test_decor_envelope()
	if _want("tilt"): test_tilt_math()
	if _want("orbs"): test_orbs_visible()
	if _want("pool"): test_pool_cycling()
	if _want("save"): test_save_store()
	if _want("sweep"): await test_swept_collision()
	print("== %d passed, %d failed ==" % [passes, failures])
	quit(1 if failures > 0 else 0)


func _want(name: String) -> bool:
	return only.is_empty() or name in only.split(",")


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("  PASS ", label)
	else:
		failures += 1
		print("  FAIL ", label)


func test_scoring() -> void:
	print("[scoring contract]")
	var s := ScoreService.new(HANDLING)
	s.distance = 123.9
	check(s.score() == 123, "score = floor(distance) with no near misses")
	var pts: Array[int] = []
	for i in 6:
		pts.append(s.register_near_miss())
	check(pts == [40, 80, 120, 160, 200, 200], "near-miss points 40 x combo, combo caps at 5")
	check(s.score() == 123 + 800, "score accumulates near-miss points")
	s.tick(3.9)
	check(s.combo == 5, "combo survives 3.9 s")
	s.tick(0.2)
	check(s.combo == 0, "combo expires after 4 s without a close pass")
	s.register_near_miss()
	s.on_revive()
	check(s.combo == 0, "combo resets on revive")


func test_near_miss_integrity() -> void:
	print("[near-miss integrity]")
	var sensor := NearMissSensor.new()
	sensor.threshold = HANDLING.near_miss_distance
	sensor.ship_radius = HANDLING.ship_radius
	var plan := ChunkPlan.new()
	plan.index = 3
	plan.z_start = 0.0
	plan.length = 100.0
	plan.obstacles = [ObstacleSpec.pillar(Vector3(0, 0, -50), 1.0, 9.0, 0)]
	var paid := 0
	# fly past at 1.0 m clearance (x = 1 + 0.85 + 1.0)
	for pass_i in 3:
		for k in 100:
			var z := -30.0 - k * 0.5
			paid += sensor.update(Vector3(2.85, 0, z), [plan]).size()
		if pass_i == 1:
			sensor.clear_tracking()  # revive
	check(paid == 1, "one obstacle pays exactly once (repeated passes + revive)")
	sensor.reset()
	var far := 0
	for k in 100:
		far += sensor.update(Vector3(6.0, 0, -30.0 - k * 0.5), [plan]).size()
	check(far == 0, "wide pass does not pay")
	sensor.reset()
	var ring := ChunkPlan.new()
	ring.index = 4
	ring.obstacles = [
		ObstacleSpec.box_span(-12.5, -2.0, -9, 9, -50, 1.6, 0),
		ObstacleSpec.box_span(2.0, 12.5, -9, 9, -50, 1.6, 0),
		ObstacleSpec.box_span(-2.0, 2.0, 2.0, 9, -50, 1.6, 0),
		ObstacleSpec.box_span(-2.0, 2.0, -9, -2.0, -50, 1.6, 0),
	]
	var ring_paid := 0
	for k in 100:
		ring_paid += sensor.update(Vector3(0.6, 0.0, -30.0 - k * 0.5), [ring]).size()
	check(ring_paid == 1, "ring frame pieces share one near-miss id")


func test_run_session() -> void:
	print("[run state machine]")
	var rs := RunSession.new()
	check(rs.start_run(false) and rs.state == RunSession.State.COUNTDOWN, "MENU -> COUNTDOWN")
	check(rs.transition(RunSession.State.RUNNING), "COUNTDOWN -> RUNNING")
	check(rs.pause() and rs.state == RunSession.State.PAUSED, "pause")
	check(not rs.transition(RunSession.State.RESULTS), "PAUSED cannot jump to RESULTS")
	check(rs.resume() and rs.state == RunSession.State.RUNNING, "resume restores previous state")
	check(rs.crash(500), "first crash accepted")
	check(not rs.crash(900) and rs.final_score == 500, "duplicate crash callback rejected")
	check(rs.transition(RunSession.State.RESULTS), "CRASHED -> RESULTS")
	var id := rs.run_id
	check(rs.start_run(false) and rs.run_id == id + 1, "retry starts a new run_id")


func _layout_signature(d: CorridorDirector) -> String:
	var parts: PackedStringArray = []
	for p in d.plans:
		parts.append(str(p.definition.id))
		for o in p.obstacles:
			var s := o as ObstacleSpec
			parts.append("%.3f,%.3f,%.3f" % [s.center.x, s.center.y, s.center.z])
	return ",".join(parts)


func test_seed_determinism() -> void:
	print("[seeded reproduction]")
	var d := CorridorDirector.new()
	d.setup(HANDLING, DIFFICULTY)
	d.reset(424242, 0.0, 1700.0)
	var a := _layout_signature(d)
	d.reset(424242, 0.0, 1700.0)
	var b := _layout_signature(d)
	check(a == b, "same seed + generator version reproduces the layout")
	d.reset(424242, 0.0, 1700.0)
	for i in 500:
		d.seeds.stream("cosmetic").randf()
	d.clear()
	d.reset(424242, 0.0, 1700.0)
	check(_layout_signature(d) == a, "cosmetic stream use does not alter gameplay")
	d.reset(777, 0.0, 1700.0)
	check(_layout_signature(d) != a, "different seeds differ")
	d.free()


func test_reachability() -> void:
	print("[reachability: %d seeds per band]" % seeds_per_band)
	var d := CorridorDirector.new()
	d.setup(HANDLING, DIFFICULTY)
	d.active_target = 4
	d.prepared_ahead = 0
	var inflate := HANDLING.ship_radius + HANDLING.safety_margin
	var t0 := Time.get_ticks_msec()
	for band in DIFFICULTY.band_distances.size():
		var start := DIFFICULTY.band_distances[band] + 60.0
		var broken := 0
		var bad_path := 0
		var chunks := 0
		var fallbacks := 0
		for s in seeds_per_band:
			d.reset(1000 + s * 7919 + band, 0.0, start, 0)
			for p in d.plans:
				chunks += 1
				if p.fell_back:
					fallbacks += 1
				if p.safe_path.size() == 0 or p.exit_mask.count(1) == 0:
					broken += 1
				for q in p.safe_path:
					for o in p.obstacles:
						if (o as ObstacleSpec).swept_distance(q) < inflate - 0.001:
							bad_path += 1
		print("    band %d: %d chunks, %d fallbacks (%.1f%%)" % [band, chunks, fallbacks, 100.0 * fallbacks / maxf(chunks, 1)])
		check(broken == 0, "band %d: every chunk chain has a continuous reachable volume" % band)
		check(bad_path == 0, "band %d: certified route keeps ship-radius + margin clearance" % band)
	print("    (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	# A layout with no gap at all must be rejected.
	var grid := ReachGrid.new(HANDLING.bounds_half_width, HANDLING.bounds_half_height)
	var wall := [ObstacleSpec.box_span(-12.5, 12.5, -9, 9, -40, 3, 0)]
	check(not grid.propagate(grid.full(), wall, 0, -100, 50, HANDLING)["ok"], "sealed wall is rejected")
	# A visible but unreachable gap must be rejected: gap far left right after a gap far right.
	var zig := [
		ObstacleSpec.box_span(-12.5, 6.0, -9, 9, -20, 2, 0),
		ObstacleSpec.box_span(-6.0, 12.5, -9, 9, -24, 2, 1),
	]
	check(not grid.propagate(grid.full(), zig, 0, -100, 65, HANDLING)["ok"], "visible-but-unreachable gap is rejected")
	d.free()


## Kinematic bot with the real acceleration limits follows the certified
## route through generated chains; it must never touch a hazard.
func test_bot_survival() -> void:
	var n := maxi(seeds_per_band / 4, 25)
	print("[bot survival: %d seeds per band]" % n)
	var d := CorridorDirector.new()
	d.setup(HANDLING, DIFFICULTY)
	d.active_target = 6
	d.prepared_ahead = 0
	var cfg := HANDLING
	# the four difficulty bands plus a top-speed (65 m/s) case
	var starts: Array[float] = []
	for bd in DIFFICULTY.band_distances:
		starts.append(bd + 60.0)
	starts.append(HANDLING.speed_ramp_distance + 600.0)
	for band in starts.size():
		var crashes := 0
		var min_clear := INF
		var failed_seeds: Array[int] = []
		for s in n:
			var start := starts[band]
			var seed_value := 5000 + s * 104729 + band
			d.reset(seed_value, 0.0, start, 0)
			var follower := RouteFollower.new(d)
			var p0 := d.plans[0]
			var pos := Vector3(p0.safe_path[0].x, p0.safe_path[0].y, p0.z_start)
			var vel := Vector2.ZERO
			var dist := start
			var end_z := d.plans[d.plans.size() - 1].z_end() + 5.0
			var dt := 1.0 / 60.0
			# moving hazards run on their real clock from a random start time
			var clock := float(s % 13) * 0.77
			while pos.z > end_z:
				clock += dt
				var speed := d.speed_at(dist)
				var res := follower.sample(pos.z, speed)
				var desired: Vector2 = (res[0] - Vector2(pos.x, pos.y)) * follower.gain + res[1]
				desired.x = clampf(desired.x, -cfg.max_lateral_speed, cfg.max_lateral_speed)
				desired.y = clampf(desired.y, -cfg.max_vertical_speed, cfg.max_vertical_speed)
				vel.x = move_toward(vel.x, desired.x, cfg.lateral_accel * dt)
				vel.y = move_toward(vel.y, desired.y, cfg.vertical_accel * dt)
				pos += Vector3(vel.x, vel.y, -speed) * dt
				pos.x = clampf(pos.x, -cfg.bounds_half_width, cfg.bounds_half_width)
				pos.y = clampf(pos.y, -cfg.bounds_half_height, cfg.bounds_half_height)
				dist += speed * dt
				var p := d.plan_at(pos.z)
				if p == null:
					continue
				var local := pos - Vector3(0, 0, p.z_start)
				var hit := false
				for o in p.obstacles:
					(o as ObstacleSpec).animate(clock)
					var c := (o as ObstacleSpec).surface_distance(local) - cfg.ship_radius
					min_clear = minf(min_clear, c)
					if c < 0.0:
						hit = true
				if hit:
					crashes += 1
					failed_seeds.append(seed_value)
					break
		var rate := 1.0 - float(crashes) / n
		if not failed_seeds.is_empty():
			print("    band %d failing seeds (generator v%d): %s" % [band, CorridorDirector.GENERATOR_VERSION, failed_seeds])
		var label := ("band %d" % band) if band < DIFFICULTY.band_distances.size() else "top speed 65 m/s"
		check(rate >= 0.995, "%s: bot on the certified route survives %d/%d chains (>= 99.5%%)" % [label, n - crashes, n])
	d.free()


## Scenery must never enter the flight envelope (|x| < 8 + r, |y| < 4.5 + r),
## or players see "hazards" that are not collidable. Every vertex of every
## decoration mesh / multimesh instance is checked, for every world kind.
func test_decor_envelope() -> void:
	var themes: Array = load("res://game/scenes/run_root.gd").THEMES
	print("[decoration stays outside the flight envelope: %d worlds]" % themes.size())
	var mats := GameMaterials.new(themes)
	var dresser := WorldDresser.new()
	dresser.setup(themes, mats)
	var hx := HANDLING.bounds_half_width + HANDLING.ship_radius
	var hy := HANDLING.bounds_half_height + HANDLING.ship_radius
	for ti in themes.size():
		var kind: int = (themes[ti] as ThemeProfile).dresser_kind
		var bad := 0
		var worst := ""
		for trial in 25:
			var d: Node3D = dresser._make_dressing(kind)
			var rng := RandomNumberGenerator.new()
			rng.seed = 900 + trial * 31 + kind
			d.call("randomize_layout", rng, 110.0, mats.themes[ti])
			for child in d.get_children():
				if not (child as Node3D).visible:
					continue
				var xforms: Array[Transform3D] = []
				var mesh: Mesh = null
				if child is MultiMeshInstance3D:
					var mm := (child as MultiMeshInstance3D).multimesh
					mesh = mm.mesh
					var rec: Array = d.get("instance_xforms").get(mm, [])
					for t in rec:
						if t != null:
							xforms.append((child as Node3D).transform * (t as Transform3D))
				elif child is MeshInstance3D:
					mesh = (child as MeshInstance3D).mesh
					xforms.append((child as Node3D).transform)
				if mesh == null:
					continue
				var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for xf in xforms:
					for v in verts:
						var w: Vector3 = xf * v
						if absf(w.x) < hx and absf(w.y) < hy:
							bad += 1
							worst = "%s at %s" % [child.get_class(), w]
							break
			d.free()
		check(bad == 0, "%s (%d layouts): no decoration inside the envelope%s" % [(themes[ti] as ThemeProfile).display_name, 25, "" if bad == 0 else "  e.g. " + worst])
	dresser.free()


## Tilt is measured relative to the calibrated holding angle, so the same
## physical tilt must read the same whether the phone is upright or flat.
func test_tilt_math() -> void:
	print("[tilt steering]")
	var worst := 0.0
	var signs_ok := true
	for p in [0.0, 30.0, 60.0, 85.0]:
		var ref := TiltInput.simulated_gravity(p, 0.0).normalized()
		var right := TiltInput.tilt_angles(ref, TiltInput.simulated_gravity(p, 10.0).normalized())
		var left := TiltInput.tilt_angles(ref, TiltInput.simulated_gravity(p, -10.0).normalized())
		var away := TiltInput.tilt_angles(ref, TiltInput.simulated_gravity(p + 10.0, 0.0).normalized())
		worst = maxf(worst, absf(rad_to_deg(right.x) - 10.0))
		worst = maxf(worst, absf(rad_to_deg(away.y) + 10.0))
		signs_ok = signs_ok and right.x > 0.0 and left.x < 0.0 and away.y < 0.0 and absf(right.y) < 0.05 and absf(away.x) < 0.05
	check(signs_ok, "right edge down steers right, left steers left, top-away steers down (all holding angles)")
	check(worst < 1.5, "10 deg tilt reads 10 deg at 0/30/60/85 deg holding angles (worst error %.2f deg)" % worst)
	var t := TiltInput.new()
	t.sensitivity = 0.5
	t.override_gravity = TiltInput.simulated_gravity(40.0, 0.0)
	t.calibrate()
	t.override_gravity = TiltInput.simulated_gravity(40.0, 1.5)
	t._physics_process(1.0)
	var dz := t.read()
	t.override_gravity = TiltInput.simulated_gravity(40.0, 40.0)
	t._physics_process(1.0)
	var full := t.read()
	check(dz == Vector2.ZERO, "tilts inside the 2 deg dead zone are ignored")
	check(is_equal_approx(full.x, 1.0), "tilting past the max angle clamps to full deflection")
	t.free()


## Energy orbs must actually render: the chunk's orb MultiMesh is in the tree,
## visible, and has one placed instance per pickup - across pool reuse.
## Moving hazards: the certified route stays clear of the hazard at EVERY
## moment of its cycle (sampled on the real clock), hazards really move, and
## lasers really switch off.
func test_moving_hazards() -> void:
	var n := maxi(seeds_per_band / 5, 40)
	print("[moving hazards: %d layouts per module and band]" % n)
	var grid := ReachGrid.new(HANDLING.bounds_half_width, HANDLING.bounds_half_height)
	var inflate := HANDLING.ship_radius + HANDLING.safety_margin
	var defs := ModuleLibrary.definitions()
	var t0 := Time.get_ticks_msec()
	for id in [&"drift_field", &"blast_doors", &"laser_grid", &"pendulums", &"debris_gap"]:
		var def: ChunkDefinition = null
		for dd in defs:
			if dd.id == id:
				def = dd
		var certified := 0
		var hits := 0
		var min_clear := INF
		var moved_ok := true
		var movers := 0
		for band in range(maxi(def.min_band, 1), 4):
			for sd in n:
				var rng := RandomNumberGenerator.new()
				rng.seed = 4242 + sd * 131 + band * 7
				var obs := ModuleLibrary.generate(def, rng, band, DIFFICULTY.density_for(band))
				var res := grid.propagate(grid.full(), obs, 0.0, -def.length, 50.0, HANDLING)
				if not res["ok"]:
					continue
				certified += 1
				var path := grid.backtrack(res, Vector2.ZERO, obs)
				for o in obs:
					var spec := o as ObstacleSpec
					if not spec.is_moving():
						continue
					movers += 1
					# does it move / blink?
					var span := 0.0
					var on_seen := false
					var off_seen := false
					var bb := AABB()
					for k in 24:
						spec.animate(spec.period * k / 24.0)
						bb = AABB(spec.live_offset, Vector3.ZERO) if k == 0 else bb.expand(spec.live_offset)
						span = bb.size.length()
						on_seen = on_seen or spec.live_on
						off_seen = off_seen or not spec.live_on
					if spec.motion == ObstacleSpec.Motion.LASER:
						moved_ok = moved_ok and on_seen and off_seen
					else:
						moved_ok = moved_ok and span > 1.0
					# route clearance at every sampled moment
					for k in 60:
						spec.animate(spec.period * k / 60.0)
						for q in path:
							if absf(q.z - spec.center.z) > spec.half_z() + 3.0:
								continue
							var c := spec.surface_distance(q)
							min_clear = minf(min_clear, c)
							if c < HANDLING.ship_radius:
								hits += 1
					spec.reset_live()
		check(certified > n / 2 and movers > 0, "%s: %d layouts certified with %d moving hazards" % [id, certified, movers])
		check(moved_ok, "%s: every moving hazard moves > 1 m (lasers switch on and off)" % id)
		check(hits == 0 and min_clear >= inflate - 0.3, "%s: certified route never touched at any moment (min clearance %.2f m, need >= %.2f)" % [id, min_clear, inflate - 0.3])
	var las := ObstacleSpec.beam(Vector3(0, 0, -10), 12.5, 0.3, 0).laser(2.0, 0.0, 0.5)
	las.animate(1.5)
	check(not las.live_on and las.surface_distance(Vector3(0, 0, -10)) > 100.0, "a laser that is off is not a hazard")
	print("    (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))


## Flying through a portal swaps the corridor ahead for hazard-free wormhole
## chunks full of orbs, then a breather chunk; the route stays continuous.
func test_wormhole() -> void:
	print("[wormhole bonus zones]")
	var d := CorridorDirector.new()
	d.setup(HANDLING, DIFFICULTY)
	d.active_target = 12
	d.prepared_ahead = 0
	var portals := 0
	var portal_ok := true
	var seen := {}
	for sd in 20:
		d.reset(300 + sd * 17, 0.0, 400.0 + sd * 150.0, 0)
		for i in 12:
			for p in d.plans:
				var plan := p as ChunkPlan
				if plan.portal_alive and not seen.has(plan):
					seen[plan] = true
					portals += 1
					portal_ok = portal_ok and plan.definition.is_recovery and plan.obstacles.is_empty() and plan.safe_path.has(plan.portal_pos)
			d.plans.pop_front()
			d.fill(10)
	check(portals > 0 and portal_ok, "portals appear in hazard-free breather chunks, on the certified route (%d seen)" % portals)
	d.reset(77, 0.0, 1000.0, 0)
	var here := d.plans[1]
	var end_prev := here.safe_path[here.safe_path.size() - 1]
	var z_mid := here.z_start - here.length * 0.5
	var count := d.enter_bonus(z_mid)
	var bonus: Array = []
	for p in d.plans:
		if (p as ChunkPlan).bonus:
			bonus.append(p)
	var clean := true
	var orbs := 0
	for p in bonus:
		clean = clean and (p as ChunkPlan).obstacles.is_empty()
		orbs += (p as ChunkPlan).pickups.size()
	check(bonus.size() == count and count >= 2 and clean, "enter_bonus queues %d hazard-free wormhole chunks" % count)
	check(orbs >= count * 20, "wormhole is packed with orbs (%d)" % orbs)
	var first := bonus[0] as ChunkPlan
	check(Vector2(first.safe_path[0].x, first.safe_path[0].y).distance_to(Vector2(end_prev.x, end_prev.y)) < 2.5 and absf(first.z_start - here.z_end()) < 0.01, "wormhole route continues from the chunk with the portal")
	var after: ChunkPlan = d.plans[d.plans.find(bonus[bonus.size() - 1]) + 1] if d.plans.find(bonus[bonus.size() - 1]) + 1 < d.plans.size() else null
	check(after != null and after.definition.is_recovery and not after.bonus, "a breather chunk follows the wormhole")
	d.free()


## World events are planned into the corridor by distance: sector-typed,
## warned, and meteors are part of the certified layout.
func test_world_events() -> void:
	print("[world events]")
	var d := CorridorDirector.new()
	d.setup(HANDLING, DIFFICULTY)
	d.active_target = 10
	d.prepared_ahead = 0
	d.event_first = Vector2(150.0, 150.0)
	d.portals_enabled = false
	var inflate := HANDLING.ship_radius + HANDLING.safety_margin
	for theme in DIFFICULTY.theme_count:
		var start := theme * DIFFICULTY.theme_length + 200.0
		d.reset(900 + theme, 0.0, start, 0)
		var ev_chunks := 0
		var meteors := 0
		var bad := 0
		for p in d.plans:
			var plan := p as ChunkPlan
			if plan.event < 0:
				continue
			ev_chunks += 1
			for o in plan.obstacles:
				if (o as ObstacleSpec).hot:
					meteors += 1
			for q in plan.safe_path:
				for o in plan.obstacles:
					if (o as ObstacleSpec).swept_distance(q) < inflate - 0.001:
						bad += 1
		var want := WorldEvents.type_for(theme)
		var typed := true
		for p in d.plans:
			if (p as ChunkPlan).event >= 0:
				typed = typed and (p as ChunkPlan).event == want
		var ok := ev_chunks >= 4 and typed and bad == 0
		if want == WorldEvents.Type.METEORS:
			ok = ok and meteors > 0
		check(ok, "sector %d: %s covers %d chunks%s, route certified" % [theme + 1, WorldEvents.name_for(theme), ev_chunks, (", %d meteors" % meteors) if want == WorldEvents.Type.METEORS else ""])
	d.free()


func test_orbs_visible() -> void:
	print("[energy orbs are visible]")
	var themes: Array = load("res://game/scenes/run_root.gd").THEMES
	var mats := GameMaterials.new(themes)
	var holder := Node3D.new()
	root.add_child(holder)
	var dresser := WorldDresser.new()
	holder.add_child(dresser)
	dresser.setup(themes, mats)
	var d := CorridorDirector.new()
	holder.add_child(d)
	d.setup(HANDLING, DIFFICULTY, dresser)
	var bad := 0
	var checked := 0
	for round_i in 3:  # spawn, despawn and reuse pooled orb meshes
		d.reset(70 + round_i, 0.0, 0.0, 2)
		for p in d.plans:
			var plan := p as ChunkPlan
			if plan.root == null or plan.pickups.is_empty():
				continue
			checked += 1
			var omi := plan.orb_mm
			if omi == null or not omi.is_visible_in_tree() or omi.multimesh.visible_instance_count != plan.pickups.size():
				bad += 1
	check(checked > 0 and bad == 0, "every spawned chunk with pickups shows its orbs (%d chunks checked over 3 reuse rounds, %d bad)" % [checked, bad])
	holder.free()


func test_pool_cycling() -> void:
	print("[pool cycling]")
	var parent := Node3D.new()
	var pool := NodePool.new(parent)
	pool.register(&"obs", func() -> Node: return Node3D.new(), 8)
	var held: Array = []
	for i in 1000:
		held.append(pool.acquire(&"obs"))
		if held.size() >= 8:
			for n in held:
				pool.release(n)
			held.clear()
	for n in held:
		pool.release(n)
	check(pool.created_count == 8, "1000 acquire/release cycles stay within fixed capacity (created %d)" % pool.created_count)
	check(pool.active_count == 0, "no leaked active nodes")
	var n2 := pool.acquire(&"obs")
	pool.release(n2)
	pool.release(n2)
	check(pool.free_count(&"obs") == 8, "double release is ignored")
	# plain Node3D (no on_acquire hook) parked hidden must come back visible
	var n3 := pool.acquire(&"obs") as Node3D
	check(n3.visible, "re-acquired plain node is visible again (no on_acquire hook)")
	pool.release(n3)
	check(not n3.visible, "released plain node is hidden")
	parent.free()


func test_save_store() -> void:
	print("[save migration / recovery / ledger]")
	var dir := "user://test_saves"
	DirAccess.make_dir_recursive_absolute(dir)
	var store := SaveStore.new()
	store.path = dir + "/save.json"
	for f in [store.path, store.path + ".bak", store.path + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	store.load_save()
	check(store.last_load_status == "fresh", "fresh install")
	var v1 := {"schema_version": 1, "coins": 77, "best_score": 1200, "reduced_motion": true}
	var m := SaveStore.migrate(v1)
	check(m["credits"] == 77 and m["schema_version"] == SaveStore.SCHEMA_VERSION and m["settings"]["reduced_motion"] == true, "v1 save migrates (coins -> credits, settings)")
	store.data = SaveStore.migrate(v1)
	check(store.commit(), "atomic commit")
	store.data["credits"] = 99
	store.commit()  # primary=99, backup=77
	var f := FileAccess.open(store.path, FileAccess.WRITE)
	f.store_string("{\"schema_version\": 2, \"credits\": 9")  # truncated
	f.close()
	store.load_save()
	check(store.last_load_status == "recovered_backup" and store.data["credits"] == 77, "truncated primary recovers last-good backup")
	var f2 := FileAccess.open(store.path, FileAccess.WRITE)
	f2.store_string("garbage")
	f2.close()
	DirAccess.remove_absolute(store.path + ".bak")
	store.load_save()
	check(store.last_load_status == "reset_corrupt" and store.data["credits"] == 0, "corrupt save without backup resets with status")
	var before := int(store.data["credits"])
	var first := store.grant_reward("run:1:1", 25)
	var second := store.grant_reward("run:1:1", 25)
	check(first and not second and store.data["credits"] == before + 25, "same reward event applied twice credits once")
	for f2n in [store.path, store.path + ".bak", store.path + ".tmp"]:
		if FileAccess.file_exists(f2n):
			DirAccess.remove_absolute(f2n)
	DirAccess.remove_absolute(dir)
	store.free()


func test_swept_collision() -> void:
	print("[swept collision]")
	var harness := SweepHarness.new()
	harness.cfg = HANDLING
	root.add_child(harness)
	await harness.done
	check(harness.hits == harness.trials, "65 m/s at 30 FPS steps hits a 0.5 m obstacle in %d/%d passes" % [harness.hits, harness.trials])
	harness.queue_free()


class SweepHarness:
	extends Node3D
	signal done
	var cfg: HandlingConfig
	var trials: int = 100
	var hits: int = 0
	var _trial: int = -1
	var _ship: FlightController
	var _wall: StaticBody3D
	var _hit: bool = false
	var _steps: int = 0

	func _ready() -> void:
		_ship = FlightController.new()
		add_child(_ship)
		_ship.setup(cfg, null)
		_ship.steering_enabled = false
		_ship.crashed.connect(func(_c: Object) -> void: _hit = true)
		_wall = StaticBody3D.new()
		_wall.collision_layer = 2
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.0, 3.0, 0.5)
		cs.shape = box
		_wall.add_child(cs)
		add_child(_wall)
		_next()

	func _next() -> void:
		_trial += 1
		if _trial >= trials:
			done.emit()
			set_physics_process(false)
			return
		_hit = false
		_steps = 0
		# vary phase so the obstacle lands at every offset between frames
		var phase := float(_trial) / trials * (65.0 / 30.0)
		_wall.position = Vector3(0, 0, -20.0 - phase)
		_ship.reset_to(Vector3(0, 0, 0))
		_ship.target = Vector2.ZERO
		_ship.forward_speed = 65.0

	func _physics_process(_delta: float) -> void:
		if _trial < 0 or _trial >= trials:
			return
		_ship.step(1.0 / 30.0)
		_steps += 1
		if _hit or _steps > 30:
			if _hit:
				hits += 1
			_next()
