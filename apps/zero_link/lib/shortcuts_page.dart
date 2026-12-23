import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/l10n.dart';
import 'shortcuts.dart';
import 'ssh/terminal_prefs.dart';
import 'widgets.dart';

String appKeyName(L10n l10n, AppKey action) => switch (action) {
  AppKey.palette => l10n.search,
  AppKey.newTab => l10n.newSession,
  AppKey.closeTab => l10n.closeTab,
  AppKey.nextTab => l10n.nextTab,
  AppKey.previousTab => l10n.previousTab,
  AppKey.split => l10n.split,
  AppKey.savedCommands => l10n.snippets,
  AppKey.copy => l10n.copy,
  AppKey.paste => l10n.paste,
  AppKey.larger => l10n.largerText,
  AppKey.smaller => l10n.smallerText,
  AppKey.acceptSuggestion => l10n.acceptSuggestion,
  AppKey.nextSuggestion => l10n.nextSuggestion,
};

/// The keys the app keeps for itself, each one changeable.
class ShortcutsPage extends StatelessWidget {
  const ShortcutsPage({super.key});

  Future<void> _change(BuildContext context, AppKey action) async {
    final picked = await showDialog<(KeyCombo?,)>(
      context: context,
      builder: (_) => _PressDialog(action),
    );
    if (picked != null) terminalPrefs.setShortcut(action, picked.$1);
  }

  Future<void> _reset(BuildContext context) async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.resetShortcutsTitle,
      l10n.resetShortcutsBody,
      action: l10n.reset,
    );
    if (sure) terminalPrefs.resetShortcuts();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.shortcuts),
        actions: [
          TextButton(onPressed: () => _reset(context), child: Text(l10n.reset)),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListenableBuilder(
              listenable: terminalPrefs,
              builder: (context, _) {
                final all = terminalPrefs.shortcuts;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Text(l10n.shortcutsHow, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 10),
                    for (final MapEntry(key: action, value: combo)
                        in all.entries)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        title: Text(appKeyName(l10n, action)),
                        subtitle: switch (_problem(l10n, all, action, combo)) {
                          null => null,
                          final problem => Text(
                            problem,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        },
                        trailing: Text(
                          combo?.label ?? l10n.noShortcut,
                          style: theme.textTheme.titleSmall,
                        ),
                        onTap: () => _change(context, action),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

String? _problem(
  L10n l10n,
  Map<AppKey, KeyCombo?> all,
  AppKey action,
  KeyCombo? combo,
) {
  if (combo == null) return null;
  final same = [
    for (final MapEntry(key: other, :value) in all.entries)
      if (other != action && value == combo) appKeyName(l10n, other),
  ];
  if (same.isNotEmpty) return l10n.shortcutClash(same.join(', '));
  return combo.isForPrograms ? l10n.shortcutForPrograms : null;
}

/// Waits for a key. Returns it in a record, holding null for none.
class _PressDialog extends StatefulWidget {
  const _PressDialog(this.action);

  final AppKey action;

  @override
  State<_PressDialog> createState() => _PressDialogState();
}

class _PressDialogState extends State<_PressDialog> {
  late KeyCombo? _combo = terminalPrefs.shortcuts[widget.action];

  static final _modifiers = {
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.fn,
  };

  /// Tab, Enter and Escape alone still work the dialog.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent || _modifiers.contains(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    final combo = KeyCombo.of(event);
    if (!combo.isUsable) return KeyEventResult.ignored;
    setState(() => _combo = combo);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final problem = _problem(
      l10n,
      terminalPrefs.shortcuts,
      widget.action,
      _combo,
    );
    return Focus(
      onKeyEvent: _onKey,
      child: AlertDialog(
        title: Text(appKeyName(l10n, widget.action)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.pressShortcut),
              const SizedBox(height: 18),
              Semantics(
                liveRegion: true,
                child: Text(
                  _combo?.label ?? l10n.noShortcut,
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                problem ?? '',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, (null,)),
            child: Text(l10n.removeShortcut),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, (_combo,)),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
