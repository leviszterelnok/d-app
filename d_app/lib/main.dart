import "package:flutter/material.dart";

import "app.dart";

void main() {
  // Release módban a hibás widget szürke doboz lenne: itt kiírjuk a hibát
  // (kijelölhető), hogy át lehessen küldeni.
  ErrorWidget.builder = (details) => Directionality(
        textDirection: TextDirection.ltr,
        child: Material(
          color: const Color(0xFF7F1D1D),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                "${details.exceptionAsString()}\n\n"
                "${(details.stack?.toString() ?? "").split("\n").take(10).join("\n")}",
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ),
        ),
      );
  runApp(const MyApp());
}
