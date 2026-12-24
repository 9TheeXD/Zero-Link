import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart';

import '../l10n/l10n.dart';
import '../shortcuts.dart';
import '../widgets.dart';
import 'deck.dart';
import 'key_bar.dart' show latinKey;
import 'key_pages.dart';
import 'look_page.dart';
import 'select_keys.dart';
import 'session_state.dart';
import 'soft_keyboard.dart';
import 'ssh.dart';
import 'suggestion_strip.dart';
import 'terminal_prefs.dart';
import 'typed_line.dart';

enum Sticky { off, once, locked }

/// The screen of a session. It outlives the widgets that show it.
class LiveTerminal extends ChangeNotifier {
  LiveTerminal._(this.session) {
    terminal
      ..onOutput = _send
      ..onBell = _onBell
      // A server must not swap what the user is about to paste. The view allows it when unset.
      ..onClipboardStore = (_, _) {}
      ..onResize = (columns, rows, _, _) => session.resize(columns, rows);
    final text = StreamController<List<int>>(sync: true);
    text.stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(line.show);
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
  late final terminal = Terminal(maxLines: look.scrollback);
  late final line = TypedLine(terminal, (text) {
    if (terminalPrefs.suggests) onCommand?.call(text);
  });
  final controller = TerminalController();
  final focus = FocusNode();

  /// Kept over reconnects: what was on the screen stays readable.
  bool hasOutput = false;

  /// Says in the user's language what a reconnect found. Null for nothing to say.
  String? Function(SshResume)? resumeLine;

  /// Told of each command that was run.
  ValueChanged<String>? onCommand;

  final bell = ValueNotifier(0);
  DateTime _lastBell = DateTime(0);

  /// A program can ring thousands of times in a row.
  void _onBell() {
    final now = DateTime.now();
    if (now.difference(_lastBell) < const Duration(milliseconds: 300)) return;
    _lastBell = now;
    bell.value++;
  }

  TermLook get look => terminalPrefs.look(session.place.key);

  /// Set by a pinch, until this terminal is closed.
  double? _zoomed;
  double get fontSize => _zoomed ?? look.size;

  Sticky control = Sticky.off, alt = Sticky.off, shift = Sticky.off;

  /// A finger selects text instead of scrolling.
  bool selecting = false;

  void change(VoidCallback set) {
    set();
    notifyListeners();
  }

  void zoom(double size) => change(() => _zoomed = size.clamp(8, 32));

  /// The keys held on the key bar are already in it.
  bool _exact = false;

  /// Letters of the on-screen keyboard come as text, without the keys held on the key bar.
  void _send(String text) {
    if (!_exact && text.length == 1 && text.codeUnitAt(0) >= 0x20) {
      if (control != Sticky.off || alt != Sticky.off) text = latinKey(text);
      if (shift != Sticky.off) text = text.toUpperCase();
      text = _modified(
        text,
        control: control != Sticky.off,
        alt: alt != Sticky.off,
      );
      _release();
    }
    type(text);
  }

  static String _modified(
    String text, {
    required bool control,
    required bool alt,
  }) {
    final code = text.toUpperCase().codeUnitAt(0);
    if (control && code == 0x20) {
      text = '\x00';
    } else if (control && code >= 0x40 && code < 0x60) {
      text = String.fromCharCode(code & 0x1f);
    }
    return alt ? '\x1b$text' : text;
  }

  /// Sends [text] as it is.
  void type(String text) {
    if (!session.write(text)) return;
    line.sent(text);
    // The suggestions go away without waiting for the server.
    if (text.endsWith('\r')) notifyListeners();
  }

  void key(TerminalKey key) => _press(key);

  /// What an on-screen keyboard wrote. Programs can ask to hear of each letter as a key.
  void write(String text) {
    final at = text.toLowerCase().codeUnitAt(0) - 0x61;
    final key = text.length == 1 && at >= 0 && at < 26
        ? TerminalKey.values[TerminalKey.keyA.index + at]
        : TerminalKey.none;
    final taken = text.runes.length == 1 && terminal.keyInput(key, text: text);
    if (!taken) terminal.textInput(text);
  }

  bool _press(
    TerminalKey key, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
    String? text,
  }) {
    _exact = true;
    final taken = terminal.keyInput(
      key,
      ctrl: ctrl || control != Sticky.off,
      alt: alt || this.alt != Sticky.off,
      shift: shift || this.shift != Sticky.off,
      text: text,
    );
    _exact = false;
    if (taken) _release();
    return taken;
  }

