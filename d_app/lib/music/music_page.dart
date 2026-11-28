import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "../cloud/drive_client.dart";
import "../config.dart";
import "../define_ui.dart";
import "../ui.dart";
import "music_dialogs.dart";
import "music_model.dart";
import "music_player.dart";
import "music_service.dart";
import "music_store.dart";
import "music_widgets.dart";

const _tabs = ["Főoldal", "Összes zene", "Letöltés", "Toplista"];
const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

// A zene-oldal: könyvtár, keresés, tagszűrés, lejátszó-panel.
// Ugyanez az oldal az asztali lapon és a mobilon is.
class MusicPage extends StatefulWidget {
  const MusicPage({super.key, required this.drive});

  final DriveClient drive;

  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  final FocusNode _node = FocusNode(debugLabel: "music");
  final FocusNode _searchNode = FocusNode(debugLabel: "music-search");
  final TextEditingController _search = TextEditingController();
  int _tab = 0;
  final Set<String> _tagFilter = {};
  int _sel = 0;
  List<MusicTrack> _list = [];

  @override
  void initState() {
    super.initState();
    kMusic.open(widget.drive);
  }

  @override
  void dispose() {
    _node.dispose();
    _searchNode.dispose();
    _search.dispose();
    super.dispose();
  }

  List<MusicTrack> _visible(MusicStore s) {
    var list = s.tracks.toList();
    if (_tab == 2) list = list.where(s.hasAudio).toList();
    if (_tagFilter.isNotEmpty) {
      list = list.where((t) => _tagFilter.every(t.tags.contains)).toList();
    }
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list
          .where((t) =>
              t.title.toLowerCase().contains(q) ||
              t.tags.any((g) => g.toLowerCase().contains(q)))
          .toList();
    }
    if (_tab == 0) {
      list.sort((a, b) => b.plays.compareTo(a.plays));
      if (list.length > 12) list = list.sublist(0, 12);
    } else if (_tab == 3) {
      list.sort((a, b) => b.plays.compareTo(a.plays));
    } else {
      list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    return list;
  }

  void _seekBy(int secs) {
    final p = kMusic.player;
    final target = p.position + Duration(seconds: secs);
    p.seek(target < Duration.zero ? Duration.zero : target);
  }

  // Billentyűk: szóköz szünet, N/P következő/előző, ←/→ tekerés, ↑/↓ vagy J/K
  // lista, Enter lejátszás, S keverés, R ismétlés, -/= hangerő, T tagek, / keresés.
  // igaz, ha egy szövegmező (keresés, tag-szerkesztő) a fókuszban van
  bool _typing() {
    final pf = FocusManager.instance.primaryFocus;
    final ctx = pf?.context;
    return ctx != null && ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // ha szövegmező (keresés, tag-szerkesztő) a fókuszban, a betűk oda mennek;
    // csak az Esc vissza viszi a fókuszt a listára
    if (!_node.hasPrimaryFocus) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _node.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final hk = HardwareKeyboard.instance;
    if (hk.isControlPressed || hk.isAltPressed || hk.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final k = event.logicalKey;
    final p = kMusic.player;
    final n = _list.length;
    if (k == LogicalKeyboardKey.space) {
      p.toggle();
    } else if (k == LogicalKeyboardKey.keyN) {
      p.next();
    } else if (k == LogicalKeyboardKey.keyP) {
      p.prev();
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _seekBy(5);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _seekBy(-5);
    } else if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.keyJ) {
      setState(() => _sel = n == 0 ? 0 : (_sel + 1) % n);
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyK) {
      setState(() => _sel = n == 0 ? 0 : (_sel - 1 + n) % n);
    } else if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (n > 0) p.playQueue(_list, _sel);
    } else if (k == LogicalKeyboardKey.keyS) {
      p.toggleShuffle();
    } else if (k == LogicalKeyboardKey.keyR) {
      p.cycleRepeat();
    } else if (k == LogicalKeyboardKey.minus) {
      p.setVolume(p.volume - 0.05);
    } else if (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.numpadAdd) {
      p.setVolume(p.volume + 0.05);
    } else if (k == LogicalKeyboardKey.keyT) {
      if (n > 0) showTrackDialog(context, edit: _list[_sel]);
    } else if (k == LogicalKeyboardKey.slash || k == LogicalKeyboardKey.keyF) {
      _searchNode.requestFocus();
    } else if (k == LogicalKeyboardKey.escape) {
      _node.requestFocus();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([kMusic.store, kMusic.player]),
      builder: (context, _) {
        final s = kMusic.store;
        final p = kMusic.player;
        final list = _visible(s);
        _list = list;
        if (_sel >= list.length) _sel = list.isEmpty ? 0 : list.length - 1;
        return Focus(
          focusNode: _node,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) {
              // szövegmezőbe koppintásnál a fókusz marad a mezőn (különben bezárul a billentyűzet)
              if (!_typing()) _node.requestFocus();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(s),
                  const SizedBox(height: 10),
                  _searchField(cs),
                  const SizedBox(height: 10),
                  _tabRow(cs),
                  const SizedBox(height: 8),
                  _tagRow(s),
                  if (p.current != null) ...[
                    const SizedBox(height: 12),
                    _nowPlaying(cs, p),
                  ],
                  if (s.error != null || p.error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      s.error ?? p.error!,
                      style: TextStyle(color: cs.error, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Expanded(child: _body(cs, s, p, list)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(MusicStore s) => Row(
        children: [
          const Text(
            "Zene",
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          IconButton(
            tooltip: "Szinkron (letöltés a Drive-ról)",
            icon: const Icon(Icons.sync),
            onPressed: () => confirmAndSync(context, widget.drive),
          ),
          IconButton(
            tooltip: "Dal hozzáadása",
            icon: const Icon(Icons.add),
            onPressed: () => showTrackDialog(context),
          ),
        ],
      );

  Widget _searchField(ColorScheme cs) => TextField(
        controller: _search,
        focusNode: _searchNode,
        onChanged: (_) => setState(() => _sel = 0),
        decoration: InputDecoration(
          hintText: "Keresés cím vagy tag alapján (/)",
          isDense: true,
          prefixIcon: const Icon(Icons.search, size: 18),
          filled: true,
          fillColor: cs.surfaceContainer,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
      );

  Widget _tabRow(ColorScheme cs) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < _tabs.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _pill(cs, _tabs[i], _tab == i, () {
                  setState(() {
                    _tab = i;
                    _sel = 0;
                  });
                }),
              ),
          ],
        ),
      );

  Widget _pill(ColorScheme cs, String label, bool on, VoidCallback onTap) =>
      InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: on ? kAccent : cs.surfaceContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: on ? Colors.black : cs.onSurface,
            ),
          ),
        ),
      );

