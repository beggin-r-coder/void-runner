extends Node3D
## AppRoot + RunRoot for Void Runner.
## Owns the run state machine, controller, director, camera, scoring, FX and
## local pools. Platform/session services live in DashCore autoloads (Save,
## Sfx). Flow: MENU -> TUTORIAL | COUNTDOWN -> RUNNING -> CRASHED -> RESULTS
## -> MENU / RETRY. PAUSED remembers the previous state.

const HANDLING: HandlingConfig = preload("res://game/data/handling_default.tres")
const DIFFICULTY: DifficultyProfile = preload("res://game/data/difficulty_default.tres")
## Sector order (cycles): canyon -> asteroids -> ice -> ruins -> volcano -> reef
const THEMES: Array[ThemeProfile] = [
	preload("res://game/data/themes/crimson_reach.tres"),
	preload("res://game/data/themes/shattered_belt.tres"),
	preload("res://game/data/themes/frozen_expanse.tres"),
	preload("res://game/data/themes/silent_spires.tres"),
	preload("res://game/data/themes/molten_core.tres"),
	preload("res://game/data/themes/lumina_reef.tres"),
]
const SKY_SHADER := preload("res://game/art/shaders/sky.gdshader")
const POST_SHADER := preload("res://game/art/shaders/post.gdshader")
const ORIGIN_SHIFT_AT := 2000.0
const SKY_PARAMS := ["sky_top", "sky_horizon", "sky_bottom", "horizon_glow", "star_strength", "nebula_strength", "nebula_a", "nebula_b", "planet_dir", "planet_radius", "planet_color", "planet_atmo", "planet_strength", "ring_strength", "ring_color", "mega_strength", "mega_color", "sun_color", "aurora_strength", "aurora_a", "aurora_b"]

signal run_started(run_id: int)
signal hazard_passed(run_id: int, uid: int, points: int)
signal run_ended(run_id: int, score: int, reason: String)
signal reward_earned(run_id: int, credits: int)

var cfg: HandlingConfig
var session: RunSession = RunSession.new()
var score: ScoreService
var sensor: NearMissSensor = NearMissSensor.new()
var input: InputRouter
var tilt: TiltInput
var governor: PerfGovernor
var powerups: Powerups = Powerups.new()
## Revive ("save me"): credits, cost doubles each use within a run.
var revive_enabled: bool = true
var revive_base_cost: int = 150
var revive_timeout: float = 5.0
var revives_per_run: int = 2
var _revive_count: int = 0
var _ad_revives: int = 0
var _last_credits: int = 0
var _doubled: bool = false
var _inter_checked: bool = true
var _revive_t: float = 0.0
var _protect_t: float = 0.0
var _shield_bubble: MeshInstance3D
## Moving hazards, wormhole bonus zones and world events
var event_fx: EventFX
var hazard_time: float = 0.0
var wormholes_entered: int = 0
var events_completed: int = 0
var _in_bonus: bool = false
var _bonus_orbs0: int = 0
var _wh_w: float = 0.0          ## wormhole atmosphere weight
var _ev_type: int = -1          ## WorldEvents.Type being shown (also while fading)
var _ev_theme: int = 0
var _ev_id: int = -1            ## event the ship is inside (-1 none)
var _ev_warned: int = -1
var _ev_w: float = 0.0          ## event atmosphere weight
var _ev_warn_t: float = 0.0
var _base_env: Dictionary = {}
var _overlay_on: bool = false
var mats: GameMaterials
var world: Node3D
var dresser: WorldDresser
var director: CorridorDirector
var ship: FlightController
var ship_parts: Dictionary
var cam: ChaseCamera
var fx: SpeedFX
var burst: BurstFX
var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var ui: GameUI
var post_rect: ColorRect
var post_mat: ShaderMaterial

var reduced_motion: bool = false
var haptics: bool = true
var high_quality: bool = true
var current_theme: int = -1
var _theme_from: ThemeProfile
var _theme_to: ThemeProfile
var _theme_t: float = 1.0
var _countdown_t: float = 0.0
var _countdown_step: int = 0
var _crash_real_t: float = 0.0
var _crash_reason: String = ""
var _hitstop_until: int = 0
var _ts_goal: float = 1.0   ## eased time-scale factor (hit-stop, crash slow-mo)
var _run_seed: int = 0
var _tutorial_t: float = 0.0
var _flash: float = 0.0
var _flash_color: Color = Color.WHITE

# Hooks for the dev harness (game/dev/dev_harness.gd). Defaults = normal play.
var time_base: float = 1.0           ## global time scale (autotest fast-forward)
var autopilot_runs: bool = false     ## runs are flown by the RouteFollower
var invulnerable_runs: bool = false  ## runs ignore collisions (screenshot tours)
var force_seed: int = -1             ## >= 0: deterministic run seeds
var allow_tutorial: bool = true
var pause_on_focus_loss: bool = true
var crash_delay: float = 1.1         ## real seconds of crash slow-mo before results
var distance_cap: float = INF        ## end the run (as survived) at this distance
var survived_cap: bool = false
var dev: Node


