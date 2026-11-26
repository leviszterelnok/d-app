import "dart:io";
import "dart:math";

import "package:flutter/material.dart";

import "../config.dart";
import "../ui.dart";
import "music_model.dart";
import "music_service.dart";

// Tag színe a szövegből (mindig ugyanaz a szín ugyanarra a tagre).
Color tagColor(String tag) {
  var h = 0;
  for (final c in tag.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(1, (h % 360).toDouble(), 0.6, 0.55).toColor();
}

String fmtTime(Duration d) {
  final s = d.inSeconds;
  return "${s ~/ 60}:${(s % 60).toString().padLeft(2, "0")}";
}

// Színezett tag-pill. onRemove esetén × gombbal, onTap esetén kattintható.
class TagPill extends StatelessWidget {
  const TagPill(
    this.text, {
    super.key,
    this.onTap,
    this.onRemove,
    this.selected = false,
  });

  final String text;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = tagColor(text);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(10, 3, onRemove == null ? 10 : 4, 3),
        decoration: BoxDecoration(
          color: c.withValues(alpha: selected ? 0.55 : 0.2),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.92),
              ),
            ),
            if (onRemove != null)
              InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(999),
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close, size: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// Borító (letöltött kép, különben jelölő). Csak a letöltött képet olvassa.
class MusicCover extends StatelessWidget {
  const MusicCover(this.track, {super.key, this.size = 44, this.radius = 6});

  final MusicTrack? track;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = track;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: (t != null && kMusic.store.hasCover(t))
            ? Image.file(
                File(kMusic.store.coverPath(t)),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => _placeholder(cs),
              )
            : _placeholder(cs),
      ),
    );
  }

  Widget _placeholder(ColorScheme cs) => ColoredBox(
        color: cs.surfaceContainerHighest,
        child: Icon(Icons.music_note,
            size: size * 0.45, color: cs.onSurfaceVariant),
      );
}

// A vizualizátor. A hangból nincs spektrum (az audioplayers nem ad ki adatot),
// ezért az oszlopok a lejátszás állapotából animálódnak.
class MusicVisualizer extends StatefulWidget {
  const MusicVisualizer({super.key, required this.color, required this.active});

  final Color color;
  final bool active;

  @override
  State<MusicVisualizer> createState() => _MusicVisualizerState();
}

class _MusicVisualizerState extends State<MusicVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant MusicVisualizer old) {
    super.didUpdateWidget(old);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => CustomPaint(
        painter: _BarsPainter(_ctrl.value, widget.color, widget.active),
        size: Size.infinite,
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.t, this.color, this.active);

  final double t;
  final Color color;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 48;
    const gap = 2.0;
    final w = (size.width - gap * (n - 1)) / n;
    final paint = Paint()
      ..color = color.withValues(alpha: active ? 0.38 : 0.12);
    for (var i = 0; i < n; i++) {
      final ph = i * 0.73;
      final a = active
          ? (0.5 + 0.5 * sin(2 * pi * (t * 3 + ph))) *
              (0.6 + 0.4 * sin(2 * pi * (t * 7 + ph * 1.7)))
          : 0.0;
      final h = size.height * (0.08 + 0.92 * a.clamp(0.0, 1.0));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (w + gap), size.height - h, w, h),
          const Radius.circular(1),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.t != t || old.color != color || old.active != active;
}

// Asztali alsó sáv: hátul a vizualizátor a dal színével, középen a dal neve,
// elöl a vim-státuszsor (átlátszó háttérrel, ha szól a zene).
class MusicBottomBar extends StatelessWidget {
  const MusicBottomBar({super.key, required this.statusBar});

  // a státuszsor építője; a paraméter true, ha a háttér átlátszó legyen
  final Widget? Function(bool transparent) statusBar;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = kMusic.player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final t = p.current;
        final playing = t != null;
        return ValueListenableBuilder<Color>(
          valueListenable: kMusic.tint,
          builder: (context, color, _) => SizedBox(
            height: 24,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(color: cs.surfaceContainerHighest),
                ),
                if (playing)
                  Positioned.fill(
                    child: MusicVisualizer(color: color, active: p.playing),
                  ),
                if (playing)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 220),
                      child: Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: statusBar(playing) ?? const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// Mobil mini lejátszó: a képernyő alján, a billentyűzet nélkül. Koppintásra
// megnyílik a zene-oldal.
class MusicMiniBar extends StatelessWidget {
  const MusicMiniBar({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = kMusic.player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final t = p.current;
        if (t == null) return const SizedBox.shrink();
        final dur = p.duration.inMilliseconds;
        final frac = dur > 0
            ? (p.position.inMilliseconds / dur).clamp(0.0, 1.0).toDouble()
            : 0.0;
        return ValueListenableBuilder<Color>(
          valueListenable: kMusic.tint,
          builder: (context, color, _) => Material(
            type: MaterialType.transparency,
            child: Container(
              decoration: surfaceDecoration(cs, radius: 16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onOpen,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LinearProgressIndicator(
                      value: frac,
                      minHeight: 2,
                      color: color,
                      backgroundColor: Colors.transparent,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                      child: Row(
                        children: [
                          MusicCover(t, size: 40),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                          IconButton(
                            tooltip: p.playing ? "Szünet" : "Lejátszás",
                            onPressed: () => p.toggle(),
                            icon: Icon(
                                p.playing ? Icons.pause : Icons.play_arrow),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
