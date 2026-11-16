import "package:http/http.dart" as http;

// Egy közös HTTP-kliens az egész appra: a kapcsolat újrahasználódik,
// így nem kell minden hívásnál új TLS-kapcsolatot (handshake) felépíteni.
final http.Client sharedHttp = http.Client();
