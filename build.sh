#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

if [[ -z "${FLUTTER:-}" ]]; then
  if command -v flutter >/dev/null 2>&1; then
    FLUTTER="$(command -v flutter)"
  elif [[ -x "$HOME/.local/flutter/bin/flutter" ]]; then
    FLUTTER="$HOME/.local/flutter/bin/flutter"
  else
    echo "Flutter SDK is required. Install Flutter and add it to PATH." >&2
    exit 1
  fi
fi

if [[ -z "${ANDROID_HOME:-}" && -d "$HOME/Android/Sdk" ]]; then
  export ANDROID_HOME="$HOME/Android/Sdk"
fi
if [[ -n "${ANDROID_HOME:-}" ]]; then
  export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
  export PATH="$ANDROID_HOME/platform-tools:$PATH"
fi

if [[ ! -x "$FLUTTER" ]]; then
  echo "Flutter SDK is required. Install Flutter and add it to PATH." >&2
  exit 1
fi

declare -a android_dart_defines=()
if [[ -n "${GOOGLE_ANDROID_SERVER_CLIENT_ID:-}" ]]; then
  android_dart_defines+=(--dart-define="GOOGLE_ANDROID_SERVER_CLIENT_ID=$GOOGLE_ANDROID_SERVER_CLIENT_ID")
fi

declare -a linux_dart_defines=()
if [[ -n "${GOOGLE_LINUX_DESKTOP_CLIENT_ID:-}" ]]; then
  linux_dart_defines+=(--dart-define="GOOGLE_LINUX_DESKTOP_CLIENT_ID=$GOOGLE_LINUX_DESKTOP_CLIENT_ID")
fi

target="${1:-all}"
if [[ "$target" != "all" && "$target" != "android" && "$target" != "linux" ]]; then
  echo "Usage: ./build.sh [all|android|linux]" >&2
  exit 2
fi

"$FLUTTER" pub get

if [[ "$target" == "all" || "$target" == "linux" ]]; then
  if [[ -z "${GOOGLE_LINUX_DESKTOP_CLIENT_SECRET:-}" ]]; then
    read -rsp "Google Desktop OAuth client secret (input hidden): " GOOGLE_LINUX_DESKTOP_CLIENT_SECRET
    echo
  fi
  if [[ -z "$GOOGLE_LINUX_DESKTOP_CLIENT_SECRET" ]]; then
    echo "Google Desktop OAuth client secret is required for the Linux build." >&2
    exit 1
  fi
  linux_dart_defines+=(--dart-define="GOOGLE_LINUX_DESKTOP_CLIENT_SECRET=$GOOGLE_LINUX_DESKTOP_CLIENT_SECRET")
  "$FLUTTER" build linux --release "${linux_dart_defines[@]}"
fi

if [[ "$target" == "all" || "$target" == "android" ]]; then
  "$FLUTTER" build apk --release "${android_dart_defines[@]}"
fi

echo
echo "Build complete:"
if [[ "$target" == "all" || "$target" == "linux" ]]; then
  echo "  Linux bundle: build/linux/x64/release/bundle/"
  echo "  Linux ELF:    build/linux/x64/release/bundle/d_app"
fi
if [[ "$target" == "all" || "$target" == "android" ]]; then
  echo "  Android APK:  build/app/outputs/flutter-apk/app-release.apk"
fi
