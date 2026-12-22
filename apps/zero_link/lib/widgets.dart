import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'update_check.dart';

// shortcut: these are the sentences of core-net's messages.rs, matched as text; use an error enum once the bridge has one.
const _noAnswer = 'No answer from the other device';
const _unreachable = 'The other device cannot be reached from this network';
const _wrongDigits = 'The digits are wrong';
const _digitsLocked = 'Too many wrong digits';

/// The digits need typing again, but the address was right.
bool isDigitsFailure(String error) =>
    const {_wrongDigits, _digitsLocked}.contains(error.split('\n').first);

/// Says in the user's language why something failed.
String explainFailure(L10n l10n, String error) =>
    switch (error.split('\n').first) {
      _noAnswer => l10n.noAnswer,
      _unreachable => l10n.unreachable,
      _wrongDigits => l10n.wrongDigits,
      _digitsLocked => l10n.lockedThere,
      forgottenThere => l10n.unpairedThere,
      'The device at this address is not the one you paired with' =>
        l10n.wrongDevice,
      'This code or address belongs to this device' => l10n.ownDevice,
      'No address is known for the other device' => l10n.noAddress,
      'Zero-Link is not open on the other device' => l10n.notOpen,
      'Could not connect to the other device' => l10n.cannotConnect,
      'The other device closed the connection' => l10n.closedThere,
      'The other device could not accept the connection' => l10n.refusedThere,
      'The two devices run incompatible versions of Zero-Link' =>
        l10n.versionMismatch,
      'This device is not paired' => l10n.unpairedHere,
      'This code was already used or has expired' => l10n.codeRefused,
      'This is not a valid Zero-Link pairing code' => l10n.notOurCode,
      'The code must be six digits' => l10n.digitsMissing,
      'This is not a valid address' => l10n.ipAddressInvalid,
      'The address needs a port' => l10n.portMissing,
      'This device is not on a network' => l10n.noNetwork,
      'This device could not start listening' => l10n.cannotHost,
      'The data of Zero-Link on this device could not be read or saved' =>
        l10n.dataError,
      'The link is not started' => l10n.notStarted,
      final other => l10n.linkFailed(other),
    };

/// Why it failed, what to look at next when nothing answered, and the details.
class Failure extends StatelessWidget {
  const Failure(this.error, {super.key});

  final String error;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final details = error.split('\n').skip(1).join('\n').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            explainFailure(l10n, error),
            style: text.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
        ),
        for (final step in [
          if (error.startsWith(_noAnswer)) ...[
            l10n.noAnswerOpen,
            l10n.noAnswerFirewall,
          ],
          if (error.startsWith(_noAnswer) ||
              error.startsWith(_unreachable)) ...[
            if (error.startsWith(_unreachable) &&
                defaultTargetPlatform == TargetPlatform.iOS)
              l10n.localNetworkSetting,
            l10n.noAnswerWifi,
            l10n.noAnswerVpn,
          ],
        ])
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Text('–', style: text.bodyMedium)),
                const SizedBox(width: 8),
                Expanded(child: Text(step, style: text.bodyMedium)),
              ],
            ),
          ),
        if (details.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SelectableText(details, style: text.bodySmall),
          ),
      ],
    );
  }
}

/// One centred column under a title, for a step on its own screen.
class PanelPage extends StatelessWidget {
  const PanelPage({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: PanelBody(child: child)),
  );
}

class PanelBody extends StatelessWidget {
  const PanelBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: child,
      ),
    ),
  );
}

