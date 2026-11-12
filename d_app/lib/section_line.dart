import "package:flutter/material.dart";

// A <section> sor elején álló jelzés; a sor többi része a szakasz címe.
// A záró </section> opcionális.
final _section = RegExp(r"^<section>(.*?)(?:</section>)?$");

// Nem aktuális sor megjelenítése. A <section>-nel kezdődő sor nagy, vastag
// szakaszcímként jelenik meg, minden más sor változatlan szöveg.
TextSpan renderLine(String line, TextStyle base) {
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
  return TextSpan(text: line, style: base);
}