func _ready() -> void:
	cfg = HANDLING.duplicate() as HandlingConfig
	score = ScoreService.new(cfg)
	sensor.threshold = cfg.near_miss_distance
	sensor.ship_radius = cfg.ship_radius
	input = InputRouter.new()
	input.name = "InputRouter"
	add_child(input)
	governor = PerfGovernor.new()
	governor.name = "PerfGovernor"
	add_child(governor)
	tilt = TiltInput.new()
	tilt.name = "TiltInput"
	add_child(tilt)
	mats = GameMaterials.new(THEMES)
	_build_environment()

	world = Node3D.new()
	world.name = "World"
	add_child(world)
	dresser = WorldDresser.new()
	dresser.name = "Dresser"
	world.add_child(dresser)
	dresser.setup(THEMES, mats)
	director = CorridorDirector.new()
	director.name = "CorridorDirector"
	world.add_child(director)
	director.setup(cfg, DIFFICULTY, dresser)
	# 6 spawned chunks (~600 m) comfortably exceed the 2 s preview at 65 m/s;
	# the far ones were hidden in fog anyway (saves ~25% draws).
	director.active_target = 6
	_follower = RouteFollower.new(director)

	ship = FlightController.new()
	ship.name = "Ship"
	world.add_child(ship)
	ship.setup(cfg, input)
	ship.tilt = tilt
	ship.crashed.connect(_on_crash)
	ship.rolled.connect(_on_rolled)
	cam = ChaseCamera.new()
	cam.name = "ChaseCamera"
	world.add_child(cam)
	cam.current = true
	fx = SpeedFX.new()
	fx.name = "SpeedFX"
	world.add_child(fx)
	fx.setup(cam, mats)
	_build_ship(str(Save.data["livery"]))
	burst = BurstFX.new()
	world.add_child(burst)
	burst.setup(mats)
	event_fx = EventFX.new()
	event_fx.name = "EventFX"
	world.add_child(event_fx)
	event_fx.setup(cam, ship, mats)
	cam.setup(ship, cfg)

	_build_ui()
	_apply_settings()
	session.state_changed.connect(_on_state_changed)
	_warm_shaders()
	dev = preload("res://game/dev/dev_harness.gd").new()
	dev.name = "DevHarness"
	add_child(dev)
	dev.setup(self)  # parses command-line flags; may adjust hooks above
	_apply_settings()
	_enter_menu()


# --- construction ---------------------------------------------------------------

## Draws every world's materials once (tiny, in front of the camera, for a few
## frames) so mobile GPU drivers compile their pipelines now, behind the menu,
## instead of hitching when a new world appears mid-run.
func _warm_shaders() -> void:
	var holder := Node3D.new()
	holder.name = "ShaderWarmup"
	cam.add_child(holder)
	var box := BoxMesh.new()
	box.size = Vector3(0.02, 0.02, 0.02)
	var i := 0
	for m in mats.all_materials():
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = m
		mi.position = Vector3(-0.3 + (i % 12) * 0.05, -0.2 + (i / 12) * 0.05, -1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mi)
		i += 1
	# a few multimesh / particle variants also get their own pipelines
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = 1
	for m in [mats.themes[0]["deco_rock"], mats.themes[0]["crystal"]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.position = Vector3(0.3, 0.2, -1.0)
		holder.add_child(mmi)
	get_tree().create_timer(0.35).timeout.connect(holder.queue_free)


func _build_environment() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.light_angular_distance = 0.5
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	# spread reflection-probe updates over frames (theme blends change the sky)
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(3, 0.6)
	env.set_glow_level(4, 0.4)
	env.fog_enabled = true
	env.fog_sky_affect = 0.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.18
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _build_ship(livery: String) -> void:
	ship_parts = ShipBuilder.build(livery, mats)
	ship.set_visual(ship_parts["root"])
	fx.attach_ship(ship_parts, mats, world)


func _build_ui() -> void:
	var post_layer := CanvasLayer.new()
	post_layer.layer = 0
	add_child(post_layer)
	post_rect = ColorRect.new()
	post_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = POST_SHADER
	post_rect.material = post_mat
	post_layer.add_child(post_rect)
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)
	ui = GameUI.new()
	ui_layer.add_child(ui)
	ui.launch_pressed.connect(_start_run)
	ui.retry_pressed.connect(func() -> void: _leave_results(_start_run))
	ui.menu_pressed.connect(func() -> void: _leave_results(_go_menu))
	ui.revive_ad_pressed.connect(_revive_with_ad)
	ui.double_ad_pressed.connect(_double_with_ad)
	ui.privacy_pressed.connect(func() -> void:
		if Ads.privacy_options_required():
			Ads.show_privacy_options()  # change ad consent (UMP form)
		elif AdsConfig.PRIVACY_POLICY_URL != "":
			OS.shell_open(AdsConfig.PRIVACY_POLICY_URL))
	Ads.rewarded_finished.connect(_on_rewarded_finished)
	ui.pause_pressed.connect(_pause)
	ui.resume_pressed.connect(_resume)
	ui.setting_changed.connect(_on_setting_changed)
	ui.livery_selected.connect(_on_livery_selected)
	ui.roll_pressed.connect(_try_roll)
	ui.recalibrate_pressed.connect(_recalibrate_tilt)
	ui.revive_pressed.connect(_accept_revive)
	ui.revive_declined.connect(_decline_revive)
	ui.hangar_toggled.connect(func(open: bool) -> void: cam.framing_target = 1.0 if open else 0.0)


