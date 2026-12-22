import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

import '../l10n/l10n.dart';
import 'terminal.dart';

/// The keys an on-screen keyboard lacks.
class KeyBar extends StatelessWidget {
  const KeyBar(this.live, {super.key});

  final LiveTerminal live;

  static const _symbols =
      r'|/-~_\&;:"'
      "'"
      r'*$<>()[]{}=`#';

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    Widget key(String label, TerminalKey key) =>
        BarKey(label: label, onTap: () => live.key(key));
    Widget arrow(IconData icon, String name, TerminalKey key) =>
        BarKey(icon: icon, label: name, onTap: () => live.key(key));
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) => SizedBox(
        // Nothing takes keys before there is a screen.
        height: live.hasOutput ? 48 : 0,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          children: [
            key('Esc', TerminalKey.escape),
            key('Tab', TerminalKey.tab),
            _held('Ctrl', live.control, (next) => live.control = next),
            _held('Alt', live.alt, (next) => live.alt = next),
            arrow(
              Icons.keyboard_arrow_left,
              l10n.keyLeft,
              TerminalKey.arrowLeft,
            ),
            arrow(
              Icons.keyboard_arrow_down,
              l10n.keyDown,
              TerminalKey.arrowDown,
            ),
            arrow(Icons.keyboard_arrow_up, l10n.keyUp, TerminalKey.arrowUp),
            arrow(
              Icons.keyboard_arrow_right,
              l10n.keyRight,
              TerminalKey.arrowRight,
            ),
            for (final symbol in _symbols.split(''))
              BarKey(
                label: symbol,
                onTap: () => live.terminal.textInput(symbol),
              ),
            key('Home', TerminalKey.home),
            key('End', TerminalKey.end),
            key('PgUp', TerminalKey.pageUp),
            key('PgDn', TerminalKey.pageDown),
          ],
        ),
      ),
    );
  }

  /// One tap holds it for the next key, a second one until it is tapped again.
  Widget _held(String label, Sticky now, ValueChanged<Sticky> set) => BarKey(
    label: label,
    held: now,
    onTap: () => live.change(
      () => set(Sticky.values[(now.index + 1) % Sticky.values.length]),
    ),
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
