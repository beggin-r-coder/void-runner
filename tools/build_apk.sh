#!/usr/bin/env bash
# Kept for older docs: builds both the AAB and the APK (see build_release.sh).
exec "$(dirname "$0")/build_release.sh" "$@"
