import "dart:convert";

import "package:http/http.dart" as http;

import "google_session.dart";
import "http_client.dart";

const _folderMime = "application/vnd.google-apps.folder";

// Fájlok a Google Drive "D" mappája alatt. A rel. útvonal a "D"-hez képest
// értendő, pl. "profile/pin.json" → D/profile/pin.json.
class DriveClient {
  DriveClient(this.session);

  final GoogleSession session;
  // teljes útvonal → mappa-id (Future, hogy párhuzamos hívásnál se
  // hozzunk létre kétszer ugyanazt a mappát)
  final Map<String, Future<String>> _folderIds = {};

  Future<Map<String, String>> _auth() async =>
      {"Authorization": "Bearer ${await session.accessToken()}"};

  // Olvasás. Ha a fájl nincs, null.
  Future<String?> read(String rel) async {
    final (dir, name) = _split(rel);
    final parent = await _folder(dir);
    final id = await _findId(name, parent, folder: false);
    if (id == null) return null;
    final res = await sharedHttp.get(
      Uri.https("www.googleapis.com", "/drive/v3/files/$id", {"alt": "media"}),
      headers: await _auth(),
    );
    _check(res);
    return utf8.decode(res.bodyBytes);
  }

  // Bináris letöltés (pl. hanganyag): a választ streamként adja vissza, hogy a
  // hívó követhesse a haladást és megszakíthassa.
  Future<http.StreamedResponse> openMedia(String fileId) async {
    final req = http.Request(
      "GET",
      Uri.https("www.googleapis.com", "/drive/v3/files/$fileId",
          {"alt": "media"}),
    );
    req.headers.addAll(await _auth());
    return sharedHttp.send(req);
  }

  // Írás: a fájlt létrehozza vagy felülírja.
  Future<void> write(String rel, String content) async {
    final (dir, name) = _split(rel);
    final parent = await _folder(dir);
    final id = await _findId(name, parent, folder: false) ??
        await _create(name, parent, folder: false);
    final res = await sharedHttp.patch(
      Uri.https("www.googleapis.com", "/upload/drive/v3/files/$id",
          {"uploadType": "media"}),
      headers: {
        ...await _auth(),
        "Content-Type": "application/json; charset=utf-8",
      },
      body: utf8.encode(content),
    );
    _check(res);
  }

  // "profile/pin.json" → ("D/profile", "pin.json")
  (String, String) _split(String rel) {
    final full = "D/$rel";
    final i = full.lastIndexOf("/");
    return (full.substring(0, i), full.substring(i + 1));
  }

  // Mappa megkeresése vagy létrehozása, a szülőkön végigmenve.
  Future<String> _folder(String full) {
    return _folderIds.putIfAbsent(full, () async {
      try {
        final i = full.lastIndexOf("/");
        final parentId = i < 0 ? "root" : await _folder(full.substring(0, i));
        final name = i < 0 ? full : full.substring(i + 1);
        return await _findId(name, parentId, folder: true) ??
            await _create(name, parentId, folder: true);
      } catch (_) {
        _folderIds.remove(full); // hiba után a következő hívás újrapróbálja
        rethrow;
      }
    });
  }

  Future<String?> _findId(String name, String parentId,
      {required bool folder}) async {
    final safe = name.replaceAll(r"\", r"\\").replaceAll("'", r"\'");
    final mime = folder ? "=" : "!=";
    final q = "name = '$safe' and '$parentId' in parents and trashed = false "
        "and mimeType $mime '$_folderMime'";
    final res = await sharedHttp.get(
      Uri.https("www.googleapis.com", "/drive/v3/files",
          {"q": q, "fields": "files(id)"}),
      headers: await _auth(),
    );
    _check(res);
    final files = (jsonDecode(res.body)["files"] as List?) ?? [];
    return files.isEmpty ? null : files.first["id"] as String;
  }

  Future<String> _create(String name, String parentId,
      {required bool folder}) async {
    final res = await sharedHttp.post(
      Uri.https("www.googleapis.com", "/drive/v3/files", {"fields": "id"}),
      headers: {...await _auth(), "Content-Type": "application/json"},
      body: jsonEncode({
        "name": name,
        "parents": [parentId],
        if (folder) "mimeType": _folderMime,
      }),
    );
    _check(res);
    return jsonDecode(res.body)["id"] as String;
  }

  void _check(http.Response res) {
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError("Drive hiba ${res.statusCode}: ${res.body}");
    }
  }
}
