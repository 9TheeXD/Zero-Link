import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'scan_page.dart';
import 'widgets.dart';

class ClientPage extends StatelessWidget {
  const ClientPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => AppPage(
      state: state,
      main: state.peers.isEmpty ? const _Empty() : _Computers(state: state),
      side: _Nearby(state: state),
      bottom: FilledButton.icon(
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => ScanPage(state: state))),
        icon: const Icon(Icons.qr_code_scanner, size: 20),
        label: Text(L10n.of(context).addComputer),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final steps = [l10n.emptyStep1, l10n.emptyStep2, l10n.emptyStep3];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.emptyTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        for (final (i, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${i + 1}',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(step, style: theme.textTheme.bodyLarge)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Computers extends StatelessWidget {
  const _Computers({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.computers, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Divider(),
        for (final peer in state.peers) ...[
          PeerRow(
            state: state,
            peer: peer,
            status: switch (peer.status) {
              PeerStatus.connected => l10n.connected,
              PeerStatus.connecting => l10n.connecting,
              PeerStatus.disconnected =>
                state.isNearby(peer) ? l10n.nearby : l10n.notFound,
            },
            actions: [
              if (peer.status == PeerStatus.connected)
                OutlinedButton(
                  onPressed: () => state.disconnect(peer),
                  child: Text(l10n.disconnect),
                )
              else
                OutlinedButton(
                  onPressed: peer.status == PeerStatus.connecting
                      ? null
                      : () => state.connect(peer),
                  child: Text(l10n.connect),
                ),
            ],
          ),
          const Divider(),
        ],
      ],
    );
  }
}

class _Nearby extends StatelessWidget {
  const _Nearby({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final found = state.unpairedNearby;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.foundNearby, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        const Divider(),
        if (found.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              state.discoveryFailed
                  ? l10n.searchFailed
                  : state.peers.isEmpty
                  ? l10n.searching
                  : l10n.searchNone,
              style: muted,
            ),
          ),
        for (final host in found) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  host.name,
                  style: theme.textTheme.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(l10n.nearbyUnpaired, style: muted),
              ],
            ),
          ),
          const Divider(),
        ],
      ],
    );
  }
}
