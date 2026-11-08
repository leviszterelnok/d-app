import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:novident_editor/novident_editor.dart';

class NovidentTextEditor extends StatefulWidget {
  const NovidentTextEditor({
    required this.text,
    required this.textColor,
    required this.accentColor,
    required this.backgroundColor,
    required this.onChanged,
    required this.onCommand,
    required this.mobile,
    super.key,
  });

  final String text;
  final Color textColor;
  final Color accentColor;
  final Color backgroundColor;
  final ValueChanged<String> onChanged;
  final Future<String> Function(String command) onCommand;
  final bool mobile;

  @override
  State<NovidentTextEditor> createState() => _NovidentTextEditorState();
}

class _NovidentTextEditorState extends State<NovidentTextEditor> {
  late final EditorState _editorState;
  late final VimModeController _vim;
  late final _ExCommandStrategy _commands;

  @override
  void initState() {
    super.initState();
    _editorState = EditorState(document: _documentForText(widget.text));
    _vim = VimModeController()..attach(_editorState);
    if (!widget.mobile) _vim.addListener(_onModeChanged);
    _commands = _ExCommandStrategy(
      vim: _vim,
      onCommand: _runCommand,
      onStateChanged: () {
        if (mounted) setState(() {});
      },
    );
    _editorState.document.listenDeltaChanges(_onDocumentChanged);
  }

  Document _documentForText(String text) {
    final lines = text.split('\n');
    return Document(
      root: Node(
        type: 'page',
        children: [
          for (final line in lines)
            Node(
              type: 'paragraph',
              attributes: {'delta': (Delta()..insert(line)).toJson()},
            ),
        ],
      ),
    );
  }

  String _plainText() => _editorState.document.root.children
      .map((node) => node.delta?.toPlainText() ?? '')
      .join('\n');

  void _onDocumentChanged(DeltaChangeEvent event) {
    widget.onChanged(_plainText());
  }

  void _onModeChanged() {
    if (mounted) setState(() {});
  }

  Future<String> _runCommand(String command) async {
    switch (command.trim()) {
      case 'w':
        return await widget.onCommand(':w');
      case 'wq':
      case 'x':
        return await widget.onCommand(':wq');
      case 'q':
        return await widget.onCommand(':q');
      case 'q!':
        return await widget.onCommand(':q!');
      default:
        if (command.startsWith('/')) {
          final query = command.substring(1);
          if (query.isEmpty) return '';
          final lines =
              _editorState.document.root.children
                  .map((node) => node.delta?.toPlainText() ?? '')
                  .toList();
          final allText = lines.join('\n');
          final selection = _editorState.selection;
          final lineIndex = selection?.start.path.firstOrNull ?? 0;
          final beforeCursor =
              lines.take(lineIndex).join('\n').length +
              (lineIndex == 0 ? 0 : 1) +
              (selection?.start.offset ?? 0);
          var found = allText.indexOf(
            query,
            (beforeCursor + 1).clamp(0, allText.length),
          );
          if (found < 0) found = allText.indexOf(query);
          if (found < 0) return 'Nincs találat: $query';
          var start = 0;
          for (var index = 0; index < lines.length; index++) {
            final end = start + lines[index].length;
            if (found <= end) {
              _editorState.selection = Selection.collapsed(
                Position(path: [index], offset: found - start),
              );
              return 'Találat: $query';
            }
            start = end + 1;
          }
          return 'Találat: $query';
        }
        return command.trim().isEmpty ? '' : 'Ismeretlen parancs: $command';
    }
  }

