import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart';

import '../l10n/l10n.dart';
import 'key_bar.dart' show latinKey;
import 'session_state.dart';
import 'ssh.dart';

/// Tuned to the app's navy; every colour but black reads on the background.
const _dark = TerminalTheme(
  cursor: Color(0xFF5FD6B2),
  selection: Color(0x664F8F7C),
  foreground: Color(0xFFE0EBE5),
  background: Color(0xFF0B1411),
  black: Color(0xFF33473F),
  red: Color(0xFFFF8A80),
  green: Color(0xFF6FDCA8),
  yellow: Color(0xFFF0CB6B),
  blue: Color(0xFF85B4FF),
  magenta: Color(0xFFE29BEF),
  cyan: Color(0xFF6BD5E1),
  white: Color(0xFFCFDDD6),
  brightBlack: Color(0xFF82988E),
  brightRed: Color(0xFFFFB0A8),
  brightGreen: Color(0xFF9CEBC5),
  brightYellow: Color(0xFFFFE19A),
  brightBlue: Color(0xFFB0CFFF),
  brightMagenta: Color(0xFFF1C2F8),
  brightCyan: Color(0xFFA2E9F1),
  brightWhite: Color(0xFFFFFFFF),
  searchHitBackground: Color(0xFFF0CB6B),
  searchHitBackgroundCurrent: Color(0xFF5FD6B2),
  searchHitForeground: Color(0xFF0B1411),
);

const _light = TerminalTheme(
  cursor: Color(0xFF00664F),
  selection: Color(0x5546A58A),
  foreground: Color(0xFF11201B),
  background: Color(0xFFFAFCFA),
  black: Color(0xFF11201B),
  red: Color(0xFFB3261E),
  green: Color(0xFF0B6B3F),
  yellow: Color(0xFF7D5700),
  blue: Color(0xFF1F55C4),
  magenta: Color(0xFF8E2A9E),
  cyan: Color(0xFF00687A),
  white: Color(0xFF55675F),
  brightBlack: Color(0xFF495C54),
  brightRed: Color(0xFFC4362C),
  brightGreen: Color(0xFF12784A),
  brightYellow: Color(0xFF8A6100),
  brightBlue: Color(0xFF2A63D4),
  brightMagenta: Color(0xFFA23AB3),
  brightCyan: Color(0xFF007689),
  brightWhite: Color(0xFF33453D),
  searchHitBackground: Color(0xFFFFE08A),
  searchHitBackgroundCurrent: Color(0xFF7FE0C2),
  searchHitForeground: Color(0xFF11201B),
);

