#!/usr/bin/env bash
# Flutter build, futtatás, elemzés és takarítás a src/main.dart-ból.
# Használat: scripts/deploy.sh [parancs] [platform]
#   parancs:   release (alap) | debug | run | dev | analyze | clean
#   platform:  linux (alap) | android
#   build kimenet: dist/
#   run: a meglévő release build indítása, csak ha még nincs, akkor épít
#   dev: flutter run, hot reload-dal (kilépés a terminálban: q)
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
app="$root/app"
dist="$root/dist"
target="$root/src/main.dart"
cmd="${1:-release}"
platform="${2:-linux}"

usage() {
  printf 'Használat: scripts/deploy.sh [release|debug|run|dev|analyze|clean] [linux|android]\n' >&2
  exit 2
}

case "$platform" in
  linux|android) ;;
  *) usage ;;
esac

case "$cmd" in
  release|debug|run|dev|analyze|clean) ;;
  *) usage ;;
esac

if [[ "$cmd" == "clean" ]]; then
  rm -rf "$dist"
  if [[ -f "$app/pubspec.yaml" ]] && command -v flutter >/dev/null 2>&1; then
    (cd "$app" && flutter clean)
  fi
  printf 'Takarítva: dist/ és app/build/\n'
  exit 0
fi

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

# A window_manager a teljes képernyős ablakhoz kell (Flutter-oldali, nem a runner).
if ! grep -q '^  window_manager:' pubspec.yaml; then
  flutter pub add window_manager
fi

# A pub get csak akkor fut, ha a pubspec.yaml vagy a pubspec.lock változott.
pub_hash="$({ cat pubspec.yaml; cat pubspec.lock 2>/dev/null || true; } | sha256sum)"
if [[ ! -f .pub-stamp ]] || [[ "$(cat .pub-stamp)" != "$pub_hash" ]]; then
  flutter pub get
  printf '%s' "$pub_hash" > .pub-stamp
fi

case "$cmd" in
  analyze)
    flutter analyze "$target"
    ;;
  run)
    if [[ "$platform" == "linux" ]]; then
      bin="$app/build/linux/x64/release/bundle/d_app"
      if [[ ! -x "$bin" || "$target" -nt "$bin" ]]; then
        flutter build linux --release -t "$target"
      fi
      "$bin"
    else
      flutter run --release -t "$target"
    fi
    ;;
  dev)
    flutter run -d linux --no-pub -t "$target"
    ;;
  release|debug)
    if [[ "$platform" == "linux" ]]; then
      flutter build linux "--$cmd" -t "$target"
      out="$app/build/linux/x64/$cmd/bundle"
      mkdir -p "$dist"
      rm -rf "$dist/linux-$cmd"
      cp -r "$out" "$dist/linux-$cmd"
      printf 'Kész: %s\n' "$dist/linux-$cmd"
    else
      flutter build apk "--$cmd" -t "$target"
      out="$app/build/app/outputs/flutter-apk/app-$cmd.apk"
      mkdir -p "$dist"
      cp "$out" "$dist/d-$cmd.apk"
      printf 'Kész: %s\n' "$dist/d-$cmd.apk"
    fi
    ;;
esac