  @override
  void dispose() {
    _editorState.document.removeDeltaChangesListener(_onDocumentChanged);
    if (!widget.mobile) _vim.removeListener(_onModeChanged);
    _vim.dispose();
    _editorState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Container(
            color: widget.backgroundColor,
            child: DefaultTextStyle(
              style: TextStyle(color: widget.textColor),
              child: NovidentEditor(
                editorState: _editorState,
                autoFocus: true,
                styles: NovidentStylesConfig(
                  registry: kDefaultStyleRegistry,
                  defaultStyle: kDefaultBaseStyle.merge(
                    NovidentStyleDefinition(
                      id: kDefaultBaseStyle.id,
                      name: kDefaultBaseStyle.name,
                      fontSize: 18,
                      textColor: widget.textColor,
                    ),
                  ),
                ),
                blockComponentBuilders: {
                  ...standardBlockComponentBuilderMap,
                  ParagraphBlockKeys.type: ParagraphBlockComponentBuilder(
                    configuration: standardBlockComponentConfiguration.copyWith(
                      placeholderText: (_) => ' ',
                    ),
                  ),
                },
                editorStyle:
                    widget.mobile
                        ? EditorStyle.mobile(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          cursorColor: widget.accentColor,
                          selectionColor: widget.accentColor.withValues(
                            alpha: .24,
                          ),
                          textStyleConfiguration: TextStyleConfiguration(
                            code: TextStyle(
                              color: widget.textColor,
                              backgroundColor: widget.accentColor.withValues(
                                alpha: .14,
                              ),
                            ),
                            autoComplete: TextStyle(color: widget.textColor),
                            href: TextStyle(
                              color: widget.accentColor,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        )
                        : EditorStyle.desktop(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          cursorColor: widget.accentColor,
                          selectionColor: widget.accentColor.withValues(
                            alpha: .24,
                          ),
                          selectionRenderer: VimSelectionRenderer(
                            controller: _vim,
                          ),
                          textStyleConfiguration: TextStyleConfiguration(
                            code: TextStyle(
                              color: widget.textColor,
                              backgroundColor: widget.accentColor.withValues(
                                alpha: .14,
                              ),
                            ),
                            autoComplete: TextStyle(color: widget.textColor),
                            href: TextStyle(
                              color: widget.accentColor,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                keyboardStrategies:
                    widget.mobile
                        ? [
                          DefaultEditorStrategy(
                            commandShortcutEvents:
                                standardCommandShortcutEvents,
                            characterShortcutEvents:
                                standardCharacterShortcutEvents,
                          ),
                        ]
                        : [
                          _commands,
                          VimStrategy(_vim),
                          DefaultEditorStrategy(
                            commandShortcutEvents: [
                              ..._vim.commandShortcutEvents,
                              ...standardCommandShortcutEvents,
                            ],
                            characterShortcutEvents:
                                standardCharacterShortcutEvents,
                          ),
                        ],
              ),
            ),
          ),
        ),
        if (!widget.mobile)
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: widget.backgroundColor,
              border: Border(
                top: BorderSide(
                  color: widget.accentColor.withValues(alpha: .2),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.terminal_rounded,
                  size: 13,
                  color: widget.accentColor,
                ),
                const SizedBox(width: 7),
                Text(
                  'CONSOLE',
                  style: TextStyle(
                    color: widget.textColor.withValues(alpha: .58),
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .6,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  _commands.prompt,
                  style: TextStyle(
                    color: widget.textColor,
                    fontSize: 10,
                    fontFamily: 'monospace',
                  ),
                ),
                const Spacer(),
                Text(
                  _commands.commandMode
                      ? 'COMMAND'
                      : _vim.mode.name.toUpperCase(),
                  style: TextStyle(
                    color: widget.accentColor,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .5,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ExCommandStrategy extends KeyboardStrategy {
  _ExCommandStrategy({
    required this.vim,
    required this.onCommand,
    required this.onStateChanged,
  });

  final VimModeController vim;
  final Future<String> Function(String command) onCommand;
  final VoidCallback onStateChanged;
  String? _prefix;
  String _buffer = '';
  String _output = '';

  bool get commandMode => _prefix != null;

  String get prompt => commandMode ? '$_prefix$_buffer' : _output;

  @override
  KeyEventResult onKeyEvent(KeyEvent event, EditorState editorState) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (commandMode) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _finish();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter) {
        final command = _buffer;
        final prefix = _prefix;
        _finish();
        if (prefix != null) unawaited(_run('$prefix$command'));
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.backspace) {
        if (_buffer.isNotEmpty) {
          _buffer = _buffer.substring(0, _buffer.length - 1);
          onStateChanged();
        } else {
          _finish();
        }
        return KeyEventResult.handled;
      }
      final character = event.character;
      if (character != null && character.isNotEmpty) {
        _buffer += character;
        onStateChanged();
      }
      return KeyEventResult.handled;
    }
    if (vim.mode == VimMode.normal &&
        (event.character == ':' || event.character == '/')) {
      _prefix = event.character;
      _buffer = '';
      _output = '';
      onStateChanged();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _run(String command) async {
    final message = await onCommand(command);
    if (message.isNotEmpty) {
      _output = message;
      onStateChanged();
    }
  }

  void _finish() {
    _prefix = null;
    _buffer = '';
    _output = '';
    onStateChanged();
  }

  @override
  Future<ImeDeltaResult> onInsert(
    TextEditingDeltaInsertion insertion,
    EditorState editorState,
  ) async => commandMode ? ImeDeltaResult.swallowed : ImeDeltaResult.ignored;

  @override
  Future<ImeDeltaResult> onDelete(
    TextEditingDeltaDeletion deletion,
    EditorState editorState,
  ) async => commandMode ? ImeDeltaResult.swallowed : ImeDeltaResult.ignored;

  @override
  Future<ImeDeltaResult> onReplace(
    TextEditingDeltaReplacement replacement,
    EditorState editorState,
  ) async => commandMode ? ImeDeltaResult.swallowed : ImeDeltaResult.ignored;

  @override
  Future<ImeDeltaResult> onPerformAction(
    TextInputAction action,
    EditorState editorState,
  ) async => commandMode ? ImeDeltaResult.swallowed : ImeDeltaResult.ignored;
}
