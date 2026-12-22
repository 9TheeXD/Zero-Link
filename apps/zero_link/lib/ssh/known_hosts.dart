import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets.dart';
import 'ssh.dart';

class KnownHostsPage extends StatefulWidget {
  const KnownHostsPage({super.key, required this.ssh});

  final SshBackend ssh;

  @override
  State<KnownHostsPage> createState() => _KnownHostsPageState();
}

class _KnownHostsPageState extends State<KnownHostsPage> {
  String? _failure;

  Future<void> _forget(SshKnownHost host) async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.forgetHostTitle(formatAddress(host.address)),
      l10n.forgetHostBody,
      action: l10n.forget,
    );
    if (!sure) return;
    try {
      await widget.ssh.forgetHost(host);
      if (mounted) setState(() => _failure = null);
    } catch (_) {
      if (mounted) setState(() => _failure = l10n.saveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return PanelPage(
      title: l10n.knownHosts,
      child: ListenableBuilder(
        listenable: widget.ssh,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.ssh.knownHosts.isEmpty
                  ? l10n.knownHostsEmpty
                  : l10n.knownHostsHow,
            ),
            if (_failure case final failure?) ErrorLine(failure),
            const SizedBox(height: 12),
            for (final host in widget.ssh.knownHosts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatAddress(host.address),
                            style: text.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            host.fingerprint,
                            style: text.bodySmall?.copyWith(
                              fontFamily: 'Zero Link Mono',
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _forget(host),
                      tooltip: l10n.forgetHostTitle(
                        formatAddress(host.address),
                      ),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