  // a define-stílusú tag-szerkesztő, a zenei tagek saját készletével
  Widget _tagRow(MusicStore s) => TagEditor(
        selected: _tagFilter.toList(),
        all: s.tagPool,
        onAdd: (t) => setState(() {
          _tagFilter.add(t);
          _sel = 0;
        }),
        onRemove: (t) => setState(() {
          _tagFilter.remove(t);
          _sel = 0;
        }),
        onCreate: (t) {
          s.addTag(t);
          setState(() {
            _tagFilter.add(t);
            _sel = 0;
          });
        },
      );

  Widget _nowPlaying(ColorScheme cs, MusicPlayer p) {
    final t = p.current!;
    final dur = p.duration.inMilliseconds;
    final posV = dur > 0 ? p.position.inMilliseconds.clamp(0, dur).toDouble() : 0.0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: surfaceDecoration(cs, radius: 14, shadow: false),
      child: Column(
        children: [
          Row(
            children: [
              MusicCover(t, size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "${fmtTime(p.position)} / ${fmtTime(p.duration)}",
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Slider(
            value: posV,
            max: dur > 0 ? dur.toDouble() : 1,
            onChanged: dur > 0
                ? (double v) => p.seek(Duration(milliseconds: v.round()))
                : null,
          ),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: "Keverés (S)",
                onPressed: () => p.toggleShuffle(),
                icon: Icon(Icons.shuffle,
                    color: p.shuffle ? kAccent : cs.onSurfaceVariant),
              ),
              IconButton(
                tooltip: "Előző (P)",
                onPressed: () => p.prev(),
                icon: const Icon(Icons.skip_previous),
              ),
              IconButton.filled(
                tooltip: "Lejátszás / szünet (Szóköz)",
                onPressed: () => p.toggle(),
                icon: Icon(p.playing ? Icons.pause : Icons.play_arrow),
              ),
              IconButton(
                tooltip: "Következő (N)",
                onPressed: () => p.next(),
                icon: const Icon(Icons.skip_next),
              ),
              IconButton(
                tooltip: "Ismétlés (R)",
                onPressed: () => p.cycleRepeat(),
                icon: Icon(
                  p.repeat == MusicRepeat.one ? Icons.repeat_one : Icons.repeat,
                  color: p.repeat == MusicRepeat.off ? cs.onSurfaceVariant : kAccent,
                ),
              ),
              TextButton(
                onPressed: () => p.setSpeed(_nextSpeed(p.speed)),
                child: Text("${p.speed}×"),
              ),
              SizedBox(
                width: 110,
                child: Slider(
                  value: p.volume,
                  onChanged: (v) => p.setVolume(v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  double _nextSpeed(double s) {
    final i = _speeds.indexOf(s);
    return _speeds[(i + 1) % _speeds.length];
  }

  Widget _body(ColorScheme cs, MusicStore s, MusicPlayer p, List<MusicTrack> list) {
    if (!s.loaded) {
      if (s.loading) return const Center(child: CircularProgressIndicator());
      return Center(
        child: FilledButton(
          onPressed: () => kMusic.open(widget.drive),
          child: const Text("Újrapróbálás"),
        ),
      );
    }
    if (list.isEmpty) {
      return Center(
        child: Text(
          s.tracks.isEmpty
              ? "Még nincs dal. Adj hozzá egyet a + gombbal."
              : "Nincs találat.",
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }
    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (context, i) {
        final t = list[i];
        return _TrackRow(
          track: t,
          selected: i == _sel,
          playing: p.current?.id == t.id && p.playing,
          downloaded: s.hasAudio(t),
          onTap: () {
            setState(() => _sel = i);
            p.playQueue(list, i);
          },
          onLong: () => showTrackDialog(context, edit: t),
        );
      },
    );
  }
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.track,
    required this.selected,
    required this.playing,
    required this.downloaded,
    required this.onTap,
    required this.onLong,
  });

  final MusicTrack track;
  final bool selected;
  final bool playing;
  final bool downloaded;
  final VoidCallback onTap;
  final VoidCallback onLong;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      onLongPress: onLong,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        margin: const EdgeInsets.only(bottom: 4),
        decoration: selected ? selectedTileDecoration() : null,
        child: Row(
          children: [
            MusicCover(track),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: playing ? kAccent : cs.onSurface,
                    ),
                  ),
                  if (track.tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final g in track.tags.take(4)) TagPill(g),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              downloaded ? Icons.download_done : Icons.cloud_outlined,
              size: 18,
              color: downloaded ? kAccent : cs.onSurfaceVariant,
            ),
            SizedBox(
              width: 44,
              child: Text(
                "${track.plays}×",
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
