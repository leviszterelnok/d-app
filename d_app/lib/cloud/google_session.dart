import "dart:convert";
import "dart:io";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:http/http.dart" as http;
import "package:url_launcher/url_launcher.dart";

import "../config.dart";
import "../secret.dart";

const _scope = "https://www.googleapis.com/auth/drive.file";
const _authUrl = "https://accounts.google.com/o/oauth2/v2/auth";
const _tokenUrl = "https://oauth2.googleapis.com/token";

// Google-bejelentkezés (loopback + PKCE). A refresh tokent a gép helyi
// fájljában tároljuk, így indításkor nem kell újra összekötni.
class GoogleSession {
  GoogleSession(this.refreshToken);

  final String refreshToken;
  String? _access;
  DateTime _accessExpiry = DateTime.fromMillisecondsSinceEpoch(0);

  // Új összekötés: böngészőben bejelentkezés, a válasz a helyi porton érkezik.
  static Future<GoogleSession> connect() async {
    if (kGoogleClientSecret.isEmpty) {
      throw StateError("Hiányzik a GOOGLE_CLIENT_SECRET (lásd store.sh).");
    }
    final verifier = _randomString(64);
    final challenge = base64UrlEncode(
      sha256.convert(utf8.encode(verifier)).bytes,
    ).replaceAll("=", "");

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirect = "http://127.0.0.1:${server.port}";
    final url = Uri.parse(_authUrl).replace(queryParameters: {
      "client_id": kGoogleClientId,
      "redirect_uri": redirect,
      "response_type": "code",
      "scope": _scope,
      "code_challenge": challenge,
      "code_challenge_method": "S256",
      "access_type": "offline",
      "prompt": "consent",
    });
    await launchUrl(url, mode: LaunchMode.externalApplication);

    final String? code;
    try {
      final request = await server.first.timeout(const Duration(minutes: 3));
      code = request.uri.queryParameters["code"];
      request.response
        ..headers.contentType = ContentType.html
        ..write("<html><body style='font-family:sans-serif'>"
            "<p>Kész, ezt az ablakot bezárhatod.</p></body></html>");
      await request.response.close();
    } finally {
      await server.close(force: true);
    }
    if (code == null) throw StateError("Nem érkezett kód a Google-től.");

    final res = await http.post(Uri.parse(_tokenUrl), body: {
      "client_id": kGoogleClientId,
      "client_secret": kGoogleClientSecret,
      "code": code,
      "code_verifier": verifier,
      "grant_type": "authorization_code",
      "redirect_uri": redirect,
    });
    final json = _decode(res);
    final session = GoogleSession(json["refresh_token"] as String);
    session._setAccess(json);
    return session;
  }

  // Érvényes access tokent ad, szükség esetén frissíti.
  Future<String> accessToken() async {
    final cached = _access;
    if (cached != null && DateTime.now().isBefore(_accessExpiry)) {
      return cached;
    }
    final res = await http.post(Uri.parse(_tokenUrl), body: {
      "client_id": kGoogleClientId,
      "client_secret": kGoogleClientSecret,
      "refresh_token": refreshToken,
      "grant_type": "refresh_token",
    });
    _setAccess(_decode(res));
    return _access!;
  }

  void _setAccess(Map<String, dynamic> json) {
    _access = json["access_token"] as String;
    final secs = (json["expires_in"] as num?)?.toInt() ?? 3600;
    _accessExpiry = DateTime.now().add(Duration(seconds: secs - 60));
  }

  static Map<String, dynamic> _decode(http.Response res) {
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw StateError(
          "Google hiba: ${map["error_description"] ?? map["error"]}");
    }
    return map;
  }

  static String _randomString(int n) {
    const chars =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
    final r = Random.secure();
    return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
