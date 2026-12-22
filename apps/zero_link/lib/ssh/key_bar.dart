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
        _Key(label: label, onTap: () => live.key(key));
    Widget arrow(IconData icon, String name, TerminalKey key) =>
        _Key(icon: icon, label: name, onTap: () => live.key(key));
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
              _Key(label: symbol, onTap: () => live.terminal.textInput(symbol)),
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
  Widget _held(String label, Sticky now, ValueChanged<Sticky> set) => _Key(
    label: label,
    held: now,
    onTap: () => live.change(
      () => set(Sticky.values[(now.index + 1) % Sticky.values.length]),
    ),
  );
}

class _Key extends StatelessWidget {
  const _Key({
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
