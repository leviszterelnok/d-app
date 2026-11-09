#!/usr/bin/env bash
# D debug build — csak Linux.
#   ./debug.sh [-r|--run] -s SECRET -k KEY
set -euo pipefail
cd "$(dirname "$0")"

usage() {
  cat <<'EOF'
Használat: ./debug.sh [-r|--run] -s <client-secret> -k <client-id>

  -r, --run                 build után indítás
  -s, --client-secret VAL   Google OAuth kliens-titok (kötelező)
  -k, --key VAL             Google OAuth kliens-azonosító (kötelező)
EOF
}

die() { echo "Hiba: $*" >&2; exit 1; }

run=0
secret=""
key=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -r|--run) run=1 ;;
    -s|--client-secret) secret="${2:-}"; [[ -n $secret ]] || die "-s után érték kell"; shift ;;
    -k|--key) key="${2:-}"; [[ -n $key ]] || die "-k után érték kell"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "ismeretlen argumentum: $1" ;;
  esac
  shift
done

[[ -n $secret ]] || die "hiányzik a -s / --client-secret"
[[ -n $key ]] || die "hiányzik a -k / --key"

export D_GOOGLE_CLIENT_SECRET="$secret"
export D_GOOGLE_CLIENT_ID="$key"

if [[ -f package-lock.json ]]; then npm ci; else npm install; fi

npx tauri build --debug --no-bundle

if (( run )); then
  exe="src-tauri/target/debug/d-app"
  [[ -x $exe ]] || die "nincs debug build kimenet: $exe"
  "$exe" &
fi