  void stroke(Stroke s) {
    Sticky next(Sticky now) => Sticky.values[(now.index + 1) % 3];
    switch (s.key) {
      case 'ctrl':
        return change(() => control = next(control));
      case 'alt':
        return change(() => alt = next(alt));
      case 'shift':
        return change(() => shift = next(shift));
    }
    final named = namedKeys[s.key]?.$1;
    if (named != null) {
      _press(named, ctrl: s.control, alt: s.alt, shift: s.shift);
      return;
    }
    final ctrl = s.control || control != Sticky.off;
    final alted = s.alt || alt != Sticky.off;
    final shifted = s.shift || shift != Sticky.off;
    final text = shifted ? s.key.toUpperCase() : s.key;
    final at = s.key.toLowerCase().codeUnitAt(0) - 0x61;
    final letter = at >= 0 && at < 26 && s.key.length == 1;
    // Programs that ask for it are told Ctrl+Shift+T from Ctrl+T.
    final taken =
        letter &&
        (ctrl || alted) &&
        _press(
          TerminalKey.values[TerminalKey.keyA.index + at],
          ctrl: ctrl,
          alt: alted,
          shift: shifted,
          text: text,
        );
    if (taken) return;
    type(_modified(text, control: ctrl, alt: alted));
    _release();
  }

  void _release() {
    Sticky after(Sticky now) => now == Sticky.once ? Sticky.off : now;
    if (![control, alt, shift].contains(Sticky.once)) return;
    change(() {
      control = after(control);
      alt = after(alt);
      shift = after(shift);
    });
  }

  String? get selected {
    final selection = controller.selection;
    return selection == null ? null : terminal.buffer.getText(selection, true);
  }

  /// Nothing is left selected when both are the same place.
  void select(CellOffset from, CellOffset to) {
    if (from.isEqual(to)) return controller.clearSelection();
    controller.setSelection(
      terminal.buffer.createAnchorFromOffset(from),
      terminal.buffer.createAnchorFromOffset(to),
      mode: SelectionMode.line,
    );
  }

  Future<void> selectAll() async => select(
    const CellOffset(0, 0),
    moveSelection(
      terminal.buffer,
      const CellOffset(0, 0),
      LogicalKeyboardKey.end,
      far: true,
    )!,
  );

