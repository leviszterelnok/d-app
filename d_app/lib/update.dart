import "dart:convert";
import "dart:io";

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:http/http.dart" as http;
import "package:path_provider/path_provider.dart";
import "package:url_launcher/url_launcher.dart";

import "cloud/http_client.dart";

// A build-szám a CI-ból jön (--dart-define=BUILD_NUMBER=<run_number>); helyi buildnél 0.
const int kBuildNumber = int.fromEnvironment("BUILD_NUMBER", defaultValue: 0);

// A legutóbbi kiadás (a CI minden main-buildhez "build-<szám>" taget tesz).
const String kReleasesApi =
    "https://api.github.com/repos/leviszterelnok/d-app/releases/latest";

class UpdateResult {
  const UpdateResult(this.message, {this.apkUrl});

  final String message;
  final Uri? apkUrl;
}

Future<UpdateResult> checkForUpdate() async {
  final res = await sharedHttp.get(
    Uri.parse(kReleasesApi),
    headers: {"Accept": "application/vnd.github+json"},
  );
  if (res.statusCode == 404) {
    return UpdateResult(
      "A frissítés-ellenőrzés nem találja a kiadást (404). Telepített build: $kBuildNumber.",
    );
  }
  if (res.statusCode != 200) {
    throw StateError("GitHub HTTP ${res.statusCode}");
  }
  final m = jsonDecode(res.body) as Map<String, dynamic>;
  final tag = (m["tag_name"] as String? ?? "").replaceFirst("build-", "");
  final latest = int.tryParse(tag) ?? 0;
  if (latest <= kBuildNumber) {
    return UpdateResult(
      "Naprakész. Telepített build: $kBuildNumber, legújabb kiadott: $latest.",
    );
  }
  final assets = (m["assets"] as List? ?? const []).cast<Map<String, dynamic>>();
  final apks = assets.where((a) => (a["name"] as String).endsWith(".apk"));
  if (apks.isEmpty) throw StateError("A kiadásban nincs APK");
  return UpdateResult(
    "Új verzió: build $latest (telepített: $kBuildNumber)",
    apkUrl: Uri.parse(apks.first["browser_download_url"] as String),
  );
}

const _updaterChannel = MethodChannel("d_app/updater");

// Androidon: letölti az APK-t az app saját cache-ébe, majd megnyitja a rendszer-telepítőt.
// Más platformon (vagy ha a telepítő nem indul) a böngészős letöltés marad tartalékként.
Future<String> downloadUpdate(Uri url, {void Function(double)? onProgress}) async {
  if (!Platform.isAndroid) {
    await launchUrl(url, mode: LaunchMode.externalApplication);
    return "browser";
  }
  final dir = Directory("${(await getTemporaryDirectory()).path}/updates");
  if (!await dir.exists()) await dir.create(recursive: true);
  final file = File("${dir.path}/d-update.apk");
  final req = http.Request("GET", url);
  final res = await sharedHttp.send(req);
  if (res.statusCode != 200) throw StateError("letöltés HTTP ${res.statusCode}");
  final total = res.contentLength ?? 0;
  var got = 0;
  final sink = file.openWrite();
  await for (final chunk in res.stream) {
    sink.add(chunk);
    got += chunk.length;
    if (total > 0) onProgress?.call(got / total);
  }
  await sink.close();
  final status = await _updaterChannel
      .invokeMethod<String>("installApk", {"path": file.path});
  return status ?? "started";
}

Future<void> runUpdateCheck(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(
    content: Text("Frissítés keresése…"),
    duration: Duration(seconds: 2),
  ));
  try {
    final r = await checkForUpdate();
    if (!context.mounted) return;
    final url = r.apkUrl;
    if (url == null) {
      messenger.showSnackBar(SnackBar(content: Text(r.message)));
      return;
    }
    messenger.showSnackBar(const SnackBar(
      content: Text("Frissítés letöltése…"),
      duration: Duration(seconds: 3),
    ));
    final status = await downloadUpdate(url);
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(
      content: Text(status == "needs_permission"
          ? "Engedélyezd az app telepítését ismeretlen forrásból, majd nyomd újra."
          : "Telepítő megnyitva: ${r.message}"),
      duration: const Duration(seconds: 8),
    ));
  } catch (e) {
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text("Frissítés hiba: $e")));
  }
}
