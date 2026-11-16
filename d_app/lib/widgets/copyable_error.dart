import "package:flutter/material.dart";
import "package:flutter/services.dart";

// Hibaüzenet, amit ki lehet jelölni, és egy gombbal a vágólapra másolni.
class CopyableError extends StatelessWidget {
  const CopyableError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.errorContainer,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: SelectableText(
                message,
                style: TextStyle(color: cs.onErrorContainer),
              ),
            ),
            IconButton(
              tooltip: "Másolás",
              icon: Icon(Icons.content_copy, color: cs.onErrorContainer),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: message));
                if (!context.mounted) return;
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(content: Text("Vágólapra másolva")),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
