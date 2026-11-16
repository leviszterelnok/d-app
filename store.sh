#!/usr/bin/env sh
# Kliens-titkos kulcs mentése. Két helyre ír:
#  - ~/.config/d-app/client_secret (600, újrageneráláshoz)
#  - d_app/lib/secret.dart (git-ignore-olt, ebből fordul a flutter run-nal)
# Használat: ./store.sh   (bekéri a kulcsot, nem jelenik meg a képernyőn)

set -eu

root="$(cd "$(dirname "$0")" && pwd)"
dir="$HOME/.config/d-app"
file="$dir/client_secret"
out="$root/d_app/lib/secret.dart"

mkdir -p "$dir"
chmod 700 "$dir"

printf "GOOGLE client secret: "
stty -echo 2>/dev/null || true
read -r secret
stty echo 2>/dev/null || true
printf "\n"

if [ -z "$secret" ]; then
  echo "Üres kulcs, nem mentettem." >&2
  exit 1
fi

umask 077
printf "%s" "$secret" > "$file"
chmod 600 "$file"

# Dart string-literálhoz escape: \ " $
escaped=$(printf "%s" "$secret" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\$/\\$/g')
printf '%s\n' \
  "// Generálta a store.sh. Nem kerül git-be." \
  "const String kGoogleClientSecret = \"$escaped\";" > "$out"

echo "Mentve: $file"
echo "Kész: $out — most már elég: cd d_app && flutter run -d linux"