/// The app's frame: notices on top, the main column, and a side panel or bottom actions.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.state,
    required this.side,
    required this.bottom,
    required this.child,
  });

  final AppState state;
  final Widget? side;
  final Widget? bottom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            Image.asset(
              'assets/icon/icon.png',
              width: 28,
              height: 28,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: 10),
            const Text('Zero-Link'),
          ],
        ),
        shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      bottomNavigationBar: bottom == null || !state.ready
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SizedBox(width: double.infinity, child: bottom),
                ),
              ),
            ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (state.firewallStatus != FirewallStatus.ok)
              _FirewallNotice(state: state),
            if (state.update case final update?)
              _UpdateNotice(state: state, release: update),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  if (!state.ready) {
                    return _pane(
                      box,
                      state.startError == null
                          ? Text(l10n.starting)
                          : _StartFailed(state: state),
                    );
                  }
                  final side = this.side;
                  if (side == null) return _pane(box, child);
                  final sideWidth = (box.maxWidth * 0.3).clamp(392.0, 520.0);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Without groups, Tab hops between the panes line by line.
                      Expanded(
                        child: FocusTraversalGroup(child: _pane(box, child)),
                      ),
                      Container(
                        width: sideWidth,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          border: Border(
                            left: BorderSide(color: colors.outlineVariant),
                          ),
                        ),
                        child: FocusTraversalGroup(
                          child: SingleChildScrollView(
                            primary: false,
                            padding: const EdgeInsets.fromLTRB(32, 28, 32, 32),
                            child: side,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The main pane, with the version line resting at its bottom edge.
  Widget _pane(BoxConstraints box, Widget child) {
    final gutter = box.maxWidth < 600 ? 20.0 : 40.0;
    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 960 + 2 * gutter,
              minHeight: box.maxHeight,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, 28, gutter, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  child,
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: _VersionLine(state: state),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StartFailed extends StatelessWidget {
  const _StartFailed({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.startFailed, style: text.headlineSmall),
        const SizedBox(height: 8),
        Failure(state.startError!),
        const SizedBox(height: 20),
        FilledButton(onPressed: state.start, child: Text(l10n.tryAgain)),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.text,
    required this.onClose,
    this.detail,
    this.action,
  });

  final String text;
  final String? detail;
  final Widget? action;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(text, style: theme.textTheme.bodyMedium),
                        if (detail case final detail?)
                          Text(detail, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: L10n.of(context).close,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

class _FirewallNotice extends StatelessWidget {
  const _FirewallNotice({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final status = state.firewallStatus;
    final asking = status == FirewallStatus.asking;
    final done = status == FirewallStatus.allowed;
    return _Notice(
      text: switch (status) {
        FirewallStatus.allowed => l10n.firewallAllowed,
        FirewallStatus.refused => l10n.firewallRefused,
        _ => l10n.firewallBlocked,
      },
      detail: done ? null : l10n.firewallWhat,
      action: done
          ? null
          : FilledButton(
              onPressed: asking ? null : state.allowFirewall,
              child: Text(asking ? l10n.firewallAsking : l10n.firewallAllow),
            ),
      onClose: state.closeFirewallNotice,
    );
  }
}

class _UpdateNotice extends StatelessWidget {
  const _UpdateNotice({required this.state, required this.release});

  final AppState state;
  final Release release;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return _Notice(
      text: l10n.updateAvailable(release.tag.substring(1)),
      action: TextButton(
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final opened = await launchUrl(
            release.page,
            mode: LaunchMode.externalApplication,
          ).catchError((_) => false);
          if (!opened) {
            messenger.showSnackBar(SnackBar(content: Text(l10n.openFailed)));
          }
        },
        child: Text(l10n.viewRelease),
      ),
      onClose: state.dismissUpdate,
    );
  }
}

class _VersionLine extends StatelessWidget {
  const _VersionLine({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final version = parseVersion(appVersion);
    final result = switch (state.updateStatus) {
      UpdateStatus.idle => null,
      UpdateStatus.checking => l10n.checkingUpdate,
      UpdateStatus.upToDate => l10n.upToDate,
      UpdateStatus.failed => l10n.updateFailed,
    };
    // Tight sides, so the labels line up with the text above.
    final style = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            [
              switch (version) {
                null => l10n.versionDev,
                (0, _, _) => l10n.versionBeta(appVersion),
                _ => l10n.version(appVersion),
              },
              ?result,
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              style: style,
              onPressed: state.updateStatus == UpdateStatus.checking
                  ? null
                  : () => state.checkForUpdate(manual: true),
              child: Text(l10n.checkUpdate),
            ),
            TextButton(
              style: style,
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'Zero-Link',
                applicationVersion: appVersion,
              ),
              child: Text(l10n.licences),
            ),
          ],
        ),
      ],
    );
  }
}