/// The colours of the terminal, which the strips around it share.
TerminalTheme terminalTheme(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? _dark : _light;

enum Sticky { off, once, locked }

/// The screen of a session. It outlives the widgets that show it.
class LiveTerminal extends ChangeNotifier {
  LiveTerminal._(this.session) {
    terminal
      ..onOutput = _send
      // A server must not swap what the user is about to paste. The view allows it when unset.
      ..onClipboardStore = (_, _) {}
      ..onResize = (columns, rows, _, _) => session.resize(columns, rows);
    final text = StreamController<List<int>>(sync: true);
    text.stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(terminal.write);
    session.output.listen((output) {
      switch (output) {
        case SshBytes(:final bytes):
          text.add(bytes);
        case SshResumed(:final kind):
          if (resumeLine?.call(kind) case final line?) {
            terminal.write('\r\n\x1b[2m$line\x1b[0m\r\n');
          }
      }
      if (!hasOutput) {
        hasOutput = true;
        notifyListeners();
      }
    });
  }

  static final _all = Expando<LiveTerminal>();

  static LiveTerminal of(SshSession session) =>
      _all[session] ??= LiveTerminal._(session);

  final SshSession session;
  final terminal = Terminal(maxLines: 10000);
  final controller = TerminalController();
  final focus = FocusNode();

  /// Kept over reconnects: what was on the screen stays readable.
  bool hasOutput = false;

  /// Says in the user's language what a reconnect found. Null for nothing to say.
  String? Function(SshResume)? resumeLine;

  double fontSize = 14;
  Sticky control = Sticky.off, alt = Sticky.off;

  /// A finger selects text instead of scrolling.
  bool selecting = false;

  void change(VoidCallback set) {
    set();
    notifyListeners();
  }

  void zoom(double size) => change(() => fontSize = size.clamp(8, 32));

  /// Letters of the on-screen keyboard come as text, without the keys held on the key bar.
  void _send(String text) {
    if (text.length == 1 && text.codeUnitAt(0) >= 0x20) {
      if (control != Sticky.off || alt != Sticky.off) text = latinKey(text);
      final code = text.toUpperCase().codeUnitAt(0);
      if (control != Sticky.off && code == 0x20) {
        text = '\x00';
      } else if (control != Sticky.off && code >= 0x40 && code < 0x60) {
        text = String.fromCharCode(code & 0x1f);
      }
      if (alt != Sticky.off) text = '\x1b$text';
      _release();
    }
    session.write(text);
  }

  void key(TerminalKey key) {
    terminal.keyInput(key, ctrl: control != Sticky.off, alt: alt != Sticky.off);
    _release();
  }

  void _release() {
    if (control != Sticky.once && alt != Sticky.once) return;
    change(() {
      if (control == Sticky.once) control = Sticky.off;
      if (alt == Sticky.once) alt = Sticky.off;
    });
  }

  String? get selected {
    final selection = controller.selection;
    return selection == null ? null : terminal.buffer.getText(selection);
  }

  Future<void> copy() async {
    final text = selected;
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    controller.clearSelection();
    change(() => selecting = false);
  }
}

bool get isApple =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// The keys the app keeps for itself while a terminal has the keyboard. The shell acts on them.
KeyEventResult _keepAppKeys(FocusNode _, KeyEvent event) {
  final keys = HardwareKeyboard.instance;
  final key = event.logicalKey;
  final palette =
      key == LogicalKeyboardKey.keyK &&
      (isApple
          ? keys.isMetaPressed
          : keys.isControlPressed && keys.isShiftPressed);
  final nextTab = key == LogicalKeyboardKey.tab && keys.isControlPressed;
  return palette || nextTab ? KeyEventResult.handled : KeyEventResult.ignored;
}

/// Pasted lines run as if typed, so more than one line or hidden characters ask first.
Future<void> pasteInto(BuildContext context, LiveTerminal live) async {
  final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  if (text == null || text.isEmpty || !context.mounted) return;
  await _pasteText(context, live, text);
}

Future<void> sendSnippet(
  BuildContext context,
  LiveTerminal live,
  SshSnippet snippet,
) async {
  if (!snippet.run) return _pasteText(context, live, snippet.text);
  live.terminal
    ..paste(snippet.text)
    ..keyInput(TerminalKey.enter);
}

Future<void> _pasteText(
  BuildContext context,
  LiveTerminal live,
  String text,
) async {
  if (!Terminal.isPasteSafe(text)) {
    final sure = await showDialog<bool>(
      context: context,
      builder: (_) => _PasteDialog(text),
    );
    if (sure != true) return;
  }
  live.terminal.paste(text);
}

class _PasteDialog extends StatelessWidget {
  const _PasteDialog(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = terminalTheme(context);
    final lines = const LineSplitter().convert(text);
    final hidden = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]');
    return AlertDialog(
      title: Text(
        lines.length > 1 ? l10n.pasteLines(lines.length) : l10n.pasteTitle,
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.pasteBody),
            if (hidden.hasMatch(text)) ...[
              const SizedBox(height: 8),
              Text(l10n.pasteHidden),
            ],
            const SizedBox(height: 16),
            Flexible(
              child: Container(
                constraints: const BoxConstraints(maxHeight: 240),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    text.replaceAll(hidden, '\u{FFFD}'),
                    style: TextStyle(
                      fontFamily: 'Zero Link Mono',
                      fontSize: 13,
                      height: 1.38,
                      color: colors.foreground,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.paste),
        ),
      ],
    );
  }
}

