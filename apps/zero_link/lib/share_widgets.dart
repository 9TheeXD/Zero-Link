import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'android.dart';
import 'app_state.dart';
import 'cards.dart';
import 'l10n/l10n.dart';
import 'share.dart';
import 'src/rust/api/share.dart';
import 'ssh/files_page.dart' show formatSize;
import 'widgets.dart';

String _bytes(BigInt bytes) => formatSize(bytes.toInt());

/// How it goes, or how it ended.
String transferStatus(L10n l10n, TransferInfo transfer, String name) {
  final done = l10n.bytesOf(_bytes(transfer.done), _bytes(transfer.total));
  return switch (transfer.state) {
    TransferState.asked => l10n.shareAsked(name),
    TransferState.running => done,
    TransferState.paused => l10n.sharePaused(done),
    TransferState.done when transfer.incoming => l10n.shareReceived(name),
    TransferState.done => l10n.shareSent(name),
    TransferState.refused => l10n.shareRefused(name),
    TransferState.cancelled => l10n.shareCancelled(name),
    TransferState.noSpace when transfer.incoming => l10n.shareNoSpaceHere,
    TransferState.noSpace => l10n.shareNoSpace(name),
    TransferState.notSaved when transfer.incoming => l10n.shareNotSavedHere,
    TransferState.notSaved => l10n.shareNotSaved(name),
    TransferState.unreadable => l10n.shareUnreadable,
    TransferState.unavailable => l10n.shareUnavailable(name),
  };
}

/// For the card of the device while something is on its way. Null otherwise.
String? transferLine(L10n l10n, List<TransferInfo> transfers) {
  final running = transfers.where((t) => t.state == TransferState.running);
  final transfer = running.firstOrNull;
  if (transfer == null) return null;
  final percent = (_progress(transfer) * 100).floor();
  return '${transfer.incoming ? l10n.receiving : l10n.sending} $percent%';
}

double _progress(TransferInfo transfer) =>
    transfer.total == BigInt.zero ? 0 : transfer.done / transfer.total;

/// Asks whether this device wants the files. It goes away by itself when the sender gives up.
class OfferDialog extends StatefulWidget {
  const OfferDialog({super.key, required this.sharing, required this.offer});

  final Sharing sharing;
  final TransferInfo offer;

  @override
  State<OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<OfferDialog> {
  static const _shown = 5;

  @override
  void initState() {
    super.initState();
    widget.sharing.addListener(_look);
  }

  @override
  void dispose() {
    widget.sharing.removeListener(_look);
    super.dispose();
  }

  void _look() {
    final route = ModalRoute.of(context)!;
    // Perhaps not the one on top.
    if (!widget.sharing.isAsked(widget.offer.id) && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final offer = widget.offer;
    final more = offer.count - _shown;
    return FormKeys(
      child: AlertDialog(
        title: Text(l10n.offerTitle(widget.sharing.nameOf(offer))),
        scrollable: true,
        content: SizedBox(
          width: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final name in offer.names.take(_shown))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(name, style: text.bodyLarge),
                ),
              if (more > 0) Text(l10n.andMore(more), style: text.bodyLarge),
              const SizedBox(height: 12),
              Text(l10n.offerSize(offer.count, _bytes(offer.total))),
              const SizedBox(height: 4),
              Text(switch (widget.sharing.folder) {
                final folder? => l10n.offerFolder(folder),
                null when defaultTargetPlatform == TargetPlatform.iOS =>
                  l10n.offerFilesApp,
                null => l10n.offerDownloads,
              }, style: text.bodySmall),
            ],
          ),
        ),
        actions: [
          TextButton(
            autofocus: byKeyboard,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.refuse),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.accept),
          ),
        ],
      ),
    );
  }
}

