import "package:flutter/material.dart";

// Mobil nézet: egyszerű, bárhol gépelhető szövegmező. Nincs vim-mód,
// a billentyűzet (pl. Gboard) a mezőre koppintásra nyílik meg.
class MobileEditor extends StatefulWidget {
  const MobileEditor({super.key});

  @override
  State<MobileEditor> createState() => _MobileEditorState();
}

class _MobileEditorState extends State<MobileEditor> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => _focus.requestFocus(),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            autofocus: true,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontSize: 16, height: 1.5),
            decoration: const InputDecoration(
              border: InputBorder.none,
              hintText: "Írj ide…",
            ),
          ),
        ),
      ),
    );
  }
}
