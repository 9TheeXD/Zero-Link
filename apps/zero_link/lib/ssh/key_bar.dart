import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

import '../cards.dart' show SlantBorder;
import '../l10n/l10n.dart';
import '../widgets.dart';
import 'deck.dart';
import 'key_pages.dart';
import 'key_panel.dart';
import 'keys_page.dart';
import 'snippets_page.dart';
import 'ssh.dart';
import 'terminal.dart';
import 'terminal_prefs.dart';

String readyPageName(L10n l10n, ReadyPage page) => switch (page) {
  ReadyPage.basic => l10n.pageBasic,
  ReadyPage.control => l10n.pageControl,
  ReadyPage.symbols => l10n.pageSymbols,
  ReadyPage.functionKeys => l10n.pageFunctionKeys,
  ReadyPage.tmux => 'tmux',
  ReadyPage.vim => 'vim',
  ReadyPage.git => 'git',
  ReadyPage.docker => 'docker',
};

/// The user's pages, or those the app starts with.
List<KeyPage> keyPages(L10n l10n) =>
    terminalPrefs.pages ??
    [
      for (final page in [
        ReadyPage.basic,
        ReadyPage.control,
        ReadyPage.symbols,
        ReadyPage.functionKeys,
      ])
        readyPage(page, readyPageName(l10n, page)),
    ];

String padActionName(L10n l10n, PadAction action) => switch (action) {
  PadAction.paste => l10n.paste,
  PadAction.copy => l10n.copy,
  PadAction.selectText => l10n.selectText,
  PadAction.keyboard => l10n.keyboardShowHide,
  PadAction.nextPage => l10n.nextPage,
  PadAction.previousPage => l10n.previousPage,
  PadAction.larger => l10n.larger,
  PadAction.smaller => l10n.smaller,
  PadAction.savedCommands => l10n.snippets,
};

const _actionIcons = {
  PadAction.paste: Icons.content_paste,
  PadAction.copy: Icons.copy,
  PadAction.selectText: Icons.select_all,
  PadAction.keyboard: Icons.keyboard_outlined,
  PadAction.nextPage: Icons.keyboard_double_arrow_right,
  PadAction.previousPage: Icons.keyboard_double_arrow_left,
  PadAction.larger: Icons.text_increase,
  PadAction.smaller: Icons.text_decrease,
  PadAction.savedCommands: Icons.code,
};

/// What a key says of itself, and the icon that stands for it where there is one.
(String, IconData?) padFace(L10n l10n, SshBackend ssh, PadKey key) {
  if (key.label case final label?) return (label, null);
  return switch (key.kind) {
    PadDo.keys => switch (key.value) {
      'left' => (l10n.keyLeft, Icons.keyboard_arrow_left),
      'down' => (l10n.keyDown, Icons.keyboard_arrow_down),
      'up' => (l10n.keyUp, Icons.keyboard_arrow_up),
      'right' => (l10n.keyRight, Icons.keyboard_arrow_right),
      _ => (parseStrokes(key.value)!.map(strokeLabel).join(' '), null),
    },
    PadDo.saved => (
      ssh.snippets.where((s) => s.id == key.value).firstOrNull?.name ??
          l10n.commandGone,
      null,
    ),
    PadDo.app => () {
      final action = PadAction.values.byName(key.value);
      return (padActionName(l10n, action), _actionIcons[action]);
    }(),
    PadDo.text || PadDo.run => (key.value.trim(), null),
  };
}

/// The user's keys below a terminal: a bar that is swiped, and the panel that takes turns with the
/// keyboard under it.
class KeyBar extends StatefulWidget {
  const KeyBar(this.live, {super.key, required this.ssh, required this.deck});

  final LiveTerminal live;
  final SshBackend ssh;
  final Deck deck;

  @override
  State<KeyBar> createState() => _KeyBarState();
}

class _KeyBarState extends State<KeyBar> with WidgetsBindingObserver {
  int _at = 0;

  /// How far a finger went past the end of a page.
  double _pulled = 0;