# --- settings ---------------------------------------------------------------------

func _apply_settings() -> void:
	var s: Dictionary = Save.data["settings"]
	reduced_motion = bool(s["reduced_motion"])
	haptics = bool(s["haptics"])
	high_quality = str(s["quality"]) == "high"
	cam.reduced_motion = reduced_motion
	ship.invert_y = bool(s["invert_y"])
	tilt.enabled = bool(s["tilt"])
	tilt.sensitivity = float(s["tilt_sensitivity"])
	Sfx.volume = float(s["sfx_volume"])
	post_rect.visible = high_quality
	sun.shadow_enabled = high_quality
	fx.quality_high = high_quality
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if high_quality else Viewport.MSAA_DISABLED
	governor.configure(high_quality)  # render scale / FSR / dynamic resolution
	env.glow_bloom = 0.05 if high_quality else 0.02


func _on_setting_changed(key: String, value: Variant) -> void:
	if key == "high_quality":
		Save.set_setting("quality", "high" if value else "low")
	else:
		Save.set_setting(key, value)
	_apply_settings()


func _on_livery_selected(id: String) -> void:
	if id.begins_with("preview:"):
		id = id.substr(8)
	_build_ship(id)
	if session.state == RunSession.State.MENU:
		ship.visual.visible = true


# --- themes -----------------------------------------------------------------------

func _set_theme_immediate(index: int) -> void:
	current_theme = index
	_theme_from = THEMES[index]
	_theme_to = THEMES[index]
	_theme_t = 1.0
	_apply_theme(THEMES[index])


func _begin_theme(index: int) -> void:
	if index == current_theme:
		return
	var snapshot := ThemeProfile.blend(_theme_from, _theme_to, _ease_theme(_theme_t))
	current_theme = index
	_theme_from = snapshot
	_theme_to = THEMES[index]
	_theme_t = 0.0
	ui.banner("SECTOR %d  -  %s" % [index + 1, THEMES[index].display_name])
	# warp pulse into the new world
	fx.warp_pulse()
	ui.flash(THEMES[index].accent, 0.22)
	Sfx.play("whoosh", 0.7, -2.0)


