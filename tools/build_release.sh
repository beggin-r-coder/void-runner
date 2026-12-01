#!/usr/bin/env bash
# Builds the signed Play Store bundle (AAB) and a signed APK for sideloading.
# Gradle build (needed for the AdMob plugin and for AAB). Requires: Godot 4.7.2
# + export templates, Android SDK, JDK 17+, network access to Google Maven /
# Maven Central / Gradle, and your upload keystore.
#
#   GODOT=/path/to/godot ANDROID_SDK=/path/to/sdk \
#   KEYSTORE=/path/upload.keystore KEY_ALIAS=voidrunner KEY_PASS=... \
#   tools/build_release.sh [out_dir]
#
# Signing secrets come from the environment and are never written to the repo.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTDIR="${1:-builds}"
GODOT="${GODOT:-godot}"
: "${ANDROID_SDK:?set ANDROID_SDK}" "${KEYSTORE:?set KEYSTORE}" "${KEY_ALIAS:?set KEY_ALIAS}" "${KEY_PASS:?set KEY_PASS}"
JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
export JAVA_HOME
VER=$("$GODOT" --version | grep -oE '^[0-9]+\.[0-9]+')
NAME=$(grep -oP 'config/version="\K[^"]+' project.godot)
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/godot/editor_settings-$VER.tres"
mkdir -p "$(dirname "$CFG")" "$OUTDIR"
if ! grep -q android_sdk_path "$CFG" 2>/dev/null; then
  printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/android_sdk_path = "%s"\nexport/android/java_sdk_path = "%s"\n' "$ANDROID_SDK" "$JAVA_HOME" > "$CFG"
fi
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$KEY_ALIAS" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KEY_PASS"

export_one() {  # preset, output; retries because Maven Central sometimes rate-limits (HTTP 429)
  local extra=()
  [ -f android/build/build.gradle ] || extra=(--install-android-build-template)
  for i in 1 2 3; do
    if "$GODOT" --headless --path . "${extra[@]}" --export-release "$1" "$2"; then return 0; fi
    extra=(); echo "export attempt $i failed, retrying in 20 s"; sleep 20
  done
  return 1
}

# 1. Gradle template (first run), then the VoidAds plugin AAR if missing
if [ ! -f addons/void_ads/bin/void_ads.aar ]; then
  [ -f android/build/build.gradle ] || export_one "Android APK" "$OUTDIR/tmp.apk" || true
  ANDROID_SDK="$ANDROID_SDK" tools/build_ads_plugin.sh
fi
# 2. Play bundle + sideload APK
export_one "Android" "$OUTDIR/VoidRunner-$NAME.aab"
export_one "Android APK" "$OUTDIR/VoidRunner-$NAME.apk"
rm -f "$OUTDIR/tmp.apk"
BT=$(ls -d "$ANDROID_SDK"/build-tools/* | sort -V | tail -1)
"$BT/apksigner" verify "$OUTDIR/VoidRunner-$NAME.apk"
jarsigner -verify "$OUTDIR/VoidRunner-$NAME.aab" | grep -q "jar verified" && echo "AAB signature OK"
echo "Built: $OUTDIR/VoidRunner-$NAME.aab ($(du -h "$OUTDIR/VoidRunner-$NAME.aab" | cut -f1)), $OUTDIR/VoidRunner-$NAME.apk ($(du -h "$OUTDIR/VoidRunner-$NAME.apk" | cut -f1))"