/// What this device and [peer] can give each other now, and what is on its way.
class ShareSection extends StatelessWidget {
  const ShareSection({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final sharing = state.sharing;
    final connected = peer.status == PeerStatus.connected;
    Future<void> say(Future<String?> Function() act) async {
      final messenger = ScaffoldMessenger.of(context);
      if (await act() case final said?) {
        messenger.showSnackBar(SnackBar(content: Text(said)));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (connected && !peer.shares)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(l10n.sharingNeedsUpdate(peer.name)),
          ),
        if (connected && peer.shares) ...[
          FilledButton.tonalIcon(
            onPressed: () => say(() async {
              final files = await openFiles();
              if (files.isEmpty) return null;
              final paths = [for (final file in files) file.path];
              return sharing.send(l10n, peer, paths);
            }),
            icon: const Icon(Icons.upload_file),
            label: Text(l10n.sendFiles),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => say(() => sharing.sendClipboard(l10n, peer)),
            icon: const Icon(Icons.content_paste_go),
            label: Text(l10n.sendClipboard),
          ),
          const SizedBox(height: 8),
        ],
        ListenableBuilder(
          listenable: sharing,
          builder: (context, _) => Column(
            children: [
              for (final transfer in sharing.of(peer))
                _TransferRow(
                  key: ValueKey(transfer.id),
                  transfer: transfer,
                  name: peer.name,
                  onClose: () => sharing.close(transfer),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Below the switch for the clipboard until Android tells Zero Link of what is copied in other apps.
class ClipboardSetup extends StatefulWidget {
  const ClipboardSetup({super.key});

  @override
  State<ClipboardSetup> createState() => _ClipboardSetupState();
}

class _ClipboardSetupState extends State<ClipboardSetup> {
  late final _lifecycle = AppLifecycleListener(onResume: _look);

  /// What is left to do. Nothing while it is ready.
  ShellState _shell = ShellState.ready;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _look();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final shell = await AndroidSharing.hearsClipboard()
        ? ShellState.ready
        : await AndroidSharing.shellState();
    if (mounted) setState(() => _shell = shell);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final (label, act) = switch (_shell) {
      ShellState.ready => (null, null),
      ShellState.unasked => (l10n.shellAsk, AndroidSharing.setUpShell),
      // The steps are of the builds that need Shizuku for the control, too.
      _ when !controllable => (l10n.shellSetUp, () => showShellSteps(context)),
      ShellState.missing => (l10n.shellGet, AndroidSharing.setUpShell),
      ShellState.stopped => (l10n.shellOpen, AndroidSharing.setUpShell),
    };
    if (label == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.clipboardSetup, style: text),
          const SizedBox(height: 8),
          FilledButton.tonal(onPressed: act, child: Text(label)),
        ],
      ),
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({
    super.key,
    required this.transfer,
    required this.name,
    required this.onClose,
  });

  final TransferInfo transfer;
  final String name;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final files = filesTitle(l10n, transfer);
    final over = isOver(transfer.state);
    final failed = over && transfer.state != TransferState.done;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            transfer.incoming ? Icons.download : Icons.upload,
            size: 22,
            color: colors.onSurfaceVariant,
            semanticLabel: transfer.incoming ? l10n.receiving : l10n.sending,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  files,
                  style: theme.textTheme.bodyMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [
                    transferStatus(l10n, transfer, name),
                    if (transfer.detail.isNotEmpty) transfer.detail,
                  ].join('\n'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: failed ? colors.error : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (!over && transfer.state != TransferState.asked) ...[
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: _progress(transfer),
                    semanticsLabel: files,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: onClose,
            tooltip: over ? l10n.removeFromList(files) : l10n.cancelCopy(files),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// Asks which device gets what another app shared, while the files are still being copied.
class ShareToDialog extends StatefulWidget {
  const ShareToDialog({super.key, required this.state, required this.files});

  final AppState state;
  final Future<List<String>> files;

  @override
  State<ShareToDialog> createState() => _ShareToDialogState();
}

class _ShareToDialogState extends State<ShareToDialog> {
  bool _sending = false;
  String? _failure;

  Future<void> _send(Peer peer) async {
    final l10n = L10n.of(context);
    setState(() {
      _sending = true;
      _failure = null;
    });
    String? failure;
    try {
      final files = await widget.files;
      // Closed in the meantime.
      if (!mounted) return;
      failure = await widget.state.sharing.send(l10n, peer, files);
    } catch (_) {
      failure = l10n.shareFailed;
    }
    if (!mounted) return;
    if (failure == null) {
      Navigator.pop(context, peer);
    } else {
      setState(() {
        _sending = false;
        _failure = failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) {
      final l10n = L10n.of(context);
      final peers = [
        for (final peer in widget.state.peers)
          if (peer.status == PeerStatus.connected && peer.shares) peer,
      ];
      return AlertDialog(
        title: Text(l10n.shareTo),
        scrollable: true,
        content: SizedBox(
          width: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_sending)
                Text(l10n.sharePreparing)
              else if (peers.isEmpty)
                Text(l10n.shareNobody)
              else
                for (final peer in peers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: deviceTile(peer.os, peer.kind),
                    title: Text(peer.name),
                    onTap: () => _send(peer),
                  ),
              if (_failure case final failure?) ErrorLine(failure),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
        ],
      );
    },
  );
}
