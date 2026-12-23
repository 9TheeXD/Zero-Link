import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import 'deck.dart';
import 'hosts_page.dart';
import 'key_bar.dart';
import 'keys_page.dart';
import 'look_page.dart';
import 'session_state.dart';
import 'snippets_page.dart';
import 'ssh.dart';
import 'terminal.dart';

/// Running terminals on a phone: one at a time, with everything within reach of the thumb.
class SessionPage extends StatefulWidget {
  const SessionPage({
    super.key,
    required this.ssh,
    required this.session,
    required this.onNew,
  });

  final SshBackend ssh;
  final SshSession session;

  /// Asks what to open next to the running ones.
  final Future<SshSession?> Function(BuildContext) onNew;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  late SshSession _session = widget.session;
  final _deck = Deck();

  @override
  void initState() {
    super.initState();
    widget.ssh.addListener(_onSessions);
  }

  @override
  void dispose() {
    widget.ssh.removeListener(_onSessions);
    _deck.dispose();
    super.dispose();
  }

  void _onSessions() {
    final left = widget.ssh.sessions;
    if (left.isEmpty) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        if (!left.contains(_session)) _session = left.last;
      });
    }
  }

  void _close(SshSession session) =>
      closeSessions(context, widget.ssh, [session]);

  Future<void> _new() async {
    final opened = await widget.onNew(context);
    if (opened != null && mounted) setState(() => _session = opened);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      // Swiping from the edge belongs to the terminal and to going back.
      endDrawerEnableOpenDragGesture: false,
      endDrawer: _panel(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: TerminalPane(
                key: ObjectKey(_session),
                ssh: widget.ssh,
                session: _session,
                deck: _deck,
                onClose: () => _close(_session),
              ),
            ),
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: l10n.back,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          for (final session in widget.ssh.sessions)
                            SessionTab(
                              key: ObjectKey(session),
                              sessions: [session],
                              selected: session == _session,
                              onTap: () => setState(() => _session = session),
                            ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _new,
                    tooltip: l10n.newSession,
                    icon: const Icon(Icons.add),
                  ),
                  Builder(
                    builder: (context) => IconButton(
                      onPressed: Scaffold.of(context).openEndDrawer,
                      tooltip: l10n.sessions,
                      icon: const Icon(Icons.view_sidebar_outlined),
                    ),
                  ),
                ],
              ),
            ),
            KeyBar(LiveTerminal.of(_session), ssh: widget.ssh, deck: _deck),
          ],
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final live = LiveTerminal.of(_session);
    return Drawer(
      backgroundColor: theme.colorScheme.surface,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            SectionTitle(l10n.sessions),
            for (final session in widget.ssh.sessions)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SessionCard(
                  session: session,
                  selected: session == _session,
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _session = session);
                  },
                  onClose: () => _close(session),
                ),
              ),
            if (widget.ssh.snippets.isNotEmpty) SectionTitle(l10n.snippets),
            for (final snippet in widget.ssh.snippets)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SnippetCard(
                  snippet,
                  onTap: () {
                    Navigator.pop(context);
                    sendSnippet(this.context, live, snippet);
                  },
                ),
              ),
            SectionTitle(l10n.textSize),
            ListenableBuilder(
              listenable: live,
              builder: (context, _) => Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: () => live.zoom(live.fontSize - 1),
                    tooltip: l10n.smaller,
                    icon: const Icon(Icons.remove),
                  ),
                  Expanded(
                    child: Text(
                      live.fontSize.toStringAsFixed(0),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () => live.zoom(live.fontSize + 1),
                    tooltip: l10n.larger,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (final (icon, title, page) in [
              (
                Icons.palette_outlined,
                l10n.lookOf(_session.title),
                LookPage(host: _session.place.key, hostName: _session.title),
              ),
              (
                Icons.keyboard_outlined,
                l10n.editKeys,
                KeysPage(ssh: widget.ssh),
              ),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon),
                title: Text(title),
                onTap: () => Navigator.of(context)
                  ..pop()
                  ..push(MaterialPageRoute<void>(builder: (_) => page)),
              ),
            SectionTitle(l10n.gestures),
            for (final line in [
              l10n.gestureArrows,
              l10n.gestureTab,
              l10n.gestureHold,
              l10n.gesturePinch,
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(line, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}

class SessionCard extends StatelessWidget {
  const SessionCard({
    super.key,
    required this.session,
    required this.onTap,
    required this.onClose,
    this.selected = false,
  });

  final SshSession session;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final l10n = L10n.of(context);
      return EntityCard(
        tile: placeTile(session.place),
        title: session.title,
        line: [
          sessionStatus(l10n, session.state),
          if (session.state case SshConnected(
            :final address,
            :final keeper,
          )) ...[
            if (address != null) formatAddress(address),
            if (keeper == SshKeeper.tmux || keeper == SshKeeper.screen)
              keeper!.name,
          ],
        ].join(' · '),
        lineColor: session.state is SshConnected
            ? Theme.of(context).colorScheme.primary
            : null,
        selected: selected,
        onTap: onTap,
        trailing: IconButton(
          onPressed: onClose,
          tooltip: l10n.closeSession(session.title),
          icon: const Icon(Icons.close),
        ),
      );
    },
  );
}

/// One tab, for one terminal or for several side by side.
class SessionTab extends StatefulWidget {
  const SessionTab({
    super.key,
    required this.sessions,
    required this.selected,
    required this.onTap,
    this.onClose,
  });

  final List<SshSession> sessions;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  @override
  State<SessionTab> createState() => _SessionTabState();
}

class _SessionTabState extends State<SessionTab> {
  @override
  void initState() {
    super.initState();
    if (widget.selected) _reveal();
  }

  @override
  void didUpdateWidget(SessionTab old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
  });

  @override
  Widget build(BuildContext context) => TabItem(
    tile: placeTile(widget.sessions.first.place, size: 24),
    title: widget.sessions.map((s) => s.title).join(', '),
    mark: Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (final s in widget.sessions) SessionMark(s)],
    ),
    selected: widget.selected,
    onTap: widget.onTap,
    onClose: widget.onClose,
  );
}