  LiveTerminal get _live => widget.live;
  Deck get _deck => widget.deck;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _deck.covered = !(ModalRoute.isCurrentOf(context) ?? true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The keyboard takes more or less of the place on its way.
  @override
  void didChangeMetrics() => setState(() {});

  void _press(PadKey key) {
    switch (key.kind) {
      case PadDo.keys:
        parseStrokes(key.value)!.forEach(_live.stroke);
      case PadDo.text:
        _live.terminal.textInput(key.value);
      case PadDo.run:
        _live.terminal.textInput(key.value);
        _live.key(TerminalKey.enter);
      case PadDo.saved:
        for (final snippet in widget.ssh.snippets) {
          if (snippet.id == key.value) sendSnippet(context, _live, snippet);
        }
      case PadDo.app:
        switch (PadAction.values.byName(key.value)) {
          case PadAction.paste:
            pasteInto(context, _live);
          case PadAction.copy:
            _live.copy();
          case PadAction.selectText:
            _live.change(() => _live.selecting = !_live.selecting);
          case PadAction.keyboard:
            _deck.below == Below.keyboard && _deck.height > 0
                ? _deck.hide()
                : _deck.showKeyboard(_live);
          case PadAction.nextPage:
            setState(() => _at++);
          case PadAction.previousPage:
            setState(() => _at--);
          case PadAction.larger:
            _live.zoom(_live.fontSize + 1);
          case PadAction.smaller:
            _live.zoom(_live.fontSize - 1);
          case PadAction.savedCommands:
            _deck.showKeys(commands: true);
        }
    }
  }

  void _edit() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _deck.commands
          ? FormKeys(
              child: Scaffold(
                appBar: AppBar(title: Text(L10n.of(context).snippets)),
                body: SafeArea(child: SnippetsPage(ssh: widget.ssh)),
              ),
            )
          : KeysPage(ssh: widget.ssh),
    ),
  );

  bool _onScroll(ScrollNotification scroll) {
    switch (scroll) {
      case ScrollStartNotification():
        _pulled = 0;
      case OverscrollNotification(:final overscroll, dragDetails: _?):
        _pulled += overscroll;
      case ScrollEndNotification() when _pulled.abs() > 40:
        final step = _pulled > 0 ? 1 : -1;
        _pulled = 0;
        setState(() => _at += step);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_live, terminalPrefs, widget.ssh, _deck]),
    builder: (context, _) {
      // Nothing takes keys before there is a screen.
      if (!_live.hasOutput) return const SizedBox(height: 0);
      final pages = keyPages(L10n.of(context));
      final bars = [
        for (final page in pages)
          if (!page.grid) page,
      ];
      _at = bars.isEmpty ? 0 : _at % bars.length;
      final keys = _deck.below == Below.keys;
      return PopScope(
        canPop: !keys,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && keys) _deck.hide();
        },
        // Focus stays in the terminal, or the keyboard would close.
        child: ExcludeFocus(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                // The same for both, so nothing above moves.
                height: bars.isEmpty ? KeyPage.minHeight : bars[_at].height,
                child: Row(
                  children: [
                    Expanded(
                      child: keys
                          ? PanelTabs(_deck, onEdit: _edit)
                          : bars.isEmpty
                          ? const SizedBox.shrink()
                          : NotificationListener(
                              onNotification: _onScroll,
                              child: _bar(bars[_at]),
                            ),
                    ),
                    ..._switches(context),
                  ],
                ),
              ),
              SizedBox(
                height: _deck.free,
                // Laid out in full from the start, while the keyboard still slides away.
                child: keys
                    ? ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topCenter,
                          minHeight: _deck.height - _systemBar,
                          maxHeight: _deck.height - _systemBar,
                          child: KeyPanel(
                            ssh: widget.ssh,
                            commands: _deck.commands,
                            pages: pages,
                            keyFor: (key) => _key(key, tight: true),
                            onSend: (snippet) =>
                                sendSnippet(context, _live, snippet),
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      );
    },
  );

  double get _systemBar {
    final view = View.of(context);
    return view.viewPadding.bottom / view.devicePixelRatio;
  }

  List<Widget> _switches(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    final keyboard = _deck.below == Below.keyboard;
    return [
      IconButton(
        style: IconButton.styleFrom(
          backgroundColor: colors.surfaceContainerHighest,
          shape: const SlantBorder(),
        ),
        onPressed: () =>
            keyboard ? _deck.showKeys() : _deck.showKeyboard(_live),
        tooltip: keyboard ? l10n.showKeys : l10n.showKeyboard,
        icon: Icon(keyboard ? Icons.apps : Icons.keyboard_outlined),
      ),
      if (_deck.below != Below.nothing && _deck.height > 0)
        IconButton(
          onPressed: _deck.hide,
          tooltip: l10n.hideKeyboard,
          icon: const Icon(Icons.keyboard_arrow_down),
        ),
    ];
  }

  Widget _bar(KeyPage page) => ListView(
    key: ValueKey(_at),
    scrollDirection: Axis.horizontal,
    // It tells of a pull past the end also when all keys fit.
    physics: const AlwaysScrollableScrollPhysics(
      parent: ClampingScrollPhysics(),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    children: [for (final key in page.keys) _key(key)],
  );

  Widget _key(PadKey key, {bool tight = false}) {
    final (label, icon) = padFace(L10n.of(context), widget.ssh, key);
    final held = key.kind != PadDo.keys
        ? null
        : switch (key.value) {
            'ctrl' => _live.control,
            'alt' => _live.alt,
            'shift' => _live.shift,
            _ => null,
          };
    void press() => _press(key);
    final face = BarKey(
      label: label,
      icon: icon,
      held: held ?? Sticky.off,
      tight: tight,
      onTap: press,
    );
    return key.kind == PadDo.keys && held == null && !key.value.contains(' ')
        ? Repeating(press: press, child: face)
        : face;
  }
}