/// One paired device: name, link state, round trip.
class PeerRow extends StatelessWidget {
  const PeerRow({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final connected = peer.status == PeerStatus.connected;
    final status = switch (peer.status) {
      PeerStatus.connected => l10n.connected,
      PeerStatus.connecting => l10n.connecting,
      _ when !peer.dialable => l10n.connectsToUs,
      _ => state.isNearby(peer) ? l10n.nearby : l10n.notFound,
    };
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          peer.name,
          style: theme.textTheme.titleLarge,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            LinkGlyph(peer.status),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                status,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: connected ? colors.primary : colors.onSurfaceVariant,
                  fontWeight: connected ? FontWeight.w500 : null,
                ),
              ),
            ),
          ],
        ),
      ],
    );
    Widget buttons({required bool wide}) => Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (peer.dialable)
          if (connected)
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
            )
        else if (wide)
          // Keeps the round trips of all rows in one column.
          Visibility.maintain(
            visible: false,
            child: OutlinedButton(
              onPressed: null,
              child: Text(l10n.disconnect),
            ),
          ),
        TextButton(
          onPressed: () => _confirmForget(context),
          style: TextButton.styleFrom(
            foregroundColor: colors.onSurfaceVariant,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          child: Text(l10n.forget),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          final room = box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: identity),
                  if (connected && room >= 280) ...[
                    const SizedBox(width: 16),
                    _RoundTrip(peer.rttMicros),
                  ],
                  if (room >= 560) ...[
                    const SizedBox(width: 24),
                    buttons(wide: true),
                  ],
                ],
              ),
              if (connected && room < 280)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _RoundTrip(
                    peer.rttMicros,
                    align: CrossAxisAlignment.start,
                  ),
                ),
              if (peer.connectError case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Failure(error),
                ),
              if (room < 560)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: buttons(wide: false),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmForget(BuildContext context) async {
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final colors = Theme.of(context).colorScheme;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.forgetTitle(peer.name)),
        content: Text(l10n.forgetBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: colors.error),
            child: Text(l10n.forget),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await state.forget(peer);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.forgetFailed)));
    }
  }
}

class _RoundTrip extends StatelessWidget {
  const _RoundTrip(this.micros, {this.align = CrossAxisAlignment.end});

  final int? micros;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final micros = this.micros;
    if (micros == null) return Text(l10n.measuring, style: text.bodySmall);
    final time = formatMillis(micros);
    return Semantics(
      label: l10n.roundTripSpoken(time),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: align,
        children: [
          Text.rich(
            TextSpan(
              text: time,
              children: [TextSpan(text: ' ms', style: text.bodyMedium)],
            ),
            style: text.displaySmall,
          ),
          Text(l10n.roundTrip, style: text.bodySmall),
        ],
      ),
    );
  }
}

/// Three significant digits, so the width holds still between pings.
String formatMillis(int micros) => (micros / 1000).toStringAsFixed(
  micros < 9995
      ? 2
      : micros < 99950
      ? 1
      : 0,
);

/// Two ends and the line between them: whole when linked, dashed while trying, open when not.
class LinkGlyph extends StatelessWidget {
  const LinkGlyph(this.status, {super.key});

  final PeerStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CustomPaint(
      size: const Size(32, 8),
      painter: _LinkPainter(
        status,
        status == PeerStatus.disconnected ? colors.outline : colors.primary,
      ),
    );
  }
}

class _LinkPainter extends CustomPainter {
  _LinkPainter(this.status, this.color);

  final PeerStatus status;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final end = Size.square(size.height);
    canvas.drawRect(Offset.zero & end, fill);
    canvas.drawRect(Offset(size.width - end.width, 0) & end, fill);
    final line = Paint()
      ..color = color
      ..strokeWidth = 2;
    final y = size.height / 2;
    final from = end.width, to = size.width - end.width;
    switch (status) {
      case PeerStatus.connected:
        canvas.drawLine(Offset(from, y), Offset(to, y), line);
      case PeerStatus.connecting:
        for (var x = from + 2; x < to; x += 5) {
          canvas.drawLine(Offset(x, y), Offset(x + 3, y), line);
        }
      case PeerStatus.disconnected:
    }
  }

  @override
  bool shouldRepaint(_LinkPainter old) =>
      old.status != status || old.color != color;
}