  Future<void> copy() async {
    final text = selected;
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    controller.clearSelection();
    change(() => selecting = false);
  }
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
    final colors = Theme.of(context).colorScheme;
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
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    text.replaceAll(hidden, '\u{FFFD}'),
                    style: TextStyle(
                      fontFamily: 'Zero Link Mono',
                      fontSize: 13,
                      height: 1.38,
                      color: colors.onSurface,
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
    required this.ssh,
    required this.session,
    required this.onClose,
    this.deck,
    this.autofocus = true,
  });

  final SshBackend ssh;
  final SshSession session;
  final VoidCallback onClose;

  /// The place of the on-screen keyboard. Only phones and tablets have one, and finger gestures.
  final Deck? deck;
  bool get touch => deck != null;
  final bool autofocus;

  @override
  State<TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends State<TerminalPane> {
  final _view = GlobalKey<TerminalViewState>();
  late final LiveTerminal _live = LiveTerminal.of(widget.session);
  late final _keyboard = SoftKeyboard(
    _live,
    onInput: _toBottom,
    onPaste: (text) => _pasteText(context, _live, text),
  );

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
    if (widget.touch) _live.focus.addListener(_onFocus);
    _live
      ..onCommand = ((text) => widget.ssh.addHistory((
        text: text,
        place: widget.session.place.key,
      )).ignore())
      ..addListener(_suggest)
      ..terminal.addListener(_suggest)
      ..bell.addListener(_onBell);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    if (widget.touch) {
      _live.focus.removeListener(_onFocus);
      _letGo();
    }
    _clicked?.dispose();
    _live
      ..removeListener(_suggest)
      ..terminal.removeListener(_suggest)
      ..bell.removeListener(_onBell);
    super.dispose();
  }

  String? _typed;
  List<String> _suggested = const [];
  int _picked = 0;

  void _suggest() {
    final typed = terminalPrefs.suggests ? _live.line.typed : null;
    if (typed == _typed) return;
    _typed = typed;
    _find();
  }

  void _find() => setState(() {
    _picked = 0;
    _suggested = _typed == null
        ? const []
        : suggestions(_typed!, widget.ssh.history, widget.session.place.key);
  });

  void _take(String command) => _live.type(_live.line.complete(command));

  Future<void> _forget(String command) async {
    HapticFeedback.selectionClick();
    final l10n = L10n.of(context);
    if (!await confirmDelete(
      context,
      l10n.forgetCommand(command),
      l10n.forgetCommandBody,
      action: l10n.forget,
    )) {
      return;
    }
    await widget.ssh.forgetHistory(command);
    if (mounted) _find();
  }

  void _onBell() {
    switch (_live.look.bell) {
      case Bell.sound:
        SystemSound.play(SystemSoundType.alert);
      case Bell.vibrate:
        HapticFeedback.vibrate();
      case Bell.off || Bell.flash:
    }
  }

  /// The app's own keys never reach the shell. Those of the window are the shell widget's to act on.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final action = terminalPrefs.actionFor(event);
    if (action == null) return _onSelectKey(event);
    final suggesting =
        action == AppKey.acceptSuggestion || action == AppKey.nextSuggestion;
    if (suggesting && _suggested.isEmpty) return _onSelectKey(event);
    if (event is KeyUpEvent) return KeyEventResult.handled;
    switch (action) {
      case AppKey.copy:
        _live.copy();
      case AppKey.paste:
        _paste();
      case AppKey.selectAll:
        _live.selectAll();
      case AppKey.larger:
        _live.zoom(_live.fontSize + 1);
      case AppKey.smaller:
        _live.zoom(_live.fontSize - 1);
      case AppKey.acceptSuggestion:
        _take(_suggested[_picked]);
      case AppKey.nextSuggestion:
        setState(() => _picked = (_picked + 1) % _suggested.length);
      default:
    }
    return KeyEventResult.handled;
  }

  /// Went to the selection, so the program is not told that it is let go either.
  LogicalKeyboardKey? _selectKey;

  /// Keys select as in an editor. Ctrl+A belongs to programs until something is selected.
  KeyEventResult _onSelectKey(KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent) {
      if (key != _selectKey) return KeyEventResult.ignored;
      _selectKey = null;
      return KeyEventResult.handled;
    }
    final pressed = KeyCombo.of(event);
    final selected = _live.controller.selection != null;
    if (selected && pressed == const KeyCombo(LogicalKeyboardKey.escape)) {
      _live.controller.clearSelection();
      _live.change(() => _live.selecting = false);
    } else if (selected &&
        pressed == const KeyCombo(LogicalKeyboardKey.keyA, control: true)) {
      _live.selectAll();
    } else if (!pressed.shift || !_extend(pressed)) {
      // Copying comes with Ctrl or Command, so those leave it.
      final writes =
          !pressed.control && !pressed.meta && !modifierKeys.contains(key);
      if (selected && writes) _live.controller.clearSelection();
      return KeyEventResult.ignored;
    }
    _selectKey = key;
    return KeyEventResult.handled;
  }

  bool _extend(KeyCombo pressed) {
    var key = pressed.key;
    var far = isApple ? pressed.alt : pressed.control;
    if (isApple && pressed.meta) {
      switch (key) {
        case LogicalKeyboardKey.arrowLeft:
          key = LogicalKeyboardKey.home;
        case LogicalKeyboardKey.arrowRight:
          key = LogicalKeyboardKey.end;
        case LogicalKeyboardKey.arrowUp:
          (key, far) = (LogicalKeyboardKey.home, true);
        case LogicalKeyboardKey.arrowDown:
          (key, far) = (LogicalKeyboardKey.end, true);
        default:
          return false;
      }
    } else if (pressed.meta || (isApple ? pressed.control : pressed.alt)) {
      return false;
    }
    final buffer = _live.terminal.buffer;
    final now = _live.controller.selection;
    // Without a selection, editors get these keys, and the page keys scroll.
    if (now == null &&
        (_live.terminal.isUsingAltBuffer ||
            key == LogicalKeyboardKey.pageUp ||
            key == LogicalKeyboardKey.pageDown)) {
      return false;
    }
    final cursor = CellOffset(buffer.cursorX, buffer.absoluteCursorY);
    final to = moveSelection(buffer, now?.end ?? cursor, key, far: far);
    if (to == null) return false;
    _live.select(now?.begin ?? cursor, to);
    _reveal(to.y);
    return true;
  }

  void _reveal(int line) {
    final view = _view.currentState;
    final scroll = view?.scrollableState?.position;
    if (view == null || scroll == null) return;
    final height = view.renderTerminal.lineHeight;
    final top = line * height;
    final to = scroll.pixels.clamp(
      top + height - scroll.viewportDimension,
      top,
    );
    if (to != scroll.pixels) {
      scroll.jumpTo(to.clamp(scroll.minScrollExtent, scroll.maxScrollExtent));
    }
  }

  /// Where a mouse last clicked, for the next click with Shift.
  CellAnchor? _clicked;

  /// Where a click with Shift began, and what was selected then.
  (Offset, CellOffset, CellOffset)? _shiftClick;

  void _onMouseDown(PointerDownEvent event) {
    _shiftClick = null;
    if (event.buttons != kPrimaryButton) return;
    final buffer = _live.terminal.buffer;
    if (!HardwareKeyboard.instance.isShiftPressed) {
      final at = _view.currentState!.renderTerminal.getCellOffset(
        _local(event.position),
      );
      _clicked?.dispose();
      _clicked = buffer.createAnchorFromOffset(at);
      return;
    }
    final now = _live.controller.selectionFor(buffer)?.normalized;
    final clicked = _clicked;
    final from = clicked != null && buffer.ownsAnchor(clicked)
        ? clicked.offset
        : CellOffset(buffer.cursorX, buffer.absoluteCursorY);
    _shiftClick = (event.position, now?.begin ?? from, now?.end ?? from);
  }

  void _onMouseUp(PointerUpEvent event) {
    final click = _shiftClick;
    _shiftClick = null;
    if (click == null) return;
    final (down, begin, end) = click;
    if ((event.position - down).distance > kPrecisePointerPanSlop) return;
    // The view clears the selection on this click, first.
    scheduleMicrotask(() {
      final view = _view.currentState;
      if (view == null) return;
      final at = view.renderTerminal.getCellOffset(_local(event.position));
      if (at.isBefore(begin)) return _live.select(end, at);
      final wide = _live.terminal.buffer.lines[at.y].getWidth(at.x) == 2;
      _live.select(begin, CellOffset(at.x + (wide ? 2 : 1), at.y));
    });
  }

  bool get _asks => switch (widget.session.state) {
    SshAskTrust() || SshAskLogin() => true,
    _ => false,
  };

  /// Lets go of the keyboard, or the question could not take it.
  void _onSession() {
    if (_asks && _live.focus.hasFocus) _live.focus.unfocus();
  }

  void _toBottom() {
    final scroll = _view.currentState?.scrollableState?.position;
    scroll?.jumpTo(scroll.maxScrollExtent);
  }

  late final _hands = (
    open: () => _keyboard.open(context),
    close: _keyboard.close,
  );

  void _onFocus() {
    final deck = widget.deck!;
    if (!_live.focus.hasFocus) return _letGo();
    deck.keyboard = _hands;
    if (deck.below == Below.keyboard) deck.showKeyboard(_live);
  }

  void _letGo() {
    _keyboard.close();
    if (widget.deck!.keyboard == _hands) widget.deck!.keyboard = null;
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
    if (event.kind == PointerDeviceKind.mouse) return _onMouseDown(event);
    if (!widget.touch || event.kind != PointerDeviceKind.touch) return;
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
    if (event is PointerUpEvent && event.kind == PointerDeviceKind.mouse) {
      return _onMouseUp(event);
    }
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

  /// The panel stays open: its own button changes to the keyboard.
  void _raise() {
    if (widget.deck case final deck? when deck.below != Below.keys) {
      deck.showKeyboard(_live);
    }
  }

  void _tap(PointerEvent event) {
    if (_live.controller.selection == null) _raise();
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
      // Or the on-screen keyboard would close and come back.
      requestFocus: !widget.touch,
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
        PopupMenuItem(value: _live.selectAll, child: Text(l10n.selectAllText)),
        if (widget.touch)
          PopupMenuItem(
            value: () async => _live.change(() => _live.selecting = true),
            child: Text(l10n.selectText),
          ),
        PopupMenuItem(
          value: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => LookPage(
                host: widget.session.place.key,
                hostName: widget.session.title,
              ),
            ),
          ),
          child: Text(l10n.lookOf(widget.session.title)),
        ),
      ],
    );
    await chosen?.call();
  }

  Future<void> _paste() => pasteInto(context, _live);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.session,
      _live,
      terminalPrefs,
      widget.deck,
    ]),
    builder: (context, _) {
      final session = widget.session;
      final state = session.state;
      final colors = terminalPrefs
          .colors(_live.look.theme, Theme.of(context).colorScheme)
          .theme;
      final before = !_live.hasOutput && state is! SshConnected;
      // Questions keep the app's own colours, whatever the user made of the terminal's.
      return ColoredBox(
        color: _asks || before
            ? Theme.of(context).colorScheme.surface
            : colors.background,
        child: _asks || before
            ? SessionQuestion(session: session, onClose: widget.onClose)
            : Builder(
                builder: (context) {
                  // The terminal changes its size with the keyboard anyway, so a row that comes
                  // and goes with it, and not with the suggestions, makes nothing jump.
                  final row =
                      terminalPrefs.suggests && (widget.deck?.height ?? 0) > 0;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SessionStrip(session: session, onClose: widget.onClose),
                      if (_live.selecting) _selectStrip(context),
                      Expanded(child: _screen(context, colors, strip: !row)),
                      if (row)
                        ColoredBox(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLow,
                          child: _strip(),
                        ),
                    ],
                  );
                },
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

  Widget _strip() => SuggestionStrip(
    commands: _suggested,
    picked: widget.touch ? null : _picked,
    onTake: _take,
    onForget: _forget,
  );

  Widget _screen(
    BuildContext context,
    TerminalTheme colors, {
    required bool strip,
  }) => Stack(
    fit: StackFit.expand,
    children: [
      _terminal(context, colors),
      if (_live.look.bell == Bell.flash) _Flash(_live.bell, colors.cursor),
      if (strip && _suggested.isNotEmpty)
        // Built during layout, when the terminal already knows its new cursor.
        LayoutBuilder(
          builder: (context, box) => switch (_besideCursor(box.maxHeight)) {
            null => const SizedBox.shrink(),
            final top => Stack(
              children: [
                Positioned(left: 0, right: 0, top: top, child: _strip()),
              ],
            ),
          },
        ),
    ],
  );

  /// Under the line that is typed, or above it at the bottom of the screen.
  double? _besideCursor(double height) {
    final render = _view.currentState?.renderTerminal;
    if (render == null || !render.hasSize) return null;
    final at = render.cursorOffset.dy + _live.look.padding;
    final row = render.cellSize.height;
    if (at < 0 || at + row > height + 1) return null;
    final under = at + row + 4;
    return under + SuggestionStrip.height <= height
        ? under
        : at - 4 - SuggestionStrip.height;
  }

  Widget _terminal(BuildContext context, TerminalTheme colors) {
    final look = _live.look;
    final view = TerminalView(
      _live.terminal,
      key: _view,
      controller: _live.controller,
      focusNode: _live.focus,
      autofocus: widget.autofocus,
      theme: colors,
      padding: EdgeInsets.all(look.padding),
      textStyle: terminalStyle(look, size: _live.fontSize),
      cursorType: look.cursor,
      cursorBlink: look.blink && !MediaQuery.disableAnimationsOf(context),
      shortcuts: _viewKeys,
      textScaler: MediaQuery.textScalerOf(context),
      keyboardAppearance: Theme.of(context).brightness,
      // Phones and tablets write through [SoftKeyboard].
      // Text from the system's input method can arrive after an Enter typed later, or twice, when
      // the app is busy: `rm x y` could run as `rm x`.
      // shortcut: no Chinese, Japanese or Korean input in a desktop terminal, until that is fixed.
      hardwareKeyboardOnly: true,
      // Read-only, it would let go of the on-screen keyboard at each short drop.
      readOnly: !widget.touch && widget.session.state is! SshConnected,
      onPaste: _paste,
      onKeyEvent: _onKey,
      onTapUp: (details, _) {
        if (details.kind != PointerDeviceKind.touch) _raise();
      },
      onSecondaryTapUp: (details, _) => _menu(details.globalPosition),
      onLongPressStart: (details, _) {
        if (_live.selecting || _fingers.length != 1) return;
        HapticFeedback.selectionClick();
        _hold = details.globalPosition;
        _down = null;
      },
    );
    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onUp,
      child: AbsorbPointer(absorbing: _live.selecting, child: view),
    );
  }
}

/// The view's own keys, without those the user can change.
final _viewKeys = {
  for (final MapEntry(:key, :value) in defaultTerminalShortcuts.entries)
    if (key is! SingleActivator ||
        key.trigger != LogicalKeyboardKey.keyC &&
            key.trigger != LogicalKeyboardKey.keyV &&
            key.trigger != LogicalKeyboardKey.keyA)
      key: value,
};

class _Flash extends StatelessWidget {
  const _Flash(this.bell, this.color);

  final ValueNotifier<int> bell;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder(
      valueListenable: bell,
      builder: (context, count, _) => count == 0
          ? const SizedBox.shrink()
          : TweenAnimationBuilder(
              key: ValueKey(count),
              tween: Tween(begin: 0.3, end: 0.0),
              duration: const Duration(milliseconds: 250),
              builder: (context, opacity, _) =>
                  ColoredBox(color: color.withValues(alpha: opacity)),
            ),
    ),
  );
}
