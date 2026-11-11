#!/usr/bin/env bash
# Release build a src/main.dart-ból, az eredményt a dist/ mappába másolja.
# Használat: scripts/deploy.sh [linux|android]
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
app="$root/app"
dist="$root/dist"
target="$root/src/main.dart"
mode="${1:-linux}"

case "$mode" in
  linux|android) ;;
  *)
    printf 'Használat: scripts/deploy.sh [linux|android]\n' >&2
    exit 2
    ;;
esac

if ! command -v flutter >/dev/null 2>&1; then
  printf 'A flutter nincs a PATH-on.\n' >&2
  exit 1
fi

if [[ ! -f "$app/pubspec.yaml" ]]; then
  printf 'Nincs app/ Flutter-projekt, létrehozom (linux, android)...\n'
  mkdir -p "$app"
  (cd "$app" && flutter create --platforms=linux,android --project-name d_app .)
fi

cd "$app"
flutter pub get

case "$mode" in
  linux)
    flutter build linux --release -t "$target"
    out="$app/build/linux/x64/release/bundle"
    ;;
  android)
    flutter build apk --release -t "$target"
    out="$app/build/app/outputs/flutter-apk/app-release.apk"
    ;;
esac

mkdir -p "$dist"
if [[ "$mode" == "linux" ]]; then
  rm -rf "$dist/linux"
  cp -r "$out" "$dist/linux"
  printf 'Kész: %s\n' "$dist/linux"
else
  cp "$out" "$dist/d-release.apk"
  printf 'Kész: %s\n' "$dist/d-release.apk"
fi
