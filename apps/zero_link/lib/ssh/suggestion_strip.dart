import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../shortcuts.dart';
import 'terminal_prefs.dart';

/// Commands to fill in with one tap, next to the line that is typed.
class SuggestionStrip extends StatelessWidget {
  const SuggestionStrip({
    super.key,
    required this.commands,
    required this.picked,
    required this.onTake,
    required this.onForget,
  });

  final List<String> commands;

  /// The one a key would take. Null without a keyboard.
  final int? picked;
  final ValueChanged<String> onTake, onForget;

  static const height = 48.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: commands.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (context, i) => _item(context, commands[i], i == picked),
    ),
  );

  Widget _item(BuildContext context, String command, bool picked) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);
    final key = terminalPrefs.shortcuts[AppKey.acceptSuggestion];
    return Semantics(
      button: true,
      label: l10n.fillIn(command),
      excludeSemantics: true,
      onTap: () => onTake(command),
      onLongPress: () => onForget(command),
      child: Material(
        color: colors.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: picked ? colors.primary : colors.outline,
            width: picked ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Focus stays in the terminal, or the keyboard would close.
          canRequestFocus: false,
          onTap: () => onTake(command),
          onLongPress: () => onForget(command),
          onSecondaryTap: () => onForget(command),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: Text(
                    command,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: scaler,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: terminalFonts.first,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                if (picked && key != null) ...[
                  const SizedBox(width: 12),
                  Text(
                    key.label,
                    textScaler: scaler,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