func _ease_theme(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _apply_theme(p: ThemeProfile) -> void:
	for n in SKY_PARAMS:
		sky_mat.set_shader_parameter(n, p.get(n))
	sun.light_color = p.sun_color
	sun.light_energy = p.sun_energy
	sun.basis = Basis.looking_at(p.sun_dir.normalized(), Vector3.UP)
	env.ambient_light_color = p.ambient_color
	env.ambient_light_energy = p.ambient_energy
	env.fog_light_color = p.fog_color
	env.fog_density = p.fog_density
	env.fog_height = p.fog_height
	env.fog_height_density = p.fog_height_density
	env.fog_sun_scatter = p.fog_sun_scatter
	env.glow_intensity = p.glow_intensity
	env.tonemap_exposure = p.exposure
	fx.set_theme_color(p.speedline_color)
	fx.set_weather(p.weather)
	_base_env = {"sun": p.sun_energy, "amb": p.ambient_energy, "amb_col": p.ambient_color, "fog_col": p.fog_color, "fog_d": p.fog_density, "glow": p.glow_intensity, "exp": p.exposure}
	_apply_overlays()


## Event / wormhole atmosphere on top of the current theme values.
func _apply_overlays() -> void:
	if _base_env.is_empty():
		return
	var sun_e: float = _base_env["sun"]
	var amb: float = _base_env["amb"]
	var amb_col: Color = _base_env["amb_col"]
	var fog_col: Color = _base_env["fog_col"]
	var fog_d: float = _base_env["fog_d"]
	var glow: float = _base_env["glow"]
	var ex: float = _base_env["exp"]
	var bg := 1.0
	var head := 0.0
	var w := _ev_w
	match _ev_type:
		WorldEvents.Type.FLARE:
			# glare waves roll in every ~2.4 s
			var p := pow(0.5 + 0.5 * sin(hazard_time * TAU / 2.4), 6.0)
			# (kept moderate: hazards must stay readable at the peak)
			sun_e *= 1.0 + w * (0.5 + 1.1 * p)
			ex *= 1.0 + w * (0.05 + 0.18 * p)
			glow *= 1.0 + w * 0.35
			fog_col = fog_col.lerp(Color(1.0, 0.82, 0.55), w * (0.15 + 0.2 * p))
			if w > 0.01 and high_quality:
				_flash = maxf(_flash, w * p * 0.1)
				_flash_color = Color(1.0, 0.85, 0.6)
		WorldEvents.Type.BLACKOUT:
			var k := 1.0 - w * 0.88
			if _ev_warn_t > 0.0 and fmod(hazard_time * 7.3, 1.0) < 0.2:
				k *= 0.3  # the lights stutter before they die
			sun_e *= k * k
			amb *= maxf(k, 0.16)
			bg = k
			fog_col = fog_col.darkened(w * 0.8)
			# emergency strobes
			amb_col = amb_col.lerp(Color(1.0, 0.15, 0.1), w * 0.55 * pow(0.5 + 0.5 * sin(hazard_time * TAU / 1.6), 8.0))
			head = w
		WorldEvents.Type.METEORS:
			fog_col = fog_col.lerp(Color(1.0, 0.45, 0.2), w * 0.22)
	if _wh_w > 0.001:
		fog_col = fog_col.lerp(Color(0.18, 0.05, 0.45), _wh_w)
		fog_d = lerpf(fog_d, 0.008, _wh_w)
		ex *= 1.0 - 0.2 * _wh_w
		sun_e *= 1.0 - 0.7 * _wh_w
		amb_col = amb_col.lerp(Color(0.6, 0.45, 1.0), _wh_w * 0.6)
		head *= 1.0 - _wh_w
	sun.light_energy = sun_e
	env.ambient_light_energy = amb
	env.ambient_light_color = amb_col
	env.fog_light_color = fog_col
	env.fog_density = fog_d
	env.glow_intensity = glow
	env.tonemap_exposure = ex
	env.background_energy_multiplier = bg
	event_fx.set_headlight(head)


## Wormhole + world-event bookkeeping, once per physics frame.
func _update_zones(delta: float) -> void:
	var live := session.is_live()
	var plan := director.plan_at(ship.position.z)
	var in_bonus := live and plan != null and plan.bonus
	if in_bonus != _in_bonus:
		_in_bonus = in_bonus
		if not in_bonus and live:
			ui.banner("WORMHOLE EXIT  -  +%d ORBS" % (score.orbs - _bonus_orbs0), GameUI.CYAN)
			fx.warp_pulse()
			ui.flash(Color(0.85, 0.9, 1.0), 0.25)
			Sfx.play("whoosh", 0.8, -2.0)
	_wh_w = move_toward(_wh_w, 1.0 if in_bonus else 0.0, delta * 2.5)
	fx.weather.visible = _wh_w < 0.5
	# world events
	var eid := plan.event_id if live and plan != null else -1
	if _ev_id >= 0 and eid != _ev_id:
		if live:
			score.bonus_points += WorldEvents.REWARD
			events_completed += 1
			ui.popup("SURVIVED THE %s  +%d" % [WorldEvents.name_for(_ev_theme), WorldEvents.REWARD], GameUI.GOLD)
			Sfx.play("chime", 0.8)
		_ev_id = -1
	if eid >= 0 and eid != _ev_id:
		_ev_id = eid
		_ev_type = plan.event
		_ev_theme = plan.theme
		_ev_warn_t = 0.0
		if _ev_warned != eid:
			_ev_warned = eid
			ui.banner("WARNING  -  " + WorldEvents.name_for(_ev_theme), Color(1.0, 0.35, 0.25))
	if live and _ev_id < 0:
		for p in director.plans:
			var pp := p as ChunkPlan
			if pp.event_id >= 0 and pp.event_id != _ev_warned and pp.z_start < ship.position.z and ship.position.z - pp.z_start < WorldEvents.WARN_AHEAD:
				_ev_warned = pp.event_id
				_ev_type = pp.event
				_ev_theme = pp.theme
				_ev_warn_t = (ship.position.z - pp.z_start) / maxf(ship.forward_speed, 1.0)
				ui.banner("WARNING  -  " + WorldEvents.name_for(_ev_theme), Color(1.0, 0.35, 0.25))
				Sfx.play("beep", 0.7)
				break
	_ev_warn_t = maxf(_ev_warn_t - delta, 0.0)
	_ev_w = move_toward(_ev_w, 1.0 if _ev_id >= 0 else 0.0, delta / 1.5)
	var hot := Color(1.0, 0.35, 0.1) if _ev_theme == 4 else Color(1.0, 0.6, 0.25)
	event_fx.set_meteors(_ev_w > 0.05 and _ev_type == WorldEvents.Type.METEORS, hot)
	if _ev_type == WorldEvents.Type.METEORS and _ev_w > 0.5 and not reduced_motion and fmod(hazard_time, 2.3) < delta:
		cam.add_shake(0.18)  # distant impacts
	if _ev_w > 0.0 or _wh_w > 0.0 or _ev_warn_t > 0.0:
		_apply_overlays()
		_overlay_on = true
	elif _overlay_on:
		_overlay_on = false
		_apply_overlays()


func _clear_zones() -> void:
	_in_bonus = false
	_wh_w = 0.0
	_ev_id = -1
	_ev_warned = -1
	_ev_w = 0.0
	_ev_warn_t = 0.0
	if event_fx:
		event_fx.set_meteors(false)
	if fx.weather:
		fx.weather.visible = true


func _update_theme(delta: float) -> void:
	var plan := director.plan_at(ship.position.z)
	if plan and plan.theme != current_theme:
		_begin_theme(plan.theme)
	if _theme_t < 1.0:
		_theme_t = minf(_theme_t + delta / 2.5, 1.0)
		_apply_theme(ThemeProfile.blend(_theme_from, _theme_to, _ease_theme(_theme_t)))


# --- flow ---------------------------------------------------------------------------

func _reset_world(seed_value: int, start_distance: float = 0.0, opening: int = 2) -> void:
	_run_seed = seed_value
	_ts_goal = 1.0
	Engine.time_scale = time_base
	ship.reset_to(Vector3.ZERO)
	ship.distance_travelled = start_distance
	ship.forward_speed = cfg.attract_speed
	director.reset(seed_value, 0.0, start_distance, opening)
	score.reset()
	score.distance = start_distance
	powerups.reset()
	hazard_time = 0.0
	_clear_zones()
	_revive_count = 0
	_ad_revives = 0
	_protect_t = 0.0
	if _shield_bubble:
		_shield_bubble.visible = false
	sensor.reset()
	fx.clear_trails()
	fx.set_ship_visible(true)
	cam.snap()
	_set_theme_immediate(DIFFICULTY.theme_for(start_distance))
	world.reset_physics_interpolation()


var _follower: RouteFollower


func _enter_menu() -> void:
	get_tree().paused = false
	_reset_world(_next_seed())
	ship.follower = _follower
	ship.invulnerable = true
	input.reset()
	ui.show_screen("menu")
	Sfx.set_ambient(true)
	ui.set_menu_stats(int(Save.data["best_score"]), int(Save.data["credits"]))


func _go_menu() -> void:
	if session.state == RunSession.State.PAUSED or session.state == RunSession.State.RESULTS:
		session.transition(RunSession.State.MENU)
	_enter_menu()


func _start_run() -> void:
	if session.state == RunSession.State.PAUSED:
		session.transition(RunSession.State.MENU)
	if session.state == RunSession.State.RESULTS:
		session.transition(RunSession.State.MENU)
	get_tree().paused = false
	var tutorial := not bool(Save.data["tutorial_done"]) and allow_tutorial
	# first run: a longer safe opening teaches steering before any hazard
	_reset_world(_next_seed(), 0.0, 4 if tutorial else 2)
	if not session.start_run(tutorial):
		return
	ship.follower = _follower if autopilot_runs else null
	ship.invulnerable = invulnerable_runs
	ship.forward_speed = cfg.countdown_speed
	survived_cap = false
	input.reset()
	input.touched_this_run = false
	if tilt.enabled:
		tilt.calibrate()
	ui.show_screen("hud")
	ui.show_hint(tutorial)
	_tutorial_t = 0.0
	_countdown_t = 0.0
	_countdown_step = 0
	if tutorial:
		ui.banner("SECTOR 1  -  %s" % THEMES[0].display_name)
	run_started.emit(session.run_id)


func _pause() -> void:
	if session.pause():
		get_tree().paused = true
		input.reset()
		Sfx.set_flight(0.0, false)
		ui.show_screen("pause")


func _resume() -> void:
	if session.resume():
		get_tree().paused = false
		input.reset()
		ui.show_screen("hud")


func _on_state_changed(_prev: int, cur: int) -> void:
	Sfx.set_ambient(cur in [RunSession.State.MENU, RunSession.State.RESULTS, RunSession.State.PAUSED])


func _next_seed() -> int:
	if force_seed >= 0:
		return force_seed + session.run_id
	return SeedService.fresh_seed()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			if session.state in [RunSession.State.RUNNING, RunSession.State.COUNTDOWN, RunSession.State.TUTORIAL] and pause_on_focus_loss:
				_pause()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			if input:
				input.reset()


func _unhandled_input(event: InputEvent) -> void:
	# (pause / resume toggling lives in GameUI, which keeps processing while paused)
	if event.is_action_pressed("roll_left"):
		_try_roll(-1)
	elif event.is_action_pressed("roll_right"):
		_try_roll(1)
	elif event.is_action_pressed("launch"):
		if session.state == RunSession.State.MENU:
			_start_run()
		elif session.state == RunSession.State.RESULTS:
			_leave_results(_start_run)


# --- per-frame gameplay ---------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var st := session.state
	match st:
		RunSession.State.MENU:
			ship.forward_speed = cfg.attract_speed
			ship.step(delta)
		RunSession.State.COUNTDOWN:
			_countdown(delta)
			ship.step(delta)
		RunSession.State.TUTORIAL, RunSession.State.RUNNING:
			_run_step(delta)
		RunSession.State.CRASHED:
			_crash_step(delta)
		RunSession.State.REVIVE_PENDING:
			_revive_pending_step(delta)
		_:
			pass

	if ship.position.z < -ORIGIN_SHIFT_AT:
		_shift_origin(-ship.position.z)
	director.update_for_ship(ship.position.z, 1)
	hazard_time += delta
	dresser.animate(director.plans, hazard_time)
	_update_zones(delta)
	_update_theme(delta)
	if ship.alive:
		fx.sample_trails()
	var speed_t := cfg.speed_t(ship.forward_speed)
	cam.update_camera(delta, speed_t)
	var flying := ship.alive
	var roll_z: float = ship.visual.rotation.z if ship.visual else 0.0
	fx.update_fx(speed_t, flying, delta, ship.lateral_vel.x / cfg.max_lateral_speed, absf(roll_z), ship.lateral_vel, roll_z)
	ui.set_roll_ready(ship.roll_ready())
	ui.tilt_available = tilt.available()
	if high_quality:
		var warp_post: float = fx.warp_level * fx.warp_level * (0.4 if reduced_motion else 1.2)
		post_mat.set_shader_parameter("intensity", (speed_t * (0.35 if reduced_motion else 1.0) + warp_post) if flying else 0.0)
		_flash = move_toward(_flash, 0.0, delta * 3.0)
		post_mat.set_shader_parameter("flash", _flash)
		post_mat.set_shader_parameter("flash_color", _flash_color)
	Sfx.set_flight(speed_t, flying and st != RunSession.State.PAUSED)
	# ease time scale toward its goal (real-time rate) - no lurching
	if Time.get_ticks_msec() > _hitstop_until and st != RunSession.State.CRASHED:
		_ts_goal = 1.0
	var real_dt := delta / maxf(Engine.time_scale, 0.001) * time_base
	var cur := Engine.time_scale / maxf(time_base, 0.001)
	cur = lerpf(cur, _ts_goal, 1.0 - exp(-(14.0 if _ts_goal < cur else 7.0) * real_dt))
	Engine.time_scale = time_base * cur


func _countdown(delta: float) -> void:
	_countdown_t += delta
	var step := int(_countdown_t / 0.5)
	if step != _countdown_step or _countdown_t == delta:
		_countdown_step = step
		if step < 3:
			ui.set_countdown(str(3 - step))
			Sfx.play("beep")
		else:
			ui.set_countdown("GO")
			fx.surge(0.6)
			Sfx.play("go")
			session.transition(RunSession.State.RUNNING)


func _run_step(delta: float) -> void:
	var target_speed := director.speed_at(ship.distance_travelled)
	if session.state == RunSession.State.TUTORIAL:
		target_speed = cfg.base_speed
		_tutorial_t += delta
		var steered_once := input.touched_this_run or (tilt.enabled and tilt.available() and tilt.read().length() > 0.3)
		if steered_once:
			input.touched_this_run = true
			ui.show_hint(false)
		if input.touched_this_run and _tutorial_t > 4.0:
			session.transition(RunSession.State.RUNNING)
	if powerups.is_active(Powerups.Type.TIME_WARP):
		target_speed *= 0.7
	if _in_bonus:
		target_speed *= director.bonus_speed_factor
	ship.forward_speed = move_toward(ship.forward_speed, target_speed, delta * 20.0)
	var d0 := ship.distance_travelled
	if not ship.step(delta):
		return
	score.multiplier = 2 if powerups.is_active(Powerups.Type.DOUBLE) else 1
	score.add_distance(ship.distance_travelled - d0)
	score.distance = ship.distance_travelled
	score.tick(delta)
	powerups.tick(delta)
	_update_protection(delta)
	if score.distance >= distance_cap:
		survived_cap = true
		ship.alive = false
		_on_crash(null)
		return
	for ev in sensor.update(ship.position, director.plans):
		_on_near_miss(ev)
	_collect_pickups()
	ui.set_hud(score.score(), score.distance, ship.forward_speed, score.combo, score.combo_timer / cfg.combo_timeout, cfg.speed_t(ship.forward_speed))
	ui.set_powerups(powerups.fractions())


func _recalibrate_tilt() -> void:
	tilt.calibrate()
	ui.popup("TILT CENTERED", GameUI.CYAN)
	Sfx.play("chime")


func _try_roll(dir: int) -> void:
	if session.is_live():
		ship.roll(dir)


func _on_rolled(dir: int) -> void:
	fx.surge(0.7)
	Sfx.play("whoosh", 1.35, -1.0)
	cam.add_kick(4.0)
	cam.add_shake(0.12)
	_vibrate(12)


func _on_near_miss(ev: Dictionary) -> void:
	var pts := score.register_near_miss()
	hazard_passed.emit(session.run_id, int(ev["uid"]), pts)
	var color := GameUI.CYAN.lerp(GameUI.PINK, float(score.combo - 1) / maxf(cfg.combo_max - 1, 1))
	var label := "NEAR MISS" if score.combo < 3 else ("RAZOR!" if score.combo < cfg.combo_max else "INSANE!")
	if ship.rolling:
		label = "ROLL DODGE!"
		color = GameUI.GOLD
	ui.popup("%s  +%d" % [label, pts], color)
	burst.near_miss(ev["point"], color)
	fx.surge(0.3 + 0.06 * score.combo)
	cam.add_kick(5.0 + score.combo)
	cam.add_shake(0.25)
	_flash = 0.12
	_flash_color = color
	Sfx.play("whoosh", 0.9 + 0.08 * score.combo)
	_vibrate(18)
	if not reduced_motion:
		_ts_goal = 0.82
		_hitstop_until = Time.get_ticks_msec() + 110


func _collect_pickups() -> void:
	var sp := ship.global_position
	var magnet := powerups.is_active(Powerups.Type.MAGNET)
	var reach2 := 4.0
	for p in director.plans:
		var plan := p as ChunkPlan
		if plan.root == null or sp.z > plan.z_start + 12.0 or sp.z < plan.z_end() - 12.0:
			continue
		for i in plan.pickups.size():
			if plan.pickup_alive[i] == 0:
				continue
			var wp := plan.pickups[i] + Vector3(0, 0, plan.z_start)
			if magnet:
				# pull orbs within ~12 m toward the ship
				var to := sp - wp
				if to.length() < 12.0 and to.z < 6.0:
					plan.pickups[i] += to * minf(1.0, get_physics_process_delta_time() * 9.0)
					wp = plan.pickups[i] + Vector3(0, 0, plan.z_start)
					if plan.orb_mm:
						plan.orb_mm.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, plan.pickups[i]))
			if wp.distance_squared_to(sp) < reach2 * (4.0 if magnet else 1.0):
				score.orbs += 1
				dresser.collect_orb(plan, i)
				Sfx.play("chime", 1.0 + 0.05 * (score.orbs % 8))
		if plan.portal_alive:
			var pp := plan.portal_pos + Vector3(0, 0, plan.z_start)
			if absf(sp.z - pp.z) < 2.5 and Vector2(sp.x - pp.x, sp.y - pp.y).length() < 3.0:
				_enter_wormhole(plan)
				return  # the plan list was rebuilt
		if plan.powerup_alive:
			var pw := plan.powerup_pos + Vector3(0, 0, plan.z_start)
			if pw.distance_squared_to(sp) < 2.6 * 2.6:
				var t := plan.powerup_type
				dresser.collect_powerup(plan)
				activate_powerup(t)


