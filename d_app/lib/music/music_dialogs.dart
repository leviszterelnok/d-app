import "package:flutter/material.dart";

import "../cloud/drive_client.dart";
import "../define_ui.dart";
import "../ui.dart";
import "music_model.dart";
import "music_service.dart";
import "music_sync.dart";
import "music_widgets.dart";

// Dal hozzáadása (Drive-link + cím + tagek), vagy meglévő dal szerkesztése.
Future<void> showTrackDialog(BuildContext context, {MusicTrack? edit}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _TrackDialog(edit: edit),
  );
}

class _TrackDialog extends StatefulWidget {
  const _TrackDialog({this.edit});

  final MusicTrack? edit;

  @override
  State<_TrackDialog> createState() => _TrackDialogState();
}

class _TrackDialogState extends State<_TrackDialog> {
  final TextEditingController _link = TextEditingController();
  late final TextEditingController _title =
      TextEditingController(text: widget.edit?.title ?? "");
  late List<String> _tags = List<String>.of(widget.edit?.tags ?? const []);
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = kMusic.store;
    if (!store.loaded) {
      setState(() => _error = "A könyvtár még töltődik, próbáld újra.");
      return;
    }
    final edit = widget.edit;
    if (edit != null) {
      final typed = _title.text.trim();
      store.updateTrack(edit,
          title: typed.isEmpty ? "Névtelen" : typed, tags: _tags);
      Navigator.pop(context);
      return;
    }
    final vid = youtubeIdFromInput(_link.text);
    if (vid == null) {
      setState(() => _error = "Nem találok YouTube-azonosítót a linkben.");
      return;
    }
    var title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = "Cím lekérése…");
      try {
        title = await fetchVideoTitle(vid);
      } catch (e) {
        if (!mounted) return;
        setState(() => _error = "A cím nem kérhető le, add meg kézzel.");
        return;
      }
    }
    if (!mounted) return;
    store.addTrack(videoId: vid, title: title, tags: _tags);
    Navigator.pop(context);
  }

  // törlés előtt megerősítés; a helyi fájlokat a szinkron távolítja el
  Future<void> _confirmDelete() async {
    final edit = widget.edit;
    if (edit == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Dal törlése"),
        content: Text("Törlöd a könyvtárból: „${edit.title}”? A gépről a következő szinkronnal tűnik el."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Mégse"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Törlés"),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    kMusic.store.removeTrack(edit);
    Navigator.pop(context);
  }

  InputDecoration _dec(String label, String hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final editing = widget.edit != null;
    return Dialog(
      backgroundColor: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                editing ? "Dal szerkesztése" : "Új dal",
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              if (!editing) ...[
                TextField(
                  controller: _link,
                  decoration: _dec(
                      "YouTube-link", "https://www.youtube.com/watch?v=…"),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _title,
                decoration: _dec("Cím (üresen hagyva a YouTube-ról jön)", ""),
              ),
              const SizedBox(height: 14),
              Text("Tagek",
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              const SizedBox(height: 6),
              TagEditor(
                selected: _tags,
                all: kMusic.store.tagPool,
                onAdd: (t) => setState(() => _tags.add(t)),
                onRemove: (t) => setState(() => _tags.remove(t)),
                onCreate: (t) {
                  kMusic.store.addTag(t);
                  setState(() => _tags.add(t));
                },
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: TextStyle(color: cs.error)),
                ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (editing)
                    TextButton(
                      onPressed: _confirmDelete,
                      child: Text("Törlés", style: TextStyle(color: cs.error)),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Mégse"),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _save, child: const Text("Mentés")),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Tag-bevitel: a kiválasztott tagek pillek, alatta a meglévő tagek javaslatként.
// Enterre (vesszővel elválasztva) új tag kerül be.
class TagInput extends StatefulWidget {
  const TagInput({
    super.key,
    required this.selected,
    required this.suggestions,
    required this.onChanged,
  });

  final List<String> selected;
  final List<String> suggestions;
  final ValueChanged<List<String>> onChanged;

  @override
  State<TagInput> createState() => _TagInputState();
}

class _TagInputState extends State<TagInput> {
  final TextEditingController _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _add(String raw) {
    final next = List<String>.of(widget.selected);
    for (final part in raw.split(",")) {
      final t = part.trim().toLowerCase();
      if (t.isNotEmpty && !next.contains(t)) next.add(t);
    }
    _c.clear();
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final typed = _c.text.trim().toLowerCase();
    final suggest = widget.suggestions
        .where((t) =>
            !widget.selected.contains(t) && (typed.isEmpty || t.contains(typed)))
        .take(12)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: cs.surfaceContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final t in widget.selected)
                TagPill(
                  t,
                  onRemove: () =>
                      widget.onChanged(List<String>.of(widget.selected)..remove(t)),
                ),
              SizedBox(
                width: 150,
                child: TextField(
                  controller: _c,
                  decoration: const InputDecoration.collapsed(
                      hintText: "új tag, Enter"),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _add,
                ),
              ),
            ],
          ),
        ),
        if (suggest.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in suggest)
                TagPill(
                  t,
                  onTap: () => widget.onChanged([...widget.selected, t]),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// Szinkron: két megerősítés, majd haladás-ablak megszakítás gombbal.
Future<void> confirmAndSync(BuildContext context, DriveClient drive) async {
  final store = kMusic.store;
  if (!store.loaded) return;
  final missing = store.tracks.where((t) => !store.hasAudio(t)).length;
  if (missing == 0) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Minden dal le van töltve.")));
    return;
  }
  final first = await _ask(
    context,
    "Szinkron",
    "$missing dal letöltése a Drive-ról. A már letöltött dalok kimaradnak. Folytatod?",
    "Tovább",
  );
  if (!first || !context.mounted) return;
  final second = await _ask(
    context,
    "Biztosan?",
    "A letöltés mobilnetről is adatforgalmat használ, és a dalok helyet foglalnak a gépen. Tényleg letöltöd most?",
    "Letöltés",
  );
  if (!second || !context.mounted) return;
  final sync = MusicSync(store);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SyncDialog(sync: sync),
  );
  await sync.run();
}

Future<bool> _ask(BuildContext context, String title, String body, String ok) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Theme.of(ctx).colorScheme.surfaceContainerHigh,
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text("Mégse"),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

class _SyncDialog extends StatelessWidget {
  const _SyncDialog({required this.sync});

  final MusicSync sync;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: sync,
      builder: (ctx, _) {
        final frac = sync.total == 0 ? 1.0 : sync.done / sync.total;
        final status = sync.running
            ? "Letöltés: ${sync.current}"
            : sync.cancelled
                ? "Megszakítva"
                : "Kész";
        final mb = (sync.bytes / 1048576).toStringAsFixed(1);
        return AlertDialog(
          backgroundColor: cs.surfaceContainerHigh,
          title: const Text("Letöltés"),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(status, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: sync.running && sync.total == 0 ? null : frac,
                ),
                const SizedBox(height: 8),
                Text(
                  "${sync.done}/${sync.total} · $mb MB · hiba: ${sync.failed}",
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                if (sync.errors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 140),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        sync.errors.join("\n"),
                        style: TextStyle(fontSize: 12, color: cs.error),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (sync.running)
              TextButton(onPressed: sync.cancel, child: const Text("Megszakítás"))
            else
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Bezárás"),
              ),
          ],
        );
      },
    );
  }
}
