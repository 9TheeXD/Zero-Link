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
import 'ssh/ssh.dart';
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
  SshSession? _session;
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
    if (_session != null && !widget.ssh!.sessions.contains(_session)) {
      setState(() => _session = null);
    }
  }

  bool _onKey(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyK ||
        !(_apple ? keys.isMetaPressed : keys.isControlPressed) ||
        ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    _openPalette();
    return true;
  }

  static bool get _apple => const {
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  }.contains(defaultTargetPlatform);

  void _push(WidgetBuilder page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: page));

  void _go(Section section) => setState(() {
    _section = section;
    _session = null;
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

  void _openSession(SshSession session) {
    if (_wide) {
      setState(() => _session = session);
    } else {
      _push(
        (_) => Scaffold(
          appBar: AppBar(title: Text(session.title)),
          body: _sessionBody(session),
        ),
      );
    }
  }

  // shortcut: the terminal goes here, with the rest of the SSH screens.
  Widget _sessionBody(SshSession session) => const SizedBox.expand();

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
            icon: const IconTile(Icons.devices, TileColors.blue, size: 28),
            title: peer.name,
            detail: peerStatus(l10n, state, peer),
            run: () => _openPanel(PeerPanel(peer)),
          ),
        for (final host in ssh?.hosts ?? const <SshHost>[])
          (
            icon: hostTile(host.os, size: 28),
            title: host.name,
            detail: host.addresses.first.host,
            run: () => _openSession(ssh!.open(host)),
          ),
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
      fallback: ssh == null
          ? null
          : (text) => switch (parseSshTarget(text)) {
              final target? => (
                icon: const IconTile(
                  Icons.terminal,
                  TileColors.slate,
                  size: 28,
                ),
                title: l10n.connectTo(text.trim()),
                detail: '',
                run: () => _openSession(ssh.openTarget(target)),
              ),
              null => null,
            },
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
    final session = _session;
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
                  builder: (context, _) => _tabs(context, ssh),
                ),
              Expanded(
                // Keeps the search and the open group while a session is in front.
                child: IndexedStack(
                  sizing: StackFit.expand,
                  index: session == null ? 0 : 1,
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
                    ColoredBox(
                      color: colors.surface,
                      child: session == null ? null : _sessionBody(session),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs(BuildContext context, SshBackend ssh) {
    final l10n = L10n.of(context);
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainer,
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          _Tab(
            tile: const _Mark(24),
            title: 'Zero-Link',
            selected: _session == null,
            onTap: () => setState(() => _session = null),
          ),
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final session in ssh.sessions)
                    _Tab(
                      tile: hostTile(session.host?.os, size: 24),
                      title: session.title,
                      selected: session == _session,
                      onTap: () => setState(() => _session = session),
                      onClose: () => ssh.close(session),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: () => _go(Section.hosts),
            tooltip: l10n.hosts,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }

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
                    detail: _apple ? '⌘K' : 'Ctrl K',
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
      Section.hosts => HostsPage(ssh: widget.ssh!, onOpen: _openSession),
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
    return _Selectable(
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

class _Tab extends StatelessWidget {
  const _Tab({
    required this.tile,
    required this.title,
    required this.selected,
    required this.onTap,
    this.onClose,
  });

  final Widget tile;
  final String title;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 4),
    child: _Selectable(
      selected: selected,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 10),
          tile,
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onClose == null)
            const SizedBox(width: 14)
          else
            IconButton(
              onPressed: onClose,
              tooltip: L10n.of(context).closeSession(title),
              iconSize: 16,
              icon: const Icon(Icons.close, size: 16),
            ),
        ],
      ),
    ),
  );
}

/// The raised block behind a chosen sidebar entry or tab.
class _Selectable extends StatelessWidget {
  const _Selectable({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected
          ? Theme.of(context).colorScheme.surfaceContainerHighest
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: FocusRing(
        radius: 10,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: child,
          ),
        ),
      ),
    ),
  );
}
