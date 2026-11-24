import "dart:convert";
import "dart:io";

import "package:url_launcher/url_launcher.dart";

// URL megnyitása: a bejelentkezési oldalt így kapja meg a böngésző.
typedef UrlOpener = Future<void> Function(Uri url);

// Alapértelmezett böngésző (mobil, Windows, macOS, és Linuxon is ha nem választasz).
Future<void> defaultOpener(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

// Linuxon telepített böngésző a .desktop fájljából.
class Browser {
  const Browser(this.name, this.exec);

  final String name;
  final String exec;

  Future<void> open(Uri url) async {
    final args = _expand(exec, url.toString());
    if (args.isEmpty) throw StateError("Hibás indítási parancs: $name");
    await Process.start(
      args.first,
      args.sublist(1),
      mode: ProcessStartMode.detached,
    );
  }
}

// Linuxon a telepített böngészők listája; más platformon üres.
Future<List<Browser>> linuxBrowsers() async {
  if (!Platform.isLinux) return [];
  final home = Platform.environment["HOME"] ?? "";
  final dirs = [
    "/usr/share/applications",
    "/usr/local/share/applications",
    "$home/.local/share/applications",
    "/var/lib/flatpak/exports/share/applications",
    "$home/.local/share/flatpak/exports/share/applications",
    "/var/lib/snapd/desktop/applications",
  ];
  final found = <String, Browser>{};
  for (final d in dirs) {
    final dir = Directory(d);
    if (!await dir.exists()) continue;
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith(".desktop")) continue;
      final b = _parseDesktop(await f.readAsString());
      if (b != null) found.putIfAbsent(b.name, () => b);
    }
  }
  return found.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}

Browser? _parseDesktop(String text) {
  String? name;
  String? exec;
  String? categories;
  String? mime;
  var hidden = false;
  var inEntry = false;

  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.startsWith("[")) {
      inEntry = line == "[Desktop Entry]";
      continue;
    }
    if (!inEntry) continue;
    final i = line.indexOf("=");
    if (i < 0) continue;
    final key = line.substring(0, i);
    final val = line.substring(i + 1);
    if (key == "Name") name ??= val;
    if (key == "Exec") exec ??= val;
    if (key == "Categories") categories = val;
    if (key == "MimeType") mime = val;
    if (key == "NoDisplay" || key == "Hidden") {
      if (val == "true") hidden = true;
    }
  }

  if (hidden || name == null || exec == null) return null;
  final isBrowser = (categories ?? "").split(";").contains("WebBrowser") ||
      (mime ?? "").split(";").contains("x-scheme-handler/https");
  return isBrowser ? Browser(name, exec) : null;
}

// Exec= sor argumentumokra bontása, az URL a %u / %U helyére kerül.
List<String> _expand(String exec, String url) {
  final out = <String>[];
  var hasUrl = false;
  for (final tok in _tokenize(exec)) {
    if (tok == "%u" || tok == "%U" || tok == "%f" || tok == "%F") {
      out.add(url);
      hasUrl = true;
      continue;
    }
    final cleaned = tok.replaceAll(RegExp(r"%[a-zA-Z]"), "");
    if (cleaned.isNotEmpty) out.add(cleaned);
  }
  if (!hasUrl) out.add(url);
  return out;
}

// Szóközök mentén bontás, dupla idézőjelen belül nem bont.
List<String> _tokenize(String s) {
  final out = <String>[];
  final buf = StringBuffer();
  var quoted = false;
  var has = false;
  for (final ch in s.split("")) {
    if (ch == '"') {
      quoted = !quoted;
      has = true;
    } else if (ch == " " && !quoted) {
      if (has) out.add(buf.toString());
      buf.clear();
      has = false;
    } else {
      buf.write(ch);
      has = true;
    }
  }
  if (has) out.add(buf.toString());
  return out;
}