/// Presses again and again while a finger holds it.
class Repeating extends StatefulWidget {
  const Repeating({super.key, required this.press, required this.child});

  final VoidCallback press;
  final Widget child;

  @override
  State<Repeating> createState() => _RepeatingState();
}

class _RepeatingState extends State<Repeating> {
  Timer? _timer;

  void _stop() => _timer?.cancel();

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    excludeFromSemantics: true,
    onLongPressStart: (_) {
      widget.press();
      _timer = Timer.periodic(
        const Duration(milliseconds: 60),
        (_) => widget.press(),
      );
    },
    onLongPressEnd: (_) => _stop(),
    onLongPressCancel: _stop,
    child: widget.child,
  );
}

class BarKey extends StatelessWidget {
  const BarKey({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.held = Sticky.off,
    this.tight = false,
  });

  final String label;
  final IconData? icon;
  final Sticky held;

  /// Its width is given, so the label may need all of it.
  final bool tight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locked = held == Sticky.locked;
    final color = locked ? colors.onPrimary : colors.onSurface;
    return Semantics(
      button: true,
      label: label,
      selected: held != Sticky.off,
      value: locked ? L10n.of(context).keyLocked : null,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48),
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          padding: EdgeInsets.symmetric(horizontal: tight ? 2 : 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: switch (held) {
              Sticky.off => colors.surfaceContainerHigh,
              Sticky.once => colors.surfaceContainerHighest,
              Sticky.locked => colors.primary,
            },
            borderRadius: BorderRadius.circular(8),
            border: held == Sticky.once
                ? Border.all(color: colors.primary, width: 2)
                : null,
          ),
          child: icon == null
              ? Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textScaler: TextScaler.noScaling,
                  style: theme.textTheme.labelLarge?.copyWith(color: color),
                )
              : Icon(icon, size: 22, color: color),
        ),
      ),
    );
  }
}

/// The Latin letter on the key where a Thai keyboard has [text], for shortcuts: Ctrl+แ is Ctrl+C.
String latinKey(String text) {
  // From A to Z on the Kedmanee layout. Escaped, as marks would join the letters before them.
  const thai =
      '\u0e1f\u0e34\u0e41\u0e01\u0e33\u0e14\u0e40\u0e49\u0e23\u0e48\u0e32\u0e2a\u0e17'
      '\u0e37\u0e19\u0e22\u0e46\u0e1e\u0e2b\u0e30\u0e35\u0e2d\u0e44\u0e1b\u0e31\u0e1c';
  final key = text.length == 1 ? thai.indexOf(text) : -1;
  return key < 0 ? text : String.fromCharCode(0x61 + key);
}
