import "dart:async";
import "dart:io";

import "package:flutter/foundation.dart";

import "../cloud/drive_client.dart";
import "music_model.dart";
import "music_store.dart";

class MusicSyncCancelled implements Exception {
  const MusicSyncCancelled();
}

// Szinkron: a Drive-linkekről letölti a még hiányzó dalokat a gépre.
// A párbeszédablak ebből az objektumból rajzol; a megszakítás azonnal hat.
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
  StreamSubscription<List<int>>? _sub;
  Completer<void>? _pending;

  Future<void> run(DriveClient drive) async {
    final todo = store.tracks.where((t) => !store.hasAudio(t)).toList();
    running = true;
    cancelled = false;
    total = todo.length;
    done = 0;
    failed = 0;
    bytes = 0;
    errors.clear();
    notifyListeners();

    for (final t in todo) {
      if (cancelled) break;
      current = t.title;
      notifyListeners();
      try {
        await _fetch(drive, t.audioId, store.audioPath(t));
        store.markAudio(t);
        final cover = t.coverId;
        if (cover != null && !store.hasCover(t) && !cancelled) {
          try {
            await _fetch(drive, cover, store.coverPath(t));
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

    running = false;
    current = "";
    notifyListeners();
  }

  Future<void> _fetch(DriveClient drive, String fileId, String path) async {
    final res = await drive.openMedia(fileId);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      await res.stream.drain<void>();
      throw StateError("HTTP ${res.statusCode}");
    }
    final part = File("$path.part");
    final sink = part.openWrite();
    final finished = Completer<void>();
    _pending = finished;
    _sub = res.stream.listen(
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

  void cancel() {
    if (!running) return;
    cancelled = true;
    _sub?.cancel();
    final p = _pending;
    if (p != null && !p.isCompleted) {
      p.completeError(const MusicSyncCancelled());
    }
    notifyListeners();
  }
}
