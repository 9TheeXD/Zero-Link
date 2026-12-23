import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

import '../l10n/l10n.dart';
import 'key_pages.dart';
import 'keys_page.dart';
import 'snippets_page.dart';
import 'ssh.dart';
import 'terminal.dart';
import 'terminal_prefs.dart';

String readyPageName(L10n l10n, ReadyPage page) => switch (page) {
  ReadyPage.basic => l10n.pageBasic,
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

/// The user's pages of keys, below the terminal: one at a time, swiped or chosen.
class KeyBar extends StatefulWidget {
  const KeyBar(this.live, {super.key, required this.ssh});

  final LiveTerminal live;
  final SshBackend ssh;

  @override
  State<KeyBar> createState() => _KeyBarState();
}

class _KeyBarState extends State<KeyBar> with WidgetsBindingObserver {
  int _at = 0;

  /// How far a finger went past the end of a page.
  double _pulled = 0;
  bool _keyboard = false;

  LiveTerminal get _live => widget.live;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The keyboard came back, so a page in its place gives way.
  @override
  void didChangeMetrics() {
    final shown = View.of(context).viewInsets.bottom > 0;
    if (shown == _keyboard) return;
    _keyboard = shown;
    final pages = keyPages(L10n.of(context));
    if (shown && _at < pages.length && pages[_at].grid) {
      final bar = pages.indexWhere((page) => !page.grid);
      if (bar >= 0) setState(() => _at = bar);
    }
  }

  void _open(int at, List<KeyPage> pages) {
    setState(() => _at = at % pages.length);
    if (pages[_at].grid) _hideKeyboard();
  }

  void _hideKeyboard() =>
      SystemChannels.textInput.invokeMethod('TextInput.hide');

  void _press(PadKey key, List<KeyPage> pages) {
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
            if (_keyboard) {
              _hideKeyboard();
            } else {
              _live.focus.requestFocus();
              SystemChannels.textInput.invokeMethod('TextInput.show');
            }
          case PadAction.nextPage:
            _open(_at + 1, pages);
          case PadAction.previousPage:
            _open(_at - 1, pages);
          case PadAction.larger:
            _live.zoom(_live.fontSize + 1);
          case PadAction.smaller:
            _live.zoom(_live.fontSize - 1);
          case PadAction.savedCommands:
            pickSnippet(context, widget.ssh, _live.session);
        }
    }
  }

  bool _onScroll(ScrollNotification scroll, List<KeyPage> pages) {
    switch (scroll) {
      case ScrollStartNotification():
        _pulled = 0;
      case OverscrollNotification(:final overscroll, dragDetails: _?):
        _pulled += overscroll;
      case ScrollEndNotification() when _pulled.abs() > 40 && pages.length > 1:
        final step = _pulled > 0 ? 1 : -1;
        _pulled = 0;
        _open(_at + step, pages);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_live, terminalPrefs, widget.ssh]),
    builder: (context, _) {
      // Nothing takes keys before there is a screen.
      if (!_live.hasOutput) return const SizedBox(height: 0);
      final pages = keyPages(L10n.of(context));
      final page = pages[_at = _at.clamp(0, pages.length - 1)];
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (scroll) => _onScroll(scroll, pages),
              child: page.grid ? _grid(page, pages) : _bar(page, pages),
            ),
          ),
          _menu(context, pages),
        ],
      );
    },
  );

  Widget _bar(KeyPage page, List<KeyPage> pages) => SizedBox(
    height: page.height,
    child: ListView(
      key: ValueKey(_at),
      scrollDirection: Axis.horizontal,
      // It tells of a pull past the end also when all keys fit.
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      padding: const EdgeInsets.only(left: 4),
      children: [for (final key in page.keys) _key(key, pages)],
    ),
  );

  Widget _grid(KeyPage page, List<KeyPage> pages) => GestureDetector(
    onHorizontalDragEnd: (drag) {
      final speed = drag.primaryVelocity ?? 0;
      if (speed.abs() > 200) _open(_at + (speed < 0 ? 1 : -1), pages);
    },
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.45,
      ),
      child: GridView(
        key: ValueKey(_at),
        shrinkWrap: true,
        primary: false,
        padding: const EdgeInsets.fromLTRB(4, 2, 0, 2),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: page.columns,
          mainAxisExtent: page.height,
        ),
        children: [for (final key in page.keys) _key(key, pages)],
      ),
    ),
  );

  Widget _key(PadKey key, List<KeyPage> pages) {
    final (label, icon) = padFace(L10n.of(context), widget.ssh, key);
    final held = key.kind != PadDo.keys
        ? null
        : switch (key.value) {
            'ctrl' => _live.control,
            'alt' => _live.alt,
            'shift' => _live.shift,
            _ => null,
          };
    void press() => _press(key, pages);
    final face = BarKey(
      label: label,
      icon: icon,
      held: held ?? Sticky.off,
      onTap: press,
    );
    return key.kind == PadDo.keys && held == null && !key.value.contains(' ')
        ? Repeating(press: press, child: face)
        : face;
  }

  Widget _menu(BuildContext context, List<KeyPage> pages) {
    final l10n = L10n.of(context);
    return PopupMenuButton<VoidCallback>(
      tooltip: l10n.keyPages,
      icon: const Icon(Icons.apps),
      onSelected: (run) => run(),
      itemBuilder: (context) => [
        for (final (i, page) in pages.indexed)
          CheckedPopupMenuItem(
            checked: i == _at,
            value: () => _open(i, pages),
            child: Text(page.name.isEmpty ? l10n.pageNumber(i + 1) : page.name),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: () => _press(const PadKey(PadDo.app, 'keyboard'), pages),
          child: Text(l10n.keyboardShowHide),
        ),
        PopupMenuItem(
          value: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => KeysPage(ssh: widget.ssh)),
          ),
          child: Text(l10n.editKeys),
        ),
      ],
    );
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
  });

  final String label;
  final IconData? icon;
  final Sticky held;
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
        // Focus stays in the terminal, or the keyboard would close.
        canRequestFocus: false,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48),
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10),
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
