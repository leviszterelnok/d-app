import "dart:async";
import "dart:math";

import "package:audioplayers/audioplayers.dart";
import "package:flutter/foundation.dart";

import "music_model.dart";
import "music_store.dart";

enum MusicRepeat { off, all, one }

// A lejátszó: sor, következő/előző, keverés, ismétlés, hangerő, sebesség.
// A hang mindig a letöltött fájlból szól (a Drive-ról csak szinkronkor jön).
class MusicPlayer extends ChangeNotifier {
  MusicPlayer(this.store) {
    _subs.add(_player.onPlayerStateChanged.listen((s) {
      playing = s == PlayerState.playing;
      notifyListeners();
    }));
    _subs.add(_player.onPositionChanged.listen((p) {
      position = p;
      notifyListeners();
    }));
    _subs.add(_player.onDurationChanged.listen((d) {
      duration = d;
      notifyListeners();
    }));
    _subs.add(_player.onPlayerComplete.listen((_) => next(auto: true)));
  }

  final MusicStore store;
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];
  final Random _rnd = Random();

  List<MusicTrack> queue = [];
  int index = -1;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  double volume = 0.8;
  double speed = 1.0;
  bool shuffle = false;
  MusicRepeat repeat = MusicRepeat.all;
  String? error;

  MusicTrack? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;

  Future<void> playQueue(List<MusicTrack> list, int i) {
    queue = List<MusicTrack>.of(list);
    index = i;
    return _start();
  }

  Future<void> _start() async {
    final t = current;
    if (t == null) return;
    if (!store.hasAudio(t)) {
      error = "„${t.title}” nincs letöltve. Szinkronizálj.";
      notifyListeners();
      return;
    }
    error = null;
    position = Duration.zero;
    store.recordPlay(t);
    await _player.setVolume(volume);
    await _player.setPlaybackRate(speed);
    await _player.play(DeviceFileSource(store.audioPath(t)));
    notifyListeners();
  }

  Future<void> toggle() async {
    if (current == null) return;
    if (_player.state == PlayerState.paused) {
      await _player.resume();
    } else if (playing) {
      await _player.pause();
    } else {
      await _start();
    }
  }

  Future<void> next({bool auto = false}) async {
    if (queue.isEmpty) return;
    if (auto && repeat == MusicRepeat.one) {
      await _start();
      return;
    }
    int n;
    if (shuffle && queue.length > 1) {
      do {
        n = _rnd.nextInt(queue.length);
      } while (n == index);
    } else {
      n = index + 1;
      if (n >= queue.length) {
        if (auto && repeat == MusicRepeat.off) {
          await stop();
          return;
        }
        n = 0;
      }
    }
    index = n;
    await _start();
  }

  Future<void> prev() async {
    if (queue.isEmpty) return;
    if (position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    index = (index - 1 + queue.length) % queue.length;
    await _start();
  }

  Future<void> seek(Duration d) => _player.seek(d);

  Future<void> stop() async {
    await _player.stop();
    playing = false;
    notifyListeners();
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0.0, 1.0).toDouble();
    await _player.setVolume(volume);
    notifyListeners();
  }

  Future<void> setSpeed(double s) async {
    speed = s;
    await _player.setPlaybackRate(s);
    notifyListeners();
  }

  void cycleRepeat() {
    repeat = MusicRepeat.values[(repeat.index + 1) % MusicRepeat.values.length];
    notifyListeners();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }
}
