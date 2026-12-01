# Launching Void Runner on Google Play

Everything in the repository is ready; the remaining steps happen in **your** Google accounts
(AdMob and Play Console) and need your identity, payment details and legal agreements, so they
can't be done from the build machine. Follow this in order. Console menus get renamed from time to
time - if a label differs, search the Play Console help for the section name.

> Note: ads go through **AdMob** (admob.google.com), not AdSense. AdSense is for websites.

## 0. What is already done

| Item | Where |
|---|---|
| Signed Android App Bundle (AAB) for Play, target API 36, arm64 | `tools/build_release.sh` → `builds/VoidRunner-1.0.0.aab` |
| Signed APK for testing on your phone | same script → `builds/VoidRunner-1.0.0.apk` |
| AdMob integration: rewarded revive (1 per run), rewarded double credits, interstitial between runs (never mid-run, not in the first 3 runs, at most every 3rd run, ≥ 150 s apart), Google UMP consent form + "Privacy" button in Settings | `addons/void_ads/`, `tools/android_plugin/`, `game/services/ad_service.gd`, `game/data/ads_config.gd` |
| Live AdMob IDs (app + rewarded + interstitial) | `game/data/ads_config.gd` |
| Store icon, feature graphic, 8 screenshots | `media/store/` |
| Listing texts | `docs/store_listing.md` |
| Privacy policy (fill in the placeholders and host it) | `docs/privacy_policy.html` |
| app-ads.txt template | `docs/app-ads.txt` |

## 1. Decide two permanent things first

- **Package name**: `com.dashpanda.voidrunner` (in `export_presets.cfg`, both presets). It can
  never change after the first upload. Change it now if you want a different one.
- **Upload key**: the release keystore used for all builds so far (alias `voidrunner`, valid to
  2054). Keep the keystore file **and** its password backed up in two safe places. With Play App
  Signing, Google holds the real app signing key, and a lost upload key can be reset through Play
  support, but that takes time.

## 2. AdMob (about 20 minutes)

1. Sign in at https://admob.google.com and finish account setup (country, time zone, payments
   profile for payouts).
2. **Apps → Add app → Android →** "Is the app listed on a supported app store?" → **No** (you link
   it to the store listing after launch). Name: Void Runner. Disable user metrics if you prefer.
3. Copy the **App ID** (`ca-app-pub-…~…`).
4. **Ad units → Add ad unit**:
   - **Rewarded**, name `rewarded_main` (used for revive and double credits). Reward: 1, "revive".
   - **Interstitial**, name `between_runs`.
   Copy both **ad unit IDs** (`ca-app-pub-…/…`).
5. **Privacy & messaging**: create a **European regulations (GDPR)** message and a **US state
   regulations** message for the app, add your privacy policy URL, and publish them. This is what
   the in-game consent form shows; without it EEA/UK users get no ads.
6. Edit `game/data/ads_config.gd`: paste `APP_ID`, `REWARDED_ID`, `INTERSTITIAL_ID`, set
   `TEST_MODE := false`, and set `PRIVACY_POLICY_URL`. Never click your own live ads - add your
   phone as a test device (AdMob → Settings → Test devices, or the hashed id that appears in
   `adb logcat` and `TEST_DEVICE_IDS`).
7. Rebuild: `tools/build_release.sh` (see its header for the environment variables).

New AdMob apps often show few or no live ads during the first hours/days ("limited ad serving"
while the account and app are reviewed). The game handles missing ads: the buttons simply don't
appear.

## 3. Host the privacy policy

Fill in `[DEVELOPER NAME]`, `[CONTACT EMAIL]` and `[DATE]` in `docs/privacy_policy.html` and put it
at a public URL (your website, GitHub Pages, Google Sites…). Play and AdMob both require it.
If you have a developer website, also upload `docs/app-ads.txt` (with your publisher id) to its root.

## 4. Play Console

1. Create a developer account at https://play.google.com/console (one-time US$25 fee, identity
   verification - can take a few days). Choose personal or organisation.
2. **Create app**: name "Void Runner", language, **Game**, **Free**, accept the declarations.
   (Free apps can never become paid later.)
3. **Set up your app** (dashboard checklist):
   - **Privacy policy**: your URL.
   - **App access**: all functionality available without special access.
   - **Ads**: **Yes, my app contains ads**.
   - **Content rating**: fill the IARC questionnaire honestly (category Game; no violence against
     people/animals - a spaceship crashing into rocks; no user communication; no purchases;
     contains ads). Expect PEGI 3 / Everyone.
   - **Target audience**: choose **13+** age groups (recommended). Including under-13 groups puts the
     app under the Families policy, which needs Families-certified ad settings - don't select them
     unless you mean to and adjust the ads accordingly.
   - **Data safety**: see section 5.
   - **Government apps / financial features / health**: No.
   - **Advertising ID**: Yes, the app uses it, for **Advertising or marketing** (the AdMob SDK
     declares `com.google.android.gms.permission.AD_ID`).
   - If asked about **foreground service** permissions: the `FOREGROUND_SERVICE` entry comes from a
     Google library (WorkManager) merged by the ads SDK; the game itself starts no foreground service.
4. **Store presence → Main store listing**: texts from `docs/store_listing.md`, graphics from
   `media/store/`.
5. **Testing → Closed testing**: create a track, upload `VoidRunner-1.0.0.aab`, accept **Play App
   Signing**, add testers (an email list or Google Group), roll out.
   **Personal developer accounts created after November 2023 must run a closed test with at least
   12 testers opted in for 14 days in a row** before they can apply for production access.
   Organisation accounts can skip this. (Check the current rule in the Play Console help - Google
   has changed the numbers before.)
6. After the test period: **Production → Apply for production access** (answer the questions
   about your test), then **Create new release**, upload the same or a newer AAB (each upload needs
   a higher `version/code` in `export_presets.cfg`), add release notes, choose countries, **Review
   release → Start rollout**. Google's review usually takes from a few hours to a few days.
7. After it's live, open AdMob → Apps → Void Runner → **link to the Play Store listing**.

## 5. Data safety answers (draft - verify against Google's current AdMob guidance)

Google's page "Prepare your app's data safety section - Google Mobile Ads SDK" lists what the SDK
collects; the answers below follow it. The game itself collects nothing.

- Does your app collect or share any of the required user data types? **Yes** (through the ads SDK).
- Is all user data encrypted in transit? **Yes**.
- Do you provide a way to request deletion? The game holds no server-side data; answer per Google's
  guidance for the ads SDK (data is processed by Google).
- Data types (collected, shared with Google for **Advertising or marketing**, **Analytics**,
  **Fraud prevention, security and compliance**; not required for the app to work):
  - **Location → Approximate location** (derived from IP address)
  - **App info and performance → Crash logs, Diagnostics, Other app performance data**
  - **Device or other IDs → Device or other IDs** (advertising ID, app set ID)
  - **App activity → App interactions** (ad interactions)
- Game progress stays on the device and is not "collected" in Play's sense.

## 6. Before you press "Start rollout"

- [ ] Real AdMob IDs in `ads_config.gd`, `TEST_MODE := false`, rebuilt AAB
- [ ] Installed the release APK on your phone: consent form appears (use a VPN to an EU country, or
      AdMob's debug geography), rewarded revive works, interstitial appears only between runs
- [ ] Privacy policy URL works on a phone browser; Settings → Privacy opens it / the consent form
- [ ] `version/code` higher than any earlier upload
- [ ] Keystore + password backed up
- [ ] 20-minute play session on a low-end phone without overheating or stutter
