import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  await windowManager.setFullScreen(true);
  runApp(const DApp());
}

const _bg = Color(0xFF181818);
const _panel = Color(0xFF1F1F1F);
const _gutterBg = Color(0xFF1A1A1A);
const _divider = Color(0xFF2E2E2E);
const _activeLineBg = Color(0xFF262626);
const _text = Color(0xFFD4D4D4);
const _lineNo = Color(0xFF5A6370);
const _lineNoActive = Color(0xFFCFE8D9);
const _accent = Color(0xFF5FBF8A);
const _editorStyle = TextStyle(fontSize: 18, height: 1.6, color: _text);
const _lineNoStyle = TextStyle(fontSize: 13, height: 1.6, color: _lineNo);
const _gutterWidth = 64.0;
const _textPadding = 20.0;
const _bufferLines = 5;

class DApp extends StatelessWidget {
  const DApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'D — napló',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _accent,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: _bg,
      ),
      home: const DiaryPage(),
    );
  }
}

class DiaryPage extends StatefulWidget {
  const DiaryPage({super.key});

  @override
  State<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends State<DiaryPage> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  String _lastText = '';
  bool _scrollToCaret = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    // A görgetés csak szerkesztéskor történik, kattintásra nem ugrik a nézet.
    if (_controller.text != _lastText) {
      _lastText = _controller.text;
      _scrollToCaret = true;
    }
    setState(() {});
  }

  double _heightOf(String line, double width) {
    final painter = TextPainter(
      text: TextSpan(text: line.isEmpty ? ' ' : line, style: _editorStyle),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    return painter.height;
  }

  void _keepCaretInView(double caretY, double lineHeight) {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final buffer = _bufferLines * lineHeight;
    final viewport = pos.viewportDimension;
    var target = pos.pixels;
    if (caretY - buffer < pos.pixels) {
      target = caretY - buffer;
    } else if (caretY + lineHeight + buffer > pos.pixels + viewport) {
      target = caretY + lineHeight + buffer - viewport;
    }
    target = target.clamp(0.0, pos.maxScrollExtent);
    if ((target - pos.pixels).abs() > 0.5) _scroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final text = _controller.text;
    final selection = _controller.selection;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: const BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                  border: Border(top: BorderSide(color: _accent, width: 2)),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final textWidth =
                        constraints.maxWidth - _gutterWidth - _textPadding * 2;
                    final caretOffset = selection.isValid
                        ? (selection.baseOffset.clamp(0, text.length) as int)
                        : text.length;

                    final painter = TextPainter(
                      text: TextSpan(text: text, style: _editorStyle),
                      textDirection: TextDirection.ltr,
                    )..layout(maxWidth: textWidth);
                    final caret = painter.getOffsetForCaret(
                      TextPosition(offset: caretOffset),
                      Rect.zero,
                    );
                    final lineHeight = painter.preferredLineHeight;
                    final activeLine =
                        '\n'.allMatches(text.substring(0, caretOffset)).length;
                    final heights = [
                      for (final line in text.split('\n'))
                        _heightOf(line, textWidth),
                    ];
                    var activeTop = 0.0;
                    for (var i = 0; i < activeLine && i < heights.length; i++) {
                      activeTop += heights[i];
                    }
                    final activeHeight = activeLine < heights.length
                        ? heights[activeLine]
                        : lineHeight;

                    if (_scrollToCaret) {
                      _scrollToCaret = false;
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => _keepCaretInView(caret.dy, lineHeight),
                      );
                    }

                    return SingleChildScrollView(
                      controller: _scroll,
                      padding: EdgeInsets.only(
                        top: 24,
                        bottom: _bufferLines * lineHeight,
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            top: activeTop,
                            left: 0,
                            right: 0,
                            height: activeHeight,
                            child: const ColoredBox(color: _activeLineBg),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Gutter(
                                heights: heights,
                                activeLine: activeLine,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: _textPadding,
                                  ),
                                  child: TextField(
                                    controller: _controller,
                                    autofocus: true,
                                    maxLines: null,
                                    style: _editorStyle,
                                    cursorColor: _accent,
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                      isCollapsed: true,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Gutter extends StatelessWidget {
  const _Gutter({required this.heights, required this.activeLine});

  final List<double> heights;
  final int activeLine;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _gutterWidth,
      decoration: const BoxDecoration(
        color: _gutterBg,
        border: Border(right: BorderSide(color: _divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < heights.length; i++)
            SizedBox(
              height: heights[i],
              child: Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Text(
                  '${i + 1}',
                  style: _lineNoStyle.copyWith(
                    color: i == activeLine ? _lineNoActive : _lineNo,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