func _enter_wormhole(plan: ChunkPlan) -> void:
	dresser.collect_portal(plan)
	director.enter_bonus(ship.position.z)
	wormholes_entered += 1
	_bonus_orbs0 = score.orbs
	var violet := Color(0.75, 0.45, 1.0)
	ui.banner("BONUS ZONE  -  WORMHOLE", violet)
	ui.flash(violet, 0.35)
	_flash = 0.5
	_flash_color = violet
	fx.warp_pulse()
	fx.surge(0.9)
	cam.add_kick(8.0)
	Sfx.play("whoosh", 0.6)
	Sfx.play("chime", 0.5)
	_vibrate(40)


func activate_powerup(t: int) -> void:
	powerups.activate(t)
	var col := Powerups.color_of(t)
	ui.popup(Powerups.name_of(t) + "!", col)
	ui.flash(col, 0.18)
	fx.surge(0.5)
	Sfx.play("chime", 0.7)
	Sfx.play("whoosh", 1.2, -4.0)
	_vibrate(25)
	if t == Powerups.Type.SHIELD:
		_show_bubble(true, col)


func _show_bubble(on: bool, col: Color = Color(0.35, 0.75, 1.0)) -> void:
	if _shield_bubble == null:
		_shield_bubble = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 2.3
		sm.height = 3.0
		sm.radial_segments = 24
		sm.rings = 12
		_shield_bubble.mesh = sm
		_shield_bubble.material_override = mats.shock(col)
		_shield_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ship.add_child(_shield_bubble)
	(_shield_bubble.material_override as ShaderMaterial).set_shader_parameter("color", col)
	(_shield_bubble.material_override as ShaderMaterial).set_shader_parameter("energy", 1.6)
	_shield_bubble.visible = on


