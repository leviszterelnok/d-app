// Sablon a CI-hez. A valódi kulcs a store.sh-val készül (secret.dart, git-ignore-olt).
// A workflow ezt másolja secret.dart-ként, ha az nincs meg; így a build üres kulccsal fordul.
const String kGoogleClientSecret = "";
