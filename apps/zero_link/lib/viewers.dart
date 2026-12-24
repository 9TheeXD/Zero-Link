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
    builder: (context, _) => state.viewers.isEmpty
        ? const SizedBox.shrink()
        : Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height / 3,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final viewer in state.viewers) _line(context, viewer),
                  ],
                ),
              ),
            ),
          ),
  );

  Widget _line(BuildContext context, Peer viewer) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    // The button goes below when the text is large.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Semantics(
          liveRegion: true,
          child: Text.rich(
            TextSpan(
              children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 10),
                    child: Icon(
                      Icons.visibility_outlined,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                TextSpan(text: viewerLine(l10n, viewer)),
              ],
            ),
            style: theme.textTheme.bodyMedium,
          ),
        ),
        TextButton(
          onPressed: () => state.stopSharing(viewer),
          child: Text(
            l10n.stopSharing,
            semanticsLabel: '${l10n.stopSharing} ${viewer.name}',
          ),
        ),
      ],
    );
  }
}
