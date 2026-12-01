#!/usr/bin/env bash
# Builds the VoidAds Android plugin AAR (addons/void_ads/bin/void_ads.aar).
# Needs: JDK 17+, Android SDK (ANDROID_SDK), Godot's Android build template
# installed in android/build (tools/build_aab.sh installs it).
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ANDROID_SDK:?set ANDROID_SDK}"
LIB="$PWD/android/build/libs/release/godot-lib.template_release.aar"
[ -f "$LIB" ] || { echo "missing $LIB - install the Android build template first"; exit 1; }
cd tools/android_plugin
echo "sdk.dir=$ANDROID_SDK" > local.properties
GRADLE="../../android/build/gradlew"
chmod +x "$GRADLE"
"$GRADLE" -p . --no-daemon assembleRelease -PgodotLib="$LIB"
mkdir -p ../../addons/void_ads/bin
cp build/outputs/aar/*-release.aar ../../addons/void_ads/bin/void_ads.aar
echo "Built addons/void_ads/bin/void_ads.aar"
