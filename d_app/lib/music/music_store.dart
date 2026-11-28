import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter/foundation.dart";
import "package:path_provider/path_provider.dart";

import "../cloud/drive_client.dart";
import "music_model.dart";

// A könyvtár (YouTube-linkek) a Drive "D" mappájában van.
const kMusicLibraryPath = "appdata/zene/library.json";

// A könyvtár betöltése, mentése (Drive) és a helyi letöltések nyilvántartása.
class MusicStore extends ChangeNotifier {
  final List<MusicTrack> tracks = [];
  // dal-id → letöltött hang kiterjesztése (m4a / webm)
  final Map<String, String> _audioExt = {};
  final Set<String> _coverOnDisk = {};
  // a zenei tagek saját készlete (nem a define-tagek)
  final Set<String> tagPool = {};
  DriveClient? _drive;
  String? _dir;
  bool loaded = false;
  bool loading = false;
  String? error;
  Timer? _saveTimer;
  Future<void>? _loadFuture;

  // Egyszer tölt be; hiba esetén a következő híváskor újrapróbálja.
  Future<void> load(DriveClient drive) {
    _drive = drive;
    return _loadFuture ??= _doLoad();
  }

  Future<void> _doLoad() async {
    loading = true;
    notifyListeners();
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory("${support.path}/zene");
      await dir.create(recursive: true);
      _dir = dir.path;
      final raw = await _drive!.read(kMusicLibraryPath);
      tracks.clear();
      tagPool.clear();
      if (raw != null && raw.trim().isNotEmpty) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        for (final t in (m["tracks"] as List? ?? const [])) {
          tracks.add(MusicTrack.fromJson(t as Map<String, dynamic>));
        }
        for (final e in (m["tagPool"] as List? ?? const [])) {
          tagPool.add(e as String);
        }
      }
      for (final t in tracks) {
        tagPool.addAll(t.tags);
      }
      _refreshLocal();
      loaded = true;
      error = null;
    } catch (e) {
      error = "A zenei könyvtár nem tölthető be: $e";
      _loadFuture = null;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _refreshLocal() {
    _audioExt.clear();
    _coverOnDisk.clear();
    for (final t in tracks) {
      for (final ext in const ["m4a", "webm"]) {
        if (File("$_dir/${t.id}.$ext").existsSync()) {
          _audioExt[t.id] = ext;
          break;
        }
      }
      if (File(coverPath(t)).existsSync()) _coverOnDisk.add(t.id);
    }
  }

  // A lejátszó ezt az útvonalat kapja; ha nincs letöltve, az alapértelmezett.
  String audioPath(MusicTrack t) => "$_dir/${t.id}.${_audioExt[t.id] ?? "m4a"}";
  String coverPath(MusicTrack t) => "$_dir/${t.id}.jpg";
  bool hasAudio(MusicTrack t) => _audioExt.containsKey(t.id);
  bool hasCover(MusicTrack t) => _coverOnDisk.contains(t.id);
  String? get dirPath => _dir;

  void markAudio(MusicTrack t, String ext) {
    _audioExt[t.id] = ext;
    notifyListeners();
  }

  void markCover(MusicTrack t) {
    _coverOnDisk.add(t.id);
    notifyListeners();
  }

  List<String> get allTags => tagPool.toList()..sort();

  void addTag(String tag) {
    final t = tag.trim().toLowerCase();
    if (t.isEmpty) return;
    tagPool.add(t);
    _changed();
  }

  void addTrack({
    required String videoId,
    required String title,
    required List<String> tags,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    tagPool.addAll(tags);
    tracks.add(MusicTrack(
      id: "${now.toRadixString(36)}${tracks.length}",
      title: title,
      videoId: videoId,
      tags: tags,
      added: now,
    ));
    _changed();
  }

  void updateTrack(MusicTrack t,
      {required String title, required List<String> tags}) {
    t.title = title;
    t.tags = tags;
    tagPool.addAll(tags);
    _changed();
  }

  // Dal törlése a könyvtárból. A helyi fájlokat a következő szinkron távolítja el.
  void removeTrack(MusicTrack t) {
    tracks.remove(t);
    _changed();
  }

  // A helyi mappában azokat a fájlokat törli, amelyekhez nincs dal a könyvtárban.
  // Csak betöltés után fut, különben a teljes mappa törlődne.
  Future<int> pruneLocal() async {
    final d = _dir;
    if (d == null || !loaded) return 0;
    final keep = {for (final t in tracks) t.id};
    var n = 0;
    await for (final f in Directory(d).list()) {
      if (f is! File) continue;
      final name = f.uri.pathSegments.last;
      final dot = name.indexOf(".");
      final id = dot < 0 ? name : name.substring(0, dot);
      if (!keep.contains(id)) {
        try {
          await f.delete();
          n++;
        } catch (_) {
          // egy fájl hibája nem állítja le a többi törlését
        }
      }
    }
    _refreshLocal();
    notifyListeners();
    return n;
  }

  void recordPlay(MusicTrack t) {
    t.plays++;
    _changed();
  }

  // minden változás után 3 másodperccel mentünk
  void _changed() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 3), flush);
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final d = _drive;
    if (d == null || !loaded) return;
    try {
      await d.write(
        kMusicLibraryPath,
        jsonEncode({
          "v": 1,
          "tracks": [for (final t in tracks) t.toJson()],
          "tagPool": ([...tagPool]..sort()),
        }),
      );
      error = null;
    } catch (e) {
      error = "Mentés sikertelen: $e";
    }
    notifyListeners();
  }
}
