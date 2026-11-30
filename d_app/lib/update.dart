import "dart:convert";

import "package:flutter/material.dart";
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

// Az APK letöltése a böngészőben indul; a telepítést az Android utána kéri.
Future<void> downloadUpdate(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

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
    messenger.showSnackBar(SnackBar(
      content: Text(r.message),
      duration: const Duration(seconds: 8),
      action: url == null
          ? null
          : SnackBarAction(
              label: "Letöltés",
              onPressed: () => downloadUpdate(url),
            ),
    ));
  } catch (e) {
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text("Frissítés hiba: $e")));
  }
}
