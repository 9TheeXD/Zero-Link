import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'update_check.dart';

/// Says in the user's language why pairing or connecting failed.
// shortcut: matches core-net's English messages and shows others as they are; use an error enum once the bridge has one.
String explainFailure(L10n l10n, String error) => switch (error) {
  _ when error.contains('already used or has expired') => l10n.codeRefused,
  _ when error.contains('no longer knows') => l10n.unpairedThere,
  _ when error.contains('incompatible versions') => l10n.versionMismatch,
  _ when error.startsWith('No answer') => l10n.noAnswer,
  _ => l10n.linkFailed(error),
};

/// Two panes side by side when wide, one scrolling column when not.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.state,
    required this.main,
    required this.side,
    this.bottom,
  });

  final AppState state;
  final Widget main;
  final Widget side;
  final Widget? bottom;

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
                  if (box.maxWidth < 840) {
                    return _pane(
                      box,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [main, const SizedBox(height: 40), side],
                      ),
                    );
                  }
                  final sideWidth = (box.maxWidth * 0.3).clamp(392.0, 520.0);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _pane(box, main)),
                      Container(
                        width: sideWidth,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          border: Border(
                            left: BorderSide(color: colors.outlineVariant),
                          ),
                        ),
                        child: SingleChildScrollView(
                          primary: false,
                          padding: const EdgeInsets.fromLTRB(32, 28, 32, 32),
                          child: side,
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
        SelectableText(state.startError!, style: text.bodySmall),
        const SizedBox(height: 20),
        FilledButton(onPressed: state.start, child: Text(l10n.tryAgain)),
      ],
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
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.updateAvailable(release.tag.substring(1)),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final opened = await launchUrl(
                      release.page,
                      mode: LaunchMode.externalApplication,
                    ).catchError((_) => false);
                    if (!opened) {
                      messenger.showSnackBar(
                        SnackBar(content: Text(l10n.openFailed)),
                      );
                    }
                  },
                  child: Text(l10n.viewRelease),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: state.dismissUpdate,
            tooltip: l10n.close,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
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
  const PeerRow({
    super.key,
    required this.state,
    required this.peer,
    required this.status,
    this.actions = const [],
  });

  final AppState state;
  final Peer peer;
  final String status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final connected = peer.status == PeerStatus.connected;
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
    final buttons = Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...actions,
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
                  if (room >= 560) ...[const SizedBox(width: 24), buttons],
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
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      explainFailure(l10n, error),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                ),
              if (room < 560)
                Padding(padding: const EdgeInsets.only(top: 8), child: buttons),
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
