class_name AdsConfig
extends RefCounted
## AdMob identifiers. These are GOOGLE'S PUBLIC TEST IDS: they always serve
## test ads and earn nothing. Before release, replace them with the IDs from
## your AdMob account (AdMob > Apps > Void Runner > App settings / Ad units)
## and set TEST_MODE = false. See docs/PLAY_STORE.md.

const APP_ID := "ca-app-pub-3940256099942544~3347511713"
const REWARDED_ID := "ca-app-pub-3940256099942544/5224354917"
const INTERSTITIAL_ID := "ca-app-pub-3940256099942544/1033173712"
const TEST_MODE := true
## Optional hashed test device ids (comma separated) from logcat, so your own
## phone gets test ads even with real ad units.
const TEST_DEVICE_IDS := ""

## Public URL of your privacy policy (host docs/privacy_policy.html, e.g. on
## GitHub Pages or your website). Shown as PRIVACY in Settings when set.
const PRIVACY_POLICY_URL := ""

## Frequency rules (player-friendly: no banners, no ads mid-run).
const INTERSTITIAL_EVERY_RUNS := 3      ## at most one per this many finished runs
const INTERSTITIAL_MIN_GAP_S := 150.0   ## and never more often than this
const INTERSTITIAL_GRACE_RUNS := 3      ## no interstitials in a player's first runs
const AD_REVIVES_PER_RUN := 1