## Shield bubble / post-revive protection: visual + temporary pass-through.
func _update_protection(delta: float) -> void:
	if _protect_t > 0.0:
		_protect_t -= delta
		if _shield_bubble:
			# blink in the last second
			_shield_bubble.visible = _protect_t > 1.0 or fmod(_protect_t, 0.2) < 0.12
		if _protect_t <= 0.0:
			ship.invulnerable = invulnerable_runs
			_show_bubble(powerups.is_active(Powerups.Type.SHIELD))
	elif _shield_bubble and _shield_bubble.visible and not powerups.is_active(Powerups.Type.SHIELD):
		_shield_bubble.visible = false


func _protect(seconds: float, col: Color) -> void:
	_protect_t = seconds
	ship.invulnerable = true
	_show_bubble(true, col)


func _on_crash(collider: Object) -> void:
	var hazard := "debris"
	if collider is ObstacleNode:
		hazard = (collider as ObstacleNode).hazard_name
	if not survived_cap and session.is_live() and powerups.consume_shield():
		# the shield takes the hit: shatter it and pass through for a moment
		ship.alive = true
		_protect(1.5, Powerups.color_of(Powerups.Type.SHIELD))
		burst.near_miss(ship.global_position + Vector3(0, 0, -1.5), Powerups.color_of(Powerups.Type.SHIELD))
		cam.add_shake(0.7)
		ui.popup("SHIELD ABSORBED " + hazard.to_upper(), Powerups.color_of(Powerups.Type.SHIELD))
		Sfx.play("boom", 1.6, -10.0)
		_vibrate(60)
		return
	if not session.crash(score.score()):
		return
	_crash_reason = "You clipped %s at %d km/h" % [hazard, int(ship.forward_speed * 3.6)]
	burst.explode(ship.global_position, ship_parts["accent"])
	ship.visual.visible = false
	fx.set_ship_visible(false)
	cam.add_shake(1.6)
	_flash = 0.6
	_flash_color = Color(1.0, 0.6, 0.35)
	ui.flash(Color(1.0, 0.6, 0.4), 0.0 if high_quality else 0.5)
	Sfx.cut_flight()
	Sfx.play("boom", 1.0, -4.0)
	_vibrate(140)
	_ts_goal = 0.6 if reduced_motion else 0.3
	_crash_real_t = 0.0
	run_ended.emit(session.run_id, score.score(), _crash_reason)


