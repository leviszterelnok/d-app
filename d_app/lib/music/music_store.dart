import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter/foundation.dart";
import "package:path_provider/path_provider.dart";

import "../cloud/drive_client.dart";
import "music_model.dart";

// A könyvtár (csak linkek) a Drive "D" mappájában van.
const kMusicLibraryPath = "appdata/zene/library.json";

// A könyvtár betöltése, mentése (Drive), és a helyi letöltések nyilvántartása.
class MusicStore extends ChangeNotifier {
  final List<MusicTrack> tracks = [];
  final Set<String> _downloaded = {};
  final Set<String> _coverOnDisk = {};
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
      if (raw != null && raw.trim().isNotEmpty) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        for (final t in (m["tracks"] as List? ?? const [])) {
          tracks.add(MusicTrack.fromJson(t as Map<String, dynamic>));
        }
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
    _downloaded.clear();
    _coverOnDisk.clear();
    for (final t in tracks) {
      if (File(audioPath(t)).existsSync()) _downloaded.add(t.id);
      if (t.coverId != null && File(coverPath(t)).existsSync()) {
        _coverOnDisk.add(t.id);
      }
    }
  }

  String audioPath(MusicTrack t) => "$_dir/${t.id}.mp3";
  String coverPath(MusicTrack t) => "$_dir/${t.id}.jpg";
  bool hasAudio(MusicTrack t) => _downloaded.contains(t.id);
  bool hasCover(MusicTrack t) => _coverOnDisk.contains(t.id);

  void markAudio(MusicTrack t) {
    _downloaded.add(t.id);
    notifyListeners();
  }

  void markCover(MusicTrack t) {
    _coverOnDisk.add(t.id);
    notifyListeners();
  }

  List<String> get allTags {
    final s = <String>{};
    for (final t in tracks) {
      s.addAll(t.tags);
    }
    return s.toList()..sort();
  }

  void addTrack({
    required String audioId,
    required String title,
    String? coverId,
    required List<String> tags,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    tracks.add(MusicTrack(
      id: "${now.toRadixString(36)}${tracks.length}",
      title: title,
      audioId: audioId,
      coverId: coverId,
      tags: tags,
      added: now,
    ));
    _changed();
  }

  void updateTrack(MusicTrack t,
      {required String title, required List<String> tags}) {
    t.title = title;
    t.tags = tags;
    _changed();
  }

  void recordPlay(MusicTrack t) {
    t.plays++;
    _changed();
  }

  // minden változás után 3 másodperccel mentünk (a lejátszás-számlálót is)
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
        }),
      );
      error = null;
    } catch (e) {
      error = "Mentés sikertelen: $e";
    }
    notifyListeners();
  }
}
