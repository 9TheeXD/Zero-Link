import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';

/// Above every section, who sees this screen, and the way to end it.
class ViewersBar extends StatelessWidget {
  const ViewersBar(this.state, {super.key});

  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final l10n = L10n.of(context);
      final theme = Theme.of(context);
      if (state.viewers.isEmpty) return const SizedBox.shrink();
      return Material(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final viewer in state.viewers)
                Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          viewerLine(l10n, viewer),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 0,
                      child: TextButton(
                        onPressed: () => state.stopSharing(viewer),
                        child: Text(
                          l10n.stopSharing,
                          semanticsLabel: '${l10n.stopSharing} ${viewer.name}',
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
    },
  );
}
