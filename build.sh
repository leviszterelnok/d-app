#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
flutter_root="$project_root/dart"
mode="${1:-linux}"

case "$mode" in
  linux|build|run|android) ;;
  *)
    printf 'Használat: ./build.sh [linux|run|android]\n' >&2
    exit 2
    ;;
esac

cd "$flutter_root"

if [[ "$mode" == "android" && ! -d android ]]; then
  flutter create --platforms=android --no-pub --project-name d_app .
fi

if [[ -L build ]]; then
  if [[ "$(readlink build)" != "../build" ]]; then
    printf 'A dart/build symlink már más helyre mutat.\n' >&2
    exit 1
  fi
elif [[ -e build ]]; then
  if [[ -e "$project_root/build" ]]; then
    printf 'Mindkét helyen van build mappa; kézzel kell összevonni: %s/build és dart/build\n' "$project_root" >&2
    exit 1
  fi
  mv build "$project_root/build"
else
  ln -s ../build build
fi

cleanup() {
  if [[ -L "$flutter_root/build" && "$(readlink "$flutter_root/build")" == "../build" ]]; then
    rm "$flutter_root/build"
  fi
}
trap cleanup EXIT

if [[ -d "$project_root/build/linux" ]]; then
  while IFS= read -r cache; do
    cache_source="$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' "$cache" | head -n 1)"
    if [[ -n "$cache_source" && "$cache_source" != "$flutter_root/linux" ]]; then
      rm -rf "${cache%/CMakeCache.txt}"
    fi
  done < <(find "$project_root/build/linux" -name CMakeCache.txt -type f -print)
fi

case "$mode" in
  linux|build)
    flutter build linux --release -t ../src/main.dart
    ;;
  run)
    flutter run -d linux -t ../src/main.dart
    ;;
  android)
    flutter build apk --release -t ../src/main.dart
    ;;
esac
