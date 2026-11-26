import "dart:io";
import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/material.dart";

import "../cloud/drive_client.dart";
import "../config.dart";
import "music_model.dart";
import "music_player.dart";
import "music_store.dart";

// Egyetlen megosztott példány: a könyvtár, a lejátszó és a dal színe az egész
// appban ugyanaz (asztali alsó sáv, mobil mini lejátszó, zene-oldal).
final MusicService kMusic = MusicService();

class MusicService {
  MusicService() {
    player = MusicPlayer(store);
    player.addListener(_onPlayer);
  }

  final MusicStore store = MusicStore();
  late final MusicPlayer player;
  // a játszott dal akcentusszíne (borítóból); alapértelmezés: a D app színe
  final ValueNotifier<Color> tint = ValueNotifier<Color>(kAccent);
  final Map<String, Color> _colors = {};
  String? _tintId;

  Future<void> open(DriveClient drive) => store.load(drive);

  void _onPlayer() {
    final t = player.current;
    if (t == null || t.id == _tintId) return;
    _tintId = t.id;
    colorOf(t).then((c) {
      if (_tintId == t.id) tint.value = c;
    });
  }

  // A borító telített árnyalata. Ha még nincs letöltve a borító, nem gyorsítótárazunk.
  Future<Color> colorOf(MusicTrack t) async {
    final cached = _colors[t.id];
    if (cached != null) return cached;
    if (!store.hasCover(t)) return kAccent;
    var c = kAccent;
    try {
      final bytes = await File(store.coverPath(t)).readAsBytes();
      c = await dominantColor(bytes) ?? kAccent;
    } catch (_) {}
    _colors[t.id] = c;
    return c;
  }
}

// A borító akcentusszínének kinyerése: a telített árnyalatok súlyozott átlaga
// (ugyanaz az algoritmus, mint a webes appban), különben a színátlag.
Future<Color?> dominantColor(Uint8List bytes) async {
  final codec =
      await ui.instantiateImageCodec(bytes, targetWidth: 64, targetHeight: 64);
  final frame = await codec.getNextFrame();
  final data =
      await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) return null;
  final d = data.buffer.asUint8List();
  // 24 árnyalat-sáv: súly, r, g, b
  final hues = List<List<double>>.generate(24, (_) => List<double>.filled(4, 0));
  var n = 0;
  var ar = 0.0, ag = 0.0, ab = 0.0;
  for (var i = 0; i < d.length; i += 4) {
    final r = d[i].toDouble();
    final g = d[i + 1].toDouble();
    final b = d[i + 2].toDouble();
    final mx = max(r, max(g, b));
    final mn = min(r, min(g, b));
    final dl = mx - mn;
    n++;
    ar += r;
    ag += g;
    ab += b;
    final v = mx / 255;
    final s = mx == 0 ? 0.0 : dl / mx;
    if (v < 0.2 || s < 0.25 || dl == 0) continue;
    var h = mx == r
        ? ((g - b) / dl) % 6
        : mx == g
            ? (b - r) / dl + 2
            : (r - g) / dl + 4;
    h = (h * 60 + 360) % 360;
    final bin = (h / 15).floor().clamp(0, 23).toInt();
    final w = s * s * (0.4 + v);
    final e = hues[bin];
    e[0] += w;
    e[1] += r * w;
    e[2] += g * w;
    e[3] += b * w;
  }
  if (n == 0) return null;
  var best = hues[0];
  for (final e in hues) {
    if (e[0] > best[0]) best = e;
  }
  if (best[0] > 8) {
    return Color.fromARGB(255, _ch(best[1] / best[0]), _ch(best[2] / best[0]),
        _ch(best[3] / best[0]));
  }
  return Color.fromARGB(255, _ch(ar / n), _ch(ag / n), _ch(ab / n));
}

// 0–255 egész csatorna-érték
int _ch(double v) => v.round().clamp(0, 255).toInt();