func _crash_step(delta: float) -> void:
	_crash_real_t += delta / maxf(Engine.time_scale, 0.001) * time_base
	ship.forward_speed = move_toward(ship.forward_speed, 0.0, delta * 60.0)
	if _crash_real_t > crash_delay:
		_ts_goal = 1.0
		Engine.time_scale = time_base
		if revive_enabled and not survived_cap and _revive_count < revives_per_run:
			_offer_revive()
		else:
			_finish_run()


func revive_cost() -> int:
	return revive_base_cost * int(pow(2, _revive_count))


func _offer_revive() -> void:
	if not session.transition(RunSession.State.REVIVE_PENDING):
		_finish_run()
		return
	_revive_t = revive_timeout
	ui.show_revive(revive_cost(), int(Save.data["credits"]), revive_timeout, _ad_revive_offer())


func _ad_revive_offer() -> bool:
	return _ad_revives < AdsConfig.AD_REVIVES_PER_RUN and Ads.is_rewarded_ready()


func _revive_pending_step(delta: float) -> void:
	if Ads.showing:
		return  # the clock stops while an ad plays
	_revive_t -= delta / maxf(Engine.time_scale, 0.001) * time_base
	ui.set_revive_time(clampf(_revive_t / revive_timeout, 0.0, 1.0))
	if _revive_t <= 0.0:
		_decline_revive()


