import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'cards.dart';
import 'devices_page.dart';
import 'l10n/l10n.dart';
import 'palette.dart';
import 'pairing.dart';
import 'scan_page.dart';
import 'settings_page.dart';
import 'ssh/hosts_page.dart';
import 'ssh/key_bar.dart';
import 'ssh/session_page.dart';
import 'ssh/session_state.dart';
import 'ssh/ssh.dart';
import 'ssh/terminal.dart';
import 'theme.dart';
import 'widgets.dart';

enum Section {
  devices(Icons.devices, TileColors.blue),
  hosts(Icons.dns, TileColors.violet),
  files(Icons.folder, TileColors.teal),
  forwarding(Icons.swap_horiz, TileColors.orange),
  snippets(Icons.code, TileColors.pink),
  keychain(Icons.key, TileColors.slate),
  settings(Icons.settings, TileColors.slate);

  const Section(this.icon, this.color);

  final IconData icon;
  final Color color;

  String title(L10n l10n) => switch (this) {
    devices => l10n.devices,
    hosts => l10n.hosts,
    files => l10n.files,
    forwarding => l10n.forwarding,
    snippets => l10n.snippets,
    keychain => l10n.keychain,
    settings => l10n.settings,
  };
}

/// Sidebar and tabs on wide windows, a bottom bar on phones.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.state, required this.ssh});

  final AppState state;

  /// Null hides everything about SSH.
  final SshBackend? ssh;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  /// Null on a phone's "More".
  Section? _section = Section.devices;

  /// Tabs, each with one terminal or a few side by side.
  final _tabs = <List<SshSession>>[];

  /// The tab in front. Null shows the section.
  List<SshSession>? _front;
  DevicePanel? _panel;
  bool _panelChosen = false;
  bool _wide = false, _panelFits = false;

  late final List<Section> _sections = widget.ssh == null
      ? const [Section.devices, Section.settings]
      : Section.values;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    widget.state.addListener(_onState);
    widget.ssh?.addListener(_onSessions);
    _onState();
    _onSessions();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    widget.state.removeListener(_onState);
    widget.ssh?.removeListener(_onSessions);
    super.dispose();
  }

  void _onState() {
    // A device with nothing paired starts with its code in view.
    if (!_panelChosen && widget.state.ready) {
      _panelChosen = true;
      if (!widget.state.isMobile && widget.state.peers.isEmpty) {
        setState(() => _panel = CodePanel());
      }
    }
    if (_panel case PeerPanel(:final peer)
        when !widget.state.peers.contains(peer)) {
      setState(() => _panel = null);
    }
  }

  void _onSessions() {
    final running = widget.ssh?.sessions ?? const <SshSession>[];
    setState(() {
      final at = _front == null ? -1 : _tabs.indexOf(_front!);
      for (final tab in _tabs) {
        tab.removeWhere((session) => !running.contains(session));
      }
      _tabs.removeWhere((tab) => tab.isEmpty);
      for (final session in running) {
        if (!_tabs.any((tab) => tab.contains(session))) _tabs.add([session]);
      }
      if (_front?.isEmpty ?? false) {
        _front = _tabs.isEmpty ? null : _tabs[at.clamp(0, _tabs.length - 1)];
      }
    });
  }

  bool _onKey(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (event is! KeyDownEvent || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    final inTerminal = _wide && _front != null;
    if (event.logicalKey == LogicalKeyboardKey.keyK &&
        (isApple
            ? keys.isMetaPressed
            // Ctrl+K alone belongs to the shell in a terminal.
            : keys.isControlPressed && keys.isShiftPressed == inTerminal)) {
      _openPalette();
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab &&
        keys.isControlPressed &&
        _wide &&
        _tabs.isNotEmpty) {
      final all = [null, ..._tabs];
      final step = keys.isShiftPressed ? -1 : 1;
      setState(() => _front = all[(all.indexOf(_front) + step) % all.length]);
      return true;
    }
    return false;
  }

  void _push(WidgetBuilder page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: page));

  void _go(Section section) => setState(() {
    _section = section;
    _front = null;
  });

  void _openPanel(DevicePanel panel) {
    if (_panelFits) {
      setState(() {
        _go(Section.devices);
        _panel = panel;
      });
      return;
    }
    final state = widget.state;
    _push(
      (context) => switch (panel) {
        CodePanel() => ShowCodePage(state: state),
        EnterPanel(:final target) => EnterCodePage(
          state: state,
          target: target,
        ),
        PeerPanel(:final peer) => PanelPage(
          title: peer.name,
          child: PeerDetails(
            state: state,
            peer: peer,
            onForgotten: () => Navigator.of(context).pop(),
          ),
        ),
      },
    );
  }

  void _show(SshSession session) {
    if (_wide) {
      setState(() => _front = _tabs.firstWhere((tab) => tab.contains(session)));
      LiveTerminal.of(session).focus.requestFocus();
    } else {
      _push(
        (_) => SessionPage(
          ssh: widget.ssh!,
          session: session,
          onNew: _pickSession,
        ),
      );
    }
  }

  /// Back to a host's running terminal, or a new one.
  void _openHost(SshHost host) {
    final ssh = widget.ssh!;
    final running = ssh.sessions.where((s) => s.host?.id == host.id);
    _show(running.lastOrNull ?? ssh.open(host));
  }

  Future<SshSession?> _pickSession(BuildContext context) async {
    final ssh = widget.ssh!;
    SshSession? opened;
    await showPalette(
      context,
      [
        for (final host in ssh.hosts)
          _hostItem(host, () => opened = ssh.open(host)),
      ],
      hint: L10n.of(context).hostSearch,
      fallback: (text) => _targetItem(text, (session) => opened = session),
    );
    return opened;
  }

  PaletteItem _hostItem(SshHost host, VoidCallback run) => (
    icon: hostTile(host.os, size: 28),
    title: host.name,
    detail: host.addresses.first.host,
    run: run,
  );

  PaletteItem? _targetItem(String text, ValueChanged<SshSession> opened) {
    final target = parseSshTarget(text);
    if (target == null) return null;
    return (
      icon: const IconTile(Icons.terminal, TileColors.slate, size: 28),
      title: L10n.of(context).connectTo(text.trim()),
      detail: '',
      run: () => opened(widget.ssh!.openTarget(target)),
    );
  }

  void _openPalette() {
    final l10n = L10n.of(context);
    final state = widget.state;
    final ssh = widget.ssh;
    PaletteItem action(IconData icon, String title, VoidCallback run) => (
      icon: IconTile(icon, TileColors.slate, size: 28),
      title: title,
      detail: '',
      run: run,
    );
    showPalette(
      context,
      [
        for (final peer in state.peers)
          (
            icon: deviceTile(peer.os, peer.kind, size: 28),
            title: peer.name,
            detail: peerStatus(l10n, state, peer),
            run: () => _openPanel(PeerPanel(peer)),
          ),
        for (final host in ssh?.hosts ?? const <SshHost>[])
          _hostItem(host, () => _openHost(host)),
        if (state.ready) ...[
          action(Icons.qr_code_2, l10n.showCode, () => _openPanel(CodePanel())),
          if (state.isMobile)
            action(
              Icons.qr_code_scanner,
              l10n.scanCode,
              () => _push((_) => ScanPage(state: state)),
            ),
          action(Icons.dialpad, l10n.enterCode, () => _openPanel(EnterPanel())),
        ],
        for (final section in _sections)
          (
            icon: IconTile(section.icon, section.color, size: 28),
            title: section.title(l10n),
            detail: l10n.goTo,
            run: () => _go(section),
          ),
        action(Icons.update, l10n.checkUpdate, () {
          _go(Section.settings);
          state.checkForUpdate(manual: true);
        }),
      ],
      hint: ssh == null ? l10n.paletteHint : l10n.paletteHintSsh,
      fallback: ssh == null ? null : (text) => _targetItem(text, _show),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _wide = box.maxWidth >= 840;
      _panelFits = box.maxWidth >= 1000;
      return _wide ? _wideLayout(context) : _narrowLayout(context);
    },
  );

  Widget _wideLayout(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final front = _front;
    return Scaffold(
      body: ColoredBox(
        color: colors.surfaceContainerLow,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.ssh case final ssh?)
                ListenableBuilder(
                  listenable: ssh,
                  builder: (context, _) => _tabStrip(context, ssh),
                ),
              Expanded(
                // Keeps the search and the open group while a session is in front.
                child: IndexedStack(
                  sizing: StackFit.expand,
                  index: front == null ? 0 : 1,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FocusTraversalGroup(child: _sidebar(context)),
                        Expanded(
                          child: ColoredBox(
                            color: colors.surface,
                            child: FocusTraversalGroup(
                              child: _body(context, _section!),
                            ),
                          ),
                        ),
                        if (_section == Section.devices && _panelFits)
                          if (_panel case final panel?)
                            FocusTraversalGroup(child: _side(context, panel)),
                      ],
                    ),
                    if (front == null)
                      const SizedBox.shrink()
                    else
                      _Panes(ssh: widget.ssh!, sessions: front),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabStrip(BuildContext context, SshBackend ssh) {
    final l10n = L10n.of(context);
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainer,
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          TabItem(
            tile: const _Mark(24),
            title: 'Zero-Link',
            selected: _front == null,
            onTap: () => setState(() => _front = null),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tab in _tabs)
                    SessionTab(
                      key: ObjectKey(tab),
                      sessions: tab,
                      selected: tab == _front,
                      onTap: () => _show(tab.first),
                      onClose: () => List.of(tab).forEach(ssh.close),
                    ),
                  IconButton(
                    onPressed: () async {
                      final opened = await _pickSession(context);
                      if (opened != null) _show(opened);
                    },
                    tooltip: l10n.newSession,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ),
          if (_front case final front? when front.length < 4)
            _splitButton(l10n, ssh, front),
        ],
      ),
    );
  }

  Widget _splitButton(L10n l10n, SshBackend ssh, List<SshSession> front) =>
      PopupMenuButton<SshSession Function()>(
        tooltip: l10n.split,
        icon: const Icon(Icons.vertical_split_outlined),
        onSelected: (choose) {
          final session = choose();
          setState(() {
            for (final tab in _tabs) {
              tab.remove(session);
            }
            _tabs.removeWhere((tab) => tab.isEmpty);
            front.add(session);
          });
          LiveTerminal.of(session).focus.requestFocus();
        },
        itemBuilder: (_) => [
          if (front.last.host case final host?)
            PopupMenuItem(
              value: () => ssh.open(host),
              child: Text(l10n.splitNew(host.name)),
            ),
          for (final tab in _tabs)
            if (tab != front)
              for (final session in tab)
                PopupMenuItem(value: () => session, child: Text(session.title)),
        ],
      );

  Widget _sidebar(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    Widget item(Section section) => _NavItem(
      icon: section.icon,
      title: section.title(l10n),
      selected: section == _section,
      onTap: () => _go(section),
    );
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(216).clamp(216, 300),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.ssh == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
                child: Row(
                  children: [
                    const _Mark(28),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Zero-Link',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: ListView(
                children: [
                  _NavItem(
                    icon: Icons.search,
                    title: l10n.search,
                    detail: isApple ? '⌘K' : 'Ctrl K',
                    selected: false,
                    onTap: _openPalette,
                  ),
                  const SizedBox(height: 12),
                  for (final section in _sections)
                    if (section != Section.settings) item(section),
                ],
              ),
            ),
            item(Section.settings),
          ],
        ),
      ),
    );
  }

  Widget _side(BuildContext context, DevicePanel panel) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final state = widget.state;
    void close() => setState(() => _panel = null);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: SizedBox(
        width: MediaQuery.textScalerOf(context).scale(340).clamp(340, 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(switch (panel) {
                      CodePanel() => l10n.showCode,
                      EnterPanel() => l10n.enterCode,
                      PeerPanel(:final peer) => peer.name,
                    }, style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    onPressed: close,
                    tooltip: l10n.close,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 8),
                child: switch (panel) {
                  CodePanel() => ShowCode(state: state),
                  EnterPanel(:final target) => EnterCode(
                    state: state,
                    target: target,
                    onTarget: (device) =>
                        setState(() => _panel = EnterPanel(device)),
                    onDone: close,
                    onScan: state.isMobile
                        ? () => _push((_) => ScanPage(state: state))
                        : null,
                    listNearby: false,
                  ),
                  PeerPanel(:final peer) => PeerDetails(
                    key: ValueKey(peer.fingerprint),
                    state: state,
                    peer: peer,
                    onForgotten: close,
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _narrowLayout(BuildContext context) {
    final l10n = L10n.of(context);
    final fits = _sections.length <= 4;
    final bar = fits ? _sections : _sections.take(3).toList();
    final at = _section == null ? -1 : bar.indexOf(_section!);
    final section = _section;
    return PopScope(
      canPop: _section != null && at >= 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) {
          setState(() => _section = _section == null ? Section.devices : null);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(section?.title(l10n) ?? l10n.more),
          leading: section != null && at < 0
              ? BackButton(onPressed: () => setState(() => _section = null))
              : null,
          actions: [
            IconButton(
              onPressed: _openPalette,
              tooltip: l10n.search,
              icon: const Icon(Icons.search),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: section != null
              ? _body(context, section)
              : PageBody(
                  children: [
                    for (final section in _sections.skip(3))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: EntityCard(
                          tile: IconTile(section.icon, section.color),
                          title: section.title(l10n),
                          onTap: () => _go(section),
                        ),
                      ),
                  ],
                ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: at < 0 ? bar.length : at,
          onDestinationSelected: (i) =>
              setState(() => _section = i < bar.length ? bar[i] : null),
          destinations: [
            for (final section in bar)
              NavigationDestination(
                icon: Icon(section.icon),
                label: section.title(l10n),
              ),
            if (!fits)
              NavigationDestination(
                icon: const Icon(Icons.more_horiz),
                label: l10n.more,
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Section section) {
    final l10n = L10n.of(context);
    final state = widget.state;
    return switch (section) {
      Section.devices => ListenableBuilder(
        listenable: state,
        builder: (context, _) => DevicesPage(
          state: state,
          onPanel: _openPanel,
          selected: switch (_panel) {
            PeerPanel(:final peer) when _panelFits => peer,
            _ => null,
          },
        ),
      ),
      Section.hosts => HostsPage(
        ssh: widget.ssh!,
        onOpen: _openHost,
        onShow: _show,
        listSessions: !_wide,
      ),
      Section.settings => ListenableBuilder(
        listenable: state,
        builder: (context, _) => SettingsPage(state: state),
      ),
      Section.files => _Empty(section, l10n.filesEmpty),
      Section.forwarding => _Empty(section, l10n.forwardingEmpty),
      Section.snippets => _Empty(section, l10n.snippetsEmpty),
      Section.keychain => _Empty(section, l10n.keychainEmpty),
    };
  }
}

// shortcut: these sections only say what they are for, until each gets its screen.
class _Empty extends StatelessWidget {
  const _Empty(this.section, this.text);

  final Section section;
  final String text;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: IconTile(section.icon, section.color, size: 48),
      ),
      const SizedBox(height: 16),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
      ),
    ],
  );
}

class _Mark extends StatelessWidget {
  const _Mark(this.size);

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size / 4),
    child: Image.asset(
      'assets/icon/icon.png',
      width: size,
      height: size,
      excludeFromSemantics: true,
    ),
  );
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final color = selected ? colors.onSurface : colors.onSurfaceVariant;
    return Selectable(
      selected: selected,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
            if (detail case final detail?)
              ExcludeSemantics(
                child: Text(detail, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}

/// Up to four terminals side by side, each named once there is more than one.
class _Panes extends StatelessWidget {
  const _Panes({required this.ssh, required this.sessions});

  final SshBackend ssh;
  final List<SshSession> sessions;

  @override
  Widget build(BuildContext context) {
    final rows = sessions.length < 3
        ? [sessions]
        : [sessions.sublist(0, 2), sessions.sublist(2)];
    return Column(
      children: [
        for (final row in rows)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final session in row)
                  Expanded(
                    key: ObjectKey(session),
                    child: _pane(context, session),
                  ),
              ],
            ),
          ),
        if (_touch)
          ListenableBuilder(
            listenable: Listenable.merge([
              for (final session in sessions) LiveTerminal.of(session).focus,
            ]),
            builder: (context, _) {
              final all = sessions.map(LiveTerminal.of);
              return KeyBar(
                all.where((live) => live.focus.hasFocus).firstOrNull ??
                    all.first,
              );
            },
          ),
      ],
    );
  }

  static bool get _touch => const {
    TargetPlatform.android,
    TargetPlatform.iOS,
  }.contains(defaultTargetPlatform);

  Widget _pane(BuildContext context, SshSession session) {
    void close() => ssh.close(session);
    final pane = TerminalPane(session: session, onClose: close, touch: _touch);
    if (sessions.length == 1) return pane;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.all(1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListenableBuilder(
            listenable: LiveTerminal.of(session).focus,
            builder: (context, child) => ColoredBox(
              color: LiveTerminal.of(session).focus.hasFocus
                  ? colors.surfaceContainerHighest
                  : colors.surfaceContainerLow,
              child: child,
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          session.title,
                          style: theme.textTheme.labelLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SessionMark(session),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: close,
                  tooltip: L10n.of(context).closeSession(session.title),
                  icon: const Icon(Icons.close, size: 16),
                ),
              ],
            ),
          ),
          Expanded(child: pane),
        ],
      ),
    );
  }
}
