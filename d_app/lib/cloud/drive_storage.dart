import "dart:convert";
import "dart:io";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:http/http.dart" as http;

// Google Drive tárhely. Bejelentkezés: böngészős OAuth (PKCE), a visszahívás
// egy helyi loopback szerverre érkezik. A client secret build-időben jön
// (deploy.sh → --dart-define). A token csak memóriában van (prototípus).
// Scope: drive.file → az app csak a saját létrehozású fájlokat látja.

const String kGoogleClientId =
    "534920409300-fpg3vub9593drvkk06crjff2jb3l5pdn.apps.googleusercontent.com";
const String kGoogleClientSecret = String.fromEnvironment("GOOGLE_CLIENT_SECRET");
const String _scope = "https://www.googleapis.com/auth/drive.file";
const String _folderMime = "application/vnd.google-apps.folder";

class CloudException implements Exception {
  CloudException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DriveStorage {
  DriveStorage({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;
  String? _token;
  final Map<String, String> _folderIds = {}; // "/D/appdata" -> Drive id

  bool get isLoggedIn => _token != null;

  Map<String, String> get _auth => {"Authorization": "Bearer ${_token!}"};

  Future<void> login() async {
    if (kGoogleClientSecret.isEmpty) {
      throw CloudException("Hiányzik a client secret. Futtasd: ./deploy.sh store");
    }
    final verifier = _random(64);
    final challenge =
        base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll("=", "");
    final state = _random(24);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final redirect = "http://127.0.0.1:${server.port}/";
      final authUrl = Uri.https("accounts.google.com", "/o/oauth2/v2/auth", {
        "client_id": kGoogleClientId,
        "redirect_uri": redirect,
        "response_type": "code",
        "scope": _scope,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
        "state": state,
      });
      await _openBrowser(authUrl);
      final code =
          await _waitForCode(server, state).timeout(const Duration(minutes: 5));

      final res = await _http.post(Uri.https("oauth2.googleapis.com", "/token"), body: {
        "client_id": kGoogleClientId,
        "client_secret": kGoogleClientSecret,
        "code": code,
        "code_verifier": verifier,
        "grant_type": "authorization_code",
        "redirect_uri": redirect,
      });
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200) {
        throw CloudException(
            "Google token hiba: ${body["error_description"] ?? body["error"]}");
      }
      _token = body["access_token"] as String;
    } finally {
      await server.close(force: true);
    }
  }

  Future<void> createFolder(String path) async {
    await _folderId(_segments(path), create: true);
  }

  // Null, ha a fájl nem létezik.
  Future<String?> readText(String path) async {
    final (dirs, name) = _split(path);
    final dirId = await _folderId(dirs, create: false);
    if (dirId == null) return null;
    final fileId = await _findId(name, dirId, folder: false);
    if (fileId == null) return null;
    final res = await _http.get(
      Uri.https("www.googleapis.com", "/drive/v3/files/$fileId", {"alt": "media"}),
      headers: _auth,
    );
    if (res.statusCode != 200) {
      throw CloudException("Letöltési hiba (${res.statusCode})");
    }
    return utf8.decode(res.bodyBytes);
  }

  Future<void> writeText(String path, String content) async {
    final (dirs, name) = _split(path);
    final dirId = (await _folderId(dirs, create: true))!;
    var fileId = await _findId(name, dirId, folder: false);
    if (fileId == null) {
      final created = await _json(
        "POST",
        Uri.https("www.googleapis.com", "/drive/v3/files", {"fields": "id"}),
        {"name": name, "parents": [dirId]},
      );
      fileId = created["id"] as String;
    }
    final res = await _http.patch(
      Uri.https("www.googleapis.com", "/upload/drive/v3/files/$fileId",
          {"uploadType": "media"}),
      headers: {..._auth, "Content-Type": "text/plain; charset=utf-8"},
      body: utf8.encode(content),
    );
    _decode(res);
  }

  // ---- belső segédek ----

  Future<void> _openBrowser(Uri url) async {
    try {
      await Process.run("xdg-open", [url.toString()]);
    } catch (_) {
      throw CloudException("Nyisd meg ezt a linket a böngészőben: $url");
    }
  }

  Future<String> _waitForCode(HttpServer server, String state) async {
    await for (final req in server) {
      final q = req.uri.queryParameters;
      final ok = q["code"] != null && q["state"] == state;
      req.response.headers.contentType = ContentType.html;
      req.response.write(ok
          ? "<html><body>Kész, bezárhatod ezt az ablakot.</body></html>"
          : "<html><body>Hiba a bejelentkezésnél.</body></html>");
      await req.response.close();
      if (q["error"] != null) {
        throw CloudException("Google: ${q["error"]}");
      }
      if (ok) return q["code"]!;
    }
    throw CloudException("A bejelentkezés megszakadt");
  }

  static String _random(int n) {
    const chars =
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~";
    final r = Random.secure();
    return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
  }

  static List<String> _segments(String path) =>
      path.split("/").where((p) => p.isNotEmpty).toList();

  static (List<String>, String) _split(String path) {
    final parts = _segments(path);
    return (parts.sublist(0, parts.length - 1), parts.last);
  }

  Map<String, dynamic> _decode(http.Response res) {
    final body = res.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 300) {
      final err = body["error"];
      final msg = err is Map ? err["message"] : err;
      throw CloudException("Drive hiba (${res.statusCode}): $msg");
    }
    return body;
  }

  Future<Map<String, dynamic>> _json(String method, Uri uri, Map<String, dynamic> body) async {
    final req = http.Request(method, uri)
      ..headers.addAll({..._auth, "Content-Type": "application/json"})
      ..body = jsonEncode(body);
    return _decode(await http.Response.fromStream(await _http.send(req)));
  }

  Future<String?> _findId(String name, String parent, {required bool folder}) async {
    final escaped = name.replaceAll(r"\", r"\\").replaceAll("'", r"\'");
    final q = "name = '$escaped' and '$parent' in parents and trashed = false "
        "and ${folder ? "" : "not "}mimeType = '$_folderMime'";
    final uri = Uri.https("www.googleapis.com", "/drive/v3/files",
        {"q": q, "fields": "files(id)", "spaces": "drive"});
    final body = _decode(await _http.get(uri, headers: _auth));
    final files = body["files"] as List<dynamic>;
    return files.isEmpty ? null : (files.first as Map)["id"] as String;
  }

  // Mappaút → Drive mappa id. create=false esetén null, ha nincs ilyen mappa.
  Future<String?> _folderId(List<String> segs, {required bool create}) async {
    var parent = "root";
    var key = "";
    for (final s in segs) {
      key = "$key/$s";
      final cached = _folderIds[key];
      if (cached != null) {
        parent = cached;
        continue;
      }
      var id = await _findId(s, parent, folder: true);
      if (id == null) {
        if (!create) return null;
        final created = await _json(
          "POST",
          Uri.https("www.googleapis.com", "/drive/v3/files", {"fields": "id"}),
          {"name": s, "mimeType": _folderMime, "parents": [parent]},
        );
        id = created["id"] as String;
      }
      _folderIds[key] = id;
      parent = id;
    }
    return parent;
  }
}
