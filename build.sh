#!/usr/bin/env bash
# D build script.
#   ./build.sh linux|android|windows [-r|--run] -s SECRET -k KEY
set -euo pipefail
cd "$(dirname "$0")"

usage() {
  cat <<'EOF'
Használat: ./build.sh <linux|android|windows> [-r|--run] -s <client-secret> -k <client-id>

  linux | android | windows   build célpont (kötelező)
  -r, --run                   build után indítás (linux: futtatás, android: telepítés adb-vel)
  -s, --client-secret VAL     Google OAuth kliens-titok (kötelező)
  -k, --key VAL               Google OAuth kliens-azonosító (kötelező)
  -h, --help                  súgó
EOF
}

die() { echo "Hiba: $*" >&2; exit 1; }

target=""
run=0
secret=""
key=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    linux|android|windows) target="$1" ;;
    -r|--run) run=1 ;;
    -s|--client-secret) secret="${2:-}"; [[ -n $secret ]] || die "-s után érték kell"; shift ;;
    -k|--key) key="${2:-}"; [[ -n $key ]] || die "-k után érték kell"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "ismeretlen argumentum: $1" ;;
  esac
  shift
done

[[ -n $target ]] || { usage >&2; die "add meg a célpontot: linux | android | windows"; }
[[ -n $secret ]] || die "hiányzik a -s / --client-secret"
[[ -n $key ]] || die "hiányzik a -k / --key"

export D_GOOGLE_CLIENT_SECRET="$secret"
export D_GOOGLE_CLIENT_ID="$key"

if [[ -f package-lock.json ]]; then npm ci; else npm install; fi

case "$target" in
  linux)
    npx tauri build
    if (( run )); then
      exe="src-tauri/target/release/d-app"
      [[ -x $exe ]] || die "nincs build kimenet: $exe"
      "$exe" &
    fi
    ;;
  windows)
    case "$(uname -s)" in
      MINGW*|MSYS*|CYGWIN*) ;;
      *) die "a Windows build Windows gépen futtatható (vagy cross-compile toolchain kell)" ;;
    esac
    npx tauri build
    if (( run )); then
      exe=$(ls src-tauri/target/release/d-app.exe 2>/dev/null || true)
      [[ -n $exe ]] || die "nincs build kimenet"
      "$exe" &
    fi
    ;;
  android)
    [[ -d src-tauri/gen/android ]] || npx tauri android init
    npx tauri android build
    if (( run )); then
      apk=$(find src-tauri/gen/android -name '*.apk' -path '*release*' | head -n1 || true)
      [[ -n $apk ]] || apk=$(find src-tauri/gen/android -name '*.apk' | head -n1 || true)
      [[ -n $apk ]] || die "nincs APK"
      adb install -r "$apk"
    fi
    ;;
esac
