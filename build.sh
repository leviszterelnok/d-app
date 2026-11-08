#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
export PATH="$HOME/.local/bin:$PATH"
source scripts/flutter_cli_common.sh

usage() {
  cat <<'EOF'
Usage: ./build.sh [TARGET] [OPTIONS]

Build Linux and/or Android release artifacts. Nothing is launched unless --run
is specified.

Targets:
  all                 Build Linux and Android (default)
  linux               Build the Linux desktop bundle
  android             Build an Android APK

Options:
  -t, --target TARGET Build target: all, linux, or android
  -m, --mode MODE     Build mode: debug, profile, or release (default: release)
      --debug         Shortcut for --mode debug
      --profile       Shortcut for --mode profile
      --release       Shortcut for --mode release
      --run           Launch the result after building (requires one target)
  -d, --device ID     Android device/emulator ID to install on with --run
  -s, --client-secret SECRET
                      Required for every build; used only for Linux builds
      --android-client-id ID
                      Set GOOGLE_ANDROID_SERVER_CLIENT_ID for this build
      --linux-client-id ID
                      Set GOOGLE_LINUX_DESKTOP_CLIENT_ID for this build
      --dart-define KEY=VALUE
                      Add a Dart compile-time define (repeatable)
      --no-pub-get     Skip 'flutter pub get'
      --clean          Run 'flutter clean' before building
      --list-devices   List Flutter's connected devices and exit
  -h, --help          Show this help

Examples:
  ./build.sh --client-secret YOUR_CLIENT_SECRET
  ./build.sh android --debug --client-secret YOUR_CLIENT_SECRET
  ./build.sh linux --run --client-secret YOUR_CLIENT_SECRET
  ./build.sh android --run --device emulator-5554 --client-secret YOUR_CLIENT_SECRET
  ./build.sh android --android-client-id YOUR_WEB_CLIENT_ID
  ./build.sh android --dart-define D_MOBILE_PREVIEW=true
EOF
}

target="all"
target_set=false
mode="release"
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
    --mode=*)
      mode="${1#*=}"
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
    all|linux|android)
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
    -m|--mode)
      (($# >= 2)) || cli_error "$1 requires a value."
      mode="$2"
      shift 2
      ;;
    --debug|--profile|--release)
      mode="${1#--}"
      shift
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

[[ "$target" == all || "$target" == linux || "$target" == android ]] ||
  cli_error "Invalid target '$target'; choose all, linux, or android."
[[ "$mode" == debug || "$mode" == profile || "$mode" == release ]] ||
  cli_error "Invalid mode '$mode'; choose debug, profile, or release."
if [[ "$run" == true && "$target" == all ]]; then
  cli_error "--run requires a single target: linux or android."
fi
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
  cli_error "--client-secret is required for every build."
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

declare -a linux_defines=("${dart_defines[@]}")
declare -a android_defines=("${dart_defines[@]}")
if [[ -n "${GOOGLE_LINUX_DESKTOP_CLIENT_ID:-}" ]]; then
  linux_defines+=(--dart-define="GOOGLE_LINUX_DESKTOP_CLIENT_ID=$GOOGLE_LINUX_DESKTOP_CLIENT_ID")
fi
linux_defines+=(--dart-define="GOOGLE_LINUX_DESKTOP_CLIENT_SECRET=$client_secret")
if [[ -n "${GOOGLE_ANDROID_SERVER_CLIENT_ID:-}" ]]; then
  android_defines+=(--dart-define="GOOGLE_ANDROID_SERVER_CLIENT_ID=$GOOGLE_ANDROID_SERVER_CLIENT_ID")
fi

if [[ "$target" == all || "$target" == linux ]]; then
  "$FLUTTER" build linux "--$mode" "${pub_flag[@]}" "${linux_defines[@]}"
  echo "Linux bundle: build/linux/x64/$mode/bundle/"
fi
if [[ "$target" == all || "$target" == android ]]; then
  "$FLUTTER" build apk "--$mode" "${pub_flag[@]}" "${android_defines[@]}"
  echo "Android APK: build/app/outputs/flutter-apk/app-$mode.apk"
fi

if [[ "$run" == true && "$target" == linux ]]; then
  exec "build/linux/x64/$mode/bundle/d_app"
fi
if [[ "$run" == true && "$target" == android ]]; then
  adb="${ANDROID_HOME:-$ANDROID_SDK_ROOT}/platform-tools/adb"
  apk="build/app/outputs/flutter-apk/app-$mode.apk"
  "$adb" -s "$device" install -r "$apk"
  "$adb" -s "$device" shell am start -n dev.dworkspace.d_app/.MainActivity
fi
