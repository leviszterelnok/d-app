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

target="${1:-linux}"
if [[ "$target" == "android" ]]; then
  if [[ $# -ge 2 ]]; then
    GOOGLE_ANDROID_SERVER_CLIENT_ID="$2"
  elif [[ -z "${GOOGLE_ANDROID_SERVER_CLIENT_ID:-}" ]]; then
    if [[ ! -t 0 ]]; then
      echo "Usage: ./debug.sh android <GOOGLE_ANDROID_SERVER_CLIENT_ID>" >&2
      exit 2
    fi
    read -rp "Google Android server client ID: " GOOGLE_ANDROID_SERVER_CLIENT_ID
  fi
  if [[ -z "${GOOGLE_ANDROID_SERVER_CLIENT_ID:-}" ]]; then
    echo "Google Android server client ID is required." >&2
    exit 2
  fi
  android_dart_defines=(--dart-define="GOOGLE_ANDROID_SERVER_CLIENT_ID=$GOOGLE_ANDROID_SERVER_CLIENT_ID")
fi

case "$target" in
  linux)
    if [[ -z "${GOOGLE_LINUX_DESKTOP_CLIENT_SECRET:-}" ]]; then
      read -rsp "Google Desktop OAuth client secret (input hidden): " GOOGLE_LINUX_DESKTOP_CLIENT_SECRET
      echo
    fi
    if [[ -z "$GOOGLE_LINUX_DESKTOP_CLIENT_SECRET" ]]; then
      echo "Google Desktop OAuth client secret is required for Linux." >&2
      exit 1
    fi
    linux_dart_defines+=(--dart-define="GOOGLE_LINUX_DESKTOP_CLIENT_SECRET=$GOOGLE_LINUX_DESKTOP_CLIENT_SECRET")
    "$FLUTTER" run -d linux "${linux_dart_defines[@]}"
    ;;
  android)
      android_device="$("$FLUTTER" devices --machine | python3 -c '
  import json, sys
  devices = json.load(sys.stdin)
  print(next((device["id"] for device in devices
              if device.get("isSupported")
              and device.get("targetPlatform", "").startswith("android")), ""))
  ')"
      if [[ -n "$android_device" ]]; then
        "$FLUTTER" run -d "$android_device" --device-timeout=180 "${android_dart_defines[@]}"
      else
        android_sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Android/Sdk}}"
        emulator="$android_sdk/emulator/emulator"
      adb="$android_sdk/platform-tools/adb"
      declare -a avds=()
      if [[ -x "$emulator" ]]; then
        mapfile -t avds < <("$emulator" -list-avds)
      fi

      if [[ -x "$emulator" && ${#avds[@]} -gt 0 ]]; then
        echo "Starting Android emulator: ${avds[0]}"
        "$emulator" -avd "${avds[0]}" >/dev/null 2>&1 &
        if [[ -x "$adb" ]]; then
          booted=""
          for _ in {1..120}; do
            booted="$("$adb" -e shell getprop sys.boot_completed 2>/dev/null || true)"
            if [[ "$booted" == "1" ]]; then
              break
            fi
            sleep 2
          done
          if [[ "$booted" != "1" ]]; then
            echo "Android emulator did not finish booting. Check its window and try again." >&2
            exit 1
          fi
        fi
        android_device="$("$FLUTTER" devices --machine | python3 -c '
import json, sys
devices = json.load(sys.stdin)
print(next((device["id"] for device in devices
            if device.get("isSupported")
            and device.get("targetPlatform", "").startswith("android")), ""))
')"
        if [[ -z "$android_device" ]]; then
          echo "Android emulator booted, but Flutter did not detect it." >&2
          exit 1
        fi
        "$FLUTTER" run -d "$android_device" --device-timeout=180 "${android_dart_defines[@]}"
      else
        echo "No Android emulator or device is available. Opening a phone-sized Linux preview instead."
        echo "This preview uses demo data and does not sign in to Google Drive."
        "$FLUTTER" run -d linux --dart-define=D_MOBILE_PREVIEW=true
      fi
    fi
    ;;
  devices)
    "$FLUTTER" devices
    ;;
  *)
    echo "Usage: ./debug.sh [linux|android [GOOGLE_ANDROID_SERVER_CLIENT_ID]|devices]" >&2
    exit 2
    ;;
esac
