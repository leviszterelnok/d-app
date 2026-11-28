import "dart:async";
import "dart:io";

import "package:flutter/foundation.dart";
import "package:youtube_explode_dart/youtube_explode_dart.dart";

import "../cloud/http_client.dart";
import "music_model.dart";
import "music_store.dart";

class MusicSyncCancelled implements Exception {
  const MusicSyncCancelled();
}

// Cím lekérése a videó-azonosítóból (a hozzáadó ablak használja).
Future<String> fetchVideoTitle(String videoId) async {
  final yt = YoutubeExplode();
  try {
    final v = await yt.videos.get(VideoId(videoId));
    return v.title;
  } finally {
    yt.close();
  }
}

// Szinkron: a YouTube-videókról letölti a még hiányzó hanganyagot és borítót.
// A párbeszédablak ebből rajzol; a megszakítás azonnal hat.
class MusicSync extends ChangeNotifier {
  MusicSync(this.store);

  final MusicStore store;
  bool running = false;
  bool cancelled = false;
  int total = 0;
  int done = 0;
  int failed = 0;
  int bytes = 0;
  String current = "";
  final List<String> errors = [];
  YoutubeExplode? _yt;
  StreamSubscription<List<int>>? _sub;
  Completer<void>? _pending;

  Future<void> run() async {
    // a könyvtárból törölt dalok helyi fájljai eltűnnek a gépről
    await store.pruneLocal();
    final todo = store.tracks.where((t) => !store.hasAudio(t)).toList();
    running = true;
    cancelled = false;
    total = todo.length;
    done = 0;
    failed = 0;
    bytes = 0;
    errors.clear();
    notifyListeners();
    final yt = YoutubeExplode();
    _yt = yt;

    for (final t in todo) {
      if (cancelled) break;
      current = t.title;
      notifyListeners();
      try {
        final ext = await _downloadAudio(yt, t);
        store.markAudio(t, ext);
        if (!store.hasCover(t)) {
          try {
            await _downloadCover(t);
            store.markCover(t);
          } catch (_) {
            // a borító nem kötelező
          }
        }
      } on MusicSyncCancelled {
        break;
      } catch (e) {
        failed++;
        errors.add("${t.title}: $e");
      }
      done++;
      notifyListeners();
    }

    yt.close();
    _yt = null;
    running = false;
    current = "";
    notifyListeners();
  }

  // Legjobb hangfolyam (mp4 vagy webm), streamelve a fájlba.
  Future<String> _downloadAudio(YoutubeExplode yt, MusicTrack t) async {
    final manifest = await yt.videos.streamsClient.getManifest(VideoId(t.videoId));
    final info = manifest.audioOnly.withHighestBitrate();
    final ext = info.container.name;
    final path = "${store.dirPath}/${t.id}.$ext";
    final part = File("$path.part");
    final sink = part.openWrite();
    final finished = Completer<void>();
    _pending = finished;
    final stream = yt.videos.streamsClient.get(info);
    _sub = stream.listen(
      (chunk) {
        sink.add(chunk);
        bytes += chunk.length;
        notifyListeners();
      },
      onError: (Object e, StackTrace st) {
        if (!finished.isCompleted) finished.completeError(e, st);
      },
      onDone: () {
        if (!finished.isCompleted) finished.complete();
      },
      cancelOnError: true,
    );
    try {
      await finished.future;
      await sink.close();
      await part.rename(path);
      return ext;
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (part.existsSync()) part.deleteSync();
      if (cancelled) throw const MusicSyncCancelled();
      rethrow;
    } finally {
      _sub = null;
      _pending = null;
    }
  }

  Future<void> _downloadCover(MusicTrack t) async {
    final res = await sharedHttp.get(Uri.parse(
        "https://i.ytimg.com/vi/${t.videoId}/hqdefault.jpg"));
    if (res.statusCode != 200) throw StateError("borító HTTP ${res.statusCode}");
    await File(store.coverPath(t)).writeAsBytes(res.bodyBytes);
  }

  void cancel() {
    if (!running) return;
    cancelled = true;
    _sub?.cancel();
    final p = _pending;
    if (p != null && !p.isCompleted) {
      p.completeError(const MusicSyncCancelled());
    }
    _yt?.close();
    notifyListeners();
  }
}