func _accept_revive() -> void:
	if session.state != RunSession.State.REVIVE_PENDING:
		return
	var cost := revive_cost()
	if not Save.spend(cost):
		return
	_revive_count += 1
	session.transition(RunSession.State.RUNNING)
	_revive()


func _revive_with_ad() -> void:
	if session.state != RunSession.State.REVIVE_PENDING or not _ad_revive_offer():
		return
	if Ads.show_rewarded("revive"):
		ui.set_revive_ad_busy()


func _double_with_ad() -> void:
	if session.state != RunSession.State.RESULTS or _doubled or _last_credits <= 0:
		return
	Ads.show_rewarded("double")


func _on_rewarded_finished(placement: String, earned: bool) -> void:
	match placement:
		"revive":
			if session.state != RunSession.State.REVIVE_PENDING:
				return
			if earned:
				_ad_revives += 1
				_revive_count += 1
				session.transition(RunSession.State.RUNNING)
				_revive()
			else:
				# closed early: no revive, but a few seconds to choose again
				_revive_t = maxf(_revive_t, 3.0)
				ui.show_revive(revive_cost(), int(Save.data["credits"]), revive_timeout, _ad_revive_offer())
		"double":
			if earned and not _doubled and session.state == RunSession.State.RESULTS:
				if Save.grant_reward("run:%d:%d:ad2x" % [_run_seed, session.run_id], _last_credits):
					_doubled = true
					reward_earned.emit(session.run_id, _last_credits)
					ui.set_double_offer(false, _last_credits, true)
					Sfx.play("chime", 0.7)


## Leaving the results screen: occasionally an interstitial first (rules in
## AdsConfig: never in the first runs, every few runs, minimum gap).
func _leave_results(next: Callable) -> void:
	if session.state == RunSession.State.RESULTS and not _inter_checked:
		_inter_checked = true
		if Ads.run_finished_maybe_interstitial(int(Save.data["total_runs"])):
			Ads.interstitial_finished.connect(next, CONNECT_ONE_SHOT)
			return
	next.call()


func _decline_revive() -> void:
	if session.state != RunSession.State.REVIVE_PENDING:
		return
	_finish_run()


## Back in the run: a clear recovery stretch ahead, combo cleared, 3 s of
## protection (guide p.9), score and distance kept.
func _revive() -> void:
	var d := ship.distance_travelled
	ship.reset_to(Vector3(0.0, 0.0, ship.position.z))
	ship.distance_travelled = d
	ship.forward_speed = cfg.countdown_speed
	ship.follower = _follower if autopilot_runs else null
	director.reset(_run_seed + 7777 * _revive_count, ship.position.z, d, 1)
	_clear_zones()
	score.on_revive()
	sensor.clear_tracking()
	fx.clear_trails()
	fx.set_ship_visible(true)
	ship.visual.visible = true
	input.reset()
	_protect(3.0, Color(1.0, 0.85, 0.4))
	ui.show_screen("hud")
	ui.popup("BACK IN THE RACE!", GameUI.GOLD)
	Sfx.play("go")
	cam.snap()


func _finish_run() -> void:
	var s := score.score()
	var credits := score.credits_earned()
	var best_before := int(Save.data["best_score"])
	var new_best := s > best_before
	Save.data["best_score"] = maxi(best_before, s)
	Save.data["best_distance"] = maxi(int(Save.data["best_distance"]), int(score.distance))
	Save.data["total_runs"] = int(Save.data["total_runs"]) + 1
	Save.data["tutorial_done"] = true
	# The reward ledger is the only thing that changes the wallet.
	if Save.grant_reward("run:%d:%d" % [_run_seed, session.run_id], credits):
		reward_earned.emit(session.run_id, credits)
	session.transition(RunSession.State.RESULTS)
	ui.show_results(s, score.distance, score.near_miss_count, credits, _crash_reason, new_best, int(Save.data["best_score"]))
	_last_credits = credits
	_doubled = false
	_inter_checked = false
	ui.set_double_offer(credits > 0 and Ads.is_rewarded_ready())


func _shift_origin(dz: float) -> void:
	ship.position.z += dz
	director.shift_origin(dz)
	fx.shift(dz)
	burst.shift(dz)
	cam.global_position.z += dz
	world.reset_physics_interpolation()


func _vibrate(ms: int) -> void:
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
