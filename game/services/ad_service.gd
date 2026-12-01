extends Node
## Autoload "Ads". Thin wrapper over the VoidAds Android plugin.
## Without the plugin (desktop, editor, headless tests) ads are unavailable,
## unless `simulate` is set (dev harness --fake-ads), which resolves every
## ad instantly so the flows can be tested.

signal rewarded_finished(placement: String, earned: bool)
signal interstitial_finished
signal state_changed

var plugin: Object
var ready_to_serve: bool = false
var showing: bool = false
var simulate: bool = false
var simulate_earn: bool = true
var _placement: String = ""
var _rewarded_ready: bool = false
var _inter_ready: bool = false
var _runs_since_inter: int = 0
var _last_inter_ms: int = -1000000
var _last_rewarded_ms: int = -1000000
var _retry := {"rewarded": 0.0, "interstitial": 0.0}
var _backoff := {"rewarded": 15.0, "interstitial": 15.0}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Engine.has_singleton("VoidAds"):
		plugin = Engine.get_singleton("VoidAds")
		plugin.connect("ready", _on_ready)
		plugin.connect("rewarded_loaded", func() -> void: _loaded("rewarded"))
		plugin.connect("rewarded_failed", func(code: int) -> void: _failed("rewarded", code))
		plugin.connect("rewarded_closed", _on_rewarded_closed)
		plugin.connect("interstitial_loaded", func() -> void: _loaded("interstitial"))
		plugin.connect("interstitial_failed", func(code: int) -> void: _failed("interstitial", code))
		plugin.connect("interstitial_closed", _on_interstitial_closed)
		plugin.connect("privacy_closed", func() -> void: state_changed.emit())
		# consent form (if needed) appears over the menu right after launch
		plugin.call_deferred("start", false, AdsConfig.TEST_DEVICE_IDS)


func available() -> bool:
	return plugin != null or simulate


func _on_ready(can_request: bool) -> void:
	ready_to_serve = can_request
	if can_request:
		_load("rewarded")
		_load("interstitial")
	state_changed.emit()


func _load(kind: String) -> void:
	if plugin == null or not ready_to_serve:
		return
	if kind == "rewarded":
		plugin.loadRewarded(AdsConfig.REWARDED_ID)
	else:
		plugin.loadInterstitial(AdsConfig.INTERSTITIAL_ID)


func _loaded(kind: String) -> void:
	if kind == "rewarded":
		_rewarded_ready = true
	else:
		_inter_ready = true
	_backoff[kind] = 15.0
	state_changed.emit()


## Retry with exponential backoff (15 s .. 4 min) - never hammer the network.
func _failed(kind: String, _code: int) -> void:
	_retry[kind] = _backoff[kind]
	_backoff[kind] = minf(_backoff[kind] * 2.0, 240.0)


func _process(delta: float) -> void:
	for kind in _retry:
		if _retry[kind] > 0.0:
			_retry[kind] -= delta
			if _retry[kind] <= 0.0:
				_load(kind)


func is_rewarded_ready() -> bool:
	return simulate or (plugin != null and _rewarded_ready)


## Shows a rewarded ad; `rewarded_finished(placement, earned)` follows.
func show_rewarded(placement: String) -> bool:
	if showing or not is_rewarded_ready():
		return false
	showing = true
	_placement = placement
	_last_rewarded_ms = Time.get_ticks_msec()
	if plugin == null:
		get_tree().create_timer(0.25, true, false, true).timeout.connect(func() -> void: _on_rewarded_closed(simulate_earn))
		return true
	_rewarded_ready = false
	plugin.showRewarded()
	return true


func _on_rewarded_closed(earned: bool) -> void:
	showing = false
	rewarded_finished.emit(_placement, earned)
	_load("rewarded")
	state_changed.emit()


## Call once per finished run. Returns true if an interstitial is being shown
## (wait for `interstitial_finished`). Rules: not in the first runs, at most
## every N runs, a minimum gap, and never right after a rewarded ad.
func run_finished_maybe_interstitial(total_runs: int) -> bool:
	_runs_since_inter += 1
	var now := Time.get_ticks_msec()
	if total_runs <= AdsConfig.INTERSTITIAL_GRACE_RUNS:
		return false
	if _runs_since_inter < AdsConfig.INTERSTITIAL_EVERY_RUNS:
		return false
	if now - _last_inter_ms < AdsConfig.INTERSTITIAL_MIN_GAP_S * 1000.0 or now - _last_rewarded_ms < 60000:
		return false
	if showing or not (simulate or (plugin != null and _inter_ready)):
		return false
	_runs_since_inter = 0
	_last_inter_ms = now
	showing = true
	if plugin == null:
		get_tree().create_timer(0.25, true, false, true).timeout.connect(_on_interstitial_closed)
		return true
	_inter_ready = false
	plugin.showInterstitial()
	return true


func _on_interstitial_closed() -> void:
	showing = false
	interstitial_finished.emit()
	_load("interstitial")


func privacy_options_required() -> bool:
	return plugin != null and plugin.isPrivacyOptionsRequired()


func show_privacy_options() -> void:
	if plugin:
		plugin.showPrivacyOptions()
