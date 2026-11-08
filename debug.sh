#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
export PATH="$HOME/.local/bin:$PATH"
source scripts/flutter_cli_common.sh

usage() {
  cat <<'EOF'
Usage: ./debug.sh [TARGET] [OPTIONS]

Build a debug artifact, or run Flutter's interactive debugger with --run.
The default only builds; apps and emulators are never started implicitly.

Targets:
  linux               Linux desktop (default)
  android             Android device/emulator

Options:
  -t, --target TARGET Select linux or android
      --run           Run the app with Flutter hot reload and debugger
  -d, --device ID     Select a connected Android device/emulator
  -s, --client-secret SECRET
                      Required for every build or run; used only on Linux
      --android-client-id ID
                      Set GOOGLE_ANDROID_SERVER_CLIENT_ID
      --linux-client-id ID
                      Set GOOGLE_LINUX_DESKTOP_CLIENT_ID
      --dart-define KEY=VALUE
                      Add a Dart compile-time define (repeatable)
      --no-pub-get     Skip 'flutter pub get'
      --clean          Run 'flutter clean' before building/running
      --list-devices   List Flutter's connected devices and exit
  -h, --help          Show this help

The client secret is required even for Android builds, but is never passed to
the Android APK. To run on Android, start an emulator yourself or connect and
authorize a phone.

Examples:
  ./debug.sh --client-secret YOUR_CLIENT_SECRET
  ./debug.sh android --client-secret YOUR_CLIENT_SECRET
  ./debug.sh linux --run --client-secret YOUR_CLIENT_SECRET
  ./debug.sh android --run --device emulator-5554 --client-secret YOUR_CLIENT_SECRET
  ./debug.sh android --dart-define D_MOBILE_PREVIEW=true
EOF
}

target="linux"
target_set=false
run=false
no_pub_get=false
clean=false
device=""
client_secret=""
list_devices=false
declare -a dart_defines=()

while (($#)); do
  case "$1" in
    --target=*)
      [[ "$target_set" == false ]] || cli_error "Specify the target only once."
      target="${1#*=}"
      target_set=true
      shift
      ;;
    --device=*)
      device="${1#*=}"
      shift
      ;;
    --client-secret=*)
      client_secret="${1#*=}"
      shift
      ;;
    --android-client-id=*)
      GOOGLE_ANDROID_SERVER_CLIENT_ID="${1#*=}"
      export GOOGLE_ANDROID_SERVER_CLIENT_ID
      shift
      ;;
    --linux-client-id=*)
      GOOGLE_LINUX_DESKTOP_CLIENT_ID="${1#*=}"
      export GOOGLE_LINUX_DESKTOP_CLIENT_ID
      shift
      ;;
    --dart-define=*|--define=*)
      add_dart_defines dart_defines "${1#*=}"
      shift
      ;;
    linux|android)
      [[ "$target_set" == false ]] || cli_error "Specify the target only once."
      target="$1"
      target_set=true
      shift
      ;;
    -t|--target)
      (($# >= 2)) || cli_error "$1 requires a value."
      [[ "$target_set" == false ]] || cli_error "Specify the target only once."
      target="$2"
      target_set=true
      shift 2
      ;;
    --run)
      run=true
      shift
      ;;
    -d|--device)
      (($# >= 2)) || cli_error "$1 requires a value."
      device="$2"
      shift 2
      ;;
    -s|--client-secret)
      (($# >= 2)) || cli_error "$1 requires a value."
      client_secret="$2"
      shift 2
      ;;
    --android-client-id)
      (($# >= 2)) || cli_error "$1 requires a value."
      GOOGLE_ANDROID_SERVER_CLIENT_ID="$2"
      export GOOGLE_ANDROID_SERVER_CLIENT_ID
      shift 2
      ;;
    --linux-client-id)
      (($# >= 2)) || cli_error "$1 requires a value."
      GOOGLE_LINUX_DESKTOP_CLIENT_ID="$2"
      export GOOGLE_LINUX_DESKTOP_CLIENT_ID
      shift 2
      ;;
    --dart-define|--define)
      (($# >= 2)) || cli_error "$1 requires a value."
      add_dart_defines dart_defines "$2"
      shift 2
      ;;
    --no-pub-get)
      no_pub_get=true
      shift
      ;;
    --clean)
      clean=true
      shift
      ;;
    --list-devices)
      list_devices=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      (($# == 0)) || cli_error "Unexpected positional arguments after --."
      ;;
    -*)
      cli_error "Unknown option: $1 (use --help for usage)."
      ;;
    *)
      cli_error "Unexpected argument: $1 (use --help for usage)."
      ;;
  esac
done

[[ "$target" == linux || "$target" == android ]] ||
  cli_error "Invalid target '$target'; choose linux or android."
if [[ -n "$device" && "$target" != android ]]; then
  cli_error "--device can only be used with --target android."
fi
if [[ -n "$device" && "$run" == false ]]; then
  cli_error "--device is only used with --run."
fi
if [[ "$list_devices" == true && ( "$run" == true || "$clean" == true ) ]]; then
  cli_error "--list-devices cannot be combined with build or run options."
fi

if [[ "$list_devices" == true ]]; then
  init_flutter
  "$FLUTTER" devices
  exit
fi
if [[ -z "$client_secret" ]]; then
  cli_error "--client-secret is required for every build or run."
fi
init_flutter
if [[ "$run" == true && "$target" == android ]]; then
  device="$(select_android_device "$device")"
fi
if [[ "$clean" == true ]]; then
  "$FLUTTER" clean
fi
if [[ "$no_pub_get" == false ]]; then
  "$FLUTTER" pub get
fi
declare -a pub_flag=(--no-pub)

declare -a defines=("${dart_defines[@]}")
if [[ "$target" == android && -n "${GOOGLE_ANDROID_SERVER_CLIENT_ID:-}" ]]; then
  defines+=(--dart-define="GOOGLE_ANDROID_SERVER_CLIENT_ID=$GOOGLE_ANDROID_SERVER_CLIENT_ID")
fi
if [[ "$target" == linux && -n "${GOOGLE_LINUX_DESKTOP_CLIENT_ID:-}" ]]; then
  defines+=(--dart-define="GOOGLE_LINUX_DESKTOP_CLIENT_ID=$GOOGLE_LINUX_DESKTOP_CLIENT_ID")
fi
if [[ "$target" == linux ]]; then
  defines+=(--dart-define="GOOGLE_LINUX_DESKTOP_CLIENT_SECRET=$client_secret")
fi

if [[ "$run" == true ]]; then
  if [[ "$target" == linux ]]; then
    exec "$FLUTTER" run -d linux --debug "${pub_flag[@]}" "${defines[@]}"
  fi
  exec "$FLUTTER" run -d "$device" --debug --no-pub --device-timeout=180 "${defines[@]}"
fi

if [[ "$target" == linux ]]; then
  "$FLUTTER" build linux --debug "${pub_flag[@]}" "${defines[@]}"
  echo "Linux debug bundle: build/linux/x64/debug/bundle/"
else
  "$FLUTTER" build apk --debug "${pub_flag[@]}" "${defines[@]}"
  echo "Android debug APK: build/app/outputs/flutter-apk/app-debug.apk"
fi
