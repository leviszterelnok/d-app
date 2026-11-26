import "package:flutter/material.dart";

import "config.dart";

// Közös megjelenés: meleg, sötét felületek rétegekben (háttér -> kártya ->
// emelt elem), finom keret és puha árnyék a mélységhez, nagy lekerekítés.

const double kRadius = 18;

ColorScheme buildDarkScheme() {
  final base =
      ColorScheme.fromSeed(seedColor: kAccent, brightness: Brightness.dark);
  return base.copyWith(
    primary: kAccent,
    onPrimary: Colors.black,
    surface: const Color(0xFF1C1C1B),
    surfaceContainerLowest: const Color(0xFF171716),
    surfaceContainerLow: const Color(0xFF222221),
    surfaceContainer: const Color(0xFF292927),
    surfaceContainerHigh: const Color(0xFF30302E),
    surfaceContainerHighest: const Color(0xFF383836),
    onSurface: const Color(0xFFECEBE6),
    onSurfaceVariant: const Color(0xFFA5A39B),
    outline: const Color(0xFF5C5B57),
    outlineVariant: const Color(0xFF42413E),
  );
}

List<BoxShadow> softShadow({double blur = 26, double dy = 8, double alpha = 0.4}) =>
    [
      BoxShadow(
        color: Colors.black.withValues(alpha: alpha),
        blurRadius: blur,
        offset: Offset(0, dy),
      ),
    ];

// emelt felület: szín + finom világos keret + árnyék
BoxDecoration surfaceDecoration(
  ColorScheme cs, {
  Color? color,
  double radius = kRadius,
  bool shadow = true,
}) =>
    BoxDecoration(
      color: color ?? cs.surfaceContainer,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      boxShadow: shadow ? softShadow() : null,
    );

// a kiválasztott elem: halvány kiemelés-színű lekerekített csempe
BoxDecoration selectedTileDecoration({double radius = 12}) => BoxDecoration(
      color: kAccent.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: kAccent.withValues(alpha: 0.35)),
    );

InputDecoration fieldDecoration(
  ColorScheme cs, {
  String? hint,
  String? label,
  String? error,
  String? helper,
  Widget? suffix,
}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    filled: true,
    fillColor: cs.surfaceContainerLowest,
    hintText: hint,
    labelText: label,
    errorText: error,
    helperText: helper,
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: b(Colors.white.withValues(alpha: 0.07)),
    enabledBorder: b(Colors.white.withValues(alpha: 0.07)),
    focusedBorder: b(kAccent.withValues(alpha: 0.8), 1.5),
    errorBorder: b(cs.error),
    focusedErrorBorder: b(cs.error, 1.5),
  );
}

// kis fogantyú (a felugró lapok tetején)
class GrabHandle extends StatelessWidget {
  const GrabHandle({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(2),
        ),
      );
}

String colorToHex(int argb) =>
    argb.toRadixString(16).padLeft(8, "0").substring(2).toUpperCase();

// ---- szabad színválasztó: telítettség/fényesség négyzet + árnyalat sáv + hex ----

Future<int?> showColorPickerDialog(BuildContext context, int initial) {
  return showDialog<int>(
    context: context,
    builder: (ctx) => _ColorPickerDialog(initial: initial),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({required this.initial});

  final int initial;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late double _h;
  late double _s;
  late double _v;
  late final TextEditingController _hex;

  @override
  void initState() {
    super.initState();
    final c = HSVColor.fromColor(Color(widget.initial));
    _h = c.hue;
    _s = c.saturation;
    _v = c.value;
    _hex = TextEditingController(text: colorToHex(widget.initial));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  Color get _color => HSVColor.fromAHSV(1, _h, _s, _v).toColor();

  void _changed() {
    _hex.text = colorToHex(_color.toARGB32());
    setState(() {});
  }

  void _svAt(Offset p, Size size) {
    _s = (p.dx / size.width).clamp(0.0, 1.0).toDouble();
    _v = (1 - p.dy / size.height).clamp(0.0, 1.0).toDouble();
    _changed();
  }

  void _hueAt(Offset p, Size size) {
    _h = ((p.dx / size.width) * 360).clamp(0.0, 359.9).toDouble();
    _changed();
  }

  void _hexTyped(String t) {
    final s = t.trim().replaceAll("#", "");
    if (s.length != 6) return;
    final n = int.tryParse(s, radix: 16);
    if (n == null) return;
    final c = HSVColor.fromColor(Color(0xFF000000 | n));
    setState(() {
      _h = c.hue;
      _s = c.saturation;
      _v = c.value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hueColor = HSVColor.fromAHSV(1, _h, 1, 1).toColor();
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        decoration: surfaceDecoration(cs, color: cs.surfaceContainerHigh, radius: 24),
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text("Szín",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            // telítettség (vízszintes) és fényesség (függőleges)
            LayoutBuilder(builder: (ctx, c) {
              final size = Size(c.maxWidth, 180);
              return GestureDetector(
                onPanDown: (d) => _svAt(d.localPosition, size),
                onPanUpdate: (d) => _svAt(d.localPosition, size),
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                  colors: [Colors.white, hueColor]),
                            ),
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Colors.black],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: _s * size.width - 11,
                        top: (1 - _v) * size.height - 11,
                        child: IgnorePointer(
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: _color,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                              boxShadow: softShadow(blur: 6, dy: 2, alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 16),
            // árnyalat
            LayoutBuilder(builder: (ctx, c) {
              final size = Size(c.maxWidth, 22);
              return GestureDetector(
                onPanDown: (d) => _hueAt(d.localPosition, size),
                onPanUpdate: (d) => _hueAt(d.localPosition, size),
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            gradient: const LinearGradient(colors: [
                              Color(0xFFFF0000),
                              Color(0xFFFFFF00),
                              Color(0xFF00FF00),
                              Color(0xFF00FFFF),
                              Color(0xFF0000FF),
                              Color(0xFFFF00FF),
                              Color(0xFFFF0000),
                            ]),
                          ),
                        ),
                      ),
                      Positioned(
                        left: (_h / 360) * size.width - 11,
                        top: 0,
                        child: IgnorePointer(
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: hueColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                              boxShadow: softShadow(blur: 6, dy: 2, alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _color,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _hex,
                    maxLength: 7,
                    autocorrect: false,
                    onChanged: _hexTyped,
                    buildCounter: (_,
                            {required currentLength,
                            required isFocused,
                            maxLength}) =>
                        null,
                    decoration: fieldDecoration(cs, hint: "RRGGBB")
                        .copyWith(prefixText: "#"),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("Mégse"),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kAccent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () =>
                      Navigator.of(context).pop(_color.toARGB32()),
                  child: const Text("Kész",
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
