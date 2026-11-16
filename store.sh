#!/usr/bin/env sh
# Kliens-titkos kulcs mentése a gépen (OS-keyring nélkül).
# Fájl: ~/.config/d-app/client_secret, csak a felhasználó olvashatja (600).
# Használat: ./store.sh   (bekéri a kulcsot, nem jelenik meg a képernyőn)

set -eu

dir="$HOME/.config/d-app"
file="$dir/client_secret"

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

echo "Mentve: $file"
echo "Build: cd d_app && flutter run -d linux --dart-define=GOOGLE_CLIENT_SECRET=\$(cat $file)"