/// A session's screen with whatever the connection has to say about itself.
class TerminalPane extends StatefulWidget {
  const TerminalPane({
    super.key,
    required this.session,
    required this.onClose,
    this.touch = false,
    this.autofocus = true,
  });

  final SshSession session;
  final VoidCallback onClose;

  /// Finger gestures and the system keyboard, on phones and tablets.
  final bool touch;
  final bool autofocus;

  @override
  State<TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends State<TerminalPane> {
  final _view = GlobalKey<TerminalViewState>();
  late final LiveTerminal _live = LiveTerminal.of(widget.session);

  final _fingers = <int, Offset>{};

  /// The spread and size a pinch started with.
  (double, double)? _pinch;

  /// Where a held finger last sent an arrow from, and whether it sent any.
  Offset? _hold;
  bool _moved = false;
  Offset? _selectFrom;
  Offset? _down;
  (Duration, Offset)? _lastTap;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  bool get _asks => switch (widget.session.state) {
    SshAskTrust() || SshAskLogin() => true,
    _ => false,
  };

  /// Lets go of the keyboard, or the question could not take it.
  void _onSession() {
    if (_asks && _live.focus.hasFocus) _live.focus.unfocus();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l10n = L10n.of(context);
    _live.resumeLine = (kind) => switch (kind) {
      SshResume.exact => null,
      SshResume.partial => l10n.resumedPartial,
      SshResume.tmux => l10n.resumedIn('tmux'),
      SshResume.screen => l10n.resumedIn('screen'),
      SshResume.none => l10n.resumedNone,
    };
  }

  Offset _local(Offset global) =>
      _view.currentState!.renderTerminal.globalToLocal(global);

  void _onDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    _fingers[event.pointer] = event.position;
    _down = event.position;
    if (_fingers.length == 2) {
      _pinch = (_spread, _live.fontSize);
      _down = _lastTap = null;
    } else if (_live.selecting) {
      _selectFrom = _local(event.position);
      _live.controller.clearSelection();
    }
  }

  double get _spread {
    final [a, b, ...] = _fingers.values.toList();
    return (a - b).distance;
  }

  void _onMove(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    _fingers[event.pointer] = event.position;
    if (_down case final down? when (event.position - down).distance > 18) {
      _down = null;
    }
    if (_fingers.length > 1) {
      if (_pinch case (final spread, final size)? when spread > 0) {
        final next = (size * _spread / spread).roundToDouble();
        if (next != _live.fontSize) _live.zoom(next);
      }
      return;
    }
    if (_selectFrom case final from?) {
      final render = _view.currentState!.renderTerminal;
      render.selectCharacters(from, _local(event.position));
    } else if (_hold case final hold?) {
      final cell = _view.currentState!.renderTerminal.cellSize;
      final step = Offset(cell.width * 1.5, cell.height);
      final moved = event.position - hold;
      final across = (moved.dx / step.dx).truncate();
      final down = (moved.dy / step.dy).truncate();
      if (across == 0 && down == 0) return;
      _moved = true;
      _hold = hold + Offset(across * step.dx, down * step.dy);
      for (var i = 0; i < across.abs(); i++) {
        _live.key(across > 0 ? TerminalKey.arrowRight : TerminalKey.arrowLeft);
      }
      for (var i = 0; i < down.abs(); i++) {
        _live.key(down > 0 ? TerminalKey.arrowDown : TerminalKey.arrowUp);
      }
    }
  }

  void _onUp(PointerEvent event) {
    if (_fingers.remove(event.pointer) == null) return;
    if (_fingers.isNotEmpty) return;
    final held = _hold;
    final lifted = event is PointerUpEvent;
    if (held != null) {
      if (!_moved && lifted) {
        _view.currentState!.renderTerminal.selectWord(_local(held));
        _menu(held);
      }
    } else if (_selectFrom != null) {
      if (lifted && _live.selected != null) _menu(event.position);
    } else if (_down != null && lifted) {
      _tap(event);
    }
    _hold = _pinch = _selectFrom = _down = null;
    _moved = false;
  }

