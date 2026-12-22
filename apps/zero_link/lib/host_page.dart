import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'widgets.dart';

class HostPage extends StatelessWidget {
  const HostPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => AppPage(
      state: state,
      main: _Devices(state: state),
      side: _PairPhone(state: state),
    ),
  );
}

class _Devices extends StatelessWidget {
  const _Devices({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final host = state.host!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.thisComputer, style: text.bodySmall),
        Text(state.deviceName, style: text.headlineSmall),
        const SizedBox(height: 4),
        if (host.addresses.isEmpty)
          Text(
            l10n.noNetwork,
            style: text.bodyMedium?.copyWith(color: theme.colorScheme.error),
          )
        else
          Wrap(
            spacing: 8,
            children: [
              Text(
                l10n.listening,
                style: text.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final address in host.addresses)
                SelectableText(
                  '${address.contains(':') ? '[$address]' : address}:${host.port}',
                  style: text.bodyMedium,
                ),
            ],
          ),
        const SizedBox(height: 36),
        Text(l10n.pairedDevices, style: text.titleMedium),
        const SizedBox(height: 8),
        const Divider(),
        if (state.peers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              l10n.noPairedDevices,
              style: text.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final peer in state.peers) ...[
          PeerRow(
            state: state,
            peer: peer,
            status: peer.status == PeerStatus.connected
                ? l10n.connected
                : l10n.notConnected,
          ),
          const Divider(),
        ],
      ],
    );
  }
}

class _PairPhone extends StatelessWidget {
  const _PairPhone({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final code = state.pairingCode;
    final left = code?.expires.difference(state.now()).inSeconds.clamp(0, 300);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.pairPhone, style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          l10n.pairPhoneHow,
          style: text.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 456),
          child: AspectRatio(
            aspectRatio: 1,
            child: code == null
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: theme.colorScheme.outline),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          state.pairingCodeFailed
                              ? state.host!.addresses.isEmpty
                                    ? l10n.codeNeedsNetwork
                                    : l10n.codeFailed
                              : l10n.starting,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  )
                : _QrCode(code.uri),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (left != null)
              Text(
                l10n.codeExpires(
                  '${left ~/ 60}:${'${left % 60}'.padLeft(2, '0')}',
                ),
              ),
            TextButton.icon(
              onPressed: state.newPairingCode,
              icon: const Icon(Icons.refresh, size: 20),
              label: Text(l10n.newCode),
            ),
          ],
        ),
        if (code != null) ...[
          const SizedBox(height: 16),
          Text(l10n.pairingLink, style: text.bodySmall),
          SelectableText(code.uri, maxLines: 2, style: text.bodySmall),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: code.uri));
              messenger.showSnackBar(SnackBar(content: Text(l10n.linkCopied)));
            },
            icon: const Icon(Icons.copy, size: 18),
            label: Text(l10n.copyLink),
          ),
        ],
      ],
    );
  }
}

/// Dark on white in both themes: many scanners can't read an inverted code.
class _QrCode extends StatelessWidget {
  const _QrCode(this.data);

  final String data;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: QrImageView(
        data: data,
        backgroundColor: Colors.white,
        // The standard asks for a quiet zone of four modules; this holds from version 4 up.
        padding: EdgeInsets.all(box.maxWidth * 0.09),
        semanticsLabel: L10n.of(context).pairingCode,
      ),
    ),
  );
}
