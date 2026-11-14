#!/usr/bin/env bash
# Használat:
#   ./deploy.sh store                  -> client secret bekérése és mentése a gépen
#   ./deploy.sh <flutter-parancs> ...  -> flutter parancs a secret --dart-define-nal
#     pl.: ./deploy.sh run -d linux
#          ./deploy.sh build linux
#          ./deploy.sh build apk
set -euo pipefail

SECRET_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/d-app"
SECRET_FILE="$SECRET_DIR/google_client_secret"
APP_DIR="$(cd "$(dirname "$0")/d_app" && pwd)"

if [[ $# -eq 0 ]]; then
  echo "Használat: ./deploy.sh store | ./deploy.sh <flutter-parancs> [args]" >&2
  exit 1
fi

if [[ "$1" == "store" ]]; then
  umask 077
  mkdir -p "$SECRET_DIR"
  read -r -s -p "Google client secret: " secret
  echo
  if [[ -z "$secret" ]]; then
    echo "Üres secret, nem mentem." >&2
    exit 1
  fi
  printf '%s' "$secret" > "$SECRET_FILE"
  echo "Mentve: $SECRET_FILE"
  exit 0
fi

if [[ ! -f "$SECRET_FILE" ]]; then
  echo "Nincs mentett secret. Futtasd: ./deploy.sh store" >&2
  exit 1
fi
secret="$(cat "$SECRET_FILE")"

cd "$APP_DIR"
exec flutter "$@" --dart-define=GOOGLE_CLIENT_SECRET="$secret"