  void _tap(PointerEvent event) {
    final last = _lastTap;
    if (last != null &&
        event.timeStamp - last.$1 < kDoubleTapTimeout &&
        (event.position - last.$2).distance < kDoubleTapSlop &&
        _live.terminal.mouseMode == MouseMode.none) {
      _lastTap = null;
      _live.key(TerminalKey.tab);
      // The view took the second tap for "select this word".
      _live.controller.clearSelection();
    } else {
      _lastTap = (event.timeStamp, event.position);
    }
  }

  Future<void> _menu(Offset at) async {
    final l10n = L10n.of(context);
    final area = Overlay.of(context).context.size!;
    final chosen = await showMenu(
      context: context,
      position: RelativeRect.fromLTRB(
        at.dx,
        at.dy,
        area.width - at.dx,
        area.height - at.dy,
      ),
      items: [
        PopupMenuItem(
          value: _live.copy,
          enabled: _live.selected?.isNotEmpty ?? false,
          child: Text(l10n.copy),
        ),
        PopupMenuItem(value: _paste, child: Text(l10n.paste)),
        if (widget.touch)
          PopupMenuItem(
            value: () async => _live.change(() => _live.selecting = true),
            child: Text(l10n.selectText),
          ),
      ],
    );
    await chosen?.call();
  }

  Future<void> _paste() => pasteInto(context, _live);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.session, _live]),
    builder: (context, _) {
      final session = widget.session;
      final state = session.state;
      final colors = terminalTheme(context);
      final before = !_live.hasOutput && state is! SshConnected;
      return ColoredBox(
        color: colors.background,
        child: _asks || before
            ? SessionQuestion(session: session, onClose: widget.onClose)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SessionStrip(session: session, onClose: widget.onClose),
                  if (_live.selecting) _selectStrip(context),
                  Expanded(child: _terminal(context, colors)),
                ],
              ),
      );
    },
  );

  Widget _selectStrip(BuildContext context) {
    final l10n = L10n.of(context);
    return StripBox(
      text: l10n.selectHow,
      actions: [
        TextButton(
          onPressed: () => _live.change(() {
            _live.selecting = false;
            _live.controller.clearSelection();
          }),
          child: Text(l10n.done),
        ),
      ],
    );
  }

  Widget _terminal(BuildContext context, TerminalTheme colors) {
    final view = TerminalView(
      _live.terminal,
      key: _view,
      controller: _live.controller,
      focusNode: _live.focus,
      autofocus: widget.autofocus,
      theme: colors,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      textStyle: TerminalStyle(
        fontFamily: 'Zero Link Mono',
        // Two marks above a Thai letter and one below fit this.
        height: 1.38,
        fontSize: _live.fontSize,
      ),
      textScaler: MediaQuery.textScalerOf(context),
      keyboardAppearance: Theme.of(context).brightness,
      deleteDetection: widget.touch,
      // Text from the system's input method can arrive after an Enter typed later, or twice, when
      // the app is busy: `rm x y` could run as `rm x`.
      // shortcut: no Chinese, Japanese or Korean input in a desktop terminal, until that is fixed.
      hardwareKeyboardOnly: !widget.touch,
      readOnly: widget.session.state is! SshConnected,
      onPaste: _paste,
      onKeyEvent: _keepAppKeys,
      onSecondaryTapUp: (details, _) => _menu(details.globalPosition),
      onLongPressStart: (details, _) {
        if (_live.selecting || _fingers.length != 1) return;
        HapticFeedback.selectionClick();
        _hold = details.globalPosition;
        _down = null;
      },
    );
    if (!widget.touch) return view;
    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onUp,
      child: AbsorbPointer(absorbing: _live.selecting, child: view),
    );
  }
}
