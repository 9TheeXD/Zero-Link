import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'camera/cameras.dart';
import 'l10n/l10n.dart';

/// Above every section, who sees this screen or has the camera of this phone, which phone is the
/// camera of this computer, and the way to end it.
class ViewersBar extends StatelessWidget {
  const ViewersBar(this.state, {super.key});

  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final l10n = L10n.of(context);
      final cameras = state.cameras;
      final lines = [
        for (final user in cameras.users)
          _line(
            context,
            Icons.photo_camera_outlined,
            cameraUserLine(l10n, user),
            l10n.cameraStop,
            user,
            () => cameras.stop(user),
          ),
        for (final viewer in state.viewers)
          _line(
            context,
            Icons.visibility_outlined,
            viewerLine(l10n, viewer),
            l10n.stopSharing,
            viewer,
            () => state.stopSharing(viewer),
          ),
        if (cameras.current case final camera?)
          _line(
            context,
            Icons.photo_camera_outlined,
            l10n.cameraIs(camera.peer.name),
            l10n.cameraStop,
            camera.peer,
            cameras.close,
          ),
      ];
      if (lines.isEmpty) return const SizedBox.shrink();
      return Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height / 3,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: lines,
            ),
          ),
        ),
      );
    },
  );

  Widget _line(
    BuildContext context,
    IconData icon,
    String what,
    String stop,
    Peer who,
    VoidCallback onStop,
  ) {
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
                      icon,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                TextSpan(text: what),
              ],
            ),
            style: theme.textTheme.bodyMedium,
          ),
        ),
        TextButton(
          onPressed: onStop,
          child: Text(stop, semanticsLabel: '$stop ${who.name}'),
        ),
      ],
    );
  }
}
