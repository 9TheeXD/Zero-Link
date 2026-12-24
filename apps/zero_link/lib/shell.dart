import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'android.dart' show fromPlay, hasGitHub;
import 'app_state.dart';
import 'cards.dart';
import 'devices_page.dart';
import 'l10n/l10n.dart';
import 'palette.dart';
import 'pairing.dart';
import 'scan_page.dart';
import 'settings_page.dart';
import 'shortcuts.dart';
import 'shortcuts_page.dart';
import 'src/rust/api/link.dart' as link show Grants;
import 'ssh/deck.dart';
import 'ssh/files_page.dart';
import 'ssh/forwards_page.dart';
import 'ssh/hosts_page.dart';
import 'ssh/key_bar.dart';
import 'ssh/keychain_page.dart';
import 'ssh/look_page.dart';
import 'ssh/session_page.dart';
import 'ssh/session_state.dart';
import 'ssh/snippets_page.dart';
import 'ssh/ssh.dart';
import 'ssh/terminal.dart';
import 'ssh/terminal_prefs.dart';
import 'ssh/transfers.dart';
import 'theme.dart';
import 'viewers.dart';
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

  late final _desk = widget.ssh == null ? null : FilesDesk(widget.ssh!);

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
    if (event is! KeyDownEvent || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        _panel != null &&
        _panelFits &&
        _front == null &&
        _section == Section.devices) {
      setState(() => _panel = null);
      return true;
    }
    final pressed = KeyCombo.of(event);
    // Ctrl+K alone belongs to the shell in a terminal.
    final search =
        _front == null &&
        pressed ==
            KeyCombo(LogicalKeyboardKey.keyK, control: !isApple, meta: isApple);
    final action = search ? AppKey.palette : terminalPrefs.actionFor(event);
    if (action == null || action.inTerminal) return false;
    if (action == AppKey.palette) {
      _openPalette();
      return true;
    }
    if (!_wide || widget.ssh == null) return false;
    _runKey(action);
    return true;
  }

  /// The pane that has the keyboard, or the first one in front.
  SshSession? get _pane =>
      _front?.where((s) => LiveTerminal.of(s).focus.hasFocus).firstOrNull ??
      _front?.firstOrNull;

  void _runKey(AppKey action) {
    final ssh = widget.ssh!;
    switch (action) {
      case AppKey.newTab:
        _newTab();
      case AppKey.closeTab:
        if (_pane case final pane?) closeSessions(context, ssh, [pane]);
      case AppKey.nextTab || AppKey.previousTab:
        final all = [null, ..._tabs];
        final step = action == AppKey.nextTab ? 1 : -1;
        final next = all[(all.indexOf(_front) + step) % all.length];
        next == null ? setState(() => _front = null) : _show(next.first);
      case AppKey.split:
        if (_pane case final pane? when _front!.length < 4) {
          _split(_front!, ssh.open(pane.place));
        }
      case AppKey.savedCommands:
        if (_pane case final pane? when ssh.snippets.isNotEmpty) {
          pickSnippet(context, ssh, pane);
        }
      default:
    }
  }

  Future<void> _newTab() async {
    final opened = await _pickSession(context);
    if (opened != null) _show(opened);
  }

  void _split(List<SshSession> front, SshSession session) {
    setState(() {
      for (final tab in _tabs) {
        tab.remove(session);
      }
      _tabs.removeWhere((tab) => tab.isEmpty);
      front.add(session);
    });
    LiveTerminal.of(session).focus.requestFocus();
  }

  void _push(WidgetBuilder page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: page));

  final _hosts = GlobalKey<HostsPageState>();

  /// False when the user stays with what they were typing there. Null is a phone's "More".
  Future<bool> _go(Section? section) async {
    if (section != _section) {
      final leave = await _hosts.currentState?.mayLeave() ?? true;
      if (!leave || !mounted) return false;
    }
    setState(() {
      _section = section;
      _front = null;
    });
    return true;
  }

  Future<void> _openPanel(DevicePanel panel) async {
    if (_panelFits) {
      if (await _go(Section.devices)) setState(() => _panel = panel);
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
          child: _peer(peer, onForgotten: () => Navigator.of(context).pop()),
        ),
      },
    );
  }

  Widget _peer(Peer peer, {required VoidCallback onForgotten}) => PeerDetails(
    key: ValueKey(peer.fingerprint),
    state: widget.state,
    peer: peer,
    onForgotten: onForgotten,
    onTerminal: widget.ssh == null
        ? null
        : () => _show(widget.ssh!.open(_device(peer))),
    onFiles: widget.ssh == null
        ? null
        : () async {
            Navigator.of(context).popUntil((route) => route.isFirst);
            if (await _go(Section.files)) _desk!.connect(_device(peer));
          },
  );

  SshDevice _device(Peer peer) => SshDevice(
    fingerprint: peer.fingerprint,
    name: peer.name,
    os: peer.os,
    kind: peer.kind,
  );

  /// Linked devices that allow this now, then every saved host.
  List<SshPlace> _places(bool Function(link.Grants) allows) => [
    for (final peer in widget.state.peers)
      if (peer.status == PeerStatus.connected && allows(peer.allowed))
        _device(peer),
    ...widget.ssh!.hosts,
  ];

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
    final running = ssh.sessions.where((s) => s.leadsTo(host));
    _show(running.lastOrNull ?? ssh.open(host));
  }

  Future<SshSession?> _pickSession(BuildContext context) async {
    final place = await _pickPlace(context, _places((g) => g.terminal));
    return place == null ? null : widget.ssh!.open(place);
  }

  Future<SshPlace?> _pickPlace(
    BuildContext context,
    List<SshPlace> places,
  ) async {
    SshPlace? picked;
    await showPalette(
      context,
      [for (final place in places) _placeItem(place, () => picked = place)],
      hint: L10n.of(context).hostSearch,
      fallback: (text) => _targetItem(text, (target) => picked = target),
    );
    return picked;
  }

  PaletteItem _placeItem(SshPlace place, VoidCallback run) => (
    icon: placeTile(place, size: 28),
    title: place.name,
    detail: placeLine(L10n.of(context), widget.ssh!, place),
    run: run,
  );

  PaletteItem? _targetItem(String text, ValueChanged<SshTarget> picked) {
    final target = parseSshTarget(text);
    if (target == null) return null;
    return (
      icon: const IconTile(Icons.terminal, TileColors.slate, size: 28),
      title: L10n.of(context).connectTo(text.trim()),
      detail: '',
      run: () => picked(target),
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
          _placeItem(host, () => _openHost(host)),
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
        if (ssh != null) ...[
          action(
            Icons.palette_outlined,
            l10n.terminalLook,
            () => _push((_) => const LookPage()),
          ),
          action(
            Icons.format_color_reset_outlined,
            l10n.resetTerminalLook,
            () => terminalPrefs.resetLook(null),
          ),
          action(
            Icons.keyboard_outlined,
            l10n.shortcuts,
            () => _push((_) => const ShortcutsPage()),
          ),
        ],
        if (hasGitHub && !fromPlay)
          action(Icons.update, l10n.checkUpdate, () async {
            if (await _go(Section.settings)) state.checkForUpdate(manual: true);
          }),
      ],
      hint: ssh == null ? l10n.paletteHint : l10n.paletteHintSsh,
      fallback: ssh == null
          ? null
          : (text) => _targetItem(text, (target) => _show(ssh.open(target))),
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
              ViewersBar(widget.state),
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
            title: 'Zero Link',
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
                      onClose: () => closeSessions(context, ssh, List.of(tab)),
                    ),
                  IconButton(
                    onPressed: _newTab,
                    tooltip: l10n.newSession,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ),
          if (_front != null && ssh.snippets.isNotEmpty)
            IconButton(
              onPressed: () => _runKey(AppKey.savedCommands),
              tooltip: l10n.snippets,
              icon: const Icon(Icons.code),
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
        onSelected: (choose) => _split(front, choose()),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => ssh.open(front.last.place),
            child: Text(l10n.splitNew(front.last.title)),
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
                        'Zero Link',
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
                  PeerPanel(:final peer) => _peer(peer, onForgotten: close),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _narrowLayout(BuildContext context) {
    final fits = _sections.length <= 4;
    final bar = fits ? _sections : _sections.take(3).toList();
    final at = _section == null ? -1 : bar.indexOf(_section!);
    final section = _section;
    final page = _narrowPage(context, bar, at);
    return ListenableBuilder(
      listenable: Listenable.merge([_desk]),
      builder: (context, _) {
        final above = section == Section.files ? _desk!.above : null;
        return PopScope(
          canPop: section != null && at >= 0 && above == null,
          onPopInvokedWithResult: (popped, _) {
            if (popped) return;
            if (above != null) {
              _desk!.there!.open(above);
            } else {
              setState(
                () => _section = _section == null ? Section.devices : null,
              );
            }
          },
          child: page,
        );
      },
    );
  }

  Widget _narrowPage(BuildContext context, List<Section> bar, int at) {
    final l10n = L10n.of(context);
    final fits = bar.length == _sections.length;
    final section = _section;
    return Scaffold(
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ViewersBar(widget.state),
            Expanded(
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
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: at < 0 ? bar.length : at,
        onDestinationSelected: (i) => _go(i < bar.length ? bar[i] : null),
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
    );
  }

  Widget _body(BuildContext context, Section section) {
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
        key: _hosts,
        ssh: widget.ssh!,
        onOpen: _openHost,
        onShow: _show,
        listSessions: !_wide,
      ),
      Section.settings => ListenableBuilder(
        listenable: state,
        builder: (context, _) => SettingsPage(state: state, ssh: widget.ssh),
      ),
      Section.files => ListenableBuilder(
        listenable: Listenable.merge([state, widget.ssh]),
        builder: (context, _) {
          final places = _places((g) => g.files);
          return FilesPage(
            desk: _desk!,
            places: places,
            onSearch: () => _pickPlace(context, places),
          );
        },
      ),
      Section.forwarding => ListenableBuilder(
        listenable: state,
        builder: (context, _) => ForwardsPage(
          ssh: widget.ssh!,
          devices: _places((g) => g.forward).whereType<SshDevice>().toList(),
        ),
      ),
      Section.snippets => SnippetsPage(ssh: widget.ssh!),
      Section.keychain => KeychainPage(ssh: widget.ssh!),
    };
  }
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      filled: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
        child: Row(
          children: [
            Container(
              width: 11,
              height: 22,
              margin: const EdgeInsets.only(right: 6),
              decoration: ShapeDecoration(
                color: selected ? colors.primary : Colors.transparent,
                shape: const SlantBorder(lean: 7.5, radius: 1),
              ),
            ),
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
class _Panes extends StatefulWidget {
  const _Panes({required this.ssh, required this.sessions});

  final SshBackend ssh;
  final List<SshSession> sessions;

  @override
  State<_Panes> createState() => _PanesState();
}

class _PanesState extends State<_Panes> {
  final _deck =
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
      }.contains(defaultTargetPlatform)
      ? Deck()
      : null;

  SshBackend get ssh => widget.ssh;
  List<SshSession> get sessions => widget.sessions;

  @override
  void dispose() {
    _deck?.dispose();
    super.dispose();
  }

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
        if (_deck case final deck?)
          ListenableBuilder(
            listenable: Listenable.merge([
              for (final session in sessions) LiveTerminal.of(session).focus,
            ]),
            builder: (context, _) {
              final all = sessions.map(LiveTerminal.of);
              return KeyBar(
                all.where((live) => live.focus.hasFocus).firstOrNull ??
                    all.first,
                ssh: ssh,
                deck: deck,
              );
            },
          ),
      ],
    );
  }

  Widget _pane(BuildContext context, SshSession session) {
    void close() => closeSessions(context, ssh, [session]);
    final pane = TerminalPane(
      ssh: ssh,
      session: session,
      onClose: close,
      deck: _deck,
    );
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
