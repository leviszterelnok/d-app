import "dart:convert";

import "package:http/http.dart" as http;

// pCloud API kliens: e-mail + jelszó bejelentkezés (userinfo), mappa, fájl
// olvasás/írás. A tokent csak memóriában tartjuk (prototípus).

class PCloudException implements Exception {
  PCloudException(this.code, this.message);

  final int code;
  final String message;

  @override
  String toString() => "pCloud hiba ($code): $message";
}

class PCloudApi {
  PCloudApi({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;
  String _host = "api.pcloud.com";
  String? _auth;

  bool get isLoggedIn => _auth != null;

  Future<void> login(String email, String password) async {
    final params = {
      "getauth": "1",
      "username": email,
      "password": password,
    };
    Map<String, dynamic> body;
    try {
      body = await _getJson("userinfo", params);
    } on PCloudException catch (e) {
      // Európai fiókok más hoston érhetők el; 2000 = sikertelen belépés.
      if (e.code != 2000) rethrow;
      _host = "eapi.pcloud.com";
      body = await _getJson("userinfo", params);
    }
    _auth = body["auth"] as String;
    if (body["locationid"] == 2) {
      _host = "eapi.pcloud.com";
    }
  }

  void logout() {
    _auth = null;
  }

  Future<void> createFolder(String path) async {
    await _getJson("createfolderifnotexists", {"path": path});
  }

  // Null, ha a fájl nem létezik.
  Future<String?> readText(String path) async {
    try {
      final body = await _getJson("getfilelink", {"path": path});
      final hosts = body["hosts"] as List<dynamic>;
      final filePath = body["path"] as String;
      final res = await _http.get(Uri.https(hosts.first as String, filePath));
      if (res.statusCode != 200) {
        throw PCloudException(res.statusCode, "letöltés sikertelen");
      }
      return utf8.decode(res.bodyBytes);
    } on PCloudException catch (e) {
      if (e.code == 2009) return null; // file not found
      rethrow;
    }
  }

  // path: teljes útvonal fájlnévvel, pl. /D/appdata/napló/napló.txt
  Future<void> writeText(String path, String content) async {
    final slash = path.lastIndexOf("/");
    final dir = path.substring(0, slash);
    final name = path.substring(slash + 1);
    final req = http.MultipartRequest(
      "POST",
      Uri.https(_host, "/uploadfile", {
        "path": dir,
        "filename": name,
        "nopartial": "1",
        "auth": _auth!,
      }),
    );
    req.files.add(http.MultipartFile.fromString("file", content, filename: name));
    final streamed = await _http.send(req);
    final body = jsonDecode(await streamed.stream.bytesToString()) as Map<String, dynamic>;
    _check(body);
  }

  Future<Map<String, dynamic>> _getJson(String method, Map<String, String> params) async {
    final query = {...params, if (_auth != null) "auth": _auth!};
    final res = await _http.get(Uri.https(_host, "/$method", query));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    _check(body);
    return body;
  }

  void _check(Map<String, dynamic> body) {
    final result = body["result"] as int? ?? -1;
    if (result != 0) {
      throw PCloudException(result, body["error"] as String? ?? "ismeretlen hiba");
    }
  }
}
