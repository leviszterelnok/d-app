#!/usr/bin/env bash

cli_error() {
  printf 'Error: %s\n' "$*" >&2
  exit 2
}

init_flutter() {
  if [[ -z "${FLUTTER:-}" ]]; then
    if command -v flutter >/dev/null 2>&1; then
      FLUTTER="$(command -v flutter)"
    elif [[ -x "$HOME/.local/flutter/bin/flutter" ]]; then
      FLUTTER="$HOME/.local/flutter/bin/flutter"
    else
      cli_error "Flutter SDK not found. Install Flutter or set FLUTTER=/path/to/flutter."
    fi
  fi

  [[ -x "$FLUTTER" ]] || cli_error "Flutter is not executable: $FLUTTER"

  if [[ -z "${ANDROID_HOME:-}" && -d "$HOME/Android/Sdk" ]]; then
    export ANDROID_HOME="$HOME/Android/Sdk"
  fi
  if [[ -z "${ANDROID_HOME:-}" && -n "${ANDROID_SDK_ROOT:-}" ]]; then
    export ANDROID_HOME="$ANDROID_SDK_ROOT"
  fi
  if [[ -n "${ANDROID_HOME:-}" ]]; then
    export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
    export PATH="$ANDROID_HOME/platform-tools:$PATH"
  fi
}

select_android_device() {
  local requested="${1:-}"
  local adb="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}/platform-tools/adb"
  local -a devices=()

  [[ -x "$adb" ]] || cli_error "adb not found. Install Android platform-tools or set ANDROID_HOME."

  if [[ -n "$requested" ]]; then
    if [[ "$("$adb" -s "$requested" get-state 2>/dev/null || true)" != "device" ]]; then
      cli_error "Android device '$requested' is not connected or authorized. Check 'adb devices'."
    fi
    printf '%s\n' "$requested"
    return
  fi

  mapfile -t devices < <("$adb" devices | awk 'NR > 1 && $2 == "device" { print $1 }')
  case "${#devices[@]}" in
    0)
      cli_error "No authorized Android device found. Connect a phone or start an emulator; see 'adb devices'."
      ;;
    1)
      printf '%s\n' "${devices[0]}"
      ;;
    *)
      printf 'More than one Android device is connected:\n' >&2
      printf '  %s\n' "${devices[@]}" >&2
      cli_error "Select one with --device DEVICE_ID."
      ;;
  esac
}

add_dart_defines() {
  local -n destination="$1"
  shift
  while (($#)); do
    [[ "$1" == *=* && "$1" != =* ]] || cli_error "--define expects KEY=VALUE (received '$1')."
    destination+=(--dart-define="$1")
    shift
  done
}
