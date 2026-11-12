import "package:flutter/material.dart";

// Egy sor markdown-renderelése (élő előnézet). Az aktuális sort a szerkesztő
// nyersen mutatja, a többi sort ez a függvény alakítja TextSpan-né.

final _heading = RegExp(r"^(#{1,6})\s+(.*)$");
final _bullet = RegExp(r"^(\s*)[-*]\s+(.*)$");
final _inline = RegExp(r"\*\*(.+?)\*\*|\*(.+?)\*|`([^`]+)`");
final _section = RegExp(r"^<section>(.*)</section>$");

// Címsor-szint szerinti méretszorzó: # a legkisebb, ### a legnagyobb.
double headingScale(String line) {
  final m = _heading.firstMatch(line);
  if (m == null) return 1;
  return switch (m.group(1)!.length) {
    1 => 1.2,
    2 => 1.4,
    3 => 1.7,
    _ => 1.0,
  };
}

TextSpan renderMarkdownLine(String line, TextStyle base, ColorScheme cs) {
  var text = line;
  var style = base;

  // <section>Cím</section> sor: nagy, vastag szakaszcím
  final sec = _section.firstMatch(line);
  if (sec != null) {
    return TextSpan(
      text: sec.group(1),
      style: base.copyWith(
        fontSize: (base.fontSize ?? 16) * 1.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  final h = _heading.firstMatch(line);
  if (h != null) {
    // a "# " jelölő eltűnik, a címsor nagyobb és vastagabb
    text = h.group(2)!;
    style = base.copyWith(
      fontSize: (base.fontSize ?? 16) * headingScale(line),
      fontWeight: FontWeight.w700,
    );
  } else {
    final b = _bullet.firstMatch(line);
    if (b != null) {
      text = "${b.group(1)}• ${b.group(2)}";
    }
  }

  final spans = <InlineSpan>[];
  var last = 0;
  for (final m in _inline.allMatches(text)) {
    if (m.start > last) {
      spans.add(TextSpan(text: text.substring(last, m.start)));
    }
    if (m.group(1) != null) {
      spans.add(TextSpan(
        text: m.group(1),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ));
    } else if (m.group(2) != null) {
      spans.add(TextSpan(
        text: m.group(2),
        style: const TextStyle(fontStyle: FontStyle.italic),
      ));
    } else {
      spans.add(TextSpan(
        text: m.group(3),
        style: TextStyle(
          fontFamily: "monospace",
          backgroundColor: cs.surfaceContainerHighest,
        ),
      ));
    }
    last = m.end;
  }
  if (last < text.length) {
    spans.add(TextSpan(text: text.substring(last)));
  }

  return TextSpan(style: style, children: spans);
}
