/* ---- IDEIGLENESEN KIKAPCSOLVA, NINCS HASZNÁLVA ----
   Színek és a régi sorelemző (<c:..> tagek, <section>). A vim_editor.dart
   már nem importálja ezt a fájlt. Visszakapcsoláshoz a kommentet kell kivenni.

import "package:flutter/material.dart";

// ---- színek ----
// Azonos világosság és telítettség, eltérő árnyalat: a színek jól elkülönülnek.

const Map<String, double> _hues = {
  "red": 0,
  "orange": 36,
  "yellow": 72,
  "lime": 108,
  "green": 144,
  "cyan": 180,
  "blue": 216,
  "indigo": 252,
  "purple": 288,
  "pink": 324,
};

// c + billentyű -> színnév (home sor). A cw az alapszínre állít vissza.
const Map<String, String> colorKeys = {
  "a": "red",
  "s": "orange",
  "d": "yellow",
  "f": "lime",
  "g": "green",
  "h": "cyan",
  "j": "blue",
  "k": "indigo",
  "l": "purple",
  ";": "pink",
};

Color? colorOf(String name) {
  final h = _hues[name];
  if (h == null) return null;
  return HSLColor.fromAHSL(1, h, 0.7, 0.62).toColor();
}

// ---- sor elemzése: karakterenkénti attribútumok ----

final _tagRe = RegExp(r"<c:([a-z]+)>|</c>");
const _sectionTag = "<section>";

class CharAttr {
  const CharAttr(this.color, this.bold, this.big);

  final Color? color;
  final bool bold;
  final bool big;

  @override
  bool operator ==(Object other) =>
      other is CharAttr &&
      other.color == color &&
      other.bold == bold &&
      other.big == big;

  @override
  int get hashCode => Object.hash(color, bold, big);
}

class LineInfo {
  LineInfo(this.attrs, this.tagChars, this.endColor);

  final List<CharAttr> attrs;
  final List<bool> tagChars; // elrejthető jelölő karakterek
  final Color? endColor; // a színállapot a sor végén
}

// A <section> sor elején lévő rész a jelzés; a jelzés utáni szöveg félkövér,
// és nagyobb is. A szín-tagek (<c:..>, </c>) állapotot váltanak a sor végéig,
// az állapot a következő sorokra is átmegy.
LineInfo analyzeLine(String line, Color? startColor) {
  final isSection = line.startsWith(_sectionTag);
  final attrs = List<CharAttr>.filled(
    line.length,
    const CharAttr(null, false, false),
  );
  final tagChars = List<bool>.filled(line.length, false);

  var color = startColor;
  var i = 0;
  while (i < line.length) {
    final m = _tagRe.matchAsPrefix(line, i);
    if (m != null) {
      for (var k = m.start; k < m.end; k++) {
        tagChars[k] = true;
        attrs[k] = CharAttr(color, false, false);
      }
      color = m.group(1) == null ? null : colorOf(m.group(1)!);
      i = m.end;
      continue;
    }
    final title = isSection && i >= _sectionTag.length;
    attrs[i] = CharAttr(color, title, title);
    i++;
  }

  if (isSection) {
    for (var k = 0; k < _sectionTag.length; k++) {
      tagChars[k] = true;
    }
  }
  return LineInfo(attrs, tagChars, color);
}

// Az összes sor elemzése, a színállapot soronként tovább viszi.
List<LineInfo> analyzeLines(List<String> lines) {
  final out = <LineInfo>[];
  Color? color;
  for (final line in lines) {
    final info = analyzeLine(line, color);
    out.add(info);
    color = info.endColor;
  }
  return out;
}

// ---- megjelenítés ----

TextStyle attrStyle(TextStyle base, CharAttr a) {
  return base.copyWith(
    color: a.color ?? base.color,
    fontWeight: a.bold ? FontWeight.w700 : base.fontWeight,
    fontSize: a.big ? (base.fontSize ?? 16) * 1.5 : base.fontSize,
  );
}

// Egy sor szövege span-okra bontva. A cursorAt pozícióba (ha van) a
// cursorWidget kerül: blokk módban a karakter helyét foglalja el,
// egyébként a karakter elé kerül.
InlineSpan buildLine({
  required String line,
  required LineInfo info,
  required TextStyle base,
  required bool hideTags,
  int? cursorAt,
  bool cursorIsBlock = false,
  Widget? cursorWidget,
}) {
  final children = <InlineSpan>[];
  final buf = StringBuffer();
  CharAttr? bufAttr;

  void flush() {
    if (buf.isEmpty) return;
    children.add(TextSpan(
      text: buf.toString(),
      style: attrStyle(base, bufAttr!),
    ));
    buf.clear();
  }

  var i = 0;
  while (i <= line.length) {
    if (cursorWidget != null && i == cursorAt) {
      flush();
      children.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: cursorWidget,
      ));
      if (cursorIsBlock) {
        i++;
        continue;
      }
    }
    if (i == line.length) break;
    if (hideTags && info.tagChars[i]) {
      i++;
      continue;
    }
    final a = info.attrs[i];
    if (bufAttr != null && a != bufAttr) flush();
    bufAttr = a;
    buf.write(line[i]);
    i++;
  }
  flush();
  return TextSpan(children: children);
}
*/
